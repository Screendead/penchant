// Writes the training engine's known-answer vectors from the real Dart code:
// the programme table, the replay that advances and drops back, start week
// and weekSetAt, readiness and the sessions it eases, and closing days into
// the coach's ledger with each entry's status. Skipped unless a directory is
// given:
//
//   TZ=Europe/London flutter test test/known_answers_training_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// Every input is recorded beside its output as plain JSON, and nothing draws
// from Random or the clock. test/known_answers_reverse_test.dart makes these
// sets again in memory and compares them with the committed files.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart' show skipLetGo;
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');
const String _generator = 'test/known_answers_training_test.dart';

// A Monday in winter, so no case crosses a daylight-saving change.
final DateTime _monday = DateTime(2026, 1, 5);

DateTime _day(int offset) => addDays(_monday, offset);

String _two(int n) => n.toString().padLeft(2, '0');

String _local(DateTime t) => '${dayKey(t)}T${_two(t.hour)}:${_two(t.minute)}';

Map<String, Object?> _set(String pins, List<Map<String, Object?>> cases) =>
    <String, Object?>{
      'generator': _generator,
      'zone':
          'Europe/London in January (UTC+0); days are yyyy-MM-dd, local times '
          'yyyy-MM-ddTHH:mm; instants in toJson output are epoch milliseconds',
      'pins': pins,
      'cases': cases,
    };

Map<String, Object?> _plan(SessionPlan p) => <String, Object?>{
  'key': p.key,
  'kind': p.kind.name,
  'title': p.title,
  'minutes': p.minutes,
  'snapshot': snapshotOf(p)?.toJson(),
};

TrainingProfile _profile({
  int? startWeek = 1,
  DateTime? weekSetAt,
  Set<int> weekdays = const <int>{1, 3, 5},
  Set<Equipment> equipment = const <Equipment>{},
  CardioActivity cardio = CardioActivity.walking,
  int trainAtMinute = 18 * 60,
}) => TrainingProfile(
  weekSetAt: weekSetAt ?? DateTime(2025, 12, 1, 8),
  startedOn: DateTime(2025, 12, 1),
  birthYear: 1996,
  startWeek: startWeek,
  weekdays: weekdays,
  equipment: equipment,
  cardio: cardio,
  trainAtMinute: trainAtMinute,
);

Map<String, Object?> _profileJson(TrainingProfile p) => <String, Object?>{
  'startWeek': p.startWeek,
  'weekSetAt': _local(p.weekSetAt),
  'startedOn': dayKey(p.startedOn),
  'weekdays': p.weekdays.toList()..sort(),
  'equipment': <String>[for (final Equipment e in p.equipment) e.name]..sort(),
  'cardio': p.cardio.name,
  'trainAtMinute': p.trainAtMinute,
};

SessionLog _log(
  String key,
  DateTime on, {
  SessionOutcome outcome = SessionOutcome.done,
  Felt? after = Felt.good,
  Felt? next = Felt.good,
}) => SessionLog(
  id: '$key@${dayKey(on)}',
  sessionKey: key,
  plannedFor: startOfDay(on),
  outcome: outcome,
  loggedAt: DateTime(on.year, on.month, on.day, 18),
  feltAfter: after,
  feltNextDay: next,
);

Map<String, Object?> _logJson(SessionLog l) => <String, Object?>{
  'sessionKey': l.sessionKey,
  'plannedFor': dayKey(l.plannedFor),
  'outcome': l.outcome.name,
  'loggedAt': l.loggedAt == null ? null : _local(l.loggedAt!),
  'feltAfter': l.feltAfter?.name,
  'feltNextDay': l.feltNextDay?.name,
};

List<ScheduledSession> _served(
  TrainingProfile profile,
  List<SessionLog> logs,
  DateTime now, {
  Readiness readiness = const Readiness.unknown(),
  int days = 7,
}) => upcoming(
  profile: profile,
  logs: logs,
  readiness: readiness,
  now: now,
  days: days,
);

/// Every session of a week served from [from], logged done (or as [felt]
/// says) on the day it was served.
List<SessionLog> _doWeek(
  TrainingProfile profile,
  List<SessionLog> logs,
  DateTime from, {
  Felt after = Felt.good,
  Felt next = Felt.good,
  SessionOutcome outcome = SessionOutcome.done,
}) => <SessionLog>[
  for (final ScheduledSession s in _served(profile, logs, from))
    _log(s.plan.key, s.at, outcome: outcome, after: after, next: next),
];

