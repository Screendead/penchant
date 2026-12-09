import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/usage_series.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/turn.dart' show habitDays;
import 'package:tracker/train/intake/intake_prefill.dart';
import 'package:tracker/train/rewards/rewards_source.dart';

// Read on the device each time the intake opens and kept in memory only:
// Health-derived values are never written to a file here.

/// The intake's suggested answers by question id; empty where nothing can
/// be read. Never fails: each read's failure leaves its questions out.
final intakeSuggestionsProvider =
    FutureProvider.autoDispose<Map<String, IntakeSuggestion>>((ref) async {
      final DateTime today = ref.watch(todayProvider);
      final String? uid = ref.watch(userProvider).value?.uid;
      final HealthSource source = ref.watch(healthSourceProvider);
      final HealthWorkoutSource workoutSource = ref.watch(
        healthWorkoutSourceProvider,
      );
      final Future<bool> connected = ref.watch(healthConnectedProvider.future);
      final Future<List<Vice>>? habits = uid == null
          ? null
          : ref.watch(viceListForUserProvider(uid).future);
      final Future<List<ViceActivity>>? activities = uid == null
          ? null
          : ref.watch(
              viceActivityRecentForUserProvider((
                uid: uid,
                today: today,
                days: habitDays,
              )).future,
            );

      final Map<HealthMetric, Map<DateTime, double>> health =
          <HealthMetric, Map<DateTime, double>>{};
      List<HealthWorkout>? workouts;
      bool reads = false;
      try {
        reads =
            defaultTargetPlatform == TargetPlatform.iOS &&
            await connected &&
            await source.isAvailable();
      } catch (_) {
        reads = false;
      }
      if (reads) {
        Future<void> daily(HealthMetric m, DateTime from) async {
          try {
            final HealthRead read = await source.dailyValues(
              <HealthMetric>{m},
              from,
              addDays(today, 1),
            );
            if (read is HealthValues) {
              health[m] = <DateTime, double>{
                for (final DailyOutcome v in read.values)
                  if (v.metricId == m.id) startOfDay(v.date): v.value,
              };
            }
          } catch (_) {
            // That metric's questions go unsuggested.
          }
        }

        final DateTime month = addDays(today, 1 - prefillHealthDays);
        await Future.wait(<Future<void>>[
          for (final HealthMetric m in const <HealthMetric>[
            HealthMetric.restingHeartRate,
            HealthMetric.stepCount,
            HealthMetric.sleepAsleep,
            HealthMetric.sleepOnset,
            HealthMetric.sleepEnd,
          ])
            daily(m, month),
          daily(HealthMetric.bodyMass, addDays(today, 1 - prefillWeightDays)),
          daily(
            HealthMetric.height,
            DateTime(today.year - prefillHeightYears, today.month, today.day),
          ),
        ]);
        workouts = await _workouts(
          workoutSource,
          addDays(today, -7 * prefillWorkoutWeeks),
        );
      }

      final List<PrefillHabit> logged = <PrefillHabit>[];
      if (habits != null && activities != null) {
        try {
          final List<Vice> vs = await habits;
          final List<ViceActivity> as = await activities;
          final UsageRange range = usageRange(today, habitDays, 1);
          for (final Vice v in vs) {
            if (v.archived || v.locked) continue;
            final List<double> totals = bucketTotals(
              range,
              as.where((ViceActivity a) => a.viceID == v.id),
            );
            final DateTime made = startOfDay(v.createdAt.toDate());
            logged.add(
              PrefillHabit(
                category: v.category,
                name: v.name,
                unit: v.unit,
                unitLabel: v.unitLabel,
                days: <DateTime, double>{
                  for (int i = 0; i < totals.length; i++)
                    if (!range.bucketStart(i).isBefore(made))
                      range.bucketStart(i): totals[i],
                },
              ),
            );
          }
        } catch (_) {
          logged.clear();
        }
      }
      return intakeSuggestions(
        PrefillData(
          today: today,
          health: health,
          workouts: workouts,
          habits: logged,
        ),
      );
    });

// The channel answers the oldest 200 workouts from a start, so it is read
// page by page from the last start seen.
Future<List<HealthWorkout>?> _workouts(
  HealthWorkoutSource source,
  DateTime since,
) async {
  final List<HealthWorkout> all = <HealthWorkout>[];
  DateTime from = since;
  for (int page = 0; page < 20; page++) {
    final List<HealthWorkout>? some;
    try {
      some = await source.workouts(from);
    } catch (_) {
      return null;
    }
    if (some == null) return null;
    all.addAll(some);
    if (some.length < 200) return all;
    from = some.last.start.add(const Duration(milliseconds: 1));
  }
  return all;
}
