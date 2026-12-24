import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// Keep this limit aligned with EchoSettingsBridge.custom.
const maxResolutionDimension = 16384;

(int, int)? parseCustomResolution(String value) {
  final match =
      RegExp(r'^([0-9]+)\s*[x×]\s*([0-9]+)$').firstMatch(value.trim());
  if (match == null) return null;
  final width = int.tryParse(match[1]!);
  final height = int.tryParse(match[2]!);
  if (!_supported(width) || !_supported(height)) return null;
  return (width!, height!);
}

bool _supported(int? value) =>
    value != null && value > 0 && value <= maxResolutionDimension;

class ResolutionFields extends StatefulWidget {
  const ResolutionFields({
    super.key,
    required this.initialValue,
    required this.enabled,
    required this.onSave,
  });

  final String initialValue;
  final bool enabled;
  final Future<bool> Function(String resolution) onSave;

  @override
  State<ResolutionFields> createState() => _ResolutionFieldsState();
}

class _ResolutionFieldsState extends State<ResolutionFields> {
  late final _width = TextEditingController(text: _initial?.$1.toString());
  late final _height = TextEditingController(text: _initial?.$2.toString());
  late final _initial = parseCustomResolution(widget.initialValue);
  late String? _saved = switch (_initial) {
    (final width, final height) => '${width}x$height',
    null => null,
  };
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _width.dispose();
    _height.dispose();
    super.dispose();
  }

  String? get _validDraft {
    final dimensions = parseCustomResolution('${_width.text}x${_height.text}');
    return dimensions == null ? null : '${dimensions.$1}x${dimensions.$2}';
  }

  Future<void> _changed(String _) async {
    final valid = _validDraft;
    final incomplete = _width.text.isEmpty || _height.text.isEmpty;
    setState(() => _error = valid == null && !incomplete
        ? 'Enter 1–$maxResolutionDimension pixels per side.'
        : null);
    if (_saving || valid == null || valid == _saved) return;

    _saving = true;
    var candidate = valid;
    while (mounted) {
      final ok = await widget.onSave(candidate);
      if (!mounted) return;
      if (ok) _saved = candidate;
      final current = _validDraft;
      if (current == null || current == candidate || current == _saved) break;
      candidate = current;
    }
    _saving = false;
  }

  Widget _field(String label, TextEditingController controller,
          TextInputAction action) =>
      Expanded(
          child: TextField(
        key: ValueKey('resolution-$label'),
        controller: controller,
        enabled: widget.enabled || _saving,
        keyboardType: TextInputType.number,
        textInputAction: action,
        inputFormatters: [
          TextInputFormatter.withFunction((previous, next) =>
              RegExp(r'^[0-9]*$').hasMatch(next.text) ? next : previous),
        ],
        decoration: InputDecoration(labelText: label),
        onChanged: _changed,
      ));

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            _field('Width', _width, TextInputAction.next),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Text('×', semanticsLabel: 'by'),
            ),
            _field('Height', _height, TextInputAction.done),
          ]),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(_error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ),
        ],
      );
}
