// What leaves the device for a coach turn (lib/train/coach/turn.dart), switch
// by switch: Health and habits go only while their switches are on, the
// day-by-day Health series only once the person agreed to the words naming
// them, and "Let the coach run my plan" changes when a turn goes, never what
// it holds. The all-on request is functions/coach_talk_fixture.json's
// `request`, which functions/coach_talk.test.js feeds the server's
// allowlist. UPDATE_COACH_REQUEST=1 writes it after a deliberate change.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/coach_mood.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/turn.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';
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
  // Two handles of 2 kg sharing four 1.25 kg and four 2.5 kg plates.
  kit: const KitLoads(
    db: PlateRack(
      handleKg: 2,
      handles: 2,
      plates: <Plates>[(kg: 1.25, count: 4), (kg: 2.5, count: 4)],
    ),
  ),
);

CoachState state({
  bool habits = false,
  int habitsWords = coachHabitsWords,
  bool runsPlan = false,
  bool calendar = false,
  bool block = false,
  bool mood = false,
  int moodWords = coachMoodWords,
}) => CoachState(
  runsPlan: runsPlan,
  seesHabits: habits,
  habitsWords: habits ? habitsWords : 0,
  seesCalendar: calendar,
  seesMood: mood,
  moodWords: mood ? moodWords : 0,
  block: block ? trainingBlock : null,
  retestResults: block
      ? <RetestResult>[
          RetestResult(
            retest: 't1',
            title: 'Timed 5 km walk-run',
            measure: RetestMeasure.minutes,
            day: DateTime(2026, 12, 8),
            value: 34.5,
            at: DateTime(2026, 12, 8, 19),
          ),
        ]
      : const <RetestResult>[],
  intake: IntakeState(
    answers: <String, IntakeAnswer>{
      'push.overall': IntakeAnswer(at: DateTime(2026, 12, 1), number: 9),
      // Answered before body.sex said male, so no longer asked or sent.
      'body.cycle': IntakeAnswer(
        at: DateTime(2026, 11, 1),
        choices: const <String>['Regular'],
      ),
      'body.sex': IntakeAnswer(
        at: DateTime(2026, 12, 1),
        choices: const <String>[sexMale],
      ),
      'health.hrMeds': IntakeAnswer(at: DateTime(2026, 12, 1), yes: true),
      'goals.sport': IntakeAnswer(
        at: DateTime(2026, 12, 1),
        choices: const <String>['Swimming', 'A racket sport'],
      ),
      'diet.pattern': IntakeAnswer(at: DateTime(2026, 12, 1), skipped: true),
      'style.tone': IntakeAnswer(
        at: DateTime(2026, 12, 1),
        choices: const <String>['Warm: encouraging and kind'],
      ),
      'style.skip': IntakeAnswer(
        at: DateTime(2026, 12, 1),
        choices: const <String>[skipLetGo],
      ),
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

final List<SessionLog> _logs = <SessionLog>[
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
    heart: SessionHeart(
      minutes: 31,
      avgBpm: 138,
      maxBpm: 171,
      below: 4,
      within: 16,
      above: 11,
    ),
    feedback: const SessionFeedback(
      enjoy: 4,
      load: LoadFeel.hard,
      steps: <StepFeedback>[(step: 4, feel: StepFeel.hard)],
      pain: <PainArea>[PainArea.knee],
      blockers: <Blocker>[Blocker.sleep],
      next: NextWish.less,
    ),
    breaches: const <BreachRecord>[
      BreachRecord(
        kind: BreachKind.hrHigh,
        step: 4,
        value: 171,
        verdict: BreachVerdict.rest,
        by: BreachBy.coach,
      ),
      BreachRecord(
        kind: BreachKind.repsLow,
        step: 4,
        value: 5,
        verdict: BreachVerdict.carryOn,
        by: BreachBy.device,
      ),
    ],
    startedAt: DateTime(2026, 12, 7, 18, 20),
    timeline: const <StepMark>[
      StepMark(step: 0, atSec: 0),
      StepMark(step: 4, atSec: 300),
      StepMark(step: 4, atSec: 345, rest: true),
    ],
  ),
];

const Readiness readiness = Readiness(ReadinessLevel.easy, <String>[
  'You slept less than six hours.',
]);

final TrainingBlock trainingBlock = TrainingBlock(
  start: DateTime(2026, 12, 7),
  weeks: 10,
  goal: 'Run 5 km in under 30 minutes.',
  phases: const <BlockPhase>[
    BlockPhase(weeks: 4, name: 'Base', focus: 'Easy miles, form.'),
    BlockPhase(weeks: 4, name: 'Build', focus: 'Intervals, heavier legs.'),
    BlockPhase(weeks: 2, name: 'Peak', focus: 'Race pace.'),
  ],
  retests: <Retest>[
    Retest(
      id: 't1',
      day: DateTime(2026, 12, 8),
      title: 'Timed 5 km walk-run',
      measure: RetestMeasure.minutes,
    ),
    Retest(
      id: 't2',
      day: DateTime(2027, 2, 12),
      title: 'Timed 5 km walk-run',
      measure: RetestMeasure.minutes,
    ),
  ],
  setAt: DateTime(2026, 12, 7, 9),
);

const List<CoachFinding> findings = <CoachFinding>[
  CoachFinding(
    habit: 'Beer',
    outcome: 'heartRateVariabilitySDNN',
    kind: 'use',
    lagDays: 1,
    effect: -6.25,
    low: -9.1,
    high: -3.4,
    unit: 'ms',
    days: 88,
    pValue: 0.00123,
    statement:
        'On days after Beer, your heart rate variability averages 6 ms lower.',
  ),
  CoachFinding(
    habit: 'Beer',
    outcome: 'trainMissed',
    kind: 'use',
    lagDays: 1,
    effect: 31,
    low: 12,
    high: 50,
    unit: 'percentage points',
    days: 30,
    pValue: 0.004,
    statement:
        'On days after Beer, your share of Train sessions skipped or cut '
        'short averages 31 percentage points higher.',
  ),
  CoachFinding(
    habit: 'Beer',
    outcome: 'respiratoryRate',
    kind: 'use',
    lagDays: 1,
    effect: 0.4,
    low: 0.2,
    high: 0.6,
    unit: 'breaths a minute',
    days: 88,
    pValue: 0.01,
    statement: 'Not one the coach hears of.',
  ),
];

final List<BusySpan> busy = <BusySpan>[
  (start: DateTime(2026, 12, 9, 9), end: DateTime(2026, 12, 9, 10)),
  (start: DateTime(2026, 12, 9, 9, 30), end: DateTime(2026, 12, 9, 12)),
  (start: DateTime(2026, 12, 8, 17), end: DateTime(2026, 12, 8, 19)),
  (start: DateTime(2026, 12, 30, 9), end: DateTime(2026, 12, 30, 10)),
];

Mood _mood(
  String id,
  DateTime at, {
  List<MoodFeeling> feelings = const <MoodFeeling>[],
  bool prompted = false,
  bool cantSay = false,
  String? day,
}) => Mood(
  id: id,
  ownerID: 'owner-secret',
  createdAt: Timestamp.fromDate(at),
  content: MoodLog(
    feelings: feelings,
    prompted: prompted,
    promptKind: prompted ? MoodPromptKind.checkIn : null,
    promptedAt: prompted ? at : null,
    odds: prompted ? 0.37 : null,
    cantSay: cantSay,
    span: day == null ? MoodSpan.now : MoodSpan.today,
    day: day,
    about: const <String>['work', 'habit:vice-secret'],
    activityID: prompted ? null : 'activity-secret',
    zone: 'Europe/London',
  ),
);

// The device's mood records over the window the coach reads: logs placed on
// the day they count on, a miss and a locked document never sent.
final List<CoachMoodDay> mood = coachMoodDays(<Mood>[
  _mood(
    'm1',
    DateTime(2026, 12, 8, 9, 10),
    prompted: true,
    feelings: const <MoodFeeling>[
      MoodFeeling(
        family: 'fear',
        strength: 4,
        word: 'anxious',
        touch: MoodTouch(0.42, 0.31),
      ),
    ],
  ),
  _mood(
    'm2',
    DateTime(2026, 12, 8, 13),
    feelings: const <MoodFeeling>[
      MoodFeeling(family: 'joy', word: 'content'),
      MoodFeeling(family: 'fear', word: 'anxious'),
    ],
  ),
  // Today overall for Monday, written after midnight.
  _mood(
    'm3',
    DateTime(2026, 12, 8, 0, 40),
    day: '2026-12-07',
    feelings: const <MoodFeeling>[MoodFeeling(family: 'flat', strength: 2)],
  ),
  _mood('m4', DateTime(2026, 12, 7, 20), cantSay: true, prompted: true),
  // Fifteen days back: outside the window.
  _mood(
    'm5',
    DateTime(2026, 11, 24, 12),
    feelings: const <MoodFeeling>[MoodFeeling(family: 'joy', word: 'happy')],
  ),
  Mood(
    id: 'miss',
    ownerID: 'owner-secret',
    createdAt: Timestamp.fromDate(DateTime(2026, 12, 8, 11)),
    content: MoodMiss(
      promptKind: MoodPromptKind.checkIn,
      promptedAt: DateTime(2026, 12, 8, 11),
      odds: 0.37,
    ),
  ),
  Mood(
    id: 'locked',
    ownerID: 'owner-secret',
    createdAt: Timestamp.fromDate(DateTime(2026, 12, 8, 12)),
  ),
], now);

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
  bodyKg: <DateTime, double>{
    DateTime(2026, 11, 30): 82.04,
    DateTime(2026, 12, 7): 81.66,
  },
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

final List<AlbumPhoto> album = <AlbumPhoto>[
  AlbumPhoto(
    id: 'f1',
    doc: 'doc-never-sent',
    at: DateTime(2026, 12, 7, 20),
    kind: PhotoKind.label,
    note: 'Skyr tub, back label',
  ),
  AlbumPhoto(id: 'f2', doc: 'doc-never-sent-2', at: now),
];

final Food skyr = Food(
  name: 'Skyr',
  brand: 'Isey',
  unit: FoodUnit.g,
  per100: const Nutrients(<Nutrient, double>{
    Nutrient.kcal: 62,
    Nutrient.proteinG: 11,
    Nutrient.calciumMg: 150,
  }),
  serving: 150,
  pack: 450,
  source: FoodSource.label,
  at: DateTime(2026, 12, 7, 20),
  photo: 'f1',
);

CoachState withFood(CoachState s, {required bool food}) =>
    food ? s.copyWith(foods: <Food>[skyr], album: album, nextPhoto: 3) : s;

LoggedMeal _eaten(String id, DateTime day, String time, List<MealItem> items) =>
    LoggedMeal(
      MealEntry(
        day: day,
        time: time,
        text: 'Skyr and a banana',
        items: items,
        at: day,
      ),
      id: id,
      createdAt: day,
    );

const MealItem _banana = MealItem(
  name: 'Banana',
  amount: 1,
  unit: AmountUnit.serving,
  est: true,
  nutrients: Nutrients(<Nutrient, double>{
    Nutrient.kcal: 107,
    Nutrient.potassiumMg: 422,
  }),
);

final MealItem _tub = MealItem(
  name: 'Skyr',
  saved: true,
  amount: 1,
  unit: AmountUnit.serving,
  est: false,
  nutrients: skyr.nutrientsFor(1, AmountUnit.serving)!,
);

// Newest first, as the log is followed.
final List<LoggedMeal> foodLog = <LoggedMeal>[
  _eaten('meal-never-sent', startOfDay(now), '08:00', <MealItem>[
    _tub,
    _banana,
  ]),
  _eaten('meal-never-sent-2', addDays(startOfDay(now), -1), '08:10', <MealItem>[
    _tub,
  ]),
];

Map<String, Object?> request({
  bool shareHealth = false,
  int seen = 0,
  bool shareHabits = false,
  int habitsWords = coachHabitsWords,
  bool runsPlan = false,
  bool shareCalendar = false,
  bool shareMood = false,
  int moodWords = coachMoodWords,
  bool block = false,
  bool food = false,
  Map<String, Object?>? live,
  List<SessionLog>? withLogs,
}) {
  final TrainingProfile p = profile(health: shareHealth, seen: seen);
  final List<SessionLog> logs = withLogs ?? _logs;
  final Map<String, Object?> r = coachTurnRequest(
    triggers: const <CoachTrigger>[CoachTrigger.message],
    text: 'Skipping today, wiped out.',
    now: now,
    profile: p,
    state: withFood(
      state(
        habits: shareHabits,
        habitsWords: habitsWords,
        runsPlan: runsPlan,
        calendar: shareCalendar,
        block: block,
        mood: shareMood,
        moodWords: moodWords,
      ),
      food: food,
    ),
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
    mealGuide: const <GuideItem>[
      GuideItem(
        GuideTopic.protein,
        'Protein 104-143 g.',
        why: '1.3–1.75 g per kg × your 81.5 kg.',
        wont: 'It won’t make you bigger.',
      ),
    ],
    week: 6,
    weeks: 12,
    // Always given: the request alone decides from the switches.
    health: health,
    habits: habits,
    findings: findings,
    busy: busy,
    mood: mood,
    live: live,
    meals: food ? foodLog : null,
    photos: <(AlbumPhoto, Uint8List)>[
      if (food)
        (
          album.last,
          Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xE0, 0, 0x10]),
        ),
    ],
  );
  return jsonDecode(jsonEncode(r)) as Map<String, Object?>;
}

