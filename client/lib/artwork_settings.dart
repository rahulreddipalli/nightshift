import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'game_catalog.dart';

class ArtworkSettings extends StatefulWidget {
  const ArtworkSettings({super.key, required this.catalog});

  final GameCatalog catalog;

  @override
  State<ArtworkSettings> createState() => _ArtworkSettingsState();
}

class _ArtworkSettingsState extends State<ArtworkSettings> {
  final _key = TextEditingController();
  bool _busy = false;
  bool _showKey = false;
  String? _message;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await task();
    } catch (_) {
      _message = 'Could not update artwork settings.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openKeyPage() async {
    const url = 'https://www.steamgriddb.com/profile/preferences/api';
    try {
      await const MethodChannel('nightshift/stream')
          .invokeMethod<void>('openArtworkKeyPage');
    } on PlatformException {
      await _copy(url);
    } on MissingPluginException {
      await _copy(url);
    }
  }

  Future<void> _copy(String url) async {
    await Clipboard.setData(ClipboardData(text: url));
    if (mounted) setState(() => _message = 'Key page link copied.');
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: widget.catalog,
        builder: (context, _) => ExpansionTile(
          key: const PageStorageKey('game-artwork-expansion'),
          tilePadding: EdgeInsets.zero,
          leading: const Icon(Icons.image_outlined),
          title: const Text('Game Artwork'),
          subtitle: const Text('Steam and optional SteamGridDB artwork'),
          children: [
            Align(
                alignment: Alignment.centerLeft,
                child: Text(switch (widget.catalog.connection) {
                  ArtworkConnection.missing => 'SteamGridDB key optional',
                  ArtworkConnection.connected => 'SteamGridDB connected',
                  ArtworkConnection.invalid => 'SteamGridDB rejected the key',
                  ArtworkConnection.unavailable =>
                    'Could not reach SteamGridDB',
                })),
            const SizedBox(height: 8),
            TextField(
              key: const PageStorageKey('steamgriddb-key-field'),
              controller: _key,
              enabled: !_busy,
              obscureText: !_showKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'SteamGridDB API key',
                suffixIcon: IconButton(
                  tooltip: _showKey ? 'Hide API key' : 'Show API key',
                  onPressed: () => setState(() => _showKey = !_showKey),
                  icon:
                      Icon(_showKey ? Icons.visibility_off : Icons.visibility),
                ),
              ),
            ),
            Wrap(spacing: 8, children: [
              TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                            if (await widget.catalog.saveKey(_key.text) ==
                                    ArtworkConnection.connected &&
                                mounted) _key.clear();
                          }),
                  child: const Text('Validate and save')),
              TextButton(
                  onPressed: _busy ? null : _openKeyPage,
                  child: const Text('Generate an API key')),
              TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                            await widget.catalog.removeKey();
                            if (mounted) {
                              _key.clear();
                              _showKey = false;
                            }
                          }),
                  child: const Text('Remove key')),
              TextButton(
                  onPressed: _busy
                      ? null
                      : () => _run(() async {
                            await widget.catalog.clearArtwork();
                            _message = 'Artwork cache cleared.';
                          }),
                  child: const Text('Clear artwork cache')),
            ]),
            if (_message != null) Text(_message!, semanticsLabel: _message),
          ],
        ),
      );
}
