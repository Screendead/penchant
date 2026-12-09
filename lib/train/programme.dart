// The programme of docs/fitness/evidence.md §3.3 as one table: the session
// templates, the sixteen weeks that dose them, and the strength exercises with
// the variant each kit allows (§4.2). Everything a session says comes from
// here; plan.dart only decides which week and which day.

import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/gym_menu.dart';
import 'package:tracker/train/home_menu.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/timed_menu.dart';

export 'package:tracker/train/gym_menu.dart';
export 'package:tracker/train/home_menu.dart';
export 'package:tracker/train/timed_menu.dart';

/// Weeks in the programme before its last four weeks repeat as a cycle.
int programmeWeeks() => _weeks.length;

/// The main sessions of a week. Snacks are not among them: they are a daily
/// count, [snacksPerDay].
List<SessionPlan> weekSessions(
  int week, {
  required Set<Equipment> equipment,
  required CardioActivity cardio,
}) {
  final int w = week < 1 ? 1 : week;
  final _Week spec = _weekSpec(w);
  final List<SessionPlan> plans = <SessionPlan>[];
  for (final _CardioDose dose in spec.cardio) {
    for (int i = 0; i < dose.count; i++) {
      plans.add(_cardioPlan(w, spec, dose, i, cardio));
    }
  }
  final _StrengthDose? strength = spec.strength;
  if (strength != null) {
    for (final _Strength s in strength.templates) {
      plans.add(_strengthPlan(w, spec, s, strength, equipment));
    }
  }
  return plans;
}

/// The two-minute easy walk that breaks up time lying or sitting down.
SessionPlan snackSession() => const SessionPlan(
  key: 'snack',
  kind: SessionKind.snack,
  title: 'Two-minute walk',
  minutes: 2,
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        Block(
          name: 'Easy walk',
          duration: Duration(minutes: 2),
          target: Target(TargetType.rpe, 6, 9),
          cue: 'Any pace that feels easy.',
          figure: 'walk',
          howTo: <String>[
            'Stand up and walk: round the room, the house or the block.',
            'Any easy pace; swing your arms and loosen your shoulders.',
          ],
        ),
      ],
    ),
  ],
  why:
      'A couple of minutes on your feet breaks up time spent lying or '
      'sitting, which is the biggest thing to change.',
);

/// Three flights of stairs, briskly: the stair snack of the build weeks.
SessionPlan stairSnackSession() => const SessionPlan(
  key: 'snack-stairs',
  kind: SessionKind.snack,
  title: 'Stair climb',
  minutes: 1,
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        Block(
          name: 'Brisk stairs',
          duration: Duration(minutes: 1),
          target: Target(TargetType.rpe, 14, 16),
          cue: 'Three flights, briskly.',
          figure: 'stairs',
          howTo: <String>[
            'Climb three flights at a brisk, steady pace, whole foot on each step.',
            'Stand tall, a light hand on the rail; breathing harder is the point.',
            'Walk back down easily.',
          ],
        ),
      ],
    ),
  ],
  why:
      'A minute of brisk stairs a few times a day adds up to fitter heart '
      'and lungs.',
);

/// The day's minimum count of [snackSession].
int snacksPerDay(int week) => _weekSpec(week < 1 ? 1 : week).snacksPerDay;

/// The week's [stairSnackSession] goal, or null in weeks without one.
({int perDay, int daysPerWeek})? stairSnacks(int week) {
  final _Week spec = _weekSpec(week < 1 ? 1 : week);
  return spec.stairSnacksPerDay == 0
      ? null
      : (perDay: spec.stairSnacksPerDay, daysPerWeek: spec.stairSnackDays);
}

/// A lighter week (8, 12, 16 and every fourth week after): a checkpoint with
/// less work, which a drop-back repeats rather than leaves (§1.4).
bool isLighterWeek(int week) =>
    _weekSpec(week < 1 ? 1 : week).stage == _Stage.lighter;

/// Weeks whose sessions are daily by the evidence (Salman's first two
/// phases) rather than on the person's chosen days.
bool isDailyWeek(int week) => _weekSpec(week < 1 ? 1 : week).daily;

/// The programme week a session key was made for, or null for a key this
/// file does not make (the removed pacing track's `p-` keys among them).
int? sessionKeyWeek(String key) {
  final RegExpMatch? m = RegExp(r'^n-w(\d+)').firstMatch(key);
  return m == null ? null : int.parse(m.group(1)!);
}

// ---------------------------------------------------------------------------
// The table.

enum _Stage { salman1, salman2, salman3, salman4, base, build, lighter }

enum _Role { warmup, work, recovery, cooldown }

/// One step of a cardio template. Heart-rate targets are fractions of HRmax;
/// [fallback] is the Borg RPE to go by without heart rate (§2), shown in the
/// cue because a block has one target.
class _Step {
  const _Step(
    this.role,
    this.name,
    this.minutes,
    this.target, {
    this.fallback,
    this.cue,
  });

  final _Role role;
  final String name;
  final int minutes;
  final Target target;
  final Target? fallback;
  final String? cue;
}

enum _Template {
  mobility,
  walkEasy,
  brisk,
  continuous,
  z2,
  intervalsIntro,
  fourByFour,
}

class _CardioTemplate {
  const _CardioTemplate(this.abbr, this.kind, this.steps, {this.workReps = 1});

  final String abbr;
  final SessionKind kind;
  final List<_Step> steps;

  /// Work repeats; recovery always repeats one time fewer, between them.
  final int workReps;
}

const Map<_Template, _CardioTemplate> _templates = <_Template, _CardioTemplate>{
  _Template.mobility: _CardioTemplate('mob', SessionKind.walk, <_Step>[
    _Step(
      _Role.work,
      'Breathe and stretch',
      10,
      Target(TargetType.rpe, 6, 8),
      cue: 'Slow breaths, then gentle stretches.',
    ),
  ]),
  _Template.walkEasy: _CardioTemplate('walk', SessionKind.walk, <_Step>[
    _Step(
      _Role.work,
      'Easy walk',
      20,
      Target(TargetType.rpe, 6, 11),
      cue: 'Easy enough to talk in full sentences.',
    ),
  ]),
  _Template.brisk: _CardioTemplate('brisk', SessionKind.walk, <_Step>[
    _Step(_Role.warmup, 'Warm-up walk', 5, Target(TargetType.rpe, 9, 11)),
    _Step(
      _Role.work,
      'Brisk walk',
      5,
      Target(TargetType.rpe, 12, 14),
      cue: 'Or stairs. Breathing harder, still able to talk.',
    ),
    _Step(_Role.recovery, 'Easy walk', 3, Target(TargetType.rpe, 6, 11)),
    _Step(_Role.cooldown, 'Cool-down walk', 5, Target(TargetType.rpe, 6, 10)),
  ], workReps: 2),
  _Template.continuous: _CardioTemplate('cont', SessionKind.walk, <_Step>[
    _Step(
      _Role.warmup,
      'Warm-up',
      5,
      Target(TargetType.rpe, 9, 11),
      cue: 'Mix in side-steps and changes of direction.',
    ),
    _Step(
      _Role.work,
      'Brisk walk',
      15,
      Target(TargetType.rpe, 12, 14),
      cue: 'Breathing harder, still able to talk.',
    ),
    _Step(_Role.cooldown, 'Cool-down', 5, Target(TargetType.rpe, 6, 10)),
  ]),
  _Template.z2: _CardioTemplate('easy', SessionKind.easy, <_Step>[
    _Step(
      _Role.warmup,
      'Warm-up',
      5,
      Target(TargetType.hrPctMax, 0.5, 0.6),
      fallback: Target(TargetType.rpe, 9, 11),
    ),
    _Step(
      _Role.work,
      'Steady pace',
      20,
      Target(TargetType.hrPctMax, 0.6, 0.7),
      fallback: Target(TargetType.rpe, 11, 13),
    ),
    _Step(
      _Role.cooldown,
      'Cool-down',
      5,
      Target(TargetType.hrPctMax, 0.5, 0.6),
      fallback: Target(TargetType.rpe, 7, 10),
    ),
  ]),
  _Template.intervalsIntro:
      _CardioTemplate('int', SessionKind.intervals, <_Step>[
        _Step(
          _Role.warmup,
          'Warm-up',
          10,
          Target(TargetType.hrPctMax, 0.6, 0.7),
          fallback: Target(TargetType.rpe, 10, 12),
          cue: 'Build up gradually.',
        ),
        _Step(
          _Role.work,
          'Hard pace',
          3,
          Target(TargetType.hrPctMax, 0.8, 0.88),
          fallback: Target(TargetType.rpe, 14, 16),
        ),
        _Step(
          _Role.recovery,
          'Easy pace',
          3,
          Target(TargetType.hrPctMax, 0.6, 0.7),
          fallback: Target(TargetType.rpe, 10, 12),
        ),
        _Step(
          _Role.cooldown,
          'Cool-down',
          5,
          Target(TargetType.hrPctMax, 0.5, 0.6),
          fallback: Target(TargetType.rpe, 7, 10),
        ),
      ], workReps: 4),
  // Helgerud 2007. The YAML gives recovery as 70–70 %; a one-beat range
  // would make the Watch's heart-rate alert fire all the time, so recovery is
  // 65–75 % around the same 70 % (judgement).
  _Template.fourByFour: _CardioTemplate('int', SessionKind.intervals, <_Step>[
    _Step(
      _Role.warmup,
      'Warm-up',
      10,
      Target(TargetType.hrPctMax, 0.6, 0.7),
      fallback: Target(TargetType.rpe, 10, 12),
      cue: 'Build up gradually.',
    ),
    _Step(
      _Role.work,
      'Hard pace',
      4,
      Target(TargetType.hrPctMax, 0.9, 0.95),
      fallback: Target(TargetType.rpe, 16, 18),
    ),
    _Step(
      _Role.recovery,
      'Easy pace',
      3,
      Target(TargetType.hrPctMax, 0.65, 0.75),
      fallback: Target(TargetType.rpe, 11, 13),
    ),
    _Step(
      _Role.cooldown,
      'Cool-down',
      5,
      Target(TargetType.hrPctMax, 0.5, 0.6),
      fallback: Target(TargetType.rpe, 7, 10),
    ),
  ], workReps: 4),
};

