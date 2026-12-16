// What every mood comparison of the streams family shares
// (docs/design/mood/stage-2.md, "Mood"; departures and figures in
// docs/design/mood/stage-2-mood.md): the day's mood per subject, its floor,
// the refusal of a stream too thin to judge, and the fit of one column over
// rows that are days.

import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/calendar_days.dart' show varyingPeriods;
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_recorder.dart' show TraceGate;
import 'package:tracker/insights/insights_report.dart' show noiseShare;
import 'package:tracker/insights/links/body_judge.dart' show scoreWidening;
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/link_week.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

/// The two places a feeling has on the wheel, each a subject of every mood
/// comparison. Higher is more pleasant, and more energy.
const String valenceSubject = 'valence';
const String energySubject = 'energy';

/// The fewest days holding a mood at a drawn moment before the stream is
/// compared with anything.
const int minMoodStreamDays = 14;

/// The fewest days a model must have beyond its columns.
const int minMoodResidualDays = 10;

/// [Link.figures] every mood link carries: the days holding a value of the
/// subject, and how many other habits were held fixed.
const String moodDaysFigure = 'moodDays';
const String othersHeldFigure = 'others';

/// One subject's day values ([moodDays]) and what a difference in it must
/// reach.
class MoodSeries {
  MoodSeries._(this.subject, this.days, this.logs)
    : floor = days.length < minMoodStreamDays
          ? null
          : switch (noiseShare * sqrt(sampleVariance(days.values.toList()))) {
              final double f when f > 1e-9 => f,
              _ => null,
            };

  final String subject;
  final Map<DateTime, double> days;

  /// Each day's logs at drawn moments that [days] is the mean of: the clock
  /// minute and the subject's value, the time of day taken out.
  final Map<DateTime, List<({int minute, double value})>> logs;

  /// Half the standard deviation of the day values, as for Apple Health's
  /// State of Mind (`FloorRule.ownSpread`). Null while the stream has too
  /// few days, or the same value on all of them: nothing is fitted then.
  final double? floor;

  /// What the subject usually is on each weekday, over every day it has a
  /// value.
  late final Map<int, double> usual = usualByWeekday(days);

  Map<String, double> get figures => <String, double>{
    moodDaysFigure: days.length.toDouble(),
  };

  TraceGate get gate => TraceGate(
    'moodDays',
    days.length >= minMoodStreamDays,
    value: days.length,
    limit: minMoodStreamDays,
  );

  /// The refusal of [test] for [habitId] when this subject cannot be
  /// judged: unfitted, so it adds nothing to the family. Null when it can.
  Link? refusal({
    required String test,
    required String habitId,
    required LinkDirection direction,
  }) => floor != null
      ? null
      : Link(
          test: test,
          habitId: habitId,
          subject: subject,
          direction: direction,
          units: days.length,
          exposed: 0,
          figures: figures,
          refusal: days.length < minMoodStreamDays
              ? LinkRefusal.tooFewDays
              : LinkRefusal.steady,
          checks: <TraceGate>[gate],
        );
}

/// Both subjects' series for [c], valence first.
List<MoodSeries> moodSeries(LinkContext c) {
  final List<DrawnMood> drawn = drawnMoods(c.streams.moods, through: c.through);
  final ({Map<DateTime, double> valence, Map<DateTime, double> energy}) days =
      moodDays(drawn);
  Map<DateTime, List<({int minute, double value})>> logs(
    double Function(DrawnMood m) of,
  ) {
    final Map<DateTime, List<({int minute, double value})>> by =
        <DateTime, List<({int minute, double value})>>{};
    for (final DrawnMood m in drawn) {
      by.putIfAbsent(m.day, () => <({int minute, double value})>[]).add((
        minute: m.minute,
        value: of(m),
      ));
    }
    return by;
  }

  return <MoodSeries>[
    MoodSeries._(
      valenceSubject,
      days.valence,
      logs((DrawnMood m) => m.valence),
    ),
    MoodSeries._(energySubject, days.energy, logs((DrawnMood m) => m.energy)),
  ];
}

