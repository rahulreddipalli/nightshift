import 'dart:async';
import 'package:flutter/material.dart';

import 'resolution_fields.dart';
import 'stream_resolution.dart';

typedef SettingsRows = List<Map<String, dynamic>>;
typedef SettingWrite = Future<bool> Function(String key, Object value);

SettingsRows _maps(Object? raw) => (raw as List? ?? const [])
    .map((item) => Map<String, dynamic>.from(item as Map)).toList();
String _str(Object? value) => value?.toString() ?? '';
int _int(Object? value, [int fallback = 0]) => (value as num?)?.toInt() ?? fallback;

const _icons = <String, IconData>{
  'video': Icons.monitor_rounded,
  'performance': Icons.speed_rounded,
  'audio': Icons.headphones_rounded,
  'controller': Icons.sports_esports_outlined,
  'input': Icons.keyboard_alt_outlined,
  'host': Icons.dns_outlined,
  'interface': Icons.dashboard_customize_outlined,
  'diagnostics': Icons.analytics_outlined,
};

/// Flutter owns the visible settings, the native engine owns their values.
class EchoSettingsView extends StatefulWidget {
  final bool demo, demoEnabled, useToolbar;
  final String? gameName;
  final Widget? artworkSettings;
  final Widget Function(ResolutionChoice? legacy, bool inherit)? resolutionPage;
  final Future<SettingsRows> Function()? reset;
  final ValueChanged<bool> onDemo;
  final Future<SettingsRows> Function() load;
  final Future<SettingsRows> Function(String key, Object value) change;
  final Future<SettingsRows> Function(String key) action;
  const EchoSettingsView({super.key, required this.demo, required this.demoEnabled,
    required this.onDemo, required this.load, required this.change, required this.action,
    this.gameName, this.reset, this.artworkSettings, this.resolutionPage, this.useToolbar = false});
  @override State<EchoSettingsView> createState() => _EchoSettingsViewState();
}

