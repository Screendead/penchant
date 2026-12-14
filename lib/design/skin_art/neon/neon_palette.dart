import 'dart:ui';

import 'package:tracker/design/tokens.dart';

// Neon is dark only: a synthwave night has no daylight version.
//
// The habit colours are Paper dark's, unchanged (design.md: a habit keeps its
// hue in every theme). The tubes are a magenta-pink and a cyan chosen to sit
// apart from data3 (coral), data4 (violet) and data5 (blue), so a lit outline
// never reads as a habit.
abstract final class NeonPalette {
  static const DialPalette dark = DialPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF0B0614),
    surface: Color(0xFF130B20),
    surface2: Color(0xFF1D1230),
    text: Color(0xFFF7EEFF),
    muted: Color(0xFFB9A8D4),
    line: Color(0x24F7EEFF),
    outline: Color(0xCC40E0FF),
    accent: Color(0xFFFF2BD6),
    onAccent: Color(0xFF12051C),
    danger: Color(0xFFFF8A8F),
    dangerContainer: Color(0xFF3A1428),
    data: <Color>[
      Color(0xFFFFB347),
      Color(0xFFFF7A59),
      Color(0xFFE95963),
      Color(0xFFA973E9),
      Color(0xFF4D96FF),
    ],
    dataInk: <Color>[
      Color(0xFFFFB347),
      Color(0xFFFF7A59),
      Color(0xFFF0737C),
      Color(0xFFB48AF0),
      Color(0xFF4D96FF),
    ],
    dataRim: <Color>[
      Color(0x00FFB347),
      Color(0x00FF7A59),
      Color(0x00E95963),
      Color(0x00A973E9),
      Color(0x004D96FF),
    ],
    dataGlow: <Color>[
      Color(0x59FFB347),
      Color(0x59FF7A59),
      Color(0x59E95963),
      Color(0x59A973E9),
      Color(0x594D96FF),
    ],
    spoke: Color(0x80F7EEFF),
    clear: Color(0xFF0C2230),
    clearInk: Color(0xFF7FE9FF),
    scrim: Color(0xB3050210),
    wedgeInk: Color(0xFF120F0C),
  );
}

// The colours the art paints with that no DialPalette role names.
abstract final class NeonInk {
  static const Color pink = Color(0xFFFF2BD6);
  static const Color cyan = Color(0xFF19E6FF);
  static const Color violet = Color(0xFF7B4DFF);
  static const Color white = Color(0xFFFFFFFF);
  // The colour of an unlit tube's glass.
  static const Color glass = Color(0xFF2C1F42);

  static const Color skyTop = Color(0xFF040109);
  static const Color skyMid = Color(0xFF120729);
  static const Color skyLow = Color(0xFF3B0C55);
  static const Color haze = Color(0xFFFF3FA4);
  static const Color star = Color(0xFFFFF2FF);

  static const Color sunTop = Color(0xFFFFE65C);
  static const Color sunMid = Color(0xFFFF9A3C);
  static const Color sunLow = Color(0xFFFF2B8A);

  static const Color mountain = Color(0xFF0C0520);
  static const Color mountainNear = Color(0xFF07020F);
  static const Color floor = Color(0xFF07020E);
  static const Color grid = Color(0xFFFF2BD6);

  // Large headings: a sky-to-horizon chrome, cut sharp at the middle.
  static const List<Color> chrome = <Color>[
    Color(0xFF59B8FF),
    Color(0xFFF4FDFF),
    Color(0xFF2B0E47),
    Color(0xFF6A2490),
    Color(0xFFFF8BDF),
  ];
  static const List<double> chromeStops = <double>[0, 0.47, 0.5, 0.6, 1];
}
