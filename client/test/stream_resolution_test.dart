import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:nightshift/main.dart' show EchoApp;
import 'package:flutter_test/flutter_test.dart';
import 'package:nightshift/stream_resolution.dart';
import 'package:nightshift/stream_resolution_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('native limits, manual alignment, exact presets and quality tiers', () {
    expect(
        StreamRatio.extended
            .aligned(2480, fit: true, display: const Size(2480, 2248)),
        (2480, 1550));
    for (final ratio in StreamRatio.values) {
      expect(ratio.presets, hasLength(7));
      expect(ratio.aligned(100000), ratio.presets.last);
      expect(ratio.position(ratio.aligned(640)), 0);
      for (var index = 0; index < 7; index++) {
        final preset = ratio.presets[index];
        expect(ratio.position(preset), index);
        final choice =
            ResolutionChoice(ratio: ratio, manual: preset, native: false);
        expect(choice.select(StreamRatio.extended).manual,
            StreamRatio.extended.presets[index]);
        expect(ResolutionChoice.fromJson(choice.toJson()).manual, preset);
      }
    }
    expect(StreamRatio.ultra.presets[3], (3008, 1260));
    expect(StreamRatio.extended.position((2480, 1550)),
        allOf(greaterThan(3), lessThan(4)));
  });

  test('folded and unfolded choices and measured dimensions survive restart',
      () async {
    final initial = StreamResolutionSettings();
    await initial.ready;
    await initial.recordDisplay(const Size(1140, 2616), DisplayPosture.folded);
    await initial.enableProfiles();
    expect(initial.sizeFor(DisplayPosture.unfolded), isNull);
    await initial.setChoice(
        null, DisplayPosture.folded, const ResolutionChoice(native: false));
    await initial.recordDisplay(
        const Size(2480, 2248), DisplayPosture.unfolded);
    await initial.setChoice(null, DisplayPosture.unfolded,
        const ResolutionChoice(ratio: StreamRatio.extended));
    initial.dispose();

    final reopened = StreamResolutionSettings();
    await reopened.ready;
    expect(reopened.separate, isTrue);
    expect(reopened.choice(null, DisplayPosture.folded).manual, (1920, 1080));
    expect(reopened.choice(null, DisplayPosture.folded).native, isFalse);
    expect(
        reopened
            .choice(null, DisplayPosture.unfolded)
            .effective(reopened.sizeFor(DisplayPosture.unfolded)),
        (2480, 1550));
    reopened.dispose();
  });

  testWidgets('track, painted thumb, dots and labels share coordinates',
      (tester) async {
    final boundary = GlobalKey();
    final accent = const Color(0xff9e5aff);
    for (final usable in [350.0, 390.0, 412.0, 800.0]) {
      for (final ratio in StreamRatio.values) {
        for (var stop = 0; stop < 7; stop++) {
          Dimensions? selected;
          await tester.pumpWidget(MaterialApp(
            theme: ThemeData(colorScheme: ColorScheme.dark(primary: accent)),
            home: Scaffold(
                body: Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                  key: boundary,
                  child: SizedBox(
                    width: usable - 40,
                    child: ResolutionPresetSlider(
                        ratio: ratio,
                        resolution: ratio.presets[stop],
                        enabled: true,
                        onSelected: (value) => selected = value),
                  )),
            )),
          ));
          await tester.pumpAndSettle();
          final slider = find.byType(Slider);
          final dot = find.byKey(ValueKey('resolution-dot-$stop'));
          final position = tester.getCenter(dot);
          final first =
              tester.getCenter(find.byKey(const ValueKey('resolution-dot-0')));
          final last =
              tester.getCenter(find.byKey(const ValueKey('resolution-dot-6')));
          expect(position.dx,
              closeTo(first.dx + (last.dx - first.dx) * stop / 6, .01));
          if (stop.isEven) {
            final label = find.byKey(ValueKey('resolution-label-$stop'));
            expect(tester.getCenter(label).dx, closeTo(position.dx, 1));
            expect(tester.getRect(label).left, greaterThanOrEqualTo(0));
            expect(tester.getRect(label).right, lessThanOrEqualTo(usable - 40));
          }
          // Check the painted thumb, a few pixels above the dot and track.
          if (ratio == StreamRatio.extended) {
            final colorSpan = await tester.runAsync(() async {
              final render = boundary.currentContext!.findRenderObject()!
                  as RenderRepaintBoundary;
              final image = await render.toImage();
              try {
                final bytes = (await image.toByteData(
                    format: ui.ImageByteFormat.rawRgba))!;
                final y = position.dy.round() - 5;
                return [
                  for (var x = 0; x < image.width; x++)
                    if (bytes.getUint32((y * image.width + x) * 4) ==
                        0x9e5affff)
                      x
                ];
              } finally {
                image.dispose();
              }
            });
            expect(colorSpan, isNotEmpty);
            expect((colorSpan!.first + colorSpan.last) / 2 + .5,
                closeTo(position.dx, 1));
          }
          final other = (stop + 1) % 7;
          final target = find.byKey(ValueKey('resolution-dot-$other'));
          await tester.tapAt(
              Offset(tester.getCenter(target).dx, tester.getCenter(slider).dy));
          await tester.pumpAndSettle();
          expect(selected, ratio.presets[other]);
          expect(tester.takeException(), isNull);
        }
      }
    }
  });

  testWidgets('native, manual editing and posture update the preview',
      (tester) async {
    const output = String.fromEnvironment('ECHO_RESOLUTION_CAPTURE');
    const artwork = String.fromEnvironment('ECHO_RESOLUTION_ARTWORK');
    const fonts = String.fromEnvironment('ECHO_RESOLUTION_FONTS');
    final bitmap = artwork.isEmpty
        ? null
        : await tester.runAsync(() async {
            final codec = await ui
                .instantiateImageCodec(await File(artwork).readAsBytes());
            try {
              return (await codec.getNextFrame()).image;
            } finally {
              codec.dispose();
            }
          });
    if (bitmap != null) addTearDown(bitmap.dispose);
    if (fonts.isNotEmpty) {
      await tester.runAsync(() async {
        for (final (family, file) in [
          ('Roboto', 'Roboto-Regular.ttf'),
          ('MaterialIcons', 'MaterialIcons-Regular.otf')
        ]) {
          final bytes = await File('$fonts/$file').readAsBytes();
          await (FontLoader(family)
                ..addFont(Future.value(ByteData.sublistView(bytes))))
              .load();
        }
      });
    }
    final boundary = GlobalKey();
    final settings = StreamResolutionSettings();
    await settings.ready;
    await settings.recordDisplay(const Size(2616, 1140), DisplayPosture.folded);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 1000);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(RepaintBoundary(
        key: boundary,
        child: Builder(
            builder: (context) => MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: (const EchoApp().build(context) as MaterialApp).theme,
                  home: Scaffold(
                      appBar: AppBar(title: const Text('Resolution')),
                      body: ListView(
                          padding: const EdgeInsets.all(20),
                          children: [
                            StreamResolutionView(
                                settings: settings,
                                artwork: bitmap == null
                                    ? const ColoredBox(color: Colors.indigo)
                                    : RawImage(
                                        image: bitmap, fit: BoxFit.cover)),
                          ])),
                ))));
    Future<void> capture(String name) async {
      if (output.isEmpty) return;
      await tester.runAsync(
          () async => Future<void>.delayed(const Duration(milliseconds: 300)));
      await tester.pump();
      await tester.runAsync(() async {
        final render = boundary.currentContext!.findRenderObject()!
            as RenderRepaintBoundary;
        final image = await render.toImage();
        try {
          final data =
              (await image.toByteData(format: ui.ImageByteFormat.png))!;
          await File('$output/$name.png')
              .writeAsBytes(data.buffer.asUint8List());
        } finally {
          image.dispose();
        }
      });
    }

    final native = find.widgetWithText(SwitchListTile, 'Native resolution');
    final width = find.byKey(const ValueKey('stream-resolution-Width'));
    final height = find.byKey(const ValueKey('stream-resolution-Height'));
    final preview = find.byKey(const ValueKey('resolution-preview-image'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(width).enabled, isFalse);
    expect(tester.getSize(preview).aspectRatio, closeTo(16 / 9, .01));
    expect(tester.getSize(width).width, tester.getSize(height).width);
    final rowHeights = [
      for (final ratio in StreamRatio.values)
        tester.getSize(find.byKey(ValueKey(ratio.label))).height
    ];
    expect(rowHeights.toSet(), hasLength(1));
    await tester.tap(find.text('Configure foldable display resolutions'));
    await tester.pumpAndSettle();
    await capture('folded-native');
    await tester.tap(find.text('Unfolded'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Physically unfold'), findsOneWidget);
    await settings.recordDisplay(
        const Size(2480, 2248), DisplayPosture.unfolded);
    await tester.pumpAndSettle();
    await tester.tap(find.text('16:10').last);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(width).controller!.text, '2480');
    expect(tester.widget<TextField>(height).controller!.text, '1550');
    expect(tester.getSize(preview).aspectRatio, closeTo(1.6, .01));
    if (output.isNotEmpty) {
      tester.view.physicalSize = const Size(760, 900);
      await tester.pumpAndSettle();
    }
    await capture('unfolded-native');
    final geometry = tester.getSize(preview);
    await tester.ensureVisible(native);
    await tester.tap(native);
    await tester.pumpAndSettle();
    await tester.enterText(width, '2480');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(height).controller!.text, '1550');
    await tester.enterText(height, '1000');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(width).controller!.text, '1600');
    expect(tester.getSize(preview), geometry);
    await tester.ensureVisible(preview);
    await tester.pumpAndSettle();
    await capture('unfolded-manual');
    await tester.ensureVisible(native);
    await tester.tap(native);
    await tester.pumpAndSettle();
    await tester.tap(native);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(width).controller!.text, '1600');
    await settings.recordDisplay(const Size(2616, 1140), DisplayPosture.folded);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(width).enabled, isFalse);
    await tester.pumpWidget(const SizedBox());
    settings.dispose();
  });
}
