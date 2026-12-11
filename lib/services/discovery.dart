import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:xml/xml.dart';

import 'local_network.dart';
import 'desktop.dart';
import '../models/camera.dart';

class DiscoveredCamera {
  const DiscoveredCamera({
    required this.endpoint,
    required this.name,
    this.model = '',
    this.deviceId,
  });
  final Uri endpoint;
  final String name;
  final String model;
  final String? deviceId;
}

String _text(XmlElement root, String name) =>
    root.descendants
        .whereType<XmlElement>()
        .where((e) => e.name.local == name)
        .map((e) => e.innerText)
        .firstOrNull ??
    '';

List<DiscoveredCamera> parseProbe(String message) {
  final document = XmlDocument.parse(message);
  final cameras = <DiscoveredCamera>[];
  for (final match in document.descendants.whereType<XmlElement>().where(
    (e) => e.name.local == 'ProbeMatch',
  )) {
    final addresses = _text(match, 'XAddrs').trim().split(RegExp(r'\s+'));
    final scopes = _text(match, 'Scopes').split(RegExp(r'\s+'));
    String scope(String key) {
      for (final value in scopes) {
        final prefix = 'onvif://www.onvif.org/$key/';
        if (value.startsWith(prefix)) {
          return Uri.decodeComponent(value.substring(prefix.length));
        }
      }
      return '';
    }

    for (final address in addresses) {
      try {
        final endpoint = localCameraUri(address);
        if (endpoint.userInfo.isNotEmpty) continue;
        cameras.add(
          DiscoveredCamera(
            endpoint: endpoint,
            name: scope('name').isEmpty ? 'Network camera' : scope('name'),
            model: scope('hardware'),
            deviceId: _text(match, 'Address').isEmpty
                ? null
                : _text(match, 'Address'),
          ),
        );
        break;
      } on FormatException {
        // Ignore malformed or non-local advertisements from other LAN devices.
      }
    }
  }
  return cameras;
}

class CameraDiscovery {
  final _sockets = <RawDatagramSocket>[];
  final _subscriptions = <StreamSubscription<RawSocketEvent>>[];
  bool _cancelled = false;

  Future<List<DiscoveredCamera>> scan({
    Duration duration = const Duration(seconds: 5),
    void Function(DiscoveredCamera)? onFound,
  }) async {
    final found = <String, DiscoveredCamera>{};
    await Desktop.beginDiscovery();
    var sent = false;
    SocketException? socketFailure;
    try {
      final interfaces = await NetworkInterface.list(
        type: InternetAddressType.IPv4,
      );
      for (final interface in interfaces) {
        for (final address in interface.addresses.where(
          (a) => isLocalAddress(a.address),
        )) {
          if (_cancelled) return found.values.toList();
          try {
            final socket = await RawDatagramSocket.bind(address, 0);
            if (_cancelled) {
              socket.close();
              return found.values.toList();
            }
            socket.multicastHops = 1;
            _sockets.add(socket);
            socket.setRawOption(
              RawSocketOption(
                RawSocketOption.levelIPv4,
                RawSocketOption.IPv4MulticastInterface,
                address.rawAddress,
              ),
            );
            _subscriptions.add(
              socket.listen((event) {
                if (event != RawSocketEvent.read) return;
                Datagram? datagram;
                while ((datagram = socket.receive()) != null) {
                  if (!isLocalAddress(datagram!.address.address)) continue;
                  try {
                    for (final camera in parseProbe(
                      utf8.decode(datagram.data),
                    )) {
                      final key = camera.endpoint.toString();
                      if (!found.containsKey(key)) {
                        found[key] = camera;
                        onFound?.call(camera);
                      }
                    }
                  } on FormatException {
                    /* A malformed response must not end discovery. */
                  }
                }
              }, onError: (Object _) {}),
            );
            final id = List.generate(
              16,
              (_) => Random.secure()
                  .nextInt(256)
                  .toRadixString(16)
                  .padLeft(2, '0'),
            ).join();
            final probe = utf8.encode(
              '''<?xml version="1.0" encoding="utf-8"?>
<s:Envelope xmlns:s="http://www.w3.org/2003/05/soap-envelope" xmlns:a="http://schemas.xmlsoap.org/ws/2004/08/addressing" xmlns:d="http://schemas.xmlsoap.org/ws/2005/04/discovery" xmlns:dn="http://www.onvif.org/ver10/network/wsdl">
<s:Header><a:MessageID>urn:uuid:${id.substring(0, 8)}-${id.substring(8, 12)}-${id.substring(12, 16)}-${id.substring(16, 20)}-${id.substring(20)}</a:MessageID><a:To>urn:schemas-xmlsoap-org:ws:2005:04:discovery</a:To><a:Action>http://schemas.xmlsoap.org/ws/2005/04/discovery/Probe</a:Action></s:Header>
<s:Body><d:Probe><d:Types>dn:NetworkVideoTransmitter</d:Types></d:Probe></s:Body></s:Envelope>''',
            );
            for (var attempt = 0; attempt < 2; attempt++) {
              socket.send(probe, InternetAddress('239.255.255.250'), 3702);
            }
            sent = true;
          } on SocketException catch (error) {
            socketFailure = error;
          }
        }
      }
      if (!sent && !_cancelled) {
        throw socketFailure ??
            const SocketException('No local network interface is available.');
      }
      await Future<void>.delayed(duration);
      return found.values.toList();
    } finally {
      cancel();
      await Desktop.endDiscovery();
    }
  }

  void cancel() {
    _cancelled = true;
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    for (final socket in _sockets) {
      socket.close();
    }
    _subscriptions.clear();
    _sockets.clear();
  }
}

Camera? rediscoveredCamera(Camera camera, List<DiscoveredCamera> found) {
  final match = found
      .where(
        (device) => camera.deviceId != null
            ? device.deviceId == camera.deviceId
            : device.endpoint.host == camera.host,
      )
      .firstOrNull;
  if (match == null || match.deviceId == null) return null;
  final endpoint = camera.isDirect
      ? Uri.parse(camera.endpoint).replace(host: match.endpoint.host).toString()
      : match.endpoint.toString();
  if (endpoint == camera.endpoint && match.deviceId == camera.deviceId) {
    return null;
  }
  return camera.copyWith(endpoint: endpoint, deviceId: match.deviceId);
}
