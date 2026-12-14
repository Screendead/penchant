import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/abyss/abyss_motion.dart';
import 'package:tracker/design/skin_art/abyss/abyss_palette.dart';
import 'package:tracker/design/skin_art/abyss/abyss_sprites.dart';

enum AbyssCreatureKind { jelly, lanternfish }

// One far creature's pass across the deep.
typedef AbyssSighting = ({
  AbyssCreatureKind kind,
  double start,
  double duration,
  int index,
});

// Now and then a far jellyfish or a lantern fish glides across the deep
// background: one pass every [period] seconds, alternating, each on its own
// course. Between passes it draws nothing.
class AbyssCreatures {
  static const double period = 38;

  final Path _path = Path();
  final AbyssSpriteBatch _batch = AbyssSpriteBatch(48);
  final Paint _fill = Paint();
  final Paint _stroke = Paint()..style = PaintingStyle.stroke;

  static AbyssSighting sightingNear(double t) {
    final int k = (t / period).floor();
    final AbyssCreatureKind kind = k.isEven
        ? AbyssCreatureKind.jelly
        : AbyssCreatureKind.lanternfish;
    return (
      kind: kind,
      start: k * period + 4 + 8 * abyssHash(k, 51),
      duration: kind == AbyssCreatureKind.jelly ? 26 : 11,
      index: k,
    );
  }

  // The first moment at or after [t] that a [kind] is in view.
  static double nextSighting(double t, AbyssCreatureKind kind) {
    double at = t;
    for (int i = 0; i < 8; i++) {
      final AbyssSighting s = sightingNear(at);
      if (s.kind == kind && at < s.start + s.duration) {
        return math.max(at, s.start);
      }
      at = ((at / period).floor() + 1) * period;
    }
    return t;
  }

  void paint(Canvas canvas, Size size, double t, {double light = 1}) {
    final AbyssSighting s = sightingNear(t);
    final double u = (t - s.start) / s.duration;
    if (u <= 0 || u >= 1) return;
    // Fades in and out of the murk at either end of its pass.
    final double seen = smoothstep(0, 0.12, u) * (1 - smoothstep(0.88, 1, u));
    final double a = seen * light;
    if (s.kind == AbyssCreatureKind.jelly) {
      _jelly(canvas, size, t - s.start, u, s.index, a * 0.42);
    } else {
      _fish(canvas, size, t - s.start, u, s.index, a);
    }
  }

