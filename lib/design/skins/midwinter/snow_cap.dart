import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

// The drift of snow that lies along the top of a control: lumpy on top,
// sagging over the edge, hanging off the shoulders of a pill. Pure geometry
// and paint from a rectangle, a corner radius and a seed.

/// A number in 0..1 from [seed] and [n], the same on every run.
double snowHash(int seed, int n) {
  int x = (seed * 374761393 + n * 668265263) & 0x7FFFFFFF;
  x = ((x ^ (x >> 13)) * 1274126177) & 0x7FFFFFFF;
  return ((x ^ (x >> 16)) & 0xFFFF) / 0xFFFF;
}

@immutable
class SnowCapShape {
  const SnowCapShape({
    this.lift = 9.5,
    this.sag = 5.5,
    this.reach = 9,
    this.wrap = 14,
    this.heaps = true,
  });

  // How far the lumps rise over the edge, at most.
  final double lift;
  // How far the drift sags below the edge, at most.
  final double sag;
  // How far it hangs past each end.
  final double reach;
  // How far down a rounded shoulder it follows before hanging free.
  final double wrap;
  // Whether it slumps into heaps at the shoulders.
  final bool heaps;

  static const SnowCapShape button = SnowCapShape();
  static const SnowCapShape card = SnowCapShape(
    lift: 10,
    sag: 5,
    reach: 3.5,
    wrap: 12,
  );
  // On a short pill, a drift in keeping with it.
  static const SnowCapShape compact = SnowCapShape(
    lift: 6.5,
    sag: 4,
    reach: 6,
    wrap: 10,
  );
  static const SnowCapShape tile = SnowCapShape(
    lift: 7,
    sag: 4,
    reach: 2.5,
    wrap: 9,
  );
  static const SnowCapShape bar = SnowCapShape(
    lift: 12,
    sag: 2,
    reach: 0,
    heaps: false,
  );
  static const SnowCapShape small = SnowCapShape(
    lift: 4.5,
    sag: 2.5,
    reach: 3,
    wrap: 7,
    heaps: false,
  );
  // On a disc: a cap that sits on the crown.
  static const SnowCapShape crown = SnowCapShape(
    lift: 6.5,
    sag: 3,
    reach: 2,
    wrap: 11,
    heaps: false,
  );
}

/// The drift on [rect] with corner [radius]. [amount] is how much snow lies
/// there, 1 at rest and near 0 just after it is shaken off.
Path snowCapPath(
  Rect rect,
  double radius,
  int seed, {
  SnowCapShape shape = SnowCapShape.button,
  double amount = 1,
}) {
  final double r = math.min(radius, rect.shortestSide / 2);
  final double wrap = math.min(shape.wrap, r * 0.5);
  // It lies from where each shoulder has fallen away by [wrap], and hangs
  // [reach] past that.
  final double shoulder = r > 0
      ? r - math.sqrt(r * r - (r - wrap) * (r - wrap)) - shape.reach
      : 0;
  final double x0 = rect.left + shoulder;
  final double x1 = rect.right - shoulder;
  final double a = snowHash(seed, 1) * 6.283;
  final double b = snowHash(seed, 2) * 6.283;
  final double c = snowHash(seed, 3) * 6.283;
  final double d = snowHash(seed, 4) * 6.283;
  final double ends = shape.reach > 0 ? 6 : math.max(6, r * 0.35);

  // The control's top edge under x: flat, then down the shoulder as far as
  // the snow clings.
  double edge(double x) {
    final double dx = x < rect.left + r
        ? rect.left + r - x
        : x > rect.right - r
        ? x - (rect.right - r)
        : 0;
    if (dx <= 0) return rect.top;
    final double drop = dx >= r ? r : r - math.sqrt(r * r - dx * dx);
    return rect.top + math.min(drop, wrap);
  }

  final double width = x1 - x0;
  // Mounds where more has settled, one to every 50 pt or so.
  final int mounds = (width / 50).round().clamp(1, 9);
  final List<(double, double, double)> mound = <(double, double, double)>[
    for (int i = 0; i < mounds; i++)
      (
        x0 + width * (i + 0.15 + 0.7 * snowHash(seed, 60 + i)) / mounds,
        0.25 + 0.5 * snowHash(seed, 70 + i),
        9 + 10 * snowHash(seed, 80 + i),
      ),
  ];
  // Now and then one great heap, and a drip or two sliding over the edge.
  if (snowHash(seed, 90) > 0.4 && width > 90) {
    mound.add((
      x0 + width * (0.12 + 0.76 * snowHash(seed, 91)),
      0.75 + 0.35 * snowHash(seed, 92),
      15 + 12 * snowHash(seed, 93),
    ));
  }
  final List<double> drips = <double>[
    for (int i = 0; i < (width / 120).ceil().clamp(1, 4); i++)
      x0 + width * (0.08 + 0.84 * snowHash(seed, 95 + i)),
  ];
  final int n = math.max(8, (width / 2.5).ceil());
  final List<Offset> upper = <Offset>[];
  final List<Offset> lower = <Offset>[];
  for (int i = 0; i <= n; i++) {
    final double x = x0 + width * i / n;
    final double fromEnd = math.min(x - x0, x1 - x);
    final double taper = math.sqrt((fromEnd / ends).clamp(0, 1));
    final double n1 = math.sin(x * 0.045 + a) * 0.5 + 0.5;
    final double n2 = math.sin(x * 0.11 + b) * 0.5 + 0.5;
    final double n3 = math.sin(x * 0.23 + c) * 0.5 + 0.5;
    // Heaps where it has slumped toward the shoulders.
    double heap = shape.heaps
        ? math.exp(-math.pow(fromEnd - 14, 2) / 90) * 0.3
        : 0;
    for (final (double at, double height, double spread) in mound) {
      heap += height * math.exp(-math.pow(x - at, 2) / (spread * spread));
    }
    final double lump = 0.2 + 0.26 * n1 + 0.16 * n2 + 0.1 * n3 + heap * 0.62;
    double m = math.sin(x * 0.07 + d) * 0.5 + 0.5;
    if (shape.lift >= 9) {
      for (final double at in drips) {
        m += 0.5 * math.exp(-math.pow(x - at, 2) / 46);
      }
    }
    final double y = edge(x);
    upper.add(Offset(x, y - (shape.lift * lump * amount + 0.6) * taper));
    lower.add(
      Offset(
        x,
        y +
            (1.2 + shape.sag * (0.25 + 0.75 * m * m)) *
                taper *
                (0.35 + 0.65 * amount),
      ),
    );
  }

  final Path path = Path()..moveTo(upper.first.dx, upper.first.dy);
  void through(List<Offset> points) {
    for (int i = 1; i < points.length - 1; i++) {
      final Offset mid = (points[i] + points[i + 1]) / 2;
      path.quadraticBezierTo(points[i].dx, points[i].dy, mid.dx, mid.dy);
    }
    path.lineTo(points.last.dx, points.last.dy);
  }

  through(upper);
  through(lower.reversed.toList());
  return path..close();
}

