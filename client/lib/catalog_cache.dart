import 'dart:typed_data';

class CatalogEntry {
  const CatalogEntry(this.bytes, this.savedAt, {this.path});
  final Uint8List bytes;
  final DateTime savedAt;
  final String? path;
}

abstract interface class CatalogCache {
  Future<CatalogEntry?> read(String key);
  Future<CatalogEntry> write(String key, Uint8List bytes);
  Future<void> clearArtwork();
}
