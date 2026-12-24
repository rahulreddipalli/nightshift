import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'catalog_cache.dart';
import 'catalog_cache_web.dart' if (dart.library.io) 'catalog_cache_io.dart';
import 'game_metadata.dart';
import 'models.dart';

enum GameAsset { portrait, landscape, hero, logo, icon, screenshot }

enum ArtworkConnection { missing, connected, invalid, unavailable }

class GameCatalog extends ChangeNotifier {
  GameCatalog(
      {http.Client? client, CatalogCache? cache, FlutterSecureStorage? secure})
      : _http = client ?? http.Client(),
        _cache = cache ?? createCatalogCache(),
        _secure = secure ?? const FlutterSecureStorage();

  static const _keyName = 'echo.steamgriddb.key.v1';
  static const _metadataTtl = Duration(days: 7);
  static const _artworkTtl = Duration(days: 30);
  static const _steamCdn = 'shared.akamai.steamstatic.com';
  final http.Client _http;
  final CatalogCache _cache;
  final FlutterSecureStorage _secure;
  final _metadata = <int, GameMetadata>{};
  final _fetched = <String, Future<void>>{};
  final _manifests = <int, Future<Map<String, dynamic>>>{};
  final _matches = <String, Future<int?>>{};
  final _artworkUpdates = <String, Future<CatalogEntry?>>{};
  final _pendingArtwork = <String, Future<CatalogEntry?>>{};
  final _artQueue = _CatalogQueue(4);
  final _metadataQueue = _CatalogQueue(2);
  final _backoff = <String, DateTime>{};
  Future<void>? _keyLoad;
  String? _apiKey;
  bool _disposed = false;
  bool _clearing = false;
  int _artVersion = 0;
  int get artworkVersion => _artVersion;
  ArtworkConnection connection = ArtworkConnection.missing;
  String language = 'english';

