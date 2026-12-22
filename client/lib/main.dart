import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'core.dart';

void main() => runApp(const Nightshift());
const accent = Color(0xfff3bc78);
const background = Color(0xff101219);
const panel = Color(0xff1b202b);

class Nightshift extends StatelessWidget {
  const Nightshift({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Nightshift',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark, useMaterial3: true,
      scaffoldBackgroundColor: background,
      colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark,
        surface: panel, primary: accent),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true, fillColor: panel, border: OutlineInputBorder(),
      ),
      cardTheme: const CardThemeData(color: panel, margin: EdgeInsets.zero),
    ),
    home: const LibraryScreen(),
  );
}

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> with WidgetsBindingObserver {
  final storage = Storage();
  final search = TextEditingController();
  HostSettings settings = const HostSettings();
  Library? library;
  String status = 'Checking host';
  String? error;
  bool busy = false, loaded = false, cancelled = false;
  String? launching;
  int generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    search.addListener(() => setState(() {}));
    unawaited(initialize());
  }
  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    search.dispose();
    generation++;
    super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted && loaded && !busy) {
      unawaited(sync());
    }
  }
  Future<void> initialize() async {
    try {
      final s = await storage.settings();
      final cached = s.configured ? await storage.readCache(s) : null;
      if (!mounted) return;
      setState(() {
        settings = s; library = cached; loaded = true;
        status = s.configured ? 'Checking host' : 'Not connected';
      });
      if (s.configured) await sync();
    } catch (_) {
      if (mounted) setState(() {
        loaded = true; status = 'Not connected';
        error = 'Could not read local settings. Open Settings to reconnect.';
      });
    }
  }
  Future<void> sync({bool showError = false}) async {
    if (!settings.configured || busy) return;
    final s = settings;
    final op = ++generation;
    setState(() { busy = true; status = 'Syncing'; error = null; });
    try {
      final raw = await HostApi(s).get('/v1/library');
      final lib = Library.fromJson(raw);
      await storage.writeCache(s, raw);
      if (mounted && op == generation) {
        setState(() { library = lib; status = 'Online'; });
      }
    } catch (e) {
      if (mounted && op == generation) setState(() {
        status = 'Offline or sleeping';
        if (showError || library == null) {
          error = 'Host unavailable. Check its network, token and certificate fingerprint.';
        }
      });
    } finally {
      if (mounted && op == generation) setState(() => busy = false);
    }
  }
  Future<void> play(Game game) async {
    if (busy || !settings.configured || library == null) return;
    final s = settings;
    final original = library!;
    setState(() {
      busy = true; launching = game.name; status = 'Connecting'; error = null;
      cancelled = false;
    });
    try {
      bool ready = false;
      final api = HostApi(s);
      try {
        await api.get('/v1/status'); ready = true;
      } catch (_) {
        if (!cancelled) {
          setState(() => status = 'Waking gaming PC');
          await wake(s);
        }
      }
      final stop = DateTime.now().add(const Duration(seconds: 85));
      while (!ready && !cancelled && DateTime.now().isBefore(stop)) {
        try {
          await api.get('/v1/status'); ready = true;
        } catch (_) {
          await Future<void>.delayed(const Duration(seconds: 2));
        }
      }
      if (cancelled || !mounted) return;
      if (!ready) throw const SocketException('Host did not wake. Check Wake-on-LAN.');
      setState(() => status = 'Launching stream');
      // The Apollo app list may change while asleep; refresh before launching.
      final raw = await api.get('/v1/library');
      final fresh = Library.fromJson(raw);
      final matches = fresh.games.where((g) => g.id == game.id).toList();
      if (matches.isEmpty) throw StateError('This game is no longer published on Apollo.');
      if (fresh.hostName != original.hostName) throw StateError('Host identity changed. Refresh and retry.');
      await storage.writeCache(s, raw);
      if (cancelled || !mounted) return;
      await launchStream(s, fresh, matches.first);
      if (mounted) setState(() { library = fresh; status = 'Online'; });
    } catch (e) {
      if (!cancelled && mounted) setState(() {
        error = 'Could not launch: $e'; status = 'Launch failed';
      });
    } finally {
      if (mounted) setState(() { busy = false; launching = null; });
    }
  }

  Future<void> editSettings() async {
    if (busy) return;
    final newSettings = await showDialog<HostSettings>(context: context,
        builder: (context) => SettingsDialog(settings: settings));
    if (newSettings == null || !mounted) return;
    await storage.saveSettings(newSettings);
    final cached = await storage.readCache(newSettings);
    if (!mounted) return;
    setState(() { settings = newSettings; library = cached; error = null; });
    await sync(showError: true);
  }

  @override
  Widget build(BuildContext context) {
    final games = (library?.games ?? <Game>[]).where((game) =>
      game.name.toLowerCase().contains(search.text.trim().toLowerCase())).toList();
    return Scaffold(
      appBar: AppBar(
        backgroundColor: background,
        title: const Row(children: [
          Icon(Icons.nightlight_round, color: accent, size: 23), SizedBox(width: 10),
          Text('nightshift', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: -0.8))
        ]),
        actions: [
          IconButton(tooltip: 'Refresh library', onPressed: busy ? null : () => sync(showError: true),
              icon: const Icon(Icons.sync)),
          IconButton(tooltip: 'Host settings', onPressed: busy ? null : editSettings,
              icon: const Icon(Icons.settings_outlined)),
          const SizedBox(width: 7),
        ],
      ),
      body: SafeArea(child: Stack(children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Padding(padding: const EdgeInsets.fromLTRB(20, 14, 20, 13), child: Row(children: [
            Container(width: 9, height: 9, decoration: BoxDecoration(
                color: status == 'Online' ? const Color(0xff8bcea6) : accent, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(library?.hostName ?? 'Gaming PC', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(status, style: TextStyle(color: Colors.white.withValues(alpha: .6), fontSize: 12)),
            ])),
            if (library != null) Text('${library!.games.length} games', style: const TextStyle(color: Colors.white54)),
          ])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 20), child: TextField(
            controller: search, textInputAction: TextInputAction.search,
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search),
                hintText: 'Search your library', isDense: true),
          )),
          if (error != null) Padding(padding: const EdgeInsets.fromLTRB(20, 12, 20, 2),
            child: Row(children: [
              const Icon(Icons.info_outline, color: accent), const SizedBox(width: 8),
              Expanded(child: SelectableText(error!, style: const TextStyle(color: accent))),
            ])),
          Padding(padding: const EdgeInsets.fromLTRB(20, 22, 20, 12),
            child: Row(children: [
              Text('Your library', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700)),
              const Spacer(),
              if (library != null && status != 'Online')
                const Text('Saved offline', style: TextStyle(color: Colors.white54, fontSize: 12)),
            ])),
          Expanded(child: !loaded ? const Center(child: CircularProgressIndicator()) :
              library == null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(
                mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.dns_outlined, size: 48, color: accent),
                  const SizedBox(height: 16), const Text('Connect to your gaming PC',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  const Text('Sync your Apollo library once to browse it even when your host sleeps.', textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white60)),
                  const SizedBox(height: 20),
                  FilledButton.icon(onPressed: busy ? null : editSettings, icon: const Icon(Icons.link), label: const Text('Configure host')),
                ]))) : games.isEmpty ? const Center(child: Text('No games match your library.'))
              : GridView.builder(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 220,
                    crossAxisSpacing: 14, mainAxisSpacing: 16, childAspectRatio: .68),
                itemCount: games.length, itemBuilder: (context, i) =>
                  GameTile(game: games[i], enabled: !busy, onPlay: () => play(games[i])),
              )),
        ]),
        if (launching != null) Positioned.fill(child: ColoredBox(color: Colors.black.withValues(alpha: .84), child: Center(
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 350), child: Padding(padding: const EdgeInsets.all(28),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const CircularProgressIndicator(color: accent), const SizedBox(height: 24),
              Text(launching!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 23, fontWeight: FontWeight.bold)),
              const SizedBox(height: 10), Text(status, style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 20),
              OutlinedButton(onPressed: cancelled ? null : () => setState(() { cancelled = true; status = 'Cancelling'; }),
                child: const Text('Cancel')),
            ])))))),
      ])),
    );
  }
}

