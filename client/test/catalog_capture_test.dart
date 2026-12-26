import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightshift/catalog_cache.dart';
import 'package:nightshift/demo.dart';
import 'package:nightshift/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_fixture.dart';

void main() {
  const fixture = String.fromEnvironment('ECHO_CAPTURE_FIXTURE');
  const output = String.fromEnvironment('ECHO_CAPTURE_OUTPUT');
  const fontFile = String.fromEnvironment('ECHO_CAPTURE_FONT');
  const iconFile = String.fromEnvironment('ECHO_CAPTURE_ICONS');
  const motionOutput = String.fromEnvironment('ECHO_CAPTURE_MOTION');
  testWidgets('Capture phone, landscape and tablet catalog screens',
      skip: fixture.isEmpty ||
          output.isEmpty ||
          fontFile.isEmpty ||
          iconFile.isEmpty, (tester) async {
    final cache = MemoryCatalogCache();
    for (final id in demoSteamAppIds) {
      final root =
          jsonDecode(File('$fixture/$id.json').readAsStringSync()) as Map;
      final data = root['$id']['data'];
      for (final asset in ['portrait', 'landscape']) {
        cache.entries['art-steam-steam-$id-$asset'] = CatalogEntry(
            File('$fixture/$id-$asset').readAsBytesSync(), DateTime.now());
      }
      cache.entries['meta-steam-$id-english'] = CatalogEntry(
          Uint8List.fromList(utf8.encode(jsonEncode(data))), DateTime.now());
    }
    const stream = MethodChannel('nightshift/stream');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(stream, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(stream, null));
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
    final font = File(fontFile).readAsBytesSync();
    await tester.runAsync(() async {
      await (FontLoader('Roboto')
            ..addFont(Future.value(ByteData.sublistView(font))))
          .load();
      await (FontLoader('MaterialIcons')
            ..addFont(Future.value(
                ByteData.sublistView(File(iconFile).readAsBytesSync()))))
          .load();
    });
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final captureKey = GlobalKey();
    tester.view.physicalSize = const Size(430, 900);
    await tester.pumpWidget(RepaintBoundary(
      key: captureKey,
      child: EchoApp(catalog: DemoFixtureCatalog(cache)),
    ));
    Future<void> writeFrame(String path) async {
      await tester.runAsync(() async {
        final render = captureKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        final picture = await render.toImage();
        final bytes =
            (await picture.toByteData(format: ui.ImageByteFormat.png))!;
        await File(path).writeAsBytes(bytes.buffer.asUint8List());
        picture.dispose();
      });
    }

    Future<void> capture(String name) async {
      for (var i = 0; i < 4; i++) {
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
      }
      await tester.pump();
      await writeFrame('$output/$name.png');
    }

    await capture('echo-library-phone');
    await tester.tap(find.widgetWithText(GameCard, 'Cyberpunk 2077'));
    await capture('echo-details-phone');
    tester.view.physicalSize = const Size(880, 420);
    await capture('echo-details-landscape');
    await tester.binding.handlePopRoute();
    tester.view.physicalSize = const Size(1050, 850);
    await capture('echo-library-tablet');
    await tester.tap(find.byTooltip('Settings'));
    await capture('echo-settings-tablet');
    tester.view.physicalSize = const Size(430, 900);
    await capture('echo-settings-phone');

    if (motionOutput.isNotEmpty) {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      var sequence = 0;
      Future<void> frame() async {
        await tester.pump(const Duration(milliseconds: 50));
        await writeFrame(
            '$motionOutput/${(sequence++).toString().padLeft(4, '0')}.png');
      }

      Future<void> frames(int count) async {
        for (var i = 0; i < count; i++) {
          await frame();
        }
      }

      Future<void> scroll(double step) async {
        final gesture = await tester.startGesture(const Offset(223, 670));
        for (var i = 0; i < 8; i++) {
          await gesture.moveBy(Offset(0, step));
          await frame();
        }
        await gesture.up();
        await frames(6);
      }

      await frames(8);
      await scroll(-32);
      await scroll(32);
      await tester.pumpAndSettle();
      final game = find.widgetWithText(GameCard, 'Cyberpunk 2077');
      await tester.ensureVisible(game);
      await tester.tap(game);
      await frames(12);
      final player = find.byKey(const ValueKey('game-player'));
      await tester.tap(find.text('Launch'));
      await frames(85);
      final launchCover = find.byKey(const ValueKey('initial-launch-cover'));
      expect(launchCover, findsNothing);
      await tester.binding.handlePopRoute();
      await frames(18);
      await tester.tapAt(tester.getCenter(player));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('preview-viewport-toggle')));
      await frames(18);
      expect(launchCover, findsNothing);
      await tester.binding.handlePopRoute();
      await frames(18);
      await tester.tap(find.text('Close game'));
      await frames(25);
      expect(find.text('Launch'), findsOneWidget);
    }
  });
}
