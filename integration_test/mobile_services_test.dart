import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new_min/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new_min/ffmpeg_kit_config.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:ipcam/services/desktop.dart';
import 'package:ipcam/services/camera_session.dart';
import 'package:ipcam/services/camera_player.dart';
import 'package:ipcam/services/capture_store.dart';
import 'package:ipcam/models/camera.dart';
import 'package:ipcam/services/local_network.dart';
import 'package:ipcam/services/local_recorder.dart';
import 'package:ipcam/services/discovery.dart';

// Opt in with --dart-define=IPCAM_TEST_URL=rtsp://<private-ip>/test.
// Uses disposable files/keys only, never the user's camera library or settings.
void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;
  const endpoint = String.fromEnvironment('IPCAM_TEST_URL');
  testWidgets(
    'native playback, snapshot, secure storage and finalized recording',
    (tester) async {
      final uri = localCameraUri(endpoint, allowRtsp: true);
      await Desktop.initialize();
      MediaKit.ensureInitialized();
      final player = CameraPlayer();
      final video = VideoController(player);
      final captures = Directory(await Desktop.captureDirectory());
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final png = File('${captures.path}/qa-$stamp.png');
      final clip = File('${captures.path}/qa-$stamp.mkv');
      const storage = FlutterSecureStorage();
      final key = 'ipcam.integration-test.$stamp';
      LocalRecorder? recorder;
      try {
        await storage.write(key: key, value: 'device-local-test').timeout(const Duration(seconds: 10));
        expect(await storage.read(key: key).timeout(const Duration(seconds: 10)), 'device-local-test');
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Video(
                controller: video,
                controls: NoVideoControls,
                wakelock: false,
              ),
            ),
          ),
        );
        final ready = player.stream.width.firstWhere(
          (width) => width != null && width > 0,
        );
        if (player.platform case final NativePlayer native) {
          await native.setProperty('rtsp-transport', 'tcp');
        }
        await player.open(Media(uri.toString()));
        expect(
          await ready.timeout(const Duration(seconds: 25)),
          greaterThan(0),
        );
        await LocalRecorder.snapshot(uri, png.path);
        expect(await png.length(), greaterThan(100));
        expect((await png.readAsBytes()).take(8), [137, 80, 78, 71, 13, 10, 26, 10]);
        final positionBeforeRecording = player.state.position;
        recorder = await LocalRecorder.start(uri, clip.path);
        await Future<void>.delayed(const Duration(seconds: 4));
        await recorder.stop();
        recorder = null;
        expect(await clip.length(), greaterThan(1000));
        expect(
          player.state.position,
          greaterThan(positionBeforeRecording),
          reason: 'Live playback must keep advancing while recording.',
        );
        // Only local output is inspected here; production recording keeps logs off.
        await FFmpegKitConfig.enableLogs();
        final probe = await FFprobeKit.getMediaInformation(clip.path);
        final info = probe.getMediaInformation();
        expect(info, isNotNull);
        expect(double.parse(info!.getDuration()!), greaterThan(2));
        expect(info.getStreams().any((s) => s.getType() == 'video'), isTrue);
      } finally {
        await recorder?.stop();
        await FFmpegKitConfig.disableLogs();
        await player.dispose();
        await storage.delete(key: key);
        for (final file in [png, clip]) {
          if (await file.exists()) await file.delete();
        }
      }
    },
    skip: endpoint.isEmpty,
  );
  testWidgets(
    'background pause finalizes recording and resume reconnects without recording',
    (tester) async {
      MediaKit.ensureInitialized();
      final folder = await Directory(await Desktop.captureDirectory())
          .createTemp('qa-session-');
      final notices = <String>[];
      final session = CameraSession(
        Camera(
          id: 'qa-session',
          name: 'QA synthetic',
          endpoint: endpoint,
          profiles: const [CameraProfile(token: 'direct', name: 'Direct')],
          selectedToken: 'direct',
        ),
        onSeen: (_) {},
        onRediscover: () {},
        onNotice: notices.add,
        captures: CaptureStore(directory: folder),
      );
      Future<void> live() async {
        if (session.isLive) return;
        final ready = Completer<void>();
        void changed() {
          if (session.isLive && !ready.isCompleted) ready.complete();
        }

        session.addListener(changed);
        try {
          await ready.future.timeout(const Duration(seconds: 25));
        } finally {
          session.removeListener(changed);
        }
      }

      try {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Video(
                controller: session.video,
                controls: NoVideoControls,
                wakelock: false,
              ),
            ),
          ),
        );
        await live();
        await session.startRecording();
        expect(
          session.recordingPath,
          isNotNull,
          reason: 'Playback: ${session.error}; notices: $notices',
        );
        final path = session.recordingPath!;
        await Future<void>.delayed(const Duration(seconds: 3));
        await session.setActive(false);
        expect(session.isLive, isFalse);
        expect(session.recording, isFalse);
        expect(await File(path).length(), greaterThan(1000));
        await session.setActive(true);
        await tester.pump();
        await live();
        expect(session.isLive, isTrue);
        expect(session.recording, isFalse);
      } finally {
        await session.close();
        await folder.delete(recursive: true);
      }
    },
    skip: endpoint.isEmpty,
  );
  const expectedCamera = String.fromEnvironment('IPCAM_EXPECTED_CAMERA');
  testWidgets('physical TV discovers the expected ONVIF camera on its LAN', (tester) async {
    await Desktop.initialize();
    final discovery = CameraDiscovery();
    try {
      final cameras = await discovery.scan();
      expect(cameras.any((camera) => camera.endpoint.host == expectedCamera), isTrue,
        reason: 'The expected local camera was not discovered. Check ONVIF and network isolation.');
    } finally {
      discovery.cancel();
    }
  }, skip: expectedCamera.isEmpty);

}
