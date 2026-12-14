import 'dart:ui' show lerpDouble;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';

// The themes a person can pick in Settings › Appearance, each a light and a
// dark palette. lib/design/tokens.json ("themes") holds every palette but
// Paper's, which is the design system's own; test/design_tokens_test.dart
// holds them in step, and test/contrast_test.dart checks every listed pair on
// every theme in both brightnesses. The habit colours keep their hue in every
// theme: a habit is the same colour whichever theme is on.
@immutable
class PenchantTheme {
  const PenchantTheme({
    required this.id,
    required this.name,
    required this.blurb,
    required this.light,
    required this.dark,
    this.trainLight = TrainPalette.light,
    this.trainDark = TrainPalette.dark,
    this.snow = 0,
  });

  // Stored on the device; never rename one.
  final String id;
  final String name;
  final String blurb;
  final DialPalette light;
  final DialPalette dark;
  final TrainPalette trainLight;
  final TrainPalette trainDark;
  // How much snow falls behind Today, 0 to 1.
  final double snow;

  DialPalette palette(Brightness b) => b == Brightness.dark ? dark : light;
  TrainPalette train(Brightness b) =>
      b == Brightness.dark ? trainDark : trainLight;

  static const PenchantTheme paper = PenchantTheme(
    id: 'paper',
    name: 'Paper',
    blurb: 'Ink on warm paper.',
    light: DialPalette.light,
    dark: DialPalette.dark,
  );

  static const PenchantTheme midwinter = PenchantTheme(
    id: 'midwinter',
    name: 'Midwinter',
    blurb: 'Pine, frost and gold, with snow behind Today.',
    light: midwinterLight,
    dark: midwinterDark,
    snow: 1,
  );

  static const PenchantTheme ink = PenchantTheme(
    id: 'ink',
    name: 'Ink',
    blurb: 'True black at night, cool white by day.',
    light: inkLight,
    dark: inkDark,
  );

  static const List<PenchantTheme> all = <PenchantTheme>[paper, midwinter, ink];

  // An id this build does not know (a later build's theme) is Paper.
  static PenchantTheme byId(String? id) =>
      all.firstWhere((PenchantTheme t) => t.id == id, orElse: () => paper);

  static const DialPalette midwinterLight = DialPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF1F5F3),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFE7EEEA),
    text: Color(0xFF0F2A21),
    muted: Color(0xFF4C5F56),
    line: Color(0x1A0F2A21),
    outline: Color(0x8C0F2A21),
    accent: Color(0xFF16402F),
    onAccent: Color(0xFFF1F5F3),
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
    spoke: Color(0x800F2A21),
    clear: Color(0xFFE0EDF2),
    clearInk: Color(0xFF1D5871),
    scrim: Color(0x330F2A21),
    wedgeInk: Color(0xFF120F0C),
  );

  static const DialPalette midwinterDark = DialPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF0A1612),
    surface: Color(0xFF0D1B16),
    surface2: Color(0xFF182B25),
    text: Color(0xFFEEF3EF),
    muted: Color(0xFFA3B5AC),
    line: Color(0x1FEEF3EF),
    outline: Color(0x70EEF3EF),
    accent: Color(0xFFE9D49C),
    onAccent: Color(0xFF0A1612),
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
    spoke: Color(0x80EEF3EF),
    clear: Color(0xFF11272D),
    clearInk: Color(0xFFA8D8E5),
    scrim: Color(0xA6050C0A),
    wedgeInk: Color(0xFF120F0C),
  );

  static const DialPalette inkLight = DialPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF4F4F5),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEAEAEC),
    text: Color(0xFF111113),
    muted: Color(0xFF5C5C63),
    line: Color(0x1A111113),
    outline: Color(0x8C111113),
    accent: Color(0xFF111113),
    onAccent: Color(0xFFFFFFFF),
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
    spoke: Color(0x80111113),
    clear: Color(0xFFE3EFE4),
    clearInk: Color(0xFF276B43),
    scrim: Color(0x33111113),
    wedgeInk: Color(0xFF120F0C),
  );

  static const DialPalette inkDark = DialPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF000000),
    surface: Color(0xFF121214),
    surface2: Color(0xFF1E1E21),
    text: Color(0xFFF4F4F5),
    muted: Color(0xFFA5A5AC),
    line: Color(0x1FF4F4F5),
    outline: Color(0x66F4F4F5),
    accent: Color(0xFFF4F4F5),
    onAccent: Color(0xFF000000),
    danger: Color(0xFFFF8A8F),
    dangerContainer: Color(0xFF3A1A1C),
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
    spoke: Color(0x80F4F4F5),
    clear: Color(0xFF0E1F14),
    clearInk: Color(0xFF9ED8B0),
    scrim: Color(0xB3000000),
    wedgeInk: Color(0xFF120F0C),
  );
}

// What a theme adds beyond colour: the snow behind Today, as a flake's core
// and the soft halo round it. It lerps with the rest of the theme, so the
// snow fades in and out as one theme cross-fades into another.
@immutable
class ThemeDecor extends ThemeExtension<ThemeDecor> {
  const ThemeDecor({
    required this.snow,
    required this.flake,
    required this.halo,
  });

  factory ThemeDecor.forTheme(PenchantTheme theme, Brightness brightness) {
    final DialPalette p = theme.palette(brightness);
    // Snow on a dark ground; on a light one a white flake needs a frost
    // halo to show at all.
    return brightness == Brightness.dark
        ? ThemeDecor(
            snow: theme.snow,
            flake: p.text.withValues(alpha: 0.62),
            halo: p.text.withValues(alpha: 0.14),
          )
        : ThemeDecor(
            snow: theme.snow,
            flake: p.surface.withValues(alpha: 0.95),
            halo: p.clearInk.withValues(alpha: 0.30),
          );
  }

  static const ThemeDecor none = ThemeDecor(
    snow: 0,
    flake: Color(0x00000000),
    halo: Color(0x00000000),
  );

  static ThemeDecor of(BuildContext context) =>
      Theme.of(context).extension<ThemeDecor>() ?? none;

  final double snow;
  final Color flake;
  final Color halo;

  @override
  ThemeDecor copyWith({double? snow, Color? flake, Color? halo}) => ThemeDecor(
    snow: snow ?? this.snow,
    flake: flake ?? this.flake,
    halo: halo ?? this.halo,
  );

  @override
  ThemeDecor lerp(ThemeDecor? other, double t) {
    if (other == null) return this;
    return ThemeDecor(
      snow: lerpDouble(snow, other.snow, t)!,
      flake: Color.lerp(flake, other.flake, t)!,
      halo: Color.lerp(halo, other.halo, t)!,
    );
  }
}
