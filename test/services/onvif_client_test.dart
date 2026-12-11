import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/models/camera.dart';
import 'package:ipcam/services/onvif_client.dart';

import '../support/mock_onvif.dart';

void main() {
  late MockOnvifCamera mock;
  setUp(() async {
    mock = MockOnvifCamera();
    await mock.start();
  });
  tearDown(() => mock.close());

  test(
    'read real SOAP profiles, sort resolutions and preserve custom paths',
    () async {
      final profiles = await OnvifClient().profiles(mock.endpoint, '', '');
      expect(profiles.map((p) => p.token), ['high', 'low']);
      expect(profiles.first.label, '1280 × 720 · H264');
      expect(mock.paths.take(2), everyElement('/custom/device'));
      expect(mock.paths.last, '/media');
    },
  );
  test(
    'resolve selected ONVIF profile and attach escaped camera credentials',
    () async {
      final uri = await OnvifClient().stream(
        Camera(
          id: 'test',
          name: 'Test',
          endpoint: mock.endpoint,
          profiles: const [CameraProfile(token: 'low', name: 'Low')],
          selectedToken: 'low',
          username: 'viewer',
          password: 'secret',
        ),
      );
      expect(uri.toString(), 'rtsp://viewer:secret@127.0.0.1:8554/test');
      expect(mock.requests.last, 'GetStreamUri');
      expect(mock.requestedProfiles.single, 'low');
    },
  );
  test(
    'HTTP camera authentication can retry but does not loop on bad credentials',
    () async {
      mock.requireBasicAuth = true;
      expect(
        await OnvifClient().profiles(mock.endpoint, 'viewer', 'secret'),
        hasLength(2),
      );
      expect(
        () => OnvifClient().profiles(mock.endpoint, 'viewer', 'wrong'),
        throwsA(isA<CameraConnectionException>()),
      );
    },
  );
  test(
    'dual-service cameras prefer complete Media1 profile configurations',
    () async {
      mock.dualService = true;
      final profiles = await OnvifClient().profiles(mock.endpoint, '', '');
      expect(profiles, hasLength(2));
      expect(mock.paths.last, '/media');
    },
  );
  test('Media2-only cameras request all encoder configurations', () async {
    mock.media2Only = true;
    final profiles = await OnvifClient().profiles(mock.endpoint, '', '');
    expect(profiles.single.label, '2560 × 1440 · H265');
    expect(mock.paths.last, '/media2');
  });
  test('reject cross-device stream URLs and public redirects', () async {
    mock.streamHost = '8.8.8.8';
    final camera = Camera(
      id: 'test',
      name: 'Test',
      endpoint: mock.endpoint,
      profiles: const [CameraProfile(token: 'low', name: 'Low')],
      selectedToken: 'low',
    );
    await expectLater(OnvifClient().stream(camera), throwsFormatException);
    mock.redirect = true;
    await expectLater(
      OnvifClient().profiles(mock.endpoint, '', ''),
      throwsA(isA<CameraConnectionException>()),
    );
  });
}