  // A moon jelly, far off: a pulsing translucent bell with an inturned,
  // lit margin, four gonads glowing through it, long fine tentacles and
  // frilled oral arms. It rises a little with each beat and drifts.
  void _jelly(Canvas canvas, Size size, double age, double u, int k, double a) {
    const double beatS = 2.8;
    final double scale = (0.85 + 0.3 * abyssHash(k, 52)) * size.width / 390;
    // Far off: small and faint, so it reads as deep water, not a sprite.
    final double r = 19 * scale;
    final double beats = age / beatS;
    final double beat = bellBeat(beats);
    final double rise =
        (beats.floorToDouble() + easeOutCubic((beats % 1) / 0.45)) * 8 * scale;
    final bool ltr = abyssHash(k, 53) < 0.5;
    final double x0 = size.width * (ltr ? 0.2 : 0.8);
    final double x =
        x0 + (ltr ? 1 : -1) * size.width * 0.3 * u + 12 * math.sin(age * 0.3);
    final double y = size.height * (0.74 - 0.08 * abyssHash(k, 54)) - rise;
    final double w = r * (1 - 0.16 * beat);
    final double h = r * (0.82 + 0.16 * beat);
    final double tilt = 0.1 * math.sin(age * 0.23) + (ltr ? 0.12 : -0.12);

    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(tilt);

    _batch
      ..add(
        AbyssSprites.glowSrc,
        0,
        -h * 0.3,
        r * 4.2,
        abyssArgb(AbyssPalette.glow, 0.11 * a),
      )
      ..flush(canvas);

    // Tentacles from the margin: fine, long, a slow wave running down each.
    _stroke
      ..strokeWidth = 0.75 * scale
      ..strokeCap = StrokeCap.round
      ..color = AbyssPalette.glowPale.withValues(alpha: 0.28 * a);
    const int tentacles = 16;
    for (int i = 0; i < tentacles; i++) {
      final double f = i / (tentacles - 1) * 2 - 1;
      final double sx = f * w * 0.86;
      final double len = r * (2.2 + 0.9 * abyssHash(i, 55 + k));
      _path.reset();
      _path.moveTo(sx, h * 0.06);
      for (int j = 1; j <= 12; j++) {
        final double v = j / 12;
        final double sway =
            math.sin(v * 4.2 - age * 1.7 + i * 0.9) * 9 * scale * v * v +
            f * v * 10 * scale * (1 - beat);
        _path.lineTo(sx * (1 - 0.3 * v) + sway, h * 0.06 + len * v);
      }
      canvas.drawPath(_path, _stroke);
    }
    // Oral arms: four frilled ribbons, each a soft band with a fine core.
    for (int i = 0; i < 4; i++) {
      final double f = (i - 1.5) * 0.17;
      _path.reset();
      _path.moveTo(f * w, h * 0.02);
      for (int j = 1; j <= 14; j++) {
        final double v = j / 14;
        _path.lineTo(
          f * w * (1 - v * 0.5) +
              math.sin(v * 9 - age * 2.1 + i * 2) * 3.2 * scale * v +
              math.sin(v * 2 - age * 0.9 + i) * 5 * scale * v,
          r * 1.5 * v,
        );
      }
      _stroke
        ..strokeWidth = 4.5 * scale
        ..color = AbyssPalette.violet.withValues(alpha: 0.10 * a);
      canvas.drawPath(_path, _stroke);
      _stroke
        ..strokeWidth = 1 * scale
        ..color = AbyssPalette.glowPale.withValues(alpha: 0.26 * a);
      canvas.drawPath(_path, _stroke);
    }

    // The bell, its margin turned in.
    _path.reset();
    _path.moveTo(-w, 0);
    _path.cubicTo(-w * 1.02, -h * 0.72, -w * 0.58, -h * 1.08, 0, -h * 1.08);
    _path.cubicTo(w * 0.58, -h * 1.08, w * 1.02, -h * 0.72, w, 0);
    _path.quadraticBezierTo(w * 0.92, h * 0.13, w * 0.72, h * 0.09);
    _path.quadraticBezierTo(0, -h * 0.06, -w * 0.72, h * 0.09);
    _path.quadraticBezierTo(-w * 0.92, h * 0.13, -w, 0);
    _path.close();
    _fill.shader = ui.Gradient.radial(
      Offset(0, -h * 0.7),
      r * 1.25,
      <Color>[
        AbyssPalette.glowPale.withValues(alpha: 0.26 * a),
        AbyssPalette.glow.withValues(alpha: 0.11 * a),
        AbyssPalette.magenta.withValues(alpha: 0.08 * a),
      ],
      const <double>[0, 0.55, 1],
    );
    canvas.drawPath(_path, _fill);
    _fill.shader = null;
    _stroke
      ..strokeWidth = 1.1 * scale
      ..color = AbyssPalette.glowPale.withValues(alpha: 0.5 * a);
    canvas.drawPath(_path, _stroke);
    // The inner bell, for depth.
    _path.reset();
    _path.moveTo(-w * 0.72, h * 0.06);
    _path.cubicTo(
      -w * 0.74,
      -h * 0.55,
      w * 0.74,
      -h * 0.55,
      w * 0.72,
      h * 0.06,
    );
    _stroke
      ..strokeWidth = 0.8 * scale
      ..color = AbyssPalette.glow.withValues(alpha: 0.22 * a);
    canvas.drawPath(_path, _stroke);
    // Four gonads glowing through the bell.
    for (int i = 0; i < 4; i++) {
      final double gx = (i - 1.5) * w * 0.3;
      final double gy = -h * (0.5 + 0.08 * (1 - (i - 1.5).abs() / 1.5));
      final Color hue = i.isEven ? AbyssPalette.magenta : AbyssPalette.violet;
      _batch
        ..add(
          AbyssSprites.glowSrc,
          gx,
          gy,
          w * 0.55,
          abyssArgb(hue, (0.32 + 0.2 * beat) * a),
        )
        ..add(
          AbyssSprites.coreSrc,
          gx,
          gy,
          w * 0.12,
          abyssArgb(AbyssPalette.glowPale, 0.35 * a),
        );
    }
    // Lights along the margin, a beat's flash running round.
    const int lights = 11;
    for (int i = 0; i < lights; i++) {
      final double f = i / (lights - 1) * 2 - 1;
      final double mx = f * w * 0.92;
      final double my = h * (0.1 - 0.12 * (1 - f * f));
      final double lit = 0.5 + 0.5 * math.sin(age * 3 - i * 0.8);
      _batch
        ..add(
          AbyssSprites.glowSrc,
          mx,
          my,
          13 * scale,
          abyssArgb(AbyssPalette.glow, (0.2 + 0.35 * lit) * a),
        )
        ..add(
          AbyssSprites.coreSrc,
          mx,
          my,
          2.8 * scale,
          abyssArgb(AbyssPalette.glowPale, (0.45 + 0.45 * lit) * a),
        );
    }
    _batch.flush(canvas);
    canvas.restore();
  }

