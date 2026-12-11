import 'dart:io';
import 'dart:typed_data';

import 'desktop.dart';

class CaptureException implements Exception {
  const CaptureException(this.message);
  final String message;
  @override
  String toString() => message;
}

class CaptureStore {
  CaptureStore({this.directory});
  final Directory? directory;
  int limitBytes = 1024 * 1024 * 1024;
  Future<void> _writes = Future<void>.value();
  Future<Directory> folder() async {
    final result = directory ?? Directory(await Desktop.captureDirectory());
    await result.create(recursive: true);
    return result;
  }

  Future<List<File>> files() async {
    final items = await (await folder())
        .list(followLinks: false)
        .where(
          (entry) =>
              entry is File &&
              entry.uri.pathSegments.last.startsWith('ipcam-') &&
              (entry.path.endsWith('.png') || entry.path.endsWith('.mkv')),
        )
        .cast<File>()
        .toList();
    items.sort((a, b) => b.path.compareTo(a.path));
    return items;
  }

  Future<int> usage() async {
    var bytes = 0;
    for (final file in await files()) {
      try {
        bytes += await file.length();
      } on FileSystemException {
        /* A capture may have been moved in Finder. */
      }
    }
    return bytes;
  }

  Future<File> allocate(
    String name,
    String extension, {
    int reserveBytes = 0,
  }) async {
    if (await usage() + reserveBytes >= limitBytes) {
      throw const CaptureException(
        'Capture storage limit reached. Move captures out of the folder or increase the limit.',
      );
    }
    final safe = name.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final stem = safe.substring(0, safe.length.clamp(0, 32));
    final file = File(
      '${(await folder()).path}/ipcam-${DateTime.now().microsecondsSinceEpoch}-$stem.$extension',
    );
    return file.create(exclusive: true);
  }

  Future<File> snapshot(String name, Uint8List bytes) {
    final result = _writes.then((_) async {
      final file = await allocate(name, 'png', reserveBytes: bytes.length);
      try {
        return await file.writeAsBytes(bytes, flush: true);
      } on FileSystemException {
        throw const CaptureException(
          'Could not save the snapshot. Check available disk space.',
        );
      }
    });
    _writes = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }
}
