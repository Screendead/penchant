import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_shapes.dart';
import 'package:tracker/design/skin_art/bloom/flower.dart';

// A vine that grows along a guide: a tapered stem with a gentle wander,
// leaves that unfurl just behind the growing tip, tendril curls and the odd
// small blossom. Geometry is computed once; [paint] draws any growth 0..1,
// and [rest] caches the grown vine as a Picture, which is all a screen
// draws once the day's growing is over.
class BloomVine {
  BloomVine(this.strands);

  final List<VineStrand> strands;
  Picture? _rest;
  BloomInks? _restInk;

  void paint(Canvas canvas, double growth, BloomInks ink) {
    if (growth >= 1) {
      canvas.drawPicture(rest(ink));
      return;
    }
    if (growth <= 0) return;
    for (final VineStrand s in strands) {
      s.paint(canvas, growth, ink);
    }
  }

  Picture rest(BloomInks ink) {
    if (_rest != null && identical(_restInk, ink)) return _rest!;
    _rest?.dispose();
    final PictureRecorder r = PictureRecorder();
    final Canvas c = Canvas(r);
    for (final VineStrand s in strands) {
      s.paint(c, 1, ink);
    }
    _restInk = ink;
    return _rest = r.endRecording();
  }

  void dispose() {
    _rest?.dispose();
    _rest = null;
  }

  // Two strands from one corner of a card, along its two edges: [seed] varies
  // the wander, the leaves and which corner (0 top left, 1 top right, 2
  // bottom right, 3 bottom left).
  factory BloomVine.card(RRect card, {required int seed, int corner = 0}) {
    final Rect o = card.outerRect;
    final double r = math.min(card.tlRadiusX, math.min(o.width, o.height) / 2);
    // Built for the top-left corner, then turned to the one asked for.
    final double along = o.width, down = o.height;
    final Path a = Path()
      ..moveTo(r - r * math.cos(math.pi / 4), r - r * math.sin(math.pi / 4))
      ..arcTo(
        Rect.fromLTWH(0, 0, 2 * r, 2 * r),
        -3 * math.pi / 4,
        math.pi / 4,
        false,
      )
      ..lineTo(math.max(r + 8, along * bloomRange(seed, 1, 0.42, 0.6)), 0);
    final Path b = Path()
      ..moveTo(r - r * math.cos(math.pi / 4), r - r * math.sin(math.pi / 4))
      ..arcTo(
        Rect.fromLTWH(0, 0, 2 * r, 2 * r),
        -3 * math.pi / 4,
        -math.pi / 4,
        false,
      )
      ..lineTo(0, math.max(r + 8, down * bloomRange(seed, 2, 0.35, 0.55)));
    final Float64List m = _cornerMatrix(corner, o);
    final Offset inside = o.center;
    return BloomVine(<VineStrand>[
      VineStrand.build(
        a.transform(m),
        seed: seed * 7 + 1,
        inside: inside,
        width: 1.9,
        leafEvery: 21,
        leafSize: 9,
        innerScale: 0.55,
        curls: 0,
        tipBud: true,
      ),
      VineStrand.build(
        b.transform(m),
        seed: seed * 7 + 2,
        inside: inside,
        width: 1.7,
        leafEvery: 22,
        leafSize: 8.5,
        innerScale: 0.55,
        curls: 0,
        start: 0.08,
        rootFlower: 5.2,
      ),
    ]);
  }

  // Along the top edge of the place bar, from each end in toward the Log
  // button, where each curls up round its halo.
  factory BloomVine.bar(
    Rect bar, {
    required int seed,
    required Offset logCentre,
    required double logHalo,
  }) {
    final double y = bar.top;
    final Path left = Path()
      ..moveTo(bar.left - 6, y + 1)
      ..lineTo(logCentre.dx - logHalo * 0.55, y);
    final Path right = Path()
      ..moveTo(bar.right + 6, y + 1)
      ..lineTo(logCentre.dx + logHalo * 0.55, y);
    final Offset inside = Offset(bar.center.dx, bar.bottom);
    return BloomVine(<VineStrand>[
      for (final (int i, Path p) in <(int, Path)>[(0, left), (1, right)])
        VineStrand.build(
          p,
          seed: seed * 5 + i,
          inside: inside,
          width: 2.3,
          widthEnd: 0.9,
          leafEvery: 24,
          leafSize: 10.5,
          innerScale: 0.5,
          curls: 0,
          flowers: 2,
          tipBud: true,
        ),
    ]);
  }

