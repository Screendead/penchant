import 'dart:math' as math;
import 'dart:ui';

import 'ice_kit.dart';
import 'ice_slab.dart';
import 'ice_still.dart';
import 'icicles.dart';

// A control's whole ice: its slab, the icicles under it (buttons and the
// bar), a shimmer now and then, and a drip now and then. [seconds] is the
// engine's clock while the control is visible; null paints it at rest.
class IceControl {
  IceControl(
    this.rrect, {
    required this.style,
    required this.seed,
    double? band,
  }) : slab = IceSlab(rrect, style: style, seed: seed, band: band),
       icicles = _hangs(style)
           ? IcicleRow(
               left: rrect.left + rrect.blRadiusX * 0.55,
               right: rrect.right - rrect.brRadiusX * 0.55,
               y: rrect.bottom - 0.5,
               seed: seed,
               maxLength: _icicleLength(rrect, style),
               spacing: style == IceSlabStyle.coin ? 4.5 : 6.5,
             )
           : null;

  final RRect rrect;
  final IceSlabStyle style;
  final int seed;
  final IceSlab slab;
  final IcicleRow? icicles;

  static bool _hangs(IceSlabStyle s) =>
      s == IceSlabStyle.filled ||
      s == IceSlabStyle.outlined ||
      s == IceSlabStyle.coin ||
      s == IceSlabStyle.bar;

  static double _icicleLength(RRect r, IceSlabStyle s) => switch (s) {
    IceSlabStyle.bar => 13,
    IceSlabStyle.coin => math.min(9, r.height * 0.22),
    _ => math.min(15, r.height * 0.32),
  };

  // The area the control can paint into, icicles and drips included.
  Rect get paintBounds => rrect.outerRect
      .inflate(6)
      .expandToInclude(
        rrect.outerRect.translate(0, (icicles?.reach ?? 0) + 52),
      );

  void paint(
    Canvas canvas,
    IceTones tones, {
    bool pressed = false,
    bool disabled = false,
    double frost = 1,
    double? seconds,
    bool dress = false,
    bool icicles = true,
  }) {
    if (icicles) this.icicles?.paint(canvas, tones, growth: frost);
    if (dress) {
      slab.paintDress(
        canvas,
        tones,
        pressed: pressed,
        disabled: disabled,
        frost: frost,
      );
    } else {
      slab.paint(
        canvas,
        tones,
        pressed: pressed,
        disabled: disabled,
        frost: frost,
      );
    }
    if (seconds == null || disabled) return;
    final double? sh = iceShimmerPhase(seconds, seed);
    if (sh != null) paintIceShimmer(canvas, rrect, tones, sh);
    final drip = this.icicles?.dripAt(seconds);
    if (drip != null) this.icicles!.paintDrip(canvas, tones, drip);
  }

  // Whether anything moves at [seconds]: the engine's ticker may sleep while
  // this is false for every control on screen.
  bool animatingAt(double seconds) =>
      iceShimmerPhase(seconds, seed) != null ||
      icicles?.dripAt(seconds) != null;

  void dispose() {
    slab.dispose();
    icicles?.dispose();
  }
}

// The Log button: a cut gem of ice seen from above, a brilliant's table and
// facets, glacier blue by day and glowing ice by night. Its glyph is drawn by
// the caller over it in onAccent.
class IceLogGem {
  IceLogGem({required this.center, required this.radius, this.seed = 3})
    : icicles = IcicleRow(
        left: center.dx - radius * 0.62,
        right: center.dx + radius * 0.62,
        y: center.dy + radius * 0.9,
        seed: seed,
        maxLength: radius * 0.3,
        spacing: 5,
      );

  final Offset center;
  final double radius;
  final int seed;
  final IcicleRow icicles;
  final Map<int, Picture> _cache = <int, Picture>{};
  final Map<int, IceStill> _overlays = <int, IceStill>{};

  void paint(
    Canvas canvas,
    IceTones tones, {
    bool pressed = false,
    double frost = 1,
    double? seconds,
  }) {
    icicles.paint(canvas, tones, growth: frost);
    final int key = (tones.dark ? 1 : 0) | (pressed ? 2 : 0);
    canvas.drawPicture(
      _cache[key] ??= () {
        final PictureRecorder rec = PictureRecorder();
        _paint(Canvas(rec), tones, pressed);
        return rec.endRecording();
      }(),
    );
    if (seconds == null) return;
    final double? sh = iceShimmerPhase(seconds, seed, period: 5, sweep: 0.9);
    if (sh != null) {
      paintIceShimmer(
        canvas,
        RRect.fromRectAndRadius(
          Rect.fromCircle(center: center, radius: radius),
          Radius.circular(radius),
        ),
        tones,
        sh,
      );
    }
    final drip = icicles.dripAt(seconds, period: 13);
    if (drip != null) icicles.paintDrip(canvas, tones, drip);
  }

