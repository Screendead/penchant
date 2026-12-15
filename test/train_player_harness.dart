// A session player over fakes, for the tests and renders of the player: the
// clock is the rig's, the Watch a fake, and every write is recorded.

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_cues.dart';
import 'package:tracker/train/player/player_effects.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/watch_workouts.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'render_theme.dart';

final DateTime playerT0 = DateTime(2026, 12, 8, 18);
const String playerRef = '2026-12-08/1';

/// Player steps: 0 a 60 s warm-up; 1 and 3 the squat's sets (8 to 12 reps,
/// at [kg] when given) with a 90 s rest at 2; 4 a 60 s stretch. A stop at
/// 100 percent of the maximum heart rate.
SessionPlan coachedPlan({double? kg = 16}) => planFromSnapshot(
  SessionSnapshot(
    key: 'c-20261208-1',
    minutes: 25,
    spec: SessionSpec(
      kind: SessionKind.strength,
      title: 'Strength A',
      hrStop: 100,
      warmup: const <StepSpec>[StepSpec(variant: 'warm-up', seconds: 60)],
      groups: <GroupSpec>[
        GroupSpec(
          steps: <StepSpec>[
            StepSpec(
              variant: 'goblet-squat-db',
              sets: 2,
              reps: '8-12',
              restSec: 90,
              kg: kg,
            ),
          ],
        ),
      ],
      cooldown: const <StepSpec>[StepSpec(variant: 'stretch', seconds: 60)],
    ),
  ),
  coachMenu(<Equipment>{Equipment.dumbbells}),
);

/// A maximum heart rate of 180 on [playerT0], and a rack of dumbbells.
TrainingProfile playerProfile({
  bool liftsInPounds = false,
  bool coachSeesHealth = false,
  CardioActivity cardio = CardioActivity.running,
}) => TrainingProfile(
  weekSetAt: DateTime(2026, 12, 7, 8),
  startedOn: DateTime(2026, 12, 7),
  birthYear: 1986,
  equipment: const <Equipment>{Equipment.dumbbells},
  cardio: cardio,
  liftsInPounds: liftsInPounds,
  coachSeesHealth: coachSeesHealth,
  coachHealthSeen: coachSeesHealth ? coachHealthLiveWords : 0,
  kit: const KitLoads(db: ListRack(weights: <double>[8, 12, 16, 20, 24])),
);

class _Store implements CoachStore {
  CoachState _state = const CoachState();
  int _ids = 0;

  @override
  Stream<CoachState?> watchState(String uid) =>
      Stream<CoachState?>.value(const CoachState());

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async => _state = change(_state).copyWith(rev: _state.rev + 1);

  @override
  Stream<List<StoredMessage>> watchMessages(String uid, {int limit = 50}) =>
      Stream<List<StoredMessage>>.value(const <StoredMessage>[]);

  @override
  Future<CoachMessage?> readMessage(String id) async => null;

  @override
  String newMessageId() => 'm${_ids++}';

  @override
  Future<String> addMessage(
    String uid,
    CoachMessage message, {
    String? id,
  }) async => id ?? newMessageId();

  @override
  Future<void> forget(String uid) async {}
}

class _Scheduler implements NudgeScheduler {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<bool>.value(true);
}

/// Each effect the player asked for, by name.
class RecordedEffects extends PlayerEffects {
  final List<String> calls = <String>[];

  @override
  void transition({bool chime = true}) => calls.add('transition');

  @override
  void stepSound(String step, String word, String? words) =>
      calls.add('$word $step: $words');

  @override
  void countdown() => calls.add('countdown');

  @override
  void move({bool chime = true}) => calls.add('move');

  @override
  void breach() => calls.add('breach');

  @override
  void reached() => calls.add('reached');

  @override
  void keepAwake(bool on) {}
}

/// A player over fakes: the clock is [t], moved by [after].
class PlayerRig {
  PlayerRig({
    SessionPlan? plan,
    TrainingProfile? profile,
    this.logs = const <SessionLog>[],
    this.coach = false,
    this.more = const <Override>[],
  }) : plan = plan ?? coachedPlan(),
       profile = profile ?? playerProfile();

  final SessionPlan plan;
  final TrainingProfile profile;

  /// Earlier sessions: what "last time" reads.
  final List<SessionLog> logs;