// 14. The programme table: each week's sessions for two kits.
Map<String, Object?> programme() {
  final List<(String, Set<Equipment>, CardioActivity)> kits =
      <(String, Set<Equipment>, CardioActivity)>[
        ('no-kit-walking', const <Equipment>{}, CardioActivity.walking),
        (
          'dumbbells-running',
          const <Equipment>{Equipment.dumbbells},
          CardioActivity.running,
        ),
      ];
  return _set(
    'weekSessions, isLighterWeek, isDailyWeek and snacksPerDay for every '
    'programme week; snapshotOf each session',
    <Map<String, Object?>>[
      for (final (String name, Set<Equipment> equipment, CardioActivity cardio)
          in kits)
        for (int week = 1; week <= programmeWeeks(); week++)
          <String, Object?>{
            'name': '$name-week-$week',
            'week': week,
            'equipment': <String>[for (final Equipment e in equipment) e.name],
            'cardio': cardio.name,
            'lighterWeek': isLighterWeek(week),
            'dailyWeek': isDailyWeek(week),
            'snacksPerDay': snacksPerDay(week),
            'sessions': <Map<String, Object?>>[
              for (final SessionPlan p in weekSessions(
                week,
                equipment: equipment,
                cardio: cardio,
              ))
                _plan(p),
            ],
          },
    ],
  );
}

