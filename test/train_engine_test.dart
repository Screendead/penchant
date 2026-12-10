// The Train engine's progression rules (docs/fitness/evidence.md §3.3,
// §5.2): what the screen cannot show at a glance.

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart';

// A Monday.
final DateTime monday = DateTime(2026, 1, 5);

DateTime day(int offset) => addDays(monday, offset);

TrainingProfile profileOf({
  DateTime? weekSetAt,
  DateTime? startedOn,
  Set<int> weekdays = const <int>{1, 3, 5},
  int? startWeek = 1,
}) => TrainingProfile(
  weekSetAt: weekSetAt ?? DateTime(2025, 12, 1, 8),
  startedOn: startedOn ?? DateTime(2025, 12, 1),
  birthYear: 1996,
  startWeek: startWeek,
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

List<ScheduledSession> served(
  DateTime now,
  List<SessionLog> logs, {
  TrainingProfile? profile,
}) => upcoming(
  profile: profile ?? profileOf(),
  logs: logs,
  readiness: const Readiness.unknown(),
  now: now,
);

void main() {
  group('check-ins', () {
    test('each answer maps to its verdict', () {
      CheckInVerdict v(Felt? after, Felt? next) =>
          checkInVerdict(logOf('k', monday, after: after, next: next));
      expect(v(Felt.good, Felt.fine), CheckInVerdict.carryOn);
      expect(v(null, null), CheckInVerdict.carryOn);
      expect(v(Felt.drained, Felt.good), CheckInVerdict.carryOn);
      expect(v(Felt.worse, Felt.good), CheckInVerdict.dropBack);
      SessionLog said(LoadFeel load) =>
          logOf('k', monday).withFeedback(SessionFeedback(load: load));
      expect(checkInVerdict(said(LoadFeel.hard)), CheckInVerdict.dropBack);
      expect(checkInVerdict(said(LoadFeel.right)), CheckInVerdict.carryOn);
      expect(v(Felt.good, Felt.drained), CheckInVerdict.dropBack);
      expect(v(Felt.good, Felt.worse), CheckInVerdict.dropBack);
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
      weekSetAt: DateTime(2026, 1, 5, 8),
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

    test('an unanswered next-day check counts as fine', () {
      final List<SessionLog> unanswered = <SessionLog>[
        for (final SessionLog l in weekOne())
          logOf(l.sessionKey, l.plannedFor, next: null),
      ];
      expect(stateAt(day(7), unanswered, profile: fresh).week, 2);
    });

    test('starts at the chosen week, from when it was chosen', () {
      final TrainingProfile placed = profileOf(
        weekSetAt: DateTime(2026, 1, 5, 8),
        startedOn: DateTime(2025, 12, 1),
        startWeek: 5,
      );
      final List<SessionLog> before = <SessionLog>[
        logOf('n-w01-mob-1', day(-3), after: Felt.worse, next: Felt.worse),
        logOf('n-w01-mob-2', day(-2)),
      ];
      expect(stateAt(monday, before, profile: placed).week, 5);
      final List<ScheduledSession> next = served(
        monday,
        before,
        profile: placed,
      );
      expect(next, isNotEmpty);
      expect(
        next.every((ScheduledSession s) => s.plan.key.startsWith('n-w05-')),
        isTrue,
      );
    });

    test('nothing is served until a start week is chosen', () {
      expect(
        served(
          monday,
          const <SessionLog>[],
          profile: profileOf(startWeek: null),
        ),
        isEmpty,
      );
    });

    test('a start day still ahead does not hold the plan back', () {
      final TrainingProfile p = profileOf(
        weekSetAt: DateTime(2026, 1, 5, 8),
        startedOn: day(4),
      );
      expect(
        served(monday, const <SessionLog>[], profile: p).first.at.day,
        monday.day,
      );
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

    test('a bad check-in drops back a week, never below the start', () {
      final List<SessionLog> logs = <SessionLog>[
        anchor(5, monday),
        logOf('n-w05-str-a', day(2), next: Felt.drained),
      ];
      expect(stateAt(day(1), logs).week, 5);
      expect(stateAt(day(3), logs).week, 4);
      expect(stateAt(day(3), logs, profile: profileOf(startWeek: 5)).week, 5);
      expect(
        stateAt(day(3), <SessionLog>[
          anchor(1, monday),
          logOf('n-w01-mob-1', day(2), after: Felt.worse),
        ]).week,
        1,
      );
    });

    test('a bad check-in ends the day: no more sessions today', () {
      final TrainingProfile p = profileOf(
        weekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
      );
      final List<ScheduledSession> next = served(monday, <SessionLog>[
        anchor(5, day(-6)),
        logOf('n-w05-easy-1', monday, after: Felt.worse),
      ], profile: p);
      expect(next, isNotEmpty);
      expect(
        next.where((ScheduledSession s) => isSameDay(s.at, monday)),
        isEmpty,
      );
    });

    test('bad days every day cannot wind the plan back or trap it', () {
      final TrainingProfile p = profileOf(startWeek: 7);
      final List<SessionLog> bad = <SessionLog>[
        anchor(7, day(-1)),
        for (int i = 0; i < 42; i++)
          logOf('n-w07-easy-1', day(i), next: Felt.drained),
      ];
      // At most one drop a week, never below the start week.
      expect(stateAt(day(3), bad, profile: p).week, 7);
      expect(stateAt(day(42), bad, profile: p).week, 7);
      final List<SessionLog> recovered = <SessionLog>[
        ...bad,
        for (int i = 42; i < 49; i++) logOf('n-w07-easy-1', day(i)),
        for (int i = 42; i < 49; i++) logOf('n-w07-str-a', day(i)),
        for (int i = 42; i < 49; i++) logOf('n-w07-str-b', day(i)),
        for (int i = 42; i < 49; i++) logOf('n-w07-int', day(i)),
      ];
      expect(stateAt(day(49), recovered, profile: p).week, 8);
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

    test('old pacing logs and warning signs neither stop nor demote', () {
      final List<SessionLog> logs = <SessionLog>[
        anchor(5, day(-1)),
        logOf('p-l3', day(1), next: Felt.worse),
        logOf('n-w05-str-a', day(2), after: Felt.worse),
      ];
      final TrainingProfile p = profileOf(startWeek: 5);
      expect(stateAt(day(4), logs, profile: p).week, 5);
      expect(served(day(4), logs, profile: p), isNotEmpty);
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
            weekSessions(w, equipment: kit, cardio: CardioActivity.walking),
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
