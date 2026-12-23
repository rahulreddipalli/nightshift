import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'models.dart';
import 'demo.dart';

class GameCover extends StatelessWidget {
  const GameCover({super.key, required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    child: GameArtwork(game: game),
  );
}

class GameArtwork extends StatelessWidget {
  final Game game;
  final BoxFit fit;
  const GameArtwork({super.key, required this.game, this.fit = BoxFit.cover});
  static Future<ui.Image?>? _atlas;
  static ui.Image? _decodedAtlas;
  static bool get hasDecodedAtlas => _decodedAtlas != null;
  static Future<ui.Image?> loadAtlas() => _atlas ??= _decodeAtlas();

  static Future<ui.Image?> _decodeAtlas() async {
    try {
      final data = await rootBundle.load('assets/demo.webp');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      final frame = await codec.getNextFrame();
      codec.dispose();
      return _decodedAtlas = frame.image;
    } catch (_) {
      return null;
    }
  }
  @override
  Widget build(BuildContext context) {
    final demo = demoTitle(game);
    final data = game.art;
    if (data != null) {
      return Image.memory(data, fit: fit, alignment: Alignment.center,
          gaplessPlayback: true, errorBuilder: (_, error, stack) => fallback(game));
    }
    if (demo != null) {
      final atlas = _decodedAtlas;
      if (atlas != null) {
        return CustomPaint(painter: _AtlasPainter(atlas, demo.art, fit), size: Size.infinite);
      }
      return FutureBuilder<ui.Image?>(
        future: loadAtlas(),
        builder: (context, snapshot) {
          if (snapshot.data == null) return fallback(game);
          return CustomPaint(painter: _AtlasPainter(snapshot.data!, demo.art, fit), size: Size.infinite);
        },
      );
    }
    return fallback(game);
  }
  Widget fallback(Game game) {
    final index = demoTitle(game)?.art ?? game.name.hashCode.abs() % 6;
    final colors = [
      [const Color(0xff242c6a), const Color(0xff652d72)],
      [const Color(0xff2a211c), const Color(0xff9f6c36)],
      [const Color(0xff142b3a), const Color(0xff286f7d)],
      [const Color(0xff211b25), const Color(0xff8e4230)],
      [const Color(0xff14363a), const Color(0xff4d6e6e)],
      [const Color(0xff30294c), const Color(0xffb07585)],
    ][index];
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: colors, begin: Alignment.bottomLeft, end: Alignment.topRight),
      ),
      child: const Center(child: Icon(Icons.sports_esports_outlined, size: 40, color: Colors.white24)),
    );
  }
}
class _AtlasPainter extends CustomPainter {
  final ui.Image image;
  final int index;
  final BoxFit fit;
  _AtlasPainter(this.image, this.index, this.fit);
  @override
  void paint(Canvas canvas, Size size) {
    final w = image.width / 3.0, h = image.height / 2.0;
    final tile = Rect.fromLTWH((index % 3) * w, (index ~/ 3) * h, w, h);
    final fitted = applyBoxFit(fit, tile.size, size);
    final centered = Alignment.center.inscribe(fitted.source, tile);
    final target = Alignment.center.inscribe(fitted.destination, Offset.zero & size);
    canvas.drawImageRect(image, centered, target, Paint()..filterQuality = FilterQuality.medium);
  }
  @override
  bool shouldRepaint(_AtlasPainter oldDelegate) => oldDelegate.image != image || oldDelegate.index != index || oldDelegate.fit != fit;
}
