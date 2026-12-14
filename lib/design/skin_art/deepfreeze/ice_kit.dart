import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:tracker/design/tokens.dart';

// Deterministic randomness: every piece of Deep Freeze is a pure function of
// its seed, so a still can show any moment and nothing draws from Random()
// while painting.
class IceRng {
  IceRng(int seed) : _s = _mix(seed);

  int _s;

  static int _mix(int seed) {
    int x = (seed * 0x9E3779B1 + 0x7F4A7C15) & 0xFFFFFFFF;
    x ^= x >> 16;
    x = (x * 0x85EBCA6B) & 0xFFFFFFFF;
    x ^= x >> 13;
    return x == 0 ? 0x1234567 : x;
  }

  // xorshift32, 0 inclusive to 1 exclusive.
  double next() {
    int x = _s;
    x ^= (x << 13) & 0xFFFFFFFF;
    x ^= x >> 17;
    x ^= (x << 5) & 0xFFFFFFFF;
    _s = x;
    return x / 4294967296.0;
  }

  double range(double a, double b) => a + (b - a) * next();
  double signed() => next() * 2 - 1;
  bool chance(double p) => next() < p;
}

// A stable 0..1 value for a pair of ints.
double iceHash(int a, int b) {
  int x = (a * 0x27D4EB2D) ^ (b * 0x165667B1) ^ 0x5BD1E995;
  x &= 0xFFFFFFFF;
  x ^= x >> 15;
  x = (x * 0x2C1B3C6D) & 0xFFFFFFFF;
  x ^= x >> 12;
  x = (x * 0x297A2D39) & 0xFFFFFFFF;
  x ^= x >> 15;
  return (x & 0xFFFFFF) / 16777216.0;
}

double iceClamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

// The part of [t] that falls between [a] and [b], as 0..1.
double iceSpan(double t, double a, double b) => iceClamp01((t - a) / (b - a));

double iceEaseOut(double t) => 1 - math.pow(1 - t, 3).toDouble();
double iceEaseIn(double t) => t * t * t;
double iceEaseInOut(double t) =>
    t < 0.5 ? 4 * t * t * t : 1 - math.pow(-2 * t + 2, 3).toDouble() / 2;

Color iceAlpha(Color c, double a) => c.withValues(alpha: c.a * iceClamp01(a));

// Every colour the ice draws with, derived from a palette so it follows the
// brightness the theme is shown in.
class IceTones {
  const IceTones._({
    required this.palette,
    required this.groundTop,
    required this.groundBottom,
    required this.slabTop,
    required this.slabBottom,
    required this.deepTop,
    required this.deepBottom,
    required this.edgeShade,
    required this.edgeLight,
    required this.caustic,
    required this.frost,
    required this.frostShade,
    required this.speck,
    required this.glint,
    required this.glow,
    required this.crack,
    required this.crackShade,
    required this.shard,
    required this.dust,
    required this.dustShade,
    required this.aurora,
    required this.veil,
    required this.milk,
    required this.shadow,
  });

  factory IceTones.of(DialPalette p) =>
      p.brightness == Brightness.dark ? _dark(p) : _light(p);

  static IceTones _light(DialPalette p) => IceTones._(
    palette: p,
    groundTop: const Color(0xFFF4F9FC),
    groundBottom: const Color(0xFFD9E8F2),
    slabTop: const Color(0xC7FFFFFF),
    slabBottom: const Color(0x99E9F3F9),
    deepTop: Color.lerp(p.accent, const Color(0xFF4F9FCC), 0.35)!,
    deepBottom: p.accent,
    edgeShade: const Color(0x5C3D6E8F),
    edgeLight: const Color(0xFFFFFFFF),
    caustic: const Color(0xB36FB9E0),
    frost: const Color(0xF2FFFFFF),
    frostShade: const Color(0x8C7FAECB),
    speck: const Color(0x667FAECB),
    glint: const Color(0xFFFFFFFF),
    glow: const Color(0xFF7CC7EE),
    crack: const Color(0xFFFFFFFF),
    crackShade: const Color(0xB3285C80),
    shard: const Color(0xA6E6F2F9),
    dust: const Color(0xFFFFFFFF),
    dustShade: const Color(0x995D93B6),
    aurora: const <Color>[],
    veil: const Color(0xFFFFFFFF),
    milk: const Color(0xEBF3F8FB),
    shadow: const Color(0x1F1D4A6B),
  );

  static IceTones _dark(DialPalette p) => IceTones._(
    palette: p,
    groundTop: const Color(0xFF040A13),
    groundBottom: const Color(0xFF0A1B2E),
    slabTop: const Color(0x3D9AD8FF),
    slabBottom: const Color(0x1A4F9CD0),
    deepTop: const Color(0xFFC6ECFF),
    deepBottom: p.accent,
    edgeShade: const Color(0x8C000000),
    edgeLight: const Color(0xE6D9F4FF),
    caustic: const Color(0xCC7FD6FF),
    frost: const Color(0xD9D8F2FF),
    frostShade: const Color(0x4D5CC4FF),
    speck: const Color(0x80A9DEFF),
    glint: const Color(0xFFFFFFFF),
    glow: const Color(0xFF6FCFFF),
    crack: const Color(0xFFF0FAFF),
    crackShade: const Color(0x8040B8FF),
    shard: const Color(0x4DB8E6FF),
    dust: const Color(0xFFE6F6FF),
    dustShade: const Color(0x6688CCFF),
    aurora: const <Color>[
      Color(0xFF39F0B6),
      Color(0xFF3FB8FF),
      Color(0xFF8E7BFF),
    ],
    veil: const Color(0xFF9FD8FF),
    milk: const Color(0xE0284A66),
    shadow: const Color(0x66000000),
  );

