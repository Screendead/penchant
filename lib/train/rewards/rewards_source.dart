// Where the rewards UI gets its data. PR 1 (the coach's store) wires the first
// two providers to coachState and the whole log history; until then they
// read as nothing, and the rewards UI shows nothing.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/rewards.dart';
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

/// Null until a coachState exists. PR 1 replaces the body.
final rewardsInputsProvider = Provider.autoDispose<AsyncValue<RewardsInputs?>>(
  (ref) => const AsyncData<RewardsInputs?>(null),
);

/// A coachMessages document's text by id: a verdict's paragraph or a
/// commendation's words. PR 1 replaces the body.
final coachMessageTextProvider = FutureProvider.autoDispose
    .family<String?, String>((ref, String id) async => null);

/// Everything the rewards UI shows.
class RewardsView {
  const RewardsView({
    required this.report,
    required this.medals,
    required this.verdicts,
    required this.commendations,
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
    );
  }

  final RewardsReport report;

  /// Stored and newly earned, in the order earned.
  final List<MedalAward> medals;
  final List<VerdictRecord> verdicts;
  final List<CommendationRecord> commendations;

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
