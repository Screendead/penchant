// Renders Train's pieces (lib/train/widgets/) with hand-made sessions, and the whole page (lib/train/train_page.dart)
// in its main states against the real engine, at 390 pt wide in light and dark, and again at twice the text size,
// to PNGs for a look at the real fonts and colours. Each PNG is the scene's full height, so nothing below the fold
// goes unseen. Skipped unless a directory is given:
//   flutter test test/train_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/player/player_effects.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_notices.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/train/settings/coach_settings_page.dart';
import 'package:tracker/train/train_setup.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/train/widgets/coach_card.dart';
import 'package:tracker/train/widgets/meal_card.dart';
import 'package:tracker/train/widgets/progress_card.dart';
import 'package:tracker/train/widgets/session_blocks.dart';
import 'package:tracker/train/widgets/session_check_in_sheet.dart';
import 'package:tracker/train/widgets/session_hero.dart';
import 'package:tracker/train/widgets/week_strip.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 8, 9, 30);
final int _hrMax = hrMax(1996, _now);

const Target _z1 = Target(TargetType.hrPctMax, 0.5, 0.6);
const Target _z2 = Target(TargetType.hrPctMax, 0.6, 0.7);

const SessionPlan _intervals = SessionPlan(
  key: 'n-w10-int',
  kind: SessionKind.intervals,
  title: '4×4 intervals',
  minutes: 43,
  warmup: <Block>[
    Block(
      name: 'Warm-up, building',
      duration: Duration(minutes: 10),
      target: _z2,
      cue: 'Finish it breathing hard but in control.',
    ),
  ],
  groups: <BlockGroup>[
    BlockGroup(
      iterations: 4,
      blocks: <Block>[
        Block(
          name: 'Work',
          duration: Duration(minutes: 4),
          target: Target(TargetType.hrPctMax, 0.9, 0.95),
          cue: 'Hard enough that you could not hold a conversation.',
        ),
        Block(
          name: 'Active recovery',
          duration: Duration(minutes: 3),
          target: Target(TargetType.hrPctMax, 0.7, 0.7),
        ),
      ],
    ),
  ],
  cooldown: <Block>[
    Block(name: 'Cool-down', duration: Duration(minutes: 5), target: _z1),
  ],
  why:
      'Four hard efforts with easy walking between: the session that moves '
      'your fitness most.',
);

const SessionPlan _easy = SessionPlan(
  key: 'n-w10-z2',
  kind: SessionKind.easy,
  title: 'Easy 45',
  minutes: 45,
  warmup: <Block>[
    Block(name: 'Warm-up', duration: Duration(minutes: 5), target: _z1),
  ],
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        Block(
          name: 'Steady walk, hill walk or jog',
          duration: Duration(minutes: 35),
          target: _z2,
          cue: 'You can talk in full sentences the whole way.',
        ),
      ],
    ),
  ],
  cooldown: <Block>[
    Block(name: 'Cool-down', duration: Duration(minutes: 5), target: _z1),
  ],
  why: 'Steady and conversational. This is the base the hard days stand on.',
);

const SessionPlan _brisk = SessionPlan(
  key: 'n-w03-brisk',
  kind: SessionKind.walk,
  title: 'Brisk blocks',
  minutes: 31,
  warmup: <Block>[
    Block(
      name: 'Warm-up walk',
      duration: Duration(minutes: 5),
      target: Target(TargetType.rpe, 9, 11),
    ),
  ],
  groups: <BlockGroup>[
    BlockGroup(
      iterations: 3,
      blocks: <Block>[
        Block(
          name: 'Brisk walk or stairs',
          duration: Duration(minutes: 5),
          target: Target(TargetType.rpe, 12, 14),
        ),
        Block(
          name: 'Easy walk',
          duration: Duration(minutes: 3),
          target: Target(TargetType.rpe, 6, 11),
        ),
      ],
    ),
  ],
  cooldown: <Block>[
    Block(
      name: 'Cool-down walk',
      duration: Duration(minutes: 5),
      target: Target(TargetType.rpe, 6, 10),
    ),
  ],
);

// Week 1's whole session is one block.
const SessionPlan _mobility = SessionPlan(
  key: 'n-w01-mob',
  kind: SessionKind.walk,
  title: 'Breathing and mobility',
  minutes: 10,
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        Block(
          name: 'Breathing and stretching',
          duration: Duration(minutes: 10),
          target: Target(TargetType.rpe, 6, 8),
        ),
      ],
    ),
  ],
  why: 'Ten gentle minutes. The first week only asks you to turn up.',
);