  // A lantern fish: a dark slip of a body, seen only by the light catching
  // its back, a row of photophores along the belly and a great eye; it
  // crosses with a flicking tail.
  void _fish(Canvas canvas, Size size, double age, double u, int k, double a) {
    final double scale = (0.9 + 0.3 * abyssHash(k, 61)) * size.width / 390;
    final double len = 82 * scale;
    final bool ltr = abyssHash(k, 62) < 0.5;
    final double x = ltr
        ? -len + (size.width + 2 * len) * u
        : size.width + len - (size.width + 2 * len) * u;
    final double y =
        size.height * (0.4 + 0.25 * abyssHash(k, 63)) +
        10 * math.sin(age * 0.8);
    final double tail = math.sin(age * 9) * 0.3;
    final double body = len * 0.19;

    canvas.save();
    canvas.translate(x, y);
    if (!ltr) canvas.scale(-1, 1);
    canvas.rotate(0.05 * math.sin(age * 0.8 + 1));

    // Tail fin, flicking.
    canvas.save();
    canvas.translate(-len * 0.36, 0);
    canvas.rotate(tail);
    _path.reset();
    _path.moveTo(0, -body * 0.3);
    _path.quadraticBezierTo(-len * 0.1, -body * 0.4, -len * 0.19, -body * 0.95);
    _path.quadraticBezierTo(-len * 0.13, 0, -len * 0.19, body * 0.95);
    _path.quadraticBezierTo(-len * 0.1, body * 0.4, 0, body * 0.3);
    _path.close();
    _fill.color = const Color(0xFF01070D).withValues(alpha: 0.7 * a);
    canvas.drawPath(_path, _fill);
    canvas.restore();
    // Body, nose to the right.
    _path.reset();
    _path.moveTo(len * 0.5, 0);
    _path.cubicTo(
      len * 0.42,
      -body,
      -len * 0.1,
      -body * 1.05,
      -len * 0.37,
      -body * 0.3,
    );
    _path.lineTo(-len * 0.37, body * 0.3);
    _path.cubicTo(-len * 0.1, body * 1.05, len * 0.42, body, len * 0.5, 0);
    _path.close();
    _fill.color = const Color(0xFF01070D).withValues(alpha: 0.78 * a);
    canvas.drawPath(_path, _fill);
    // Light from above catching its back.
    _stroke
      ..strokeWidth = 1.2 * scale
      ..shader =
          ui.Gradient.linear(Offset(0, -body), Offset(0, body * 0.2), <Color>[
            AbyssPalette.glow.withValues(alpha: 0.4 * a),
            AbyssPalette.glow.withValues(alpha: 0),
          ]);
    canvas.drawPath(_path, _stroke);
    _stroke.shader = null;

    // Photophores: a row along the belly, two by the tail, one under the eye.
    final double blink = 0.75 + 0.25 * math.sin(age * 5.3);
    for (int i = 0; i < 10; i++) {
      final double v = i / 9;
      final double px = len * (0.3 - 0.6 * v);
      final double py = body * (0.66 - 0.3 * (v - 0.45) * (v - 0.45));
      _batch
        ..add(
          AbyssSprites.glowSrc,
          px,
          py,
          10 * scale,
          abyssArgb(const Color(0xFF6FD8FF), 0.6 * a * blink),
        )
        ..add(
          AbyssSprites.coreSrc,
          px,
          py,
          2.4 * scale,
          abyssArgb(AbyssPalette.glowPale, 0.95 * a),
        );
    }
    for (final (double fx, double fy) in _fishLights) {
      final double px = len * fx, py = body * fy;
      _batch
        ..add(
          AbyssSprites.glowSrc,
          px,
          py,
          15 * scale,
          abyssArgb(AbyssPalette.glow, 0.65 * a * blink),
        )
        ..add(
          AbyssSprites.coreSrc,
          px,
          py,
          3.2 * scale,
          abyssArgb(AbyssPalette.glowPale, a),
        );
    }
    // The eye: dark, ringed with a little light.
    final Offset eye = Offset(len * 0.36, -body * 0.15);
    _fill.color = const Color(0xFF000306).withValues(alpha: 0.95 * a);
    canvas.drawCircle(eye, body * 0.3, _fill);
    _stroke
      ..strokeWidth = 1 * scale
      ..color = const Color(0xFFBFEFF7).withValues(alpha: 0.3 * a);
    canvas.drawCircle(eye, body * 0.3, _stroke);
    _batch
      ..add(
        AbyssSprites.coreSrc,
        eye.dx + body * 0.09,
        eye.dy - body * 0.09,
        2.4 * scale,
        abyssArgb(AbyssPalette.glowPale, 0.95 * a),
      )
      ..flush(canvas);
    canvas.restore();
  }

  static const List<(double, double)> _fishLights = <(double, double)>[
    (-0.31, -0.12),
    (-0.25, 0.2),
    (0.38, 0.32),
  ];
}
