import 'dart:async';
import 'package:flutter/foundation.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport, RenderBox;
import 'android_layout.dart';
import 'ambient_spill.dart';
import 'echo_material.dart';
import 'library_refresh.dart';
import 'demo_settings.dart';
import 'demo_session.dart';
import 'core.dart';
import 'demo.dart';
import 'artwork.dart';
import 'game_catalog.dart';
import 'game_detail_layout.dart';
import 'preview_controls.dart';
import 'artwork_settings.dart';
import 'settings_view.dart';
import 'resolution_fields.dart';
import 'stream_resolution.dart';
import 'stream_resolution_view.dart';

void main() => runApp(const EchoApp());
class EchoApp extends StatelessWidget {
  const EchoApp({super.key, this.catalog});
  final GameCatalog? catalog;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Nightshift Echo',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      brightness: Brightness.dark, useMaterial3: true,
      scaffoldBackgroundColor: ink,
      colorScheme: const ColorScheme.dark(
        primary: accent, onPrimary: ink, surface: surface,
        secondary: green, onSurface: Color(0xfff1f2f6),
        outline: edge, error: Color(0xffffa7a7),
        surfaceContainerLow: surface,
        surfaceContainer: surface,
        surfaceContainerHigh: raised,
        surfaceContainerHighest: raised,
        errorContainer: closeActionColor,
        onErrorContainer: closeActionText,
      ),
      dividerColor: edge,
      appBarTheme: const AppBarTheme(backgroundColor: ink, surfaceTintColor: Colors.transparent),
      cardTheme: const CardThemeData(color: surface, surfaceTintColor: Colors.transparent),
      dialogTheme: const DialogThemeData(backgroundColor: panelMaterial, surfaceTintColor: Colors.transparent),
      popupMenuTheme: const PopupMenuThemeData(color: panelMaterial, surfaceTintColor: Colors.transparent),
      bottomSheetTheme: const BottomSheetThemeData(backgroundColor: panelMaterial, surfaceTintColor: Colors.transparent),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: surface, contentPadding: const EdgeInsets.symmetric(vertical: 15, horizontal: 15),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: edge)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: edge)),
      ),
      filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
        minimumSize: const Size(96, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      )),
      outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
        minimumSize: const Size(96, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        side: const BorderSide(color: edge),
      )),
      navigationBarTheme: const NavigationBarThemeData(
        backgroundColor: surface, indicatorColor: raised, labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    ),
    builder: (context, child) => Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.gameButtonA): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.gameButtonB): DismissIntent(),
      },
      child: child!,
    ),
    home: EchoScreen(catalog: catalog),
  );
}

enum EchoPage { library, favorites, origin, settings }
enum SortMode { alphabetical, recent }
enum _InitialLaunchPhase { fade, expand, covered, reveal }

