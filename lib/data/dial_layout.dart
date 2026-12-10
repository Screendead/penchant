import 'dart:math';
import 'dart:ui' show Offset, Path, PathOperation, Radius, Rect;

// The Day Dial's face in the units of the design's 320-unit viewBox, centred
// on the origin; a painter scales by its side over [DialFace.side].
abstract final class DialFace {
  static const double side = 320;
  static const double disc = 124;
  static const double hub = 44;
  static const double numerals = 152;
  static const double majorSpokeInner = 54;
  static const double majorSpokeOuter = 140;
  static const double minorSpokeInner = 64;
  static const double minorSpokeOuter = 132;
  static const double hand = 140;
  static const double handDot = 3.2;
  static const double handTip = 3.6;
  static const double clearRing = 116;
  static const double clearBand = 16;
  // The first entry of a habit in an hour sits on the first track; later
  // ones in the same hour step out and in, then repeat.
  static const List<double> tracks = <double>[100, 116, 84, 68];
  static const double beadBase = 7.5;
  static const double beadMin = 5;
  static const double beadMax = 14;
  static const double beadGap = 1.5;
  static const double beadHitSlop = 6;
  // At this many entries or fewer each bead carries its time.
  static const int timedBeads = 4;
  // Above this many entries in a day, an hour holding more than one entry
  // draws them as one arc labelled with its count.
  static const int mergeAbove = 48;
}

// A spoke's opacity, as a fraction of the spoke token's, for [clear] from 0
// (entries) to 1 (a clear day). On a clear day the majors are decoration
// (Jack, 2026-11-06): the 00/06/12/18 numerals give the
// time, so the majors drop below the 3:1 floor to the mock-up's 25% with the
// minors.
double spokeOpacity({required bool major, required double clear}) =>
    major ? 1 - 0.75 * clear : 0.45 - 0.2 * clear;

const int minutesPerDay = 24 * 60;

// The wall-clock minute, not the time elapsed since midnight: on a day that
// gains or loses an hour, 15:00 still sits where the face says 15.
double minuteOfDay(DateTime local) =>
    local.hour * 60 + local.minute + local.second / 60;

// Radians clockwise from 00 at the top, in screen coordinates (y down).
double dialAngle(double minute) => minute / minutesPerDay * 2 * pi - pi / 2;

Offset dialPoint(double angle, double radius) =>
    Offset(radius * cos(angle), radius * sin(angle));

// The middle of a habit's entries, so one unusual entry does not move it. A
// habit with no positive entry counts each as its own size.
double typicalQuantity(Iterable<num> quantities) {
  final List<num> sorted = quantities.where((num q) => q > 0).toList()..sort();
  if (sorted.isEmpty) {
    return 1;
  }
  final int mid = sorted.length ~/ 2;
  return sorted.length.isOdd
      ? sorted[mid].toDouble()
      : (sorted[mid - 1] + sorted[mid]) / 2;
}

// A bead's area grows with its quantity against the habit's typical entry.
double beadRadius(num quantity, double typical) {
  final double ratio = typical > 0 ? max(0, quantity) / typical : 1;
  return (DialFace.beadBase * sqrt(ratio)).clamp(
    DialFace.beadMin,
    DialFace.beadMax,
  );
}

class DialBeadInput {
  const DialBeadInput({
    required this.id,
    required this.habit,
    required this.minute,
    required this.radius,
    this.event,
  });

  final String id;
  final String habit;
  final double minute;
  final double radius;

  /// What made this entry, when the same thing made others: those of one
  /// event at one minute stack outward at its angle.
  final String? event;
}

class BeadPlacement {
  const BeadPlacement({
    required this.angle,
    required this.track,
    required this.radius,
    this.stacked = false,
  });

  final double angle;
  final double track;
  final double radius;

  /// Over another bead of its event, which carries the time for both.
  final bool stacked;

  Offset get position => dialPoint(angle, track);
}