class GameTile extends StatelessWidget {
  final Game game;
  final bool enabled;
  final VoidCallback onPlay;
  const GameTile({super.key, required this.game, required this.enabled, required this.onPlay});
  @override
  Widget build(BuildContext context) {
    final art = game.art;
    return Card(clipBehavior: Clip.antiAlias, child: InkWell(
      onTap: enabled ? onPlay : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: Stack(fit: StackFit.expand, children: [
          if (art != null) Image.memory(art, fit: BoxFit.cover, errorBuilder: (_, __, ___) => fallback())
          else fallback(),
          const Positioned(right: 10, bottom: 10, child: CircleAvatar(backgroundColor: accent,
            foregroundColor: background, radius: 19, child: Icon(Icons.play_arrow_rounded))),
        ])),
        Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 13), child:
          Text(game.name, maxLines: 2, overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
      ]),
    ));
  }
  Widget fallback() => Container(decoration: const BoxDecoration(
      gradient: LinearGradient(colors: [Color(0xff293345), Color(0xff171e29)],
          begin: Alignment.topLeft, end: Alignment.bottomRight)),
      child: const Center(child: Icon(Icons.sports_esports_outlined, color: Colors.white38, size: 45)));
}

class SettingsDialog extends StatefulWidget {
  final HostSettings settings;
  const SettingsDialog({super.key, required this.settings});
  @override
  State<SettingsDialog> createState() => _SettingsDialogState();
}
class _SettingsDialogState extends State<SettingsDialog> {
  late final List<TextEditingController> fields;
  String? error;
  @override
  void initState() {
    super.initState();
    final s = widget.settings;
    fields = [s.url, s.token, s.fingerprint, s.mac, s.broadcast, s.desktopExe]
        .map((v) => TextEditingController(text: v)).toList();
  }
  @override
  void dispose() { for (final f in fields) { f.dispose(); } super.dispose(); }
  void save() {
    final s = HostSettings(url: fields[0].text.trim(), token: fields[1].text.trim(),
        fingerprint: fields[2].text.trim(), mac: fields[3].text.trim(),
        broadcast: fields[4].text.trim(), desktopExe: fields[5].text.trim());
    try { s.validate(); Navigator.pop(context, s); }
    catch (e) { setState(() => error = e.toString()); }
  }
  @override
  Widget build(BuildContext context) {
    const labels = ['Host HTTPS URL', 'Access token', 'Certificate fingerprint',
      'Ethernet MAC address', 'LAN broadcast address', 'Moonlight / Artemis executable'];
    return AlertDialog(title: const Text('Host settings'), content: SizedBox(width: 470,
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Copy the private connection details from the Nightshift host setup.', style: TextStyle(color: Colors.white60)),
        const SizedBox(height: 16),
        for (int i = 0; i < (Platform.isWindows ? 6 : 5); i++)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(
            controller: fields[i], obscureText: i == 1, autocorrect: false, enableSuggestions: false,
            decoration: InputDecoration(labelText: labels[i]),
          )),
        if (error != null) Text(error!, style: const TextStyle(color: accent)),
      ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: save, child: const Text('Save and sync'))],
    );
  }
}
