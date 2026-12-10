import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/session_player.dart';

/// A session whose workout was started on the wrist, and when.
typedef WatchStarted = ({ScheduledSession session, DateTime startedAt});

/// The upcoming session a workout started on the Watch is running now;
/// null when there is none. It is found while the app is open (the Watch
/// says so as a command) and when the app next opens (the workout's own
/// state says so), and always arrives as a change, never as the first
/// value, so that a listener hears of a workout already running at launch.
class WatchStartedNotifier extends Notifier<WatchStarted?> {
  @override
  WatchStarted? build() {
    final LiveWorkout? live = ref.watch(liveWorkoutProvider);
    if (live == null) return null;
    final List<StreamSubscription<Object?>> subs =
        <StreamSubscription<Object?>>[
          live.commands.listen((RemoteCommand c) {
            if (c.kind == RemoteCommandKind.start) _look(live);
          }),
          live.states.listen((_) => _look(live)),
        ];
    ref
      ..onDispose(() {
        for (final StreamSubscription<Object?> s in subs) {
          unawaited(s.cancel());
        }
      })
      ..listen(upcomingSessionsProvider, (_, _) => _look(live));
    unawaited(Future<void>.microtask(() => _look(live)));
    return null;
  }

  void _look(LiveWorkout live) {
    if (!ref.mounted) return;
    final WatchStarted? found = _find(live);
    if (found?.session.id != state?.session.id) state = found;
  }

  WatchStarted? _find(LiveWorkout live) {
    final String? id = live.sessionId;
    final bool running =
        live.state == LiveWorkoutState.running ||
        live.state == LiveWorkoutState.paused;
    if (id == null || !running || !live.startedOnWatch) return null;
    final ScheduledSession? session = ref
        .read(upcomingSessionsProvider)
        .value
        ?.where((ScheduledSession s) => s.id == id)
        .firstOrNull;
    if (session == null) return null;
    return (session: session, startedAt: live.startedAt ?? clock.now());
  }
}

final NotifierProvider<WatchStartedNotifier, WatchStarted?>
watchStartedProvider = NotifierProvider<WatchStartedNotifier, WatchStarted?>(
  WatchStartedNotifier.new,
);

/// Brings the phone into step with a workout started on the wrist: the
/// player for its session on [navigator], already running from when the
/// Watch began and following it. Nothing while a player is open.
void openWatchStarted(NavigatorState navigator, WatchStarted? started) {
  if (started == null || SessionPlayerPage.anyOpen) return;
  unawaited(
    navigator.push<void>(
      SessionPlayerPage.route(started.session, watchStart: started.startedAt),
    ),
  );
}
