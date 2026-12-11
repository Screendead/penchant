// Where the rewards UI gets its data: the coach's state, every session log
// and the coach's messages.

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/providers/signed_in_user.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart' show variantName;
import 'package:tracker/train/rewards/ledger_engine.dart';

/// What the engine reads: the coach's state and every log, not a window of
/// them, since an entry whose log is missing reads as owed.
class RewardsInputs {
  const RewardsInputs({
    required this.state,
    required this.logs,
    required this.now,
    this.workoutKm,
    this.nameOf,
  });

  final CoachState state;
  final List<LogFact> logs;
  final DateTime now;
  final double? workoutKm;
  final String Function(String variant)? nameOf;
}

/// What the engine reads of [logs]: each but a movement snack's, which is
/// no session of the plan.
List<LogFact> logFacts(Iterable<SessionLog> logs) => <LogFact>[
  for (final SessionLog l in logs)
    if (!l.isSnack) logFact(l),
];

/// What the engine reads of [log]. A make-up counts on the day it was done,
/// any other log on its planned day. Each set result names its variant
/// through the served snapshot; one whose step it no longer has is dropped.
LogFact logFact(SessionLog log) {
  final List<StepSpec> steps = log.served?.spec.steps ?? const <StepSpec>[];
  return LogFact(
    day: startOfDay(
      log.makesUp != null ? (log.loggedAt ?? log.plannedFor) : log.plannedFor,
    ),
    key: log.served?.key ?? log.sessionKey,
    outcome: log.outcome,
    ref: SessionRef.parse(log.ref),
    makesUp: SessionRef.parse(log.makesUp),
    minutes: log.served?.minutes ?? 0,
    loggedAt: log.loggedAt,
    sets: <SetResult>[
      for (final SetLog r in log.results)
        if (r.step < steps.length)
          SetResult(
            variant: steps[r.step].variant,
            reps: r.reps,
            kg: r.kg,
            seconds: r.seconds,
          ),
    ],
  );
}

final DateTime _everyLogSince = DateTime(2000);

/// Every log, newest first: the same query as [sessionLogsProvider] with no
/// window, since an entry whose log is missing reads as owed.
final everySessionLogProvider =
    Provider.autoDispose<AsyncValue<List<SessionLog>>>(
      (ref) => watchForSignedInUser(
        ref,
        (String uid) =>
            sessionLogsForUserProvider((uid: uid, since: _everyLogSince)),
      ),
    );

/// Kilometres of workouts since a day, from Health; null until it answers.
final _workoutKmProvider = FutureProvider.autoDispose.family<double?, DateTime>(
  (ref, DateTime since) =>
      ref.watch(workoutDistanceSourceProvider).workoutKm(since),
);

/// Null until a coachState exists.
final rewardsInputsProvider = Provider.autoDispose<AsyncValue<RewardsInputs?>>((
  ref,
) {
  final AsyncValue<CoachState?> coach = ref.watch(coachStateProvider);
  if (!coach.hasValue) {
    return coach.hasError
        ? AsyncError<RewardsInputs?>(coach.error!, coach.stackTrace!)
        : const AsyncLoading<RewardsInputs?>();
  }
  final CoachState? state = coach.value;
  if (state == null) return const AsyncData<RewardsInputs?>(null);
  ref.watch(todayProvider);
  final DateTime? since =
      state.takenOverAt ?? state.ledger.firstOrNull?.ref.day;
  final double? km = since == null
      ? null
      : ref.watch(_workoutKmProvider(startOfDay(since))).value;
  return ref
      .watch(everySessionLogProvider)
      .whenData(
        (List<SessionLog> logs) => RewardsInputs(
          state: state,
          logs: logFacts(logs),
          now: clock.now(),
          workoutKm: km,
          nameOf: (String id) => variantName(id) ?? id,
        ),
      );
});

/// A coachMessages document's text by id: a verdict's paragraph or a
/// commendation's words.
final coachMessageTextProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, String id) async {
      final CoachMessage? m = await ref
          .watch(coachStoreProvider)
          .readMessage(id);
      return m?.text;
    });

/// Everything the rewards UI shows.
class RewardsView {
  const RewardsView({
    required this.report,
    required this.medals,
    required this.verdicts,
    required this.commendations,
    this.block,
    this.retestResults = const <RetestResult>[],
    this.missCost = MissCost.light,
  });

