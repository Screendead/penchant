import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/debrief/debrief_facts.dart' show measuredMinutes;
import 'package:tracker/train/model.dart';

/// The year the story looks back on for [today]: this year through December,
/// last year until the middle of January, otherwise none.
int? reviewYearFor(DateTime today) => switch (today.month) {
  12 => today.year,
  1 when today.day <= 15 => today.year - 1,
  _ => null,
};

/// A month counts for busiest or quietest only with this many of its days in
/// the journal's span, so a first week or the days of December so far never
/// stand for a whole month.
const int monthFloorDays = 7;

/// A habit gets its own card from this many days with an entry.
const int habitFloorDays = 5;

const int trainingFloorSessions = 3;

class MonthAverage {
  const MonthAverage(this.month, this.perDay);

  /// 1 to 12.
  final int month;
  final double perDay;
}

class HabitYear {
  const HabitYear({
    required this.vice,
    required this.daily,
    required this.total,
    required this.daysLogged,
    required this.busiest,
    required this.quietest,
  });

  final Vice vice;

  /// One total per day of the year, January 1 first; zero outside the span.
  final List<double> daily;
  final num total;
  final int daysLogged;

  /// Null when fewer than two months have [monthFloorDays] days in the span.
  final MonthAverage? busiest;
  final MonthAverage? quietest;
}

class TrainingYear {
  const TrainingYear({
    required this.sessions,
    required this.minutes,
    required this.timed,
    required this.first,
    required this.days,
    required this.minutesOn,
  });

  /// Sessions of the plan logged as done; snacks are not sessions.
  final int sessions;

  /// Minutes the [timed] sessions took, from Start to saved or from their
  /// Health workout; a session with neither counts no time, since its planned
  /// length is not how long it took.
  final int minutes;
  final int timed;
  final DateTime first;

  /// Day of the year (0 for January 1) of each one.
  final List<int> days;

  /// Minutes taken, else planned, by day of the year: only the ring's reach.
  final Map<int, int> minutesOn;
}

class WeightYear {
  const WeightYear({
    required this.first,
    required this.latest,
    required this.days,
    required this.all,
  });

  final WeighIn first;
  final WeighIn latest;

  /// Day of the year of each weigh-in.
  final List<int> days;

  /// The year's weigh-ins, oldest first.
  final List<WeighIn> all;
}

class YearSummary {
  const YearSummary({
    required this.year,
    required this.dayCount,
    required this.start,
    required this.end,
    required this.clearDays,
    required this.habits,
    this.training,
    this.weight,
  });

  final int year;

  /// 365 or 366.
  final int dayCount;

  /// The first day of the span: January 1, or the journal's first entry when
  /// it began later in the year.
  final DateTime start;

  /// The day after the span's last: tomorrow while the year is running.
  final DateTime end;

  /// Days in the span with no entry for any habit.
  final int clearDays;
  final List<HabitYear> habits;
  final TrainingYear? training;
  final WeightYear? weight;

  DateTime get yearStart => DateTime(year, 1, 1);
  bool get beganLate => start.isAfter(yearStart);
  bool get running => end.isBefore(DateTime(year + 1, 1, 1));
  int get spanDays => daysBetween(start, end);

  /// Days in the span with an entry for any habit.
  int get daysLogged => spanDays - clearDays;
}