class EchoScreen extends StatefulWidget {
  const EchoScreen({super.key, this.catalog});
  final GameCatalog? catalog;
  @override
  State<EchoScreen> createState() => _EchoScreenState();
}
class _EchoScreenState extends State<EchoScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  final storage = Storage();
  late final GameCatalog catalog = widget.catalog ?? GameCatalog();
  bool _catalogStarted = false;
  final search = TextEditingController();
  HostSettings settings = const HostSettings();
  Library? library;
  EchoPage page = EchoPage.library;
  SortMode sort = SortMode.recent;
  final Set<String> favourites = {};
  final List<String> recent = [];
  List<String> libraryRecent = const [];
  bool searchActive = false;
  String status = 'Connecting';
  String? error;
  Game? launching, demoRetry;
  String? detailGameId;
  String? launchError, launchErrorGameId;
  final previewArtworkKey = GlobalKey();
  final launchViewportKey = GlobalKey();
  final inlineArtworkKey = GlobalKey();
  late final initialLaunchAnimation = AnimationController(vsync: this);
  _InitialLaunchPhase? initialLaunchPhase;
  Rect? initialLaunchBounds;
  Completer<void>? fullscreenVideoPaint;
  final desktopViewportKey = GlobalKey();
  final androidViewportKey = GlobalKey();
  final settingsButtonKey = GlobalKey();
  final gameSettingsCardKey = GlobalKey();
  final headerCoverKey = GlobalKey();
  final libraryCoverKeys = <String, GlobalKey>{};
  late final gamePageAnimation = AnimationController(vsync: this, value: 1);
  Rect? gamePageSource;
  Rect? gamePageDestination;
  bool settingsOpen = false;
  FocusNode? returnFocus;
  Future<StreamFormat>? detailQuality;
  String? qualityGameId;
  final libraryScroll = ScrollController();
  final Map<String, FocusNode> gameFocus = {};
  bool busy = false, loaded = false, demo = true, cancelled = false;
  int generation = 0, launchStep = 0;
  Game? demoSession;
  NativeOriginSession? nativeOriginSession;
  StreamSubscription<NativeOriginSession?>? nativeOriginSessionSubscription;
  StreamFormat? demoSessionFormat;
  bool demoFullscreen = false;
  bool materialsActive = true;
  final displayedArtwork = ValueNotifier<DisplayedArtwork?>(null);
  Rect? cinematicSource;
  bool cinematicFromPreview = false;
  late final cinematic = AnimationController(vsync: this, value: 1);
  late final demoMotion = AnimationController(vsync: this, duration: const Duration(seconds: 12));
  bool demoPaired = false, demoAutoSleep = true, demoWakeTimeout = false;
  bool demoDisconnected = false;
  bool demoCloseFails = false;
  bool closingDemoGame = false;
  String? demoCloseError;
  final demoSettings = DemoSettings();
  final resolutionSettings = StreamResolutionSettings();
  StreamSubscription<Object?>? resolutionDisplaySubscription;
  bool measuredResolutionDisplay = false;
  bool _explicitDemoResolution = false;
  final demoDefaults = {for (final setting in DemoSetting.values) setting: setting.defaultValue};
  final demoProfiles = <String, Map<DemoSetting, String>>{};
  bool embeddedStreaming = false;
  bool favouritesOnly = false;
  bool get androidLayout => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  bool get showingFavourites => androidLayout ? favouritesOnly : page == EchoPage.favorites;
  String? selectedOrigin;
  OriginSnapshot origins = const OriginSnapshot();
  Timer? discoveryTimer;
  bool readingOrigins = false, originAction = false;
  String? originError;
  List<Game> get games => demo
      ? [for (final appId in demoSteamAppIds)
          Game('steam-$appId', 'Steam game', null, null, steamAppId: appId)]
      : library?.games ?? [];

  @override
  void initState() {
    super.initState();
    catalog.addListener(_catalogChanged);
    unawaited(catalog.initialize());
    WidgetsBinding.instance.addObserver(this);
    unawaited(loadDemoSettings());
    resolutionSettings.addListener(_resolutionChanged);
    if (androidLayout) {
      resolutionDisplaySubscription = const EventChannel('nightshift/resolution-display')
          .receiveBroadcastStream().listen((_) => _measureResolutionDisplay(), onError: (Object _) {});
    }
    search.addListener(() {
      if (!mounted) return;
      final active = search.text.trim().isNotEmpty;
      if (androidLayout && active && !searchActive && libraryScroll.hasClients) {
        libraryScroll.jumpTo(0);
      }
      setState(() => searchActive = active);
    });
    if (supportsLiveHost) {
      unawaited(initialize());
    } else {
      // The browser and unsupported desktop platforms are intentionally demo-only.
      // Do not touch native secure-storage plugins in these environments.
      loaded = true;
      demo = true;
      status = 'Sleeping';
    }
  }
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!measuredResolutionDisplay) {
      measuredResolutionDisplay = true;
      _measureResolutionDisplay();
    }
    final locale = View.of(context).platformDispatcher.locale.languageCode;
    catalog.language = switch (locale) {
      'de' => 'german', 'fr' => 'french', 'es' => 'spanish', 'it' => 'italian',
      'pt' => 'portuguese', 'ru' => 'russian', 'pl' => 'polish', 'ja' => 'japanese',
      'ko' => 'koreana', 'zh' => 'schinese', _ => 'english',
    };
    if (!_catalogStarted) {
      _catalogStarted = true;
      if (demo) unawaited(catalog.warm(games));
    }
  }

  @override
  void didChangeMetrics() {
    if (!androidLayout) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _measureResolutionDisplay();
    });
  }

  void _measureResolutionDisplay() {
    if (!mounted || !androidLayout) return;
    unawaited(resolutionSettings.measure(View.of(context).display.size)
      .catchError((Object _) {}));
  }

  void _resolutionChanged() {
    if (mounted) setState(() => detailQuality = null);
  }

  void _catalogChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    catalog.removeListener(_catalogChanged);
    unawaited(resolutionDisplaySubscription?.cancel());
    resolutionSettings.removeListener(_resolutionChanged);
    resolutionSettings.dispose();
    if (widget.catalog == null) catalog.dispose();
    if (demoFullscreen && androidLayout) unawaited(setPlayerFullscreen(false));
    search.dispose();
    final readiness = fullscreenVideoPaint;
    if (readiness != null && !readiness.isCompleted) readiness.complete();
    initialLaunchAnimation.dispose();
    cinematic.dispose();
    gamePageAnimation.dispose();
    demoMotion.dispose();
    displayedArtwork.dispose();
    libraryScroll.dispose();
    for (final node in gameFocus.values) {
      node.dispose();
    }
    discoveryTimer?.cancel();
    unawaited(nativeOriginSessionSubscription?.cancel());
    if (embeddedStreaming) unawaited(stopOriginDiscovery().catchError((Object _) {}));
    generation++;
    super.dispose();
  }
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!mounted) return;
    final active = state == AppLifecycleState.resumed;
    if (materialsActive != active) setState(() => materialsActive = active);
    if (!loaded) return;
    if (active) {
      _measureResolutionDisplay();
      if (detailGameId == null && !demoFullscreen) restoreGameFocus();
      if (page == EchoPage.origin && embeddedStreaming && !demo) unawaited(beginDiscovery());
      if (!busy && !demo) unawaited(sync());
    } else {
      discoveryTimer?.cancel();
    }
  }
  Future<void> loadDemoSettings() async {
    _explicitDemoResolution = await demoSettings.read('defaults.resolution') != null;
    final profiles = <String, Map<DemoSetting, String>>{};
    final defaults = Map<DemoSetting, String>.of(demoDefaults);
    final paired = await demoSettings.read('paired');
    final autoSleep = await demoSettings.read('autoSleep');
    for (final setting in DemoSetting.values) {
      final value = await demoSettings.read('defaults.${setting.name}');
      if (value != null && setting.accepts(value)) defaults[setting] = value;
    }
    for (final appId in demoSteamAppIds) {
      final profile = <DemoSetting, String>{};
      for (final setting in DemoSetting.values) {
        final value = await demoSettings.read('game.steam-$appId.${setting.name}');
        if (value != null && setting.accepts(value)) profile[setting] = value;
      }
      profiles['steam-$appId'] = profile;
    }
    if (!mounted) return;
    setState(() {
      for (final entry in defaults.entries) {
        if (demoDefaults[entry.key] == entry.key.defaultValue) demoDefaults[entry.key] = entry.value;
      }
      for (final entry in profiles.entries) {
        demoProfiles.putIfAbsent(entry.key, () => entry.value);
      }
      demoPaired = demoPaired || paired == 'true';
      demoAutoSleep = demoAutoSleep && autoSleep != 'false';
    });
  }

  void saveDemoSetting(String key, String? value) {
    unawaited(demoSettings.save(key, value).catchError((Object _) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save your demo settings.')),
      );
    }));
  }

  void editDemoGame(Game game) {
    if (androidLayout) {
      unawaited(openAndroidSettings(game: game));
      return;
    }
    if (embeddedStreaming) {
      final profile = gameProfileId(demo ? 'demo' : (selectedOrigin ?? ''), game.id);
      Navigator.of(context, rootNavigator: true).push(MaterialPageRoute<void>(
        builder: (context) => EchoSettingsView(
          useToolbar: true,
          gameName: catalog.titleFor(game),
          demo: demo,
          demoEnabled: false,
          onDemo: (_) {},
          load: () => streamSettingsSnapshot(profile: profile),
          change: (key, value) => changeStreamSetting(key, value, profile: profile),
          action: (_) async => [],
          reset: () => _resetResolutionProfile(profile),
        ),
      ));
      return;
    }
    final profile = demoProfiles.putIfAbsent(game.id, () => {});
    showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(builder: (context, update) => AlertDialog(
        title: Text('${catalog.titleFor(game)} settings'),
        content: SingleChildScrollView(child: DemoQualityFields(
          values: profile,
          defaults: demoDefaults,
          onChanged: (setting, value) {
            update(() {
              if (value == null) {
                profile.remove(setting);
              } else {
                profile[setting] = value;
              }
            });
            saveDemoSetting('game.${game.id}.${setting.name}', value);
          },
        )),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))],
      )),
    );
  }

  Future<void> initialize() async {
    try {
      final embedded = await hasEmbeddedStreaming();
      final s = await storage.settings();
      final uuid = embedded ? await storage.selectedOrigin() : null;
      final cached = embedded
          ? (uuid == null ? null : await storage.readOriginCache(uuid))
          : (s.configured ? await storage.readCache(s) : null);
      final preferences = await storage.readPreferences();
      if (!mounted) return;
      setState(() {
        embeddedStreaming = embedded;
        selectedOrigin = uuid;
        settings = s; library = cached; loaded = true;
        demo = embedded ? uuid == null : !s.configured || !supportsLiveHost;
        status = demo ? 'Sleeping' : 'Checking connection';
        favourites.addAll(preferences['favourites'] ?? <String>[]);
        recent.addAll(preferences['recent'] ?? <String>[]);
        libraryRecent = List.of(recent);
      });
      if (embedded) {
        nativeOriginSessionSubscription = watchNativeOriginSession().listen((session) {
          if (mounted) setState(() => nativeOriginSession = session);
        }, onError: (Object _) {
          if (mounted) setState(() => nativeOriginSession = null);
        });
      }
      if (embeddedStreaming && page == EchoPage.origin && !demo) unawaited(beginDiscovery());
      if (!demo) await sync();
    } catch (_) {
      if (mounted) {
        final embedded = await hasEmbeddedStreaming();
        if (mounted) setState(() { embeddedStreaming = embedded; demo = true; loaded = true; status = 'Sleeping'; });
      }
    }
  }
  void savePreferences() {
    unawaited(storage.savePreferences({'favourites': favourites.toList(), 'recent': recent}).catchError((Object _) {}));
  }
  void toggleFavorite(Game game) {
    setState(() {
      if (!favourites.add(game.id)) favourites.remove(game.id);
    });
    savePreferences();
  }
  void recordPlay(Game game) {
    recent.remove(game.id);
    recent.insert(0, game.id);
    if (recent.length > 40) recent.removeLast();
    savePreferences();
  }
  void navigate(EchoPage next) {
    if (busy && launching != null) return;
    if (androidLayout && next == EchoPage.origin) FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      if (androidLayout && next == EchoPage.library && page != EchoPage.library) {
        libraryRecent = List.of(recent);
      }
      page = next;
      if (!androidLayout) search.clear();
    });
    if (embeddedStreaming) {
      if (next == EchoPage.origin && !demo) {
        unawaited(beginDiscovery());
      } else {
        discoveryTimer?.cancel();
        if (!busy && !originAction) unawaited(stopOriginDiscovery().catchError((Object _) {}));
      }
    }
  }
  void setDemo(bool value) {
    if (!supportsLiveHost && !value) return;
    if (!value && demoSession != null) endDemoSession();
    if (embeddedStreaming && !value && selectedOrigin == null) {
      setState(() { demo = false; status = 'Not connected'; });
      navigate(EchoPage.origin);
      return;
    }
    setState(() {
      generation++; busy = false; demo = value; error = null;
      detailGameId = null; detailQuality = null;
      status = demo ? 'Sleeping' : 'Not connected';
      if (page != EchoPage.settings) page = EchoPage.library; search.clear();
    });
    if (!demo && (embeddedStreaming ? selectedOrigin != null : settings.configured)) unawaited(sync());
  }
  Future<void> sync({bool showError = false}) async {
    if (demo || busy || (embeddedStreaming ? selectedOrigin == null : !settings.configured)) return;
    final uuid = selectedOrigin;
    final s = settings;
    final op = ++generation;
    setState(() { busy = true; status = 'Syncing library'; error = null; });
    try {
      final raw = embeddedStreaming ? await nativeLibrary(uuid!) : await HostApi(s).get('/v1/library');
      final lib = Library.fromJson(raw);
      if (embeddedStreaming) {
        await storage.writeOriginCache(uuid!, raw);
      } else {
        await storage.writeCache(s, raw);
      }
      if (mounted && op == generation) setState(() { library = lib; status = 'Online'; });
    } catch (_) {
      if (mounted && op == generation) setState(() {
        status = 'Offline or sleeping';
        if (showError || library == null) error = embeddedStreaming ? 'Origin unavailable. Check pairing and networking.' : 'Origin unavailable. Check networking and credentials.';
      });
    } finally {
      if (mounted && op == generation) {
        setState(() => busy = false);
        if (embeddedStreaming && page != EchoPage.origin && !originAction) {
          unawaited(stopOriginDiscovery().catchError((Object _) {}));
        }
      }
    }
  }
  Future<void> editSettings() async {
    if (busy || !supportsLiveHost) return;
    if (embeddedStreaming) { navigate(EchoPage.origin); return; }
    final s = await showDialog<HostSettings>(context: context,
        builder: (_) => SettingsDialog(settings: settings));
    if (s == null || !mounted) return;
    try {
      await storage.saveSettings(s);
      final cached = await storage.readCache(s);
      if (!mounted) return;
      setState(() { settings = s; library = cached; demo = false; status = 'Checking connection'; error = null; page = EchoPage.library; });
      await sync(showError: true);
    } catch (e) {
      if (mounted) setState(() => error = 'Unable to save connection: $e');
    }
  }
  Future<void> wakeOrigin() async {
    if (busy || demo || !settings.configured) return;
    setState(() { busy = true; status = 'Sending wake request'; error = null; });
    try {
      await wake(settings);
      final api = HostApi(settings);
      final stop = DateTime.now().add(const Duration(seconds: 85));
      while (mounted && DateTime.now().isBefore(stop)) {
        try {
          await api.get('/v1/status');
          if (mounted) setState(() { busy = false; status = 'Online'; });
          await sync(showError: true);
          return;
        } catch (_) { await Future<void>.delayed(const Duration(seconds: 2)); }
      }
      if (mounted) setState(() { status = 'Offline or sleeping'; error = 'Origin did not respond to Wake-on-LAN.'; });
    } catch (_) {
      if (mounted) setState(() => error = 'Wake-on-LAN failed.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
  Future<void> openPlayer() async {
    if (!supportsLiveHost || (demo && !embeddedStreaming)) return;
    try { await openStreamingClient(settings); }
    catch (e) { if (mounted) setState(() => error = 'Could not open streaming client: $e'); }
  }
  Future<void> beginDiscovery() async {
    if (!embeddedStreaming || page != EchoPage.origin) return;
    discoveryTimer?.cancel();
    try {
      await startOriginDiscovery();
      if (!mounted || page != EchoPage.origin) return;
      await refreshOrigins();
      if (!mounted || page != EchoPage.origin) return;
      discoveryTimer?.cancel();
      discoveryTimer = Timer.periodic(const Duration(seconds: 2), (_) => unawaited(refreshOrigins()));
    } catch (_) {
      if (mounted) setState(() => originError = 'Could not start LAN discovery.');
    }
  }

  Future<void> refreshOrigins() async {
    if (readingOrigins || !embeddedStreaming || page != EchoPage.origin) return;
    readingOrigins = true;
    try {
      final snapshot = await originSnapshot();
      if (mounted && page == EchoPage.origin) setState(() => origins = snapshot);
    } catch (_) {
      if (mounted) setState(() => originError = 'Could not refresh the host list.');
    } finally { readingOrigins = false; }
  }

  Future<void> chooseOrigin(OriginHost host) async {
    if (busy || originAction || (!host.saved && !host.paired)) return;
    setState(() => originAction = true);
    try {
      await storage.saveSelectedOrigin(host.uuid);
      final cached = await storage.readOriginCache(host.uuid);
      if (!mounted) return;
      setState(() {
        generation++;
        demoMotion.stop();
        resetDemoSession();
        selectedOrigin = host.uuid; demo = false; library = cached;
        libraryRecent = List.of(recent);
        detailGameId = null; detailQuality = null;
        status = host.online ? 'Checking connection' : 'Offline or sleeping';
        originError = null; error = null; page = EchoPage.library;
        discoveryTimer?.cancel();
      });
      await sync();
    } catch (_) {
      if (mounted) setState(() => originError = 'Could not select this Origin.');
    } finally {
      if (mounted) {
        setState(() => originAction = false);
        if (page != EchoPage.origin && !busy) unawaited(stopOriginDiscovery().catchError((Object _) {}));
      }
    }
  }

  Future<void> connectOrigin(OriginHost host) async {
    if (originAction || busy) return;
    if (host.saved && (host.paired || !host.online)) { await chooseOrigin(host); return; }
    if (!host.online) return;
    setState(() { originAction = true; originError = null; });
    try {
      final pin = await originPin();
      if (!mounted) return;
      final paired = await showDialog<OriginHost>(context: context, barrierDismissible: false,
        builder: (_) => PairOriginDialog(host: host, pin: pin));
      if (!mounted) return;
      await refreshOrigins();
      if (paired != null && mounted) {
        setState(() => originAction = false);
        await chooseOrigin(paired);
      }
    } catch (_) {
      if (mounted) setState(() => originError = 'Could not start pairing.');
    } finally {
      if (mounted) {
        setState(() => originAction = false);
        if (page != EchoPage.origin && !busy) unawaited(stopOriginDiscovery().catchError((Object _) {}));
      }
    }
  }

  Future<void> manualOrigin() async {
    if (originAction || busy) return;
    final address = await showDialog<String>(context: context, builder: (_) => const ManualOriginDialog());
    if (address == null || !mounted) return;
    setState(() { originAction = true; originError = null; });
    try {
      final host = await addOrigin(address);
      if (!mounted) return;
      await refreshOrigins();
      if (!mounted) return;
      setState(() => originAction = false);
      await connectOrigin(host);
    } catch (_) {
      if (mounted) setState(() => originError = 'Could not find that PC. Check its address and network.');
    } finally {
      if (mounted) {
        setState(() => originAction = false);
        if (page != EchoPage.origin && !busy) unawaited(stopOriginDiscovery().catchError((Object _) {}));
      }
    }
  }

  Future<void> wakeFromDirectory(OriginHost host) async {
    if (originAction || busy) return;
    setState(() { originAction = true; originError = null; });
    try {
      await wakeSavedOrigin(host.uuid);
      if (mounted) setState(() => originError = 'Wake request sent to ${host.name}. Waiting for it to appear online.');
    } catch (_) {
      if (mounted) setState(() => originError = 'Could not send Wake-on-LAN to ${host.name}.');
    } finally {
      if (mounted) {
        setState(() => originAction = false);
        if (page != EchoPage.origin && !busy) unawaited(stopOriginDiscovery().catchError((Object _) {}));
      }
    }
  }

  Future<void> removeOrigin(OriginHost host) async {
    if (originAction || busy) return;
    final confirmed = await showDialog<bool>(context: context, builder: (_) => AlertDialog(
      title: Text('Forget ${host.name}?'),
      content: const Text('Removes this PC and its saved pairing from Echo. You can add it again later.'),
      actions: [TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Forget'))]));
    if (confirmed != true || !mounted) return;
    setState(() { originAction = true; originError = null; });
    try {
      await forgetOrigin(host.uuid);
      await storage.clearOriginCache(host.uuid);
      if (selectedOrigin == host.uuid) {
        await storage.saveSelectedOrigin(null);
        if (mounted) setState(() { selectedOrigin = null; library = null; demo = true; status = 'Sleeping'; });
      }
      await refreshOrigins();
    } catch (_) {
      if (mounted) setState(() => originError = 'Could not forget this PC.');
    } finally {
      if (mounted) {
        setState(() => originAction = false);
        if (page != EchoPage.origin && !busy) unawaited(stopOriginDiscovery().catchError((Object _) {}));
      }
    }
  }

  Future<void> play(Game game) async {
    if (busy || closingDemoGame || (!demo && (library == null || (embeddedStreaming ? selectedOrigin == null : !settings.configured)))) return;
    if (!demo && runningOriginGame?.id == game.id) {
      await resumeOriginGame(game);
      return;
    }
    final active = demoSession;
    if (active != null) {
      if (game.id == active.id) {
        if (androidLayout) {
          openInlineFullscreen();
        } else {
          openDemoFullscreen(previewArtworkKey);
        }
        return;
      }
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => ListenableBuilder(
          listenable: catalog,
          builder: (context, _) => AlertDialog(
          title: Text('Close ${catalog.titleFor(active)}?'),
          content: Text('${catalog.titleFor(active)} will close before ${catalog.titleFor(game)} launches. Any unsaved progress may be lost.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Close and launch')),
          ],
        )),
      );
      if (!mounted || replace != true || demoSession != active || busy) return;
      if (!await closeDemoGame()) {
        if (mounted && androidLayout && demoSession == active) unawaited(detail(active));
        return;
      }
      if (!mounted) return;
    }
    if (androidLayout) returnFocus = gameCardFocus(game.id);
    final mode = demo;
    final timeout = mode && demoWakeTimeout && status != 'Online';
    final s = settings;
    final original = library;
    setState(() {
      busy = true; launching = game; launchStep = 0;
      status = embeddedStreaming && !mode ? 'Connecting stream' : 'Waking Origin';
      error = null; demoRetry = null; launchError = null; launchErrorGameId = null;
      cancelled = false;
    });
    try {
      if (mode) {
        for (int i = 0; i < 3; i++) {
          if (!mounted || cancelled) return;
          setState(() => launchStep = i);
          await Future<void>.delayed(const Duration(milliseconds: 750));
          if (timeout && i == 0 && mounted && !cancelled) {
            setState(() {
              demoWakeTimeout = false;
              status = 'Sleeping';
              showLaunchError(game, 'Demo Origin did not wake.');
            });
            return;
          }
        }
        if (!mounted || cancelled) return;
        StreamFormat? format;
        if (androidLayout) {
          try {
            format = await (detailQuality ?? effectiveStreamFormat(game));
          } on PlatformException {
            format = demoStreamFormat(game);
          }
        }
        if (!mounted || cancelled) return;
        demoMotion.value = 0;
        if (androidLayout) {
          await openInitialDemoFullscreen(game, format);
        } else {
          setState(() {
            demoSession = game;
            demoSessionFormat = format;
          });
          openDemoFullscreen(null);
        }
        if (mounted && !cancelled && demoSession?.id == game.id) {
          setState(() {
            status = 'Online';
            recordPlay(game);
          });
        }
        return;
      }
      // The embedded native launcher resolves the paired PC and wakes it if needed.
      // No second Origin API, token or certificate is required on Android.
      if (embeddedStreaming) {
        if (original == null || original.hostUuid != selectedOrigin) {
          throw StateError('Select a saved Origin first.');
        }
        setState(() => launchStep = 2);
        final reduceMotion = MediaQuery.disableAnimationsOf(context);
        final artwork = await catalog.cachedLandscapePath(game);
        if (!mounted || cancelled) return;
        final handedOffUnderCover = await coverInitialLaunch(game);
        if (!mounted || cancelled) return;
        final quality = await effectiveStreamFormat(game);
        if (!mounted || cancelled) return;
        final connected = await launchStream(s, original, game,
          resolution: (quality.width, quality.height),
          artworkPath: artwork, reduceMotion: reduceMotion,
          cinematicLaunch: handedOffUnderCover);
        if (mounted) setState(() {
          status = connected ? 'Online' : 'Connection cancelled';
          if (connected) recordPlay(game);
        });
        return;
      }
      bool ready = false;
      final api = HostApi(s);
      try { await api.get('/v1/status'); ready = true; }
      catch (_) { if (!cancelled) await wake(s); }
      final stop = DateTime.now().add(const Duration(seconds: 85));
      while (!ready && !cancelled && DateTime.now().isBefore(stop)) {
        try { await api.get('/v1/status'); ready = true; }
        catch (_) { await Future<void>.delayed(const Duration(seconds: 2)); }
      }
      if (!mounted || cancelled) return;
      if (!ready) throw StateError('Origin did not wake. Check Wake-on-LAN.');
      setState(() => launchStep = 1);
      final raw = await api.get('/v1/library');
      final fresh = Library.fromJson(raw);
      final matches = fresh.games.where((g) => g.id == game.id).toList();
      if (matches.isEmpty) throw StateError('This game is no longer available on this Origin.');
      if (fresh.hostName != original!.hostName ||
          (original.hostUuid.isNotEmpty && fresh.hostUuid != original.hostUuid)) {
        throw StateError('Host identity changed. Refresh and retry.');
      }
      await storage.writeCache(s, raw);
      if (!mounted || cancelled) return;
      setState(() => launchStep = 2);
      await launchStream(s, fresh, matches.first);
      if (mounted) setState(() { library = fresh; status = 'Online'; recordPlay(game); });
    } on TickerCanceled {
      // Back or disposal interrupted the initial transition.
    } catch (e) {
      if (mounted && !cancelled) setState(() {
        showLaunchError(game, e is PlatformException
            ? e.message ?? 'Could not start the stream.'
            : 'Could not launch: $e');
        status = 'Launch failed';
      });
    } finally {
      if (mounted) {
        if (initialLaunchPhase != null && demoFullscreen && (cancelled || launchError != null)) {
          demoMotion.stop();
          await setPlayerFullscreen(false);
          if (mounted) setState(resetDemoSession);
        }
        if (!mounted) return;
        setState(() {
          initialLaunchPhase = null;
          initialLaunchBounds = null;
          busy = false;
          launching = null;
          if (cancelled) status = demo ? 'Sleeping' : 'Connection cancelled';
        });
        if (!demoFullscreen && detailGameId == null) restoreGameFocus();
      }
    }
  }

  void showLaunchError(Game game, String message) {
    if (androidLayout && detailGameId == game.id) {
      launchError = message;
      launchErrorGameId = game.id;
    } else {
      error = message;
      demoRetry = game;
    }
  }

  List<String> get browserRecent => androidLayout ? libraryRecent : recent;

  List<Game> filteredGames() {
    final order = browserRecent;
    final q = search.text.trim().toLowerCase();
    final list = games.where((game) =>
        catalog.titleFor(game).toLowerCase().contains(q) &&
        (!showingFavourites || favourites.contains(game.id))).toList();
    list.sort((a, b) {
      if (sort == SortMode.recent) {
        final ai = order.indexOf(a.id), bi = order.indexOf(b.id);
        final c = (ai < 0 ? 9999 : ai).compareTo(bi < 0 ? 9999 : bi);
        if (c != 0) return c;
        if (demo) return demoSteamAppIds.indexOf(a.steamAppId ?? 0).compareTo(demoSteamAppIds.indexOf(b.steamAppId ?? 0));
      }
      return catalog.titleFor(a).toLowerCase().compareTo(catalog.titleFor(b).toLowerCase());
    });
    return list;
  }
  Future<StreamFormat> effectiveStreamFormat(Game game) async {
    if (!androidLayout && !embeddedStreaming) return demoStreamFormat(game);
    await resolutionSettings.ready;
    if (demo && !embeddedStreaming) {
      final from = demoStreamFormat(game);
      final choice = _demoResolutionChoice(game);
      final size = choice.effective(resolutionSettings.display);
      return size == null ? from : StreamFormat(size.$1, size.$2, from.fps, from.bitrateMbps);
    }
    if (!embeddedStreaming) return demoStreamFormat(game);
    final id = gameProfileId(demo ? 'demo' : (selectedOrigin ?? ''), game.id);
    final quality = await streamLaunchQuality(id);
    final oldSize = ((quality['width'] as num).toInt(), (quality['height'] as num).toInt());
    final legacy = quality['resolutionOverridden'] == true || quality['resolutionConfigured'] == true
        ? ResolutionChoice.legacy(oldSize) : null;
    final choice = resolutionSettings.choice(id, _resolutionPosture, legacy: legacy,
      inherit: quality['resolutionOverridden'] != true);
    var size = androidLayout
        ? choice.effective(resolutionSettings.display) ?? oldSize : oldSize;
    if (androidLayout && choice.native) {
      try {
        size = await resolutionSettings.fitDecoder(id, choice.ratio, size);
      } on PlatformException {
        // Native launch validates dimensions again and reports the reason if unsupported.
      }
    }
    final (width, height) = size;
    return StreamFormat(
      width, height,
      quality['fps'] as num, (quality['bitrate'] as num) / 1000,
      encoding: quality['encoding'] as String? ?? 'Auto',
      hdr: quality['hdr'] == true,
    );
  }

  DisplayPosture? get _resolutionPosture =>
      resolutionSettings.separate ? resolutionSettings.activePosture : null;

  ResolutionChoice _demoResolutionChoice(Game game) {
    final manual = demoProfiles[game.id]?[DemoSetting.resolution];
    final inherited = _explicitDemoResolution ? demoDefaults[DemoSetting.resolution] : null;
    final old = manual ?? inherited;
    return resolutionSettings.choice('demo-${game.id}', _resolutionPosture,
      inherit: manual == null, legacy: old == null ? null : _demoResolutionSeed(old));
  }

  ResolutionChoice _demoResolutionSeed(String old) => ResolutionChoice.legacy(
    parseCustomResolution(old) ?? switch (old) {
      '1080p' => (1920, 1080),
      '2160p' => (3840, 2160),
      _ => (2560, 1440),
    },
  );

  Widget _resolutionPage({String? profile, Game? game, ResolutionChoice? legacy,
      bool inherit = true}) => StreamResolutionView(
    settings: resolutionSettings, game: profile, legacy: legacy, inherit: inherit,
    fitDecoder: embeddedStreaming
        ? (ratio, size) => resolutionSettings.fitDecoder(profile, ratio, size) : null,
    artwork: CatalogScope(notifier: catalog, child: GameArtwork(game: game ??
      Game('steam-${demoSteamAppIds.first}', 'Steam game', null, null,
        steamAppId: demoSteamAppIds.first))),
  );

  Future<SettingsRows> _resetResolutionProfile(String profile) async {
    final rows = await resetStreamProfile(profile);
    await resolutionSettings.resetGame(profile);
    return rows;
  }

  void _openStandaloneResolution(BuildContext context, {Game? game}) {
    final profile = game == null ? null : 'demo-${game.id}';
    final manual = game == null ? null : demoProfiles[game.id]?[DemoSetting.resolution];
    final old = manual ?? (_explicitDemoResolution ? demoDefaults[DemoSetting.resolution] : null);
    Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (context) => Scaffold(
        appBar: AppBar(title: const Text('Resolution')),
        body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          children: [_resolutionPage(profile: profile, game: game,
            legacy: old == null ? null : _demoResolutionSeed(old),
            inherit: manual == null)])),
      ),
    ));
  }

  StreamFormat demoStreamFormat(Game game) {
    String effective(DemoSetting setting) =>
        demoProfiles[game.id]?[setting] ?? demoDefaults[setting]!;
    final resolution = effective(DemoSetting.resolution);
    final (width, height) = parseCustomResolution(resolution) ?? switch (resolution) {
      '1080p' => (1920, 1080),
      '2160p' => (3840, 2160),
      _ => (2560, 1440),
    };
    return StreamFormat(
      width, height,
      num.parse(effective(DemoSetting.refreshRate).split(' ').first),
      num.parse(effective(DemoSetting.bitrate).split(' ').first),
    );
  }

  FocusNode gameCardFocus(String id) =>
      gameFocus.putIfAbsent(id, () => FocusNode(debugLabel: 'Game $id'));

  void restoreGameFocus({bool scrollIntoView = true}) {
    final focus = returnFocus;
    if (focus == null || launching != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || launching != null || settingsOpen || page != EchoPage.library) return;
      final focusContext = focus.context;
      if (focusContext != null && focus.canRequestFocus) {
        focus.requestFocus();
        if (scrollIntoView) Scrollable.ensureVisible(focusContext, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      }
    });
  }

  Rect? artworkBounds(GlobalKey? key, GlobalKey viewportKey, {bool fullyVisible = false, bool global = false}) {
    final art = key?.currentContext?.findRenderObject();
    final root = viewportKey.currentContext?.findRenderObject();
    if (art is! RenderBox || root is! RenderBox || !art.attached || !root.attached ||
        !art.hasSize || !root.hasSize) return null;
    final bounds = art.localToGlobal(Offset.zero, ancestor: root) & art.size;
    final Object? viewport = RenderAbstractViewport.maybeOf(art);
    final visible = viewport is RenderBox && viewport.hasSize
        ? viewport.localToGlobal(Offset.zero, ancestor: root) & viewport.size
        : Offset.zero & root.size;
    final clipped = bounds.intersect(visible).intersect(Offset.zero & root.size);
    if (clipped.isEmpty) return null;
    if (fullyVisible && (clipped.width < bounds.width - 1 || clipped.height < bounds.height - 1)) return null;
    final result = fullyVisible ? bounds : clipped;
    return global ? result.shift(root.localToGlobal(Offset.zero)) : result;
  }

  Rect? libraryCoverBounds(String id) =>
      artworkBounds(libraryCoverKeys[id], androidViewportKey, fullyVisible: true);

  void clearDetails({bool keepLibraryPosition = false}) {
    final id = detailGameId;
    if (id == null || gamePageAnimation.status == AnimationStatus.reverse) return;
    final duration = androidExpandDuration(context);
    void finish() {
      if (!mounted || detailGameId != id) return;
      returnFocus = libraryCoverBounds(id) == null ? null : gameCardFocus(id);
      setState(() {
        detailGameId = null;
        detailQuality = null;
        gamePageSource = null;
        gamePageDestination = null;
      });
      restoreGameFocus(scrollIntoView: !keepLibraryPosition);
    }

    if (duration == Duration.zero || gamePageAnimation.value == 0) {
      finish();
      return;
    }
    final source = libraryCoverBounds(id);
    final destination = artworkBounds(headerCoverKey, androidViewportKey, fullyVisible: true);
    setState(() {
      gamePageSource = source;
      gamePageDestination = destination;
    });
    gamePageAnimation.animateBack(0, duration: duration * gamePageAnimation.value).then((_) => finish());
  }

  Future<void> detail(Game game, {bool resume = false}) async {
    unawaited(catalog.loadGame(game));
    if (androidLayout) {
      if (busy) return;
      if (detailGameId == game.id) {
        if (resume) await resumeOriginGame(game);
        return;
      }
      FocusManager.instance.primaryFocus?.unfocus();
      returnFocus = gameCardFocus(game.id);
      final duration = resume ? Duration.zero : androidExpandDuration(context);
      gamePageAnimation.value = duration == Duration.zero ? 1 : 0;
      setState(() {
        detailGameId = game.id;
        detailQuality = null;
        gamePageSource = duration == Duration.zero ? null : libraryCoverBounds(game.id);
        gamePageDestination = null;
      });
      if (resume) {
        await resumeOriginGame(game);
      } else if (duration != Duration.zero) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || detailGameId != game.id) return;
          setState(() {
            gamePageDestination = artworkBounds(headerCoverKey, androidViewportKey, fullyVisible: true);
          });
          gamePageAnimation.animateTo(1, duration: duration);
        });
      }
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      constraints: const BoxConstraints(maxWidth: 620),
      backgroundColor: panelMaterial,
      builder: (context) => SafeArea(child: ListenableBuilder(
        listenable: catalog,
        builder: (context, _) => gameDetails(
          game,
          onClose: () => Navigator.pop(context),
          closeOnAction: true,
        ),
      )),
    );
  }

  Widget gameDetails(Game game, {
    required VoidCallback onClose,
    bool closeOnAction = false,
  }) {
    final launch = FilledButton.icon(
      onPressed: busy ? null : () {
        if (closeOnAction) onClose();
        unawaited(play(game));
      },
      icon: const Icon(Icons.play_arrow_rounded),
      label: Text(demo ? 'Try launch' : 'Play now'),
    );
    return Align(
      alignment: Alignment.topCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Flexible(child: SingleChildScrollView(
            key: PageStorageKey('game-details-${game.id}'),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(
                color: edge, borderRadius: BorderRadius.circular(3)))),
              const SizedBox(height: 12),
              ClipRRect(borderRadius: BorderRadius.circular(14),
                child: AspectRatio(aspectRatio: 16 / 9, child: GameArtwork(game: game,
                  onDisplayed: (bytes) => displayedArtwork.value = (gameId: game.id, bytes: bytes)))),
              const SizedBox(height: 12),
              Builder(builder: (context) {
                final metrics = GameDetailMetrics(1, MediaQuery.textScalerOf(context),
                  Directionality.of(context), Theme.of(context).textTheme.bodyMedium!,
                  portraitAbove: false, compact: false);
                return AmbientSpill(
                  gameId: game.id, artwork: displayedArtwork, enabled: !demoFullscreen,
                  horizontal: false, trailing: true, playerSize: const Size(16, 9),
                  videoAspect: 16 / 9,
                  child: Column(children: [
                  gameTitleRow(game, metrics),
                  SizedBox(height: metrics.gap),
                  originDetailStatus(metrics, 'Origin · $status'),
                  SizedBox(width: double.infinity, child: launch),
                  SizedBox(height: metrics.gap / 2),
                  if (demo || embeddedStreaming)
                    gameSettingsRow(demo ? demoStreamFormat(game) : null, metrics,
                      onTap: () {
                        if (closeOnAction && embeddedStreaming) onClose();
                        editDemoGame(game);
                      }),
                ]));
              }),
            ]),
          )),
          backToLibraryButton(onClose),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => CatalogScope(
    notifier: catalog,
    child: androidLayout ? buildAndroid(context) : buildDesktop(context),
  );

  Widget buildDesktop(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final desktop = constraints.maxWidth >= 900;
      return PopScope(
        canPop: launching == null && !demoFullscreen,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          if (demoFullscreen) {
            endDemoSession();
          } else if (launching != null) {
            closeLaunch();
          }
        },
        child: Scaffold(
        body: SafeArea(child: Stack(key: desktopViewportKey, children: [
          Offstage(offstage: demoFullscreen, child: ExcludeFocus(
            excluding: launching != null || demoFullscreen,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (desktop) Sidebar(selected: page, demo: demo, status: status, onNavigate: navigate),
            Expanded(child: Column(children: [
              buildTop(desktop),
              if (error != null) Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Row(children: [
                  const Icon(Icons.info_outline, color: Colors.orangeAccent, size: 18),
                  const SizedBox(width: 8), Expanded(child: Text(error!, style: const TextStyle(color: Colors.orangeAccent))),
                  if (demo && demoRetry != null)
                    TextButton(onPressed: () => play(demoRetry!), child: const Text('Retry')),
                  IconButton(tooltip: 'Dismiss', onPressed: () => setState(() { error = null; demoRetry = null; }), icon: const Icon(Icons.close, size: 18)),
                ])),
              Expanded(child: !loaded ? const Center(child: CircularProgressIndicator()) : switch (page) {
                EchoPage.library || EchoPage.favorites => libraryBody(desktop),
                EchoPage.origin => originBody(),
                EchoPage.settings => settingsBody(),
              }),
            ])),
          ]))),
          if (launching != null) Positioned.fill(child: Actions(
            actions: <Type, Action<Intent>>{
              DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) { closeLaunch(); return null; }),
            },
            child: FocusScope(autofocus: true, child: launchOverlay(launching!)),
          )),
          if (demoFullscreen) Positioned.fill(child: demoTransition()),
        ])),
        bottomNavigationBar: desktop || launching != null || demoFullscreen ? null : NavigationBar(
          selectedIndex: page.index, onDestinationSelected: (index) => navigate(EchoPage.values[index]),
          destinations: const [
            NavigationDestination(icon: Icon(Icons.grid_view_outlined), selectedIcon: Icon(Icons.grid_view_rounded), label: 'Library'),
            NavigationDestination(icon: Icon(Icons.favorite_border), selectedIcon: Icon(Icons.favorite), label: 'Favourites'),
            NavigationDestination(icon: Icon(Icons.dns_outlined), selectedIcon: Icon(Icons.dns_rounded), label: 'Origin'),
            NavigationDestination(icon: Icon(Icons.settings_outlined), selectedIcon: Icon(Icons.settings), label: 'Settings'),
          ],
        ),
      ));
    });
  }

  Widget favouritesFilter({bool iconOnly = false}) => iconOnly
      ? IconButton(
          tooltip: 'Favourites',
          isSelected: favouritesOnly,
          icon: const Icon(Icons.favorite_border),
          selectedIcon: const Icon(Icons.favorite, color: accent),
          onPressed: () => setState(() => favouritesOnly = !favouritesOnly),
        )
      : FilterChip(
          label: const Text('Favourites'),
          avatar: const Icon(Icons.favorite_border, size: 18),
          selected: favouritesOnly,
          onSelected: (value) => setState(() => favouritesOnly = value),
        );

  Widget buildAndroid(BuildContext context) {
    final media = MediaQuery.of(context);
    return Scaffold(body: Stack(key: launchViewportKey, fit: StackFit.expand, children: [
      ExcludeFocus(excluding: initialLaunchPhase != null,
        child: SafeArea(child: LayoutBuilder(builder: (context, limits) {
      final window = AndroidWindow(limits.biggest, media);
      final originExpanded = page == EchoPage.origin;
      final selected = games.where((game) => game.id == detailGameId).firstOrNull;
      final covered = launching != null || originExpanded || selected != null;
      final region = window.trailing;
      final showLaunchOverlay = launching != null && selected == null;

      Future<StreamFormat>? quality;
      if (selected != null) {
        final id = gameProfileId(demo ? 'demo' : (selectedOrigin ?? ''), selected.id);
        if (id != qualityGameId) {
          qualityGameId = id;
          detailQuality = null;
        }
        quality = detailQuality ??= effectiveStreamFormat(selected);
      }
      void back() {
        if (initialLaunchPhase != null) {
          closeLaunch();
        } else if (demoFullscreen) {
          minimizeDemoSession();
        } else if (launching != null) {
          if (demo) closeLaunch();
        } else if (originExpanded) {
          navigate(EchoPage.library);
        } else if (selected != null) {
          clearDetails();
        }
      }

      return PopScope(
        canPop: !demoFullscreen && launching == null && !originExpanded && selected == null,
        onPopInvokedWithResult: (didPop, _) { if (!didPop) back(); },
        child: Actions(
          actions: <Type, Action<Intent>>{
            DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) { back(); return null; }),
          },
          child: Stack(key: androidViewportKey, children: [
          Positioned.fromRect(
            key: const ValueKey('library-pane'),
            rect: window.primary,
            child: Offstage(offstage: demoFullscreen, child: IgnorePointer(ignoring: covered, child: ExcludeSemantics(excluding: covered, child: ExcludeFocus(
              excluding: covered,
              child: loaded
                  ? LibraryRefresh(
                      onRefresh: canRefreshLibrary && !covered ? refreshLibrary : null,
                      child: libraryBody(false, wide: window.roomy,
                        floatingOriginPadding: region == window.primary ? originCardHeight + originCardBottom : 0),
                    )
                  : const Center(child: CircularProgressIndicator()),
            )))),
          ),
          if (loaded)
            Positioned.fill(
              key: const ValueKey('origin-pane'),
              child: Offstage(
                offstage: launching != null || selected != null,
                child: ExcludeFocus(
                  excluding: launching != null || selected != null,
                  child: originOverlay(originExpanded, region,
                    compact: window.viewport.width >= 600),
                ),
              ),
            ),
          if (showLaunchOverlay) Positioned.fromRect(
            rect: region,
            child: Actions(
              actions: <Type, Action<Intent>>{
                DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) { closeLaunch(); return null; }),
              },
              child: FocusScope(autofocus: true, child: launchOverlay(launching!)),
            ),
          ),
          if (selected != null)
            Positioned.fill(child: AnimatedBuilder(
              animation: gamePageAnimation,
              child: Stack(children: [
                const Positioned.fill(child: ColoredBox(color: ink)),
                Positioned.fromRect(
                  rect: window.viewport,
                  child: androidGamePage(selected, quality!, window.primary),
                ),
              ]),
              builder: (context, child) {
                final progress = androidExpandCurve.transform(gamePageAnimation.value);
                final source = gamePageSource;
                final destination = gamePageDestination;
                final coverTravels = source != null && destination != null && progress < 1;
                return Stack(fit: StackFit.expand, children: [
                  ClipRect(
                    clipper: coverTravels
                        ? _GamePageReveal(Rect.lerp(source, window.viewport, progress)!)
                        : null,
                    child: Opacity(opacity: progress, child: child),
                  ),
                  if (coverTravels) Positioned.fromRect(
                    rect: _travellingCoverBounds(source, destination, progress),
                    child: IgnorePointer(child: Opacity(
                      opacity: 1 - const Interval(.8, 1).transform(progress),
                      child: GameCover(
                        key: const ValueKey('travelling-game-cover'),
                        game: selected,
                      ),
                    )),
                  ),
                ]);
              },
            )),
        ])),
      );
      }))),
      if (initialLaunchPhase case final phase?) initialLaunchCover(phase),
    ]));
  }

  Widget androidLibrarySearch() => ColoredBox(
    color: ink,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Row(children: [
        Expanded(child: searchField()),
        const SizedBox(width: 8),
        androidSettingsButton(),
      ]),
    ),
  );

  Widget androidSettingsButton() => SizedBox.square(
    key: settingsButtonKey,
    dimension: 48,
    child: IconButton(
      tooltip: 'Settings',
      onPressed: loaded ? openAndroidSettings : null,
      style: IconButton.styleFrom(
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(androidBubbleRadius)),
      ),
      icon: const Icon(Icons.settings_outlined),
    ),
  );

  bool get canRefreshLibrary =>
      !busy && (demo || (embeddedStreaming ? selectedOrigin != null : settings.configured));

  Future<void> refreshLibrary() async {
    if (!canRefreshLibrary) return;
    if (demo) {
      await Future.wait([
        catalog.warm(games, refresh: true),
        Future<void>.delayed(const Duration(milliseconds: 450)),
      ]);
    } else {
      await sync(showError: true);
    }
  }

  Widget buildTop(bool desktop) => Padding(
    padding: EdgeInsets.fromLTRB(desktop ? 32 : 20, 16, desktop ? 32 : 16, 16),
    child: Row(children: [
      if (!desktop) const EchoBrand() else Text(switch (page) {
        EchoPage.library => 'Library', EchoPage.favorites => 'Favourites',
        EchoPage.origin => 'Origin', EchoPage.settings => 'Settings',
      }, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.7)),
      const Spacer(),
      if (demo) const _Tag('DEMO', icon: Icons.science_outlined),
      const SizedBox(width: 9),
      if (desktop && (page == EchoPage.library || page == EchoPage.favorites))
        SizedBox(width: 236, child: searchField()),
      if (desktop && (page == EchoPage.library || page == EchoPage.favorites)) const SizedBox(width: 12),
      IconButton(tooltip: 'Refresh library', onPressed: busy || demo ? null : () => sync(showError: true), icon: const Icon(Icons.sync_rounded)),
    ]),
  );
  Future<void> openAndroidSettings({Game? game}) async {
    if (settingsOpen || page == EchoPage.origin) return;
    final profile = game == null ? null : gameProfileId(demo ? 'demo' : (selectedOrigin ?? ''), game.id);
    final focus = FocusManager.instance.primaryFocus;
    final triggerKey = game == null ? settingsButtonKey : gameSettingsCardKey;
    Rect? measureTrigger() =>
        artworkBounds(triggerKey, androidViewportKey, global: true);
    var lastAnchor = measureTrigger();
    final duration = androidExpandDuration(context);
    setState(() => settingsOpen = true);
    await Navigator.of(context).push(PageRouteBuilder<void>(
      opaque: false,
      transitionDuration: duration,
      reverseTransitionDuration: duration,
      pageBuilder: (routeContext, animation, _) => AndroidSettingsPanel(
        animation: animation,
        anchor: () {
          lastAnchor = measureTrigger() ?? lastAnchor;
          return lastAnchor;
        },
        child: StatefulBuilder(builder: (context, update) {
          if (game != null && profile != null) {
            if (!embeddedStreaming) return demoGameSettingsPage(game, update);
            return EchoSettingsView(
              useToolbar: true, gameName: catalog.titleFor(game), demo: demo, demoEnabled: false,
              onDemo: (_) {},
              load: () => streamSettingsSnapshot(profile: profile),
              change: (key, value) => changeStreamSetting(key, value, profile: profile),
              action: (_) async => [],
              reset: () => _resetResolutionProfile(profile),
              resolutionPage: (legacy, inherit) => _resolutionPage(
                profile: profile, game: game, legacy: legacy, inherit: inherit),
            );
          }
          return settingsBody(useToolbar: true, onDemo: (value) {
            setDemo(value);
            if (page == EchoPage.origin) {
              Navigator.of(routeContext).pop();
            } else {
              update(() {});
            }
          });
        }),
      ),
    ));
    if (!mounted) return;
    setState(() {
      settingsOpen = false;
      detailQuality = null;
    });
    if (focus?.context != null && focus!.canRequestFocus) focus.requestFocus();
  }

  Widget demoGameSettingsPage(Game game, StateSetter update) {
    final profile = demoProfiles.putIfAbsent(game.id, () => {});
    Widget fields(String title, List<DemoSetting> settings) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        DemoQualityFields(values: profile, defaults: demoDefaults, settings: settings,
          onChanged: (setting, value) {
            update(() {
              if (value == null) {
                profile.remove(setting);
              } else {
                profile[setting] = value;
              }
            });
            saveDemoSetting('game.${game.id}.${setting.name}', value);
          }),
      ],
    );
    return Scaffold(
      appBar: AppBar(backgroundColor: Theme.of(context).colorScheme.surface,
        surfaceTintColor: Colors.transparent, title: Text('${catalog.titleFor(game)} settings')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        ListTile(contentPadding: EdgeInsets.zero, title: const Text('Resolution'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _openStandaloneResolution(context, game: game)),
        fields('Video', const [DemoSetting.refreshRate]),
        fields('Streaming', const [DemoSetting.bitrate]),
        TextButton(
          onPressed: () {
            final changed = profile.keys.toList();
            update(profile.clear);
            unawaited(resolutionSettings.resetGame('demo-${game.id}'));
            for (final setting in changed) {
              saveDemoSetting('game.${game.id}.${setting.name}', null);
            }
          },
          child: const Text('Reset game settings to defaults'),
        ),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Done')),
      ]),
    );
  }

  static const originCardBottom = 10.0;
  double get originCardHeight => 72.0 + 28.0 * (MediaQuery.textScalerOf(context).scale(1) - 1).clamp(0, 2);

  Widget originOverlay(bool expanded, Rect pane, {required bool compact}) {
    final active = runningOriginGame;
    final duration = androidExpandDuration(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(end: active == null ? 0 : 1),
      duration: duration,
      curve: androidExpandCurve,
      builder: (context, activity, _) {
        final available = (pane.width - 40).clamp(0.0, pane.width);
        final width = compact ? (340 + 120 * activity).clamp(0.0, available).toDouble() : available;
        final collapsed = Rect.fromLTWH(pane.right - 20 - width,
          pane.bottom - originCardBottom - originCardHeight, width, originCardHeight);
        return originBubble(expanded, pane, collapsed, active);
      },
    );
  }

  Widget originBubble(bool expanded, Rect pane, Rect collapsed, Game? active) =>
    TweenAnimationBuilder<double>(
      tween: Tween(end: expanded ? 1 : 0),
      duration: androidExpandDuration(context),
      curve: androidExpandCurve,
      builder: (context, progress, _) {
        final target = androidBubbleBounds(pane);
        final bounds = Rect.lerp(collapsed, target, progress)!;
        return Stack(children: [
          if (expanded || progress > 0) Positioned.fill(child: IgnorePointer(
            ignoring: !expanded,
            child: GestureDetector(
              excludeFromSemantics: true,
              onTap: () => navigate(EchoPage.library),
              child: ColoredBox(color: Colors.black.withValues(alpha: .42 * progress)),
            ),
          )),
          Positioned.fromRect(
            rect: bounds,
            child: ClipRRect(
              key: const ValueKey('origin-transition-clip'),
              borderRadius: BorderRadius.circular(androidBubbleRadius),
              child: Material(
                key: const ValueKey('origin-bubble'),
                color: Colors.transparent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(androidBubbleRadius),
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(fit: StackFit.expand, children: [
                  Positioned.fill(child: OriginMaterial(
                    active: materialsActive && !demoFullscreen,
                  )),
                  if (progress < .5) ExcludeSemantics(excluding: expanded, child: IgnorePointer(
                    ignoring: expanded,
                    child: Opacity(opacity: 1 - 2 * progress,
                      child: Align(alignment: Alignment.topCenter,
                        child: SizedBox(height: originCardHeight, child: originStatusCard(active, collapsed.width))))),
                  ),
                  if (progress >= .5) IgnorePointer(
                    ignoring: !expanded,
                    child: Opacity(opacity: 2 * progress - 1, child: Column(children: [
                      AppBar(
                        primary: false,
                        backgroundColor: Colors.transparent,
                        surfaceTintColor: Colors.transparent,
                        scrolledUnderElevation: 0,
                        title: const Text('Origins'),
                        leading: IconButton(
                          tooltip: 'Back to library',
                          icon: const BackButtonIcon(),
                          onPressed: () => navigate(EchoPage.library),
                        ),
                      ),
                      Expanded(child: originBody()),
                    ])),
                  ),
                ]),
              ),
            ),
          ),
        ]);
      },
    );

  Widget originStatusCard(Game? active, double width) {
    String? hostName;
    for (final host in origins.hosts) {
      if (host.uuid == selectedOrigin) {
        hostName = host.name;
        break;
      }
    }
    final hasOrigin = demo || selectedOrigin != null || settings.configured;
    final connected = active != null && !demo || (hasOrigin && status == 'Online');
    final name = demo
        ? 'Demo Origin'
        : library?.hostName ?? hostName ?? (hasOrigin ? 'Origin' : 'No Origin selected');
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(androidBubbleRadius));
    return Material(
      type: MaterialType.transparency,
      shape: shape,
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        shape: shape,
        splashColor: Colors.white12,
        minTileHeight: active == null ? null : originCardHeight,
        titleAlignment: active == null ? null : ListTileTitleAlignment.center,
        leading: Icon(connected ? Icons.dns_rounded : Icons.dns_outlined, color: connected ? green : secondaryText),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(active == null
            ? (hasOrigin ? status : 'Find or pair a PC')
            : 'Running ${catalog.titleFor(active)}',
          maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: AnimatedSwitcher(
          duration: androidExpandDuration(context),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SizeTransition(
              sizeFactor: animation,
              axis: Axis.horizontal,
              fixedCrossAxisSizeFactor: child.key == const ValueKey('origin-idle-arrow') ? null : 1,
              child: child,
            ),
          ),
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.centerRight,
            children: [
              for (final child in previous) IgnorePointer(child: ExcludeSemantics(child: child)),
              if (current != null) current,
            ],
          ),
          child: active == null
              ? const Icon(Icons.chevron_right, key: ValueKey('origin-idle-arrow'))
              : Row(
                  key: ValueKey(active.id),
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: 'Open ${catalog.titleFor(active)} details',
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: () => detail(active),
                        child: SizedBox(width: 40, height: 48,
                          child: Center(child: SizedBox(width: 32, height: 48, child: GameCover(game: active)))),
                      ),
                    ),
                    if (width < 310 || MediaQuery.textScalerOf(context).scale(1) > 1.4)
                      IconButton(
                        tooltip: 'Resume',
                        onPressed: demo && demoDisconnected ? null : () => detail(active, resume: true),
                        icon: const Icon(Icons.play_arrow_rounded),
                      )
                    else
                      TextButton.icon(
                        onPressed: demo && demoDisconnected ? null : () => detail(active, resume: true),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('Resume'),
                      ),
                  ],
                ),
        ),
        onTap: () => navigate(EchoPage.origin),
      ),
    );
  }

  Widget searchField() => TextField(
    controller: search,
    decoration: const InputDecoration(prefixIcon: Icon(Icons.search, size: 20), hintText: 'Search games', isDense: true),
    textInputAction: TextInputAction.search,
  );

  Widget libraryBody(bool desktop, {bool wide = false, double floatingOriginPadding = 0}) {
    final filtered = filteredGames();
    return CustomScrollView(
      controller: androidLayout ? libraryScroll : null,
      physics: androidLayout
          ? const ClampingScrollPhysics(parent: AlwaysScrollableScrollPhysics())
          : null,
      key: androidLayout ? const PageStorageKey('android-library') : null,
      slivers: [
      if (androidLayout) ...[
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 1),
          child: SizedBox(height: 48, child: FittedBox(
            fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: const EchoBrand(),
          )),
        )),
        SliverPersistentHeader(
          pinned: true,
          delegate: _LibrarySearchHeader(
            height: 62 + (MediaQuery.textScalerOf(context).scale(16) - 16).clamp(0, 60),
            child: androidLibrarySearch(),
          ),
        ),
        if (error != null) SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(children: [
            Expanded(child: Text(error!, style: const TextStyle(color: Colors.orangeAccent))),
            if (demo && demoRetry != null)
              TextButton(onPressed: () => play(demoRetry!), child: const Text('Retry')),
            IconButton(tooltip: 'Dismiss', onPressed: () => setState(() {
              error = null;
              demoRetry = null;
            }), icon: const Icon(Icons.close)),
          ]),
        )),
      ],
      if (!androidLayout && !desktop) SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 19), child: searchField(),
      )),
      if (!androidLayout && demoSession != null && (!demoFullscreen || cinematicFromPreview))
        SliverToBoxAdapter(child: demoPreview(height: 146)),
      if (androidLayout) SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
        child: Wrap(
          spacing: 10,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ChoiceChip(label: const Text('All Games'), selected: !favouritesOnly,
              onSelected: (_) => setState(() => favouritesOnly = false)),
            favouritesFilter(),
            if (demo) const _Tag('DEMO', icon: Icons.science_outlined),
          ],
        ),
      )),
      SliverToBoxAdapter(child: Padding(padding: EdgeInsets.fromLTRB(desktop ? 32 : 20, 0, desktop ? 32 : 20, 12),
        child: Row(children: [
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(androidLayout && searchActive ? 'Search results'
                : showingFavourites ? (androidLayout ? 'Saved games' : 'Favourites') : 'All games',
                style: const TextStyle(fontSize: 23, fontWeight: FontWeight.w800, letterSpacing: -0.6)),
            const SizedBox(height: 3),
            Text('${filtered.length} ${filtered.length == 1 ? 'game' : 'games'}${!demo && status != 'Online' && library != null ? ' · Saved offline' : ''}',
                style: const TextStyle(color: secondaryText, fontSize: 13)),
          ])),
          PopupMenuButton<SortMode>(
            tooltip: 'Sort games', initialValue: sort,
            onSelected: (v) => setState(() {
              sort = v;
              libraryRecent = List.of(recent);
            }),
            itemBuilder: (_) => const [
              PopupMenuItem(value: SortMode.recent, child: Text('Recently played')),
              PopupMenuItem(value: SortMode.alphabetical, child: Text('A–Z')),
            ],
            child: Row(children: [Text(sort == SortMode.recent ? 'Recent' : 'A–Z', style: const TextStyle(color: secondaryText)),
                const SizedBox(width: 6), const Icon(Icons.sort_rounded, size: 20)]),
          ),
        ]))),
      if (filtered.isEmpty) SliverFillRemaining(hasScrollBody: false, child: Center(child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(showingFavourites ? Icons.favorite_border : Icons.sports_esports_outlined, size: 46, color: secondaryText),
          const SizedBox(height: 14),
          Text(showingFavourites && (!androidLayout || search.text.isEmpty) ? 'Save your favourites' : 'No games found', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 9),
          if (!demo && library == null) FilledButton(onPressed: () => navigate(EchoPage.origin), child: const Text('Choose Origin'))
          else if (showingFavourites && (!androidLayout || search.text.isEmpty)) TextButton(
            onPressed: androidLayout ? () => setState(() => favouritesOnly = false) : () => navigate(EchoPage.library),
            child: const Text('Browse library'),
          )
          else if (search.text.isNotEmpty) TextButton(onPressed: search.clear, child: const Text('Clear search')),
        ]),
      ))),
      if (filtered.isNotEmpty) SliverPadding(
        padding: EdgeInsets.fromLTRB(desktop ? 32 : 20, 0, desktop ? 32 : 20, 28),
        sliver: SliverLayoutBuilder(builder: (context, constraints) {
          const gap = 14.0;
          final width = constraints.crossAxisExtent;
          final targetWidth = wide ? 166 : androidLayout ? 132 : 176;
          final columns = ((width + gap) / (targetWidth + gap)).ceil().clamp(1, 20);
          final coverWidth = (width - gap * (columns - 1)) / columns;
          final footerHeight = GameCard.footerHeight(context);
          return SliverGrid(
            delegate: SliverChildBuilderDelegate((context, i) {
              final game = filtered[i];
              return GameCard(
                key: ValueKey(game.id), game: game,
                coverKey: androidLayout ? libraryCoverKeys.putIfAbsent(game.id, GlobalKey.new) : null,
                focusNode: androidLayout ? gameCardFocus(game.id) : null,
                onDetails: () => detail(game),
              );
            }, childCount: filtered.length, findChildIndexCallback: (key) {
              final index = filtered.indexWhere((game) => ValueKey(game.id) == key);
              return index < 0 ? null : index;
            }),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns, crossAxisSpacing: gap, mainAxisSpacing: 16,
              mainAxisExtent: coverWidth * 1.5 + footerHeight,
            ),
          );
        }),
      ),
      if (floatingOriginPadding > 0)
        SliverToBoxAdapter(child: SizedBox(height: floatingOriginPadding)),
    ]);
  }

  Widget originBody() => embeddedStreaming && !demo ? OriginDirectory(
    snapshot: origins, selected: selectedOrigin, working: originAction || busy,
    message: originError, onRefresh: beginDiscovery, onAdd: manualOrigin,
    onSelect: connectOrigin, onWake: wakeFromDirectory, onForget: removeOrigin,
  ) : legacyOriginBody();

  Widget legacyOriginBody() => PanelPage(children: [
    Text(demo ? 'Demo Origin' : library?.hostName ?? 'Origin', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 34, letterSpacing: -1.4)),
    const SizedBox(height: 8),
    Text(demo ? 'Your demo server is simulated. No network commands will be sent.' : 'Your personal gaming PC.', style: const TextStyle(color: secondaryText)),
    if (demo && embeddedStreaming) TextButton.icon(
      onPressed: () => setDemo(false),
      icon: const Icon(Icons.computer),
      label: const Text('Find a real PC'),
    ),
    const SizedBox(height: 24),
    Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(width: 52, height: 52, decoration: BoxDecoration(color: raised, borderRadius: BorderRadius.circular(12)), child: const Icon(Icons.dns_outlined, color: accent, size: 28)),
        const SizedBox(width: 13),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Origin', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
          Text(status, style: TextStyle(color: status == 'Online' ? green : secondaryText)),
        ])),
        Icon(status == 'Online' ? Icons.wifi : Icons.bedtime_outlined, color: status == 'Online' ? green : secondaryText),
      ]),
      const SizedBox(height: 24),
      _InfoRow('Library', '${games.length} games'),
      _InfoRow('Connection', demo ? 'Simulated' : settings.configured ? 'Encrypted · Paired API' : 'Not configured'),
      _InfoRow(demo ? 'Pairing' : 'Address', demo ? (demoPaired ? 'Paired' : 'Ready to pair') : settings.configured ? Uri.tryParse(settings.url)?.host ?? settings.url : 'Not set'),
      const SizedBox(height: 20),
      Wrap(spacing: 10, runSpacing: 10, children: [
        FilledButton.icon(onPressed: busy ? null : demo ? () => setState(() => status = status == 'Online' ? 'Sleeping' : 'Online') : settings.configured ? wakeOrigin : editSettings,
            icon: Icon(demo && status == 'Online' ? Icons.bedtime : Icons.power_settings_new),
            label: Text(demo && status == 'Online' ? 'Simulate sleep' : 'Wake Origin')),
        if (demo && !demoPaired) OutlinedButton.icon(
          onPressed: () {
            setState(() => demoPaired = true);
            saveDemoSetting('paired', 'true');
          },
          icon: const Icon(Icons.link),
          label: const Text('Pair demo Origin'),
        ),
        if (!demo && supportsLiveHost) OutlinedButton.icon(onPressed: busy ? null : editSettings, icon: const Icon(Icons.link), label: const Text('Connection')),
        if (!demo) OutlinedButton.icon(onPressed: busy ? null : () => sync(showError: true), icon: const Icon(Icons.sync), label: const Text('Sync library')),
      ]),
    ])),
    if (demo && androidLayout && demoSession != null) ...[
      const SizedBox(height: 20),
      Text('Demo session', style: Theme.of(context).textTheme.titleLarge),
      Wrap(spacing: 10, runSpacing: 8, children: [
        OutlinedButton(
          onPressed: closingDemoGame ? null : toggleDemoConnection,
          child: Text(demoDisconnected ? 'Simulate reconnect' : 'Simulate disconnect'),
        ),
        OutlinedButton(
          onPressed: demoCloseFails || closingDemoGame
              ? null : () => setState(() => demoCloseFails = true),
          child: const Text('Simulate close failure'),
        ),
      ]),
    ],
    if (demo && demoPaired) ...[
      if (!embeddedStreaming) ...[
      const SizedBox(height: 20),
      Text('Stream defaults', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      DemoQualityFields(values: demoDefaults, onChanged: (setting, value) {
        if (value == null) return;
        setState(() => demoDefaults[setting] = value);
        saveDemoSetting('defaults.${setting.name}', value);
      }),
      ],
      SwitchListTile(
        title: const Text('Sleep when a session ends'),
        value: demoAutoSleep,
        onChanged: (value) {
          setState(() => demoAutoSleep = value);
          saveDemoSetting('autoSleep', value.toString());
        },
      ),
      SwitchListTile(
        title: const Text('Simulate a wake timeout'),
        subtitle: const Text('Applies to the next launch while Origin is asleep.'),
        value: demoWakeTimeout,
        onChanged: (value) => setState(() => demoWakeTimeout = value),
      ),
    ],
  ]);

  Widget settingsBody({ValueChanged<bool>? onDemo, bool useToolbar = false}) {
    if (embeddedStreaming) {
      return EchoSettingsView(
        useToolbar: useToolbar,
        demo: demo,
        demoEnabled: supportsLiveHost && !busy,
        onDemo: onDemo ?? setDemo,
        load: streamSettingsSnapshot,
        change: changeStreamSetting,
        action: invokeStreamSetting,
        resolutionPage: (legacy, inherit) => _resolutionPage(legacy: legacy),
        artworkSettings: ArtworkSettings(catalog: catalog),
      );
    }
    final content = PanelPage(children: [
      if (!useToolbar) const Text('Settings', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 34, letterSpacing: -1.4)),
      const SizedBox(height: 22),
      const Text('GENERAL', style: TextStyle(color: secondaryText, letterSpacing: 1.5, fontSize: 12, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Panel(child: Column(children: [
        SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Demo mode'),
            subtitle: Text(supportsLiveHost ? 'Use the sample game library' : 'Browser preview only'), value: demo,
            onChanged: supportsLiveHost && !busy ? (onDemo ?? setDemo) : null),
      ])),
      const SizedBox(height: 24),
      const Text('STREAMING', style: TextStyle(color: secondaryText, letterSpacing: 1.5, fontSize: 12, fontWeight: FontWeight.w700)),
      const SizedBox(height: 10),
      Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.tune, color: accent),
            title: const Text('Streaming preferences'), subtitle: Text(embeddedStreaming || !demo ? 'Video, performance, audio and input settings' : 'Available when connected'),
            trailing: const Icon(Icons.chevron_right), onTap: embeddedStreaming || !demo ? openPlayer : null),
        if (androidLayout) Material(
          type: MaterialType.transparency,
          child: ListTile(contentPadding: EdgeInsets.zero,
            title: const Text('Resolution'), trailing: const Icon(Icons.chevron_right),
            onTap: () => _openStandaloneResolution(context)),
        ),
        const Divider(),
        Padding(padding: const EdgeInsets.symmetric(vertical: 9),
          child: Text(embeddedStreaming
              ? 'Preferences apply to streams launched from Echo.'
              : 'Echo uses your paired streaming client. Configure streaming quality and input there.',
              style: const TextStyle(color: secondaryText, height: 1.5))),
      ])),
      const SizedBox(height: 24),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.dashboard_customize_outlined, color: accent),
        title: const Text('Interface'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (context) => Scaffold(
            appBar: AppBar(title: const Text('Interface')),
            body: SafeArea(child: ListView(
              padding: const EdgeInsets.all(20),
              children: [ArtworkSettings(catalog: catalog)],
            )),
          ),
        )),
      ),
      const SizedBox(height: 12),
      const Text('Nightshift Echo  ·  0.6.0', style: TextStyle(color: secondaryText)),
    ]);
    return useToolbar
        ? Scaffold(appBar: AppBar(title: const Text('Settings')), body: SafeArea(child: content))
        : content;
  }

  Widget androidGamePage(Game game, Future<StreamFormat> quality, Rect inlinePane) {
    final live = demoSession?.id == game.id;
    return FocusScope(
      key: ValueKey('android-game-page-${game.id}'),
      child: Material(
        color: ink,
        child: FutureBuilder<StreamFormat>(
          future: quality,
          builder: (context, snapshot) {
            final format = (live ? demoSessionFormat : null) ?? snapshot.data;
            final fullscreen = live && demoFullscreen;
            final spillActive = materialsActive && !fullscreen && !settingsOpen && initialLaunchPhase == null;
            final geometry = GameDetailLayout.solve(
              inlinePane.size,
              MediaQuery.textScalerOf(context), Directionality.of(context),
              Theme.of(context).textTheme.bodyMedium!,
            );
            final beside = geometry.info.left >= geometry.player.right - .01 ||
                geometry.info.right <= geometry.player.left + .01;
            final paintLeft = beside ? geometry.info.left : 0.0;
            return InlineGamePlayer(
              aspectRatio: format?.aspectRatio ?? 16 / 9,
              fullscreen: live && demoFullscreen,
              artwork: GameArtwork(game: game, asset: GameAsset.landscape, fit: BoxFit.cover,
                onDisplayed: spillActive ? (bytes) {
                  displayedArtwork.value = (gameId: game.id, bytes: bytes);
                } : null,
              ),
              video: live && !demoDisconnected ? DemoScene(game: game, motion: demoMotion) : null,
              controls: live && !demoDisconnected ? PreviewControls(
                aspectRatio: format?.aspectRatio ?? 16 / 9,
                fullscreen: fullscreen,
                onToggle: fullscreen ? minimizeDemoSession : openInlineFullscreen,
              ) : null,
              detailLayout: geometry,
              details: AmbientSpill(
                key: ValueKey('ambient-${game.id}'),
                gameId: game.id,
                artwork: displayedArtwork,
                enabled: spillActive,
                horizontal: beside,
                trailing: geometry.info.center.dx >= geometry.player.center.dx - .01,
                playerSize: geometry.player.size,
                playerRect: geometry.player.shift(Offset(-paintLeft, -geometry.info.top)),
                bleedLeft: geometry.info.left - paintLeft,
                bleedRight: beside ? 0 : inlinePane.width - geometry.info.right,
                videoAspect: format?.aspectRatio ?? 16 / 9,
                demoMotion: live && !demoDisconnected ? demoMotion : null,
                child: androidGameDetails(game, format, geometry, fullscreen: fullscreen),
              ),
              keepArtworkSize: true,
              inlinePane: inlinePane,
              artworkBoundsKey: inlineArtworkKey,
              instantFullscreen: initialLaunchPhase != null,
              onVideoPainted: initialLaunchPhase == _InitialLaunchPhase.covered
                  ? () {
                      final ready = fullscreenVideoPaint;
                      if (ready != null && !ready.isCompleted) ready.complete();
                    }
                  : null,
            );
          },
        ),
      ),
    );
  }

  Widget backToLibraryButton(VoidCallback? onPressed, {TextStyle? style, double? iconSize, double? visibleHeight}) => Center(
    heightFactor: 1,
    child: TextButton.icon(
      key: const ValueKey('game-back-to-library'),
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: raised,
        disabledBackgroundColor: surface,
        foregroundColor: accent,
        minimumSize: Size(0, visibleHeight ?? 40),
        maximumSize: visibleHeight == null ? null : Size(double.infinity, visibleHeight),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        tapTargetSize: MaterialTapTargetSize.padded,
        visualDensity: VisualDensity.standard,
      ),
      icon: Icon(Icons.arrow_back_rounded, size: iconSize),
      label: Text('Back to Library', maxLines: 1, overflow: TextOverflow.ellipsis, style: style),
    ),
  );

  Widget androidGameDetails(Game game, StreamFormat? format, GameDetailLayout geometry, {
    required bool fullscreen,
  }) {
    final metrics = geometry.metrics;
    final showSettings = demo || embeddedStreaming;
    final showBack = !fullscreen;
    if (geometry.settingsColumnWidth case final width?) {
      final padding = EdgeInsets.fromLTRB(
        metrics.padding, metrics.padding, metrics.padding, 0,
      );
      return Align(
        key: const ValueKey('game-detail-info'),
        alignment: Alignment.topCenter,
        child: SizedBox(
          height: metrics.twoColumnHeight,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: Padding(
                padding: padding,
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  gameTitleRow(game, metrics),
                  SizedBox(height: metrics.gap),
                  androidGameActions(game, metrics),
                ]),
              )),
              SizedBox(width: width, child: Padding(
                padding: padding,
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (showSettings) ...[
                    gameSettingsRow(format, metrics, onTap: busy ? null : () => editDemoGame(game)),
                    SizedBox(height: metrics.twoColumnControlsGap),
                  ],
                  if (showBack)
                    SizedBox(height: metrics.controlHeight, child: backToLibraryButton(
                      launching == null ? () => clearDetails(keepLibraryPosition: true) : null,
                      style: metrics.action,
                      iconSize: (metrics.action.fontSize ?? 14) + 4,
                      visibleHeight: metrics.buttonHeight,
                    ))
                  else
                    SizedBox(height: metrics.controlHeight),
                ]),
              )),
            ],
          ),
        ),
      );
    }
    final scroll = geometry.scroll ||
        metrics.detailHeight(showSettings: showSettings, showBack: showBack) > geometry.info.height + .01;
    final content = Padding(
      padding: EdgeInsets.fromLTRB(metrics.padding, metrics.padding, metrics.padding, 0),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        gameTitleRow(game, metrics),
        SizedBox(height: metrics.gap),
        androidGameActions(game, metrics),
        if (showSettings) ...[
          SizedBox(height: metrics.gap / 2),
          gameSettingsRow(format, metrics, onTap: busy ? null : () => editDemoGame(game)),
        ],
      ]),
    );
    return Column(key: const ValueKey('game-detail-info'), children: [
      Expanded(child: scroll
        ? SingleChildScrollView(key: PageStorageKey('game-details-${game.id}'), child: content)
        : Align(alignment: Alignment.topCenter, child: content)),
      if (showBack) ...[
        SizedBox(height: metrics.gap / 2),
        SizedBox(height: metrics.controlHeight, child: backToLibraryButton(
          launching == null ? () => clearDetails(keepLibraryPosition: true) : null,
          style: metrics.action, iconSize: metrics.iconSize,
        )),
      ],
    ]);
  }

  Widget gameSettingsRow(StreamFormat? quality, GameDetailMetrics metrics, {
    required VoidCallback? onTap,
  }) => SizedBox(
    key: androidLayout ? gameSettingsCardKey : null,
    height: metrics.settingsHeight,
    child: Material(
      color: surface,
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('game-stream-settings'),
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: metrics.settingsPadding),
          child: Row(children: [
            Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(quality?.dimensions ?? 'Stream quality unavailable', maxLines: 1,
                  softWrap: false, overflow: TextOverflow.ellipsis, style: metrics.small,
                  strutStyle: GameDetailMetrics.strut(metrics.small)),
                SizedBox(height: metrics.settingsLineGap),
                Text(quality?.videoQuality ?? '—', maxLines: 1, softWrap: false,
                  overflow: TextOverflow.ellipsis, style: metrics.small.copyWith(color: secondaryText),
                  strutStyle: GameDetailMetrics.strut(metrics.small)),
                SizedBox(height: metrics.settingsLineGap),
                Text('Edit game settings', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: metrics.action.copyWith(color: accent), strutStyle: GameDetailMetrics.strut(metrics.action)),
              ],
            )),
            Icon(Icons.chevron_right, size: metrics.iconSize),
          ]),
        ),
      ),
    ),
  );

  Widget gameTitleRow(Game game, GameDetailMetrics metrics) {
    final metadata = catalog.metadataFor(game);
    final developers = metadata?.developers.join(' · ') ?? '';
    final year = metadata?.releaseYear ?? '';
    final credits = developers.isEmpty || year.isEmpty
        ? '$developers$year' : '$developers\u00a0·\u00a0$year';
    final portrait = SizedBox(
      key: const ValueKey('game-detail-portrait'),
      width: metrics.portraitWidth, height: metrics.portraitHeight,
      child: gameFavouriteButton(game, child: AnimatedBuilder(
        animation: gamePageAnimation,
        child: GameCover(key: androidLayout ? headerCoverKey : null, game: game),
        builder: (context, cover) => Opacity(
          opacity: androidLayout && gamePageSource != null && gamePageDestination != null
            ? const Interval(.8, 1).transform(androidExpandCurve.transform(gamePageAnimation.value))
            : 1,
          child: cover,
        ),
      )),
    );
    final alignment = metrics.portraitAbove ? TextAlign.center : TextAlign.start;
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: metrics.portraitAbove ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Text(catalog.titleFor(game), key: const ValueKey('game-detail-title'),
          maxLines: 3, overflow: TextOverflow.ellipsis, textAlign: alignment,
          style: metrics.title, strutStyle: GameDetailMetrics.strut(metrics.title)),
        if (credits.isNotEmpty)
          Text(credits, key: const ValueKey('game-detail-credits'),
            maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: alignment,
            style: metrics.small.copyWith(color: secondaryText), strutStyle: GameDetailMetrics.strut(metrics.small)),
      ],
    );
    final height = metrics.headerHeight;
    return SizedBox(
      key: const ValueKey('game-detail-header'),
      height: height,
      child: metrics.portraitAbove
          ? Column(children: [portrait, SizedBox(height: metrics.gap),
              Expanded(child: Center(child: text))])
          : Row(children: [portrait, SizedBox(width: metrics.gap), Expanded(child: text)]),
    );
  }

  Widget gameFavouriteButton(Game game, {required Widget child}) {
    final favourite = favourites.contains(game.id);
    return Tooltip(
      message: favourite ? 'Remove favourite' : 'Add favourite',
      child: InkWell(
        key: const ValueKey('game-detail-favourite'),
        borderRadius: BorderRadius.circular(8),
        onTap: () => toggleFavorite(game),
        child: Stack(fit: StackFit.expand, children: [
          child,
          PositionedDirectional(
            top: 3,
            end: 3,
            child: ExcludeSemantics(child: DecoratedBox(
              decoration: const BoxDecoration(color: artworkControl, shape: BoxShape.circle),
              child: SizedBox.square(dimension: 24, child: Icon(
                favourite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: favourite ? const Color(0xffff5252) : Colors.white,
                size: 15,
              )),
            )),
          ),
        ]),
      ),
    );
  }

  Widget originDetailStatus(GameDetailMetrics metrics, String text, {
    bool error = false, bool connecting = false,
    String? actionLabel, VoidCallback? action,
  }) {
    final indicator = error ? Theme.of(context).colorScheme.error
        : connecting ? accent : status == 'Online' ? green : secondaryText;
    return SizedBox(
      key: const ValueKey('game-detail-origin-row'),
      height: metrics.originHeight,
      child: Row(children: [
        Padding(
          padding: EdgeInsetsDirectional.only(end: metrics.gap / 2),
          child: ExcludeSemantics(child: Icon(Icons.circle, size: 6, color: indicator)),
        ),
        Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis,
          style: metrics.small.copyWith(color: error ? indicator : secondaryText))),
        if (actionLabel != null)
          InkWell(
            onTap: action,
            child: Padding(
              padding: EdgeInsetsDirectional.only(start: metrics.gap),
              child: Center(child: Text(actionLabel, style: metrics.small.copyWith(color: accent))),
            ),
          ),
      ]),
    );
  }

  Widget androidGameActions(Game game, GameDetailMetrics metrics) {
    final live = demoSession?.id == game.id;
    final pending = launching?.id == game.id;
    final disconnected = live && demoDisconnected;
    final failure = launchErrorGameId == game.id ? launchError : null;
    final notice = failure ?? (live ? demoCloseError : null) ??
        (disconnected ? 'Connection interrupted' : null);
    final label = pending
        ? (cancelled ? 'Cancelling…' : demo && launchStep >= 2 ? 'Loading stream…' : 'Connecting…')
        : closingDemoGame && live ? 'Closing…'
        : disconnected ? 'Reconnect'
        : live ? 'Close game'
        : failure != null ? 'Retry' : 'Launch';
    final VoidCallback? action = pending || busy || closingDemoGame
        ? null
        : disconnected ? toggleDemoConnection
        : live ? () => unawaited(closeDemoGame())
        : () => unawaited(play(game));

    final originStatus = demo
        ? 'Demo Origin · $status'
        : pending
            ? status
            : status == 'Online' ? 'Origin online' : 'Origin · $status';

    final supplementalAction = pending && demo ? 'Cancel' : disconnected ? 'Close game' : null;
    return Column(children: [
      originDetailStatus(metrics, notice ?? originStatus,
        error: notice != null,
        connecting: pending,
        actionLabel: supplementalAction,
        action: pending ? (cancelled ? null : closeLaunch) : () => unawaited(closeDemoGame()),
      ),
      SizedBox(
        height: metrics.controlHeight,
        child: GameLaunchButton(
          key: const ValueKey('game-launch-button'),
          label: label,
          onPressed: action,
          connecting: pending,
          progress: demo && pending ? (launchStep + 1) / 4 : null,
          closingAction: live && !disconnected,
          compactStyle: metrics.action,
          visibleHeight: metrics.buttonHeight,
          leading: label == 'Launch' ? Icons.play_arrow_rounded : null,
        ),
      ),
    ]);
  }

  Game? get runningOriginGame {
    if (demo) return demoSession;
    final session = nativeOriginSession;
    if (session == null || session.hostUuid != selectedOrigin ||
        library?.hostUuid != session.hostUuid) return null;
    return games.where(session.matches).firstOrNull;
  }

  Future<void> resumeOriginGame(Game game) async {
    if (runningOriginGame?.id != game.id) return;
    if (demo) {
      openInlineFullscreen();
      return;
    }
    final session = nativeOriginSession!;
    try {
      if (await resumeNativeOriginSession(session)) return;
    } on PlatformException {
      // The player may have exited while this card was visible.
    }
    if (mounted && detailGameId == game.id) setState(() {
      showLaunchError(game, 'The streaming session is no longer available.');
    });
  }

  Future<void> animateInitialLaunch(_InitialLaunchPhase phase, Duration duration) async {
    initialLaunchAnimation.value = 0;
    setState(() => initialLaunchPhase = phase);
    await initialLaunchAnimation.animateTo(1, duration: duration, curve: Curves.easeInOut).orCancel;
  }

  Future<bool> coverInitialLaunch(Game game) async {
    if (!androidLayout || detailGameId != game.id || MediaQuery.disableAnimationsOf(context)) return false;
    final source = artworkBounds(inlineArtworkKey, launchViewportKey);
    if (source == null) return false;
    initialLaunchBounds = source;
    FocusManager.instance.primaryFocus?.unfocus();
    await animateInitialLaunch(_InitialLaunchPhase.fade, const Duration(milliseconds: 500));
    await animateInitialLaunch(_InitialLaunchPhase.expand, const Duration(milliseconds: 400));
    if (!mounted || cancelled) return false;
    setState(() => initialLaunchPhase = _InitialLaunchPhase.covered);
    await WidgetsBinding.instance.endOfFrame;
    return mounted && !cancelled;
  }

  Future<void> openInitialDemoFullscreen(Game game, StreamFormat? format) async {
    final covered = await coverInitialLaunch(game);
    if (!mounted || cancelled) return;
    if (!covered) {
      setState(() {
        demoSession = game;
        demoSessionFormat = format;
      });
      openInlineFullscreen();
      return;
    }
    await setPlayerFullscreen(true);
    if (!mounted) return;
    if (cancelled) {
      await setPlayerFullscreen(false);
      return;
    }
    final ready = Completer<void>();
    fullscreenVideoPaint = ready;
    setState(() {
      demoSession = game;
      demoSessionFormat = format;
      demoFullscreen = true;
    });
    await ready.future;
    fullscreenVideoPaint = null;
    if (!mounted || cancelled) return;
    if (!demoMotion.isAnimating) demoMotion.repeat();
    await animateInitialLaunch(_InitialLaunchPhase.reveal, const Duration(milliseconds: 500));
  }

  Widget initialLaunchCover(_InitialLaunchPhase phase) => Positioned.fill(
    child: Actions(
      actions: <Type, Action<Intent>>{
        DismissIntent: CallbackAction<DismissIntent>(onInvoke: (_) { closeLaunch(); return null; }),
      },
      child: Focus(autofocus: true, child: BlockSemantics(
      child: AbsorbPointer(
        child: LayoutBuilder(builder: (context, constraints) {
          final display = Offset.zero & constraints.biggest;
          final inline = phase == _InitialLaunchPhase.fade || phase == _InitialLaunchPhase.expand;
          final currentArtwork = inline ? artworkBounds(inlineArtworkKey, launchViewportKey) : null;
          final source = (currentArtwork ?? initialLaunchBounds)?.intersect(display) ?? display;
          return AnimatedBuilder(
            animation: initialLaunchAnimation,
            builder: (context, _) {
              final t = initialLaunchAnimation.value;
              final bounds = switch (phase) {
                _InitialLaunchPhase.fade => source,
                _InitialLaunchPhase.expand => Rect.lerp(source, display, t)!,
                _ => display,
              };
              final alpha = switch (phase) {
                _InitialLaunchPhase.fade => t,
                _InitialLaunchPhase.reveal => 1 - t,
                _ => 1.0,
              };
              return Stack(children: [
                Positioned.fromRect(
                  rect: bounds,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(switch (phase) {
                      _InitialLaunchPhase.fade => InlineGamePlayer.artworkRadius,
                      _InitialLaunchPhase.expand => InlineGamePlayer.artworkRadius * (1 - t),
                      _ => 0,
                    }),
                    child: ColoredBox(
                      key: const ValueKey('initial-launch-cover'),
                      color: Colors.black.withValues(alpha: alpha),
                    ),
                  ),
                ),
              ]);
            },
          );
        }),
      ),
    ))),
  );

  void openInlineFullscreen() {
    if (demoSession == null || demoSession?.id != detailGameId || demoDisconnected) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (!demoMotion.isAnimating) demoMotion.repeat();
    setState(() => demoFullscreen = true);
    unawaited(setPlayerFullscreen(true));
  }

  Future<void> setPlayerFullscreen(bool fullscreen) async {
    if (!androidLayout) return;
    try {
      await const MethodChannel('nightshift/stream').invokeMethod<void>(
        'setPlayerFullscreen', {'fullscreen': fullscreen},
      );
    } on MissingPluginException {
      // The offline widget tests and development launcher have no native window.
    } on PlatformException {
      // Keep playback accessible if the system rejects a window change.
    }
  }

  Future<bool> closeDemoGame() async {
    final active = demoSession;
    if (active == null || closingDemoGame) return false;
    setState(() {
      closingDemoGame = true;
      demoCloseError = null;
    });
    await Future<void>.delayed(const Duration(milliseconds: 240));
    if (!mounted || demoSession != active) return false;
    if (demoCloseFails) {
      setState(() {
        demoCloseFails = false;
        closingDemoGame = false;
        demoCloseError = 'Could not confirm the game closed. Try again.';
      });
      return false;
    }
    endDemoSession();
    return true;
  }

  Widget demoSessionMenu() => PopupMenuButton<String>(
    tooltip: 'Demo session controls',
    icon: const Icon(Icons.more_vert),
    style: IconButton.styleFrom(backgroundColor: ink),
    onSelected: (choice) {
      if (choice == 'end') {
        endDemoSession();
      } else {
        toggleDemoConnection();
      }
    },
    itemBuilder: (_) => [
      PopupMenuItem(value: 'connection', child: Text(demoDisconnected ? 'Reconnect' : 'Simulate disconnect')),
      const PopupMenuItem(value: 'end', child: Text('End stream')),
    ],
  );

  void closeLaunch() {
    if (cancelled) return;
    setState(() { cancelled = true; status = 'Cancelling'; });
    initialLaunchAnimation.stop();
    final ready = fullscreenVideoPaint;
    if (ready != null && !ready.isCompleted) ready.complete();
  }

  void openDemoFullscreen(GlobalKey? sourceKey) {
    if (demoSession == null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    final source = artworkBounds(sourceKey, desktopViewportKey);
    final resuming = sourceKey == previewArtworkKey;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : resuming ? androidExpandDuration(context) : demoLaunchDuration;
    if (duration == Duration.zero || source == null) {
      cinematic.value = 1;
    } else {
      cinematic.value = 0;
      unawaited(cinematic.animateTo(1, duration: duration).then((_) {
        if (mounted && cinematicFromPreview) setState(() => cinematicFromPreview = false);
      }));
    }
    if (duration != Duration.zero && !demoDisconnected && !demoMotion.isAnimating) {
      demoMotion.repeat();
    }
    setState(() {
      cinematicSource = source;
      cinematicFromPreview = resuming && duration != Duration.zero && source != null;
      demoFullscreen = true;
    });
  }

  void resetDemoSession() {
    demoSession = null;
    demoSessionFormat = null;
    cinematicSource = null;
    cinematicFromPreview = false;
    demoFullscreen = false;
    demoDisconnected = false;
    demoCloseFails = false;
    closingDemoGame = false;
    demoCloseError = null;
  }

  void endDemoSession() {
    if (demoFullscreen) unawaited(setPlayerFullscreen(false));
    demoMotion.stop();
    setState(() {
      resetDemoSession();
      status = demoAutoSleep ? 'Sleeping' : 'Online';
      page = EchoPage.library;
    });
  }

  void minimizeDemoSession() {
    if (demoFullscreen) unawaited(setPlayerFullscreen(false));
    setState(() {
      cinematicSource = null;
      cinematicFromPreview = false;
      demoFullscreen = false;
      page = EchoPage.library;
    });
  }

  void toggleDemoConnection() {
    setState(() => demoDisconnected = !demoDisconnected);
    if (demoDisconnected) {
      demoMotion.stop();
      if (androidLayout && demoFullscreen) minimizeDemoSession();
    } else if (androidLayout || !MediaQuery.disableAnimationsOf(context)) {
      demoMotion.repeat();
    }
  }

  Widget demoPreview({required double height}) {
    final game = demoSession!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: SizedBox(
        height: height,
        child: Material(
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: previewArtworkKey,
            onTap: () => openDemoFullscreen(previewArtworkKey),
            child: Stack(fit: StackFit.expand, children: [
              DemoScene(game: game, motion: demoMotion),
              const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
                begin: Alignment.bottomCenter, end: Alignment.topCenter,
                colors: [Color(0xd9000000), Color(0x10000000)],
              ))),
              Positioned(left: 14, right: 14, bottom: 10, child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(catalog.titleFor(game), overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold)),
                  const Text('Live demo preview', style: TextStyle(color: secondaryText)),
                ])),
                const Tooltip(message: 'Resume fullscreen', child: Icon(Icons.fullscreen)),
              ])),
            ]),
          ),
        ),
      ),
    );
  }

  Widget demoTransition({Widget scene = const SizedBox.expand()}) => DemoPlayerTransition(
    animation: cinematic,
    source: cinematicSource,
    previewScene: cinematicFromPreview && demoFullscreen
        ? DemoScene(game: demoSession!, motion: demoMotion)
        : null,
    player: demoFullscreen ? demoPlayer() : null,
    scene: scene,
  );

  Widget demoPlayer() {
    final game = demoSession!;
    return Material(
      color: Colors.black,
      child: Stack(fit: StackFit.expand, children: [
        DemoScene(game: game, motion: demoMotion),
        if (demoDisconnected)
          const ColoredBox(color: Colors.black87, child: Center(child: Text('Connection interrupted'))),
        Positioned(top: 12, left: 16, right: 16, child: Row(children: [
          Expanded(child: Text('${catalog.titleFor(game)} · Demo session',
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.bold, shadows: [Shadow(blurRadius: 8, color: Colors.black)]))),
          if (!demoDisconnected) IconButton.filledTonal(
            autofocus: true, tooltip: 'Minimize',
            onPressed: minimizeDemoSession, icon: const Icon(Icons.fullscreen_exit)),
          const SizedBox(width: 8),
          demoSessionMenu(),
        ])),
      ]),
    );
  }

  Widget launchOverlay(Game game) => Material(
    color: ink,
    child: Center(child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(catalog.titleFor(game), style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 12),
        Text(launchStep == 0 ? 'Waking PC…' : 'Connecting…'),
        const SizedBox(height: 16),
        const CircularProgressIndicator(),
        const SizedBox(height: 12),
        TextButton(autofocus: true, onPressed: cancelled ? null : closeLaunch,
          child: Text(cancelled ? 'Cancelling…' : 'Cancel')),
      ]),
    )),
  );
}