/// A template's sessions in one week, with that week's overrides.
class _CardioDose {
  const _CardioDose(
    this.template,
    this.count, {
    this.minutes,
    this.minutesBySession,
    this.workRepsBySession,
    this.workReps,
    this.workTarget,
    this.marker = false,
  });

  final _Template template;
  final int count;

  /// The whole session's minutes; sets the work block (Z2: minus 10).
  final int? minutes;
  final List<int>? minutesBySession;
  final List<int>? workRepsBySession;
  final int? workReps;
  final Target? workTarget;

  /// Record heart-rate recovery after the last work rep (§8).
  final bool marker;
}

enum _Strength { a, b, c }

class _StrengthDose {
  const _StrengthDose(
    this.templates, {
    required this.legSets,
    required this.upperSets,
    required this.rirLow,
    required this.rirHigh,
    this.bodyweight = false,
  });

  final List<_Strength> templates;
  final int legSets;
  final int upperSets;
  final int rirLow;
  final int rirHigh;

  /// Use the no-kit variant of every exercise, whatever the kit.
  final bool bodyweight;
}

class _Week {
  const _Week(
    this.stage,
    this.cardio, {
    this.strength,
    this.snacksPerDay = 6,
    this.stairSnacksPerDay = 0,
    this.stairSnackDays = 0,
    this.daily = false,
  });

  final _Stage stage;
  final List<_CardioDose> cardio;
  final _StrengthDose? strength;
  final int snacksPerDay;
  final int stairSnacksPerDay;
  final int stairSnackDays;

  /// Salman's first phases are daily activity, so these weeks run every day
  /// rather than on the chosen days (judgement).
  final bool daily;
}

const List<_Strength> _ab = <_Strength>[_Strength.a, _Strength.b];
const List<_Strength> _abc = <_Strength>[_Strength.a, _Strength.b, _Strength.c];

// §3.3's `weeks:`, one entry per week.
const List<_Week> _weeks = <_Week>[
  _Week(
    _Stage.salman1,
    <_CardioDose>[_CardioDose(_Template.mobility, 7)],
    snacksPerDay: 4,
    daily: true,
  ),
  _Week(_Stage.salman2, <_CardioDose>[
    _CardioDose(
      _Template.walkEasy,
      7,
      minutesBySession: <int>[15, 15, 20, 20, 25, 25, 30],
    ),
  ], daily: true),
  _Week(
    _Stage.salman3,
    <_CardioDose>[
      _CardioDose(_Template.brisk, 4, workRepsBySession: <int>[2, 2, 3, 3]),
      _CardioDose(_Template.walkEasy, 2, minutes: 20),
    ],
    strength: _StrengthDose(
      _ab,
      legSets: 1,
      upperSets: 1,
      rirLow: 4,
      rirHigh: 5,
      bodyweight: true,
    ),
  ),
  _Week(
    _Stage.salman4,
    <_CardioDose>[_CardioDose(_Template.continuous, 3)],
    strength: _StrengthDose(
      _ab,
      legSets: 1,
      upperSets: 1,
      rirLow: 4,
      rirHigh: 4,
    ),
  ),
  _Week(
    _Stage.base,
    <_CardioDose>[_CardioDose(_Template.z2, 3, minutes: 30)],
    strength: _StrengthDose(
      _ab,
      legSets: 2,
      upperSets: 2,
      rirLow: 3,
      rirHigh: 3,
    ),
  ),
  _Week(
    _Stage.base,
    <_CardioDose>[_CardioDose(_Template.z2, 3, minutes: 35)],
    strength: _StrengthDose(
      _ab,
      legSets: 2,
      upperSets: 2,
      rirLow: 3,
      rirHigh: 3,
    ),
  ),
  _Week(
    _Stage.build,
    <_CardioDose>[
      _CardioDose(_Template.z2, 2, minutes: 40),
      _CardioDose(_Template.intervalsIntro, 1),
    ],
    strength: _StrengthDose(
      _abc,
      legSets: 3,
      upperSets: 2,
      rirLow: 2,
      rirHigh: 3,
    ),
    stairSnacksPerDay: 3,
    stairSnackDays: 3,
  ),
  _Week(
    _Stage.lighter,
    <_CardioDose>[_CardioDose(_Template.z2, 3, minutes: 30)],
    strength: _StrengthDose(
      _ab,
      legSets: 2,
      upperSets: 1,
      rirLow: 3,
      rirHigh: 4,
    ),
  ),
  _Week(
    _Stage.build,
    <_CardioDose>[
      _CardioDose(_Template.z2, 2, minutes: 40),
      _CardioDose(
        _Template.fourByFour,
        1,
        workTarget: Target(TargetType.hrPctMax, 0.85, 0.92),
      ),
    ],
    strength: _StrengthDose(
      _abc,
      legSets: 3,
      upperSets: 2,
      rirLow: 2,
      rirHigh: 2,
    ),
    stairSnacksPerDay: 3,
    stairSnackDays: 3,
  ),
  _Week(
    _Stage.build,
    <_CardioDose>[
      _CardioDose(_Template.z2, 2, minutes: 45),
      _CardioDose(_Template.fourByFour, 1),
    ],
    strength: _StrengthDose(
      _abc,
      legSets: 3,
      upperSets: 2,
      rirLow: 2,
      rirHigh: 2,
    ),
    stairSnacksPerDay: 3,
    stairSnackDays: 3,
  ),
  _Week(
    _Stage.build,
    <_CardioDose>[
      _CardioDose(_Template.z2, 1, minutes: 45),
      _CardioDose(_Template.fourByFour, 2),
    ],
    strength: _StrengthDose(
      _abc,
      legSets: 3,
      upperSets: 2,
      rirLow: 1,
      rirHigh: 2,
    ),
    stairSnacksPerDay: 3,
    stairSnackDays: 3,
  ),
  _Week(
    _Stage.lighter,
    <_CardioDose>[
      _CardioDose(_Template.z2, 2, minutes: 35),
      _CardioDose(_Template.fourByFour, 1, workReps: 2),
    ],
    strength: _StrengthDose(
      _ab,
      legSets: 2,
      upperSets: 1,
      rirLow: 3,
      rirHigh: 3,
    ),
  ),
  _Week(
    _Stage.build,
    <_CardioDose>[
      _CardioDose(_Template.z2, 2, minutesBySession: <int>[45, 50]),
      _CardioDose(_Template.fourByFour, 2),
    ],
    strength: _StrengthDose(
      _abc,
      legSets: 3,
      upperSets: 3,
      rirLow: 1,
      rirHigh: 2,
    ),
    stairSnacksPerDay: 3,
    stairSnackDays: 3,
  ),
  _Week(
    _Stage.build,
    <_CardioDose>[
      _CardioDose(_Template.z2, 2, minutesBySession: <int>[50, 60]),
      _CardioDose(_Template.fourByFour, 2),
    ],
    strength: _StrengthDose(
      _abc,
      legSets: 4,
      upperSets: 3,
      rirLow: 1,
      rirHigh: 2,
    ),
    stairSnacksPerDay: 3,
    stairSnackDays: 3,
  ),
  _Week(
    _Stage.build,
    <_CardioDose>[
      _CardioDose(_Template.z2, 2, minutes: 60),
      _CardioDose(_Template.fourByFour, 2),
    ],
    strength: _StrengthDose(
      _abc,
      legSets: 4,
      upperSets: 3,
      rirLow: 1,
      rirHigh: 2,
    ),
    stairSnacksPerDay: 3,
    stairSnackDays: 3,
  ),
  _Week(
    _Stage.lighter,
    <_CardioDose>[
      _CardioDose(_Template.z2, 2, minutes: 40),
      _CardioDose(_Template.fourByFour, 1, marker: true),
    ],
    strength: _StrengthDose(
      _ab,
      legSets: 2,
      upperSets: 2,
      rirLow: 3,
      rirHigh: 3,
    ),
  ),
];

