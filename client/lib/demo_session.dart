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

class StreamFormat {
  const StreamFormat(this.width, this.height, this.fps, this.bitrateMbps);

  final int width;
  final int height;
  final num fps;
  final num bitrateMbps;

  double get aspectRatio => width / height;

  String get summary =>
      '$width × $height · ${_displayNumber(fps)} Hz · ${_displayNumber(bitrateMbps)} Mbps';

  static String _displayNumber(num value) =>
      value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}

class InlineGamePlayer extends StatelessWidget {
  const InlineGamePlayer({
    super.key,
    required this.aspectRatio,
    required this.fullscreen,
    required this.artwork,
    required this.video,
    required this.details,
    this.onExpand,
  });

  static const transitionDuration = Duration(milliseconds: 320);
  final double aspectRatio;
  final bool fullscreen;
  final Widget artwork;
  final Widget? video;
  final Widget details;
  final VoidCallback? onExpand;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final duration = reduceMotion ? Duration.zero : transitionDuration;
    return LayoutBuilder(builder: (context, constraints) {
      final size = constraints.biggest;
      final height = math.min(size.width / aspectRatio, size.height * .52);
      final inline = Rect.fromCenter(
        center: Offset(size.width / 2, height / 2),
        width: height * aspectRatio,
        height: height,
      );
      final bounds = Offset.zero & size;
      return Stack(fit: StackFit.expand, children: [
        ExcludeSemantics(
          excluding: fullscreen,
          child: ExcludeFocus(
            excluding: fullscreen,
            child: IgnorePointer(
              ignoring: fullscreen,
              child: Padding(
                  padding: EdgeInsets.only(top: height), child: details),
            ),
          ),
        ),
        AnimatedPositioned.fromRect(
          duration: duration,
          curve: Curves.easeInOutCubic,
          rect: fullscreen ? bounds : inline,
          child: ClipRect(
            key: const ValueKey('game-player'),
            child: Semantics(
              button: onExpand != null && !fullscreen,
              label: onExpand != null && !fullscreen ? 'Expand player' : null,
              child: GestureDetector(
                onTap: fullscreen ? null : onExpand,
                behavior: HitTestBehavior.opaque,
                child: ColoredBox(
                  color: Colors.black,
                  child: Stack(fit: StackFit.expand, children: [
                    if (video != null)
                      Center(
                          child: AspectRatio(
                              aspectRatio: aspectRatio, child: video)),
                    IgnorePointer(
                        child: AnimatedOpacity(
                      duration: duration,
                      opacity: video == null ? 1 : 0,
                      child: artwork,
                    )),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ]);
    });
  }
}

class GameLaunchButton extends StatelessWidget {
  const GameLaunchButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.connecting = false,
    this.progress,
    this.closingAction = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool connecting;
  final double? progress;
  final bool closingAction;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final height =
        math.max(48.0, MediaQuery.textScalerOf(context).scale(18) + 24);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 232),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: FilledButton(
          autofocus: true,
          onPressed: onPressed,
          clipBehavior: Clip.antiAlias,
          style: FilledButton.styleFrom(
            padding: EdgeInsets.zero,
            disabledForegroundColor: Colors.white,
            backgroundColor: closingAction ? colorScheme.errorContainer : null,
            foregroundColor:
                closingAction ? colorScheme.onErrorContainer : null,
          ),
          child: Stack(fit: StackFit.expand, children: [
            if (connecting)
              ExcludeSemantics(
                  child: LinearProgressIndicator(
                minHeight: height,
                value: reduceMotion ? (progress ?? 0) : progress,
                color: const Color(0xff43578e),
                backgroundColor: const Color(0xff242d3f),
                borderRadius: BorderRadius.zero,
              )),
            Center(
                child: Semantics(
              liveRegion: connecting,
              child: Text(label, textAlign: TextAlign.center),
            )),
          ]),
        ),
      ),
    );
  }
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
    this.scene = const SizedBox.expand(),
  });

  final Animation<double> animation;
  final Rect? source;
  final Widget? previewScene;
  final Widget? player;
  final Widget scene;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: animation,
        child: scene,
        builder: (context, scene) =>
            LayoutBuilder(builder: (context, constraints) {
          final viewport = Offset.zero & constraints.biggest;
          final progress = animation.value;
          final artwork = source?.intersect(viewport) ?? Rect.zero;
          final transitioning =
              player != null && !artwork.isEmpty && progress < 1;
          final preview = previewScene;
          final previewProgress = androidExpandCurve.transform(progress);
          final zooming =
              transitioning && preview == null && progress < _zoomEnd;
          final revealing = transitioning && preview == null && !zooming;
          final pivot = artwork.center;
          var zoom = 0.0;
          var scale = 1.0;
          if (zooming) {
            final time = const Interval(_fadeEnd, _zoomEnd).transform(progress);
            zoom = (math.exp(3.25 * time) - 1) / (math.exp(3.25) - 1);
            final cover = math.max(
              math.max(pivot.dx, viewport.right - pivot.dx) /
                  (artwork.width / 2),
              math.max(pivot.dy, viewport.bottom - pivot.dy) /
                  (artwork.height / 2),
            );
            scale += (cover - 1) * zoom;
          }

          return ClipRect(
              child: Stack(fit: StackFit.expand, children: [
            IgnorePointer(
              ignoring: player != null,
              child: ExcludeFocus(
                excluding: player != null,
                child: ExcludeSemantics(
                  excluding: player != null,
                  child: Transform.scale(
                    scale: scale,
                    alignment: Alignment.topLeft,
                    origin: pivot,
                    child: Stack(fit: StackFit.expand, children: [
                      scene!,
                      if (zooming)
                        Positioned.fromRect(
                          rect: artwork,
                          child: ClipRRect(
                            key: const ValueKey('demo-launch-artwork'),
                            borderRadius:
                                BorderRadius.circular(14 * (1 - zoom) / scale),
                            child: ColoredBox(
                                color: Colors.black.withValues(
                              alpha: const Interval(0, _fadeEnd,
                                      curve: Curves.easeInOut)
                                  .transform(progress),
                            )),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
            if (player != null && (!transitioning || revealing))
              Positioned.fill(
                  child: IgnorePointer(
                ignoring: revealing,
                child: ExcludeFocus(
                  excluding: revealing,
                  child: KeyedSubtree(
                      key: const ValueKey('demo-fullscreen'), child: player!),
                ),
              )),
            if (revealing)
              Positioned.fill(
                  child: ColoredBox(
                key: const ValueKey('demo-launch-cover'),
                color: Colors.black.withValues(
                  alpha: 1 -
                      const Interval(_zoomEnd, 1, curve: Curves.easeOut)
                          .transform(progress),
                ),
              )),
            if (transitioning && preview != null)
              Positioned.fromRect(
                rect: Rect.lerp(artwork, viewport, previewProgress)!,
                child: ClipRRect(
                  borderRadius:
                      BorderRadius.circular(14 * (1 - previewProgress)),
                  child: preview,
                ),
              ),
            if (transitioning)
              const Positioned.fill(child: ModalBarrier(dismissible: false)),
          ]));
        }),
      );
}
