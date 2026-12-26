import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nightshift/artwork_settings.dart';
import 'package:nightshift/game_catalog.dart';

import 'catalog_fixture.dart';
import 'package:nightshift/android_layout.dart';
import 'package:nightshift/settings_view.dart';

void main() {
  testWidgets('Interface owns Game Artwork and preserves the secure key', (tester) async {
    const keyName = 'echo.steamgriddb.key.v1';
    FlutterSecureStorage.setMockInitialValues({keyName: 'existing-test-key'});
    const storage = FlutterSecureStorage();
    final cache = MemoryCatalogCache();
    final catalog = GameCatalog(
      cache: cache,
      secure: storage,
      client: MockClient((request) async => http.Response(
        '{"success":true,"data":{"id":900}}', 200,
      )),
    );
    addTearDown(catalog.dispose);
    final pages = <Map<String, dynamic>>[
      {'id': 'interface', 'title': 'Interface', 'basic': []},
    ];
    await tester.runAsync(catalog.initialize);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: EchoSettingsView(
      demo: true,
      demoEnabled: true,
      onDemo: (_) {},
      load: () async => pages,
      change: (key, value) async => pages,
      action: (_) async => pages,
      artworkSettings: ArtworkSettings(catalog: catalog),
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Game Artwork'), findsNothing);
    expect(find.text('Artwork'), findsNothing);
    await tester.tap(find.text('Interface'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Game Artwork'));
    await tester.pumpAndSettle();
    expect(find.text('SteamGridDB connected'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
    await tester.tap(find.byTooltip('Show API key'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).obscureText, isFalse);
    await tester.tap(find.byTooltip('Hide API key'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byType(TextField)).obscureText, isTrue);
    expect(await storage.read(key: keyName), 'existing-test-key');
  });

  testWidgets('Settings uses inline sliders, numeric entry and separate advanced page', (tester) async {
    final writes = <List<Object>>[];
    final slider = <String,dynamic>{
      'key':'seekbar_bitrate_kbps','title':'Video bitrate','kind':'slider',
      'value':100000,'min':500,'max':300000,'manualMax':9999000,'divisor':1000,'step':500,'suffix':'Mbps',
    };
    final pages = <Map<String,dynamic>>[
      {'id':'performance','title':'Streaming performance','summary':'Bitrate and codec',
        'basic':[slider], 'advanced':[{'key':'low_latency','title':'Low latency','kind':'toggle','value':false}]},
    ];
    await tester.pumpWidget(MaterialApp(home:Scaffold(body: EchoSettingsView(
      demo:true,demoEnabled:true,onDemo:(_){},
      load:() async => pages,
      change:(key,value) async { writes.add([key,value]); slider['value']=value; return pages; },
      action:(_) async => pages,
    ))));
    await tester.pumpAndSettle();
    expect(find.text('Demo mode'),findsOneWidget);
    await tester.tap(find.text('Streaming performance'));
    await tester.pumpAndSettle();
    expect(find.byType(Slider),findsOneWidget);
    expect(find.byType(AlertDialog),findsNothing);
    await tester.tap(find.text('100 Mbps'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '320.5');
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(writes.single,['seekbar_bitrate_kbps',320500]);
    expect(find.text('320.5 Mbps'),findsOneWidget);
    await tester.ensureVisible(find.text('Advanced settings'));
    await tester.tap(find.text('Advanced settings'));
    await tester.pumpAndSettle();
    expect(find.text('Low latency'),findsOneWidget);
    await tester.tap(find.byTooltip('Back to category'));
    await tester.pumpAndSettle();
    expect(find.text('Video bitrate'),findsOneWidget);
  });

  for (final gameName in <String?>[null, 'Afterlight']) {
    testWidgets('Toolbar follows the settings hierarchy for ${gameName ?? 'global settings'}', (tester) async {
      final pages = <Map<String, dynamic>>[
        {
          'id': 'video', 'title': 'Video & display',
          'basic': [{'key': 'hdr', 'title': 'HDR', 'kind': 'toggle'}],
          'advanced': [{'key': 'fps', 'title': 'Unlock frame rate', 'kind': 'toggle'}],
        },
      ];
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
            builder: (_) => EchoSettingsView(
              useToolbar: true, gameName: gameName, demo: false, demoEnabled: false,
              onDemo: (_) {}, load: () async => pages,
              change: (key, value) async => pages, action: (_) async => pages,
            ),
          )),
          child: const Text('Open preferences'),
        ),
      ))));
      await tester.tap(find.text('Open preferences'));
      await tester.pumpAndSettle();
      final toolbar = find.byType(AppBar);
      final hubTitle = gameName == null ? 'Settings' : 'Game Settings';
      expect(find.descendant(of: toolbar, matching: find.text(hubTitle)), findsOneWidget);
      await tester.tap(find.text('Video & display'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: toolbar, matching: find.text('Video & display')), findsOneWidget);
      expect(find.byType(IconButton), findsOneWidget);
      await tester.tap(find.text('Advanced settings'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: toolbar, matching: find.text('Advanced settings')), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('HDR'), findsOneWidget);
      await tester.tap(find.byTooltip('Back to settings'));
      await tester.pumpAndSettle();
      expect(find.descendant(of: toolbar, matching: find.text(hubTitle)), findsOneWidget);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Open preferences'), findsOneWidget);
    });
  }

  testWidgets('Adaptive settings retains its advanced menu and scroll position on resize', (tester) async {
    tester.view.physicalSize = const Size(1024, 750);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final pages = <Map<String, dynamic>>[
      {
        'id': 'video', 'title': 'Video & display',
        'basic': [{'key': 'hdr', 'title': 'HDR', 'kind': 'toggle'}],
        'advanced': [
          for (var i = 0; i < 30; i++)
            {'key': 'setting_$i', 'title': 'Setting $i', 'kind': 'toggle'},
        ],
      },
    ];
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.8)),
        child: child!,
      ),
      home: AndroidSettingsPanel(
      animation: const AlwaysStoppedAnimation(1),
      child: EchoSettingsView(
        useToolbar: true, gameName: 'Afterlight', demo: false, demoEnabled: false,
        onDemo: (_) {}, load: () async => pages,
        change: (key, value) async => pages, action: (_) async => pages,
      ),
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Video & display'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Advanced settings'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -330));
    await tester.pumpAndSettle();
    final position = tester.state<ScrollableState>(find.byType(Scrollable)).position;
    final offset = position.pixels;
    expect(offset, greaterThan(0));

    tester.view.physicalSize = const Size(420, 800);
    await tester.pumpAndSettle();

    expect(find.text('Advanced settings'), findsOneWidget);
    expect(tester.getSize(find.byType(AppBar)).width, 388);
    expect(tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels, offset);
    await tester.tap(find.byTooltip('Back to category'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Advanced settings'));
    await tester.pumpAndSettle();
    expect(tester.state<ScrollableState>(find.byType(Scrollable)).position.pixels, offset);
  });

  testWidgets('Custom resolution autosaves only complete supported dimensions', (tester) async {
    final writes = <List<Object>>[];
    final resolution = <String,dynamic>{
      'key':'list_resolution','title':'Resolution','kind':'choice','value':'1920x1080',
      'customKey':'edit_diy_w_h','customValue':'',
      'options':[{'value':'1920x1080','label':'1080p'},{'value':'3840x2160','label':'4K'}],
    };
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, update) => InlineSettingChoice(
        setting: resolution, enabled: true,
        write: (key, value) async {
          writes.add([key, value]);
          update(() {
            resolution['value'] = value;
            if (key == 'edit_diy_w_h') resolution['customValue'] = value;
          });
          return true;
        },
      ),
    ))));
    expect(find.byType(TextField), findsNothing);
    await tester.tap(find.text('4K'));
    await tester.pumpAndSettle();
    expect(writes.single,['list_resolution','3840x2160']);
    await tester.tap(find.text('Custom resolution'));
    await tester.pumpAndSettle();

    final width = find.byKey(const ValueKey('resolution-Width'));
    final height = find.byKey(const ValueKey('resolution-Height'));
    expect(tester.getSize(width).width, tester.getSize(height).width);
    expect(tester.getCenter(width).dy, tester.getCenter(height).dy);
    expect(tester.widget<TextField>(width).keyboardType, TextInputType.number);
    expect(tester.widget<TextField>(height).keyboardType, TextInputType.number);
    expect(find.text('×'), findsOneWidget);
    expect(find.text('Apply'), findsNothing);
    await tester.enterText(height, '');
    await tester.enterText(width, '5120');
    await tester.pumpAndSettle();
    expect(writes, hasLength(1));
    await tester.enterText(height, '0');
    await tester.pumpAndSettle();
    expect(writes, hasLength(1));
    await tester.enterText(height, '16385');
    await tester.pumpAndSettle();
    expect(writes, hasLength(1));
    expect(find.text('Enter 1–16384 pixels per side.'), findsOneWidget);
    await tester.enterText(height, '2160');
    await tester.pumpAndSettle();
    expect(writes.last,['edit_diy_w_h','5120x2160']);

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(820, 380);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(width).controller?.text, '5120');
    expect(tester.widget<TextField>(height).controller?.text, '2160');
    await tester.enterText(width, '');
    await tester.pumpAndSettle();
    expect(resolution['value'], '5120x2160');
    expect(find.byType(AlertDialog),findsNothing);
    await tester.tap(find.text('1080p'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });
}
