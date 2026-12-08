import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_notices.dart';

export 'package:tracker/train/train_notices.dart';

/// The notices Train's data asks for, or null while any of it loads.
final trainNoticesProvider = Provider.autoDispose<List<TrainNotice>?>((ref) {
  ref.watch(todayProvider);
  final AsyncValue<TrainingProfile?> profile = ref.watch(
    trainingProfileProvider,
  );
  final AsyncValue<List<ScheduledSession>> upcoming = ref.watch(
    upcomingSessionsProvider,
  );
  final AsyncValue<List<SessionLog>> logs = ref.watch(sessionLogsProvider);
  if (!profile.hasValue || profile.hasError) return null;
  if (profile.value == null) return const <TrainNotice>[];
  if (!upcoming.hasValue || upcoming.hasError) return null;
  if (!logs.hasValue || logs.hasError) return null;
  // A coach state that fails to load leaves Train's own notices standing.
  final AsyncValue<CoachState?> coach = ref.watch(coachStateProvider);
  if (!coach.hasValue && !coach.hasError) return null;
  return trainNotices(
    profile: profile.value,
    upcoming: upcoming.requireValue,
    logs: logs.requireValue,
    now: clock.now(),
    coach: coach.hasError ? null : coach.value,
  );
});

/// Keeps Train's notifications in step with its profile and logs for the
/// life of the app; MyApp keeps it alive. Asks for no permission: setup does.
final trainNudgesProvider = Provider.autoDispose<void>((ref) {
  if (defaultTargetPlatform != TargetPlatform.iOS &&
      defaultTargetPlatform != TargetPlatform.macOS) {
    return;
  }
  final NudgeScheduler scheduler = ref.read(nudgeSchedulerProvider);
  List<TrainNotice>? scheduled;
  // Profile and logs arrive back to back; each run waits for the one before,
  // so two never interleave their cancel and schedule.
  Future<void> queue = Future<void>.value();
  ref.listen<List<TrainNotice>?>(trainNoticesProvider, (
    List<TrainNotice>? _,
    List<TrainNotice>? notices,
  ) {
    // Signed out, or loading: what is waiting is unknown (sign-out cancels
    // it), so the next list is scheduled even if it matches the last.
    if (notices == null) {
      queue = queue.then((_) => scheduled = null);
      return;
    }
    queue = queue.then((_) async {
      if (listEquals(scheduled, notices)) return;
      try {
        if (notices.isEmpty) {
          await scheduler.cancelTrain();
        } else {
          await scheduler.scheduleTrain(notices);
        }
        scheduled = notices;
      } catch (e, stack) {
        reportError(e, stack, context: 'while scheduling Train notifications');
      }
    });
  }, fireImmediately: true);
});
