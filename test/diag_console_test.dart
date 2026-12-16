import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/ask/journal_db.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/diagnostics/console/console_probes.dart';
import 'package:tracker/diagnostics/console/console_snapshot.dart';
import 'package:tracker/diagnostics/console/console_tables.dart';
import 'package:tracker/diagnostics/console/console_text.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/health_sync.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/insights_trace.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;
import 'package:tracker/train/rewards/ledger_engine.dart' show LogFact;

import 'fakes.dart';

final DateTime today = DateTime(2026, 12, 15);
final DateTime now = DateTime(2026, 12, 15, 9, 5);

Vice habit(String id, int created, {bool archived = false}) => Vice(
  id: id,
  name: id,
  unit: Unit.drink,
  ownerID: ownerID,
  createdAt: Timestamp.fromMillisecondsSinceEpoch(created),
  archived: archived,
);

ViceActivity entry(String viceID, DateTime at, {String? note}) => ViceActivity(
  id: '$viceID-${at.toIso8601String()}',
  viceID: viceID,
  quantity: 1,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(at),
  note: note,
);

// Wine every other evening at 20:00 for 80 days; Coffee each morning.
final List<ViceActivity> journal = <ViceActivity>[
  for (int d = 80; d >= 1; d--)
    if (d.isEven)
      entry(
        'wine',
        addDays(today, -d).add(const Duration(hours: 20)),
        note: d == 2 ? 'a private note' : null,
      ),
  for (int d = 80; d >= 1; d--)
    entry('coffee', addDays(today, -d).add(const Duration(hours: 8))),
];

// Asleep minutes: shorter after a wine evening, a little noise.
final Map<DateTime, double> asleep = <DateTime, double>{
  for (int d = 80; d >= 1; d--)
    addDays(today, -d):
        420 - ((d + 1).isEven ? 25 : 0) + ((d * 7) % 13).toDouble(),
};

final HabitFinding wineSleep = HabitFinding(
  habitId: 'wine',
  metricId: 'sleepAsleep',
  lagDays: 1,
  usableDays: 80,
  exposedDays: 40,
  raw: null,
  effect: -25,
  interval: const Interval(-32, -18),
  standardized: -0.9,
  pValue: 0.0001,
);

final HabitFinding wineSameDay = HabitFinding(
  habitId: 'wine',
  metricId: 'stepCount',
  lagDays: 0,
  usableDays: 80,
  exposedDays: 40,
  raw: null,
  effect: -500,
  interval: const Interval(-800, -200),
  standardized: -0.4,
  pValue: 0.001,
);

const HabitRefusal coffeeSleep = HabitRefusal(
  habitId: 'coffee',
  metricId: 'sleepAsleep',
  lagDays: 1,
  usableDays: 80,
  exposedDays: 80,
  raw: null,
  reason: RefusalReason.entangled,
  entangledWith: 'wine',
);

DiagEvent event(DiagCode code, int seq, Map<String, Object> fields) =>
    DiagEvent.record(
      at: now.subtract(Duration(minutes: 10 - seq)),
      code: code,
      run: 'run1abcd',
      seq: seq,
      fields: fields,
    );

