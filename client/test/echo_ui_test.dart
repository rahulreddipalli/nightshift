import 'catalog_fixture.dart';
// ignore: deprecated_member_use
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:nightshift/main.dart';
import 'package:nightshift/artwork.dart';
import 'package:nightshift/demo_session.dart';
import 'package:nightshift/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const stream = MethodChannel('nightshift/stream');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  setUp(() {
    SharedPreferences.setMockInitialValues({'echo.demo.defaults.resolution': '1440p'});
    messenger.setMockMethodCallHandler(stream, (call) async => null);
  });
  tearDown(() => messenger.setMockMethodCallHandler(stream, null));

  testWidgets('Echo supports offline testing without Origin', (tester) async {
    // Simulate fresh secure storage for native widget tests.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.flutter_secure_storage'),
      (call) async => null,
    );
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.text('Cyberpunk 2077'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Hollow');
    await tester.pump();
    expect(find.text('Hollow Knight'), findsOneWidget);
    expect(find.text('Cyberpunk 2077'), findsNothing);
  });
  Future<void> finishGamePageMotion(WidgetTester tester) async {
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await tester.pump();
  }

  final launchCover = find.byKey(const ValueKey('initial-launch-cover'));

  Future<void> finishInitialLaunch(WidgetTester tester) async {
    await tester.pump();
    for (var i = 0; i < 40 && launchCover.evaluate().isNotEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(launchCover, findsNothing);
  }

  for (final (id, query, width, height, viewport) in [
    (1295510, 'DRAGON QUEST', 1440, 1080, const Size(936, 412)),
    (1999770, 'Atelier Ryza', 1920, 1200, const Size(936, 412)),
    (1295510, 'DRAGON QUEST', 1920, 1080, const Size(936, 412)),
    (1999770, 'Atelier Ryza', 2520, 1080, const Size(936, 412)),
    (1295510, 'DRAGON QUEST', 1440, 1080, const Size(1040, 800)),
  ]) {
    testWidgets('Demo $id keeps its panel geometry with ${width}x$height gameplay at $viewport', (tester) async {
      SharedPreferences.setMockInitialValues({'echo.demo.game.steam-$id.resolution': '${width}x$height'});
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = viewport;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, query);
      await tester.pumpAndSettle();
      final tile = find.byKey(ValueKey('steam-$id'));
      await Scrollable.ensureVisible(tester.element(tile), alignment: .5);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
      final player = find.byKey(const ValueKey('game-player'));
      final launch = find.byKey(const ValueKey('game-launch-button'));
      final settings = find.byKey(const ValueKey('game-stream-settings'));
      final back = find.byKey(const ValueKey('game-back-to-library'));
      final targets = [player, launch, settings, back];
      final positions = [for (final target in targets) tester.getRect(target)];
      if (viewport.width == 1040) {
        expect(tester.widget<TextButton>(back), isA<TextButton>());
        expect(positions[1].bottom, positions[3].bottom);
      }
      expect(positions.first.size.aspectRatio, closeTo(16 / 9, .001));
      expect(find.text('$width × $height × 60Hz'), findsOneWidget);
      await tester.tap(launch);
      await tester.pump();
      for (var step = 0; step < 6; step++) {
        await tester.pump(const Duration(milliseconds: 750));
      }
      await finishInitialLaunch(tester);
      final spill = find.byKey(const ValueKey('ambient-spill'));
      expect(spill, findsNothing);
      final scene = find.byType(DemoScene);
      final session = tester.element(scene);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(InlineGamePlayer.transitionDuration);
      await tester.pump(const Duration(milliseconds: 500));
      expect(spill, findsOneWidget);
      expect([for (final target in targets) tester.getRect(target)], positions);
      final video = tester.getRect(scene);
      expect(video.size.aspectRatio, closeTo(width / height, .002));
      expect((video.center - positions.first.center).distance, lessThan(.01));
      expect(positions.first.inflate(.01).intersect(video), video);
      final controls = find.byKey(const ValueKey('preview-viewport-toggle'));
      await tester.tapAt(video.center);
      await tester.pump();
      await tester.tap(controls);
      await tester.pump();
      await tester.pump(InlineGamePlayer.transitionDuration);
      expect(tester.element(scene), same(session));
      expect(spill, findsNothing);
      expect(launchCover, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(InlineGamePlayer.transitionDuration);
      await tester.tap(launch);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Launch'), findsOneWidget);
      expect(scene, findsNothing);
      expect(tester.getRect(player), positions.first);
    });
  }

  testWidgets('Launch stays inline until ready and Back preserves the session', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const channel = MethodChannel('nightshift/stream');
    final immersive = <bool>[];
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setPlayerFullscreen') {
        immersive.add(call.arguments['fullscreen'] as bool);
      }
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GameCard).first);
    await tester.pumpAndSettle();
    final page = find.byType(InlineGamePlayer);
    final player = find.byKey(const ValueKey('game-player'));
    final button = find.byKey(const ValueKey('game-launch-button'));
    final originalPage = tester.element(page);
    final route = ModalRoute.of(originalPage);
    final inline = tester.getRect(player);
    final buttonSize = tester.getSize(button);
    expect(find.descendant(of: page, matching: find.text('Favourite')), findsNothing);
    expect(find.text('2560 × 1440 × 60Hz'), findsOneWidget);
    await tester.tap(find.text('Edit game settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Resolution'));
    await tester.pumpAndSettle();
    final lastStop = find.byKey(const ValueKey('resolution-dot-6'));
    await tester.ensureVisible(lastStop);
    await tester.tapAt(tester.getCenter(lastStop));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('3840 × 2160 × 60Hz'), findsOneWidget);
    await tester.tap(find.text('Launch'));
    await tester.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.descendant(of: player, matching: find.byType(GameArtwork)), findsOneWidget);
    expect(find.descendant(of: player, matching: find.byType(DemoScene)), findsNothing);
    expect(tester.getSize(button), buttonSize);
    expect(tester.getTopLeft(button).dy, greaterThanOrEqualTo(inline.bottom));
    expect(tester.getRect(player), inline);
    expect(find.descendant(of: player, matching: find.text('Connecting…')), findsNothing);
    expect(find.descendant(of: button, matching: find.byType(LinearProgressIndicator)), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    expect(find.text('Loading stream…'), findsOneWidget);
    expect(tester.getSize(button), buttonSize);
    expect(tester.getRect(player), inline);
    expect(find.byType(DemoScene), findsNothing);
    expect(immersive, isEmpty);
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.getRect(launchCover), inline);
    expect(tester.widget<ColoredBox>(launchCover).color.a, closeTo(.5, .02));
    expect(tester.getRect(player), inline);
    expect(immersive, isEmpty);
    expect(find.byType(DemoScene), findsNothing);
    await tester.pump(const Duration(milliseconds: 251));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    final growingCover = tester.getRect(launchCover);
    expect(growingCover.height, greaterThan(inline.height));
    expect(growingCover.height, lessThan(900));
    expect(tester.widget<ColoredBox>(launchCover).color, Colors.black);
    expect(tester.getRect(player), inline);
    expect(immersive, isEmpty);
    await tester.pump(const Duration(milliseconds: 201));
    await tester.pump();
    await tester.pump();
    expect(tester.getRect(launchCover), const Rect.fromLTWH(0, 0, 430, 900));
    expect(immersive, [true]);
    expect(find.byType(DemoScene), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 501));
    await tester.pump();
    expect(launchCover, findsNothing);
    expect(tester.getRect(player), const Rect.fromLTWH(0, 0, 430, 900));
    expect(tester.element(page), same(originalPage));
    expect(ModalRoute.of(tester.element(page)), same(route));
    expect(find.descendant(of: player, matching: find.byKey(const ValueKey('preview-viewport-toggle'))), findsOneWidget);
    expect(find.byTooltip('Minimize'), findsNothing);
    final libraryBack = find.byKey(const ValueKey('game-back-to-library'));
    expect(libraryBack, findsNothing);
    expect(immersive, [true]);

    final scene = find.byType(DemoScene);
    final sceneElement = tester.element(scene);
    final motion = tester.widget<DemoScene>(scene).motion;
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(InlineGamePlayer.transitionDuration);
    expect(tester.getRect(player), inline);
    expect(tester.element(scene), same(sceneElement));
    expect(tester.element(page), same(originalPage));
    expect(tester.getSize(button), buttonSize);
    expect(find.text('Close game'), findsOneWidget);
    expect(immersive, [true, false]);

    expect(find.byTooltip('Demo session controls'), findsNothing);
    expect(libraryBack.hitTestable(), findsOneWidget);

    Future<void> simulateInOrigin(String action) async {
      await tester.tap(libraryBack);
      await finishGamePageMotion(tester);
      await tester.tap(find.text('Demo Origin'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      await tester.ensureVisible(find.text(action));
      await tester.tap(find.text(action));
      await tester.pump();
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 320));
      await tester.tap(find.byTooltip('Open Cyberpunk 2077 details'));
      await finishGamePageMotion(tester);
    }

    await simulateInOrigin('Simulate disconnect');
    expect(find.text('Connection interrupted'), findsOneWidget);
    expect(find.descendant(of: player, matching: find.text('Reconnect')), findsNothing);
    await tester.tap(find.text('Reconnect'));
    await tester.pump();
    expect(find.text('Connection interrupted'), findsNothing);
    expect(tester.widget<DemoScene>(scene).motion, same(motion));

    final progress = motion.value;
    await tester.binding.handlePopRoute();
    await finishGamePageMotion(tester);
    expect(page, findsNothing);
    expect(scene, findsNothing);
    expect(motion.value, isNot(progress));
    await tester.tap(find.byType(GameCard).at(1));
    await finishGamePageMotion(tester);
    await tester.tap(find.text('Launch'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Close and launch'), findsOneWidget);
    expect(find.text('Close Cyberpunk 2077?'), findsOneWidget);
    expect(find.text('Cyberpunk 2077 will close before ELDEN RING launches. Any unsaved progress may be lost.'), findsOneWidget);
    expect(find.textContaining('Steam app'), findsNothing);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.binding.handlePopRoute();
    await finishGamePageMotion(tester);
    final runningCard = find.byKey(const ValueKey('origin-bubble'));
    expect(find.descendant(of: runningCard, matching: find.text('Running Cyberpunk 2077')), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    expect(find.descendant(of: runningCard, matching: find.text('Close game')), findsNothing);
    final portrait = find.byTooltip('Open Cyberpunk 2077 details');
    final resumeButton = find.ancestor(
      of: find.text('Resume'),
      matching: find.byWidgetPredicate((widget) => widget is TextButton),
    ).first;
    void expectOriginAlignment(Finder resume) {
      final center = tester.getCenter(runningCard).dy;
      final portraitCenter = tester.getCenter(portrait).dy;
      final resumeCenter = tester.getCenter(resume).dy;
      expect(portraitCenter, closeTo(center, .5));
      expect(resumeCenter, closeTo(center, .5));
      expect(portraitCenter, closeTo(resumeCenter, .1));
    }

    expectOriginAlignment(resumeButton);
    final phoneBounds = tester.getRect(runningCard);
    expect(phoneBounds, const Rect.fromLTWH(20, 818, 390, 72));
    tester.view.physicalSize = const Size(1024, 700);
    await tester.pump();
    expect(tester.getRect(runningCard), const Rect.fromLTWH(544, 618, 460, 72));
    expectOriginAlignment(resumeButton);
    tester.view.physicalSize = const Size(320, 760);
    tester.platformDispatcher.textScaleFactorTestValue = 1.8;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pump();
    expectOriginAlignment(find.byTooltip('Resume'));
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.view.physicalSize = const Size(430, 900);
    await tester.pump();
    await tester.tap(portrait);
    await finishGamePageMotion(tester);
    expect(tester.getRect(player), inline);
    expect(tester.widget<DemoScene>(scene).motion, same(motion));

    await tester.binding.handlePopRoute();
    await finishGamePageMotion(tester);
    await tester.tap(find.text('Resume'));
    await tester.pump();
    await tester.pump(InlineGamePlayer.transitionDuration);
    expect(tester.getRect(player), const Rect.fromLTWH(0, 0, 430, 900));
    expect(launchCover, findsNothing);
    expect(tester.widget<DemoScene>(scene).motion, same(motion));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(InlineGamePlayer.transitionDuration);
    expect(tester.getRect(player), inline);

    await tester.tapAt(tester.getCenter(player));
    await tester.pump();
    expect(tester.widget<InlineGamePlayer>(find.byType(InlineGamePlayer)).fullscreen, isFalse);
    await tester.tap(find.byKey(const ValueKey('preview-viewport-toggle')));
    await tester.pump();
    await tester.pump(InlineGamePlayer.transitionDuration);
    expect(tester.getRect(player), const Rect.fromLTWH(0, 0, 430, 900));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(InlineGamePlayer.transitionDuration);
    expect(immersive, [true, false, true, false, true, false]);

    await simulateInOrigin('Simulate close failure');
    await tester.tap(find.text('Close game'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    expect(find.text('Could not confirm the game closed. Try again.'), findsOneWidget);
    expect(scene, findsOneWidget);
    await tester.tap(find.text('Close game'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pumpAndSettle();
    expect(scene, findsNothing);
    expect(tester.getRect(player), inline);
    expect(find.text('Launch'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await finishGamePageMotion(tester);
    expect(find.textContaining('Running '), findsNothing);
    expect(find.text('Resume'), findsNothing);
    expect(tester.getRect(runningCard), phoneBounds);
    tester.view.physicalSize = const Size(1024, 700);
    await tester.pumpAndSettle();
    expect(tester.getRect(runningCard), const Rect.fromLTWH(664, 618, 340, 72));
  });

  testWidgets('Detail page keeps credits and omits storefront metadata', (tester) async {
    tester.view.physicalSize = const Size(380, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const description = 'Explore the city and choose your own path.';
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture(
      firstGameMetadata: {
        'short_description': description,
        'detailed_description': 'Long storefront text',
        'developers': ['Studio'],
        'release_date': {'date': 'December 2020'},
        'genres': [{'description': 'RPG'}],
        'controller_support': 'full',
      },
    )));
    await tester.pumpAndSettle();
    final game = find.byKey(const ValueKey('steam-1091500'));
    await tester.ensureVisible(game);
    await tester.pumpAndSettle();
    await tester.tap(game);
    await tester.pumpAndSettle();

    final player = find.byKey(const ValueKey('game-player'));
    final metadata = find.text(description);
    final bounds = tester.getRect(player);
    expect(bounds.size.aspectRatio, closeTo(16 / 9, .001));
    expect(find.text('Studio\u00a0·\u00a02020'), findsOneWidget);
    expect(find.text('About this game'), findsNothing);
    expect(find.text('Long storefront text'), findsNothing);
    expect(metadata, findsNothing);
    expect(find.textContaining('controller support'), findsNothing);
    expect(find.text('Edit game settings'), findsOneWidget);
    expect(tester.getRect(player), bounds);
  });

  testWidgets('Game details use a stable portrait layout and pinned navigation', (tester) async {
    tester.view.physicalSize = const Size(430, 840);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    final search = find.byType(TextField);
    final portrait = find.byKey(const ValueKey('game-detail-portrait'));
    final origin = find.byKey(const ValueKey('game-detail-origin-row'));
    final settings = find.text('Edit game settings');
    final back = find.byKey(const ValueKey('game-back-to-library'));

    Future<void> openGame(String title, String id) async {
      await tester.enterText(search, title);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('steam-$id')));
      await tester.pumpAndSettle();
      expect(tester.getSize(portrait).aspectRatio, closeTo(2 / 3, .001));
      expect(tester.widget<Text>(find.byKey(const ValueKey('game-detail-title'))).maxLines, 3);
      expect(find.descendant(of: origin, matching: find.byTooltip('Add favourite')), findsNothing);
      final favourite = find.byKey(const ValueKey('game-detail-favourite'));
      expect(tester.getRect(favourite), tester.getRect(portrait));
      expect((tester.getTopRight(favourite) - tester.getTopRight(portrait)).distance, lessThan(.01));
      expect(tester.getSize(portrait).width, lessThan(66));
    }

    await openGame('Hades', '1145360');
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, 'Hades');
    await openGame('Sekiro', '814380');

    tester.view.physicalSize = const Size(860, 360);
    await tester.pumpAndSettle();
    final hero = tester.getRect(find.byKey(const ValueKey('game-player')));
    expect(hero.size.aspectRatio, closeTo(16 / 9, .001));
    expect(hero.width, greaterThanOrEqualTo(430));
    expect(tester.getSize(portrait).aspectRatio, closeTo(2 / 3, .001));
    final footer = tester.getRect(back);
    expect(footer.left, greaterThan(hero.right));
    expect(footer.bottom, greaterThan(340));
    await tester.ensureVisible(settings);
    await tester.pumpAndSettle();
    expect(tester.getRect(back), footer);
    expect(back.hitTestable(), findsOneWidget);
    tester.view.padding = const FakeViewPadding(left: 24, right: 12, top: 8, bottom: 16);
    addTearDown(tester.view.resetPadding);
    await tester.pumpAndSettle();
    expect(tester.getRect(back).bottom, lessThanOrEqualTo(344));
    expect(tester.getRect(find.byKey(const ValueKey('game-player'))).left, greaterThanOrEqualTo(24));

    await tester.tap(back);
    await tester.pumpAndSettle();
    tester.view.resetPadding();
    tester.view.physicalSize = const Size(430, 840);
    await tester.pumpAndSettle();
    await tester.enterText(search, '');
    await tester.pumpAndSettle();
    final library = find.byKey(const PageStorageKey('android-library'));
    final scroll = tester.widget<CustomScrollView>(library).controller!;
    scroll.jumpTo(scroll.position.maxScrollExtent);
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('steam-1145360'));
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    final savedOffset = scroll.offset;
    expect(savedOffset, greaterThan(0));
    await tester.tap(card);
    await tester.pumpAndSettle();
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(scroll.offset, savedOffset);
  });

  testWidgets('Desktop detail sheet keeps Back to Library visible on resize', (tester) async {
    tester.view.physicalSize = const Size(1000, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    final game = find.byKey(const ValueKey('steam-1091500'));
    await tester.ensureVisible(game);
    await tester.tap(game);
    await tester.pumpAndSettle();

    final back = find.byKey(const ValueKey('game-back-to-library'));
    expect(back.hitTestable(), findsOneWidget);
    tester.view.physicalSize = const Size(520, 380);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(back.hitTestable(), findsOneWidget);
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(back, findsNothing);
    expect(game, findsOneWidget);
  }, variant: const TargetPlatformVariant({TargetPlatform.windows}));

  testWidgets('Inline player obeys the stacked and side-by-side limits without cropping', (tester) async {
    final player = find.byKey(const ValueKey('game-player'));
    final video = find.byKey(const ValueKey('video'));
    final details = find.text('Game details');
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    for (final (size, format, sideBySide) in [
      (const Size(1160, 1164), const StreamFormat(3840, 2160, 60, 80), false),
      (const Size(430, 900), const StreamFormat(1600, 1200, 60, 25), false),
      (const Size(820, 300), const StreamFormat(3440, 1440, 60, 50), true),
      (const Size(820, 300), const StreamFormat(1080, 2160, 60, 50), true),
      (const Size(500, 500), const StreamFormat(1080, 2160, 60, 50), false),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      Future<void> showPlayer(bool fullscreen) => tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: InlineGamePlayer(
          aspectRatio: format.aspectRatio,
          fullscreen: fullscreen,
          video: const SizedBox.expand(key: ValueKey('video')),
          details: const SizedBox(height: 140,
            child: Align(alignment: Alignment.topLeft, child: Text('Game details'))),
        ),
      ));

      await showPlayer(false);
      await tester.pumpAndSettle();
      final inline = tester.getRect(player);
      final label = tester.getRect(details);
      if (sideBySide) {
        expect(inline.width, closeTo(size.width * .7, .001));
        expect(label.left, greaterThanOrEqualTo(inline.right));
      } else {
        expect(inline.width, size.width);
        expect(inline.height, lessThanOrEqualTo(size.height * .7 + .001));
        expect(label.top, greaterThanOrEqualTo(inline.bottom));
      }
      final inlineVideo = tester.getRect(video);
      expect(inlineVideo.width / inlineVideo.height, closeTo(format.aspectRatio, .001));
      expect(inlineVideo.width, lessThanOrEqualTo(inline.width + .001));
      expect(inlineVideo.height, lessThanOrEqualTo(inline.height + .001));
      if (size.width == 1160) expect(inlineVideo.width, closeTo(size.width, .001));
      await showPlayer(true);
      await tester.pump(const Duration(milliseconds: 160));
      expect(tester.getRect(details), label);
      await tester.pumpAndSettle();
      expect(tester.getRect(player), Offset.zero & size);
      final fullscreenVideo = tester.getRect(video);
      expect(fullscreenVideo.width / fullscreenVideo.height, closeTo(format.aspectRatio, .001));
      expect(fullscreenVideo.width, lessThanOrEqualTo(size.width));
      expect(fullscreenVideo.height, lessThanOrEqualTo(size.height));
    }
  });

  testWidgets('Game controls stay visible through rotation and launch', (tester) async {
    tester.view.physicalSize = const Size(430, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GameCard).first);
    await tester.pumpAndSettle();
    final page = find.byType(InlineGamePlayer);
    final footer = find.byKey(const ValueKey('game-back-to-library'));
    final controls = [
      find.descendant(of: page, matching: find.text('Cyberpunk 2077')),
      find.text('2560 × 1440 × 60Hz'),
      find.byKey(const ValueKey('game-launch-button')),
      find.text('Edit game settings'),
    ];

    Future<void> expectReachable() async {
      for (final control in controls) {
        await tester.ensureVisible(control);
        await tester.pump();
        expect(control.hitTestable(), findsOneWidget);
      }
    }

    for (final size in [
      const Size(1160, 1164),
      const Size(340, 620),
      const Size(820, 300),
    ]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      await expectReachable();
    }
    expect(tester.getTopLeft(footer).dx, greaterThan(0));
    await tester.ensureVisible(find.text('Launch'));
    await tester.pump();
    await tester.tap(find.text('Launch'));
    await tester.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    await expectReachable();
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    expect(find.text('Loading stream…'), findsOneWidget);
    await expectReachable();
    await tester.pump(const Duration(milliseconds: 750));
    await finishInitialLaunch(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(InlineGamePlayer.transitionDuration);
    expect(find.text('Close game'), findsOneWidget);
    await expectReachable();
  });

  testWidgets('Android opens Settings and Origins from the library and filters favourites', (tester) async {
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Demo mode'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    final library = find.byKey(const PageStorageKey('android-library'));
    final card = find.widgetWithText(ListTile, 'Demo Origin');
    expect(tester.getRect(library).bottom, greaterThan(tester.getRect(card).bottom));
    expect(find.byType(EchoBrand), findsOneWidget);
    final searchPosition = tester.getTopLeft(find.byType(TextField));
    final cog = find.byTooltip('Settings');
    expect(tester.getCenter(cog).dy, closeTo(tester.getCenter(find.byType(TextField)).dy, 1));
    expect(tester.getRect(cog).left, greaterThan(tester.getRect(find.byType(TextField)).right));
    final libraryState = tester.element(library);
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final origin = find.byKey(const ValueKey('origin-bubble'));
    final expandingHeight = tester.getSize(origin).height;
    await tester.pumpAndSettle();
    expect(find.text('Origins'), findsOneWidget);
    expect(tester.getSize(origin).height, greaterThan(expandingHeight));
    final tabletBounds = tester.getRect(origin);
    expect(tabletBounds.top, greaterThan(0));
    expect(tabletBounds.bottom, lessThan(600));
    expect(tabletBounds.width, lessThan(800));
    expect(tester.element(library), same(libraryState));
    await tester.tap(find.byTooltip('Back to library'));
    await tester.pumpAndSettle();
    expect(tester.element(library), same(libraryState));

    await tester.tap(find.widgetWithText(FilterChip, 'Favourites'));
    await tester.pumpAndSettle();
    expect(find.text('Cyberpunk 2077'), findsNothing);
    expect(find.text('Save your favourites'), findsOneWidget);
    await tester.tap(find.text('Browse library'));
    await tester.pumpAndSettle();
    expect(find.text('Cyberpunk 2077'), findsOneWidget);
    final scroll = tester.widget<CustomScrollView>(library).controller!.position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(card.hitTestable(), findsOneWidget);
    expect(tester.getRect(origin), const Rect.fromLTWH(440, 518, 340, 72));
    expect(tester.getRect(find.byType(GameCard).last).bottom, lessThanOrEqualTo(tester.getRect(origin).top));
    expect(find.byType(EchoBrand).hitTestable(), findsNothing);
    expect(tester.getTopLeft(find.byType(TextField)).dy, lessThan(searchPosition.dy));
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
    expect(cog.hitTestable(), findsOneWidget);
    expect(tester.getCenter(cog).dy, closeTo(tester.getCenter(find.byType(TextField)).dy, 1));
    scroll.jumpTo(0);
    await tester.pumpAndSettle();
    expect(find.byType(EchoBrand).hitTestable(), findsOneWidget);
    expect(card.hitTestable(), findsOneWidget);
  });

  testWidgets('Pull refresh is resisted, triggers at the threshold and works in an empty filtered demo library', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    final library = find.byKey(const PageStorageKey('android-library'));
    final scroll = tester.widget<CustomScrollView>(library).controller!.position;
    final start = tester.getTopLeft(library) + const Offset(140, 120);

    final short = await tester.startGesture(start);
    await short.moveBy(const Offset(0, 60));
    await tester.pump();
    expect(find.text('Refresh library'), findsOneWidget);
    expect(find.text('Refreshing library'), findsNothing);
    await short.up();
    await tester.pumpAndSettle();
    expect(find.text('Refresh library'), findsNothing);

    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(find.text('Hollow Knight'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'No matching games');
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(start);
    await drag.moveBy(const Offset(0, 60));
    await tester.pump();
    await drag.moveBy(const Offset(0, 140));
    await tester.pump();
    expect(find.text('Refreshing library'), findsOneWidget);
    await drag.moveBy(const Offset(0, 40));
    await drag.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Refreshing library'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pumpAndSettle();
    expect(find.text('Refreshing library'), findsNothing);
    expect(find.text('No games found'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'No matching games');
  });

  testWidgets('Short landscape puts search and favourites above the game grid', (tester) async {
    tester.view.physicalSize = const Size(820, 380);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();

    expect(find.text('FEATURED IN YOUR LIBRARY'), findsNothing);
    expect(find.widgetWithText(FilterChip, 'Favourites'), findsOneWidget);
    expect(find.byType(EchoBrand), findsOneWidget);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(AppBar)), const Rect.fromLTWH(16, 12, 788, 56));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final game = find.widgetWithText(GameCard, 'Cyberpunk 2077');
    await tester.ensureVisible(game);
    await tester.pumpAndSettle();
    await tester.tap(game);
    await tester.pumpAndSettle();
    expect(find.text('Edit game settings'), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const ValueKey('game-player'))).dx, lessThan(80));
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB);
    await tester.pumpAndSettle();
    expect(find.text('Edit game settings'), findsNothing);
  });

  testWidgets('Tablet game details and settings adapt to portrait without losing selection', (tester) async {
    tester.view.physicalSize = const Size(1024, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();

    final settingsGear = find.byTooltip('Settings');
    final gearPosition = tester.getCenter(settingsGear);
    expect(gearPosition.dx, greaterThan(960));
    await tester.tap(find.widgetWithText(GameCard, 'Cyberpunk 2077'));
    await tester.pumpAndSettle();
    final details = find.byType(InlineGamePlayer);
    expect(tester.getRect(details), const Rect.fromLTRB(0, 0, 1024, 700));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.getCenter(settingsGear), gearPosition);
    await tester.tap(find.widgetWithText(GameCard, 'Cyberpunk 2077'));
    await tester.pumpAndSettle();
    final gameOptions = find.text('Edit game settings');
    await tester.tap(gameOptions);
    await tester.pumpAndSettle();
    final toolbar = find.widgetWithText(AppBar, 'Cyberpunk 2077 settings');
    expect(tester.getSize(toolbar).width, lessThan(520));
    expect(tester.getTopRight(toolbar).dx, greaterThan(900));

    tester.view.physicalSize = const Size(430, 800);
    await tester.pumpAndSettle();
    expect(tester.getRect(toolbar).left, 16);
    expect(tester.getRect(toolbar).right, 414);

    tester.view.physicalSize = const Size(820, 380);
    await tester.pumpAndSettle();
    expect(tester.getRect(toolbar), const Rect.fromLTWH(16, 12, 788, 56));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(gameOptions, findsOneWidget);
    expect(find.text('2560 × 1440 × 60Hz'), findsOneWidget);
  });

  testWidgets('Reset affects only the selected demo game profile', (tester) async {
    SharedPreferences.setMockInitialValues({
      'echo.demo.defaults.resolution': '1440p',
      'echo.demo.game.steam-1091500.resolution': '2160p',
      'echo.demo.game.steam-1245620.resolution': '1080p',
    });
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(GameCard, 'Cyberpunk 2077'));
    await tester.pumpAndSettle();
    expect(find.text('3840 × 2160 × 60Hz'), findsOneWidget);
    await tester.tap(find.text('Edit game settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset game settings to defaults'));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('2560 × 1440 × 60Hz'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(GameCard, 'ELDEN RING'));
    await tester.pumpAndSettle();
    expect(find.text('1920 × 1080 × 60Hz'), findsOneWidget);
  });

  testWidgets('Portrait Settings and Origins keep rounded bounds inside the library viewport', (tester) async {
    tester.view.physicalSize = const Size(430, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();

    final gear = find.byTooltip('Settings');
    final gearBounds = tester.getRect(gear);
    expect(gearBounds.size, const Size(48, 48));
    await tester.tap(gear);
    await tester.pump();
    await tester.pump();
    final panel = find.byKey(const ValueKey('android-settings-panel'));
    expect(tester.getRect(panel), gearBounds);
    await tester.pumpAndSettle();
    final settingsToolbar = find.widgetWithText(AppBar, 'Settings');
    expect(tester.getRect(settingsToolbar).left, 16);
    expect(tester.getRect(settingsToolbar).right, 414);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(settingsToolbar, findsNothing);

    final origin = find.byKey(const ValueKey('origin-bubble'));
    final cardMaterial = find.ancestor(
      of: find.text('Demo Origin'), matching: find.byType(Material),
    ).first;
    expect(tester.getRect(origin), const Rect.fromLTWH(20, 718, 390, 72));
    final collapsed = tester.widget<Material>(cardMaterial).shape! as RoundedRectangleBorder;
    expect(collapsed.borderRadius, BorderRadius.circular(22));
    expect(collapsed.side, BorderSide.none);
    await tester.tap(find.text('Demo Origin'));
    await tester.pumpAndSettle();
    expect(tester.getRect(origin), const Rect.fromLTRB(16, 12, 414, 784));
    final shape = tester.widget<Material>(origin).shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(22));
    expect(shape.side, BorderSide.none);
  });

  testWidgets('Game cards open the selected edge-to-edge page and return to the grid', (tester) async {
    tester.view.physicalSize = const Size(430, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    final details = find.byType(InlineGamePlayer);
    final cards = find.byType(GameCard);
    for (var index = 0; index < 2; index++) {
      final card = cards.at(index);
      final game = tester.widget<GameCard>(card).game;
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(tester.getRect(details), const Rect.fromLTWH(0, 0, 430, 800));
      expect(find.descendant(of: details, matching: find.text(steamFixtureTitles[game.steamAppId]!)), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(details, findsNothing);
    }
  });

  testWidgets('Portrait cover travels to the header and favourites are managed on the game page', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    final tile = find.widgetWithText(GameCard, 'Cyberpunk 2077');
    final tileCover = find.descendant(of: tile, matching: find.byType(GameCover));
    final source = tester.getRect(tileCover);
    final label = find.descendant(of: tile, matching: find.text('Cyberpunk 2077'));
    expect(source.width / source.height, closeTo(2 / 3, .001));
    expect(tester.getTopLeft(label).dy, greaterThan(source.bottom));
    expect(find.descendant(of: tile, matching: find.byType(IconButton)), findsNothing);

    await tester.tap(tileCover);
    await tester.pump();
    await tester.pump();
    final travellingCover = find.byKey(const ValueKey('travelling-game-cover'));
    expect(tester.getRect(travellingCover), source);
    await tester.pumpAndSettle();
    final page = find.byType(InlineGamePlayer);
    final headerCover = find.descendant(of: page, matching: find.byType(GameCover));
    final destination = tester.getRect(headerCover);
    expect(destination.width / destination.height, closeTo(2 / 3, .001));
    final title = tester.getRect(find.descendant(of: page, matching: find.text('Cyberpunk 2077')));
    expect(title.intersect(destination).isEmpty, isTrue);
    expect((tester.getTopRight(find.byTooltip('Add favourite')) - destination.topRight).distance, lessThan(.01));
    expect(find.text('Launch'), findsOneWidget);
    expect(find.byType(DemoScene), findsNothing);
    await tester.tap(find.byTooltip('Add favourite'));
    await tester.pump();
    expect(find.byTooltip('Remove favourite'), findsOneWidget);
    expect(tester.widget<Icon>(find.byIcon(Icons.favorite_rounded)).color,
        const Color(0xffff5252));

    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 8));
    expect((tester.getCenter(travellingCover) - destination.center).distance, lessThan(1));
    await tester.pump(const Duration(milliseconds: 122));
    final flight = tester.getRect(travellingCover);
    expect((flight.width - source.width) * (flight.width - destination.width), lessThan(0));
    await tester.pumpAndSettle();
    expect(tester.getRect(tileCover), source);
    await tester.tap(find.widgetWithText(FilterChip, 'Favourites'));
    await tester.pumpAndSettle();
    expect(find.byType(GameCard), findsOneWidget);
    await tester.tap(tile);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.favorite_rounded));
    await tester.pump();
    expect(find.byTooltip('Add favourite'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(travellingCover, findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Save your favourites'), findsOneWidget);
  });

  testWidgets('A wake timeout can be retried or cancelled inside the same game', (tester) async {
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Demo Origin'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pair demo Origin'));
    await tester.pumpAndSettle();
    final timeout = find.text('Simulate a wake timeout');
    await tester.ensureVisible(timeout);
    await tester.tap(timeout);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Back to library'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GameCard).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Launch'));
    await tester.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Demo Origin did not wake.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Connecting…'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Launch'), findsOneWidget);
    expect(find.byType(InlineGamePlayer), findsOneWidget);
  });

  testWidgets('A completed launch keeps grid order until Recently played is reapplied', (tester) async {
    tester.view.physicalSize = const Size(1024, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(EchoApp(catalog: demoCatalogFixture()));
    await tester.pumpAndSettle();
    final cards = find.byType(GameCard);
    final original = tester.widgetList<GameCard>(cards).map((card) => card.game.id).toList();
    await tester.tap(cards.at(1));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Launch'));
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    await finishInitialLaunch(tester);
    expect(tester.widget<InlineGamePlayer>(find.byType(InlineGamePlayer)).fullscreen, isTrue);
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(InlineGamePlayer.transitionDuration);
    await tester.binding.handlePopRoute();
    await finishGamePageMotion(tester);
    expect(tester.widgetList<GameCard>(cards).map((card) => card.game.id).toList(), original);
    await tester.tap(find.byTooltip('Sort games'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Recently played'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.widget<GameCard>(cards.first).game.id, original[1]);
  });

  testWidgets('Book hinge separates the library and details; tabletop keeps a single pane', (tester) async {
    tester.view.physicalSize = const Size(840, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final fold = ValueNotifier(const DisplayFeature(
      bounds: Rect.fromLTWH(410, 0, 20, 720),
      type: DisplayFeatureType.hinge, state: DisplayFeatureState.unknown,
    ));
    addTearDown(fold.dispose);
    await tester.pumpWidget(MaterialApp(builder: (context, child) => ValueListenableBuilder(
      valueListenable: fold,
      builder: (context, feature, _) => MediaQuery(
        data: MediaQuery.of(context).copyWith(displayFeatures: [feature]),
        child: child!,
      ),
    ), home: EchoScreen(catalog: demoCatalogFixture())));
    await tester.pumpAndSettle();

    final library = find.byKey(const PageStorageKey('android-library'));
    final details = find.text('Edit game settings');
    expect(tester.getRect(library).right, lessThanOrEqualTo(410));
    expect(details, findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(AppBar)).left, greaterThan(430));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.byType(GameCard).first);
    await tester.pumpAndSettle();
    final bubble = find.byType(InlineGamePlayer);
    expect(tester.getRect(find.byKey(const ValueKey('game-player'))).right, 410);
    expect(bubble, findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    fold.value = const DisplayFeature(
      bounds: Rect.fromLTWH(0, 350, 840, 20),
      type: DisplayFeatureType.fold, state: DisplayFeatureState.postureHalfOpened,
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(library).bottom, lessThanOrEqualTo(350));
    expect(find.text('Edit game settings'), findsNothing);
  });

  testWidgets('Reduced motion opens details, Settings and the demo player immediately', (tester) async {
    tester.view.physicalSize = const Size(820, 380);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ), home: EchoScreen(catalog: demoCatalogFixture())));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pump();
    expect(tester.getRect(find.byType(AppBar)), const Rect.fromLTWH(16, 12, 788, 56));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final card = find.byType(GameCard).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pump();
    expect(tester.getRect(find.byType(InlineGamePlayer)),
        const Rect.fromLTRB(0, 0, 820, 380));
    final launch = find.text('Launch');
    await tester.ensureVisible(launch);
    await tester.tap(launch);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    await tester.pump();
    final player = find.byKey(const ValueKey('game-player'));
    expect(tester.getRect(player), const Rect.fromLTWH(0, 0, 820, 380));
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(tester.getSize(player).width, lessThan(820));
    await tester.tapAt(tester.getCenter(player));
    await tester.pump();
    expect(tester.widget<InlineGamePlayer>(find.byType(InlineGamePlayer)).fullscreen, isFalse);
    await tester.tap(find.byKey(const ValueKey('preview-viewport-toggle')));
    await tester.pump();
    expect(tester.getRect(player), const Rect.fromLTWH(0, 0, 820, 380));
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.ensureVisible(find.text('Close game'));
    await tester.tap(find.text('Close game'));
    await tester.pump(const Duration(milliseconds: 240));
    await tester.pumpAndSettle();
    expect(find.byType(DemoScene), findsNothing);
  });

  testWidgets('Large text fits a narrow split-screen window', (tester) async {
    tester.view.physicalSize = const Size(340, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.8)),
        child: child!,
      ),
      home: EchoScreen(catalog: demoCatalogFixture()),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('Demo Origin'), findsOneWidget);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('steam-1091500')), 90,
      scrollable: find.descendant(of: find.byKey(const PageStorageKey('android-library')), matching: find.byType(Scrollable)).first,
    );
    final card = find.byType(GameCard).first;
    await tester.ensureVisible(card);
    await tester.pumpAndSettle();
    await tester.tap(card);
    await tester.pumpAndSettle();
    final launch = find.text('Launch');
    final settings = find.text('Edit game settings');
    await tester.ensureVisible(launch);
    await tester.pumpAndSettle();
    expect(launch.hitTestable(), findsOneWidget);
    await tester.ensureVisible(settings);
    await tester.pumpAndSettle();
    expect(settings.hitTestable(), findsOneWidget);
    expect(tester.getBottomLeft(settings).dy, lessThanOrEqualTo(620));

  });

  testWidgets('Origin directory groups saved and discovered PCs with distinct actions', (tester) async {
    final snapshot = OriginSnapshot(hosts: const [
      OriginHost(uuid: 'a', name: 'Saved PC', address: '192.168.1.5', state: 'offline',
        saved: true, paired: false, canWake: true),
      OriginHost(uuid: 'b', name: 'New PC', address: '192.168.1.6', state: 'online',
        saved: false, paired: false, canWake: false),
    ], ready: true);
    String? tapped;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: OriginDirectory(
      snapshot: snapshot, selected: 'a', working: false, message: null,
      onRefresh: () {}, onAdd: () {}, onSelect: (h) => tapped = h.uuid,
      onWake: (_) {}, onForget: (_) {},
    ))));
    expect(find.text('Saved origins'), findsOneWidget);
    expect(find.text('Saved PC'), findsOneWidget);
    expect(find.text('Offline'), findsOneWidget);
    await tester.ensureVisible(find.text('Pair'));
    await tester.pumpAndSettle();
    expect(find.text('Discovered origins'), findsOneWidget);
    expect(find.text('New PC'), findsOneWidget);
    await tester.tap(find.text('Pair'));
    expect(tapped, 'b');
  });
}
