import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'stream_resolution.dart';

class StreamResolutionView extends StatefulWidget {
  const StreamResolutionView({
    super.key,
    required this.settings,
    required this.artwork,
    this.game,
    this.legacy,
    this.inherit = true,
    this.fitDecoder,
  });

  final StreamResolutionSettings settings;
  final Widget artwork;
  final String? game;
  final ResolutionChoice? legacy;
  final bool inherit;
  final Future<Dimensions> Function(StreamRatio, Dimensions)? fitDecoder;

  @override
  State<StreamResolutionView> createState() => _StreamResolutionViewState();
}

class _StreamResolutionViewState extends State<StreamResolutionView> {
  final _width = TextEditingController();
  final _height = TextEditingController();
  final _widthFocus = FocusNode();
  final _heightFocus = FocusNode();
  DisplayPosture? _editing, _lastActive;
  String? _error;
  (StreamRatio, Dimensions)? _requested;
  Dimensions? _decoderSize;
  bool _decoderUnsupported = false;

  Dimensions? get effective =>
      _decoderSize ?? choice.effective(settings.sizeFor(posture));

  StreamResolutionSettings get settings => widget.settings;
  DisplayPosture? get posture =>
      settings.separate && settings.activePosture != null
          ? _editing ?? settings.activePosture
          : null;
  ResolutionChoice get choice => settings.choice(widget.game, posture,
      legacy: widget.legacy, inherit: widget.inherit);

  @override
  void initState() {
    super.initState();
    _lastActive = settings.activePosture;
    settings.addListener(_update);
    _widthFocus.addListener(_widthChanged);
    _heightFocus.addListener(_heightChanged);
    _syncText();
  }

