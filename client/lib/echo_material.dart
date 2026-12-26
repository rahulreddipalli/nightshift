import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

const ink = Color(0xff101217);
const surface = Color(0xab292e39);
const raised = Color(0xcc323743);
const edge = Color(0x287a879f);
const accent = Color(0xffb7c4e7);
const secondaryText = Color(0xffb1b8c6);
const green = Color(0xff98e7bd);

const panelMaterial = Color(0xf21d2028);
const frostTint = Color(0xcb222630);
const artworkControl = Color(0xb5101217);
const closeActionColor = Color(0xff713b46);
const closeActionText = Color(0xffffdfe3);
const launchProgress = Color(0xff586785);
const launchTrack = Color(0xff292f3e);

/// Paints a material inside the Origin card's existing rounded clip.
class OriginMaterial extends StatelessWidget {
  const OriginMaterial(
      {super.key, required this.progress, required this.active});

  final double progress;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final frosted = active &&
        !kIsWeb &&
        progress < .5 &&
        !MediaQuery.highContrastOf(context);
    final tint = ColoredBox(
      color: Color.lerp(frosted ? frostTint : panelMaterial, ink, progress)!,
      child: const SizedBox.expand(),
    );
    return IgnorePointer(
      child: frosted
          ? BackdropFilter(
              filter: ui.ImageFilter.blur(
                sigmaX: 6 * (1 - progress),
                sigmaY: 6 * (1 - progress),
              ),
              child: tint,
            )
          : tint,
    );
  }
}
