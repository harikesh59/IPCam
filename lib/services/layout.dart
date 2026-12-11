import '../models/camera.dart';

List<Camera> moveCamera(List<Camera> cameras, String source, String target) {
  final result = cameras.toList();
  final from = result.indexWhere((camera) => camera.id == source);
  final to = result.indexWhere((camera) => camera.id == target);
  if (from < 0 || to < 0 || from == to) return result;
  result.insert(to, result.removeAt(from));
  return result;
}
