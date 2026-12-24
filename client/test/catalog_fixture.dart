import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nightshift/catalog_cache.dart';
import 'package:nightshift/game_catalog.dart';

const steamFixtureTitles = <int, String>{
  1091500: 'Cyberpunk 2077',
  1245620: 'ELDEN RING',
  1174180: 'Red Dead Redemption 2',
  1086940: 'Baldur\'s Gate 3',
  570: 'Dota 2',
  730: 'Counter-Strike 2',
  814380: 'Sekiro: Shadows Die Twice',
  1145360: 'Hades',
  990080: 'Hogwarts Legacy',
  1593500: 'God of War',
  1551360: 'Forza Horizon 5',
  367520: 'Hollow Knight',
};

class MemoryCatalogCache implements CatalogCache {
  final entries = <String, CatalogEntry>{};

  @override
  Future<CatalogEntry?> read(String key) async => entries[key];

  @override
  Future<CatalogEntry> write(String key, Uint8List bytes) async =>
      entries[key] = CatalogEntry(bytes, DateTime.now());

  @override
  Future<void> clearArtwork() async {
    entries.removeWhere(
        (key, _) => key.startsWith('art-') || key.startsWith('miss-art-'));
  }
}

GameCatalog demoCatalogFixture() {
  final cache = MemoryCatalogCache();
  for (final entry in steamFixtureTitles.entries) {
    cache.entries['meta-steam-${entry.key}-english'] = CatalogEntry(
      Uint8List.fromList(utf8.encode(jsonEncode({'name': entry.value}))),
      DateTime.now(),
    );
  }
  FlutterSecureStorage.setMockInitialValues({});
  return GameCatalog(
      cache: cache, client: MockClient((_) async => http.Response('', 404)));
}
