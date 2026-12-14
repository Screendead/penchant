import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'ice_kit.dart';

// One fracture of a sheet of ice from a point of impact: rays out from the
// touch, rings across them, and the shards those lines cut. The cracks drawn
// are the shards' own edges, so when the ice shatters the pieces tile the
// surface exactly.
class IceFracture {
  factory IceFracture({
    required RRect bounds,
    required Offset touch,
    int seed = 1,
    int rays = 9,
    int rings = 4,
    double spread = 1.25,
  }) {
    final IceRng r = IceRng(seed);
    final Rect b = bounds.outerRect;
    double maxR = 0;
    for (final Offset c in <Offset>[
      b.topLeft,
      b.topRight,
      b.bottomLeft,
      b.bottomRight,
    ]) {
      maxR = math.max(maxR, (c - touch).distance);
    }
    final int cols = rings + 1;
    // Points: ray i, ring k (k = 0 is the touch).
    final Float32List pts = Float32List(rays * cols * 2);
    final Float32List dist = Float32List(rays * cols);
    final double a0 = r.range(0, math.pi * 2);
    for (int i = 0; i < rays; i++) {
      double a = a0 + (i + r.signed() * 0.3) * math.pi * 2 / rays;
      for (int k = 0; k < cols; k++) {
        final int o = i * cols + k;
        if (k == 0) {
          pts[o * 2] = touch.dx;
          pts[o * 2 + 1] = touch.dy;
          dist[o] = 0;
          continue;
        }
        a += r.signed() * 0.16;
        final double f = math.pow(k / rings, spread).toDouble();
        final double rad =
            maxR * f * (k == rings ? 1.25 : r.range(0.82, 1.14)) + 2;
        pts[o * 2] = touch.dx + math.cos(a) * rad;
        pts[o * 2 + 1] = touch.dy + math.sin(a) * rad;
        dist[o] = rad;
      }
    }

    Offset at(int i, int k) {
      final int o = ((i % rays) * cols + k) * 2;
      return Offset(pts[o], pts[o + 1]);
    }

    double d(int i, int k) => dist[(i % rays) * cols + k];

    // Crack lines: x0, y0, x1, y1, d0, d1, width.
    final List<double> lines = <double>[];
    // A crack never runs straight: each is a few jittered steps, thinning
    // towards its far end.
    void line(Offset p, Offset q, double dp, double dq, double w) {
      final Offset d = q - p;
      final double len = d.distance;
      if (len < 0.5) return;
      final Offset nrm = Offset(-d.dy, d.dx) / len;
      final int steps = (len / 9).clamp(1, 6).round();
      Offset a = p;
      double da = dp;
      for (int k = 1; k <= steps; k++) {
        final double f = k / steps;
        final Offset b = k == steps
            ? q
            : Offset.lerp(p, q, f)! + nrm * (r.signed() * len * 0.05);
        final double db = dp + (dq - dp) * f;
        lines.addAll(<double>[
          a.dx,
          a.dy,
          b.dx,
          b.dy,
          da,
          db,
          w * (1 - 0.35 * f) * r.range(0.8, 1.15),
        ]);
        a = b;
        da = db;
      }
    }

    final Path clip = Path()..addRRect(bounds);
    final List<IceShard> shards = <IceShard>[];
    for (int i = 0; i < rays; i++) {
      for (int k = 0; k < rings; k++) {
        final Offset p0 = at(i, k), p1 = at(i, k + 1);
        final Offset q0 = at(i + 1, k), q1 = at(i + 1, k + 1);
        // Rays.
        line(p0, p1, d(i, k), d(i, k + 1), 1.35 - k * 0.15);
        // Ring segments, from the ray the front reaches first.
        // Only some ring cracks show; the rest part only when it shatters.
        if (k + 1 < rings && r.chance(0.55)) {
          line(p1, q1, d(i, k + 1), d(i, k + 1) + (q1 - p1).distance, 0.75);
        }
        final List<List<Offset>> cells = <List<Offset>>[];
        if (k == 0) {
          cells.add(<Offset>[p0, p1, q1]);
        } else if (r.chance(0.45)) {
          // A diagonal splits the cell into two angular shards.
          final bool fwd = r.chance(0.5);
          final Offset u = fwd ? p0 : q0, v = fwd ? q1 : p1;
          line(
            u,
            v,
            math.min(d(i, k), d(i + 1, k)),
            math.max(d(i, k + 1), d(i + 1, k + 1)),
            0.75,
          );
          cells.add(fwd ? <Offset>[p0, p1, q1] : <Offset>[p0, p1, q0]);
          cells.add(fwd ? <Offset>[p0, q1, q0] : <Offset>[q0, p1, q1]);
        } else {
          cells.add(<Offset>[p0, p1, q1, q0]);
        }
        for (final List<Offset> cell in cells) {
          final Path cp = Path()..addPolygon(cell, true);
          final Path piece = Path.combine(PathOperation.intersect, cp, clip);
          final Rect pb = piece.getBounds();
          if (pb.isEmpty || pb.width * pb.height < 6) continue;
          final Offset c = pb.center;
          final double cd = (c - touch).distance;
          final Offset dir = cd < 0.01 ? const Offset(0, -1) : (c - touch) / cd;
          final double near = 1 - iceClamp01(cd / maxR);
          shards.add(
            IceShard._(
              path: piece.shift(-c),
              origin: c,
              size: math.sqrt(pb.width * pb.height),
              vx: dir.dx * (20 + 55 * near + r.range(0, 20)),
              vy: dir.dy * (30 + 70 * near) - r.range(20, 80),
              spin: r.signed() * (3 + 6 * near),
              tumble: r.range(4, 11),
              phase: r.range(0, 6.28),
              delay: cd / maxR * 0.07,
            ),
          );
        }
      }
    }
    // Hairline branches off the rays.
    for (int i = 0; i < rays; i++) {
      for (int k = 0; k < rings; k++) {
        if (!r.chance(0.7)) continue;
        final Offset p0 = at(i, k), p1 = at(i, k + 1);
        final double f = r.range(0.25, 0.8);
        final Offset m = Offset.lerp(p0, p1, f)!;
        final double dm = d(i, k) + (d(i, k + 1) - d(i, k)) * f;
        final double base = math.atan2(p1.dy - p0.dy, p1.dx - p0.dx);
        final double ba = base + (r.chance(0.5) ? 1 : -1) * r.range(0.4, 0.8);
        final double bl = r.range(3, 10) * (1 + k * 0.3);
        line(m, m + Offset(math.cos(ba), math.sin(ba)) * bl, dm, dm + bl, 0.6);
      }
    }
    return IceFracture._(
      bounds,
      touch,
      maxR,
      Float32List.fromList(lines),
      shards,
    );
  }

