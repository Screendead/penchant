import 'dart:math' as math;
import 'dart:ui';

import 'frost.dart';
import 'ice_kit.dart';
import 'ice_still.dart';

// The Day Dial's rim as a ring of ice: a translucent band lit from the top
// left, frost in its grain, a caustic on the inner edge opposite the light,
// and twenty-four crystalline ticks: six-armed stars at 0, 6, 12 and 18 h,
// cut prisms between. Kept as images per brightness (IceStill).
class IceDialRim {
  IceDialRim({
    required this.center,
    required this.radius,
    this.width = 14,
    this.seed = 7,
  }) : _grain = FrostGrain(
         Rect.fromCircle(center: center, radius: radius + width / 2),
         seed: seed,
         density: 1.3,
       ),
       _ferns = FrostGeometry.ferns(
         <({Offset at, double angle, double length})>[
           for (int i = 0; i < 9; i++)
             (
               at:
                   center +
                   Offset(math.cos(i * 0.71 + 0.3), math.sin(i * 0.71 + 0.3)) *
                       (radius + (i.isEven ? width * 0.42 : -width * 0.42)),
               angle: i * 0.71 + 0.3 + (i.isEven ? 1.9 : -1.4),
               length: width * (1.6 + (i % 3) * 0.5),
             ),
         ],
         seed: seed,
         width: 0.9,
         curl: 0.3,
       );

  final Offset center;
  // To the middle of the band.
  final double radius;
  final double width;
  final int seed;
  final FrostGrain _grain;
  final FrostGeometry _ferns;
  final Map<bool, IceStill> _cache = <bool, IceStill>{};

  void paint(
    Canvas canvas,
    IceTones tones, {
    double frost = 1,
    double? shimmer,
  }) {
    if (frost >= 1) {
      // The shadow's widest stroke, dropped 4 pt by day, bounds the ring on
      // both sides; the face inside it holds no paint.
      final double ro = radius + width / 2 + 12;
      final double ri = radius - width / 2 - 12;
      final IceStill still = _cache[tones.dark] ??= IceStill(
        Rect.fromCircle(center: center, radius: ro),
        hollow: Rect.fromCircle(center: center, radius: ri * math.sqrt1_2 - 1),
      );
      still.paint(canvas, (Canvas c) => _paint(c, tones, 1));
    } else {
      _paint(canvas, tones, frost);
    }
    if (shimmer != null) _shimmer(canvas, tones, shimmer);
  }

  void dispose() {
    for (final IceStill s in _cache.values) {
      s.dispose();
    }
    _cache.clear();
  }

  static const double _light = -math.pi * 3 / 4;

  void _paint(Canvas canvas, IceTones t, double frost) {
    final double ro = radius + width / 2, ri = radius - width / 2;
    final Path band = Path()
      ..fillType = PathFillType.evenOdd
      ..addOval(Rect.fromCircle(center: center, radius: ro))
      ..addOval(Rect.fromCircle(center: center, radius: ri));
    final Paint p = Paint()..isAntiAlias = true;

    // Shadow or glow under the ring.
    p
      ..style = PaintingStyle.stroke
      ..strokeWidth = width + 6;
    for (int i = 0; i < 3; i++) {
      p.color = iceAlpha(t.dark ? t.glow : t.shadow, t.dark ? 0.05 : 0.22);
      canvas.drawCircle(center + Offset(0, t.dark ? 0 : 2.0 + i), radius, p);
      p.strokeWidth += 4;
    }
    p
      ..style = PaintingStyle.fill
      ..color = const Color(0xFF000000);

    // The band, brighter where it faces the light.
    p.shader = Gradient.sweep(
      center,
      <Color>[
        Color.lerp(t.slabTop, t.glint, t.dark ? 0.15 : 0.4)!,
        t.slabBottom,
        iceAlpha(t.slabBottom, 0.7),
        t.slabBottom,
        Color.lerp(t.slabTop, t.glint, t.dark ? 0.15 : 0.4)!,
      ],
      const <double>[0, 0.3, 0.5, 0.7, 1],
    );
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(_light);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawPath(band, p);
    canvas.restore();
    p.shader = null;

    canvas.save();
    canvas.clipPath(band);
    _grain.paint(canvas, t.speck, opacity: math.min(1, frost * 1.4));
    _ferns.paint(
      canvas,
      iceEaseOut(frost),
      core: t.frost,
      shade: t.frostShade,
      shadeWidth: t.dark ? 3 : 2,
    );
    canvas.restore();

    // Edges: the outer cut face, a highlight on the outer edge facing the
    // light, the caustic on the inner edge across from it.
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..isAntiAlias = true;
    s
      ..strokeWidth = 1
      ..color = iceAlpha(t.edgeShade, 0.9);
    canvas.drawCircle(center, ro + 0.5, s);
    s.color = iceAlpha(t.edgeShade, 0.5);
    canvas.drawCircle(center, ri - 0.5, s);
    final Rect outer = Rect.fromCircle(center: center, radius: ro - 1.3);
    final Rect inner = Rect.fromCircle(center: center, radius: ri + 1.6);
    s.strokeCap = StrokeCap.round;
    for (int i = 0; i < 4; i++) {
      final double span = 1.9 - i * 0.4;
      s
        ..strokeWidth = 1.4
        ..color = iceAlpha(t.edgeLight, 0.3);
      canvas.drawArc(outer, _light - span / 2, span, false, s);
      s.color = iceAlpha(t.caustic, 0.32);
      canvas.drawArc(inner, _light + math.pi - span / 2, span, false, s);
    }

    _ticks(canvas, t);
  }