class _LibrarySearchHeader extends SliverPersistentHeaderDelegate {
  const _LibrarySearchHeader({required this.height, required this.child});

  final double height;
  final Widget child;

  @override
  double get minExtent => height;

  @override
  double get maxExtent => height;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) =>
      SizedBox(height: height, child: child);

  @override
  bool shouldRebuild(covariant _LibrarySearchHeader oldDelegate) =>
      oldDelegate.height != height || oldDelegate.child != child;
}

class EchoBrand extends StatelessWidget {
  const EchoBrand({super.key});
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
    Container(width: 38, height: 38, decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(11)),
      child: const Icon(Icons.graphic_eq_rounded, color: ink, size: 26)),
    const SizedBox(width: 10),
    const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('NIGHTSHIFT', style: TextStyle(color: secondaryText, fontWeight: FontWeight.w800, fontSize: 9, letterSpacing: 2)),
      Text('echo', style: TextStyle(fontSize: 29, height: .98, fontWeight: FontWeight.w800, letterSpacing: -1.5)),
    ]),
  ]);
}

class Sidebar extends StatelessWidget {
  final EchoPage selected;
  final bool demo;
  final String status;
  final ValueChanged<EchoPage> onNavigate;
  const Sidebar({super.key, required this.selected, required this.demo, required this.status, required this.onNavigate});
  @override
  Widget build(BuildContext context) => Container(width: 216,
    decoration: const BoxDecoration(color: surface, border: Border(right: BorderSide(color: edge))),
    padding: const EdgeInsets.all(20),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const EchoBrand(),
      const SizedBox(height: 42),
      for (int i = 0; i < EchoPage.values.length; i++)
        Padding(padding: const EdgeInsets.only(bottom: 7), child: Material(
          color: selected.index == i ? raised : Colors.transparent, borderRadius: BorderRadius.circular(10),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            leading: Icon(const [Icons.grid_view_rounded, Icons.favorite_border, Icons.dns_outlined, Icons.settings_outlined][i], color: selected.index == i ? accent : secondaryText),
            title: Text(const ['Library', 'Favourites', 'Origin', 'Settings'][i], style: TextStyle(color: selected.index == i ? Colors.white : secondaryText, fontWeight: selected.index == i ? FontWeight.w700 : FontWeight.w500)),
            onTap: () => onNavigate(EchoPage.values[i]),
          ),
        )),
      const Spacer(),
      InkWell(onTap: () => onNavigate(EchoPage.origin), borderRadius: BorderRadius.circular(10),
        child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(10), border: Border.all(color: edge)),
          child: Row(children: [
            Icon(status == 'Online' ? Icons.wifi : Icons.bedtime_outlined, color: status == 'Online' ? green : secondaryText),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(demo ? 'Demo Origin' : 'Origin', style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(status, style: const TextStyle(color: secondaryText, fontSize: 12), overflow: TextOverflow.ellipsis),
            ])),
          ]))),
    ]),
  );
}

