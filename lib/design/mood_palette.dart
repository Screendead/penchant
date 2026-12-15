import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/mood/vocabulary.dart';
import 'package:tracker/mood/vocabulary_types.dart';

// The mood families' colours. Each family has one hue and a soft chroma, set
// in OKLCH from the round 32 prototype's tints (docs/pitch/round-32/
// proto-e.html), well away from the five habit hues, which mean habits only.
// Each theme's colours are worked out from its own palette: only lightness
// moves (and chroma, where sRGB cannot hold it), until every floor below is
// met, so a new theme needs nothing here. test/mood/mood_palette_test.dart
// holds every theme in every brightness it offers to the floors and to a
// distance from every habit colour.

/// One family's colours in one palette.
@immutable
class MoodHue {
  const MoodHue({required this.fill, required this.ink, required this.wash});

  /// Dots, marks and the touched band: 3:1 on bg, surface and surface2.
  final Color fill;

  /// The family as text: 4.5:1 on bg, surface, surface2 and [wash].
  final Color ink;

  /// The wedge's resting ground. The palette's text reads on it at 4.5:1.
  final Color wash;

  static MoodHue lerp(MoodHue a, MoodHue b, double t) => MoodHue(
    fill: Color.lerp(a.fill, b.fill, t)!,
    ink: Color.lerp(a.ink, b.ink, t)!,
    wash: Color.lerp(a.wash, b.wash, t)!,
  );
}

/// Hue in degrees and chroma, in OKLCH.
typedef _Identity = ({double hue, double chroma});

// From the prototype's dot colours (surprise #74AEA4, joy #C7B552, love
// #C98B9A, flat #A8A091, sadness #8597AC, fear #90A473, anger #C48D70).
// Joy moved 5 degrees toward green and anger from 49 to 30 degrees, softer,
// to keep their darker inks off the amber habit's; love from 3 to 350
// degrees, to keep its wash apart from anger's.
const Map<String, _Identity> _identities = <String, _Identity>{
  'surprise': (hue: 182, chroma: 0.062),
  'joy': (hue: 104, chroma: 0.121),
  'love': (hue: 350, chroma: 0.078),
  'flat': (hue: 83, chroma: 0.023),
  'sadness': (hue: 252, chroma: 0.037),
  'fear': (hue: 126, chroma: 0.072),
  'anger': (hue: 30, chroma: 0.062),
};

const double moodFillFloor = 3;
const double moodTextFloor = 4.5;

/// The colours of every family in [palette].
Map<String, MoodHue> moodHuesFor(DialPalette palette) => <String, MoodHue>{
  for (final MoodFamilyDef f in moodFamilies)
    f.id: _derive(_identities[f.id]!, palette),
};

@immutable
class MoodColors extends ThemeExtension<MoodColors> {
  const MoodColors(this.hues, {required this.fallback});

  factory MoodColors.fromPalette(DialPalette palette) => MoodColors(
    moodHuesFor(palette),
    fallback: MoodHue(
      fill: palette.muted,
      ink: palette.muted,
      wash: palette.surface2,
    ),
  );

  static final MoodColors light = MoodColors.fromPalette(DialPalette.light);
  static final MoodColors dark = MoodColors.fromPalette(DialPalette.dark);