/// Folds what the device already holds into [year]'s story. [journal] may be
/// the whole journal; entries of other years and of habits that are gone are
/// left out. Null when the year holds no entry at all.
YearSummary? buildYearSummary({
  required int year,
  required DateTime today,
  required List<Vice> vices,
  required List<ViceActivity> journal,
  List<SessionLog> sessions = const <SessionLog>[],
  List<LoggedWeighIn> weighIns = const <LoggedWeighIn>[],
}) {
  final DateTime yearStart = DateTime(year, 1, 1);
  final DateTime yearEnd = DateTime(year + 1, 1, 1);
  final int dayCount = daysBetween(yearStart, yearEnd);
  final DateTime tomorrow = addDays(startOfDay(today), 1);
  final DateTime end = tomorrow.isBefore(yearEnd) ? tomorrow : yearEnd;

  final Map<String, Vice> byId = <String, Vice>{
    for (final Vice v in vices) v.id: v,
  };
  final Map<String, List<double>> daily = <String, List<double>>{};
  final List<bool> anyEntry = List<bool>.filled(dayCount, false);
  int? firstDay;
  for (final ViceActivity a in journal) {
    if (!byId.containsKey(a.viceID)) continue;
    final DateTime at = a.createdAt.toDate();
    if (at.isBefore(yearStart) || !at.isBefore(end)) continue;
    final int d = daysBetween(yearStart, at);
    (daily[a.viceID] ??= List<double>.filled(dayCount, 0))[d] += a.measure
        .toDouble();
    anyEntry[d] = true;
    firstDay = firstDay == null ? d : min(firstDay, d);
  }
  if (firstDay == null) return null;
  final DateTime start = addDays(yearStart, firstDay);
  final int endDay = daysBetween(yearStart, end);

  // Days of each month inside the span.
  final List<int> spanDaysIn = List<int>.filled(13, 0);
  for (int d = firstDay; d < endDay; d++) {
    spanDaysIn[addDays(yearStart, d).month]++;
  }

  final List<HabitYear> habits = <HabitYear>[];
  // Oldest habit first, as everywhere else.
  for (final Vice v in vices) {
    final List<double>? days = daily[v.id];
    if (days == null) continue;
    final int logged = days.where((double q) => q > 0).length;
    if (logged < habitFloorDays) continue;
    final List<double> monthTotal = List<double>.filled(13, 0);
    double total = 0;
    for (int d = 0; d < dayCount; d++) {
      if (days[d] == 0) continue;
      monthTotal[addDays(yearStart, d).month] += days[d];
      total += days[d];
    }
    final List<MonthAverage> months = <MonthAverage>[
      for (int m = 1; m <= 12; m++)
        if (spanDaysIn[m] >= monthFloorDays)
          MonthAverage(m, monthTotal[m] / spanDaysIn[m]),
    ];
    MonthAverage? busiest;
    MonthAverage? quietest;
    if (months.length >= 2) {
      busiest = months.reduce(
        (MonthAverage a, MonthAverage b) => b.perDay > a.perDay ? b : a,
      );
      quietest = months.reduce(
        (MonthAverage a, MonthAverage b) => b.perDay < a.perDay ? b : a,
      );
      if (busiest.perDay == quietest.perDay) busiest = quietest = null;
    }
    habits.add(
      HabitYear(
        vice: v,
        daily: days,
        total: _tidy(total),
        daysLogged: logged,
        busiest: busiest,
        quietest: quietest,
      ),
    );
  }

  int clear = 0;
  for (int d = firstDay; d < endDay; d++) {
    if (!anyEntry[d]) clear++;
  }

  return YearSummary(
    year: year,
    dayCount: dayCount,
    start: start,
    end: end,
    clearDays: clear,
    habits: habits,
    training: _training(sessions, yearStart, end),
    weight: _weight(weighIns, yearStart, end),
  );
}

// Sums of fractional amounts gather float dust: 0.1 + 0.2.
num _tidy(double total) {
  final double rounded = (total * 10).round() / 10;
  return rounded == rounded.roundToDouble() ? rounded.round() : rounded;
}

TrainingYear? _training(
  List<SessionLog> logs,
  DateTime yearStart,
  DateTime end,
) {
  final List<SessionLog> done = <SessionLog>[
    for (final SessionLog log in logs)
      if (!log.isSnack &&
          log.outcome == SessionOutcome.done &&
          !log.plannedFor.isBefore(yearStart) &&
          log.plannedFor.isBefore(end))
        log,
  ];
  if (done.length < trainingFloorSessions) return null;
  final List<int> days = <int>[
    for (final SessionLog log in done) daysBetween(yearStart, log.plannedFor),
  ]..sort();
  final Map<int, int> minutesOn = <int, int>{};
  int minutes = 0;
  int timed = 0;
  for (final SessionLog log in done) {
    final int d = daysBetween(yearStart, log.plannedFor);
    final int? took = measuredMinutes(log);
    if (took != null) {
      minutes += took;
      timed++;
    }
    minutesOn[d] = (minutesOn[d] ?? 0) + (took ?? log.served?.minutes ?? 0);
  }
  return TrainingYear(
    minutesOn: minutesOn,
    sessions: done.length,
    minutes: minutes,
    timed: timed,
    first: addDays(yearStart, days.first),
    days: days,
  );
}

WeightYear? _weight(List<LoggedWeighIn> all, DateTime yearStart, DateTime end) {
  final List<WeighIn> inYear = <WeighIn>[
    for (final LoggedWeighIn w in all)
      if (!w.at.isBefore(yearStart) && w.at.isBefore(end)) w.entry,
  ]..sort((WeighIn a, WeighIn b) => a.at.compareTo(b.at));
  if (inYear.length < 2) return null;
  return WeightYear(
    first: inYear.first,
    latest: inYear.last,
    days: <int>{
      for (final WeighIn w in inYear) daysBetween(yearStart, w.at),
    }.toList(),
    all: inYear,
  );
}
