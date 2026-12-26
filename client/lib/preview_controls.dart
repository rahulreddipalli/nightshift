import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Simulates input mode and controller controls for the host-free demo.
class PreviewControls extends StatefulWidget {
  const PreviewControls({
    super.key,
    required this.aspectRatio,
    required this.fullscreen,
    required this.onToggle,
    this.physicalController = false,
  });

  static const cell = 72.0;
  static const clearance = 4.0;
  final double aspectRatio;
  final bool fullscreen;
  final VoidCallback onToggle;
  final bool physicalController;

  @override
  State<PreviewControls> createState() => _PreviewControlsState();
}

class _PreviewControlsState extends State<PreviewControls> {
  final _pointers = <int>{};
  final _keyboard = FocusNode();
  final _text = TextEditingController();
  Timer? _hide;
  bool _visible = false, _gamepad = false;
  Offset? _dragCenter;
  int _mode = 0;
  Offset _preferred = const Offset(1, 1);

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || _pointers.isNotEmpty) return;
    setState(() {
      _mode = (prefs.getInt('demo.pill.mode') ?? 0).clamp(0, 2);
      _preferred = Offset(prefs.getDouble('demo.pill.x') ?? 1,
          prefs.getDouble('demo.pill.y') ?? 1);
    });
  }

  Future<void> _save() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('demo.pill.mode', _mode);
    await prefs.setDouble('demo.pill.x', _preferred.dx);
    await prefs.setDouble('demo.pill.y', _preferred.dy);
  }

  @override
  void didUpdateWidget(PreviewControls oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.physicalController) _gamepad = false;
  }

  void _scheduleHide() {
    _hide?.cancel();
    if (_pointers.isNotEmpty) return;
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  void _release(PointerEvent event) {
    _pointers.remove(event.pointer);
    _scheduleHide();
  }

  @override
  void dispose() {
    _hide?.cancel();
    _keyboard.dispose();
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Offset.zero & constraints.biggest;
          const edge = PreviewControls.clearance;
          const extent = PreviewControls.cell;
          final count = widget.physicalController ? 3 : 4;
          final length = count * extent;
          final width =
              math.min(viewport.height * widget.aspectRatio, viewport.width);
          final video = Rect.fromCenter(
              center: viewport.center,
              width: width,
              height: width / widget.aspectRatio);
          final bands = [
            (
              Rect.fromLTRB(video.right, 0, viewport.right, viewport.bottom),
              true
            ),
            (
              Rect.fromLTRB(0, video.bottom, viewport.right, viewport.bottom),
              false
            ),
            (Rect.fromLTRB(0, 0, video.left, viewport.bottom), true),
            (Rect.fromLTRB(0, 0, viewport.right, video.top), false),
          ];
          final target = Offset(
              _preferred.dx * viewport.width, _preferred.dy * viewport.height);
          (Offset, Size)? placement;
          var vertical = false;
          double distance = double.infinity;
          for (final (region, axis) in bands) {
            final size = axis ? Size(extent, length) : Size(length, extent);
            if (region.width < size.width + 2 * edge ||
                region.height < size.height + 2 * edge) continue;
            final position = _fit(region.deflate(edge), size, target);
            final score =
                (position + size.center(Offset.zero) - target).distanceSquared;
            if (score >= distance) continue;
            distance = score;
            placement = (position, size);
            vertical = axis;
          }
          double cell = extent;
          if (placement == null) {
            final safe = viewport.deflate(edge);
            if (safe.isEmpty) return const SizedBox.shrink();
            vertical = safe.width < length &&
                safe.height >= length &&
                safe.width >= extent;
            if (!vertical && (safe.width < length || safe.height < extent)) {
              // Tiny inline demo viewports still need an accessible fullscreen
              // escape. Compact only the overlay, never a letterbox candidate.
              vertical = safe.height > safe.width;
              cell = math.min(
                  extent,
                  vertical
                      ? math.min(safe.height / count, safe.width)
                      : math.min(safe.width / count, safe.height));
            }
            if (cell < 32) return const SizedBox.shrink();
            final size =
                vertical ? Size(cell, cell * count) : Size(cell * count, cell);
            placement = (_fit(safe, size, target), size);
          }
          final (position, pillSize) = placement;
          final actions = [
            (
              ['Touchpad', 'Touchscreen', 'Touch mouse disabled'][_mode],
              [
                Icons.laptop_outlined,
                Icons.pan_tool_alt_outlined,
                Icons.mouse_outlined
              ][_mode],
              () {
                setState(() => _mode = (_mode + 1) % 3);
                unawaited(_save());
              }
            ),
            (
              'Keyboard',
              Icons.keyboard_outlined,
              () => _keyboard.requestFocus()
            ),
            if (!widget.physicalController)
              (
                'Virtual gamepad',
                _gamepad ? Icons.sports_esports : Icons.sports_esports_outlined,
                () => setState(() => _gamepad = !_gamepad)
              ),
            (
              widget.fullscreen ? 'Minimise preview' : 'Maximise preview',
              widget.fullscreen ? Icons.fullscreen_exit : Icons.fullscreen,
              widget.onToggle
            ),
          ];
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (event) {
              _pointers.add(event.pointer);
              _hide?.cancel();
              if (!_visible) setState(() => _visible = true);
            },
            onPointerUp: _release,
            onPointerCancel: _release,
            child: Stack(children: [
              Positioned(
                  width: 0,
                  height: 0,
                  child: ExcludeSemantics(
                    child: EditableText(
                        controller: _text,
                        focusNode: _keyboard,
                        style: const TextStyle(fontSize: 14),
                        cursorColor: Colors.white,
                        backgroundCursorColor: Colors.transparent,
                        onChanged: (_) => _text.clear()),
                  )),
              Positioned(
                left: position.dx,
                top: position.dy,
                child: IgnorePointer(
                  ignoring: !_visible,
                  child: AnimatedOpacity(
                    opacity: _visible ? .5 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    child: GestureDetector(
                      onPanStart: (_) =>
                          _dragCenter = position + pillSize.center(Offset.zero),
                      onPanUpdate: (event) {
                        final center = _dragCenter! + event.delta;
                        _dragCenter = center;
                        setState(() => _preferred = Offset(
                            (center.dx / viewport.width).clamp(0, 1),
                            (center.dy / viewport.height).clamp(0, 1)));
                      },
                      onPanEnd: (_) {
                        _dragCenter = null;
                        unawaited(_save());
                      },
                      onPanCancel: () => _dragCenter = null,
                      child: Material(
                        key: const ValueKey('gameplay-pill'),
                        color: const Color(0xff303030),
                        shape: const StadiumBorder(),
                        clipBehavior: Clip.antiAlias,
                        child: Flex(
                          direction: vertical ? Axis.vertical : Axis.horizontal,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final (label, icon, callback) in actions)
                              SizedBox.square(
                                  dimension: cell,
                                  child: IconButton(
                                    key: icon == Icons.fullscreen ||
                                            icon == Icons.fullscreen_exit
                                        ? const ValueKey(
                                            'preview-viewport-toggle')
                                        : null,
                                    tooltip: label,
                                    padding: EdgeInsets.zero,
                                    onPressed: callback,
                                    icon: switch (label) {
                                      'Touchpad' ||
                                      'Touch mouse disabled' =>
                                        SizedBox.square(
                                            dimension: cell / 2,
                                            child: CustomPaint(
                                                painter: _MouseIcon(
                                                    disabled: _mode == 2))),
                                      _ => Icon(icon,
                                          color: Colors.white, size: cell / 2),
                                    },
                                  )),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          );
        },
      );

  static Offset _fit(Rect region, Size size, Offset center) => Offset(
      (center.dx - size.width / 2)
          .clamp(region.left, region.right - size.width),
      (center.dy - size.height / 2)
          .clamp(region.top, region.bottom - size.height));
}

class _MouseIcon extends CustomPainter {
  const _MouseIcon({required this.disabled});
  final bool disabled;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 24, size.height / 24);
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    if (disabled) {
      canvas.drawRRect(
          RRect.fromLTRBR(6, 3, 18, 21, const Radius.circular(6)), stroke);
      canvas.drawLine(const Offset(12, 4), const Offset(12, 9), stroke);
      canvas.drawLine(const Offset(3, 3), const Offset(21, 21), stroke);
    } else {
      canvas.drawRRect(
          RRect.fromLTRBR(3, 4, 21, 20, const Radius.circular(2)), stroke);
      canvas.drawLine(const Offset(3, 15), const Offset(21, 15), stroke);
      canvas.drawLine(const Offset(12, 15), const Offset(12, 20), stroke);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MouseIcon oldDelegate) =>
      disabled != oldDelegate.disabled;
}