  IceFracture._(this.bounds, this.touch, this.reach, this._lines, this.shards);

  final RRect bounds;
  final Offset touch;
  // The distance from the touch to the farthest corner.
  final double reach;
  final Float32List _lines;
  final List<IceShard> shards;

  // The crack front at [t] (0..1) and every line it has reached.
  void paintCracks(
    Canvas canvas,
    IceTones tones,
    double t, {
    double opacity = 1,
    double widthScale = 1,
    Color? core,
    Color? shade,
  }) {
    if (t <= 0 || opacity <= 0) return;
    final bool glow = shade == null ? tones.dark : false;
    final double front = reach * 1.05 * iceEaseOut(iceClamp01(t));
    final Paint p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    canvas.save();
    canvas.clipRRect(bounds);
    for (int pass = 0; pass < 2; pass++) {
      p.color = pass == 0
          ? iceAlpha(shade ?? tones.crackShade, opacity)
          : iceAlpha(core ?? tones.crack, opacity);
      for (int i = 0; i < _lines.length; i += 7) {
        final double d0 = _lines[i + 4];
        if (d0 >= front) continue;
        final double d1 = _lines[i + 5];
        final double f = d1 <= front ? 1 : (front - d0) / (d1 - d0);
        final double x0 = _lines[i], y0 = _lines[i + 1];
        final double x1 = x0 + (_lines[i + 2] - x0) * f;
        final double y1 = y0 + (_lines[i + 3] - y0) * f;
        final double w = _lines[i + 6] * widthScale;
        if (pass == 0) {
          // Light mode: the dark face beside the bright crack; dark mode: a
          // glow round it.
          p.strokeWidth = glow ? w * 3.2 : w + 0.9;
          final double off = glow ? 0 : 0.7;
          canvas.drawLine(
            Offset(x0 + off, y0 + off),
            Offset(x1 + off, y1 + off),
            p,
          );
        } else {
          p.strokeWidth = w;
          canvas.drawLine(Offset(x0, y0), Offset(x1, y1), p);
        }
      }
    }
    canvas.restore();
  }

  // The flash where the ice was struck, 0..1 over its short life.
  void paintImpact(
    Canvas canvas,
    IceTones tones,
    double t, {
    double size = 1,
  }) => paintIceImpact(canvas, tones, touch, t, size: size);
}

// A piece of shattered ice: a path round its own centre and the throw it
// leaves with. Its pose at any age is a pure function; nothing is stepped.
class IceShard {
  IceShard._({
    required this.path,
    required this.origin,
    required this.size,
    required this.vx,
    required this.vy,
    required this.spin,
    required this.tumble,
    required this.phase,
    required this.delay,
  });

