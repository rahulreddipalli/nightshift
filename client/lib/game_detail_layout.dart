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

  static const referenceAspect = 16 / 9;
  final Rect player;
  final Rect info;
  final GameDetailMetrics metrics;
  final bool scroll;

  static GameDetailLayout solve(
      Size pane, TextScaler scaler, TextDirection direction, TextStyle base) {
    final shortEdge = pane.shortestSide;
    final compact = (shortEdge / 412).clamp(.86, 1.18);
    final portraitScale = (shortEdge / 384).clamp(.84, 1.25);
    GameDetailMetrics metrics(double scale, {required bool side}) =>
        GameDetailMetrics(scale, scaler, direction, base,
            portraitAbove: false, compact: side);

    GameDetailLayout? side;
    if (pane.width > pane.height) {
      final density = ((shortEdge - 350) / 62).clamp(0.0, 1.0);
      // Reserve a larger share in compact windows. Once 16:9 fills the height,
      // the entire remaining width is available to the information panel.
      final roomy = ((shortEdge - 462) / 160).clamp(0.0, 1.0);
      final preferredWidth = pane.width * (.29 - .076 * density + .08 * roomy);
      final fullHeightRemainder = pane.width - pane.height * referenceAspect;
      final lowerBound = math.max(preferredWidth, fullHeightRemainder);
      final minimum = metrics(.82, side: true);
      final panelWidth = math.max(lowerBound, minimum.minimumWidth);
      if (panelWidth <= pane.width / 2 && minimum.height <= pane.height) {
        var low = minimum.scale;
        var high = compact;
        var sizing = minimum;
        for (var step = 0; step <= 12; step++) {
          final candidate =
              metrics(step == 0 ? high : (low + high) / 2, side: true);
          if (candidate.minimumWidth <= panelWidth &&
              candidate.height <= pane.height) {
            sizing = candidate;
            low = candidate.scale;
            if (low == high) break;
          } else {
            high = candidate.scale;
          }
        }
        final playerColumn = pane.width - panelWidth;
        final videoWidth =
            math.min(playerColumn, pane.height * referenceAspect);
        final videoHeight = videoWidth / referenceAspect;
        side = GameDetailLayout(
          player: Rect.fromLTWH((playerColumn - videoWidth) / 2,
              (pane.height - videoHeight) / 2, videoWidth, videoHeight),
          info: Rect.fromLTWH(playerColumn, 0, panelWidth, pane.height),
          metrics: sizing.fitHeader(panelWidth, pane.height),
          scroll: false,
        );
      }
    }

    final stackedWidth = math.min(720.0, pane.width);
    final stackedMetrics =
        metrics(portraitScale, side: pane.width > pane.height);
    final stackedHeight = math.min(pane.width / referenceAspect,
        math.max(pane.height * .38, pane.height - stackedMetrics.height));
    final stackedVideoWidth = stackedHeight * referenceAspect;
    final infoHeight = pane.height - stackedHeight;
    final stacked = GameDetailLayout(
      player: Rect.fromLTWH((pane.width - stackedVideoWidth) / 2, 0,
          stackedVideoWidth, stackedHeight),
      info: Rect.fromLTWH((pane.width - stackedWidth) / 2, stackedHeight,
          stackedWidth, infoHeight),
      metrics: stackedMetrics.fitHeader(stackedWidth, infoHeight),
      scroll: stackedMetrics.height > infoHeight,
    );
    if (side == null) return stacked;
    return !stacked.scroll &&
            stacked.player.size.width * stacked.player.size.height >
                side.player.size.width * side.player.size.height + 1
        ? stacked
        : side;
  }
}

