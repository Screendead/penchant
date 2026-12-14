import 'dart:ui';

import 'package:tracker/design/tokens.dart';

// Deep Freeze's two palettes under the system's token names. Habit colours
// are Midwinter's, unchanged: a habit keeps its hue in every theme. Checked
// against docs/design-system/day-dial/project/contrast-pairs.json with
// tools/contrast-check.py: every pair meets its minimum in both.
abstract final class DeepFreezePalette {
  static const DialPalette light = DialPalette(
    brightness: Brightness.light,
    bg: Color(0xFFEEF4F8),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFE2ECF3),
    text: Color(0xFF0B2233),
    muted: Color(0xFF46606F),
    line: Color(0x1A0B2233),
    outline: Color(0x8C0B2233),
    accent: Color(0xFF135A86),
    onAccent: Color(0xFFF2F8FC),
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
      Color(0x00E8505B),
      Color(0x009B5DE5),
      Color(0x004D96FF),
    ],
    spoke: Color(0x800B2233),
    clear: Color(0xFFDCEEF5),
    clearInk: Color(0xFF1D5871),
    scrim: Color(0x330B2233),
    wedgeInk: Color(0xFF120F0C),
  );

  static const DialPalette dark = DialPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF050D17),
    surface: Color(0xFF0A1624),
    surface2: Color(0xFF13233A),
    text: Color(0xFFEAF4FB),
    muted: Color(0xFF9DB4C6),
    line: Color(0x1FEAF4FB),
    outline: Color(0x70EAF4FB),
    accent: Color(0xFF9ED9F5),
    onAccent: Color(0xFF06101A),
    danger: Color(0xFFFF8A8F),
    dangerContainer: Color(0xFF3A1D22),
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
    spoke: Color(0x80EAF4FB),
    clear: Color(0xFF0E2533),
    clearInk: Color(0xFFA8D8E5),
    scrim: Color(0xA6030810),
    wedgeInk: Color(0xFF120F0C),
  );

  static DialPalette of(Brightness b) => b == Brightness.dark ? dark : light;
}
