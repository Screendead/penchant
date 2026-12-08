// The programme of docs/fitness/evidence.md §3.3 as one table: the session
// templates, the sixteen weeks that dose them, and the strength exercises with
// the variant each kit allows (§4.2). Everything a session says comes from
// here; plan.dart only decides which week and which day.

import 'package:tracker/train/model.dart';

/// Weeks in the normal programme before its last four weeks repeat as a
/// cycle; 0 for pacing, which has no end and no calendar.
int programmeWeeks(Track track) => switch (track) {
  Track.normal => _weeks.length,
  Track.pacing => 0,
};

/// The main sessions of a normal week, or of a pacing level (pacing's `week`
/// is its level, 1 to [pacingLevels]). Snacks are not among them: they are a
/// daily count, [snacksPerDay].
List<SessionPlan> weekSessions(
  int week,
  Track track, {
  required Set<Equipment> equipment,
  required CardioActivity cardio,
}) {
  if (track == Track.pacing) {
    final SessionPlan plan = pacingSession(week);
    return List<SessionPlan>.filled(7, plan);
  }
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
        ),
      ],
    ),
  ],
  why:
      'A minute of brisk stairs a few times a day adds up to fitter heart '
      'and lungs.',
);

/// The day's minimum count of [snackSession]. None while pacing: there every
/// bit of activity counts against the day's limit (judgement).
int snacksPerDay(int week, Track track) =>
    track == Track.pacing ? 0 : _weekSpec(week < 1 ? 1 : week).snacksPerDay;

/// The week's [stairSnackSession] goal, or null in weeks without one.
({int perDay, int daysPerWeek})? stairSnacks(int week, Track track) {
  if (track == Track.pacing) return null;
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
/// phases) rather than on the person's chosen days. Pacing is daily too.
bool isDailyWeek(int week, Track track) =>
    track == Track.pacing || _weekSpec(week < 1 ? 1 : week).daily;

/// The track and week (or pacing level) a session key was made for, or null
/// for a key this file did not make.
({Track track, int week})? sessionKeyWeek(String key) {
  final RegExpMatch? m = RegExp(r'^([np])-[wl](\d+)').firstMatch(key);
  if (m == null) return null;
  return (
    track: m.group(1) == 'p' ? Track.pacing : Track.normal,
    week: int.parse(m.group(2)!),
  );
}

// Pacing (§1.3): symptom-led, no intervals, RPE ≤ 11 and no heart-rate
// ceiling (none was sourced). The evidence gives no session for it, so this
// is judgement: one easy walk a day, starting at the walk he says he already
// manages (no fixed dose: World Physiotherapy 2021), whose length grows a
// step only after a week of clean next-day check-ins (plan.dart), never by
// the calendar, and at most [pacingSteps] steps; past that, the way back to
// the normal programme is the safety questions answered again.
const List<int> _pacingMinutes = <int>[5, 10, 15, 20, 30, 45, 60];

/// The number of pacing levels.
const int pacingLevels = 7;

/// How many levels pacing may grow past the one it started at.
const int pacingSteps = 3;

/// The level whose walk is the longest within [minutes]; level 1 for null.
int pacingStartLevel(int? minutes) {
  int level = 1;
  for (int l = 1; l <= pacingLevels; l++) {
    if (minutes != null && _pacingMinutes[l - 1] <= minutes) level = l;
  }
  return level;
}

/// The highest level pacing grows to from [start].
int pacingTopLevel(int start) => (start + pacingSteps).clamp(1, pacingLevels);

/// Pacing's one session at a level (1 to [pacingLevels]).
SessionPlan pacingSession(int level) {
  final int l = level.clamp(1, pacingLevels);
  final int minutes = _pacingMinutes[l - 1];
  return SessionPlan(
    key: 'p-l$l',
    kind: SessionKind.walk,
    title: 'Gentle walk',
    minutes: minutes,
    groups: <BlockGroup>[
      BlockGroup(
        blocks: <Block>[
          Block(
            name: 'Gentle walk',
            duration: Duration(minutes: minutes),
            target: const Target(TargetType.rpe, 6, 11),
            cue: 'Stop before any symptoms start, even partway.',
          ),
        ],
      ),
    ],
    why:
        'An easy walk within what you already manage, stopping before any '
        'symptoms start. It grows only after a week in which you feel fine '
        'every next morning.',
  );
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
    this.needs = const <Equipment>{},
    this.cue,
    this.perSide,
  });

  final String name;
  final String reps;
  final Set<Equipment> needs;
  final String? cue;

  /// Overrides the exercise's [_Exercise.perSide] where the substitute
  /// differs (a two-handed row standing in for a one-arm one).
  final bool? perSide;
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
  perSide: false,
  cue:
      'Towel round the handle of a shut door that opens away from you; '
      'lean back and pull.',
);
const _Variant _dumbbellRow = _Variant(
  'One-arm row',
  '8–12',
  needs: <Equipment>{Equipment.dumbbells},
  perSide: true,
  cue: 'Hand and knee on the sofa; pull to your hip.',
);
const _Variant _oneLegDeadlift = _Variant(
  'One-leg deadlift',
  '10–15',
  perSide: true,
  cue: 'Holding nothing; tip forward on one leg, back flat, slowly.',
);
const _Exercise _calfRaise = _Exercise(_Group.legs, <_Variant>[
  _Variant(
    'Calf raise',
    '10–25',
    needs: <Equipment>{Equipment.dumbbells},
    cue: 'One leg on a step edge, a dumbbell in the same hand.',
  ),
  _Variant(
    'Calf raise',
    '10–25',
    cue: 'One leg on a step edge; full stretch at the bottom.',
  ),
], perSide: true);