// 15. The replay: where the person is, and what is served the next 7 days.
Map<String, Object?> replay() {
  Map<String, Object?> at(
    String name,
    String pins,
    TrainingProfile profile,
    List<SessionLog> logs,
    DateTime now,
  ) {
    final TrainState s = trainState(profile: profile, logs: logs, now: now);
    final SessionLog? awaiting = awaitingNextDayCheck(logs, now);
    return <String, Object?>{
      'name': name,
      'pins': pins,
      'profile': _profileJson(profile),
      'logs': <Map<String, Object?>>[
        for (final SessionLog l in logs) _logJson(l),
      ],
      'now': _local(now),
      'week': s.week,
      'lighterWeek': s.lighterWeek,
      'verdicts': <String>[
        for (final SessionLog l in logs) checkInVerdict(l).name,
      ],
      'awaitingNextDayCheck': awaiting == null ? null : _logJson(awaiting),
      'upcoming': <Map<String, Object?>>[
        for (final ScheduledSession x in _served(profile, logs, now))
          <String, Object?>{
            'ref': x.ref,
            'at': _local(x.at),
            'key': x.plan.key,
            'swappedFrom': x.swappedFrom?.key,
          },
      ],
    };
  }

  final TrainingProfile one = _profile();
  final List<SessionLog> clean = _doWeek(one, const <SessionLog>[], _day(0));
  final List<SessionLog> twoClean = <SessionLog>[
    ...clean,
    ..._doWeek(one, clean, _day(7)),
  ];
  final List<SessionLog> skipped = _doWeek(
    one,
    const <SessionLog>[],
    _day(0),
    outcome: SessionOutcome.skipped,
  );
  final List<SessionLog> oneMissing = clean.sublist(0, clean.length - 1);

  final TrainingProfile four = _profile(startWeek: 4);
  final List<SessionLog> fourClean = _doWeek(
    four,
    const <SessionLog>[],
    _day(0),
  );
  final List<SessionLog> fourHard = <SessionLog>[
    ...fourClean.sublist(0, fourClean.length - 1),
    _log(
      fourClean.last.sessionKey,
      fourClean.last.plannedFor,
      after: Felt.worse,
    ),
  ];
  final List<SessionLog> fourDrained = <SessionLog>[
    fourClean.first,
    _log(fourClean[1].sessionKey, fourClean[1].plannedFor, next: Felt.drained),
  ];
  final List<SessionLog> fourTired = <SessionLog>[
    fourClean.first,
    _log(fourClean[1].sessionKey, fourClean[1].plannedFor, after: Felt.drained),
  ];
  final List<SessionLog> fourThenFive = <SessionLog>[
    ...fourClean,
    ..._doWeek(four, fourClean, _day(7)),
  ];
  final List<SessionLog> fiveHard = <SessionLog>[
    ...fourThenFive.sublist(0, fourThenFive.length - 1),
    _log(
      fourThenFive.last.sessionKey,
      fourThenFive.last.plannedFor,
      after: Felt.worse,
    ),
  ];
  final List<SessionLog> threeHard = <SessionLog>[
    ...twoClean,
    for (final ScheduledSession x in _served(one, twoClean, _day(14)).take(1))
      _log(x.plan.key, x.at, after: Felt.worse),
  ];
  final TrainingProfile restamped = _profile(
    startWeek: 2,
    weekSetAt: DateTime(2026, 1, 12, 9),
  );
  final TrainingProfile daily = _profile(startWeek: 1);
  final List<SessionLog> awaitingLogs = <SessionLog>[
    _log(clean.first.sessionKey, clean.first.plannedFor, next: null),
  ];

  return _set(
    'trainState, upcoming, checkInVerdict and awaitingNextDayCheck over '
    'synthetic profiles and logs: start week, clean weeks, skips, a missing '
    'session, hard and drained check-ins, weekSetAt restamping. Each case '
    'records what the Dart engine gives, not what its name expects',
    <Map<String, Object?>>[
      at(
        'start-week-1',
        'no logs: week 1, the table laid on Mon, Wed, Fri',
        one,
        const <SessionLog>[],
        _day(0),
      ),
      at(
        'no-start-week',
        'no start week chosen: nothing is served',
        _profile(startWeek: null),
        const <SessionLog>[],
        _day(0),
      ),
      at(
        'start-week-4',
        'a chosen start week of 4',
        four,
        const <SessionLog>[],
        _day(0),
      ),
      at(
        'other-weekdays',
        'Tue, Thu, Sat at 07:30',
        _profile(weekdays: const <int>{2, 4, 6}, trainAtMinute: 7 * 60 + 30),
        const <SessionLog>[],
        _day(0),
      ),
      at(
        'advance-after-clean-week',
        'every session served in week 1 done and fine',
        one,
        clean,
        _day(7),
      ),
      at('advance-twice', 'two clean weeks: week 3', one, twoClean, _day(14)),
      at(
        'no-advance-on-skips',
        'every session skipped: still week 1',
        one,
        skipped,
        _day(7),
      ),
      at(
        'one-session-missing',
        'week 1 done but for its last session, not logged',
        one,
        oneMissing,
        _day(7),
      ),
      at(
        'drop-back-after-hard',
        'start week 4, its last session felt worse straight after',
        four,
        fourHard,
        _day(7),
      ),
      at(
        'advance-then-hard',
        'start week 4, a clean week, then the next week\'s last session felt '
            'worse straight after',
        four,
        fiveHard,
        _day(14),
      ),
      at(
        'advance-then-clean',
        'start week 4 and two clean weeks: the same logs without the hard one',
        four,
        fourThenFive,
        _day(14),
      ),
      at(
        'drop-back-from-reached-week',
        'start week 1, two clean weeks, then the first session of the third '
            'felt worse straight after',
        one,
        threeHard,
        _day(16),
      ),
      at(
        'drop-back-drained-next-day',
        'start week 4, drained the morning after its second session',
        four,
        fourDrained,
        _day(3),
      ),
      at(
        'drained-after-is-not-a-drop',
        'drained straight after is ordinary tiredness',
        four,
        fourTired,
        _day(3),
      ),
      at(
        'week-set-at-restamps',
        'start week 2 chosen on 2026-01-12: the earlier logs are history',
        restamped,
        clean,
        _day(9),
      ),
      at(
        'awaiting-next-day-check',
        'a session done yesterday at 18:00 with no next-day answer',
        daily,
        awaitingLogs,
        DateTime(2026, 1, 6, 9),
      ),
      at(
        'readiness-day-mid-week',
        'Wednesday of week 1, Monday done',
        one,
        clean.sublist(0, 1),
        _day(2),
      ),
    ],
  );
}