/// A habit's days from its first use to its last, clipped to [c]'s span;
/// empty when it has none there.
List<DateTime> habitSpan(LinkContext c, String id) {
  final DateTime? first = c.habits.firstUse(id);
  final DateTime? last = c.habits.lastUse(id);
  if (first == null || last == null) return const <DateTime>[];
  final DateTime from = startOfDay(c.from), through = startOfDay(c.through);
  final DateTime start = first.isBefore(from) ? from : first;
  final DateTime end = last.isAfter(through) ? through : last;
  return daysFrom(start, end).toList();
}

/// How often [id] is used on each weekday over [span], by
/// [DateTime.weekday]: the share of those days with any of it.
Map<int, double> usualUseByWeekday(
  LinkContext c,
  String id,
  List<DateTime> span,
) {
  final List<double> on = List<double>.filled(8, 0);
  final List<int> all = List<int>.filled(8, 0);
  for (final DateTime d in span) {
    if (c.habits.lateDayTotal(id, d) > 0) on[d.weekday]++;
    all[d.weekday]++;
  }
  return <int, double>{
    for (int w = 1; w <= 7; w++)
      if (all[w] > 0) w: on[w] / all[w],
  };
}

/// The other habits' use on each of [days] shifted by [offset] days, one
/// 0/1 column each, for those with a week of days on each side: a one-off
/// use would take its day out of the comparison and nothing else.
List<List<double>> otherHabitsUse(
  LinkContext c,
  String id,
  List<DateTime> days, {
  int offset = 0,
}) {
  final List<String> ids = c.habits.habitIds.toList()..sort();
  return <List<double>>[
    for (final String other in ids)
      if (other != id)
        <double>[
          for (final DateTime d in days)
            c.habits.lateDayTotal(other, addDays(d, offset)) > 0 ? 1 : 0,
        ],
  ]..removeWhere((List<double> column) {
    final int on = column.where((double v) => v == 1).length;
    return on < c.gates.minExposedDays ||
        column.length - on < c.gates.minUnexposedDays;
  });
}

/// A trend over [days] and a level for each period after the first, or for
/// the second half of a span of one period: time, held fixed.
List<List<double>> timeColumns(List<DateTime> days, List<int> period) {
  final int span = max(1, daysBetween(days.first, days.last));
  return <List<double>>[
    <double>[for (final DateTime d in days) daysBetween(days.first, d) / span],
    if (period.last == 0)
      <double>[
        for (int r = 0; r < days.length; r++) r >= days.length ~/ 2 ? 1 : 0,
      ]
    else
      for (int k = 1; k <= period.last; k++)
        <double>[for (final int p in period) p == k ? 1 : 0],
  ];
}

/// What [judgeMoodColumn] made of one column.
typedef MoodJudged = ({
  LinkRefusal? refusal,
  double? effect,
  Interval? interval,
  double? pValue,

  /// How many of the other habits' columns the model held.
  int others,
  List<TraceGate> checks,
});