Rect _travellingCoverBounds(Rect source, Rect destination, double progress) {
  final liftedCover = Rect.fromCenter(
    center: source.center, width: source.width * 1.06, height: source.height * 1.06,
  );
  const liftEnd = .2;
  return progress <= liftEnd
      ? Rect.lerp(source, liftedCover, progress / liftEnd)!
      : Rect.lerp(liftedCover, destination, (progress - liftEnd) / (1 - liftEnd))!;
}

class _GamePageReveal extends CustomClipper<Rect> {
  const _GamePageReveal(this.bounds);

  final Rect bounds;

  @override
  Rect getClip(Size size) => bounds;

  @override
  bool shouldReclip(_GamePageReveal oldClipper) => bounds != oldClipper.bounds;
}

class GameCard extends StatelessWidget {
  const GameCard({super.key, required this.game, required this.onDetails,
    this.focusNode, this.coverKey});

  final Game game;
  final VoidCallback onDetails;
  final FocusNode? focusNode;
  final GlobalKey? coverKey;

  static const _titleStyle = TextStyle(fontSize: 14, height: 1.2, fontWeight: FontWeight.w700);
  static double footerHeight(BuildContext context) =>
      (MediaQuery.textScalerOf(context).scale(14) * 2.4).ceilToDouble() + 12;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.transparent,
    borderRadius: BorderRadius.circular(8),
    clipBehavior: Clip.antiAlias,
    child: InkWell(onTap: onDetails, focusNode: focusNode, child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: GameCover(key: coverKey, game: game)),
        SizedBox(height: footerHeight(context), child: Padding(
          padding: const EdgeInsets.fromLTRB(2, 6, 2, 6),
          child: Text(CatalogScope.watch(context)?.titleFor(game) ?? game.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: _titleStyle),
        )),
      ],
    )),
  );
}