  GameMetadata? metadataFor(Game game) => _metadata[game.steamAppId];
  String titleFor(Game game) {
    final title = metadataFor(game)?.title ?? '';
    return title.isEmpty ? game.name : title;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  Future<void> initialize() => _keyLoad ??= _loadKey();

  Future<void> _loadKey() async {
    try {
      _apiKey = await _secure.read(key: _keyName);
    } catch (_) {
      return;
    }
    if (_apiKey != null && !_disposed) {
      connection = await _validateKey(_apiKey!);
      _artVersion++;
      _changed();
    }
  }

  Future<ArtworkConnection> saveKey(String input) async {
    final key = input.trim();
    final result = await _validateKey(key);
    if (result == ArtworkConnection.connected) {
      await _secure.write(key: _keyName, value: key);
      _apiKey = key;
      _matches.clear();
      _artVersion++;
    }
    connection = result;
    _changed();
    return result;
  }

  Future<void> removeKey() async {
    await _secure.delete(key: _keyName);
    _apiKey = null;
    _matches.clear();
    connection = ArtworkConnection.missing;
    _artVersion++;
    _changed();
  }

  Future<void> clearArtwork() async {
    _clearing = true;
    try {
      await Future.wait([..._pendingArtwork.values, ..._artworkUpdates.values]);
      await _cache.clearArtwork();
      _artVersion++;
    } finally {
      _clearing = false;
      _changed();
    }
  }

  Future<ArtworkConnection> _validateKey(String key) async {
    if (key.isEmpty || key.length > 160 || key.contains(RegExp(r'\s'))) {
      return ArtworkConnection.invalid;
    }
    try {
      final response = await _sgdb('games/steam/570', key);
      return response['success'] == true &&
              jsonObject(response['data'])['id'] is int
          ? ArtworkConnection.connected
          : ArtworkConnection.unavailable;
    } on _CatalogHttpError catch (error) {
      if (error.status == 401 || error.status == 403)
        return ArtworkConnection.invalid;
      return ArtworkConnection.unavailable;
    } catch (_) {
      return ArtworkConnection.unavailable;
    }
  }

  Future<void> warm(Iterable<Game> games, {bool refresh = false}) =>
      Future.wait(
        [for (final game in games) loadGame(game, refresh: refresh)],
      );

  Future<void> loadGame(Game game, {bool refresh = false}) async {
    final id = game.steamAppId;
    if (id == null || id < 1 || _disposed) return;
    final requestedLanguage = language;
    final key = 'meta-steam-$id-$requestedLanguage';
    if (refresh && _fetched[key] == null) _backoff.remove(key);
    if (_backoff[key]?.isAfter(DateTime.now()) == true &&
        _metadata.containsKey(id)) return;
    await _fetched.putIfAbsent(key, () async {
      try {
        final cached = await _cache.read(key);
        if (cached != null) {
          _storeMetadata(id, _readJson(cached.bytes), requestedLanguage);
          if (!refresh && _fresh(cached, _metadataTtl)) return;
        }
        if (_disposed || _backoff[key]?.isAfter(DateTime.now()) == true) return;
        final response = await _metadataQueue.run(() async {
          var data = await _storeDetails(id, requestedLanguage);
          if ((data.isEmpty || data['name'] == null) &&
              requestedLanguage != 'english') {
            data = await _storeDetails(id, 'english');
          }
          return data;
        });
        if (response.isNotEmpty) {
          await _cache.write(key, _jsonBytes(response));
          _storeMetadata(id, response, requestedLanguage);
        } else {
          _backoff[key] = DateTime.now().add(const Duration(hours: 4));
          await _metadataFallback(id, requestedLanguage);
        }
      } catch (_) {
        _backoff[key] = DateTime.now().add(const Duration(minutes: 5));
        await _metadataFallback(id, requestedLanguage);
      }
    }).whenComplete(() => _fetched.remove(key));
  }

  Future<void> _metadataFallback(int id, String requestedLanguage) async {
    if (_metadata.containsKey(id) || _disposed) return;
    final item = await _manifest(id);
    if (_disposed || language != requestedLanguage || _metadata.containsKey(id))
      return;
    if (item['name'] case final String name when name.isNotEmpty) {
      _metadata[id] = GameMetadata(id, const {},
          fallbackName: name, assets: jsonObject(item['assets']));
      _changed();
    }
  }

  void _storeMetadata(
      int id, Map<String, dynamic> store, String requestedLanguage) {
    if (_disposed || language != requestedLanguage || store.isEmpty) return;
    _metadata[id] = GameMetadata(id, store);
    _changed();
  }

  Future<Map<String, dynamic>> _storeDetails(int id, String language) async {
    final url = Uri.https('store.steampowered.com', '/api/appdetails',
        {'appids': '$id', 'l': language});
    final bytes = await _request(url, maxBytes: 3 * 1024 * 1024);
    return compute(decodeStoreResponse, (utf8.decode(bytes), id));
  }

  Future<Map<String, dynamic>> _manifest(int id) =>
      _manifests.putIfAbsent(id, () async {
        try {
          final key = 'manifest-steam-$id';
          final cached = await _cache.read(key);
          if (cached != null && _fresh(cached, _metadataTtl))
            return _readJson(cached.bytes);
          if (_backoff[key]?.isAfter(DateTime.now()) == true) {
            return cached == null ? const {} : _readJson(cached.bytes);
          }
          final url = Uri.https(
              'api.steampowered.com', '/IStoreBrowseService/GetItems/v1/', {
            'input_json': jsonEncode({
              'ids': [
                {'appid': id}
              ],
              'context': {
                'language': 'english',
                'country_code': 'US',
                'steam_realm': 1
              },
              'data_request': {
                'include_assets': true,
                'include_basic_info': true
              },
            }),
          });
          try {
            final root = await _metadataQueue
                .run(() async => _readJson(await _request(url)));
            final items =
                jsonObjects(jsonObject(root['response'])['store_items']);
            final item = items.where((item) => item['appid'] == id).firstOrNull;
            if (item != null) {
              await _cache.write(key, _jsonBytes(item));
              return item;
            }
          } catch (_) {
            _backoff[key] = DateTime.now().add(const Duration(minutes: 5));
          }
          return cached == null ? const {} : _readJson(cached.bytes);
        } catch (_) {
          return const {};
        }
      }).whenComplete(() => _manifests.remove(id));

  Future<String?> cachedLandscapePath(Game game) async {
    final id = game.steamAppId;
    final key = _apiKey;
    final gameKey =
        id == null ? _hash(game.name.trim().toLowerCase()) : 'steam-$id';
    for (final provider in [
      'steam',
      if (key != null) 'sgdb-${_hash(key).substring(0, 12)}',
      'steam-backup'
    ]) {
      final entry = await _cache.read('art-$provider-$gameKey-landscape');
      if (entry?.path != null) return entry!.path;
    }
    return null;
  }

  Future<CatalogEntry?> artwork(Game game, GameAsset kind,
      {String? screenshot}) async {
    if (_disposed || _clearing) return null;
    final id = game.steamAppId;
    final gameKey =
        id == null ? _hash(game.name.trim().toLowerCase()) : 'steam-$id';
    final suffix =
        '$gameKey-${kind.name}${screenshot == null ? '' : '-${_hash(screenshot)}'}';
    final steamKeys =
        kind == GameAsset.landscape ? ['steam', 'steam-backup'] : ['steam'];
    final keyAtRequest = _apiKey;
    final providers = [
      steamKeys.first,
      if (keyAtRequest != null) 'sgdb-${_hash(keyAtRequest).substring(0, 12)}',
      ...steamKeys.skip(1),
    ];
    final pendingKey = '$suffix-${providers.join('-')}';
    return _pendingArtwork.putIfAbsent(pendingKey, () async {
      for (final provider in providers) {
        final key = 'art-$provider-$suffix';
        final hit = await _cache.read(key);
        if (hit != null) {
          if (!_clearing && !_fresh(hit, _artworkTtl)) {
            unawaited(_artworkUpdates.putIfAbsent(
                key,
                () => _artQueue
                    .run(() => _updateArtwork(
                          game,
                          kind,
                          key,
                          provider,
                          keyAtRequest,
                          screenshot,
                        ))
                    .whenComplete(() => _artworkUpdates.remove(key))));
          }
          return hit;
        }
      }
      for (final provider in providers) {
        final key = 'art-$provider-$suffix';
        if (_disposed || _clearing) return null;
        final entry = await _artQueue.run(() => _updateArtwork(
              game,
              kind,
              key,
              provider,
              keyAtRequest,
              screenshot,
            ));
        if (entry != null) return entry;
      }
      return null;
    }).whenComplete(() => _pendingArtwork.remove(pendingKey));
  }

  Future<CatalogEntry?> _updateArtwork(Game game, GameAsset kind, String key,
      String provider, String? apiKey, String? screenshot) async {
    try {
      if (_disposed ||
          _clearing ||
          _backoff[key]?.isAfter(DateTime.now()) == true) return null;
      final missed = await _cache.read('miss-$key');
      if (missed != null && _fresh(missed, const Duration(hours: 6)))
        return null;
      final urls = provider.startsWith('sgdb-') && apiKey != null
          ? await _gridUrls(game, kind, apiKey)
          : await _steamUrls(game, kind, screenshot,
              backup: provider == 'steam-backup');
      var transient = false;
      for (final url in urls) {
        if (_clearing || _disposed) return null;
        try {
          final bytes = await _request(url, maxBytes: 10 * 1024 * 1024);
          if (await _validImage(bytes, kind) && !_clearing && !_disposed)
            return await _cache.write(key, bytes);
        } on _CatalogHttpError catch (e) {
          if (e.status != 404 && e.status != 410) transient = true;
        } catch (_) {
          transient = true;
        }
      }
      if (transient) {
        _backoff[key] = DateTime.now().add(const Duration(minutes: 5));
      } else if (!_clearing) {
        await _cache.write('miss-$key', Uint8List(0));
      }
    } catch (_) {
      _backoff[key] = DateTime.now().add(const Duration(minutes: 5));
    }
    return null;
  }

  Future<List<Uri>> _steamUrls(Game game, GameAsset kind, String? screenshot,
      {required bool backup}) async {
    final id = game.steamAppId;
    if (id == null) return const [];
    if (kind == GameAsset.screenshot) return _steamImages([screenshot]);
    final item = await _manifest(id);
    final assets = jsonObject(item['assets']);
    final format = assets['asset_url_format'];
    String? asset(String key) {
      final filename = assets[key];
      if (format is! String ||
          filename is! String ||
          filename.isEmpty ||
          !format.startsWith('steam/apps/$id/') ||
          !format.contains(r'${FILENAME}')) return null;
      return 'https://$_steamCdn/store_item_assets/${format.replaceAll(r'${FILENAME}', filename)}';
    }

    String legacy(String file) =>
        'https://cdn.akamai.steamstatic.com/steam/apps/$id/$file';
    final metadata = metadataFor(game);
    if (backup) {
      return _steamImages([
        metadata?.artworkUrls['header_image'],
        asset('header'),
        legacy('header.jpg'),
        asset('library_hero'),
        legacy('library_hero.jpg'),
        ...?metadata?.screenshots.take(2).map((s) => s.thumbnail),
      ]);
    }
    final icon = assets['community_icon'];
    return _steamImages(switch (kind) {
      GameAsset.portrait => [
          asset('library_capsule'),
          legacy('library_600x900.jpg')
        ],
      GameAsset.landscape => [
          asset('main_capsule_2x'),
          asset('main_capsule'),
          legacy('capsule_616x353_2x.jpg'),
          legacy('capsule_616x353.jpg'),
        ],
      GameAsset.hero => [asset('library_hero'), legacy('library_hero.jpg')],
      GameAsset.logo => [
          asset('library_logo'),
          asset('logo'),
          legacy('logo.png')
        ],
      GameAsset.icon => [
          if (icon is String && RegExp(r'^[0-9a-f]{40}$').hasMatch(icon))
            'https://cdn.cloudflare.steamstatic.com/steamcommunity/public/images/apps/$id/$icon.jpg',
        ],
      GameAsset.screenshot => const [],
    });
  }

  List<Uri> _steamImages(Iterable<String?> urls) => {
        for (final url in urls)
          if (_safeImage(url, 'steamstatic.com') case final Uri value) value,
      }.toList();

  Uri? _safeImage(String? raw, String domain) {
    final uri = raw == null ? null : Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.userInfo.isNotEmpty ||
        (uri.host != domain && !uri.host.endsWith('.$domain'))) return null;
    return uri;
  }