  factory RewardsView.of(RewardsInputs inputs) {
    final RewardsReport report = rewardsReport(
      state: inputs.state,
      logs: inputs.logs,
      now: inputs.now,
      workoutKm: inputs.workoutKm,
      nameOf: inputs.nameOf,
    );
    return RewardsView(
      report: report,
      medals: <MedalAward>[...inputs.state.medals, ...report.newMedals],
      verdicts: inputs.state.verdicts,
      commendations: inputs.state.commendations,
      block: inputs.state.block,
      retestResults: inputs.state.retestResults,
      missCost: missCostFor(inputs.state.intake),
    );
  }

  final RewardsReport report;

  /// Stored and newly earned, in the order earned.
  final List<MedalAward> medals;
  final List<VerdictRecord> verdicts;
  final List<CommendationRecord> commendations;
  final TrainingBlock? block;
  final List<RetestResult> retestResults;

  /// What a session missed from now costs, as the intake asks.
  final MissCost missCost;

  CoachStats get stats => report.stats;
  List<OwedSession> get owed => report.owed;

  MedalAward? get latest => medals.isEmpty
      ? null
      : medals.reduce(
          (MedalAward a, MedalAward b) => b.at.isAfter(a.at) ? b : a,
        );
}

final rewardsViewProvider = Provider.autoDispose<AsyncValue<RewardsView?>>((
  ref,
) {
  return ref
      .watch(rewardsInputsProvider)
      .whenData((RewardsInputs? i) => i == null ? null : RewardsView.of(i));
});

/// The distance of finished workouts, read from Health on the device for the
/// distance medals and never sent anywhere.
abstract interface class WorkoutDistanceSource {
  /// Kilometres from [since] to now, or null when Health cannot say.
  Future<double?> workoutKm(DateTime since);
}

class ChannelWorkoutDistanceSource implements WorkoutDistanceSource {
  const ChannelWorkoutDistanceSource({
    MethodChannel channel = const MethodChannel(
      'com.screendead.penchant/health',
    ),
  }) : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<double?> workoutKm(DateTime since) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      final num? metres = await _channel
          .invokeMethod<num>('workoutDistance', <String, Object?>{
            'start': since.millisecondsSinceEpoch,
            'end': DateTime.now().millisecondsSinceEpoch,
          });
      return metres == null ? null : metres / 1000;
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

final workoutDistanceSourceProvider = Provider<WorkoutDistanceSource>(
  (ref) => const ChannelWorkoutDistanceSource(),
);

/// The workouts Health recorded, read on the device: what the ledger keeps
/// as training outside the plan. Sent to the coach only while Health is
/// shared.
abstract interface class HealthWorkoutSource {
  /// Workouts that started from [since] to now, or null when Health cannot
  /// say.
  Future<List<HealthWorkout>?> workouts(DateTime since);
}

class ChannelHealthWorkoutSource implements HealthWorkoutSource {
  const ChannelHealthWorkoutSource({
    MethodChannel channel = const MethodChannel(
      'com.screendead.penchant/health',
    ),
  }) : _channel = channel;

  final MethodChannel _channel;

  @override
  Future<List<HealthWorkout>?> workouts(DateTime since) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS) return null;
    try {
      final List<Object?>? rows = await _channel
          .invokeListMethod<Object?>('workouts', <String, Object?>{
            'start': since.millisecondsSinceEpoch,
            'end': DateTime.now().millisecondsSinceEpoch,
          });
      return rows == null ? null : healthWorkoutsFrom(rows);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

/// The channel's rows as workouts; a row that will not read is left out.
List<HealthWorkout> healthWorkoutsFrom(List<Object?> rows) => <HealthWorkout>[
  for (final Object? r in rows)
    if (r case {
      'start': final int start,
      'end': final int end,
      'activity': final String activity,
    } when end > start)
      HealthWorkout(
        start: DateTime.fromMillisecondsSinceEpoch(start),
        end: DateTime.fromMillisecondsSinceEpoch(end),
        activity: activity,
        km: switch (r['metres']) {
          final num m when m.isFinite && m > 0 => m / 1000,
          _ => null,
        },
        avgHr: switch (r['avgHr']) {
          final num h when h.isFinite && h > 0 => h.round(),
          _ => null,
        },
        own: r['own'] == true,
      ),
];

final healthWorkoutSourceProvider = Provider<HealthWorkoutSource>(
  (ref) => const ChannelHealthWorkoutSource(),
);
