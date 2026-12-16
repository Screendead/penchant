// The two designs the food, training and weight comparisons share
// (docs/design/mood/stage-2.md, 5.2): a feature of the day against whether a
// habit was used that day, on calendar_days.dart's model, and a stream's
// value the day after a habit, through whatFollows on a series of its own.

import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/calendar_days.dart' show varyingPeriods;
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_recorder.dart' show TraceGate;
import 'package:tracker/insights/links/body_days.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_week.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

/// The smallest difference in the share of days with a use worth showing, as
/// for calendar days.
const double bodyDayFloor = 0.10;

/// The fewest days a stream needs holding a value (above 0, for an amount)
/// before any habit is set against it: under it, its comparisons could find
/// nothing and would only enlarge the family.
const int bodyStreamMinDays = 14;

// The fewest days the model must have beyond its columns, as for calendar
// days.
const int _minResidualDays = 10;

/// Which count was short, in [Link.figures] under [shortFigure] beside
/// [haveFigure] and [needFigure], so a refusal for too few can say of what.
abstract final class BodyShort {
  /// The stream itself: days above 0, weigh-ins, days with a value.
  static const double stream = 1;

  /// The days compared.
  static const double days = 2;

  /// The days on the side the comparison is stated for.
  static const double high = 3;

  /// The other days.
  static const double rest = 4;

  /// Days beyond what the model holds fixed.
  static const double model = 5;
}

const String shortFigure = 'short';
const String haveFigure = 'have';
const String needFigure = 'need';

/// The share of days with a use on the side stated for, and on the others,
/// nothing held fixed: what a same-day card shows.
const String highShareFigure = 'highShare';
const String restShareFigure = 'restShare';

/// What a day's value must be above to be on the side stated for.
const String cutFigure = 'cut';

/// The smallest value on that side.
const String leastFigure = 'least';

/// The share of the days compared with a use, on a refusal for a habit used
/// on all of them or none.
const String useShareFigure = 'useShare';