class _Tag extends StatelessWidget {
  final String text;
  final IconData icon;
  const _Tag(this.text, {required this.icon});
  @override
  Widget build(BuildContext context) => Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
    decoration: BoxDecoration(color: raised, borderRadius: BorderRadius.circular(8)),
    child: Row(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 14, color: accent), const SizedBox(width: 5),
      Text(text, style: const TextStyle(color: accent, fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.bold)),
    ]));
}

class Panel extends StatelessWidget {
  final Widget child;
  const Panel({super.key, required this.child});
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(19), decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: edge)), child: child);
}
class PanelPage extends StatelessWidget {
  final List<Widget> children;
  const PanelPage({super.key, required this.children});
  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 30),
    child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 700),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children))));
}
class _InfoRow extends StatelessWidget {
  final String label, value;
  const _InfoRow(this.label, this.value);
  @override
  Widget build(BuildContext context) => Padding(padding: const EdgeInsets.symmetric(vertical: 9), child: Row(children: [
    Text(label, style: const TextStyle(color: secondaryText)), const SizedBox(width: 30),
    Expanded(child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))),
  ]));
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
    const labels = ['Origin HTTPS URL', 'Access token', 'Certificate fingerprint',
      'Ethernet MAC address', 'LAN broadcast address', 'Desktop streaming client executable'];
    return AlertDialog(title: const Text('Connect Origin'), content: SizedBox(width: 470,
      child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Copy your private connection details from Origin setup.', style: TextStyle(color: secondaryText)),
        const SizedBox(height: 16),
        for (int i = 0; i < (isDesktopClient ? 6 : 5); i++)
          Padding(padding: const EdgeInsets.only(bottom: 12), child: TextField(
            controller: fields[i], obscureText: i == 1, autocorrect: false, enableSuggestions: false,
            decoration: InputDecoration(labelText: labels[i]),
          )),
        if (error != null) Text(error!, style: const TextStyle(color: Colors.orangeAccent)),
      ]))),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(onPressed: save, child: const Text('Save and sync'))],
    );
  }
}

