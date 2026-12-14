import 'dart:math' as math;
import 'dart:ui';

// The garden's primitives: a leaf, a petal, a seeded random and the easings
// every Bloom piece shares. Shapes are unit paths, base at the origin and tip
// at (1, 0), so one cached path serves every size and angle.

// A deterministic 0..1 from a seed and an index: the same garden every frame.
double bloomRand(int seed, int i) {
  int h = (seed * 0x9E3779B1 + i * 0x85EBCA77 + 0x165667B1) & 0xFFFFFFFF;
  h ^= h >> 16;
  h = (h * 0x7FEB352D) & 0xFFFFFFFF;
  h ^= h >> 15;
  h = (h * 0x846CA68B) & 0xFFFFFFFF;
  h ^= h >> 16;
  return h / 4294967296.0;
}

double bloomRange(int seed, int i, double lo, double hi) =>
    lo + (hi - lo) * bloomRand(seed, i);

double clamp01(double t) => t < 0 ? 0 : (t > 1 ? 1 : t);

// Where t sits between a and b, clamped to 0..1.
double interval(double t, double a, double b) => clamp01((t - a) / (b - a));

double smooth(double t) {
  final double x = clamp01(t);
  return x * x * (3 - 2 * x);
}

double easeOutCubic(double t) {
  final double x = 1 - clamp01(t);
  return 1 - x * x * x;
}

double easeInCubic(double t) {
  final double x = clamp01(t);
  return x * x * x;
}

double easeInOutCubic(double t) {
  final double x = clamp01(t);
  return x < 0.5 ? 4 * x * x * x : 1 - math.pow(-2 * x + 2, 3) / 2;
}

// Overshoots a little before settling: a leaf or bud springing open.
double easeOutBack(double t, [double s = 1.9]) {
  final double x = clamp01(t) - 1;
  return 1 + (s + 1) * x * x * x + s * x * x;
}

abstract final class BloomShapes {
  // A leaf, a touch asymmetric so a row of them never looks stamped.
  static final Path leaf = Path()
    ..moveTo(0, 0)
    ..cubicTo(0.22, -0.30, 0.62, -0.31, 1, 0)
    ..cubicTo(0.60, 0.27, 0.20, 0.27, 0, 0)
    ..close();

  // Its upper half, closed along a slightly bowed midrib, for the two-tone
  // leaf: the lit half and the shaded half.
  static final Path leafUpper = Path()
    ..moveTo(0, 0)
    ..cubicTo(0.22, -0.30, 0.62, -0.31, 1, 0)
    ..quadraticBezierTo(0.5, -0.035, 0, 0)
    ..close();

  static final Path leafVein = Path()
    ..moveTo(0.04, 0)
    ..quadraticBezierTo(0.5, -0.035, 0.94, 0)
    ..moveTo(0.36, -0.02)
    ..lineTo(0.52, -0.13)
    ..moveTo(0.58, -0.025)
    ..lineTo(0.72, -0.11)
    ..moveTo(0.40, -0.015)
    ..lineTo(0.55, 0.10)
    ..moveTo(0.62, -0.02)
    ..lineTo(0.76, 0.08);

  // A petal with a notched tip, widest past its middle.
  static final Path petal = Path()
    ..moveTo(0, 0)
    ..cubicTo(0.18, -0.10, 0.40, -0.42, 0.76, -0.39)
    ..cubicTo(0.97, -0.37, 1.04, -0.14, 1.0, -0.07)
    ..lineTo(0.90, 0)
    ..lineTo(1.0, 0.07)
    ..cubicTo(1.04, 0.14, 0.97, 0.37, 0.76, 0.39)
    ..cubicTo(0.40, 0.42, 0.18, 0.10, 0, 0)
    ..close();

  // A plain petal with a rounded tip: a habit's entry on the dial, where a
  // notch would read as a heart.
  static final Path drop = Path()
    ..moveTo(0, 0)
    ..cubicTo(0.12, -0.20, 0.36, -0.35, 0.64, -0.33)
    ..cubicTo(0.90, -0.30, 1.0, -0.14, 1.0, 0)
    ..cubicTo(1.0, 0.14, 0.90, 0.30, 0.64, 0.33)
    ..cubicTo(0.36, 0.35, 0.12, 0.20, 0, 0)
    ..close();

