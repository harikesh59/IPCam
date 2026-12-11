// Run with: dart run tool/mock_camera.dart
// This is a development-only ONVIF fixture; it is never bundled in the app.
import 'dart:io';

import '../test/support/mock_onvif.dart';

Future<void> main() async {
  final camera = MockOnvifCamera();
  await camera.start();
  stdout.writeln('Mock ONVIF camera: ${camera.endpoint}');
  stdout.writeln(
    'Profiles: 1280×720 and 640×360. RTSP target: rtsp://127.0.0.1:8554/test',
  );
  ProcessSignal.sigint.watch().listen((_) async {
    await camera.close();
    exit(0);
  });
}
