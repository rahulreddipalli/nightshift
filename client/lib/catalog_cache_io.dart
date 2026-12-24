import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'catalog_cache.dart';

CatalogCache createCatalogCache() => _DiskCache();

class _DiskCache implements CatalogCache {
  Future<Directory>? _folder;
  int _writes = 0;
  Future<void>? _eviction;

  Future<Directory> _open() =>
      _folder ??= getApplicationSupportDirectory().then(
        (root) =>
            Directory('${root.path}/echo-catalog-v1').create(recursive: true),
      );

  @override
  Future<CatalogEntry?> read(String key) async {
    try {
      final file = File('${(await _open()).path}/$key');
      final modified = await file.lastModified();
      return CatalogEntry(await file.readAsBytes(), modified, path: file.path);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<CatalogEntry> write(String key, Uint8List bytes) async {
    final now = DateTime.now();
    try {
      final folder = await _open();
      final file = File('${folder.path}/$key');
      final partial = File('${file.path}.partial');
      await partial.writeAsBytes(bytes, flush: true);
      await partial.rename(file.path);
      if (key.startsWith('art-') && ++_writes % 8 == 1 && _eviction == null) {
        _eviction = _evict(folder);
        unawaited(_eviction!.whenComplete(() => _eviction = null));
      }
      return CatalogEntry(bytes, now, path: file.path);
    } catch (_) {
      return CatalogEntry(bytes, now);
    }
  }

  Future<void> _evict(Directory folder) async {
    try {
      final artwork = <(File, FileStat)>[];
      await for (final entry in folder.list()) {
        if (entry is File &&
            _isArtwork(entry) &&
            !entry.path.endsWith('.partial')) {
          artwork.add((entry, await entry.stat()));
        }
      }
      artwork.sort((a, b) => b.$2.modified.compareTo(a.$2.modified));
      var remaining = 180 * 1024 * 1024;
      for (final (file, stat) in artwork) {
        remaining -= stat.size;
        if (remaining < 0) await file.delete();
      }
    } on FileSystemException {
      // A cache clear or a concurrent write may have moved a file.
    }
  }

  bool _isArtwork(File file) {
    final name = file.uri.pathSegments.last;
    return name.startsWith('art-') || name.startsWith('miss-art-');
  }

  @override
  Future<void> clearArtwork() async {
    final folder = await _open();
    await for (final file in folder.list()) {
      if (file is File && _isArtwork(file) && !file.path.endsWith('.partial')) {
        await file.delete();
      }
    }
  }
}
