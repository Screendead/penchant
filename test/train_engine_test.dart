// The Train engine's safety and progression rules (docs/fitness/evidence.md
// §1, §3.3, §5.2): what the screen cannot show at a glance.

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/train/gate.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart';

// A Monday.
final DateTime monday = DateTime(2026, 1, 5);

DateTime day(int offset) => addDays(monday, offset);

TrainingProfile profileOf({
  GateOutcome gate = GateOutcome.normal,
  DateTime? screenedAt,
  DateTime? startedOn,
  Set<int> weekdays = const <int>{1, 3, 5},
  int? pacingFromMinutes,
}) => TrainingProfile(
  gate: gate,
  pacingFromMinutes: pacingFromMinutes,
  screenedAt: screenedAt ?? DateTime(2025, 12, 1, 8),
  startedOn: startedOn ?? DateTime(2025, 12, 1),
  birthYear: 1996,
  weekdays: weekdays,
);

SessionLog logOf(
  String key,
  DateTime on, {
  SessionOutcome outcome = SessionOutcome.done,
  Felt? after = Felt.good,
  Felt? next = Felt.good,
}) => SessionLog(
  id: '$key@$on',
  sessionKey: key,
  plannedFor: startOfDay(on),
  outcome: outcome,
  loggedAt: DateTime(on.year, on.month, on.day, 18),
  feltAfter: after,
  feltNextDay: next,
);

/// A skipped session whose key puts the replay at [week] from [on].
SessionLog anchor(int week, DateTime on) => logOf(
  'n-w${week.toString().padLeft(2, '0')}-easy-1',
  on,
  outcome: SessionOutcome.skipped,
  after: null,
  next: null,
);

TrainState stateAt(
  DateTime now,
  List<SessionLog> logs, {
  TrainingProfile? profile,
}) => trainState(profile: profile ?? profileOf(), logs: logs, now: now);

Map<String, Object> cleanAnswers() => <String, Object>{
  for (final GateQuestion q in gateQuestions)
    q.id: q.kind == GateAnswerKind.yesNo ? false : (frequency: 0, severity: 0),
};

