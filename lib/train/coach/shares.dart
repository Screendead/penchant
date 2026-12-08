// What the coach is shown from Health and the journal, read only while the
// person shares it (docs/fitness/coach-contract.md, "What is sent").
// coachTurnRequest gates both again on the switches.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach.dart' show CoachHealth, coachHealthProvider;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/turn.dart';
import 'package:tracker/train/model.dart';

/// The days of steps and workout minutes the coach is shown.
const int healthSeriesDays = 14;

/// The weekly summary, and while the person has agreed to the words naming
/// them, 14 days of steps and workout minutes. Null while the switch is off,
/// on macOS or without Health.
final coachHealthShareProvider = FutureProvider.autoDispose<CoachHealthShare?>((
  ref,
) async {
  final CoachHealth? h = await ref.watch(coachHealthProvider.future);
  if (h == null) return null;
  final bool series = ref.watch(
    trainingProfileProvider.select(
      (AsyncValue<TrainingProfile?> p) =>
          (p.value?.coachHealthSeen ?? 0) >= coachHealthSeriesWords,
    ),
  );
  final Map<HealthMetric, Map<DateTime, double>> daily =
      <HealthMetric, Map<DateTime, double>>{};
  if (series && defaultTargetPlatform != TargetPlatform.macOS) {
    final DateTime today = ref.watch(todayProvider);
    final HealthSource source = ref.watch(healthSourceProvider);
    for (final HealthMetric m in const <HealthMetric>[
      HealthMetric.stepCount,
      HealthMetric.workoutMinutes,
    ]) {
      try {
        final HealthRead read = await source.dailyValues(
          <HealthMetric>{m},
          addDays(today, 1 - healthSeriesDays),
          addDays(today, 1),
        );
        if (read is HealthValues) {
          daily[m] = <DateTime, double>{
            for (final DailyOutcome v in read.values)
              if (v.metricId == m.id) startOfDay(v.date): v.value,
          };
        }
      } catch (_) {
        // That series goes empty.
      }
    }
  }
  return CoachHealthShare(
    hrvMs: h.hrvMs,
    hrvMsLastWeek: h.hrvMsLastWeek,
    restingHr: h.restingHr,
    restingHrLastWeek: h.restingHrLastWeek,
    sleepHours: h.sleepHours,
    sleepHoursLastWeek: h.sleepHoursLastWeek,
    vo2Max: h.vo2Max,
    vo2MaxBefore: h.vo2MaxBefore,
    steps: daily[HealthMetric.stepCount] ?? const <DateTime, double>{},
    workoutMinutes:
        daily[HealthMetric.workoutMinutes] ?? const <DateTime, double>{},
  );
});

/// Each habit's daily totals for the last 28 days, through the same query
/// as the widgets' recent days. Null while the person does not share habits.
final coachHabitsProvider = FutureProvider.autoDispose<List<CoachHabitShare>?>((
  ref,
) async {
  final bool shares = ref.watch(
    coachStateProvider.select(
      (AsyncValue<CoachState?> s) => s.value?.seesHabits ?? false,
    ),
  );
  final String? uid = ref.watch(userProvider).value?.uid;
  if (!shares || uid == null) return null;
  final DateTime today = ref.watch(todayProvider);
  final List<Vice> habits = await ref.watch(
    viceListForUserProvider(uid).future,
  );
  final List<ViceActivity> activities = await ref.watch(
    viceActivityRecentForUserProvider((
      uid: uid,
      today: today,
      days: habitDays,
    )).future,
  );
  return coachHabitShares(habits: habits, activities: activities, today: today);
});