  final Path path;
  final Offset origin;
  final double size;
  final double vx;
  final double vy;
  final double spin;
  final double tumble;
  final double phase;
  // Seconds after the shatter before this piece lets go.
  final double delay;

  static const double gravity = 1100;

  // Reused by every shard so a falling frame allocates no paints.
  static final Paint _fill = Paint();
  static final Paint _edge = Paint();

  // Paints the shard [age] seconds after the shatter. [fill] is the ice it
  // was cut from; [life] is when it has faded out. [scale] speeds the throw
  // for a screen-sized sheet.
  void paint(
    Canvas canvas,
    IceTones t,
    double age, {
    required Color fill,
    double life = 0.66,
    double scale = 1,
    Image? image,
    Rect? imageDst,
  }) {
    final double a = age - delay;
    if (a >= life) return;
    final double fly = math.max(0, a);
    final double x = origin.dx + vx * scale * fly;
    final double y =
        origin.dy + vy * scale * fly + 0.5 * gravity * scale * fly * fly;
    final double turn = spin * fly;
    final double tum = math.cos(tumble * fly + phase);
    // How squarely the face catches the light as it tumbles.
    final double lit = math
        .pow(math.max(0, math.sin(tumble * fly + phase)), 8)
        .toDouble();
    final double fade = 1 - iceSpan(a, life * 0.55, life);
    canvas.save();
    canvas.translate(x, y);
    canvas.rotate(turn);
    // Pieces shrink as they fall away, so the eye reads depth, not litter.
    final double shrink = 1 - 0.4 * iceSpan(a, 0, life);
    canvas.scale(shrink, (a <= 0 ? 1 : 0.25 + 0.75 * tum.abs()) * shrink);
    if (image != null && imageDst != null) {
      canvas.save();
      canvas.clipPath(path);
      canvas.translate(-origin.dx, -origin.dy);
      _fill
        ..blendMode = BlendMode.srcOver
        ..filterQuality = FilterQuality.low
        ..color = Color.fromRGBO(0, 0, 0, fade);
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        imageDst,
        _fill,
      );
      canvas.restore();
    } else {
      _fill
        ..blendMode = BlendMode.srcOver
        ..color = iceAlpha(fill, fade);
      canvas.drawPath(path, _fill);
    }
    _edge
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9 + 0.6 * lit
      ..blendMode = BlendMode.srcOver
      // A light shard needs a blue edge to show on a pale ground.
      ..color = t.dark
          ? iceAlpha(t.glint, fade * (0.5 + 0.5 * lit))
          : iceAlpha(Color.lerp(t.crackShade, t.glint, lit)!, fade * 0.9);
    canvas.drawPath(path, _edge);
    if (a > 0 && lit > 0.25 && size < 40) {
      _fill
        ..color = iceAlpha(t.glint, fade * lit * 0.3)
        ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver;
      canvas.drawPath(path, _fill);
    }
    canvas.restore();
    // A star glint off a sharp corner at the brightest moment.
    if (a > 0 && lit > 0.8 && size > 6) {
      final double g = (lit - 0.8) / 0.2 * fade;
      final Paint gp = _edge
        ..color = iceAlpha(t.glint, g)
        ..strokeWidth = 1
        ..strokeCap = StrokeCap.round
        ..blendMode = t.dark ? BlendMode.plus : BlendMode.srcOver;
      paintIceStar(
        canvas,
        Offset(x, y),
        3 + size * 0.3,
        gp..style = PaintingStyle.fill,
      );
    }
  }
}

// The press on a control: the ice cracks from the touch, holds a beat,
// shatters into shards that fall and spin with glints, and frost creeps back
// over the bare ice. All of it is a function of seconds since the press.
class IcePress {
  IcePress({
    required RRect bounds,
    required Offset touch,
    int seed = 1,
    this.deep = false,
  }) : fracture = IceFracture(
         bounds: bounds,
         touch: touch,
         seed: seed,
         rays: (7 + bounds.width / 60).round().clamp(8, 13),
         rings: (bounds.outerRect.longestSide / 45).round().clamp(4, 7),
       ),
       _dust = _makeDust(touch, seed);

  final IceFracture fracture;
  // Glacier ice (the filled button, the Log gem): its cracks and shards take
  // the slab's own colour, which is dark by day and pale by night.
  final bool deep;
  final Float32List _dust;
  final Float32List _dustPts = Float32List(_dustCount * 2);

  static const int _dustCount = 16;

  // Seconds.
  static const double crackEnd = 0.14;
  static const double shatterAt = 0.24;
  static const double refreezeFrom = 0.34;
  static const double duration = 1.05;

