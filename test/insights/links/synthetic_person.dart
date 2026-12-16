import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/data/urge.dart' show UrgeOutcome;
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;

// One made-up person for the streams family's tests: a journal and every
// stream, with the structure real ones share and no link between a habit and
// a stream. Each owner plants an effect by changing what this returns; the
// family's own null run (link_family_null_test.dart) takes it as it is.
//
// What it holds, so a comparison that fails to hold one fixed shows a false
// share above its rate:
// - Wine is heavier on Fridays and Saturdays and comes in runs; Coffee is
//   daily in whole cups; Snack is a coin's days.
// - Every stream has the same week in it: mood is lower on weekdays, alcohol
//   with meals and urges are commoner at weekends, sessions are Monday,
//   Wednesday and Friday.
// - Mood, weight and urge each carry over from the day before (their own
//   slow part), independent of the habits.
// - Mood and the check-in's urge drift through the day (lower energy and a
//   stronger urge in the evening), and Wine is an evening habit, so a moment
//   compared across times of day differs for that alone.
// - A third of Wine's entries carry a feeling from the entry sheet, drawn as
//   any moment at that hour would be.
// - A prompt left unanswered is sometimes answered at the evening's first
//   glass instead, hours after it came: a check-in log at a moment the
//   person chose.
// - One dinner in five is logged with a glass that is also a Wine entry.

final DateTime personStart = DateTime(2026, 3, 2);

typedef SyntheticPerson = ({
  List<HabitUse> uses,
  InsightStreams streams,
  DateTime through,
});

double _normal(Random r) =>
    sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());

int _poisson(Random r, double rate) {
  final double limit = exp(-rate);
  double product = r.nextDouble();
  int n = 0;
  while (product > limit) {
    n++;
    product *= r.nextDouble();
  }
  return n;
}

double _clamp(double v) => v < -1 ? -1 : (v > 1 ? 1 : v);

