import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightshift/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_fixture.dart';

void main() {
  const fontDir = String.fromEnvironment('ECHO_GOLDEN_FONT_DIR');

  testWidgets(
      'Compact catalogue details preserve the title and action hierarchy',
      skip: fontDir.isEmpty, (tester) async {
    await tester.runAsync(() async {
      final font = FontLoader('Roboto');
      for (final filename in ['Roboto-Regular.ttf', 'Roboto-Bold.ttf']) {
        font.addFont(Future.value(ByteData.sublistView(
            File('$fontDir/$filename').readAsBytesSync())));
      }
      await font.load();
      await (FontLoader('MaterialIcons')
            ..addFont(Future.value(ByteData.sublistView(
                File('$fontDir/MaterialIcons-Regular.otf').readAsBytesSync()))))
          .load();
    });

    const stream = MethodChannel('nightshift/stream');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(stream, (_) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(stream, null));
    SharedPreferences.setMockInitialValues({
      'echo.demo.defaults.resolution': '2160p',
      'echo.demo.defaults.refreshRate': '120 Hz',
      'echo.demo.defaults.bitrate': '150 Mbps',
    });

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(818, 374);
    tester.view.padding = const FakeViewPadding(left: 12, right: 11, top: 24);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetPadding);
    final root = find.byKey(const ValueKey('density-golden'));
    await tester.pumpWidget(RepaintBoundary(
      key: const ValueKey('density-golden'),
      child: EchoApp(catalog: demoCatalogFixture()),
    ));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'DRAGON QUEST');
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('steam-1295510'));
    await Scrollable.ensureVisible(tester.element(tile), alignment: .5);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.text('3840 × 2160 × 120Hz'), findsOneWidget);
    await expectLater(root, matchesGoldenFile('goldens/game-detail-350.png'));

    tester.view.physicalSize = const Size(960, 436);
    tester.view.padding = const FakeViewPadding(left: 12, right: 12, top: 24);
    await tester.pumpAndSettle();
    await expectLater(root, matchesGoldenFile('goldens/game-detail-412.png'));
  });
}
