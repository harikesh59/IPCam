import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/services/capture_store.dart';

void main() {
  late Directory directory;
  setUp(() async {
    directory = await Directory.systemTemp.createTemp('ipcam-captures-test-');
  });
  tearDown(() => directory.delete(recursive: true));
  test('snapshots cannot escape the capture folder and quota never deletes existing files', () async {
    final store = CaptureStore(directory: directory)..limitBytes = 10;
    final first = await store.snapshot(
      '../../Front door',
      Uint8List.fromList([1, 2, 3, 4, 5, 6]),
    );
    expect(first.parent.path, directory.path);
    await expectLater(
      store.snapshot('Door', Uint8List.fromList([1, 2, 3, 4, 5])),
      throwsA(isA<CaptureException>()),
    );
    expect(await first.readAsBytes(), [1, 2, 3, 4, 5, 6]);
    expect(await store.usage(), 6);
  });
  test(
    'quota counts only captures and does not follow symbolic links',
    () async {
      final store = CaptureStore(directory: directory);
      await File('${directory.path}/unrelated.txt').writeAsString('unrelated');
      await Link('${directory.path}/ipcam-link.png').create('/etc/hosts');
      expect(await store.usage(), 0);
    },
  );
}
