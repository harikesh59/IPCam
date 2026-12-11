import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/services/local_recorder.dart';

void main() {
  test(
    'bundled recorder creates a playable local MKV and finalizes on stop',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'ipcam-recording-integration-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final file = File('${directory.path}/clip.mkv');
      await file.create(exclusive: true);
      final recorder = await LocalRecorder.start(
        Uri.parse('rtsp://127.0.0.1:8554/test'),
        file.path,
        executable: '${Directory.current.path}/macos/recorder/ipcam-recorder',
      );
      addTearDown(recorder.stop);
      await Future<void>.delayed(const Duration(seconds: 4));
      await recorder.stop();
      final result = await Process.run('/opt/homebrew/bin/ffprobe', [
        '-v',
        'error',
        '-show_entries',
        'stream=codec_name,width,height',
        '-show_entries',
        'format=duration',
        '-of',
        'json',
        file.path,
      ]);
      expect(result.exitCode, 0, reason: result.stderr.toString());
      final data = jsonDecode(result.stdout as String) as Map<String, dynamic>;
      expect((data['streams'] as List).first['width'], 640);
      expect(
        double.parse(data['format']['duration'] as String),
        greaterThan(2),
      );
    },
    skip: Platform.environment['IPCAM_RECORDING_TEST'] != '1',
    timeout: const Timeout(Duration(seconds: 30)),
  );
}