class _EchoSettingsViewState extends State<EchoSettingsView> with WidgetsBindingObserver {
  SettingsRows pages = [];
  String? category, error;
  bool resolution = false, advanced = false, loading = true, saving = false;
  final menuPositions = PageStorageBucket();
  bool navigatingBack = false;
  @override void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(refresh());
  }
  @override void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }
  @override void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !saving) unawaited(refresh());
  }
  Future<void> refresh() async {
    try {
      final next = await widget.load();
      if (mounted) setState(() { pages = next; error = null; loading = false; });
    } catch (_) {
      if (mounted) setState(() { error = 'Could not load streaming preferences.'; loading = false; });
    }
  }
  void open(String? id, {bool advancedPage = false, bool backwards = false}) {
    setState(() {
      category = id;
      resolution = false;
      advanced = advancedPage;
      navigatingBack = backwards;
      error = null;
    });
  }

  void back() => open(advanced || resolution ? category : null, backwards: true);
  Future<bool> mutate(Future<SettingsRows> Function() operation) async {
    if (saving) return false;
    setState(() { saving = true; error = null; });
    try {
      final next = await operation();
      if (mounted) setState(() { pages = next; });
      return true;
    } catch (_) {
      if (mounted) setState(() { error = 'Could not apply that setting. Check the value and try again.'; });
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }
  Future<bool> write(String key, Object value) => mutate(() => widget.change(key, value));

  Widget card(Widget child, {EdgeInsets padding = const EdgeInsets.all(16)}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colors.outline.withValues(alpha: .75)),
          borderRadius: BorderRadius.circular(14),
        ),
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
  Widget routeTile(IconData icon, String title, String description, VoidCallback onTap) => card(
    ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary, size: 25),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      subtitle: description.isEmpty ? null : Text(description),
      trailing: const Icon(Icons.chevron_right), onTap: saving ? null : onTap),
    padding: EdgeInsets.zero,
  );

  @override Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    Map<String, dynamic>? selected;
    for (final page in pages) {
      if (page['id'] == category) selected = page;
    }
    final hub = selected == null;
    final rows = _maps(selected?[advanced ? 'advanced' : 'basic']);
    final hasAdvanced = _maps(selected?['advanced']).isNotEmpty;
    final resolutionRow = rows.where((row) => row['key'] == 'list_resolution').firstOrNull;
    final title = resolution ? 'Resolution' : hub ? (widget.gameName == null ? 'Settings' : 'Game Settings') : advanced ? 'Advanced settings' : _str(selected['title']);
    final menu = (category, advanced, resolution);
    final content = ListView(key: PageStorageKey(menu), primary: false, padding: EdgeInsets.fromLTRB(20, widget.useToolbar ? 12 : 4, 20, 28),
        children: [
          if (!widget.useToolbar) ...[
            Row(children: [
              if (!hub) ...[
                IconButton(tooltip: advanced || resolution ? 'Back to category' : 'Back to settings',
                  onPressed: saving ? null : back, icon: const Icon(Icons.arrow_back_rounded)),
                const SizedBox(width: 4),
              ],
              Expanded(child: Text(title, style: const TextStyle(fontSize: 32,
                  fontWeight: FontWeight.w800, letterSpacing: -1.2))),
              if (saving) const SizedBox(width: 18, height: 18,
                child: CircularProgressIndicator(strokeWidth: 2)),
            ]),
            if (!hub && advanced) Padding(padding: const EdgeInsets.only(left: 52, top: 3),
              child: Text(_str(selected['title']), style: TextStyle(color: colors.onSurfaceVariant))),
            const SizedBox(height: 18),
          ],
          if (error != null) card(Row(children: [
            Expanded(child: Text(error!, style: TextStyle(color: colors.error))),
            if (hub) TextButton(onPressed: saving ? null : refresh, child: const Text('Retry')),
          ])),
          if (resolution) ...[
            widget.resolutionPage!(
              switch (parseCustomResolution(_str(resolutionRow?['value']))) {
                final dimensions? when resolutionRow?['overridden'] == true || resolutionRow?['configured'] == true =>
                  ResolutionChoice.legacy(dimensions),
                _ => null,
              },
              resolutionRow?['overridden'] != true,
            ),
          ] else if (hub) ...[
            if (widget.gameName == null) card(SwitchListTile(contentPadding: EdgeInsets.zero, value: widget.demo,
              onChanged: widget.demoEnabled && !saving ? widget.onDemo : null,
              title: const Text('Demo mode', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Use the sample game library'))),
            if (widget.gameName != null) ...[
              if (!widget.useToolbar) Text(widget.gameName!, style: Theme.of(context).textTheme.titleLarge),
              const Text('Changes apply to this game on this device. Other settings use your global defaults.'),
              if (widget.reset != null)
                Align(alignment: Alignment.centerLeft, child: TextButton(
                  onPressed: saving ? null : () => mutate(widget.reset!),
                  child: const Text('Reset game settings to defaults'),
                )),
            ],
            const SizedBox(height: 10),
            if (loading) const Center(child: Padding(padding: EdgeInsets.all(22),
              child: CircularProgressIndicator())),
            for (final p in pages)
              routeTile(_icons[p['id']] ?? Icons.tune, _str(p['title']), _str(p['summary']),
                () => open(_str(p['id']))),
            const SizedBox(height: 16),
            if (widget.gameName == null) Text('Nightshift Echo · 0.6.0', style: TextStyle(color: colors.onSurfaceVariant)),
          ] else ...[
            for (final setting in rows)
              if (setting['key'] == 'list_resolution' && widget.resolutionPage != null)
                routeTile(Icons.aspect_ratio, 'Resolution', '', () => setState(() {
                  resolution = true;
                  navigatingBack = false;
                }))
              else card(SettingControl(
              key: ValueKey(setting['key']), setting: setting,
              enabled: !saving && setting['enabled'] != false, write: write,
              action: (key) => mutate(() => widget.action(key)),
            )),
            if (!advanced && category == 'interface' && widget.artworkSettings != null)
              widget.artworkSettings!,
            if (!advanced && hasAdvanced)
              routeTile(Icons.tune, 'Advanced settings', '', () => open(category, advancedPage: true)),
          ],
        ],
      );
    final backLabel = hub ? 'Back' : advanced || resolution ? 'Back to category' : 'Back to settings';
    final subtitle = hub ? widget.gameName : advanced ? _str(selected['title']) : null;
    final scaler = MediaQuery.textScalerOf(context);
    final titleHeight = scaler.scale(22) * 1.25;
    final subtitleHeight = subtitle == null ? 0.0 : scaler.scale(12) * 1.25;
    final toolbarHeight = (titleHeight + subtitleHeight + 12).clamp(kToolbarHeight, double.infinity).toDouble();
    void goBack() {
      if (saving) return;
      if (hub) {
        Navigator.of(context).maybePop();
      } else {
        back();
      }
    }
    return PopScope(
      canPop: hub && !saving,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && !hub && !saving) back();
      },
      child: widget.useToolbar ? Actions(
        actions: <Type, Action<Intent>>{
          DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) {
            goBack();
            return null;
          }),
        },
        child: Scaffold(
        appBar: AppBar(
          backgroundColor: colors.surface,
          surfaceTintColor: Colors.transparent,
          toolbarHeight: toolbarHeight,
          leading: IconButton(
            tooltip: backLabel,
            icon: const BackButtonIcon(),
            onPressed: saving ? null : goBack,
          ),
          title: subtitle == null ? Text(title, maxLines: 1, overflow: TextOverflow.ellipsis) : Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              Text(subtitle, style: Theme.of(context).textTheme.bodySmall,
                maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
          ),
          actions: [
            if (saving) const Padding(padding: EdgeInsets.only(right: 20),
              child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
          ],
        ),
        body: SafeArea(child: PageStorage(
          bucket: menuPositions,
          child: ClipRect(child: AnimatedSwitcher(
            duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 160),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            layoutBuilder: (current, previous) => Stack(fit: StackFit.expand, children: [
              for (final old in previous)
                IgnorePointer(child: ExcludeFocus(child: ExcludeSemantics(child: old))),
              if (current != null) current,
            ]),
            transitionBuilder: (child, animation) {
              final incoming = child.key == PageStorageKey(menu);
              final direction = (navigatingBack ? -1.0 : 1.0) * (incoming ? 1 : -1);
              return FadeTransition(opacity: animation, child: SlideTransition(
                position: Tween(begin: Offset(direction * .055, 0), end: Offset.zero).animate(animation),
                child: child,
              ));
            },
            child: content,
          )),
        )),
      )) : content,
    );
  }
}

