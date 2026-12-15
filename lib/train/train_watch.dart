import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/watch_workouts.dart';

/// What this device knows of the Watch hand-off.
@immutable
class TrainWatchState {
  const TrainWatchState({
    this.available = false,
    this.asked = false,
    this.allowed = false,
    this.completed = const <String>{},
    this.schedule,
  });

  /// iOS 17 or later with WorkoutKit's scheduler.
  final bool available;

  /// The person has been asked once on this device; iOS cannot say whether
  /// a refusal or no answer is behind a "not allowed".
  final bool asked;
  final bool allowed;

  /// [ScheduledSession.id] of sessions finished on the Watch lately.
  final Set<String> completed;

  /// What the last scheduling of the coming week did; null before one ran.
  final WatchSchedule? schedule;

  TrainWatchState copyWith({
    bool? available,
    bool? asked,
    bool? allowed,
    Set<String>? completed,
    WatchSchedule? schedule,
  }) => TrainWatchState(
    available: available ?? this.available,
    asked: asked ?? this.asked,
    allowed: allowed ?? this.allowed,
    completed: completed ?? this.completed,
    schedule: schedule ?? this.schedule,
  );
}

/// Keeps the Workout app's scheduled sessions equal to the coming week for
/// the life of the app (MyApp keeps it alive), and holds what Train's page
/// shows of the Watch. It also keeps the Penchant Watch app's list of
/// today's sessions (lib/train/live/live_workout.dart) equal to today's,
/// which needs neither WorkoutKit nor its permission. Does nothing off iOS.
final trainWatchProvider = NotifierProvider<TrainWatch, TrainWatchState>(
  TrainWatch.new,
);

class TrainWatch extends Notifier<TrainWatchState> {
  static const String askedKey = 'trainWatchAsked';

  /// Long enough for a profile and its logs to arrive back to back.
  static const Duration debounce = Duration(seconds: 2);

  /// How far back a finished Watch workout is still offered for logging.
  static const Duration completedWindow = Duration(days: 2);

  Timer? _timer;
  Timer? _todayTimer;
  String? _sent;

  @override
  TrainWatchState build() {
    final WatchWorkouts? watch = ref.watch(watchWorkoutsProvider);
    final LiveWorkout? live = ref.watch(liveWorkoutProvider);
    ref.onDispose(() {
      _timer?.cancel();
      _todayTimer?.cancel();
    });
    if (live != null) {
      ref.listen<AsyncValue<List<ScheduledSession>>>(
        upcomingSessionsProvider,
        (_, _) => _todayChanged(),
      );
      ref.listen<AsyncValue<TrainingProfile?>>(
        trainingProfileProvider,
        (_, _) => _todayChanged(),
      );
      ref.listen<int? Function(ScheduledSession, int)>(
        liveStopBpmProvider,
        (_, _) => _todayChanged(),
      );
      _todayChanged();
    }
    if (watch == null) return const TrainWatchState();
    ref.listen<AsyncValue<List<ScheduledSession>>>(
      upcomingSessionsProvider,
      (_, _) => _changed(),
    );
    unawaited(_load(watch));
    return const TrainWatchState();
  }

  Future<void> _load(WatchWorkouts watch) async {
    try {
      if (!await watch.isAvailable()) return;
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final bool asked = prefs.getBool(askedKey) ?? false;
      // Once asked, this reads the answer without asking again.
      final bool allowed = asked && await watch.requestAccess(ask: false);
      if (!ref.mounted) return;
      state = state.copyWith(available: true, asked: asked, allowed: allowed);
      await refreshCompleted();
      if (ref.mounted) _changed();
    } catch (e, stack) {
      reportError(e, stack, context: 'while reading the Watch hand-off');
    }
  }

  /// Asks to put workouts in the Workout app: the system's own prompt, once.
  Future<void> ask() async {
    final WatchWorkouts? watch = ref.read(watchWorkoutsProvider);
    if (watch == null) return;
    try {
      final bool allowed = await watch.requestAccess();
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(askedKey, true);
      if (!ref.mounted) return;
      state = state.copyWith(asked: true, allowed: allowed);
      _changed();
    } catch (e, stack) {
      reportError(e, stack, context: 'while asking for the Watch hand-off');
    }
  }

  /// Reads which sessions were finished on the Watch; Train's page calls it
  /// on opening.
  Future<void> refreshCompleted() async {
    final WatchWorkouts? watch = ref.read(watchWorkoutsProvider);
    if (watch == null || !state.allowed) return;
    try {
      final Set<String> ids = await watch.completedIds(
        clock.now().subtract(completedWindow),
      );
      if (!ref.mounted || setEquals(ids, state.completed)) return;
      state = state.copyWith(completed: ids);
    } on PlatformException catch (e, stack) {
      reportError(e, stack, context: 'while reading finished Watch workouts');
    }
  }

