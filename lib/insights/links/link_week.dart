// The week, held fixed: what a habit or a stream usually is on each weekday
// (docs/design/mood/stage-2.md, section 3, rule 4).

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';

/// The id of [usualOnWeekday]'s condition, for [linkOfInsight]'s `mustHold`.
const String weekdayConditionId = 'weekday';

/// The mean of [values] on each weekday, by [DateTime.weekday]; a weekday
/// with no value is absent.
Map<int, double> usualByWeekday(Map<DateTime, double> values) {
  final Map<int, List<double>> by = <int, List<double>>{};
  for (final MapEntry<DateTime, double> e in values.entries) {
    by.putIfAbsent(e.key.weekday, () => <double>[]).add(e.value);
  }
  return <int, double>{
    for (final MapEntry<int, List<double>> e in by.entries)
      e.key:
          e.value.fold<double>(0, (double s, double v) => s + v) /
          e.value.length,
  };
}

/// What [values] usually are on each day's weekday, as a condition
/// [whatFollows] holds fixed as one column: a value for every day from
/// [from] through [through] whose weekday has any, taken over the whole of
/// [values]. It reads the stream's own days alone, never which followed a
/// habit. Check that it was held ([linkOfInsight]'s `mustHold`): it joins
/// only when every day compared has a value.
DayCondition usualOnWeekday(
  Map<DateTime, double> values, {
  required DateTime from,
  required DateTime through,
}) {
  final Map<int, double> usual = usualByWeekday(values);
  return DayCondition.measure(
    id: weekdayConditionId,
    value: <DateTime, double>{
      for (final DateTime day in daysFrom(startOfDay(from), through))
        if (usual[day.weekday] case final double v) day: v,
    },
  );
}
