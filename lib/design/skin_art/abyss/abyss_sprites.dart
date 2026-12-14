import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

// Every soft light in Abyss is a pre-rendered white sprite tinted per draw, so
// a frame never blurs: one atlas of small sprites (drawn in batches with
// drawRawAtlas), a tiling caustic texture, a light-shaft texture, and
// nine-slice rim glows per corner radius. Each is made once, on first use.
abstract final class AbyssSprites {
  static const double _s = 64;

  // Source rects in [atlas].
  static const Rect glowSrc = Rect.fromLTWH(0, 0, _s, _s);
  static const Rect coreSrc = Rect.fromLTWH(_s, 0, _s, _s);
  static const Rect bubbleSrc = Rect.fromLTWH(_s * 2, 0, _s, _s);
  static const Rect flareSrc = Rect.fromLTWH(_s * 3, 0, _s, _s);
  // A swimming bell seen from the side, opening downward (+y).
  static const Rect bellSrc = Rect.fromLTWH(_s * 4, 0, _s, _s);
  static const double half = _s / 2;

  static ui.Image? _atlas;
  static ui.Image get atlas => _atlas ??= _makeAtlas();

  static ui.Image? _caustics;
  static ui.Image get caustics => _caustics ??= _makeCaustics();
  static const double causticTile = 256;

  static ui.Image? _beam;
  static ui.Image get beam => _beam ??= _makeBeam();

  static final Map<int, ui.Image> _rims = <int, ui.Image>{};
  // How far a rim glow reaches past the shape's edge.
  static const double rimReach = 16;

  // A blurred outline of a rounded rectangle of [radius], for drawImageNine:
  // the destination is the shape's rect inflated by [rimReach], the centre
  // slice [rimCentre].
  static ui.Image rimGlow(double radius) {
    final int key = radius.round().clamp(0, 400);
    return _rims[key] ??= _makeRim(key.toDouble());
  }

  static Rect rimCentre(double radius) {
    final double c = rimReach + radius.roundToDouble().clamp(0, 400);
    return Rect.fromLTWH(c, c, 4, 4);
  }

  // Draws [radius]'s rim glow around [rect] at [opacity], tinted [color].
  static void drawRim(
    Canvas canvas,
    RRect shape,
    Color color,
    double opacity,
    Paint scratch,
  ) {
    if (opacity <= 0.004) return;
    final double r = math.min(shape.tlRadiusX, shape.shortestSide / 2);
    final Rect dst = shape.outerRect.inflate(rimReach);
    final double minSide = 2 * (rimReach + r.roundToDouble()) + 0.01;
    scratch
      ..blendMode = BlendMode.plus
      ..colorFilter = ColorFilter.mode(
        color.withValues(alpha: color.a * opacity.clamp(0, 1)),
        BlendMode.modulate,
      );
    canvas.drawImageNine(
      rimGlow(r),
      rimCentre(r),
      dst.width < minSide || dst.height < minSide
          ? Rect.fromCenter(
              center: dst.center,
              width: math.max(dst.width, minSide),
              height: math.max(dst.height, minSide),
            )
          : dst,
      scratch,
    );
    scratch
      ..colorFilter = null
      ..blendMode = BlendMode.srcOver;
  }