Map<String, Object?> without(Map<String, Object?> m, String key) =>
    <String, Object?>{...m}..remove(key);

// What a build without `train4` sent of the same food log.
// [intake] as a build before train6 sent it: no answer's date or mark.
Map<String, Object?> _undated(Map<String, Object?> intake) => <String, Object?>{
  ...intake,
  'answers': <Map<String, Object?>>[
    for (final Object? a in intake['answers']! as List<Object?>)
      <String, Object?>{
        for (final MapEntry<String, Object?> e
            in (a! as Map<String, Object?>).entries)
          if (e.key != 'at' && e.key != 'stale') e.key: e.value,
      },
  ],
};

Map<String, Object?> _asTrain3(Map<String, Object?> food) => <String, Object?>{
  ...food,
  'meals': <Object?>[
    for (final Object? m in food['meals']! as List<Object?>)
      <String, Object?>{
        ...m! as Map<String, Object?>,
        'items': <Object?>[
          for (final Object? i
              in (m as Map<String, Object?>)['items']! as List<Object?>)
            <String, Object?>{...i! as Map<String, Object?>}
              ..remove('caffeineMg')
              ..remove('alcoholG'),
        ],
      },
  ],
}..remove('new');

Set<String> keys(Object? m) => (m! as Map<String, Object?>).keys.toSet();