  Future<List<Uri>> _gridUrls(Game game, GameAsset kind, String apiKey) async {
    if (kind == GameAsset.screenshot) return const [];
    final id = await _gridId(game, apiKey);
    if (id == null) return const [];
    final type = switch (kind) {
      GameAsset.portrait || GameAsset.landscape => 'grids',
      GameAsset.hero => 'heroes',
      GameAsset.logo => 'logos',
      GameAsset.icon => 'icons',
      GameAsset.screenshot => '',
    };
    final query = {
      'types': 'static',
      'nsfw': 'false',
      'humor': 'false',
      if (kind == GameAsset.portrait) 'dimensions': '600x900',
    };
    final rows =
        jsonObjects((await _sgdb('$type/game/$id', apiKey, query))['data'])
            .where((row) =>
                row['nsfw'] != true &&
                row['humor'] != true &&
                row['mime'] != 'image/gif' &&
                row['animated'] != true)
            .toList();
    double ratio(Map<String, dynamic> row) =>
        ((row['width'] as num?) ?? 0) /
        (((row['height'] as num?) ?? 1).clamp(1, 16384));
    double score(Map<String, dynamic> row) {
      final votes = ((row['score'] as num?) ?? 0).clamp(-100, 1000).toDouble();
      return votes -
          (kind == GameAsset.landscape ? (ratio(row) - 16 / 9).abs() * 100 : 0);
    }

    rows.sort((a, b) => score(b).compareTo(score(a)));
    return [
      for (final row in rows.take(8))
        if (kind != GameAsset.landscape ||
            (ratio(row) >= 1.48 && ratio(row) <= 2.12))
          if (_safeImage(row['url'] as String?, 'steamgriddb.com')
              case final Uri url)
            url,
    ];
  }