  static ui.Image _makeAtlas() {
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    const Offset centre = Offset(half, half);
    // A Gaussian falloff: brightness exp(-(r/0.42)^2), fading to zero at the
    // sprite's edge so tiles never show a square.
    final List<double> stops = <double>[0, .12, .25, .38, .52, .66, .8, 1];
    c.drawRect(
      glowSrc,
      Paint()
        ..shader = ui.Gradient.radial(centre, half, <Color>[
          for (final double s in stops)
            Color.fromRGBO(
              255,
              255,
              255,
              math.exp(-math.pow(s / 0.42, 2)) * (1 - s * s * s),
            ),
        ], stops),
    );
    // A small hot core with a soft edge.
    final Offset coreAt = centre + const Offset(_s, 0);
    c.drawCircle(
      coreAt,
      half,
      Paint()
        ..shader = ui.Gradient.radial(
          coreAt,
          half,
          const <Color>[
            Color(0xFFFFFFFF),
            Color(0xFFFFFFFF),
            Color(0x66FFFFFF),
            Color(0x00FFFFFF),
          ],
          const <double>[0, 0.28, 0.5, 1],
        ),
    );
    // A bubble: a thin bright skin, a faint body, a highlight crescent.
    final Offset b = centre + const Offset(_s * 2, 0);
    c.drawCircle(b, 26, Paint()..color = const Color(0x14FFFFFF));
    c.drawCircle(
      b,
      26,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..color = const Color(0xD9FFFFFF),
    );
    c.drawArc(
      Rect.fromCircle(center: b, radius: 19),
      math.pi * 1.05,
      math.pi * 0.5,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 4
        ..color = const Color(0xCCFFFFFF),
    );
    c.drawCircle(
      b + const Offset(9, 10),
      3,
      Paint()..color = const Color(0x80FFFFFF),
    );
    // A four-point flare for a plankton cell lighting up.
    final Offset f = centre + const Offset(_s * 3, 0);
    final Paint ray = Paint()
      ..shader = ui.Gradient.radial(
        f,
        half,
        const <Color>[Color(0xFFFFFFFF), Color(0x40FFFFFF), Color(0x00FFFFFF)],
        const <double>[0, 0.35, 1],
      );
    for (final double a in <double>[0, math.pi / 2]) {
      c.save();
      c.translate(f.dx, f.dy);
      c.rotate(a);
      c.drawOval(const Rect.fromLTWH(-half, -2.2, _s, 4.4), ray);
      c.restore();
    }
    c.drawCircle(
      f,
      half,
      Paint()
        ..shader = ui.Gradient.radial(f, half * 0.5, const <Color>[
          Color(0xFFFFFFFF),
          Color(0x00FFFFFF),
        ]),
    );
    // A bell: a translucent cup with a lit rim and a glow inside.
    final Offset bc = centre + const Offset(_s * 4, 0);
    final Path cup = Path()
      ..moveTo(bc.dx - 20, bc.dy + 16)
      ..cubicTo(
        bc.dx - 24,
        bc.dy - 30,
        bc.dx + 24,
        bc.dy - 30,
        bc.dx + 20,
        bc.dy + 16,
      )
      ..quadraticBezierTo(bc.dx + 14, bc.dy + 10, bc.dx + 10, bc.dy + 14)
      ..quadraticBezierTo(bc.dx, bc.dy + 8, bc.dx - 10, bc.dy + 14)
      ..quadraticBezierTo(bc.dx - 14, bc.dy + 10, bc.dx - 20, bc.dy + 16)
      ..close();
    c.drawPath(
      cup,
      Paint()
        ..shader = ui.Gradient.radial(
          bc + const Offset(0, -8),
          26,
          const <Color>[Color(0x99FFFFFF), Color(0x26FFFFFF)],
        ),
    );
    c.drawPath(
      cup,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = const Color(0xE6FFFFFF),
    );
    return rec.endRecording().toImageSync(_s.toInt() * 5, _s.toInt());
  }

  // A tiling net of bright filaments: the edges of a jittered Voronoi diagram,
  // softened, as light focused by a wavy surface draws on the deep.
  static ui.Image _makeCaustics() {
    const int n = 7;
    const double t = causticTile;
    const double cell = t / n;
    final math.Random r = math.Random(7019);
    final List<Offset> seeds = <Offset>[
      for (int j = 0; j < n; j++)
        for (int i = 0; i < n; i++)
          Offset(
            (i + 0.05 + 0.9 * r.nextDouble()) * cell,
            (j + 0.05 + 0.9 * r.nextDouble()) * cell,
          ),
    ];
    final List<Offset> all = <Offset>[
      for (int dy = -1; dy <= 1; dy++)
        for (int dx = -1; dx <= 1; dx++)
          for (final Offset s in seeds) s + Offset(dx * t, dy * t),
    ];
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final Paint soft = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..color = const Color(0x38FFFFFF)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3.5);
    final Paint fine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.5);
    final Paint knot = Paint()
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5);
    for (final Offset s in seeds) {
      List<Offset> poly = <Offset>[
        s + const Offset(-t, -t),
        s + const Offset(t, -t),
        s + const Offset(t, t),
        s + const Offset(-t, t),
      ];
      for (final Offset o in all) {
        if (o == s || (o - s).distance > cell * 3) continue;
        poly = _clipHalf(poly, s, o);
      }
      Offset centroid = Offset.zero;
      for (final Offset p in poly) {
        centroid += p;
      }
      centroid = centroid / poly.length.toDouble();
      final List<Offset> v = <Offset>[
        for (final Offset p in poly) centroid + (p - centroid) * 0.96,
      ];
      // Each side of the cell, rounded into the next, with its own weight:
      // the filaments of a caustic are never even.
      final int k = v.length;
      Offset mid(int i) => (v[i % k] + v[(i + 1) % k]) / 2;
      for (int i = 0; i < k; i++) {
        final Offset a = mid(i), ctl = v[(i + 1) % k], b = mid(i + 1);
        final Path seg = Path()
          ..moveTo(a.dx, a.dy)
          ..quadraticBezierTo(ctl.dx, ctl.dy, b.dx, b.dy);
        final double w = 0.8 + 1.8 * r.nextDouble();
        soft.strokeWidth = 3 + 3 * w;
        fine
          ..strokeWidth = w
          ..color = Color.fromRGBO(255, 255, 255, 0.45 + 0.55 * r.nextDouble());
        for (int dy = -1; dy <= 1; dy++) {
          for (int dx = -1; dx <= 1; dx++) {
            final Path moved = seg.shift(Offset(dx * t, dy * t));
            c.drawPath(moved, soft);
            c.drawPath(moved, fine);
          }
        }
        // Light pools where filaments meet.
        knot.color = Color.fromRGBO(255, 255, 255, 0.25 + 0.3 * r.nextDouble());
        for (int dy = -1; dy <= 1; dy++) {
          for (int dx = -1; dx <= 1; dx++) {
            c.drawCircle(ctl + Offset(dx * t, dy * t), 2.6, knot);
          }
        }
      }
    }
    return rec.endRecording().toImageSync(t.toInt(), t.toInt());
  }

  // Keeps the part of [poly] nearer [s] than [o].
  static List<Offset> _clipHalf(List<Offset> poly, Offset s, Offset o) {
    final Offset m = (s + o) / 2;
    final Offset nrm = o - s;
    double side(Offset p) =>
        (p.dx - m.dx) * nrm.dx + (p.dy - m.dy) * nrm.dy; // <= 0 keeps
    final List<Offset> out = <Offset>[];
    for (int i = 0; i < poly.length; i++) {
      final Offset a = poly[i];
      final Offset b = poly[(i + 1) % poly.length];
      final double sa = side(a), sb = side(b);
      if (sa <= 0) out.add(a);
      if ((sa <= 0) != (sb <= 0)) {
        out.add(Offset.lerp(a, b, sa / (sa - sb))!);
      }
    }
    return out;
  }

  // A shaft of light: soft across, fading along its length.
  static ui.Image _makeBeam() {
    const double w = 64, h = 512;
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    const Rect all = Rect.fromLTWH(0, 0, w, h);
    c.saveLayer(all, Paint());
    c.drawRect(
      all,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(w, 0),
          const <Color>[
            Color(0x00FFFFFF),
            Color(0x66FFFFFF),
            Color(0xFFFFFFFF),
            Color(0x66FFFFFF),
            Color(0x00FFFFFF),
          ],
          const <double>[0, 0.25, 0.5, 0.75, 1],
        ),
    );
    c.drawRect(
      all,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, h),
          const <Color>[
            Color(0x00FFFFFF),
            Color(0xFFFFFFFF),
            Color(0x80FFFFFF),
            Color(0x00FFFFFF),
          ],
          const <double>[0, 0.08, 0.45, 1],
        ),
    );
    c.restore();
    return rec.endRecording().toImageSync(w.toInt(), h.toInt());
  }

  static ui.Image _makeRim(double radius) {
    const double reach = rimReach;
    final double size = 2 * (reach + radius) + 4;
    final ui.PictureRecorder rec = ui.PictureRecorder();
    final Canvas c = Canvas(rec);
    final RRect shape = RRect.fromRectAndRadius(
      Rect.fromLTWH(reach, reach, size - 2 * reach, size - 2 * reach),
      Radius.circular(radius),
    );
    c.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFFFFFFFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6.5),
    );
    c.drawRRect(
      shape,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0x99FFFFFF)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );
    return rec.endRecording().toImageSync(size.ceil(), size.ceil());
  }
}