  @override
  void dispose() {
    settings.removeListener(_update);
    _widthFocus.removeListener(_widthChanged);
    _heightFocus.removeListener(_heightChanged);
    _widthFocus.dispose();
    _heightFocus.dispose();
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  void _update() {
    if (_lastActive != settings.activePosture) {
      _lastActive = settings.activePosture;
      _editing = null;
    }
    setState(_syncText);
  }

  void _syncText() {
    final candidate = choice.effective(settings.sizeFor(posture));
    final native =
        choice.native && widget.fitDecoder != null && candidate != null;
    final request = native ? (choice.ratio, candidate) : null;
    if (_requested != request) {
      _requested = request;
      _decoderSize = null;
      _decoderUnsupported = false;
      if (request != null) _checkDecoder(request);
    }
    final value = effective;
    _width.text = value?.$1.toString() ?? '';
    _height.text = value?.$2.toString() ?? '';
  }

  Future<void> _checkDecoder((StreamRatio, Dimensions) request) async {
    try {
      final result = await widget.fitDecoder!(request.$1, request.$2);
      if (!mounted || _requested != request) return;
      setState(() {
        _decoderSize = result;
        _syncText();
      });
    } on PlatformException {
      if (!mounted || _requested != request) return;
      setState(() => _decoderUnsupported = true);
    }
  }

  Future<void> _save(Future<void> Function() write) async {
    try {
      if (_error != null) setState(() => _error = null);
      await write();
    } catch (_) {
      if (mounted) setState(() => _error = 'Could not save the resolution.');
    }
  }

  void _select(ResolutionChoice value) =>
      _save(() => settings.setChoice(widget.game, posture, value));

  void _widthChanged() {
    if (!_widthFocus.hasFocus) _commit(true);
  }

  void _heightChanged() {
    if (!_heightFocus.hasFocus) _commit(false);
  }

  void _commit(bool width) {
    final current = choice;
    if (current.native) return;
    final value = int.tryParse((width ? _width : _height).text);
    if (value == null || value <= 0) {
      _syncText();
      return;
    }
    if (value == (width ? current.manual.$1 : current.manual.$2)) return;
    final targetWidth = width ? value.toDouble() : value * current.ratio.aspect;
    _select(current.withManual(current.ratio.aligned(targetWidth)));
  }

  Widget _field(String label, TextEditingController controller, FocusNode focus,
          bool enabled, bool width) =>
      Expanded(
          child: TextField(
        key: ValueKey('stream-resolution-$label'),
        controller: controller,
        focusNode: focus,
        enabled: enabled,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(8)
        ],
        textInputAction: width ? TextInputAction.next : TextInputAction.done,
        onSubmitted: (_) => _commit(width),
        decoration: InputDecoration(labelText: label),
      ));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selected = choice;
    final display = settings.sizeFor(posture);
    final effective = this.effective;
    final foldable = settings.activePosture != null;
    final fit = display == null
        ? null
        : applyBoxFit(BoxFit.contain, Size(selected.ratio.aspect, 1), display)
            .destination;
    final occupancy = fit == null || display == null
        ? null
        : (100 * fit.width * fit.height / (display.width * display.height))
            .round();

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.outline.withValues(alpha: .75)),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (foldable && settings.separate) ...[
              Center(
                  child: SegmentedButton<DisplayPosture>(
                segments: const [
                  ButtonSegment(
                      value: DisplayPosture.folded, label: Text('Folded')),
                  ButtonSegment(
                      value: DisplayPosture.unfolded, label: Text('Unfolded')),
                ],
                selected: {posture!},
                onSelectionChanged: (values) {
                  FocusScope.of(context).unfocus();
                  setState(() {
                    _editing = values.single;
                    _syncText();
                  });
                },
              )),
              const SizedBox(height: 12),
            ],
            if (display != null)
              Center(
                  child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: 340, maxHeight: 230),
                child: Semantics(
                  label:
                      '${selected.ratio.label} stream on the selected display',
                  child: AspectRatio(
                    aspectRatio: display.aspectRatio,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: ColoredBox(
                          color: Colors.black,
                          child: Center(
                            child: AspectRatio(
                              key: const ValueKey('resolution-preview-image'),
                              aspectRatio: selected.ratio.aspect,
                              child: widget.artwork,
                            ),
                          )),
                    ),
                  ),
                ),
              ))
            else
              Text(
                  posture == null
                      ? 'Detecting display dimensions…'
                      : 'Physically ${posture == DisplayPosture.folded ? 'fold' : 'unfold'} this device to measure its display.',
                  textAlign: TextAlign.center),
            const SizedBox(height: 10),
            if (effective != null)
              Text('${effective.$1} × ${effective.$2}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium),
            Text(
                [
                  selected.ratio.label,
                  if (occupancy != null) '$occupancy% of display'
                ].join(' · '),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall),
            if (foldable && !settings.separate)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Configure foldable display resolutions'),
                subtitle: const Text(
                    'Separate settings for folded and unfolded use.'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _save(settings.enableProfiles),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 16),
      Text('Aspect ratio', style: theme.textTheme.titleMedium),
      const SizedBox(height: 4),
      RadioGroup<StreamRatio>(
        groupValue: selected.ratio,
        onChanged: (value) {
          if (value != null) _select(choice.select(value));
        },
        child: Column(children: [
          for (final ratio in StreamRatio.values) _RatioRow(ratio: ratio),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        _field('Width', _width, _widthFocus, !selected.native, true),
        const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Text('×', semanticsLabel: 'by')),
        _field('Height', _height, _heightFocus, !selected.native, false),
      ]),
      const SizedBox(height: 8),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Native resolution'),
        value: selected.native,
        onChanged: (value) {
          FocusScope.of(context).unfocus();
          _select(choice.withNative(value));
        },
      ),
      ResolutionPresetSlider(
        ratio: selected.ratio,
        resolution: effective ?? selected.manual,
        enabled: !selected.native,
        onSelected: (preset) {
          if (choice.manual != preset) _select(choice.withManual(preset));
        },
      ),
      if (_decoderUnsupported)
        const Text(
            'The selected codec cannot use this native resolution. Choose another codec or turn off Native resolution.'),
      if (_error != null)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: TextStyle(color: colors.error))),
    ]);
  }
}

class _RatioRow extends StatelessWidget {
  const _RatioRow({required this.ratio});
  final StreamRatio ratio;

  @override
  Widget build(BuildContext context) => RadioListTile<StreamRatio>(
        value: ratio,
        key: ValueKey(ratio.label),
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
        title: Row(children: [
          Text(ratio.label, maxLines: 1),
          const SizedBox(width: 8),
          Expanded(
              child: Text(ratio.description,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.end,
                  style: Theme.of(context).textTheme.bodyMedium)),
        ]),
      );
}

