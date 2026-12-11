import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:http_auth/http_auth.dart';

import 'package:dio/dio.dart';
import 'package:easy_onvif/onvif.dart';
import 'package:easy_onvif/media1.dart' as media1;
import 'package:easy_onvif/util.dart' show MediaSupportLevel;
import 'package:easy_onvif/soap.dart' as soap;
import 'package:xml/xml.dart';
import 'package:loggy/loggy.dart';

import '../models/camera.dart';
import 'connection_problem.dart';
import '../models/camera_controls.dart';

import 'package:easy_onvif/shared.dart' as shared;

import 'local_network.dart';

class CameraConnectionException implements Exception {
  const CameraConnectionException(
    this.message, {
    this.problem = ConnectionProblem.onvif,
  });
  final ConnectionProblem problem;
  final String message;
  @override
  String toString() => message;
}

class OnvifClient {
  // easy_onvif shares its camera clock offset; keep sessions isolated.
  static Future<void> _pending = Future<void>.value();

  Future<T> _connect<T>(
    String endpoint,
    String username,
    String password,
    Future<T> Function(Onvif) operation,
  ) {
    final result = _pending.then(
      (_) => _connectNow(endpoint, username, password, operation),
    );
    _pending = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  bool _media1(Onvif onvif) =>
      onvif.media.mediaSupportLevel != MediaSupportLevel.two;

  Future<T> _connectNow<T>(
    String endpoint,
    String username,
    String password,
    Future<T> Function(Onvif) operation,
  ) async {
    final uri = localCameraUri(endpoint);
    final dio = Dio(
      BaseOptions(
        connectTimeout: const Duration(seconds: 5),
        receiveTimeout: const Duration(seconds: 8),
        sendTimeout: const Duration(seconds: 5),
        followRedirects: false,
      ),
    );
    ConnectionProblem? requestProblem;
    dio.httpClientAdapter = _CameraHttpAdapter(username, password);
    dio.interceptors.add(
      InterceptorsWrapper(
        onResponse: (response, handler) {
          if (response.data is String &&
              RegExp(r'NotAuthorized|FailedAuthentication|InvalidSecurity')
                  .hasMatch(response.data as String)) {
            requestProblem = ConnectionProblem.credentials;
          }
          handler.next(response);
        },
        onError: (error, handler) {
          final response = error.response?.data;
          final authFault =
              response is String &&
              RegExp(r'NotAuthorized|FailedAuthentication|InvalidSecurity')
                  .hasMatch(response);
          requestProblem = authFault
              ? ConnectionProblem.credentials
              : switch (error.response?.statusCode ?? 0) {
                  401 || 403 => ConnectionProblem.credentials,
                  400 || 404 || 405 || 500 => ConnectionProblem.onvif,
                  >= 300 && < 400 => ConnectionProblem.endpoint,
                  _ =>
                    error.type == DioExceptionType.connectionTimeout ||
                            error.type == DioExceptionType.receiveTimeout
                        ? ConnectionProblem.timeout
                        : socketProblem(error.error ?? error),
                };
          handler.next(error);
        },
        onRequest: (options, handler) {
          try {
            final target = localCameraUri(options.uri.toString());
            if (target.host != uri.host ||
                target.port != uri.port ||
                target.scheme != uri.scheme) {
              throw const FormatException(
                'Camera services must stay on the camera address.',
              );
            }
            // Preserve nonstandard device-service paths advertised by real cameras.
            if (options.uri.path == '/onvif/device_service') {
              options.path = uri.toString();
            }
            handler.next(options);
          } catch (_) {
            handler.reject(
              DioException(
                requestOptions: options,
                error: 'Non-local service blocked',
              ),
            );
          }
        },
      ),
    );
    try {
      return await (() async {
        final onvif = await Onvif.connect(
          host: uri.origin,
          username: username,
          password: password,
          dio: dio,
          logOptions: const LogOptions(
            LogLevel.off,
            stackTraceLevel: LogLevel.off,
          ),
        );
        return operation(onvif);
      })().timeout(const Duration(seconds: 25));
    } on CameraConnectionException {
      if (requestProblem == ConnectionProblem.credentials) {
        throw CameraConnectionException(
          problemMessage(ConnectionProblem.credentials),
          problem: ConnectionProblem.credentials,
        );
      }
      rethrow;
    } on FormatException {
      rethrow;
    } catch (_) {
      // Never expose URLs, credentials or camera SOAP responses in UI/logs.
      final problem = requestProblem ?? ConnectionProblem.onvif;
      throw CameraConnectionException(
        problemMessage(problem),
        problem: problem,
      );
    } finally {
      dio.close(force: true);
    }
  }

  Future<List<CameraProfile>> profiles(
    String endpoint,
    String username,
    String password,
  ) => _connect(endpoint, username, password, _profiles);

  Future<List<CameraProfile>> _profiles(Onvif onvif) async {
    final result = <CameraProfile>[];
    if (_media1(onvif)) {
      // Prefer Media1 on dual-service devices; Media2 omits encoder data by default.
      for (final profile in await onvif.media.media1.getProfiles()) {
        final encoder = profile.videoEncoderConfiguration;
        if (encoder == null) continue;
        result.add(
          CameraProfile(
            token: profile.token,
            name: profile.name,
            width: encoder.resolution?.width,
            height: encoder.resolution?.height,
            codec: encoder.encoding,
            ptzToken: profile.ptzConfiguration?.token,
          ),
        );
      }
    } else {
      final service = onvif.media.media2;
      final response = await onvif.transport.securedRequest(
        service.uri,
        soap.Body(
          request: XmlDocumentFragment.parse(
            '<tr2:GetProfiles xmlns:tr2="http://www.onvif.org/ver20/media/wsdl"><tr2:Type>All</tr2:Type></tr2:GetProfiles>',
          ),
        ),
      );
      if (response.body.hasFault) {
        throw const CameraConnectionException(
          'This camera could not provide its video profiles.',
        );
      }
      final items = response.body.response?['Profiles'];
      for (final profile in (items is List ? items : [?items])) {
        final encoder = profile['Configurations']?['VideoEncoder'];
        if (encoder == null) continue;
        String? text(dynamic value) =>
            value is Map ? value[r'$']?.toString() : value?.toString();
        result.add(
          CameraProfile(
            token: profile['@token'] as String,
            name: text(profile['Name']) ?? 'Video stream',
            width: int.tryParse(text(encoder['Resolution']?['Width']) ?? ''),
            height: int.tryParse(text(encoder['Resolution']?['Height']) ?? ''),
            codec: text(encoder['Encoding']),
            ptzToken: profile['Configurations']?['PTZ']?['@token'] as String?,
          ),
        );
      }
    }
    if (result.isEmpty) {
      throw const CameraConnectionException(
        'This camera did not advertise any video profiles.',
      );
    }
    result.sort(
      (a, b) => ((b.width ?? 0) * (b.height ?? 0)).compareTo(
        (a.width ?? 0) * (a.height ?? 0),
      ),
    );
    return result;
  }

  Future<CameraControls> _controls(
    Onvif onvif,
    Camera camera, {
    bool presets = true,
  }) async {
    var token = camera.selectedProfile.ptzToken;
    token ??= (await _profiles(onvif))
        .where((profile) => profile.token == camera.selectedToken)
        .firstOrNull
        ?.ptzToken;
    if (token == null) return const CameraControls();
    final options = await onvif.ptz.getConfigurationOptions(token);
    double seconds(String value) =>
        double.tryParse(value.replaceFirst('PT', '').replaceFirst('S', '')) ??
        double.infinity;
    final bounded =
        seconds(options.ptzTimeout.min) <= 1 &&
        seconds(options.ptzTimeout.max) >= 1;
    final pan =
        options.spaces.continuousPanTiltVelocitySpace?.any(
          (space) =>
              space.uri == shared.Space.panTiltVelocityGenericSpace.value &&
              space.xRange.min <= -.15 &&
              space.xRange.max >= .15 &&
              space.yRange.min <= -.15 &&
              space.yRange.max >= .15,
        ) ??
        false;
    final zoom =
        options.spaces.continuousZoomVelocitySpace?.any(
          (space) =>
              space.uri == shared.Space.zoomVelocityGenericSpace.value &&
              space.xRange.min <= -.15 &&
              space.xRange.max >= .15,
        ) ??
        false;
    final result = <CameraPreset>[];
    if (presets) {
      try {
        final response = await onvif.transport.securedRequest(
          onvif.ptz.uri,
          soap.Body(request: soap.PtzRequest.getPresets(camera.selectedToken)),
        );
        final values = response.body.response?['Preset'];
        for (final preset in values is List ? values : [?values]) {
          final rawName = preset['Name'];
          final name = rawName is Map
              ? rawName[r'$']?.toString()
              : rawName?.toString();
          result.add(
            CameraPreset(
              preset['@token'] as String,
              name == null || name.isEmpty ? 'Preset' : name,
            ),
          );
        }
      } catch (_) {
        /* Presets are optional on cameras with movement controls. */
      }
    }
    return CameraControls(
      panTilt: bounded && pan,
      zoom: bounded && zoom,
      presets: result,
    );
  }

  Future<CameraControls> controls(Camera camera) {
    if (camera.isDirect) {
      return Future.value(const CameraControls());
    }
    return _connect(
      camera.endpoint,
      camera.username,
      camera.password,
      (onvif) => _controls(onvif, camera),
    );
  }

  Future<void> move(
    Camera camera, {
    double x = 0,
    double y = 0,
    double zoom = 0,
  }) {
    if ([x, y, zoom].any((value) => !value.isFinite || value.abs() > 1)) {
      return Future.error(ArgumentError('Invalid camera movement'));
    }
    return _connect(camera.endpoint, camera.username, camera.password, (
      onvif,
    ) async {
      final controls = await _controls(onvif, camera, presets: false);
      if (((x != 0 || y != 0) && !controls.panTilt) ||
          (zoom != 0 && !controls.zoom)) {
        throw const CameraConnectionException(
          'This movement is not supported by the camera.',
        );
      }
      try {
        await onvif.ptz.continuousMove(
          camera.selectedToken,
          timeout: 1,
          velocity: shared.PtzSpeed(
            panTilt: x == 0 && y == 0
                ? null
                : shared.Vector2D(
                    x: x * .15,
                    y: y * .15,
                    space: shared.Space.panTiltVelocityGenericSpace,
                  ),
            zoom: zoom == 0
                ? null
                : shared.Vector1D(
                    x: zoom * .15,
                    space: shared.Space.zoomVelocityGenericSpace,
                  ),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 250));
      } finally {
        await onvif.ptz.stop(camera.selectedToken);
      }
    });
  }

  Future<void> preset(Camera camera, String token) => _connect(
    camera.endpoint,
    camera.username,
    camera.password,
    (onvif) async {
      await onvif.ptz.gotoPreset(camera.selectedToken, presetToken: token);
    },
  );

  Future<Uri> stream(Camera camera) async {
    final url = camera.isDirect
        ? camera.endpoint
        : await _connect(
            camera.endpoint,
            camera.username,
            camera.password,
            (onvif) async => _media1(onvif)
                ? (await onvif.media.media1.getStreamUri(
                    camera.selectedToken,
                    streamSetup: media1.StreamSetup(
                      stream: 'RTP-Unicast',
                      transport: media1.Transport(protocol: 'RTSP'),
                    ),
                  )).uri
                : await onvif.media.media2.getStreamUri(camera.selectedToken),
          );
    final uri = localCameraUri(url, allowRtsp: true);
    // An ONVIF response cannot move playback to another device.
    if (uri.host != camera.host) {
      throw const CameraConnectionException(
        'The camera returned a stream on a different address.',
      );
    }
    return authenticatedStream(uri, camera.username, camera.password);
  }
}

// HTTP authentication must replay the SOAP body; dart:io's automatic retry drops it.
class _CameraHttpAdapter implements HttpClientAdapter {
  _CameraHttpAdapter(String username, String password)
    : _client = NegotiateAuthClient(
        username,
        password,
        inner: IOClient(
          HttpClient()
            ..connectionTimeout = const Duration(seconds: 5)
            ..findProxy = (_) => 'DIRECT',
        ),
      );
  final http.Client _client;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final request = http.Request(options.method, options.uri)
      ..followRedirects = false;
    for (final entry in options.headers.entries) {
      request.headers[entry.key] = entry.value.toString();
    }
    request.bodyBytes =
        await requestStream?.expand((bytes) => bytes).toList() ?? [];
    final response = await _client
        .send(request)
        .timeout(const Duration(seconds: 8));
    final bytes = await response.stream.toBytes().timeout(
      const Duration(seconds: 8),
    );
    return ResponseBody.fromBytes(
      bytes,
      response.statusCode,
      headers: response.headers.map((key, value) => MapEntry(key, [value])),
    );
  }

  @override
  void close({bool force = false}) => _client.close();
}
