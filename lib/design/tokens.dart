import 'dart:ui';

import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

// The Day Dial design tokens. The colours mirror the design system's
// docs/design-system/day-dial/project/tokens.json, the rest lib/design/tokens.json;
// test/design_tokens_test.dart holds them in step and test/contrast_test.dart
// checks every colour pair the system lists.

class DialPalette {
  const DialPalette({
    required this.brightness,
    required this.bg,
    required this.surface,
    required this.surface2,
    required this.text,
    required this.muted,
    required this.line,
    required this.outline,
    required this.accent,
    required this.onAccent,
    required this.danger,
    required this.dangerContainer,
    required this.data,
    required this.dataInk,
    required this.dataRim,
    required this.dataGlow,
    required this.spoke,
    required this.clear,
    required this.clearInk,
    required this.scrim,
    required this.wedgeInk,
  });

  final Brightness brightness;
  final Color bg;
  final Color surface;
  final Color surface2;
  final Color text;
  final Color muted;
  final Color line;
  // Edges that identify a control or a state; line is decorative only.
  final Color outline;
  final Color accent;
  final Color onAccent;
  final Color danger;
  final Color dangerContainer;
  // The five habit colours, data1 to data5, and the text colour for each.
  final List<Color> data;
  final List<Color> dataInk;
  // A filled habit mark's inner rim (light) and a bead's glow (dark); each is
  // transparent in the other theme.
  final List<Color> dataRim;
  final List<Color> dataGlow;
  final Color spoke;
  final Color clear;
  final Color clearInk;
  final Color scrim;
  final Color wedgeInk;

  static DialPalette of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static const DialPalette light = DialPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF6F4EF),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFEFECE5),
    text: Color(0xFF1D1C1A),
    muted: Color(0xFF635E56),
    line: Color(0x1A1D1C1A),
    outline: Color(0x8C1D1C1A),
    accent: Color(0xFF1D1C1A),
    onAccent: Color(0xFFF6F4EF),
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
    spoke: Color(0x801D1C1A),
    clear: Color(0xFFE3EFE4),
    clearInk: Color(0xFF276B43),
    scrim: Color(0x331D1C1A),
    wedgeInk: Color(0xFF120F0C),
  );

  static const DialPalette dark = DialPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF151412),
    surface: Color(0xFF1F1D1B),
    surface2: Color(0xFF2A2825),
    text: Color(0xFFF3F0EA),
    muted: Color(0xFFACA79D),
    line: Color(0x1FF3F0EA),
    outline: Color(0x66F3F0EA),
    accent: Color(0xFFF3F0EA),
    onAccent: Color(0xFF1D1C1A),
    danger: Color(0xFFFF8A8F),
    dangerContainer: Color(0xFF3A1D1E),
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
    spoke: Color(0x80F3F0EA),
    clear: Color(0xFF15241B),
    clearInk: Color(0xFF9ED8B0),
    scrim: Color(0xA60A0908),
    wedgeInk: Color(0xFF120F0C),
  );
}

// The bead treatment: an inner rim in the habit's ink at 85% in light, and in
// dark a glow of the habit's own colour at 35%, blurred from the mark's edge as
// the mock-up's drop-shadow(0 0 6px) is (DialPalette.dataRim, dataGlow).
// glowBlur is the CSS blur; the Gaussian's sigma is half of it.
class BeadTreatment {
  const BeadTreatment({
    required this.rimWidth,
    required this.rimAlpha,
    required this.glowRadius,
    required this.glowBlur,
    required this.glowAlpha,
  });

  final double rimWidth;
  final double rimAlpha;
  final double glowRadius;
  final double glowBlur;
  final double glowAlpha;

  static const BeadTreatment light = BeadTreatment(
    rimWidth: 1.25,
    rimAlpha: 0.85,
    glowRadius: 0,
    glowBlur: 0,
    glowAlpha: 0,
  );

  static const BeadTreatment dark = BeadTreatment(
    rimWidth: 0,
    rimAlpha: 0,
    glowRadius: 0,
    glowBlur: 6,
    glowAlpha: 0.35,
  );
}

