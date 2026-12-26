import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightshift/preview_controls.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final physical in [false, true]) {
    for (final vertical in [false, true]) {
      testWidgets('72dp pill physical=$physical vertical=$vertical',
          (tester) async {
        SharedPreferences.setMockInitialValues({});
        const fonts = String.fromEnvironment('ECHO_PILL_FONT');
        const output = String.fromEnvironment('ECHO_PILL_OUTPUT');
        if (fonts.isNotEmpty) {
          await tester.runAsync(() async {
            final data = File(fonts).readAsBytesSync();
            await (FontLoader('MaterialIcons')
                  ..addFont(Future.value(ByteData.sublistView(data))))
                .load();
          });
        }
        final viewport = vertical ? const Size(660, 400) : const Size(420, 540);
        final aspect = vertical ? 1.0 : 2.5;
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = viewport;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final capture = GlobalKey();
        await tester.pumpWidget(MaterialApp(
            home: RepaintBoundary(
          key: capture,
          child: ColoredBox(
              color: Colors.black,
              child: Stack(fit: StackFit.expand, children: [
                Center(
                    child: AspectRatio(
                        aspectRatio: aspect,
                        child: const ColoredBox(color: Color(0xff344961)))),
                PreviewControls(
                    aspectRatio: aspect,
                    fullscreen: vertical,
                    physicalController: physical,
                    onToggle: () {}),
              ])),
        )));
        await tester.tapAt(viewport.center(Offset.zero));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 220));
        final pill = find.byKey(const ValueKey('gameplay-pill'));
        final length = physical ? 216.0 : 288.0;
        expect(tester.getSize(pill),
            vertical ? Size(72, length) : Size(length, 72));
        final buttons =
            find.descendant(of: pill, matching: find.byType(IconButton));
        expect(buttons, findsNWidgets(physical ? 3 : 4));
        for (final button in buttons.evaluate()) {
          final widget = button.widget as IconButton;
          expect(
              tester.getSize(find.byWidget(widget.icon)), const Size(36, 36));
          expect((button.findRenderObject() as RenderBox).size,
              const Size(72, 72));
        }
        expect(
            tester
                .widget<AnimatedOpacity>(find.ancestor(
                    of: pill, matching: find.byType(AnimatedOpacity)))
                .opacity,
            .5);
        final rect = tester.getRect(pill);
        if (vertical) {
          expect(rect.left, greaterThanOrEqualTo(534));
          expect(rect.right, lessThanOrEqualTo(656));
        } else {
          expect(rect.top, greaterThanOrEqualTo(358));
          expect(rect.bottom, lessThanOrEqualTo(536));
        }
        if (output.isNotEmpty)
          await tester.runAsync(() async {
            final image = await (capture.currentContext!.findRenderObject()
                    as RenderRepaintBoundary)
                .toImage();
            final png =
                (await image.toByteData(format: ui.ImageByteFormat.png))!;
            await File(
                    '$output/pill-${physical ? 3 : 4}-${vertical ? 'vertical' : 'horizontal'}.png')
                .writeAsBytes(png.buffer.asUint8List());
            image.dispose();
          });
        await tester.tap(find.byTooltip('Touchpad'));
        await tester.pump();
        await tester.tap(find.byTooltip('Touchscreen'));
        await tester.pump();
        expect(find.byTooltip('Touch mouse disabled'), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
