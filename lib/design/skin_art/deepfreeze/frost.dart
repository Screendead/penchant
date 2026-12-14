import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'ice_kit.dart';

// Window frost: dendrites that branch at sixty degrees, as ice does, curling
// as they grow. The geometry is built once from a seed; each segment carries
// the moment (0..1 of the growth) it is reached, so the same geometry paints
// every frame of the growth and, cached as a Picture, the static result.
class FrostGeometry {
  FrostGeometry._(this._seg, this.count);

  // Segments laid out as [stride] floats each: x0, y0, x1, y1, the growth at
  // which the segment starts and ends (0..1), and its width.
  FrostGeometry.raw(Float32List seg) : this._(seg, seg.length ~/ stride);

  static const int stride = _stride;

  // x0, y0, x1, y1, birth start, birth end, width.
  static const int _stride = 7;
  final Float32List _seg;
  final int count;

  // Ferns from [origins], each with its heading in radians and its length.
  factory FrostGeometry.ferns(
    List<({Offset at, double angle, double length})> origins, {
    required int seed,
    double width = 1.4,
    int maxSegments = 2400,
    double curl = 0.5,
    bool Function(double x, double y)? inside,
  }) {
    final _Builder b = _Builder(maxSegments, IceRng(seed), inside);
    double longest = 1;
    for (final o in origins) {
      longest = math.max(longest, o.length);
    }
    for (final o in origins) {
      b.stem(
        o.at.dx,
        o.at.dy,
        o.angle,
        o.length,
        width,
        3,
        0,
        // Every fern reaches its tip at growth 1, the longest at full speed.
        1 / longest,
        b.rng.signed() * curl,
      );
    }
    return FrostGeometry._(b.seg, b.n);
  }

  // Frost that keeps to a band [band] wide inside the edge of [shape]:
  // plumes from each corner run along the edges, and a large surface gets
  // more along its sides. Nothing grows into the middle, where content sits.
  factory FrostGeometry.band(
    RRect shape, {
    required int seed,
    required double band,
    double width = 1.1,
    double density = 1,
    int corners = 0xF,
  }) {
    final IceRng r = IceRng(seed ^ 0xBA);
    final RRect inner = shape.deflate(band);
    final RRect outer = shape.inflate(0.5);
    final Rect b = shape.outerRect;
    // Corners hold no content: frost may fan out further there.
    final bool round = shape.tlRadiusX >= b.shortestSide / 2 - 1;
    // Words start at the left, so the right-hand corners have more room.
    final double zone = round ? 0 : band * 2.6;
    final double wide = round ? 0 : math.min(band * 4.2, b.shortestSide * 0.45);
    bool inside(double x, double y) {
      final Offset o = Offset(x, y);
      if (!outer.contains(o)) return false;
      if (inner.isEmpty || !inner.contains(o)) return true;
      if ((o - b.topLeft).distanceSquared < zone * zone ||
          (o - b.bottomLeft).distanceSquared < zone * zone ||
          (o - b.topRight).distanceSquared < wide * wide ||
          (o - b.bottomRight).distanceSquared < wide * wide) {
        return true;
      }
      return false;
    }

    final List<({Offset at, double angle, double length})> o =
        <({Offset at, double angle, double length})>[];
    // Corners: a plume along each edge leaving the corner, tilted a little
    // inward so its barbs feather into the band.
    final double cr = math.max(shape.tlRadiusX, 2) * 0.45;
    final List<(Offset, double, double)> cs = <(Offset, double, double)>[
      (b.topLeft + Offset(cr, cr), 0, math.pi / 2),
      (b.topRight + Offset(-cr, cr), math.pi, math.pi / 2),
      (b.bottomRight + Offset(-cr, -cr), math.pi, -math.pi / 2),
      (b.bottomLeft + Offset(cr, -cr), 0, -math.pi / 2),
    ];
    final double reach = math.min(b.shortestSide, 160) * 0.9;
    // Heading along an edge ([dx], [dy] a unit axis), tilted [tilt] towards
    // the inside ([ix], [iy]).
    double heading(double dx, double dy, double ix, double iy, double tilt) =>
        math.atan2(
          dy * math.cos(tilt) + iy * math.sin(tilt),
          dx * math.cos(tilt) + ix * math.sin(tilt),
        );
    for (int i = 0; i < 4; i++) {
      if (corners & (1 << i) == 0) continue;
      final (Offset c, double h, double v) = cs[i];
      final double ix = h == 0 ? 1 : -1, iy = v > 0 ? 1 : -1;
      o.add((
        at: c,
        angle: heading(ix, 0, 0, iy, r.range(0.12, 0.3)),
        length: reach * r.range(0.5, 0.9),
      ));
      o.add((
        at: c,
        angle: heading(0, iy, ix, 0, r.range(0.12, 0.3)),
        length: reach * r.range(0.35, 0.7),
      ));
      // A feathered plume fanning into the corner.
      if (!round) {
        final double z = ix < 0 ? wide : zone;
        for (int k = 0; k < (ix < 0 ? 3 : 1); k++) {
          o.add((
            at: c,
            angle: math.atan2(iy, ix) + r.signed() * 0.45,
            length: z * 1.35,
          ));
        }
      }
    }
    // Along the long sides of a large surface.
    final double perimeter = 2 * (b.width + b.height);
    final int extra = ((perimeter / 140) * density).floor();
    for (int k = 0; k < extra; k++) {
      final bool top = r.chance(0.6);
      final Offset at = Offset(
        b.left + b.width * (0.15 + 0.7 * r.next()),
        top ? b.top + 1.5 : b.bottom - 1.5,
      );
      o.add((
        at: at,
        angle: heading(
          r.chance(0.5) ? 1 : -1,
          0,
          0,
          top ? 1 : -1,
          r.range(0.15, 0.4),
        ),
        length: math.min(b.width * 0.3, 70) * r.range(0.5, 1),
      ));
    }
    return FrostGeometry.ferns(
      o,
      seed: seed,
      width: width,
      curl: 0.25,
      inside: inside,
    );
  }