// The design system's shadow tokens (shadow-card, -sheet, -pop, -logButton).
// Light lifts paper with a soft shadow; dark has none but the pop shadow and
// the Log button's. CSS blur B is a Gaussian of sigma B/2, and Flutter's
// blurRadius r one of sigma 0.57735 r + 0.5, so r = (B/2 - 0.5) / 0.57735.
class DialShadows {
  static double _blur(double css) => (css / 2 - 0.5) / 0.57735;

  static List<BoxShadow> card(Brightness b) => b == Brightness.dark
      ? const <BoxShadow>[]
      : <BoxShadow>[
          BoxShadow(
            color: const Color(0x121D1C1A),
            offset: const Offset(0, 2),
            blurRadius: _blur(8),
          ),
        ];

  // The dial disc's: shadow-card's colour at a 6 px blur.
  static List<BoxShadow> disc(Brightness b) => b == Brightness.dark
      ? const <BoxShadow>[]
      : <BoxShadow>[
          BoxShadow(
            color: const Color(0x121D1C1A),
            offset: const Offset(0, 2),
            blurRadius: _blur(6),
          ),
        ];

  static List<BoxShadow> sheet(Brightness b) => b == Brightness.dark
      ? const <BoxShadow>[]
      : <BoxShadow>[
          BoxShadow(
            color: const Color(0x1A1D1C1A),
            offset: const Offset(0, -6),
            blurRadius: _blur(24),
          ),
        ];

  // A small raised thumb, as on the sign-in segmented control.
  static List<BoxShadow> tiny(Brightness b) => b == Brightness.dark
      ? const <BoxShadow>[]
      : <BoxShadow>[
          BoxShadow(
            color: const Color(0x241D1C1A),
            offset: const Offset(0, 1),
            blurRadius: _blur(3),
          ),
        ];

  static List<BoxShadow> pop(Brightness b) => <BoxShadow>[
    BoxShadow(
      color: b == Brightness.dark
          ? const Color(0x66000000)
          : const Color(0x261D1C1A),
      offset: const Offset(0, 10),
      blurRadius: _blur(30),
    ),
  ];

  // The time dial's knob: the mock-up's 0 2 4 black at 30%, in both themes.
  static List<BoxShadow> knob(Brightness b) => <BoxShadow>[
    BoxShadow(
      color: const Color(0x4D000000),
      offset: const Offset(0, 2),
      blurRadius: _blur(4),
    ),
  ];

  // The Log button's drop, in accent at 60%; its 6 pt halo is a border.
  static List<BoxShadow> logButton(Color accent) => <BoxShadow>[
    BoxShadow(
      color: accent.withValues(alpha: 0.6),
      offset: const Offset(0, 8),
      blurRadius: _blur(20),
      spreadRadius: -6,
    ),
  ];
}

class DialFonts {
  // The design system's own faces, bundled with the app.
  static const String paperDisplay = 'Red Hat Display';
  static const String paperText = 'Red Hat Text';
  static const String paperMono = 'Red Hat Mono';

  // The faces in use. A theme's skin may put its own in place of any of the
  // three (use, or within while one theme's styles are being built), and
  // then every style of the type scale, and every style written with these
  // names, is set in them. Under Paper they are the design system's own and
  // faced returns the very style it was given.
  static String get display => _display ?? paperDisplay;
  static String get text => _text ?? paperText;
  static String get mono => _mono ?? paperMono;

  static String? _display;
  static String? _text;
  static String? _mono;
  // The heaviest cut a face put in place has. Asked for a weight past a
  // variable font's range, iOS draws boxes for the letters.
  static FontWeight _heaviest = FontWeight.w900;

  /// [weight], or the heaviest the faces in use have if that is lighter.
  static FontWeight weight(FontWeight weight) =>
      weight.value > _heaviest.value ? _heaviest : weight;
  static final Map<TextStyle, TextStyle> _faced = <TextStyle, TextStyle>{};