  // A wreath round a circle: two stems that twist about each other,
  // thick with leaves, grown clockwise from the top.
  factory BloomVine.wreath(
    Offset centre,
    double radius, {
    required int seed,
    double leafSize = 11,
  }) {
    final Rect c = Rect.fromCircle(center: centre, radius: radius);
    Path ring(double from) => Path()..addArc(c, from, 2 * math.pi - 0.04);
    final double phase = bloomRange(seed, 9, 0, 2 * math.pi);
    return BloomVine(<VineStrand>[
      VineStrand.build(
        ring(-math.pi / 2),
        seed: seed * 3 + 1,
        inside: centre,
        width: 2.1,
        widthEnd: 1.2,
        wobble: 2.2,
        wavelength: 46,
        phase: phase,
        leafEvery: 7.5,
        leafSize: leafSize,
        innerScale: 0.8,
        curls: 0,
        flowers: 0,
      ),
      VineStrand.build(
        ring(-math.pi / 2 + 0.02),
        seed: seed * 3 + 2,
        inside: centre,
        width: 1.4,
        widthEnd: 0.8,
        wobble: -2.2,
        wavelength: 46,
        phase: phase,
        leafEvery: 11,
        leafSize: leafSize * 0.85,
        innerScale: 0.8,
        curls: 0,
        flowers: 0,
        berries: 9,
        start: 0.05,
      ),
    ]);
  }

  // Along the top of a small tile, from one top corner: its leaves keep to
  // the outside, clear of the tile's words.
  factory BloomVine.tile(RRect tile, {required int seed}) {
    final Rect o = tile.outerRect;
    final double r = math.min(tile.tlRadiusX, o.height / 2);
    final Path a = Path()
      ..moveTo(r - r * math.cos(math.pi / 4), r - r * math.sin(math.pi / 4))
      ..arcTo(
        Rect.fromLTWH(0, 0, 2 * r, 2 * r),
        -3 * math.pi / 4,
        math.pi / 4,
        false,
      )
      ..lineTo(math.max(r + 8, o.width * bloomRange(seed, 1, 0.34, 0.5)), 0);
    return BloomVine(<VineStrand>[
      VineStrand.build(
        a.transform(_cornerMatrix(seed.isEven ? 0 : 1, o)),
        seed: seed * 7 + 3,
        inside: o.center,
        width: 1.7,
        wobble: 1.6,
        leafEvery: 17,
        leafSize: 8,
        innerScale: 0.3,
        curls: 0,
        tipBud: true,
        rootFlower: 4.2,
      ),
    ]);
  }

  // Round the two top corners of a sheet, a short way along its top.
  factory BloomVine.sheet(Rect sheet, double radius, {required int seed}) {
    final RRect top = RRect.fromRectAndCorners(
      sheet,
      topLeft: Radius.circular(radius),
      topRight: Radius.circular(radius),
    );
    // Only along the top: a sheet's sides hold its content.
    final BloomVine l = BloomVine.tile(top, seed: seed * 2);
    final BloomVine r = BloomVine.tile(top, seed: seed * 2 + 1);
    return BloomVine(<VineStrand>[...l.strands, ...r.strands]);
  }
}

Float64List _cornerMatrix(int corner, Rect o) {
  // Maps the top-left-corner build onto the asked corner of [o].
  final (
    double xx,
    double xy,
    double yx,
    double yy,
    double tx,
    double ty,
  ) = switch (corner % 4) {
    1 => (-1.0, 0.0, 0.0, 1.0, o.right, o.top),
    2 => (-1.0, 0.0, 0.0, -1.0, o.right, o.bottom),
    3 => (1.0, 0.0, 0.0, -1.0, o.left, o.bottom),
    _ => (1.0, 0.0, 0.0, 1.0, o.left, o.top),
  };
  return Float64List.fromList(<double>[
    xx, yx, 0, 0, //
    xy, yy, 0, 0, //
    0, 0, 1, 0, //
    tx, ty, 0, 1, //
  ]);
}