// 16. Readiness from the night's signals, and the sessions it eases.
Map<String, Object?> readiness() {
  final DateTime today = _day(20);
  List<({DateTime day, double sdnnMs})> hrv(double todayValue) =>
      <({DateTime day, double sdnnMs})>[
        for (int i = 14; i >= 1; i--)
          (day: addDays(today, -i), sdnnMs: 50 + (i % 3) * 2.0),
        (day: today, sdnnMs: todayValue),
      ];
  List<({DateTime day, double bpm})> rhr(double todayValue) =>
      <({DateTime day, double bpm})>[
        for (int i = 14; i >= 1; i--)
          (day: addDays(today, -i), bpm: 55 + (i % 2).toDouble()),
        (day: today, bpm: todayValue),
      ];
  final List<(String, RecoveryInputs, Map<String, Object?>)> inputs =
      <(String, RecoveryInputs, Map<String, Object?>)>[
        ('nothing', const RecoveryInputs(), <String, Object?>{}),
        (
          'short-sleep',
          const RecoveryInputs(sleepHoursLastNight: 5.5),
          <String, Object?>{'sleepHoursLastNight': 5.5},
        ),
        (
          'very-short-sleep',
          const RecoveryInputs(sleepHoursLastNight: 3.5),
          <String, Object?>{'sleepHoursLastNight': 3.5},
        ),
        (
          'alcohol-20g-65kg',
          const RecoveryInputs(alcoholGramsLastEvening: 20, bodyKg: 65),
          <String, Object?>{'alcoholGramsLastEvening': 20, 'bodyKg': 65},
        ),
        (
          'alcohol-60g-no-weight',
          const RecoveryInputs(alcoholGramsLastEvening: 60),
          <String, Object?>{'alcoholGramsLastEvening': 60},
        ),
        (
          'alcohol-90g-90kg',
          const RecoveryInputs(alcoholGramsLastEvening: 90, bodyKg: 90),
          <String, Object?>{'alcoholGramsLastEvening': 90, 'bodyKg': 90},
        ),
        for (final double v in <double>[51, 40, 25])
          (
            'hrv-today-$v',
            RecoveryInputs(hrv: hrv(v)),
            <String, Object?>{
              'hrv': <Map<String, Object?>>[
                for (final ({DateTime day, double sdnnMs}) s in hrv(v))
                  <String, Object?>{'day': dayKey(s.day), 'sdnnMs': s.sdnnMs},
              ],
            },
          ),
        for (final double v in <double>[56, 62])
          (
            'resting-hr-today-$v',
            RecoveryInputs(restingHr: rhr(v)),
            <String, Object?>{
              'restingHr': <Map<String, Object?>>[
                for (final ({DateTime day, double bpm}) s in rhr(v))
                  <String, Object?>{'day': dayKey(s.day), 'bpm': s.bpm},
              ],
            },
          ),
      ];
  final List<SessionPlan> week3 = weekSessions(
    3,
    equipment: const <Equipment>{},
    cardio: CardioActivity.walking,
  );
  final List<SessionPlan> week9 = weekSessions(
    9,
    equipment: const <Equipment>{Equipment.dumbbells},
    cardio: CardioActivity.walking,
  );
  return _set(
    'readinessFrom over synthetic signals (level and reasons), then '
    'applyReadiness on weeks 3 and 9 at each level',
    <Map<String, Object?>>[
      for (final (String name, RecoveryInputs r, Map<String, Object?> j)
          in inputs)
        () {
          final Readiness got = readinessFrom(r, today);
          return <String, Object?>{
            'name': name,
            'today': dayKey(today),
            'inputs': j,
            'level': got.level.name,
            'reasons': got.reasons,
          };
        }(),
      for (final ReadinessLevel level in ReadinessLevel.values)
        <String, Object?>{
          'name': 'apply-${level.name}',
          'level': level.name,
          'eased': <Map<String, Object?>>[
            for (final SessionPlan p in <SessionPlan>[...week3, ...week9])
              <String, Object?>{
                'from': p.key,
                ..._plan(applyReadiness(p, Readiness(level))),
              },
          ],
        },
    ],
  );
}