  /// Puts these faces in place of the design system's; null keeps its own.
  /// True if anything changed, when whatever is on screen needs rebuilding.
  static bool use({
    String? text,
    String? display,
    String? mono,
    FontWeight heaviest = FontWeight.w900,
  }) {
    if (text == _text &&
        display == _display &&
        mono == _mono &&
        heaviest == _heaviest) {
      return false;
    }
    _text = text;
    _display = display;
    _mono = mono;
    _heaviest = heaviest;
    _faced.clear();
    return true;
  }

  /// Runs [build] with these faces in use and puts back what was.
  static T within<T>({
    String? text,
    String? display,
    String? mono,
    FontWeight heaviest = FontWeight.w900,
    required T Function() build,
  }) {
    final (String? t, String? d, String? m) = (_text, _display, _mono);
    final FontWeight h = _heaviest;
    use(text: text, display: display, mono: mono, heaviest: heaviest);
    try {
      return build();
    } finally {
      use(text: t, display: d, mono: m, heaviest: h);
    }
  }

  /// [style], written in the design system's faces, in the faces in use.
  static TextStyle faced(TextStyle style) {
    final String? family = switch (style.fontFamily) {
      paperText => _text,
      paperDisplay => _display,
      paperMono => _mono,
      _ => null,
    };
    if (family == null) return style;
    return _faced[style] ??= style.copyWith(
      fontFamily: family,
      fontWeight: style.fontWeight == null ? null : weight(style.fontWeight!),
    );
  }

  static const List<FontFeature> tabular = <FontFeature>[
    FontFeature.tabularFigures(),
  ];
}

// The type scale. Styles carry no colour, so they take the ambient one.
class DialTypeScale {
  static TextStyle _style(
    String family,
    FontWeight weight,
    double size,
    double line, {
    double tracking = 0,
  }) => TextStyle(
    fontFamily: family,
    fontWeight: weight,
    fontSize: size,
    height: line / size,
    letterSpacing: tracking,
    fontFeatures: DialFonts.tabular,
  );

  static TextStyle get displayXL => DialFonts.faced(_displayXL);
  static final TextStyle _displayXL = _style(
    DialFonts.paperDisplay,
    FontWeight.w900,
    34,
    40,
    tracking: -0.5,
  );
  static TextStyle get displayL => DialFonts.faced(_displayL);
  static final TextStyle _displayL = _style(
    DialFonts.paperDisplay,
    FontWeight.w900,
    26,
    32,
    tracking: -0.3,
  );
  static TextStyle get displayM => DialFonts.faced(_displayM);
  static final TextStyle _displayM = _style(
    DialFonts.paperDisplay,
    FontWeight.w700,
    17,
    22,
  );
  static TextStyle get dialNumeral => DialFonts.faced(_dialNumeral);
  static final TextStyle _dialNumeral = _style(
    DialFonts.paperDisplay,
    FontWeight.w700,
    12,
    12,
    tracking: 0.6,
  );
  static TextStyle get bodyL => DialFonts.faced(_bodyL);
  static final TextStyle _bodyL = _style(
    DialFonts.paperText,
    FontWeight.w500,
    16,
    22,
  );
  static TextStyle get body => DialFonts.faced(_body);
  static final TextStyle _body = _style(
    DialFonts.paperText,
    FontWeight.w400,
    15,
    21,
  );
  static TextStyle get bodyS => DialFonts.faced(_bodyS);
  static final TextStyle _bodyS = _style(
    DialFonts.paperText,
    FontWeight.w400,
    13,
    18,
  );
  static TextStyle get label => DialFonts.faced(_label);
  static final TextStyle _label = _style(
    DialFonts.paperText,
    FontWeight.w600,
    15,
    20,
  );
  static TextStyle get monoXL => DialFonts.faced(_monoXL);
  static final TextStyle _monoXL = _style(
    DialFonts.paperMono,
    FontWeight.w500,
    40,
    44,
  );
  static TextStyle get monoL => DialFonts.faced(_monoL);
  static final TextStyle _monoL = _style(
    DialFonts.paperMono,
    FontWeight.w500,
    22,
    26,
  );
  static TextStyle get monoM => DialFonts.faced(_monoM);
  static final TextStyle _monoM = _style(
    DialFonts.paperMono,
    FontWeight.w500,
    15,
    20,
  );
  static TextStyle get monoS => DialFonts.faced(_monoS);
  static final TextStyle _monoS = _style(
    DialFonts.paperMono,
    FontWeight.w500,
    10,
    12,
  );
  static TextStyle get dialTime => DialFonts.faced(_dialTime);
  static final TextStyle _dialTime = _style(
    DialFonts.paperMono,
    FontWeight.w500,
    11,
    11,
  );
}

