import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/model.dart';

/// The coming week's sessions on the Apple Watch, through WorkoutKit's
/// scheduler (ios/Runner/WorkoutChannel.swift). iOS 17 and later with a
/// paired Watch; snacks are never sent.
abstract interface class WatchWorkouts {
  /// iOS 17 or later and WorkoutKit's scheduler supported here.
  Future<bool> isAvailable();

  /// Asks to put workouts in the Workout app; true once allowed. With [ask]
  /// false it only reads the answer and never raises the prompt.
  Future<bool> requestAccess({bool ask = true});

  /// Makes the scheduled set exactly [sessions]: earlier ones not in it are
  /// removed. Does nothing until access is allowed.
  Future<void> scheduleWeek(
    List<ScheduledSession> sessions, {
    required int hrMax,
    required CardioActivity cardio,
  });

  /// WorkoutKit's preview sheet, with its button to send it to the Watch.
  Future<void> preview(
    ScheduledSession session, {
    required int hrMax,
    required CardioActivity cardio,
  });

  /// [ScheduledSession.id] of sessions finished on the Watch since [since].
  Future<Set<String>> completedIds(DateTime since);
}

final Provider<WatchWorkouts?> watchWorkoutsProvider = Provider<WatchWorkouts?>(
  (Ref ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? const MethodChannelWatchWorkouts()
      : null,
);

class MethodChannelWatchWorkouts implements WatchWorkouts {
  const MethodChannelWatchWorkouts();

  static const MethodChannel _channel = MethodChannel(
    'com.screendead.penchant/workouts',
  );

  @override
  Future<bool> isAvailable() async {
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } on MissingPluginException {
      return false;
    }
  }

  @override
  Future<bool> requestAccess({bool ask = true}) async =>
      await _channel.invokeMethod<bool>('requestAccess', <String, Object>{
        'ask': ask,
      }) ??
      false;

  @override
  Future<void> scheduleWeek(
    List<ScheduledSession> sessions, {
    required int hrMax,
    required CardioActivity cardio,
  }) => _channel.invokeMethod<void>('scheduleWeek', <String, Object?>{
    'sessions': <Map<String, Object?>>[
      for (final ScheduledSession s in sessions)
        if (s.plan.kind != SessionKind.snack)
          watchSessionMap(s, hrMax: hrMax, cardio: cardio),
    ],
  });

  @override
  Future<void> preview(
    ScheduledSession session, {
    required int hrMax,
    required CardioActivity cardio,
  }) async {
    if (session.plan.kind == SessionKind.snack) return;
    await _channel.invokeMethod<void>('preview', <String, Object?>{
      'session': watchSessionMap(session, hrMax: hrMax, cardio: cardio),
    });
  }

  @override
  Future<Set<String>> completedIds(DateTime since) async {
    final List<String>? ids = await _channel.invokeListMethod<String>(
      'completedIds',
      <String, Object?>{'since': since.millisecondsSinceEpoch},
    );
    return <String>{...?ids};
  }
}

/// [session] as the channel's plain map: heart-rate targets already in beats
/// per minute, the local wall-clock time as fields, and each step marked work
/// or recovery.
@visibleForTesting
Map<String, Object?> watchSessionMap(
  ScheduledSession session, {
  required int hrMax,
  required CardioActivity cardio,
}) {
  final SessionPlan plan = session.plan;
  Map<String, Object?> step(Block block, {bool recovery = false}) {
    final ({int low, int high})? bpm = block.target.type == TargetType.hrPctMax
        ? bpmFor(block.target, hrMax)
        : null;
    return <String, Object?>{
      'name': block.name,
      'seconds': block.duration?.inSeconds,
      'purpose': recovery ? 'recovery' : 'work',
      if (bpm != null) 'bpmLow': bpm.low,
      if (bpm != null) 'bpmHigh': bpm.high,
    };
  }

  return <String, Object?>{
    'id': session.id,
    'kind': plan.kind.name,
    'title': plan.title,
    'minutes': plan.minutes,
    'activity': cardio.name,
    'at': <String, int>{
      'year': session.at.year,
      'month': session.at.month,
      'day': session.at.day,
      'hour': session.at.hour,
      'minute': session.at.minute,
    },
    'warmup': <Map<String, Object?>>[
      for (final Block b in plan.warmup) step(b, recovery: true),
    ],
    'groups': <Map<String, Object?>>[
      for (final BlockGroup g in plan.groups)
        <String, Object?>{
          'iterations': g.iterations,
          'steps': <Map<String, Object?>>[
            for (final Block b in g.blocks)
              step(b, recovery: _isRecovery(b, g)),
          ],
        },
    ],
    'cooldown': <Map<String, Object?>>[
      for (final Block b in plan.cooldown) step(b, recovery: true),
    ],
  };
}

// In a repeated group, a block aimed lower (by heart rate or effort) than the group's hardest block is
// the recovery between efforts (the 3 minutes between 4×4's efforts).
bool _isRecovery(Block block, BlockGroup group) {
  if (group.blocks.length < 2 ||
      (block.target.type != TargetType.hrPctMax &&
          block.target.type != TargetType.rpe)) {
    return false;
  }
  final double hardest = group.blocks
      .where((Block b) => b.target.type == block.target.type)
      .map((Block b) => b.target.high)
      .reduce((double a, double b) => a > b ? a : b);
  return block.target.high < hardest;
}
