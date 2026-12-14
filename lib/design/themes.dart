import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/themes/abyss.dart';
import 'package:tracker/design/skins/themes/bloom.dart';
import 'package:tracker/design/skins/themes/blueprint.dart';
import 'package:tracker/design/skins/themes/deepfreeze.dart';
import 'package:tracker/design/skins/themes/lava.dart';
import 'package:tracker/design/skins/themes/midwinter.dart';
import 'package:tracker/design/skins/themes/neon.dart';
import 'package:tracker/design/skins/themes/terminal.dart';
import 'package:tracker/design/tokens.dart';

// The themes a person can pick in Settings › Appearance. A theme is a
// palette for each brightness it offers and a skin (lib/design/skins/): its
// custom chrome, particles, backdrop and moments. Paper and Ink have no
// skin. Every theme but those two lives whole in its own file under
// lib/design/skins/themes/. test/contrast_test.dart checks every listed pair
// on every palette. The habit colours keep their hue in every theme: a habit
// is the same colour whichever theme is on.
@immutable
class PenchantTheme {
  const PenchantTheme({
    required this.id,
    required this.name,
    required this.blurb,
    this.light,
    this.dark,
    this.trainLight = TrainPalette.light,
    this.trainDark = TrainPalette.dark,
    this.skin = Skin.none,
  }) : assert(light != null || dark != null);

  // Stored on the device; never rename one.
  final String id;
  final String name;
  final String blurb;
  // Null where the theme does not offer that brightness.
  final DialPalette? light;
  final DialPalette? dark;
  final TrainPalette trainLight;
  final TrainPalette trainDark;
  final Skin skin;

  /// The brightnesses the theme offers: both, or the one it is made for.
  List<Brightness> get brightnesses => <Brightness>[
    if (light != null) Brightness.light,
    if (dark != null) Brightness.dark,
  ];

  /// The brightness shown when [wanted] is asked for.
  Brightness resolve(Brightness wanted) =>
      (wanted == Brightness.dark ? dark : light) != null
      ? wanted
      : brightnesses.single;

  DialPalette palette(Brightness b) =>
      (resolve(b) == Brightness.dark ? dark : light)!;
  TrainPalette train(Brightness b) =>
      resolve(b) == Brightness.dark ? trainDark : trainLight;

  static const PenchantTheme paper = PenchantTheme(
    id: 'paper',
    name: 'Paper',
    blurb: 'Ink on warm paper.',
    light: DialPalette.light,
    dark: DialPalette.dark,
  );

  static const PenchantTheme ink = PenchantTheme(
    id: 'ink',
    name: 'Ink',
    blurb: 'True black at night, cool white by day.',
    light: inkLight,
    dark: inkDark,
  );

  static PenchantTheme get midwinter => midwinterTheme;

  static final List<PenchantTheme> all = <PenchantTheme>[
    paper,
    midwinterTheme,
    terminalTheme,
    deepfreezeTheme,
    lavaTheme,
    abyssTheme,
    neonTheme,
    bloomTheme,
    blueprintTheme,
    ink,
  ];

  // An id this build does not know (a later build's theme) is Paper.
  static PenchantTheme byId(String? id) =>
      all.firstWhere((PenchantTheme t) => t.id == id, orElse: () => paper);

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

/// A palette from the colours that make a theme its own. The lines, edges
/// and spokes are the text colour at Paper's strengths, and the habit
/// colours are Paper's for that brightness, so a habit keeps its hue.
DialPalette themePalette({
  required Brightness brightness,
  required Color bg,
  required Color surface,
  required Color surface2,
  required Color text,
  required Color muted,
  required Color accent,
  required Color onAccent,
  required Color clear,
  required Color clearInk,
  Color? danger,
  Color? dangerContainer,
  Color? scrim,
  // The edge that identifies a control: 3:1 on every ground.
  double outlineAlpha = 0,
}) {
  final bool isDark = brightness == Brightness.dark;
  final DialPalette paper = isDark ? DialPalette.dark : DialPalette.light;
  return DialPalette(
    brightness: brightness,
    bg: bg,
    surface: surface,
    surface2: surface2,
    text: text,
    muted: muted,
    line: text.withValues(alpha: isDark ? 0.12 : 0.10),
    outline: text.withValues(
      alpha: outlineAlpha > 0 ? outlineAlpha : (isDark ? 0.44 : 0.62),
    ),
    accent: accent,
    onAccent: onAccent,
    danger: danger ?? paper.danger,
    dangerContainer: dangerContainer ?? paper.dangerContainer,
    data: paper.data,
    dataInk: paper.dataInk,
    dataRim: paper.dataRim,
    dataGlow: paper.dataGlow,
    spoke: text.withValues(alpha: isDark ? 0.5 : 0.58),
    clear: clear,
    clearInk: clearInk,
    scrim: scrim ?? bg.withValues(alpha: isDark ? 0.7 : 0.25),
    wedgeInk: paper.wedgeInk,
  );
}