const Target _rir = Target(TargetType.rir, 2, 2);

Block _lift(
  String name,
  int sets,
  String reps, {
  int rest = 120,
  String? cue,
}) => Block(
  name: name,
  sets: sets,
  reps: reps,
  restSeconds: rest,
  target: _rir,
  cue: cue,
);

final SessionPlan _strength = SessionPlan(
  key: 'n-w10-str-a',
  kind: SessionKind.strength,
  title: 'Strength A',
  minutes: 42,
  warmup: const <Block>[
    Block(
      name: 'Easy walk and leg swings',
      duration: Duration(minutes: 5),
      target: Target(TargetType.rpe, 9, 11),
    ),
  ],
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        _lift(
          'Goblet squat',
          3,
          '8–15',
          cue: 'Elbows inside the knees, chest tall.',
        ),
        _lift('Bulgarian split squat', 3, '8–12 per leg'),
        _lift('Sliding leg curl', 3, '8–15', rest: 60),
        _lift('Push-up', 2, '6–15', rest: 60),
        _lift('Pull-up', 2, '5–10'),
        _lift('Single-leg calf raise', 3, '10–25 per leg', rest: 60),
        const Block(
          name: 'Hollow-body hold',
          sets: 2,
          duration: Duration(seconds: 30),
          restSeconds: 60,
          cue: 'Lower back pressed into the floor.',
        ),
      ],
    ),
  ],
  why: 'Legs first. Every set ends with a couple of good reps still in you.',
);

const SessionPlan _snack = SessionPlan(
  key: 'snack',
  kind: SessionKind.snack,
  title: 'Movement snack',
  minutes: 2,
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        Block(
          name: 'Easy walk',
          duration: Duration(minutes: 2),
          target: Target(TargetType.rpe, 6, 9),
        ),
      ],
    ),
  ],
);

// One session of each kind from week 10.
List<SessionPlan> _week10() {
  final List<SessionPlan> all = weekSessions(
    10,
    equipment: const <Equipment>{Equipment.dumbbells, Equipment.pullUpBar},
    cardio: CardioActivity.walking,
  );
  return <SessionPlan>[
    for (final SessionKind kind in SessionKind.values)
      ...all.where((SessionPlan p) => p.kind == kind).take(1),
  ];
}

DateTime _day(int offset, [int hour = 18]) =>
    DateTime(2026, 12, 8 + offset, hour);

final List<ScheduledSession> _week = <ScheduledSession>[
  ScheduledSession(plan: _intervals, at: _day(0)),
  ScheduledSession(plan: _snack, at: _day(1, 11)),
  ScheduledSession(plan: _strength, at: _day(2)),
  ScheduledSession(plan: _easy, at: _day(3)),
  ScheduledSession(plan: _strength, at: _day(4)),
  ScheduledSession(plan: _brisk, at: _day(4, 8)),
  ScheduledSession(plan: _intervals, at: _day(6)),
];

// The same week once its first days are behind it.
final List<SessionLog> _logs = <SessionLog>[
  SessionLog(
    id: 'a',
    sessionKey: _intervals.key,
    plannedFor: _day(0, 0),
    outcome: SessionOutcome.done,
  ),
  SessionLog(
    id: 'b',
    sessionKey: _strength.key,
    plannedFor: _day(2, 0),
    outcome: SessionOutcome.partial,
  ),
  SessionLog(
    id: 'c',
    sessionKey: _easy.key,
    plannedFor: _day(3, 0),
    outcome: SessionOutcome.skipped,
  ),
  SessionLog(
    id: 'd',
    sessionKey: _strength.key,
    plannedFor: _day(4, 0),
    outcome: SessionOutcome.done,
  ),
];

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 9, 28),
  startedOn: DateTime(2026, 9, 28),
  birthYear: 1996,
  startWeek: 1,
  bodyKg: 65,
);

Widget _action(String label) =>
    FilledButton(onPressed: () {}, child: Text(label));

Widget _gap() => const SizedBox(height: DialSpace.l);

// Each scene: its widgets, top to bottom, and what to tap before the shot.
typedef _Scene = ({
  List<Widget> Function() build,
  Future<void> Function(WidgetTester tester)? act,
  bool sheet,
});

