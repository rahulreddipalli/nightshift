import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Geometry for the inline player and its information panel, in safe-pane coordinates.
class GameDetailLayout {
  const GameDetailLayout({
    required this.player,
    required this.info,
    required this.metrics,
    required this.scroll,
  });

  final Rect player;
  final Rect info;
  final GameDetailMetrics metrics;
  final bool scroll;

  static GameDetailLayout solve(Size pane, double aspect, TextScaler scaler,
      TextDirection direction, TextStyle base) {
    final shortest = pane.shortestSide;
    final minimumScale = (shortest / 462 * .86).clamp(.66, 1.0);
    final maximumScale = (shortest / 400).clamp(minimumScale, 1.18);
    GameDetailLayout? best;
    double bestArea = -1;

    void offer(GameDetailMetrics metrics, {required bool beside}) {
      final minimumWidth = metrics.minimumWidth;
      final playerWidthAtFullHeight = pane.height * aspect;
      final infoWidth = beside
          ? math.max(minimumWidth, pane.width - playerWidthAtFullHeight)
          : math.min(720.0, pane.width);
      if (infoWidth < minimumWidth || (beside && infoWidth > pane.width / 2))
        return;
      final availableWidth = beside ? pane.width - infoWidth : pane.width;
      final availableHeight =
          beside ? pane.height : pane.height - metrics.height;
      if (availableWidth <= 0 || availableHeight <= 0) return;
      if (beside && metrics.height > pane.height) return;
      final width = math.min(availableWidth, availableHeight * aspect);
      final height = width / aspect;
      final player = Rect.fromLTWH((availableWidth - width) / 2,
          beside ? (pane.height - height) / 2 : 0, width, height);
      final info = beside
          ? Rect.fromLTWH(availableWidth, 0, infoWidth, pane.height)
          : Rect.fromLTWH((pane.width - infoWidth) / 2, height, infoWidth,
              pane.height - height);
      final area = width * height;
      final previous = best;
      if (area > bestArea + 1 ||
          ((area - bestArea).abs() <= 1 &&
              previous != null &&
              (infoWidth < previous.info.width - .5 ||
                  ((infoWidth - previous.info.width).abs() <= .5 &&
                      metrics.portraitWidth >
                          previous.metrics.portraitWidth)))) {
        bestArea = area;
        best = GameDetailLayout(
            player: player,
            info: info,
            metrics: metrics,
            scroll: !beside && pane.width <= pane.height);
      }
    }

    for (var step = 0; step <= 10; step++) {
      final scale = minimumScale + (maximumScale - minimumScale) * step / 10;
      final stacked = GameDetailMetrics(scale, scaler, direction, base,
          portraitAbove: false, compact: pane.width > pane.height);
      offer(stacked, beside: false);
      for (final portraitAbove in [false, true]) {
        offer(
            GameDetailMetrics(scale, scaler, direction, base,
                portraitAbove: portraitAbove, compact: true),
            beside: true);
      }
    }
    if (best != null) return best!;
    // Extremely small windows or large accessibility text can require scrolling.
    // Give the pinned footer and information room without changing system text scale.
    final metrics = GameDetailMetrics(minimumScale, scaler, direction, base,
        portraitAbove: false, compact: true);
    final height = math.min(pane.height * .38, pane.width / aspect);
    final width = height * aspect;
    return GameDetailLayout(
      player: Rect.fromLTWH((pane.width - width) / 2, 0, width, height),
      info: Rect.fromLTWH(0, height, pane.width, pane.height - height),
      metrics: metrics,
      scroll: true,
    );
  }
}

class GameDetailMetrics {
  GameDetailMetrics(
      this.scale, this.scaler, TextDirection direction, TextStyle base,
      {required this.portraitAbove, required bool compact}) {
    title = base.copyWith(
        inherit: false,
        fontSize: (compact ? 17 : 22) * scale,
        fontWeight: FontWeight.w800,
        height: 1.16);
    small = base.copyWith(inherit: false, fontSize: 12 * scale, height: 1.2);
    action = small.copyWith(fontWeight: FontWeight.w700, fontSize: 13 * scale);
    (double, double) measure(String sample, TextStyle style) {
      final painter = TextPainter(
        text: TextSpan(text: sample, style: style),
        textDirection: direction,
        textScaler: scaler,
        strutStyle: strut(style),
      )..layout();
      final result = (painter.width, painter.height.ceilToDouble());
      painter.dispose();
      return result;
    }

    titleHeight = measure('Hg\nHg\nHg', title).$2;
    smallHeight = measure('Hg', small).$2;
    actionHeight = measure('Hg', action).$2;
    final qualityWidth = [
      measure('16384 × 16384 × 999Hz', small).$1,
      measure('HEVC · 9999 Mbps · HDR', small).$1,
    ].reduce(math.max);
    // A common typographic measure applied to every game, independent of its title.
    final titleMeasure = 13.3 * scaler.scale(title.fontSize!);
    minimumWidth = 2 * padding +
        math.max(
          titleMeasure + (portraitAbove ? 0 : portraitWidth + gap),
          math.max(
              qualityWidth + 24, measure('Back to Library', action).$1 + 32),
        );
  }

  final double scale;
  final TextScaler scaler;
  final bool portraitAbove;
  late final TextStyle title, small, action;
  late final double titleHeight, smallHeight, actionHeight, minimumWidth;

  static StrutStyle strut(TextStyle style) =>
      StrutStyle.fromTextStyle(style, forceStrutHeight: true);
  double get padding => 12 * scale;
  double get gap => 8 * scale;
  double get portraitWidth => 46 * scale;
  double get portraitHeight => portraitWidth * 1.5;
  double get headerHeight => portraitAbove
      ? portraitHeight + gap + titleHeight + smallHeight
      : math.max(portraitHeight, titleHeight + smallHeight);
  double get controlHeight => math.max(48.0, actionHeight + 12);
  double get settingsHeight =>
      math.max(48.0, 2 * smallHeight + actionHeight + gap);
  double get height =>
      2 * padding +
      headerHeight +
      3 * controlHeight +
      settingsHeight +
      2 +
      2 * gap;
}
