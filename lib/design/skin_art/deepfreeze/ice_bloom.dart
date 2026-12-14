import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'frost.dart';
import 'ice_kit.dart';

// Entry saved: a stellar ice crystal blooms from the button, six arms of
// branching dendrite grown from a hexagonal plate, flashes at its tips, then
// lifts and fades as its dust falls. One arm's geometry, drawn six times.
class IceBloom {
  IceBloom({
    required this.center,
    this.radius = 96,
    this.seed = 4,
    double? rise,
  }) : rise = rise ?? radius * 0.85,
       _arm = _makeArm(radius, seed),
       _dust = _makeDust(radius, seed);

  // Where it starts: the button's centre. It rises [rise] as it grows.
  final Offset center;
  final double radius;
  final double rise;
  final int seed;
  final FrostGeometry _arm;
  final Float32List _dust;
  final Float32List _dustPts = Float32List(_dustCount * 2);

  static const int _dustCount = 30;
  static const double duration = 1.5;

  static FrostGeometry _makeArm(double r, int seed) {
    final IceRng g = IceRng(seed);
    final List<double> s = <double>[];
    void seg(Offset a, Offset b, double w) {
      s.addAll(<double>[
        a.dx,
        a.dy,
        b.dx,
        b.dy,
        a.distance / r,
        b.distance / r,
        w,
      ]);
    }

    Offset polar(double d, double a) => Offset(math.cos(a), math.sin(a)) * d;

    // The hexagonal plate at the heart: one edge per arm, and an inner ring.
    for (final double pr in <double>[0.14, 0.075]) {
      seg(polar(r * pr, -math.pi / 6), polar(r * pr, math.pi / 6), 1.3);
    }
    seg(polar(r * 0.075, 0), polar(r * 0.14, 0), 0.9);
    // The spine, in steps so its width tapers.
    const int steps = 8;
    for (int i = 0; i < steps; i++) {
      final double a = r * (0.14 + 0.86 * i / steps);
      final double b = r * (0.14 + 0.86 * (i + 1) / steps);
      seg(Offset(a, 0), Offset(b, 0), 2.3 - 1.3 * i / steps);
    }
    // Side branches, mirrored, at sixty degrees, with sub-branches parallel
    // to the spine.
    final int n = 4 + (g.next() * 2).floor();
    for (int i = 0; i < n; i++) {
      final double at = r * (0.24 + 0.6 * (i + g.range(0.1, 0.6)) / n);
      final double room = (r - at) / r;
      final double len = r * room * g.range(0.35, 0.62) * (i == 0 ? 0.7 : 1);
      for (final double side in <double>[1, -1]) {
        final double a = side * math.pi / 3;
        final Offset base = Offset(at, 0);
        final Offset tip = base + polar(len, a);
        seg(base, Offset.lerp(base, tip, 0.5)!, 1.4);
        seg(Offset.lerp(base, tip, 0.5)!, tip, 1.0);
        final int subs = len > r * 0.18 ? 2 : 1;
        for (int k = 0; k < subs; k++) {
          final double f = 0.38 + k * 0.3;
          final Offset sb = Offset.lerp(base, tip, f)!;
          final double sl = len * (0.42 - k * 0.12);
          seg(sb, sb + polar(sl, 0), 0.8);
          if (g.chance(0.6)) {
            seg(sb, sb + polar(sl * 0.6, a * 2), 0.7);
          }
        }
      }
    }
    // A small sector plate at the spine's tip.
    final Offset tip = Offset(r, 0);
    for (final double side in <double>[1, -1]) {
      final Offset wing =
          Offset(r * 0.9, 0) + polar(r * 0.06, side * math.pi / 2);
      seg(Offset(r * 0.88, 0), wing, 0.9);
      seg(wing, tip, 0.9);
    }
    return FrostGeometry.raw(Float32List.fromList(s));
  }