// Where each bead sits, by id. Beads keep their time's angle except where
// neighbours on one track would touch: those are pushed apart along the arc
// until their edges are [DialFace.beadGap] apart, never off the track. The
// [arcs] hold still on their track and push its beads clear the same way.
// Between two arcs an hour has about 24.7 units of track; a bead too wide
// for that sits midway, overlapping both arcs equally.
Map<String, BeadPlacement> layoutBeads(
  Iterable<DialBeadInput> beads, {
  Iterable<HourArc> arcs = const <HourArc>[],
}) {
  final List<DialBeadInput> ordered = beads.toList()
    ..sort((DialBeadInput a, DialBeadInput b) {
      final int byTime = a.minute.compareTo(b.minute);
      return byTime != 0 ? byTime : a.id.compareTo(b.id);
    });

  final Map<String, List<DialBeadInput>> events =
      <String, List<DialBeadInput>>{};
  String? eventKey(DialBeadInput b) =>
      b.event == null ? null : '${b.event}:${b.minute.floor()}';
  for (final DialBeadInput bead in ordered) {
    if (eventKey(bead) case final String key) {
      (events[key] ??= <DialBeadInput>[]).add(bead);
    }
  }

  final Map<String, int> perHour = <String, int>{};
  final Map<double, List<_Slot>> byTrack = <double, List<_Slot>>{};
  final List<_Slot> slots = <_Slot>[];
  void place(_Slot slot, double track) {
    slots.add(slot);
    (byTrack[track] ??= <_Slot>[]).add(slot);
  }

  for (final DialBeadInput bead in ordered) {
    final String key = '${bead.habit}:${bead.minute ~/ 60}';
    final int n = perHour[key] ?? 0;
    perHour[key] = n + 1;
    final List<DialBeadInput>? stack = events[eventKey(bead)];
    if (stack == null || stack.length < 2) {
      final double track = DialFace.tracks[n % DialFace.tracks.length];
      place(
        _Slot(bead.id, _Pivot(dialAngle(bead.minute)), track, bead.radius),
        track,
      );
    } else if (identical(stack.first, bead)) {
      final _Pivot pivot = _Pivot(dialAngle(bead.minute));
      final List<double> out = stackTracks(<double>[
        for (final DialBeadInput b in stack) b.radius,
      ]);
      for (final (int i, DialBeadInput b) in stack.indexed) {
        // Neighbours are told apart on the nearest of the four tracks.
        place(
          _Slot(b.id, pivot, out[i], b.radius, stacked: i > 0),
          DialFace.tracks.reduce(
            (double x, double y) =>
                (x - out[i]).abs() <= (y - out[i]).abs() ? x : y,
          ),
        );
      }
    }
  }
  for (final HourArc arc in arcs) {
    (byTrack[HourArc.track] ??= <_Slot>[]).add(
      _Slot(
        'hour-${arc.hour}',
        _Pivot(arc.middle),
        HourArc.track,
        (arc.end - arc.start) / 2 * HourArc.track + HourArc.half,
        fixed: true,
      ),
    );
  }
  _spread(byTrack, gap: DialFace.beadGap);

  return <String, BeadPlacement>{
    for (final _Slot s in slots)
      s.id: BeadPlacement(
        angle: s.angle,
        track: s.track,
        radius: s.radius,
        stacked: s.stacked,
      ),
  };
}

// How far out each bead of one event sits, the first on the first track and
// each next touching the one before. A stack that would cross the rim starts
// further in, and one too deep for the face closes up.
List<double> stackTracks(List<double> radii) {
  const double step = 16;
  final List<double> gaps = <double>[
    for (int i = 0; i + 1 < radii.length; i++)
      max(step, radii[i] + radii[i + 1] + 1),
  ];
  final double depth = gaps.fold(0, (double a, double b) => a + b);
  final double rim = DialFace.disc - radii.last;
  final double hub = DialFace.hub + 6 + radii.first;
  double at = min(DialFace.tracks.first, rim - depth);
  double squeeze = 1;
  if (at < hub) {
    at = hub;
    squeeze = (rim - hub) / depth;
  }
  return <double>[at, for (final double g in gaps) at += g * squeeze];
}

