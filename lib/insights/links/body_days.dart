// Food, training and weight as days, the unit the streams family's body
// comparisons judge (docs/design/mood/stage-2.md, 5.2). Pure.

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart' show lateUseCutoffHour;
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/train/body/weight_trend.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;

/// What one day's logged meals come to. A figure no item states adds
/// nothing, so [caffeineMg] and [alcoholG] are 0 on a day whose meals state
/// none; [kcal] is null then, since a day's energy that nobody wrote down is
/// not a day without any.
typedef FoodDay = ({
  double caffeineMg,
  double alcoholG,
  double? kcal,

  /// The latest meal with a time, in minutes after the day's midnight.
  int? lastMinutes,
});

/// Each day up to [through] with a meal logged, less the items [leaveOut]
/// names. A day with no meal is absent, never a day of zeros, and so is a
/// day whose every item was left out: it would be a row only because of the
/// entries those items are.
Map<DateTime, FoodDay> foodDays(
  Iterable<FoodItem> food, {
  required DateTime through,
  required bool Function(FoodItem item) leaveOut,
}) {
  final DateTime last = startOfDay(through);
  final Map<DateTime, FoodDay> days = <DateTime, FoodDay>{};
  for (final FoodItem item in food) {
    final DateTime day = startOfDay(item.day);
    if (day.isAfter(last) || leaveOut(item)) continue;
    final FoodDay? so = days[day];
    final int? minutes = item.minutes;
    final int? soLast = so?.lastMinutes;
    days[day] = (
      caffeineMg: (so?.caffeineMg ?? 0) + (item.caffeineMg ?? 0),
      alcoholG: (so?.alcoholG ?? 0) + (item.alcoholG ?? 0),
      kcal: item.kcal == null ? so?.kcal : (so?.kcal ?? 0) + item.kcal!,
      lastMinutes: minutes == null
          ? soLast
          : (soLast == null || minutes > soLast ? minutes : soLast),
    );
  }
  return days;
}

/// The plan's logged sessions by the day each was planned for, as the
/// page's training outcome dates them.
typedef SessionDays = ({
  /// Days with a session done.
  Set<DateTime> done,

  /// The first and last days with a session logged, whatever came of it.
  DateTime? first,
  DateTime? last,

  /// The mean effort (Borg 6 to 20) of a day's sessions done.
  Map<DateTime, double> doneEffort,

  /// The mean effort of a day's sessions done or cut short: every session
  /// that was begun and given one.
  Map<DateTime, double> effort,
});

SessionDays sessionDays(
  Iterable<SessionMoment> sessions, {
  required DateTime through,
}) {
  final DateTime end = startOfDay(through);
  final Set<DateTime> done = <DateTime>{};
  final Map<DateTime, List<double>> doneEffort = <DateTime, List<double>>{};
  final Map<DateTime, List<double>> effort = <DateTime, List<double>>{};
  DateTime? first, last;
  for (final SessionMoment s in sessions) {
    final DateTime day = startOfDay(s.day);
    if (day.isAfter(end)) continue;
    if (first == null || day.isBefore(first)) first = day;
    if (last == null || day.isAfter(last)) last = day;
    if (s.outcome == SessionOutcome.skipped) continue;
    final int? given = s.effort;
    if (given != null) {
      effort.putIfAbsent(day, () => <double>[]).add(given.toDouble());
    }
    if (s.outcome != SessionOutcome.done) continue;
    done.add(day);
    if (given != null) {
      doneEffort.putIfAbsent(day, () => <double>[]).add(given.toDouble());
    }
  }
  Map<DateTime, double> means(Map<DateTime, List<double>> by) =>
      <DateTime, double>{
        for (final MapEntry<DateTime, List<double>> e in by.entries)
          e.key: mean(e.value),
      };
  return (
    done: done,
    first: first,
    last: last,
    doneEffort: means(doneEffort),
    effort: means(effort),
  );
}

/// How long a weigh-in's trend stands for the days after it, and how old the
/// weigh-in before may be for a new one to be set against its trend: with a
/// week's gap or more the trend is a memory of another week.
const int weightFreshDays = 7;

/// The hour from which a weigh-in is no longer the morning's. It opens at
/// [lateUseCutoffHour], before which an entry still belongs to the evening
/// before.
const int weightMorningEndHour = 12;

/// The weigh-ins up to [through] as days.
typedef WeightDays = ({
  /// How many weigh-ins there are.
  int weighIns,

  /// The trend ([weightTrend]) after each day's last weigh-in, carried over
  /// the days without one for less than [weightFreshDays].
  Map<DateTime, double> trend,

  /// Each day's first morning weigh-in less the trend at the weigh-in before
  /// it, when that one is at most [weightFreshDays] days older: what the
  /// scale read against where the weight had been heading.
  Map<DateTime, double> morning,
});

WeightDays weightDays(
  Iterable<WeightMoment> weighIns, {
  required DateTime through,
}) {
  final DateTime end = startOfDay(through);
  final List<WeightMoment> sorted = <WeightMoment>[
    for (final WeightMoment w in weighIns)
      if (!startOfDay(w.at).isAfter(end)) w,
  ]..sort((WeightMoment a, WeightMoment b) => a.at.compareTo(b.at));
  final List<double> smooth = weightTrend(<WeightPoint>[
    for (final WeightMoment w in sorted) WeightPoint(w.at, w.kg, health: false),
  ]);
  final Map<DateTime, double> trend = <DateTime, double>{};
  final Map<DateTime, double> morning = <DateTime, double>{};
  for (final (int i, WeightMoment w) in sorted.indexed) {
    final DateTime day = startOfDay(w.at);
    for (int k = 0; k < weightFreshDays; k++) {
      final DateTime carried = addDays(day, k);
      if (carried.isAfter(end)) break;
      trend[carried] = smooth[i];
    }
    if (i == 0 ||
        morning.containsKey(day) ||
        w.at.hour < lateUseCutoffHour ||
        w.at.hour >= weightMorningEndHour) {
      continue;
    }
    if (daysBetween(startOfDay(sorted[i - 1].at), day) > weightFreshDays) {
      continue;
    }
    morning[day] = w.kg - smooth[i - 1];
  }
  return (weighIns: sorted.length, trend: trend, morning: morning);
}

/// The value a day must be above to hold more than the person's usual: the
/// median of [values]. Where so many days tie at the median that fewer than
/// [least] lie above it (one coffee with breakfast or none, whole-number
/// efforts), the tied days are the upper side instead, and the cut is the
/// largest value under the median. It reads the stream's days alone, never
/// which of them held a use.
double usualCut(List<double> values, {required int least}) {
  final double mid = median(values);
  if (values.where((double v) => v > mid).length >= least) return mid;
  double? under;
  for (final double v in values) {
    if (v < mid && (under == null || v > under)) under = v;
  }
  return under ?? mid;
}
