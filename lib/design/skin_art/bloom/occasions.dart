import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_shapes.dart';
import 'package:tracker/design/skin_art/bloom/chrome.dart';
import 'package:tracker/design/skin_art/bloom/flower.dart';
import 'package:tracker/design/skin_art/bloom/petals.dart';
import 'package:tracker/design/skin_art/bloom/vine.dart';
import 'package:tracker/design/tokens.dart';

// Launch: a seed in a little soil splits, a shoot pushes up still hooked
// over, straightens, opens its two seed leaves, puts out a pair of true
// leaves and a bud, and the bud blooms. Then the app (the caller's) takes
// over as [BloomLaunch.reveal] rises.
abstract final class BloomLaunch {
  static const Duration duration = Duration(milliseconds: 2000);

  // How far the app has come in over the seedling, 0..1.
  static double reveal(double t) => smooth(interval(t, 0.86, 1));

  static void paint(
    Canvas canvas,
    Size size,
    double t,
    DialPalette p,
    BloomInks ink,
  ) {
    final Offset ground = Offset(size.width / 2, size.height * 0.62);
    final double s = size.shortestSide / 390 * 1.3;
    canvas
      ..save()
      ..translate(ground.dx, ground.dy)
      ..scale(s, s);
    final double out = 1 - reveal(t);
    // The soil: a low mound with a few crumbs.
    final Paint f = BloomPaints.fill..style = PaintingStyle.fill;
    f.color = ink.paperFibre.withValues(alpha: 0.30 * out);
    canvas.drawPath(
      Path()
        ..moveTo(-70, 4)
        ..cubicTo(-40, -9, 40, -9, 70, 4)
        ..cubicTo(40, 9, -40, 9, -70, 4)
        ..close(),
      f,
    );
    f.color = ink.paperFibre.withValues(alpha: 0.45 * out);
    for (int i = 0; i < 6; i++) {
      final double crack = easeOutCubic(interval(t, 0.1, 0.3));
      final double a = -math.pi / 2 + bloomRange(1, i, -1.2, 1.2);
      final Offset c =
          polar(a, 4 + 18 * crack) +
          Offset(0, 12 * crack * crack * (i.isEven ? 1 : 0.6));
      canvas.drawCircle(c, bloomRange(1, i + 10, 1.2, 2.2), f);
    }
    // The seed, splitting.
    final double split = easeOutCubic(interval(t, 0.04, 0.18));
    final double seedOut = 1 - smooth(interval(t, 0.3, 0.45));
    if (seedOut > 0) {
      f.color = Color.lerp(
        ink.paperFibre,
        ink.shadow,
        0.3,
      )!.withValues(alpha: seedOut * out);
      for (final int side in <int>[-1, 1]) {
        canvas
          ..save()
          ..translate(side * 3.5 * split, -2)
          ..rotate(side * 0.5 * split);
        canvas.drawOval(
          Rect.fromCenter(center: Offset(side * 2.5, 0), width: 6, height: 9),
          f,
        );
        canvas.restore();
      }
    }

    // The shoot: a hooked stem that straightens as it rises.
    final double rise = easeOutCubic(interval(t, 0.12, 0.55));
    final double hook = 1 - smooth(interval(t, 0.3, 0.52));
    final double len = 170 * rise;
    const int n = 40;
    final Float32List xs = Float32List(n + 1), ys = Float32List(n + 1);
    double x = 0, y = 0;
    for (int i = 0; i <= n; i++) {
      xs[i] = x;
      ys[i] = y;
      final double u = i / n;
      final double heading =
          -math.pi / 2 +
          0.10 * math.sin(u * 3) +
          hook * 2.7 * smooth((u - 0.62) / 0.38);
      x += math.cos(heading) * len / n;
      y += math.sin(heading) * len / n;
    }
    if (len > 1) {
      final Path stem = Path();
      double half(int i) => (3.2 - 1.4 * i / n) * (i == n ? 0.6 : 1);
      for (int i = 0; i <= n; i++) {
        final Offset d = _dir(xs, ys, i, n);
        final Offset q = Offset(xs[i] - d.dy * half(i), ys[i] + d.dx * half(i));
        i == 0 ? stem.moveTo(q.dx, q.dy) : stem.lineTo(q.dx, q.dy);
      }
      for (int i = n; i >= 0; i--) {
        final Offset d = _dir(xs, ys, i, n);
        stem.lineTo(xs[i] + d.dy * half(i), ys[i] - d.dx * half(i));
      }
      stem.close();
      f.color = ink.stem.withValues(alpha: out);
      canvas.drawPath(stem, f);
    }
    final Offset tip = Offset(xs[n], ys[n]);
    final Offset tipDir = _dir(xs, ys, n, n);
    final double tipAngle = math.atan2(tipDir.dy, tipDir.dx);

    // True leaves, a pair halfway up.
    final double trueLeaves = interval(t, 0.5, 0.74);
    if (trueLeaves > 0) {
      final int i = (n * 0.55).round();
      final Offset at = Offset(xs[i], ys[i]);
      for (final int side in <int>[-1, 1]) {
        paintLeaf(
          canvas,
          at,
          -math.pi / 2 + side * 1.05,
          46 * easeOutBack(trueLeaves, 1.3),
          lit: ink.leafLight.withValues(alpha: out),
          shaded: ink.leaf.withValues(alpha: out),
          vein: ink.leaf.withValues(alpha: out),
          open: smooth(trueLeaves * 1.4),
          flip: side > 0,
        );
      }
    }
    // The two seed leaves: folded together over the hook, then spread.
    final double open = smooth(interval(t, 0.4, 0.62));
    if (rise > 0.05) {
      for (final int side in <int>[-1, 1]) {
        paintLeaf(
          canvas,
          tip,
          tipAngle + side * (0.12 + 1.0 * open),
          (14 + 14 * open) * smooth(rise * 3),
          lit: ink.sage.withValues(alpha: out),
          shaded: ink.sageDeep.withValues(alpha: out),
          open: 0.5 + 0.5 * open,
          flip: side > 0,
        );
      }
    }
    // The bud, then the bloom.
    final double bud = easeOutBack(interval(t, 0.58, 0.7));
    if (bud > 0 && out > 0) {
      final double bloom = smooth(interval(t, 0.66, 0.84));
      canvas.save();
      if (out < 1) {
        canvas
          ..translate(tip.dx, tip.dy)
          ..scale(1 + 0.6 * (1 - out))
          ..translate(-tip.dx, -tip.dy);
      }
      paintBlossom(
        canvas,
        tip + polar(tipAngle, 4),
        (12 + 18 * bloom) * bud,
        bloom,
        tipAngle,
        ink,
        petals: out,
        centre: out,
        sepals: out,
      );
      canvas.restore();
    }
    canvas.restore();
  }