  void _ticks(Canvas canvas, IceTones t) {
    final Paint line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final Paint fill = Paint()..isAntiAlias = true;
    for (int h = 0; h < 24; h++) {
      // 0 h at the top, clockwise.
      final double a = -math.pi / 2 + h / 24 * math.pi * 2;
      final Offset dir = Offset(math.cos(a), math.sin(a));
      final Offset at = center + dir * radius;
      final double lit = 0.5 + 0.5 * math.cos(a - _light);
      if (h % 6 == 0) {
        _star(canvas, at, width * 0.62, a, t, line, fill, lit);
      } else {
        // A cut prism, long across the band, one face lit, one in shade.
        final Offset nrm = Offset(-dir.dy, dir.dx);
        final double l = width * (h % 3 == 0 ? 0.42 : 0.3);
        final double w = h % 3 == 0 ? 2.4 : 1.8;
        final Offset tip0 = at - dir * l, tip1 = at + dir * l;
        final Path lit_ = Path()
          ..moveTo(tip0.dx, tip0.dy)
          ..lineTo(at.dx + nrm.dx * w, at.dy + nrm.dy * w)
          ..lineTo(tip1.dx, tip1.dy)
          ..close();
        final Path shade = Path()
          ..moveTo(tip0.dx, tip0.dy)
          ..lineTo(at.dx - nrm.dx * w, at.dy - nrm.dy * w)
          ..lineTo(tip1.dx, tip1.dy)
          ..close();
        fill.color = iceAlpha(t.glint, 0.55 + 0.45 * lit);
        canvas.drawPath(lit_, fill);
        fill.color = t.dark
            ? iceAlpha(t.glow, 0.35 + 0.3 * lit)
            : iceAlpha(const Color(0xFF6E9FBF), 0.55 + 0.25 * (1 - lit));
        canvas.drawPath(shade, fill);
      }
    }
  }

  static void _star(
    Canvas canvas,
    Offset c,
    double r,
    double a,
    IceTones t,
    Paint line,
    Paint fill,
    double lit,
  ) {
    for (int pass = 0; pass < 2; pass++) {
      line
        ..strokeWidth = pass == 0 ? 3.2 : 1.3
        ..color = pass == 0
            ? (t.dark ? iceAlpha(t.glow, 0.4) : iceAlpha(t.frostShade, 1.1))
            : iceAlpha(t.glint, 0.75 + 0.25 * lit);
      for (int k = 0; k < 6; k++) {
        final double b = a + k * math.pi / 3;
        final Offset d = Offset(math.cos(b), math.sin(b));
        final Offset tip = c + d * r;
        canvas.drawLine(c, tip, line);
        // Two barbs on each arm.
        for (final double f in <double>[0.45, 0.72]) {
          final Offset m = c + d * r * f;
          final double bl = r * (0.9 - f) * 0.7;
          for (final double s in <double>[1, -1]) {
            final double ba = b + s * math.pi / 3;
            canvas.drawLine(
              m,
              m + Offset(math.cos(ba), math.sin(ba)) * bl,
              line..strokeWidth = pass == 0 ? 2.4 : 0.9,
            );
          }
          line.strokeWidth = pass == 0 ? 3.2 : 1.3;
        }
      }
    }
    fill.color = t.glint;
    canvas.drawCircle(c, 1.6, fill);
  }

  // A glint travelling round the ring at [phase] 0..1.
  void _shimmer(Canvas canvas, IceTones t, double phase) {
    final double a = _light + phase * math.pi * 2;
    final double env = math.sin(phase * math.pi);
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver
      ..strokeWidth = width * 0.8;
    final Rect r = Rect.fromCircle(center: center, radius: radius);
    for (int i = 0; i < 3; i++) {
      final double span = 0.5 - i * 0.14;
      s.color = iceAlpha(t.glint, env * (t.dark ? 0.08 : 0.18));
      canvas.drawArc(r, a - span / 2, span, false, s);
    }
  }
}