final Map<String, _Scene> _scenes = <String, _Scene>{
  'today': (
    build: () => <Widget>[
      SessionHero(
        session: _week.first,
        now: _now,
        action: _action('Preview on Watch'),
      ),
      _gap(),
      WeekStrip(sessions: _week, logs: const <SessionLog>[], today: _now),
    ],
    act: null,
    sheet: false,
  ),
  'eased': (
    build: () => <Widget>[
      SessionHero(
        session: ScheduledSession(
          plan: _easy,
          at: _day(0),
          swappedFrom: _intervals,
        ),
        now: _now,
        readiness: const Readiness(ReadinessLevel.easy, <String>[
          'Your heart was working harder overnight than usual.',
          'You slept less than six hours.',
        ]),
        action: _action('Preview on Watch'),
      ),
      _gap(),
      SessionBlocks(plan: _easy, hrMax: _hrMax),
    ],
    act: null,
    sheet: false,
  ),
  'strength': (
    build: () => <Widget>[
      SessionHero(
        session: ScheduledSession(plan: _strength, at: _day(2)),
        now: _now,
        action: _action('How did it go?'),
      ),
      _gap(),
      SessionBlocks(plan: _strength),
    ],
    act: null,
    sheet: false,
  ),
  'first-week': (
    build: () => <Widget>[
      SessionHero(
        session: ScheduledSession(plan: _mobility, at: _day(0)),
        now: _now,
        action: _action('How did it go?'),
      ),
      _gap(),
      const SessionBlocks(plan: _mobility),
      _gap(),
      SessionHero(
        session: ScheduledSession(plan: _snack, at: _day(0, 11)),
        now: _now,
      ),
    ],
    act: null,
    sheet: false,
  ),
  // The programme's own week 10, as the engine builds it.
  'programme': (
    build: () => <Widget>[
      for (final SessionPlan plan in _week10()) ...<Widget>[
        SessionHero(
          session: ScheduledSession(plan: plan, at: _day(0)),
          now: _now,
        ),
        _gap(),
        SessionBlocks(plan: plan, hrMax: _hrMax),
        _gap(),
      ],
    ],
    act: null,
    sheet: false,
  ),
  'rest': (
    build: () => <Widget>[
      SessionHero(session: null, now: _now),
      _gap(),
      WeekStrip(sessions: _week, logs: _logs, today: _now),
    ],
    act: null,
    sheet: false,
  ),
  'blocks': (
    build: () => <Widget>[
      SessionBlocks(plan: _intervals, hrMax: _hrMax),
      _gap(),
      SessionBlocks(plan: _brisk),
    ],
    act: null,
    sheet: false,
  ),
  'progress': (
    build: () => <Widget>[
      const ProgressCard(week: 10, weeks: 16, sessionsDone: 41),
      _gap(),
      const ProgressCard(
        week: 12,
        weeks: 16,
        sessionsDone: 52,
        lighterWeek: true,
      ),
      _gap(),
      const ProgressCard(week: 1, weeks: 16, sessionsDone: 1),
      _gap(),
      const ProgressCard(week: 9, weeks: 16, sessionsDone: 37),
      _gap(),
      MealCard(guide: nutritionFor(_profile, strengthDay: true)),
    ],
    act: null,
    sheet: false,
  ),
  'check-in': (
    build: () => <Widget>[
      SessionCheckInSheet(
        plan: _intervals,
        onSubmit: (SessionCheckInAnswer _) {},
        onClose: () {},
      ),
    ],
    act: (WidgetTester tester) async {
      await _tap(tester, find.text('Done'));
      await tester.ensureVisible(find.byType(Slider));
      await tester.pumpAndSettle();
      await tester.drag(find.byType(Slider), const Offset(60, 0));
      await _tap(tester, find.text('Fine'));
    },
    sheet: true,
  ),
  'check-in-rest-value': (
    build: () => <Widget>[
      SessionCheckInSheet(
        plan: _easy,
        onSubmit: (SessionCheckInAnswer _) {},
        onClose: () {},
      ),
    ],
    act: (WidgetTester tester) async {
      await _tap(tester, find.text('Part of it'));
      // A tap where the thumb already rests still rates it.
      await _tap(tester, find.byType(Slider));
    },
    sheet: true,
  ),
  'check-in-new': (
    build: () => <Widget>[
      SessionCheckInSheet(
        plan: _strength,
        onSubmit: (SessionCheckInAnswer _) {},
        onClose: () {},
      ),
    ],
    act: null,
    sheet: true,
  ),
  'next-day': (
    build: () => <Widget>[
      NextDayCheckSheet(
        sessionTitle: _intervals.title,
        onSubmit: (Felt _) {},
        onClose: () {},
      ),
    ],
    act: (WidgetTester tester) async {
      await _tap(tester, find.text('Drained'));
    },
    sheet: true,
  ),
  'coach-empty': (build: () => <Widget>[_coachCard()], act: null, sheet: false),
  'coach-note': (
    build: () => <Widget>[_coachCard(note: _coachNote)],
    act: null,
    sheet: false,
  ),
  'coach-needs-email': (
    build: () => <Widget>[_coachCard(reach: CoachReach.needsEmail)],
    act: null,
    sheet: false,
  ),
  'coach-offline': (
    build: () => <Widget>[_coachCard(reach: CoachReach.offline)],
    act: null,
    sheet: false,
  ),
  'coach-ask': (
    build: () => <Widget>[
      CoachAskSheet(
        onAsk: (String _) async => const CoachFailed(CoachFailure.other),
        onClose: () {},
      ),
    ],
    act: null,
    sheet: true,
  ),
  'coach-ask-answer': (
    build: () => <Widget>[
      CoachAskSheet(
        onAsk: (String _) async => const CoachFailed(CoachFailure.other),
        onClose: () {},
        question: 'Can I swap today’s walk for a bike ride?',
        answer: const CoachAskAnswer(
          'Yes. Today is an easy 30 minutes, so a steady ride at the same '
          'easy effort does the same job: you should be able to talk in full '
          'sentences the whole way.',
          swapTo: 'Cycling',
        ),
      ),
    ],
    act: null,
    sheet: true,
  ),
  'coach-ask-enough': (
    build: () => <Widget>[
      CoachAskSheet(
        onAsk: (String _) async => const CoachFailed(CoachFailure.other),
        onClose: () {},
        question: 'I missed Tuesday',
        answer: const CoachFailed(CoachFailure.enough),
      ),
    ],
    act: null,
    sheet: true,
  ),
};

