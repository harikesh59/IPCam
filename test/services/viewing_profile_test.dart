import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/models/camera.dart';

void main() {
  const camera = Camera(
    id: '1',
    name: 'Door',
    endpoint: 'http://192.168.1.9/device',
    profiles: [
      CameraProfile(token: 'high', name: 'Main', width: 2560, height: 1440),
      CameraProfile(token: 'unknown', name: 'Unknown'),
      CameraProfile(token: 'low', name: 'Sub', width: 864, height: 480),
    ],
    selectedToken: 'high',
  );
  test('multiple grid tiles use a real lower-resolution profile', () {
    expect(viewingProfile(camera, focused: false, multiple: true).token, 'low');
    expect(
      viewingProfile(
        camera.copyWith(selectedToken: 'low'),
        focused: true,
        multiple: true,
      ).token,
      'high',
    );
    expect(
      viewingProfile(camera, focused: false, multiple: false).token,
      'high',
    );
  });
  test('manual selection is respected across layouts', () {
    expect(
      viewingProfile(
        camera.copyWith(autoQuality: false),
        focused: false,
        multiple: true,
      ).token,
      'high',
    );
  });
}
