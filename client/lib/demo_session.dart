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

class DemoPlayerTransition extends StatelessWidget {
  const DemoPlayerTransition({
    super.key,
    required this.animation,
    required this.source,
    required this.artwork,
    required this.resuming,
    required this.player,
  });

  final Animation<double> animation;
  final Rect? source;
  final Widget artwork;
  final bool resuming;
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
            final expand = resuming
                ? progress
                : const Interval(0.30, 0.82).transform(progress);
            final amount = androidExpandCurve.transform(expand);
            final shape = BorderRadius.circular(14 * (1 - amount));
            final rect = Rect.lerp(visibleStart, viewport, amount)!;
            final reveal = const Interval(0.82, 1).transform(progress);
            return Stack(children: [
              const Positioned.fill(child: ModalBarrier(dismissible: false)),
              if (!resuming && reveal > 0)
                Positioned.fill(
                    child: IgnorePointer(child: ExcludeFocus(child: player!))),
              Positioned.fromRect(
                  rect: rect,
                  child: ClipRRect(
                    borderRadius: shape,
                    child: resuming
                        ? artwork
                        : Stack(fit: StackFit.expand, children: [
                            if (progress < 0.30) artwork,
                            ColoredBox(
                                color: Colors.black.withValues(
                              alpha: progress < 0.30
                                  ? progress / 0.30
                                  : 1 - reveal,
                            )),
                          ]),
                  )),
            ]);
          });
        },
      );
}
