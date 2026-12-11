import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/services/reconnect.dart';
import 'package:ipcam/services/discovery.dart';
import 'package:ipcam/models/camera.dart';

void main() {
  test('retries back off and remain bounded during prolonged outages', () {
    expect(
      [
        for (var count = 1; count <= 7; count++)
          reconnectDelay(count).inSeconds,
      ],
      [2, 4, 8, 16, 30, 30, 30],
    );
  });
  const camera = Camera(
    id: '1',
    name: 'Door',
    endpoint: 'rtsp://192.168.1.9/live',
    profiles: [CameraProfile(token: 'direct', name: 'Direct')],
    selectedToken: 'direct',
    deviceId: 'urn:uuid:door',
  );
  test('IP recovery follows device identity and preserves RTSP path', () {
    final found = [
      DiscoveredCamera(
        endpoint: Uri.parse('http://192.168.1.25/device'),
        name: 'Door',
        deviceId: 'urn:uuid:door',
      ),
    ];
    expect(
      rediscoveredCamera(camera, found)!.endpoint,
      'rtsp://192.168.1.25/live',
    );
  });
  test('another camera at the previous IP cannot replace a known device', () {
    final found = [
      DiscoveredCamera(
        endpoint: Uri.parse('http://192.168.1.9/device'),
        name: 'Other',
        deviceId: 'urn:uuid:other',
      ),
    ];
    expect(rediscoveredCamera(camera, found), isNull);
  });
}
