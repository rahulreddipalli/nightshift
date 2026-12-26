import 'dart:async';

import 'package:flutter/material.dart';

/// The demo preview offers the same viewport control as native gameplay.
/// Remote input controls are available only in the native playback activity.
class PreviewControls extends StatefulWidget {
  const PreviewControls({
    super.key,
    required this.aspectRatio,
    required this.fullscreen,
    required this.onToggle,
  });

  final double aspectRatio;
  final bool fullscreen;
  final VoidCallback onToggle;

  @override
  State<PreviewControls> createState() => _PreviewControlsState();
}

class _PreviewControlsState extends State<PreviewControls> {
  final _pointers = <int>{};
  Timer? _hide;
  bool _visible = true;
  Offset? _position;

  @override
  void initState() {
    super.initState();
    _scheduleHide();
  }

  void _scheduleHide() {
    _hide?.cancel();
    if (_pointers.isNotEmpty) return;
    _hide = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, constraints) {
          final viewport = Offset.zero & constraints.biggest;
          const edge = 4.0;
          const extent = 48.0;
          if (viewport.width < extent || viewport.height < extent)
            return const SizedBox.shrink();
          final width =
              (viewport.height * widget.aspectRatio).clamp(0.0, viewport.width);
          final video = Rect.fromCenter(
              center: viewport.center,
              width: width,
              height: width / widget.aspectRatio);
          final letterboxes = [
            Rect.fromLTRB(video.right, 0, viewport.right, viewport.bottom),
            Rect.fromLTRB(0, video.bottom, viewport.right, viewport.bottom),
            Rect.fromLTRB(0, 0, video.left, viewport.bottom),
            Rect.fromLTRB(0, 0, viewport.right, video.top),
          ].where((band) => band.width >= 56 && band.height >= 56).toList()
            ..sort((a, b) => (a.bottomRight - viewport.bottomRight)
                .distanceSquared
                .compareTo(
                    (b.bottomRight - viewport.bottomRight).distanceSquared));
          final region = letterboxes.isEmpty ? viewport : letterboxes.first;
          Offset clamp(Offset point) {
            final inset =
                region.width >= 56 && region.height >= 56 ? edge : 0.0;
            return Offset(
              point.dx
                  .clamp(region.left + inset, region.right - extent - inset),
              point.dy
                  .clamp(region.top + inset, region.bottom - extent - inset),
            );
          }

          final position = clamp(_position ??
              (region.bottomRight -
                  const Offset(extent + edge, extent + edge)));
          return Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (event) {
              _pointers.add(event.pointer);
              _hide?.cancel();
              if (!_visible) setState(() => _visible = true);
            },
            onPointerUp: (event) {
              _pointers.remove(event.pointer);
              _scheduleHide();
            },
            onPointerCancel: (event) {
              _pointers.remove(event.pointer);
              _scheduleHide();
            },
            child: Stack(children: [
              Positioned(
                left: position.dx,
                top: position.dy,
                child: IgnorePointer(
                  ignoring: !_visible,
                  child: AnimatedOpacity(
                    opacity: _visible ? .25 : 0,
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 200),
                    child: GestureDetector(
                      onPanUpdate: (event) => setState(
                          () => _position = clamp(position + event.delta)),
                      child: Material(
                        color: const Color(0xff303030),
                        shape: const StadiumBorder(),
                        child: IconButton(
                          key: const ValueKey('preview-viewport-toggle'),
                          tooltip: widget.fullscreen
                              ? 'Minimise preview'
                              : 'Maximise preview',
                          constraints: const BoxConstraints.tightFor(
                              width: extent, height: extent),
                          onPressed: widget.onToggle,
                          icon: Icon(
                              widget.fullscreen
                                  ? Icons.fullscreen_exit
                                  : Icons.fullscreen,
                              color: Colors.white),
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
}
