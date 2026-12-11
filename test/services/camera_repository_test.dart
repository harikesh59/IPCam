import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/models/camera.dart';
import 'package:ipcam/services/camera_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'round trip camera library through secure storage and delete when empty',
    () async {
      const repo = CameraRepository();
      const camera = Camera(
        id: '1',
        name: 'Front door',
        endpoint: 'rtsp://192.168.1.9/ch01.264',
        username: 'viewer',
        password: 'secret',
        profiles: [CameraProfile(token: 'direct', name: 'Default')],
        selectedToken: 'direct',
      );
      expect(await repo.load(), isEmpty);
      await repo.save([camera]);
      expect((await repo.load()).single.toJson(), camera.toJson());
      await repo.save([]);
      expect(await repo.storage.read(key: CameraRepository.key), isNull);
    },
  );
  test(
    'corrupt data raises instead of silently overwriting saved cameras',
    () async {
      const repo = CameraRepository();
      await repo.storage.write(
        key: CameraRepository.key,
        value: jsonEncode([
          {'profiles': [], 'selectedToken': 'gone'},
        ]),
      );
      await expectLater(repo.load(), throwsFormatException);
      expect(await repo.storage.read(key: CameraRepository.key), isNotNull);
    },
  );
}
