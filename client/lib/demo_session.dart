import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import 'android_layout.dart';
import 'ambient_spill.dart';
import 'artwork.dart';
import 'echo_material.dart';
import 'game_detail_layout.dart';
import 'game_catalog.dart';
import 'models.dart';

class DemoScene extends StatelessWidget {
  const DemoScene({super.key, required this.game, required this.motion});

  final Game game;
  final Animation<double> motion;

  @override
  Widget build(BuildContext context) {
    final art = (game.steamAppId ?? 0) % _Atmosphere.colors.length;
    return RepaintBoundary(
      child: ClipRect(
        child: AnimatedBuilder(
          animation: motion,
          child: GameArtwork(game: game, asset: GameAsset.landscape),
          builder: (context, artwork) {
            final progress = motion.value;
            return Stack(fit: StackFit.expand, children: [
              FractionalTranslation(
                translation: demoArtDrift(progress),
                child: Transform.scale(scale: demoArtZoom, child: artwork),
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
  const StreamFormat(this.width, this.height, this.fps, this.bitrateMbps,
      {this.encoding = 'Auto', this.hdr = false});

  final int width;
  final int height;
  final num fps;
  final num bitrateMbps;
  final String encoding;
  final bool hdr;

  String get dimensions => '$width × $height × ${_displayNumber(fps)}Hz';
  String get videoQuality =>
      '$encoding · ${_displayNumber(bitrateMbps)} Mbps · ${hdr ? "HDR" : "SDR"}';

  double get aspectRatio => width / height;

  static String _displayNumber(num value) =>
      value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}

class InlineGamePlayer extends StatelessWidget {
  const InlineGamePlayer({
    super.key,
    required this.aspectRatio,
    required this.fullscreen,
    required this.video,
    this.artwork,
    required this.details,
    this.keepArtworkSize = false,
    this.detailLayout,
    this.controls,
    this.inlinePane,
    this.artworkBoundsKey,
    this.instantFullscreen = false,
    this.onVideoPainted,
  });

  static const transitionDuration = Duration(milliseconds: 320);
  static const artworkRadius = 12.0;

  static bool usesLandscapeDetails(Size pane) =>
      pane.width >= 360 && pane.width > pane.height;
  final double aspectRatio;
  final bool fullscreen;
  final Widget? video;
  final Widget? artwork;
  final Widget details;
  final GameDetailLayout? detailLayout;
  final Widget? controls;
  final bool keepArtworkSize;
  final Rect? inlinePane;
  final GlobalKey? artworkBoundsKey;
  final bool instantFullscreen;
  final VoidCallback? onVideoPainted;

  @override
  Widget build(BuildContext context) {
    final duration =
        instantFullscreen || MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : transitionDuration;
    return TweenAnimationBuilder<double>(
      tween: Tween(end: fullscreen ? 1 : 0),
      duration: duration,
      curve: Curves.easeInOutCubic,
      builder: (context, expansion, _) => ClipRect(
        child: _GamePageLayout(
          aspectRatio: artwork == null ? aspectRatio : 16 / 9,
          expansion: expansion,
          keepArtworkSize: keepArtworkSize,
          detailLayout: detailLayout,
          inlinePane: inlinePane,
          previewScale:
              MediaQuery.textScalerOf(context).scale(1).clamp(1, 3).toDouble(),
          children: [
            ExcludeSemantics(
              excluding: fullscreen,
              child: ExcludeFocus(
                excluding: fullscreen,
                child: IgnorePointer(ignoring: fullscreen, child: details),
              ),
            ),
            ClipRRect(
              key: const ValueKey('game-player'),
              borderRadius: BorderRadius.circular(
                keepArtworkSize && video == null ? artworkRadius : 0,
              ),
              child: SizedBox.expand(
                key: artworkBoundsKey,
                child: Stack(fit: StackFit.expand, children: [
                  ColoredBox(
                    color: Colors.black,
                    child: _PlayerLayers(
                      artwork: artwork,
                      skipArtworkFade: instantFullscreen,
                      video: video == null
                          ? null
                          : _VideoPaintSignal(
                              onPainted: onVideoPainted,
                              child: video!,
                            ),
                      aspectRatio: aspectRatio,
                    ),
                  ),
                  if (controls != null) controls!,
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _VideoPaintSignal extends SingleChildRenderObjectWidget {
  const _VideoPaintSignal({required this.onPainted, required super.child});

  final VoidCallback? onPainted;

  @override
  _RenderVideoPaintSignal createRenderObject(BuildContext context) =>
      _RenderVideoPaintSignal()..onPainted = onPainted;

  @override
  void updateRenderObject(
      BuildContext context, _RenderVideoPaintSignal renderObject) {
    renderObject.onPainted = onPainted;
  }
}

class _RenderVideoPaintSignal extends RenderProxyBox {
  VoidCallback? onPainted;

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    final callback = onPainted;
    if (callback == null || size.isEmpty) return;
    onPainted = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) callback();
    });
  }
}

class _PlayerLayers extends StatefulWidget {
  const _PlayerLayers(
      {required this.artwork,
      required this.video,
      required this.aspectRatio,
      required this.skipArtworkFade});

  final Widget? artwork;
  final Widget? video;
  final double aspectRatio;
  final bool skipArtworkFade;

  @override
  State<_PlayerLayers> createState() => _PlayerLayersState();
}

class _PlayerLayersState extends State<_PlayerLayers> {
  Widget? _lastVideo;
  double? _lastVideoAspect;

  @override
  void didUpdateWidget(covariant _PlayerLayers oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.video == null && widget.artwork != null) {
      if (oldWidget.video != null) _lastVideoAspect = oldWidget.aspectRatio;
      _lastVideo = oldWidget.video ?? _lastVideo;
    } else {
      _lastVideo = null;
      _lastVideoAspect = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final video = widget.video ?? (reducedMotion ? null : _lastVideo);
    return Stack(fit: StackFit.expand, children: [
      if (video != null)
        Center(
            child: AspectRatio(
                aspectRatio: _lastVideoAspect ?? widget.aspectRatio,
                child: video)),
      if (widget.artwork != null)
        IgnorePointer(
          child: AnimatedOpacity(
            opacity: widget.video == null ? 1 : 0,
            duration: reducedMotion || widget.skipArtworkFade
                ? Duration.zero
                : const Duration(milliseconds: 500),
            curve: Curves.easeInOut,
            onEnd: reducedMotion
                ? null
                : () {
                    if (widget.video == null && _lastVideo != null) {
                      setState(() {
                        _lastVideo = null;
                        _lastVideoAspect = null;
                      });
                    }
                  },
            child: widget.artwork,
          ),
        ),
    ]);
  }
}

class _GamePageLayout extends MultiChildRenderObjectWidget {
  const _GamePageLayout({
    required this.aspectRatio,
    required this.expansion,
    required this.previewScale,
    required this.keepArtworkSize,
    required this.detailLayout,
    required this.inlinePane,
    required super.children,
  });

  final double aspectRatio;
  final double expansion;
  final double previewScale;
  final bool keepArtworkSize;
  final GameDetailLayout? detailLayout;
  final Rect? inlinePane;

  @override
  _RenderGamePage createRenderObject(BuildContext context) => _RenderGamePage(
      aspectRatio,
      expansion,
      previewScale,
      keepArtworkSize,
      inlinePane,
      detailLayout);

  @override
  void updateRenderObject(BuildContext context, _RenderGamePage renderObject) {
    renderObject.updateGeometry(aspectRatio, expansion, previewScale,
        keepArtworkSize, inlinePane, detailLayout);
  }
}

class _GamePageParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderGamePage extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _GamePageParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _GamePageParentData> {
  _RenderGamePage(this._aspectRatio, this._expansion, this._previewScale,
      this._keepArtworkSize, this._inlinePane, this._detailLayout);

  static const _previewLimit = .7;

  double _aspectRatio;
  double _expansion;
  double _previewScale;
  bool _keepArtworkSize;
  Rect? _inlinePane;
  GameDetailLayout? _detailLayout;

  void updateGeometry(double aspectRatio, double expansion, double previewScale,
      bool keepArtworkSize, Rect? inlinePane, GameDetailLayout? detailLayout) {
    if (aspectRatio == _aspectRatio &&
        expansion == _expansion &&
        previewScale == _previewScale &&
        keepArtworkSize == _keepArtworkSize &&
        inlinePane == _inlinePane &&
        detailLayout == _detailLayout) return;
    _aspectRatio = aspectRatio;
    _expansion = expansion;
    _previewScale = previewScale;
    _keepArtworkSize = keepArtworkSize;
    _inlinePane = inlinePane;
    _detailLayout = detailLayout;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GamePageParentData) {
      child.parentData = _GamePageParentData();
    }
  }

  @override
  void performLayout() {
    size = constraints.biggest;
    final details = firstChild!;
    final player = childAfter(details)!;
    final pane = _inlinePane ?? (Offset.zero & size);
    final geometry = _detailLayout;
    if (geometry != null) {
      details.layout(BoxConstraints.tight(geometry.info.size));
      _position(details, pane.topLeft + geometry.info.topLeft);
      final frame = Rect.lerp(
          geometry.player.shift(pane.topLeft), Offset.zero & size, _expansion)!;
      player.layout(BoxConstraints.tight(frame.size));
      _position(player, frame.topLeft);
      return;
    }
    final stackedDetailsWidth = math.min(pane.width, 720.0);
    final preferredHeight =
        math.min(pane.width / _aspectRatio, pane.height * _previewLimit) /
            _previewScale;
    final requiredHeight = _keepArtworkSize
        ? 0.0
        : details.getMaxIntrinsicHeight(stackedDetailsWidth);
    final sideBySide = _keepArtworkSize
        ? InlineGamePlayer.usesLandscapeDetails(pane.size)
        : pane.width > pane.height &&
            (pane.height < 480 ||
                preferredHeight + requiredHeight > pane.height);
    final minimumInfoWidth = math.min(
      240.0 + (_previewScale - 1) * 72,
      math.max(0.0, pane.width - 144),
    );
    var sideDetailsWidth = _keepArtworkSize
        ? math.max(minimumInfoWidth, pane.width - pane.height * _aspectRatio)
        : math.max(
            pane.width * (1 - _previewLimit), math.min(220.0, pane.width / 2));
    if (!_keepArtworkSize &&
        sideBySide &&
        details.getMaxIntrinsicHeight(sideDetailsWidth) > pane.height) {
      sideDetailsWidth = pane.width / 2;
    }

    final mediaColumn = pane.width - sideDetailsWidth;
    final sideArtworkWidth = _keepArtworkSize
        ? math.min(mediaColumn, pane.height * _aspectRatio)
        : mediaColumn;
    final sideArtworkHeight =
        _keepArtworkSize ? sideArtworkWidth / _aspectRatio : pane.height;
    final stackedArtworkHeight = _keepArtworkSize
        ? math.min(pane.width / _aspectRatio, pane.height * _previewLimit)
        : math.min(
            preferredHeight, math.max(0.0, pane.height - requiredHeight));
    final stackedArtworkWidth =
        _keepArtworkSize ? stackedArtworkHeight * _aspectRatio : pane.width;
    final inline = sideBySide
        ? Rect.fromLTWH(
            (mediaColumn - sideArtworkWidth) / 2,
            (pane.height - sideArtworkHeight) / 2,
            sideArtworkWidth,
            sideArtworkHeight,
          )
        : Rect.fromLTWH(
            (pane.width - stackedArtworkWidth) / 2,
            0,
            stackedArtworkWidth,
            stackedArtworkHeight,
          );
    final detailsWidth = sideBySide ? sideDetailsWidth : stackedDetailsWidth;
    final detailsOffset = sideBySide
        ? Offset(mediaColumn, 0)
        : Offset((pane.width - detailsWidth) / 2, inline.bottom);
    final detailsHeight = pane.height - detailsOffset.dy;

    details.layout(
        BoxConstraints.tightFor(width: detailsWidth)
            .copyWith(maxHeight: detailsHeight),
        parentUsesSize: true);
    _position(details, pane.topLeft + detailsOffset);

    final frame =
        Rect.lerp(inline.shift(pane.topLeft), Offset.zero & size, _expansion)!;
    player.layout(BoxConstraints.tight(frame.size));
    _position(player, frame.topLeft);
  }

  void _position(RenderBox child, Offset offset) {
    (child.parentData! as _GamePageParentData).offset = offset;
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    if (_expansion == 1) {
      final player = lastChild!;
      final data = player.parentData! as _GamePageParentData;
      context.paintChild(player, offset + data.offset);
    } else {
      defaultPaint(context, offset);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class GameLaunchButton extends StatelessWidget {
  const GameLaunchButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.connecting = false,
    this.progress,
    this.closingAction = false,
    this.compactStyle,
    this.visibleHeight,
    this.leading,
    this.secondary = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool connecting;
  final double? progress;
  final bool closingAction;
  final TextStyle? compactStyle;
  final double? visibleHeight;
  final IconData? leading;
  final bool secondary;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final height = compactStyle == null
        ? math.max(48.0, MediaQuery.textScalerOf(context).scale(18) + 24)
        : double.infinity;
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final labelColor = onPressed == null
        ? Colors.white
        : secondary
            ? accent
            : closingAction
                ? colorScheme.onErrorContainer
                : colorScheme.onPrimary;
    return SizedBox(
      width: double.infinity,
      height: height,
      child: FilledButton(
        autofocus: !secondary,
        onPressed: onPressed,
        clipBehavior: Clip.antiAlias,
        style: FilledButton.styleFrom(
          padding: EdgeInsets.zero,
          disabledForegroundColor: Colors.white,
          backgroundColor: visibleHeight != null
              ? Colors.transparent
              : closingAction
                  ? colorScheme.errorContainer
                  : null,
          disabledBackgroundColor:
              visibleHeight != null ? Colors.transparent : null,
          foregroundColor: closingAction ? colorScheme.onErrorContainer : null,
        ),
        child: Center(
          child: SizedBox(
              height: visibleHeight ?? double.infinity,
              width: double.infinity,
              child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: ColoredBox(
                      color: visibleHeight == null
                          ? Colors.transparent
                          : secondary
                              ? (onPressed == null ? surface : raised)
                              : closingAction
                                  ? colorScheme.errorContainer
                                  : onPressed == null
                                      ? colorScheme.surfaceContainerHighest
                                      : colorScheme.primary,
                      child: Stack(fit: StackFit.expand, children: [
                        if (connecting)
                          ExcludeSemantics(
                              child: LinearProgressIndicator(
                            minHeight: 1,
                            value: reduceMotion ? (progress ?? 0) : progress,
                            color: launchProgress,
                            backgroundColor: launchTrack,
                            borderRadius: BorderRadius.zero,
                          )),
                        Center(
                            child: Semantics(
                          liveRegion: connecting,
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            if (leading != null) ...[
                              Icon(leading,
                                  size: (compactStyle?.fontSize ?? 14) + 4,
                                  color: labelColor),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                                child: Text(label,
                                    textAlign: TextAlign.center,
                                    style: (compactStyle ??
                                            Theme.of(context)
                                                .textTheme
                                                .labelLarge)
                                        ?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: labelColor,
                                    ))),
                          ]),
                        )),
                      ])))),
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