  static Float32List _makeDust(double r, int seed) {
    final IceRng g = IceRng(seed ^ 0xA7);
    final Float32List d = Float32List(_dustCount * 4);
    for (int i = 0; i < _dustCount; i++) {
      final double a = (i % 6) * math.pi / 3 + g.signed() * 0.3;
      final double dist = r * g.range(0.3, 1);
      d[i * 4] = math.cos(a) * dist;
      d[i * 4 + 1] = math.sin(a) * dist;
      d[i * 4 + 2] = g.signed() * 18;
      d[i * 4 + 3] = g.range(0, 0.25);
    }
    return d;
  }

  // [p] is 0..1 over [duration].
  void paint(Canvas canvas, IceTones t, double p) {
    if (p <= 0 || p >= 1) return;
    final double grow = iceEaseOut(iceSpan(p, 0.02, 0.55));
    final double fade = 1 - iceEaseIn(iceSpan(p, 0.66, 1));
    final double flash = math.sin(math.pi * iceSpan(p, 0.46, 0.72));
    final double lift = -22 * iceEaseIn(iceSpan(p, 0.6, 1));
    final double scale = 0.85 + 0.15 * grow + 0.06 * iceSpan(p, 0.55, 1);
    final double spin = 0.22 * iceEaseOut(p);
    final Offset c = center + Offset(0, lift - rise * grow);

    final Color core = iceAlpha(t.glint, fade);
    final Color shade = t.dark
        ? iceAlpha(t.glow, (0.35 + 0.25 * flash) * fade)
        : iceAlpha(const Color(0xFF3F7FAD), (0.85 + 0.15 * flash) * fade);

    // A halo behind the plate as it flashes.
    final Paint p0 = Paint()
      ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver;
    for (int i = 3; i >= 1; i--) {
      p0.color = iceAlpha(
        t.dark ? t.glow : t.glint,
        (0.05 + 0.09 * flash) * fade * grow,
      );
      canvas.drawCircle(c, radius * scale * (0.16 + 0.1 * i), p0);
    }

    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(scale);
    for (int k = 0; k < 6; k++) {
      canvas.save();
      canvas.rotate(spin - math.pi / 2 + k * math.pi / 3);
      _arm.paint(
        canvas,
        grow,
        core: core,
        shade: shade,
        shadeWidth: t.dark ? 3 : 2.2,
      );
      canvas.restore();
    }
    canvas.restore();

    // Fire at the tips.
    if (flash > 0) {
      final Paint g = Paint()
        ..color = iceAlpha(t.glint, flash * fade)
        ..strokeWidth = 1.2
        ..strokeCap = StrokeCap.round
        ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver;
      for (int k = 0; k < 6; k++) {
        final double a = spin - math.pi / 2 + k * math.pi / 3;
        final Offset tip =
            c + Offset(math.cos(a), math.sin(a)) * radius * scale;
        final double l = 4 + 6 * flash;
        canvas.drawLine(tip - Offset(l, 0), tip + Offset(l, 0), g);
        canvas.drawLine(tip - Offset(0, l), tip + Offset(0, l), g);
      }
      canvas.drawCircle(c, 2 + 3 * flash, g);
    }

    // Dust shaken from the arms as it fades.
    final double ds = iceSpan(p, 0.62, 1);
    int k = 0;
    for (int i = 0; i < _dustCount; i++) {
      final double a = ds - _dust[i * 4 + 3];
      if (ds <= 0 || a <= 0) {
        _dustPts[k++] = -1e4;
        _dustPts[k++] = -1e4;
        continue;
      }
      final double sec = a * duration * 0.4;
      _dustPts[k++] = c.dx + _dust[i * 4] * scale + _dust[i * 4 + 2] * sec;
      _dustPts[k++] = c.dy + _dust[i * 4 + 1] * scale + 0.5 * 260 * sec * sec;
    }
    if (ds > 0) {
      canvas.drawRawPoints(
        PointMode.points,
        _dustPts,
        Paint()
          ..strokeWidth = 1.8
          ..strokeCap = StrokeCap.round
          ..color = iceAlpha(t.dark ? t.glint : const Color(0xFF6FA5CB), fade),
      );
    }
  }
}