class DialSpace {
  static const double xxs = 4;
  static const double xs = 8;
  static const double s = 12;
  static const double m = 16;
  static const double l = 20;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 40;
  static const double gutter = 20;
}

class DialRadius {
  static const double card = 24;
  static const double sheet = 32;
  static const double tile = 18;
  static const double pill = 999;
  static const double input = 999;
  static const double iconTile = 22;
}

class DialSize {
  static const double logButton = 54;
  static const double circleButton = 40;
  static const double pillHeight = 52;
  static const double chipHeight = 34;
  static const double tallyRow = 38;
  static const double tallyPlus = 32;
  static const double minTapTarget = 44;
  static const double dialDiameter = 320;
}

class DialMotion {
  static const Duration beadTravel = Duration(milliseconds: 520);
  static const Duration landingRipple = Duration(milliseconds: 300);
  static const Duration tallyRoll = Duration(milliseconds: 300);
  static const Duration dayContract = Duration(milliseconds: 200);
  static const Duration daySweep = Duration(milliseconds: 600);
  static const Duration cleanDayGlow = Duration(milliseconds: 600);
  static const Duration fadeThrough = Duration(milliseconds: 320);
  static const Duration placeSwitch = Duration(milliseconds: 240);
  static const Duration containerTransform = Duration(milliseconds: 450);
  static const Duration chartMorph = Duration(milliseconds: 450);
  static const Duration pendingFill = Duration(milliseconds: 240);
  static const Duration pendingRotation = Duration(milliseconds: 2000);
  static const Duration bannerDrop = Duration(milliseconds: 260);
  static const Duration fanStagger = Duration(milliseconds: 30);
  static const Duration fanClose = Duration(milliseconds: 160);
  static const Duration holdForAmount = Duration(milliseconds: 400);
  static const Duration undoWindow = Duration(milliseconds: 8000);
  static const Duration reducedFade = Duration(milliseconds: 150);

  static const Curve travel = Curves.easeInOutCubic;
  static const Curve exit = Curves.easeInCubic;
  static const Curve enter = Curves.easeOutCubic;
  static const SpringDescription landing = SpringDescription(
    mass: 1,
    stiffness: 220,
    damping: 22,
  );
}

// Train's own colours (tokens.json, "train"): five hues laid from cool to hot,
// none of them a habit colour. test/design_tokens_test.dart holds them to
// tokens.json and to their contrast floors.
class TrainHue {
  const TrainHue({required this.fill, required this.ink, required this.wash});

  // Fills shapes and draws marks: 3:1 on bg and surface; TrainPalette.onFill
  // reads on it at 4.5:1.
  final Color fill;
  // The hue as text: 4.5:1 on bg, surface, surface2 and wash.
  final Color ink;
  // A soft ground in this hue. On it, draw in ink.
  final Color wash;

  static TrainHue lerp(TrainHue a, TrainHue b, double t) => TrainHue(
    fill: Color.lerp(a.fill, b.fill, t)!,
    ink: Color.lerp(a.ink, b.ink, t)!,
    wash: Color.lerp(a.wash, b.wash, t)!,
  );
}

class TrainPalette {
  const TrainPalette({
    required this.dusk,
    required this.tide,
    required this.leaf,
    required this.sun,
    required this.flare,
    required this.onFill,
  });

