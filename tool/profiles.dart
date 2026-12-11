import 'dart:io';

import 'package:ipcam/services/onvif_client.dart';

Future<void> main(List<String> arguments) async {
  if (arguments.length != 1) {
    stderr.writeln(
      'Usage: dart run tool/profiles.dart http://192.168.1.9/onvif/device_service',
    );
    exitCode = 64;
    return;
  }
  try {
    final profiles = await OnvifClient().profiles(arguments.single, '', '');
    for (final profile in profiles) {
      stdout.writeln('${profile.name}: ${profile.label}');
    }
  } catch (error) {
    stderr.writeln(error);
    exitCode = 1;
  }
}
