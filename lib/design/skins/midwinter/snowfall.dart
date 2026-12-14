import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/midwinter/snow_cap.dart';
import 'package:tracker/design/skins/skin.dart';

// Midwinter's window layers: snow falling at three depths behind the
// shell's places, over a line of pines on the horizon, and frost creeping in
// from the window's corners over everything.

class _Depth {
  const _Depth(this.share, this.size, this.speed, this.sway, this.alpha);

  // Its share of the flakes, their radius, fall in pt/s, sway in pt, and
  // strength.
  final double share;
  final double size;
  final double speed;
  final double sway;
  final double alpha;
}

class Snowfall extends SkinLayer {
  const Snowfall();

  // Far, middle, near: the near ones are larger, faster and fewer.
  static const List<_Depth> _depths = <_Depth>[
    _Depth(0.5, 0.9, 16, 5, 0.38),
    _Depth(0.33, 1.6, 30, 9, 0.6),
    _Depth(0.17, 2.7, 52, 14, 0.85),
  ];

  // One flake to this many square points of window.
  static const double _area = 5200;

  @override
  bool get animated => true;

  // The near flakes fall about 52 points a second: fewer frames would show.
  @override
  int get fps => 24;

  // The pines never move.
  @override
  bool get hasStatic => true;

  @override
  void paintStatic(Canvas canvas, Size size, SkinLayerState state) =>
      _pines(canvas, size, state);

  // The tallest pine is 101 points.
  @override
  List<Rect> bakeAreas(Size size) => <Rect>[
    Rect.fromLTRB(0, size.height - 104, size.width, size.height),
  ];

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) {
    final bool dark = state.palette.brightness == Brightness.dark;
    // Snow on a dark ground; on a light one a white flake needs a frost
    // halo to show at all.
    final SnowColors snow = SnowColors.of(state.palette.brightness);
    final int count = (size.width * size.height / _area).round().clamp(12, 220);
    final double span = size.height + 40;
    final Paint fill = Paint();
    final Paint arm = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    int i = 0;
    for (final (int layer, _Depth depth) in _depths.indexed) {
      final int n = (count * depth.share).round();
      // On a pale ground a far flake needs more of itself to show.
      final double alpha = dark ? depth.alpha : 0.45 + 0.5 * depth.alpha;
      fill.color = snow.flake.withValues(alpha: alpha);
      arm.color = fill.color;
      for (int k = 0; k < n; k++, i++) {
        final double u = snowHash(i, 51);
        final double v = snowHash(i, 52);
        final double w = snowHash(i, 53);
        final double speed = depth.speed * (0.75 + 0.5 * w);
        final double y = (v * span + state.time * speed) % span - 20;
        final double x =
            u * size.width +
            math.sin(state.time * (0.35 + 0.5 * w) + u * 40) * depth.sway +
            // A light wind, stronger on the near flakes.
            math.sin(state.time * 0.11 + layer) * depth.sway;
        final double r = depth.size * (0.75 + 0.5 * snowHash(i, 54));
        final Offset at = Offset(x, y);
        if (layer < 2) {
          canvas.drawCircle(at, r, fill);
          continue;
        }
        // A near flake has its six arms, turning slowly as it falls.
        final double turn = state.time * (0.3 + 0.5 * w) + u * 6;
        arm.strokeWidth = r * 0.42;
        for (int a = 0; a < 3; a++) {
          final Offset d =
              Offset(
                math.cos(turn + a * math.pi / 3),
                math.sin(turn + a * math.pi / 3),
              ) *
              (r * 1.55);
          canvas.drawLine(at - d, at + d, arm);
        }
        canvas.drawCircle(at, r * 0.5, fill);
      }
    }
  }

  // A far line of pines along the foot of the window, snow on their boughs.
  void _pines(Canvas canvas, Size size, SkinLayerState state) {
    final bool dark = state.palette.brightness == Brightness.dark;
    final Color tree = dark ? const Color(0xFF12281F) : const Color(0xFFD3E3DB);
    final Color far = dark ? const Color(0xFF0E1F18) : const Color(0xFFE2ECE7);
    final Color snow = dark ? const Color(0x38FFFFFF) : const Color(0xE6FFFFFF);
    final double base = size.height;
    for (final (int row, Color color) in <Color>[far, tree].indexed) {
      final double step = row == 0 ? 34 : 52;
      final int n = (size.width / step).ceil() + 1;
      for (int i = 0; i < n; i++) {
        final int id = row * 100 + i;
        final double h = (row == 0 ? 54 : 84) * (0.6 + 0.6 * snowHash(id, 61));
        final double x = i * step + (snowHash(id, 62) - 0.5) * step * 0.7;
        final double w = h * 0.42;
        final Paint paint = Paint()..color = color;
        // Three tiers, widening toward the ground.
        for (int t = 0; t < 3; t++) {
          final double top = base - h + h * 0.24 * t;
          final double bottom = base - h + h * (0.46 + 0.27 * t);
          final double half = w * (0.42 + 0.29 * t);
          canvas.drawPath(
            Path()
              ..moveTo(x, top)
              ..lineTo(x + half, bottom)
              ..lineTo(x - half, bottom)
              ..close(),
            paint,
          );
          if (row == 1) {
            canvas.drawPath(
              Path()
                ..moveTo(x, top)
                ..lineTo(x + half * 0.5, top + (bottom - top) * 0.5)
                ..quadraticBezierTo(
                  x,
                  top + (bottom - top) * 0.34,
                  x - half * 0.42,
                  top + (bottom - top) * 0.42,
                )
                ..close(),
              Paint()..color = snow,
            );
          }
        }
      }
    }
  }
}

