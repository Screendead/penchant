import 'dart:math';

import 'package:tracker/call_it/calls.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/insights/stats.dart';

/// Weeks scored before a lean or the ranges' hit rate is worded.
const int callFloorWeeks = 4;

/// One finished week of one item.
class ScoredWeek {
  const ScoredWeek({
    required this.weekStart,
    required this.lo,
    required this.mid,
    required this.hi,
    required this.actual,
  });

  final DateTime weekStart;
  final num lo;
  final num mid;
  final num hi;
  final num actual;

  bool get inside => actual >= lo && actual <= hi;

  /// Positive when the week came out above the guess: guessed low.
  num get error => actual - mid;
}

/// One item over every finished week it was called for, oldest first.
class ItemScore {
  ItemScore(this.id, this.weeks);

  final String id;
  final List<ScoredWeek> weeks;

  int get n => weeks.length;

  int get held => weeks.where((ScoredWeek w) => w.inside).length;

  double get meanError =>
      mean(<double>[for (final ScoredWeek w in weeks) w.error.toDouble()]);

  /// The 95% t interval of the mean signed error; null below
  /// [callFloorWeeks].
  Interval? get interval {
    if (n < callFloorWeeks) return null;
    final List<double> errors = <double>[
      for (final ScoredWeek w in weeks) w.error.toDouble(),
    ];
    final double half = tQuantile975(n - 1) * sqrt(sampleVariance(errors) / n);
    return Interval(meanError - half, meanError + half);
  }

  /// +1 guessed low (the week came out higher), -1 guessed high, null for
  /// no steady lean: too few weeks, or an interval that holds zero.
  int? get lean {
    final Interval? i = interval;
    if (i == null) return null;
    if (i.low > 0) return 1;
    if (i.high < 0) return -1;
    return null;
  }

  /// Weeks that went the way of [lean].
  int get leaningWeeks => lean == null
      ? 0
      : weeks.where((ScoredWeek w) => w.error.sign == lean).length;
}

/// The 0.975 quantile of Student's t with [df] degrees of freedom.
double tQuantile975(int df) {
  double lo = 0;
  double hi = 700;
  for (int i = 0; i < 80; i++) {
    final double t = (lo + hi) / 2;
    if (studentTCdf(t, df.toDouble()) < 0.975) {
      lo = t;
    } else {
      hi = t;
    }
  }
  return (lo + hi) / 2;
}

/// Each called item scored over the finished weeks before [currentWeek].
/// [totals] holds, per item, the week totals known; a week missing from it
/// is not scored. Items come in [order], then any others by id.
List<ItemScore> scoreCalls({
  required List<WeekCall> calls,
  required Map<String, Map<DateTime, num>> totals,
  required DateTime currentWeek,
  List<String> order = const <String>[],
}) {
  final Map<String, List<ScoredWeek>> byItem = <String, List<ScoredWeek>>{};
  for (final WeekCall call in calls) {
    if (!call.weekStart.isBefore(currentWeek)) continue;
    for (final CallItem item in call.items) {
      final num? actual = totals[item.id]?[call.weekStart];
      if (actual == null) continue;
      (byItem[item.id] ??= <ScoredWeek>[]).add(
        ScoredWeek(
          weekStart: call.weekStart,
          lo: item.lo,
          mid: item.mid,
          hi: item.hi,
          actual: actual,
        ),
      );
    }
  }
  final List<String> ids = <String>[
    for (final String id in order)
      if (byItem.containsKey(id)) id,
    ...(byItem.keys.where((String id) => !order.contains(id)).toList()..sort()),
  ];
  return <ItemScore>[
    for (final String id in ids)
      ItemScore(
        id,
        byItem[id]!..sort((a, b) => a.weekStart.compareTo(b.weekStart)),
      ),
  ];
}

/// The starting call for an item from its recent finished weeks: the median,
/// and the interquartile range around it, in whole [step]s.
({num lo, num mid, num hi}) suggestedCall(List<num> weeks, {num step = 1}) {
  if (weeks.isEmpty) return (lo: 0, mid: 0, hi: 0);
  final List<double> values = <double>[for (final num w in weeks) w.toDouble()];
  num snap(double v, double Function(double) round) => round(v / step) * step;
  final num mid = snap(median(values), (double v) => v.roundToDouble());
  final num lo = min(
    mid,
    snap(quantile(values, 0.25), (v) => v.floorToDouble()),
  );
  final num hi = max(
    mid,
    snap(quantile(values, 0.75), (v) => v.ceilToDouble()),
  );
  return (lo: _whole(lo), mid: _whole(mid), hi: _whole(hi));
}

num _whole(num v) => v == v.roundToDouble() ? v.round() : v;

/// The words for an item's scores. [label] words an amount in the item's
/// units, `3 drinks`.
abstract final class CallWords {
  static const String noLean = 'No steady lean yet';

  static String lean(ItemScore s, String name, String Function(num) label) {
    final int? lean = s.lean;
    if (lean == null) return noLean;
    final double size = s.meanError.abs();
    final num shown = size >= 2 ? size.round() : (size * 10).round() / 10;
    return 'You guess $name about ${label(shown)} '
        '${lean > 0 ? 'low' : 'high'}; ${lean > 0 ? 'low' : 'high'} in '
        '${formatCount(s.leaningWeeks)} weeks of ${formatCount(s.n)}';
  }

  /// Null below [callFloorWeeks].
  static String? ranges(ItemScore s) {
    if (s.n < callFloorWeeks) return null;
    return 'Your fairly-sure ranges held ${_times(s.held)} in '
        '${formatCount(s.n)}; a well-judged range holds about half';
  }

  static String early(ItemScore s) =>
      '${formatCount(s.n)} ${pluralWord(s.n, one: 'week', other: 'weeks')} '
      'scored. A lean and how often your ranges hold are worked out from '
      '$callFloorWeeks.';

  static String _times(int k) => switch (k) {
    1 => 'once',
    2 => 'twice',
    _ => '${formatCount(k)} times',
  };
}
