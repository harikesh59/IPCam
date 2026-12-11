import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/services/connection_problem.dart';
import 'package:ipcam/services/onvif_client.dart';
import 'package:ipcam/services/diagnostics.dart';
import 'package:ipcam/models/camera.dart';

import '../support/mock_onvif.dart';

void main() {
  test('SOAP security faults remain credential failures rather than network outages', () async {
    final mock = MockOnvifCamera()..rejectWsSecurity = true;
    await mock.start();
    addTearDown(mock.close);
    try {
      await OnvifClient().profiles(mock.endpoint, 'viewer', 'wrong');
      fail('Camera must reject credentials');
    } on CameraConnectionException catch (error) {
      expect(error.problem, ConnectionProblem.credentials);
    }
  });
  test('decoder and authentication errors are classified without exposing raw URLs', () {
    expect(
      playbackProblem(
        'RTSP error 401 Unauthorized rtsp://user:secret@192.168.1.9',
      ),
      ConnectionProblem.credentials,
    );
    expect(
      playbackProblem('No decoder found for codec x'),
      ConnectionProblem.codec,
    );
    expect(playbackProblem('Connection refused'), ConnectionProblem.network);
    expect(
      problemMessage(ConnectionProblem.credentials),
      isNot(contains('secret')),
    );
  });
  test(
    'ONVIF HTTP authentication failure remains distinguishable from networking',
    () async {
      final mock = MockOnvifCamera()..requireBasicAuth = true;
      await mock.start();
      addTearDown(mock.close);
      try {
        await OnvifClient().profiles(mock.endpoint, 'viewer', 'wrong');
        fail('Authentication should fail');
      } on CameraConnectionException catch (error) {
        expect(error.problem, ConnectionProblem.credentials);
      }
    },
  );
  test(
    'diagnostics use only local addresses and perform read-only profile lookup',
    () async {
      final mock = MockOnvifCamera();
      await mock.start();
      addTearDown(mock.close);
      final camera = Camera(
        id: '1',
        name: 'Test',
        endpoint: mock.endpoint,
        profiles: const [CameraProfile(token: 'low', name: 'Sub')],
        selectedToken: 'low',
      );
      final checks = await diagnoseCamera(camera);
      expect(checks, hasLength(4));
      expect(checks.every((check) => check.passed), isTrue);
      expect(
        mock.requests.every((operation) => operation.startsWith('Get')),
        isTrue,
      );
    },
  );
}