class SettingControl extends StatelessWidget {
  final Map<String, dynamic> setting;
  final bool enabled;
  final SettingWrite write;
  final Future<bool> Function(String) action;
  const SettingControl({super.key, required this.setting, required this.enabled,
    required this.write, required this.action});
  String get id => _str(setting['key']);
  @override Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final summary = _str(setting['summary']), title = _str(setting['title']);
    final colors = Theme.of(context).colorScheme;
    if (setting['kind'] == 'toggle') {
      return SwitchListTile(contentPadding: EdgeInsets.zero,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: summary.isEmpty ? null : Text(summary),
        value: setting['value'] == true, onChanged: enabled ? (v) => write(id, v) : null);
    }
    if (setting['kind'] == 'action') {
      return ListTile(contentPadding: EdgeInsets.zero, enabled: enabled,
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: summary.isEmpty ? null : Text(summary),
        trailing: const Icon(Icons.chevron_right), onTap: enabled ? () => action(id) : null);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(title, style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      if (summary.isNotEmpty) ...[
        const SizedBox(height: 5),
        Text(summary, style: text.bodySmall?.copyWith(color: colors.onSurfaceVariant, height: 1.4)),
      ],
      const SizedBox(height: 12),
      switch (setting['kind']) {
        'slider' => InlineSettingSlider(setting: setting, enabled: enabled, write: write),
        'choice' => InlineSettingChoice(setting: setting, enabled: enabled, write: write),
        'text' => InlineSettingText(setting: setting, enabled: enabled, write: write),
        _ => const SizedBox.shrink(),
      }
    ]);
  }
}