class ResolutionPresetSlider extends StatelessWidget {
  const ResolutionPresetSlider({
    super.key,
    required this.ratio,
    required this.resolution,
    required this.enabled,
    required this.onSelected,
  });

  final StreamRatio ratio;
  final Dimensions resolution;
  final bool enabled;
  final ValueChanged<Dimensions> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.labelSmall!;
    // Every ratio uses four labels of the same measured maximum width.
    final scaler = MediaQuery.textScalerOf(context);
    final measure = TextPainter(
      textDirection: TextDirection.ltr,
      textScaler: scaler,
      maxLines: 1,
    );
    var labelWidth = 0.0;
    var labelHeight = 0.0;
    for (final aspect in StreamRatio.values) {
      for (final stop in const [0, 2, 4, 6]) {
        measure.text =
            TextSpan(text: '${aspect.presets[stop].$2}p', style: style);
        measure.layout();
        labelWidth = math.max(labelWidth, measure.width);
        labelHeight = math.max(labelHeight, measure.height);
      }
    }
    measure.dispose();
    final position = ratio.position(resolution);

    return LayoutBuilder(builder: (context, limits) {
      final cell = math.min(labelWidth.ceilToDouble() + 2, limits.maxWidth / 4);
      final gutter = math.max(12.0, cell / 2);
      final track = ResolutionTrackShape(gutter);
      const height = 48.0;
      return Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            height: height + labelHeight,
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: height,
                  child: SliderTheme(
                    data: SliderTheme.of(context).copyWith(
                      trackHeight: 3,
                      trackShape: track,
                      thumbShape: const RoundSliderThumbShape(
                          enabledThumbRadius: 8, disabledThumbRadius: 8),
                    ),
                    child: Slider(
                      key: const ValueKey('resolution-preset-track'),
                      padding: EdgeInsets.zero,
                      min: 0,
                      max: 6,
                      value: position,
                      semanticFormatterCallback: (value) {
                        final (w, h) = (value - position).abs() < .001
                            ? resolution
                            : ratio.presets[value.round()];
                        return '$w by $h';
                      },
                      onChanged: enabled
                          ? (value) => onSelected(ratio.presets[value.round()])
                          : null,
                    ),
                  )),
              for (var stop = 0; stop < 7; stop++)
                Positioned(
                  left: track.stop(limits.maxWidth, stop) - 2,
                  top: height / 2 - 2,
                  width: 4,
                  height: 4,
                  child: IgnorePointer(
                      child: DecoratedBox(
                    key: ValueKey('resolution-dot-$stop'),
                    decoration: BoxDecoration(
                      color: (stop - position).abs() < .01 && enabled
                          ? colors.onPrimary
                          : colors.onSurfaceVariant,
                      shape: BoxShape.circle,
                    ),
                  )),
                ),
              for (final stop in const [0, 2, 4, 6])
                Positioned(
                  left: track.stop(limits.maxWidth, stop) - cell / 2,
                  top: height - 3,
                  width: cell,
                  height: labelHeight + 3,
                  child: IgnorePointer(
                      child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.topCenter,
                    child: Text('${ratio.presets[stop].$2}p',
                        key: ValueKey('resolution-label-$stop'),
                        maxLines: 1,
                        style: style.copyWith(
                            color: enabled && (position - stop).abs() < .01
                                ? colors.primary
                                : colors.onSurfaceVariant)),
                  )),
                ),
            ]),
          ));
    });
  }
}

/// One set of endpoints drives both the Material slider and its stop labels.
class ResolutionTrackShape extends RoundedRectSliderTrackShape {
  const ResolutionTrackShape(this.gutter);
  final double gutter;

  double stop(double width, int index) =>
      gutter + (width - gutter * 2) * index / 6;

  @override
  Rect getPreferredRect({
    required RenderBox parentBox,
    Offset offset = Offset.zero,
    required SliderThemeData sliderTheme,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) =>
      Rect.fromLTWH(
        offset.dx + gutter,
        offset.dy + (parentBox.size.height - sliderTheme.trackHeight!) / 2,
        math.max(0, parentBox.size.width - gutter * 2),
        sliderTheme.trackHeight!,
      );
}
