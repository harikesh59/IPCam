import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/models/camera.dart';
import 'package:ipcam/services/layout.dart';
import 'package:ipcam/models/view_settings.dart';

void main() {
  Camera camera(String id) => Camera(
    id: id,
    name: id,
    endpoint: 'rtsp://192.168.1.9/live',
    profiles: const [CameraProfile(token: 'direct', name: 'Direct')],
    selectedToken: 'direct',
  );
  test('reordering preserves every camera and its identity', () {
    final original = ['a', 'b', 'c'].map(camera).toList();
    expect(moveCamera(original, 'a', 'c').map((c) => c.id), ['b', 'c', 'a']);
    expect(original.map((c) => c.id), ['a', 'b', 'c']);
    expect(moveCamera(original, 'unknown', 'a'), original);
  });
  test('capture limits and keep-awake survive a settings round trip', () {
    const settings = ViewSettings(
      columns: 3,
      captureLimitMb: 512,
      keepAwake: true,
    );
    final restored = ViewSettings.fromJson(settings.toJson());
    expect(restored.columns, 3);
    expect(restored.captureLimitMb, 512);
    expect(restored.keepAwake, isTrue);
  });
  test('saved tile count stays within supported layouts', () {
    expect(ViewSettings.fromJson({'columns': 100}).columns, 3);
    expect(ViewSettings.fromJson({}).columns, 2);
  });
}