class _Leaf {
  const _Leaf(this.s, this.index, this.side, this.turn, this.size, this.tone);
  final double s;
  final int index;
  final int side;
  final double turn;
  final double size;
  final double tone;
}

class _Curl {
  const _Curl(this.s, this.points);
  final double s;
  final Float32List points;
}

class _Flower {
  const _Flower(this.s, this.index, this.side, this.radius, this.berry);
  final double s;
  final int index;
  final int side;
  final double radius;
  final bool berry;
}

// One stem of a vine, sampled every [step] points along its guide.
class VineStrand {
  VineStrand._({
    required this.xs,
    required this.ys,
    required this.nx,
    required this.ny,
    required this.length,
    required this.start,
    required this.span,
    required this.width,
    required this.widthEnd,
    required List<_Leaf> leaves,
    required List<_Curl> curls,
    required List<_Flower> flowers,
    required this.tipBud,
    required this.rootFlower,
  }) : _leaves = leaves,
       _curls = curls,
       _flowers = flowers;

  static const double step = 2;

  final Float32List xs, ys, nx, ny;
  final double length;
  // The part of the vine's growth this strand grows in.
  final double start, span;
  final double width, widthEnd;
  final List<_Leaf> _leaves;
  final List<_Curl> _curls;
  final List<_Flower> _flowers;
  final bool tipBud;
  final double rootFlower;

