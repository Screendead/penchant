// What leaves the device for a coach turn (lib/train/coach/turn.dart), switch
// by switch: Health and habits go only while their switches are on, the
// day-by-day Health series only once the person agreed to the words naming
// them, and "Let the coach run my plan" changes when a turn goes, never what
// it holds. The all-on request is functions/coach_talk_fixture.json's
// `request`, which functions/coach_talk.test.js feeds the server's
// allowlist. UPDATE_COACH_REQUEST=1 writes it after a deliberate change.

import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/turn.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';

const String _fixturePath = 'functions/coach_talk_fixture.json';

// A Tuesday evening.
final DateTime now = DateTime(2026, 12, 8, 18, 30);

final CoachMenu menu = CoachMenu(const <MenuItem>[
  MenuItem(
    id: 'goblet-squat-db',
    name: 'Goblet squat',
    variantClass: VariantClass.strength,
    needs: <Equipment>{Equipment.dumbbells},
  ),
  MenuItem(id: 'walk', name: 'Walk', variantClass: VariantClass.cardio),
]);

TrainingProfile profile({bool health = false, int seen = 0}) => TrainingProfile(
  weekSetAt: DateTime(2026, 11, 2),
  startedOn: DateTime(2026, 11, 2),
  birthYear: 1987,
  startWeek: 2,
  restingHr: 57,
  bodyKg: 81.5,
  equipment: const <Equipment>{Equipment.dumbbells},
  coachSeesHealth: health,
  coachHealthSeen: seen,
);

CoachState state({bool habits = false, bool runsPlan = false}) => CoachState(
  runsPlan: runsPlan,
  seesHabits: habits,
  intake: IntakeState(
    answers: <String, IntakeAnswer>{
      'push.overall': IntakeAnswer(at: DateTime(2026, 12, 1), number: 9),
    },
  ),
  memory: <MemoryNote>[
    MemoryNote(
      id: 'm1',
      note: 'Left knee clicks.',
      topic: MemoryTopic.injury,
      at: DateTime(2026, 12, 1),
    ),
  ],
  workouts: <WorkoutRecord>[
    WorkoutRecord(
      id: 'w1',
      start: DateTime(2026, 12, 6, 9, 15),
      minutes: 48,
      activity: 'Cycling',
      km: 18.44,
      avgHr: 131,
      credit: WorkoutCredit.bonus,
    ),
  ],
  commitments: <Commitment>[
    Commitment(
      id: 'k1',
      what: 'Two runs before Sunday.',
      made: DateTime(2026, 12, 7),
      by: DateTime(2026, 12, 13),
      measure: CommitMeasure.workouts,
      target: 2,
    ),
  ],
);

final List<SessionLog> logs = <SessionLog>[
  SessionLog(
    id: 'log-secret-id',
    sessionKey: 'n-w02-str-a',
    plannedFor: DateTime(2026, 12, 7),
    outcome: SessionOutcome.done,
    loggedAt: DateTime(2026, 12, 7, 19),
    effort: 14,
    feltAfter: Felt.good,
    note: 'Squats felt heavy.',
    results: <SetLog>[
      SetLog(step: 4, reps: 10, kg: 16),
      SetLog(step: 4, reps: 9, kg: 16),
      SetLog(step: 7, seconds: 35),
    ],
  ),
];

const Readiness readiness = Readiness(ReadinessLevel.easy, <String>[
  'You slept less than six hours.',
]);

final CoachHealthShare health = CoachHealthShare(
  hrvMs: 47,
  hrvMsLastWeek: 52,
  restingHr: 63,
  restingHrLastWeek: 61,
  sleepHours: 5.5,
  sleepHoursLastWeek: 6.75,
  vo2Max: 33.4,
  vo2MaxBefore: 33.1,
  steps: <DateTime, double>{
    DateTime(2026, 12, 7): 12345,
    DateTime(2026, 12, 8): 4021,
  },
  workoutMinutes: <DateTime, double>{DateTime(2026, 12, 7): 42},
);

Timestamp _at(DateTime d) => Timestamp.fromDate(d);

final List<Vice> vices = <Vice>[
  // Newest first, as the query returns them.
  Vice(
    id: 'v-archived',
    name: 'Old habit',
    unit: Unit.item,
    ownerID: 'u',
    createdAt: _at(DateTime(2026, 10, 1)),
    archived: true,
  ),
  Vice(
    id: 'v-coffee',
    name: 'Coffee \u200D☕',
    unit: Unit.drink,
    unitLabel: 'cups',
    ownerID: 'u',
    createdAt: _at(DateTime(2026, 12, 6, 8)),
    archived: false,
  ),
  Vice(
    id: 'v-locked',
    name: '',
    unit: Unit.item,
    ownerID: 'u',
    createdAt: _at(DateTime(2026, 9, 1)),
    archived: false,
    locked: true,
  ),
  Vice(
    id: 'v-beer',
    name: 'Beer',
    unit: Unit.drink,
    ownerID: 'u',
    createdAt: _at(DateTime(2026, 9, 1)),
    archived: false,
  ),
];

