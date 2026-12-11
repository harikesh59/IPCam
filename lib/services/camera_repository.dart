import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/camera.dart';
import '../models/view_settings.dart';

class CameraRepository {
  const CameraRepository({
    this.storage = const FlutterSecureStorage(
      mOptions: MacOsOptions(
        usesDataProtectionKeychain: false,
        synchronizable: false,
      ),
      iOptions: IOSOptions(
        synchronizable: false,
        accessibility: KeychainAccessibility.unlocked_this_device,
      ),
    ),
  });
  final FlutterSecureStorage storage;
  static const key = 'ipcam.camera-library.v1';

  static const settingsKey = 'ipcam.view-settings.v1';
  Future<ViewSettings> loadSettings() async {
    final value = await storage.read(key: settingsKey);
    return value == null
        ? const ViewSettings()
        : ViewSettings.fromJson(
            Map<String, dynamic>.from(jsonDecode(value) as Map),
          );
  }

  Future<void> saveSettings(ViewSettings settings) =>
      storage.write(key: settingsKey, value: jsonEncode(settings.toJson()));

  Future<List<Camera>> load() async {
    final value = await storage.read(key: key);
    if (value == null) return [];
    return (jsonDecode(value) as List)
        .map((e) => Camera.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> save(List<Camera> cameras) => cameras.isEmpty
      ? storage.delete(key: key)
      : storage.write(
          key: key,
          value: jsonEncode(cameras.map((c) => c.toJson()).toList()),
        );
}