/// Week 17 on repeats weeks 13 to 16 (§3.3 `ongoing`).
_Week _weekSpec(int week) =>
    week <= _weeks.length ? _weeks[week - 1] : _weeks[12 + (week - 17) % 4];

// §4.2's exercises. Variants run from most to least kit; the last needs
// nothing and is what a bodyweight week uses. Where the evidence names no
// substitute (no bar, no dumbbells for a row or press) the choice is
// judgement, as are the higher rep ranges of the no-kit substitutes for
// loaded moves ("slower lowering and more reps").

enum _Group { legs, upper, core }

class _Variant {
  const _Variant(
    this.name,
    this.reps, {
    required this.id,
    required this.figure,
    required this.howTo,
    this.needs = const <Equipment>{},
    this.cue,
    this.perSide,
    this.load,
  });

  final String name;
  final String reps;

  /// The menu id (docs/fitness/coach-contract.md): stable for good once
  /// shipped, since logs and ledger entries name it.
  final String id;

  /// One of `figureIds`.
  final String figure;
  final List<String> howTo;
  final Set<Equipment> needs;
  final String? cue;

  /// Overrides the exercise's [_Exercise.perSide] where the substitute
  /// differs (a two-handed row standing in for a one-arm one).
  final bool? perSide;

  /// What it is loaded with, by how it is held: one dumbbell (a goblet
  /// squat, a one-arm row) or one in each hand (a floor press, a lunge), a
  /// kettlebell; null for bodyweight and bands.
  final LoadKind? load;
}

class _Exercise {
  const _Exercise(
    this.group,
    this.variants, {
    this.compound = false,
    this.perSide = false,
    this.setSeconds = 40,
  });

  final _Group group;
  final List<_Variant> variants;

  /// Rests 2 minutes between sets; the rest rest 1 (§4.2).
  final bool compound;
  final bool perSide;

  /// Rough working time of one set (one side), for the session's minutes.
  final int setSeconds;
}

const _Variant _towelRow = _Variant(
  'Towel row',
  '8–15',
  id: 'towel-row',
  perSide: false,
  cue:
      'Towel round the handle of a shut door that opens away from you; '
      'lean back and pull.',
  figure: 'towelRow',
  howTo: <String>[
    'Loop a towel round the handle of a shut door that opens away from you, an end in each hand.',
    'Feet near the door, lean back on straight arms with your body straight.',
    'Pull your chest to your hands, squeezing your shoulder blades, then lower slowly.',
    'Walk your feet closer to the door to make it harder.',
  ],
);
const _Variant _dumbbellRow = _Variant(
  'One-arm row',
  '8–12',
  id: 'one-arm-row',
  load: LoadKind.db,
  needs: <Equipment>{Equipment.dumbbells},
  perSide: true,
  cue: 'Hand and knee on the sofa; pull to your hip.',
  figure: 'oneArmRow',
  howTo: <String>[
    'One hand and the same knee on the sofa, the other foot on the floor, back flat.',
    'Let the dumbbell hang, then pull it to your hip, elbow close to your side.',
    'Squeeze your shoulder blade at the top, then lower slowly to a full stretch.',
    'Breathe out as you pull; finish one side, then switch.',
  ],
);
const _Variant _oneLegDeadlift = _Variant(
  'One-leg deadlift',
  '10–15',
  id: 'one-leg-deadlift',
  perSide: true,
  cue: 'Holding nothing; tip forward on one leg, back flat, slowly.',
  figure: 'oneLegDeadlift',
  howTo: <String>[
    'Stand on one leg, knee soft, arms relaxed.',
    'Tip forward from the hip as the free leg reaches straight back, hips level.',
    'Lower until your body is near level with the floor, then come back up slowly.',
    'A fingertip on a wall helps balance; finish one side, then switch.',
  ],
);
const _Exercise _calfRaise = _Exercise(_Group.legs, <_Variant>[
  _Variant(
    'Calf raise',
    '10–25',
    id: 'calf-raise-db',
    load: LoadKind.db,
    needs: <Equipment>{Equipment.dumbbells},
    cue: 'One leg on a step edge, a dumbbell in the same hand.',
    figure: 'calfRaiseDb',
    howTo: <String>[
      'Stand on one foot with its ball on the edge of a step, a dumbbell in the same hand and the other on a wall.',
      'Lower your heel below the step for a full stretch.',
      'Rise as high as you can onto your toes and pause for a second.',
      'Slow and full range; finish one side, then switch.',
    ],
  ),
  _Variant(
    'Calf raise',
    '10–25',
    id: 'calf-raise',
    cue: 'One leg on a step edge; full stretch at the bottom.',
    figure: 'calfRaise',
    howTo: <String>[
      'Stand on one foot with its ball on the edge of a step, a hand on the wall for balance.',
      'Lower your heel below the step for a full stretch.',
      'Rise as high as you can onto your toes and pause for a second.',
      'Slow and full range; finish one side, then switch.',
    ],
  ),
], perSide: true);

