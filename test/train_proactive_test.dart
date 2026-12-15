import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/coach/turn.dart';
import 'package:tracker/train/debrief/debrief_ask.dart';
import 'package:tracker/train/debrief/debrief_facts.dart' show debriefFreshFor;
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/train_notices.dart';

import 'fakes.dart';

// Monday 7 December 2026.
final DateTime _monday = DateTime(2026, 12, 7);

DateTime _at(int day, int hour, [int minute = 0]) =>
    DateTime(2026, 12, 7 + day, hour, minute);

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 11, 30),
  startedOn: DateTime(2026, 11, 30),
  birthYear: 1990,
  startWeek: 1,
);

CoachMessage _coach(DateTime at, CoachTrigger trigger) =>
    CoachMessage(role: MessageRole.coach, at: at, text: 'Hi', trigger: trigger);

AuthoredWeek _week(DateTime monday) => AuthoredWeek(
  weekStart: monday,
  sessions: const <PlannedSession>[],
  setAt: monday,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('dueTurn', () {
    final CoachState runs = CoachState(
      runsPlan: true,
      takenOverAt: DateTime(2026, 11, 1),
      lastContactAt: _at(1, 8),
      weeks: <AuthoredWeek>[_week(_monday)],
      verdicts: <VerdictRecord>[
        VerdictRecord(
          week: addDays(_monday, -7),
          grade: Grade.b,
          at: addDays(_monday, -1),
        ),
      ],
    );

    ProactiveTurn? due(
      CoachState state,
      DateTime now, {
      List<CoachMessage> messages = const <CoachMessage>[],
      List<SessionLog> logs = const <SessionLog>[],
      int failed = 0,
      CoachTrigger? tapped,
    }) => dueTurn(
      state: state,
      messages: messages,
      logs: logs,
      now: now,
      trainAtMinute: 18 * 60,
      failedToday: failed,
      tapped: tapped,
    );

    final List<CoachMessage> spoke = <CoachMessage>[
      _coach(_at(1, 8), CoachTrigger.message),
    ];

    test('nothing while the coach does not run the plan', () {
      expect(
        due(
          runs.copyWith(runsPlan: false),
          _at(1, 9),
          tapped: CoachTrigger.quiet,
        ),
        isNull,
      );
    });

    test('nothing when no occasion is due', () {
      expect(due(runs, _at(1, 9), messages: spoke), isNull);
    });

    test('a log since the coach last spoke is an afterSession turn', () {
      final ProactiveTurn? t = due(
        runs,
        _at(1, 20),
        messages: spoke,
        logs: <SessionLog>[
          SessionLog(
            id: 'l',
            sessionKey: 'k',
            plannedFor: _at(1, 0),
            outcome: SessionOutcome.done,
            loggedAt: _at(1, 19),
            effort: 13,
          ),
        ],
      );
      expect(t?.triggers, <CoachTrigger>[CoachTrigger.afterSession]);
    });

    test('while a session waits for the person\'s answers, only a tap', () {
      final SessionLog unanswered = SessionLog(
        id: 'l',
        sessionKey: 'k',
        plannedFor: _at(1, 0),
        outcome: SessionOutcome.done,
        loggedAt: _at(1, 19),
      );
      // Quiet for 48 hours at the training time: due, but held back.
      expect(
        due(runs, _at(3, 18), messages: spoke, logs: <SessionLog>[unanswered]),
        isNull,
      );
      expect(
        due(
          runs,
          _at(1, 20),
          messages: spoke,
          logs: <SessionLog>[unanswered],
          tapped: CoachTrigger.quiet,
        )?.triggers,
        <CoachTrigger>[CoachTrigger.quiet],
      );
      // Two days on it asks nothing more, and the turn goes.
      expect(
        due(
          runs,
          _at(1, 19).add(debriefFreshFor),
          messages: spoke,
          logs: <SessionLog>[unanswered],
        )?.triggers,
        contains(CoachTrigger.afterSession),
      );
    });

    test('Sunday evening joins the verdict and next week in one turn', () {
      final CoachState sunday = runs.copyWith(lastContactAt: _at(6, 9));
      final ProactiveTurn? t = due(sunday, _at(6, 18), messages: spoke);
      expect(t?.triggers, <CoachTrigger>[
        CoachTrigger.verdictDue,
        CoachTrigger.weekStart,
      ]);
      // Once answered, Monday asks for neither.
      final ProactiveTurn? monday = due(
        sunday,
        _at(7, 9),
        messages: <CoachMessage>[
          ...spoke,
          _coach(_at(6, 18, 1), CoachTrigger.verdictDue),
        ],
      );
      expect(monday, isNull);
    });

    test('a week with no coach-written plan starts a weekStart turn', () {
      final ProactiveTurn? t = due(
        runs.copyWith(weeks: const <AuthoredWeek>[]),
        _at(1, 9),
        messages: spoke,
      );
      expect(t?.triggers, <CoachTrigger>[CoachTrigger.weekStart]);
    });

    test('quiet 48 hours on, at the training time', () {
      expect(due(runs, _at(3, 17, 59), messages: spoke), isNull);
      expect(due(runs, _at(3, 18), messages: spoke)?.triggers, <CoachTrigger>[
        CoachTrigger.quiet,
      ]);
    });

    test('a check-in whose time has come carries its topic and clears', () {
      final PendingCheckIn c = PendingCheckIn(_at(1, 12), CheckInTopic.food);
      final ProactiveTurn? t = due(
        runs.copyWith(
          checkIns: <PendingCheckIn>[
            c,
            PendingCheckIn(_at(2, 12), CheckInTopic.week),
          ],
        ),
        _at(1, 13),
        messages: spoke,
      );
      expect(t?.triggers, <CoachTrigger>[CoachTrigger.checkIn]);
      expect(t?.ask.checkInTopic, CheckInTopic.food);
      expect(t?.ask.clears, <PendingCheckIn>[c]);
    });

    test('a finished intake the coach has not answered', () {
      final CoachState s = runs.copyWith(
        intake: IntakeState(finishedAt: _at(1, 8, 30)),
      );
      expect(due(s, _at(1, 9), messages: spoke)?.triggers, <CoachTrigger>[
        CoachTrigger.intakeDone,
      ]);
    });

    test('a tapped notice is due whatever the clock', () {
      expect(
        due(
          runs,
          _at(1, 9),
          messages: spoke,
          tapped: CoachTrigger.quiet,
        )?.triggers,
        <CoachTrigger>[CoachTrigger.quiet],
      );
    });

    test('six a day, counting turns that failed', () {
      final List<CoachMessage> six = <CoachMessage>[
        for (int i = 0; i < 6; i++)
          _coach(_at(1, 1 + i), CoachTrigger.afterSession),
      ];
      expect(
        due(runs, _at(1, 9), messages: six, tapped: CoachTrigger.quiet),
        isNull,
      );
      expect(
        due(
          runs,
          _at(1, 9),
          messages: spoke,
          failed: 6,
          tapped: CoachTrigger.quiet,
        ),
        isNull,
      );
      expect(
        due(
          runs,
          _at(1, 9),
          messages: <CoachMessage>[
            for (int i = 0; i < 6; i++)
              _coach(_at(1, 1 + i), CoachTrigger.message),
          ],
          tapped: CoachTrigger.quiet,
        ),
        isNotNull,
      );
    });
  });

  group('coach notices', () {
    final CoachState runs = CoachState(
      runsPlan: true,
      lastContactAt: _at(0, 20),
      checkIns: <PendingCheckIn>[
        PendingCheckIn(_at(1, 12), CheckInTopic.session),
        PendingCheckIn(_at(0, 9), CheckInTopic.week),
        PendingCheckIn(_at(2, 12), CheckInTopic.food),
      ],
    );

    test('quiet at the first training time 48 hours on', () {
      expect(coachQuietAt(_at(0, 20), 18 * 60), _at(3, 18));
      expect(coachQuietAt(_at(0, 9), 18 * 60), _at(2, 18));
    });

    test('ids 6050 to 6053, fixed words, payloads that open the chat', () {
      final List<TrainNotice> n = coachNotices(
        profile: _profile,
        coach: runs,
        now: _at(0, 21),
      );
      expect(n.map((TrainNotice x) => x.id), <int>[6050, 6051, 6052]);
      expect(n.first.body, TrainCopy.coachQuietBody);
      expect(n.first.payload, 'coach:quiet');
      expect(n[1].at, _at(1, 12));
      expect(n[1].body, TrainCopy.coachCheckInBody(CheckInTopic.session));
      expect(n[1].payload, 'coach:checkIn');
      for (final TrainNotice x in n) {
        expect(isTrainPayload(x.payload), isTrue);
      }
      expect(coachTriggerOfPayload('coach:checkIn'), CoachTrigger.checkIn);
      expect(coachTriggerOfPayload('coach:message'), isNull);
    });

    test('the coach\'s own words when it set them', () {
      final List<TrainNotice> n = coachNotices(
        profile: _profile,
        coach: runs.copyWith(
          quietNotice: 'Two days of nothing. Move.',
          checkIns: <PendingCheckIn>[
            PendingCheckIn(
              _at(1, 12),
              CheckInTopic.session,
              text: 'Strength A tonight.',
            ),
          ],
        ),
        now: _at(0, 21),
      );
      expect(n.map((TrainNotice x) => x.body), <String>[
        'Two days of nothing. Move.',
        'Strength A tonight.',
      ]);
    });

    test('none while the coach does not run the plan, or notices are off', () {
      expect(
        coachNotices(
          profile: _profile,
          coach: runs.copyWith(runsPlan: false),
          now: _at(0, 21),
        ),
        isEmpty,
      );
      expect(
        trainNotices(
          profile: _profile.copyWith(notify: false),
          upcoming: const <ScheduledSession>[],
          logs: const <SessionLog>[],
          now: _at(0, 21),
          coach: runs,
        ),
        isEmpty,
      );
    });
  });

  group('closing days', () {
    test('the table day keeps a session logged that day', () {
      final DayPlan plan = dayPlanFor(
        profile: _profile,
        logs: <SessionLog>[
          SessionLog(
            id: 'l',
            sessionKey: 'x',
            plannedFor: _monday,
            outcome: SessionOutcome.done,
          ),
        ],
        weeks: const <AuthoredWeek>[],
      );
      final List<PlannedSession> monday = plan(_monday);
      expect(monday, isNotEmpty);
      expect(monday.first.ref, SessionRef(_monday, 1));
    });

    test('a written week wins over the table', () {
      final List<PlannedSession> fromTable = dayPlanFor(
        profile: _profile,
        logs: const <SessionLog>[],
        weeks: const <AuthoredWeek>[],
      )(_monday);
      final DayPlan plan = dayPlanFor(
        profile: _profile,
        logs: const <SessionLog>[],
        weeks: <AuthoredWeek>[
          AuthoredWeek(
            weekStart: _monday,
            sessions: <PlannedSession>[
              PlannedSession(
                SessionRef(addDays(_monday, 1), 1),
                fromTable.first.snapshot,
              ),
            ],
            setAt: _monday,
          ),
        ],
      );
      expect(plan(_monday), isEmpty);
      expect(plan(addDays(_monday, 1)), hasLength(1));
    });

    test('the first open with no takeover starts counting today', () {
      final OpenEdit e = openEdit(
        const CoachState(),
        planFor: (_) => throw StateError('no day closes'),
        logs: const <LogFact>[],
        servedRefs: const <SessionRef>{},
        now: _at(1, 9),
        contact: false,
      );
      expect(e.state.closedThrough, _monday);
      expect(e.state.ledger, isEmpty);
      expect(e.state.lastContactAt, isNull);
    });

    test('closes from the takeover, awards once and stamps contact', () {
      final DayPlan plan = dayPlanFor(
        profile: _profile,
        logs: const <SessionLog>[],
        weeks: const <AuthoredWeek>[],
      );
      final CoachState start = CoachState(runsPlan: true, takenOverAt: _monday);
      final List<LogFact> logs = <LogFact>[
        LogFact(
          day: _monday,
          key: plan(_monday).first.snapshot.key,
          outcome: SessionOutcome.done,
          ref: SessionRef(_monday, 1),
          minutes: 30,
        ),
      ];
      final OpenEdit first = openEdit(
        start,
        planFor: plan,
        logs: logs,
        servedRefs: const <SessionRef>{},
        now: _at(3, 9),
        contact: true,
      );
      expect(first.state.closedThrough, addDays(_monday, 2));
      expect(
        first.state.ledger.map((LedgerEntry e) => e.ref),
        contains(SessionRef(_monday, 1)),
      );
      expect(
        first.newMedals.map((MedalAward m) => m.id),
        contains('first-session'),
      );
      expect(first.state.lastContactAt, _at(3, 9));

      final OpenEdit again = openEdit(
        first.state,
        planFor: plan,
        logs: logs,
        servedRefs: <SessionRef>{SessionRef(_monday, 1)},
        now: _at(3, 10),
        contact: false,
      );
      expect(again.newMedals, isEmpty);
      expect(again.state.ledger.length, first.state.ledger.length);
      expect(
        again.state.ledger
            .firstWhere((LedgerEntry e) => e.ref == SessionRef(_monday, 1))
            .snapshot,
        isNull,
      );
    });
  });

  test('stats go flat, in the keys coach_talk.js accepts', () {
    final CoachStats stats = coachStats(
      state: const CoachState(),
      logs: const <LogFact>[],
      now: _at(1, 9),
    );
    final Map<String, Object?> json = coachStatsJson(stats);
    const Set<String> allowed = <String>{
      'points',
      'level',
      'changeThisWeek',
      'streak',
      'longestStreak',
      'sessionsThisWeek',
      'sessionsLastWeek',
      'minutesThisWeek',
      'minutesLastWeek',
      'doneShare4Weeks',
      'owed',
      'moves14Days',
      'medals14Days',
      'nextMedals',
    };
    expect(allowed.containsAll(json.keys), isTrue);
    expect(json.containsKey('doneShare4Weeks'), isFalse);
    expect(json['level'], 'Unproven');
    for (final Object? m in json['nextMedals']! as List<Object?>) {
      expect((m! as Map<String, Object?>).keys.toSet(), <String>{
        'id',
        'title',
        'progress',
      });
    }
  });

  test(
    'a packet is the request a turn sends, built with no call and no write',
    () async {
      final _Store store = _Store(
        CoachState(runsPlan: true, takenOverAt: _monday),
      );
      final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
      final ProviderContainer c = _openContainer(
        store,
        sent,
        const <SessionLog>[],
      );
      addTearDown(c.dispose);
      c.listen(userProvider, (_, _) {});
      await c.read(userProvider.future);
      final CoachState before = store.state;

      final CoachPacket packet = await withClock(
        Clock.fixed(_at(2, 9)),
        () => c.read(coachTalkProvider).packet(),
      );
      expect(packet.request, isNotNull);
      // This harness has no household behind it.
      expect(packet.unloaded, <String>['household']);
      expect(sent, isEmpty);
      expect(store.messages, isEmpty);
      expect(identical(store.state, before), isTrue);

      await withClock(
        Clock.fixed(_at(2, 9)),
        () => c
            .read(coachTalkProvider)
            .turn(
              const TurnAsk(triggers: <CoachTrigger>[CoachTrigger.message]),
            ),
      );
      expect(sent.single, packet.request);
    },
  );

  test(
    'a packet waits for the coach state when nothing is listening to it',
    () async {
      final _Store store = _Store(
        CoachState(runsPlan: true, takenOverAt: _monday),
      );
      final ProviderContainer c = _openContainer(
        store,
        <Map<String, Object?>>[],
        const <SessionLog>[],
        streamed: true,
      );
      addTearDown(c.dispose);
      c.listen(userProvider, (_, _) {});
      await c.read(userProvider.future);

      final CoachPacket packet = await withClock(
        Clock.fixed(_at(2, 9)),
        () => c.read(coachTalkProvider).packet(),
      );
      expect(packet.unloaded, isNot(contains('coach state')));
      expect(
        (packet.request!['plan']! as Map<String, Object?>)['runsPlan'],
        isTrue,
      );
    },
  );

  test(
    'an open writes the record, announces medals and runs one turn',
    () async {
      final _Store store = _Store(
        CoachState(runsPlan: true, takenOverAt: _monday),
      );
      final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
      final List<SessionLog> logs = <SessionLog>[
        SessionLog(
          id: 'l',
          sessionKey: 'k',
          plannedFor: _monday,
          outcome: SessionOutcome.done,
          loggedAt: _at(0, 19),
          ref: '${SessionRef(_monday, 1)}',
          effort: 13,
        ),
      ];
      final ProviderContainer c = _openContainer(store, sent, logs);
      addTearDown(c.dispose);
      c.listen(userProvider, (_, _) {});
      await c.read(userProvider.future);
      await withClock(Clock.fixed(_at(2, 9)), () async {
        await c.read(proactiveCoachProvider.notifier).open();
      });

      expect(store.state.closedThrough, addDays(_monday, 1));
      expect(store.state.lastContactAt, _at(2, 9));
      expect(
        store.state.medals.map((MedalAward m) => m.id),
        contains('first-session'),
      );
      expect(
        store.messages.where((CoachMessage m) => m.role == MessageRole.event),
        isNotEmpty,
      );
      expect(c.read(awardQueueProvider), isNotEmpty);

      expect(sent, hasLength(1));
      expect(sent.single['triggers'], contains('afterSession'));
      expect(sent.single['stats'], isA<Map<String, Object?>>());
      expect(
        (sent.single['ledger']! as List<Object?>).cast<Map<String, Object?>>(),
        contains(
          allOf(
            containsPair('ref', '${SessionRef(_monday, 1)}'),
            containsPair('status', 'kept'),
          ),
        ),
      );
      final CoachMessage reply = store.messages.lastWhere(
        (CoachMessage m) => m.role == MessageRole.coach,
      );
      expect(sent.single['triggers'], <String>['weekStart', 'afterSession']);
      expect(reply.trigger, CoachTrigger.weekStart);
      expect(c.read(proactiveCoachProvider).failure, isNull);
    },
  );

  test(
    'an open while the debrief waits to ask closes the days, no turn',
    () async {
      final _Store store = _Store(
        CoachState(runsPlan: true, takenOverAt: _monday),
      );
      final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
      final List<SessionLog> logs = <SessionLog>[
        SessionLog(
          id: 'l',
          sessionKey: 'k',
          plannedFor: _monday,
          outcome: SessionOutcome.done,
          loggedAt: _at(0, 19),
          ref: '${SessionRef(_monday, 1)}',
          effort: 13,
        ),
      ];
      final ProviderContainer c = _openContainer(
        store,
        sent,
        logs,
        extra: <Override>[debriefAsksProvider.overrideWith(_AskRunning.new)],
      );
      addTearDown(c.dispose);
      c.listen(userProvider, (_, _) {});
      await c.read(userProvider.future);
      await withClock(Clock.fixed(_at(2, 9)), () async {
        await c.read(proactiveCoachProvider.notifier).open();
      });
      expect(store.state.closedThrough, addDays(_monday, 1));
      expect(sent, isEmpty);
    },
  );
}