/// Whether [habitId] is used on more or fewer of the days on one side of a
/// feature of the day than of the others.
///
/// [values] holds the feature on every day it is known, none later than
/// [LinkContext.through]. With [cut], the side stated for is the days above
/// the person's usual ([usualCut], over the days compared); without, [values]
/// are 0 or 1 and it is the days at 1. The rows are those days within the
/// habit's span; the response is whether it was used that day
/// ([DailyHabitSeries.lateDayTotal]). Held fixed: a level for each weekday, a
/// trend, a level per period and whether the habit was used the day before.
/// With a level per weekday the difference comes from days of the same
/// weekday alone, so both sides must number their least among the weekdays
/// that hold both ([LinkRefusal.entangled] otherwise): a session done every
/// Monday without fail cannot be told from Monday.
///
/// The standard error is widened by the larger of [judgeDays]' rule and
/// [scoreWidening], which also sees a likeness between days further apart
/// than neighbours.
///
/// Refused before fitting, with no p-value: under [minDays] rows, under
/// [minHigh] on the side stated for or [InsightGates.minUnexposedDays] on the
/// other, with [anyDays] under that many rows above 0, under [stream]'s
/// least, a habit used on every row or none, and a side that sits in too few
/// periods to tell from a drift.
Link sameDayLink(
  LinkContext c, {
  required String test,
  required String subject,
  required String habitId,
  required Map<DateTime, double> values,
  required bool cut,
  int? minDays,
  int? minHigh,
  int? anyDays,
  ({int have, int need})? stream,
  bool showCut = true,
  Map<String, double> figures = const <String, double>{},
}) {
  final InsightGates gates = c.gates;
  final DailyHabitSeries habits = c.habits;
  bool used(DateTime day) => habits.lateDayTotal(habitId, day) > 0;

  final DateTime? first = habits.firstUse(habitId);
  final DateTime? lastUse = habits.lastUse(habitId);
  final DateTime from = startOfDay(c.from);
  final DateTime through = startOfDay(c.through);
  final List<DateTime> span = first == null || lastUse == null
      ? const <DateTime>[]
      : daysFrom(
          first.isBefore(from) ? from : first,
          lastUse.isBefore(through) ? lastUse : through,
        ).toList();
  final List<DateTime> days = <DateTime>[
    for (final DateTime d in span)
      if (values.containsKey(d)) d,
  ];
  final List<double> of = <double>[for (final DateTime d in days) values[d]!];
  final double? at = cut && of.isNotEmpty
      ? usualCut(of, least: gates.minExposedDays)
      : null;
  final List<double> x = <double>[
    for (final double v in of) (at == null ? v == 1 : v > at) ? 1 : 0,
  ];
  final List<double> y = <double>[
    for (final DateTime d in days) used(d) ? 1 : 0,
  ];
  final int high = x.where((double v) => v == 1).length;
  final int rest = days.length - high;

  double share(double side) {
    int all = 0, withUse = 0;
    for (int r = 0; r < days.length; r++) {
      if (x[r] != side) continue;
      all++;
      if (y[r] == 1) withUse++;
    }
    return withUse / all;
  }

  final double? highShare = high == 0 ? null : share(1);
  final double? restShare = rest == 0 ? null : share(0);
  double? leastHigh;
  for (int r = 0; r < days.length; r++) {
    if (x[r] == 1 && (leastHigh == null || of[r] < leastHigh)) {
      leastHigh = of[r];
    }
  }
  final Map<String, double> base = <String, double>{
    ...figures,
    highShareFigure: ?highShare,
    restShareFigure: ?restShare,
    if (showCut) ...<String, double>{cutFigure: ?at, leastFigure: ?leastHigh},
  };
  final List<TraceGate> checks = <TraceGate>[];
  Link link({
    LinkRefusal? refusal,
    double? effect,
    Interval? interval,
    double? pValue,
    Map<String, double> more = const <String, double>{},
  }) => Link(
    test: test,
    habitId: habitId,
    subject: subject,
    direction: LinkDirection.sameDay,
    units: days.length,
    exposed: high,
    effect: effect,
    shown: highShare != null && restShare != null
        ? highShare - restShare
        : null,
    interval: interval,
    pValue: pValue,
    floor: bodyDayFloor,
    figures: <String, double>{...base, ...more},
    refusal: refusal,
    checks: List<TraceGate>.unmodifiable(checks),
  );
  // One gate on a count: met, or a refusal that says which count was short.
  Link? short(String gate, double which, int have, int need) {
    checks.add(TraceGate(gate, have >= need, value: have, limit: need));
    return have >= need
        ? null
        : link(
            refusal: LinkRefusal.tooFewDays,
            more: <String, double>{
              shortFigure: which,
              haveFigure: have.toDouble(),
              needFigure: need.toDouble(),
            },
          );
  }

  final Link? tooFew =
      short('days', BodyShort.days, days.length, minDays ?? gates.minDays) ??
      (stream == null
          ? null
          : short('streamDays', BodyShort.stream, stream.have, stream.need)) ??
      (anyDays == null
          ? null
          : short(
              'daysAboveZero',
              BodyShort.stream,
              of.where((double v) => v > 0).length,
              anyDays,
            )) ??
      short(
        'highDays',
        BodyShort.high,
        high,
        minHigh ?? gates.minExposedDays,
      ) ??
      short('otherDays', BodyShort.rest, rest, gates.minUnexposedDays);
  if (tooFew != null) return tooFew;

  final bool varies = sampleVariance(y) >= 1e-12;
  checks.add(TraceGate('useVaries', varies));
  if (!varies) {
    return link(
      refusal: LinkRefusal.steady,
      more: <String, double>{useShareFigure: mean(y)},
    );
  }
  // Within a weekday's level only the weekdays holding both sides say
  // anything about the difference.
  final Map<int, Set<double>> sidesOn = <int, Set<double>>{};
  for (int r = 0; r < days.length; r++) {
    sidesOn.putIfAbsent(days[r].weekday, () => <double>{}).add(x[r]);
  }
  int mixedHigh = 0, mixedRest = 0;
  for (int r = 0; r < days.length; r++) {
    if (sidesOn[days[r].weekday]!.length < 2) continue;
    x[r] == 1 ? mixedHigh++ : mixedRest++;
  }
  final int needHigh = minHigh ?? gates.minExposedDays;
  final int needRest = gates.minUnexposedDays;
  checks
    ..add(
      TraceGate(
        'highDaysApartFromWeekday',
        mixedHigh >= needHigh,
        value: mixedHigh,
        limit: needHigh,
      ),
    )
    ..add(
      TraceGate(
        'otherDaysApartFromWeekday',
        mixedRest >= needRest,
        value: mixedRest,
        limit: needRest,
      ),
    );
  if (mixedHigh < needHigh || mixedRest < needRest) {
    return link(refusal: LinkRefusal.entangled);
  }

  final List<int> period = periodsOf(days, gates.minPeriodDays);
  if (period.last > 0) {
    final int mixed = varyingPeriods(x, period);
    checks.add(
      TraceGate(
        'mixedPeriods',
        mixed >= gates.minMixedPeriods,
        value: mixed,
        limit: gates.minMixedPeriods,
      ),
    );
    if (mixed < gates.minMixedPeriods) {
      return link(refusal: LinkRefusal.uneven);
    }
  }
  final int length = max(1, daysBetween(days.first, days.last));
  final List<List<double>> fixed = <List<double>>[
    for (final int weekday in sidesOn.keys.skip(1))
      <double>[for (final DateTime d in days) d.weekday == weekday ? 1 : 0],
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
    <double>[for (final DateTime d in days) used(addDays(d, -1)) ? 1 : 0],
  ];
  final List<List<double>> design = <List<double>>[
    for (int r = 0; r < days.length; r++)
      <double>[
        1,
        x[r],
        for (final List<double> column in fixed)
          if (sampleVariance(column) > 1e-12) column[r],
      ],
  ];
  final LinearFit? fitted = fitLeastSquares(design, y);
  final int spare = fitted?.degreesOfFreedom ?? 0;
  checks.add(
    TraceGate(
      'residualDays',
      spare >= _minResidualDays,
      value: spare,
      limit: _minResidualDays,
    ),
  );
  if (fitted == null || spare < _minResidualDays) {
    return link(
      refusal: LinkRefusal.tooFewDays,
      more: <String, double>{
        shortFigure: BodyShort.model,
        haveFigure: spare.toDouble(),
        needFigure: _minResidualDays.toDouble(),
      },
    );
  }
  final (
    fit: _,
    inflation: double neighbours,
    :Interval? Function(double level) bootstrap,
  ) = judgeDays(
    design,
    y,
    fitted,
    1,
    days,
    gates,
  );
  final double widening = max(
    neighbours,
    scoreWidening(partialOut(design, y, fitted, 1), <int>[
      for (final DateTime d in days) daysBetween(days.first, d),
    ], maxCorrelation: gates.maxSerialCorrelation),
  );
  final LinearFit fit = fitted.judgedAs(widening);
  final double effect = fit.coefficients[1];
  final Interval interval = fit.interval(1, level: gates.level);
  final double p = fit.pValue(1);
  checks
    ..add(TraceGate('serialWidening', null, value: widening))
    ..add(
      TraceGate(
        'intervalClearOfZero',
        !interval.crossesZero,
        value: <double>[interval.low, interval.high],
      ),
    );
  if (interval.crossesZero) {
    return link(
      refusal: LinkRefusal.withinNoise,
      effect: effect,
      interval: interval,
      pValue: p,
    );
  }
  final Interval? redrawn = bootstrap(gates.level);
  checks.add(
    TraceGate(
      'bootstrapClearOfZero',
      !(redrawn != null && redrawn.crossesZero),
      value: redrawn == null ? null : <double>[redrawn.low, redrawn.high],
    ),
  );
  if (redrawn != null && redrawn.crossesZero) {
    return link(
      refusal: LinkRefusal.withinNoise,
      effect: effect,
      interval: redrawn,
      pValue: p,
    );
  }
  return link(effect: effect, interval: interval, pValue: p);
}

