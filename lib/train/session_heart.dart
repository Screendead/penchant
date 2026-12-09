import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/data/widget_snapshot.dart' show dayKey;
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// A finished workout in Health.
@immutable
class WorkoutSpan {
  const WorkoutSpan({
    required this.start,
    required this.end,
    this.own = false,
    this.sessionId,
  });

  final DateTime start;
  final DateTime end;

  /// Saved by Penchant's own Watch app, from a session it ran
  /// (lib/train/live/live_workout.dart).
  final bool own;

  /// [ScheduledSession.id] of that session, when the workout carries it.
  final String? sessionId;

  @override
  bool operator ==(Object other) =>
      other is WorkoutSpan &&
      other.start == start &&
      other.end == end &&
      other.own == own &&
      other.sessionId == sessionId;

  @override
  int get hashCode => Object.hash(start, end, own, sessionId);
}

/// One stretch of heart rate: its mean and its highest reading.
typedef HeartBucket = ({double mean, double max});

/// One minute of heart rate.
typedef HeartMinute = HeartBucket;

/// A finished workout's heart rate, read from Health on the device
/// (`workoutSpans` and `heartRateSeries` in ios/Runner/HealthChannel.swift).
abstract interface class WorkoutHeartSource {
  /// Workouts that started from [from] to [to], oldest first; null when
  /// Health cannot say.
  Future<List<WorkoutSpan>?> workouts(DateTime from, DateTime to);

  /// Minute by minute from [span]'s start; a minute without a reading has
  /// NaN in both. Null when Health cannot say.
  Future<List<HeartMinute>?> byMinute(WorkoutSpan span);

  /// As [byMinute] in buckets of [bucket], for the history graph: 5
  /// seconds at the finest, at most [ChannelWorkoutHeartSource.maxBuckets]
  /// of them, later ones left off.
  Future<List<HeartBucket>?> series(
    WorkoutSpan span, {
    Duration bucket = const Duration(seconds: 10),
  });
}

class ChannelWorkoutHeartSource implements WorkoutHeartSource {
  const ChannelWorkoutHeartSource({
    MethodChannel channel = const MethodChannel(
      'com.screendead.penchant/health',
    ),
  }) : _channel = channel;

  final MethodChannel _channel;

  /// The channel's cap on one workout's length, by the minute.
  static const int maxMinutes = 600;

  /// The channel's cap on the buckets of one [series]: the longest session
  /// (240 minutes) in 10-second buckets.
  static const int maxBuckets = 1440;

  /// The finest bucket the channel reads.
  static const Duration minBucket = Duration(seconds: 5);

  bool get _off => kIsWeb || defaultTargetPlatform != TargetPlatform.iOS;

