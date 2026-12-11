import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/models/camera.dart';
import 'package:ipcam/services/onvif_client.dart';

import '../support/mock_onvif.dart';

void main() {
  late MockOnvifCamera mock;
  late Camera camera;
  setUp(() async {
    mock = MockOnvifCamera()..ptz = true;
    await mock.start();
    camera = Camera(
      id: '1',
      name: 'Door',
      endpoint: mock.endpoint,
      profiles: const [
        CameraProfile(token: 'main', name: 'Main', ptzToken: 'ptz-config'),
      ],
      selectedToken: 'main',
    );
  });
  tearDown(() => mock.close());
  test(
    'controls expose advertised pan/tilt and presets but disable missing zoom',
    () async {
      final controls = await OnvifClient().controls(camera);
      expect(controls.panTilt, isTrue);
      expect(controls.zoom, isFalse);
      expect(controls.presets.single.name, 'Front door');
    },
  );
  test(
    'movement carries a camera-side timeout and sends a stop afterwards',
    () async {
      await OnvifClient().move(camera, x: 1);
      expect(mock.movementRequests, hasLength(2));
      expect(mock.movementRequests.first, contains('PT1S'));
      expect(mock.movementRequests.first, contains('x="0.15"'));
      expect(mock.movementRequests.last, contains('x="0.0"'));
    },
  );
  test('invalid or unsupported movements never reach the camera', () async {
    await expectLater(
      OnvifClient().move(camera, x: double.nan),
      throwsArgumentError,
    );
    await expectLater(
      OnvifClient().move(camera, zoom: 1),
      throwsA(isA<CameraConnectionException>()),
    );
    expect(mock.movementRequests, isEmpty);
  });
}
