import 'dart:math' as math;
import 'dart:ui';

import 'package:tracker/design/skin_art/bloom/bloom_palette.dart';
import 'package:tracker/design/skin_art/bloom/bloom_shapes.dart';

// One flower from bud to bloom. [open] 0 is a closed bud, its petals furled
// along [axis] inside green sepals; 1 is a five-petalled blossom facing out.
// [radius] is a petal's length when open. [petals] fades the petals alone
// (the moment they leave as particles), [centre] scales the pollen.
void paintBlossom(
  Canvas canvas,
  Offset at,
  double radius,
  double open,
  double axis,
  BloomInks ink, {
  double petals = 1,
  double centre = 1,
  double sepals = 1,
  Color? tint,
  Color? deep,
  // One petal left out (-2..2, 0 along the axis): one that has fallen.
  int? without,
}) {
  if (radius <= 0.3) return;
  final double o = clamp01(open);
  final Paint fill = BloomPaints.fill..style = PaintingStyle.fill;
  final Color petalLight = tint ?? ink.blush;
  final Color petalDeep = deep ?? ink.rose;
  // A bud shows the petals' deep outer face; open, their pale inner one.
  final Color face = Color.lerp(petalDeep, petalLight, smooth(o * 1.4))!;
  final double length = radius * (0.92 + 0.08 * o);
  final double width = 0.62 + 0.38 * o;

  void sepalsAt() {
    if (sepals <= 0) return;
    for (int i = -1; i <= 1; i++) {
      final double spread = (0.42 + 0.95 * o) * i;
      paintLeaf(
        canvas,
        at,
        axis + spread + (i == 0 ? math.pi * o : 0),
        radius * (0.5 - 0.1 * o) * sepals * (i == 0 ? 0.9 - 0.9 * o : 1),
        lit: ink.leaf,
        shaded: ink.leafDeep,
      );
    }
  }

  if (o > 0.35) sepalsAt();
  // The furled bud gives way to the petals as they part.
  final double unfurled = smooth(interval(o, 0.06, 0.3));
  final double furled = 1 - smooth(interval(o, 0.14, 0.32));
  if (petals > 0 && unfurled > 0) {
    // Furled, the five sit at small offsets about the axis; open, a fifth of
    // a turn apart. Pairs unfold symmetrically so none sweeps the long way.
    const List<int> order = <int>[2, -2, 1, -1, 0];
    for (final int k in order) {
      if (k == without) continue;
      final double closed = k * 0.085;
      final double opened = k * (2 * math.pi / 5);
      final double a = axis + closed + (opened - closed) * smooth(o);
      final double base = radius * 0.10 * o;
      final Offset b = at + polar(a, base);
      canvas
        ..save()
        ..translate(b.dx, b.dy)
        ..rotate(a)
        ..scale(length, length * width);
      fill.color = face.withValues(alpha: petals * unfurled);
      canvas.drawPath(BloomShapes.petal, fill);
      fill.color = petalDeep.withValues(alpha: 0.55 * petals * o * unfurled);
      canvas.drawPath(BloomShapes.petalBase, fill);
      if (radius > 6 && o > 0.6) {
        final Paint s = BloomPaints.stroke
          ..color = petalDeep.withValues(alpha: 0.32 * petals * (o - 0.6) / 0.4)
          ..strokeWidth = 0.6 / length;
        canvas.drawPath(BloomShapes.petalVein, s);
      }
      canvas.restore();
    }
  }
  if (furled > 0 && petals > 0) {
    canvas
      ..save()
      ..translate(at.dx, at.dy)
      ..rotate(axis)
      ..scale(radius * (0.95 + 0.25 * o), radius * (0.95 + 0.9 * o));
    fill.color = petalDeep.withValues(alpha: furled * petals);
    canvas.drawPath(BloomShapes.bud, fill);
    fill.color = petalLight.withValues(alpha: 0.55 * furled * petals);
    canvas.drawPath(BloomShapes.budSeam, fill);
    canvas.restore();
  }
  if (o <= 0.35) sepalsAt();
  final double c = clamp01((o - 0.45) / 0.55) * centre;
  if (c > 0) {
    fill.color = ink.pollen;
    canvas.drawCircle(at, radius * 0.24 * c, fill);
    fill.color = ink.pollenDeep;
    for (int i = 0; i < 7; i++) {
      final double a = axis + i * (2 * math.pi / 7) + 0.3;
      canvas.drawCircle(
        at + polar(a, radius * 0.17 * c),
        radius * 0.05 * c + 0.25,
        fill,
      );
    }
    fill.color = ink.roseDeep.withValues(alpha: 0.5);
    canvas.drawCircle(at, radius * 0.07 * c, fill);
  }
}

