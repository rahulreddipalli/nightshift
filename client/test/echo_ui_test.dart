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
  setUpAll(GameArtwork.loadAtlas);
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('Echo supports offline testing without Origin', (tester) async {
    // Simulate fresh secure storage for native widget tests.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.flutter_secure_storage'),
      (call) async => null,
    );
    await tester.pumpWidget(const EchoApp());
    await tester.pumpAndSettle();
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.text('Afterlight'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'Glass');
    await tester.pump();
    expect(find.text('Glass Sea'), findsOneWidget);
    expect(find.text('Afterlight'), findsNothing);
  });
  testWidgets('Demo launch can reconnect, minimize, resume and end with Back', (tester) async {
    tester.view.physicalSize = const Size(430, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const EchoApp());
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GameCard).first);
    await tester.pumpAndSettle();
    expect(find.text('2560 × 1440 · 60 Hz · 50 Mbps'), findsOneWidget);
    await tester.tap(find.text('Adjust per game settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use default (1440p)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('2160p').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Launch').last);
    await tester.pump();
    expect(find.text('Waking PC…'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    final player = find.byKey(const ValueKey('demo-fullscreen'));
    final artwork = find.byKey(const ValueKey('demo-launch-artwork'));
    await tester.pump();
    expect(artwork, findsOneWidget);
    expect(player, findsNothing);
    await tester.pump(const Duration(milliseconds: 1499));
    expect(player, findsNothing);
    await tester.pump(const Duration(milliseconds: 201));
    expect(player, findsOneWidget);
    expect(find.text('Wake Origin'), findsNothing);

    await tester.tap(find.byTooltip('Demo session controls'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Simulate disconnect'));
    await tester.pumpAndSettle();
    expect(find.text('Connection interrupted'), findsOneWidget);
    await tester.tap(find.byTooltip('Demo session controls'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reconnect'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Connection interrupted'), findsNothing);

    final motion = tester.widget<DemoScene>(find.byType(DemoScene)).motion;
    await tester.tap(find.byTooltip('Minimize'));
    await tester.pump();
    final preview = find.text('Live demo preview');
    expect(preview, findsOneWidget);
    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pump();
    expect(preview, findsOneWidget);
    expect(tester.widget<DemoScene>(find.byType(DemoScene)).motion, same(motion));
    final progress = motion.value;
    await tester.pump(const Duration(milliseconds: 180));
    expect(motion.value, isNot(progress));
    await tester.tap(preview);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 260));
    expect(player, findsOneWidget);
    expect(tester.widget<DemoScene>(find.descendant(of: player, matching: find.byType(DemoScene))).motion, same(motion));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(player, findsNothing);
    expect(preview, findsNothing);
  });

  testWidgets('Launch zooms the entire UI around the artwork and covers the viewport before revealing', (tester) async {
    final plate = find.byKey(const ValueKey('demo-launch-artwork'));
    final player = find.byKey(const ValueKey('demo-fullscreen'));
    final color = find.descendant(of: plate, matching: find.byType(ColoredBox));
    final cover = find.byKey(const ValueKey('demo-launch-cover'));
    final label = find.text('Launch details');

    for (final (size, source) in [
      (const Size(430, 900), const Rect.fromLTWH(28, 142, 374, 192)),
      (const Size(820, 380), const Rect.fromLTWH(36, 88, 286, 180)),
      (const Size(1024, 700), const Rect.fromLTWH(55, 104, 400, 248)),
    ]) {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      Future<void> at(int milliseconds) => tester.pumpWidget(Directionality(
        textDirection: TextDirection.ltr,
        child: DemoPlayerTransition(
          animation: AlwaysStoppedAnimation(milliseconds / demoLaunchDuration.inMilliseconds),
          source: source,
          previewScene: null,
          player: const SizedBox.expand(),
          scene: const Stack(children: [
            Positioned(left: 20, top: 32, child: Text('Launch details')),
          ]),
        ),
      ));

      await at(275);
      expect(tester.getRect(plate), source);
      expect(tester.widget<ColoredBox>(color).color.a, closeTo(0.5, 0.002));
      await at(550);
      expect(tester.getRect(plate), source);
      expect(tester.widget<ColoredBox>(color).color, Colors.black);
      final originalLabel = tester.getRect(label);

      await at(750);
      final early = tester.getRect(plate);
      await at(950);
      final middle = tester.getRect(plate);
      await at(1150);
      final late = tester.getRect(plate);
      expect(late.width - middle.width, greaterThan(middle.width - early.width));
      expect(late.center.dx, closeTo(source.center.dx, 0.001));
      expect(late.center.dy, closeTo(source.center.dy, 0.001));
      expect(late.width / late.height, closeTo(source.width / source.height, 0.001));

      final scale = late.width / source.width;
      final zoomedLabel = tester.getRect(label);
      final expectedLabelPosition = source.center + (originalLabel.topLeft - source.center) * scale;
      expect(zoomedLabel.width, closeTo(originalLabel.width * scale, 0.001));
      expect(zoomedLabel.left, closeTo(expectedLabelPosition.dx, 0.001));
      expect(zoomedLabel.top, closeTo(expectedLabelPosition.dy, 0.001));

      await at(1499);
      expect(player, findsNothing);
      expect(tester.getRect(label).bottom, lessThan(0));
      await at(1500);
      expect(tester.getRect(cover), Offset.zero & size);
      expect(tester.widget<ColoredBox>(cover).color, Colors.black);
      expect(player, findsOneWidget);
      await at(1600);
      expect(tester.widget<ColoredBox>(cover).color.a, lessThan(1));
      await at(1700);
      expect(plate, findsNothing);
      expect(tester.getRect(player), Offset.zero & size);
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });

  testWidgets('Android opens Settings and Origins from the library and filters favourites', (tester) async {
    await tester.pumpWidget(const EchoApp());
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
    expect(find.byType(EchoBrand), findsNothing);
    final searchPosition = tester.getTopLeft(find.byType(TextField));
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
    expect(find.text('Afterlight'), findsNothing);
    expect(find.text('Save your favourites'), findsOneWidget);
    await tester.tap(find.text('Browse library'));
    await tester.pumpAndSettle();
    expect(find.text('Afterlight'), findsOneWidget);
    final scroll = tester.widget<CustomScrollView>(library).controller!.position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(GameCard).last).bottom, lessThan(tester.getRect(card).top));
    expect(tester.getTopLeft(find.byType(TextField)), searchPosition);
    expect(find.byType(TextField).hitTestable(), findsOneWidget);
  });

  testWidgets('Short landscape puts search and favourites above the game grid', (tester) async {
    tester.view.physicalSize = const Size(820, 380);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const EchoApp());
    await tester.pumpAndSettle();

    expect(find.text('FEATURED IN YOUR LIBRARY'), findsNothing);
    expect(find.byTooltip('Favourites'), findsOneWidget);
    expect(find.byType(EchoBrand), findsNothing);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(AppBar)), const Rect.fromLTWH(16, 12, 788, 56));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final game = find.widgetWithText(GameCard, 'Afterlight');
    await tester.tap(game);
    await tester.pumpAndSettle();
    expect(find.text('Adjust per game settings'), findsOneWidget);
    expect(tester.getCenter(find.text('Launch')).dx, greaterThan(410));
    await tester.sendKeyEvent(LogicalKeyboardKey.gameButtonB);
    await tester.pumpAndSettle();
    expect(find.text('Adjust per game settings'), findsNothing);
  });

  testWidgets('Tablet game details and settings adapt to portrait without losing selection', (tester) async {
    tester.view.physicalSize = const Size(1024, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const EchoApp());
    await tester.pumpAndSettle();

    final settingsGear = find.byTooltip('Settings');
    final gearPosition = tester.getCenter(settingsGear);
    expect(gearPosition.dx, greaterThan(960));
    await tester.tap(find.widgetWithText(GameCard, 'Afterlight'));
    await tester.pumpAndSettle();
    final details = find.byKey(const ValueKey('game-details-bubble'));
    expect(tester.getRect(details), const Rect.fromLTRB(16, 12, 1008, 684));
    await tester.tap(find.byTooltip('Close game details'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(settingsGear), gearPosition);
    await tester.tap(find.widgetWithText(GameCard, 'Afterlight'));
    await tester.pumpAndSettle();
    final gameOptions = find.text('Adjust per game settings');
    await tester.tap(gameOptions);
    await tester.pumpAndSettle();
    final toolbar = find.widgetWithText(AppBar, 'Afterlight settings');
    expect(tester.getSize(toolbar).width, lessThan(520));
    expect(tester.getTopRight(toolbar).dx, greaterThan(900));

    tester.view.physicalSize = const Size(430, 800);
    await tester.pumpAndSettle();
    expect(tester.getRect(toolbar).left, 16);
    expect(tester.getRect(toolbar).right, 414);

    tester.view.physicalSize = const Size(820, 380);
    await tester.pumpAndSettle();
    expect(tester.getRect(toolbar), const Rect.fromLTWH(16, 12, 788, 56));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(gameOptions, findsOneWidget);
    expect(find.text('2560 × 1440 · 60 Hz · 50 Mbps'), findsOneWidget);
  });

  testWidgets('Portrait Settings and Origins keep rounded bounds inside the library viewport', (tester) async {
    tester.view.physicalSize = const Size(430, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const EchoApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final settingsToolbar = find.widgetWithText(AppBar, 'Settings');
    expect(tester.getRect(settingsToolbar).left, 16);
    expect(tester.getRect(settingsToolbar).right, 414);
    await tester.tapAt(const Offset(5, 450));
    await tester.pumpAndSettle();
    expect(settingsToolbar, findsNothing);

    await tester.tap(find.text('Demo Origin'));
    await tester.pumpAndSettle();
    final origin = find.byKey(const ValueKey('origin-bubble'));
    expect(tester.getRect(origin), const Rect.fromLTRB(16, 12, 414, 784));
    final shape = tester.widget<Material>(origin).shape! as RoundedRectangleBorder;
    expect(shape.borderRadius, BorderRadius.circular(22));
  });

  testWidgets('Game details use the Settings expansion time and remain inset', (tester) async {
    tester.view.physicalSize = const Size(430, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const EchoApp());
    await tester.pumpAndSettle();
    final artwork = find.descendant(of: find.byType(GameCard).first, matching: find.byType(GameArtwork));
    final source = tester.getRect(artwork);
    await tester.tap(find.byType(GameCard).first);
    await tester.pump();

    final bubble = find.byKey(const ValueKey('game-details-bubble'));
    expect(tester.getRect(bubble), source);
    await tester.pump(const Duration(milliseconds: 260));
    expect(tester.getRect(bubble), const Rect.fromLTRB(16, 12, 414, 784));
    await tester.tap(find.byTooltip('Close game details'));
    await tester.pumpAndSettle();
    expect(bubble, findsNothing);
  });

  testWidgets('Grid details open and reverse toward each selected card', (tester) async {
    await tester.pumpWidget(const EchoApp());
    await tester.pumpAndSettle();
    final bubble = find.byKey(const ValueKey('game-details-bubble'));
    for (var index = 0; index < 2; index++) {
      final card = find.byType(GameCard).at(index);
      final art = find.descendant(of: card, matching: find.byType(GameArtwork));
      final source = tester.getRect(art);
      await tester.tap(card);
      await tester.pump();
      expect(tester.getRect(bubble), source);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Close game details'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 255));
      expect((tester.getCenter(bubble) - source.center).distance, lessThan(45));
      await tester.pumpAndSettle();
      expect(bubble, findsNothing);
    }
  });

  testWidgets('A wake timeout can be retried or cancelled inside the same game', (tester) async {
    await tester.pumpWidget(const EchoApp());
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
    expect(find.text('Waking PC…'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Demo Origin did not wake.'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(find.text('Waking PC…'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();
    expect(find.text('Launch'), findsOneWidget);
    expect(find.byKey(const ValueKey('game-details-bubble')), findsOneWidget);
  });

  testWidgets('A completed launch keeps grid order until Recently played is reapplied', (tester) async {
    tester.view.physicalSize = const Size(1024, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(const EchoApp());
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
    await tester.pump();
    await tester.pump(demoLaunchDuration);
    expect(find.byKey(const ValueKey('demo-fullscreen')), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(tester.widgetList<GameCard>(cards).map((card) => card.game.id).toList(), original);
    await tester.tap(find.byTooltip('Sort games'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Recently played'));
    await tester.pumpAndSettle();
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
    ), home: const EchoScreen()));
    await tester.pumpAndSettle();

    final library = find.byKey(const PageStorageKey('android-library'));
    final details = find.text('Adjust per game settings');
    expect(tester.getRect(library).right, lessThanOrEqualTo(410));
    expect(tester.getRect(details).left, greaterThan(430));
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byType(AppBar)).left, greaterThan(430));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await tester.tap(find.byType(GameCard).first);
    await tester.pumpAndSettle();
    final bubble = find.byKey(const ValueKey('game-details-bubble'));
    expect(tester.getRect(bubble).right, lessThan(410));
    await tester.tap(find.byTooltip('Close game details'));
    await tester.pumpAndSettle();

    fold.value = const DisplayFeature(
      bounds: Rect.fromLTWH(0, 350, 840, 20),
      type: DisplayFeatureType.fold, state: DisplayFeatureState.postureHalfOpened,
    );
    await tester.pumpAndSettle();
    expect(tester.getRect(library).bottom, lessThanOrEqualTo(350));
    expect(find.text('Adjust per game settings'), findsNothing);
  });

  testWidgets('Reduced motion opens details, Settings and the demo player immediately', (tester) async {
    tester.view.physicalSize = const Size(820, 380);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(disableAnimations: true),
      child: child!,
    ), home: const EchoScreen()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pump();
    expect(tester.getRect(find.byType(AppBar)), const Rect.fromLTWH(16, 12, 788, 56));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.byType(GameCard).first);
    await tester.pump();
    expect(tester.getRect(find.byKey(const ValueKey('game-details-bubble'))),
        const Rect.fromLTRB(16, 12, 804, 364));
    final launch = find.text('Launch');
    await tester.ensureVisible(launch);
    await tester.tap(launch);
    await tester.pump();
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    await tester.pump();
    expect(find.byKey(const ValueKey('demo-fullscreen')), findsOneWidget);
    await tester.tap(find.byTooltip('Minimize'));
    await tester.pumpAndSettle();
    expect(find.text('Live demo preview'), findsOneWidget);
    await tester.tap(find.text('Live demo preview'));
    await tester.pump();
    expect(find.byKey(const ValueKey('demo-fullscreen')), findsOneWidget);
    await tester.tap(find.byTooltip('Demo session controls'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('End stream'));
    await tester.pumpAndSettle();
    expect(find.text('Live demo preview'), findsNothing);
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
      home: const EchoScreen(),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('Demo Origin'), findsOneWidget);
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
