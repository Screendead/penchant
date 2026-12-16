// A workout that reaches Health while the app stays open: the person's next
// message to the coach carries it, though no open of Train has run since.
import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/outside.dart';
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

  @override
  Future<List<HealthWorkout>?> workouts(DateTime since) async => found;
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

  test('a message carries a workout Health got since the last open', () {
    final DateTime now = DateTime(2026, 12, 16, 12);
    return withClock(Clock.fixed(now), () async {
      final _Store store = _Store();
      final _Health health = _Health();
      final List<CoachState?> written = <CoachState?>[];
      final ProviderContainer container = ProviderContainer(
        overrides: [
          userProvider.overrideWith(
            (ref) => Stream<User?>.value(FakeUser('someone')),
          ),
          coachStoreProvider.overrideWithValue(store),
          coachStateProvider.overrideWithValue(
            AsyncData<CoachState?>(store.state),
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
      await container.read(userProvider.future);

      health.found = <HealthWorkout>[
        HealthWorkout(
          start: DateTime(2026, 12, 16, 10),
          end: DateTime(2026, 12, 16, 10, 40),
          activity: 'running',
        ),
      ];
      await container.read(coachTurnProvider.notifier).say('I went for a run');

      expect(written.single?.workouts.single.activity, 'running');
      expect(store.state.workouts, hasLength(1));
    });
  });
}
