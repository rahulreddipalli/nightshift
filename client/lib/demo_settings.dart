import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'resolution_fields.dart';

enum DemoSetting {
  resolution('Resolution', ['1080p', '1440p', '2160p'], '1440p'),
  refreshRate('Refresh rate', ['30 Hz', '60 Hz', '120 Hz'], '60 Hz'),
  bitrate('Bitrate', ['20 Mbps', '50 Mbps', '100 Mbps', '150 Mbps'], '50 Mbps');

  const DemoSetting(this.label, this.options, this.defaultValue);

  final String label;
  final List<String> options;
  final String defaultValue;

  bool accepts(String value) =>
      options.contains(value) ||
      (this == resolution && parseCustomResolution(value) != null);
}

class DemoSettings {
  Future<String?> read(String key) async {
    try {
      final preferences = await SharedPreferences.getInstance();
      return preferences.getString('echo.demo.$key');
    } catch (_) {
      return null;
    }
  }

  Future<void> save(String key, String? value) async {
    final name = 'echo.demo.$key';
    final preferences = await SharedPreferences.getInstance();
    final saved = value == null
        ? await preferences.remove(name)
        : await preferences.setString(name, value);
    if (!saved) throw StateError('Could not write $name');
  }
}

class DemoQualityFields extends StatefulWidget {
  const DemoQualityFields({
    super.key,
    required this.values,
    required this.onChanged,
    this.defaults,
    this.settings = DemoSetting.values,
  });

  final Map<DemoSetting, String> values;
  final Map<DemoSetting, String>? defaults;
  final List<DemoSetting> settings;
  final void Function(DemoSetting, String?) onChanged;

  @override
  State<DemoQualityFields> createState() => _DemoQualityFieldsState();
}

class _DemoQualityFieldsState extends State<DemoQualityFields> {
  static const _custom = 'custom';
  bool _editingResolution = false;
  late String _resolutionSeed;

  Widget _field(DemoSetting setting) {
    final value = widget.values[setting];
    final inherited = widget.defaults?[setting];
    final resolution = setting == DemoSetting.resolution;
    final custom = resolution &&
        (_editingResolution || parseCustomResolution(value ?? '') != null);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InputDecorator(
          decoration: InputDecoration(labelText: setting.label),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              isDense: true,
              isExpanded: true,
              value: custom
                  ? _custom
                  : value ?? (inherited == null ? setting.defaultValue : ''),
              items: [
                if (inherited != null)
                  DropdownMenuItem(
                      value: '', child: Text('Use default ($inherited)')),
                for (final option in setting.options)
                  DropdownMenuItem(value: option, child: Text(option)),
                if (resolution)
                  const DropdownMenuItem(
                      value: _custom, child: Text('Custom resolution')),
              ],
              onChanged: (choice) {
                if (resolution && choice == _custom) {
                  if (!custom)
                    setState(() {
                      final current =
                          value ?? inherited ?? setting.defaultValue;
                      _resolutionSeed = switch (current) {
                        '1080p' => '1920x1080',
                        '1440p' => '2560x1440',
                        '2160p' => '3840x2160',
                        _ => current,
                      };
                      _editingResolution = true;
                    });
                } else {
                  if (resolution) setState(() => _editingResolution = false);
                  widget.onChanged(setting, choice == '' ? null : choice);
                }
              },
            ),
          ),
        ),
        if (custom)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ResolutionFields(
              initialValue: _editingResolution ? _resolutionSeed : value!,
              enabled: true,
              onSave: (value) async {
                widget.onChanged(setting, value);
                setState(() => _editingResolution = false);
                return true;
              },
            ),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final setting in widget.settings) _field(setting)],
      );
}
