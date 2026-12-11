import '../models/camera.dart';

List<String> cameraGroups(List<Camera> cameras) =>
    cameras
        .map((camera) => camera.group)
        .where((group) => group.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
List<Camera> camerasInGroup(List<Camera> cameras, String? group) =>
    group == null
    ? cameras
    : cameras.where((camera) => camera.group == group).toList();
String canonicalGroup(String input, List<Camera> cameras) {
  final value = input.trim();
  return cameraGroups(cameras)
          .where((group) => group.toLowerCase() == value.toLowerCase())
          .firstOrNull ??
      value;
}

List<Camera> renameGroup(List<Camera> cameras, String oldName, String newName) {
  final name = canonicalGroup(newName, cameras);
  return [
    for (final camera in cameras)
      camera.group == oldName ? camera.copyWith(group: name) : camera,
  ];
}
