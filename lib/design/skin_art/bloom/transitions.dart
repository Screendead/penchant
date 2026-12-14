import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_shapes.dart';

// A page push: a drift of leaves sweeps across the screen and the new page
// is behind them. [forward] sweeps right to left (the new page arrives from
// the right, as a push does); back sweeps the other way. The caller shows
// the new page inside [revealed] and the old one outside it, then paints the
// leaves on top.
class BloomLeafWipe {
  BloomLeafWipe(this.size, {this.seed = 3, this.forward = true}) {
    final int n = (size.height / 6.5).round();
    _leaves = Float32List(n * 6);
    for (int i = 0; i < n; i++) {
      final double u = bloomRand(seed, i * 6);
      // Most leaves hug the seam; a few run ahead and a few trail.
      final double spread =
          (bloomRand(seed, i * 6 + 1) + bloomRand(seed, i * 6 + 2) - 1) * 70;
      _leaves
        ..[i * 6] = (i + bloomRand(seed, i * 6 + 3)) / n * (size.height + 40) -
            20
        ..[i * 6 + 1] = spread
        ..[i * 6 + 2] = bloomRange(seed, i * 6 + 4, 0, 6.28)
        ..[i * 6 + 3] = bloomRange(seed, i * 6 + 5, 16, 30) *
            (1 - 0.35 * (spread.abs() / 70))
        ..[i * 6 + 4] = u
        ..[i * 6 + 5] = bloomRange(seed, i * 6 + 7, -6, 6);
    }
  }

  static const Duration duration = Duration(milliseconds: 680);

  final Size size;
  final int seed;
  final bool forward;
  late final Float32List _leaves;

  // The seam's x at height [y]: a soft wave, so the edge reads as leaves, not
  // a ruler.
  double seamAt(double t, double y) {
    final double e = easeInOutCubic(t);
    final double pad = 90;
    final double x0 = forward
        ? size.width + pad - (size.width + 2 * pad) * e
        : -pad + (size.width + 2 * pad) * e;
    return x0 +
        11 * math.sin(y / 41 + t * 7 + seed) +
        6 * math.sin(y / 13 - t * 5);
  }

  // Where the new page shows at [t].
  Path revealed(double t) {
    final Path p = Path();
    const double step = 8;
    final double edge = forward ? size.width + 200 : -200;
    p.moveTo(edge, -10);
    for (double y = -10; y <= size.height + 10; y += step) {
      p.lineTo(seamAt(t, y), y);
    }
    p
      ..lineTo(seamAt(t, size.height + 10), size.height + 10)
      ..lineTo(edge, size.height + 10)
      ..close();
    return p;
  }

  void paint(Canvas canvas, double t, BloomInks ink) {
    if (t <= 0 || t >= 1) return;
    final int n = _leaves.length ~/ 6;
    final double dir = forward ? -1 : 1;
    for (int i = 0; i < n; i++) {
      final double y0 = _leaves[i * 6];
      final double spread = _leaves[i * 6 + 1];
      final double a0 = _leaves[i * 6 + 2];
      final double len = _leaves[i * 6 + 3];
      final double tone = _leaves[i * 6 + 4];
      final double drift = _leaves[i * 6 + 5];
      final double x = seamAt(t, y0) - dir * spread;
      if (x < -40 || x > size.width + 40) continue;
      // Leaves that have passed fall and tumble behind the sweep.
      final double behind = math.max(0, spread) / 70;
      final double y =
          y0 +
          drift * t * 6 +
          behind * 60 * t * t +
          5 * math.sin(t * 9 + tone * 6);
      final double turn = a0 + t * (3 + tone * 4) * (tone < 0.5 ? -1 : 1);
      final double flip = math.cos(tone * 6 + t * (6 + tone * 5));
      final (Color lit, Color shaded) = tone < 0.3
          ? (ink.leafLight, ink.leaf)
          : tone < 0.6
          ? (ink.sage, ink.sageDeep)
          : tone < 0.9
          ? (ink.leaf, ink.leafDeep)
          : (ink.blush, ink.blushShade);
      paintLooseLeaf(
        canvas,
        Offset(x, y),
        turn,
        tone >= 0.9 ? len * 0.6 : len,
        flip,
        lit: lit,
        shaded: shaded,
      );
    }
  }
}

// A switch between the app's places: the new place opens from the tapped
// bar item like a blossom, its edge scalloped into petals and fringed with
// leaves, turning a little as it opens.
class BloomPlaceBloom {
  BloomPlaceBloom(this.size, this.origin, {this.seed = 5});

  static const Duration duration = Duration(milliseconds: 560);
  static const int lobes = 9;

  final Size size;
  final Offset origin;
  final int seed;

  double get _reach {
    double m = 0;
    for (final Offset c in <Offset>[
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ]) {
      m = math.max(m, (c - origin).distance);
    }
    return m * 1.12;
  }

  double radius(double t) => _reach * easeInOutCubic(t);

  double _edge(double a, double r, double t) {
    final double lobe = math.cos(lobes * (a - t * 0.9));
    return r * (1 + 0.09 * (0.5 + 0.5 * lobe));
  }

  // Where the new place shows at [t].
  Path revealed(double t) {
    final double r = radius(t);
    final Path p = Path();
    if (r <= 0) return p;
    const int n = 120;
    for (int i = 0; i <= n; i++) {
      final double a = i / n * 2 * math.pi;
      final Offset q = origin + polar(a, _edge(a, r, t));
      i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
    }
    return p..close();
  }

  void paint(Canvas canvas, double t, BloomInks ink) {
    if (t <= 0 || t >= 1) return;
    final double r = radius(t);
    final double fade = 1 - smooth(interval(t, 0.75, 1));
    // A soft rim of shade inside the edge, so the opening has depth.
    final Paint rim = BloomPaints.stroke
      ..strokeWidth = 10
      ..color = ink.shadow.withValues(alpha: 0.06 * fade);
    canvas.drawPath(revealed(t), rim);
    // Petals at each lobe's crest, leaves in between, riding the edge.
    for (int i = 0; i < lobes * 2; i++) {
      final bool petal = i.isEven;
      final double a = (i / (lobes * 2)) * 2 * math.pi + t * 0.9 +
          bloomRange(seed, i, -0.05, 0.05);
      final double e = _edge(a, r, t);
      final Offset at = origin + polar(a, e);
      final double size = (petal ? 15 : 12) * (0.6 + 0.4 * fade) *
          smooth(t / 0.12);
      if (petal) {
        canvas
          ..save()
          ..translate(at.dx, at.dy)
          ..rotate(a + math.pi / 2 + math.sin(t * 6 + i) * 0.3)
          ..scale(size, size * 0.8);
        final Paint f = BloomPaints.fill
          ..color = ink.blush.withValues(alpha: fade);
        canvas.drawPath(BloomShapes.petalCentred, f);
        f.color = ink.rose.withValues(alpha: 0.5 * fade);
        canvas.drawPath(BloomShapes.petalBaseCentred, f);
        canvas.restore();
      } else {
        paintLooseLeaf(
          canvas,
          at,
          a + math.pi / 2 + 0.4,
          size,
          math.cos(t * 8 + i),
          lit: ink.leafLight.withValues(alpha: fade),
          shaded: ink.leaf.withValues(alpha: fade),
        );
      }
    }
  }
}
