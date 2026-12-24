import 'dart:convert';

import 'package:html/parser.dart' as html;

Map<String, dynamic> jsonObject(Object? value) =>
    value is Map<String, dynamic> ? value : const {};
List<Map<String, dynamic>> jsonObjects(Object? value) =>
    value is List ? value.whereType<Map<String, dynamic>>().toList() : const [];

String plainStoreText(Object? source) {
  if (source is! String || source.isEmpty) return '';
  final fragment = html.parseFragment(source.replaceAll(
    RegExp(r'<(?:br\s*/?|/p|/li|/div|/h[1-6])\s*>', caseSensitive: false),
    '\n',
  ));
  for (final node in fragment.querySelectorAll('script, style, template')) {
    node.remove();
  }
  return (fragment.text ?? '')
      .replaceAll(RegExp(r'[\t ]+'), ' ')
      .replaceAll(RegExp(r'\n\s*\n\s*\n+'), '\n\n')
      .trim();
}

class GameMetadata {
  const GameMetadata(this.appId, this.store,
      {this.assets = const {}, this.fallbackName = ''});
  final int appId;
  final Map<String, dynamic> store;
  final Map<String, dynamic> assets;
  final String fallbackName;

  String get title => _text('name').isEmpty ? fallbackName : _text('name');
  String get shortDescription => _text('short_description');
  String get fullDescription => _text('detailed_description');
  String get releaseDate =>
      plainStoreText(jsonObject(store['release_date'])['date']);
  String get releaseYear =>
      RegExp(r'\b\d{4}\b').firstMatch(releaseDate)?.group(0) ?? '';
  List<String> get developers => _names(store['developers']);
  List<String> get publishers => _names(store['publishers']);
  List<String> get genres =>
      _names(jsonObjects(store['genres']).map((row) => row['description']));
  List<String> get categories =>
      _names(jsonObjects(store['categories']).map((row) => row['description']));
  String get controllerSupport => _text('controller_support');
  List<String> get playModes => categories
      .where(
        (item) => RegExp(r'single.player|multi.player|co.op|\bpvp\b',
                caseSensitive: false)
            .hasMatch(item),
      )
      .toList();
  List<String> get platforms => jsonObject(store['platforms'])
      .entries
      .where((entry) => entry.value == true)
      .map((entry) => entry.key)
      .toList();
  Map<String, dynamic> get reviewMetadata => {
        for (final key in ['reviews', 'metacritic', 'recommendations'])
          if (store[key] != null) key: store[key],
      };
  List<GameScreenshot> get screenshots => [
        for (final row in jsonObjects(store['screenshots']))
          if (row['path_thumbnail'] case final String thumb)
            if (row['path_full'] case final String full)
              GameScreenshot(thumb, full),
      ];
  List<GameTrailer> get trailers => [
        for (final row in jsonObjects(store['movies']))
          GameTrailer(
            plainStoreText(row['name']),
            [
              for (final format in ['mp4', 'webm'])
                ...jsonObject(row[format]).values.whereType<String>(),
            ],
          ),
      ];
  Map<String, String> get artworkUrls => {
        for (final key in [
          'header_image',
          'capsule_image',
          'capsule_imagev5',
          'background',
          'background_raw'
        ])
          if (store[key] case final String value) key: value,
      };

  String _text(String key) => plainStoreText(store[key]);
  static List<String> _names(Object? source) => source is Iterable
      ? source
          .whereType<String>()
          .map(plainStoreText)
          .where((s) => s.isNotEmpty)
          .toList()
      : const [];
}

class GameScreenshot {
  const GameScreenshot(this.thumbnail, this.full);
  final String thumbnail;
  final String full;
}

class GameTrailer {
  const GameTrailer(this.title, this.urls);
  final String title;
  final List<String> urls;
}

Map<String, dynamic> decodeStoreResponse((String, int) input) {
  final entry =
      jsonObject(jsonObject(jsonDecode(input.$1))[input.$2.toString()]);
  if (entry['success'] != true) return const {};
  final data = jsonObject(entry['data']);
  if (data['steam_appid'] != input.$2) return const {};
  return data;
}
