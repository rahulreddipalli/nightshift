import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

class LibraryRefresh extends StatefulWidget {
  const LibraryRefresh(
      {super.key, required this.onRefresh, required this.child});

  final Future<void> Function()? onRefresh;
  final Widget child;

  @override
  State<LibraryRefresh> createState() => _LibraryRefreshState();
}

class _LibraryRefreshState extends State<LibraryRefresh> {
  static const _threshold = 72.0;
  bool _eligibleDrag = false;
  bool _refreshing = false;
  double _drag = 0;

  double get _height =>
      _refreshing ? 52 : math.min(_threshold, 84 * (1 - math.exp(-_drag / 65)));

  Future<void> _refresh() async {
    final refresh = widget.onRefresh;
    if (_refreshing || refresh == null) return;
    setState(() {
      _refreshing = true;
      _eligibleDrag = false;
      _drag = 0;
    });
    try {
      await refresh();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  bool _onScroll(ScrollNotification event) {
    if (event.depth != 0 || event.metrics.axis != Axis.vertical) return false;
    if (event is ScrollStartNotification) {
      _eligibleDrag = !_refreshing &&
          widget.onRefresh != null &&
          event.dragDetails != null &&
          event.metrics.extentBefore == 0;
    } else if (event is ScrollEndNotification) {
      _eligibleDrag = false;
      if (_drag > 0) setState(() => _drag = 0);
    } else if (_eligibleDrag &&
        event is OverscrollNotification &&
        event.dragDetails != null &&
        event.overscroll < 0) {
      setState(() => _drag -= event.overscroll);
      if (_height >= _threshold) unawaited(_refresh());
    } else if (_eligibleDrag &&
        event is ScrollUpdateNotification &&
        (event.scrollDelta ?? 0) > 0) {
      _eligibleDrag = false;
      if (_drag > 0) setState(() => _drag = 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Semantics(
        customSemanticsActions: widget.onRefresh == null || _refreshing
            ? null
            : {
                const CustomSemanticsAction(label: 'Refresh library'): () =>
                    unawaited(_refresh()),
              },
        child: Column(children: [
          AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context) || _eligibleDrag
                ? Duration.zero
                : const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            height: _height,
            clipBehavior: Clip.hardEdge,
            decoration: const BoxDecoration(),
            child: _height == 0
                ? null
                : OverflowBox(
                    alignment: Alignment.bottomCenter,
                    minHeight: 52,
                    maxHeight: 52,
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Semantics(
                            liveRegion: _refreshing,
                            child: Text(_refreshing
                                ? 'Refreshing library'
                                : 'Refresh library'),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 3,
                            width: double.infinity,
                            child: ColoredBox(
                              color: Theme.of(context).dividerColor,
                              child: Align(
                                child: FractionallySizedBox(
                                  widthFactor:
                                      _refreshing ? 1 : _height / _threshold,
                                  heightFactor: 1,
                                  child: ColoredBox(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary),
                                ),
                              ),
                            ),
                          ),
                        ]),
                  ),
          ),
          Expanded(
              child: NotificationListener<ScrollNotification>(
            onNotification: _onScroll,
            child: widget.child,
          )),
        ]),
      );
}
