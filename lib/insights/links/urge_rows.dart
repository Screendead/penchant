// What the urge and check-in comparisons share: one day a row, a column
// judged against the habit's use or amount with the week, the months and the
// day before held fixed (docs/design/mood/stage-2.md, section 3).

import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/calendar_days.dart' show varyingPeriods;
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_recorder.dart' show TraceGate;
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

// The fewest days the model must have beyond its columns, as for calendar
// days.
const int _minResidualDays = 10;

/// The days of one comparison, in order, a row each. [x] is 1 on the side the
/// difference is stated for, [y] the habit's use (0 or 1) or amount that day,
/// [usual] what [y] usually is on the day's weekday, [before] the habit's use
/// or amount the day before.
typedef UrgeRows = ({
  List<DateTime> days,
  List<double> x,
  List<double> y,
  List<double> usual,
  List<double> before,
});

/// The days [habitId] is judged over: its first use through its last, or
/// [through] when that is sooner. Null when it has none.
({DateTime start, DateTime end})? habitSpan(
  DailyHabitSeries habits,
  String habitId,
  DateTime through,
) {
  final DateTime? start = habits.firstUse(habitId);
  final DateTime? last = habits.lastUse(habitId);
  if (start == null || last == null) return null;
  final DateTime whole = startOfDay(through);
  final DateTime end = last.isBefore(whole) ? last : whole;
  return start.isAfter(end) ? null : (start: start, end: end);
}

/// The mean of [y] where [x] is [side]; 0 when no row is.
double sideMean(List<double> x, List<double> y, double side) {
  double sum = 0;
  int n = 0;
  for (int r = 0; r < x.length; r++) {
    if (x[r] != side) continue;
    sum += y[r];
    n++;
  }
  return n == 0 ? 0 : sum / n;
}

Link _judged(
  Link l,
  List<TraceGate> checks, {
  double? effect,
  Interval? interval,
  double? pValue,
  LinkRefusal? refusal,
}) => Link(
  test: l.test,
  habitId: l.habitId,
  subject: l.subject,
  direction: l.direction,
  units: l.units,
  exposed: l.exposed,
  effect: effect,
  shown: l.shown,
  interval: interval,
  pValue: pValue,
  floor: l.floor,
  figures: l.figures,
  refusal: refusal,
  checks: checks,
);

/// [link], which states what [rows] hold (its days, sides, floor and
/// figures), judged: the coefficient of [UrgeRows.x] by least squares with
/// [UrgeRows.usual], a trend, a level per period and [UrgeRows.before] held
/// fixed, its interval widened for neighbouring days and redrawn in
/// week-long blocks. A p-value is set once the model was fitted.
Link judgeUrgeRows(Link link, UrgeRows rows, InsightGates gates) {
  final List<DateTime> days = rows.days;
  final List<double> x = rows.x, y = rows.y;
  final List<TraceGate> checks = <TraceGate>[...link.checks];
  bool check(String gate, bool pass, {Object? value, Object? limit}) {
    checks.add(TraceGate(gate, pass, value: value, limit: limit));
    return pass;
  }

  final int exposed = x.where((double v) => v == 1).length;
  if (!(check(
        'days',
        days.length >= gates.minDays,
        value: days.length,
        limit: gates.minDays,
      ) &
      check(
        'withDays',
        exposed >= gates.minExposedDays,
        value: exposed,
        limit: gates.minExposedDays,
      ) &
      check(
        'withoutDays',
        days.length - exposed >= gates.minUnexposedDays,
        value: days.length - exposed,
        limit: gates.minUnexposedDays,
      ))) {
    return _judged(link, checks, refusal: LinkRefusal.tooFewDays);
  }
  if (!check('spread', sampleVariance(y) >= 1e-12)) {
    return _judged(link, checks, refusal: LinkRefusal.steady);
  }
  final List<int> period = periodsOf(days, gates.minPeriodDays);
  if (period.last > 0) {
    final int varying = varyingPeriods(x, period);
    if (!check(
      'mixedPeriods',
      varying >= gates.minMixedPeriods,
      value: varying,
      limit: gates.minMixedPeriods,
    )) {
      return _judged(link, checks, refusal: LinkRefusal.uneven);
    }
  }
  final int length = max(1, daysBetween(days.first, days.last));
  final List<List<double>> fixed = <List<double>>[
    rows.usual,
    <double>[
      for (final DateTime d in days) daysBetween(days.first, d) / length,
    ],
    if (period.last == 0)
      <double>[
        for (int r = 0; r < days.length; r++) r >= days.length ~/ 2 ? 1 : 0,
      ]
    else
      for (int k = 1; k <= period.last; k++)
        <double>[for (final int p in period) p == k ? 1 : 0],
    rows.before,
  ];
  final List<List<double>> design = <List<double>>[
    for (int r = 0; r < days.length; r++)
      <double>[
        1,
        x[r],
        for (final List<double> c in fixed)
          if (sampleVariance(c) > 1e-12) c[r],
      ],
  ];
  final int residual = days.length - design.first.length;
  if (!check(
    'residualDegreesOfFreedom',
    residual >= _minResidualDays,
    value: residual,
    limit: _minResidualDays,
  )) {
    return _judged(link, checks, refusal: LinkRefusal.tooFewDays);
  }
  final LinearFit? plain = fitLeastSquares(design, y);
  if (!check('solvable', plain != null)) {
    return _judged(link, checks, refusal: LinkRefusal.entangled);
  }
  final (
    :LinearFit fit,
    inflation: _,
    :Interval? Function(double level) bootstrap,
  ) = judgeDays(
    design,
    y,
    plain!,
    1,
    days,
    gates,
  );
  final double effect = fit.coefficients[1];
  final Interval interval = fit.interval(1, level: gates.level);
  final double p = fit.pValue(1);
  if (!check(
    'intervalClearOfZero',
    !interval.crossesZero,
    value: <double>[interval.low, interval.high],
  )) {
    return _judged(
      link,
      checks,
      effect: effect,
      interval: interval,
      pValue: p,
      refusal: LinkRefusal.withinNoise,
    );
  }
  final Interval? redrawn = bootstrap(gates.level);
  if (!check(
    'bootstrapClearOfZero',
    !(redrawn != null && redrawn.crossesZero),
    value: redrawn == null ? null : <double>[redrawn.low, redrawn.high],
  )) {
    return _judged(
      link,
      checks,
      effect: effect,
      interval: redrawn,
      pValue: p,
      refusal: LinkRefusal.withinNoise,
    );
  }
  return _judged(link, checks, effect: effect, interval: interval, pValue: p);
}
