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
import 'package:nightshift/game_detail_layout.dart';
import 'package:nightshift/main.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_fixture.dart';

void main() {
  const fixture = String.fromEnvironment('ECHO_CAPTURE_FIXTURE');
  const output = String.fromEnvironment('ECHO_CAPTURE_OUTPUT');
  const fontFile = String.fromEnvironment('ECHO_CAPTURE_FONT');
  const iconFile = String.fromEnvironment('ECHO_CAPTURE_ICONS');
  const boldFile = String.fromEnvironment('ECHO_CAPTURE_BOLD');
  const motionOutput = String.fromEnvironment('ECHO_CAPTURE_MOTION');
  const originCapture = bool.fromEnvironment('ECHO_CAPTURE_ORIGIN');
  const materialCapture = bool.fromEnvironment('ECHO_CAPTURE_MATERIAL');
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
    SharedPreferences.setMockInitialValues({
      if (materialCapture)
        'echo.demo.game.steam-1091500.resolution': '1440x1080',
      if (materialCapture)
        'echo.demo.game.steam-1245620.resolution': '2520x1080',
    });
    FlutterSecureStorage.setMockInitialValues({});
    final font = File(fontFile).readAsBytesSync();
    await tester.runAsync(() async {
      await (FontLoader('Roboto')
            ..addFont(Future.value(ByteData.sublistView(font)))
            ..addFont(Future.value(ByteData.sublistView(
                boldFile.isEmpty ? font : File(boldFile).readAsBytesSync()))))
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

    final bounds = <String, Map<String, List<List<double>>>>{};
    void recordBounds(String name) {
      final elements = <String, Finder>{
        for (final key in [
          'library-pane',
          'origin-bubble',
          'game-player',
          'game-detail-info',
          'game-detail-header',
          'game-detail-portrait',
          'game-detail-favourite',
          'game-detail-origin-row',
          'game-launch-button',
          'game-stream-settings',
          'game-back-to-library',
        ])
          key: find.byKey(ValueKey(key)),
        'cards': find.byType(GameCard),
        'fields': find.byType(TextField),
        'bars': find.byType(AppBar),
        'tiles': find.byType(ListTile),
        'buttons': find.byType(FilledButton),
        'sliders': find.byType(Slider),
      };
      bounds[name] = {
        for (final entry in elements.entries)
          entry.key: [
            for (final element in entry.value.evaluate())
              if (element.findRenderObject() case final RenderBox box
                  when box.hasSize)
                [
                  box.localToGlobal(Offset.zero).dx,
                  box.localToGlobal(Offset.zero).dy,
                  box.size.width,
                  box.size.height
                ],
          ],
      };
    }

    Future<void> capture(String name) async {
      for (var i = 0; i < 4; i++) {
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        });
      }
      await tester.pump();
      if (materialCapture) recordBounds(name);
      await writeFrame('$output/$name.png');
    }

    Future<void> settingsFrames(Finder trigger, String name) async {
      await tester.ensureVisible(trigger);
      await tester.pumpAndSettle();
      final anchor = tester.getRect(trigger);
      final panel = find.byKey(const ValueKey('android-settings-panel'));
      await tester.tap(trigger);
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(panel), anchor);
      await tester.pump(const Duration(milliseconds: 100));
      await writeFrame('$output/$name-opening.png');
      await tester.pumpAndSettle();
      final bounds = tester.getRect(panel);
      expect(bounds.left, greaterThan(tester.view.padding.left));
      expect(bounds.top, greaterThan(tester.view.padding.top));
      expect(bounds.right,
          lessThan(tester.view.physicalSize.width - tester.view.padding.right));
      expect(bounds.bottom,
          lessThan(tester.view.physicalSize.height - tester.view.padding.bottom));
      await writeFrame('$output/$name-open.png');
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await writeFrame('$output/$name-closing.png');
      await tester.pump(const Duration(microseconds: 159900));
      expect((tester.getRect(panel).center - anchor.center).distance, lessThan(2));
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    }

    await capture('echo-library-phone');
    if (originCapture) {
      final origin = find.byKey(const ValueKey('origin-transition-clip'));
      final radius = tester.widget<ClipRRect>(origin).borderRadius;
      Future<void> originFrame(String name) async {
        expect(tester.widget<ClipRRect>(origin).borderRadius, radius);
        await writeFrame('$output/origin-$name.png');
      }

      final testPoint = tester.getTopLeft(origin) + const Offset(3, 3);
      final clippedCorner = Offset(testPoint.dx.floorToDouble(), testPoint.dy.floorToDouble());
      Future<int?> cornerPixel() => tester.runAsync(() async {
        final boundary = captureKey.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        final image = await boundary.toImage();
        try {
          final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          return bytes.getUint32(
              (clippedCorner.dy.toInt() * image.width + clippedCorner.dx.toInt()) * 4);
        } finally {
          image.dispose();
        }
      });
      await originFrame('idle');
      final idleCorner = await cornerPixel();
      expect(idleCorner, isNotNull);
      final touch =
          await tester.startGesture(tester.getCenter(find.text('Demo Origin')));
      await tester.pump(const Duration(milliseconds: 35));
      await originFrame('pressed');
      await tester.pump(const Duration(milliseconds: 550));
      await originFrame('held');
      expect(await cornerPixel(), idleCorner);
      await touch.cancel();
      await tester.pump(const Duration(milliseconds: 100));
      await originFrame('cancelled');
      expect(await cornerPixel(), idleCorner);
      await tester.tap(find.text('Demo Origin'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 42));
      await originFrame('expanding');
      await tester.pump(const Duration(milliseconds: 85));
      await originFrame('midpoint');
      await tester.pumpAndSettle();
      await originFrame('expanded');
      await tester.tap(find.byTooltip('Back to library'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 90));
      await originFrame('collapsing');
      await tester.pumpAndSettle();
      tester.view.padding = const FakeViewPadding(top: 24, bottom: 18, left: 7);
      await tester.pumpAndSettle();
      await settingsFrames(find.byTooltip('Settings'), 'settings-global');
    }
    if (materialCapture) {
      final library = find.byKey(const PageStorageKey('android-library'));
      final scroll = tester.widget<CustomScrollView>(library).controller!;
      for (var frame = 0; frame <= 8; frame++) {
        scroll.jumpTo(35.0 * frame);
        await tester.pump(const Duration(milliseconds: 80));
        await writeFrame('$output/echo-origin-scroll-$frame.png');
      }
      await capture('echo-library-scrolled');
      scroll.jumpTo(0);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.widgetWithText(GameCard, 'Cyberpunk 2077'));
    await capture('echo-details-phone');
    if (originCapture) {
      await settingsFrames(find.byKey(const ValueKey('game-stream-settings')),
          'settings-game');
      tester.view.resetPadding();
    }
    tester.view.physicalSize = const Size(880, 420);
    await capture('echo-details-landscape');
    await tester.binding.handlePopRoute();
    tester.view.physicalSize = const Size(1050, 850);
    await capture('echo-library-tablet');
    await tester.tap(find.byTooltip('Settings'));
    await capture('echo-settings-tablet');
    tester.view.physicalSize = const Size(430, 900);
    await capture('echo-settings-phone');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final profiles = <(String, Size, FakeViewPadding, bool)>[
      (
        'unfolded-portrait',
        const Size(800, 849),
        const FakeViewPadding(top: 24, bottom: 20),
        false
      ),
      (
        'unfolded-landscape',
        const Size(980, 800),
        const FakeViewPadding(left: 14, right: 12, top: 24),
        false
      ),
      (
        'phone-320',
        const Size(320, 695),
        const FakeViewPadding(top: 17, bottom: 16),
        false
      ),
      (
        'n6-350',
        const Size(818, 374),
        const FakeViewPadding(left: 12, right: 11, top: 24),
        true
      ),
      (
        'portrait-350',
        const Size(350, 788),
        const FakeViewPadding(top: 24, bottom: 16),
        false
      ),
      (
        'portrait-412',
        const Size(412, 936),
        const FakeViewPadding(top: 24, bottom: 16),
        false
      ),
      (
        'portrait-462',
        const Size(462, 1050),
        const FakeViewPadding(top: 24, bottom: 16),
        false
      ),
      (
        'cover-320',
        const Size(734, 344),
        const FakeViewPadding(left: 12, right: 12, top: 24),
        true
      ),
      (
        'n6-412',
        const Size(960, 436),
        const FakeViewPadding(left: 12, right: 12, top: 24),
        true
      ),
      (
        'n6-462',
        const Size(1076, 486),
        const FakeViewPadding(left: 14, right: 12, top: 24),
        true
      ),
      (
        'narrow-fold-350',
        const Size(758, 374),
        const FakeViewPadding(left: 13, right: 10, top: 24),
        true
      ),
      (
        'phone-360',
        const Size(804, 384),
        const FakeViewPadding(left: 18, right: 6, top: 18, bottom: 6),
        true
      ),
      (
        'phone-384',
        const Size(866, 408),
        const FakeViewPadding(left: 7, right: 6, top: 24),
        true
      ),
      (
        'phone-412',
        const Size(916, 436),
        const FakeViewPadding(left: 14, right: 10, top: 24),
        true
      ),
      (
        'unfolded-520',
        const Size(948, 544),
        const FakeViewPadding(left: 13, right: 11, top: 24),
        true
      ),
      (
        'tablet-800',
        const Size(1090, 824),
        const FakeViewPadding(left: 10, right: 10, top: 24),
        false
      ),
    ];
    const gameIds = [
      1145360,
      814380,
      1245620,
      1091500,
      1295510,
      1999770,
      1593500
    ];
    final findPlayer = find.byKey(const ValueKey('game-player'));
    final titleFinder = find.byKey(const ValueKey('game-detail-title'));
    final rowFinder = find.byKey(const ValueKey('game-stream-settings'));
    final backFinder = find.byKey(const ValueKey('game-back-to-library'));
    final keys = [
      'game-player',
      'game-detail-header',
      'game-detail-portrait',
      'game-detail-origin-row',
      'game-launch-button',
      'game-stream-settings',
      'game-back-to-library',
    ];
    List<Rect> geometry() => [
          for (final key in keys) tester.getRect(find.byKey(ValueKey(key))),
        ];
    final results = <Map<String, Object>>[];
    addTearDown(tester.view.resetPadding);
    for (final (name, size, insets, sideBySide) in profiles) {
      tester.view.physicalSize = size;
      tester.view.padding = insets;
      List<Rect>? expected;
      double? titleSize;
      for (final id in gameIds) {
        await tester.enterText(
            find.byType(TextField).first,
            switch (id) {
              1295510 => 'DRAGON QUEST',
              1999770 => 'Atelier Ryza',
              814380 => 'Sekiro',
              _ => steamFixtureTitles[id]!,
            });
        await tester.pumpAndSettle();
        final tile = find.byKey(ValueKey('steam-$id'));
        await Scrollable.ensureVisible(tester.element(tile), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$name / $id');
        final paragraph = tester.renderObject<RenderParagraph>(titleFinder);
        expect(paragraph.didExceedMaxLines, isFalse, reason: '$name / $id');
        final player = tester.getRect(findPlayer);
        expect(player.size.aspectRatio, closeTo(16 / 9, .001));
        if (name == 'n6-462') {
          final safeHeight = size.height - insets.top - insets.bottom;
          expect(player.height, closeTo(safeHeight, .01));
          expect(player.right, closeTo(insets.left + safeHeight * 16 / 9, .01));
        }
        final current = geometry();
        final fontSize = tester.widget<Text>(titleFinder).style!.fontSize!;
        expect(current, expected ??= current, reason: '$name / $id');
        expect(fontSize, titleSize ??= fontSize);
        expect(current[2].size.aspectRatio, closeTo(2 / 3, .001));
        final info =
            tester.getRect(find.byKey(const ValueKey('game-detail-info')));
        if (name == 'n6-350' || name == 'narrow-fold-350') {
          expect(info.width, greaterThan(270));
          expect(current[2].width, greaterThan(60));
        }
        if (id == 1593500) {
          final credits = find.byKey(const ValueKey('game-detail-credits'));
          expect(tester.widget<Text>(credits).data,
              'Santa Monica Studio · Jetpack Interactive\u00a0·\u00a02022');
          expect(
              tester.renderObject<RenderParagraph>(credits).didExceedMaxLines,
              isFalse,
              reason: name);
          if (name == 'n6-350' || name == 'portrait-350') {
            await capture('echo-$name-god-of-war');
          }
        }
        // The footer is centered in the same column as the settings card.
        expect(current[6].center.dx, closeTo(current[5].center.dx, .01));
        final favouriteButton =
            find.byKey(const ValueKey('game-detail-favourite'));
        final favourite = tester.getRect(favouriteButton);
        expect(favourite, current[2]);
        final heart = tester.getCenter(
            find.descendant(of: favouriteButton, matching: find.byType(Icon)));
        expect((heart - (current[2].topRight + const Offset(-15, 15))).distance,
            lessThan(.01),
            reason: '$name / $id');
        expect(
            find.descendant(
                of: find.byKey(const ValueKey('game-detail-info')),
                matching: find.byType(Divider)),
            findsNothing);
        if (size.width < size.height) {
          expect(current[2].width, lessThanOrEqualTo(65));
          expect(
              tester.getRect(titleFinder).left, greaterThan(current[2].right));
        }
        if (sideBySide) {
          expect(current[6].left, greaterThanOrEqualTo(player.right));
          expect(current[5].bottom, lessThanOrEqualTo(current[6].top));
          if (size.height - insets.top - insets.bottom <= 462) {
            expect(current[6].top - current[5].bottom, lessThan(32));
          }
        }
        for (final text in find
            .descendant(of: rowFinder, matching: find.byType(Text))
            .evaluate()) {
          expect(text.findRenderObject(), isA<RenderParagraph>());
          expect(
              (text.findRenderObject()! as RenderParagraph).didExceedMaxLines,
              isFalse);
        }
        if (id == 1295510) {
          await capture('echo-$name');
          final usable = Size(size.width - insets.left - insets.right,
              size.height - insets.top - insets.bottom);
          final context = tester.element(titleFinder);
          final candidates = <String, Map<String, Object>>{};
          final selected = GameDetailLayout.solve(
              usable,
              MediaQuery.textScalerOf(context),
              Directionality.of(context),
              Theme.of(context).textTheme.bodyMedium!,
              onCandidate: (type, layout) {
            final valid = !layout.scroll &&
                layout.info.width >= layout.metrics.minimumWidth;
            candidates[type] = {
              'width': layout.player.width,
              'height': layout.player.height,
              'area': layout.player.width * layout.player.height,
              'valid': valid,
              if (!valid)
                'constraint':
                    layout.scroll ? 'requires scrolling' : 'information width',
            };
          });
          final selectedMode = selected.settingsColumnWidth != null
              ? 'two-column'
              : selected.info.left >= selected.player.right - .01
                  ? 'side-by-side'
                  : 'stacked';
          if (selected.settingsColumnWidth != null) {
            final launch = find.byKey(const ValueKey('game-launch-button'));
            Rect face(Finder button) => tester.getRect(
                find.descendant(of: button, matching: find.byType(ClipRRect)));
            final primary = face(launch);
            final secondary = tester.getRect(find.descendant(
                of: backFinder, matching: find.byType(Material)).first);
            expect(primary.top, closeTo(secondary.top, .01));
            expect(primary.height, closeTo(secondary.height, .01));
            expect(secondary.width, lessThan(current[5].width));
            expect(secondary.top - current[5].bottom, closeTo(8, .01));
          }
          expect(player.width, closeTo(selected.player.width, .01));
          expect(player.height, closeTo(selected.player.height, .01));
          if (usable.longestSide / usable.shortestSide <= 1.5) {
            for (final candidate
                in candidates.values.where((item) => item['valid'] == true)) {
              expect(
                  (candidate['area']! as double) - player.width * player.height,
                  lessThanOrEqualTo(1.01));
            }
          }
          results.add({
            'profile': name,
            'usableWidth': size.width - insets.left - insets.right,
            'usableHeight': size.height - insets.top - insets.bottom,
            'panelWidth': tester
                .getSize(find.byKey(const ValueKey('game-detail-info')))
                .width,
            'playerWidth': player.width,
            'playerHeight': player.height,
            'titleSp': fontSize,
            'portraitWidth': current[2].width,
            'portraitHeight': current[2].height,
            'selected': selectedMode,
            'candidates': candidates,
          });
        }
        if (name == 'portrait-350' && id == 814380) {
          await capture('echo-portrait-350-sekiro');
        }
        if (name == 'n6-412' && id == 1999770) {
          await tester.tap(find.byKey(const ValueKey('game-detail-favourite')));
          await capture('echo-n6-412-atelier');
        }
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(backFinder, findsNothing);
      }
    }
    File('$output/calibration.json')
        .writeAsStringSync(const JsonEncoder.withIndent('  ').convert(results));
    tester.view.resetPadding();
    if (materialCapture) {
      Future<void> step(int count, Duration delta) async {
        for (var i = 0; i < count; i++) {
          await tester.pump(delta);
        }
      }

      tester.view.physicalSize = const Size(880, 420);
      for (final (id, name) in [
        (1091500, 'pillarbox'),
        (1245620, 'letterbox')
      ]) {
        await tester.enterText(
            find.byType(TextField).first, steamFixtureTitles[id]!);
        await tester.pumpAndSettle();
        final tile = find.byKey(ValueKey('steam-$id'));
        await Scrollable.ensureVisible(tester.element(tile), alignment: .5);
        await tester.pumpAndSettle();
        await tester.tap(tile);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Launch'));
        await step(90, const Duration(milliseconds: 50));
        expect(
            find.byKey(const ValueKey('initial-launch-cover')), findsNothing);
        if (id == 1091500) {
          recordBounds('echo-demo-fullscreen');
          await writeFrame('$output/echo-demo-fullscreen.png');
        }
        await tester.binding.handlePopRoute();
        await step(30, const Duration(milliseconds: 50));
        recordBounds('echo-demo-$name');
        await writeFrame('$output/echo-demo-$name.png');
        if (id == 1091500) {
          for (var frame = 0; frame < 12; frame++) {
            await step(1, const Duration(milliseconds: 200));
            await writeFrame(
                '$output/echo-demo-motion-${frame.toString().padLeft(2, '0')}.png');
          }
        }
        await tester.tap(find.text('Back to Library'));
        await step(20, const Duration(milliseconds: 50));
        if (id == 1091500) {
          recordBounds('echo-library-active');
          await writeFrame('$output/echo-library-active.png');
        }
        await tester
            .tap(find.byTooltip('Open ${steamFixtureTitles[id]} details'));
        await step(20, const Duration(milliseconds: 50));
        await tester.tap(find.text('Close game'));
        await step(20, const Duration(milliseconds: 50));
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      File('$output/bounds.json').writeAsStringSync(jsonEncode(bounds));
    }
    if (motionOutput.isNotEmpty) {
      tester.view.physicalSize = const Size(430, 900);
      await tester.enterText(find.byType(TextField).first, '');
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
