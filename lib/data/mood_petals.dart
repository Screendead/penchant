import 'dart:math';
import 'dart:ui' show Color, Offset, Path;

import 'package:tracker/data/dial_layout.dart';

// A mood log on the Day Dial: one petal per feeling, pointing out from the
// rim at the minute logged, in the units of the dial's 320-unit face. They
// stand outside the rim, clear of the meals' and sessions' halos (130), and
// stop short of the numerals at 152.
abstract final class MoodPetal {
  static const double base = 130;
  static const double halfWidth = 5;
  // By strength 1 to 5; a feeling picked with no strength takes the middle.
  static const List<double> lengths = <double>[9, 11, 13, 15, 17];
  static const double unknown = 13;
  static const double gap = 1.2;

  // Beside a numeral (00, 06, 12, 18) no petal reaches past this, so the
  // numeral stays whole.
  static const double besideNumeral = 140;
  static const double numeralReach = 0.2;

  // Where a tap or a screen reader finds the log.
  static const double centre = base + 8;

  static double length(int? strength) =>
      strength == null || strength < 1 || strength > lengths.length
      ? unknown
      : lengths[strength - 1];

  // [length] cut short where [angle] is near a numeral.
  static double reach(double angle, double length) {
    for (int hour = 0; hour < 24; hour += 6) {
      final double d = (angle - dialAngle(hour * 60.0)).abs() % (2 * pi);
      if (min(d, 2 * pi - d) < numeralReach) {
        return min(length, besideNumeral - base);
      }
    }
    return length;
  }

  // The rim's angle each of [petals] side-by-side petals is offset from the
  // log's own, so that neighbours touch at the base.
  static List<double> spread(int petals) {
    final double step = (2 * halfWidth + gap) / base;
    return <double>[
      for (int i = 0; i < petals; i++) (i - (petals - 1) / 2) * step,
    ];
  }

  // The angle a log of [petals] petals takes up along the rim.
  static double width(int petals) =>
      (max(1, petals) * (2 * halfWidth + gap) + gap) / base;

  // A petal pointing out along [angle]: full near the base, pointed at the
  // tip.
  static Path path(double angle, double length) {
    final Offset along = Offset(cos(angle), sin(angle));
    final Offset across = Offset(-sin(angle), cos(angle)) * (halfWidth * 1.4);
    final Offset b = dialPoint(angle, base);
    final Offset t = dialPoint(angle, base + length);
    final Offset near = b + along * (length * 0.05);
    final Offset far = b + along * (length * 0.6);
    return Path()
      ..moveTo(b.dx, b.dy)
      ..cubicTo(
        (near + across).dx,
        (near + across).dy,
        (far + across).dx,
        (far + across).dy,
        t.dx,
        t.dy,
      )
      ..cubicTo(
        (far - across).dx,
        (far - across).dy,
        (near - across).dx,
        (near - across).dy,
        b.dx,
        b.dy,
      )
      ..close();
  }
}

/// The rim angle of each log by id, from its minute and how many petals it
/// has, moved along the rim only as far as its neighbours need to be told
/// apart.
Map<String, double> layoutPetals(
  Map<String, ({double minute, int petals})> logs,
) {
  final List<({String id, double angle, double width})> sorted =
      <({String id, double angle, double width})>[
        for (final MapEntry<String, ({double minute, int petals})>(
              key: id,
              value: v,
            )
            in logs.entries)
          (
            id: id,
            angle: dialAngle(v.minute),
            width: MoodPetal.width(v.petals),
          ),
      ]..sort((a, b) => a.angle.compareTo(b.angle));
  final int n = sorted.length;
  if (n == 0) return const <String, double>{};
  // Cut the circle at its widest empty stretch, so that 23:59 and 00:00 are
  // neighbours and nothing is pushed across a gap that has room.
  int from = 0;
  double widest = -1;
  for (int i = 0; i < n; i++) {
    final double gap = i == 0
        ? sorted[0].angle + 2 * pi - sorted[n - 1].angle
        : sorted[i].angle - sorted[i - 1].angle;
    if (gap > widest) {
      widest = gap;
      from = i;
    }
  }
  final List<({String id, double angle, double width})> run =
      <({String id, double angle, double width})>[
        for (int k = 0; k < n; k++)
          if (sorted[(from + k) % n] case final s)
            (
              id: s.id,
              angle: s.angle + ((from + k) >= n ? 2 * pi : 0),
              width: s.width,
            ),
      ];
  final List<double> at = <double>[for (final r in run) r.angle];
  // Pairs pushed apart evenly; enough passes to settle a run of a dozen.
  for (int pass = 0; pass < 40; pass++) {
    bool moved = false;
    for (int i = 1; i < n; i++) {
      final double need = (run[i - 1].width + run[i].width) / 2;
      final double overlap = need - (at[i] - at[i - 1]);
      if (overlap > 1e-6) {
        at[i - 1] -= overlap / 2;
        at[i] += overlap / 2;
        moved = true;
      }
    }
    if (!moved) break;
  }
  return <String, double>{for (int i = 0; i < n; i++) run[i].id: at[i]};
}

/// One feeling's petal: its family's fill, or null for "can't say", drawn
/// hollow; and its strength, 1 to 5, or null.
typedef RimPetal = ({Color? fill, int? strength});