/// How far apart two days may be and still be read for a likeness by
/// [scoreWidening]: two of the bootstrap's blocks.
const int scoreWideningDays = 14;

/// How many times fewer independent rows than rows a coefficient rests on,
/// from the coefficient's own scores (each row's column times its residual,
/// [parts]): one plus twice their autocovariance at every gap up to
/// [scoreWideningDays] days, weighted down linearly with the gap, over their
/// variance (Newey and West 1987). [at] is each row's day, in order.
///
/// [serialInflation] assumes a likeness between days that dies away
/// geometrically from the day before. A column that holds for weeks (a
/// weight trend rising or not) against a habit that comes and goes over
/// months is alike at a fortnight's distance by more than that, and its
/// interval was too narrow under that rule alone. Never under 1, nor over
/// what [maxCorrelation] allows [serialInflation].
double scoreWidening(
  Partialled parts,
  List<int> at, {
  required double maxCorrelation,
}) {
  final List<double> score = <double>[
    for (int r = 0; r < at.length; r++) parts.own[r] * parts.residual[r],
  ];
  double own = 0;
  for (final double s in score) {
    own += s * s;
  }
  if (own == 0) return 1;
  double across = 0;
  for (int r = 0; r < at.length; r++) {
    for (int q = r + 1; q < at.length; q++) {
      final int gap = at[q] - at[r];
      if (gap > scoreWideningDays) break;
      across += (1 - gap / (scoreWideningDays + 1)) * score[r] * score[q];
    }
  }
  return (1 + 2 * across / own).clamp(
    1.0,
    (1 + maxCorrelation) / (1 - maxCorrelation),
  );
}