const Map<_Strength, List<_Exercise>> _exercises = <_Strength, List<_Exercise>>{
  _Strength.a: <_Exercise>[
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Goblet squat',
        '8–15',
        id: 'goblet-squat-db',
        load: LoadKind.db,
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'One dumbbell held at your chest; sit down between your heels.',
        figure: 'gobletSquat',
        howTo: <String>[
          'Feet a little wider than your hips, toes turned slightly out, one dumbbell held upright by its end at your chest.',
          'Sit down between your heels until your thighs are at least level with the floor.',
          'Chest up, heels down, knees pushed out over your toes.',
          'Breathe in on the way down, out as you drive up through your whole foot.',
        ],
      ),
      _Variant(
        'Goblet squat',
        '8–15',
        id: 'goblet-squat-kb',
        load: LoadKind.kb,
        needs: <Equipment>{Equipment.kettlebell},
        cue: 'Kettlebell held at your chest; sit down between your heels.',
        figure: 'gobletSquatKb',
        howTo: <String>[
          'Feet a little wider than your hips, toes turned slightly out, the kettlebell held by its horns at your chest.',
          'Sit down between your heels until your thighs are at least level with the floor.',
          'Chest up, heels down, knees pushed out over your toes.',
          'Breathe in on the way down, out as you drive up through your whole foot.',
        ],
      ),
      _Variant(
        'Tempo squat',
        '12–25',
        id: 'tempo-squat',
        cue: 'Three seconds down, then stand.',
        figure: 'squat',
        howTo: <String>[
          'Feet a little wider than your hips, toes turned slightly out, arms out in front for balance.',
          'Take three seconds to sit down between your heels, pause, then stand up smoothly.',
          'Chest up, heels down, knees pushed out over your toes.',
          'Breathe in on the way down, out as you drive up through your whole foot.',
        ],
      ),
    ], compound: true),
    _Exercise(
      _Group.legs,
      <_Variant>[
        _Variant(
          'Split squat',
          '8–12',
          id: 'split-squat-db',
          load: LoadKind.db2,
          needs: <Equipment>{Equipment.dumbbells},
          cue: 'Back foot up on the sofa, a dumbbell in each hand.',
          figure: 'splitSquat',
          howTo: <String>[
            'Stand a long stride in front of the sofa and rest the top of your back foot on it, a dumbbell in each hand.',
            'Lower straight down until your back knee nearly touches the floor.',
            'Front knee over the middle of your foot, body tall, most of your weight on the front leg.',
            'Drive up through the front heel; finish one side, then switch.',
          ],
        ),
        _Variant(
          'Split squat',
          '8–12',
          id: 'split-squat',
          cue: 'Back foot up on the sofa.',
          figure: 'splitSquatBodyweight',
          howTo: <String>[
            'Stand a long stride in front of the sofa and rest the top of your back foot on it.',
            'Lower straight down until your back knee nearly touches the floor.',
            'Front knee over the middle of your foot, body tall, most of your weight on the front leg.',
            'Drive up through the front heel; finish one side, then switch.',
          ],
        ),
      ],
      compound: true,
      perSide: true,
    ),
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Leg curl',
        '8–15',
        id: 'leg-curl',
        cue: 'Heels on a towel on a hard floor; hips up, pull your heels in.',
        figure: 'legCurl',
        howTo: <String>[
          'Lie on your back on a hard floor, knees bent, heels on a towel.',
          'Lift your hips until you are straight from shoulders to knees.',
          'Slide your heels out until your legs are nearly straight, then pull them back in, hips up the whole time.',
          'You should feel it in the backs of your thighs.',
        ],
      ),
    ]),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Push-up',
        '6–15',
        id: 'push-up',
        cue: 'Once 15 comes easily, raise your feet.',
        figure: 'pushUp',
        howTo: <String>[
          'Hands just wider than your shoulders, body straight from head to heels.',
          'Lower your chest to a fist above the floor, elbows about 45° from your sides.',
          'Squeeze your stomach and glutes so your hips stay in line.',
          'Breathe in on the way down, out as you push the floor away.',
        ],
      ),
    ], compound: true),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Pull-up',
        '5–10',
        id: 'pull-up',
        needs: <Equipment>{Equipment.pullUpBar},
        cue: 'From a full hang; past 10, hold a dumbbell between your feet.',
        figure: 'pullUp',
        howTo: <String>[
          'Hands just wider than your shoulders, palms facing away; hang with your arms straight.',
          'Draw your shoulder blades down, then pull until your chin clears the bar.',
          'Lower all the way under control, without swinging.',
          'Breathe out as you pull.',
        ],
      ),
      _dumbbellRow,
      _towelRow,
    ], compound: true),
    _calfRaise,
    _Exercise(_Group.core, <_Variant>[
      _Variant(
        'Hollow hold',
        '20–40 s',
        id: 'hollow-hold',
        cue: 'Lower back pressed into the floor.',
        figure: 'hollowHold',
        howTo: <String>[
          'Lie on your back, arms overhead, legs straight.',
          'Press your lower back into the floor, then lift your shoulders and legs a few inches.',
          'Hold with your lower back down; bend your knees or bring your arms in to make it easier.',
          'Breathe steadily; don’t hold your breath.',
        ],
      ),
    ]),
  ],
  _Strength.b: <_Exercise>[
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Romanian deadlift',
        '8–12',
        id: 'romanian-deadlift-db',
        load: LoadKind.db2,
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Hinge at the hips, knees soft, back flat.',
        figure: 'romanianDeadlift',
        howTo: <String>[
          'Stand hip-width apart, the dumbbells in front of your thighs, knees soft.',
          'Push your hips back and slide the weight down your thighs, back flat.',
          'Stop when you feel a strong stretch in the backs of your thighs, usually just below the knee.',
          'Drive your hips forward to stand tall; breathe out at the top.',
        ],
      ),
      _Variant(
        'Romanian deadlift',
        '8–12',
        id: 'romanian-deadlift-kb',
        load: LoadKind.kb,
        needs: <Equipment>{Equipment.kettlebell},
        cue: 'Hinge at the hips, knees soft, back flat.',
        figure: 'romanianDeadliftKb',
        howTo: <String>[
          'Stand hip-width apart, the kettlebell in front of your thighs, knees soft.',
          'Push your hips back and slide the weight down your thighs, back flat.',
          'Stop when you feel a strong stretch in the backs of your thighs, usually just below the knee.',
          'Drive your hips forward to stand tall; breathe out at the top.',
        ],
      ),
      _oneLegDeadlift,
    ], compound: true),
    _Exercise(
      _Group.legs,
      <_Variant>[
        _Variant(
          'Reverse lunge',
          '8–12',
          id: 'reverse-lunge-db',
          load: LoadKind.db2,
          needs: <Equipment>{Equipment.dumbbells},
          cue: 'A dumbbell in each hand; step back, knee to the floor.',
          figure: 'reverseLungeDb',
          howTo: <String>[
            'Stand tall, feet hip-width apart, a dumbbell in each hand.',
            'Take a long step back and lower until your back knee nearly touches the floor.',
            'Front knee over your foot, body upright.',
            'Push through the front heel to step back up; finish one side, then switch.',
          ],
        ),
        _Variant(
          'Reverse lunge',
          '8–12',
          id: 'reverse-lunge',
          cue: 'Step back and lower your knee towards the floor.',
          figure: 'reverseLunge',
          howTo: <String>[
            'Stand tall, feet hip-width apart.',
            'Take a long step back and lower until your back knee nearly touches the floor.',
            'Front knee over your foot, body upright.',
            'Push through the front heel to step back up; finish one side, then switch.',
          ],
        ),
      ],
      compound: true,
      perSide: true,
    ),
    _Exercise(_Group.upper, <_Variant>[
      _dumbbellRow,
      _Variant(
        'Band row',
        '10–20',
        id: 'band-row',
        perSide: false,
        needs: <Equipment>{Equipment.band},
        cue: 'Band round something fixed; squeeze your shoulder blades.',
        figure: 'bandRow',
        howTo: <String>[
          'Loop the band round something solid at chest height and step back until it is taut.',
          'Stand tall, knees soft, arms straight in front of you.',
          'Pull your hands to your lower ribs, squeezing your shoulder blades together.',
          'Return slowly; breathe out as you pull.',
        ],
      ),
      _towelRow,
    ], compound: true),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Overhead press',
        '6–12',
        id: 'overhead-press-db',
        load: LoadKind.db2,
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Standing, ribs down; press straight up.',
        figure: 'overheadPress',
        howTo: <String>[
          'Stand hip-width apart, dumbbells at your shoulders, palms forward.',
          'Brace your stomach and squeeze your glutes so your ribs stay down.',
          'Press straight up until your arms are straight by your ears, then lower to your shoulders.',
          'Breathe out as you press.',
        ],
      ),
      _Variant(
        'Band press',
        '8–15',
        id: 'band-press',
        needs: <Equipment>{Equipment.band},
        cue: 'Standing on the band; press straight up.',
        figure: 'bandPress',
        howTo: <String>[
          'Stand on the middle of the band, an end in each hand at your shoulders.',
          'Brace your stomach and squeeze your glutes so your ribs stay down.',
          'Press straight up until your arms are straight by your ears, then lower slowly.',
          'Breathe out as you press.',
        ],
      ),
      _Variant(
        'Pike push-up',
        '6–12',
        id: 'pike-push-up',
        cue: 'Hips high, head lowering between your hands.',
        figure: 'pikePushUp',
        howTo: <String>[
          'From a push-up position, walk your feet in and lift your hips high into an upside-down V.',
          'Bend your elbows to lower the top of your head towards the floor between your hands.',
          'Elbows angled back, not flared; press back up.',
          'Feet up on a step makes it harder.',
        ],
      ),
    ], compound: true),
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Hip thrust',
        '10–20',
        id: 'hip-thrust-db',
        load: LoadKind.db,
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Shoulders on the sofa, one foot down, a dumbbell on that hip.',
        figure: 'hipThrustDb',
        howTo: <String>[
          'Upper back against the edge of the sofa, one foot flat on the floor, the other leg lifted, a dumbbell held on that hip.',
          'Drive through the heel to lift your hips until you are straight from shoulders to knee.',
          'Squeeze your glutes hard at the top for a second, chin tucked.',
          'Lower under control; finish one side, then switch.',
        ],
      ),
      _Variant(
        'Hip thrust',
        '10–20',
        id: 'hip-thrust',
        cue: 'Shoulders on the sofa, one foot down; squeeze at the top.',
        figure: 'hipThrust',
        howTo: <String>[
          'Upper back against the edge of the sofa, one foot flat on the floor, the other leg lifted.',
          'Drive through the heel to lift your hips until you are straight from shoulders to knee.',
          'Squeeze your glutes hard at the top for a second, chin tucked.',
          'Lower under control; finish one side, then switch.',
        ],
      ),
    ], perSide: true),
    _Exercise(
      _Group.core,
      <_Variant>[
        _Variant(
          'Side plank',
          '20–45 s',
          id: 'side-plank',
          cue: 'Straight line from head to heels.',
          figure: 'sidePlank',
          howTo: <String>[
            'Lie on your side, elbow under your shoulder, legs stacked.',
            'Lift your hips until you are straight from head to heels.',
            'Keep your hips from sagging or rolling; knees down makes it easier.',
            'Breathe steadily; hold, then switch sides.',
          ],
        ),
      ],
      perSide: true,
      setSeconds: 45,
    ),
  ],
  _Strength.c: <_Exercise>[
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Kettlebell swing',
        '12–20',
        id: 'kettlebell-swing',
        load: LoadKind.kb,
        needs: <Equipment>{Equipment.kettlebell},
        cue: 'Snap your hips forward; your arms only guide the bell.',
        figure: 'swing',
        howTo: <String>[
          'Feet just wider than your hips, the kettlebell a foot in front of you.',
          'Hinge, swing the weight back between your legs, then snap your hips forward to float it to chest height.',
          'Arms stay loose: the power comes from your hips, not your arms or back.',
          'Let it fall back into the hinge; breathe out sharply at the top.',
        ],
      ),
      _Variant(
        'Dumbbell swing',
        '12–20',
        id: 'dumbbell-swing',
        load: LoadKind.db,
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Hold one end; snap your hips forward.',
        figure: 'swingDb',
        howTo: <String>[
          'Feet just wider than your hips, one end of a dumbbell held in both hands.',
          'Hinge, swing the weight back between your legs, then snap your hips forward to float it to chest height.',
          'Arms stay loose: the power comes from your hips, not your arms or back.',
          'Let it fall back into the hinge; breathe out sharply at the top.',
        ],
      ),
      _oneLegDeadlift,
    ], compound: true),
    _Exercise(
      _Group.legs,
      <_Variant>[
        _Variant(
          'Step-up',
          '8–12',
          id: 'step-up-bench-db',
          load: LoadKind.db2,
          needs: <Equipment>{Equipment.bench, Equipment.dumbbells},
          cue: 'Knee-height bench, a dumbbell in each hand.',
          figure: 'stepUpDb',
          howTo: <String>[
            'Face a knee-height bench, a dumbbell in each hand.',
            'Put your whole foot on it and drive up through that heel until you stand tall on top.',
            'Don’t push off the back foot; step down slowly.',
            'Finish one side, then switch.',
          ],
        ),
        _Variant(
          'Step-up',
          '8–12',
          id: 'step-up-bench',
          needs: <Equipment>{Equipment.bench},
          cue: 'Knee-height bench; drive up through the front heel.',
          figure: 'stepUp',
          howTo: <String>[
            'Face a knee-height bench.',
            'Put your whole foot on it and drive up through that heel until you stand tall on top.',
            'Don’t push off the back foot; step down slowly.',
            'Finish one side, then switch.',
          ],
        ),
        _Variant(
          'Step-up',
          '8–12',
          id: 'step-up',
          cue: 'A sturdy knee-height step, or two stairs up.',
          figure: 'stepUpStairs',
          howTo: <String>[
            'Face a sturdy knee-height step, or two stairs up.',
            'Put your whole foot on it and drive up through that heel until you stand tall on top.',
            'Don’t push off the back foot; step down slowly.',
            'Finish one side, then switch.',
          ],
        ),
      ],
      compound: true,
      perSide: true,
    ),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Chin-up',
        '5–10',
        id: 'chin-up',
        needs: <Equipment>{Equipment.pullUpBar},
        cue: 'Palms facing you, from a full hang.',
        figure: 'pullUp',
        howTo: <String>[
          'Hands shoulder-width apart, palms facing you; hang with your arms straight.',
          'Draw your shoulder blades down, then pull until your chin clears the bar.',
          'Lower all the way under control, without swinging.',
          'Breathe out as you pull.',
        ],
      ),
      _dumbbellRow,
      _towelRow,
    ], compound: true),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Floor press',
        '6–12',
        id: 'floor-press-db',
        load: LoadKind.db2,
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Lying on the floor; elbows touch down each rep.',
        figure: 'floorPress',
        howTo: <String>[
          'Lie on your back, knees bent, a dumbbell in each hand above your chest.',
          'Lower until your upper arms touch the floor, elbows about 45° from your sides.',
          'Pause lightly, then press straight up.',
          'Breathe out as you press.',
        ],
      ),
      _Variant(
        'Pike push-up',
        '6–12',
        id: 'pike-push-up',
        cue: 'Hips high, head lowering between your hands.',
        figure: 'pikePushUp',
        howTo: <String>[
          'From a push-up position, walk your feet in and lift your hips high into an upside-down V.',
          'Bend your elbows to lower the top of your head towards the floor between your hands.',
          'Elbows angled back, not flared; press back up.',
          'Feet up on a step makes it harder.',
        ],
      ),
    ], compound: true),
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Heels-up squat',
        '12–20',
        id: 'heels-up-squat-db',
        load: LoadKind.db,
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Heels on a book, a dumbbell at your chest.',
        figure: 'heelsUpSquatDb',
        howTo: <String>[
          'Heels raised on a book, feet hip-width apart, a dumbbell at your chest.',
          'Keep your body upright and sink straight down, knees travelling forward over your toes.',
          'Go as deep as you can with a flat back, then stand.',
          'Breathe in on the way down, out on the way up; you should feel it in the front of your thighs.',
        ],
      ),
      _Variant(
        'Heels-up squat',
        '12–20',
        id: 'heels-up-squat-kb',
        load: LoadKind.kb,
        needs: <Equipment>{Equipment.kettlebell},
        cue: 'Heels on a book, the kettlebell at your chest.',
        figure: 'heelsUpSquatKb',
        howTo: <String>[
          'Heels raised on a book, feet hip-width apart, the kettlebell at your chest.',
          'Keep your body upright and sink straight down, knees travelling forward over your toes.',
          'Go as deep as you can with a flat back, then stand.',
          'Breathe in on the way down, out on the way up; you should feel it in the front of your thighs.',
        ],
      ),
      _Variant(
        'Heels-up squat',
        '15–30',
        id: 'heels-up-squat',
        cue: 'Heels on a book; three seconds down.',
        figure: 'heelsUpSquat',
        howTo: <String>[
          'Heels raised on a book, feet hip-width apart.',
          'Keep your body upright and sink straight down, knees travelling forward over your toes.',
          'Go as deep as you can with a flat back, then stand.',
          'Take three seconds down; you should feel it in the front of your thighs.',
        ],
      ),
    ], compound: true),
    _calfRaise,
  ],
};