void main() {
  const Set<String> always = <String>{
    'v',
    'caps',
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

  test('an answer whose question no longer applies stays on the device', () {
    final List<Object?> answers =
        (request()['intake']! as Map<String, Object?>)['answers']!
            as List<Object?>;
    final Set<Object?> ids = <Object?>{
      for (final Object? a in answers) (a! as Map<String, Object?>)['id'],
    };
    expect(ids, containsAll(<String>['body.sex', 'health.hrMeds']));
    expect(ids, isNot(contains('body.cycle')));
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

  test('Health on after agreeing to the series words: adds the two series', () {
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

  test('Health on under the workout words: adds the weekly weight trend', () {
    final Map<String, Object?> on = request(
      shareHealth: true,
      seen: coachHealthDetailWords,
    );
    final Map<String, Object?> h = on['health']! as Map<String, Object?>;
    expect(h['bodyKg'], <Object?>[
      <String, Object?>{'weekStart': '2026-11-30', 'meanKg': 82.0},
      <String, Object?>{'weekStart': '2026-12-07', 'meanKg': 81.7},
    ]);
    final Map<String, Object?> older = request(
      shareHealth: true,
      seen: coachHealthSeriesWords,
    );
    expect(
      without(h, 'bodyKg'),
      older['health'],
      reason: 'the weight trend is the only addition',
    );
  });

  test('findings go under the habits words that name them, Health-derived '
      'ones only with Health shared too', () {
    expect(
      request(shareHabits: true, habitsWords: 0).containsKey('findings'),
      isFalse,
    );
    final List<Object?> habitsAlone =
        request(shareHabits: true)['findings']! as List<Object?>;
    expect(
      <Object?>[
        for (final Object? f in habitsAlone)
          (f! as Map<String, Object?>)['outcome'],
      ],
      <String>['trainMissed'],
    );
    final List<Object?> both =
        request(shareHabits: true, shareHealth: true)['findings']!
            as List<Object?>;
    expect(
      <Object?>[
        for (final Object? f in both) (f! as Map<String, Object?>)['outcome'],
      ],
      <String>['heartRateVariabilitySDNN', 'trainMissed'],
    );
    expect(keys(both.first), <String>{
      'habit',
      'outcome',
      'kind',
      'lagDays',
      'effect',
      'low',
      'high',
      'unit',
      'days',
      'pValue',
      'statement',
    });
    expect((both.first! as Map<String, Object?>)['pValue'], 0.0012);
    expect(request().containsKey('findings'), isFalse);
  });

  test('calendar on: busy spans alone, joined and within two weeks', () {
    expect(request().containsKey('calendar'), isFalse);
    final Map<String, Object?> on = request(shareCalendar: true);
    expect(without(on, 'calendar'), request());
    expect(on['calendar'], <String, Object?>{
      'busy': <Object?>[
        <String, Object?>{
          'start': '2026-12-08T18:30',
          'end': '2026-12-08T19:00',
        },
        <String, Object?>{
          'start': '2026-12-09T09:00',
          'end': '2026-12-09T12:00',
        },
      ],
    });
  });

  test('the block and its results go with the plan', () {
    expect(request().containsKey('block'), isFalse);
    final Map<String, Object?> b =
        request(block: true)['block']! as Map<String, Object?>;
    expect(b['week'], 1);
    expect((b['retests']! as List<Object?>).first, <String, Object?>{
      'id': 't1',
      'day': '2026-12-08',
      'title': 'Timed 5 km walk-run',
      'measure': 'minutes',
      'placed': false,
      'result': 34.5,
    });
    expect(b['results'], hasLength(1));
  });

  test('Health on under the workout words: each log adds its heart rate', () {
    final Map<String, Object?> on = request(
      shareHealth: true,
      seen: coachHealthDetailWords,
    );
    final Map<String, Object?> series = request(
      shareHealth: true,
      seen: coachHealthSeriesWords,
    );
    Map<String, Object?> rest(Map<String, Object?> r) =>
        without(without(without(r, 'logs'), 'health'), 'workouts');
    expect(rest(on), rest(series));
    final List<Object?> sent = on['logs']! as List<Object?>;
    expect((sent.single! as Map<String, Object?>)['heart'], <String, Object?>{
      'minutes': 31,
      'avgBpm': 138,
      'maxBpm': 171,
      'belowMin': 4,
      'inMin': 16,
      'aboveMin': 11,
    });
    for (final Map<String, Object?> r in <Map<String, Object?>>[
      request(),
      request(seen: coachHealthWords),
      series,
    ]) {
      expect(jsonEncode(r['logs']), isNot(contains('heart')));
    }
  });

  test('habits on: daily totals by habit, and nothing else of an entry', () {
    final Map<String, Object?> on = request(shareHabits: true, habitsWords: 0);
    expect(without(on, 'habits'), request());
    final List<Object?> sent = on['habits']! as List<Object?>;
    expect(jsonEncode(request(shareHabits: true)), isNot(contains('v-')));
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
      seen: coachHealthDetailWords,
    );
    // Each log's heart and the weight trend come under the same words.
    Map<String, Object?> rest(Map<String, Object?> r) =>
        without(without(without(r, 'workouts'), 'logs'), 'health');
    expect(
      rest(on),
      rest(request(shareHealth: true, seen: coachHealthSeriesWords)),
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

  test('it says what this build reads, and the loads the kit makes', () {
    final Map<String, Object?> off = request();
    expect(off['caps'], <String>[
      'train2',
      'train3',
      'train4',
      'train5',
      'train6',
      'train7',
      'train8',
      'train9',
      'train10',
      'train11',
    ]);
    // One dumbbell may use both pairs of each size; two share them.
    expect(
      (off['profile']! as Map<String, Object?>)['loads'],
      <String, Object?>{
        'db': <num>[2, 4.5, 7, 9.5, 12, 14.5, 17],
        'db2': <num>[2, 4.5, 7, 9.5],
      },
    );
  });

  test('a movement snack is never sent, so it cannot read as the day’s '
      'session', () {
    final SessionLog snack = SessionLog(
      id: 'snack-1',
      sessionKey: 'snack',
      plannedFor: startOfDay(now),
      outcome: SessionOutcome.done,
      startedAt: now.subtract(const Duration(minutes: 4)),
      loggedAt: now,
    );
    expect(
      request(withLogs: <SessionLog>[snack, ..._logs])['logs'],
      request()['logs'],
    );
  });

  test('a log’s feedback goes whatever the switches; a heart rate that '
      'broke a bound only under the words that name it', () {
    Map<String, Object?> log(Map<String, Object?> r) =>
        (r['logs']! as List<Object?>).single! as Map<String, Object?>;
    final Map<String, Object?> off = log(request());
    expect(off['feedback'], <String, Object?>{
      'enjoy': 4,
      'load': 'hard',
      'steps': <Object?>[
        <String, Object?>{'step': 4, 'feel': 'hard'},
      ],
      'pain': <String>['knee'],
      'blockers': <String>['sleep'],
      'next': 'less',
    });
    const Map<String, Object?> reps = <String, Object?>{
      'kind': 'reps_low',
      'step': 4,
      'value': 5,
      'verdict': 'carry_on',
      'by': 'device',
    };
    const Map<String, Object?> heart = <String, Object?>{
      'kind': 'hr_high',
      'step': 4,
      'verdict': 'rest',
      'by': 'coach',
    };
    for (final Map<String, Object?> r in <Map<String, Object?>>[
      request(),
      request(seen: coachHealthLiveWords),
      request(shareHealth: true, seen: coachHealthDetailWords),
    ]) {
      expect(log(r)['breaches'], <Object?>[heart, reps]);
    }
    expect(
      log(request(shareHealth: true, seen: coachHealthLiveWords))['breaches'],
      <Object?>[
        <String, Object?>{...heart, 'value': 171},
        reps,
      ],
    );
    // The timeline is the device's alone.
    for (final String key in <String>['t0', 'tl', 'timeline', 'startedAt']) {
      expect(off.containsKey(key), isFalse, reason: key);
    }
  });

  test('the session under way: its heart rate, and a heart-rate breach, '
      'only under the words that name them', () {
    Map<String, Object?> live(String kind) => <String, Object?>{
      'ref': '2026-12-08/1',
      'step': 0,
      'state': 'paused',
      'sets': <Object?>[
        <String, Object?>{'step': 0, 'reps': 9, 'kg': 12},
      ],
      'hr': <String, Object?>{
        'now': 172,
        'mean30': 170,
        'peak': 174,
        'max': 183,
        'series': <int>[150, 160, 170],
      },
      'breach': <String, Object?>{
        'kind': kind,
        'step': 0,
        'value': 172,
        'high': 155,
        'count': 1,
      },
    };
    for (final (bool health, int seen) in <(bool, int)>[
      (false, 0),
      (false, coachHealthLiveWords),
      (true, coachHealthDetailWords),
    ]) {
      final Map<String, Object?> hr = live('hr_high');
      expect(
        request(shareHealth: health, seen: seen, live: hr)['live'],
        without(without(hr, 'hr'), 'breach'),
        reason: '$health $seen',
      );
      final Map<String, Object?> reps = live('reps_low');
      expect(
        request(shareHealth: health, seen: seen, live: reps)['live'],
        without(reps, 'hr'),
        reason: '$health $seen',
      );
    }
    final Map<String, Object?> hr = live('hr_stop');
    expect(
      request(shareHealth: true, seen: coachHealthLiveWords, live: hr)['live'],
      hr,
    );
  });

  test('mood goes only while shared under the words naming it, as each '
      'day’s numbers and words', () {
    expect(request().containsKey('mood'), isFalse);
    expect(request(shareMood: true, moodWords: 0).containsKey('mood'), isFalse);
    final Map<String, Object?> on = request(shareMood: true);
    expect(without(on, 'mood'), request());
    expect(on['mood'], <String, Object?>{
      'days': <Object?>[
        <String, Object?>{
          'date': '2026-12-07',
          'logs': 2,
          'pleasantness': -0.3,
          'energy': -0.65,
          'words': <String>['flat'],
          'prompted': 0.5,
        },
        <String, Object?>{
          'date': '2026-12-08',
          'logs': 2,
          // Anxious (-0.6, 0.65), then content (0.65, -0.3) with anxious.
          'pleasantness': -0.29,
          'energy': 0.41,
          'words': <String>['anxious', 'content'],
          'prompted': 0.5,
        },
      ],
    });
    final String sent = jsonEncode(on['mood']);
    for (final String leak in <String>[
      'secret',
      'work',
      'habit',
      'touch',
      '0.42',
      '0.37',
      'Europe',
      '09:10',
      'fear',
      'joy',
    ]) {
      expect(sent, isNot(contains(leak)), reason: leak);
    }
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
      shareCalendar: true,
      block: true,
    );
    final File file = File(_fixturePath);
    final Map<String, Object?> fixture =
        jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    // `train11.request` is this build's mood, under the caps of the build
    // that first sent it.
    final Map<String, Object?> train11 = <String, Object?>{
      'caps': requestCaps.sublist(0, requestCaps.indexOf('train11') + 1),
      'mood': request(shareMood: true)['mood'],
    };
    // `request` and `train3.request` are older builds': this one adds its
    // capabilities, and what one_event_test.dart pins of `train4.request`.
    const List<String> added = <String>['caps', 'food', 'album', 'photos'];
    all['caps'] = <String>['train2'];
    // `train6.request` is this build's intake, each answer dated, under the
    // caps of the build that first sent it.
    final Map<String, Object?> train6 = <String, Object?>{
      'caps': requestCaps.sublist(0, requestCaps.indexOf('train6') + 1),
      'intake': all['intake'],
    };
    all['intake'] = _undated(all['intake']! as Map<String, Object?>);
    // `mealItems.request` is this build's meal guide, each item with its
    // reasons; older builds sent the sentences alone.
    final Map<String, Object?> meals = all['meals']! as Map<String, Object?>;
    final Map<String, Object?> mealItems = <String, Object?>{'meals': meals};
    all['meals'] = <String, Object?>{
      'recent': meals['recent'],
      'guide': <Object?>[
        for (final Object? i in meals['items']! as List<Object?>)
          (i! as Map<String, Object?>)['text'],
      ],
    };
    final Map<String, Object?> withFood = request(
      runsPlan: true,
      shareHealth: true,
      seen: coachHealthWords,
      shareHabits: true,
      shareCalendar: true,
      block: true,
      food: true,
    );
    final Map<String, Object?> train3 = <String, Object?>{
      for (final String k in added) k: withFood[k],
      'caps': <String>['train2', 'train3'],
      'food': _asTrain3(withFood['food']! as Map<String, Object?>),
    };
    if (Platform.environment['UPDATE_COACH_REQUEST'] == '1') {
      fixture['request'] = all;
      (fixture['train3']! as Map<String, Object?>)['request'] = train3;
      (fixture['train6']! as Map<String, Object?>)['request'] = train6;
      fixture['mealItems'] = <String, Object?>{'request': mealItems};
      fixture['train11'] = <String, Object?>{'request': train11};
      file.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(fixture)}\n',
      );
    }
    expect(all, fixture['request']);
    expect(train3, (fixture['train3']! as Map<String, Object?>)['request']);
    expect(train6, (fixture['train6']! as Map<String, Object?>)['request']);
    expect(train11, (fixture['train11']! as Map<String, Object?>)['request']);
    expect(
      mealItems,
      (fixture['mealItems']! as Map<String, Object?>)['request'],
    );
    expect(
      <String, Object?>{...withFood, ...all},
      <String, Object?>{
        ...all,
        for (final String k in added.skip(1)) k: withFood[k],
      },
    );
    expect(jsonEncode(withFood), isNot(contains('never-sent')));
  });

  test('with no training profile no plan, kit or Health goes, and the '
      'server takes the request and refuses what the app refuses', () {
    final Map<String, Object?> noPlan = coachTurnRequest(
      triggers: const <CoachTrigger>[CoachTrigger.message],
      text: 'Are eggs good for breakfast?',
      now: now,
      profile: null,
      state: state(),
      upcoming: const <ScheduledSession>[],
      readiness: const Readiness.unknown(),
      logs: const <SessionLog>[],
      chat: const <CoachMessage>[],
      outcomes: const <ActionOutcome>[],
      menu: CoachMenu(const <MenuItem>[]),
      mealGuide: const <GuideItem>[],
      health: health,
      habits: habits,
      findings: findings,
    );
    for (final String key in <String>[
      'profile',
      'plan',
      'block',
      'health',
      'workouts',
      'habits',
      'findings',
    ]) {
      expect(noPlan.containsKey(key), isFalse, reason: key);
    }
    final File file = File(_fixturePath);
    final Map<String, Object?> fixture =
        jsonDecode(file.readAsStringSync()) as Map<String, Object?>;
    final Map<String, Object?> mine = <String, Object?>{
      'types': noPlanTypes,
      'kitchenTypes': noKitchenTypes,
      'request': noPlan,
    };
    if (Platform.environment['UPDATE_COACH_REQUEST'] == '1') {
      fixture['noPlan'] = mine;
      file.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(fixture)}\n',
      );
    }
    expect(jsonDecode(jsonEncode(mine)), fixture['noPlan']);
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