  // Over a disc the app draws itself (the Log button's own accent disc and
  // glyph): the cut as light and shade only, so the glyph stays legible.
  void paintOverlay(Canvas canvas, IceTones t, {bool pressed = false}) {
    final int key = (t.dark ? 1 : 0) | (pressed ? 2 : 0);
    final IceStill still = _overlays[key] ??= IceStill(
      Rect.fromCircle(center: center, radius: radius * 1.02 + 2),
      images: !pressed,
    );
    still.paint(canvas, (Canvas c) => _paintOverlay(c, t, pressed));
  }

  void _paintOverlay(Canvas canvas, IceTones t, bool pressed) {
    final Offset c = center;
    final double r = radius;
    final double light = pressed ? math.pi / 4 : -math.pi * 3 / 4;
    final IceRng rng = IceRng(seed);
    final Paint p = Paint()..isAntiAlias = true;
    Offset at(double a, double rr) =>
        c + Offset(math.cos(a), math.sin(a)) * r * rr;
    void facet(List<Offset> pts, double normal) {
      final Path f = Path()..addPolygon(pts, true);
      final double lit = math.cos(normal - light) * 0.8 + rng.signed() * 0.25;
      p.color = lit > 0
          ? iceAlpha(t.glint, 0.24 * lit)
          : iceAlpha(const Color(0xFF02101C), -0.2 * lit);
      canvas.drawPath(f, p);
    }

    const int n = 8;
    const double step = math.pi * 2 / n;
    const double a0 = -math.pi / 2;
    for (int i = 0; i < n; i++) {
      final double a = a0 + i * step, b = a + step, m = a + step / 2;
      facet(<Offset>[at(a, 0.5), at(b, 0.5), at(m, 0.8)], m);
      facet(<Offset>[
        at(a, 0.5),
        at(a - step / 2, 0.8),
        at(a, 1.0),
        at(m, 0.8),
      ], a);
      facet(<Offset>[at(m, 0.8), at(a, 1.0), at(m, 1.02)], m - 0.2);
      facet(<Offset>[at(m, 0.8), at(m, 1.02), at(b, 1.0)], m + 0.2);
    }
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = iceAlpha(t.glint, 0.3);
    for (int i = 0; i < n; i++) {
      final double a = a0 + i * step, m = a + step / 2;
      canvas.drawLine(at(a, 0.5), at(a + step, 0.5), s);
      canvas.drawLine(at(a, 0.5), at(m, 0.8), s);
      canvas.drawLine(at(a + step, 0.5), at(m, 0.8), s);
      canvas.drawLine(at(m, 0.8), at(a, 1), s);
      canvas.drawLine(at(m, 0.8), at(a + step, 1), s);
    }
    s
      ..strokeWidth = 1.2
      ..shader = Gradient.linear(at(light, 1), at(light + math.pi, 1), <Color>[
        iceAlpha(t.glint, 0.95),
        iceAlpha(t.glint, 0),
      ]);
    canvas.drawCircle(c, r - 0.8, s);
    s
      ..shader = null
      ..strokeWidth = 1
      ..color = iceAlpha(t.edgeShade, 1.2);
    canvas.drawCircle(c, r + 0.3, s);
    paintIceStar(
      canvas,
      at(light + 0.4, 0.66),
      r * 0.2,
      Paint()..color = iceAlpha(t.glint, pressed ? 0.4 : 0.95),
    );
  }

  void dispose() {
    for (final Picture p in _cache.values) {
      p.dispose();
    }
    _cache.clear();
    for (final IceStill s in _overlays.values) {
      s.dispose();
    }
    _overlays.clear();
    icicles.dispose();
  }

