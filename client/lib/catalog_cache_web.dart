import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import 'catalog_cache.dart';

CatalogCache createCatalogCache() => _WebCache();

class _WebCache implements CatalogCache {
  final _memory = <String, CatalogEntry>{};
  bool _isArtwork(String key) =>
      key.startsWith('art-') || key.startsWith('miss-art-');

  @override
  Future<CatalogEntry?> read(String key) async {
    if (_isArtwork(key)) return _memory[key];
    try {
      final raw = (await SharedPreferences.getInstance())
          .getString('echo.catalog.$key');
      if (raw == null) return null;
      final row = jsonDecode(raw) as List;
      return CatalogEntry(
          base64Decode(row[1] as String), DateTime.parse(row[0] as String));
    } catch (_) {
      return null;
    }
  }

  @override
  Future<CatalogEntry> write(String key, Uint8List bytes) async {
    final entry = CatalogEntry(bytes, DateTime.now());
    if (_isArtwork(key)) {
      if (_memory.length >= 48) _memory.remove(_memory.keys.first);
      _memory[key] = entry;
    } else {
      try {
        await (await SharedPreferences.getInstance()).setString(
          'echo.catalog.$key',
          jsonEncode([entry.savedAt.toIso8601String(), base64Encode(bytes)]),
        );
      } catch (_) {
        // Storage may be disabled in private browsing.
      }
    }
    return entry;
  }

  @override
  Future<void> clearArtwork() async => _memory.clear();
}