  // The flush of colour at a petal's base.
  static final Path petalBase = Path()
    ..moveTo(0, 0)
    ..cubicTo(0.10, -0.08, 0.24, -0.24, 0.40, -0.20)
    ..quadraticBezierTo(0.50, -0.10, 0.46, 0)
    ..quadraticBezierTo(0.50, 0.10, 0.40, 0.20)
    ..cubicTo(0.24, 0.24, 0.10, 0.08, 0, 0)
    ..close();

  static final Path petalVein = Path()
    ..moveTo(0.06, 0)
    ..lineTo(0.62, 0)
    ..moveTo(0.10, -0.01)
    ..quadraticBezierTo(0.40, -0.10, 0.60, -0.17)
    ..moveTo(0.10, 0.01)
    ..quadraticBezierTo(0.40, 0.10, 0.60, 0.17);

  // A furled bud: round at the base, drawn to a point.
  static final Path bud = Path()
    ..moveTo(0, 0)
    ..cubicTo(-0.04, -0.34, 0.46, -0.44, 1, 0)
    ..cubicTo(0.46, 0.44, -0.04, 0.34, 0, 0)
    ..close();

  // The seam where the outer petal wraps over the rest.
  static final Path budSeam = Path()
    ..moveTo(0.08, 0.20)
    ..quadraticBezierTo(0.42, 0.18, 0.96, 0.02)
    ..quadraticBezierTo(0.50, -0.02, 0.10, 0.06)
    ..close();

  // A petal centred on the origin, for one that tumbles about its middle.
  static final Path petalCentred = petal.shift(const Offset(-0.5, 0));
  static final Path petalBaseCentred = petalBase.shift(const Offset(-0.5, 0));

  static final Path leafCentred = leaf.shift(const Offset(-0.5, 0));
  static final Path leafUpperCentred = leafUpper.shift(const Offset(-0.5, 0));
}

// Paints shared by the Bloom painters. One thread paints, and every painter
// sets each field it uses before drawing, so reusing them is safe and keeps
// hot paths free of allocation.
abstract final class BloomPaints {
  static final Paint fill = Paint()..isAntiAlias = true;
  static final Paint stroke = Paint()
    ..isAntiAlias = true
    ..style = PaintingStyle.stroke
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
}

// A leaf at [base], pointing along [angle], [length] long. [open] unfurls it
// (folded flat along its midrib at 0); [lit] and [shaded] are its halves.
void paintLeaf(
  Canvas canvas,
  Offset base,
  double angle,
  double length, {
  required Color lit,
  required Color shaded,
  Color? vein,
  double open = 1,
  bool flip = false,
}) {
  if (length <= 0.2 || open <= 0) return;
  final Paint fill = BloomPaints.fill..style = PaintingStyle.fill;
  canvas
    ..save()
    ..translate(base.dx, base.dy)
    ..rotate(angle)
    ..scale(length, length * (0.18 + 0.82 * open) * (flip ? -1 : 1));
  fill.color = shaded;
  canvas.drawPath(BloomShapes.leaf, fill);
  fill.color = lit;
  canvas.drawPath(BloomShapes.leafUpper, fill);
  if (vein != null && length > 7) {
    final Paint s = BloomPaints.stroke
      ..color = vein
      ..strokeWidth = math.max(0.035, 0.7 / length);
    canvas.drawPath(BloomShapes.leafVein, s);
  }
  canvas.restore();
}

// A tumbling leaf, centred on [at]: [flipX] is cos of its turn about its
// midrib, so it narrows to an edge and shows its other face.
void paintLooseLeaf(
  Canvas canvas,
  Offset at,
  double angle,
  double length,
  double flipX, {
  required Color lit,
  required Color shaded,
}) {
  final Paint fill = BloomPaints.fill..style = PaintingStyle.fill;
  final double fx = flipX.abs() < 0.14 ? 0.14 * flipX.sign : flipX;
  canvas
    ..save()
    ..translate(at.dx, at.dy)
    ..rotate(angle)
    ..scale(length, length * fx);
  fill.color = fx > 0 ? shaded : lit;
  canvas.drawPath(BloomShapes.leafCentred, fill);
  fill.color = fx > 0 ? lit : shaded;
  canvas.drawPath(BloomShapes.leafUpperCentred, fill);
  canvas.restore();
}

Offset polar(double angle, double r) =>
    Offset(math.cos(angle) * r, math.sin(angle) * r);
