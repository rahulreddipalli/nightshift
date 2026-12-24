import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DemoSetting {
  resolution('Resolution', ['1080p', '1440p', '2160p'], '1440p'),
  refreshRate('Refresh rate', ['30 Hz', '60 Hz', '120 Hz'], '60 Hz'),
  bitrate('Bitrate', ['20 Mbps', '50 Mbps', '100 Mbps', '150 Mbps'], '50 Mbps');

  const DemoSetting(this.label, this.options, this.defaultValue);

  final String label;
  final List<String> options;
  final String defaultValue;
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

class DemoQualityFields extends StatelessWidget {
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
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final setting in settings)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InputDecorator(
                decoration: InputDecoration(labelText: setting.label),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    isDense: true,
                    isExpanded: true,
                    value: values[setting] ??
                        (defaults == null ? setting.defaultValue : ''),
                    items: [
                      if (defaults != null)
                        DropdownMenuItem(
                          value: '',
                          child: Text('Use default (${defaults![setting]})'),
                        ),
                      for (final option in setting.options)
                        DropdownMenuItem(value: option, child: Text(option)),
                    ],
                    onChanged: (value) =>
                        onChanged(setting, value == '' ? null : value),
                  ),
                ),
              ),
            ),
        ],
      );
}
