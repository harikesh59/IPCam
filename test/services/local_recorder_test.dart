import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/services/local_recorder.dart';

void main() {
  test('camera credentials stay out of recorder process arguments', () {
    final uri = Uri.parse('rtsp://viewer:secret@192.168.1.9:554/live');
    expect(
      recorderArguments('/private/captures/clip.mkv').join(' '),
      isNot(contains('secret')),
    );
    expect(recordingManifest(uri), contains(uri.toString()));
    expect(recordingManifest(uri), contains('option rtsp_transport tcp'));
  });
  test('mobile input stays in process, validates the LAN address and suppresses logs', () {
    final uri = Uri.parse('rtsp://viewer:secret@192.168.1.9/live');
    final args = mobileRecorderArguments(uri, '/private/clip.mkv');
    expect(args[args.indexOf('-i') + 1], uri.toString());
    expect(args[args.indexOf('-loglevel') + 1], 'quiet');
    expect(args, contains('-stats'));
    expect(args[args.indexOf('-c') + 1], 'copy');
    expect(
      () => mobileRecorderArguments(
        Uri.parse('rtsp://8.8.8.8/live'),
        '/private/clip.mkv',
      ),
      throwsFormatException,
    );
  });
  test('native snapshot takes one PNG frame from a validated local stream', () {
    final args = mobileSnapshotArguments(
      Uri.parse('rtsp://192.168.1.9/live'),
      '/private/frame.png',
    );
    expect(args[args.indexOf('-frames:v') + 1], '1');
    expect(args[args.indexOf('-c:v') + 1], 'png');
    expect(
      () => mobileSnapshotArguments(
        Uri.parse('https://192.168.1.9/live'),
        '/private/frame.png',
      ),
      throwsFormatException,
    );
  });
  test('recording rejects non-local input and escapes concat quote syntax', () {
    expect(
      () => recordingManifest(Uri.parse('rtsp://8.8.8.8/live')),
      throwsFormatException,
    );
    final manifest = recordingManifest(
      Uri.parse("rtsp://192.168.1.9/live'camera"),
    );
    expect(manifest, contains(r"'\''"));
    expect(
      manifest.split('\n').where((line) => line.startsWith('file ')),
      hasLength(1),
    );
  });
}