/// [days] days from [personStart]. [checkInsPerDay] random prompts are drawn
/// one in each equal part of 09:00 to 21:00, [answered] of them answered,
/// each answer followed by a mood log.
///
/// Two things a test can turn on, neither of which is anything following
/// Wine: [lowDaysBringWine] is how much likelier Wine is on a day whose slow
/// mood sits one of its standard deviations low (the mood comes first), and
/// [morningsMissedAfterWine] the share of prompts before 13:00 left
/// unanswered the day after Wine (the same feelings, asked for later in the
/// day).
SyntheticPerson syntheticPerson(
  Random r, {
  int days = 180,
  int checkInsPerDay = 3,
  double answered = 0.6,
  double lowDaysBringWine = 0,
  double morningsMissedAfterWine = 0,
}) {
  final List<HabitUse> uses = <HabitUse>[];
  final List<MoodMoment> moods = <MoodMoment>[];
  final List<FoodItem> food = <FoodItem>[];
  final List<SessionMoment> sessions = <SessionMoment>[];
  final List<WeightMoment> weighIns = <WeightMoment>[];
  final List<UrgeMoment> urges = <UrgeMoment>[];
  final List<CheckInMoment> checkIns = <CheckInMoment>[];
  double moodSlow = 0, energySlow = 0, urgeSlow = 0, kg = 78;
  bool wineBefore = false;
  for (int k = 0; k < days; k++) {
    final DateTime day = addDays(personStart, k);
    DateTime at(int minutes) =>
        DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
    final bool weekend =
        day.weekday == DateTime.friday || day.weekday == DateTime.saturday;
    moodSlow = 0.6 * moodSlow + 0.2 * _normal(r);
    energySlow = 0.6 * energySlow + 0.2 * _normal(r);
    urgeSlow = 0.6 * urgeSlow + 0.5 * _normal(r);

    // The mood any moment of this day would give at [minutes].
    ({double valence, double energy}) feeling(int minutes) => (
      valence: _clamp(0.1 + (weekend ? 0.2 : 0) + moodSlow + 0.25 * _normal(r)),
      energy: _clamp(
        0.3 - 0.5 * (minutes - 540) / 720 + energySlow + 0.25 * _normal(r),
      ),
    );

    final bool wineYesterday = wineBefore;
    // The slow part's standard deviation is 0.25.
    final bool wine =
        r.nextDouble() <
        (weekend ? 0.8 : (wineBefore ? 0.5 : 0.3)) -
            lowDaysBringWine * moodSlow / 0.25;
    final int glasses = wine ? 1 + _poisson(r, weekend ? 2 : 0.8) : 0;
    final bool counted = wine && r.nextDouble() < 0.2;
    for (int g = 0; g < glasses; g++) {
      final int minutes = 18 * 60 + 30 + 45 * g + r.nextInt(30);
      uses.add(
        HabitUse(
          habitId: 'wine',
          at: at(minutes),
          amount: 1,
          urge: 2 + r.nextInt(4),
        ),
      );
      if (r.nextInt(3) == 0) {
        final ({double valence, double energy}) f = feeling(minutes);
        moods.add((
          at: at(minutes),
          day: day,
          valence: f.valence,
          energy: f.energy,
          source: MoodSource.entry,
          overall: false,
          habitId: 'wine',
          odds: 1 / 3,
          promptedAt: null,
        ));
      }
    }
    wineBefore = wine;
    final int cups = 1 + _poisson(r, 1.2);
    for (int c = 0; c < cups; c++) {
      uses.add(
        HabitUse(
          habitId: 'coffee',
          at: at(7 * 60 + 30 + 150 * c + r.nextInt(60)),
          amount: 1,
        ),
      );
    }
    if (r.nextBool()) {
      uses.add(
        HabitUse(habitId: 'snack', at: at(15 * 60 + r.nextInt(120)), amount: 1),
      );
    }

    final int part = 720 ~/ checkInsPerDay;
    for (int c = 0; c < checkInsPerDay; c++) {
      final int prompted = 540 + part * c + r.nextInt(part);
      if (morningsMissedAfterWine > 0 &&
          wineYesterday &&
          prompted < 13 * 60 &&
          r.nextDouble() < morningsMissedAfterWine) {
        continue;
      }
      final bool late = r.nextDouble() >= answered;
      // Left alone, then answered with the phone in hand for the first glass.
      if (late && !(wine && prompted < 18 * 60 && r.nextDouble() < 0.3)) {
        continue;
      }
      final int minutes = late ? 18 * 60 + 32 : prompted + r.nextInt(10);
      final double urge =
          0.8 + (weekend ? 0.5 : 0) + 1.5 * (minutes - 540) / 720 + urgeSlow;
      checkIns.add((
        at: at(minutes),
        promptedAt: at(prompted),
        strength: urge.round().clamp(0, 5),
      ));
      final ({double valence, double energy}) f = feeling(minutes);
      moods.add((
        at: at(minutes),
        day: day,
        valence: f.valence,
        energy: f.energy,
        source: MoodSource.checkIn,
        overall: false,
        habitId: null,
        odds: 1 / part,
        promptedAt: at(prompted),
      ));
    }
    // A log the person started, at a low moment.
    if (r.nextDouble() < 0.15) {
      final int minutes = 600 + r.nextInt(600);
      final ({double valence, double energy}) f = feeling(minutes);
      moods.add((
        at: at(minutes),
        day: day,
        valence: _clamp(f.valence - 0.4),
        energy: f.energy,
        source: MoodSource.self,
        overall: false,
        habitId: null,
        odds: null,
        promptedAt: null,
      ));
    }

    if (r.nextDouble() < 0.85) {
      void meal(
        int minutes,
        double kcal, {
        double? caffeineMg,
        double? alcoholG,
        String countsAs = '',
      }) => food.add((
        day: day,
        minutes: minutes,
        kcal: kcal,
        caffeineMg: caffeineMg,
        alcoholG: alcoholG,
        countsAs: countsAs,
      ));
      meal(
        8 * 60 + r.nextInt(60),
        400 + 120 * _normal(r),
        caffeineMg: r.nextBool() ? 80 : null,
      );
      if (r.nextDouble() < 0.8) {
        meal(13 * 60 + r.nextInt(60), 650 + 180 * _normal(r));
      }
      final int dinner = 19 * 60 + r.nextInt(120);
      meal(
        dinner,
        800 + 220 * _normal(r),
        alcoholG: r.nextDouble() < (weekend ? 0.5 : 0.15) ? 16 : null,
      );
      if (counted) {
        meal(dinner, 120, alcoholG: 14, countsAs: 'wine');
      }
    }

    if (day.weekday == DateTime.monday ||
        day.weekday == DateTime.wednesday ||
        day.weekday == DateTime.friday) {
      final double did = r.nextDouble();
      sessions.add((
        day: day,
        at: did < 0.9 ? at(17 * 60 + r.nextInt(60)) : null,
        outcome: did < 0.75
            ? SessionOutcome.done
            : did < 0.9
            ? SessionOutcome.partial
            : SessionOutcome.skipped,
        effort: did < 0.9 ? 11 + r.nextInt(6) : null,
      ));
    }

    kg += 0.05 * _normal(r);
    if (r.nextDouble() < 0.7) {
      weighIns.add((at: at(7 * 60 + r.nextInt(30)), kg: kg + 0.4 * _normal(r)));
    }

    final int noted = _poisson(r, weekend ? 0.5 : 0.25);
    for (int u = 0; u < noted; u++) {
      final int minutes = 16 * 60 + r.nextInt(300);
      final bool had = wine && r.nextDouble() < 0.2;
      urges.add((
        at: at(minutes),
        habitId: 'wine',
        strength: (2.5 + urgeSlow + _normal(r)).round().clamp(1, 5),
        outcome: had
            ? UrgeOutcome.hadOne
            : r.nextBool()
            ? UrgeOutcome.passed
            : null,
        outcomeAt: had ? at(minutes + 15) : null,
      ));
    }
  }
  return (
    uses: uses,
    streams: InsightStreams(
      moods: moods,
      food: food,
      sessions: sessions,
      weighIns: weighIns,
      urges: urges,
      checkIns: checkIns,
      alcoholHabits: const <String>['wine'],
      caffeineHabits: const <String>['coffee'],
    ),
    through: addDays(personStart, days - 1),
  );
}

/// What a test of the streams family runs on for [person], with no Health
/// values unless [outcomes] gives some.
LinkContext contextFor(
  SyntheticPerson person, {
  Iterable<DailyOutcome> outcomes = const <DailyOutcome>[],
  Set<String> skip = const <String>{},
}) => LinkContext(
  uses: person.uses,
  streams: person.streams,
  outcomes: OutcomeSeries.fromOutcomes(outcomes),
  from: personStart,
  through: person.through,
  hasHealth: outcomes.isNotEmpty,
  skip: skip,
);
