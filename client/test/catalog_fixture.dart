import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nightshift/catalog_cache.dart';
import 'package:nightshift/game_catalog.dart';
import 'package:nightshift/models.dart';

const steamFixtureTitles = <int, String>{
  1091500: 'Cyberpunk 2077',
  1245620: 'ELDEN RING',
  1174180: 'Red Dead Redemption 2',
  1086940: 'Baldur\'s Gate 3',
  570: 'Dota 2',
  730: 'Counter-Strike 2',
  814380: 'Sekiro™: Shadows Die Twice - GOTY Edition',
  1145360: 'Hades',
  990080: 'Hogwarts Legacy',
  1593500: 'God of War',
  1551360: 'Forza Horizon 5',
  367520: 'Hollow Knight',
  1295510: 'DRAGON QUEST® XI S: Echoes of an Elusive Age™ - Definitive Edition',
  1999770: 'Atelier Ryza 3: Alchemist of the End & the Secret Key',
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

class DemoFixtureCatalog extends GameCatalog {
  DemoFixtureCatalog(CatalogCache cache)
      : super(
            cache: cache,
            client: MockClient((_) async => http.Response('', 404)));

  @override
  Future<void> warm(Iterable<Game> games, {bool refresh = false}) =>
      super.warm(games);
}

GameCatalog demoCatalogFixture(
    {Map<String, dynamic> firstGameMetadata = const {}}) {
  final cache = MemoryCatalogCache();
  for (final entry in steamFixtureTitles.entries) {
    cache.entries['meta-steam-${entry.key}-english'] = CatalogEntry(
      Uint8List.fromList(utf8.encode(jsonEncode({
        'name': entry.value,
        if (entry.key == steamFixtureTitles.keys.first) ...firstGameMetadata,
      }))),
      DateTime.now(),
    );
  }
  for (final id in steamFixtureTitles.keys) {
    for (final kind in GameAsset.values) {
      for (final provider in ['steam', 'steam-backup']) {
        cache.entries['miss-art-$provider-steam-$id-${kind.name}'] =
            CatalogEntry(Uint8List(0), DateTime.now());
      }
    }
  }
  FlutterSecureStorage.setMockInitialValues({});
  return DemoFixtureCatalog(cache);
}
