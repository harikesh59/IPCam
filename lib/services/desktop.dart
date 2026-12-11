import 'dart:io';

import 'package:flutter/services.dart';

// The existing macOS channel is also implemented by the two mobile hosts.
class Desktop {
  static const channel = MethodChannel('local.ipcam/desktop');
  static bool get mobile => Platform.isIOS || Platform.isAndroid;
  static bool isTV = false;
  static Future<void> initialize() async {
    if (Platform.isAndroid) {
      isTV = await channel.invokeMethod<bool>('isTV') ?? false;
    }
  }

  static Future<String> recorderExecutable() async =>
      (await channel.invokeMethod<String>('recorderExecutable'))!;
  static Future<String> captureDirectory() async =>
      (await channel.invokeMethod<String>('captureDirectory'))!;
  static Future<void> setFullscreen(bool value) async {
    if (mobile) {
      await SystemChrome.setEnabledSystemUIMode(
        value ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    } else {
      await channel.invokeMethod('setFullscreen', value);
    }
  }

  static Future<void> setKeepAwake(bool value) =>
      channel.invokeMethod('setKeepAwake', value);
  static Future<void> showCaptures() => channel.invokeMethod('showCaptures');
  static Future<void> shareCapture(String path) =>
      channel.invokeMethod('shareCapture', path);
  static Future<void> beginDiscovery() async {
    if (Platform.isAndroid) await channel.invokeMethod('beginDiscovery');
  }

  static Future<void> endDiscovery() async {
    if (Platform.isAndroid) await channel.invokeMethod('endDiscovery');
  }
}