  factory VineStrand.build(
    Path guide, {
    required int seed,
    Offset? inside,
    double width = 2,
    double widthEnd = 0.7,
    double wobble = 2.4,
    double wavelength = 38,
    double? phase,
    double leafEvery = 22,
    double leafSize = 9,
    double innerScale = 0.6,
    int curls = 1,
    int flowers = 0,
    int berries = 0,
    bool tipBud = false,
    double rootFlower = 0,
    double start = 0,
    double span = 0.92,
  }) {
    final PathMetric metric = guide.computeMetrics().first;
    final double len = metric.length;
    final int n = math.max(2, (len / step).ceil() + 1);
    final Float32List xs = Float32List(n), ys = Float32List(n);
    final Float32List nx = Float32List(n), ny = Float32List(n);
    final double ph = phase ?? bloomRange(seed, 0, 0, 2 * math.pi);
    for (int i = 0; i < n; i++) {
      final double s = len * i / (n - 1);
      final Tangent t = metric.getTangentForOffset(s)!;
      final double ang = t.angle;
      // Tangent.angle is counter-clockwise from +x with y up.
      final double tx = math.cos(-ang), ty = math.sin(-ang);
      final double env = smooth(s / 14);
      final double off =
          wobble *
          env *
          (math.sin(2 * math.pi * s / wavelength + ph) +
              0.35 * math.sin(2 * math.pi * s / (wavelength * 2.7) + ph));
      xs[i] = t.position.dx - ty * off;
      ys[i] = t.position.dy + tx * off;
    }
    for (int i = 0; i < n; i++) {
      final int a = math.max(0, i - 1), b = math.min(n - 1, i + 1);
      final double dx = xs[b] - xs[a], dy = ys[b] - ys[a];
      final double d = math.sqrt(dx * dx + dy * dy);
      nx[i] = d == 0 ? 0 : -dy / d;
      ny[i] = d == 0 ? 1 : dx / d;
    }
    int sideInward(int i) {
      if (inside == null) return 0;
      final double dot =
          nx[i] * (inside.dx - xs[i]) + ny[i] * (inside.dy - ys[i]);
      return dot > 0 ? 1 : -1;
    }

    final List<_Leaf> leaves = <_Leaf>[];
    int side = bloomRand(seed, 1) < 0.5 ? 1 : -1;
    for (double s = leafEvery * 0.55; s < len - 4;) {
      final int i = (s / len * (n - 1)).round().clamp(0, n - 1);
      final bool inner = sideInward(i) == side;
      final double k = leaves.length.toDouble();
      final double taper = 0.55 + 0.45 * (1 - smooth((s / len - 0.7) / 0.3));
      leaves.add(
        _Leaf(
          s,
          i,
          side,
          bloomRange(seed, 100 + k.toInt(), 0.5, 0.95),
          leafSize *
              taper *
              bloomRange(seed, 200 + k.toInt(), 0.78, 1.15) *
              (inner ? innerScale : 1),
          bloomRand(seed, 300 + k.toInt()),
        ),
      );
      side = -side;
      s += leafEvery * bloomRange(seed, 400 + k.toInt(), 0.7, 1.25);
    }

    final List<_Curl> curlList = <_Curl>[];
    for (int c = 0; c < curls; c++) {
      final double s = len * bloomRange(seed, 500 + c, 0.3, 0.8);
      final int i = (s / len * (n - 1)).round().clamp(1, n - 2);
      // Curls spring outward where the vine has an inside to keep clear.
      final int cs = inside != null
          ? -sideInward(i)
          : (bloomRand(seed, 510 + c) < 0.5 ? 1 : -1);
      final double tAng = math.atan2(ny[i], nx[i]) - math.pi / 2;
      double ang = tAng + cs * 0.8;
      double x = xs[i], y = ys[i];
      const int steps = 30;
      final Float32List pts = Float32List(steps * 2);
      final double scale = bloomRange(seed, 520 + c, 0.9, 1.25);
      for (int j = 0; j < steps; j++) {
        pts[j * 2] = x;
        pts[j * 2 + 1] = y;
        final double seg = 1.5 * scale * (1 - j / (steps + 6));
        x += math.cos(ang) * seg;
        y += math.sin(ang) * seg;
        ang += cs * (0.06 + 0.3 * j / steps);
      }
      curlList.add(_Curl(s, pts));
    }

    final List<_Flower> flowerList = <_Flower>[];
    for (int f = 0; f < flowers; f++) {
      final double s = len * (f + 0.55) / (flowers + 0.3);
      final int i = (s / len * (n - 1)).round().clamp(0, n - 1);
      flowerList.add(
        _Flower(
          s,
          i,
          -sideInward(i),
          bloomRange(seed, 600 + f, 4.2, 5.4),
          false,
        ),
      );
    }
    for (int f = 0; f < berries; f++) {
      final double s =
          len * (f + bloomRange(seed, 700 + f, 0.2, 0.8)) / berries;
      final int i = (s / len * (n - 1)).round().clamp(0, n - 1);
      flowerList.add(
        _Flower(
          s,
          i,
          f.isEven ? 1 : -1,
          bloomRange(seed, 710 + f, 1.6, 2.3),
          true,
        ),
      );
    }

    return VineStrand._(
      xs: xs,
      ys: ys,
      nx: nx,
      ny: ny,
      length: len,
      start: start,
      span: span,
      width: width,
      widthEnd: widthEnd,
      leaves: leaves,
      curls: curlList,
      flowers: flowerList,
      tipBud: tipBud,
      rootFlower: rootFlower,
    );
  }

  int get _n => xs.length;

  // The stem's growing front for the vine's growth, in points along it.
  double frontAt(double growth) =>
      length * easeOutCubic(interval(growth, start, start + span));