  /// The caller brings the coach: [more] overrides `coachCallProvider` and
  /// `coachMessagesProvider`, which the rig then leaves alone.
  final bool coach;

  /// Overrides beside the rig's own.
  final List<Override> more;

  DateTime t = playerT0;
  final FakeTrackerWrites writes = FakeTrackerWrites();
  final FakeLiveWorkout live = FakeLiveWorkout();
  final RecordedEffects effects = RecordedEffects();
  final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
  final GlobalKey frame = GlobalKey();
  late final ScheduledSession session = ScheduledSession(
    plan: plan,
    at: playerT0,
    ref: playerRef,
  );

  List<Override> get overrides {
    final User user = FakeUser('someone');
    return <Override>[
      userProvider.overrideWith((ref) => Stream<User?>.value(user)),
      offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
      trackerWritesProvider.overrideWithValue(writes),
      memoryJournal(),
      sealerProvider.overrideWithValue(FakeSealer()),
      trainingProfileProvider.overrideWithValue(
        AsyncData<TrainingProfile?>(profile),
      ),
      sessionLogsProvider.overrideWithValue(AsyncData<List<SessionLog>>(logs)),
      everySessionLogProvider.overrideWithValue(
        AsyncData<List<SessionLog>>(logs),
      ),
      upcomingSessionsProvider.overrideWithValue(
        AsyncData<List<ScheduledSession>>(<ScheduledSession>[session]),
      ),
      coachStateProvider.overrideWithValue(const AsyncData<CoachState?>(null)),
      if (!coach) ...<Override>[
        coachMessagesProvider.overrideWithValue(
          const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
        ),
        coachCallProvider.overrideWithValue(null),
      ],
      coachStoreProvider.overrideWithValue(_Store()),
      readinessProvider.overrideWithValue(const Readiness.unknown()),
      claudeAllowedProvider.overrideWithValue(false),
      watchWorkoutsProvider.overrideWithValue(null),
      liveWorkoutProvider.overrideWithValue(live),
      nudgeSchedulerProvider.overrideWithValue(_Scheduler()),
      ...more,
    ];
  }

  /// An app with nothing on it but 'home', in the app's own themes, inside
  /// [frame] for a picture.
  Widget app({Widget Function(Widget app)? around}) {
    final Widget app = MaterialApp(
      debugShowCheckedModeBanner: false,
      navigatorKey: navigator,
      theme: appTheme(Brightness.light, renderTheme),
      darkTheme: appTheme(Brightness.dark, renderTheme),
      builder: renderSkinned,
      home: const Scaffold(body: Text('home')),
    );
    return ProviderScope(
      overrides: overrides,
      // The app watches who is signed in from its root; a coach turn reads
      // it.
      child: Consumer(
        builder: (BuildContext context, WidgetRef ref, Widget? child) {
          ref.watch(userProvider);
          return child!;
        },
        child: RepaintBoundary(key: frame, child: around?.call(app) ?? app),
      ),
    );
  }

  /// The player, opened as home opens it but on this clock, or on [now].
  Future<void> open(
    WidgetTester tester, {
    String? makesUp,
    PlayerCues cues = const PlayerCues(),
    Size size = const Size(390, 844),
    double pixelRatio = 3,
    DateTime Function()? now,
  }) async {
    tester.view
      ..physicalSize = size * pixelRatio
      ..devicePixelRatio = pixelRatio;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    navigator.currentState!.push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: SessionPlayerPage.routeName),
        builder: (_) => SessionPlayerPage(
          session: session,
          makesUp: makesUp,
          now: now ?? () => t,
          effects: effects,
          cues: cues,
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  /// [seconds] pass and the player's ticker fires.
  Future<void> after(WidgetTester tester, int seconds) async {
    t = t.add(Duration(seconds: seconds));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.pump(const Duration(milliseconds: 250));
  }

  /// Taps the words, or the tooltip when no such words show.
  Future<void> tap(WidgetTester tester, String text) async {
    // A skin with capital labels shows the words in capitals.
    Finder words = find.text(text);
    if (words.evaluate().isEmpty) words = find.text(text.toUpperCase());
    await tester.tap(words.evaluate().isEmpty ? find.byTooltip(text) : words);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
  }
}
