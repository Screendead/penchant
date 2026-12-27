import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:tracker/design/skin_art/terminal/terminal_palette.dart';
import 'package:tracker/design/skins/figure_marks.dart';

/// An exercise figure in phosphor cells: every mark laid onto a coarse grid, the working limbs bright, with a glow.
void paintTermFigure(
  Canvas canvas,
  Size size,
  List<FigureMark> marks,
  TermInk ink,
) {
  final double cell = math.max(2, (size.shortestSide / 64).roundToDouble());
  Color colour(FigureMark m) => switch (m.ink) {
    FigureInk.hot => m.far ? ink.dim : ink.bright,
    FigureInk.glow => ink.phosphor.withValues(alpha: 0.5 * m.alpha),
    FigureInk.trace => ink.faint,
    FigureInk.prop => m.alpha < 1 ? ink.faint : ink.dim,
    FigureInk.body => m.far ? ink.faint : ink.phosphor.withValues(alpha: 0.75),
  };

  final List<(Color, Path)> layers = <(Color, Path)>[];
  final Path glow = Path();
  for (final FigureMark m in marks) {
    final Path cells = Path();
    for (final (int x, int y) in _cells(m, cell)) {
      final Rect r = Rect.fromLTWH(x * cell, y * cell, cell - 0.5, cell - 0.5);
      cells.addRect(r);
      if (m.ink == FigureInk.hot && !m.far) glow.addRect(r);
    }
    layers.add((colour(m), cells));
  }
  canvas.drawPath(
    glow,
    Paint()
      ..color = ink.phosphor.withValues(alpha: 0.6)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, cell * 1.5),
  );
  for (final (Color color, Path cells) in layers) {
    canvas.drawPath(
      cells,
      Paint()
        ..color = color
        ..isAntiAlias = false,
    );
  }
}

Set<(int, int)> _cells(FigureMark m, double cell) {
  final Set<(int, int)> out = <(int, int)>{};
  final int thick = math.max(1, (m.width / cell).round());
  if (m.centre case final Offset c) {
    final bool ring = !m.fill || m.ink == FigureInk.body;
    final int n = (m.radius / cell).ceil() + 1;
    final int cx = (c.dx / cell).floor(), cy = (c.dy / cell).floor();
    for (int dx = -n; dx <= n; dx++) {
      for (int dy = -n; dy <= n; dy++) {
        final double d = math.sqrt(dx * dx + dy * dy) * cell;
        if (ring ? (d - m.radius).abs() < cell * 0.75 : d <= m.radius) {
          out.add((cx + dx, cy + dy));
        }
      }
    }
  } else if (m.box case final Rect r) {
    _run(
      out,
      <Offset>[r.topLeft, r.topRight, r.bottomRight, r.bottomLeft],
      cell,
      1,
      closed: true,
    );
  } else {
    // A run of several points, such as rope or cloth, is drawn a cell finer than a limb.
    _run(
      out,
      m.points,
      cell,
      m.points.length > 2 ? math.max(1, thick - 1) : thick,
      closed: m.closed,
    );
  }
  return out;
}

void _run(
  Set<(int, int)> out,
  List<Offset> points,
  double cell,
  int thick, {
  required bool closed,
}) {
  final int low = -((thick - 1) ~/ 2);
  for (int i = 0; i < points.length - (closed ? 0 : 1); i++) {
    final Offset a = points[i], b = points[(i + 1) % points.length];
    final Offset by = b - a;
    final int steps =
        math.max(1, (math.max(by.dx.abs(), by.dy.abs()) / cell).ceil()) * 2;
    for (int s = 0; s <= steps; s++) {
      final Offset p = a + by * (s / steps);
      final int x = (p.dx / cell).floor(), y = (p.dy / cell).floor();
      for (int dx = low; dx < low + thick; dx++) {
        for (int dy = low; dy < low + thick; dy++) {
          out.add((x + dx, y + dy));
        }
      }
    }
  }
}