  void _paint(Canvas canvas, IceTones t, bool pressed) {
    final Offset c = center;
    final double r = radius;
    final Paint p = Paint()..isAntiAlias = true;

    // Shadow, and a glow by night.
    for (int i = 3; i >= 1; i--) {
      p.color = iceAlpha(t.shadow, 0.5 / i);
      canvas.drawCircle(c + Offset(0, 3.0 * i / 3), r + i * 1.4, p);
    }
    if (t.dark) {
      for (int i = 6; i >= 1; i--) {
        p.color = iceAlpha(t.glow, pressed ? 0.07 : 0.05);
        canvas.drawCircle(c, r + i * 3.0, p);
      }
    }

    final Color lo = t.dark
        ? Color.lerp(t.deepBottom, const Color(0xFF2B6E96), 0.55)!
        : Color.lerp(t.deepBottom, const Color(0xFF0A2E4A), 0.35)!;
    final Color hi = t.dark ? t.deepTop : const Color(0xFF8CC8EA);
    p.color = Color.lerp(lo, hi, 0.45)!;
    canvas.drawCircle(c, r, p);

    // The light comes from the top left; pressed, the gem tips away from it.
    final double light = pressed ? math.pi / 4 : -math.pi * 3 / 4;
    final IceRng rng = IceRng(seed);
    Offset at(double a, double rr) =>
        c + Offset(math.cos(a), math.sin(a)) * r * rr;
    void facet(List<Offset> pts, double normal, double base) {
      final Path f = Path()..moveTo(pts[0].dx, pts[0].dy);
      for (int i = 1; i < pts.length; i++) {
        f.lineTo(pts[i].dx, pts[i].dy);
      }
      f.close();
      final double lit = 0.5 + 0.5 * math.cos(normal - light);
      final double v = iceClamp01(
        base + 0.55 * (lit - 0.5) + rng.signed() * 0.08,
      );
      p.color = Color.lerp(lo, hi, v)!;
      canvas.drawPath(f, p);
    }

    const int n = 8;
    final double step = math.pi * 2 / n;
    const double a0 = -math.pi / 2;
    for (int i = 0; i < n; i++) {
      final double a = a0 + i * step, b = a + step, m = a + step / 2;
      // Star facet: table edge out to a point.
      facet(<Offset>[at(a, 0.5), at(b, 0.5), at(m, 0.8)], m, 0.62);
      // Kite: table corner out to the girdle.
      facet(
        <Offset>[at(a, 0.5), at(a - step / 2, 0.8), at(a, 1.0), at(m, 0.8)],
        a,
        0.5,
      );
      // Upper girdle facets.
      facet(<Offset>[at(m, 0.8), at(a, 1.0), at(m, 1.02)], m - 0.2, 0.38);
      facet(<Offset>[at(m, 0.8), at(m, 1.02), at(b, 1.0)], m + 0.2, 0.44);
    }
    // The table.
    final Path table = Path();
    for (int i = 0; i < n; i++) {
      final Offset q = at(a0 + i * step, 0.5);
      if (i == 0) {
        table.moveTo(q.dx, q.dy);
      } else {
        table.lineTo(q.dx, q.dy);
      }
    }
    table.close();
    p.shader = Gradient.linear(
      at(light, 0.5),
      at(light + math.pi, 0.5),
      <Color>[Color.lerp(lo, hi, 0.75)!, Color.lerp(lo, hi, 0.45)!],
    );
    canvas.drawPath(table, p);
    p.shader = null;

    // Facet edges and the girdle.
    final Paint s = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.7
      ..color = iceAlpha(t.glint, t.dark ? 0.45 : 0.4);
    canvas.drawPath(table, s);
    for (int i = 0; i < n; i++) {
      final double a = a0 + i * step, m = a + step / 2;
      canvas.drawLine(at(a, 0.5), at(m, 0.8), s);
      canvas.drawLine(at(a + step, 0.5), at(m, 0.8), s);
      canvas.drawLine(at(m, 0.8), at(a, 1), s);
      canvas.drawLine(at(m, 0.8), at(a + step, 1), s);
    }
    s
      ..strokeWidth = 1.4
      ..color = iceAlpha(t.edgeShade, 1.2);
    canvas.drawCircle(c, r + 0.3, s);
    s
      ..strokeWidth = 1.2
      ..shader = Gradient.linear(at(light, 1), at(light + math.pi, 1), <Color>[
        iceAlpha(t.glint, 0.95),
        iceAlpha(t.glint, 0),
      ]);
    canvas.drawCircle(c, r - 1.2, s);
    s.shader = null;

    // Fire: a star glint on the table's lit corner.
    final Offset g = at(light + 0.4, 0.62);
    final Paint gp = Paint()
      ..color = iceAlpha(t.glint, pressed ? 0.4 : 0.95)
      ..strokeWidth = 1
      ..strokeCap = StrokeCap.round;
    paintIceStar(canvas, g, r * 0.2, gp);
  }
}

// A sheet's grabber: a sliver of clear ice with a bright edge.
void paintIceGrabber(Canvas canvas, Offset center, IceTones t) {
  final RRect r = RRect.fromRectAndRadius(
    Rect.fromCenter(center: center, width: 40, height: 6),
    const Radius.circular(3),
  );
  canvas.drawRRect(
    r,
    Paint()
      ..shader = Gradient.linear(
        r.outerRect.topCenter,
        r.outerRect.bottomCenter,
        <Color>[
          iceAlpha(t.glint, t.dark ? 0.7 : 0.95),
          t.dark ? iceAlpha(t.glow, 0.5) : const Color(0xFF9CC3DA),
        ],
      ),
  );
  canvas.drawRRect(
    r,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8
      ..color = iceAlpha(t.edgeShade, 1),
  );
}