  Future<int?> _gridId(Game game, String key) {
    final steamId = game.steamAppId;
    final name = game.name.trim().toLowerCase();
    final cacheKey =
        'sgdb-match-${_hash(key).substring(0, 12)}-${steamId ?? _hash(name)}';
    return _matches.putIfAbsent(cacheKey, () async {
      try {
        final cached = await _cache.read(cacheKey);
        if (cached != null && _fresh(cached, _metadataTtl))
          return int.tryParse(utf8.decode(cached.bytes));
        final result = await _sgdb(
            steamId == null
                ? 'search/autocomplete/${Uri.encodeComponent(game.name.trim())}'
                : 'games/steam/$steamId',
            key);
        final Object? data = result['data'];
        final exact = steamId == null
            ? jsonObjects(data)
                .where((row) =>
                    (row['name'] as String?)?.trim().toLowerCase() == name)
                .toList()
            : [jsonObject(data)];
        if (exact.length != 1 || exact.single['id'] is! int) return null;
        final id = exact.single['id'] as int;
        await _cache.write(cacheKey, Uint8List.fromList(utf8.encode('$id')));
        return id;
      } on _CatalogHttpError catch (error) {
        if (error.status == 404) return null;
        rethrow;
      }
    }).onError((Object error, StackTrace stack) {
      _matches.remove(cacheKey);
      Error.throwWithStackTrace(error, stack);
    });
  }

