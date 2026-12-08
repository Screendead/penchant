import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/rewards/rewards_widgets.dart';

/// The standing widget's snapshot (`TrainStanding` in
/// ios/PenchantWidgets/TrainCues.swift), written to the App Group unsealed,
/// so it holds only derived figures: the standing level's name and bar, the
/// week streak, the owed count and the next session's title, time and length.
/// Never a medal (distance medals come from Health), a habit or a note.
String standingSnapshot(CoachStats stats, ScheduledSession? next) =>
    jsonEncode(<String, Object?>{
      'version': 1,
      'level': stats.levelName,
      'progress': stats.levelProgress.clamp(0.0, 1.0),
      'toNext': nextLevelWords(stats),
      'streak': stats.streak,
      'owed': stats.owed,
      'next': next == null
          ? null
          : <String, Object?>{
              'title': next.plan.title,
              'at': next.at.millisecondsSinceEpoch,
              'minutes': next.plan.minutes,
            },
    });

/// The first session not yet past its day.
ScheduledSession? nextSession(List<ScheduledSession> upcoming, DateTime now) {
  final DateTime today = startOfDay(now);
  for (final ScheduledSession s in upcoming) {
    if (!s.at.isBefore(today)) return s;
  }
  return null;
}

class StandingWidgetChannel {
  const StandingWidgetChannel([
    this._channel = const MethodChannel('com.screendead.penchant/workouts'),
  ]);

  final MethodChannel _channel;

  /// Null removes it, as when there is no coach or nobody is signed in.
  Future<void> save(String? json) async {
    try {
      await _channel.invokeMethod<void>('standing', <String, Object?>{
        'json': json,
      });
    } on MissingPluginException {
      return;
    } on PlatformException {
      return;
    }
  }
}

final standingWidgetChannelProvider = Provider<StandingWidgetChannel?>(
  (ref) => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
      ? const StandingWidgetChannel()
      : null,
);

/// Rewrites the snapshot whenever the rewards view or the next session
/// changes it; MyApp keeps it alive.
final standingWidgetSyncProvider = Provider<void>((ref) {
  final StandingWidgetChannel? channel = ref.watch(
    standingWidgetChannelProvider,
  );
  if (channel == null) return;
  String? written;
  bool first = true;

  void write() {
    final AsyncValue<RewardsView?> view = ref.read(rewardsViewProvider);
    final AsyncValue<List<ScheduledSession>> upcoming = ref.read(
      upcomingSessionsProvider,
    );
    // A reload (a sign-in after sign-out's native clear) writes again.
    if (!view.hasValue || view.isLoading) {
      first = true;
      return;
    }
    final RewardsView? v = view.value;
    final String? json = v == null
        ? null
        : standingSnapshot(
            v.stats,
            nextSession(
              upcoming.value ?? const <ScheduledSession>[],
              clock.now(),
            ),
          );
    if (!first && json == written) return;
    first = false;
    written = json;
    channel.save(json);
  }

  ref.listen(rewardsViewProvider, (_, _) => write());
  ref.listen(upcomingSessionsProvider, (_, _) => write());
  write();
});