// A bud on a short curved stem with one leaf, the mark every Bloom button
// carries. [stemFrom] is where the stem leaves the control, [at] the bud.
void paintSprig(
  Canvas canvas,
  Offset stemFrom,
  Offset at,
  double budRadius,
  BloomInks ink, {
  double open = 0,
  double petals = 1,
  double centre = 1,
  double grow = 1,
  double bud = 1,
  double sepals = 1,
  double droop = 0,
  Color? stemColor,
  Color? budTint,
  Color? budDeep,
  Color? leafLit,
  Color? leafShaded,
  bool leaf = true,
  int? without,
}) {
  final double g = clamp01(grow);
  if (g <= 0) return;
  final Offset d = at - stemFrom;
  final double axis = math.atan2(d.dy, d.dx) + droop;
  final Offset tip = stemFrom + polar(axis, d.distance * g);
  final Offset bend =
      Offset.lerp(stemFrom, tip, 0.5)! +
      polar(axis - math.pi / 2, d.distance * 0.16 * g);
  final Path stem = Path()
    ..moveTo(stemFrom.dx, stemFrom.dy)
    ..quadraticBezierTo(bend.dx, bend.dy, tip.dx, tip.dy);
  canvas.drawPath(
    stem,
    BloomPaints.stroke
      ..color = stemColor ?? ink.stem
      ..strokeWidth = math.max(1, budRadius * 0.16),
  );
  if (leaf) {
    paintLeaf(
      canvas,
      Offset.lerp(stemFrom, bend, 0.7)!,
      axis + 0.95,
      budRadius * 1.25 * easeOutBack(interval(g, 0.3, 1)),
      lit: leafLit ?? ink.leafLight,
      shaded: leafShaded ?? ink.leaf,
    );
  }
  paintBlossom(
    canvas,
    tip,
    budRadius * easeOutBack(interval(g, 0.45, 1)) * bud,
    open,
    axis,
    ink,
    petals: petals,
    centre: centre,
    sepals: sepals,
    tint: budTint,
    deep: budDeep,
    without: without,
  );
}

// The press: the bud swells and blooms, its petals leave (as particles the
// caller spawns at [BloomPress.detach]), the bare centre withers, and a new
// bud grows in its place. t is 0..1 over [BloomPress.duration].
abstract final class BloomPress {
  static const Duration duration = Duration(milliseconds: 1000);
  // When the petals let go.
  static const double detach = 0.24;

  static double open(double t) => easeOutBack(interval(t, 0, 0.17), 1.2);
  static double petals(double t) =>
      1 - interval(t, detach - 0.01, detach + 0.04);
  static double centre(double t) => 1 - easeInCubic(interval(t, 0.3, 0.5));
  // The new bud, from nothing to full size.
  static double newGrow(double t) => interval(t, 0.52, 0.96);
  // The flower opens to nearly twice the bud's size; once its petals have
  // gone the bare heart shrinks back.
  static double swell(double t) =>
      1 +
      0.9 * easeOutCubic(interval(t, 0, 0.2)) -
      0.5 * smooth(interval(t, detach, 0.45));

  static void paint(
    Canvas canvas,
    Offset stemFrom,
    Offset at,
    double budRadius,
    double t,
    BloomInks ink,
  ) {
    if (t >= 1 || t <= 0) {
      paintSprig(canvas, stemFrom, at, budRadius, ink);
      return;
    }
    if (t < 0.5) {
      paintSprig(
        canvas,
        stemFrom,
        at,
        budRadius * swell(t),
        ink,
        open: open(t),
        petals: petals(t),
        centre: centre(t),
        sepals: 1 - smooth(interval(t, 0.32, 0.5)),
      );
    } else {
      paintSprig(
        canvas,
        stemFrom,
        at,
        budRadius,
        ink,
        bud: easeOutBack(newGrow(t)),
      );
    }
  }
}
