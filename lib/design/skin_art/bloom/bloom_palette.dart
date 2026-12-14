import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:tracker/design/tokens.dart';

// Bloom is light only: warm cream paper, sage and leaf green. The habit
// colours are Paper light's, untouched; the garden's own pinks sit in the
// rose band (hue 320-340) or are pale tints, clear of every habit hue.
abstract final class BloomPalette {
  static const DialPalette light = DialPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF4EFE0),
    surface: Color(0xFFFFFCF3),
    surface2: Color(0xFFEBE4CF),
    text: Color(0xFF1C2A1E),
    muted: Color(0xFF53604D),
    line: Color(0x1A1C2A1E),
    outline: Color(0x991C2A1E),
    accent: Color(0xFF2C5A36),
    onAccent: Color(0xFFFBF8EE),
    danger: Color(0xFFB42A37),
    dangerContainer: Color(0xFFF8E4E2),
    data: <Color>[
      Color(0xFFFFB347),
      Color(0xFFFF7A59),
      Color(0xFFE8505B),
      Color(0xFF9B5DE5),
      Color(0xFF4D96FF),
    ],
    dataInk: <Color>[
      Color(0xFF8F5600),
      Color(0xFFB03E1C),
      Color(0xFFB42A37),
      Color(0xFF6A31B5),
      Color(0xFF1D5FC2),
    ],
    dataRim: <Color>[
      Color(0xD98F5600),
      Color(0xD9B03E1C),
      Color(0xD9B42A37),
      Color(0xD96A31B5),
      Color(0xD91D5FC2),
    ],
    dataGlow: <Color>[
      Color(0x00FFB347),
      Color(0x00FF7A59),
      Color(0x00E95963),
      Color(0x00A973E9),
      Color(0x004D96FF),
    ],
    spoke: Color(0x8C1C2A1E),
    clear: Color(0xFFE2EDD6),
    clearInk: Color(0xFF2B6438),
    scrim: Color(0x331C2A1E),
    wedgeInk: Color(0xFF120F0C),
  );
}

// The garden's own inks, beyond the palette's roles. Decoration only: no text
// is set in any of them.
@immutable
class BloomInks {
  const BloomInks({
    required this.paper,
    required this.paperFibre,
    required this.sage,
    required this.sageDeep,
    required this.leaf,
    required this.leafDeep,
    required this.leafLight,
    required this.stem,
    required this.blush,
    required this.blushShade,
    required this.rose,
    required this.roseDeep,
    required this.apricot,
    required this.pollen,
    required this.pollenDeep,
    required this.sun,
    required this.shade,
    required this.shadow,
  });

  final Color paper;
  final Color paperFibre;
  final Color sage;
  final Color sageDeep;
  final Color leaf;
  final Color leafDeep;
  final Color leafLight;
  final Color stem;
  final Color blush;
  // A petal's underside, seen as it tumbles.
  final Color blushShade;
  final Color rose;
  final Color roseDeep;
  final Color apricot;
  final Color pollen;
  final Color pollenDeep;
  // Dappled light: warm gaps between leaf shadows.
  final Color sun;
  final Color shade;
  final Color shadow;

  static const BloomInks garden = BloomInks(
    paper: Color(0xFFF4EFE0),
    paperFibre: Color(0xFF8C7A55),
    sage: Color(0xFFA9BF9C),
    sageDeep: Color(0xFF7D9870),
    leaf: Color(0xFF5E8F4E),
    leafDeep: Color(0xFF3B6633),
    leafLight: Color(0xFFB5D08F),
    stem: Color(0xFF4F7A40),
    blush: Color(0xFFF8D9E5),
    blushShade: Color(0xFFE9B4CA),
    rose: Color(0xFFCC6AA3),
    roseDeep: Color(0xFFA2467F),
    apricot: Color(0xFFFAE3CF),
    pollen: Color(0xFFF3DC8A),
    pollenDeep: Color(0xFFC9A43E),
    sun: Color(0xFFFFF7DC),
    shade: Color(0xFF52693F),
    shadow: Color(0xFF2E3B22),
  );
}
