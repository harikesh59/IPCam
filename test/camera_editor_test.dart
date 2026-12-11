import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/models/camera.dart';
import 'package:ipcam/ui/camera_editor.dart';
import 'package:ipcam/ui/theme.dart';

void main() {
  testWidgets(
    'editing a group and choosing a manual profile preserves camera secrets and identity',
    (tester) async {
      tester.view.physicalSize = const Size(1240, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const camera = Camera(
        id: 'existing',
        name: 'Front door',
        endpoint: 'http://192.168.1.9/device',
        username: 'viewer',
        password: 'test-only-secret',
        deviceId: 'urn:uuid:door',
        profiles: [
          CameraProfile(
            token: 'main',
            name: 'Main',
            width: 2560,
            height: 1440,
            codec: 'H265',
          ),
          CameraProfile(
            token: 'sub',
            name: 'Sub',
            width: 864,
            height: 480,
            codec: 'H265',
          ),
        ],
        selectedToken: 'main',
      );
      Camera? saved;
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showDialog<void>(
                  context: context,
                  builder: (_) => CameraEditor(
                    camera: camera,
                    onSave: (value) async {
                      saved = value;
                    },
                  ),
                ),
                child: const Text('Edit'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Group (optional)'),
        'Outside',
      );
      await tester.ensureVisible(find.text('864 × 480 · H265'));
      await tester.tap(find.text('864 × 480 · H265'));
      await tester.ensureVisible(find.text('Save changes'));
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(saved?.group, 'Outside');
      expect(saved?.selectedToken, 'sub');
      expect(saved?.autoQuality, isFalse);
      expect(saved?.id, camera.id);
      expect(saved?.endpoint, camera.endpoint);
      expect(saved?.username, camera.username);
      expect(saved?.password, camera.password);
      expect(saved?.deviceId, camera.deviceId);
      expect(tester.takeException(), isNull);
    },
  );
}
