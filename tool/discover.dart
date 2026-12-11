import 'dart:io';

import 'package:ipcam/services/discovery.dart';

Future<void> main() async {
  try {
    final cameras = await CameraDiscovery().scan(
      onFound: (camera) {
        stdout.writeln('${camera.name}: ${camera.endpoint}');
      },
    );
    stdout.writeln('Discovery complete: ${cameras.length} camera(s).');
  } catch (error, stack) {
    stderr.writeln(error);
    stderr.writeln(stack);
    exitCode = 1;
  }
}
