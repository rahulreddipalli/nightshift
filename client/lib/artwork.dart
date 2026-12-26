import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';

import 'catalog_cache.dart';
import 'game_catalog.dart';
import 'models.dart';

class CatalogScope extends InheritedNotifier<GameCatalog> {
  const CatalogScope(
      {super.key, required super.notifier, required super.child});

  static GameCatalog? watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<CatalogScope>()?.notifier;
}

class GameCover extends StatelessWidget {
  const GameCover({super.key, required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: GameArtwork(game: game, asset: GameAsset.portrait),
      );
}

class GameArtwork extends StatefulWidget {
  const GameArtwork({
    super.key,
    required this.game,
    this.asset = GameAsset.landscape,
    this.fit = BoxFit.cover,
    this.screenshot,
    this.onDisplayed,
  });

  final Game game;
  final GameAsset asset;
  final BoxFit fit;
  final String? screenshot;
  final ValueChanged<Uint8List>? onDisplayed;

  @override
  State<GameArtwork> createState() => _GameArtworkState();
}

class _GameArtworkState extends State<GameArtwork> {
  GameCatalog? _catalog;
  int? _version;
  Future<CatalogEntry?>? _art;
  MemoryImage? _hostArt;
  Uint8List? _reportedArtwork, _pendingReport;

  void _reportArtwork(Uint8List bytes) {
    if (identical(bytes, _reportedArtwork) || identical(bytes, _pendingReport))
      return;
    _pendingReport = bytes;
    final gameId = widget.game.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(bytes, _pendingReport)) return;
      _pendingReport = null;
      final onDisplayed = widget.onDisplayed;
      if (onDisplayed == null || widget.game.id != gameId) return;
      _reportedArtwork = bytes;
      onDisplayed(bytes);
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final catalog = CatalogScope.watch(context);
    if (_catalog == catalog && _version == catalog?.artworkVersion) return;
    _catalog = catalog;
    _version = catalog?.artworkVersion;
    _load();
  }

  @override
  void didUpdateWidget(covariant GameArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.game.id != widget.game.id ||
        oldWidget.game.steamAppId != widget.game.steamAppId ||
        oldWidget.game.cover != widget.game.cover ||
        oldWidget.asset != widget.asset ||
        oldWidget.screenshot != widget.screenshot) {
      _hostArt = null;
      _load();
    }
  }

  void _load() {
    final catalog = _catalog;
    if (catalog == null) return;
    if (catalog.metadataFor(widget.game) == null)
      unawaited(catalog.loadGame(widget.game));
    _art = catalog.artwork(widget.game, widget.asset,
        screenshot: widget.screenshot);
  }

  @override
  Widget build(BuildContext context) {
    final decodeWidth = switch (widget.asset) {
      GameAsset.portrait => 480,
      GameAsset.icon => 128,
      GameAsset.screenshot => 960,
      _ => 1280,
    };
    return FutureBuilder<CatalogEntry?>(
      future: _art,
      builder: (context, snapshot) {
        final bytes = snapshot.data?.bytes;
        final hostEligible = widget.asset == GameAsset.portrait ||
            widget.asset == GameAsset.landscape;
        if (_hostArt == null && hostEligible) {
          final hostBytes = widget.game.art;
          if (hostBytes != null) _hostArt = MemoryImage(hostBytes);
        }
        final image = bytes == null ? _hostArt : MemoryImage(bytes);
        if (image == null) return const _ArtworkPlaceholder();
        return Image(
          image: ResizeImage(image, width: decodeWidth, allowUpscaling: false),
          fit: widget.fit,
          gaplessPlayback: true,
          frameBuilder: widget.onDisplayed == null
              ? null
              : (_, child, frame, __) {
                  if (frame != null) _reportArtwork(image.bytes);
                  return child;
                },
          errorBuilder: (_, error, stack) => const _ArtworkPlaceholder(),
        );
      },
    );
  }
}

class _ArtworkPlaceholder extends StatelessWidget {
  const _ArtworkPlaceholder();

  @override
  Widget build(BuildContext context) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xff242d47), Color(0xff111725)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: Center(
          child: Icon(Icons.graphic_eq_rounded,
              color: Color(0x777f98e6), size: 34),
        ),
      );
}