// Pushes neighbours on each track apart until their edges are [gap] apart,
// fixed slots holding still.
void _spread(Map<double, List<_Slot>> byTrack, {required double gap}) {
  for (final List<_Slot> onTrack in byTrack.values) {
    onTrack.sort((_Slot a, _Slot b) => a.angle.compareTo(b.angle));
  }
  void separate(double track, _Slot p, _Slot q, double angleGap) {
    final double need = p.radius + q.radius + gap;
    final double there = angleGap * track;
    if (there < need && !(p.fixed && q.fixed) && !identical(p.pivot, q.pivot)) {
      final double push = (need - there) / track;
      p.pivot.angle -= q.fixed ? push : (p.fixed ? 0 : push / 2);
      q.pivot.angle += p.fixed ? push : (q.fixed ? 0 : push / 2);
    }
  }

  // Track by track within a pass, since a stack is on more than one.
  for (int pass = 0; pass < 8; pass++) {
    for (final MapEntry<double, List<_Slot>>(key: track, value: onTrack)
        in byTrack.entries) {
      for (int i = 0; i + 1 < onTrack.length; i++) {
        separate(
          track,
          onTrack[i],
          onTrack[i + 1],
          onTrack[i + 1].angle - onTrack[i].angle,
        );
      }
      // The face is a circle: the day's last bead neighbours its first
      // across 00.
      if (onTrack.length > 1) {
        separate(
          track,
          onTrack.last,
          onTrack.first,
          onTrack.first.angle + 2 * pi - onTrack.last.angle,
        );
      }
    }
  }

  // A pass pushes a bead the whole way off each arc in turn, so one that
  // fits between neither would end up overlapping only the second.
  for (final MapEntry<double, List<_Slot>>(key: track, value: onTrack)
      in byTrack.entries) {
    final int n = onTrack.length;
    for (int i = 0; n >= 3 && i < n; i++) {
      final _Slot s = onTrack[i];
      final _Slot before = onTrack[(i - 1 + n) % n];
      final _Slot after = onTrack[(i + 1) % n];
      if (s.fixed || !before.fixed || !after.fixed) {
        continue;
      }
      final double from =
          before.angle + before.radius / track - (i == 0 ? 2 * pi : 0);
      final double to =
          after.angle - after.radius / track + (i == n - 1 ? 2 * pi : 0);
      if ((to - from) * track < 2 * (s.radius + gap)) {
        s.pivot.angle = (from + to) / 2;
      }
    }
  }
}

// Shared by the beads of a stack, which move as one.
class _Pivot {
  _Pivot(this.angle);

  double angle;
}

class _Slot {
  _Slot(
    this.id,
    this.pivot,
    this.track,
    this.radius, {
    this.fixed = false,
    this.stacked = false,
  });

  final String id;
  final _Pivot pivot;
  final double track;
  final double radius;
  final bool fixed;
  final bool stacked;

  double get angle => pivot.angle;
}

// A dot on the rim: a meal, at its time.
abstract final class RimDot {
  static const double radius = 4;
  // The ground cut round it, so that it stands off the rim and the spokes.
  static const double halo = 6;
}

// The angle of each rim dot by id, at its minute, moved along the rim only as
// far as its neighbours need to be told apart.
Map<String, double> layoutRimDots(Map<String, double> minutes) {
  final List<_Slot> slots = <_Slot>[
    for (final MapEntry<String, double>(key: id, value: minute)
        in minutes.entries)
      _Slot(id, _Pivot(dialAngle(minute)), DialFace.disc, RimDot.radius),
  ];
  _spread(<double, List<_Slot>>{DialFace.disc: slots}, gap: 2);
  return <String, double>{for (final _Slot s in slots) s.id: s.angle};
}

// A session's stretch of the rim, from [minute] for [minutes], with round
// ends whose centres are [start] and [end]. A short one is drawn long enough
// to read as a stretch, and none crosses midnight, where the face begins
// again.
class RimArc {
  factory RimArc(double minute, double minutes) {
    final double drawn = max(minutes, shortest);
    final double from = min(minute, minutesPerDay - drawn);
    return RimArc._(dialAngle(from), dialAngle(from + drawn));
  }

  const RimArc._(this.start, this.end);

  static const double shortest = 12;
  static const double width = 9;
  static const double hollow = 5;
  static const double halo = 13;

  final double start;
  final double end;

  double get middle => (start + end) / 2;

  Rect get bounds {
    Rect all = Rect.fromCircle(
      center: dialPoint(start, DialFace.disc),
      radius: width / 2,
    );
    for (int i = 1; i <= 8; i++) {
      all = all.expandToInclude(
        Rect.fromCircle(
          center: dialPoint(start + (end - start) * i / 8, DialFace.disc),
          radius: width / 2,
        ),
      );
    }
    return all;
  }