class GameDetailMetrics {
  GameDetailMetrics(this.scale, this.scaler, this.direction, this.base,
      {required this.portraitAbove,
      required this.compact,
      double? headerHeight,
      double? portraitWidth}) {
    title = base.copyWith(
        inherit: false,
        fontSize: (compact ? 17 : 22) * scale,
        fontWeight: FontWeight.w800,
        letterSpacing: compact ? -.35 * scale : null,
        height: 1.14);
    small = base.copyWith(inherit: false, fontSize: 12.5 * scale, height: 1.2);
    action = small.copyWith(fontWeight: FontWeight.w700, fontSize: 13 * scale);
    titleHeight = measure('Hg\nHg\nHg', title).$2;
    smallHeight = measure('Hg', small).$2;
    actionHeight = measure('Hg', action).$2;
    final qualityWidth = [
      measure('16384 × 16384 × 999Hz', small).$1,
      measure('HEVC · 9999 Mbps · HDR', small).$1,
    ].reduce(math.max);
    minimumWidth = 2 * padding +
        [
          titleMeasure,
          qualityWidth + iconSize,
          measure('Back to Library', action).$1 + iconSize + gap,
          measure('Demo Origin · Sleeping', small).$1 + controlHeight,
        ].reduce(math.max);
    this.portraitWidth = portraitWidth ?? 46 * scale;
    this.headerHeight = headerHeight ?? math.max(portraitHeight, textHeight);
  }

  final double scale;
  final TextScaler scaler;
  final TextDirection direction;
  final TextStyle base;
  final bool portraitAbove, compact;
  late final TextStyle title, small, action;
  late final double titleHeight, smallHeight, actionHeight, minimumWidth;
  late final double headerHeight, portraitWidth;

  (double, double) measure(String sample, TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: sample, style: style),
      textDirection: direction,
      textScaler: scaler,
      strutStyle: strut(style),
    )..layout();
    final result =
        (painter.width.ceilToDouble(), painter.height.ceilToDouble());
    painter.dispose();
    return result;
  }

  GameDetailMetrics fitHeader(double width, double height) {
    if (!compact) {
      return GameDetailMetrics(scale, scaler, direction, base,
          portraitAbove: false,
          compact: false,
          portraitWidth: math.max(48, 52 * scale));
    }
    final header = math.max(headerHeight, height - fixedHeight);
    final contentWidth = width - 2 * padding;
    final maxWidth = math.max(0.0, contentWidth);
    final beside = math.min(
        header / 1.5, math.max(0.0, contentWidth - titleMeasure - gap));
    final above =
        math.min(maxWidth, math.max(0.0, (header - gap - textHeight) / 1.5));
    final useAbove = above > beside && above >= 32 * scale;
    return GameDetailMetrics(scale, scaler, direction, base,
        portraitAbove: useAbove,
        compact: compact,
        headerHeight: header,
        portraitWidth: useAbove ? above : math.max(32 * scale, beside));
  }

  static StrutStyle strut(TextStyle style) =>
      StrutStyle.fromTextStyle(style, forceStrutHeight: true);
  double get padding => 11 * scale;
  double get gap => 8 * scale;
  double get iconSize => 21 * scale;
  double get portraitHeight => portraitWidth * 1.5;
  double get titleMeasure =>
      (compact ? 12.4 : 13.7) * scaler.scale(title.fontSize!);
  double get textHeight => titleHeight + smallHeight;
  double get controlHeight => math.max(48.0, actionHeight + 16);
  double get originHeight => smallHeight + gap / 2;
  double get titleCardHeight => compact
      ? headerHeight + smallHeight
      : math.max(portraitHeight, titleHeight + 2 * smallHeight);
  double get buttonHeight => math.max(33 * scale, actionHeight + 12);
  double get settingsHeight =>
      math.max(48.0, 2 * smallHeight + actionHeight + gap);
  double get fixedHeight =>
      padding + gap + 2 + 3 * controlHeight + settingsHeight;
  double get height => headerHeight + fixedHeight;

  // The player solver keeps its original sizing budget. The visual sections
  // use their own heights so styling does not recalibrate the video frame.
  double detailHeight({required bool showSettings, required bool showBack}) =>
      padding +
      titleCardHeight +
      gap +
      originHeight +
      controlHeight +
      (showSettings ? gap / 2 + settingsHeight : 0) +
      (showBack ? gap / 2 + controlHeight : 0);
}
