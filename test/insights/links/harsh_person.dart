import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/data/urge.dart' show UrgeOutcome;
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;

import 'synthetic_person.dart';

// A harsher made-up person than synthetic_person.dart, as the independent
// check of mood stage 2 used it (docs/design/mood/stage-2.md, section 9):
// slow parts that carry at 0.9 a day, habits in spells of weeks, days that
// go missing for a reason, and switches that plant one thing at a time.

class Knobs {
  const Knobs({
    this.days = 180,
    this.carry = 0.9,
    this.regimes = true,
    this.weekendMood = 0.35,
    this.missingNotRandom = true,
    this.moodDrivesUse = 0,
    this.useLowersNext = 0,
    this.sameDayLift = 0,
    this.morningSkipAfterUse = 0,
    this.pourFeeling = 0,
    this.pourAnswer = 0.3,
    this.entryWhenGood = false,
    this.eveningAnswerOnUse = 1.0,
    this.dayBeforeLow = 0,
    this.checkInsPerDay = 3,
    this.firstGlassAt = 18 * 60 + 30,
  });

  final int days;
  final double carry;
  final bool regimes;
  final double weekendMood;
  final bool missingNotRandom;

  /// Low mood today raises today's chance of Wine; nothing the other way.
  final double moodDrivesUse;

  /// Valence this much lower through the day after a day with Wine.
  final double useLowersNext;

  /// Valence this much higher at moments after that day's first glass.
  final double sameDayLift;

  /// The share of morning prompts left unanswered the day after Wine.
  final double morningSkipAfterUse;

  /// Valence shift of a prompt answered with the phone in hand for the first
  /// glass, and how often an unanswered prompt is answered then.
  final double pourFeeling;
  final double pourAnswer;

  /// Unprompted entry-sheet feelings, made only when feeling good.
  final bool entryWhenGood;

  /// Evening prompts on a day with Wine answered this many times as often.
  final double eveningAnswerOnUse;

  /// Valence this much lower through the day before a day with Wine.
  final double dayBeforeLow;
  final int checkInsPerDay;

  /// The earliest the day's first glass comes, in minutes after midnight.
  final int firstGlassAt;
}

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

