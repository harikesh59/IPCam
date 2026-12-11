import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit_config.dart';
import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_session.dart';
import 'package:ffmpeg_kit_flutter_new_min/level.dart';
import 'package:ffmpeg_kit_flutter_new_min/return_code.dart';

import 'capture_store.dart';
import 'connection_problem.dart';
import 'desktop.dart';
import 'local_network.dart';

// Pass the authenticated URL through stdin, never process arguments or a file.
String recordingManifest(Uri uri) {
  localCameraUri(uri.toString(), allowRtsp: true);
  if (uri.scheme != 'rtsp') {
    throw const FormatException('An RTSP stream is required.');
  }
  final quoted = uri.toString().replaceAll("'", r"'\''");
  return "ffconcat version 1.0\nfile '$quoted'\noption rtsp_transport tcp\noption timeout 2000000\noption allowed_media_types video+audio\n";
}

List<String> recorderArguments(String path) => [
  '-nostdin',
  '-hide_banner',
  '-loglevel',
  'error',
  '-nostats',
  '-progress',
  'pipe:1',
  '-protocol_whitelist',
  'file,pipe,tcp,udp,rtp',
  '-f',
  'concat',
  '-safe',
  '0',
  '-i',
  'pipe:0',
  ..._recordingOutput(path),
];

// These are in-process API parameters, never an OS process command line.
List<String> mobileRecorderArguments(Uri uri, String path) => [
  ..._mobileInput(uri),
  '-stats',
  ..._recordingOutput(path),
];

List<String> mobileSnapshotArguments(Uri uri, String path) => [
  ..._mobileInput(uri),
  '-map',
  '0:v:0',
  '-frames:v',
  '1',
  '-an',
  '-c:v',
  'png',
  '-f',
  'image2',
  '-update',
  '1',
  '-y',
  path,
];

List<String> _mobileInput(Uri uri) {
  localCameraUri(uri.toString(), allowRtsp: true);
  if (uri.scheme != 'rtsp') {
    throw const FormatException('An RTSP stream is required.');
  }
  return [
    '-nostdin',
    '-hide_banner',
    '-loglevel',
    'quiet',
    '-protocol_whitelist',
    'file,tcp,udp,rtp',
    '-rtsp_transport',
    'tcp',
    '-timeout',
    '2000000',
    '-allowed_media_types',
    'video+audio',
    '-i',
    uri.toString(),
  ];
}

List<String> _recordingOutput(String path) => [
  '-map',
  '0:v:0',
  '-map',
  '0:a?',
  '-c',
  'copy',
  '-f',
  'matroska',
  '-y',
  path,
];

abstract class LocalRecorder {
  void Function()? onExit;
  Future<void> stop();

  // Read a frame independently of GPU readback, which is unavailable on some TVs.
  static Future<void> snapshot(Uri uri, String path) async {
    final arguments = mobileSnapshotArguments(uri, path);
    await FFmpegKitConfig.setLogLevel(Level.avLogQuiet);
    await FFmpegKitConfig.disableLogs();
    final done = Completer<FFmpegSession>();
    final session = await FFmpegKit.executeWithArgumentsAsync(arguments, (
      value,
    ) {
      if (!done.isCompleted) done.complete(value);
    });
    try {
      final finished = await done.future.timeout(const Duration(seconds: 15));
      if (!ReturnCode.isSuccess(await finished.getReturnCode()) ||
          !await File(path).exists() ||
          await File(path).length() == 0) {
        throw const CaptureException(
          'Could not capture a frame from this stream.',
        );
      }
    } on TimeoutException {
      await FFmpegKit.cancel(session.getSessionId());
      try {
        await done.future.timeout(const Duration(seconds: 3));
      } on TimeoutException {
        /* Preserve bounded capture startup. */
      }
      throw const CaptureException(
        'The camera did not provide a snapshot in time.',
      );
    }
  }

  static Future<LocalRecorder> start(
    Uri uri,
    String path, {
    String? executable,
  }) => executable == null && Desktop.mobile
      ? _MobileRecorder.start(uri, path)
      : _ProcessRecorder.start(uri, path, executable: executable);
}