  void paint(Canvas canvas, double growth, BloomInks ink) {
    final double front = frontAt(growth);
    if (front <= 0.5) return;
    final int last = math.min(_n - 1, (front / length * (_n - 1)).floor());
    final bool grown = front >= length - 0.01;

    // Curls first, under the stem they spring from.
    final Paint line = BloomPaints.stroke..color = ink.stem;
    for (final _Curl c in _curls) {
      final double k = interval(front - c.s, 0, 30);
      if (k <= 0) continue;
      final int m = math.max(2, (c.points.length ~/ 2 * k).round());
      final Path p = Path()..moveTo(c.points[0], c.points[1]);
      for (int j = 1; j < m; j++) {
        p.lineTo(c.points[j * 2], c.points[j * 2 + 1]);
      }
      line.strokeWidth = 0.9;
      canvas.drawPath(p, line);
    }

    // The stem: a filled ribbon, thinning toward its tip and to a point at
    // the growing front.
    final Path stem = Path();
    double halfAt(int i) {
      final double s = length * i / (_n - 1);
      final double w = width + (widthEnd - width) * (s / length);
      final double tip = grown ? 1 : clamp01((front - s) / 16 + 0.15);
      final double end = clamp01((length - s) / 6 + 0.2);
      return 0.5 * w * tip * end;
    }

    stem.moveTo(xs[0] + nx[0] * halfAt(0), ys[0] + ny[0] * halfAt(0));
    for (int i = 1; i <= last; i++) {
      final double h = halfAt(i);
      stem.lineTo(xs[i] + nx[i] * h, ys[i] + ny[i] * h);
    }
    for (int i = last; i >= 0; i--) {
      final double h = halfAt(i);
      stem.lineTo(xs[i] - nx[i] * h, ys[i] - ny[i] * h);
    }
    stem.close();
    canvas.drawPath(stem, BloomPaints.fill..color = ink.stem);

    for (final _Leaf l in _leaves) {
      final double k = interval(front - l.s, 0, 26);
      if (k <= 0) continue;
      final int i = l.index;
      final double tang = math.atan2(ny[i], nx[i]) - math.pi / 2;
      final double ang = tang - l.side * l.turn;
      final Offset base = Offset(
        xs[i] - nx[i] * l.side * 0.8,
        ys[i] - ny[i] * l.side * 0.8,
      );
      final (Color lit, Color shaded) = l.tone < 0.5
          ? (ink.sage, ink.sageDeep)
          : (l.tone < 0.8
                ? (ink.leafLight, ink.leaf)
                : (ink.leaf, ink.leafDeep));
      paintLeaf(
        canvas,
        base,
        ang,
        l.size * easeOutBack(k, 1.4),
        lit: lit,
        shaded: shaded,
        vein: l.size > 8 ? shaded : null,
        open: smooth(k * 1.3),
        flip: l.side > 0,
      );
    }

    for (final _Flower f in _flowers) {
      final double k = interval(front - f.s, 8, 44);
      if (k <= 0) continue;
      final int i = f.index;
      final Offset at = Offset(
        xs[i] - nx[i] * f.side * (f.berry ? 2.2 : 3.5),
        ys[i] - ny[i] * f.side * (f.berry ? 2.2 : 3.5),
      );
      if (f.berry) {
        // Green berries: on the dial colour means habits only.
        final Paint p = BloomPaints.fill..color = ink.leafDeep;
        canvas.drawCircle(at, f.radius * easeOutBack(k), p);
        p.color = ink.leafLight.withValues(alpha: 0.8);
        canvas.drawCircle(
          at + Offset(-f.radius * 0.3, -f.radius * 0.3),
          f.radius * 0.35 * easeOutBack(k),
          p,
        );
        continue;
      }
      paintBlossom(
        canvas,
        at,
        f.radius * easeOutBack(k, 1.4),
        smooth(k),
        math.atan2(ny[i], nx[i]) * -f.side,
        ink,
      );
    }

    if (rootFlower > 0) {
      final double k = interval(front, 20, 60);
      if (k > 0) {
        paintBlossom(
          canvas,
          Offset(xs[0], ys[0]),
          rootFlower * easeOutBack(k, 1.4),
          smooth(k),
          -1.2,
          ink,
        );
      }
    }

    final double budK = interval(front, length - 14, length);
    if (tipBud && budK > 0) {
      final int i = _n - 1;
      final double tang = math.atan2(ny[i], nx[i]) - math.pi / 2;
      paintBlossom(
        canvas,
        Offset(xs[i], ys[i]),
        3.6 * easeOutBack(budK),
        0,
        tang - 0.25,
        ink,
      );
    }
  }
}