  static Float32List _makeDust(Offset touch, int seed) {
    final IceRng r = IceRng(seed ^ 0xD5);
    final Float32List d = Float32List(_dustCount * 4);
    for (int i = 0; i < _dustCount; i++) {
      final double a = r.range(0, math.pi * 2);
      final double s = r.range(40, 140);
      d[i * 4] = math.cos(a) * s;
      d[i * 4 + 1] = math.sin(a) * s - r.range(20, 60);
      d[i * 4 + 2] = r.range(0.25, 0.5);
      d[i * 4 + 3] = r.range(0.8, 1.6);
    }
    return d;
  }

  // How grown the control's frost is at [s]: gone once it shatters, then
  // creeping back.
  static double frostAt(double s) {
    if (s < shatterAt) return 1;
    if (s < refreezeFrom) return 0;
    return iceEaseInOut(iceSpan(s, refreezeFrom, duration));
  }

  // The control's jolt on impact, in pt.
  static Offset joltAt(double s) {
    if (s > 0.18) return Offset.zero;
    final double d = math.exp(-s * 28);
    return Offset(math.sin(s * 160) * 1.6 * d, math.cos(s * 120) * 0.6 * d);
  }

  // Over the control: cracks, the impact flash.
  void paintOnControl(Canvas canvas, IceTones t, double s) {
    if (s < shatterAt + 0.02) {
      final double crack = iceSpan(s, 0, crackEnd);
      final double hold = iceSpan(s, crackEnd, shatterAt);
      fracture.paintCracks(
        canvas,
        t,
        crack,
        widthScale: 1 + 0.25 * hold,
        // Pale glacier ice by night cracks dark, with a bright face beside.
        core: deep && t.dark ? const Color(0xFF0E3A57) : null,
        shade: deep && t.dark ? const Color(0xCCFFFFFF) : null,
      );
    }
    // On a small control the flash would hide its glyph: keep it small.
    fracture.paintImpact(
      canvas,
      t,
      iceSpan(s, 0, 0.22),
      size: math.min(1, fracture.bounds.outerRect.shortestSide / 90),
    );
  }

  // The particle layer: shards and a puff of ice dust, free of the control.
  void paintParticles(Canvas canvas, IceTones t, double s) {
    if (s >= shatterAt) {
      final double age = s - shatterAt;
      final Color f = deep
          ? iceAlpha(Color.lerp(t.deepBottom, t.deepTop, 0.4)!, 0.62)
          : t.shard;
      for (final IceShard shard in fracture.shards) {
        shard.paint(canvas, t, age, fill: f);
      }
    }
    final Offset o = fracture.touch;
    int k = 0;
    for (int i = 0; i < _dustCount; i++) {
      final double life = _dust[i * 4 + 2];
      final double a = s - 0.04;
      if (a < 0 || a > life) {
        _dustPts[k++] = -1e4;
        _dustPts[k++] = -1e4;
        continue;
      }
      _dustPts[k++] = o.dx + _dust[i * 4] * a;
      _dustPts[k++] = o.dy + _dust[i * 4 + 1] * a + 0.5 * 600 * a * a;
    }
    IceShard._edge
      ..style = PaintingStyle.fill
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..blendMode = BlendMode.srcOver
      ..color = iceAlpha(
        t.dark ? t.glint : t.dustShade,
        1 - iceSpan(s, 0.2, 0.5),
      );
    canvas.drawRawPoints(PointMode.points, _dustPts, IceShard._edge);
  }
}

// The flash where ice is struck at [touch], 0..1 over its short life.
void paintIceImpact(
  Canvas canvas,
  IceTones tones,
  Offset touch,
  double t, {
  double size = 1,
}) {
  if (t <= 0 || t >= 1) return;
  final double a = 1 - t;
  final double r = (4 + 14 * iceEaseOut(t)) * size;
  final Paint p = Paint()
    ..color = iceAlpha(tones.glint, a * 0.9)
    ..strokeCap = StrokeCap.round
    ..strokeWidth = 1.2 * size
    ..blendMode = tones.dark ? BlendMode.plus : BlendMode.srcOver;
  for (int k = 0; k < 4; k++) {
    final double ang = k * math.pi / 4 + 0.2;
    final double l = k.isEven ? r : r * 0.55;
    final Offset d = Offset(math.cos(ang), math.sin(ang)) * l;
    canvas.drawLine(touch - d, touch + d, p);
  }
  p.style = PaintingStyle.fill;
  canvas.drawCircle(touch, (2.6 + 2 * (1 - t)) * size, p);
  p
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1 * size
    ..color = iceAlpha(tones.glint, a * 0.5);
  canvas.drawCircle(touch, r * 0.8, p);
}