class OriginDirectory extends StatelessWidget {
  final OriginSnapshot snapshot;
  final String? selected, message;
  final bool working;
  final VoidCallback onRefresh, onAdd;
  final ValueChanged<OriginHost> onSelect, onWake, onForget;
  const OriginDirectory({super.key, required this.snapshot, required this.selected,
    required this.working, required this.message, required this.onRefresh, required this.onAdd,
    required this.onSelect, required this.onWake, required this.onForget});

  Widget hostCard(OriginHost host) {
    final active = host.uuid == selected;
    final connected = host.online && host.paired;
    return Padding(padding: const EdgeInsets.only(bottom: 12), child: Panel(child: Column(
      crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 48, height: 48, decoration: BoxDecoration(
            color: raised, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.dns_outlined, color: accent, size: 26)),
          const SizedBox(width: 13),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(host.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            if (host.address.isNotEmpty)
              Text(host.address, style: const TextStyle(color: secondaryText)),
          ])),
          if (host.saved) PopupMenuButton<String>(
            tooltip: 'Manage ${host.name}', enabled: !working,
            onSelected: (value) { if (value == 'forget') onForget(host); },
            itemBuilder: (_) => const [PopupMenuItem(value: 'forget', child: Text('Forget PC'))],
          ) else const Icon(Icons.wifi, color: accent),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 10, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Icon(connected ? Icons.circle : Icons.circle_outlined, size: 12,
            color: connected ? green : secondaryText),
          Text(host.connectionLabel, style: TextStyle(color: connected ? green : secondaryText)),
          if (active) const Text('Selected', style: TextStyle(color: accent, fontWeight: FontWeight.w600)),
        ]),
        const SizedBox(height: 14),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: working || (!host.saved && !host.online) ? null : () => onSelect(host),
            icon: Icon(host.saved && (host.paired || !host.online) ? Icons.grid_view_rounded : Icons.link),
            label: Text(host.saved && (host.paired || !host.online) ? 'Open library' : 'Pair')),
          if (host.saved && !host.online && host.canWake)
            OutlinedButton.icon(onPressed: working ? null : () => onWake(host),
              icon: const Icon(Icons.power_settings_new), label: const Text('Wake')),
        ]),
      ],
    )));
  }

  @override
  Widget build(BuildContext context) => PanelPage(children: [
    Row(children: [
      const Expanded(child: Text('Origins', style: TextStyle(fontWeight: FontWeight.w800,
          fontSize: 34, letterSpacing: -1.4))),
      IconButton(onPressed: working ? null : onRefresh, tooltip: 'Refresh discovery', icon: const Icon(Icons.refresh)),
      IconButton(onPressed: working ? null : onAdd, tooltip: 'Add PC manually', icon: const Icon(Icons.add)),
    ]),
    const SizedBox(height: 6),
    const Text('Your gaming PCs, in one place.', style: TextStyle(color: secondaryText)),
    if (message != null) ...[const SizedBox(height: 14), Text(message!, style: const TextStyle(color: accent))],
    const SizedBox(height: 28),
    const Text('Saved origins', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700)),
    const SizedBox(height: 12),
    if (snapshot.saved.isEmpty) const Panel(child: Text('No saved PCs yet. Pair a PC from the list below.',
      style: TextStyle(color: secondaryText)))
    else ...snapshot.saved.map(hostCard),
    const SizedBox(height: 28),
    Row(children: [
      const Expanded(child: Text('Discovered origins', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700))),
      if (snapshot.scanning || (!snapshot.ready && snapshot.error == null)) const SizedBox(width: 18, height: 18,
        child: CircularProgressIndicator(strokeWidth: 2)),
    ]),
    const SizedBox(height: 8),
    Text(snapshot.error ?? (snapshot.scanning ? 'Searching your local network' : snapshot.ready ? 'Discovery paused' : 'Starting discovery…'),
      style: const TextStyle(color: secondaryText)),
    const SizedBox(height: 12),
    if (snapshot.discovered.isEmpty) Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('No new PCs found', style: TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 7),
      const Text('Make sure your PC is awake and its streaming server is running on the same network.',
        style: TextStyle(color: secondaryText)),
      const SizedBox(height: 12),
      OutlinedButton.icon(onPressed: working ? null : onAdd,
        icon: const Icon(Icons.add), label: const Text('Add by address')),
    ])) else ...snapshot.discovered.map(hostCard),
  ]);
}