  // A theme built elsewhere (a test's bare ThemeData) has no extension; it
  // gets Paper's colours for its brightness.
  static MoodColors of(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return theme.extension<MoodColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  final Map<String, MoodHue> hues;

  /// For a family this build does not know: the palette's quiet colours.
  final MoodHue fallback;

  MoodHue family(String id) => hues[id] ?? fallback;

  @override
  MoodColors copyWith({Map<String, MoodHue>? hues, MoodHue? fallback}) =>
      MoodColors(hues ?? this.hues, fallback: fallback ?? this.fallback);

  @override
  MoodColors lerp(MoodColors? other, double t) {
    if (other == null) return this;
    return MoodColors(<String, MoodHue>{
      for (final MapEntry<String, MoodHue> e in hues.entries)
        e.key: MoodHue.lerp(e.value, other.family(e.key), t),
    }, fallback: MoodHue.lerp(fallback, other.fallback, t));
  }
}

/// WCAG 2.2 contrast of two opaque colours.
double moodContrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

Color _opaqueOver(Color c, Color ground) =>
    c.a >= 1 ? c : Color.alphaBlend(c, ground);

MoodHue _derive(_Identity id, DialPalette p) {
  final Color bg = _opaqueOver(p.bg, const Color(0xFF000000));
  final List<Color> grounds = <Color>[
    bg,
    _opaqueOver(p.surface, bg),
    _opaqueOver(p.surface2, bg),
  ];
  final Color text = _opaqueOver(p.text, grounds[1]);
  final bool light = bg.computeLuminance() > 0.18;
  // Lighter grounds take darker marks, and the other way round.
  final double step = light ? -0.005 : 0.005;

  Color walk(double from, double chroma, bool Function(Color) ok) {
    Color c = _oklch(from, chroma, id.hue);
    for (double l = from; l >= 0 && l <= 1; l += step) {
      c = _oklch(l, chroma, id.hue);
      if (ok(c)) return c;
    }
    return c;
  }

  bool clears(Color c, Iterable<Color> on, double floor) =>
      on.every((Color g) => moodContrast(c, g) >= floor);

  // The wash: the hue barely lit, then moved toward the ground until the
  // text reads on it.
  Color wash = _oklch(light ? 0.93 : 0.30, id.chroma * 0.5, id.hue);
  for (int i = 0; i < 200 && moodContrast(text, wash) < moodTextFloor; i++) {
    final _Lch w = _toOklch(wash);
    wash = _oklch(w.l + (light ? 0.005 : -0.005), w.c, id.hue);
  }
  final Color fill = walk(
    light ? 0.75 : 0.55,
    id.chroma * 1.4,
    (Color c) => clears(c, grounds, moodFillFloor),
  );
  final Color ink = walk(
    _toOklch(fill).l,
    id.chroma * 1.4,
    (Color c) => clears(c, <Color>[...grounds, wash], moodTextFloor),
  );
  return MoodHue(fill: fill, ink: ink, wash: wash);
}

// OKLab (Björn Ottosson, 2020), sRGB with a D65 white.

typedef _Lch = ({double l, double c, double h});

double _toLinear(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

double _toGamma(double c) => c <= 0.0031308
    ? 12.92 * c
    : 1.055 * math.pow(c, 1 / 2.4).toDouble() - 0.055;

/// [c] in OKLab: lightness, a, b.
List<double> moodOklab(Color c) {
  final double r = _toLinear(c.r);
  final double g = _toLinear(c.g);
  final double b = _toLinear(c.b);
  final double l = _cbrt(
    0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b,
  );
  final double m = _cbrt(
    0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b,
  );
  final double s = _cbrt(
    0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b,
  );
  return <double>[
    0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
    1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
    0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s,
  ];
}

double _cbrt(double v) =>
    v < 0 ? -math.pow(-v, 1 / 3).toDouble() : math.pow(v, 1 / 3).toDouble();

_Lch _toOklch(Color c) {
  final List<double> lab = moodOklab(c);
  return (
    l: lab[0],
    c: math.sqrt(lab[1] * lab[1] + lab[2] * lab[2]),
    h: math.atan2(lab[2], lab[1]) * 180 / math.pi,
  );
}

List<double>? _linearOf(double l, double c, double hue) {
  final double a = c * math.cos(hue * math.pi / 180);
  final double b = c * math.sin(hue * math.pi / 180);
  final double l_ = l + 0.3963377774 * a + 0.2158037573 * b;
  final double m_ = l - 0.1055613458 * a - 0.0638541728 * b;
  final double s_ = l - 0.0894841775 * a - 1.2914855480 * b;
  final double lc = l_ * l_ * l_;
  final double mc = m_ * m_ * m_;
  final double sc = s_ * s_ * s_;
  final List<double> rgb = <double>[
    4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc,
    -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc,
    -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc,
  ];
  const double eps = 1e-4;
  return rgb.every((double v) => v >= -eps && v <= 1 + eps) ? rgb : null;
}

// The colour at that lightness and hue, with chroma lowered until sRGB holds
// it.
Color _oklch(double l, double c, double hue) {
  final double lightness = l.clamp(0, 1).toDouble();
  for (double chroma = c; chroma > 0; chroma -= 0.002) {
    final List<double>? rgb = _linearOf(lightness, chroma, hue);
    if (rgb != null) return _rgb(rgb);
  }
  return _rgb(_linearOf(lightness, 0, hue)!);
}

Color _rgb(List<double> linear) {
  int channel(double v) =>
      (_toGamma(v.clamp(0, 1).toDouble()) * 255).round().clamp(0, 255);
  return Color.fromARGB(
    255,
    channel(linear[0]),
    channel(linear[1]),
    channel(linear[2]),
  );
}