class InlineSettingSlider extends StatefulWidget {
  final Map<String, dynamic> setting;
  final bool enabled;
  final SettingWrite write;
  const InlineSettingSlider({super.key, required this.setting, required this.enabled, required this.write});
  @override State<InlineSettingSlider> createState() => _InlineSettingSliderState();
}
class _InlineSettingSliderState extends State<InlineSettingSlider> {
  final controller = TextEditingController();
  double? drag;
  bool editing = false;
  String? error;
  @override void dispose() { controller.dispose(); super.dispose(); }
  int get divisor => _int(widget.setting['divisor'], 1).clamp(1, 100000).toInt();
  String display(num raw) {
    final n = raw / divisor;
    return n == n.roundToDouble() ? n.toInt().toString() : n.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '');
  }
  Future<void> apply() async {
    final number = double.tryParse(controller.text.trim().replaceAll(',', '.'));
    final min = _int(widget.setting['min']);
    final max = _int(widget.setting['manualMax'], _int(widget.setting['max']));
    if (number == null || !number.isFinite || number * divisor < min || number * divisor > max) {
      setState(() => error = 'Enter ' + display(min) + '–' + display(max) + '.');
      return;
    }
    final ok = await widget.write(_str(widget.setting['key']), (number * divisor).round());
    if (mounted && ok) setState(() { editing = false; error = null; drag = null; });
  }
  @override Widget build(BuildContext context) {
    final s = widget.setting;
    final colors = Theme.of(context).colorScheme;
    final min = _int(s['min']).toDouble(), max = _int(s['max'], 100).toDouble();
    final step = _int(s['step'], 1).clamp(1, 10000000);
    final raw = drag ?? _int(s['value']).toDouble();
    final suffix = _str(s['suffix']);
    final divisions = ((max - min) / step).round().clamp(1, 10000).toInt();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (editing) ...[
        TextField(controller: controller, autofocus: true, enabled: widget.enabled,
          keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true),
          textInputAction: TextInputAction.done, onSubmitted: (_) => apply(),
          decoration: InputDecoration(labelText: 'Custom value', suffixText: suffix, errorText: error)),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: () => setState(() { editing = false; error = null; }), child: const Text('Cancel')),
          FilledButton(onPressed: widget.enabled ? apply : null, child: const Text('Apply')),
        ]),
      ] else Align(alignment: Alignment.centerRight, child: TextButton.icon(
        onPressed: widget.enabled ? () => setState(() {
          controller.text = display(raw); editing = true; error = null;
        }) : null,
        icon: const Icon(Icons.edit_outlined, size: 16),
        label: Text(display(raw) + (suffix.isEmpty ? '' : ' ' + suffix),
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: colors.primary)),
      )),
      Slider(value: raw.clamp(min, max).toDouble(), min: min, max: max > min ? max : min + 1,
        divisions: divisions,
        onChanged: widget.enabled && !editing ? (v) => setState(() => drag = v) : null,
        onChangeEnd: widget.enabled && !editing ? (v) async {
          final value = (min + ((v-min)/step).round()*step).clamp(min,max).round();
          await widget.write(_str(s['key']), value);
          if (mounted) setState(() => drag = null);
        } : null,
      ),
      Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        Text(display(min), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
        Text(display(max), style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
      ]),
    ]);
  }
}

