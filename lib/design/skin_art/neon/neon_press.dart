import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:tracker/design/skin_art/neon/neon_palette.dart';
import 'package:tracker/design/skin_art/neon/neon_tube.dart';

// The press: the tube buzzes. It goes off and on twice, flashes brighter than
// lit with a bloom pulse, and settles; as it flashes a chromatic streak runs
// both ways round the outline from the touch, and a few sparks jump off the
// tube where the finger is. Everything is a function of the seconds since
// touch down, so a still can show any moment.

/// How long the press takes to settle, in seconds.
const double neonPressDuration = 0.9;

/// When the flicker ends and the flash, streak and sparks start, in seconds.
const double neonPressIgnite = 0.105;

/// The tube's power t seconds after touch down; 1 at rest.
double neonPressPower(double t, {bool reduceMotion = false}) {
  if (t < 0 || t >= neonPressDuration) {
    return 1;
  }
  if (reduceMotion) {
    return 1 + 0.5 * (1 - neonSmooth(0, 0.3, t));
  }
  if (t < 0.035) {
    return 0.06;
  }
  if (t < 0.065) {
    return 0.85;
  }
  if (t < neonPressIgnite) {
    return 0.12;
  }
  return 1 + 0.9 * math.exp(-(t - neonPressIgnite) * 6.5);
}

/// The bloom's scale t seconds after touch down: one pulse out and back.
double neonPressBloom(double t, {bool reduceMotion = false}) {
  if (reduceMotion || t < neonPressIgnite || t >= neonPressDuration) {
    return 1;
  }
  final double k = (t - neonPressIgnite) / 0.55;
  return k >= 1 ? 1 : 1 + 0.16 * math.sin(math.pi * k) * (1 - k);
}

/// The control's own scale while pressed: a slight dip, as a tube jolts.
double neonPressScale(double t, {bool reduceMotion = false}) {
  if (reduceMotion || t < 0 || t >= 0.3) {
    return 1;
  }
  return 1 - 0.03 * math.sin(math.pi * t / 0.3);
}

/// Two quick buzzes, as the tube flickers.
Future<void> neonBuzz() async {
  await HapticFeedback.lightImpact();
  await Future<void>.delayed(const Duration(milliseconds: 55));
  await HapticFeedback.lightImpact();
}

const List<Color> _rgb = <Color>[
  Color(0xFFFF1E3C),
  Color(0xFF2BFF7A),
  Color(0xFF3A5BFF),
];
const List<Offset> _rgbShift = <Offset>[
  Offset(-1.6, -0.6),
  Offset.zero,
  Offset(1.6, 0.6),
];

final Paint _streakPaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..blendMode = BlendMode.plus;

/// The chromatic streak: two heads leave the touch point (a fraction along
/// shape) and run round the outline until they meet opposite, each a red,
/// green and blue trail slightly apart that add up to white where they
/// overlap.
void paintNeonStreak(
  Canvas canvas,
  NeonShape shape,
  Offset at,
  double t,
  double fromFraction, {
  double width = 2,
}) {
  const double span = 0.36;
  final double k = (t - neonPressIgnite) / span;
  if (k <= 0 || k >= 1 || shape.metrics.isEmpty) {
    return;
  }
  final ui.PathMetric m = shape.metrics.first;
  final double travel = 1 - (1 - k) * (1 - k);
  final double head = travel * 0.5 * m.length;
  final double tail = math.min(head, m.length * 0.16);
  // The heads fade as they near each other, so they meet as nothing.
  final double fade = 1 - neonSmooth(0.6, 1, k);
  final double origin = fromFraction * m.length;
  canvas
    ..save()
    ..translate(at.dx, at.dy);
  for (final double dir in <double>[1, -1]) {
    final double h = origin + dir * head;
    for (int seg = 0; seg < 4; seg++) {
      final double a = h - dir * tail * seg / 4;
      final double b = h - dir * tail * (seg + 1) / 4;
      _spans(m, math.min(a, b), math.max(a, b));
      for (int c = 0; c < 3; c++) {
        _streakPaint
          ..color = _rgb[c].withValues(alpha: fade * (1 - seg / 4) * 0.95)
          ..strokeWidth = width * (1.6 - seg * 0.25);
        canvas
          ..save()
          ..translate(_rgbShift[c].dx * dir, _rgbShift[c].dy);
        for (final Path p in _spanPaths) {
          canvas.drawPath(p, _streakPaint);
        }
        canvas.restore();
      }
    }
    final ui.Tangent? tip = m.getTangentForOffset(h % m.length);
    if (tip != null) {
      paintNeonSprite(canvas, tip.position, 7 * fade, NeonInk.white, 0.9);
    }
  }
  canvas.restore();
}

final List<Path> _spanPaths = <Path>[];

// start..end along a closed contour into _spanPaths, wrapping past its end.
void _spans(ui.PathMetric m, double start, double end) {
  final double l = m.length;
  final double s = start % l;
  final double len = end - start;
  _spanPaths.clear();
  if (s + len <= l) {
    _spanPaths.add(m.extractPath(s, s + len));
  } else {
    _spanPaths
      ..add(m.extractPath(s, l))
      ..add(m.extractPath(0, s + len - l));
  }
}