/// Every exercise the programme has, by name, each once, in A, B, C order:
/// the names functions/coach.js knows (EXERCISES).
List<String> programmeExercises() => <String>{
  for (final List<_Exercise> session in _exercises.values)
    for (final _Exercise e in session)
      for (final _Variant v in e.variants) v.name,
}.toList();

/// The exercises [kit] allows, each once: the only ones the coach may suggest
/// in place of another.
List<String> exercisesFor(Set<Equipment> kit) => <String>{
  for (final List<_Exercise> session in _exercises.values)
    for (final _Exercise e in session)
      for (final _Variant v in e.variants)
        if (kit.containsAll(v.needs)) v.name,
}.toList();

// ---------------------------------------------------------------------------
// Expanding the table into sessions.

String _two(int n) => n.toString().padLeft(2, '0');

SessionPlan _cardioPlan(
  int week,
  _Week spec,
  _CardioDose dose,
  int index,
  CardioActivity cardio,
) {
  final _CardioTemplate t = _templates[dose.template]!;
  final int? total = dose.minutesBySession?[index] ?? dose.minutes;
  final int reps =
      dose.workRepsBySession?[index] ?? dose.workReps ?? t.workReps;

  final List<Block> warmup = <Block>[];
  final List<Block> cooldown = <Block>[];
  Block? work;
  Block? recovery;
  for (final _Step s in t.steps) {
    int minutes = s.minutes;
    Target target = s.target;
    if (s.role == _Role.work) {
      if (total != null) {
        minutes = dose.template == _Template.z2 ? total - 10 : total;
      }
      target = dose.workTarget ?? target;
    }
    final Block block = Block(
      name: s.name,
      duration: Duration(minutes: minutes),
      target: target,
      cue: _cue(s, dose.template, cardio),
      figure: _cardioFigure(s, dose.template, cardio),
      variant: dose.template == _Template.mobility
          ? 'mobility'
          : variantForFigure(_cardioFigure(s, dose.template, cardio)),
      howTo: _cardioHowTo(s, dose.template, cardio),
      moves: dose.template == _Template.mobility
          ? _moves(_scaled(_breatheAndStretch, minutes * 60))
          : const <BlockMove>[],
    );
    switch (s.role) {
      case _Role.warmup:
        warmup.add(block);
      case _Role.work:
        work = block;
      case _Role.recovery:
        recovery = block;
      case _Role.cooldown:
        cooldown.add(block);
    }
  }
  final List<BlockGroup> groups = <BlockGroup>[
    if (recovery != null && reps > 1)
      BlockGroup(blocks: <Block>[work!, recovery], iterations: reps - 1),
    BlockGroup(blocks: <Block>[work!], iterations: recovery == null ? reps : 1),
  ];
  final int minutes = <Block>[
    ...warmup,
    for (final BlockGroup g in groups)
      for (int i = 0; i < g.iterations; i++) ...g.blocks,
    ...cooldown,
  ].fold(0, (int sum, Block b) => sum + b.duration!.inMinutes);

  final String suffix = dose.count > 1 ? '-${index + 1}' : '';
  return SessionPlan(
    key: 'n-w${_two(week)}-${t.abbr}$suffix',
    kind: t.kind,
    title: _cardioTitle(dose.template, reps, work.duration!.inMinutes),
    minutes: minutes,
    warmup: warmup,
    groups: groups,
    cooldown: cooldown,
    why: _cardioWhy(spec, dose, reps, minutes),
  );
}