final CoachNote _coachNote = CoachNote(
  wentWell:
      'You did all three sessions, and Thursday’s intervals went from 3 to 4 '
      'rounds at effort 15.',
  watch:
      'Saturday’s squats felt worse the next day. Keep 2 reps in reserve '
      'rather than chasing the top of the range.',
  focus:
      'Keep Tuesday’s walk truly easy, so Thursday’s intervals get your best '
      'effort.',
  meal: 'On strength days, put the protein on the plate first.',
  writtenAt: _now.subtract(const Duration(days: 2)),
  sawHealth: true,
);

Widget _coachCard({CoachReach reach = CoachReach.ready, CoachNote? note}) =>
    CoachCard(
      reach: reach,
      today: _now,
      note: note,
      onReview: (BuildContext _) {},
      onAsk: (BuildContext _) {},
      onAccount: () {},
    );

// ---------------------------------------------------------------------------
// The whole page, against the real engine.

class _FakeWatch implements WatchWorkouts {
  _FakeWatch(this.completed);

  final Set<String> completed;

  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<bool> requestAccess() async => true;
  @override
  Future<void> scheduleWeek(
    List<ScheduledSession> sessions, {
    required int hrMax,
    required CardioActivity cardio,
  }) async {}
  @override
  Future<void> preview(
    ScheduledSession session, {
    required int hrMax,
    required CardioActivity cardio,
  }) async {}
  @override
  Future<Set<String>> completedIds(DateTime since) async => completed;
}

TrainingProfile _pageProfile({
  DateTime? weekSetAt,
  int? startWeek = 1,
  Set<int> weekdays = const <int>{2, 4, 6},
}) => TrainingProfile(
  weekSetAt: weekSetAt ?? DateTime(2026, 9, 29, 8),
  startedOn: DateTime(2026, 9, 29),
  birthYear: 1996,
  startWeek: startWeek,
  bodyKg: 65,
  weekdays: weekdays,
  equipment: const <Equipment>{Equipment.dumbbells, Equipment.pullUpBar},
);

// Chosen days that put intervals alone on the render's Tuesday in week 10.
final TrainingProfile _intervalsProfile =
    <Set<int>>[
          for (int bits = 0; bits < 1 << 7; bits++)
            <int>{
              for (int d = 1; d <= 7; d++)
                if (bits & (1 << (d - 1)) != 0) d,
            },
        ]
        .where((Set<int> days) => days.contains(2))
        .map((Set<int> days) => _pageProfile(weekdays: days))
        .firstWhere((TrainingProfile p) {
          final List<ScheduledSession> today = <ScheduledSession>[
            for (final ScheduledSession s in upcoming(
              profile: p,
              logs: _week10Logs(p, today: false),
              readiness: const Readiness.unknown(),
              now: _now,
            ))
              if (s.at.day == _now.day) s,
          ];
          return today.length == 1 &&
              today.single.plan.kind == SessionKind.intervals;
        });