ConsoleSnapshot snapshot({
  Map<String, Object?>? packet,
  ExperimentStore experiments = ExperimentStore.empty,
  CoachWorkoutsRead? workouts,
  List<DiagEvent> moreEvents = const <DiagEvent>[],
}) => ConsoleSnapshot(
  version: '1.2.3',
  build: '45',
  now: now,
  today: today,
  vices: <Vice>[habit('wine', 0), habit('coffee', 1)],
  entries: journal,
  notes: <DayNote>[
    DayNote(
      id: 'n1',
      ownerID: ownerID,
      day: '2026-12-14',
      createdAt: Timestamp.fromDate(addDays(today, -1)),
      text: 'long day',
    ),
  ],
  events: <DiagEvent>[
    ...moreEvents,
    event(DiagCode.healthSync, 2, <String, Object>{'ms': 120, 'written': 3}),
    event(DiagCode.watchStartTimeout, 1, <String, Object>{
      'ms': 8000,
      'session': DiagId('s1'),
    }),
  ],
  runs: <String, ({String? build, DateTime startedAt})>{
    'run1abcd': (
      build: '45',
      startedAt: now.subtract(const Duration(hours: 1)),
    ),
  },
  settings: <String, Object?>{'theme': 'terminal', 'checkIns': true},
  health: <String, Object?>{
    'sync': <String, Object?>{'present': true, 'generation': 3},
  },
  healthStore: HealthDailyStore(
    metrics: <String>{'sleepAsleep', 'stepCount'},
    through: addDays(today, -1),
    built: addDays(today, -30),
    values: <String, Map<DateTime, double>>{
      'sleepAsleep': asleep,
      'stepCount': <DateTime, double>{addDays(today, -3): 431.5},
    },
  ),
  experiments: experiments,
  experimentKept: true,
  insights: (
    health: HealthReady(<DailyOutcome>[
      for (final MapEntry<DateTime, double> e in asleep.entries)
        DailyOutcome(e.key, 'sleepAsleep', e.value),
    ]),
    result: InsightsComputed(
      InsightsReport(
        findings: <HabitFinding>[wineSleep, wineSameDay],
        refused: const <HabitRefusal>[coffeeSleep],
        findingCutoff: 0.01,
      ),
    ),
    hoursPending: false,
    updating: false,
  ),
  insightsFrom: ConsoleInsightsFrom.session,
  watch: <String, Object?>{
    'supported': true,
    'state': 'idle',
    'summary': <String, Object?>{'saved': true, 'seconds': 1800},
  },
  scheduler: <String, Object?>{'supported': true, 'allowed': false},
  coachPacket: () async =>
      (request: packet, unloaded: <String>[if (packet != null) 'household']),
  coachWorkouts: workouts == null ? null : () async => workouts,
);

Future<String> probe(String input, [ConsoleSnapshot? s]) =>
    runConsoleProbe(input, s ?? snapshot());

