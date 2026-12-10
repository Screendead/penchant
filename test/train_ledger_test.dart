import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/ledger_engine.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart' show SessionKind, SessionOutcome;
import 'package:tracker/train/rewards/rewards_page.dart' show standingRuleWords;

SessionSnapshot snap(String key, {String title = 'Strength A', int min = 30}) =>
    SessionSnapshot(
      key: key,
      minutes: min,
      spec: SessionSpec(
        kind: SessionKind.strength,
        title: title,
        groups: const <GroupSpec>[
          GroupSpec(
            steps: <StepSpec>[
              StepSpec(variant: 'goblet-squat-db', sets: 3, reps: '10'),
            ],
          ),
        ],
      ),
    );

SessionRef ref(DateTime day, [int n = 1]) => SessionRef(day, n);

LedgerEntry entry(
  DateTime day, {
  int n = 1,
  String key = 'n-w05-str',
  SkipKind? skip,
  DateTime? closedAt,
  DateTime? writtenOff,
  MissCost miss = MissCost.full,
}) => LedgerEntry(
  ref: ref(day, n),
  snapshot: snap(key),
  closedAt: closedAt ?? addDays(day, 1),
  skip: skip,
  writtenOffAt: writtenOff,
  writeOffWhy: writtenOff == null ? null : 'Ill',
  miss: miss,
);

LogFact done(
  DateTime day, {
  int n = 1,
  SessionOutcome outcome = SessionOutcome.done,
  bool byRef = true,
  String key = 'n-w05-str',
  SessionRef? makesUp,
  int minutes = 30,
  List<SetResult> sets = const <SetResult>[],
}) => LogFact(
  day: day,
  key: key,
  outcome: outcome,
  ref: byRef && makesUp == null ? ref(day, n) : null,
  makesUp: makesUp,
  minutes: minutes,
  sets: sets,
);

// Monday 2 November 2026.
final DateTime mon = DateTime(2026, 11, 2);
DateTime d(int offset) => addDays(mon, offset);

RewardsReport report(
  List<LedgerEntry> ledger,
  List<LogFact> logs, {
  required DateTime through,
  DateTime? now,
  int longest = 0,
  int bestLevel = 0,
  List<MedalAward> medals = const <MedalAward>[],
  DateTime? takenOver,
  double? km,
}) => rewardsReport(
  state: CoachState(
    ledger: ledger,
    closedThrough: through,
    longestStreak: longest,
    bestLevel: bestLevel,
    medals: medals,
    takenOverAt: takenOver,
  ),
  logs: logs,
  now: now ?? addDays(through, 1).add(const Duration(hours: 9)),
  workoutKm: km,
);

/// [weeks] weeks from [mon] with sessions on Monday, Wednesday and Friday.
List<LedgerEntry> threeAWeek(int weeks) => <LedgerEntry>[
  for (int w = 0; w < weeks; w++)
    for (final int day in <int>[0, 2, 4]) entry(d(w * 7 + day)),
];

