import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Geometry for the inline player and its information panel, in safe-pane coordinates.
class GameDetailLayout {
  const GameDetailLayout({
    required this.player,
    required this.info,
    required this.metrics,
    required this.scroll,
    this.settingsColumnWidth,
  });

  static const referenceAspect = 16 / 9;
  final Rect player;
  final Rect info;
  final GameDetailMetrics metrics;
  final bool scroll;
  final double? settingsColumnWidth;

  static GameDetailLayout solve(
      Size pane, TextScaler scaler, TextDirection direction, TextStyle base,
      {void Function(String, GameDetailLayout)? onCandidate}) {
    final shortEdge = pane.shortestSide;
    const landscapeScale = .98;
    final portraitScale = (shortEdge / 384).clamp(.84, 1.25);
    GameDetailMetrics metrics(double scale, {required bool side}) =>
        GameDetailMetrics(scale, scaler, direction, base,
            portraitAbove: false, compact: side);

    GameDetailLayout? side;
    if (pane.width > pane.height) {
      final sizing = metrics(landscapeScale, side: true);
      // Short panes need width for the cover to sit beside the title. Keep the
      // controls at the same scale and yield video width before reducing them.
      final coverShortfall = math.max(0.0, 72 - sizing.coverAbove(pane.height));
      final preferredWidth = sizing.minimumWidth + 2 * coverShortfall;
      final fullHeightRemainder = pane.width - pane.height * referenceAspect;
      final panelWidth = math.min(
          pane.width / 2, math.max(preferredWidth, fullHeightRemainder));
      if (panelWidth >= sizing.minimumWidth && sizing.height <= pane.height) {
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
    final isLandscape = pane.width > pane.height;
    final stackedMetrics = metrics(isLandscape ? landscapeScale : portraitScale,
        side: isLandscape);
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
    onCandidate?.call('stacked', stacked);
    if (side != null) onCandidate?.call('side-by-side', side);
    final existing = side == null ||
            (!stacked.scroll &&
                stacked.player.size.width * stacked.player.size.height >
                    side.player.size.width * side.player.size.height + 1)
        ? stacked
        : side;
    if (shortEdge <= 0 || pane.longestSide / shortEdge > 1.5) return existing;

    final compactHeader =
        metrics(portraitScale, side: false).fitHeader(stackedWidth, infoHeight);
    final m = compactHeader;
    // Measure the settings lines and capsule before assigning the remainder to
    // the title, cover and launch controls. Both columns keep their metrics.
    final settingsWidth = 2 * m.padding +
        math.max(
            m.measure('Back to Library', m.action).$1 + m.iconSize + 36,
            [
                  m.measure('16384 × 16384 × 999Hz', m.small).$1,
                  m.measure('HEVC · 9999 Mbps · HDR', m.small).$1,
                  m.measure('Edit game settings', m.action).$1,
                ].reduce(math.max) +
                2 * m.settingsPadding +
                m.iconSize);
    final leftMinimum = 2 * m.padding +
        math.max(m.titleMeasure + m.portraitWidth + m.gap,
            m.measure('Demo Origin · Sleeping', m.small).$1 + m.controlHeight);
    final infoWidth = math.min(pane.width, 720 + settingsWidth);
    if (infoWidth < leftMinimum + settingsWidth) return existing;
    final required = m.twoColumnHeight;
    final videoWidth =
        math.min(pane.width, (pane.height - required) * referenceAspect);
    if (videoWidth <= 0) return existing;
    final videoHeight = videoWidth / referenceAspect;
    final columns = GameDetailLayout(
      player: Rect.fromLTWH(
          (pane.width - videoWidth) / 2, 0, videoWidth, videoHeight),
      info: Rect.fromLTWH((pane.width - infoWidth) / 2, videoHeight, infoWidth,
          pane.height - videoHeight),
      metrics: m,
      scroll: false,
      settingsColumnWidth: settingsWidth,
    );
    onCandidate?.call('two-column', columns);
    final approved = identical(existing, stacked) &&
            (stacked.scroll ||
                stacked.metrics.minimumWidth > stacked.info.width)
        ? side
        : existing;
    return approved == null ||
            videoWidth * videoHeight >
                approved.player.width * approved.player.height + 1
        ? columns
        : approved;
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
          qualityWidth + iconSize + 2 * settingsPadding,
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
    final header = (height - fixedHeight)
        .clamp(headerHeight, maximumCoverWidth * 1.5 + gap + textHeight);
    final contentWidth = width - 2 * padding;
    final maxWidth = math.max(0.0, contentWidth);
    final beside = math.min(math.min(maximumCoverWidth, header / 1.5),
        math.max(0.0, contentWidth - titleMeasure - gap));
    final above = math.min(maxWidth, coverAbove(height));
    final useAbove = above > beside && above >= 32 * scale;
    return GameDetailMetrics(scale, scaler, direction, base,
        portraitAbove: useAbove,
        compact: compact,
        headerHeight: header,
        portraitWidth: useAbove ? above : math.max(32 * scale, beside));
  }

  static StrutStyle strut(TextStyle style) =>
      StrutStyle.fromTextStyle(style, forceStrutHeight: true);
  double get maximumCoverWidth => _availableCoverWidth(462).clamp(72.0, 110.0);
  double coverAbove(double paneHeight) =>
      _availableCoverWidth(paneHeight).clamp(0.0, maximumCoverWidth);
  double _availableCoverWidth(double paneHeight) =>
      (paneHeight - fixedHeight - gap - textHeight) / 1.5;
  double get padding => 11 * scale;
  double get gap => 8 * scale;
  double get iconSize => 21 * scale;
  double get portraitHeight => portraitWidth * 1.5;
  double get titleMeasure =>
      (compact ? 12.4 : 13.7) * scaler.scale(title.fontSize!);
  double get textHeight => titleHeight + 2 * smallHeight;
  double get controlHeight => math.max(48.0, actionHeight + 16);
  double get originHeight => smallHeight + gap / 2;
  double get buttonHeight => math.max(40.0, actionHeight + 14);
  // The visible button is centered inside a larger touch target.
  double get twoColumnControlsGap => 8 - (controlHeight - buttonHeight) / 2;
  double get twoColumnHeight => math.max(
      detailHeight(showSettings: false, showBack: false),
      padding + settingsHeight + twoColumnControlsGap + controlHeight);
  double get settingsPadding => 12 * scale;
  double get settingsLineGap => 2 * scale;
  double get settingsHeight =>
      math.max(48.0, 2 * smallHeight + actionHeight + 2 * settingsLineGap + 16);
  double get fixedHeight =>
      padding + 2 * gap + originHeight + 2 * controlHeight + settingsHeight;
  double get height => headerHeight + fixedHeight;

  double detailHeight({required bool showSettings, required bool showBack}) =>
      padding +
      headerHeight +
      gap +
      originHeight +
      controlHeight +
      (showSettings ? gap / 2 + settingsHeight : 0) +
      (showBack ? gap / 2 + controlHeight : 0);
}
