import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// How a chart draws under the theme on screen: the app's curves, round
/// caps and round points, or, under a skin that squares every corner,
/// straight runs, square points and dotted grid lines, as a terminal plots.
/// Under the app's own corners each returns what it was given.
class ChartLook {
  const ChartLook._(this.square);

  final bool square;

  bool curved(bool curved) => curved && !square;

  bool roundCap(bool round) => round && !square;

  FlLine grid(FlLine line) => square
      ? FlLine(
          color: line.color,
          gradient: line.gradient,
          strokeWidth: line.strokeWidth,
          dashArray: const <int>[1, 3],
        )
      : line;

  FlDotPainter dot(FlDotCirclePainter dot) => square
      ? FlDotSquarePainter(
          color: dot.color,
          size: dot.radius * 2,
          strokeColor: dot.strokeColor,
          strokeWidth: dot.strokeWidth,
        )
      : dot;
}

ChartLook chartLook(BuildContext context) => ChartLook._(skinSquare(context));