class Frost extends SkinLayer {
  const Frost();

  static double _full(Size size) => math.min(size.shortestSide * 0.3, 132);

  // The frost lies in the corners only: four small images, not a window's
  // worth. A fern's barbs end within 1.12 of its corner's reach.
  @override
  List<Rect> bakeAreas(Size size) {
    final double top = _full(size) * 1.15 + 2;
    final double foot = _full(size) * 0.55 * 1.15 + 2;
    final Rect window = Offset.zero & size;
    return <Rect>[
      Rect.fromLTWH(0, 0, top, top),
      Rect.fromLTWH(size.width - top, 0, top, top),
      Rect.fromLTWH(0, size.height - foot, foot, foot),
      Rect.fromLTWH(size.width - foot, size.height - foot, foot, foot),
    ].map(window.intersect).toList();
  }

  @override
  void paint(Canvas canvas, Size size, SkinLayerState state) {
    final bool dark = state.palette.brightness == Brightness.dark;
    final Color ice = dark ? const Color(0xFFDDEEFF) : const Color(0xFF6FA5C9);
    final double full = _full(size);
    for (final (int corner, Offset at) in <Offset>[
      Offset.zero,
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ].indexed) {
      // Less at the foot, where the bar's words are.
      final bool foot = corner > 1;
      final double reach = foot ? full * 0.55 : full;
      final double strength = foot ? 0.55 : 1;
      // A breath of mist in the corner, then ferns of ice growing out of it.
      canvas.drawCircle(
        at,
        reach,
        Paint()
          ..shader = ui.Gradient.radial(at, reach, <Color>[
            ice.withValues(alpha: dark ? 0.13 : 0.16),
            ice.withValues(alpha: 0),
          ]),
      );
      final double inward = math.atan2(
        size.height / 2 - at.dy,
        size.width / 2 - at.dx,
      );
      final Paint line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round;
      for (int f = 0; f < 5; f++) {
        final int id = corner * 10 + f;
        final double angle =
            inward + (f - 2) * 0.34 + (snowHash(id, 71) - 0.5) * 0.2;
        final double length = reach * (0.45 + 0.5 * snowHash(id, 72));
        _fern(
          canvas,
          at,
          angle,
          length,
          foot ? 2 : 3,
          id,
          line,
          ice,
          (dark ? 0.34 : 0.42) * strength,
        );
      }
    }
  }