  static Offset _dir(Float32List xs, Float32List ys, int i, int n) {
    final int a = math.max(0, i - 1), b = math.min(n, i + 1);
    final double dx = xs[b] - xs[a], dy = ys[b] - ys[a];
    final double d = math.sqrt(dx * dx + dy * dy);
    return d == 0 ? const Offset(0, -1) : Offset(dx / d, dy / d);
  }
}

// Theme switched: vines burst from where the finger was, branch and leaf
// until the screen is a hedge, then the hedge parts down the middle like
// curtains to show the app in Bloom. Build once per switch (it lays out its
// vines); the caller shows the old app outside [covered] while it grows and
// the new one inside [gap] while it parts.
class BloomThemeSwitch {
  BloomThemeSwitch(this.size, this.origin, {this.seed = 11}) {
    _reach = 0;
    for (final Offset c in <Offset>[
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ]) {
      _reach = math.max(_reach, (c - origin).distance);
    }
    final List<VineStrand> left = <VineStrand>[], right = <VineStrand>[];
    const int arms = 22;
    for (int i = 0; i < arms; i++) {
      final double a =
          i / arms * 2 * math.pi + bloomRange(seed, i, -0.08, 0.08);
      final double bend = bloomRange(seed, 50 + i, -0.5, 0.5);
      final double len = _reach * bloomRange(seed, 100 + i, 1.0, 1.15);
      final Offset end = origin + polar(a, len);
      final Offset mid = origin + polar(a + bend * 0.5, len * 0.5);
      final Path guide = Path()
        ..moveTo(origin.dx, origin.dy)
        ..quadraticBezierTo(mid.dx, mid.dy, end.dx, end.dy);
      final VineStrand s = VineStrand.build(
        guide,
        seed: seed * 31 + i,
        width: 7,
        widthEnd: 2,
        wobble: 6,
        wavelength: 90,
        leafEvery: 15,
        leafSize: 30,
        innerScale: 1,
        curls: 2,
        flowers: 3,
        start: bloomRange(seed, 150 + i, 0, 0.08),
        span: 0.9,
      );
      (math.cos(a) < 0 ? left : right).add(s);
    }
    _left = BloomVine(left);
    _right = BloomVine(right);
    _fringe = Float32List(_fringeCount * 3);
    for (int i = 0; i < _fringeCount; i++) {
      _fringe
        ..[i * 3] =
            (i + bloomRand(seed, 300 + i)) / _fringeCount * (size.height + 60) -
            30
        ..[i * 3 + 1] = bloomRange(seed, 400 + i, 18, 34)
        ..[i * 3 + 2] = bloomRand(seed, 500 + i);
    }
  }

