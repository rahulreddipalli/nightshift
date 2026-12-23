import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'android_layout.dart';
import 'artwork.dart';
import 'demo.dart';
import 'models.dart';

class DemoScene extends StatelessWidget {
  const DemoScene({super.key, required this.game, required this.motion});

  final Game game;
  final Animation<double> motion;

  @override
  Widget build(BuildContext context) {
    final art = demoTitle(game)?.art ?? 0;
    return RepaintBoundary(
      child: ClipRect(
        child: AnimatedBuilder(
          animation: motion,
          child: GameArtwork(game: game),
          builder: (context, artwork) {
            final progress = motion.value;
            final angle = progress * 2 * math.pi;
            return Stack(fit: StackFit.expand, children: [
              FractionalTranslation(
                translation:
                    Offset(0.027 * math.sin(angle), 0.018 * math.cos(angle)),
                child: Transform.scale(scale: 1.12, child: artwork),
              ),
              CustomPaint(painter: _Atmosphere(progress, art)),
            ]);
          },
        ),
      ),
    );
  }
}

class _Atmosphere extends CustomPainter {
  const _Atmosphere(this.progress, this.art);
  final double progress;
  final int art;

  static const colors = [
    Color(0xffaec3ff),
    Color(0xfffdd59e),
    Color(0xffbef1ff),
    Color(0xffffa86a),
    Color(0xffb1f8e0),
    Color(0xfffbdcf1),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final rain = art == 0;
    final paint = Paint()
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    for (var i = 0; i < (rain ? 48 : 23); i++) {
      final x = ((i * 0.618 + progress * (rain ? 1 : 2)) % 1) * size.width;
      final y = ((i * 0.287 + progress * (rain ? 5 : 1)) % 1) * size.height;
      final fade = math.sin(math.pi * x / size.width) *
          math.sin(math.pi * y / size.height);
      paint.color = colors[art]
          .withValues(alpha: (rain ? 0.30 : 0.52) * fade.clamp(0, 1));
      if (rain) {
        canvas.drawLine(Offset(x, y), Offset(x + 3, y + 7 + i % 12), paint);
      } else {
        canvas.drawCircle(Offset(x, y), 0.6 + i % 3 * 0.37, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Atmosphere oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.art != art;
}

const demoLaunchDuration = Duration(milliseconds: 1700);
const _fadeEnd = 550 / 1700;
const _zoomEnd = 1500 / 1700;

class DemoPlayerTransition extends StatelessWidget {
  const DemoPlayerTransition({
    super.key,
    required this.animation,
    required this.source,
    required this.previewScene,
    required this.player,
  });

  final Animation<double> animation;
  final Rect? source;
  final Widget? previewScene;
  final Widget player;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation,
        child:
            KeyedSubtree(key: const ValueKey('demo-fullscreen'), child: player),
        builder: (context, player) {
          final start = source;
          final progress = animation.value;
          if (start == null || progress == 1) return player!;
          return LayoutBuilder(builder: (context, constraints) {
            final viewport = Offset.zero & constraints.biggest;
            final visibleStart = start.intersect(viewport);
            if (visibleStart.isEmpty) return player!;
            final preview = previewScene;
            if (preview != null) {
              final amount = androidExpandCurve.transform(progress);
              return Stack(children: [
                const Positioned.fill(child: ModalBarrier(dismissible: false)),
                Positioned.fromRect(
                  rect: Rect.lerp(visibleStart, viewport, amount)!,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14 * (1 - amount)),
                    child: preview,
                  ),
                ),
              ]);
            }

            final zoomTime =
                const Interval(_fadeEnd, _zoomEnd).transform(progress);
            final zoom = (math.exp(3.25 * zoomTime) - 1) / (math.exp(3.25) - 1);
            final pivot = visibleStart.center;
            final cover = math.max(
              math.max(pivot.dx, viewport.right - pivot.dx) /
                  (visibleStart.width / 2),
              math.max(pivot.dy, viewport.bottom - pivot.dy) /
                  (visibleStart.height / 2),
            );
            final scale = 1 + (cover - 1) * zoom;
            final fade = const Interval(0, _fadeEnd, curve: Curves.easeInOut)
                .transform(progress);
            final reveal = const Interval(_zoomEnd, 1, curve: Curves.easeOut)
                .transform(progress);

            return Stack(children: [
              const Positioned.fill(child: ModalBarrier(dismissible: false)),
              if (progress >= _zoomEnd)
                Positioned.fill(
                    child: IgnorePointer(child: ExcludeFocus(child: player!))),
              Positioned.fromRect(
                rect: Rect.fromCenter(
                  center: pivot,
                  width: visibleStart.width * scale,
                  height: visibleStart.height * scale,
                ),
                child: ClipRRect(
                  key: const ValueKey('demo-launch-artwork'),
                  borderRadius: BorderRadius.circular(14 * (1 - zoom)),
                  child: ColoredBox(
                      color:
                          Colors.black.withValues(alpha: fade * (1 - reveal))),
                ),
              ),
            ]);
          });
        },
      );
}
