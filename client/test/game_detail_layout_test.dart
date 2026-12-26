import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightshift/game_detail_layout.dart';
import 'package:nightshift/preview_controls.dart';

void main() {
  const font = String.fromEnvironment('ECHO_TEST_FONT');
  const titles = [
    'Hades',
    'Elden Ring',
    'Cyberpunk 2077',
    'Red Dead Redemption 2',
    'The Witcher 3: Wild Hunt',
    'Sekiro™: Shadows Die Twice - GOTY Edition',
    'Atelier Ryza 3: Alchemist of the End & the Secret Key',
    'DRAGON QUEST® XI S: Echoes of an Elusive Age™ - Definitive Edition',
  ];

  testWidgets(
      'Landscape profiles fit the complete game titles at one common scale',
      skip: font.isEmpty, (tester) async {
    await tester.runAsync(() async {
      await (FontLoader('EchoValidation')
            ..addFont(Future.value(
                ByteData.sublistView(File(font).readAsBytesSync()))))
          .load();
    });
    GameDetailLayout solve(Size size) => GameDetailLayout.solve(
        size,
        TextScaler.noScaling,
        TextDirection.ltr,
        const TextStyle(fontFamily: 'EchoValidation'));
    final compact = solve(const Size(795, 350));
    final reference = solve(const Size(1050, 462));
    final larger = solve(const Size(1320, 580));
    expect(compact.info.width / 795, greaterThan(reference.info.width / 1050));
    expect(compact.metrics.portraitWidth, greaterThan(60));
    expect(compact.metrics.title.fontSize, reference.metrics.title.fontSize);
    expect(reference.player.height, closeTo(462, .01));
    expect(larger.player.height, closeTo(580, .01));
    expect(larger.metrics.title.fontSize, reference.metrics.title.fontSize);
    expect(larger.metrics.portraitWidth,
        closeTo(reference.metrics.portraitWidth, .01));
    expect(larger.metrics.settingsHeight, reference.metrics.settingsHeight);
    for (final size in [
      const Size(1050, 462),
      const Size(850, 390),
      const Size(710, 320),
      const Size(1180, 620),
      const Size(320, 680),
    ]) {
      final layout = solve(size);
      expect(layout.player.size.aspectRatio, closeTo(16 / 9, .001));
      if (size.width > size.height) {
        expect(layout.info.left, greaterThan(0));
        expect(layout.info.width, lessThanOrEqualTo(size.width / 2));
        expect(layout.scroll, isFalse);
        expect(layout.metrics.height, lessThanOrEqualTo(layout.info.height));
      }
      final metrics = layout.metrics;
      final width = layout.info.width -
          2 * metrics.padding -
          (metrics.portraitAbove ? 0 : metrics.portraitWidth + metrics.gap);
      bool truncates(String title) {
        final painter = TextPainter(
            text: TextSpan(text: title, style: metrics.title),
            maxLines: 3,
            ellipsis: '…',
            textDirection: TextDirection.ltr)
          ..layout(maxWidth: width);
        final result = painter.didExceedMaxLines;
        painter.dispose();
        return result;
      }

      for (final title in titles) {
        expect(truncates(title), isFalse,
            reason: '$size / $width / ${metrics.title.fontSize} / $title');
      }
      expect(truncates(List.filled(10, titles.last).join(' ')), isTrue);

      for (final quality in ['3840 × 2160 × 120Hz', 'HEVC · 200 Mbps · HDR']) {
        final painter = TextPainter(
            text: TextSpan(text: quality, style: metrics.small),
            textDirection: TextDirection.ltr,
            maxLines: 1)
          ..layout(
            maxWidth: layout.info.width - metrics.padding * 2 - 24,
          );
        expect(painter.didExceedMaxLines, isFalse);
        painter.dispose();
      }
    }
  });

  testWidgets(
      'An invisible preview control lets the first touch reach gameplay',
      (tester) async {
    var gameplayTaps = 0;
    var toggles = 0;
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Stack(fit: StackFit.expand, children: [
      GestureDetector(
          behavior: HitTestBehavior.opaque, onTap: () => gameplayTaps++),
      PreviewControls(
          aspectRatio: 16 / 9, fullscreen: false, onToggle: () => toggles++),
    ]))));
    final button = find.byKey(const ValueKey('preview-viewport-toggle'));
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(milliseconds: 220));
    await tester.tapAt(tester.getCenter(button));
    await tester.pump();
    expect(gameplayTaps, 1);
    expect(toggles, 0);
    await tester.tap(button);
    expect(gameplayTaps, 1);
    expect(toggles, 1);
  });

  test('Near-square eligibility includes 1.5 and protects narrower phones', () {
    List<String> candidates(Size viewport, {double scale = 1}) {
      final names = <String>[];
      GameDetailLayout.solve(viewport, TextScaler.linear(scale),
          TextDirection.ltr, const TextStyle(fontSize: 14),
          onCandidate: (name, _) => names.add(name));
      return names;
    }

    expect(candidates(const Size(1080, 720)), contains('two-column'));
    expect(candidates(const Size(1081, 720)), isNot(contains('two-column')));
    expect(candidates(const Size(462, 1050)), isNot(contains('two-column')));
    expect(candidates(const Size(360, 390), scale: 3),
        isNot(contains('two-column')));
  });
}