String? _cue(_Step s, _Template template, CardioActivity cardio) {
  String? cue = s.cue;
  if (template == _Template.z2 && s.role == _Role.work) {
    cue = cardio == CardioActivity.walking
        ? 'Brisk or uphill; you can still talk in full sentences.'
        : 'You can still talk in full sentences.';
  }
  final Target? f = s.fallback;
  if (f == null) return cue;
  final String low = _borgWord(f.low.round());
  final String high = _borgWord(f.high.round());
  final String feel = low == high ? low : '$low to $high';
  final String fallback = 'No heart rate? Go by feel: $feel.';
  return cue == null ? fallback : '$cue $fallback';
}

// The walking templates are walks whatever the profile's activity, as their
// names say; the rest run as the chosen activity.
bool _walkTemplate(_Template t) =>
    t == _Template.mobility ||
    t == _Template.walkEasy ||
    t == _Template.brisk ||
    t == _Template.continuous;

bool _hardStep(_Step s) =>
    s.role == _Role.work &&
    (s.target.type == TargetType.hrPctMax
        ? s.target.low >= 0.6
        : s.target.low >= 12);

String _cardioFigure(_Step s, _Template t, CardioActivity cardio) {
  if (t == _Template.mobility) return 'breathe';
  if (_walkTemplate(t) || cardio == CardioActivity.walking) {
    return _hardStep(s) ? 'briskWalk' : 'walk';
  }
  return switch (cardio) {
    CardioActivity.walking => 'walk',
    CardioActivity.running => 'run',
    CardioActivity.cycling => 'cycle',
    CardioActivity.elliptical => 'elliptical',
    CardioActivity.rowing => 'rowErg',
    CardioActivity.stairs => 'stairs',
  };
}

// Standard coaching for each kind of step (judgement, not a sourced rule:
// docs/fitness/evidence.md).
List<String> _cardioHowTo(_Step s, _Template t, CardioActivity cardio) {
  if (t == _Template.mobility) {
    return const <String>[
      'Gentle moves, each shown in turn: slow breathing, then loosening up '
          'standing, then stretches on the floor.',
      'Move slowly and stay well within what feels easy.',
      'Hold each stretch still, without bouncing; a one-sided move switches '
          'sides halfway.',
    ];
  }
  final CardioActivity a = _walkTemplate(t) ? CardioActivity.walking : cardio;
  final String form = switch (a) {
    CardioActivity.walking =>
      'Tall posture, quick short steps, arms bent and swinging from the '
          'shoulder.',
    CardioActivity.running =>
      'Relaxed shoulders, short quiet strides landing under your hips.',
    CardioActivity.cycling =>
      'A gear that lets you spin smoothly, around 80–90 turns a minute.',
    CardioActivity.elliptical =>
      'Stand tall, push and pull through the handles, heels down.',
    CardioActivity.rowing =>
      'Legs, then body, then arms on the drive; arms, body, legs on the way '
          'back.',
    CardioActivity.stairs =>
      'Whole foot on each step, stand tall, a light hand on the rail.',
  };
  switch (s.role) {
    case _Role.warmup:
      return <String>[
        'Start easy and build gradually over these minutes.',
        form,
        'By the end you should be warm and breathing a little faster.',
      ];
    case _Role.cooldown:
      return <String>[
        'Bring the pace right down.',
        'Let your breathing settle before you stop.',
      ];
    case _Role.recovery:
      return <String>[
        'Drop straight to an easy pace; keep moving.',
        'Let your breathing come back down before the next effort.',
      ];
    case _Role.work:
      if (t == _Template.intervalsIntro || t == _Template.fourByFour) {
        return <String>[
          'Build to a pace you could hold for this spell and no longer.',
          form,
          'Talk test: only a few words at a time.',
          'Ease off straight into the easy pace when the time is up.',
        ];
      }
      if (t == _Template.z2) {
        return <String>[
          'A steady effort: breathing deeper, but under control.',
          form,
          'Talk test: you can talk in full sentences the whole way.',
        ];
      }
      if (_hardStep(s)) {
        return <String>[
          'Pick up the pace until your breathing is deeper and quicker.',
          form,
          'Talk test: you can talk in sentences, but not sing.',
        ];
      }
      return <String>[
        'A comfortable, steady pace.',
        form,
        'Talk test: you can talk in full sentences the whole way.',
      ];
  }
}

/// Borg's words for the 6 to 20 scale; even numbers take the word below.
String _borgWord(int rpe) => switch (rpe) {
  <= 6 => 'no effort',
  7 || 8 => 'extremely light',
  9 || 10 => 'very light',
  11 || 12 => 'light',
  13 || 14 => 'somewhat hard',
  15 || 16 => 'hard',
  17 || 18 => 'very hard',
  19 => 'extremely hard',
  _ => 'maximal',
};

String _cardioTitle(_Template template, int reps, int workMinutes) =>
    switch (template) {
      _Template.mobility => 'Breathe and stretch',
      _Template.walkEasy => 'Easy walk',
      _Template.brisk => 'Brisk walk $reps×$workMinutes',
      _Template.continuous => 'Brisk walk',
      _Template.z2 => 'Steady cardio',
      _Template.intervalsIntro ||
      _Template.fourByFour => '$reps×$workMinutes intervals',
    };

String _cardioWhy(_Week spec, _CardioDose dose, int reps, int minutes) {
  final bool lighter = spec.stage == _Stage.lighter;
  switch (dose.template) {
    case _Template.mobility:
      return 'Gentle breathing and stretching to get your body used to moving '
          'again. It should feel very easy.';
    case _Template.walkEasy:
      return spec.stage == _Stage.salman2
          ? 'An easy walk, a little longer as the week goes on. You should be '
                'able to talk the whole way.'
          : 'An easy walk between the brisk days, to keep moving without '
                'strain.';
    case _Template.brisk:
      return 'Short brisk spells with easy walking between: the first time '
          'the plan asks you to push a little.';
    case _Template.continuous:
      return 'One unbroken brisk walk, breathing harder but still able to '
          'talk.';
    case _Template.z2:
      final String base = lighter
          ? 'A lighter week: steady effort you could talk through, while your '
                'body catches up.'
          : 'Steady effort you could talk through. It builds the base the '
                'harder sessions stand on.';
      // Aird 2018: eating first helps prolonged efforts only; the 60-minute
      // line is judgement (§6.1).
      return minutes >= 60
          ? '$base Eat beforehand: sessions this long go better fed.'
          : base;
    case _Template.intervalsIntro:
      return 'Your first hard efforts: short spells that push your heart and '
          'lungs, with easy recovery between.';
    case _Template.fourByFour:
      if (dose.marker) {
        return 'Four hard 4-minute spells. After the last one, see how far '
            'your heart rate falls in a minute: it tracks your fitness.';
      }
      if (reps < 4) {
        return 'Two hard 4-minute spells in a lighter week, keeping the habit '
            'without the full load.';
      }
      if (dose.workTarget != null) {
        return 'Four 4-minute spells, a little below full effort while you '
            'get used to them.';
      }
      return 'Four hard 4-minute spells: the session with the strongest '
          'evidence for raising fitness.';
  }
}

SessionPlan _strengthPlan(
  int week,
  _Week spec,
  _Strength s,
  _StrengthDose dose,
  Set<Equipment> kit,
) {
  final Target rir = Target(
    TargetType.rir,
    dose.rirLow.toDouble(),
    dose.rirHigh.toDouble(),
  );
  final List<Block> blocks = <Block>[
    for (final _Exercise e in _exercises[s]!)
      _strengthBlock(e, _variantFor(e, kit, dose.bodyweight), dose, rir),
  ];
  final String letter = switch (s) {
    _Strength.a => 'A',
    _Strength.b => 'B',
    _Strength.c => 'C',
  };
  final String rirText = dose.rirLow == dose.rirHigh
      ? '${dose.rirLow}'
      : '${dose.rirLow}–${dose.rirHigh}';
  final String why = dose.bodyweight
      ? 'Bodyweight only, to relearn the moves: stop each set with $rirText '
            'reps still in you.'
      : spec.stage == _Stage.lighter
      ? 'A lighter week with fewer sets: stop each set with $rirText reps '
            'still in you.'
      : 'Full-body strength, legs first: stop each set with $rirText reps '
            'still in you. When every set reaches the top of its range, go '
            'heavier or harder next time.';
  return SessionPlan(
    key: 'n-w${_two(week)}-str-${letter.toLowerCase()}',
    kind: SessionKind.strength,
    title: 'Strength $letter',
    minutes: strengthMinutes(<Block>[_strengthWarmup(s), ...blocks]),
    warmup: <Block>[_strengthWarmup(s)],
    groups: <BlockGroup>[BlockGroup(blocks: blocks)],
    why: why,
  );
}

// Not in the evidence's table; a few easy minutes before lifting
// (judgement): moves that loosen what the session's lifts load, drawn in
// turn, the session's first exercise taken lightly on its first set.
Block _strengthWarmup(_Strength s) => Block(
  name: 'Warm-up',
  variant: 'warm-up',
  duration: const Duration(minutes: 5),
  target: const Target(TargetType.rpe, 9, 11),
  cue: 'Follow each move as it comes up; easy at first, then bigger.',
  figure: 'march',
  howTo: const <String>[
    'Five minutes of easy moves, each shown in turn: follow the figure.',
    'Start small and let each move get bigger as you warm up.',
    'Then do a few light reps of the first exercise before its first set.',
  ],
  moves: _moves(_warmupMoves[s]!),
);

