import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Dimensions = (int, int);

enum StreamRatio {
  wide('16:9', 'Widescreen', 16, 9, [
    (1280, 720),
    (1600, 900),
    (1920, 1080),
    (2304, 1296),
    (2560, 1440),
    (3200, 1800),
    (3840, 2160),
  ]),
  extended('16:10', 'Extended widescreen', 8, 5, [
    (1280, 800),
    (1440, 900),
    (1920, 1200),
    (2304, 1440),
    (2560, 1600),
    (3200, 2000),
    (3840, 2400),
  ]),
  ultra('21:9', 'Ultrawide', 64, 27, [
    (1280, 540),
    (1920, 810),
    (2560, 1080),
    (3008, 1260),
    (3440, 1440),
    (4266, 1800),
    (5120, 2160),
  ]),
  classic('4:3', 'Classic', 4, 3, [
    (800, 600),
    (1024, 768),
    (1280, 960),
    (1600, 1200),
    (1920, 1440),
    (2400, 1800),
    (2880, 2160),
  ]);

  const StreamRatio(this.label, this.description, this.x, this.y, this.presets);
  final String label, description;
  final int x, y;
  final List<Dimensions> presets;

  double get aspect => x / y;

  // Reserve even dimensions for 4:2:0 video. Preserve the exact ratio.
  Dimensions aligned(double width, {bool fit = false, Size? display}) {
    final (maxWidth, maxHeight) = presets.last;
    final ceiling = math.min(
      math.min(maxWidth, display?.width.floor() ?? maxWidth) ~/ (2 * x),
      math.min(maxHeight, display?.height.floor() ?? maxHeight) ~/ (2 * y),
    );
    final steps = width / (2 * x);
    final count = (fit ? steps.floor() : steps.round())
        .clamp(1, math.max(1, ceiling))
        .toInt();
    return (count * 2 * x, count * 2 * y);
  }

  double position(Dimensions resolution) {
    for (var i = 1; i < presets.length; i++) {
      if (resolution.$1 <= presets[i].$1) {
        final low = presets[i - 1].$1;
        return i -
            1 +
            ((resolution.$1 - low) / (presets[i].$1 - low)).clamp(0, 1);
      }
    }
    return 6;
  }
}

class ResolutionChoice {
  const ResolutionChoice({
    this.ratio = StreamRatio.wide,
    this.native = true,
    this.manual = (1920, 1080),
  });

  final StreamRatio ratio;
  final bool native;
  final Dimensions manual;

  factory ResolutionChoice.legacy(Dimensions dimensions,
      {bool native = false}) {
    final ratio = StreamRatio.values.reduce((a, b) =>
        (a.aspect - dimensions.$1 / dimensions.$2).abs() <=
                (b.aspect - dimensions.$1 / dimensions.$2).abs()
            ? a
            : b);
    return ResolutionChoice(
        ratio: ratio,
        native: native,
        manual: dimensions.$1 <= ratio.presets.last.$1 &&
                dimensions.$2 <= ratio.presets.last.$2
            ? dimensions
            : ratio.aligned(dimensions.$1.toDouble()));
  }

  ResolutionChoice select(StreamRatio next) {
    final tier = ratio.presets.indexOf(manual);
    return ResolutionChoice(
        ratio: next,
        native: native,
        manual:
            tier < 0 ? next.aligned(manual.$1.toDouble()) : next.presets[tier]);
  }

  ResolutionChoice withManual(Dimensions value) =>
      ResolutionChoice(ratio: ratio, native: native, manual: value);

  ResolutionChoice withNative(bool value) =>
      ResolutionChoice(ratio: ratio, native: value, manual: manual);

  // A native profile without measured dimensions cannot resolve yet.
  Dimensions? effective(Size? display) => native
      ? display == null
          ? null
          : ratio.aligned(display.width, fit: true, display: display)
      : manual;

  Map<String, Object> toJson() => {
        'ratio': ratio.name,
        'native': native,
        'width': manual.$1,
        'height': manual.$2
      };

  factory ResolutionChoice.fromJson(Map<String, dynamic> json) {
    final ratio = StreamRatio.values.byName(json['ratio'] as String);
    final manual = (json['width'] as int, json['height'] as int);
    return ResolutionChoice(
        ratio: ratio,
        native: json['native'] as bool,
        manual: ratio.presets.contains(manual)
            ? manual
            : ratio.aligned(manual.$1.toDouble()));
  }
}

enum DisplayPosture { folded, unfolded }

/// Stores Echo-only preferences alongside existing global and per-game settings.
/// The native engine receives a resolved size for each new stream.
class StreamResolutionSettings extends ChangeNotifier {
  StreamResolutionSettings() {
    ready = _load();
  }

