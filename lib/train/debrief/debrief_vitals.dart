// A session's heart rate and distance for the page that shows it just
// after it ends. Health often has the workout a little after the log is
// saved, so this looks again for a minute. Read on the device and only
// shown: the kept-alive heart fill (lib/train/session_heart.dart) is what
// writes a session's heart rate to its log.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/session_heart.dart';

class DebriefVitals {
  const DebriefVitals({this.avgBpm, this.peakBpm, this.km});

  final int? avgBpm;
  final int? peakBpm;

  /// The matching Health workout's distance, for a session of walking,
  /// running or the like.
  final double? km;

  bool get hasHeart => avgBpm != null && peakBpm != null;
}

/// Seconds between looks while a session just logged has no heart rate yet.
const List<int> debriefVitalsWaits = <int>[4, 6, 10, 15, 25];

/// A session logged longer ago than this is looked up once.
const Duration _fresh = Duration(minutes: 30);

const Set<SessionKind> _distanceKinds = <SessionKind>{
  SessionKind.walk,
  SessionKind.easy,
  SessionKind.intervals,
};

/// The workout that is [log]'s session among [workouts], by the rule the
/// ledger pairs them with (lib/train/coach/outside.dart): the log was saved
/// from 15 minutes before its start to three hours after its end.
HealthWorkout? workoutOfLog(List<HealthWorkout> workouts, SessionLog log) {
  final DateTime? at = log.loggedAt;
  if (at == null) return null;
  HealthWorkout? best;
  for (final HealthWorkout w in workouts) {
    if (at.isBefore(w.start.subtract(const Duration(minutes: 15))) ||
        at.isAfter(w.end.add(const Duration(hours: 3)))) {
      continue;
    }
    if (best == null ||
        w.end.difference(at).abs() < best.end.difference(at).abs()) {
      best = w;
    }
  }
  return best;
}

/// Emits what is known at once, then again as Health catches up. Never
/// fails: a read that cannot answer is left out.
final debriefVitalsProvider = StreamProvider.autoDispose
    .family<DebriefVitals, String>((Ref ref, String logId) async* {
      // Held so a read between looks sees the latest log and profile.
      ref.listen(everySessionLogProvider, (_, _) {});
      ref.listen(trainingProfileProvider, (_, _) {});
      bool gone = false;
      ref.onDispose(() => gone = true);

      SessionLog? log() {
        for (final SessionLog l
            in ref.read(everySessionLogProvider).value ??
                const <SessionLog>[]) {
          if (l.id == logId) return l;
        }
        return null;
      }

      int? avg;
      int? peak;
      double? km;
      for (int look = 0; look <= debriefVitalsWaits.length; look++) {
        if (look > 0) {
          await Future<void>.delayed(
            Duration(seconds: debriefVitalsWaits[look - 1]),
          );
        }
        if (gone) return;
        final SessionLog? l = log();
        final TrainingProfile? profile = ref
            .read(trainingProfileProvider)
            .value;
        if (l == null) continue;
        try {
          if (l.heart case final SessionHeart h) {
            avg = h.avgBpm;
            peak = h.maxBpm;
          }
          if (avg == null) {
            final LiveSummary? live = ref.read(liveWorkoutProvider)?.summary;
            if (live != null &&
                live.sessionId == sessionIdOfLog(l) &&
                live.avgBpm != null &&
                live.peakBpm != null) {
              avg = live.avgBpm;
              peak = live.peakBpm;
            }
          }
          if (avg == null && profile != null) {
            final SessionHeart? read = await readSessionHeart(
              ref.read(workoutHeartSourceProvider),
              l,
              profile,
            );
            if (gone) return;
            avg = read?.avgBpm;
            peak = read?.maxBpm;
          }
          final bool wantsKm = _distanceKinds.contains(l.served?.spec.kind);
          if (wantsKm && km == null) {
            final List<HealthWorkout>? workouts = await ref
                .read(healthWorkoutSourceProvider)
                .workouts(startOfDay(l.plannedFor));
            if (gone) return;
            km = workoutOfLog(workouts ?? const <HealthWorkout>[], l)?.km;
          }
          yield DebriefVitals(avgBpm: avg, peakBpm: peak, km: km);
          final DateTime? at = l.loggedAt;
          final bool fresh =
              at != null && clock.now().difference(at) < _fresh;
          if (!fresh || (avg != null && (!wantsKm || km != null))) return;
        } catch (_) {
          // Health could not say this time; the next look may.
        }
      }
    });