// A: squats, a split squat, push-ups and a pull: hips, legs, shoulders and
// the hinge-to-plank of the inchworm. B: a hinge, a lunge, a row and a
// press: the lunge-and-turn of the world's greatest stretch, then the
// shoulders. C: swings, step-ups, a pull, a press and calf raises: ankles,
// legs, the hinge, shoulders. Five minutes each.
const Map<_Strength, List<(String, int)>> _warmupMoves =
    <_Strength, List<(String, int)>>{
      _Strength.a: <(String, int)>[
        ('march', 60),
        ('leg-swings', 60),
        ('hip-circles', 45),
        ('arm-circles', 45),
        ('inchworm', 90),
      ],
      _Strength.b: <(String, int)>[
        ('march', 60),
        ('hip-circles', 45),
        ('worlds-greatest-stretch', 75),
        ('torso-twist', 30),
        ('arm-circles', 45),
        ('shoulder-rolls', 45),
      ],
      _Strength.c: <(String, int)>[
        ('march', 45),
        ('ankle-bounces', 30),
        ('leg-swings', 60),
        ('inchworm', 75),
        ('arm-circles', 45),
        ('shoulder-rolls', 45),
      ],
    };

/// "Breathe and stretch", per 10 minutes: breathing first, then standing
/// moves for the shoulders, sides and hips, then the floor and the
/// stretches (judgement).
const List<(String, int)> _breatheAndStretch = <(String, int)>[
  ('breathe', 90),
  ('shoulder-rolls', 60),
  ('arm-circles', 60),
  ('side-bend', 75),
  ('hip-circles', 60),
  ('cat-cow', 90),
  ('hip-flexor-stretch', 75),
  ('hamstring-stretch', 90),
];

/// [moves] scaled to [seconds] in 5-second steps, what is left over handed
/// out 5 seconds at a time from the first move, any last odd seconds to the
/// first.
List<(String, int)> _scaled(List<(String, int)> moves, int seconds) {
  final int of = moves.fold(0, (int sum, (String, int) m) => sum + m.$2);
  final List<int> s = <int>[
    for (final (String _, int w) in moves) (w * seconds / of / 5).floor() * 5,
  ];
  int rest = seconds - s.fold(0, (int sum, int x) => sum + x);
  for (int i = 0; rest >= 5; i = (i + 1) % s.length, rest -= 5) {
    s[i] += 5;
  }
  s[0] += rest;
  return <(String, int)>[
    for (int i = 0; i < moves.length; i++) (moves[i].$1, s[i]),
  ];
}

_Variant _variantFor(_Exercise e, Set<Equipment> kit, bool bodyweight) =>
    bodyweight
    ? e.variants.last
    : e.variants.firstWhere((_Variant v) => kit.containsAll(v.needs));

Block _strengthBlock(_Exercise e, _Variant v, _StrengthDose dose, Target rir) {
  final int sets = switch (e.group) {
    _Group.legs => dose.legSets,
    _Group.upper => dose.upperSets,
    _Group.core => 2,
  };
  return Block(
    name: strengthBlockName(v.name, sets, v.reps),
    sets: sets,
    reps: (v.perSide ?? e.perSide) ? '${v.reps} each side' : v.reps,
    restSeconds: e.compound ? 120 : 60,
    target: rir,
    needs: v.needs,
    cue: v.cue,
    figure: v.figure,
    howTo: v.howTo,
    variant: v.id,
    load: v.load,
  );
}

/// "Goblet squat 3×8–15": the exercise, its sets and its range, short enough
/// for the Watch.
String strengthBlockName(String exercise, int sets, String range) =>
    '$exercise $sets×$range';

/// A strength session's length: timed blocks as they are, and for each
/// exercise its sets of about 40 seconds' work (both sides where it is per
/// side; a hold's longest time) plus the rest after each. The evidence's
/// 35–45 minutes holds at two sets; at three or four it runs longer, and this
/// says so rather than repeat the template's 40. Rounded to 5 minutes.
int strengthMinutes(List<Block> blocks) {
  int seconds = 0;
  for (final Block b in blocks) {
    final Duration? d = b.duration;
    if (d != null) {
      seconds += d.inSeconds;
      continue;
    }
    final String reps = b.reps ?? '';
    final RegExpMatch? hold = RegExp(r'(\d+) s').firstMatch(reps);
    int work = hold != null ? int.parse(hold.group(1)!) : 40;
    if (reps.contains('each side')) work *= 2;
    seconds += (b.sets ?? 1) * (work + (b.restSeconds ?? 60));
  }
  final int minutes = (seconds / 60).round();
  return ((minutes + 2) ~/ 5) * 5;
}

// ---------------------------------------------------------------------------
// The coach's menu (docs/fitness/coach-contract.md, "Variant ids").

/// One move of a timed step, drawn and named from its menu id.
BlockMove _move(String id, int seconds, [String? name]) {
  final TimedMove? t = timedMove(id);
  return BlockMove(
    variant: id,
    name: name ?? t?.name ?? id,
    duration: Duration(seconds: seconds),
    figure: t?.figure,
    cue: t?.cue,
  );
}

List<BlockMove> _moves(List<(String, int)> moves) => <BlockMove>[
  for (final (String id, int seconds) in moves) _move(id, seconds),
];

/// The menu id of a timed block drawn as [figure], for blocks built before
/// ids.
String? variantForFigure(String? figure) {
  if (figure == 'stretch') return 'mobility';
  for (final TimedMove t in timedMoves) {
    if (t.figure == figure && t.cls == VariantClass.cardio) return t.id;
  }
  return null;
}

/// Every strength variant by id; the first of two identical ones wins.
final Map<String, (_Variant, _Exercise)> _strengthById = () {
  final Map<String, (_Variant, _Exercise)> out =
      <String, (_Variant, _Exercise)>{};
  for (final List<_Exercise> session in _exercises.values) {
    for (final _Exercise e in session) {
      for (final _Variant v in e.variants) {
        out.putIfAbsent(v.id, () => (v, e));
      }
    }
  }
  return out;
}();

/// Every id the programme serves, strength and timed: a test pins them.
List<String> allVariantIds() => <String>[
  ..._strengthById.keys,
  for (final GymVariant g in gymVariants) g.id,
  for (final HomeVariant h in homeVariants) h.id,
  for (final TimedMove t in timedMoves) t.id,
];

/// What the coach may author from: the strength variants [kit] allows (the
/// table's, the home accessories', and the gym's lifts with a gym), and every
/// timed move but the machines of activities other than [cardio].
CoachMenu coachMenu(
  Set<Equipment> kit, {
  CardioActivity cardio = CardioActivity.walking,
}) => CoachMenu(<MenuItem>[
  for (final MapEntry<String, (_Variant, _Exercise)> e in _strengthById.entries)
    if (kit.containsAll(e.value.$1.needs))
      MenuItem(
        id: e.key,
        name: e.value.$1.name,
        variantClass: VariantClass.strength,
        needs: e.value.$1.needs,
        perSide: e.value.$1.perSide ?? e.value.$2.perSide,
        load: e.value.$1.load,
      ),
  for (final HomeVariant h in homeVariantsFor(kit)) h.menuItem,
  for (final GymVariant g in gymVariantsFor(kit)) g.menuItem,
  for (final TimedMove t in timedMovesFor(cardio)) t.menuItem,
]);

Target _target(Zone? z) => switch (z?.type) {
  null => const Target.none(),
  ZoneType.hr => Target(TargetType.hrPctMax, z!.low / 100, z.high / 100),
  ZoneType.rpe => Target(TargetType.rpe, z!.low.toDouble(), z.high.toDouble()),
  ZoneType.rir => Target(TargetType.rir, z!.low.toDouble(), z.high.toDouble()),
};

Zone? _zone(Target t) => switch (t.type) {
  TargetType.none => null,
  TargetType.hrPctMax => Zone(
    ZoneType.hr,
    (t.low * 100).round().clamp(40, 100),
    (t.high * 100).round().clamp(40, 100),
  ),
  TargetType.rpe => Zone(
    ZoneType.rpe,
    t.low.round().clamp(6, 20),
    t.high.round().clamp(6, 20),
  ),
  TargetType.rir => Zone(
    ZoneType.rir,
    t.low.round().clamp(0, 5),
    t.high.round().clamp(0, 5),
  ),
};

String _zoneWord(Zone? z) => switch (z?.type) {
  null => '',
  ZoneType.hr => ' · ${z!.low}–${z.high} % of max',
  ZoneType.rpe => ' · effort ${z!.low}–${z.high}',
  ZoneType.rir => '',
};

