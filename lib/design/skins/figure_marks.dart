import 'dart:ui';

/// What a mark on an exercise figure is, for a skin to give it its look.
enum FigureInk { body, hot, prop, trace, glow }

/// One mark of a figure's frame, in the canvas's own coordinates. The app works out where every mark goes, in paint
/// order; a skin decides only how it is drawn (Skin.paintFigure).
class FigureMark {
  const FigureMark.run(
    this.points, {
    required this.ink,
    required this.width,
    this.alpha = 1,
    this.far = false,
    this.closed = false,
  }) : centre = null,
       box = null,
       radius = 0,
       fill = false;

  const FigureMark.circle(
    Offset this.centre,
    this.radius, {
    required this.ink,
    required this.width,
    this.alpha = 1,
    this.fill = false,
  }) : points = const <Offset>[],
       box = null,
       far = false,
       closed = false;

  const FigureMark.box(
    Rect this.box,
    this.radius, {
    required this.ink,
    required this.width,
  }) : points = const <Offset>[],
       centre = null,
       alpha = 1,
       far = false,
       fill = false,
       closed = false;

  /// A line's two ends or a run's points; empty for a circle or a box.
  final List<Offset> points;
  final Offset? centre;
  final Rect? box;
  final double radius;
  final FigureInk ink;
  final double alpha;
  final double width;

  /// On the far side of a side view.
  final bool far;
  final bool closed;
  final bool fill;

  void addTo(Path path) {
    if (centre case final Offset c) {
      path.addOval(Rect.fromCircle(center: c, radius: radius));
    } else if (box case final Rect r) {
      path.addRRect(RRect.fromRectAndRadius(r, Radius.circular(radius)));
    } else if (points.isNotEmpty) {
      path.addPolygon(points, closed);
    }
  }

  Path get path {
    final Path out = Path();
    addTo(out);
    return out;
  }
}