void main() {
  group('gate', () {
    test('clean answers start the normal programme now', () {
      final GateResult r = gateOutcome(cleanAnswers());
      expect(r.outcome, GateOutcome.normal);
      expect(r.waitDays, 0);
    });

    test('no answers at all send a doctor first', () {
      expect(gateOutcome(<String, Object>{}).outcome, GateOutcome.seeDoctor);
    });

    for (final GateQuestion q in gateQuestions.where(
      (GateQuestion q) => q.id.startsWith('A'),
    )) {
      test('${q.id} yes, missing or malformed sends a doctor first', () {
        for (final Object? answer in <Object?>[true, null, 'no']) {
          final Map<String, Object> a = cleanAnswers()..remove(q.id);
          if (answer != null) a[q.id] = answer;
          expect(gateOutcome(a).outcome, GateOutcome.seeDoctor);
        }
      });
    }

    test('section A wins over a positive PEM screen', () {
      final Map<String, Object> a = cleanAnswers()
        ..['A3'] = true
        ..['B1'] = (frequency: 4, severity: 4);
      expect(gateOutcome(a).outcome, GateOutcome.seeDoctor);
    });

    test('a PEM item at frequency and severity of at least 2 paces', () {
      for (final ({int frequency, int severity}) answer
          in <({int frequency, int severity})>[
            (frequency: 2, severity: 2),
            (frequency: 4, severity: 4),
            (frequency: 2, severity: 3),
          ]) {
        for (final String id in <String>['B1', 'B2', 'B3', 'B4', 'B5']) {
          final Map<String, Object> a = cleanAnswers()..[id] = answer;
          expect(gateOutcome(a).outcome, GateOutcome.pacing, reason: id);
        }
      }
    });

    test('a PEM item below 2 on either scale does not pace', () {
      for (final ({int frequency, int severity}) answer
          in <({int frequency, int severity})>[
            (frequency: 4, severity: 1),
            (frequency: 1, severity: 4),
          ]) {
        final Map<String, Object> a = cleanAnswers()..['B2'] = answer;
        expect(gateOutcome(a).outcome, GateOutcome.normal);
      }
    });

    test('a missing, malformed or out-of-range PEM item paces', () {
      for (final Object? answer in <Object?>[
        null,
        true,
        (frequency: 5, severity: 0),
        (frequency: 0, severity: -1),
      ]) {
        final Map<String, Object> a = cleanAnswers()..remove('B4');
        if (answer != null) a['B4'] = answer;
        expect(gateOutcome(a).outcome, GateOutcome.pacing);
      }
    });

    group('follow-ups to a scored PEM item', () {
      Map<String, Object> scored({
        Object? lasts = 1,
        Object? starts = 1,
        Object? walked = true,
      }) => <String, Object>{
        ...cleanAnswers(),
        'B4': (frequency: 3, severity: 2),
        gateWorseFor.id: ?lasts,
        gateWorseFrom.id: ?starts,
        gateWalkedWell.id: ?walked,
      };

      test('short-lived, prompt and a brisk half hour managed: normal', () {
        for (final int lasts in <int>[0, 1, 2, 3, 4]) {
          final GateResult r = gateOutcome(scored(lasts: lasts));
          expect(r.outcome, GateOutcome.normal, reason: '$lasts');
          expect(r.reasons, hasLength(2));
        }
      });

      test('14 hours or more, a late start or no brisk half hour paces', () {
        for (final Map<String, Object> a in <Map<String, Object>>[
          scored(lasts: 5),
          scored(lasts: 6),
          scored(starts: 3),
          scored(walked: false),
        ]) {
          expect(gateOutcome(a).outcome, GateOutcome.pacing);
        }
      });

      test('a missing or malformed follow-up paces', () {
        for (final Map<String, Object> a in <Map<String, Object>>[
          scored(lasts: null),
          scored(starts: null),
          scored(walked: null),
          scored(lasts: 7),
          scored(starts: -1),
          scored(lasts: 'short'),
        ]) {
          expect(gateOutcome(a).outcome, GateOutcome.pacing);
        }
      });

      test("pacing's walk comes from its question", () {
        final Map<String, Object> a = scored(walked: false);
        expect(gateOutcome(a).pacingMinutes, isNull);
        for (int i = 0; i < gatePacingFromMinutes.length; i++) {
          a[gatePacingFrom.id] = i;
          expect(gateOutcome(a).pacingMinutes, gatePacingFromMinutes[i]);
        }
        a[gatePacingFrom.id] = 99;
        expect(gateOutcome(a).pacingMinutes, isNull);
      });

      test('recent symptoms still wait 7 days', () {
        final GateResult r = gateOutcome(scored()..['C1'] = true);
        expect(r.outcome, GateOutcome.normal);
        expect(r.waitDays, 7);
      });
    });

    group('questions asked', () {
      List<String> ids(Map<String, Object> a, {bool cleared = false}) =>
          <String>[
            for (final GateQuestion q in gateQuestionsFor(a, cleared: cleared))
              q.id,
          ];

      test('a clean screen asks no follow-ups', () {
        expect(ids(cleanAnswers()), <String>[
          for (final GateQuestion q in gateQuestions) q.id,
        ]);
        expect(ids(<String, Object>{}), ids(cleanAnswers()));
      });

      test('a scored item adds the follow-ups before section C', () {
        final List<String> asked = ids(
          cleanAnswers()..['B2'] = (frequency: 2, severity: 2),
        );
        expect(asked.sublist(asked.indexOf('B5') + 1), <String>[
          'B9',
          'B10',
          'B11',
          'C1',
        ]);
      });

      test('the walk question comes last, once complete answers pace', () {
        final Map<String, Object> a = cleanAnswers()
          ..['B2'] = (frequency: 2, severity: 2)
          ..['B9'] = 6
          ..['B10'] = 1;
        expect(ids(a), isNot(contains('P1')));
        a['B11'] = false;
        expect(ids(a).last, 'P1');
        a['B9'] = 1;
        a['B11'] = true;
        expect(ids(a), isNot(contains('P1')));
      });

      test('a clearance replaces section A', () {
        final List<String> asked = ids(<String, Object>{}, cleared: true);
        expect(asked.first, gateDoctorClearance.id);
        expect(asked.where((String id) => id.startsWith('A')), isEmpty);
      });
    });

    test('pacing wins over recent symptoms', () {
      final Map<String, Object> a = cleanAnswers()
        ..['B1'] = (frequency: 2, severity: 2)
        ..['C1'] = true;
      expect(gateOutcome(a).outcome, GateOutcome.pacing);
    });

    test('recent symptoms, or no answer about them, wait 7 days', () {
      for (final Object? answer in <Object?>[true, null]) {
        final Map<String, Object> a = cleanAnswers()..remove('C1');
        if (answer != null) a['C1'] = answer;
        final GateResult r = gateOutcome(a);
        expect(r.outcome, GateOutcome.normal);
        expect(r.waitDays, 7);
      }
    });

    test("a doctor's clearance skips section A only", () {
      final Map<String, Object> cleared = <String, Object>{
        gateDoctorClearance.id: true,
        'B1': (frequency: 0, severity: 0),
        'B2': (frequency: 0, severity: 0),
        'B3': (frequency: 0, severity: 0),
        'B4': (frequency: 0, severity: 0),
        'B5': (frequency: 0, severity: 0),
        'C1': false,
      };
      expect(gateOutcome(cleared).outcome, GateOutcome.normal);
      expect(
        gateOutcome(<String, Object>{gateDoctorClearance.id: true}).outcome,
        GateOutcome.pacing,
      );
      expect(
        gateOutcome(<String, Object>{
          ...cleared,
          gateDoctorClearance.id: false,
        }).outcome,
        GateOutcome.seeDoctor,
      );
    });
  });

  group('check-ins', () {
    test('each answer maps to its verdict, the worst winning', () {
      CheckInVerdict v(Felt? after, Felt? next) =>
          checkInVerdict(logOf('k', monday, after: after, next: next));
      expect(v(Felt.good, Felt.fine), CheckInVerdict.carryOn);
      expect(v(null, null), CheckInVerdict.carryOn);
      expect(v(Felt.drained, Felt.good), CheckInVerdict.dropBack);
      expect(v(Felt.good, Felt.drained), CheckInVerdict.dropBack);
      expect(v(Felt.drained, Felt.worse), CheckInVerdict.toPacing);
      expect(v(Felt.worse, Felt.good), CheckInVerdict.stopSeeDoctor);
      expect(v(Felt.worse, Felt.worse), CheckInVerdict.stopSeeDoctor);
    });

    test('a warning sign always stops; feeling worse alone drops back', () {
      for (final Felt chosen in Felt.values) {
        expect(feltAfterWith(chosen, warningSigns: true), Felt.worse);
      }
      expect(feltAfterWith(Felt.worse, warningSigns: false), Felt.drained);
      expect(feltAfterWith(Felt.fine, warningSigns: false), Felt.fine);
    });

    test('the next-day check is due 12 to 48 hours after a session', () {
      final SessionLog done = logOf('k', monday, next: null);
      final DateTime at = done.loggedAt!;
      expect(awaitingNextDayCheck(<SessionLog>[done], at), isNull);
      expect(
        awaitingNextDayCheck(<SessionLog>[
          done,
        ], at.add(const Duration(hours: 15))),
        done,
      );
      expect(
        awaitingNextDayCheck(<SessionLog>[
          done,
        ], at.add(const Duration(hours: 49))),
        isNull,
      );
      final SessionLog skipped = logOf(
        'k',
        monday,
        outcome: SessionOutcome.skipped,
        next: null,
      );
      expect(
        awaitingNextDayCheck(<SessionLog>[
          skipped,
        ], at.add(const Duration(hours: 15))),
        isNull,
      );
    });
  });

  group('week', () {
    final TrainingProfile fresh = profileOf(
      screenedAt: DateTime(2026, 1, 5, 8),
      startedOn: monday,
    );
    List<SessionLog> weekOne({Felt? lastNext = Felt.good, int done = 7}) =>
        <SessionLog>[
          for (int i = 0; i < 7; i++)
            logOf(
              'n-w01-mob-${i + 1}',
              day(i),
              outcome: i < done ? SessionOutcome.done : SessionOutcome.skipped,
              next: i == 6 ? lastNext : Felt.good,
            ),
        ];

    test('never advances on the calendar alone', () {
      expect(stateAt(day(60), const <SessionLog>[], profile: fresh).week, 1);
    });

    test('a clean week advances', () {
      expect(stateAt(day(7), weekOne(), profile: fresh).week, 2);
    });

    test('fewer than 80 % of sessions done holds', () {
      expect(stateAt(day(7), weekOne(done: 5), profile: fresh).week, 1);
    });

    test('an unanswered next-day check holds until answered', () {
      expect(stateAt(day(7), weekOne(lastNext: null), profile: fresh).week, 1);
    });

    test('readiness downgrades on more than 2 days hold', () {
      List<SessionLog> week(int downgraded) => <SessionLog>[
        for (int i = 0; i < 5; i++)
          logOf(
            'n-w05-${i < 3 ? 'easy-${i + 1}' : 'str-${'ab'[i - 3]}'}'
            '${i < downgraded ? '~easy' : ''}',
            day(i),
          ),
      ];
      expect(stateAt(day(7), week(2)).week, 6);
      expect(stateAt(day(7), week(3)).week, 5);
    });

    test('a bad check-in drops back a week, never below week 1', () {
      final List<SessionLog> logs = <SessionLog>[
        anchor(5, monday),
        logOf('n-w05-str-a', day(2), next: Felt.drained),
      ];
      expect(stateAt(day(1), logs).week, 5);
      expect(stateAt(day(3), logs).week, 4);
      expect(
        stateAt(day(3), <SessionLog>[
          anchor(1, monday),
          logOf('n-w01-mob-1', day(2), after: Felt.drained),
        ]).week,
        1,
      );
    });

    test('a bad check-in ends the day: no more sessions today', () {
      final TrainingProfile p = profileOf(
        weekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      );
      for (final List<SessionLog> bad in <List<SessionLog>>[
        <SessionLog>[logOf('n-w05-easy-1', monday, after: Felt.drained)],
        <SessionLog>[
          logOf('n-w05-str-a', day(-3), after: Felt.drained),
          logOf('n-w04-cont-1', monday, after: Felt.drained),
        ],
      ]) {
        final List<ScheduledSession> next = upcoming(
          profile: p,
          logs: <SessionLog>[anchor(5, day(-6)), ...bad],
          readiness: const Readiness.unknown(),
          now: monday,
        );
        expect(next, isNotEmpty);
        expect(
          next.where((ScheduledSession s) => isSameDay(s.at, monday)),
          isEmpty,
        );
      }
    });

    test('one next-day answer covers every session of that day', () {
      final List<SessionLog> logs = <SessionLog>[
        for (int i = 0; i < 5; i++)
          logOf(
            'n-w05-${i < 3 ? 'easy-${i + 1}' : 'str-${'ab'[i - 3]}'}',
            day(i < 3 ? i * 2 : (i - 3) * 2),
            next: i < 3 ? Felt.good : null,
          ),
      ];
      expect(stateAt(day(7), logs).week, 6);
      expect(awaitingNextDayCheck(logs, DateTime(2026, 1, 6, 9)), isNull);
    });

    test('a drop-back from a lighter week repeats it', () {
      final TrainState s = stateAt(day(3), <SessionLog>[
        anchor(8, monday),
        logOf('n-w08-easy-2', day(2), next: Felt.drained),
      ]);
      expect(s.week, 8);
      expect(s.lighterWeek, isTrue);
    });

    test('a second drop-back within 21 days moves to pacing', () {
      final List<SessionLog> logs = <SessionLog>[
        anchor(5, monday),
        logOf('n-w05-str-a', day(2), next: Felt.drained),
        logOf('n-w04-cont-1', day(7), after: Felt.drained),
      ];
      final TrainState s = stateAt(day(8), logs);
      expect(s.track, Track.pacing);
      expect(s.week, 1);
      expect(s.note, isNotNull);
      final List<ScheduledSession> next = upcoming(
        profile: profileOf(),
        logs: logs,
        readiness: const Readiness.unknown(),
        now: day(8),
      );
      expect(next, hasLength(7));
      expect(
        next.every((ScheduledSession s) => s.plan.key.startsWith('p-')),
        isTrue,
      );
    });

    test('drop-backs more than 21 days apart only drop back', () {
      final TrainState s = stateAt(day(40), <SessionLog>[
        anchor(5, monday),
        logOf('n-w05-str-a', day(2), next: Felt.drained),
        logOf('n-w04-cont-1', day(30), next: Felt.drained),
      ]);
      expect(s.track, Track.normal);
      expect(s.week, 3);
    });

    test('a flare the day after moves to pacing at once', () {
      final TrainState s = stateAt(day(2), <SessionLog>[
        anchor(9, monday),
        logOf('n-w09-int', day(1), next: Felt.worse),
      ]);
      expect(s.track, Track.pacing);
      expect(s.paused, isFalse);
    });

    test('a warning sign pauses everything until the gate is retaken', () {
      final List<SessionLog> logs = <SessionLog>[
        anchor(9, monday),
        logOf('n-w09-int', day(1), after: Felt.worse),
      ];
      final TrainState stopped = stateAt(day(1), logs);
      expect(stopped.paused, isTrue);
      expect(stopped.pausedWhy, isNotNull);
      expect(
        upcoming(
          profile: profileOf(),
          logs: logs,
          readiness: const Readiness.unknown(),
          now: day(1),
        ),
        isEmpty,
      );
      final TrainState retaken = stateAt(
        day(20),
        logs,
        profile: profileOf(screenedAt: day(19).add(const Duration(hours: 9))),
      );
      expect(retaken.paused, isFalse);
      expect(retaken.track, Track.normal);
      expect(retaken.week, 1);
    });

    test('see a doctor first serves nothing', () {
      final TrainingProfile p = profileOf(gate: GateOutcome.seeDoctor);
      expect(stateAt(day(3), const <SessionLog>[], profile: p).paused, isTrue);
      expect(
        upcoming(
          profile: p,
          logs: const <SessionLog>[],
          readiness: const Readiness.unknown(),
          now: day(3),
        ),
        isEmpty,
      );
    });

    test('nothing is served before the start day', () {
      final TrainingProfile p = profileOf(
        screenedAt: monday,
        startedOn: day(4),
      );
      expect(stateAt(monday, const <SessionLog>[], profile: p).paused, isTrue);
      final List<ScheduledSession> next = upcoming(
        profile: p,
        logs: const <SessionLog>[],
        readiness: const Readiness.unknown(),
        now: monday,
      );
      expect(next, isNotEmpty);
      expect(
        next.every((ScheduledSession s) => !s.at.isBefore(day(4))),
        isTrue,
      );
    });
  });

  group('pacing', () {
    final TrainingProfile pacing = profileOf(
      gate: GateOutcome.pacing,
      screenedAt: DateTime(2026, 1, 5, 8),
      startedOn: monday,
    );
    List<SessionLog> cleanWeek(
      int level,
      int from, {
      Felt? lastNext,
    }) => <SessionLog>[
      for (int i = 0; i < 7; i++)
        logOf('p-l$level', day(from + i), next: i == 6 ? lastNext : Felt.good),
    ];

    test('grows a level only after a week of clean next-day checks', () {
      expect(stateAt(day(7), const <SessionLog>[], profile: pacing).week, 1);
      expect(
        stateAt(
          day(7),
          cleanWeek(1, 0, lastNext: Felt.good),
          profile: pacing,
        ).week,
        2,
      );
      expect(
        stateAt(day(7), cleanWeek(1, 0, lastNext: null), profile: pacing).week,
        1,
      );
    });

    test('starts at the walk he manages and grows at most three steps', () {
      final TrainingProfile from30 = profileOf(
        gate: GateOutcome.pacing,
        screenedAt: DateTime(2026, 1, 5, 8),
        startedOn: monday,
        pacingFromMinutes: 30,
      );
      final TrainState start = stateAt(
        day(0),
        const <SessionLog>[],
        profile: from30,
      );
      expect(start.week, pacingStartLevel(30));
      expect(pacingSession(start.week).minutes, 30);
      List<SessionLog> logs = <SessionLog>[];
      for (int w = 0; w < 6; w++) {
        final int level = stateAt(day(7 * w), logs, profile: from30).week;
        logs = <SessionLog>[
          ...logs,
          ...cleanWeek(level, 7 * w, lastNext: Felt.good),
        ];
      }
      expect(
        stateAt(day(42), logs, profile: from30).week,
        pacingTopLevel(pacingStartLevel(30)),
      );
      expect(pacingSession(pacingLevels).minutes, 60);
    });

    test("a check-in's move to pacing grows from 5 to 20 minutes only", () {
      final TrainingProfile normal = profileOf(
        screenedAt: DateTime(2026, 1, 5, 8),
        startedOn: monday,
        pacingFromMinutes: 60,
      );
      List<SessionLog> logs = <SessionLog>[
        logOf('n-w01-mob-1', day(0), next: Felt.worse),
      ];
      expect(stateAt(day(1), logs, profile: normal).track, Track.pacing);
      expect(stateAt(day(1), logs, profile: normal).week, 1);
      for (int w = 0; w < 7; w++) {
        final int from = 1 + 7 * w;
        final int level = stateAt(day(from), logs, profile: normal).week;
        logs = <SessionLog>[
          ...logs,
          ...cleanWeek(level, from, lastNext: Felt.good),
        ];
      }
      expect(stateAt(day(50), logs, profile: normal).week, 4);
    });

    test('with no walk given, starts at 5 minutes and stops at 20', () {
      expect(pacingSession(pacingStartLevel(null)).minutes, 5);
      expect(pacingSession(pacingTopLevel(pacingStartLevel(null))).minutes, 20);
      expect(pacingStartLevel(7), 1);
      expect(pacingSession(pacingStartLevel(45)).minutes, 45);
      expect(pacingSession(pacingStartLevel(600)).minutes, 60);
    });

    test('a bad day drops a level', () {
      final List<SessionLog> logs = <SessionLog>[
        ...cleanWeek(1, 0, lastNext: Felt.good),
        logOf('p-l2', day(7), next: Felt.drained),
      ];
      expect(stateAt(day(8), logs, profile: pacing).week, 1);
    });

    test('is daily, gentle and never intervals', () {
      final List<ScheduledSession> next = upcoming(
        profile: pacing,
        logs: const <SessionLog>[],
        readiness: const Readiness(ReadinessLevel.rest),
        now: monday,
      );
      expect(next, hasLength(7));
      for (final ScheduledSession s in next) {
        expect(s.plan.kind, SessionKind.walk);
        for (final Block b in <Block>[
          for (final BlockGroup g in s.plan.groups) ...g.blocks,
        ]) {
          expect(b.target.type, TargetType.rpe);
          expect(b.target.high, lessThanOrEqualTo(11));
        }
      }
    });
  });

  group('schedule', () {
    test('no two interval days in a row, none the day after legs', () {
      for (final Set<int> weekdays in <Set<int>>[
        <int>{1, 3, 5},
        <int>{1, 2, 3},
        <int>{6, 7},
        <int>{5},
        <int>{2, 4},
        <int>{1, 2, 3, 4, 5, 6, 7},
      ]) {
        for (int week = 3; week <= 20; week++) {
          final List<ScheduledSession> next = upcoming(
            profile: profileOf(weekdays: weekdays),
            logs: <SessionLog>[anchor(week, day(-1))],
            readiness: const Readiness.unknown(),
            now: monday,
          );
          expect(
            next.length,
            weekSessions(
              week,
              Track.normal,
              equipment: const <Equipment>{},
              cardio: CardioActivity.walking,
            ).length,
          );
          Set<int> daysOf(bool Function(SessionPlan) test) => <int>{
            for (final ScheduledSession s in next)
              if (test(s.plan)) s.at.weekday,
          };
          final Set<int> intervals = daysOf(
            (SessionPlan p) => p.kind == SessionKind.intervals,
          );
          final Set<int> legs = daysOf(
            (SessionPlan p) =>
                p.key.endsWith('str-a') || p.key.endsWith('str-c'),
          );
          for (final int d in intervals) {
            final int before = d == 1 ? 7 : d - 1;
            expect(
              intervals.contains(before),
              isFalse,
              reason: '$weekdays week $week',
            );
            expect(
              legs.contains(before),
              isFalse,
              reason: '$weekdays week $week',
            );
          }
        }
      }
    });

    test('readiness changes today only; logged sessions drop out', () {
      final List<SessionLog> logs = <SessionLog>[anchor(11, day(-1))];
      final TrainingProfile p = profileOf(
        weekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      );
      final List<ScheduledSession> next = upcoming(
        profile: p,
        logs: logs,
        readiness: const Readiness(ReadinessLevel.easy),
        now: monday,
      );
      bool today(ScheduledSession s) => isSameDay(s.at, monday);
      for (final ScheduledSession s in next) {
        if (today(s)) {
          expect(s.plan.kind, isNot(SessionKind.intervals));
          final SessionPlan? from = s.swappedFrom;
          if (from != null) expect(from.kind, SessionKind.intervals);
        } else {
          expect(s.swappedFrom, isNull);
        }
      }
      expect(
        next.any(
          (ScheduledSession s) =>
              !today(s) && s.plan.kind == SessionKind.intervals,
        ),
        isTrue,
      );
      final ScheduledSession first = next.first;
      final List<ScheduledSession> afterLog = upcoming(
        profile: p,
        logs: <SessionLog>[...logs, logOf(first.plan.key, monday)],
        readiness: const Readiness.unknown(),
        now: monday,
      );
      expect(
        afterLog.where(
          (ScheduledSession s) =>
              today(s) && s.plan.key == (first.swappedFrom ?? first.plan).key,
        ),
        isEmpty,
      );
    });
  });

  group('readiness', () {
    final DateTime today = day(20);
    List<({DateTime day, double sdnnMs})> hrvBaseline() =>
        <({DateTime day, double sdnnMs})>[
          for (int i = 1; i <= 10; i++)
            (day: addDays(today, -i), sdnnMs: i.isEven ? 50 : 60),
        ];
    List<({DateTime day, double bpm})> rhrBaseline() =>
        <({DateTime day, double bpm})>[
          for (int i = 1; i <= 10; i++)
            (day: addDays(today, -i), bpm: i.isEven ? 55 : 57),
        ];

    test('without 10 baseline days the heart terms never flag', () {
      final Readiness r = readinessFrom(
        RecoveryInputs(
          hrv: <({DateTime day, double sdnnMs})>[
            ...hrvBaseline().take(9),
            (day: today, sdnnMs: 10),
          ],
          restingHr: <({DateTime day, double bpm})>[
            ...rhrBaseline().take(9),
            (day: today, bpm: 90),
          ],
        ),
        today,
      );
      expect(r.level, ReadinessLevel.go);
    });

    test('each signal alone makes the day easy, with a reason', () {
      final List<RecoveryInputs> one = <RecoveryInputs>[
        RecoveryInputs(
          hrv: <({DateTime day, double sdnnMs})>[
            ...hrvBaseline(),
            (day: today, sdnnMs: 40),
          ],
        ),
        RecoveryInputs(
          restingHr: <({DateTime day, double bpm})>[
            ...rhrBaseline(),
            (day: today, bpm: 62),
          ],
        ),
        const RecoveryInputs(sleepHoursLastNight: 5.5),
        const RecoveryInputs(alcoholGramsLastEvening: 20, bodyKg: 65),
      ];
      for (final RecoveryInputs inputs in one) {
        final Readiness r = readinessFrom(inputs, today);
        expect(r.level, ReadinessLevel.easy);
        expect(r.reasons, hasLength(1));
      }
    });

    test('below the thresholds the day goes as planned', () {
      final Readiness r = readinessFrom(
        RecoveryInputs(
          hrv: <({DateTime day, double sdnnMs})>[
            ...hrvBaseline(),
            (day: today, sdnnMs: 55),
          ],
          restingHr: <({DateTime day, double bpm})>[
            ...rhrBaseline(),
            (day: today, bpm: 59),
          ],
          sleepHoursLastNight: 7,
          alcoholGramsLastEvening: 16,
          bodyKg: 65,
        ),
        today,
      );
      expect(r.level, ReadinessLevel.go);
    });

    test('HRV falling two days running flags', () {
      final Readiness r = readinessFrom(
        RecoveryInputs(
          hrv: <({DateTime day, double sdnnMs})>[
            for (int i = 3; i <= 12; i++)
              (day: addDays(today, -i), sdnnMs: i.isEven ? 50 : 60),
            (day: addDays(today, -2), sdnnMs: 59),
            (day: addDays(today, -1), sdnnMs: 57),
            (day: today, sdnnMs: 56),
          ],
        ),
        today,
      );
      expect(r.level, ReadinessLevel.easy);
    });

    test('two signals, or heavy drinking alone, make it a rest day', () {
      expect(
        readinessFrom(
          const RecoveryInputs(
            sleepHoursLastNight: 5,
            alcoholGramsLastEvening: 20,
            bodyKg: 65,
          ),
          today,
        ).level,
        ReadinessLevel.rest,
      );
      expect(
        readinessFrom(
          const RecoveryInputs(alcoholGramsLastEvening: 50, bodyKg: 65),
          today,
        ).level,
        ReadinessLevel.rest,
      );
    });

    test('never makes a session harder', () {
      final List<List<SessionPlan>> weeks = <List<SessionPlan>>[
        for (final Set<Equipment> kit in <Set<Equipment>>{
          const <Equipment>{},
          Equipment.values.toSet(),
        })
          for (int w = 1; w <= 20; w++)
            weekSessions(
              w,
              Track.normal,
              equipment: kit,
              cardio: CardioActivity.walking,
            ),
        for (int l = 1; l <= pacingLevels; l++)
          weekSessions(
            l,
            Track.pacing,
            equipment: const <Equipment>{},
            cardio: CardioActivity.walking,
          ),
        <SessionPlan>[snackSession(), stairSnackSession()],
      ];
      List<Block> blocks(SessionPlan p) => <Block>[
        ...p.warmup,
        for (final BlockGroup g in p.groups) ...g.blocks,
        ...p.cooldown,
      ];
      double peakHr(SessionPlan p) => blocks(p)
          .where((Block b) => b.target.type == TargetType.hrPctMax)
          .fold(
            0,
            (double m, Block b) => b.target.high > m ? b.target.high : m,
          );
      for (final List<SessionPlan> week in weeks) {
        for (final SessionPlan planned in week) {
          expect(
            applyReadiness(planned, const Readiness(ReadinessLevel.go)),
            same(planned),
          );
          for (final ReadinessLevel level in <ReadinessLevel>[
            ReadinessLevel.easy,
            ReadinessLevel.rest,
          ]) {
            final SessionPlan got = applyReadiness(planned, Readiness(level));
            final String why = '${planned.key} at ${level.name}';
            expect(
              got.minutes,
              lessThanOrEqualTo(planned.minutes),
              reason: why,
            );
            expect(
              peakHr(got),
              lessThanOrEqualTo(peakHr(planned)),
              reason: why,
            );
            expect(got.kind, isNot(SessionKind.intervals), reason: why);
            if (planned.kind == SessionKind.strength) {
              final List<Block> before = blocks(planned);
              final List<Block> after = blocks(got);
              for (int i = 0; i < before.length; i++) {
                expect(
                  after[i].sets ?? 0,
                  lessThanOrEqualTo(before[i].sets ?? 0),
                  reason: why,
                );
                expect(
                  after[i].target.low,
                  greaterThanOrEqualTo(before[i].target.low),
                  reason: why,
                );
              }
            }
            if (!identical(got, planned)) {
              expect(got.key, contains(readinessKeyMark), reason: why);
            }
          }
        }
      }
    });
  });
}

bool isSameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;