  void _fern(
    Canvas canvas,
    Offset from,
    double angle,
    double length,
    int depth,
    int id,
    Paint line,
    Color ice,
    double alpha,
  ) {
    final Offset to = from + Offset(math.cos(angle), math.sin(angle)) * length;
    line
      ..strokeWidth = 0.5 + depth * 0.3
      ..shader = ui.Gradient.linear(from, to, <Color>[
        ice.withValues(alpha: alpha),
        ice.withValues(alpha: alpha * 0.15),
      ]);
    canvas.drawLine(from, to, line);
    if (depth == 0) return;
    final int barbs = 3 + depth;
    for (int i = 1; i <= barbs; i++) {
      final double u = i / (barbs + 1);
      final Offset at = Offset.lerp(from, to, u)!;
      final double spread = 0.75 + 0.3 * snowHash(id * 7 + i, 73);
      final double l = length * 0.34 * (1 - u * 0.6);
      _fern(
        canvas,
        at,
        angle + spread,
        l,
        depth - 1,
        id * 7 + i,
        line,
        ice,
        alpha * (1 - u * 0.5),
      );
      _fern(
        canvas,
        at,
        angle - spread,
        l,
        depth - 1,
        id * 11 + i,
        line,
        ice,
        alpha * (1 - u * 0.5),
      );
    }
  }
}

/// Fairy lights strung in swags along the top of [rect], each bulb glowing
/// and dimming in its own time. [time] 0 holds them all lit.
void paintFairyLights(
  Canvas canvas,
  Rect rect,
  double time, {
  required bool dark,
  double drop = 4,
  double swag = 78,
}) {
  const List<Color> bulbs = <Color>[
    Color(0xFFE0425E), // cranberry
    Color(0xFFF2C14E), // gold
    Color(0xFF4FB97F), // pine
    Color(0xFFF4F7FF), // frost
  ];
  // The string runs either side of the middle, where the Log button's cap
  // stands in its way.
  if (rect.width > 220) {
    const double gap = 46;
    for (final Rect half in <Rect>[
      Rect.fromLTRB(rect.left, rect.top, rect.center.dx - gap, rect.bottom),
      Rect.fromLTRB(rect.center.dx + gap, rect.top, rect.right, rect.bottom),
    ]) {
      paintFairyLights(canvas, half, time, dark: dark, drop: drop, swag: swag);
    }
    return;
  }
  final int swags = math.max(1, (rect.width / swag).round());
  final double w = rect.width / swags;
  final Paint wire = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1
    ..color = dark ? const Color(0xFF2E4A3D) : const Color(0xFF3E5E4F);
  final Path string = Path()..moveTo(rect.left, rect.top);
  for (int i = 0; i < swags; i++) {
    final double x = rect.left + w * i;
    string.quadraticBezierTo(x + w / 2, rect.top + drop * 2, x + w, rect.top);
  }
  canvas.drawPath(string, wire);
  int n = 0;
  for (int i = 0; i < swags; i++) {
    for (int k = 0; k < 3; k++, n++) {
      final double u = (k + 0.5) / 3;
      final double x = rect.left + w * (i + u);
      // The same quadratic the wire follows.
      final double y = rect.top + drop * 4 * u * (1 - u) + 2.5;
      final Color color = bulbs[n % bulbs.length];
      final double glow = time == 0
          ? 1
          : 0.5 +
                0.5 *
                    math.sin(
                      time * (1.1 + 0.9 * snowHash(n, 81)) +
                          snowHash(n, 82) * 6.283,
                    );
      final Offset at = Offset(x, y);
      canvas
        ..drawCircle(
          at,
          7,
          Paint()
            ..shader = ui.Gradient.radial(at, 7, <Color>[
              color.withValues(alpha: (dark ? 0.5 : 0.32) * glow),
              color.withValues(alpha: 0),
            ]),
        )
        ..drawCircle(
          at,
          2.4,
          Paint()
            ..color = Color.lerp(color.withValues(alpha: 0.55), color, glow)!,
        )
        ..drawCircle(
          at - const Offset(0.6, 0.7),
          0.8,
          Paint()
            ..color = const Color(0xFFFFFFFF).withValues(alpha: 0.75 * glow),
        );
    }
  }
}
