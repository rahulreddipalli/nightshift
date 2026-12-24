# Nightshift — Origin & Echo

**Your hardware. Your library. Available even while the host sleeps.**

A personal cloud gaming launcher for Android and Windows. Nightshift is a distinct library UI for Apollo-powered personal cloud gaming. Echo Android embeds the open-source Artemis streaming engine; Echo Windows uses a compatible installed Moonlight desktop client.

## Echo 0.6 — integrated streaming settings

The Android Settings tab now renders the real engine preferences directly in Echo. All lists use inline radio choices, sliders provide in-place numeric entry, and custom resolution, refresh rate and bitrate are merged with their primary controls. Advanced pages remain separate; Demo mode is on the settings hub. Engine preference keys and validation are preserved.

## Echo 0.5 — unified Android Origin directory

0.5.1 refreshes inherited engine language, host-capability descriptions and update links with Echo branding. Diagnostics sharing no longer pre-fills an upstream email recipient. Upstream documentation and licensing remain attributed.

**Origin** is the Python host; **Echo** is the Android/Windows client. The streaming stack remains Apollo/Artemis (or compatible Moonlight desktop).

Echo starts in safe demo mode until a real Origin is configured. Explore a sample library of real Steam titles with artwork and metadata resolved on demand, favourites, search, recent sorting, game details, simulated wake/launch, and the Origin panel. Simulated demo wake and launch actions never contact or control a host. Steam metadata and artwork are public and require no Steam account. An optional SteamGridDB API key in Settings → Artwork enables additional art sources. Echo keeps the key in secure storage and caches previously viewed metadata and artwork for offline use. On Android, the Origin page automatically discovers LAN PCs and lists previously paired PCs even when offline. Playable game lists are retrieved using the existing native paired client credentials and cached per PC; no external companion API is needed for this path. The browser build is deliberately demo-only. On Android, Settings opens the integrated settings hub even without Origin configured. Eight categories each have a dedicated basic page and a separate Advanced settings page; toolbar and system Back return to basic, then the hub. All original native settings remain available where supported by the device. Choose a discovered PC on the Origin page, enter Echo’s PIN on your PC, and select its library. Forget removes the local entry and pin; revoke host permissions in Apollo separately if required. Settings contains preferences only. Native Artemis settings and playback share one app, database and preference store.

### Android installation