final List<ViceActivity> activities = <ViceActivity>[
  for (final (String vice, DateTime at, int q, double? amount)
      in <(String, DateTime, int, double?)>[
        ('v-beer', DateTime(2026, 12, 6, 21), 2, null),
        ('v-beer', DateTime(2026, 12, 6, 23), 1, null),
        ('v-beer', DateTime(2026, 11, 1, 20), 5, null),
        ('v-coffee', DateTime(2026, 12, 8, 7), 2, 1.5),
        ('v-archived', DateTime(2026, 12, 8, 7), 1, null),
      ])
    ViceActivity(
      id: 'a-${at.millisecondsSinceEpoch}',
      viceID: vice,
      quantity: q,
      amount: amount,
      ownerID: 'u',
      createdAt: _at(at),
      note: 'secret note',
      triggers: const <String>['stress'],
      urge: 7,
    ),
];

final List<CoachHabitShare> habits = coachHabitShares(
  habits: vices,
  activities: activities,
  today: now,
);

Map<String, Object?> request({
  bool shareHealth = false,
  int seen = 0,
  bool shareHabits = false,
  bool runsPlan = false,
}) {
  final TrainingProfile p = profile(health: shareHealth, seen: seen);
  final Map<String, Object?> r = coachTurnRequest(
    triggers: const <CoachTrigger>[CoachTrigger.message],
    text: 'Skipping today, wiped out.',
    now: now,
    profile: p,
    state: state(habits: shareHabits, runsPlan: runsPlan),
    upcoming: upcoming(
      profile: p,
      logs: logs,
      readiness: readiness,
      now: now,
      days: planAheadDays + 1,
    ),
    readiness: readiness,
    logs: logs,
    chat: <CoachMessage>[
      CoachMessage(
        role: MessageRole.person,
        at: DateTime(2026, 12, 7, 19),
        text: 'Done.',
      ),
    ],
    outcomes: const <ActionOutcome>[
      ActionOutcome(
        type: 'move_session',
        applied: true,
        summary: 'Moved Strength A to Thursday’s slot…',
      ),
      ActionOutcome(type: 'swap_exercise', applied: false, reason: 'off_menu'),
    ],
    menu: menu,
    mealGuide: const <String>['Protein 104-143 g.'],
    week: 6,
    weeks: 12,
    // Always given: the request alone decides from the switches.
    health: health,
    habits: habits,
  );
  return jsonDecode(jsonEncode(r)) as Map<String, Object?>;
}

Map<String, Object?> without(Map<String, Object?> m, String key) =>
    <String, Object?>{...m}..remove(key);

Set<String> keys(Object? m) => (m! as Map<String, Object?>).keys.toSet();

