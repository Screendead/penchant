// A debrief page over fakes: logs, the coach's state and the chat held in
// boxes the fakes write to, so a save and a turn show the way they do over
// Firestore.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/debrief/debrief_vitals.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'train_debrief_fixtures.dart';

T withDebriefClock<T>(T Function() body) =>
    withClock(Clock.fixed(debriefNow), body);

class _Box<T> extends Notifier<T> {
  _Box(this._initial);

  final T _initial;

  @override
  T build() => _initial;

  void put(T value) => state = value;
}

class _NoDistance implements WorkoutDistanceSource {
  @override
  Future<double?> workoutKm(DateTime since) async => null;
}

class _NoWorkouts implements HealthWorkoutSource {
  @override
  Future<List<HealthWorkout>?> workouts(DateTime since) async => null;
}

class _Settled extends RejectedWrites {
  @override
  List<RejectedWrite> build() => const <RejectedWrite>[];

  @override
  Future<bool> settle(SentWrite write, String what) async => true;
}

class _QuietOpen extends ProactiveCoach {
  _QuietOpen(this._harness);

  final DebriefHarness _harness;

  @override
  Future<void> open({CoachTrigger? tapped, bool turn = true}) async {
    _harness.opens.add(turn);
  }
}

class _Store implements CoachStore {
  _Store(this._harness);

  final DebriefHarness _harness;
  int _ids = 100;

  @override
  Stream<CoachState?> watchState(String uid) =>
      Stream<CoachState?>.value(_harness.state);

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async {
    final CoachState current = _harness.state;
    final CoachState next = change(current).copyWith(rev: current.rev + 1);
    _harness.container.read(_harness._state.notifier).put(next);
    return next;
  }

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
    final String key = id ?? newMessageId();
    _harness.container.read(_harness._messages.notifier).put(<StoredMessage>[
      StoredMessage(key, message),
      ..._harness.container.read(_harness._messages),
    ]);
    return key;
  }

  @override
  Future<void> forget(String uid) async {}
}

class DebriefHarness {
  DebriefHarness({
    required List<SessionLog> logs,
    List<CoachMessage> messages = const <CoachMessage>[],
    List<UndoRecord> undos = const <UndoRecord>[],
    CoachState? state,
    bool runsPlan = true,
    bool coachOn = true,
    CoachCall? call,
    TrainingProfile? profile,
    DebriefVitals vitals = const DebriefVitals(),
    List<Override> more = const <Override>[],
  }) {
    _logs = NotifierProvider<_Box<List<SessionLog>>, List<SessionLog>>(
      () => _Box<List<SessionLog>>(logs),
    );
    _state = NotifierProvider<_Box<CoachState>, CoachState>(
      () => _Box<CoachState>(
        state ?? CoachState(runsPlan: runsPlan, undos: undos),
      ),
    );
    _messages =
        NotifierProvider<_Box<List<StoredMessage>>, List<StoredMessage>>(
          () => _Box<List<StoredMessage>>(stored(messages)),
        );
    writes.respond = (Write write) async {
      // The listener's copy follows the write, as Firestore's does.
      if (write.op == 'updateSessionLog') {
        final SessionLog saved = writes.sessionLogs[write.id]!;
        scheduleMicrotask(() {
          container.read(_logs.notifier).put(<SessionLog>[
            for (final SessionLog l in container.read(_logs))
              l.id == saved.id ? saved : l,
          ]);
        });
      }
    };
    container = ProviderContainer(
      overrides: <Override>[
        userProvider.overrideWith(
          (ref) => Stream<User?>.value(FakeUser('someone')),
        ),
        coachStoreProvider.overrideWithValue(_Store(this)),
        coachStateProvider.overrideWith(
          (ref) => AsyncData<CoachState?>(ref.watch(_state)),
        ),
        coachMessagesProvider.overrideWith(
          (ref) => AsyncData<List<StoredMessage>>(ref.watch(_messages)),
        ),
        trainingProfileProvider.overrideWithValue(
          AsyncData<TrainingProfile?>(profile ?? debriefProfile()),
        ),
        sessionLogsProvider.overrideWith(
          (ref) => AsyncData<List<SessionLog>>(ref.watch(_logs)),
        ),
        everySessionLogProvider.overrideWith(
          (ref) => AsyncData<List<SessionLog>>(ref.watch(_logs)),
        ),
        readinessProvider.overrideWithValue(const Readiness.unknown()),
        workoutDistanceSourceProvider.overrideWithValue(_NoDistance()),
        healthWorkoutSourceProvider.overrideWithValue(_NoWorkouts()),
        debriefVitalsProvider.overrideWith(
          (ref, String id) => Stream<DebriefVitals>.value(vitals),
        ),
        coachCallProvider.overrideWithValue(
          coachOn ? call ?? (_, _) async => null : null,
        ),
        trackerWritesProvider.overrideWithValue(writes),
        rejectedWritesProvider.overrideWith(_Settled.new),
        proactiveCoachProvider.overrideWith(() => _QuietOpen(this)),
        ...more,
      ],
    );
    container.listen(userProvider, (_, _) {});
  }

  late final NotifierProvider<_Box<List<SessionLog>>, List<SessionLog>> _logs;
  late final NotifierProvider<_Box<CoachState>, CoachState> _state;
  late final NotifierProvider<_Box<List<StoredMessage>>, List<StoredMessage>>
  _messages;
  late final ProviderContainer container;
  final FakeTrackerWrites writes = FakeTrackerWrites();

  CoachState get state => container.read(_state);
  List<SessionLog> get logs => container.read(_logs);

  /// The chat, oldest first.
  List<CoachMessage> get messages => <CoachMessage>[
    for (final StoredMessage m in container.read(_messages).reversed) m.message,
  ];

  /// Each call of Train's open, by whether it might start a turn.
  final List<bool> opens = <bool>[];
}

Widget debriefScope(DebriefHarness harness, Widget child) =>
    UncontrolledProviderScope(container: harness.container, child: child);
