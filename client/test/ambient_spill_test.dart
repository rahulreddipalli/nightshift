import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nightshift/ambient_spill.dart';

void main() {
  test('Directional edges preserve distinct colours and dim dark scenes', () {
    final rgba = ByteData(16 * 16 * 4);
    for (var y = 0; y < 16; y++) {
      for (var x = 0; x < 16; x++) {
        final pixel = (y * 16 + x) * 4;
        if (x >= 8) rgba.setUint8(pixel + (y < 8 ? 0 : 2), 255);
        rgba.setUint8(pixel + 3, 255);
      }
    }
    final art = AmbientArtwork(const Size(1920, 1080), rgba);
    final right = art.edge(horizontal: true, trailing: true, content: art.size);
    final bottom =
        art.edge(horizontal: false, trailing: true, content: art.size);
    final left = art.edge(horizontal: true, trailing: false, content: art.size);
    expect(right.first.r, greaterThan(right.first.b));
    expect(right.last.b, greaterThan(right.last.r));
    expect(bottom.first.a, 0);
    expect(bottom.last.a, greaterThan(0));
    expect(left.every((sample) => sample.a == 0), isTrue);
    expect(right.every((sample) => sample.a <= AmbientArtwork.maximumOpacity),
        isTrue);

    // Pillarbox and letterbox areas are excluded by passing the actual
    // rendered rectangle. Neither axis feeds the outer player matte into the
    // art model, even when the demo's cropped edge moves.
    for (final size in [const Size(320, 240), const Size(560, 240)]) {
      final edge = art.edge(
          horizontal: true, trailing: true, content: size, demoProgress: .1);
      expect(edge.first.r, greaterThan(edge.first.b));
      expect(edge.last.b, greaterThan(edge.last.r));
    }
  });

  testWidgets(
      'Spill detaches its artwork listener while fullscreen or inactive',
      (tester) async {
    final bytes = await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawColor(Colors.orange, BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(16, 16);
      final data = (await image.toByteData(format: ui.ImageByteFormat.png))!;
      image.dispose();
      picture.dispose();
      final bytes = data.buffer.asUint8List();
      expect(await AmbientArtwork.load(bytes, () => true), isNotNull);
      return bytes;
    });
    final source = _ArtworkSignal((gameId: 'demo', bytes: bytes!));
    final motion = _CountedMotion();
    Widget layout({required bool enabled}) => MaterialApp(
          home: AmbientSpill(
            gameId: 'demo',
            artwork: source,
            enabled: enabled,
            horizontal: false,
            trailing: true,
            playerSize: const Size(640, 360),
            videoAspect: 16 / 9,
            demoMotion: motion,
            child: const Text('Details'),
          ),
        );
    final paint = find.byKey(const ValueKey('ambient-spill'));
    await tester.pumpWidget(layout(enabled: true));
    await tester.pump(const Duration(milliseconds: 220));
    expect(paint, findsOneWidget);
    expect(source.observed, isTrue);
    expect(motion.reads, greaterThan(0));
    await tester.pumpWidget(layout(enabled: false));
    expect(paint, findsNothing);
    expect(source.observed, isFalse);
    final fullscreenReads = motion.reads;
    await tester.pump(const Duration(seconds: 1));
    expect(motion.reads, fullscreenReads);
    await tester.pumpWidget(layout(enabled: true));
    expect(paint, findsOneWidget);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump();
    expect(paint, findsNothing);
    expect(source.observed, isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final pausedReads = motion.reads;
    await tester.pump(const Duration(seconds: 1));
    expect(motion.reads, pausedReads);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(paint, findsOneWidget);
    expect(source.observed, isTrue);
    await tester.pumpWidget(const SizedBox());
    source.dispose();
  });
}

class _CountedMotion extends AlwaysStoppedAnimation<double> {
  _CountedMotion() : super(.5);

  int reads = 0;

  @override
  double get value {
    reads++;
    return super.value;
  }
}

class _ArtworkSignal extends ValueNotifier<DisplayedArtwork?> {
  _ArtworkSignal(super.value);

  bool get observed => hasListeners;
}