Download the raw `Nightshift-Echo.apk` from the [GitHub Releases](https://github.com/rahulreddipalli/nightshift/releases) Android preview. No ZIP extraction, Flutter SDK or PC is required. This preview targets 64-bit ARM Android 7.0+ (non-root) and is intended for local testing. The package ID is now com.nightshift.echo; it installs independently of both Artemis and the old Echo preview. Pair your PC again inside the new app; existing settings are not imported. Android may ask for permission to install from your browser. The CI-generated debug signing identity may change between preview builds, requiring uninstall/reinstall; use test settings and do not rely on it for durable app data.

GitHub Actions builds Android, Windows and a **web-demo artifact from the same Flutter UI**. Download the artifacts from the latest successful Check run. For local browser testing after bootstrap: `flutter run -d chrome`. The web artifact is a static Flutter build; serve its extracted directory over HTTP (e.g. `python -m http.server 8080`) rather than opening index.html directly.

## Implemented host features

- Read-only Apollo application discovery, with cached cover art and offline search.
- One-tap Wake-on-LAN, wait for host, revalidate the game, then launch.
- Android: embedded Artemis `ShortcutTrampoline` by Apollo app UUID or name, native pairing and native streaming preferences (including custom resolutions, bitrate, codec, HDR, controller modes and profiles).
- Windows: Moonlight-compatible `stream HOST APP` command.
- Locally generated certificate, fingerprint-pinned HTTPS, secret stored using platform secure storage.
- Local-only Apollo connect/disconnect event API, grace period, reconnect cancellation and conservative input guard.
- Optional locally configured mode-change commands. Automatic sleep is **off** until hardware validation.

Not yet tested on real Windows/Android hardware. The Android engine is built into the release APK, not emulated in Flutter. Global stream settings now use the Echo category navigation with native preference widgets. The native profile editor, pairing and connection screens retain their upstream presentation. There is no guaranteed dark resume, automatic local display restoration, or built-in RGB integration in this version. The native connection UI or a Windows desktop may appear during slow game launches. The plan for these is in [Hardware validation](docs/hardware.md).

## Host (Windows 11, RTX 5090)

The current Python Origin companion is a prototype, not yet an Apollo fork. Android 0.5 uses direct Apollo-compatible discovery, pairing, library requests and playback. The companion API remains available for the Windows prototype and future integrated host automation.

Prerequisites: Apollo already installed; applications published in its UI; Python 3.12; Windows user logged in; Ethernet with S3 Wake-on-LAN configured. Use a static DHCP reservation for the host.

From PowerShell:

```powershell
cd host
py -3.12 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\python.exe -m nightshift.setup --apps "C:\Path\To\Apollo\config\apps.json" --name "Exact name shown in Artemis" --address "192.168.1.50" --mac "00:11:22:33:44:55"
.\.venv\Scripts\python.exe -m nightshift.server
```

Replace the sample address, MAC, and path. You can use `--artwork-root "C:\Path\To\Apollo\assets"` for an additional trusted directory; repeat it for other directories. The host only exports image data from configured roots and never exposes app commands or credentials. Optionally pass `--uuid` with the actual Apollo host UUID. Otherwise Android uses the paired host's name.

The setup command prints the URL, bearer access token, SHA-256 certificate fingerprint and MAC. Copy these into Nightshift over a private channel. Keep `host/config.json`, `host/config.pem` and `host/config.key` private. The token is a shared read-only library credential, not a Windows password or a replacement for Artemis/Apollo pairing.

Allow TCP 8765 on the Windows firewall **only for your trusted LAN/private subnet**. Do not port-forward it. Internet use would require a private VPN plus a separate Wake-on-LAN relay. Restrict generated key/config files with Windows ACLs to the logged-in user; the setup tool's chmod is not equivalent to NTFS ACL enforcement.

Pair Echo Android from the Origin page, and pair the Windows desktop streaming client separately, using Apollo in the normal way. Apollo manages stream permissions, resolution, HDR, HEVC and game launch. For newly paired clients, enable required launch/input permissions in Apollo.

## Client

Install the current stable Flutter SDK and tooling (Android SDK / Visual Studio C++ desktop development). From the project root:

```sh
cd client
python bootstrap.py
flutter test
flutter run
```

The bootstrap produces standard Android and Windows build scaffolding, then installs the native Android bridge. It overwrites generated platform files when rerun; place custom platform additions in the source template rather than generated files. To build:

```sh
flutter build windows --release
```

The standalone Flutter Android bootstrap is retained for development of the library UI; it is not the integrated release build. GitHub Actions uses the pinned Artemis source with recursive submodules and builds Echo as a Flutter AAR embedded in that native app. The Android release is signed with an ephemeral test identity, not a store key.

To reproduce the integrated build with Flutter, Java 17, Android SDK platform 36, and NDK 27.0.12077973 installed, from the Nightshift root:

```sh
git clone --recursive https://github.com/ClassicOldSong/moonlight-android.git artemis-engine
git -C artemis-engine checkout c5cf27f4dc822db0e863c4691e7a70c74bea977a
git -C artemis-engine submodule update --init --recursive
python3 client/embedded/build.py --artemis artemis-engine --module echo_module --output Nightshift-Echo.apk
```

The build script modifies its provided disposable upstream checkout in place. For the complete corresponding release source archive, extract it and run the same script using `--from-source-archive`, the included `artemis` folder, and a new module directory. Native source is unmodified in the archive; the included script applies all Echo integration changes. See [client/embedded/README.md](client/embedded/README.md).

On Windows, open Origin and enter the companion host details. On Android, select or pair a PC from the Origin directory instead. On Windows set the path to your installed desktop streaming client if different from the default. Pair your client and choose **4K60 HEVC 100 Mbps** or **4K120 HEVC 150 Mbps** if supported by your device and network from Echo Android’s integrated streaming preferences or Moonlight on Windows. Set Apollo's virtual-display preference for the paired client. Refresh once while the host is awake; later the library stays available offline. On your LAN, tap a game to wake the host and start the stream. Existing game names and artwork are sourced from Apollo, not an external artwork service.

## Apollo lifecycle integration

In Apollo's client-specific connect/resume and disconnect/pause commands, configure these separately for each exclusive trusted streaming client. Use absolute paths to the virtualenv Python executable, host directory and config. The hook is local-only; the user account must be able to read the config. Run both in the same Windows interactive user session as Nightshift.

```
"C:\Nightshift\host\.venv\Scripts\python.exe" -m nightshift.hook connect phone --config "C:\Nightshift\host\config.json"
"C:\Nightshift\host\.venv\Scripts\python.exe" -m nightshift.hook disconnect phone --config "C:\Nightshift\host\config.json"
```

Set working directory to `C:\Nightshift\host` (or install the host package into that venv; see alternative below). Use a different identifier (e.g. `velka`) for each client. Do not count the same connection twice. If your Apollo version does not expose reliable connect/disconnect hooks, **leave auto_sleep disabled**. Built-in Virtual Display app may skip scripts; use published games. For convenience, set `PYTHONPATH=C:\Nightshift\host` in your interactive environment, or create a local `.cmd` wrapper that changes directory before invoking the hook.

A manual local override can run `python -m nightshift.hook local --config ...` from the host directory. Create a desktop shortcut and global shortcut key to that command. It cancels pending sleep. Local input after a stream disconnect is conservatively treated as physical use (remote input can also cancel it).

For optional sleep, first verify real events and the grace period in logs; then set `auto_sleep` to `true` in local JSON and restart Nightshift. Any active known streaming client cancels sleep; a new input event during the grace period cancels it. Only run this if all streams are covered by hooks. The host starts in local mode; a restart or unexpected missing hook fails safe (no automatic sleep). A connection storm, missed event, other software, race or an untracked stream can still break assumptions. Keep sleep off until tested.

Run in the logged-in account (Task Scheduler: at logon, run only when user logged on, working directory host). Do not enable Windows automatic login just to make this demo work: that is a separate physical-security tradeoff.

## Licensing

Echo client code is licensed under [GPLv3](client/LICENSE.txt); see [client notices](client/NOTICE.md) and [embedded engine credits](client/embedded/README.md). Origin is a separate program and is not relicensed by this integration.

## Open source interfaces

- [Apollo](https://github.com/ClassicOldSong/Apollo) app configuration and virtual displays.
- [Apollo client commands](https://github.com/ClassicOldSong/Apollo/wiki/Client-Commands).
- [Artemis ShortcutTrampoline](https://github.com/ClassicOldSong/moonlight-android/blob/moonlight-noir/app/src/main/java/com/limelight/ShortcutTrampoline.java) and its exported activity; source confirms `Name`, `UUID`, `AppName`, `AppUUID`.
- [ApolloLauncherExport](https://github.com/ClassicOldSong/ApolloLauncherExport) demonstrates Android launcher integration.
- [Moonlight Qt](https://github.com/moonlight-stream/moonlight-qt/issues/1134) documents direct stream launch CLI in project discussion.
- [Corsair iCUE Python SDK](https://github.com/CorsairOfficial/cue-sdk-python) for later RGB controller integration.

Nightshift is independent orchestration code, calls the installed applications, and doesn't bundle their code. If a desktop fork no longer supports the Moonlight-compatible CLI, use the official compatible build or adapt the launcher command.

## Tests

```sh
cd host
python -m unittest discover -s tests -v
```

Host tests cover auth separation, app discovery, artwork path bounds, session state, reconnect, and local input safety. Client tests cover packet generation, parsing, and TLS configuration validation.