  @override
  Future<List<WorkoutSpan>?> workouts(DateTime from, DateTime to) async {
    if (_off) return null;
    try {
      final List<Object?>? rows = await _channel.invokeListMethod<Object?>(
        'workoutSpans',
        <String, Object?>{
          'start': from.millisecondsSinceEpoch,
          'end': to.millisecondsSinceEpoch,
        },
      );
      return rows == null ? null : workoutSpansFrom(rows);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  @override
  Future<List<HeartMinute>?> byMinute(WorkoutSpan span) =>
      _series(span, const Duration(minutes: 1), maxMinutes);

  @override
  Future<List<HeartBucket>?> series(
    WorkoutSpan span, {
    Duration bucket = const Duration(seconds: 10),
  }) => _series(span, bucket < minBucket ? minBucket : bucket, maxBuckets);

  Future<List<HeartBucket>?> _series(
    WorkoutSpan span,
    Duration bucket,
    int most,
  ) async {
    if (_off) return null;
    final DateTime last = span.start.add(bucket * most);
    try {
      final Float64List? flat = await _channel.invokeMethod<Float64List>(
        'heartRateSeries',
        <String, Object?>{
          'start': span.start.millisecondsSinceEpoch,
          'end':
              (span.end.isAfter(last) ? last : span.end).millisecondsSinceEpoch,
          'seconds': bucket.inSeconds,
        },
      );
      if (flat == null) return null;
      return <HeartBucket>[
        for (int i = 0; i + 1 < flat.length; i += 2)
          (mean: flat[i], max: flat[i + 1]),
      ];
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// The channel's `workoutSpans` rows as spans; a malformed row is left out.
@visibleForTesting
List<WorkoutSpan> workoutSpansFrom(List<Object?> rows) => <WorkoutSpan>[
  for (final Object? row in rows)
    if (row case {
      'start': final num start,
      'end': final num end,
    } when start.isFinite && end.isFinite && end >= start)
      WorkoutSpan(
        start: DateTime.fromMillisecondsSinceEpoch(start.round()),
        end: DateTime.fromMillisecondsSinceEpoch(end.round()),
        own: row['own'] == true,
        sessionId: switch (row['session']) {
          final String id when id.isNotEmpty => id,
          _ => null,
        },
      ),
];

final workoutHeartSourceProvider = Provider<WorkoutHeartSource>(
  (Ref ref) => const ChannelWorkoutHeartSource(),
);

/// How long after a log is saved its workout may still have started.
const Duration loggedSlack = Duration(minutes: 30);

/// The id the Watch knows [log]'s session by ([ScheduledSession.id]).
String sessionIdOfLog(SessionLog log) =>
    '${dayKey(log.plannedFor)}_${log.sessionKey}';

/// The workout that is [log]'s session: one that started on its planned day
/// and by [loggedSlack] after the log was saved, at least 5 minutes long.
/// The one Penchant's own Watch app saved for this session wins outright, so
/// a Workout-app run beside it is not taken for it; one it saved for another
/// session is never taken; then one of its own with no session named; then,
/// as before the Watch app ran workouts, any workout. Within a rank, nearest
/// the plan's length, the later of two as near. Null when none qualifies.
WorkoutSpan? matchWorkout(
  List<WorkoutSpan> workouts,
  SessionLog log,
  int plannedMinutes,
) {
  final DateTime day = startOfDay(log.plannedFor);
  final String id = sessionIdOfLog(log);
  WorkoutSpan? best;
  int? bestGap;
  int bestRank = -1;
  for (final WorkoutSpan w in workouts) {
    if (startOfDay(w.start) != day) continue;
    if (log.loggedAt case final DateTime at
        when w.start.isAfter(at.add(loggedSlack))) {
      continue;
    }
    final int minutes = w.end.difference(w.start).inMinutes;
    if (minutes < 5) continue;
    if (w.sessionId != null && w.sessionId != id) continue;
    final int rank = w.sessionId == id ? 2 : (w.own ? 1 : 0);
    if (rank < bestRank) continue;
    final int gap = (minutes - plannedMinutes).abs();
    if (rank > bestRank || bestGap == null || gap <= bestGap) {
      best = w;
      bestGap = gap;
      bestRank = rank;
    }
  }
  return best;
}

/// [plan]'s timed steps in order, warm-up, each group's rounds, cool-down,
/// with their heart-rate range in bpm or null. Stops at the first untimed
/// step: after it, where the person is in the plan is unknown.
List<({Duration length, ({int low, int high})? bpm})> _timeline(
  SessionPlan plan,
  int hrMax,
) {
  final List<Block> blocks = <Block>[
    ...plan.warmup,
    for (final BlockGroup g in plan.groups)
      for (int r = 0; r < g.iterations; r++) ...g.blocks,
    ...plan.cooldown,
  ];
  return <({Duration length, ({int low, int high})? bpm})>[
    for (final Block b in blocks.takeWhile((Block b) => b.duration != null))
      (
        length: b.duration!,
        bpm: b.target.type == TargetType.hrPctMax
            ? bpmFor(b.target, hrMax)
            : null,
      ),
  ];
}

/// [minutes] of heart rate against [plan]'s steps, read as starting with the
/// workout. A minute counts against the step its middle falls in; minutes
/// without a reading count nowhere. Null with no reading at all.
SessionHeart? sessionHeartFrom({
  required List<HeartMinute> minutes,
  required SessionPlan plan,
  required int hrMax,
  required int workoutMinutes,
}) {
  final List<({Duration length, ({int low, int high})? bpm})> steps = _timeline(
    plan,
    hrMax,
  );
  double sum = 0;
  int read = 0;
  double max = 0;
  int below = 0;
  int within = 0;
  int above = 0;
  int step = 0;
  Duration stepEnds = steps.isEmpty ? Duration.zero : steps.first.length;
  for (int i = 0; i < minutes.length; i++) {
    final Duration middle = Duration(seconds: i * 60 + 30);
    while (step < steps.length && middle >= stepEnds) {
      step++;
      if (step < steps.length) stepEnds += steps[step].length;
    }
    final HeartMinute m = minutes[i];
    if (!m.mean.isFinite || m.mean <= 0) continue;
    sum += m.mean;
    read++;
    if (m.max.isFinite && m.max > max) max = m.max;
    if (m.mean > max) max = m.mean;
    final ({int low, int high})? bpm = step < steps.length
        ? steps[step].bpm
        : null;
    if (bpm == null) continue;
    if (m.mean < bpm.low) {
      below++;
    } else if (m.mean > bpm.high) {
      above++;
    } else {
      within++;
    }
  }
  if (read == 0) return null;
  final int length = workoutMinutes.clamp(1, 600);
  return SessionHeart.fromJson(<String, Object?>{
    'm': length,
    'a': (sum / read).round(),
    'x': max.round(),
    'b': below,
    'i': within,
    'o': above,
  });
}

/// The one line a log row and the after-session sheet show:
/// "31 min: 11 above target, 4 below · avg 142 bpm".
String heartLine(SessionHeart h) {
  final String avg = 'avg ${h.avgBpm} bpm';
  if (h.targeted == 0) return '${h.minutes} min · $avg';
  final String fit = switch ((h.above, h.below)) {
    (0, 0) => 'all in target',
    (final int above, 0) => '$above above target',
    (0, final int below) => '$below below target',
    (final int above, final int below) => '$above above target, $below below',
  };
  return '${h.minutes} min: $fit · $avg';
}

/// The plan [log] was served, or null when it cannot be rebuilt.
SessionPlan? planOfLog(SessionLog log, TrainingProfile profile) =>
    log.served == null
    ? planForKey(log.sessionKey, profile)
    : planFromSnapshot(
        log.served!,
        coachMenu(profile.equipment, cardio: profile.cardio),
      );

/// [span]'s length in whole minutes, a part minute counted, as the channel
/// counts its minutes.
int spanMinutes(WorkoutSpan span) =>
    (span.end.difference(span.start).inSeconds / 60).ceil();

/// Reads [log]'s heart rate from Health, or null when no workout matches or
/// Health cannot say.
Future<SessionHeart?> readSessionHeart(
  WorkoutHeartSource source,
  SessionLog log,
  TrainingProfile profile, {
  SessionPlan? plan,
}) async {
  final SessionPlan? served = plan ?? planOfLog(log, profile);
  if (served == null || served.kind == SessionKind.snack) return null;
  final DateTime day = startOfDay(log.plannedFor);
  final List<WorkoutSpan>? workouts = await source.workouts(
    day,
    addDays(day, 1),
  );
  if (workouts == null) return null;
  final WorkoutSpan? span = matchWorkout(workouts, log, served.minutes);
  if (span == null) return null;
  final List<HeartMinute>? minutes = await source.byMinute(span);
  if (minutes == null) return null;
  return sessionHeartFrom(
    minutes: minutes,
    plan: served,
    hrMax: hrMax(profile.birthYear, log.plannedFor),
    workoutMinutes: spanMinutes(span),
  );
}

/// The heart rate of a session not yet logged, for the after-session sheet:
/// a stand-in log for its day and plan. Null off iOS, without a profile, or
/// when no workout matches.
final pendingSessionHeartProvider = FutureProvider.autoDispose
    .family<SessionHeart?, ScheduledSession>((
      Ref ref,
      ScheduledSession s,
    ) async {
      final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
      if (profile == null) return null;
      try {
        return await readSessionHeart(
          ref.watch(workoutHeartSourceProvider),
          SessionLog(
            id: '',
            sessionKey: s.plan.key,
            plannedFor: startOfDay(s.at),
            outcome: SessionOutcome.done,
            loggedAt: clock.now(),
          ),
          profile,
          plan: s.plan,
        );
      } catch (e, stack) {
        reportError(e, stack, context: 'while reading a session heart rate');
        return null;
      }
    });

/// Fills in the heart rate of sessions logged in the last [window] that
/// happened and have none, once a matching Health workout exists. Kept alive
/// by MyApp; does nothing off iOS. A log with no workout yet is tried again
/// after [retry], when the logs change or the Watch reports a finished
/// workout (Train's page asks it on opening).
final sessionHeartFillProvider = NotifierProvider<SessionHeartFill, int>(
  SessionHeartFill.new,
);

class SessionHeartFill extends Notifier<int> {
  static const Duration window = Duration(days: 2);
  static const Duration retry = Duration(minutes: 10);

  final Map<String, DateTime> _tried = <String, DateTime>{};
  bool _running = false;

  @override
  int build() {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return 0;
    ref.listen<AsyncValue<List<SessionLog>>>(
      sessionLogsProvider,
      (_, AsyncValue<List<SessionLog>> next) => unawaited(_fill(next.value)),
      fireImmediately: true,
    );
    void again() => unawaited(_fill(ref.read(sessionLogsProvider).value));
    ref.listen<TrainWatchState>(trainWatchProvider, (_, _) => again());
    ref.listen<AsyncValue<TrainingProfile?>>(
      trainingProfileProvider,
      (_, _) => again(),
    );
    return 0;
  }

  Future<void> _fill(List<SessionLog>? logs) async {
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    if (logs == null || profile == null || _running) return;
    // Without the journal key nothing can be sealed.
    if (!ref.read(trackerWritesProvider).canCreate) return;
    final DateTime now = clock.now();
    final DateTime since = startOfDay(now.subtract(window));
    final List<SessionLog> due = <SessionLog>[
      for (final SessionLog l in logs)
        if (l.heart == null &&
            l.outcome != SessionOutcome.skipped &&
            !l.plannedFor.isBefore(since) &&
            !(_tried[l.id]?.isAfter(now.subtract(retry)) ?? false))
          l,
    ];
    for (final SessionLog l in due) {
      _tried[l.id] = now;
    }
    if (due.isEmpty) return;
    _running = true;
    try {
      final WorkoutHeartSource source = ref.read(workoutHeartSourceProvider);
      for (final SessionLog log in due) {
        final SessionHeart? heart = await readSessionHeart(
          source,
          log,
          profile,
        );
        if (heart == null || !ref.mounted) continue;
        final SessionLog updated = log.withHeart(heart);
        if (!fitsSealedLog(updated)) {
          _tried[log.id] = DateTime(9999);
          continue;
        }
        final SentWrite sent = await ref
            .read(trackerWritesProvider)
            .updateSessionLog(updated);
        if (!ref.mounted) return;
        await ref
            .read(rejectedWritesProvider.notifier)
            .settle(sent, 'Not saved: a session’s heart rate');
        state++;
      }
    } catch (e, stack) {
      reportError(e, stack, context: 'while saving a session heart rate');
    } finally {
      _running = false;
    }
  }
}

// Room the stored time zone and next-day time may take beside the log.
const int _sealedSlack = 120;

/// Whether [log]'s sealed content stays inside the sealed field's largest
/// bucket (Sealer.buckets) with room for what the store adds.
bool fitsSealedLog(SessionLog log) =>
    utf8.encode(jsonEncode(SessionLogContent(log).toMap())).length + 2 <=
    Sealer.buckets.last - _sealedSlack;
