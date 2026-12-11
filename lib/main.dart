import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

import 'services/camera_repository.dart';
import 'services/desktop.dart';
import 'ui/home.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  await Desktop.initialize();
  runApp(const IpCamApp());
}

class IpCamApp extends StatelessWidget {
  const IpCamApp({super.key, this.repository = const CameraRepository()});
  final CameraRepository repository;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'IPCam',
    shortcuts: {
      ...WidgetsApp.defaultShortcuts,
      const SingleActivator(LogicalKeyboardKey.select): const ActivateIntent(),
      const SingleActivator(LogicalKeyboardKey.gameButtonA):
          const ActivateIntent(),
    },
    debugShowCheckedModeBanner: false,
    theme: appTheme(),
    home: CameraHome(repository: repository),
  );
}