const Map<_Strength, List<_Exercise>> _exercises = <_Strength, List<_Exercise>>{
  _Strength.a: <_Exercise>[
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Goblet squat',
        '8–15',
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'One dumbbell held at your chest; sit down between your heels.',
      ),
      _Variant(
        'Goblet squat',
        '8–15',
        needs: <Equipment>{Equipment.kettlebell},
        cue: 'Kettlebell held at your chest; sit down between your heels.',
      ),
      _Variant('Tempo squat', '12–25', cue: 'Three seconds down, then stand.'),
    ], compound: true),
    _Exercise(
      _Group.legs,
      <_Variant>[
        _Variant(
          'Split squat',
          '8–12',
          needs: <Equipment>{Equipment.dumbbells},
          cue: 'Back foot up on the sofa, a dumbbell in each hand.',
        ),
        _Variant('Split squat', '8–12', cue: 'Back foot up on the sofa.'),
      ],
      compound: true,
      perSide: true,
    ),
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Leg curl',
        '8–15',
        cue: 'Heels on a towel on a hard floor; hips up, pull your heels in.',
      ),
    ]),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Push-up',
        '6–15',
        cue: 'Once 15 comes easily, raise your feet.',
      ),
    ], compound: true),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Pull-up',
        '5–10',
        needs: <Equipment>{Equipment.pullUpBar},
        cue: 'From a full hang; past 10, hold a dumbbell between your feet.',
      ),
      _dumbbellRow,
      _towelRow,
    ], compound: true),
    _calfRaise,
    _Exercise(_Group.core, <_Variant>[
      _Variant(
        'Hollow hold',
        '20–40 s',
        cue: 'Lower back pressed into the floor.',
      ),
    ]),
  ],
  _Strength.b: <_Exercise>[
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Romanian deadlift',
        '8–12',
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Hinge at the hips, knees soft, back flat.',
      ),
      _Variant(
        'Romanian deadlift',
        '8–12',
        needs: <Equipment>{Equipment.kettlebell},
        cue: 'Hinge at the hips, knees soft, back flat.',
      ),
      _oneLegDeadlift,
    ], compound: true),
    _Exercise(
      _Group.legs,
      <_Variant>[
        _Variant(
          'Reverse lunge',
          '8–12',
          needs: <Equipment>{Equipment.dumbbells},
          cue: 'A dumbbell in each hand; step back, knee to the floor.',
        ),
        _Variant(
          'Reverse lunge',
          '8–12',
          cue: 'Step back and lower your knee towards the floor.',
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
        perSide: false,
        needs: <Equipment>{Equipment.band},
        cue: 'Band round something fixed; squeeze your shoulder blades.',
      ),
      _towelRow,
    ], compound: true),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Overhead press',
        '6–12',
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Standing, ribs down; press straight up.',
      ),
      _Variant(
        'Band press',
        '8–15',
        needs: <Equipment>{Equipment.band},
        cue: 'Standing on the band; press straight up.',
      ),
      _Variant(
        'Pike push-up',
        '6–12',
        cue: 'Hips high, head lowering between your hands.',
      ),
    ], compound: true),
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Hip thrust',
        '10–20',
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Shoulders on the sofa, one foot down, a dumbbell on that hip.',
      ),
      _Variant(
        'Hip thrust',
        '10–20',
        cue: 'Shoulders on the sofa, one foot down; squeeze at the top.',
      ),
    ], perSide: true),
    _Exercise(
      _Group.core,
      <_Variant>[
        _Variant(
          'Side plank',
          '20–45 s',
          cue: 'Straight line from head to heels.',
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
        needs: <Equipment>{Equipment.kettlebell},
        cue: 'Snap your hips forward; your arms only guide the bell.',
      ),
      _Variant(
        'Dumbbell swing',
        '12–20',
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Hold one end; snap your hips forward.',
      ),
      _oneLegDeadlift,
    ], compound: true),
    _Exercise(
      _Group.legs,
      <_Variant>[
        _Variant(
          'Step-up',
          '8–12',
          needs: <Equipment>{Equipment.bench, Equipment.dumbbells},
          cue: 'Knee-height bench, a dumbbell in each hand.',
        ),
        _Variant(
          'Step-up',
          '8–12',
          needs: <Equipment>{Equipment.bench},
          cue: 'Knee-height bench; drive up through the front heel.',
        ),
        _Variant(
          'Step-up',
          '8–12',
          cue: 'A sturdy knee-height step, or two stairs up.',
        ),
      ],
      compound: true,
      perSide: true,
    ),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Chin-up',
        '5–10',
        needs: <Equipment>{Equipment.pullUpBar},
        cue: 'Palms facing you, from a full hang.',
      ),
      _dumbbellRow,
      _towelRow,
    ], compound: true),
    _Exercise(_Group.upper, <_Variant>[
      _Variant(
        'Floor press',
        '6–12',
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Lying on the floor; elbows touch down each rep.',
      ),
      _Variant(
        'Pike push-up',
        '6–12',
        cue: 'Hips high, head lowering between your hands.',
      ),
    ], compound: true),
    _Exercise(_Group.legs, <_Variant>[
      _Variant(
        'Heels-up squat',
        '12–20',
        needs: <Equipment>{Equipment.dumbbells},
        cue: 'Heels on a book, a dumbbell at your chest.',
      ),
      _Variant(
        'Heels-up squat',
        '12–20',
        needs: <Equipment>{Equipment.kettlebell},
        cue: 'Heels on a book, the kettlebell at your chest.',
      ),
      _Variant(
        'Heels-up squat',
        '15–30',
        cue: 'Heels on a book; three seconds down.',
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
    minutes: strengthMinutes(<Block>[_strengthWarmup, ...blocks]),
    warmup: const <Block>[_strengthWarmup],
    groups: <BlockGroup>[BlockGroup(blocks: blocks)],
    why: why,
  );
}

// Not in the evidence's table; a few easy minutes before lifting (judgement).
const Block _strengthWarmup = Block(
  name: 'Warm-up',
  duration: Duration(minutes: 5),
  target: Target(TargetType.rpe, 9, 11),
  cue: 'Easy squats, arm circles, a few light reps of the first move.',
);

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