SyntheticPerson harshPerson(Random r, [Knobs k = const Knobs()]) {
  final int days = k.days;
  final double keep = k.carry, fresh = sqrt(1 - k.carry * k.carry);
  // Everything a day holds is drawn first, so a plant can look a day ahead.
  final List<double> moodSlow = <double>[], energySlow = <double>[];
  final List<double> urgeSlow = <double>[], appetite = <double>[];
  final List<double> drive = <double>[];
  final List<bool> wine = <bool>[], snack = <bool>[];
  double m = 0.3 * _normal(r), e = 0.3 * _normal(r), u = _normal(r);
  double a = _normal(r), d = _normal(r);
  bool wineOn = r.nextBool(), snackOn = r.nextBool();
  for (int i = 0; i < days; i++) {
    m = keep * m + fresh * 0.3 * _normal(r);
    e = keep * e + fresh * 0.3 * _normal(r);
    u = keep * u + fresh * _normal(r);
    a = keep * a + fresh * _normal(r);
    d = keep * d + fresh * _normal(r);
    moodSlow.add(m);
    energySlow.add(e);
    urgeSlow.add(u);
    appetite.add(a);
    drive.add(d);
    if (k.regimes) {
      if (r.nextDouble() < 1 / 17) wineOn = !wineOn;
      if (r.nextDouble() < 1 / 17) snackOn = !snackOn;
    }
    final DateTime day = addDays(personStart, i);
    final bool weekend =
        day.weekday == DateTime.friday || day.weekday == DateTime.saturday;
    double p = k.regimes
        ? (wineOn ? 0.7 : 0.12)
        : (i > 0 && wine[i - 1] ? 0.5 : 0.3);
    if (weekend) p += 0.2;
    p -= k.moodDrivesUse * m / 0.3;
    wine.add(r.nextDouble() < p.clamp(0.02, 0.97));
    snack.add(r.nextDouble() < (k.regimes ? (snackOn ? 0.75 : 0.2) : 0.5));
  }

  final List<HabitUse> uses = <HabitUse>[];
  final List<MoodMoment> moods = <MoodMoment>[];
  final List<FoodItem> food = <FoodItem>[];
  final List<SessionMoment> sessions = <SessionMoment>[];
  final List<WeightMoment> weighIns = <WeightMoment>[];
  final List<UrgeMoment> urges = <UrgeMoment>[];
  final List<CheckInMoment> checkIns = <CheckInMoment>[];
  double kg = 78, kgDrift = 0;
  for (int i = 0; i < days; i++) {
    final DateTime day = addDays(personStart, i);
    DateTime at(int minutes) =>
        DateTime(day.year, day.month, day.day, minutes ~/ 60, minutes % 60);
    final bool weekend =
        day.weekday == DateTime.friday || day.weekday == DateTime.saturday;
    final bool wineToday = wine[i];
    final bool wineYesterday = i > 0 && wine[i - 1];
    final bool wineTomorrow = i + 1 < days && wine[i + 1];
    final int firstGlass = k.firstGlassAt + r.nextInt(60);

    ({double valence, double energy}) feeling(int minutes, {double more = 0}) {
      double v = 0.05 + (weekend ? k.weekendMood : 0) + moodSlow[i];
      if (wineYesterday) v -= k.useLowersNext;
      if (wineTomorrow) v -= k.dayBeforeLow;
      if (wineToday && minutes >= firstGlass) v += k.sameDayLift;
      return (
        valence: _clamp(v + more + 0.25 * _normal(r)),
        energy: _clamp(
          0.3 -
              0.5 * (minutes - 540) / 720 +
              (weekend ? k.weekendMood / 2 : 0) +
              energySlow[i] +
              0.25 * _normal(r),
        ),
      );
    }

    void mood(
      int minutes,
      MoodSource source, {
      double more = 0,
      String? habit,
      double? odds,
      DateTime? promptedAt,
    }) {
      final ({double valence, double energy}) f = feeling(minutes, more: more);
      moods.add((
        at: at(minutes),
        day: day,
        valence: f.valence,
        energy: f.energy,
        source: source,
        overall: false,
        habitId: habit,
        odds: odds,
        promptedAt: promptedAt,
      ));
    }

    if (wineToday) {
      final int glasses = 1 + _poisson(r, weekend ? 2 : 0.8);
      for (int g = 0; g < glasses; g++) {
        final int minutes = firstGlass + 45 * g + (g == 0 ? 0 : r.nextInt(20));
        uses.add(
          HabitUse(
            habitId: 'wine',
            at: at(minutes),
            amount: 1,
            urge: (3 + urgeSlow[i] + _normal(r)).round().clamp(1, 5),
          ),
        );
        if (r.nextInt(3) == 0) {
          mood(minutes, MoodSource.entry, habit: 'wine', odds: 1 / 3);
        } else if (k.entryWhenGood) {
          final double now = 0.05 + (weekend ? k.weekendMood : 0) + moodSlow[i];
          if (now + 0.25 * _normal(r) > 0.3) {
            mood(minutes, MoodSource.entry, habit: 'wine', more: 0.25);
          }
        }
      }
    }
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
    if (snack[i]) {
      uses.add(
        HabitUse(habitId: 'snack', at: at(15 * 60 + r.nextInt(120)), amount: 1),
      );
    }

    final int part = 720 ~/ k.checkInsPerDay;
    for (int c = 0; c < k.checkInsPerDay; c++) {
      final int prompted = 540 + part * c + r.nextInt(part);
      double answer = 0.6;
      if (k.missingNotRandom) {
        answer = weekend ? 0.75 : 0.5;
        answer *= 1 + 0.5 * (moodSlow[i] / 0.3).clamp(-1.0, 1.0);
      }
      if (wineToday && prompted >= 17 * 60) answer *= k.eveningAnswerOnUse;
      if (wineYesterday && prompted < 13 * 60) {
        answer *= 1 - k.morningSkipAfterUse;
      }
      int? minutes;
      double more = 0;
      if (r.nextDouble() < answer.clamp(0.0, 1.0)) {
        minutes = prompted + r.nextInt(10);
      } else if (wineToday &&
          prompted < firstGlass &&
          r.nextDouble() < k.pourAnswer) {
        // Left alone, then answered with the phone in hand for the glass.
        minutes = firstGlass - 1;
        more = k.pourFeeling;
      }
      if (minutes == null) continue;
      final double urge =
          0.8 +
          (weekend ? 0.5 : 0) +
          1.5 * (minutes - 540) / 720 +
          urgeSlow[i] +
          0.5 * _normal(r);
      checkIns.add((
        at: at(minutes),
        promptedAt: at(prompted),
        strength: urge.round().clamp(0, 5),
      ));
      mood(
        minutes,
        MoodSource.checkIn,
        more: more,
        odds: 1 / part,
        promptedAt: at(prompted),
      );
    }
    if (r.nextDouble() < 0.15) {
      mood(600 + r.nextInt(600), MoodSource.self, more: -0.4);
    }

    double logs = 0.85;
    if (k.missingNotRandom) {
      logs = (weekend ? 0.7 : 0.9) * (wineToday ? 0.8 : 1);
      logs *= 1 + 0.15 * (moodSlow[i] / 0.3).clamp(-1.0, 1.0);
    }
    if (r.nextDouble() < logs) {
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
      final double hungry = 120 * appetite[i] + (weekend ? 150 : 0);
      meal(
        8 * 60 + r.nextInt(60),
        400 + hungry / 3 + 120 * _normal(r),
        caffeineMg: r.nextDouble() < (0.5 + 0.3 * drive[i].clamp(-1.0, 1.0))
            ? 80
            : null,
      );
      if (r.nextDouble() < 0.8) {
        meal(13 * 60 + r.nextInt(60), 650 + hungry / 3 + 180 * _normal(r));
      }
      final int dinner = 19 * 60 + r.nextInt(120);
      meal(
        dinner,
        800 + hungry / 3 + 220 * _normal(r),
        alcoholG:
            r.nextDouble() <
                ((weekend ? 0.5 : 0.15) + 0.15 * appetite[i].clamp(-1.0, 1.0))
            ? 16
            : null,
      );
      if (wineToday && r.nextDouble() < 0.2) {
        meal(dinner, 120, alcoholG: 14, countsAs: 'wine');
      }
    }

    if (day.weekday == DateTime.monday ||
        day.weekday == DateTime.wednesday ||
        day.weekday == DateTime.friday) {
      final double did = r.nextDouble() - 0.15 * drive[i].clamp(-1.5, 1.5);
      sessions.add((
        day: day,
        at: did < 0.9 ? at(17 * 60 + r.nextInt(60)) : null,
        outcome: did < 0.7
            ? SessionOutcome.done
            : did < 0.9
            ? SessionOutcome.partial
            : SessionOutcome.skipped,
        effort: did < 0.9
            ? (13 + 1.5 * energySlow[i] / 0.3 + 1.5 * _normal(r)).round().clamp(
                6,
                20,
              )
            : null,
      ));
    }

    kgDrift = keep * kgDrift + fresh * 0.04 * _normal(r);
    kg += kgDrift + 0.05 * _normal(r);
    double weighs = 0.7;
    if (k.missingNotRandom) weighs = wineYesterday ? 0.45 : 0.8;
    if (r.nextDouble() < weighs) {
      weighIns.add((at: at(7 * 60 + r.nextInt(30)), kg: kg + 0.4 * _normal(r)));
    }

    final int noted = _poisson(
      r,
      (weekend ? 0.5 : 0.25) * exp(0.5 * urgeSlow[i]),
    );
    for (int n = 0; n < noted; n++) {
      final int minutes = 16 * 60 + r.nextInt(300);
      final bool had = wineToday && r.nextDouble() < 0.2;
      urges.add((
        at: at(minutes),
        habitId: 'wine',
        strength: (2.5 + urgeSlow[i] + _normal(r)).round().clamp(1, 5),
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
