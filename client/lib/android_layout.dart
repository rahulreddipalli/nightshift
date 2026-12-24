import 'dart:math' as math;
import 'dart:ui' show DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';

/// Geometry in the safe viewport's coordinates, excluding separating folds.
class AndroidWindow {
  AndroidWindow(Size size, MediaQueryData media)
      : viewport = Offset.zero & size {
    final safeOffset = Offset(media.padding.left, media.padding.top);
    for (final feature in media.displayFeatures) {
      if (feature.type != DisplayFeatureType.hinge &&
          !(feature.type == DisplayFeatureType.fold &&
              feature.state == DisplayFeatureState.postureHalfOpened)) {
        continue;
      }
      final hinge = feature.bounds.shift(-safeOffset);
      if (hinge.height >= size.height * .8 &&
          hinge.left > 0 &&
          hinge.right < size.width) {
        final left = Rect.fromLTRB(0, 0, hinge.left, size.height);
        final right = Rect.fromLTRB(hinge.right, 0, size.width, size.height);
        if (left.width >= 320 && right.width >= 320 && size.height >= 480) {
          primary = left;
          secondary = right;
        } else {
          primary = left.width >= right.width ? left : right;
        }
        return;
      }
      if (hinge.width >= size.width * .8 &&
          hinge.top > 0 &&
          hinge.bottom < size.height) {
        final upper = Rect.fromLTRB(0, 0, size.width, hinge.top);
        final lower = Rect.fromLTRB(0, hinge.bottom, size.width, size.height);
        primary = upper.height >= lower.height ? upper : lower;
        separatedHorizontally = true;
        return;
      }
    }
    primary = viewport;
  }

  final Rect viewport;
  late final Rect primary;
  Rect? secondary;
  bool separatedHorizontally = false;

  bool get compactLandscape => primary.height < 480 && primary.width >= 480;
  bool get roomy =>
      secondary != null ||
      (!separatedHorizontally && primary.width >= 720 && primary.height >= 480);
  bool get fullScreenSettings =>
      compactLandscape && secondary == null && !separatedHorizontally;
  Rect get trailing => secondary ?? primary;
}

/// The right-aligned panel fits inside a single safe pane in every posture.
Rect androidBubbleBounds(Rect pane, {double maxWidth = 480}) {
  final horizontalInset = math.min(16.0, pane.width / 4);
  final topInset = math.min(12.0, pane.height / 4);
  final bottomInset = math.min(16.0, pane.height / 4);
  final right = pane.right - horizontalInset;
  final width = math.min(pane.width - 2 * horizontalInset, maxWidth);
  return Rect.fromLTRB(
      right - width, pane.top + topInset, right, pane.bottom - bottomInset);
}

const androidBubbleRadius = 22.0;
const androidExpandCurve = Curves.easeOutCubic;

Duration androidExpandDuration(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : const Duration(milliseconds: 260);

/// Keep the settings subtree at the same position in the widget tree on resize.
/// The route owns focus and Back while the bounds adapt independently.
class AndroidSettingsPanel extends StatelessWidget {
  const AndroidSettingsPanel(
      {super.key, required this.animation, required this.child, this.anchor});

  final Animation<double> animation;
  final Widget child;
  final Rect? Function()? anchor;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return SafeArea(
      child: LayoutBuilder(builder: (context, limits) {
        final window = AndroidWindow(limits.biggest, media);
        final fullPage =
            limits.maxWidth < 600 && limits.maxHeight > limits.maxWidth;
        final panel = fullPage
            ? window.viewport
            : androidBubbleBounds(window.trailing,
                maxWidth: window.fullScreenSettings ? double.infinity : 480);
        return Stack(children: [
          Positioned.fill(
              child: GestureDetector(
            excludeFromSemantics: true,
            onTap: () => Navigator.of(context).pop(),
            child: const ColoredBox(color: Color(0x66000000)),
          )),
          AnimatedBuilder(
            animation: animation,
            child: child,
            builder: (context, child) {
              final progress = androidExpandCurve.transform(animation.value);
              final button = anchor?.call();
              final source = button != null && window.viewport.overlaps(button)
                  ? button
                  : Rect.fromLTWH(panel.right - 48, panel.top, 48, 48);
              return Positioned.fromRect(
                rect: Rect.lerp(source, panel, progress)!,
                child: ClipRRect(
                  key: const ValueKey('android-settings-panel'),
                  borderRadius: BorderRadius.circular(fullPage
                      ? androidBubbleRadius * (1 - progress)
                      : androidBubbleRadius),
                  child: ColoredBox(
                    color: Theme.of(context).colorScheme.surface,
                    child: OverflowBox(
                      alignment: Alignment.topRight,
                      minWidth: panel.width,
                      maxWidth: panel.width,
                      minHeight: panel.height,
                      maxHeight: panel.height,
                      child: Opacity(opacity: progress, child: child),
                    ),
                  ),
                ),
              );
            },
          ),
        ]);
      }),
    );
  }
}
