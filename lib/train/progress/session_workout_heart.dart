import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/session_history_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/session_heart.dart';

/// Why a logged session has no heart-rate graph.
enum HeartMissing {
  /// Health is on the iPhone; this is another device.
  notOnThisDevice,

  /// Health did not answer, or Penchant may not read it.
  healthSilent,

  /// No workout in Health matches the session.
  noWorkout,

  /// The matching workout holds no heart rate.
  noReadings,
}

/// A logged session's Health workout and its heart rate in buckets of
/// [bucket], or why there is none.
class WorkoutHeart {
  const WorkoutHeart({this.workout, this.series = const <HeartBucket>[]})
    : missing = null;

  const WorkoutHeart.missing(HeartMissing this.missing)
    : workout = null,
      series = const <HeartBucket>[];

  static const Duration bucket = Duration(seconds: 10);

  final WorkoutSpan? workout;
  final List<HeartBucket> series;
  final HeartMissing? missing;
}

/// The heart rate of the session logged as the given id, read from Health
/// on each open and kept nowhere. It reads again only when what picks the
/// workout changes (the day, when it was logged, its planned length), not
/// when a set is corrected. Health values stay on the device and a provider's
/// failure is reported, so this never fails: a failure is
/// [HeartMissing.healthSilent].
final sessionWorkoutHeartProvider = FutureProvider.autoDispose
    .family<WorkoutHeart, String>((Ref ref, String id) async {
      final ({DateTime day, DateTime? loggedAt, String key, int? minutes})?
      match = ref.watch(
        sessionLogByIdProvider(id).select(
          (AsyncValue<SessionLog?> log) => switch (log.value) {
            null => null,
            final SessionLog l => (
              day: l.plannedFor,
              loggedAt: l.loggedAt,
              key: l.sessionKey,
              minutes: l.served?.minutes,
            ),
          },
        ),
      );
      final SessionLog? log = ref.read(sessionLogByIdProvider(id)).value;
      if (match == null || log == null) {
        return const WorkoutHeart.missing(HeartMissing.noWorkout);
      }
      final HeartMissing silent =
          kIsWeb || defaultTargetPlatform != TargetPlatform.iOS
          ? HeartMissing.notOnThisDevice
          : HeartMissing.healthSilent;
      try {
        final WorkoutHeartSource source = ref.watch(workoutHeartSourceProvider);
        final DateTime day = startOfDay(match.day);
        final List<WorkoutSpan>? workouts = await source.workouts(
          day,
          addDays(day, 1),
        );
        if (workouts == null) return WorkoutHeart.missing(silent);
        int? planned = match.minutes;
        if (planned == null) {
          final TrainingProfile? profile = ref
              .read(trainingProfileProvider)
              .value;
          planned = profile == null ? null : planOfLog(log, profile)?.minutes;
        }
        final WorkoutSpan? workout = matchWorkout(workouts, log, planned ?? 0);
        if (workout == null) {
          return const WorkoutHeart.missing(HeartMissing.noWorkout);
        }
        final List<HeartBucket>? series = await source.series(
          workout,
          bucket: WorkoutHeart.bucket,
        );
        if (series == null) return WorkoutHeart.missing(silent);
        if (!series.any((HeartBucket b) => b.mean.isFinite && b.mean > 0)) {
          return const WorkoutHeart.missing(HeartMissing.noReadings);
        }
        return WorkoutHeart(workout: workout, series: series);
      } catch (e, stack) {
        reportError(e, stack, context: 'while reading a session heart rate');
        return WorkoutHeart.missing(silent);
      }
    });