// A reusable batch of atlas sprites for one drawRawAtlas call. Buffers are
// allocated once at [capacity]; add() past it is ignored.
class AbyssSpriteBatch {
  AbyssSpriteBatch(this.capacity)
    : _xf = Float32List(capacity * 4),
      _src = Float32List(capacity * 4),
      _col = Int32List(capacity);

  final int capacity;
  final Float32List _xf;
  final Float32List _src;
  final Int32List _col;
  int _n = 0;
  final Paint _paint = Paint()..blendMode = BlendMode.plus;

  int get length => _n;
  void clear() => _n = 0;

  // A sprite from [src] centred at (x, y), [size] points across, turned by
  // [rotation] radians, tinted [argb] (alpha included).
  void add(
    Rect src,
    double x,
    double y,
    double size,
    int argb, {
    double rotation = 0,
  }) {
    if (_n >= capacity || (argb >>> 24) == 0 || size <= 0) return;
    final double scale = size / src.width;
    final double scos = math.cos(rotation) * scale;
    final double ssin = math.sin(rotation) * scale;
    final double ax = src.width / 2, ay = src.height / 2;
    final int i = _n * 4;
    _xf[i] = scos;
    _xf[i + 1] = ssin;
    _xf[i + 2] = x - scos * ax + ssin * ay;
    _xf[i + 3] = y - ssin * ax - scos * ay;
    _src[i] = src.left;
    _src[i + 1] = src.top;
    _src[i + 2] = src.right;
    _src[i + 3] = src.bottom;
    _col[_n] = argb;
    _n++;
  }

  // Draws and clears the batch, added light (plus) unless [blend] says other.
  void flush(Canvas canvas, {BlendMode blend = BlendMode.plus}) {
    if (_n == 0) return;
    _paint.blendMode = blend;
    canvas.drawRawAtlas(
      AbyssSprites.atlas,
      Float32List.sublistView(_xf, 0, _n * 4),
      Float32List.sublistView(_src, 0, _n * 4),
      Int32List.sublistView(_col, 0, _n),
      BlendMode.modulate,
      null,
      _paint,
    );
    _n = 0;
  }
}

// [c] at [alpha] (0..1) as an ARGB int, without allocating a Color.
int abyssArgb(Color c, double alpha) {
  final int a = (c.a * alpha.clamp(0.0, 1.0) * 255).round();
  return (a << 24) | (c.toARGB32() & 0x00FFFFFF);
}
