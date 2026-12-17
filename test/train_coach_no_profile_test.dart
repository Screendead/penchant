// A coach turn for someone who never set Train up: it reaches the server,
// tells the coach nothing of a plan, kit, kitchen or share, and a reply that
// would change sessions or the kitchen is refused.
import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';

import 'fakes.dart';

class _Store implements CoachStore {
  CoachState state = const CoachState();
  final List<CoachMessage> messages = <CoachMessage>[];
  int _ids = 0;

  @override
  Stream<CoachState?> watchState(String uid) =>
      Stream<CoachState?>.value(state);

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async => state = change(state).copyWith(rev: state.rev + 1);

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
  }) async {
    messages.add(message);
    return id ?? newMessageId();
  }

  @override
  Future<void> forget(String uid) async {}
}

class _NoDistance implements WorkoutDistanceSource {
  @override
  Future<double?> workoutKm(DateTime since) async => null;
}

ProviderContainer _container(
  _Store store,
  List<Map<String, Object?>> sent,
  AsyncValue<TrainingProfile?> profile,
) => ProviderContainer(
  overrides: [
    userProvider.overrideWith(
      (ref) => Stream<User?>.value(FakeUser('someone')),
    ),
    coachStoreProvider.overrideWithValue(store),
    coachStateProvider.overrideWithValue(
      const AsyncData<CoachState?>(CoachState()),
    ),
    coachMessagesProvider.overrideWithValue(
      const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
    ),
    trainingProfileProvider.overrideWithValue(profile),
    sessionLogsProvider.overrideWithValue(
      const AsyncData<List<SessionLog>>(<SessionLog>[]),
    ),
    everySessionLogProvider.overrideWithValue(
      const AsyncData<List<SessionLog>>(<SessionLog>[]),
    ),
    readinessProvider.overrideWithValue(const Readiness.unknown()),
    workoutDistanceSourceProvider.overrideWithValue(_NoDistance()),
    coachCallProvider.overrideWithValue((
      Map<String, Object?> data,
      Duration _,
    ) async {
      sent.add(data);
      return <String, Object?>{
        'reason': 'ok',
        'reply': <String, Object?>{
          'message': 'Eggs are fine. Want a plan? Set up Train.',
          'actions': <Object?>[
            <String, Object?>{
              'type': 'set_week',
              'weekStart': '2026-12-07',
              'sessions': <Object?>[],
            },
            <String, Object?>{
              'type': 'kitchen_add',
              'items': <Object?>[
                <String, Object?>{'name': 'Eggs', 'place': 'fridge'},
              ],
            },
            <String, Object?>{
              'type': 'remember',
              'note': 'Asks about eggs.',
              'topic': 'food',
            },
          ],
        },
      };
    }),
  ],
);

Future<TalkResult> _say(ProviderContainer c) async {
  c.listen(userProvider, (_, _) {});
  await c.read(userProvider.future);
  return withClock(
    Clock.fixed(DateTime(2026, 12, 8, 18, 30)),
    () => c
        .read(coachTalkProvider)
        .turn(
          const TurnAsk(
            triggers: <CoachTrigger>[CoachTrigger.message],
            text: 'Are eggs good for breakfast?',
          ),
        ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('with no training profile a message reaches the coach and is '
      'answered, with no plan, kitchen or share in it and nothing of either '
      'changed', () async {
    final _Store store = _Store();
    final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
    final ProviderContainer c = _container(
      store,
      sent,
      const AsyncData<TrainingProfile?>(null),
    );
    addTearDown(c.dispose);

    final TalkResult result = await _say(c);

    expect(result.failure, isNull);
    final Map<String, Object?> request = sent.single;
    expect(request['text'], 'Are eggs good for breakfast?');
    for (final String key in <String>[
      'profile',
      'plan',
      'block',
      'kitchen',
      'household',
      'health',
      'workouts',
      'habits',
      'findings',
      'calendar',
      'mood',
    ]) {
      expect(request.containsKey(key), isFalse, reason: key);
    }
    expect(request['menu'], isEmpty);
    expect((request['meals']! as Map<String, Object?>)['items'], isEmpty);

    expect(
      <(bool, String?)>[
        for (final ActionOutcome o in result.outcomes) (o.applied, o.reason),
      ],
      <(bool, String?)>[
        (false, 'no_plan'),
        (false, 'no_kitchen'),
        (true, null),
      ],
    );
    expect(store.state.weeks, isEmpty);
    expect(store.state.memory.single.note, 'Asks about eggs.');
    expect(store.messages.last.text, startsWith('Eggs are fine.'));
  });

  test('a profile still loading sends nothing', () async {
    final _Store store = _Store();
    final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
    final ProviderContainer c = _container(
      store,
      sent,
      const AsyncLoading<TrainingProfile?>(),
    );
    addTearDown(c.dispose);

    expect((await _say(c)).failure, TalkFailure.other);
    expect(sent, isEmpty);
  });
}
