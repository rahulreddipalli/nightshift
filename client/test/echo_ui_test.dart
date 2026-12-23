// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:nightshift/main.dart';
import 'package:nightshift/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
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
    expect(find.text('Afterlight'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'Glass');
    await tester.pump();
    expect(find.text('Glass Sea'), findsOneWidget);
    expect(find.text('Afterlight'), findsNothing);
  });
  testWidgets('Demo launch displays the selected game quality and can reconnect', (tester) async {
    tester.view.physicalSize = const Size(1100, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const EchoApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Details'));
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
    for (var i = 0; i < 3; i++) {
      await tester.pump(const Duration(milliseconds: 750));
    }
    await tester.pumpAndSettle();

    expect(find.text('Demo session'), findsOneWidget);
    expect(find.text('2160p'), findsOneWidget);
    await tester.tap(find.text('Simulate disconnect'));
    await tester.pumpAndSettle();
    expect(find.text('Connection interrupted'), findsOneWidget);
    await tester.tap(find.text('Reconnect'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Return to library'));
    await tester.pumpAndSettle();
    expect(find.text('Details'), findsOneWidget);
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
    final libraryState = tester.element(library);
    await tester.tap(card);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('Origins'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Origins'), findsOneWidget);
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
    expect(find.text('Afterlight'), findsWidgets);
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