void main() {
  test('every result starts with the build, the time and the probe', () async {
    final String out = await probe('help');
    expect(
      out.split('\n').first,
      startsWith('# Penchant 1.2.3 (45) · 2026-12-15 09:05 '),
    );
    expect(out.split('\n').first, endsWith(' · help'));
  });

  test('help lists every probe and every table with its columns', () async {
    final String out = await probe('help');
    for (final ConsoleProbeHelp p in consoleProbes) {
      expect(out, contains(p.usage));
    }
    for (final String t in <String>[...askTables.keys, ...diagTables.keys]) {
      expect(out, contains('  $t('));
    }
    expect(out, contains('The insights_ tables run the Insights engine'));
    expect(await probe(''), contains('Probes:'));
    expect(await probe('frobnicate'), contains('No probe "frobnicate"'));
  });

  group('sql', () {
    test('reads the journal and the console tables together', () async {
      final String out = await probe(
        'sql: select h.name, count(*) as n from entries e '
        'join habits h on h.id = e.habit_id group by h.name order by h.name',
      );
      expect(out, contains('coffee  80'));
      expect(out, contains('wine    40'));
      expect(out, contains('(2 rows)'));

      final String fields = await probe(
        'sql: select e.code, f.name, f.number from events e join event_fields '
        "f using (run, seq) where e.area = 'watch' order by f.name",
      );
      expect(fields, contains('watch.start.timeout  ms'));
      expect(fields, contains('8000'));

      final String ids = await probe(
        'select i.doc_id, h.name from habit_ids i join habits h using (id) '
        'order by i.id',
      );
      expect(ids, contains('wine'));

      expect(
        await probe("sql: select value from settings where name = 'theme'"),
        contains('terminal'),
      );
      expect(
        await probe(
          "sql: select count(*) from health_days where metric = 'sleepAsleep'",
        ),
        contains('80'),
      );
      expect(
        await probe('sql: select reason, entangled_with from refusals'),
        contains('entangled'),
      );
      expect(
        await probe('sql: select metric, lag_days from findings'),
        contains('stepCount'),
      );
      expect(
        await probe(
          "sql: select value from watch_link where name = 'summary.seconds'",
        ),
        contains('1800'),
      );
      expect(
        await probe("sql: select value from scheduler where name = 'allowed'"),
        contains('0'),
      );
      expect(
        await probe('sql: select text from day_notes'),
        contains('long day'),
      );
    });

    test('lists a running plan and one put off', () async {
      final ExperimentPlan plan = ExperimentPlan(
        habitId: 'wine',
        metricId: 'sleepAsleep',
        lagDays: 1,
        seed: 1,
        weekStarts: <DateTime>[addDays(today, -6), addDays(today, 1)],
        finding: (effect: -25, low: -32, high: -18),
      );
      final String out = await probe(
        'sql: select state, habit_id, plan_key, put_off_until from '
        'experiments order by state',
        snapshot(
          experiments: ExperimentStore(
            active: plan,
            dismissed: <String, DateTime>{
              'coffee/sleepAsleep/less': addDays(today, 20),
            },
          ),
        ),
      );
      expect(out, contains('putOff'));
      expect(out, contains('2027-01-04'));
      expect(out, contains('running  1'));
    });

    test('refuses anything but one read', () async {
      for (final String sql in <String>[
        "insert into settings values ('a', 'b')",
        'delete from events',
        "update settings set value = 'x'",
        'drop table events',
        'create table t (a)',
        'pragma table_info(events)',
        "attach database ':memory:' as other",
        'select 1; select 2',
        'explain select * from events',
        'select * from sqlite_master',
        "select load_extension('x')",
        'select randomblob(10)',
      ]) {
        expect(await probe('sql: $sql'), contains('Refused ('), reason: sql);
      }
    });

    test('Ask\'s databases hold none of the console\'s tables', () {
      for (final bool figures in <bool>[false, true]) {
        final JournalDb db = JournalDb.build(
          vices: <Vice>[habit('wine', 0)],
          entries: journal,
          notes: const <DayNote>[],
          today: today,
          figuresOnly: figures,
        );
        try {
          for (final String t in diagTables.keys) {
            expect(
              db.run('select count(*) from $t'),
              isA<AskRefused>(),
              reason: '$t, figures only $figures',
            );
          }
        } finally {
          db.close();
        }
      }
      expect(
        () => JournalDb.build(
          vices: const <Vice>[],
          entries: const <ViceActivity>[],
          notes: const <DayNote>[],
          today: today,
          figuresOnly: true,
          diag: const <String, List<List<Object?>>>{},
        ),
        throwsArgumentError,
      );
    });
  });

  test('explain experiments says why each finding has a plan or not', () async {
    final String out = await probe('explain experiments');
    expect(out, contains('Insights: as shown in this launch; 2 findings'));
    expect(out, contains('no plan: sameDay'));
    expect(out, contains('none from 18:00'));
    expect(out, contains('Suggested:'));
    expect(out, contains('Adherence used:'));
    // A finding can't be suggested while a plan runs.
    final String running = await probe(
      'explain experiments',
      snapshot(
        experiments: ExperimentStore(
          active: ExperimentPlan(
            habitId: 'coffee',
            metricId: 'sleepAsleep',
            lagDays: 1,
            seed: 1,
            weekStarts: <DateTime>[addDays(today, 1)],
            finding: (effect: -5, low: -9, high: -1),
          ),
        ),
      ),
    );
    expect(running, contains('nothing else is suggested until it ends'));
    expect(running, contains('Suggested: none.'));
  });

  test('explain finding shows findings, refusals and the plan', () async {
    final String wine = await probe('explain finding 1 sleepAsleep');
    expect(wine, contains('Habit: #1 wine, id wine.'));
    expect(wine, contains('Findings shown:'));
    expect(wine, contains('Plan for use, lag 1: none from 18:00'));
    final String coffee = await probe('explain finding coffee sleepAsleep');
    expect(coffee, contains('Refused:'));
    expect(coffee, contains('entangled'));
    expect(coffee, contains('#1 wine'));
    expect(
      await probe('explain finding wine heartRate'),
      contains('Neither a finding nor a refusal'),
    );
    expect(
      await probe('explain finding tea sleepAsleep'),
      contains('No habit "tea"'),
    );
    expect(await probe('explain finding'), contains('Usage:'));
  });

  group('the Insights trace', () {
    // The engine run again, traced, on the console's own journal and sleep.
    Map<String, Object?> traced() => <String, Object?>{
      'status': 'traced',
      ...insightsTraceJson(
        traceInsights(
          InsightsInput.from(
            activities: journal,
            health: <DailyOutcome>[
              for (final MapEntry<DateTime, double> e in asleep.entries)
                DailyOutcome(e.key, 'sleepAsleep', e.value),
            ],
            today: today,
          ),
        ),
        names: TraceNames(habitOrder: <String>['wine', 'coffee']),
      ),
    };

    ConsoleSnapshot withTrace(
      Map<String, Object?> trace, {
      void Function()? asked,
    }) {
      final ConsoleSnapshot s = snapshot();
      return ConsoleSnapshot(
        version: s.version,
        build: s.build,
        now: s.now,
        today: s.today,
        vices: s.vices,
        entries: s.entries,
        notes: s.notes,
        insights: s.insights,
        insightsFrom: s.insightsFrom,
        insightsTrace: () async {
          asked?.call();
          return trace;
        },
      );
    }

    test('every key of a comparison has a column or is left out', () {
      final List<Object?> comparisons =
          traced()['comparisons']! as List<Object?>;
      expect(comparisons, isNotEmpty);
      for (final Object? c in comparisons) {
        for (final String k in (c! as Map<String, Object?>).keys) {
          expect(
            consoleTraceKeys.contains(k) || consoleTraceSkipped.contains(k),
            isTrue,
            reason: k,
          );
        }
      }
    });

    test('sql over the insights_ tables runs the trace, others do not', () async {
      int asked = 0;
      final ConsoleSnapshot s = withTrace(traced(), asked: () => asked++);
      await probe('sql: select count(*) as n from events', s);
      expect(asked, 0);
      final String tests = await probe(
        "sql: select habit_id, metric, kind, lag_days, status, stopped_at from insights_tests where metric = 'sleepAsleep' and lag_days = 1 and kind = 'use' order by habit_id",
        s,
      );
      expect(asked, 1);
      expect(tests, contains('sleepAsleep'));
      expect(tests, isNot(contains('Insights trace:')));
      expect(tests, isNot(contains('Refused')));
      final String gates = await probe(
        'sql: select count(*) as n, sum(pass) as passed from insights_gates',
        s,
      );
      expect(gates, isNot(contains('Refused')));
      expect(
        await probe('sql: select stage, ms from insights_stages', s),
        contains('total'),
      );
      expect(
        await probe('sql: select count(*) from insights_families', s),
        isNot(contains('Refused')),
      );
      final String notRun = await probe(
        'sql: select count(*) from insights_tests',
        withTrace(<String, Object?>{'status': 'notRun'}),
      );
      expect(notRun, contains('Insights trace: notRun'));
    });

    test(
      'explain finding reads the trace when the report has neither',
      () async {
        final String out = await probe(
          'explain finding wine heartRate',
          withTrace(traced()),
        );
        expect(out, contains('Neither a finding nor a refusal'));
        expect(out, contains('made no comparison of the two'));
      },
    );
  });

  test('coach packet shows the parts, one part, or all of it', () async {
    final Map<String, Object?> packet = <String, Object?>{
      'v': 7,
      'triggers': <String>['message'],
      'profile': <String, Object?>{'age': 36},
    };
    final ConsoleSnapshot s = snapshot(packet: packet);
    final String parts = await probe('coach packet', s);
    expect(parts, contains('without words or photos'));
    expect(
      parts,
      contains('Not loaded, so sent as none or defaults: household.'),
    );
    expect(parts, contains('profile   1 keys'));
    expect(await probe('coach packet profile', s), contains('"age": 36'));
    expect(await probe('coach packet all', s), contains('"triggers": ['));
    expect(await probe('coach packet nope', s), contains('No part "nope"'));
    expect(await probe('coach packet'), contains('No packet'));
  });

  test('coach workouts shows each row, what is stored and the last '
      'records', () async {
    HealthWorkout row(
      DateTime start,
      int minutes,
      String activity, {
      bool own = false,
    }) => HealthWorkout(
      start: start,
      end: start.add(Duration(minutes: minutes)),
      activity: activity,
      own: own,
    );
    final CoachWorkoutsRead read = CoachWorkoutsRead(
      health: CoachHealthRead.ok,
      since: DateTime(2026, 12),
      rows: <HealthWorkout>[
        row(DateTime(2026, 12, 10, 8), 30, 'walking'),
        row(DateTime(2026, 12, 12, 10), 45, 'strength training', own: true),
        row(DateTime(2026, 12, 15, 7), 40, 'hiking'),
      ],
      state: CoachState(
        takenOverAt: DateTime(2026, 12),
        closedThrough: DateTime(2026, 12, 14),
        nextWorkout: 2,
        workouts: <WorkoutRecord>[
          WorkoutRecord(
            id: 'w1',
            start: DateTime(2026, 12, 10, 8),
            minutes: 30,
            activity: 'walking',
          ),
        ],
      ),
      logs: <LogFact>[
        LogFact(
          day: DateTime(2026, 12, 12),
          key: 'k',
          outcome: SessionOutcome.done,
          loggedAt: DateTime(2026, 12, 12, 11),
        ),
      ],
      access: HealthRequestStatus.unnecessary,
    );
    final String out = await probe(
      'coach workouts',
      snapshot(
        workouts: read,
        moreEvents: <DiagEvent>[
          event(DiagCode.coachOpen, 3, <String, Object>{
            'by': CoachOpenBy.message,
            'outcome': CoachOpenOutcome.unchanged,
            'health': CoachHealthRead.ok,
            'rows': 3,
            'own': 1,
            'fresh': 0,
          }),
        ],
      ),
    );
    expect(out, contains('Health read: ok, 3 rows, 1 Penchant\'s own'));
    expect(out, contains('HealthKit access: unnecessary'));
    expect(out, contains('Window: from 2026-12-01 00:00:00'));
    expect(out, contains('nextWorkout 2, 1 stored'));
    final List<String> lines = out.split('\n');
    String line(String has) => lines.firstWhere((String l) => l.contains(has));
    expect(
      line('2026-12-10 08:00:00  walking'),
      matches(RegExp(r'30\s+no\s+yes\s+no$')),
    );
    expect(line('strength training'), matches(RegExp(r'yes\s+own\s+yes$')));
    expect(line('hiking'), matches(RegExp(r'40\s+no\s+no\s+no$')));
    expect(line('w1 '), contains('walking'));
    expect(
      out,
      contains('by message · fresh 0 · health ok · outcome unchanged'),
    );
    expect(out, contains('(the last 1 of 1)'));
    expect(await probe('coach workouts'), contains('Not on this device.'));
  });

  test('health coverage counts days and shows no value', () async {
    final String out = await probe('health coverage');
    expect(out, contains('"generation":3'));
    expect(out, contains('sleepAsleep'));
    expect(out, contains('80'));
    expect(out, isNot(contains('431.5')));
  });

  test('events filters by area and counts', () async {
    final String out = await probe('events watch 5');
    expect(out, contains('watch.start.timeout'));
    expect(out, contains('ms 8000 · session s1'));
    expect(out, isNot(contains('health.sync')));
    expect(out, contains('(1 of 1 events, newest first)'));
    expect(await probe('events 1'), contains('(1 of 2 events'));
    expect(await probe('events bogus'), contains('No area "bogus"'));
  });

  test('a long table says how many rows it left out', () {
    final String out = consoleTable(
      <String>['n'],
      <List<Object?>>[
        for (int i = 0; i < 250; i++) <Object?>[i],
      ],
    );
    expect(out, endsWith('(250 rows; the first 200 shown)'));
    expect(out.split('\n').length, 203);
    expect(consoleCell(0.123456), '0.1235');
    expect(consoleCell(2.0), '2');
    expect(consoleCell('x' * 100).length, consoleMaxCell);
  });
}
