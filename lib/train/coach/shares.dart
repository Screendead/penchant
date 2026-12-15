// What the coach is shown from Health and the journal, read only while the
// person shares it (docs/fitness/coach-contract.md, "What is sent").
// coachTurnRequest gates both again on the switches.

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/last_report_file.dart';
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/coach_health.dart';
import 'package:tracker/train/coach/coach_mood.dart';
import 'package:tracker/train/coach/actions.dart' show mondayOf;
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
  final int words = ref.watch(
    trainingProfileProvider.select(
      (AsyncValue<TrainingProfile?> p) => p.value?.coachHealthSeen ?? 0,
    ),
  );
  final bool series = words >= coachHealthSeriesWords;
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
  Map<DateTime, double> weight = const <DateTime, double>{};
  if (words >= coachHealthDetailWords &&
      defaultTargetPlatform != TargetPlatform.macOS) {
    final DateTime today = ref.watch(todayProvider);
    final HealthSource source = ref.watch(healthSourceProvider);
    try {
      final HealthRead read = await source.dailyValues(
        <HealthMetric>{HealthMetric.bodyMass},
        mondayOf(addDays(today, -7 * (bodyKgWeeks - 1))),
        addDays(today, 1),
      );
      if (read is HealthValues) weight = weeklyMeans(read.values);
    } catch (_) {
      // The trend goes empty.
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
    bodyKg: weight,
  );
});

/// [values]' mean by the Monday of each value's week.
Map<DateTime, double> weeklyMeans(Iterable<DailyOutcome> values) {
  final Map<DateTime, List<double>> weeks = <DateTime, List<double>>{};
  for (final DailyOutcome v in values) {
    if (!v.value.isFinite) continue;
    (weeks[mondayOf(v.date)] ??= <double>[]).add(v.value);
  }
  return <DateTime, double>{
    for (final MapEntry<DateTime, List<double>> w in weeks.entries)
      w.key: w.value.reduce((double a, double b) => a + b) / w.value.length,
  };
}

/// Insights' findings on the outcomes the coach hears of, from the report
/// this session last showed or the one kept on the device. Never runs the
/// engine: that reads the whole journal. Null while habits are not shared
/// under the words naming findings.
final coachFindingsProvider = FutureProvider.autoDispose<List<CoachFinding>?>((
  ref,
) async {
  final bool shares = ref.watch(
    coachStateProvider.select(
      (AsyncValue<CoachState?> s) =>
          (s.value?.seesHabits ?? false) &&
          (s.value?.habitsWords ?? 0) >= coachHabitsWords,
    ),
  );
  final String? uid = ref.watch(userProvider).value?.uid;
  if (!shares || uid == null) return null;
  InsightsView? view = ref.watch(insightsSessionProvider)?.lastView;
  if (view == null) {
    final LastReportFile? file = ref.watch(lastReportFileProvider);
    if (file != null && file.uid == uid) view = await file.load();
  }
  if (view?.result case InsightsComputed(:final InsightsReport report)) {
    final List<Vice> habits = await ref.watch(
      viceListForUserProvider(uid).future,
    );
    return coachFindings(report.findings, habits);
  }
  return const <CoachFinding>[];
});

/// [findings] on [coachFindingOutcomes] for unarchived habits this device
/// can read, strongest first, in Insights' own words.
List<CoachFinding> coachFindings(
  List<HabitFinding> findings,
  List<Vice> habits,
) {
  final Map<String, Vice> byId = <String, Vice>{
    for (final Vice v in habits)
      if (!v.archived && !v.locked) v.id: v,
  };
  return <CoachFinding>[
    for (final HabitFinding f in findings)
      if (byId[f.habitId] case final Vice v
          when coachFindingOutcomes.contains(f.metricId))
        if (metricCopy(f.metricId) case final MetricCopy copy)
          CoachFinding(
            habit: v.name,
            outcome: f.metricId,
            kind: f.kind.name,
            lagDays: f.lagDays,
            effect: f.effect * copy.scale,
            low: f.interval.low * copy.scale,
            high: f.interval.high * copy.scale,
            unit: copy.unit,
            days: f.usableDays,
            pValue: f.pValue,
            statement: findingSentence(f, v.name, 'en', unit: v.unit),
          ),
  ];
}

/// The next [busyDays] days' timed events as busy spans, read on the device
/// with nothing of an event but its start and end. Null while the person
/// does not share busy times, or without calendar access.
final coachBusyProvider = FutureProvider.autoDispose<List<BusySpan>?>((
  ref,
) async {
  final bool shares = ref.watch(
    coachStateProvider.select(
      (AsyncValue<CoachState?> s) => s.value?.seesCalendar ?? false,
    ),
  );
  final CalendarSource? source = ref.watch(calendarSourceProvider);
  if (!shares || source == null) return null;
  if (await source.access() != CalendarAccess.full) return null;
  final DateTime today = ref.watch(todayProvider);
  final List<CalendarEvent> events = await source.events(
    today,
    addDays(today, busyDays + 1),
  );
  return <BusySpan>[
    for (final CalendarEvent e in events) (start: e.start, end: e.end),
  ];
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

/// The last [moodDays] days of mood, while the person shares it under the
/// words naming it. A "today overall" log written after midnight counts on
/// the day it describes, so the window reaches into tomorrow and the days
/// are kept by [Mood.dayKeyOf].
final coachMoodProvider = FutureProvider.autoDispose<List<CoachMoodDay>?>((
  ref,
) async {
  final bool shares = ref.watch(
    coachStateProvider.select(
      (AsyncValue<CoachState?> s) =>
          (s.value?.seesMood ?? false) &&
          (s.value?.moodWords ?? 0) >= coachMoodWords,
    ),
  );
  final String? uid = ref.watch(userProvider).value?.uid;
  if (!shares || uid == null) return null;
  final DateTime today = ref.watch(todayProvider);
  final MoodWindow window = (
    start: addDays(today, 1 - moodDays),
    end: addDays(today, 2),
  );
  final List<Mood> moods = await ref.watch(
    moodsForUserProvider((uid: uid, window: window)).future,
  );
  return coachMoodDays(moods, today);
});