  // Ferns reaching in from the corners of [rect], [reach] long at most.
  factory FrostGeometry.corners(
    Rect rect, {
    required int seed,
    double reach = 40,
    double width = 1.2,
    int corners = 0xF,
    int perCorner = 3,
    double inset = 0,
  }) {
    final IceRng r = IceRng(seed ^ 0x51);
    final List<({Offset at, double angle, double length})> o =
        <({Offset at, double angle, double length})>[];
    final List<(Offset, double)> cs = <(Offset, double)>[
      (rect.topLeft, math.pi / 4),
      (rect.topRight, math.pi * 3 / 4),
      (rect.bottomRight, -math.pi * 3 / 4),
      (rect.bottomLeft, -math.pi / 4),
    ];
    for (int i = 0; i < 4; i++) {
      if (corners & (1 << i) == 0) continue;
      final (Offset c, double a) = cs[i];
      final int n = perCorner + (r.chance(0.5) ? 1 : 0) - (i.isOdd ? 1 : 0);
      for (int k = 0; k < n; k++) {
        final double spread = n == 1 ? 0 : (k / (n - 1) - 0.5) * 0.95;
        o.add((
          at: c + Offset(math.cos(a), math.sin(a)) * (inset + r.range(0, 2)),
          angle: a + spread + r.signed() * 0.12,
          length: reach * r.range(0.45, 1) * (1 - spread.abs() * 0.35),
        ));
      }
    }
    return FrostGeometry.ferns(o, seed: seed, width: width, curl: 0.35);
  }