  Future<Map<String, dynamic>> _sgdb(String path, String key,
      [Map<String, String>? query]) async {
    final uri = Uri.parse('https://www.steamgriddb.com/api/v2/$path')
        .replace(queryParameters: query);
    return _readJson(await _request(uri, bearer: key));
  }

  Future<Uint8List> _request(Uri url,
      {String? bearer, int maxBytes = 2 * 1024 * 1024}) async {
    if (_disposed || _backoff[url.host]?.isAfter(DateTime.now()) == true)
      throw const _CatalogHttpError(429);
    for (var attempt = 0;; attempt++) {
      final request = http.Request('GET', url)..followRedirects = false;
      if (bearer != null) request.headers['Authorization'] = 'Bearer $bearer';
      final response =
          await _http.send(request).timeout(const Duration(seconds: 8));
      final status = response.statusCode;
      if (status == 429) {
        final retry = int.tryParse(response.headers['retry-after'] ?? '') ?? 60;
        _backoff[url.host] =
            DateTime.now().add(Duration(seconds: retry.clamp(15, 600)));
      }
      if (status != 200 || (response.contentLength ?? 0) > maxBytes) {
        await response.stream.listen((_) {}).cancel();
        if (status >= 500 && attempt == 0) {
          await Future<void>.delayed(const Duration(milliseconds: 450));
          continue;
        }
        throw _CatalogHttpError(status);
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk
          in response.stream.timeout(const Duration(seconds: 8))) {
        if (bytes.length + chunk.length > maxBytes)
          throw const _CatalogHttpError(413);
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    }
  }

  Future<bool> _validImage(Uint8List bytes, GameAsset kind) async {
    if (bytes.isEmpty) return false;
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? image;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      image = await ui.ImageDescriptor.encoded(buffer);
      final ratio = image.width / image.height;
      if (image.width > 8192 ||
          image.height > 8192 ||
          image.width * image.height > 24000000) return false;
      if (kind == GameAsset.icon) return ratio >= .92 && ratio <= 1.08;
      if (kind == GameAsset.portrait) return ratio >= .55 && ratio <= .78;
      return image.width >= 100 && image.height >= 50;
    } catch (_) {
      return false;
    } finally {
      image?.dispose();
      buffer?.dispose();
    }
  }

  bool _fresh(CatalogEntry entry, Duration ttl) =>
      DateTime.now().difference(entry.savedAt) < ttl;
  Map<String, dynamic> _readJson(Uint8List bytes) =>
      jsonObject(jsonDecode(utf8.decode(bytes)));
  Uint8List _jsonBytes(Object data) =>
      Uint8List.fromList(utf8.encode(jsonEncode(data)));
  String _hash(String value) => sha256.convert(utf8.encode(value)).toString();

  @override
  void dispose() {
    _disposed = true;
    _http.close();
    super.dispose();
  }
}

class _CatalogHttpError implements Exception {
  const _CatalogHttpError(this.status);
  final int status;
}

class _CatalogQueue {
  _CatalogQueue(this.limit);
  final int limit;
  final _waiters = Queue<Completer<void>>();
  int _active = 0;

  Future<T> run<T>(Future<T> Function() task) async {
    if (_active >= limit) {
      final waiter = Completer<void>();
      _waiters.add(waiter);
      await waiter.future;
    } else {
      _active++;
    }
    try {
      return await task();
    } finally {
      if (_waiters.isEmpty) {
        _active--;
      } else {
        _waiters.removeFirst().complete();
      }
    }
  }
}
