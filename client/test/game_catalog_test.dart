import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nightshift/catalog_cache.dart';
import 'package:nightshift/demo.dart';
import 'package:nightshift/game_catalog.dart';
import 'package:nightshift/game_metadata.dart';
import 'package:nightshift/models.dart';

import 'catalog_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const game = Game('origin-42', 'Host title', null, null, steamAppId: 42);

  test('demo catalog has only identified Steam games', () {
    expect(demoSteamAppIds, steamFixtureTitles.keys);
    expect(
        Game.fromJson({
          'id': 'origin-42',
          'name': 'Host title',
          'steam_app_id': 42,
        }).steamAppId,
        42);
  });

  test('Store fields retain meaning and HTML is converted to safe text', () {
    final metadata = GameMetadata(42, {
      'short_description':
          'Play &amp; explore.<script>secret</script><br>Online',
      'release_date': {'date': '12 Jan, 2020'},
      'categories': [
        {'description': 'Single-player'},
        {'description': 'Online Co-op'},
        {'description': 'Trading Cards'},
      ],
      'platforms': {'windows': true, 'mac': false},
    });
    expect(metadata.shortDescription, 'Play & explore.\nOnline');
    expect(metadata.releaseYear, '2020');
    expect(metadata.playModes, ['Single-player', 'Online Co-op']);
    expect(metadata.platforms, ['windows']);
    expect(metadata.developers, isEmpty);
    expect(metadata.reviewMetadata, isEmpty);
  });

  test('metadata requests deduplicate, fall back to English and reopen offline',
      () async {
    final cache = MemoryCatalogCache();
    final languages = <String?>[];
    final catalog = GameCatalog(
      cache: cache,
      client: MockClient((request) async {
        final language = request.url.queryParameters['l'];
        languages.add(language);
        return http.Response(
            jsonEncode({
              '42': language == 'english'
                  ? {
                      'success': true,
                      'data': {'name': 'Steam title', 'steam_appid': 42},
                    }
                  : {'success': false},
            }),
            200);
      }),
    )..language = 'french';
    addTearDown(catalog.dispose);
    await Future.wait([catalog.loadGame(game), catalog.loadGame(game)]);
    expect(languages, ['french', 'english']);
    expect(catalog.titleFor(game), 'Steam title');

    final offline = GameCatalog(
      cache: cache,
      client: MockClient((_) async => throw StateError('Offline')),
    )..language = 'french';
    addTearDown(offline.dispose);
    await offline.loadGame(game);
    expect(offline.titleFor(game), 'Steam title');
  });

  test('failed refresh preserves cached Steam fields and backs off on 429',
      () async {
    final cache = MemoryCatalogCache();
    cache.entries['meta-steam-42-english'] = CatalogEntry(
      Uint8List.fromList(utf8.encode('{"name":"Cached title"}')),
      DateTime.now().subtract(const Duration(days: 8)),
    );
    var requests = 0;
    final catalog = GameCatalog(
      cache: cache,
      client: MockClient((_) async {
        requests++;
        return http.Response('', 429, headers: {'retry-after': '120'});
      }),
    );
    addTearDown(catalog.dispose);
    await catalog.loadGame(game);
    await catalog.loadGame(game);
    expect(catalog.titleFor(game), 'Cached title');
    expect(requests, 1);
    expect(cache.entries['meta-steam-42-english'], isNotNull);
  });

  test('missing portraits probe manifest and legacy paths once per cache',
      () async {
    final cache = MemoryCatalogCache();
    final requests = <Uri>[];
    final catalog = GameCatalog(
      cache: cache,
      client: MockClient((request) async {
        requests.add(request.url);
        if (request.url.host != 'api.steampowered.com') {
          return http.Response('', 404);
        }
        return http.Response(
            jsonEncode({
              'response': {
                'store_items': [
                  {
                    'appid': 42,
                    'assets': {
                      'asset_url_format': r'steam/apps/42/${FILENAME}',
                      'library_capsule':
                          'hash-from-manifest/library_capsule.jpg',
                    },
                  },
                ],
              },
            }),
            200);
      }),
    );
    addTearDown(catalog.dispose);
    final results = await Future.wait([
      catalog.artwork(game, GameAsset.portrait),
      catalog.artwork(game, GameAsset.portrait),
    ]);
    expect(results, [null, null]);
    expect(requests.map((uri) => uri.path), [
      '/IStoreBrowseService/GetItems/v1/',
      '/store_item_assets/steam/apps/42/hash-from-manifest/library_capsule.jpg',
      '/steam/apps/42/library_600x900.jpg',
    ]);
    expect(await catalog.artwork(game, GameAsset.portrait), isNull);
    expect(requests, hasLength(3));
  });

  test('SteamGridDB refuses bad credentials and checks per-asset fallback',
      () async {
    FlutterSecureStorage.setMockInitialValues({});
    final requests = <http.Request>[];
    final catalog = GameCatalog(
      cache: MemoryCatalogCache(),
      client: MockClient((request) async {
        requests.add(request);
        if (request.url.host != 'www.steamgriddb.com') {
          return http.Response('', 404);
        }
        if (request.headers['Authorization'] != 'Bearer fixture-key') {
          return http.Response('', 401);
        }
        if (request.url.path.contains('/games/steam/')) {
          return http.Response('{"success":true,"data":{"id":900}}', 200);
        }
        return http.Response('{"success":true,"data":[]}', 200);
      }),
    );
    addTearDown(catalog.dispose);
    expect(await catalog.saveKey('bad-key'), ArtworkConnection.invalid);
    expect(await catalog.saveKey('fixture-key'), ArtworkConnection.connected);
    expect(await catalog.artwork(game, GameAsset.landscape), isNull);
    final lookup =
        requests.indexWhere((r) => r.url.path.endsWith('/games/steam/42'));
    final grid =
        requests.indexWhere((r) => r.url.path.endsWith('/grids/game/900'));
    final header =
        requests.indexWhere((r) => r.url.path.endsWith('/header.jpg'));
    expect(lookup, greaterThan(0));
    expect(grid, greaterThan(lookup));
    expect(header, greaterThan(grid));
    expect(requests[grid].url.queryParameters['types'], 'static');
    expect(requests[grid].url.queryParameters['nsfw'], 'false');
    expect(requests[header].headers['Authorization'], isNull);
    await catalog.removeKey();
    expect(catalog.connection, ArtworkConnection.missing);
  });
}