  final TrainHue dusk;
  final TrainHue tide;
  final TrainHue leaf;
  final TrainHue sun;
  final TrainHue flare;
  // Text and glyphs on any hue's fill.
  final Color onFill;

  // Cool to hot: heart-rate zones 1 to 5.
  List<TrainHue> get hues => <TrainHue>[dusk, tide, leaf, sun, flare];

  static TrainPalette of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static const TrainPalette light = TrainPalette(
    dusk: TrainHue(
      fill: Color(0xFF7B74F0),
      ink: Color(0xFF4A40C8),
      wash: Color(0xFFE9E7FB),
    ),
    tide: TrainHue(
      fill: Color(0xFF01968C),
      ink: Color(0xFF00675F),
      wash: Color(0xFFD8F0EC),
    ),
    leaf: TrainHue(
      fill: Color(0xFF1C9B46),
      ink: Color(0xFF1A6E33),
      wash: Color(0xFFDDF1DF),
    ),
    sun: TrainHue(
      fill: Color(0xFFB58000),
      ink: Color(0xFF7C5800),
      wash: Color(0xFFF8EBC6),
    ),
    flare: TrainHue(
      fill: Color(0xFFEF3E9A),
      ink: Color(0xFFB3156A),
      wash: Color(0xFFFCE1EE),
    ),
    onFill: Color(0xFF1D1C1A),
  );

  static const TrainPalette dark = TrainPalette(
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
      fill: Color(0xFFFF62B4),
      ink: Color(0xFFFF7ABF),
      wash: Color(0xFF3D1A2C),
    ),
    onFill: Color(0xFF151412),
  );
}

// Train's numerals and eyebrow. Like DialTypeScale, they carry no colour.
// A numeral is Display Black with tabular figures: it holds its width as it
// changes. Numbers in rows, captions and axes stay in Mono.
class TrainTypeScale {
  static TextStyle _style(
    String family,
    FontWeight weight,
    double size,
    double line,
    double tracking,
  ) => TextStyle(
    fontFamily: family,
    fontWeight: weight,
    fontSize: size,
    height: line / size,
    letterSpacing: tracking,
    fontFeatures: DialFonts.tabular,
  );

  static TextStyle get numeralXL => DialFonts.faced(_numeralXL);
  static final TextStyle _numeralXL = _style(
    DialFonts.paperDisplay,
    FontWeight.w900,
    88,
    88,
    -2,
  );
  static TextStyle get numeralL => DialFonts.faced(_numeralL);
  static final TextStyle _numeralL = _style(
    DialFonts.paperDisplay,
    FontWeight.w900,
    52,
    56,
    -1,
  );
  static TextStyle get numeralM => DialFonts.faced(_numeralM);
  static final TextStyle _numeralM = _style(
    DialFonts.paperDisplay,
    FontWeight.w900,
    30,
    34,
    -0.5,
  );
  static TextStyle get eyebrow => DialFonts.faced(_eyebrow);
  static final TextStyle _eyebrow = _style(
    DialFonts.paperText,
    FontWeight.w700,
    12,
    16,
    0.8,
  );

  // Numerals follow the text size this far and then hold.
  static const double numeralMaxScale = 1.3;
  static const double titleMaxScale = 1.5;
}

class TrainMotion {
  static const Duration press = Duration(milliseconds: 110);
  static const Duration chipSelect = Duration(milliseconds: 160);
  static const Duration stepperSnap = Duration(milliseconds: 200);
  static const Duration inboxResolve = Duration(milliseconds: 260);
  static const Duration stepChange = Duration(milliseconds: 420);
  static const Duration setDone = Duration(milliseconds: 480);
  static const Duration targetReached = Duration(milliseconds: 700);
  static const Duration lastThree = Duration(milliseconds: 1000);
  static const Duration restBreath = Duration(milliseconds: 5000);
  static const Duration liveDot = Duration(milliseconds: 1400);
  static const Duration countUp = Duration(milliseconds: 900);
  static const Duration graphDraw = Duration(milliseconds: 700);
  static const Duration complete = Duration(milliseconds: 1600);
}