  static const Duration duration = Duration(milliseconds: 1900);
  static const int _fringeCount = 34;

  // The hedge grows over 0..grown, holds, then parts over parting..1.
  static const double grown = 0.52;
  static const double parting = 0.6;

  final Size size;
  final Offset origin;
  final int seed;
  double _reach = 0;
  late final BloomVine _left, _right;
  late final Float32List _fringe;

  double _canopy(double t) =>
      _reach * 1.25 * easeInOutCubic(clamp01(t / grown));

  double _parted(double t) => easeInCubic(interval(t, parting, 1));

  // How far each half has drawn back, in points: each clears its own edge.
  double part(double t, int side) =>
      ((side < 0 ? origin.dx : size.width - origin.dx) + 70) * _parted(t);

  // Where the old app still shows while the hedge grows.
  Path covered(double t) =>
      Path()..addOval(Rect.fromCircle(center: origin, radius: _canopy(t)));

  // The opening between the curtains, where the new app shows.
  Rect gap(double t) => Rect.fromLTRB(
    origin.dx - part(t, -1),
    0,
    origin.dx + part(t, 1),
    size.height,
  );

  void paint(Canvas canvas, double t, BloomInks ink) {
    if (t <= 0 || t >= 1) return;
    final double growth = clamp01(t / grown);
    if (_parted(t) <= 0) {
      _paintCanopy(canvas, t, ink);
      _left.paint(canvas, growth, ink);
      _right.paint(canvas, growth, ink);
      return;
    }
    for (final int side in <int>[-1, 1]) {
      final Rect half = side < 0
          ? Rect.fromLTRB(-200, -50, origin.dx, size.height + 50)
          : Rect.fromLTRB(origin.dx, -50, size.width + 200, size.height + 50);
      canvas
        ..save()
        ..translate(side * part(t, side), 0)
        ..save()
        ..clipRect(half);
      _paintCanopy(canvas, t, ink);
      _left.paint(canvas, 1, ink);
      _right.paint(canvas, 1, ink);
      canvas.restore();
      _paintFringe(canvas, side, ink);
      canvas.restore();
    }
  }

  // The hedge's body: shade behind the leaves, its edge soft so the growing
  // vines, not a disc, read as its front.
  void _paintCanopy(Canvas canvas, double t, BloomInks ink) {
    final double r = math.max(1, _canopy(t));
    final double solid = _parted(t) > 0 || t >= grown ? 1 : 0.82;
    canvas.drawCircle(
      origin,
      r,
      Paint()
        ..shader = Gradient.radial(
          origin,
          r,
          <Color>[
            Color.lerp(ink.sage, ink.leafLight, 0.25)!,
            ink.sageDeep,
            ink.sageDeep.withValues(alpha: solid >= 1 ? 1 : 0),
          ],
          <double>[0, solid, 1],
        ),
    );
  }