  // Ferns rising in from every edge of [rect]: the screen's breath of frost
  // and the full-screen freeze.
  factory FrostGeometry.edges(
    Rect rect, {
    required int seed,
    double reach = 120,
    double spacing = 46,
    double width = 1.5,
    int maxSegments = 9000,
  }) {
    final IceRng r = IceRng(seed ^ 0xE0);
    final List<({Offset at, double angle, double length})> o =
        <({Offset at, double angle, double length})>[];
    void edge(Offset a, Offset b, double inward) {
      final double len = (b - a).distance;
      final int n = math.max(1, (len / spacing).round());
      for (int i = 0; i < n; i++) {
        final double f = (i + r.range(0.1, 0.9)) / n;
        o.add((
          at: Offset.lerp(a, b, f)!,
          angle: inward + r.signed() * 0.7,
          length: reach * r.range(0.35, 1),
        ));
      }
    }

    edge(rect.topLeft, rect.topRight, math.pi / 2);
    edge(rect.topRight, rect.bottomRight, math.pi);
    edge(rect.bottomRight, rect.bottomLeft, -math.pi / 2);
    edge(rect.bottomLeft, rect.topLeft, 0);
    return FrostGeometry.ferns(
      o,
      seed: seed,
      width: width,
      maxSegments: maxSegments,
      curl: 0.6,
    );
  }

  // Draws every segment reached by [growth] (0..1); the growing tip of each
  // is cut where the growth stands. [shade] is drawn first, wider, so frost
  // reads on a pale ground (blue) or glows on a dark one.
  void paint(
    Canvas canvas,
    double growth, {
    required Color core,
    required Color shade,
    double shadeWidth = 2.2,
    double scale = 1,
  }) {
    if (growth <= 0 || count == 0) return;
    final Paint p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    for (int pass = 0; pass < 2; pass++) {
      p.color = pass == 0 ? shade : core;
      for (int i = 0; i < count; i++) {
        final int o = i * _stride;
        final double b0 = _seg[o + 4];
        if (b0 >= growth) continue;
        final double b1 = _seg[o + 5];
        final double x0 = _seg[o], y0 = _seg[o + 1];
        double x1 = _seg[o + 2], y1 = _seg[o + 3];
        if (b1 > growth) {
          final double f = (growth - b0) / (b1 - b0);
          x1 = x0 + (x1 - x0) * f;
          y1 = y0 + (y1 - y0) * f;
        }
        final double w = _seg[o + 6] * scale;
        p.strokeWidth = pass == 0 ? w * shadeWidth + 0.6 : w;
        canvas.drawLine(Offset(x0, y0), Offset(x1, y1), p);
      }
    }
  }

  Picture record({
    required Color core,
    required Color shade,
    double shadeWidth = 2.2,
  }) {
    final PictureRecorder rec = PictureRecorder();
    paint(Canvas(rec), 1, core: core, shade: shade, shadeWidth: shadeWidth);
    return rec.endRecording();
  }
}

class _Builder {
  _Builder(this.max, this.rng, [this.inside])
    : seg = Float32List(max * FrostGeometry._stride);

  final int max;
  final IceRng rng;
  // Where frost may grow; a stem stops where it would leave.
  final bool Function(double x, double y)? inside;
  final Float32List seg;
  int n = 0;

  void add(
    double x0,
    double y0,
    double x1,
    double y1,
    double b0,
    double b1,
    double w,
  ) {
    if (n >= max) return;
    final int o = n * FrostGeometry._stride;
    seg[o] = x0;
    seg[o + 1] = y0;
    seg[o + 2] = x1;
    seg[o + 3] = y1;
    seg[o + 4] = b0;
    seg[o + 5] = b1;
    seg[o + 6] = w;
    n++;
  }