ProviderContainer _openContainer(
  _Store store,
  List<Map<String, Object?>> sent,
  List<SessionLog> logs, {
  List<Override> extra = const <Override>[],
  // The coach state and chat come from the store's streams, as in the app.
  bool streamed = false,
}) {
  return ProviderContainer(
    overrides: <Override>[
      userProvider.overrideWith(
        (ref) => Stream<User?>.value(FakeUser('someone')),
      ),
      coachStoreProvider.overrideWithValue(store),
      if (!streamed) ...<Override>[
        coachStateProvider.overrideWithValue(
          AsyncData<CoachState?>(store.state),
        ),
        coachMessagesProvider.overrideWithValue(
          const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
        ),
      ],
      trainingProfileProvider.overrideWithValue(
        AsyncData<TrainingProfile?>(_profile),
      ),
      sessionLogsProvider.overrideWithValue(AsyncData<List<SessionLog>>(logs)),
      everySessionLogProvider.overrideWithValue(
        AsyncData<List<SessionLog>>(logs),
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
            'message': 'Good. Again Wednesday.',
            'actions': <Object?>[],
          },
        };
      }),
      ...extra,
    ],
  );
}

class _NoDistance implements WorkoutDistanceSource {
  @override
  Future<double?> workoutKm(DateTime since) async => null;
}

class _Store implements CoachStore {
  _Store(this.state);

  CoachState state;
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

class _AskRunning extends DebriefAsks {
  @override
  Map<String, DebriefAsk> build() => const <String, DebriefAsk>{
    'l': DebriefAsk(running: true),
  };
}
