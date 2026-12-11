import 'dart:io';

import '../models/camera.dart';
import 'local_network.dart';
import 'onvif_client.dart';
import 'connection_problem.dart';

class DiagnosticCheck {
  const DiagnosticCheck(this.title, this.message, {required this.passed});
  final String title, message;
  final bool passed;
}

Future<List<DiagnosticCheck>> diagnoseCamera(Camera camera) async {
  final checks = <DiagnosticCheck>[];
  Uri endpoint;
  try {
    endpoint = localCameraUri(camera.endpoint, allowRtsp: true);
  } on FormatException {
    return [
      DiagnosticCheck(
        'Local address',
        problemMessage(ConnectionProblem.endpoint),
        passed: false,
      ),
    ];
  }
  checks.add(
    const DiagnosticCheck(
      'Local address',
      'Private network address accepted. No public server is contacted.',
      passed: true,
    ),
  );
  try {
    final socket = await Socket.connect(
      endpoint.host,
      endpoint.hasPort
          ? endpoint.port
          : camera.isDirect
          ? 554
          : endpoint.port,
      timeout: const Duration(seconds: 4),
    );
    socket.destroy();
    checks.add(
      const DiagnosticCheck(
        'Camera network port',
        'The camera accepts a connection at this address and port.',
        passed: true,
      ),
    );
  } catch (error) {
    checks.add(
      DiagnosticCheck(
        'Camera network port',
        problemMessage(socketProblem(error)),
        passed: false,
      ),
    );
    return checks;
  }
  if (!camera.isDirect) {
    try {
      final profiles = await OnvifClient().profiles(
        camera.endpoint,
        camera.username,
        camera.password,
      );
      checks.add(
        DiagnosticCheck(
          'ONVIF and credentials',
          'Read ${profiles.length} video profiles successfully.',
          passed: true,
        ),
      );
    } catch (error) {
      checks.add(
        DiagnosticCheck(
          'ONVIF and credentials',
          error is CameraConnectionException
              ? error.message
              : 'The camera did not return valid profiles.',
          passed: false,
        ),
      );
    }
  }
  try {
    await OnvifClient().stream(camera);
    checks.add(
      const DiagnosticCheck(
        'RTSP address',
        'Camera stream address is valid and stays on the camera’s local IP.',
        passed: true,
      ),
    );
  } catch (error) {
    checks.add(
      DiagnosticCheck(
        'RTSP address',
        error is CameraConnectionException
            ? error.message
            : 'The camera returned an invalid stream address.',
        passed: false,
      ),
    );
  }
  return checks;
}
