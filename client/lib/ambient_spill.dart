import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

typedef DisplayedArtwork = ({String gameId, Uint8List bytes});

/// The demo already renders this movement. Reuse its transform to sample the
/// same part of the source artwork without reading back the player surface.
Offset demoArtDrift(double progress) {
  final angle = progress * 2 * math.pi;
  return Offset(.027 * math.sin(angle), .018 * math.cos(angle));
}

const demoArtZoom = 1.12;

class AmbientArtwork {
  AmbientArtwork(this.size, this.rgba);

  static const resolution = 16;
  static const sampleCount = 5;
  static const maximumOpacity = .25;
  static final _cache = Expando<AmbientArtwork>();

  final Size size;
  final ByteData rgba;

  static Future<AmbientArtwork?> load(
      Uint8List bytes, bool Function() active) async {
    final cached = _cache[bytes];
    if (cached != null) return cached;
    final result = await _decode(bytes, active);
    if (result != null) _cache[bytes] = result;
    return result;
  }

  static Future<AmbientArtwork?> _decode(
      Uint8List bytes, bool Function() active) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      if (!active()) return null;
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (!active()) return null;
      final size =
          Size(descriptor.width.toDouble(), descriptor.height.toDouble());
      codec = await descriptor.instantiateCodec(
        targetWidth: resolution,
        targetHeight: resolution,
      );
      if (!active()) return null;
      image = (await codec.getNextFrame()).image;
      if (!active()) return null;
      final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
      return data == null ? null : AmbientArtwork(size, data);
    } catch (_) {
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }

  /// The player passes its fitted content size, excluding the black matte.
  List<Color> edge({
    required bool horizontal,
    required bool trailing,
    required Size content,
    double? demoProgress,
  }) {
    if (content.isEmpty) return List.filled(sampleCount, Colors.transparent);
    final animated = demoProgress != null;
    final crop =
        applyBoxFit(BoxFit.cover, size, content);
    final source = Alignment.center.inscribe(crop.source, Offset.zero & size);
    final drift = animated ? demoArtDrift(demoProgress) : Offset.zero;
    final zoom = animated ? demoArtZoom : 1.0;
    return List.generate(sampleCount, (index) {
      final along = (index + .5) / sampleCount;
      var red = 0.0, green = 0.0, blue = 0.0;
      for (final offset in const [-.07, 0.0, .07]) {
        for (final depth in const [.07, .16, .25]) {
          final nearEdge = trailing ? 1 - depth : depth;
          final x = horizontal ? nearEdge : along + offset;
          final y = horizontal ? along + offset : nearEdge;
          final sourceX =
              source.left + ((x - .5 - drift.dx) / zoom + .5) * source.width;
          final sourceY =
              source.top + ((y - .5 - drift.dy) / zoom + .5) * source.height;
          final ix = (sourceX / size.width * resolution)
              .floor()
              .clamp(0, resolution - 1);
          final iy = (sourceY / size.height * resolution)
              .floor()
              .clamp(0, resolution - 1);
          final pixel = (iy * resolution + ix) * 4;
          red += rgba.getUint8(pixel) / (9 * 255);
          green += rgba.getUint8(pixel + 1) / (9 * 255);
          blue += rgba.getUint8(pixel + 2) / (9 * 255);
        }
      }
      final light = .2126 * red + .7152 * green + .0722 * blue;
      final peak = math.max(red, math.max(green, blue));
      final strength = (peak * .9 + light * .1 - .035).clamp(0.0, 1.0);
      if (strength == 0) return Colors.transparent;
      final range = peak == 0 ? 1.0 : peak;
      return Color.from(
        alpha: strength * maximumOpacity,
        red: .17 + .67 * red / range,
        green: .17 + .67 * green / range,
        blue: .17 + .67 * blue / range,
      );
    }, growable: false);
  }
}

/// Lives behind the existing details and owns all sampling and interpolation.
class AmbientSpill extends StatefulWidget {
  const AmbientSpill({
    super.key,
    required this.gameId,
    required this.artwork,
    required this.enabled,
    required this.horizontal,
    required this.trailing,
    required this.playerSize,
    required this.videoAspect,
    required this.child,
    this.demoMotion,
    this.playerRect,
    this.bleedLeft = 0,
    this.bleedRight = 0,
  });

  final String gameId;
  final ValueListenable<DisplayedArtwork?> artwork;
  final bool enabled, horizontal, trailing;
  final Size playerSize;
  final Rect? playerRect;
  final double bleedLeft, bleedRight;
  final double videoAspect;
  final Animation<double>? demoMotion;
  final Widget child;

  @override
  State<AmbientSpill> createState() => _AmbientSpillState();
}

