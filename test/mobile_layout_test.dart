import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ipcam/main.dart';
import 'package:ipcam/services/desktop.dart';
import 'package:ipcam/services/discovery.dart';
import 'package:ipcam/ui/discovery_dialog.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  for (final size in [
    const Size(360, 640),
    const Size(640, 360),
    const Size(960, 540),
  ]) {
    testWidgets('home and camera editor fit $size including a keyboard', (
      tester,
    ) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const IpCamApp());
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.text('Add by address'));
      await tester.tap(find.text('Add by address'));
      await tester.pumpAndSettle();
      expect(find.text('Make it your camera'), findsOneWidget);
      expect(tester.takeException(), isNull);
      tester.view.viewInsets = FakeViewPadding(
        bottom: size.height > 400 ? 260 : 130,
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Close settings'));
      await tester.pumpAndSettle();
      expect(find.text('Make it your camera'), findsNothing);
      tester.view.resetViewInsets();
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    });
  }

  testWidgets(
    'discovery actions fit a narrow phone and can be reached by remote',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: DiscoveryDialog(discoveryFactory: _EmptyDiscovery.new),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Add by address'), findsOneWidget);
      expect(find.text('Scan again'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TV directional keys and Select can open an action without touch',
    (tester) async {
      Desktop.isTV = true;
      addTearDown(() => Desktop.isTV = false);
      tester.view.physicalSize = const Size(960, 540);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(Desktop.channel, (call) async => null);
      addTearDown(
        () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(Desktop.channel, null),
      );
      await tester.pumpWidget(const IpCamApp());
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.select);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(find.text('Local captures'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(AlertDialog), findsNothing);
    },
  );
}

class _EmptyDiscovery extends CameraDiscovery {
  @override
  Future<List<DiscoveredCamera>> scan({
    Duration duration = const Duration(seconds: 5),
    void Function(DiscoveredCamera)? onFound,
  }) async => [];
}
