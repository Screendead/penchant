// A workout that reaches Health while the app stays open: the person's next
// message to the coach carries it, though no open of Train has run since,
// waiting a bounded time for a recording already in flight; and a new workout
// is recorded however many Health holds or the state keeps.
import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';

import 'fakes.dart';
import 'train_debrief_fixtures.dart';

class _Store implements CoachStore {
  CoachState state = const CoachState();

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async => state = change(state);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Health implements HealthWorkoutSource {
  List<HealthWorkout> found = const <HealthWorkout>[];

  /// While set, a read waits for it.
  Completer<void>? hold;
  int reads = 0;

  @override
  Future<List<HealthWorkout>?> workouts(DateTime since) async {
    reads++;
    await hold?.future;
    return found;
  }
}

class _NoDistance implements WorkoutDistanceSource {
  @override
  Future<double?> workoutKm(DateTime since) async => null;
}

class _Talk extends CoachTalk {
  _Talk(super.ref, this.written);

  final List<CoachState?> written;

  @override
  Future<TalkResult> turn(
    TurnAsk ask, {
    CoachTrigger? retryOf,
    CoachState? written,
  }) async {
    this.written.add(written);
    return const TalkResult.failed(TalkFailure.timeout);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final DateTime now = DateTime(2026, 12, 16, 12);
  final HealthWorkout walk = HealthWorkout(
    start: DateTime(2026, 12, 16, 10),
    end: DateTime(2026, 12, 16, 10, 40),
    activity: 'walking',
  );

  ({
    ProviderContainer container,
    _Store store,
    _Health health,
    List<CoachState?> written,
  })
  setUp0([CoachState start = const CoachState()]) {
    final _Store store = _Store()..state = start;
    final _Health health = _Health();
    final List<CoachState?> written = <CoachState?>[];
    final ProviderContainer container = ProviderContainer(
      overrides: [
        userProvider.overrideWith(
          (ref) => Stream<User?>.value(FakeUser('someone')),
        ),
        coachStoreProvider.overrideWithValue(store),
        coachStateProvider.overrideWith(
          (ref) => AsyncData<CoachState?>(store.state),
        ),
        coachMessagesProvider.overrideWithValue(
          const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
        ),
        trainingProfileProvider.overrideWithValue(
          AsyncData<TrainingProfile?>(debriefProfile()),
        ),
        everySessionLogProvider.overrideWithValue(
          const AsyncData<List<SessionLog>>(<SessionLog>[]),
        ),
        workoutDistanceSourceProvider.overrideWithValue(_NoDistance()),
        healthWorkoutSourceProvider.overrideWithValue(health),
        coachTalkProvider.overrideWith((ref) => _Talk(ref, written)),
      ],
    );
    addTearDown(container.dispose);
    container.listen(coachTurnProvider, (_, _) {});
    return (
      container: container,
      store: store,
      health: health,
      written: written,
    );
  }

  test('a message carries a workout Health got since the last open', () {
    return withClock(Clock.fixed(now), () async {
      final s = setUp0();
      await s.container.read(userProvider.future);

      s.health.found = <HealthWorkout>[
        HealthWorkout(
          start: DateTime(2026, 12, 16, 10),
          end: DateTime(2026, 12, 16, 10, 40),
          activity: 'running',
        ),
      ];
      await s.container
          .read(coachTurnProvider.notifier)
          .say('I went for a run');

      expect(s.written.single?.workouts.single.activity, 'running');
      expect(s.store.state.workouts, hasLength(1));
    });
  });

  test('a message waits for an open already reading Health, and carries '
      'what it wrote', () {
    return withClock(Clock.fixed(now), () async {
      final s = setUp0();
      await s.container.read(userProvider.future);
      s.health
        ..found = <HealthWorkout>[walk]
        ..hold = Completer<void>();
      final ProactiveCoach coach = s.container.read(
        proactiveCoachProvider.notifier,
      );
      final Future<CoachState?> launch = coach.closeDays();
      await pumpEventQueue();
      final Future<TalkResult?> sent = s.container
          .read(coachTurnProvider.notifier)
          .say('I went for a walk');
      await pumpEventQueue();
      expect(s.written, isEmpty);
      s.health.hold!.complete();
      s.health.hold = null;
      await sent;
      expect((await launch)?.workouts.single.activity, 'walking');
      expect(s.written.single?.workouts.single.activity, 'walking');
      expect(s.store.state.workouts, hasLength(1));
    });
  });

  test('a message does not wait past its bound for a Health read that '
      'never answers', () {
    fakeAsync((FakeAsync async) {
      withClock(Clock.fixed(now), () {
        final s = setUp0();
        s.container.read(userProvider);
        async.flushMicrotasks();
        s.health.hold = Completer<void>();
        unawaited(
          s.container.read(proactiveCoachProvider.notifier).closeDays(),
        );
        async.flushMicrotasks();
        bool done = false;
        unawaited(
          s.container
              .read(coachTurnProvider.notifier)
              .say('hello')
              .whenComplete(() => done = true),
        );
        async.elapse(turnRefreshWait - const Duration(milliseconds: 100));
        expect(done, isFalse);
        async.elapse(const Duration(milliseconds: 200));
        expect(done, isTrue);
        expect(s.written, hasLength(1));
        // The read times out in the end, so no recording stays in flight.
        async.elapse(coachHealthWait);
        s.health.hold = null;
        final int before = s.health.reads;
        unawaited(
          s.container.read(proactiveCoachProvider.notifier).closeDays(),
        );
        async.elapse(const Duration(seconds: 1));
        expect(s.health.reads, before + 1);
      });
    });
  });

  test('a workout newer than the first 200 rows Health gives is recorded', () {
    final List<HealthWorkout> rows = <HealthWorkout>[
      for (int i = 0; i < 250; i++)
        HealthWorkout(
          start: DateTime(2026, 11, 20).add(Duration(hours: 4 * i)),
          end: DateTime(2026, 11, 20).add(Duration(hours: 4 * i, minutes: 30)),
          activity: 'strength training',
          own: true,
        ),
      walk,
    ];
    final CoachState s = recordWorkouts(
      CoachState(takenOverAt: DateTime(2026, 11)),
      rows,
      since: DateTime(2026, 11),
    );
    expect(s.workouts.single.start, walk.start);
  });

  test('a new workout is written when the state already holds the most it '
      'keeps', () {
    final CoachState full = CoachState(
      takenOverAt: DateTime(2026, 10, 20),
      closedThrough: DateTime(2026, 12, 15),
      nextWorkout: maxWorkouts + 1,
      workouts: <WorkoutRecord>[
        for (int i = 0; i < maxWorkouts; i++)
          WorkoutRecord(
            id: 'w${i + 1}',
            start: DateTime(2026, 10, 20).add(Duration(hours: 6 * i)),
            minutes: 30,
            activity: 'cycling',
          ),
      ],
    );
    return withClock(Clock.fixed(now), () async {
      final s = setUp0(full);
      await s.container.read(userProvider.future);
      final ProactiveCoach coach = s.container.read(
        proactiveCoachProvider.notifier,
      );
      // The first settles everything else an open writes.
      await coach.closeDays();
      s.container.invalidate(coachStateProvider);
      s.health.found = <HealthWorkout>[walk];
      await coach.closeDays();
      expect(s.store.state.workouts, hasLength(maxWorkouts));
      expect(s.store.state.workouts.last.start, walk.start);
    });
  });
}