/// For each habit of [LinkContext.habitIds], [series] the day after a day
/// with the habit against after a day without, through [whatFollows] on an
/// outcome series of its own, with the series' usual on its weekday held
/// fixed beside what [whatFollows] holds. The floor is half the standard
/// deviation of [series], never under [minFloor].
///
/// A finding that could not hold the weekday is refused as
/// [LinkRefusal.notHeld], unless every value falls on one weekday (someone
/// who weighs in on Mondays): the week is then the same for every day
/// compared and there is nothing to hold.
///
/// [series] never joins [LinkContext.outcomes]: that would put it in the
/// page's family. Under [bodyStreamMinDays] days with a value, or with every
/// value the same, each habit is refused with no p-value.
List<Link> afterLinks(
  LinkContext c, {
  required String test,
  required String subject,
  required Map<DateTime, double> series,
  double minFloor = 0,
}) {
  final DateTime from = startOfDay(c.from);
  final DateTime through = startOfDay(c.through);
  final Map<DateTime, double> within = <DateTime, double>{
    for (final MapEntry<DateTime, double> e in series.entries)
      if (!e.key.isBefore(from) && !e.key.isAfter(through)) e.key: e.value,
  };
  final double spread = sqrt(sampleVariance(within.values.toList()));
  final List<TraceGate> checks = <TraceGate>[
    TraceGate(
      'streamDays',
      within.length >= bodyStreamMinDays,
      value: within.length,
      limit: bodyStreamMinDays,
    ),
    if (within.length >= bodyStreamMinDays)
      TraceGate('streamVaries', spread > 1e-9, value: spread),
  ];
  final bool tooFew = within.length < bodyStreamMinDays;
  if (tooFew || !(spread > 1e-9)) {
    return <Link>[
      for (final String id in c.habitIds)
        Link(
          test: test,
          habitId: id,
          subject: subject,
          direction: LinkDirection.afterHabit,
          units: within.length,
          exposed: 0,
          figures: tooFew
              ? <String, double>{
                  shortFigure: BodyShort.stream,
                  haveFigure: within.length.toDouble(),
                  needFigure: bodyStreamMinDays.toDouble(),
                }
              : const <String, double>{},
          refusal: tooFew ? LinkRefusal.tooFewDays : LinkRefusal.steady,
          checks: checks,
        ),
    ];
  }
  final Set<String> report = c.habitIds.toSet();
  final bool oneWeekday =
      within.keys.map((DateTime d) => d.weekday).toSet().length == 1;
  return <Link>[
    for (final HabitInsight insight in whatFollows(
      habits: c.habits,
      outcomes: OutcomeSeries.fromOutcomes(<DailyOutcome>[
        for (final MapEntry<DateTime, double> e in within.entries)
          DailyOutcome(date: e.key, metricId: test, value: e.value),
      ]),
      metricId: test,
      from: c.from,
      through: c.through,
      gates: c.gates,
      conditions: <DayCondition>[
        ...c.conditions,
        usualOnWeekday(within, from: from, through: through),
      ],
    ))
      if (report.contains(insight.habitId))
        linkOfInsight(
          insight,
          test: test,
          subject: subject,
          direction: LinkDirection.afterHabit,
          floor: max(minFloor, spread / 2),
          mustHold: oneWeekday
              ? const <String>{}
              : const <String>{weekdayConditionId},
          checks: checks,
        ),
  ];
}