  // A stem from (x, y) heading [angle]; side branches leave it at sixty
  // degrees, shorter towards the tip, alternating sides like a fern.
  void stem(
    double x,
    double y,
    double angle,
    double length,
    double width,
    int depth,
    double birth,
    double birthPerPx,
    double curl,
  ) {
    if (length < 1.6 || n >= max) return;
    final int steps = math.max(2, (length / (depth >= 2 ? 6 : 4)).round());
    final double step = length / steps;
    double a = angle;
    double cx = x, cy = y, b = birth;
    bool side = rng.chance(0.5);
    for (int k = 0; k < steps; k++) {
      final double f = k / steps;
      a += curl * step / length + rng.signed() * 0.05;
      final double nx = cx + math.cos(a) * step;
      final double ny = cy + math.sin(a) * step;
      final double nb = b + step * birthPerPx;
      final double w = width * (1 - 0.7 * f);
      if (inside != null && !inside!(nx, ny)) return;
      add(cx, cy, nx, ny, b, nb, w);
      if (k > 0 || depth < 3) {
        final double remain = length * (1 - f);
        if (depth > 0 && rng.chance(depth >= 2 ? 0.8 : 0.65)) {
          final double sub = remain * rng.range(0.32, 0.55);
          final double turn = math.pi / 3 * (side ? 1 : -1);
          stem(
            cx,
            cy,
            a + turn + rng.signed() * 0.1,
            sub,
            w * 0.62,
            depth - 1,
            b,
            birthPerPx * 1.15,
            curl * 0.6 + rng.signed() * 0.2,
          );
          // Dendrites often branch on both sides at once.
          if (rng.chance(depth >= 2 ? 0.55 : 0.35)) {
            stem(
              cx,
              cy,
              a - turn + rng.signed() * 0.1,
              sub * rng.range(0.7, 1),
              w * 0.6,
              depth - 1,
              b,
              birthPerPx * 1.15,
              curl * 0.6 + rng.signed() * 0.2,
            );
          }
          side = !side;
        } else if (depth == 0 && rng.chance(0.5)) {
          // Feathers: tiny barbs on the finest twigs.
          final double fl = rng.range(1.2, 2.8);
          final double fa = a + math.pi / 3 * (side ? 1 : -1);
          add(
            cx,
            cy,
            cx + math.cos(fa) * fl,
            cy + math.sin(fa) * fl,
            b,
            b + fl * birthPerPx,
            w * 0.7,
          );
          side = !side;
        }
      }
      cx = nx;
      cy = ny;
      b = nb;
    }
  }
}

// The fine grain of frost over a surface: specks and short hairlines, one
// draw call each from preallocated lists.
class FrostGrain {
  factory FrostGrain(Rect rect, {required int seed, double density = 1}) {
    final IceRng r = IceRng(seed ^ 0x6A);
    final double area = rect.width * rect.height;
    final int specks = (area / 70 * density).round().clamp(0, 6000);
    final int hairs = (area / 420 * density).round().clamp(0, 1200);
    final Float32List pts = Float32List(specks * 2);
    for (int i = 0; i < specks; i++) {
      // Denser towards the edges, where frost starts.
      double u = r.next(), v = r.next();
      if (r.chance(0.55)) {
        final double e = math.pow(r.next(), 2.2).toDouble() * 0.5;
        switch ((r.next() * 4).floor()) {
          case 0:
            u = e;
          case 1:
            u = 1 - e;
          case 2:
            v = e;
          default:
            v = 1 - e;
        }
      }
      pts[i * 2] = rect.left + u * rect.width;
      pts[i * 2 + 1] = rect.top + v * rect.height;
    }
    final Float32List lines = Float32List(hairs * 4);
    for (int i = 0; i < hairs; i++) {
      final double x = rect.left + r.next() * rect.width;
      final double y = rect.top + r.next() * rect.height;
      // Hairlines lie along the three axes of the ice lattice.
      final double a = (r.next() * 3).floor() * math.pi / 3 + r.signed() * 0.08;
      final double l = r.range(1.5, 4.5);
      lines[i * 4] = x;
      lines[i * 4 + 1] = y;
      lines[i * 4 + 2] = x + math.cos(a) * l;
      lines[i * 4 + 3] = y + math.sin(a) * l;
    }
    return FrostGrain._(pts, lines);
  }

  FrostGrain._(this._pts, this._lines);

  final Float32List _pts;
  final Float32List _lines;

  void paint(Canvas canvas, Color color, {double opacity = 1}) {
    final Paint p = Paint()
      ..color = iceAlpha(color, opacity)
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.1;
    canvas.drawRawPoints(PointMode.points, _pts, p);
    p
      ..strokeWidth = 0.7
      ..color = iceAlpha(color, opacity * 0.75);
    canvas.drawRawPoints(PointMode.lines, _lines, p);
  }
}