// 17. Closing days into the coach's ledger, and each entry's status.
Map<String, Object?> ledger() {
  final TrainingProfile profile = _profile();
  final Map<DateTime, List<PlannedSession>> byDay =
      <DateTime, List<PlannedSession>>{};
  for (final ScheduledSession s in _served(
    profile,
    const <SessionLog>[],
    _day(0),
    days: 14,
  )) {
    final SessionSnapshot? snap = snapshotOf(s.plan);
    final SessionRef? ref = SessionRef.parse(s.ref);
    if (snap == null || ref == null) continue;
    (byDay[startOfDay(s.at)] ??= <PlannedSession>[]).add(
      PlannedSession(ref, snap),
    );
  }
  List<PlannedSession> planFor(DateTime day) =>
      byDay[startOfDay(day)] ?? const <PlannedSession>[];
  Map<String, Object?> plannedJson() => <String, Object?>{
    for (final MapEntry<DateTime, List<PlannedSession>> e in byDay.entries)
      dayKey(e.key): <Object?>[
        for (final PlannedSession p in e.value) p.toJson(),
      ],
  };

  Map<String, Object?> close(
    String name,
    String pins,
    CoachState state,
    DateTime now,
    List<LogFact> logs,
    Map<String, Object?> stateJson,
  ) {
    final ({List<LedgerEntry> ledger, DateTime? closedThrough}) out = closeDays(
      state,
      planFor,
      now,
      createdAt: _day(0),
    );
    final LogIndex index = LogIndex(logs);
    return <String, Object?>{
      'name': name,
      'pins': pins,
      'state': stateJson,
      'createdAt': dayKey(_day(0)),
      'now': _local(now),
      'logs': <Map<String, Object?>>[
        for (final LogFact l in logs)
          <String, Object?>{
            'day': dayKey(l.day),
            'key': l.key,
            'outcome': l.outcome.name,
            'ref': l.ref?.toString(),
            'makesUp': l.makesUp?.toString(),
          },
      ],
      'closedThrough': out.closedThrough == null
          ? null
          : dayKey(out.closedThrough!),
      'ledger': <Map<String, Object?>>[
        for (final LedgerEntry e in out.ledger)
          <String, Object?>{
            ...e.toJson(),
            'status': entryStatus(e, index).name,
          },
      ],
    };
  }

  final List<PlannedSession> week1 = <PlannedSession>[
    for (int i = 0; i < 7; i++) ...planFor(_day(i)),
  ];
  LogFact done(PlannedSession p, {SessionOutcome o = SessionOutcome.done}) =>
      LogFact(day: p.ref.day, key: p.snapshot.key, outcome: o, ref: p.ref);
  final IntakeState letGo = IntakeState(
    answers: <String, IntakeAnswer>{
      'style.skip': IntakeAnswer(
        at: _day(0),
        choices: const <String>[skipLetGo],
      ),
    },
  );

  return _set(
    'closeDays from createdAt to yesterday over a table plan, with '
    'missCostFor the intake and entryStatus over the logs',
    <Map<String, Object?>>[
      <String, Object?>{
        'name': 'planned',
        'pins': 'the plan every case below closes: the table from week 1',
        'profile': _profileJson(profile),
        'planned': plannedJson(),
      },
      close(
        'first-close-nothing-logged',
        'a week closed with nothing logged: every entry owed, light cost',
        const CoachState(),
        _day(7),
        const <LogFact>[],
        <String, Object?>{'closedThrough': null, 'ledger': <Object?>[]},
      ),
      close(
        'kept-partial-made-up',
        'one kept, one partial, one made up on Saturday',
        const CoachState(),
        _day(7),
        <LogFact>[
          done(week1[0]),
          done(week1[1], o: SessionOutcome.partial),
          LogFact(
            day: _day(5),
            key: week1[2].snapshot.key,
            outcome: SessionOutcome.done,
            makesUp: week1[2].ref,
          ),
        ],
        <String, Object?>{'closedThrough': null, 'ledger': <Object?>[]},
      ),
      close(
        'let-go-intake',
        'the intake says let a skip go: missed, nothing owed',
        CoachState(intake: letGo),
        _day(7),
        const <LogFact>[],
        <String, Object?>{
          'closedThrough': null,
          'ledger': <Object?>[],
          'intake': <String, Object?>{'style.skip': skipLetGo},
        },
      ),
      () {
        final ({List<LedgerEntry> ledger, DateTime? closedThrough}) first =
            closeDays(const CoachState(), planFor, _day(3), createdAt: _day(0));
        final CoachState after = CoachState(
          ledger: first.ledger,
          closedThrough: first.closedThrough,
        );
        return close(
          'second-close-continues',
          'closed through Wednesday on Thursday, then again the next Monday: '
              'no day closed twice, no entry written twice',
          after,
          _day(7),
          const <LogFact>[],
          <String, Object?>{
            'closedThrough': dayKey(first.closedThrough!),
            'ledger': <Object?>[
              for (final LedgerEntry e in first.ledger) e.toJson(),
            ],
          },
        );
      }(),
      close(
        'same-day-nothing-to-close',
        'run again on the day it was made: nothing closes',
        const CoachState(),
        _day(0),
        const <LogFact>[],
        <String, Object?>{'closedThrough': null, 'ledger': <Object?>[]},
      ),
    ],
  );
}

final Map<String, Map<String, Object?> Function()> sets =
    <String, Map<String, Object?> Function()>{
      '14-training-programme': programme,
      '15-training-replay': replay,
      '16-training-readiness': readiness,
      '17-training-ledger': ledger,
    };

void main() {
  test('writes the training known-answer vectors', () async {
    for (final MapEntry<String, Map<String, Object?> Function()> s
        in sets.entries) {
      final File file = File('$_dir/${s.key}.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(s.value())}\n',
      );
    }
  }, skip: _dir.isEmpty ? 'Set --dart-define=KNOWN_ANSWERS_DIR' : false);
}
