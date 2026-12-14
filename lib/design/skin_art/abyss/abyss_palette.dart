import 'dart:ui';

import 'package:tracker/design/tokens.dart';

// Abyss is dark only: the deep sea at night. The habit colours keep the dark
// palette's hues (design.md); their glow is stronger, as a bead here is a
// living light.
abstract final class AbyssPalette {
  // Train's hues, with its hot pink (work, start, the coach) turned to a
  // softer orchid: magenta is the deep's occasional light, not its main one.
  static const TrainPalette train = TrainPalette(
    dusk: TrainHue(
      fill: Color(0xFF9D97FF),
      ink: Color(0xFFABA6FF),
      wash: Color(0xFF242245),
    ),
    tide: TrainHue(
      fill: Color(0xFF2CCFC0),
      ink: Color(0xFF2CCFC0),
      wash: Color(0xFF10302D),
    ),
    leaf: TrainHue(
      fill: Color(0xFF4FD675),
      ink: Color(0xFF4FD675),
      wash: Color(0xFF15301D),
    ),
    sun: TrainHue(
      fill: Color(0xFFFFD23F),
      ink: Color(0xFFFFD23F),
      wash: Color(0xFF33290A),
    ),
    flare: TrainHue(
      fill: Color(0xFFD9619F),
      ink: Color(0xFFF08CC4),
      wash: Color(0xFF2E1426),
    ),
    onFill: Color(0xFF151412),
  );

  static const DialPalette dark = DialPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF030B16),
    surface: Color(0xFF071725),
    surface2: Color(0xFF0C2232),
    text: Color(0xFFE6F7F8),
    muted: Color(0xFF93B6BF),
    line: Color(0x1F9FE9EE),
    outline: Color(0x7A9FE9EE),
    accent: Color(0xFF5CF2E0),
    onAccent: Color(0xFF02121A),
    danger: Color(0xFFFF8FB0),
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
      Color(0xFF5FA2FF),
    ],
    dataRim: <Color>[
      Color(0x00FFB347),
      Color(0x00FF7A59),
      Color(0x00E95963),
      Color(0x00A973E9),
      Color(0x004D96FF),
    ],
    dataGlow: <Color>[
      Color(0x73FFB347),
      Color(0x73FF7A59),
      Color(0x73E95963),
      Color(0x73A973E9),
      Color(0x734D96FF),
    ],
    spoke: Color(0x80E6F7F8),
    clear: Color(0xFF0A2630),
    clearInk: Color(0xFF8FE6EE),
    scrim: Color(0xB3010509),
    wedgeInk: Color(0xFF120F0C),
  );

  // The water column, top to bottom: lit teal under the surface far above,
  // through navy, to near black.
  static const Color deepTop = Color(0xFF07303D);
  static const Color deepUpper = Color(0xFF051D2C);
  static const Color deepMid = Color(0xFF03101E);
  static const Color deepFloor = Color(0xFF01050C);

  // Living light.
  static const Color glow = Color(0xFF5CF6E6);
  static const Color glowPale = Color(0xFFC4FFF7);
  static const Color teal = Color(0xFF18BFB2);
  static const Color tealDeep = Color(0xFF0A5D66);
  static const Color magenta = Color(0xFFFF4FD8);
  static const Color violet = Color(0xFF8E7BFF);
  static const Color snow = Color(0xFFA8C3CC);

  // Glass: cards, sheets and the place bar.
  static const Color glassTop = Color(0xC70D2C3B);
  static const Color glassBottom = Color(0xD9061523);
  static const Color glassEdge = Color(0x339FF7EE);

  // A filled button's body, lit from inside, and its label.
  static const Color bodyTop = Color(0xFF0B4B57);
  static const Color bodyBottom = Color(0xFF062F3B);
  static const Color onBody = Color(0xFFF0FFFD);
  static const Color disabledBody = Color(0xFF0A1C28);
  static const Color disabledInk = Color(0xFF557079);
}
