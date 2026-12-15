import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

import '../insights_harness.dart';

HabitRefusal _refusal({
  String habitId = 'wine',
  String metricId = 'sleepDeep',
  InsightKind kind = InsightKind.use,
  RefusalReason reason = RefusalReason.withinNoise,
  double? effect = -14,
  Interval? interval = const Interval(-30, 2),
  double? pValue = 0.09,
}) => HabitRefusal(
  habitId: habitId,
  metricId: metricId,
  lagDays: 1,
  usableDays: 60,
  exposedDays: 25,
  raw: null,
  kind: kind,
  reason: reason,
  effect: effect,
  interval: interval,
  pValue: pValue,
);

HabitFinding _finding({
  String habitId = 'wine',
  String metricId = 'sleepDeep',
}) => HabitFinding(
  habitId: habitId,
  metricId: metricId,
  lagDays: 1,
  usableDays: 90,
  exposedDays: 40,
  raw: null,
  effect: -20,
  interval: const Interval(-30, -10),
  standardized: -0.6,
  pValue: 0.0001,
);

double _normal(Random r) =>
    sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());

void main() {
  group('what leans', () {
    test('a fitted link over the floor that the data cannot rule out', () {
      expect(isLeaning(_refusal()), isTrue);
      expect(isLeaning(_refusal(reason: RefusalReason.chance)), isTrue);
      expect(isLeaning(_refusal(reason: RefusalReason.oneDay)), isTrue);
      expect(isLeaning(_refusal(kind: InsightKind.doseLine)), isTrue);
      expect(isLeaning(_refusal(kind: InsightKind.lastUseLine)), isTrue);
      expect(
        isLeaning(_refusal(effect: 12, interval: Interval(-4, 30))),
        isTrue,
      );
    });

    test('nothing under the floor, unfitted, far from clear or shown', () {
      // sleepDeep's floor is 10 min.
      expect(isLeaning(_refusal(effect: -8)), isFalse);
      expect(isLeaning(_refusal(pValue: 0.6)), isFalse);
      expect(
        isLeaning(_refusal(effect: null, interval: null, pValue: null)),
        isFalse,
      );
      // An interval that stops short of the floor on its own side.
      expect(isLeaning(_refusal(interval: const Interval(-9, 20))), isFalse);
      for (final RefusalReason r in <RefusalReason>[
        RefusalReason.entangled,
        RefusalReason.uneven,
        RefusalReason.tooSmall,
        RefusalReason.tooFewDays,
        RefusalReason.steadyAmount,
      ]) {
        expect(isLeaning(_refusal(reason: r)), isFalse, reason: r.name);
      }
      // A slope is per step; its line covers the same days.
      expect(isLeaning(_refusal(kind: InsightKind.dose)), isFalse);
      expect(isLeaning(_refusal(kind: InsightKind.hoursAfter)), isFalse);
      expect(isLeaning(_refusal(metricId: 'moodValence')), isFalse);
      expect(isLeaning(_refusal(metricId: 'remindersMissed')), isFalse);
      expect(isLeaning(_finding()), isFalse);
    });

    test('a person\'s own floor counts', () {
      expect(
        isLeaning(_refusal(), floors: const <String, double>{'sleepDeep': 15}),
        isFalse,
      );
    });

    test('a habit and measure with a finding shown has no leaning link', () {
      final List<HabitRefusal> links = leaningLinks(
        <HabitInsight>[
          _refusal(kind: InsightKind.doseLine),
          _refusal(habitId: 'beer'),
          _refusal(habitId: 'beer', metricId: 'sleepCore'),
          _refusal(habitId: 'coffee', effect: -2),
        ],
        shown: <HabitFinding>[_finding()],
      );
      expect(
        <String>[
          for (final HabitRefusal l in links) '${l.habitId}/${l.metricId}',
        ],
        <String>['beer/sleepCore', 'beer/sleepDeep'],
      );
    });
  });

  test('a real but faint link leans, from the engine\'s own comparisons', () {
    // Five weeks, the habit on about half the days, 15 min less deep sleep
    // after it against a night-to-night spread of 35: too faint to show.
    final DateTime start = DateTime(2026, 9, 1);
    final Random r = Random(0);
    final List<HabitUse> uses = <HabitUse>[];
    final List<DailyOutcome> outcomes = <DailyOutcome>[];
    for (int i = 0; i < 35; i++) {
      final DateTime day = addDays(start, i);
      final bool used = i == 0 || i == 34 || r.nextBool();
      if (used) {
        uses.add(
          HabitUse(
            habitId: 'wine',
            at: day.add(const Duration(hours: 20)),
            amount: 2,
          ),
        );
      }
      outcomes.add(
        DailyOutcome(
          date: addDays(day, 1),
          metricId: 'sleepDeep',
          value: 70 + 35 * _normal(r) - (used ? 15 : 0),
        ),
      );
    }
    final List<HabitInsight> judged = controlFalseDiscoveries(
      whatFollows(
        habits: DailyHabitSeries.fromUses(uses),
        outcomes: OutcomeSeries.fromOutcomes(outcomes),
        metricId: 'sleepDeep',
      ),
    );
    final HabitInsight wine = judged.single;
    expect(wine, isA<HabitRefusal>());
    expect(
      leaningLinks(judged, shown: const <HabitFinding>[]).single.habitId,
      'wine',
    );
  });

  test('the report\'s leaning links change nothing it shows', () {
    final journal = insightsJournal();
    final InsightsReport report = computeInsights(
      InsightsInput.from(
        activities: journal.activities,
        health: journal.health,
        today: insightsToday,
      ),
    );
    final Set<(String, String)> shown = <(String, String)>{
      for (final HabitFinding f in report.findings) (f.habitId, f.metricId),
    };
    for (final HabitRefusal l in report.leaning) {
      expect(isLeaning(l, floors: report.floors), isTrue);
      expect(shown.contains((l.habitId, l.metricId)), isFalse);
    }
  });
}