/// What the programme knows of a strength variant by id, the table's or
/// the gym's.
typedef _Lift = ({
  String name,
  Set<Equipment> needs,
  String? cue,
  String figure,
  List<String> howTo,
  bool perSide,
  LoadKind? load,
  int restSec,
});

_Lift? _liftById(String id) {
  if (_strengthById[id] case (final _Variant v, final _Exercise e)) {
    return (
      name: v.name,
      needs: v.needs,
      cue: v.cue,
      figure: v.figure,
      howTo: v.howTo,
      perSide: v.perSide ?? e.perSide,
      load: v.load,
      restSec: e.compound ? 120 : 60,
    );
  }
  if (homeVariant(id) case final HomeVariant h) {
    return (
      name: h.name,
      needs: h.needs,
      cue: h.cue,
      figure: h.figure,
      howTo: h.howTo,
      perSide: h.perSide,
      load: h.load,
      restSec: h.restSec,
    );
  }
  if (gymVariant(id) case final GymVariant g) {
    return (
      name: g.name,
      needs: g.needs,
      cue: g.cue,
      figure: g.figure,
      howTo: g.howTo,
      perSide: g.perSide,
      load: g.load,
      restSec: g.restSec,
    );
  }
  return null;
}

/// The block a coach's [step] serves as: the doses from the step, the
/// figure, how-to, cue and needs from the programme by id. A step [menu]
/// lacks keeps the name it was stored with.
Block blockForStep(StepSpec step, CoachMenu menu) {
  final MenuItem? item = menu[step.variant];
  final _Lift? lift = _liftById(step.variant);
  final TimedMove? timed = timedMove(step.variant);
  final String name = item?.name ?? step.name ?? lift?.name ?? 'Step';
  final int? seconds = step.seconds;
  if (seconds != null) {
    return Block(
      name: '$name${_zoneWord(step.zone)}',
      duration: Duration(seconds: seconds),
      target: _target(step.zone),
      cue: step.cue ?? timed?.cue,
      figure: timed?.figure ?? lift?.figure,
      howTo: timed?.howTo ?? lift?.howTo ?? const <String>[],
      variant: step.variant,
      bounds: step.bounds,
      moves: step.moves.isNotEmpty
          ? <BlockMove>[
              for (final MoveSpec m in step.moves)
                _move(m.id, m.seconds, menu[m.id]?.name),
            ]
          : _defaultMoves(step.variant, seconds),
    );
  }
  final bool perSide = item?.perSide ?? lift?.perSide ?? false;
  final String reps = step.reps ?? '';
  return Block(
    name: strengthBlockName(name, step.sets ?? 1, reps),
    sets: step.sets,
    reps: perSide ? '$reps each side' : reps,
    restSeconds: step.restSec ?? lift?.restSec ?? 60,
    target: _target(step.zone),
    needs: lift?.needs ?? const <Equipment>{},
    cue: step.cue ?? lift?.cue,
    figure: lift?.figure,
    howTo: lift?.howTo ?? const <String>[],
    variant: step.variant,
    kg: step.kg,
    load: item?.load ?? lift?.load,
    bounds: step.bounds,
  );
}

/// The moves a coach's step of a composite id ('warm-up', 'mobility',
/// 'stretch') shows when the coach gave none, so it is never one figure for
/// several moves: as many as fit at 30 seconds or more each, at most
/// [maxMoves], in this order. Too short for two moves, or so long a move
/// would pass 600 seconds, it is the one figure.
List<BlockMove> _defaultMoves(String variant, int seconds) {
  final List<String>? ids = _composites[variant];
  if (ids == null) return const <BlockMove>[];
  final int n = (seconds ~/ 30).clamp(0, ids.length);
  if (n < minMoves || seconds / n > 600) return const <BlockMove>[];
  return _moves(
    _scaled(<(String, int)>[
      for (final String id in ids.take(n)) (id, 1),
    ], seconds),
  );
}

const Map<String, List<String>> _composites = <String, List<String>>{
  'warm-up': <String>[
    'march',
    'arm-circles',
    'leg-swings',
    'hip-circles',
    'shoulder-rolls',
    'inchworm',
    'torso-twist',
    'ankle-bounces',
  ],
  'mobility': <String>[
    'shoulder-rolls',
    'arm-circles',
    'torso-twist',
    'hip-circles',
    'side-bend',
    'cat-cow',
    'worlds-greatest-stretch',
    'open-book',
  ],
  'stretch': <String>[
    'hamstring-stretch',
    'hip-flexor-stretch',
    'side-bend',
    'childs-pose',
    'down-dog',
    'open-book',
    'cat-cow',
    'breathe',
  ],
};

/// A coach's session as the player, the plan and the Watch read it.
SessionPlan planFromSnapshot(SessionSnapshot snapshot, CoachMenu menu) {
  final SessionSpec spec = snapshot.spec;
  return SessionPlan(
    key: snapshot.key,
    kind: spec.kind,
    title: spec.title,
    minutes: snapshot.minutes,
    warmup: <Block>[
      for (final StepSpec s in spec.warmup) blockForStep(s, menu),
    ],
    groups: <BlockGroup>[
      for (final GroupSpec g in spec.groups)
        BlockGroup(
          blocks: <Block>[
            for (final StepSpec s in g.steps) blockForStep(s, menu),
          ],
          iterations: g.rounds,
        ),
    ],
    cooldown: <Block>[
      for (final StepSpec s in spec.cooldown) blockForStep(s, menu),
    ],
    why: spec.why,
    hrStop: spec.hrStop,
  );
}

final RegExp _setsInName = RegExp(r' \d+×.*$');

StepSpec _stepOf(Block b) {
  final String variant =
      b.variant ??
      variantForFigure(b.figure) ??
      (b.duration == null ? 'push-up' : 'walk');
  final Duration? d = b.duration;
  final String name = b.name.replaceFirst(_setsInName, '');
  if (d != null) {
    final int seconds = d.inSeconds.clamp(10, maxStepSeconds);
    return StepSpec(
      variant: variant,
      name: name.length > 60 ? name.substring(0, 60) : name,
      seconds: seconds,
      zone: _zone(b.target),
      cue: _cut(b.cue, 120),
      // Only a sequence the spec's bounds take: the player still shows any
      // other from the block.
      moves: _movesOf(b, seconds),
      bounds: b.bounds,
    );
  }
  String reps = (b.reps ?? '').replaceFirst(' each side', '');
  if (!repsInBounds(reps)) reps = 'AMRAP';
  return StepSpec(
    variant: variant,
    name: name.length > 60 ? name.substring(0, 60) : name,
    sets: (b.sets ?? 1).clamp(1, 6),
    reps: reps,
    restSec: b.restSeconds?.clamp(0, 600),
    zone: _zone(b.target),
    cue: _cut(b.cue, 120),
    kg: b.kg,
    bounds: b.bounds,
  );
}

List<MoveSpec> _movesOf(Block b, int seconds) {
  final List<MoveSpec> moves = <MoveSpec>[
    for (final BlockMove m in b.moves)
      MoveSpec(id: m.variant, seconds: m.duration.inSeconds),
  ];
  final bool reads =
      moves.length >= minMoves &&
      moves.length <= maxMoves &&
      moves.every((MoveSpec m) => m.seconds >= 10 && m.seconds <= 600) &&
      moves.fold(0, (int sum, MoveSpec m) => sum + m.seconds) == seconds;
  return reads ? moves : const <MoveSpec>[];
}

String? _cut(String? s, int max) =>
    s == null || s.length <= max ? s : s.substring(0, max);

/// Any served plan, the table's or the coach's, as the snapshot a log and a
/// ledger entry keep. A snack or a session without groups has no snapshot.
SessionSnapshot? snapshotOf(SessionPlan plan) {
  final SessionKind kind = plan.kind;
  if (!authoredKinds.contains(kind) || plan.groups.isEmpty) return null;
  final String? why = _cut(plan.why, 300);
  return SessionSnapshot(
    key: plan.key,
    minutes: plan.minutes,
    spec: SessionSpec(
      kind: kind,
      title: _cut(plan.title, 40)!,
      warmup: <StepSpec>[for (final Block b in plan.warmup.take(4)) _stepOf(b)],
      groups: <GroupSpec>[
        for (final BlockGroup g in plan.groups.take(8))
          GroupSpec(
            rounds: g.iterations.clamp(1, 12),
            steps: <StepSpec>[
              for (final Block b in g.blocks.take(8)) _stepOf(b),
            ],
          ),
      ],
      cooldown: <StepSpec>[
        for (final Block b in plan.cooldown.take(4)) _stepOf(b),
      ],
      why: why,
      hrStop: plan.hrStop,
    ),
  );
}

/// A variant's name from its id, whatever the kit; null for an id no menu
/// holds.
String? variantName(String id) => coachMenu(Equipment.values.toSet())[id]?.name;
