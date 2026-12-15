import 'dart:math';
import 'dart:ui' show Offset, Path, Rect;

import 'package:tracker/data/mood.dart' show MoodTouch;

// The mood wheel's geometry, as the round 32 prototype has it
// (docs/pitch/round-32/proto-e.html) on its 300-unit box: rim 148, hub 39,
// five strength bands between them, and 14 units of slop past the rim where
// a lift still counts. Wedges are centred on their angle, clockwise from 12
// o'clock, so the first family straddles the top. Under a skin with no curves
// the wheel is a polygon: each wedge's edges are straight and strength is
// the distance along the wedge's middle, so the bands stay even.
abstract final class MoodWheelGeometry {
  static const double _box = 300;
  static const double rim = 148 / _box;
  static const double hub = 39 / _box;
  static const double slop = 14 / _box;
  static const int bands = 5;
  // Where a wedge's name sits, in bands out from the hub.
  static const double labelBands = 2.6;
}

enum MoodWheelZone { hub, wheel, off }

/// Where a touch is on the wheel: the family under it, its strength band (null
/// unless [zone] is [MoodWheelZone.wheel]) and the raw point.
typedef MoodWheelHit = ({
  MoodWheelZone zone,
  int index,
  int? strength,
  MoodTouch touch,
});

/// The wheel's sizes for a box [side] points across.
class MoodWheelShape {
  const MoodWheelShape(this.side, this.count, {this.straight = false});

  final double side;
  final int count;
  final bool straight;

  double get radius => side * MoodWheelGeometry.rim;
  double get hub => side * MoodWheelGeometry.hub;
  double get slop => side * MoodWheelGeometry.slop;
  Offset get centre => Offset(side / 2, side / 2);
  double get step => 2 * pi / count;

  // A polygon's corners sit on the rim and the hub's circle; strength runs
  // along the middle of each wedge, to the outer edge's midpoint.
  double get _squash => straight ? cos(pi / count) : 1;
  double get outer => radius * _squash;
  double get inner => hub;
  double get band => (outer - inner) / MoodWheelGeometry.bands;

  /// The middle of wedge [i], clockwise from 12 o'clock.
  double middle(int i) => i * step;

  /// Wedge [i]'s index for a point [fromCentre] the centre.
  int indexAt(Offset fromCentre) {
    double a = atan2(fromCentre.dx, -fromCentre.dy);
    if (a < 0) a += 2 * pi;
    return (a / step).round() % count;
  }

  MoodWheelHit hit(Offset local) {
    final Offset d = local - centre;
    final int i = indexAt(d);
    final double r = d.distance;
    final double along = straight ? r * cos(atan2(d.dx, -d.dy) - middle(i)) : r;
    final MoodWheelZone zone = along < inner
        ? MoodWheelZone.hub
        : along > outer + slop
        ? MoodWheelZone.off
        : MoodWheelZone.wheel;
    final int strength = ((min(along, outer) - inner) / band).ceil().clamp(
      1,
      MoodWheelGeometry.bands,
    );
    return (
      zone: zone,
      index: i,
      strength: zone == MoodWheelZone.wheel ? strength : null,
      touch: MoodTouch(d.dx / radius, -d.dy / radius),
    );
  }

  /// Where a stored [touch] sits in the box.
  Offset pointOf(MoodTouch touch) =>
      centre + Offset(touch.x * radius, -touch.y * radius);

  Offset _at(double angle, double r) =>
      centre + Offset(sin(angle) * r, -cos(angle) * r);

  /// Wedge [i] between distances [from] and [to] along its middle; the whole
  /// wedge by default.
  Path wedge(int i, {double? from, double? to}) {
    final double r0 = from ?? inner;
    final double r1 = to ?? outer;
    final double a0 = middle(i) - step / 2;
    final double a1 = middle(i) + step / 2;
    if (straight) {
      // Distances along the middle are a polygon's apothems: its corners
      // sit that much further out.
      final double k = 1 / _squash;
      final Offset p0 = _at(a0, r1 * k);
      final Offset p1 = _at(a1, r1 * k);
      final Offset p2 = _at(a1, r0 * k);
      final Offset p3 = _at(a0, r0 * k);
      return Path()
        ..moveTo(p0.dx, p0.dy)
        ..lineTo(p1.dx, p1.dy)
        ..lineTo(p2.dx, p2.dy)
        ..lineTo(p3.dx, p3.dy)
        ..close();
    }
    // Canvas angles run from 3 o'clock; these from 12.
    final double c0 = a0 - pi / 2;
    final Path path = Path()
      ..moveTo(_at(a0, r1).dx, _at(a0, r1).dy)
      ..arcTo(Rect.fromCircle(center: centre, radius: r1), c0, step, false)
      ..lineTo(_at(a1, r0).dx, _at(a1, r0).dy)
      ..arcTo(
        Rect.fromCircle(center: centre, radius: r0),
        c0 + step,
        -step,
        false,
      )
      ..close();
    return path;
  }

  /// Strength band [k] (1 to 5) of wedge [i], a point in from each of its
  /// edges so lit bands read as steps.
  Path bandOf(int i, int k) =>
      wedge(i, from: inner + (k - 1) * band + 1, to: inner + k * band - 1);

  /// The ring between bands [k] and [k] + 1, as a closed outline.
  Path ring(int k) {
    final double r = inner + k * band;
    if (!straight) {
      return Path()..addOval(Rect.fromCircle(center: centre, radius: r));
    }
    final Path path = Path();
    for (int i = 0; i <= count; i++) {
      final Offset p = _at(middle(i) - step / 2, r / _squash);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  /// The hub's outline.
  Path hubPath() => straight
      ? (Path()..addPolygon(<Offset>[
          for (int i = 0; i < count; i++)
            _at(middle(i) - step / 2, inner / _squash),
        ], true))
      : (Path()..addOval(Rect.fromCircle(center: centre, radius: inner)));

  /// Where wedge [i]'s name sits.
  Offset labelPoint(int i) =>
      _at(middle(i), inner + MoodWheelGeometry.labelBands * band);
}