class ManualOriginDialog extends StatefulWidget {
  const ManualOriginDialog({super.key});
  @override State<ManualOriginDialog> createState() => _ManualOriginDialogState();
}
class _ManualOriginDialogState extends State<ManualOriginDialog> {
  final input = TextEditingController();
  String? error;
  @override void dispose() { input.dispose(); super.dispose(); }
  void submit() {
    try { parseOriginAddress(input.text); Navigator.pop(context, input.text.trim()); }
    catch (_) { setState(() => error = 'Enter a valid host name or IP with optional port.'); }
  }
  @override Widget build(BuildContext context) => AlertDialog(
    title: const Text('Add Origin'),
    content: TextField(controller: input, autofocus: true, autocorrect: false,
      decoration: InputDecoration(labelText: 'IP address or host name', hintText: '192.168.1.50', errorText: error),
      onSubmitted: (_) => submit()),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: submit, child: const Text('Find PC'))],
  );
}

class PairOriginDialog extends StatefulWidget {
  final OriginHost host;
  final String pin;
  const PairOriginDialog({super.key, required this.host, required this.pin});
  @override State<PairOriginDialog> createState() => _PairOriginDialogState();
}
class _PairOriginDialogState extends State<PairOriginDialog> {
  String? error;
  bool waiting = true, cancelling = false;
  @override void initState() {
    super.initState();
    unawaited(attempt());
  }
  Future<void> attempt() async {
    try {
      final host = await pairOrigin(widget.host.uuid, widget.pin);
      if (mounted) Navigator.pop(context, host);
    } catch (_) {
      if (mounted) setState(() { waiting = false; error = cancelling ? 'Pairing cancelled.' : 'Pairing was not completed. Check the PIN on your PC and try again.'; });
    }
  }
  Future<void> cancel() async {
    if (!waiting) { Navigator.pop(context); return; }
    setState(() => cancelling = true);
    try { await cancelOriginPair(); } catch (_) {}
  }
  @override Widget build(BuildContext context) => PopScope(
    canPop: !waiting,
    child: AlertDialog(
      title: Text('Pair ${widget.host.name}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text('Enter this PIN in the streaming server interface on your PC.'),
        const SizedBox(height: 16),
        Text(widget.pin, style: const TextStyle(fontSize: 40, letterSpacing: 9, fontWeight: FontWeight.w800, color: accent)),
        const SizedBox(height: 18),
        if (waiting) ...[
          const CircularProgressIndicator(),
          const SizedBox(height: 10),
          Text(cancelling ? 'Cancelling…' : 'Waiting for pairing confirmation'),
        ] else Text(error ?? 'Pairing was not completed.', style: const TextStyle(color: secondaryText)),
      ]),
      actions: [TextButton(onPressed: cancelling && waiting ? null : cancel, child: Text(waiting ? 'Cancel' : 'Close'))],
    ));
}