class _AmbientSpillState extends State<AmbientSpill>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final _animation = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 440),
    value: 1,
  );
  static const _clear = [
    Colors.transparent,
    Colors.transparent,
    Colors.transparent,
    Colors.transparent,
    Colors.transparent
  ];
  List<Color> _from = _clear, _to = _clear;
  AmbientArtwork? _artwork;
  Uint8List? _requestedBytes, _loadedBytes;
  Timer? _timer;
  (AmbientArtwork, bool, bool, Size, double?)? _lastSample;
  bool _active = false, _reduceMotion = false;
  int _request = 0;
  bool get _enabled =>
      widget.enabled &&
      (WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed) ==
          AppLifecycleState.resumed;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _sync();
    setState(() {});
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = MediaQuery.disableAnimationsOf(context);
    _sync();
  }

  @override
  void didUpdateWidget(AmbientSpill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.artwork != widget.artwork) {
      oldWidget.artwork.removeListener(_load);
      _active = false;
    }
    _sync();
  }

  void _sync() {
    if (!_enabled) {
      _stop();
      return;
    }
    if (!_active) {
      _active = true;
      widget.artwork.addListener(_load);
      if (!_reduceMotion && _animation.value < 1) _animation.forward();
    }
    _load();
    _updateTimer();
    _sample();
  }

  void _updateTimer() {
    if (_artwork != null && widget.demoMotion != null && !_reduceMotion) {
      _timer ??=
          Timer.periodic(const Duration(milliseconds: 200), (_) => _sample());
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _stop() {
    if (!_active) return;
    _active = false;
    _request++;
    widget.artwork.removeListener(_load);
    _timer?.cancel();
    _timer = null;
    _animation.stop();
    _requestedBytes = _loadedBytes;
  }

  Future<void> _load() async {
    final source = widget.artwork.value;
    if (!_active ||
        source == null ||
        source.gameId != widget.gameId ||
        identical(source.bytes, _requestedBytes)) return;
    _requestedBytes = source.bytes;
    final generation = ++_request;
    bool current() => mounted && _active && _enabled && generation == _request;
    final sampled = await AmbientArtwork.load(source.bytes, current);
    if (!current()) return;
    _loadedBytes = source.bytes;
    _artwork = sampled;
    _updateTimer();
    _sample();
  }

  List<Color> _current() => [
        for (var i = 0; i < _to.length; i++)
          Color.lerp(
              _from[i], _to[i], Curves.easeOut.transform(_animation.value))!,
      ];

  void _sample() {
    final artwork = _artwork;
    if (!_active || artwork == null) return;
    final motion = widget.demoMotion;
    final viewport = widget.playerSize;
    if (viewport.isEmpty) return;
    final aspect =
        motion == null ? viewport.aspectRatio : widget.videoAspect;
    final width = math.min(viewport.width, viewport.height * aspect);
    final size = Size(width, width / aspect);
    final progress = motion?.value;
    final request =
        (artwork, widget.horizontal, widget.trailing, size, progress);
    if (_lastSample == request) return;
    _lastSample = request;
    final next = artwork.edge(
      horizontal: widget.horizontal,
      trailing: widget.trailing,
      content: size,
      demoProgress: progress,
    );
    if (listEquals(next, _to)) return;
    _from = _current();
    _to = next;
    if (_reduceMotion) {
      _from = next;
      _animation.value = 1;
    } else {
      _animation.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _stop();
    WidgetsBinding.instance.removeObserver(this);
    _animation.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.passthrough,
        clipBehavior: Clip.none,
        children: [
          if (_enabled)
            Positioned(
              top: 0,
              bottom: 0,
              left: -widget.bleedLeft,
              right: -widget.bleedRight,
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const ValueKey('ambient-spill'),
                    painter: _SpillPainter(_animation, _current,
                        horizontal: widget.horizontal,
                        trailing: widget.trailing,
                        playerRect: widget.playerRect,
                        contentAspect: _contentAspect),
                  ),
                ),
              ),
            ),
          widget.child,
        ],
      );

  double? _contentAspect() => widget.demoMotion == null
      ? widget.playerSize.isEmpty ? null : widget.playerSize.aspectRatio
      : widget.videoAspect;
}

class _SpillPainter extends CustomPainter {
  _SpillPainter(Animation<double> animation, this.colors,
      {required this.horizontal,
      required this.trailing,
      required this.playerRect,
      required this.contentAspect})
      : super(repaint: animation);

  final List<Color> Function() colors;
  final bool horizontal, trailing;
  final Rect? playerRect;
  final double? Function() contentAspect;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = this.colors();
    final rect = Offset.zero & size;
    final frame = playerRect;
    final aspect = contentAspect();
    final content = frame == null || aspect == null
        ? rect
        : Alignment.center.inscribe(
            applyBoxFit(BoxFit.contain, Size(aspect, 1), frame.size)
                .destination,
            frame);
    final paint = Paint();
    for (var index = 0; index < colors.length; index++) {
      final color = colors[index];
      if (color.a == 0) continue;
      final region = (index + .5) / colors.length;
      final edge = trailing ? 0.0 : 1.0;
      final center = horizontal
          ? Offset(
              frame == null
                  ? size.width * edge
                  : (trailing ? content.right : content.left),
              content.top + content.height * region)
          : Offset(
              content.left + content.width * region,
              frame == null
                  ? size.height * edge
                  : (trailing ? content.bottom : content.top));
      final radiusX =
          horizontal ? math.min(255.0, size.width * .82) : content.width * .33;
      final radiusY = horizontal
          ? content.height * .32
          : math.min(300.0, size.height * .63);
      if (radiusX <= 0 || radiusY <= 0) return;
      canvas.save();
      canvas.clipRect(rect);
      canvas.translate(center.dx, center.dy);
      canvas.scale(radiusX, radiusY);
      paint.shader = ui.Gradient.radial(
        Offset.zero,
        1,
        [
          color,
          color.withValues(alpha: color.a * .27),
          color.withValues(alpha: 0)
        ],
        [0, .48, 1],
      );
      canvas.drawCircle(Offset.zero, 1, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_SpillPainter oldDelegate) => true;
}