  final DialPalette palette;
  bool get dark => palette.brightness == Brightness.dark;

  final Color groundTop;
  final Color groundBottom;
  // A clear slab: translucent body, top to bottom.
  final Color slabTop;
  final Color slabBottom;
  // A filled (glacier) slab.
  final Color deepTop;
  final Color deepBottom;
  final Color edgeShade;
  final Color edgeLight;
  // The bright line refraction gathers along a slab's lower inside edge.
  final Color caustic;
  final Color frost;
  final Color frostShade;
  final Color speck;
  final Color glint;
  final Color glow;
  final Color crack;
  final Color crackShade;
  final Color shard;
  final Color dust;
  final Color dustShade;
  // Empty in light: no aurora by day.
  final List<Color> aurora;
  final Color veil;
  // Ice frozen solid: a disabled control.
  final Color milk;
  final Color shadow;
}

// When a shimmer band crosses a surface: null between sweeps, else the band's
// position 0..1. One sweep every [period] seconds on average, each slot
// jittered by the seed so neighbouring surfaces do not sweep in step.
double? iceShimmerPhase(
  double seconds,
  int seed, {
  double period = 7,
  double sweep = 1.2,
}) {
  final int slot = (seconds / period).floor();
  final double start =
      slot * period + iceHash(seed, slot) * (period - sweep - 0.2);
  final double local = seconds - start;
  if (local < 0 || local > sweep) return null;
  return local / sweep;
}

// A ragged crystalline outline around [center]: the front of frost growing
// or clearing. [jag] holds one radius factor per vertex; [path] is reused.
class IceFront {
  IceFront(int seed, {int vertices = 200}) : jag = Float32List(vertices) {
    final IceRng r = IceRng(seed);
    final int n = vertices;
    // A gentle wobble, then needles: frost advances on crystal tips.
    final double p1 = r.range(0, 6.28), p2 = r.range(0, 6.28);
    for (int i = 0; i < n; i++) {
      final double a = i / n * math.pi * 2;
      jag[i] =
          1 +
          0.025 * math.sin(a * 3 + p1) +
          0.015 * math.sin(a * 8 + p2) +
          0.008 * r.signed();
    }
    for (int i = 0; i < n; i += 2) {
      if (r.chance(0.45)) jag[i] += r.range(0.015, 0.075);
    }
  }

  final Float32List jag;
  final Path path = Path();

  Path at(Offset center, double radius, {double spin = 0}) {
    path.reset();
    final int n = jag.length;
    for (int i = 0; i < n; i++) {
      final double a = i / n * math.pi * 2 + spin;
      final double rr = radius * jag[i];
      final double x = center.dx + math.cos(a) * rr;
      final double y = center.dy + math.sin(a) * rr;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    path.close();
    return path;
  }
}

// A four-point star, long up and down: a glint off ice. Never a plus sign,
// which would read as the app's own "+" glyph.
final Path _unitStar = () {
  const double w = 0.16, h = 0.62;
  return Path()
    ..moveTo(0, -1)
    ..lineTo(w, -w)
    ..lineTo(h, 0)
    ..lineTo(w, w)
    ..lineTo(0, 1)
    ..lineTo(-w, w)
    ..lineTo(-h, 0)
    ..lineTo(-w, -w)
    ..close();
}();

void paintIceStar(Canvas canvas, Offset c, double radius, Paint paint) {
  if (radius <= 0.2) return;
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.scale(radius);
  canvas.drawPath(_unitStar, paint);
  canvas.restore();
}

// Many twinkling stars in one draw: each is four thin triangles in a
// preallocated mesh, moved every frame without allocating lists.
class IceStarField {
  IceStarField(this.capacity) : _pos = Float32List(capacity * 24);

  final int capacity;
  final Float32List _pos;
  int _n = 0;

  void begin() => _n = 0;

  void add(double x, double y, double radius) {
    if (_n >= capacity || radius <= 0.2) return;
    final int o = _n * 24;
    final double w = radius * 0.16, h = radius * 0.62;
    // Up, right, down, left: each ray a thin triangle from the centre.
    for (int k = 0; k < 4; k++) {
      final double tx = k == 1 ? h : (k == 3 ? -h : 0);
      final double ty = k == 0 ? -radius : (k == 2 ? radius : 0);
      // The ray's base runs across it.
      final double bx = ty == 0 ? 0 : w, by = ty == 0 ? w : 0;
      final int q = o + k * 6;
      _pos[q] = x - bx;
      _pos[q + 1] = y - by;
      _pos[q + 2] = x + bx;
      _pos[q + 3] = y + by;
      _pos[q + 4] = x + tx;
      _pos[q + 5] = y + ty;
    }
    _n++;
  }

  void draw(Canvas canvas, Paint paint) {
    if (_n == 0) return;
    for (int i = _n * 24; i < _pos.length; i++) {
      _pos[i] = -1e4;
    }
    final Vertices v = Vertices.raw(VertexMode.triangles, _pos);
    canvas.drawVertices(v, BlendMode.srcOver, paint);
    v.dispose();
  }
}