  static const _key = 'echo.streamResolution';
  static const _channel = MethodChannel('nightshift/stream');
  late final Future<void> ready;
  late SharedPreferences _prefs;
  final _choices = <String, ResolutionChoice>{};
  final _sizes = <DisplayPosture, Size>{};
  Size? display;
  DisplayPosture? activePosture;
  bool separate = false;
  int _measurement = 0;

  @override
  void dispose() {
    _measurement++;
    super.dispose();
  }

  Future<void> _load() async {
    _prefs = await SharedPreferences.getInstance();
    try {
      final saved = jsonDecode(_prefs.getString(_key) ?? '{}') as Map;
      separate = saved['separate'] == true;
      for (final entry in (saved['choices'] as Map? ?? {}).entries) {
        _choices[entry.key as String] = ResolutionChoice.fromJson(
            Map<String, dynamic>.from(entry.value as Map));
      }
      for (final posture in DisplayPosture.values) {
        final size = (saved['sizes'] as Map?)?[posture.name] as List?;
        if (size != null) {
          _sizes[posture] =
              Size((size[0] as num).toDouble(), (size[1] as num).toDouble());
        }
      }
    } on FormatException {
      // An unreadable preference is equivalent to an unconfigured profile.
    } on TypeError {
      // Older or incomplete values can be replaced by the next save.
    } on ArgumentError {
      // Unknown aspect ratios are ignored.
    }
  }

  Future<void> measure(Size physical, {bool native = true}) async {
    final request = ++_measurement;
    await ready;
    Map<String, Object?>? info;
    if (native) {
      try {
        info = await _channel
            .invokeMapMethod<String, Object?>('resolutionDisplay');
      } on MissingPluginException {
        // Flutter provides physical display dimensions on other platforms.
      } on PlatformException {
        // Keep measured Flutter dimensions if Android cannot inspect posture.
      }
    }
    if (request != _measurement) return;
    final reported = switch ((info?['width'], info?['height'])) {
      (final num width, final num height) when width > 0 && height > 0 =>
        Size(width.toDouble(), height.toDouble()),
      _ => physical,
    };
    final posture = switch (info?['posture']) {
      'folded' => DisplayPosture.folded,
      'unfolded' => DisplayPosture.unfolded,
      _ => null,
    };
    await recordDisplay(reported, posture);
  }

  Future<Dimensions> fitDecoder(
      String? profile, StreamRatio ratio, Dimensions size) async {
    final result =
        await _channel.invokeListMethod<int>('settingsFitResolution', {
      'profile': profile,
      'width': size.$1,
      'height': size.$2,
      'x': ratio.x,
      'y': ratio.y,
    });
    return result == null || result.length != 2 ? size : (result[0], result[1]);
  }

  Future<void> recordDisplay(Size physical, DisplayPosture? posture) async {
    if (physical.isEmpty) return;
    final size = Size(physical.longestSide, physical.shortestSide);
    final changed = display != size || activePosture != posture;
    display = size;
    activePosture = posture;
    final newSize = posture != null && _sizes[posture] != size;
    if (newSize) _sizes[posture] = size;
    if (changed) notifyListeners();
    if (newSize) await _save();
  }

  Size? sizeFor(DisplayPosture? posture) =>
      posture == null ? display : _sizes[posture];

  String _scope(String? game, DisplayPosture? posture) =>
      '${game ?? 'global'}:${posture?.name ?? 'all'}';

  ResolutionChoice choice(String? game, DisplayPosture? posture,
          {ResolutionChoice? legacy, bool inherit = true}) =>
      _choices[_scope(game, posture)] ??
      _choices[_scope(game, null)] ??
      (game != null && inherit
          ? _choices[_scope(null, posture)] ?? _choices[_scope(null, null)]
          : null) ??
      legacy ??
      const ResolutionChoice();

  Future<void> setChoice(
      String? game, DisplayPosture? posture, ResolutionChoice value) async {
    _choices[_scope(game, posture)] = value;
    notifyListeners();
    await _save();
  }

  Future<void> enableProfiles() async {
    separate = true;
    notifyListeners();
    await _save();
  }

  Future<void> resetGame(String game) async {
    _choices.removeWhere((key, _) => key.startsWith('$game:'));
    notifyListeners();
    await _save();
  }

  Future<void> _save() async {
    final success = await _prefs.setString(
        _key,
        jsonEncode({
          'separate': separate,
          'choices':
              _choices.map((key, value) => MapEntry(key, value.toJson())),
          'sizes': _sizes.map(
              (key, value) => MapEntry(key.name, [value.width, value.height])),
        }));
    if (!success) throw StateError('Could not save stream resolution');
  }
}