// Three days a week: strength and intervals share the Tuesday.
final TrainingProfile _week10Profile = _pageProfile();

// A clean week 10 so far: last week's sessions done and answered, the oldest
// anchoring the week. [today] adds today's session, logged.
List<SessionLog> _week10Logs(TrainingProfile p, {required bool today}) {
  final List<SessionPlan> week = weekSessions(
    10,
    equipment: p.equipment,
    cardio: p.cardio,
  );
  SessionLog log(String id, SessionPlan plan, int daysAgo, {Felt? next}) =>
      SessionLog(
        id: id,
        sessionKey: plan.key,
        plannedFor: _day(-daysAgo, 0),
        outcome: SessionOutcome.done,
        loggedAt: _day(-daysAgo, 19),
        effort: plan.kind == SessionKind.intervals ? 16 : 13,
        feltAfter: Felt.fine,
        feltNextDay: next,
        heart: plan.kind == SessionKind.intervals
            ? const SessionHeart(
                minutes: 31,
                avgBpm: 142,
                maxBpm: 171,
                below: 4,
                within: 16,
                above: 11,
              )
            : null,
      );
  return <SessionLog>[
    if (today)
      log(
        'today',
        week.firstWhere((SessionPlan s) => s.kind == SessionKind.intervals),
        0,
      ),
    log('c', week[2], 2, next: Felt.good),
    log('b', week[1], 3, next: Felt.fine),
    log('a', week[0], 5, next: Felt.good),
  ];
}

typedef _Page = ({
  TrainingProfile? profile,
  List<SessionLog> logs,
  CoachState? coach,
  double width,
  Readiness readiness,
  bool watch,
  bool watchAsked,
  Set<String> watchDone,
  String? check,
  Widget page,
  Future<void> Function(WidgetTester tester)? act,
});

_Page _page({
  TrainingProfile? profile,
  List<SessionLog> logs = const <SessionLog>[],
  CoachState? coach,
  double width = 390,
  Readiness readiness = const Readiness.unknown(),
  bool watch = false,
  bool watchAsked = true,
  Set<String> watchDone = const <String>{},
  String? check,
  Widget page = const TrainPage(),
  Future<void> Function(WidgetTester tester)? act,
}) => (
  profile: profile,
  logs: logs,
  coach: coach,
  width: width,
  readiness: readiness,
  watch: watch,
  watchAsked: watchAsked,
  watchDone: watchDone,
  check: check,
  page: page,
  act: act,
);

// The coach took over ten days ago: the week-10 sessions kept, one owed.
CoachState _coachWithRecord(TrainingProfile p) {
  final List<SessionLog> logs = _week10Logs(p, today: false);
  LedgerEntry entry(DateTime day, SessionPlan plan) => LedgerEntry(
    ref: SessionRef(startOfDay(day), 1),
    snapshot: snapshotOf(plan)!,
    closedAt: day,
  );
  final List<SessionPlan> week = weekSessions(
    10,
    equipment: p.equipment,
    cardio: p.cardio,
  );
  return CoachState(
    takenOverAt: _day(-10, 8),
    closedThrough: startOfDay(_day(-1)),
    ledger: <LedgerEntry>[
      entry(_day(-7, 0), week[2]),
      for (final SessionLog l in logs.reversed)
        entry(
          l.plannedFor,
          week.firstWhere((SessionPlan s) => s.key == l.sessionKey),
        ),
    ],
    medals: <MedalAward>[MedalAward('first-session', _day(-5, 19))],
    commitments: <Commitment>[
      Commitment(
        id: 'k1',
        what: 'Two workouts before Sunday.',
        made: startOfDay(_day(-2)),
        by: startOfDay(_day(5)),
        measure: CommitMeasure.workouts,
        target: 2,
      ),
    ],
  );
}

// Yesterday evening's session, done, its next-day check still open.
List<SessionLog> _awaiting(TrainingProfile p) {
  final List<SessionLog> logs = _week10Logs(p, today: false);
  final SessionLog last = logs.first;
  return <SessionLog>[
    SessionLog(
      id: 'y',
      sessionKey: last.sessionKey,
      plannedFor: _day(-1, 0),
      outcome: SessionOutcome.done,
      loggedAt: _day(-1, 19),
      effort: 13,
      feltAfter: Felt.fine,
    ),
    ...logs.skip(1),
  ];
}

