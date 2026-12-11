import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_notices.dart';

TrainingProfile _profile({bool notify = true, int at = 18 * 60 + 30}) =>
    TrainingProfile(
      weekSetAt: DateTime(2026, 11, 1),
      startedOn: DateTime(2026, 11, 2),
      birthYear: 1990,
      trainAtMinute: at,
      notify: notify,
    );

ScheduledSession _session(
  DateTime at, {
  String key = 'n-w03-easy',
  SessionKind kind = SessionKind.easy,
}) => ScheduledSession(
  plan: SessionPlan(key: key, kind: kind, title: 'Easy 30', minutes: 30),
  at: at,
);

SessionLog _log(
  String id,
  DateTime day, {
  String key = 'n-w03-easy',
  SessionOutcome outcome = SessionOutcome.done,
  DateTime? loggedAt,
  Felt? feltNextDay,
}) => SessionLog(
  id: id,
  sessionKey: key,
  plannedFor: day,
  outcome: outcome,
  loggedAt: loggedAt,
  feltNextDay: feltNextDay,
);

void main() {
  final DateTime now = DateTime(2026, 12, 8, 12);

  test('nothing before setup or with notifications off', () {
    final List<ScheduledSession> upcoming = <ScheduledSession>[
      _session(DateTime(2026, 12, 9)),
    ];
    final List<SessionLog> logs = <SessionLog>[
      _log('a', DateTime(2026, 12, 8)),
    ];
    expect(
      trainNotices(profile: null, upcoming: upcoming, logs: logs, now: now),
      isEmpty,
    );
    expect(
      trainNotices(
        profile: _profile(notify: false),
        upcoming: upcoming,
        logs: logs,
        now: now,
      ),
      isEmpty,
    );
  });

  test('main sessions only, at the profile time, future, unlogged, at most '
      'seven in the Train slots', () {
    final List<ScheduledSession> upcoming = <ScheduledSession>[
      // Already past its time today.
      _session(DateTime(2026, 12, 8, 9), key: 'early'),
      _session(
        DateTime(2026, 12, 8, 18),
        key: 'snack',
        kind: SessionKind.snack,
      ),
      // Logged already, though still planned.
      _session(DateTime(2026, 12, 9, 18), key: 'done'),
      for (int d = 10; d < 20; d++) _session(DateTime(2026, 12, d, 7)),
    ];
    final List<TrainNotice> notices = trainNotices(
      profile: _profile(at: 8 * 60 + 15),
      upcoming: upcoming,
      logs: <SessionLog>[
        _log(
          'x',
          DateTime(2026, 12, 9),
          key: 'done',
          outcome: SessionOutcome.skipped,
        ),
      ],
      now: now,
    );
    expect(notices.map((TrainNotice n) => n.id), <int>[
      for (int i = 0; i < trainSessionsAhead; i++) trainNoticeBase + i,
    ]);
    expect(notices.first.at, DateTime(2026, 12, 10, 8, 15));
    expect(notices.last.at, DateTime(2026, 12, 16, 8, 15));
    expect(notices.first.payload, trainSessionPayload('2026-12-10_n-w03-easy'));
    expect(
      notices.every((TrainNotice n) => n.id < trainNoticeBase + 100),
      true,
    );
  });

  test('the wall-clock time holds across a DST change', () {
    // Europe and North America both change within this span.
    final List<TrainNotice> notices = trainNotices(
      profile: _profile(at: 18 * 60),
      upcoming: <ScheduledSession>[
        _session(DateTime(2027, 3, 27)),
        _session(DateTime(2027, 3, 29)),
      ],
      logs: const <SessionLog>[],
      now: DateTime(2027, 3, 26),
    );
    for (final TrainNotice n in notices) {
      expect((n.at.hour, n.at.minute), (18, 0));
    }
  });

  group('next-morning check', () {
    test('09:00 after the newest done session without one', () {
      final List<TrainNotice> notices = trainNotices(
        profile: _profile(),
        upcoming: const <ScheduledSession>[],
        logs: <SessionLog>[
          _log('today', DateTime(2026, 12, 8), loggedAt: now),
          _log('older', DateTime(2026, 12, 7)),
        ],
        now: now,
      );
      expect(notices, hasLength(1));
      expect(notices.single.id, trainCheckNoticeId);
      expect(notices.single.at, DateTime(2026, 12, 9, 9));
      expect(notices.single.payload, trainCheckPayload('today'));
    });

    test('none once answered, for a skip, or when the morning has passed', () {
      for (final SessionLog log in <SessionLog>[
        _log('felt', DateTime(2026, 12, 8), feltNextDay: Felt.fine),
        _log('skip', DateTime(2026, 12, 8), outcome: SessionOutcome.skipped),
        _log('late', DateTime(2026, 12, 7)),
      ]) {
        expect(
          trainNotices(
            profile: _profile(),
            upcoming: const <ScheduledSession>[],
            logs: <SessionLog>[log],
            now: now,
          ),
          isEmpty,
          reason: log.id,
        );
      }
    });
  });

  test('a check payload is never read as a session, and routes to Train', () {
    final String check = trainCheckPayload('log1');
    final String session = trainSessionPayload('2026-12-08_n-w03-int');
    expect(trainSessionOfPayload(check), isNull);
    expect(trainCheckOfPayload(check), 'log1');
    expect(trainCheckOfPayload(session), isNull);
    expect(trainSessionOfPayload(session), '2026-12-08_n-w03-int');
    expect(trainSessionOfPayload('train:'), isNull);

    expect(
      nudgeTapFor(null, payload: check),
      const NudgeTap(NudgeAction.trainCheck, trainCheckLogID: 'log1'),
    );
    expect(nudgeActionFor(null, payload: session), NudgeAction.train);
    expect(nudgeActionFor('log', payload: session), NudgeAction.train);
  });

  test('answers due again are told once: the 8-week day, or the training '
      'time after the coach marks some, never naming one', () {
    final DateTime finished = DateTime(2026, 10, 1, 9);
    IntakeAnswer given(DateTime at) => IntakeAnswer(at: at, number: 9);
    CoachState coach({Map<String, DateTime> stale = const {}}) => CoachState(
      intake: IntakeState(
        answers: <String, IntakeAnswer>{'push.overall': given(finished)},
        finishedAt: finished,
        stale: stale,
      ),
    );
    TrainNotice? at(DateTime now, CoachState c) =>
        reaskNotice(profile: _profile(), coach: c, now: now);

    final TrainNotice due = at(DateTime(2026, 11, 1), coach())!;
    expect(due.at, DateTime(2026, 11, 26, 18, 30));
    expect(due.payload, trainReaskPayload);
    expect(due.body, TrainCopy.reaskBody);
    expect(nudgeTapFor(null, payload: due.payload)!.reask, isTrue);
    expect(isTrainPayload(due.payload), isTrue);
    // Past it, it has been told: nothing is scheduled again.
    expect(at(DateTime(2026, 11, 26, 19), coach()), isNull);

    final CoachState marked = coach(
      stale: <String, DateTime>{'push.overall': DateTime(2026, 11, 27, 18)},
    );
    expect(
      at(DateTime(2026, 11, 27, 18), marked)!.at,
      DateTime(2026, 11, 28, 18, 30),
    );
    final CoachState morning = coach(
      stale: <String, DateTime>{'push.overall': DateTime(2026, 11, 27, 9)},
    );
    expect(
      at(DateTime(2026, 11, 27, 9), morning)!.at,
      DateTime(2026, 11, 27, 18, 30),
    );
    // Answered since the mark, nothing is due.
    final CoachState answered = CoachState(
      intake: IntakeState(
        answers: <String, IntakeAnswer>{
          'push.overall': given(DateTime(2026, 11, 27, 10)),
        },
        finishedAt: finished,
        reaskedAt: DateTime(2026, 11, 27, 10),
        stale: <String, DateTime>{'push.overall': DateTime(2026, 11, 27, 9)},
      ),
    );
    expect(answered.intake.staleIds, isEmpty);
    expect(at(DateTime(2026, 11, 27, 11), answered)!.at.month, 1);
  });
}