  /// WorkoutKit's preview of [session], once the person has closed it;
  /// false when it could not be shown. Whether they tapped Add is not known.
  Future<bool> preview(ScheduledSession session) async {
    final WatchWorkouts? watch = ref.read(watchWorkoutsProvider);
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    if (watch == null || profile == null) return false;
    try {
      await watch.preview(
        session,
        hrMax: hrMax(profile.birthYear, clock.now()),
        cardio: profile.cardio,
      );
      return true;
    } on PlatformException {
      return false;
    }
  }

  void _todayChanged() {
    _todayTimer?.cancel();
    _todayTimer = Timer(debounce, () => unawaited(_publishToday()));
  }

  // Nothing is said while either is still loading (as both are with nobody
  // signed in, when the native side has already cleared the list): a launch
  // in the background must not empty the Watch's list before the plan has
  // loaded. With no profile there is nothing to list, and the Watch is told.
  Future<void> _publishToday() async {
    final LiveWorkout? live = ref.read(liveWorkoutProvider);
    if (live == null) return;
    final AsyncValue<List<ScheduledSession>> upcoming = ref.read(
      upcomingSessionsProvider,
    );
    final AsyncValue<TrainingProfile?> loaded = ref.read(
      trainingProfileProvider,
    );
    if (!upcoming.hasValue || !loaded.hasValue) return;
    final List<ScheduledSession> sessions = upcoming.value!;
    final TrainingProfile? profile = loaded.value;
    final DateTime now = clock.now();
    final int? max = profile == null ? null : hrMax(profile.birthYear, now);
    final int? Function(ScheduledSession, int) stop = ref.read(
      liveStopBpmProvider,
    );
    try {
      await live.publishToday(
        profile == null ? const <ScheduledSession>[] : sessions,
        now: now,
        cardio: profile?.cardio ?? CardioActivity.walking,
        hrMax: max,
        stopBpm: max == null ? null : (ScheduledSession s) => stop(s, max),
      );
    } catch (e, stack) {
      reportError(e, stack, context: 'while listing today on the Watch');
    }
    if (!ref.mounted) return;
    // Tomorrow's list, when the app is still running at midnight.
    _todayTimer?.cancel();
    _todayTimer = Timer(
      addDays(startOfDay(now), 1).difference(now) + debounce,
      () => unawaited(_publishToday()),
    );
  }

  void _changed() {
    _timer?.cancel();
    final List<ScheduledSession>? sessions = ref
        .read(upcomingSessionsProvider)
        .value;
    if (sessions == null) {
      // Signed out or loading: what the next account needs is unknown.
      _sent = null;
      if (state.completed.isNotEmpty) {
        state = state.copyWith(completed: const <String>{});
      }
      return;
    }
    if (!state.allowed) return;
    _timer = Timer(debounce, () => unawaited(_sync()));
  }

  Future<void> _sync() async {
    final WatchWorkouts? watch = ref.read(watchWorkoutsProvider);
    final List<ScheduledSession>? sessions = ref
        .read(upcomingSessionsProvider)
        .value;
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    if (watch == null || sessions == null || profile == null) return;
    final int max = hrMax(profile.birthYear, clock.now());
    final String signature = _signature(sessions, max, profile.cardio);
    if (signature == _sent) return;
    // Finished ones first: scheduling drops past plans no longer listed, and
    // their "complete" marks with them.
    await refreshCompleted();
    WatchSchedule done;
    try {
      done = await watch.scheduleWeek(
        sessions,
        hrMax: max,
        cardio: profile.cardio,
      );
    } on PlatformException catch (e, stack) {
      diag.event(DiagCode.schedulerError, <String, Object>{
        'code': DiagReason(e.code),
      });
      reportError(e, stack, context: 'while scheduling Watch workouts');
      done = const WatchSchedule(WatchScheduleOutcome.failed);
    }
    diag.event(DiagCode.schedulerResult, <String, Object>{
      'outcome': done.outcome,
      'sent': done.sent,
      'built': done.built,
      'wanted': done.wanted,
      'held': done.held,
    });
    // A week the scheduler did not take all it could of is tried again at
    // the next change.
    if (done.settled) _sent = signature;
    if (ref.mounted) state = state.copyWith(schedule: done);
  }
}

// Everything the Watch is sent, so a change of kit or of date of birth
// reschedules and an unchanged week does not.
String _signature(
  List<ScheduledSession> sessions,
  int hrMax,
  CardioActivity cardio,
) => <String>[
  '$hrMax',
  cardio.name,
  for (final ScheduledSession s in sessions)
    <Object?>[
      s.id,
      s.at.hour,
      s.at.minute,
      s.plan.minutes,
      for (final Block b in <Block>[
        ...s.plan.warmup,
        for (final BlockGroup g in s.plan.groups) ...g.blocks,
        ...s.plan.cooldown,
      ])
        '${b.name}/${b.duration?.inSeconds}/${b.target.low}-${b.target.high}',
    ].join(','),
].join(';');