/// [y] over rows that are [days] in order, on an intercept, [x], [fixed] and
/// [others], and [x]'s coefficient judged as rule 2 of the contract has it:
/// the interval widened for neighbouring days that resemble each other and
/// the one from redrawing the days in week-long blocks must both exclude
/// zero. [x] must vary within enough periods of a span of several. A column
/// of [fixed] or [others] that does not vary is left out, and [others] go
/// when they make the model unsolvable (two habits used on the same days).
MoodJudged judgeMoodColumn({
  required List<DateTime> days,
  required List<double> y,
  required List<double> x,
  required List<List<double>> fixed,
  List<List<double>> others = const <List<double>>[],
  required InsightGates gates,
}) {
  final List<TraceGate> checks = <TraceGate>[];
  int othersHeld = 0;
  bool check(String gate, bool pass, {Object? value, Object? limit}) {
    checks.add(TraceGate(gate, pass, value: value, limit: limit));
    return pass;
  }

  MoodJudged result({
    LinkRefusal? refusal,
    double? effect,
    Interval? interval,
    double? pValue,
  }) => (
    refusal: refusal,
    effect: effect,
    interval: interval,
    pValue: pValue,
    others: othersHeld,
    checks: checks,
  );

  if (!check('outcomeVaries', sampleVariance(y) > 1e-12)) {
    return result(refusal: LinkRefusal.steady);
  }
  final List<int> period = periodsOf(days, gates.minPeriodDays);
  checks.add(TraceGate('periods', null, value: period.last + 1));
  if (period.last > 0) {
    final int varying = varyingPeriods(x, period);
    if (!check(
      'varyingPeriods',
      varying >= gates.minMixedPeriods,
      value: varying,
      limit: gates.minMixedPeriods,
    )) {
      return result(refusal: LinkRefusal.uneven);
    }
  }
  List<List<double>> design(List<List<double>> columns) {
    final List<List<double>> kept = <List<double>>[
      for (final List<double> column in columns)
        if (sampleVariance(column) > 1e-12) column,
    ];
    return <List<double>>[
      for (int r = 0; r < days.length; r++)
        <double>[1, x[r], for (final List<double> column in kept) column[r]],
    ];
  }

  final List<List<double>> held = <List<double>>[
    ...fixed,
    ...timeColumns(days, period),
  ];
  List<List<double>> rows = design(<List<double>>[...held, ...others]);
  LinearFit? fit = fitLeastSquares(rows, y);
  if (fit == null && others.isNotEmpty) {
    rows = design(held);
    fit = fitLeastSquares(rows, y);
  } else {
    othersHeld = others.length;
  }
  if (!check(
    'residualDays',
    fit != null && fit.degreesOfFreedom >= minMoodResidualDays,
    value: fit?.degreesOfFreedom,
    limit: minMoodResidualDays,
  )) {
    return result(refusal: LinkRefusal.tooFewDays);
  }
  final (
    fit: _,
    inflation: double neighbours,
    :Interval? Function(double level) bootstrap,
  ) = judgeDays(
    rows,
    y,
    fit!,
    1,
    days,
    gates,
  );
  // A mood's slow part and a habit's spells both last weeks: days a
  // fortnight apart are alike by more than the neighbours' rule allows for.
  final double inflation = max(
    neighbours,
    scoreWidening(partialOut(rows, y, fit, 1), <int>[
      for (final DateTime d in days) daysBetween(days.first, d),
    ], maxCorrelation: gates.maxSerialCorrelation),
  );
  final LinearFit widened = fit.judgedAs(inflation);
  final double effect = widened.coefficients[1];
  final Interval interval = widened.interval(1, level: gates.level);
  final double pValue = widened.pValue(1);
  checks
    ..add(TraceGate('columns', null, value: rows.first.length))
    ..add(TraceGate('serialWidening', null, value: inflation))
    ..add(TraceGate('estimate', null, value: effect))
    ..add(TraceGate('pValue', null, value: pValue));
  if (!check(
    'intervalClearOfZero',
    !interval.crossesZero,
    value: <double>[interval.low, interval.high],
  )) {
    return result(
      refusal: LinkRefusal.withinNoise,
      effect: effect,
      interval: interval,
      pValue: pValue,
    );
  }
  final Interval? redrawn = bootstrap(gates.level);
  if (!check(
    'bootstrapClearOfZero',
    !(redrawn != null && redrawn.crossesZero),
    value: redrawn == null ? null : <double>[redrawn.low, redrawn.high],
  )) {
    return result(
      refusal: LinkRefusal.withinNoise,
      effect: effect,
      interval: redrawn,
      pValue: pValue,
    );
  }
  return result(effect: effect, interval: interval, pValue: pValue);
}