  // From [point] to the nearest of the arc's centre line.
  double distanceTo(Offset point) {
    final double angle = atan2(point.dy, point.dx);
    final double along = (angle - start) % (2 * pi);
    if (along <= end - start) {
      return (point.distance - DialFace.disc).abs();
    }
    return min(
      (point - dialPoint(start, DialFace.disc)).distance,
      (point - dialPoint(end, DialFace.disc)).distance,
    );
  }
}

// Where a bead's time label goes, relative to the bead's centre: toward the
// hub, so it never covers the rim. [align] is -1 when the label's right edge
// sits there, 0 when its centre does and 1 when its left edge does.
({Offset offset, int align}) beadLabelOffset(double angle, double radius) {
  final double dx = -cos(angle) * (radius + 8);
  final double dy = -sin(angle) * (radius + 10);
  return (
    offset: Offset(dx, dy),
    align: dx.abs() < 5
        ? 0
        : dx > 0
        ? 1
        : -1,
  );
}

// The hours, 0 to 23, whose entries merge into one arc: on a day of more than
// [DialFace.mergeAbove] entries, each hour that holds more than one.
Set<int> denseHours(Iterable<double> minutes) {
  final List<double> all = minutes.toList();
  if (all.length <= DialFace.mergeAbove) {
    return const <int>{};
  }
  final Map<int, int> perHour = <int, int>{};
  for (final double minute in all) {
    final int hour = minute ~/ 60;
    perHour[hour] = (perHour[hour] ?? 0) + 1;
  }
  return <int>{
    for (final MapEntry<int, int>(:key, :value) in perHour.entries)
      if (value > 1) key,
  };
}

// An hour's arc on the first track, a bead wide, with round ends. [start] and
// [end] are the angles of its ends' centres, inset so neighbouring hours'
// arcs stay [DialFace.beadGap] apart.
class HourArc {
  HourArc(this.hour)
    : start = dialAngle(hour * 60.0) + _inset,
      end = dialAngle((hour + 1) * 60.0) - _inset;

  static const double track = 100;
  static const double half = DialFace.beadBase;
  static const double _inset = (half + DialFace.beadGap / 2) / track;
  // The angle a round end adds beyond its centre.
  static const double _cap = half / track;

  final int hour;
  final double start;
  final double end;

  double get middle => (start + end) / 2;

  // The arc's outline at [radius] from the centre and [width] across, both
  // scaled from [track] and [half] as the dial contracts or the arc springs.
  Path outline({double radius = track, double width = half}) {
    final Path path = Path()..moveTo(0, 0);
    if (radius <= 0 || width <= 0) {
      return path;
    }
    final Offset outerStart = dialPoint(start, radius + width);
    return Path()
      ..moveTo(outerStart.dx, outerStart.dy)
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: radius + width),
        start,
        end - start,
        false,
      )
      ..arcToPoint(
        dialPoint(end, radius - width),
        radius: Radius.circular(width),
      )
      ..arcTo(
        Rect.fromCircle(center: Offset.zero, radius: radius - width),
        end,
        start - end,
        false,
      )
      ..arcToPoint(outerStart, radius: Radius.circular(width))
      ..close();
  }

  // The arc cut into consecutive pieces in proportion to [counts], from its
  // start clockwise.
  List<Path> shares(
    List<int> counts, {
    double radius = track,
    double width = half,
  }) {
    final Path whole = outline(radius: radius, width: width);
    final int total = counts.fold(0, (int sum, int n) => sum + n);
    if (total == 0 || radius <= 0 || width <= 0) {
      return <Path>[for (final int _ in counts) Path()];
    }
    final double from = start - _cap;
    final double span = end + _cap - from;
    final double reach = (radius + width) * 2;
    final List<Path> out = <Path>[];
    double at = from;
    for (final int n in counts) {
      final double next = at + span * n / total;
      final Offset a = dialPoint(at, reach);
      final Path wedge = Path()
        ..moveTo(0, 0)
        ..lineTo(a.dx, a.dy)
        ..arcTo(
          Rect.fromCircle(center: Offset.zero, radius: reach),
          at,
          next - at,
          false,
        )
        ..close();
      out.add(Path.combine(PathOperation.intersect, whole, wedge));
      at = next;
    }
    return out;
  }

  // The minute of the day a point on the face points at, for a tap.
  static double minuteAt(Offset point) {
    final double turn = ((atan2(point.dy, point.dx) + pi / 2) / (2 * pi)) % 1;
    return turn * minutesPerDay;
  }
}