final Paint _spritePaint = Paint()
  ..blendMode = BlendMode.plus
  ..shader = const RadialGradient(
    colors: <Color>[
      Color(0xFFFFFFFF),
      Color(0x99FFFFFF),
      Color(0x22FFFFFF),
      Color(0x00FFFFFF),
    ],
    stops: <double>[0, 0.18, 0.5, 1],
  ).createShader(Rect.fromCircle(center: Offset.zero, radius: 1));
final Paint _spriteTint = Paint()..blendMode = BlendMode.plus;

/// A soft glowing dot (a spark's head, a laser's tip): a white core in a
/// halo of color. Cheap: a shared gradient, scaled; no blur.
void paintNeonSprite(
  Canvas canvas,
  Offset centre,
  double radius,
  Color color,
  double alpha,
) {
  if (radius <= 0 || alpha <= 0) {
    return;
  }
  canvas
    ..save()
    ..translate(centre.dx, centre.dy)
    ..scale(radius);
  _spriteTint.color = color.withValues(alpha: 0.35 * alpha);
  canvas.drawCircle(Offset.zero, 0.55, _spriteTint);
  _spritePaint.color = Color.fromRGBO(255, 255, 255, alpha);
  canvas
    ..drawCircle(Offset.zero, 1, _spritePaint)
    ..restore();
}

/// One spark thrown off a pressed tube.
@immutable
class NeonSpark {
  const NeonSpark({
    required this.origin,
    required this.velocity,
    required this.delay,
    required this.life,
    required this.color,
  });

  final Offset origin;
  // Points per second at launch; drag slows it, gravity pulls it down.
  final Offset velocity;
  final double delay;
  final double life;
  final Color color;

  static const double drag = 5;
  static const double gravity = 260;

  Offset positionAt(double age) {
    final double s = (1 - math.exp(-drag * age)) / drag;
    return origin + velocity * s + Offset(0, 0.5 * gravity * age * age);
  }

  Offset velocityAt(double age) =>
      velocity * math.exp(-drag * age) + Offset(0, gravity * age);
}

/// The sparks a press throws: 10 to 14 from the point on the tube nearest
/// the touch, fanned outward from the control's centre, alternately pink,
/// cyan and white, living 0.25 to 0.55 s.
List<NeonSpark> neonPressSparks(Rect control, Offset touch, int seed) {
  final Offset onTube = _nearestOnRect(control, touch);
  final Offset out = onTube - control.center;
  final double base = out.distance == 0
      ? -math.pi / 2
      : math.atan2(out.dy, out.dx);
  final int count = 10 + (neonHash(seed) * 5).floor();
  return <NeonSpark>[
    for (int i = 0; i < count; i++)
      NeonSpark(
        origin: onTube,
        velocity: Offset.fromDirection(
          base + (neonHash(seed * 31 + i) - 0.5) * math.pi * 1.1,
          160 + neonHash(seed * 17 + i * 7) * 300,
        ),
        delay: neonPressIgnite + neonHash(seed * 13 + i * 3) * 0.04,
        life: 0.25 + neonHash(seed * 7 + i * 11) * 0.3,
        color: const <Color>[NeonInk.pink, NeonInk.cyan, NeonInk.white][i % 3],
      ),
  ];
}

Offset _nearestOnRect(Rect r, Offset p) {
  final Offset c = Offset(
    p.dx.clamp(r.left, r.right),
    p.dy.clamp(r.top, r.bottom),
  );
  if (!r.contains(p)) {
    return c;
  }
  final double l = p.dx - r.left, rt = r.right - p.dx;
  final double tp = p.dy - r.top, b = r.bottom - p.dy;
  final double m = math.min(math.min(l, rt), math.min(tp, b));
  if (m == tp) {
    return Offset(p.dx, r.top);
  }
  if (m == b) {
    return Offset(p.dx, r.bottom);
  }
  return m == l ? Offset(r.left, p.dy) : Offset(r.right, p.dy);
}

final Paint _sparkPaint = Paint()
  ..style = PaintingStyle.stroke
  ..strokeCap = StrokeCap.round
  ..blendMode = BlendMode.plus;

/// Paints sparks t seconds after touch down; each is a short streak along
/// its motion with a glowing head.
void paintNeonSparks(Canvas canvas, List<NeonSpark> sparks, double t) {
  for (final NeonSpark s in sparks) {
    final double age = t - s.delay;
    if (age <= 0 || age >= s.life) {
      continue;
    }
    final double k = age / s.life;
    final double alpha = (1 - k) * (1 - k);
    final Offset p = s.positionAt(age);
    final Offset v = s.velocityAt(age);
    final Offset trail = v * 0.028;
    _sparkPaint
      ..color = s.color.withValues(alpha: alpha)
      ..strokeWidth = 1.6 * (1 - 0.5 * k);
    canvas.drawLine(p - trail, p, _sparkPaint);
    paintNeonSprite(canvas, p, 4.5 * (1 - 0.4 * k), s.color, alpha);
  }
}