  // Leaves hanging off each curtain's cut edge, so it parts as foliage.
  void _paintFringe(Canvas canvas, int side, BloomInks ink) {
    for (int i = 0; i < _fringeCount; i++) {
      final double y = _fringe[i * 3];
      final double len = _fringe[i * 3 + 1];
      final double tone = _fringe[i * 3 + 2];
      final double a =
          (side < 0 ? 0 : math.pi) +
          side * (tone - 0.5) * 1.1 +
          (side < 0 ? 0.25 : -0.25);
      paintLeaf(
        canvas,
        Offset(origin.dx - side * 4, y),
        a,
        len,
        lit: tone < 0.5 ? ink.leafLight : ink.sage,
        shaded: tone < 0.5 ? ink.leaf : ink.sageDeep,
        vein: tone < 0.5 ? ink.leaf : ink.sageDeep,
        flip: i.isEven,
      );
    }
  }

  void dispose() {
    _left.dispose();
    _right.dispose();
  }
}

// Entry saved: the Log button's bud blooms wide, one petal lets go and
// drifts down past the bar, a puff of pollen, and the flower folds back to a
// bud.
abstract final class BloomSaved {
  static const Duration duration = Duration(milliseconds: 1700);
  // Which petal falls.
  static const int fallen = 2;
  static const double letGo = 0.32;

  static double open(double t) {
    final double up = easeOutBack(interval(t, 0, 0.24), 1.3);
    final double down = smooth(interval(t, 0.72, 1));
    return up * (1 - down);
  }

  // The falling petal, spawned at [letGo]; its age is (t - letGo) * the
  // duration in seconds.
  static BloomPetal petal(Offset logCentre, double radius) {
    final Offset bud = bloomLogBud(logCentre, radius);
    final double axis = bloomLogBudAxis(radius);
    final double r = BloomMetrics.logBud * 2.7;
    return BloomPetals.drift(
      from: bud + polar(axis + fallen * 2 * math.pi / 5, r * 0.55),
      size: r * 1.05,
      seed: 4,
    );
  }

  // The flower alone, opening over the bud at [bud]: the overlay's part.
  static void paintFlower(Canvas canvas, Offset bud, double t, BloomInks ink) {
    final double o = open(t);
    if (o <= 0) return;
    paintBlossom(
      canvas,
      bud,
      BloomMetrics.logBud * (1 + 1.7 * o),
      o,
      -math.pi / 2,
      ink,
      without: t >= letGo ? fallen : null,
    );
    final double puff = interval(t, 0.12, 0.6);
    if (puff > 0 && puff < 1) {
      final Paint f = BloomPaints.fill;
      for (int i = 0; i < 9; i++) {
        final double a = bloomRange(2, i, 0, 2 * math.pi);
        final double d =
            8 + 26 * easeOutCubic(puff) * bloomRange(2, i + 20, 0.5, 1);
        f.color = (i.isEven ? ink.pollen : ink.pollenDeep).withValues(
          alpha: 1 - puff,
        );
        canvas.drawCircle(bud + polar(a, d), 1.6 * (1 - puff * 0.5), f);
      }
    }
  }

  static void paint(
    Canvas canvas,
    Offset logCentre,
    double radius,
    double t,
    DialPalette p,
    BloomInks ink, {
    BloomPetal? falling,
  }) {
    final double o = open(t);
    paintBloomLogButton(
      canvas,
      logCentre,
      radius,
      p,
      ink,
      savedOpen: o,
      savedWithout: t >= letGo ? fallen : null,
    );
    // Pollen, puffed out as it opens.
    final double puff = interval(t, 0.12, 0.6);
    if (puff > 0 && puff < 1) {
      final Offset bud = bloomLogBud(logCentre, radius);
      final Paint f = BloomPaints.fill;
      for (int i = 0; i < 9; i++) {
        final double a = bloomRange(2, i, 0, 2 * math.pi);
        final double d =
            8 + 26 * easeOutCubic(puff) * bloomRange(2, i + 20, 0.5, 1);
        f.color = (i.isEven ? ink.pollen : ink.pollenDeep).withValues(
          alpha: 1 - puff,
        );
        canvas.drawCircle(bud + polar(a, d), 1.6 * (1 - puff * 0.5), f);
      }
    }
    if (falling != null && t >= letGo) {
      falling.paint(canvas, (t - letGo) * duration.inMilliseconds / 1000, ink);
    }
  }
}
