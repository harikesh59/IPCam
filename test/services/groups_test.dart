import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/models/camera.dart';
import 'package:ipcam/services/groups.dart';

void main() {
  Camera camera(String id, String group) => Camera(
    id: id,
    name: id,
    group: group,
    endpoint: 'rtsp://192.168.1.9/live',
    profiles: const [CameraProfile(token: 'direct', name: 'Direct')],
    selectedToken: 'direct',
  );
  test(
    'groups filter views and normalize spelling without changing cameras',
    () {
      final cameras = [
        camera('a', 'Outside'),
        camera('b', 'Office'),
        camera('c', ''),
      ];
      expect(camerasInGroup(cameras, 'Outside').single.id, 'a');
      expect(camerasInGroup(cameras, '').single.id, 'c');
      expect(camerasInGroup(cameras, null), hasLength(3));
      expect(canonicalGroup(' outside ', cameras), 'Outside');
      expect(
        renameGroup(
          cameras,
          'Outside',
          'Office',
        ).where((camera) => camera.group == 'Office'),
        hasLength(2),
      );
    },
  );
  test('ungrouping never deletes a saved camera or its settings', () {
    final cameras = [camera('a', 'Outside'), camera('b', 'Outside')];
    final ungrouped = renameGroup(cameras, 'Outside', '');
    expect(ungrouped, hasLength(2));
    expect(ungrouped.every((camera) => camera.group.isEmpty), isTrue);
    expect(ungrouped.map((camera) => camera.id), ['a', 'b']);
    expect(ungrouped.first.endpoint, cameras.first.endpoint);
  });
}