void main() {
  const Set<String> always = <String>{
    'v',
    'triggers',
    'text',
    'now',
    'profile',
    'intake',
    'memory',
    'plan',
    'logs',
    'ledger',
    'stats',
    'records',
    'meals',
    'chat',
    'refused',
    'applied',
    'commitments',
    'menu',
  };

  test('with every switch off: no Health, no habits', () {
    final Map<String, Object?> off = request();
    expect(off.keys.toSet(), always);
    final String sent = jsonEncode(off);
    for (final String leak in <String>[
      'You slept',
      '1987',
      'log-secret-id',
      'Beer',
      'Coffee',
      'secret note',
      'stress',
      '12345',
      '33.4',
    ]) {
      expect(sent, isNot(contains(leak)), reason: leak);
    }
    expect(sent, isNot(contains('"ownerID"')));
    expect((off['plan']! as Map<String, Object?>)['readiness'], 'easy');
  });

  test('Health on under the old words: the weekly summary alone', () {
    final Map<String, Object?> on = request(shareHealth: true);
    expect(keys(on['health']), <String>{
      'hrvMs',
      'restingHr',
      'sleepHours',
      'vo2Max',
    });
    expect(without(on, 'health'), request());
  });

  test('Health on after agreeing to the new words: adds the two series', () {
    final Map<String, Object?> on = request(
      shareHealth: true,
      seen: coachHealthSeriesWords,
    );
    final Map<String, Object?> h = on['health']! as Map<String, Object?>;
    expect(h.keys.toSet(), <String>{
      'hrvMs',
      'restingHr',
      'sleepHours',
      'vo2Max',
      'steps',
      'workoutMinutes',
    });
    expect(h['steps'], <Object?>[
      <String, Object?>{'date': '2026-12-07', 'value': 12345},
      <String, Object?>{'date': '2026-12-08', 'value': 4021},
    ]);
    expect(h['workoutMinutes'], <Object?>[
      <String, Object?>{'date': '2026-12-07', 'value': 42},
    ]);
    expect(without(on, 'health'), request());
    expect(jsonEncode(on), isNot(contains('istance')));
  });

  test('habits on: daily totals by habit, and nothing else of an entry', () {
    final Map<String, Object?> on = request(shareHabits: true);
    expect(without(on, 'habits'), request());
    final List<Object?> sent = on['habits']! as List<Object?>;
    for (final Object? h in sent) {
      expect(keys(h), <String>{'name', 'unit', 'days'});
      for (final Object? d in (h! as Map<String, Object?>)['days']! as List) {
        expect(keys(d), <String>{'date', 'total'});
      }
    }
    final String json = jsonEncode(sent);
    for (final String leak in <String>[
      'secret note',
      'stress',
      'Old habit',
      'v-',
      'urge',
    ]) {
      expect(json, isNot(contains(leak)), reason: leak);
    }
    expect(json, isNot(contains('\u200D')));
  });

  test('Health on after agreeing to the workout words: adds the workouts', () {
    final Map<String, Object?> on = request(
      shareHealth: true,
      seen: coachHealthWords,
    );
    expect(
      without(on, 'workouts'),
      request(shareHealth: true, seen: coachHealthSeriesWords),
    );
    expect(on['workouts'], <Object?>[
      <String, Object?>{
        'id': 'w1',
        'date': '2026-12-06',
        'time': '09:15',
        'activity': 'Cycling',
        'minutes': 48,
        'km': 18.4,
        'avgHr': 131,
        'planned': false,
        'credit': 'bonus',
      },
    ]);
    expect(request(seen: coachHealthWords), request());
  });

  test('running the plan changes when a turn goes, and says so', () {
    Map<String, Object?> plain(Map<String, Object?> r) => <String, Object?>{
      ...r,
      'plan': without(r['plan']! as Map<String, Object?>, 'runsPlan'),
    };
    expect(plain(request(runsPlan: true)), plain(request()));
    expect(
      (request(runsPlan: true)['plan']! as Map<String, Object?>)['runsPlan'],
      isTrue,
    );
    expect(
      plain(
        request(
          runsPlan: true,
          shareHealth: true,
          seen: coachHealthWords,
          shareHabits: true,
        ),
      ),
      plain(
        request(shareHealth: true, seen: coachHealthWords, shareHabits: true),
      ),
    );
  });

  test('every switch on is the request the server’s allowlist takes', () {
    final Map<String, Object?> all = request(
      runsPlan: true,
      shareHealth: true,
      seen: coachHealthWords,
      shareHabits: true,
    );
    final File file = File(_fixturePath);
    final Map<String, Object?> fixture =
        jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    if (Platform.environment['UPDATE_COACH_REQUEST'] == '1') {
      fixture['request'] = all;
      file.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(fixture)}\n',
      );
    }
    expect(all, fixture['request']);
  });

  group('coachText', () {
    // functions/coach_talk.js refuses the whole request over one of these.
    final RegExp control = RegExp(r'[\p{Cc}\p{Cf}]', unicode: true);

    test('drops control and format characters, keeps line breaks', () {
      const String typed =
          'Knee\u200B sore\u202E\r\nskip\tlegs\u0007\rok \u{1F468}\u200D\u{1F469}';
      final String out = coachText(typed, 1000, lines: true)!;
      expect(out, 'Knee sore\nskiplegs\nok \u{1F468}\u{1F469}');
      expect(control.hasMatch(out.replaceAll('\n', '')), isFalse);
    });

    test('a one-line field turns breaks into spaces', () {
      expect(coachText('Bad knee\nleft side\u00AD', 200), 'Bad knee left side');
    });

    test('cuts after cleaning, never inside a surrogate pair', () {
      expect(coachText('\u200Babc', 3), 'abc');
      expect(coachText('ab\u{1F4AA}', 3), 'ab');
      expect(coachText(null, 3), isNull);
    });
  });

  group('coachHabitShares', () {
    test('unarchived habits this device can read, oldest first', () {
      expect(
        <String>[for (final CoachHabitShare h in habits) h.name],
        <String>['Beer', 'Coffee \u200D☕'],
      );
      expect(habits.first.unit, 'drinks');
      expect(habits.last.unit, 'cups');
    });

    test(
      '28 days to today, 0 on a day with none, from the day it was made',
      () {
        final CoachHabitShare beer = habits.first;
        expect(beer.days.length, habitDays);
        expect(beer.days.keys.first, DateTime(2026, 11, 11));
        expect(beer.days.keys.last, DateTime(2026, 12, 8));
        expect(beer.days[DateTime(2026, 12, 6)], 3);
        expect(beer.days[DateTime(2026, 12, 7)], 0);
        final CoachHabitShare coffee = habits.last;
        expect(coffee.days.keys.first, DateTime(2026, 12, 6));
        expect(coffee.days[DateTime(2026, 12, 8)], 1.5);
      },
    );

    test('totals are bounded and names carry no format characters', () {
      final Map<String, Object?> j = CoachHabitShare(
        name: 'Wine\u200B\u0007${'x' * 80}',
        unit: 'glasses',
        days: <DateTime, double>{
          DateTime(2026, 12, 7): 2e9,
          DateTime(2026, 12, 8): double.nan,
        },
      ).toJson();
      expect((j['name']! as String).length, 60);
      expect(j['name'], startsWith('Winexxx'));
      expect(j['days'], <Object?>[
        <String, Object?>{'date': '2026-12-07', 'total': 1000000},
        <String, Object?>{'date': '2026-12-08', 'total': 0},
      ]);
    });
  });
}
