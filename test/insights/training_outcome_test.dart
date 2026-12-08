import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/daily_series.dart' show DailyOutcome;
import 'package:tracker/insights/health_source.dart' as hs;
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/training_outcomes.dart';
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/train/coach/shares.dart';
import 'package:tracker/train/coach/turn.dart';
import 'package:tracker/train/model.dart';

import '../fakes.dart';

final DateTime start = DateTime(2026, 1, 5);

DateTime at(int day, [int hour = 12]) =>
    addDays(start, day).add(Duration(hours: hour));

SessionLog log(int day, SessionOutcome outcome, [int n = 0]) => SessionLog(
  id: 'l$day-$n',
  sessionKey: 'k',
  plannedFor: addDays(start, day),
  outcome: outcome,
);

// A habit on a fair coin's evenings and a session every other day, skipped
// far more often the day after the habit when [costs].
InsightsInput trainingInput(int seed, {bool costs = true}) {
  final Random random = Random(seed);
  const int days = 160;
  final List<ViceActivity> journal = <ViceActivity>[];
  final List<SessionLog> logs = <SessionLog>[];
  bool usedYesterday = false;
  for (int i = 0; i < days; i++) {
    final bool used = random.nextBool();
    if (used) journal.add(fakeActivity('habit1', 1, at(i, 20)));
    if (i.isEven) {
      final double skip = costs && usedYesterday ? 0.8 : 0.15;
      logs.add(
        log(
          i,
          random.nextDouble() < skip
              ? SessionOutcome.skipped
              : SessionOutcome.done,
        ),
      );
    }
    usedYesterday = used;
  }
  return InsightsInput.from(
    activities: journal,
    health: const <hs.DailyOutcome>[],
    today: addDays(start, days),
    training: trainingOutcomes(logs),
  );
}

void main() {
  test('a day with sessions reads the share skipped or cut short; a day '
      'with none has no value', () {
    final List<hs.DailyOutcome> got = trainingOutcomes(<SessionLog>[
      log(0, SessionOutcome.done),
      log(0, SessionOutcome.partial, 1),
      log(2, SessionOutcome.skipped),
      log(4, SessionOutcome.done),
    ]);
    expect(
      <DateTime, double>{for (final o in got) o.date: o.value},
      {addDays(start, 0): 0.5, addDays(start, 2): 1.0, addDays(start, 4): 0.0},
    );
    expect(got.map((o) => o.metricId).toSet(), <String>{trainMissedId});
  });

  test('under minTrainingDays days, or every day alike, it is not judged', () {
    List<DailyOutcome> of(List<double> values) => <DailyOutcome>[
      for (final (int i, double v) in values.indexed)
        DailyOutcome(
          date: addDays(start, i),
          metricId: trainMissedId,
          value: v,
        ),
    ];
    expect(
      withEnough(of(List<double>.filled(minTrainingDays - 1, 1))),
      isEmpty,
    );
    expect(withEnough(of(List<double>.filled(minTrainingDays, 0))), isEmpty);
    expect(
      withEnough(of(<double>[1, ...List<double>.filled(minTrainingDays, 0)])),
      hasLength(minTrainingDays + 1),
    );
  });

  test('it carries a floor, a family and copy', () {
    expect(metricFloors[trainMissedId]?.family, MetricFamily.training);
    expect(metricCopy(trainMissedId), isNotNull);
  });

  test('a habit followed by skipped sessions is found, and reaches the coach '
      'in Insights’ words', () {
    int found = 0;
    for (int seed = 0; seed < 6; seed++) {
      final InsightsReport report = computeInsights(trainingInput(seed));
      final HabitFinding? use = report.findings
          .where(
            (f) => f.metricId == trainMissedId && f.kind == InsightKind.use,
          )
          .firstOrNull;
      if (use == null) continue;
      found++;
      final List<CoachFinding> sent = coachFindings(report.findings, <Vice>[
        Vice(
          id: 'habit1',
          name: 'Wine',
          unit: Unit.drink,
          ownerID: 'u',
          createdAt: Timestamp.fromDate(start),
          archived: false,
        ),
      ]);
      final CoachFinding f = sent.firstWhere((f) => f.outcome == trainMissedId);
      expect(f.effect, inInclusiveRange(40, 85));
      expect(f.unit, 'percentage points');
      expect(
        f.statement,
        startsWith(
          'On days after Wine, your share of Train sessions skipped or cut '
          'short averages',
        ),
      );
      expect(
        coachFindings(report.findings, const <Vice>[]),
        isEmpty,
        reason: 'an unknown or archived habit is never named',
      );
    }
    expect(found, greaterThanOrEqualTo(5));
  });

  test('on noise, skipped sessions rarely yield a finding', () {
    int found = 0;
    for (int seed = 0; seed < 10; seed++) {
      found += computeInsights(
        trainingInput(seed, costs: false),
      ).findings.where((f) => f.metricId == trainMissedId).length;
    }
    expect(found, lessThanOrEqualTo(1));
  });
}