void main() {
  test('the record page states the rule each miss cost scores by', () {
    expect(
      standingRuleWords(MissCost.full),
      'A kept session adds 20 and a kept week 20 more. A missed session '
      'takes 40 and stays owed; making it up wins back 10.',
    );
    expect(standingRuleWords(MissCost.light), contains('takes 10'));
    expect(
      standingRuleWords(MissCost.none),
      contains('costs nothing and is not owed; making one up still adds 10'),
    );
    expect((standingKept, standingFullWeek, standingMissed), (20, 20, -40));
    expect((standingMissedLight, standingMadeUp), (-10, 10));
    expect(missCostFor(const IntakeState()), MissCost.light);
  });

  group('closeDays', () {
    PlannedSession planned(DateTime day, [int n = 1, String key = 'k']) =>
        PlannedSession(ref(day, n), snap(key));

    test('closes from the day the state began to yesterday, deduped', () {
      final List<DateTime> asked = <DateTime>[];
      List<PlannedSession> plan(DateTime day) {
        asked.add(day);
        return day.weekday == DateTime.monday
            ? <PlannedSession>[planned(day, 2), planned(day, 1)]
            : const <PlannedSession>[];
      }

      final DateTime now = DateTime(2026, 11, 10, 8);
      final r = closeDays(const CoachState(), plan, now, createdAt: d(0));
      expect(r.closedThrough, d(7));
      expect(asked, <DateTime>[for (int i = 0; i <= 7; i++) d(i)]);
      expect(r.ledger.map((LedgerEntry e) => '${e.ref}'), <String>[
        '2026-11-02/1',
        '2026-11-02/2',
        '2026-11-09/1',
        '2026-11-09/2',
      ]);

      // Opening again the same day closes nothing more.
      final CoachState state = CoachState(
        ledger: r.ledger,
        closedThrough: r.closedThrough,
      );
      final again = closeDays(state, plan, now, createdAt: d(0));
      expect(again.ledger, same(state.ledger));
    });

    test('a later edit to the plan never rewrites a closed day', () {
      final CoachState state = CoachState(
        ledger: <LedgerEntry>[
          LedgerEntry(
            ref: ref(d(0)),
            snapshot: snap('a', title: 'Old'),
            closedAt: d(1),
          ),
        ],
        closedThrough: d(0),
      );
      final r = closeDays(
        state,
        (DateTime day) => <PlannedSession>[
          PlannedSession(ref(day), snap('b', title: 'New')),
        ],
        d(2).add(const Duration(hours: 7)),
        createdAt: d(0),
      );
      expect(r.ledger.first.snapshot!.spec.title, 'Old');
      expect(r.ledger.length, 2);
      expect(r.ledger.last.ref, ref(d(1)));
    });

    test('a skipped session already in the ledger is not added twice', () {
      final CoachState state = CoachState(
        ledger: <LedgerEntry>[entry(d(1), skip: SkipKind.owed, closedAt: d(0))],
        closedThrough: d(0),
      );
      final r = closeDays(
        state,
        (DateTime day) => <PlannedSession>[planned(day)],
        d(2).add(const Duration(hours: 1)),
        createdAt: d(0),
      );
      expect(r.ledger.where((LedgerEntry e) => e.ref == ref(d(1))).length, 1);
    });

    test('days stay local midnights across a clock change', () {
      // Europe's clocks go back on 25 October 2026 and America's on
      // 1 November; whichever zone runs the test, each day is a midnight.
      final List<DateTime> asked = <DateTime>[];
      closeDays(
        const CoachState(),
        (DateTime day) {
          asked.add(day);
          return const <PlannedSession>[];
        },
        DateTime(2026, 11, 4, 12),
        createdAt: DateTime(2026, 10, 22, 18),
      );
      expect(asked.length, 13);
      expect(asked.every((DateTime t) => t.hour == 0 && t.minute == 0), isTrue);
      expect(asked.map((DateTime t) => t.day).toSet().length, 13);
    });

    test('pruneSnapshots drops only snapshots a log now holds', () {
      final List<LedgerEntry> pruned = pruneSnapshots(
        <LedgerEntry>[entry(d(0)), entry(d(2))],
        <SessionRef>{ref(d(0))},
      );
      expect(pruned[0].snapshot, isNull);
      expect(pruned[1].snapshot, isNotNull);
    });
  });

  group('entry status', () {
    EntryStatus status(LedgerEntry e, List<LogFact> logs) =>
        entryStatus(e, LogIndex(logs));

    test('each status as the contract lists it', () {
      expect(status(entry(d(0)), <LogFact>[done(d(0))]), EntryStatus.kept);
      expect(
        status(entry(d(0)), <LogFact>[
          done(d(0), outcome: SessionOutcome.partial),
        ]),
        EntryStatus.partial,
      );
      expect(
        status(entry(d(0), skip: SkipKind.excused), const <LogFact>[]),
        EntryStatus.excused,
      );
      expect(status(entry(d(0)), const <LogFact>[]), EntryStatus.owed);
      expect(
        status(entry(d(0), skip: SkipKind.owed), const <LogFact>[]),
        EntryStatus.owed,
      );
      expect(
        status(entry(d(0)), <LogFact>[done(d(3), makesUp: ref(d(0)))]),
        EntryStatus.madeUp,
      );
      expect(
        status(entry(d(0), writtenOff: d(5)), const <LogFact>[]),
        EntryStatus.writtenOff,
      );
      expect(
        status(entry(d(0)), <LogFact>[
          done(d(0), outcome: SessionOutcome.skipped),
        ]),
        EntryStatus.owed,
      );
    });

    test('done beats partial when both are logged', () {
      expect(
        status(entry(d(0)), <LogFact>[
          done(d(0), outcome: SessionOutcome.partial),
          done(d(0)),
        ]),
        EntryStatus.kept,
      );
    });

    test('a log from before refs matches by day and key, eased or not', () {
      expect(
        status(entry(d(0)), <LogFact>[
          done(d(0), byRef: false, key: 'n-w05-str~easy'),
        ]),
        EntryStatus.kept,
      );
      expect(
        status(entry(d(0)), <LogFact>[
          done(d(1), byRef: false, key: 'n-w05-str'),
        ]),
        EntryStatus.owed,
      );
    });

    test('a make-up log keeps nothing else of its day', () {
      expect(
        status(entry(d(3)), <LogFact>[
          LogFact(
            day: d(3),
            key: 'n-w05-str',
            outcome: SessionOutcome.done,
            makesUp: ref(d(0)),
          ),
        ]),
        EntryStatus.owed,
      );
    });

    test('made up beats written off', () {
      expect(
        status(entry(d(0), writtenOff: d(2)), <LogFact>[
          done(d(4), makesUp: ref(d(0))),
        ]),
        EntryStatus.madeUp,
      );
    });
  });

  group('owed', () {
    test('lists open owed entries oldest first', () {
      final RewardsReport r = report(
        <LedgerEntry>[
          entry(d(4)),
          entry(d(0)),
          entry(d(2), writtenOff: d(3)),
          entry(d(1), skip: SkipKind.excused),
          entry(d(5), skip: SkipKind.owed, closedAt: d(4)),
          entry(d(3)),
        ],
        <LogFact>[done(d(3)), done(d(6), makesUp: ref(d(4)))],
        through: d(6),
      );
      expect(r.owed.map((OwedSession o) => o.ref), <SessionRef>[
        ref(d(0)),
        ref(d(5)),
      ]);
      expect(r.stats.owed, 2);
      expect(r.owed.first.title, 'Strength A');
    });
  });

  group('streaks', () {
    test('kept weeks in a row, the current one only once closed', () {
      final List<LedgerEntry> ledger = threeAWeek(3);
      final List<LogFact> logs = <LogFact>[
        for (final LedgerEntry e in ledger) done(e.ref.day),
      ];
      expect(report(ledger, logs, through: d(20)).stats.streak, 3);
      expect(report(ledger, logs, through: d(19)).stats.streak, 2);
    });

    test('a miss breaks it; longest stays as a high-water mark', () {
      final List<LedgerEntry> ledger = threeAWeek(4);
      final List<LogFact> logs = <LogFact>[
        for (final LedgerEntry e in ledger)
          if (e.ref.day != d(16)) done(e.ref.day),
      ];
      final RewardsReport r = report(ledger, logs, through: d(27));
      expect(r.stats.streak, 1);
      expect(r.stats.longestStreak, 2);
      expect(
        report(ledger, logs, through: d(27), longest: 9).stats.longestStreak,
        9,
      );
    });

    test('a week with no entries, or only excused ones, neither breaks '
        'nor extends', () {
      final List<LedgerEntry> ledger = <LedgerEntry>[
        entry(d(0)),
        entry(d(14), skip: SkipKind.excused),
        entry(d(21)),
      ];
      final RewardsReport r = report(ledger, <LogFact>[
        done(d(0)),
        done(d(21)),
      ], through: d(27));
      expect(r.stats.streak, 2);
      expect(r.keptWeeks, <DateTime>[d(0), d(21)]);
    });

    test('made up in the same week keeps it; in a later week does not', () {
      final List<LedgerEntry> ledger = <LedgerEntry>[entry(d(0)), entry(d(7))];
      expect(
        report(ledger, <LogFact>[
          done(d(3), makesUp: ref(d(0))),
          done(d(7)),
        ], through: d(13)).stats.streak,
        2,
      );
      expect(
        report(ledger, <LogFact>[
          done(d(8), makesUp: ref(d(0))),
          done(d(7)),
        ], through: d(13)).stats.streak,
        1,
      );
    });

    test('a written-off week is not kept', () {
      expect(
        report(
          <LedgerEntry>[entry(d(0), writtenOff: d(3))],
          const <LogFact>[],
          through: d(6),
        ).stats.streak,
        0,
      );
    });
  });

  group('standing', () {
    test('kept sessions and a full week add up', () {
      final List<LedgerEntry> ledger = threeAWeek(1);
      final RewardsReport r = report(ledger, <LogFact>[
        for (final LedgerEntry e in ledger) done(e.ref.day),
      ], through: d(6));
      expect(r.stats.points, 3 * standingKept + standingFullWeek);
    });

    test('a miss costs two sessions; a make-up wins back a quarter', () {
      // Two kept (40), a miss (0), then made up on Friday (+10).
      final List<LedgerEntry> ledger = <LedgerEntry>[
        entry(d(0)),
        entry(d(1)),
        entry(d(2)),
      ];
      final List<LogFact> logs = <LogFact>[
        done(d(0)),
        done(d(1)),
        done(d(4), makesUp: ref(d(2))),
      ];
      final RewardsReport r = report(ledger, logs, through: d(2));
      expect(r.stats.points, 0);
      final RewardsReport later = report(ledger, logs, through: d(4));
      expect(later.stats.points, standingMadeUp);
    });

    test('it never goes below zero, so order matters and is by day', () {
      // A miss on Monday then a kept Tuesday: 0, then 20.
      final RewardsReport r = report(
        <LedgerEntry>[entry(d(1)), entry(d(0))],
        <LogFact>[done(d(1))],
        through: d(2),
      );
      expect(r.stats.points, standingKept);
    });

    test('change this week, best level and history', () {
      // Six weeks all kept: 80 a week, so 480 by the end of the sixth.
      final List<LedgerEntry> ledger = threeAWeek(6);
      final List<LogFact> logs = <LogFact>[
        for (final LedgerEntry e in ledger) done(e.ref.day),
      ];
      final RewardsReport kept = report(ledger, logs, through: d(41));
      expect(kept.stats.points, 480);
      expect(kept.stats.levelName, 'Committed');
      expect(kept.history.map((StandingPoint p) => p.points).toList(), <int>[
        80,
        160,
        240,
        320,
        400,
        480,
        480,
      ]);

      // The same, but the sixth week all missed: 400 - 120.
      final RewardsReport fell = report(
        ledger,
        <LogFact>[
          for (final LedgerEntry e in ledger)
            if (e.ref.day.isBefore(d(35))) done(e.ref.day),
        ],
        through: d(41),
        now: d(41).add(const Duration(hours: 20)),
      );
      expect(fell.stats.points, 280);
      expect(fell.stats.changeThisWeek, -120);
      expect(fell.stats.level, standingLevel(280));
      expect(fell.bestLevel, standingLevel(400));
      expect(fell.stats.bestLevel, standingLevel(400));
    });

    test('a session logged today counts before its day closes', () {
      final RewardsReport r = report(
        const <LedgerEntry>[],
        <LogFact>[done(d(1))],
        through: d(0),
        now: d(1).add(const Duration(hours: 18)),
      );
      expect(r.stats.points, standingKept);
      expect(r.stats.changeThisWeek, standingKept);
    });

    test('a skip ahead costs on the day it was skipped', () {
      final RewardsReport r = report(
        <LedgerEntry>[
          entry(d(0)),
          entry(d(4), skip: SkipKind.owed, closedAt: d(1)),
        ],
        <LogFact>[done(d(0))],
        through: d(1),
        now: d(2).add(const Duration(hours: 8)),
      );
      // Kept Monday (20), skip on Tuesday (-40), floored at 0.
      expect(r.stats.points, 0);
      expect(r.stats.owed, 1);
    });
  });

  group('what a miss costs', () {
    IntakeState said(Map<String, Object> answers) => IntakeState(
      answers: <String, IntakeAnswer>{
        for (final MapEntry<String, Object> a in answers.entries)
          a.key: a.value is bool
              ? IntakeAnswer(at: mon, yes: a.value as bool)
              : IntakeAnswer(at: mon, choices: <String>[a.value as String]),
      },
    );

    test('style.skip decides, then being held hard; else the middle', () {
      expect(missCostFor(const IntakeState()), MissCost.light);
      expect(missCostFor(said({'style.skip': skipOwe})), MissCost.full);
      expect(
        missCostFor(said({'style.skip': skipLetGo, 'push.noExcuses': true})),
        MissCost.none,
      );
      expect(missCostFor(said({'push.noExcuses': true})), MissCost.full);
      expect(missCostFor(said({'push.noExcuses': false})), MissCost.light);
      expect(
        missCostFor(said({'style.excuses': excusesCallOut})),
        MissCost.full,
      );
      expect(
        missCostFor(said({'style.skip': 'Ask what happened first'})),
        MissCost.light,
      );
    });

    test('an entry stored before costs read as held hard; each keeps its '
        'own', () {
      final Map<String, Object?> old = entry(d(0)).toJson();
      expect(old.containsKey('miss'), isFalse);
      expect(LedgerEntry.fromJson(old)!.miss, MissCost.full);
      final LedgerEntry light = entry(d(0), miss: MissCost.none);
      expect(LedgerEntry.fromJson(light.toJson())!.miss, MissCost.none);
      expect(light.withoutSnapshot().miss, MissCost.none);
      expect(light.writtenOff(d(2), 'Away').miss, MissCost.none);
    });

    test('closeDays stamps the cost asked now; a later answer re-prices '
        'nothing', () {
      List<PlannedSession> plan(DateTime day) => <PlannedSession>[
        PlannedSession(ref(day), snap('k')),
      ];
      final r = closeDays(
        CoachState(intake: said({'style.skip': skipLetGo})),
        plan,
        DateTime(2026, 11, 4, 8),
        createdAt: d(0),
      );
      expect(r.ledger.map((LedgerEntry e) => e.miss).toSet(), <MissCost>{
        MissCost.none,
      });
      // Asked to be held hard afterwards: the misses already closed stay
      // free, and the next day closed costs in full.
      final CoachState after = CoachState(
        ledger: r.ledger,
        closedThrough: r.closedThrough,
        intake: said({'style.skip': skipOwe}),
      );
      final next = closeDays(
        after,
        plan,
        DateTime(2026, 11, 5, 8),
        createdAt: d(0),
      );
      expect(next.ledger.map((LedgerEntry e) => e.miss).toList(), <MissCost>[
        MissCost.none,
        MissCost.none,
        MissCost.full,
      ]);
      expect(
        report(next.ledger, const <LogFact>[], through: d(2)).stats.points,
        0,
      );
    });

    test('the middle: a miss costs half a session, a make-up wins it '
        'back, and it is still owed', () {
      final List<LedgerEntry> ledger = <LedgerEntry>[
        entry(d(0), miss: MissCost.light),
        entry(d(1), miss: MissCost.light),
        entry(d(2), miss: MissCost.light),
      ];
      final List<LogFact> logs = <LogFact>[done(d(0)), done(d(1))];
      final RewardsReport r = report(ledger, logs, through: d(2));
      expect(r.stats.points, 2 * standingKept + standingMissedLight);
      expect(r.stats.owed, 1);
      final RewardsReport later = report(ledger, <LogFact>[
        ...logs,
        done(d(4), makesUp: ref(d(2))),
      ], through: d(4));
      expect(later.stats.points, 2 * standingKept);
    });

    test('not chased: nothing lost or owed, the run unbroken, the doing '
        'still earned', () {
      final List<LedgerEntry> ledger = <LedgerEntry>[
        for (final LedgerEntry e in threeAWeek(3))
          entry(e.ref.day, miss: MissCost.none),
      ];
      // Every session kept but the second week's Wednesday.
      final List<LogFact> logs = <LogFact>[
        for (final LedgerEntry e in ledger)
          if (e.ref.day != d(9)) done(e.ref.day),
      ];
      final RewardsReport r = report(ledger, logs, through: d(20));
      expect(r.stats.points, 8 * standingKept + 2 * standingFullWeek);
      expect(r.stats.owed, 0);
      expect(r.owed, isEmpty);
      expect(r.keptWeeks, <DateTime>[d(0), d(14)]);
      expect(r.stats.streak, 2);
      final RewardsReport madeUp = report(ledger, <LogFact>[
        ...logs,
        done(d(15), makesUp: ref(d(9))),
      ], through: d(20));
      expect(
        madeUp.stats.points,
        8 * standingKept + standingMadeUp + 2 * standingFullWeek,
      );
    });
  });

  group('medals', () {
    Set<String> ids(RewardsReport r) => <String>{
      for (final MedalAward a in r.newMedals) a.id,
    };

    test('session, hour and full-week medals from the logs', () {
      final List<LedgerEntry> ledger = threeAWeek(4);
      final List<LogFact> logs = <LogFact>[
        for (final LedgerEntry e in ledger) done(e.ref.day, minutes: 60),
      ];
      final RewardsReport r = report(ledger, logs, through: d(27));
      expect(
        ids(r),
        containsAll(<String>[
          'first-session',
          'first-full-week',
          'streak-4',
          'sessions-10',
          'hours-10',
        ]),
      );
      expect(ids(r), isNot(contains('sessions-50')));
      expect(ids(r), isNot(contains('hours-25')));
    });

    test('a partial session counts as half its minutes and no session', () {
      final List<LogFact> logs = <LogFact>[
        for (int i = 0; i < 10; i++)
          done(d(i), outcome: SessionOutcome.partial, minutes: 120),
      ];
      final RewardsReport r = report(
        const <LedgerEntry>[],
        logs,
        through: d(9),
      );
      expect(ids(r), contains('hours-10'));
      expect(ids(r), isNot(contains('first-session')));
    });

    test('a medal held is never awarded again, nor removed', () {
      final RewardsReport r = report(
        const <LedgerEntry>[],
        const <LogFact>[],
        through: d(1),
        medals: <MedalAward>[MedalAward('sessions-10', d(0))],
      );
      expect(r.newMedals, isEmpty);
      final RewardsReport again = report(
        const <LedgerEntry>[],
        <LogFact>[done(d(0))],
        through: d(1),
        medals: <MedalAward>[MedalAward('first-session', d(0))],
      );
      expect(ids(again), isEmpty);
    });

    test('distance medals only when a distance is given', () {
      expect(
        ids(report(const <LedgerEntry>[], const <LogFact>[], through: d(1))),
        isEmpty,
      );
      expect(
        ids(
          report(
            const <LedgerEntry>[],
            const <LogFact>[],
            through: d(1),
            km: 120,
          ),
        ),
        <String>{'km-50', 'km-100'},
      );
    });

    test('made good after five make-ups', () {
      final List<LedgerEntry> ledger = <LedgerEntry>[
        for (int i = 0; i < 5; i++) entry(d(i)),
      ];
      final List<LogFact> four = <LogFact>[
        for (int i = 0; i < 4; i++) done(d(10 + i), makesUp: ref(d(i))),
      ];
      expect(
        ids(report(ledger, four, through: d(20))),
        isNot(contains('made-good')),
      );
      expect(
        ids(
          report(
            <LedgerEntry>[...ledger],
            <LogFact>[...four, done(d(14), makesUp: ref(d(4)))],
            through: d(20),
          ),
        ),
        contains('made-good'),
      );
    });

    test('a block needs three in four of its sessions kept', () {
      final List<LedgerEntry> ledger = threeAWeek(8);
      // Block 1 (weeks 1-4): 9 of 12 kept. Block 2: 8 of 12.
      final List<LogFact> logs = <LogFact>[
        for (final (int i, LedgerEntry e) in ledger.indexed)
          if (!(i < 12 ? <int>{0, 4, 8} : <int>{12, 13, 16, 20}).contains(i))
            done(e.ref.day),
      ];
      final RewardsReport r = report(
        ledger,
        logs,
        through: d(55),
        takenOver: d(0).add(const Duration(hours: 15)),
      );
      expect(ids(r), contains('block-1'));
      expect(ids(r), isNot(contains('block-2')));
      expect(
        r.newMedals.firstWhere((MedalAward a) => a.id == 'block-1').detail,
        'Block 1',
      );
      // Not until the block's last day has closed.
      expect(
        ids(report(ledger, logs, through: d(26), takenOver: d(0))),
        isNot(contains('block-1')),
      );
    });

    test('a personal best after two sessions of the variant', () {
      LogFact squat(int day, int reps, double kg) => done(
        d(day),
        sets: <SetResult>[
          SetResult(variant: 'goblet-squat-db', reps: reps, kg: kg),
          SetResult(variant: 'goblet-squat-db', reps: reps - 2, kg: kg),
        ],
      );
      final RewardsReport two = report(const <LedgerEntry>[], <LogFact>[
        squat(0, 10, 12),
        squat(2, 12, 12),
      ], through: d(3));
      expect(ids(two), isNot(contains('pb-goblet-squat-db')));
      final RewardsReport three = rewardsReport(
        state: CoachState(closedThrough: d(5)),
        logs: <LogFact>[
          squat(0, 10, 12),
          squat(2, 10, 12),
          squat(4, 12, 12),
          squat(6, 14, 14),
        ],
        now: d(6),
        nameOf: (String id) => 'Goblet squat',
      );
      final List<MedalAward> pb = three.newMedals
          .where((MedalAward a) => a.id.startsWith('pb-'))
          .toList();
      expect(pb.single.id, 'pb-goblet-squat-db');
      expect(pb.single.detail, 'Goblet squat, 12 reps at 12 kg');
    });

    test('a hold beats by lasting longer', () {
      LogFact plank(int day, int s) => done(
        d(day),
        sets: <SetResult>[SetResult(variant: 'plank', seconds: s)],
      );
      expect(
        personalBests(<LogFact>[plank(0, 30), plank(2, 30), plank(4, 45)]),
        <({String variant, String detail})>[
          (variant: 'plank', detail: '45 s hold'),
        ],
      );
      expect(
        personalBests(<LogFact>[plank(0, 30), plank(2, 30), plank(4, 30)]),
        isEmpty,
      );
    });

    test('streak medals from the longest run, even if broken since', () {
      final List<LedgerEntry> ledger = threeAWeek(5);
      final List<LogFact> logs = <LogFact>[
        for (final LedgerEntry e in ledger)
          if (e.ref.day.isBefore(d(28))) done(e.ref.day),
      ];
      final RewardsReport r = report(ledger, logs, through: d(34));
      expect(r.stats.streak, 0);
      expect(ids(r), contains('streak-4'));
    });
  });

  group('coach stats', () {
    test('the keys sent are the allowlist', () {
      final List<LedgerEntry> ledger = threeAWeek(2);
      final CoachStats s = coachStats(
        state: CoachState(ledger: ledger, closedThrough: d(9)),
        logs: <LogFact>[
          for (final LedgerEntry e in ledger)
            if (e.ref.day != d(2) && !e.ref.day.isAfter(d(9))) done(e.ref.day),
        ],
        now: d(10).add(const Duration(hours: 9)),
        workoutKm: 12,
      );
      expect(s.toJson().keys.toSet(), CoachStats.keys);
      expect(s.sessionsThisWeek, 2);
      expect(s.sessionsLastWeek, 2);
      expect(s.minutesLastWeek, 60);
      expect(s.doneShare4Weeks, 4 / 5);
      expect(s.nextMedals.length, 2);
      expect(s.nextMedals.first.fraction, greaterThan(0));
      expect((s.toJson()['nextMedals']! as List<Object?>).length, 2);
    });
  });
}