// Yesterday's session with a check-in that changes the plan.
List<SessionLog> _flagged(TrainingProfile p, {Felt? after, Felt? nextDay}) {
  final List<SessionLog> logs = _week10Logs(p, today: false);
  return <SessionLog>[
    SessionLog(
      id: 'y',
      sessionKey: logs.first.sessionKey,
      plannedFor: _day(-1, 0),
      outcome: SessionOutcome.done,
      loggedAt: _day(-1, 19),
      effort: 17,
      feltAfter: after ?? Felt.fine,
      feltNextDay: nextDay,
    ),
    ...logs.skip(1),
  ];
}

final Map<String, _Page> _pages = <String, _Page>{
  'page-setup': _page(
    act: (WidgetTester tester) async {
      await tester.enterText(find.byType(TextField).first, '1996');
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    },
  ),
  'page-week-1': _page(
    profile: _pageProfile(weekSetAt: DateTime(2026, 12, 8, 8)),
  ),
  'page-week-5': _page(
    profile: _pageProfile(weekSetAt: DateTime(2026, 12, 8, 8), startWeek: 5),
  ),
  'page-placement': _page(
    profile: _pageProfile(startWeek: null),
    logs: _week10Logs(_week10Profile, today: false),
  ),
  'page-day': _page(
    profile: _week10Profile,
    logs: _week10Logs(_week10Profile, today: false),
  ),
  'page-day-record': _page(
    profile: _week10Profile,
    logs: _week10Logs(_week10Profile, today: false),
    coach: _coachWithRecord(_week10Profile),
  ),
  'page-day-record-wide': _page(
    profile: _week10Profile,
    logs: _week10Logs(_week10Profile, today: false),
    coach: _coachWithRecord(_week10Profile),
    width: 1100,
  ),
  'page-day-watch': _page(
    profile: _intervalsProfile,
    logs: _week10Logs(_intervalsProfile, today: false),
    watch: true,
  ),
  'page-watch-ask': _page(
    profile: _intervalsProfile,
    logs: _week10Logs(_intervalsProfile, today: false),
    watch: true,
    watchAsked: false,
  ),
  'page-watch-finished': _page(
    profile: _intervalsProfile,
    logs: _week10Logs(_intervalsProfile, today: false),
    watch: true,
    watchDone: <String>{
      upcoming(
        profile: _intervalsProfile,
        logs: _week10Logs(_intervalsProfile, today: false),
        readiness: const Readiness.unknown(),
        now: _now,
      ).first.id,
    },
  ),
  'page-dropped-back': _page(
    profile: _week10Profile,
    logs: _flagged(_week10Profile, nextDay: Felt.worse),
  ),
  'page-day-eased': _page(
    profile: _intervalsProfile,
    logs: _week10Logs(_intervalsProfile, today: false),
    readiness: const Readiness(ReadinessLevel.easy, <String>[
      'Your heart was working harder overnight than usual.',
      'You slept less than six hours.',
    ]),
  ),
  'page-day-logged': _page(
    profile: _intervalsProfile,
    logs: _week10Logs(_intervalsProfile, today: true),
  ),
  'page-next-day': _page(
    profile: _intervalsProfile,
    logs: _awaiting(_intervalsProfile),
  ),
  'page-next-day-sheet': _page(
    profile: _intervalsProfile,
    logs: _awaiting(_intervalsProfile),
    check: 'y',
  ),
  'page-log-sheet': _page(
    profile: _week10Profile,
    logs: _week10Logs(_week10Profile, today: false),
    act: (WidgetTester tester) async {
      await _tap(tester, find.text(TrainPage.logLabel));
    },
  ),
  'page-settings': _page(
    profile: _week10Profile,
    page: const TrainSettingsPage(),
  ),
  // Health shared under the old words, so the row asks again.
  'page-settings-coach': _page(
    profile: _week10Profile.copyWith(coachSeesHealth: true),
    coach: const CoachState(
      runsPlan: true,
      seesHabits: true,
      habitsWords: coachHabitsWords,
      seesCalendar: true,
    ),
    page: const TrainCoachSettingsPage(),
    act: (WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.text(TrainSettingsPage.coachFoot),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    },
  ),
  'page-settings-coach-wide': _page(
    profile: _week10Profile.copyWith(coachSeesHealth: true),
    coach: const CoachState(runsPlan: true, seesHabits: true),
    page: const TrainCoachSettingsPage(),
    width: 1100,
    act: (WidgetTester tester) async {
      await tester.scrollUntilVisible(
        find.text(TrainSettingsPage.coachFoot),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
    },
  ),
  'page-settings-habits-ask': _page(
    profile: _week10Profile,
    coach: const CoachState(),
    page: const TrainCoachSettingsPage(),
    act: (WidgetTester tester) async {
      await _tap(tester, find.text(TrainSettingsPage.habitsLabel));
    },
  ),
  'page-settings-calendar-ask': _page(
    profile: _week10Profile,
    coach: const CoachState(),
    page: const TrainCoachSettingsPage(),
    act: (WidgetTester tester) async {
      await _tap(tester, find.text(TrainSettingsPage.calendarLabel));
    },
  ),
  'page-settings-habits-again': _page(
    profile: _week10Profile,
    coach: const CoachState(seesHabits: true),
    page: const TrainCoachSettingsPage(),
    act: (WidgetTester tester) async {
      await _tap(tester, find.text(TrainSettingsPage.habitsLabel));
    },
  ),
  'page-settings-health-again': _page(
    profile: _week10Profile.copyWith(coachSeesHealth: true),
    coach: const CoachState(),
    page: const TrainCoachSettingsPage(),
    act: (WidgetTester tester) async {
      await _tap(tester, find.text(TrainSettingsPage.healthLabel));
    },
  ),
};

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _loadFonts() async {
  for (final (String family, String file) in <(String, String)>[
    (DialFonts.display, 'RedHatDisplay'),
    (DialFonts.text, 'RedHatText'),
    (DialFonts.mono, 'RedHatMono'),
  ]) {
    await (FontLoader(
      family,
    )..addFont(rootBundle.load('assets/fonts/$file-Variable.ttf'))).load();
  }
}

void main() {
  setUpAll(_loadFonts);

  for (final (String look, Brightness brightness, double textScale)
      in <(String, Brightness, double)>[
        ('light', Brightness.light, 1),
        ('dark', Brightness.dark, 1),
        ('large', Brightness.light, 2),
      ]) {
    for (final MapEntry<String, _Scene> scene in _scenes.entries) {
      testWidgets('renders Train, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = const Size(390 * 2, 844 * 2);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final GlobalKey frame = GlobalKey();

        await tester.pumpWidget(
          MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: appTheme(Brightness.light),
            darkTheme: appTheme(Brightness.dark),
            home: Builder(
              builder: (BuildContext context) {
                final ThemeData theme = Theme.of(context);
                return Scaffold(
                  body: SingleChildScrollView(
                    child: RepaintBoundary(
                      key: frame,
                      child: ColoredBox(
                        color: scene.value.sheet
                            ? theme.bottomSheetTheme.backgroundColor ??
                                  theme.colorScheme.surfaceContainerLow
                            : theme.scaffoldBackgroundColor,
                        child: Padding(
                          padding: scene.value.sheet
                              ? EdgeInsets.zero
                              : const EdgeInsets.fromLTRB(
                                  DialSpace.gutter,
                                  DialSpace.xl,
                                  DialSpace.gutter,
                                  DialSpace.xl,
                                ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: scene.value.build(),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await scene.value.act?.call(tester);

        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            '$_dir/train-${scene.key}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty);
    }

    for (final MapEntry<String, _Page> scene in _pages.entries) {
      testWidgets('renders Train, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        final _Page page = scene.value;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(page.width * 2, 844 * 2);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        SharedPreferences.setMockInitialValues(<String, Object>{
          'trainWatchAsked': page.watchAsked,
        });
        if (page.watch) {
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        }
        final GlobalKey frame = GlobalKey();
        final User user = FakeUser('someone');

        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[
                userProvider.overrideWith((ref) => Stream<User?>.value(user)),
                offlineProvider.overrideWith(
                  (ref) => Stream<bool>.value(false),
                ),
                trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
                memoryJournal(),
                sealerProvider.overrideWithValue(FakeSealer()),
                trainingProfileProvider.overrideWithValue(
                  AsyncData<TrainingProfile?>(page.profile),
                ),
                sessionLogsProvider.overrideWithValue(
                  AsyncData<List<SessionLog>>(page.logs),
                ),
                everySessionLogProvider.overrideWithValue(
                  AsyncData<List<SessionLog>>(page.logs),
                ),
                coachStateProvider.overrideWithValue(
                  AsyncData<CoachState?>(page.coach),
                ),
                readinessProvider.overrideWithValue(page.readiness),
                claudeAllowedProvider.overrideWithValue(true),
                coachNoteFileProvider.overrideWithValue(null),
                calendarSourceProvider.overrideWithValue(_FakeCalendar()),
                watchWorkoutsProvider.overrideWithValue(
                  page.watch ? _FakeWatch(page.watchDone) : null,
                ),
              ],
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light),
                  darkTheme: appTheme(Brightness.dark),
                  home: page.page,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (page.check case final String id) {
            ProviderScope.containerOf(
              tester.element(find.byType(MaterialApp)),
            ).read(pendingTrainCheckProvider.notifier).request(id);
            await tester.pumpAndSettle();
          }
          await page.act?.call(tester);
          // As tall as the page's content, so one PNG shows all of it.
          final ScrollableState scroll = tester.state<ScrollableState>(
            find.byType(Scrollable).first,
          );
          final double extra = scroll.position.maxScrollExtent;
          if (extra > 0 &&
              page.check == null &&
              scene.key != 'page-log-sheet') {
            tester.view.physicalSize = Size(page.width * 2, (844 + extra) * 2);
            await tester.pumpAndSettle();
          }
        });
        debugDefaultTargetPlatformOverride = null;

        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            '$_dir/train-${scene.key}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty);
    }

    for (final MapEntry<String, _Player> scene in _players.entries) {
      testWidgets('renders Train, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        final Size size = scene.value.size;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        tester.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final GlobalKey frame = GlobalKey();
        DateTime t = _now;
        await tester.pumpWidget(
          RepaintBoundary(
            key: frame,
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: appTheme(Brightness.light),
              darkTheme: appTheme(Brightness.dark),
              home: SessionPlayerPage(
                plan: scene.value.plan,
                hrMax: _hrMax,
                now: () => t,
                effects: PlayerEffects.none,
                lastSets: scene.value.lastSets,
                inPounds: scene.value.inPounds,
              ),
            ),
          ),
        );
        await tester.pump();
        for (final (String? tap, Duration wait) in scene.value.script) {
          if (tap != null) {
            final Finder text = find.text(tap);
            await tester.tap(
              text.evaluate().isEmpty ? find.byTooltip(tap) : text,
            );
          }
          t = t.add(wait);
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(milliseconds: 300));
        }

        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            '$_dir/train-${scene.key}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
        await tester.pumpWidget(const SizedBox.shrink());
      }, skip: _dir.isEmpty);
    }
  }
}

// The session player at a moment: a plan, then taps (or none) each followed
// by a jump of the clock.
class _Player {
  const _Player(
    this.plan,
    this.script, {
    this.size = const Size(390, 844),
    this.lastSets = const <String, LastSet>{},
    this.inPounds = false,
  });

  final SessionPlan plan;
  final List<(String?, Duration)> script;
  final Size size;
  final Map<String, LastSet> lastSets;
  final bool inPounds;
}

SessionPlan _playerPlan(SessionKind kind, int week) => weekSessions(
  week,
  equipment: const <Equipment>{Equipment.dumbbells},
  cardio: CardioActivity.running,
).firstWhere((SessionPlan p) => p.kind == kind);

final Map<String, _Player> _players = <String, _Player>{
  'player-ready': _Player(
    _playerPlan(SessionKind.strength, 9),
    const <(String?, Duration)>[],
  ),
  'player-set': _Player(
    _playerPlan(SessionKind.strength, 9),
    const <(String?, Duration)>[
      (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
    ],
  ),
  'player-rest':
      _Player(_playerPlan(SessionKind.strength, 9), const <(String?, Duration)>[
        (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
        (SessionPlayerPage.doneLabel, Duration(seconds: 47)),
      ]),
  'player-rest-paused':
      _Player(_playerPlan(SessionKind.strength, 9), const <(String?, Duration)>[
        (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
        (SessionPlayerPage.doneLabel, Duration(seconds: 20)),
        (SessionPlayerPage.pauseTooltip, Duration(minutes: 2)),
      ]),
  'player-set-last-lb': _Player(
    _playerPlan(SessionKind.strength, 9),
    const <(String?, Duration)>[
      (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
    ],
    lastSets: <String, LastSet>{'goblet-squat-db': (reps: 12, kg: 16)},
    inPounds: true,
  ),
  'player-cardio': _Player(
    _playerPlan(SessionKind.intervals, 10),
    const <(String?, Duration)>[
      (SessionPlayerPage.startLabel, Duration(minutes: 11, seconds: 72)),
    ],
  ),
  'player-wide': _Player(
    _playerPlan(SessionKind.strength, 9),
    const <(String?, Duration)>[
      (SessionPlayerPage.startLabel, Duration(minutes: 5, seconds: 3)),
    ],
    size: Size(1100, 760),
  ),
};

class _FakeCalendar implements CalendarSource {
  @override
  Future<CalendarAccess> access() async => CalendarAccess.full;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<CalendarEvent>> events(DateTime start, DateTime end) async =>
      const <CalendarEvent>[];
}