@immutable
class SnowColors {
  const SnowColors({
    required this.top,
    required this.foot,
    required this.shadow,
    required this.rim,
    required this.sparkle,
    required this.gold,
    required this.flake,
    this.shade = 0.5,
  });

  factory SnowColors.of(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  final Color top;
  // The drift's lower lip, where it turns from the light.
  final Color foot;
  final Color shadow;
  // A hairline, so snow shows on a white card.
  final Color rim;
  final Color sparkle;
  final Color gold;
  // A flake in the air: white in the dark, and on a pale ground a soft
  // blue-grey, filled, with no edge drawn round it (an outlined dot reads
  // as a bubble).
  final Color flake;
  // How far down a drift stays white before it shades to its foot.
  final double shade;

  static const SnowColors dark = SnowColors(
    top: Color(0xFFFFFFFF),
    foot: Color(0xFFD5E4F2),
    shadow: Color(0x5C06121F),
    rim: Color(0x00000000),
    sparkle: Color(0xFFFFFFFF),
    gold: Color(0xFFF6D98A),
    flake: Color(0xFFFFFFFF),
  );

  static const SnowColors light = SnowColors(
    top: Color(0xFFFFFFFF),
    foot: Color(0xFF9FC2E0),
    shadow: Color(0x612E5F86),
    rim: Color(0x00000000),
    sparkle: Color(0xFF7FB2D6),
    gold: Color(0xFFC99A2E),
    flake: Color(0xFF86AECF),
    shade: 0.18,
  );
}

Path _star(Offset at, double size) {
  final double k = size * 0.22;
  return Path()
    ..moveTo(at.dx, at.dy - size)
    ..quadraticBezierTo(at.dx + k, at.dy - k, at.dx + size, at.dy)
    ..quadraticBezierTo(at.dx + k, at.dy + k, at.dx, at.dy + size)
    ..quadraticBezierTo(at.dx - k, at.dy + k, at.dx - size, at.dy)
    ..quadraticBezierTo(at.dx - k, at.dy - k, at.dx, at.dy - size)
    ..close();
}

/// Paints the drift: a soft blue shadow under it, the snow lit from above,
/// and a few glints on its crest.
void paintSnowCap(
  Canvas canvas,
  Rect rect,
  double radius,
  int seed,
  SnowColors colors, {
  SnowCapShape shape = SnowCapShape.button,
  double amount = 1,
}) {
  if (amount <= 0.02 || rect.width < 12) return;
  final Path path = snowCapPath(
    rect,
    radius,
    seed,
    shape: shape,
    amount: amount,
  );
  final Rect box = path.getBounds();
  canvas
    ..drawPath(
      path.shift(const Offset(0, 3)),
      Paint()..color = colors.shadow.withValues(alpha: colors.shadow.a * 0.45),
    )
    ..drawPath(path.shift(const Offset(0, 1.5)), Paint()..color = colors.shadow)
    ..drawPath(
      path,
      Paint()
        ..shader = ui.Gradient.linear(
          box.topCenter,
          box.bottomCenter,
          <Color>[colors.top, colors.top, colors.foot],
          <double>[0, colors.shade, 1],
        ),
    );
  if (colors.rim.a > 0) {
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = colors.rim,
    );
  }
  if (amount < 0.7) return;
  // Glints, one to every 60 pt or so, the odd one gold.
  final int glints = (rect.width / 60).round().clamp(1, 7);
  for (int i = 0; i < glints; i++) {
    final double u = (i + 0.2 + 0.6 * snowHash(seed, 10 + i)) / glints;
    final double x = rect.left + rect.width * u;
    if (x < rect.left + radius * 0.4 || x > rect.right - radius * 0.4) {
      continue;
    }
    final double y =
        rect.top - shape.lift * (0.15 + 0.3 * snowHash(seed, 20 + i));
    final bool gold = snowHash(seed, 30 + i) > 0.7;
    canvas.drawPath(
      _star(Offset(x, y), 1.6 + 1.6 * snowHash(seed, 40 + i)),
      Paint()..color = gold ? colors.gold : colors.sparkle,
    );
  }
}
