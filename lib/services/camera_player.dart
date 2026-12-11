import 'package:media_kit/media_kit.dart';

class CameraPlayer extends Player {
  CameraPlayer({super.configuration});

  // Android surface attachment seeks automatically, which ends live RTSP feeds.
  // https://github.com/media-kit/media-kit/issues/1445
  @override
  Future<void> seek(Duration duration) async {}
}