class _ProcessRecorder extends LocalRecorder {
  _ProcessRecorder._(this._process) {
    _output = _process.stdout
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          if (line.startsWith('frame=') &&
              (int.tryParse(line.substring(6)) ?? 0) > 0 &&
              !_ready.isCompleted) {
            _ready.complete(true);
          }
        });
    _errors = _process.stderr
        .transform(utf8.decoder)
        .transform(const LineSplitter())
        .listen((line) {
          _problem = playbackProblem(line) ?? _problem;
        });
    _process.exitCode.then((_) {
      _exited = true;
      if (!_ready.isCompleted) _ready.complete(false);
      if (!_stopping) onExit?.call();
    });
  }
  final Process _process;
  final _ready = Completer<bool>();
  late final StreamSubscription<String> _output, _errors;
  bool _exited = false, _stopping = false;
  ConnectionProblem? _problem;
  static Future<LocalRecorder> start(
    Uri uri,
    String path, {
    String? executable,
  }) async {
    final manifest = recordingManifest(uri);
    final recorder = _ProcessRecorder._(
      await Process.start(
        executable ?? await Desktop.recorderExecutable(),
        recorderArguments(path),
        workingDirectory: File(path).parent.path,
        includeParentEnvironment: false,
        environment: const {'LC_ALL': 'C'},
      ),
    );
    try {
      recorder._process.stdin.write(manifest);
      await recorder._process.stdin.close();
      final ready = await recorder._ready.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => false,
      );
      if (!ready || recorder._exited) {
        throw CaptureException(
          recorder._problem == null
              ? 'Could not record this stream. Check camera connection and format.'
              : problemMessage(recorder._problem!),
        );
      }
      return recorder;
    } catch (_) {
      await recorder.stop();
      rethrow;
    }
  }

  @override
  Future<void> stop() async {
    if (_stopping) {
      await _process.exitCode;
      return;
    }
    _stopping = true;
    if (!_exited) _process.kill(ProcessSignal.sigint);
    try {
      await _process.exitCode.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      _process.kill(ProcessSignal.sigterm);
      try {
        await _process.exitCode.timeout(const Duration(seconds: 1));
      } on TimeoutException {
        _process.kill(ProcessSignal.sigkill);
        await _process.exitCode;
      }
    }
    await _output.cancel();
    await _errors.cancel();
  }
}

class _MobileRecorder extends LocalRecorder {
  _MobileRecorder();
  FFmpegSession? _session;
  final _ready = Completer<bool>();
  final _done = Completer<void>();
  bool _stopping = false;
  Future<void>? _stopTask;

  static Future<LocalRecorder> start(Uri uri, String path) async {
    final arguments = mobileRecorderArguments(uri, path);
    // No child process or manifest file: credentials stay in this app's memory.
    await FFmpegKitConfig.setLogLevel(Level.avLogQuiet);
    await FFmpegKitConfig.disableLogs();
    await FFmpegKitConfig.enableStatistics();
    final recorder = _MobileRecorder();
    try {
      recorder._session = await FFmpegKit.executeWithArgumentsAsync(
        arguments,
        (_) {
          if (!recorder._ready.isCompleted) recorder._ready.complete(false);
          if (!recorder._done.isCompleted) recorder._done.complete();
          if (!recorder._stopping) recorder.onExit?.call();
        },
        null,
        (statistics) {
          if (statistics.getVideoFrameNumber() > 0 &&
              !recorder._ready.isCompleted) {
            recorder._ready.complete(true);
          }
        },
      );
      final ready = await recorder._ready.future.timeout(
        const Duration(seconds: 15),
        onTimeout: () => false,
      );
      if (!ready || recorder._done.isCompleted) {
        throw const CaptureException(
          'Could not record this stream. Check camera connection and format.',
        );
      }
      return recorder;
    } catch (_) {
      await recorder.stop();
      rethrow;
    }
  }

  @override
  Future<void> stop() => _stopTask ??= (() async {
    _stopping = true;
    final session = _session;
    if (session != null && !_done.isCompleted) {
      await FFmpegKit.cancel(session.getSessionId());
      await _done.future.timeout(const Duration(seconds: 5));
    }
  })();
}
