import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/main.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  testWidgets('empty library renders cleanly on desktop and a narrow window', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1240, 820);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const IpCamApp());
    await tester.pumpAndSettle();
    expect(find.text('A clearer view of your space.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(720, 620);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Add by address'));
    await tester.tap(find.text('Add by address'));
    await tester.pumpAndSettle();
    expect(find.text('Make it your camera'), findsOneWidget);
    await tester.ensureVisible(find.text('Read resolutions'));
    await tester.tap(find.text('Read resolutions'));
    await tester.pumpAndSettle();
    expect(find.text('Give your camera a name.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
