// Run: IPCAM_SCREENSHOTS=1 flutter test test/readme_screenshots_test.dart
// Renders the real UI with an empty, in-memory camera library.
import 'dart:io';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/main.dart';

Future<void> loadFont(String family, List<File> files) async {
  final loader = FontLoader(family);
  for (final file in files) {
    loader.addFont(file.readAsBytes().then(ByteData.sublistView));
  }
  await loader.load();
}

// Explicitly resolve platform fallback fonts instead of the test engine's Ahem.
InlineSpan resolveFonts(InlineSpan span) {
  if (span is! TextSpan) return span;
  final style = span.style ?? const TextStyle();
  return TextSpan(
    text: span.text,
    style: style.fontFamily == null || style.fontFamily == 'Ahem'
        ? style.copyWith(fontFamily: 'Helvetica Neue')
        : style,
    children: span.children?.map(resolveFonts).toList(),
  );
}

void resolveParagraphs(RenderObject object) {
  if (object is RenderParagraph) object.text = resolveFonts(object.text);
  object.visitChildren(resolveParagraphs);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    final config = File('.dart_tool/package_config.json');
    final packages =
        (jsonDecode(await config.readAsString()) as Map)['packages'] as List;
    final flutter = packages.cast<Map>().firstWhere(
      (p) => p['name'] == 'flutter',
    );
    final root = config.uri.resolve(flutter['rootUri'] as String);
    final sdk = Directory.fromUri(root).parent.parent;
    final fonts = '${sdk.path}/bin/cache/artifacts/material_fonts';
    await loadFont('MaterialIcons', [File('$fonts/MaterialIcons-Regular.otf')]);
    final roboto = [
      File('$fonts/Roboto-Regular.ttf'),
      File('$fonts/Roboto-Medium.ttf'),
      File('$fonts/Roboto-Bold.ttf'),
    ];
    await loadFont('Roboto', roboto);
    final helvetica = File('/System/Library/Fonts/HelveticaNeue.ttc');
    await loadFont(
      'Helvetica Neue',
      await helvetica.exists()
          ? [helvetica]
          : [File('$fonts/Roboto-Regular.ttf'), File('$fonts/Roboto-Bold.ttf')],
    );
  });

  testWidgets('capture README layouts without camera footage or credentials', (
    tester,
  ) async {
    FlutterSecureStorage.setMockInitialValues({});
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(1240, 820);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const root = ValueKey('readme-capture');
    await tester.pumpWidget(
      const RepaintBoundary(key: root, child: IpCamApp()),
    );
    await tester.pumpAndSettle();

    Future<void> capture(String filename) async {
      expect(tester.takeException(), isNull);
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byKey(root),
      );
      resolveParagraphs(boundary);
      await tester.pump();
      await tester.runAsync(() async {
        final image = await boundary.toImage(pixelRatio: 1.5);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        await File('docs/images/$filename')
            .writeAsBytes(data!.buffer.asUint8List());
        image.dispose();
      });
    }

    await capture('desktop.png');
    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    await capture('phone.png');
    tester.view.physicalSize = const Size(560, 1120);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Add by address'));
    await tester.tap(find.text('Add by address'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Camera name'),
      'Front door',
    );
    await tester.pumpAndSettle();
    await capture('camera-setup.png');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 6));
  }, skip: Platform.environment['IPCAM_SCREENSHOTS'] != '1');
}