class InlineSettingChoice extends StatefulWidget {
  final Map<String, dynamic> setting;
  final bool enabled;
  final SettingWrite write;
  const InlineSettingChoice({super.key, required this.setting, required this.enabled, required this.write});
  @override State<InlineSettingChoice> createState() => _InlineSettingChoiceState();
}
class _InlineSettingChoiceState extends State<InlineSettingChoice> {
  bool editing = false;
  String? resolutionSeed;
  final controller = TextEditingController();
  @override void dispose() { controller.dispose(); super.dispose(); }
  String get customKey => _str(widget.setting['customKey']);
  bool get resolution => customKey == 'edit_diy_w_h';
  bool matches(String a, String b) {
    if (a.isEmpty || b.isEmpty) return false;
    if (resolution) return a == b;
    final x = double.tryParse(a), y = double.tryParse(b);
    return x != null && y != null ? x == y : a == b;
  }
  Widget radio(String title, bool selected, VoidCallback? onTap, {String? subtitle}) {
    final colors = Theme.of(context).colorScheme;
    return Padding(padding: const EdgeInsets.only(bottom: 5), child: Semantics(
      selected: selected, button: true,
      child: Material(color: selected ? colors.primary.withValues(alpha: .10) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(borderRadius: BorderRadius.circular(10), onTap: onTap,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
            child: Row(children: [
              Icon(selected ? Icons.radio_button_checked : Icons.radio_button_off,
                color: selected ? colors.primary : colors.onSurfaceVariant, size: 21),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: onTap == null ? colors.onSurfaceVariant : colors.onSurface)),
                if (subtitle != null) Text(subtitle, style: TextStyle(color: colors.onSurfaceVariant, fontSize: 12)),
              ])),
            ])),
        )),
    ));
  }
  Future<void> apply() async {
    final ok = await widget.write(customKey, controller.text);
    if (mounted && ok) setState(() => editing = false);
  }
  @override Widget build(BuildContext context) {
    final s = widget.setting;
    final options = _maps(s['options']);
    final current = _str(s['value']), custom = _str(s['customValue']);
    final isCustom = customKey.isNotEmpty && matches(current, custom);
    final warn = isCustom || options.any((option) =>
      option['warning'] == true && _str(option['value']) == current);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final option in options)
        if (customKey.isEmpty || !matches(_str(option['value']), custom))
          radio(_str(option['label']), !editing && current == _str(option['value']),
            widget.enabled ? () {
              setState(() { editing = false; resolutionSeed = null; });
              widget.write(_str(s['key']), _str(option['value']));
            } : null),
      if (customKey.isNotEmpty) ...[
        radio(resolution ? 'Custom resolution' : 'Custom refresh rate', editing || isCustom,
          widget.enabled ? () {
            if (resolution) {
              if (editing || isCustom) return;
              setState(() {
                resolutionSeed = custom.isNotEmpty ? custom : current;
                editing = true;
              });
              if (parseCustomResolution(custom) != null) widget.write(customKey, custom);
            } else {
              setState(() {
                editing = true;
                controller.text = custom;
              });
            }
          } : null,
          subtitle: custom.isEmpty ? null : resolution ? custom.replaceAll('x', ' × ') : custom + ' Hz'),
        if (resolution && (editing || isCustom))
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 4, 6, 8),
            child: ResolutionFields(
              initialValue: resolutionSeed ?? custom,
              enabled: widget.enabled,
              onSave: (value) => widget.write(customKey, value),
            ),
          ),
        if (editing && !resolution) Padding(padding: const EdgeInsets.fromLTRB(10, 4, 6, 8),
          child: Column(children: [
            TextField(controller: controller, autofocus: true, enabled: widget.enabled,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textInputAction: TextInputAction.done, onSubmitted: (_) => apply(),
              decoration: const InputDecoration(labelText: 'Refresh rate (Hz)', hintText: '120')),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(onPressed: () => setState(() => editing = false), child: const Text('Cancel')),
              FilledButton(onPressed: widget.enabled ? apply : null, child: const Text('Apply')),
            ]),
          ])),
      ],
      if (warn && _str(s['warning']).isNotEmpty) Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(_str(s['warning']), style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant))),
    ]);
  }
}

class InlineSettingText extends StatefulWidget {
  final Map<String, dynamic> setting;
  final bool enabled;
  final SettingWrite write;
  const InlineSettingText({super.key, required this.setting, required this.enabled, required this.write});
  @override State<InlineSettingText> createState() => _InlineSettingTextState();
}
class _InlineSettingTextState extends State<InlineSettingText> {
  late final TextEditingController controller;
  @override void initState() { super.initState(); controller = TextEditingController(text: _str(widget.setting['value'])); }
  @override void dispose() { controller.dispose(); super.dispose(); }
  @override Widget build(BuildContext context) => Row(children: [
    Expanded(child: TextField(controller: controller, enabled: widget.enabled)),
    const SizedBox(width: 8),
    FilledButton(onPressed: widget.enabled ? () => widget.write(_str(widget.setting['key']), controller.text) : null,
      child: const Text('Apply')),
  ]);
}
