// Renders Train's Progress place, a session's detail, the heart-rate chart
// and the set-fix sheet to PNGs on invented data, in each state that
// matters: 390x844 in light and dark, the dense ones at twice the text size,
// and a wide Mac frame. A screen that scrolls is also written at its full
// height (-full). Skipped unless a directory is given:
//   flutter test test/train_progress_render_test.dart --dart-define=RENDER_DIR=<dir>
//       [--dart-define=THEME=terminal]
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart' show Grade;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/home/train_shell.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/progress/progress_place.dart';
import 'package:tracker/train/progress/session_detail_page.dart';
import 'package:tracker/train/progress/set_fix_sheet.dart';
import 'package:tracker/train/rewards/ledger_engine.dart' show LogFact;
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/ui/train_heart_chart.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// THEME renders under one theme by id; Paper when unset.
final PenchantTheme _theme = PenchantTheme.byId(
  const String.fromEnvironment('THEME'),
);

final DateTime _now = DateTime(2026, 12, 9, 20);
final DateTime _today = startOfDay(_now);
const int _hrMax = 181;

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2025, 12, 15),
  startedOn: DateTime(2025, 12, 15),
  birthYear: 1988,
  equipment: const <Equipment>{Equipment.dumbbells},
  kit: const KitLoads(
    db: ListRack(weights: <double>[5, 7, 8, 10, 12.5, 15, 17.5, 20], count: 2),
  ),
);

const Zone _rir = Zone(ZoneType.rir, 1, 3);

SessionSpec _strength(String title, {double squatKg = 12.5}) => SessionSpec(
  kind: SessionKind.strength,
  title: title,
  warmup: const <StepSpec>[StepSpec(variant: 'warm-up', seconds: 300)],
  groups: <GroupSpec>[
    for (final StepSpec s in <StepSpec>[
      StepSpec(
        variant: 'goblet-squat-db',
        sets: 3,
        reps: '10',
        restSec: 60,
        kg: squatKg,
        zone: _rir,
      ),
      const StepSpec(
        variant: 'push-up',
        sets: 3,
        reps: '8-12',
        restSec: 60,
        zone: _rir,
      ),
      const StepSpec(
        variant: 'one-arm-row',
        sets: 3,
        reps: '12',
        restSec: 60,
        kg: 10,
        zone: _rir,
      ),
      const StepSpec(
        variant: 'romanian-deadlift-db',
        sets: 3,
        reps: '12',
        restSec: 60,
        kg: 12.5,
        zone: _rir,
      ),
      const StepSpec(
        variant: 'overhead-press-db',
        sets: 3,
        reps: '10',
        restSec: 60,
        kg: 7,
        zone: _rir,
      ),
      const StepSpec(
        variant: 'reverse-lunge',
        sets: 3,
        reps: '10',
        restSec: 60,
        zone: _rir,
      ),
      const StepSpec(variant: 'side-plank', sets: 3, reps: '40 s', restSec: 45),
    ])
      GroupSpec(steps: <StepSpec>[s]),
  ],
  cooldown: const <StepSpec>[StepSpec(variant: 'stretch', seconds: 180)],
);

const SessionSpec _easy = SessionSpec(
  kind: SessionKind.walk,
  title: 'Easy 30',
  warmup: <StepSpec>[
    StepSpec(variant: 'walk', seconds: 300, zone: Zone(ZoneType.hr, 50, 60)),
  ],
  groups: <GroupSpec>[
    GroupSpec(
      steps: <StepSpec>[
        StepSpec(
          variant: 'brisk-walk',
          seconds: 1260,
          zone: Zone(ZoneType.hr, 60, 70),
        ),
      ],
    ),
  ],
  cooldown: <StepSpec>[
    StepSpec(variant: 'walk', seconds: 300, zone: Zone(ZoneType.hr, 50, 60)),
  ],
);

const SessionSpec _intervals = SessionSpec(
  kind: SessionKind.intervals,
  title: '4 × 4 intervals',
  warmup: <StepSpec>[
    StepSpec(variant: 'walk', seconds: 600, zone: Zone(ZoneType.hr, 50, 65)),
  ],
  groups: <GroupSpec>[
    GroupSpec(
      rounds: 4,
      steps: <StepSpec>[
        StepSpec(variant: 'run', seconds: 240, zone: Zone(ZoneType.hr, 85, 95)),
        StepSpec(
          variant: 'walk',
          seconds: 180,
          zone: Zone(ZoneType.hr, 60, 70),
        ),
      ],
    ),
  ],
  cooldown: <StepSpec>[
    StepSpec(variant: 'walk', seconds: 300, zone: Zone(ZoneType.hr, 50, 60)),
  ],
  hrStop: 97,
);

SessionSnapshot _snap(SessionSpec spec, int minutes) => SessionSnapshot(
  key: 'c-${spec.title.hashCode.abs()}',
  spec: spec,
  minutes: minutes,
);

// The strength session as it went: five minutes of warm-up, each set and
// its rest, then the cool-down from 41:45 to 45:00.
List<StepMark> _strengthMarks() {
  final List<StepMark> marks = <StepMark>[const StepMark(step: 0, atSec: 0)];
  int t = 300;
  for (int step = 1; step <= 7; step++) {
    for (int set = 0; set < 3; set++) {
      marks.add(StepMark(step: step, atSec: t));
      t += 45;
      marks.add(StepMark(step: step, atSec: t, rest: true));
      t += 60;
    }
  }
  return marks..add(StepMark(step: 8, atSec: t));
}

// A heart rate that chases [target] bucket by bucket.
List<HeartBucket> _series(
  int seconds,
  double Function(int second) target, {
  double start = 92,
  double quick = 0.34,
  ({int from, int to})? gap,
  ({int at, double bpm})? peak,
}) {
  final List<HeartBucket> out = <HeartBucket>[];
  double hr = start;
  for (int t = 0; t < seconds; t += 10) {
    hr += (target(t) - hr) * quick;
    final double wobble = 1.6 * math.sin(t / 23) + 0.9 * math.sin(t / 7);
    if (gap != null && t >= gap.from && t < gap.to) {
      out.add((mean: double.nan, max: double.nan));
    } else if (peak != null && t == peak.at) {
      out.add((mean: peak.bpm - 3, max: peak.bpm));
    } else {
      out.add((mean: hr + wobble, max: hr + wobble + 2));
    }
  }
  return out;
}

List<HeartBucket> _strengthSeries({({int from, int to})? gap}) {
  final List<StepMark> marks = _strengthMarks();
  return _series(
    2700,
    (int t) {
      final StepMark at = marks.lastWhere((StepMark m) => m.atSec <= t);
      if (at.step == 0) return 104;
      if (at.step == 8) return 96;
      if (at.rest) return 108;
      return at.step == 2 ? 162 : 148 - at.step * 1.5;
    },
    gap: gap,
    peak: (at: 300 + 105 * 4 + 40, bpm: 158),
  );
}

const List<StepMark> _intervalMarks = <StepMark>[
  StepMark(step: 0, atSec: 0),
  StepMark(step: 1, atSec: 600),
  StepMark(step: 2, atSec: 840),
  StepMark(step: 1, atSec: 1020),
  StepMark(step: 2, atSec: 1260),
  StepMark(step: 1, atSec: 1440),
];

List<HeartBucket> _intervalSeries() => _series(
  1740,
  (int t) {
    final StepMark at = _intervalMarks.lastWhere((StepMark m) => m.atSec <= t);
    return switch (at.step) {
      0 => 108,
      1 => t > 1440 ? 171 : 168,
      _ => 122,
    };
  },
  quick: 0.2,
  peak: (at: 1730, bpm: 176),
);

List<HeartBucket> _easySeries() =>
    _series(1860, (int t) => t < 300 || t > 1560 ? 102 : 121, quick: 0.12);

final DateTime _wed = DateTime(2026, 12, 9);

SessionLog _strengthB({
  List<StepMark>? timeline,
  bool feedback = true,
  SessionHeart? heart = const SessionHeart(
    minutes: 45,
    avgBpm: 124,
    maxBpm: 158,
  ),
}) => SessionLog(
  id: 'b',
  sessionKey: 'c-b',
  plannedFor: _wed,
  outcome: SessionOutcome.done,
  startedAt: DateTime(2026, 12, 9, 18, 2),
  loggedAt: DateTime(2026, 12, 9, 18, 47),
  served: _snap(_strength('Strength B'), 45),
  ref: SessionRef(_wed, 1).toString(),
  timeline: timeline ?? _strengthMarks(),
  heart: heart,
  results: const <SetLog>[
    SetLog(step: 1, reps: 10, kg: 12.5),
    SetLog(step: 1, reps: 10, kg: 12.5),
    SetLog(step: 1, reps: 10, kg: 12.5),
    SetLog(step: 2, reps: 10),
    SetLog(step: 2, reps: 8),
    SetLog(step: 2, reps: 6),
    SetLog(step: 3, reps: 12, kg: 10),
    SetLog(step: 3, reps: 12, kg: 10),
    SetLog(step: 3, reps: 11, kg: 10),
    SetLog(step: 4, reps: 12, kg: 12.5),
    SetLog(step: 4, reps: 12, kg: 12.5),
    SetLog(step: 4, reps: 12, kg: 12.5),
    SetLog(step: 5, reps: 10, kg: 7),
    SetLog(step: 5, reps: 9, kg: 7),
    SetLog(step: 5, reps: 8, kg: 7),
    SetLog(step: 6, reps: 10),
    SetLog(step: 6, reps: 10),
    SetLog(step: 7, seconds: 40),
    SetLog(step: 7, seconds: 40),
    SetLog(step: 7, seconds: 35),
  ],
  breaches: const <BreachRecord>[
    BreachRecord(
      kind: BreachKind.hrHigh,
      step: 2,
      value: 158,
      verdict: BreachVerdict.rest,
      by: BreachBy.coach,
    ),
  ],
  feedback: feedback
      ? const SessionFeedback(
          enjoy: 4,
          load: LoadFeel.right,
          steps: <StepFeedback>[
            (step: 1, feel: StepFeel.right),
            (step: 2, feel: StepFeel.hard),
            (step: 3, feel: StepFeel.right),
            (step: 4, feel: StepFeel.easy),
            (step: 5, feel: StepFeel.right),
            (step: 6, feel: StepFeel.right),
            (step: 7, feel: StepFeel.right),
          ],
          blockers: <Blocker>[Blocker.time],
          next: NextWish.same,
        )
      : null,
);

final DateTime _fri = DateTime(2026, 12, 4);

final SessionLog _intervalLog = SessionLog(
  id: 'i',
  sessionKey: 'c-i',
  plannedFor: _fri,
  outcome: SessionOutcome.partial,
  startedAt: DateTime(2026, 12, 4, 7, 10),
  loggedAt: DateTime(2026, 12, 4, 7, 39),
  served: _snap(_intervals, 43),
  ref: SessionRef(_fri, 1).toString(),
  timeline: _intervalMarks,
  heart: const SessionHeart(
    minutes: 29,
    avgBpm: 139,
    maxBpm: 176,
    below: 3,
    within: 14,
    above: 2,
  ),
  breaches: const <BreachRecord>[
    BreachRecord(
      kind: BreachKind.hrStop,
      step: 1,
      value: 176,
      verdict: BreachVerdict.end,
      by: BreachBy.device,
    ),
  ],
  feedback: const SessionFeedback(
    enjoy: 2,
    load: LoadFeel.hard,
    pain: <PainArea>[PainArea.knee],
    next: NextWish.less,
  ),
);

final DateTime _tue = DateTime(2026, 12, 8);

// As an older build logged it: no start, no timeline, the three older
// answers.
final SessionLog _easyLog = SessionLog(
  id: 'e',
  sessionKey: 'c-e',
  plannedFor: _tue,
  outcome: SessionOutcome.done,
  loggedAt: DateTime(2026, 12, 8, 12, 51),
  served: _snap(_easy, 31),
  ref: SessionRef(_tue, 1).toString(),
  heart: const SessionHeart(
    minutes: 31,
    avgBpm: 118,
    maxBpm: 131,
    below: 4,
    within: 16,
    above: 1,
  ),
  effort: 12,
  feltAfter: Felt.good,
  note: 'Legs heavy from Monday, fine after ten minutes.',
);

final DateTime _sun = DateTime(2026, 12, 6);

final SessionLog _skippedLog = SessionLog(
  id: 's',
  sessionKey: 'c-s',
  plannedFor: _sun,
  outcome: SessionOutcome.skipped,
  loggedAt: DateTime(2026, 12, 6, 21),
  served: _snap(_easy, 31),
  ref: SessionRef(_sun, 1).toString(),
  note: 'Out all day.',
);

// A year of three sessions a week from 15 December 2025, the squat's load
// climbing, a session missed now and then, and the last two weeks by hand.
({List<SessionLog> logs, CoachState state}) _year() {
  final DateTime start = DateTime(2025, 12, 15);
  final List<SessionLog> logs = <SessionLog>[];
  final List<LedgerEntry> ledger = <LedgerEntry>[];
  const List<double> rack = <double>[5, 7, 8, 10, 12.5, 15];

  void add(SessionLog log) {
    logs.add(log);
    ledger.add(
      LedgerEntry(
        ref: SessionRef.parse(log.ref)!,
        snapshot: log.served,
        closedAt: addDays(log.plannedFor, 1),
      ),
    );
  }

  for (int w = 0; addDays(start, w * 7).isBefore(DateTime(2026, 11, 30)); w++) {
    final double kg = rack[math.min(rack.length - 2, w ~/ 12)];
    for (final (int day, String title, int minutes) in <(int, String, int)>[
      (0, 'Strength A', 40),
      (2, 'Easy 30', 31),
      (4, 'Strength B', 45),
    ]) {
      final DateTime d = addDays(start, w * 7 + day);
      final SessionRef ref = SessionRef(d, 1);
      final SessionSpec spec = title == 'Easy 30'
          ? _easy
          : _strength(title, squatKg: kg);
      if ((w % 13 == 6 && day == 2) || (w == 30 && day != 0)) {
        ledger.add(
          LedgerEntry(
            ref: ref,
            snapshot: _snap(spec, minutes),
            closedAt: addDays(d, 1),
            writtenOffAt: addDays(d, 9),
            writeOffWhy: 'Away',
          ),
        );
        continue;
      }
      add(
        SessionLog(
          id: 'y$w-$day',
          sessionKey: 'c-y',
          plannedFor: d,
          outcome: SessionOutcome.done,
          loggedAt: d.add(const Duration(hours: 19)),
          served: _snap(spec, minutes),
          ref: ref.toString(),
          heart: title == 'Easy 30'
              ? SessionHeart(
                  minutes: minutes + w % 3,
                  avgBpm: 126 - w ~/ 6,
                  maxBpm: 140 - w ~/ 8,
                )
              : null,
          results: title == 'Easy 30'
              ? const <SetLog>[]
              : <SetLog>[
                  for (int i = 0; i < 3; i++) SetLog(step: 1, reps: 10, kg: kg),
                  for (int i = 0; i < 3; i++)
                    SetLog(step: 2, reps: math.min(12, 5 + w ~/ 8) - i),
                  for (int i = 0; i < 3; i++)
                    SetLog(step: 3, reps: 12, kg: w < 20 ? 8 : 10),
                ],
        ),
      );
    }
  }
  final DateTime mon = DateTime(2026, 11, 30);
  add(
    SessionLog(
      id: 'm1',
      sessionKey: 'c-y',
      plannedFor: mon,
      outcome: SessionOutcome.done,
      loggedAt: mon.add(const Duration(hours: 19)),
      served: _snap(_strength('Strength A'), 40),
      ref: SessionRef(mon, 1).toString(),
      results: <SetLog>[
        for (int i = 0; i < 18; i++)
          SetLog(step: 1 + i ~/ 3, reps: 10, kg: i < 3 ? 12.5 : null),
      ],
    ),
  );
  add(_intervalLog);
  add(_skippedLog);
  final DateTime mon2 = DateTime(2026, 12, 7);
  add(
    SessionLog(
      id: 'm2',
      sessionKey: 'c-y',
      plannedFor: mon2,
      outcome: SessionOutcome.done,
      startedAt: mon2.add(const Duration(hours: 18, minutes: 20)),
      loggedAt: mon2.add(const Duration(hours: 19)),
      served: _snap(_strength('Strength A', squatKg: 15), 40),
      ref: SessionRef(mon2, 1).toString(),
      results: <SetLog>[
        for (int i = 0; i < 18; i++)
          SetLog(step: 1 + i ~/ 3, reps: 10, kg: i < 3 ? 15 : null),
      ],
    ),
  );
  add(_easyLog);
  add(_strengthB());

  final DateTime lastWeek = addDays(weekOfDay(_today), -7);
  return (
    logs: logs.reversed.toList(),
    state: CoachState(
      ledger: ledger,
      closedThrough: addDays(_today, -1),
      takenOverAt: start,
      longestStreak: 16,
      medals: <MedalAward>[
        MedalAward('first-session', start),
        MedalAward('first-full-week', addDays(start, 6)),
        MedalAward('sessions-10', addDays(start, 23)),
        MedalAward('streak-4', addDays(start, 27)),
        MedalAward('hours-10', addDays(start, 44)),
        MedalAward('sessions-50', addDays(start, 120)),
        MedalAward('hours-50', addDays(start, 230)),
        MedalAward('sessions-100', addDays(start, 250)),
        MedalAward(
          'pb-goblet-squat-db',
          DateTime(2026, 12, 7),
          detail: 'Goblet squat, 10 reps at 15 kg',
        ),
      ],
      verdicts: <VerdictRecord>[
        for (final (int i, Grade g) in <Grade>[
          Grade.a,
          Grade.a,
          Grade.b,
          Grade.a,
          Grade.c,
        ].indexed)
          VerdictRecord(
            week: addDays(lastWeek, -7 * (4 - i)),
            grade: g,
            at: addDays(lastWeek, -7 * (4 - i) + 6),
            messageId: 'v$i',
          ),
      ],
      commendations: <CommendationRecord>[
        CommendationRecord(
          week: addDays(lastWeek, -14),
          title: 'Showed up in the rain',
          at: addDays(lastWeek, -11),
          messageId: 'c1',
        ),
      ],
    ),
  );
}

DateTime weekOfDay(DateTime day) => addDays(day, 1 - day.weekday);

class _Health implements WorkoutHeartSource {
  const _Health({this.silent = false, this.none = false, this.empty = false});

  // Health cannot say.
  final bool silent;
  // No workout that day.
  final bool none;
  // A workout with no readings.
  final bool empty;

  @override
  Future<List<WorkoutSpan>?> workouts(DateTime from, DateTime to) async {
    if (silent) return null;
    if (none) return const <WorkoutSpan>[];
    return <WorkoutSpan>[
      if (from == _wed)
        WorkoutSpan(
          start: DateTime(2026, 12, 9, 18, 2),
          end: DateTime(2026, 12, 9, 18, 47),
          own: true,
        ),
      if (from == _fri)
        WorkoutSpan(
          start: DateTime(2026, 12, 4, 7, 10),
          end: DateTime(2026, 12, 4, 7, 39),
          own: true,
        ),
      if (from == _tue)
        WorkoutSpan(
          start: DateTime(2026, 12, 8, 12, 19),
          end: DateTime(2026, 12, 8, 12, 50),
        ),
    ];
  }

  @override
  Future<List<HeartMinute>?> byMinute(WorkoutSpan span) async => null;

  @override
  Future<List<HeartBucket>?> series(
    WorkoutSpan span, {
    Duration bucket = const Duration(seconds: 10),
  }) async {
    if (empty) {
      return <HeartBucket>[
        for (int i = 0; i < 60; i++) (mean: double.nan, max: double.nan),
      ];
    }
    final DateTime day = startOfDay(span.start);
    return day == _wed
        ? _strengthSeries(gap: (from: 1500, to: 1590))
        : day == _fri
        ? _intervalSeries()
        : _easySeries();
  }
}

const String _debrief =
    'Every squat set hit ten at 12.5 kg and you called it about right, so '
    'Saturday goes to 15. Push-ups were the hard part: I’ve taken them to '
    'two sets of eight until they stop grinding.';

final List<StoredMessage> _messages = <StoredMessage>[
  StoredMessage(
    'd1',
    CoachMessage(
      role: MessageRole.coach,
      at: DateTime(2026, 12, 9, 18, 49),
      trigger: CoachTrigger.afterSession,
      text: _debrief,
      outcomes: const <ActionOutcome>[
        ActionOutcome(
          type: 'adjust_step',
          applied: true,
          summary: 'Changed Goblet squat in Strength A on Saturday to 15 kg',
        ),
        ActionOutcome(
          type: 'adjust_step',
          applied: true,
          summary: 'Changed Push-up in Strength B to 2 sets of 8',
        ),
      ],
    ),
  ),
];

enum _Logs { year, one, none, loading, error }

List<Override> _overrides({
  _Logs logs = _Logs.year,
  SessionLog? detail,
  WorkoutHeartSource health = const _Health(),
  bool offline = false,
  bool coach = true,
  FakeTrackerWrites? writes,
}) {
  final ({List<SessionLog> logs, CoachState state}) year = _year();
  final List<SessionLog> all = switch (logs) {
    _Logs.year => <SessionLog>[
      for (final SessionLog l in year.logs)
        detail != null && l.id == detail.id ? detail : l,
    ],
    _Logs.one => <SessionLog>[detail ?? _strengthB()],
    _ => const <SessionLog>[],
  };
  final AsyncValue<List<SessionLog>> value = switch (logs) {
    _Logs.loading => const AsyncLoading<List<SessionLog>>(),
    _Logs.error => AsyncError<List<SessionLog>>(
      StateError('unavailable'),
      StackTrace.empty,
    ),
    _ => AsyncData<List<SessionLog>>(all),
  };
  final CoachState state = switch (logs) {
    _Logs.year => year.state,
    _ => CoachState(
      closedThrough: addDays(_today, -1),
      takenOverAt: _today,
      ledger: <LedgerEntry>[
        for (final SessionLog l in all)
          LedgerEntry(
            ref: SessionRef.parse(l.ref)!,
            snapshot: l.served,
            closedAt: addDays(l.plannedFor, 1),
          ),
      ],
    ),
  };
  return <Override>[
    userProvider.overrideWith((ref) => Stream<FakeUser>.value(FakeUser('u'))),
    offlineProvider.overrideWith((ref) => Stream<bool>.value(offline)),
    todayProvider.overrideWith(() => FixedToday(_today)),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(
        logs == _Logs.year
            ? _profile
            : TrainingProfile(
                weekSetAt: _today,
                startedOn: _today,
                birthYear: 1988,
              ),
      ),
    ),
    everySessionLogProvider.overrideWithValue(value),
    weighInsProvider.overrideWithValue(
      AsyncData<List<LoggedWeighIn>>(<LoggedWeighIn>[
        LoggedWeighIn(
          WeighIn(at: DateTime(2026, 12, 7, 7, 40), kg: 82.4),
          id: 'w1',
          createdAt: DateTime(2026, 12, 7, 7, 40),
        ),
      ]),
    ),
    bodyHealthProvider.overrideWith((ref) async => BodyHealth.none),
    rewardsInputsProvider.overrideWithValue(switch (logs) {
      _Logs.loading => const AsyncLoading<RewardsInputs?>(),
      _Logs.error => AsyncError<RewardsInputs?>(
        StateError('unavailable'),
        StackTrace.empty,
      ),
      _ => AsyncData<RewardsInputs?>(
        coach
            ? RewardsInputs(
                state: state,
                logs: <LogFact>[for (final SessionLog l in all) logFact(l)],
                now: _now,
                workoutKm: logs == _Logs.year ? 412 : null,
              )
            : null,
      ),
    }),
    coachMessagesProvider.overrideWithValue(
      AsyncData<List<StoredMessage>>(_messages),
    ),
    coachMessageTextProvider.overrideWith((ref, String id) async => _debrief),
    workoutHeartSourceProvider.overrideWithValue(health),
    trackerWritesProvider.overrideWithValue(writes ?? FakeTrackerWrites()),
  ];
}

class _Scene {
  const _Scene(
    this.build, {
    this.overrides,
    this.large = false,
    this.wide = false,
    this.card = false,
    this.act,
    this.platform = TargetPlatform.iOS,
  });

  final Widget Function() build;
  final List<Override> Function()? overrides;

  /// Also at twice the text size and under reduce motion, and in a wide Mac
  /// frame.
  final bool large;
  final bool wide;

  /// A widget on the page's ground rather than a whole screen.
  final bool card;
  final Future<void> Function(WidgetTester tester)? act;
  final TargetPlatform platform;
}

final TrainShell _shell = TrainShell(onPlace: (_) {}, onSettings: () {});

List<HeartReading> _readings(List<HeartBucket> series) => <HeartReading>[
  for (final (int i, HeartBucket b) in series.indexed)
    if (b.mean.isFinite) HeartReading(i * 10 + 5, b.mean),
];

List<HeartSpan> _intervalSpans(double until) => <HeartSpan>[
  for (final (int i, StepMark m) in _intervalMarks.indexed)
    if (m.atSec < until)
      HeartSpan(
        start: m.atSec.toDouble(),
        end: math.min(
          until,
          i + 1 < _intervalMarks.length
              ? _intervalMarks[i + 1].atSec.toDouble()
              : until,
        ),
        phase: switch (m.step) {
          0 => TrainPhase.warmUp,
          1 => TrainPhase.work,
          _ => TrainPhase.rest,
        },
        low: switch (m.step) {
          0 => 0.5 * _hrMax,
          1 => 0.85 * _hrMax,
          _ => 0.6 * _hrMax,
        },
        high: switch (m.step) {
          0 => 0.65 * _hrMax,
          1 => 0.95 * _hrMax,
          _ => 0.7 * _hrMax,
        },
      ),
];

Widget _live(double until) => SizedBox(
  height: 64,
  child: TrainHeartChart.live(
    readings: <HeartReading>[
      for (final HeartReading r in _readings(_intervalSeries()))
        if (r.seconds <= until) r,
    ],
    hrMax: _hrMax,
    spans: _intervalSpans(until),
    stopBpm: 0.97 * _hrMax,
    end: until,
  ),
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder.first);
  await tester.pump(const Duration(milliseconds: 400));
  await tester.tap(finder.first);
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(seconds: 1));
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'chart': _Scene(
    card: true,
    large: true,
    () => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TrainCard(
          padding: const EdgeInsets.fromLTRB(14, 16, 16, 16),
          child: TrainHeartChart(
            readings: _readings(_intervalSeries()),
            hrMax: _hrMax,
            spans: _intervalSpans(1740),
            marks: const <HeartMark>[HeartMark(1735, 176, stop: true)],
            stopBpm: 0.97 * _hrMax,
            end: 1740,
            selected: 700,
            phaseWords: const <TrainPhase, String>{
              TrainPhase.warmUp: 'Warm-up',
              TrainPhase.work: 'Work',
              TrainPhase.rest: 'Recovery',
              TrainPhase.coolDown: 'Cool-down',
            },
          ),
        ),
        const SizedBox(height: DialSpace.m),
        TrainCard(
          padding: const EdgeInsets.fromLTRB(14, 16, 16, 16),
          child: TrainHeartChart(
            readings: _readings(_easySeries()),
            hrMax: _hrMax,
          ),
        ),
        const SizedBox(height: DialSpace.m),
        TrainCard(child: _live(380)),
        const SizedBox(height: DialSpace.s),
        TrainCard(child: _live(1130)),
        const SizedBox(height: DialSpace.s),
        TrainCard(child: _live(1700)),
      ],
    ),
  ),
  'set-fix': _Scene(
    large: true,
    () => const _SheetGround(
      SetFixSheet(
        exercise: 'Goblet squat',
        set: 2,
        loads: <double>[5, 7, 8, 10, 12.5, 15, 17.5, 20],
        kg: 12.5,
        reps: 10,
      ),
    ),
  ),
  'set-fix-reps': _Scene(
    () => const _SheetGround(
      SetFixSheet(exercise: 'Push-up', set: 3, loaded: false, reps: 6),
    ),
  ),
  'set-fix-hold': _Scene(
    () => const _SheetGround(
      SetFixSheet(
        exercise: 'Side plank',
        set: 1,
        loaded: false,
        seconds: 40,
        canSkip: false,
      ),
    ),
  ),
  'detail': _Scene(
    large: true,
    wide: true,
    () => const SessionDetailPage(logId: 'b'),
  ),
  'detail-open': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    act: (WidgetTester tester) => _tap(tester, find.text('Push-up')),
  ),
  'detail-fix': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    act: (WidgetTester tester) async {
      await _tap(tester, find.text('Reverse lunge'));
      await _tap(tester, find.textContaining('Not logged'));
    },
  ),
  'detail-delete': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    act: (WidgetTester tester) =>
        _tap(tester, find.text(SessionDetailPage.deleteLabel)),
  ),
  'detail-intervals': _Scene(
    large: true,
    () => const SessionDetailPage(logId: 'i'),
  ),
  'detail-older': _Scene(() => const SessionDetailPage(logId: 'e')),
  'detail-skipped': _Scene(() => const SessionDetailPage(logId: 's')),
  'detail-no-timeline': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    overrides: () => _overrides(
      detail: _strengthB(timeline: const <StepMark>[], feedback: false),
    ),
  ),
  'detail-health-silent': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    overrides: () => _overrides(health: const _Health(silent: true)),
  ),
  'detail-on-mac': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    overrides: () => _overrides(health: const _Health(silent: true)),
    platform: TargetPlatform.macOS,
  ),
  'detail-no-workout': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    overrides: () => _overrides(
      health: const _Health(none: true),
      detail: _strengthB(heart: null),
    ),
  ),
  'detail-no-readings': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    overrides: () => _overrides(health: const _Health(empty: true)),
  ),
  'detail-offline': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    overrides: () => _overrides(offline: true),
  ),
  'detail-loading': _Scene(
    () => const SessionDetailPage(logId: 'b'),
    overrides: () => _overrides(logs: _Logs.loading),
  ),
  'detail-gone': _Scene(() => const SessionDetailPage(logId: 'nothing')),
  'progress': _Scene(
    large: true,
    wide: true,
    () => Scaffold(body: ProgressPlace(shell: _shell)),
  ),
  'progress-new': _Scene(
    () => Scaffold(body: ProgressPlace(shell: _shell)),
    overrides: () => _overrides(logs: _Logs.none, coach: false),
  ),
  'progress-first': _Scene(
    () => Scaffold(body: ProgressPlace(shell: _shell)),
    overrides: () => _overrides(logs: _Logs.one),
  ),
  'progress-loading': _Scene(
    () => Scaffold(body: ProgressPlace(shell: _shell)),
    overrides: () => _overrides(logs: _Logs.loading),
  ),
  'progress-error': _Scene(
    () => Scaffold(body: ProgressPlace(shell: _shell)),
    overrides: () => _overrides(logs: _Logs.error),
  ),
  'progress-offline': _Scene(
    () => Scaffold(body: ProgressPlace(shell: _shell)),
    overrides: () => _overrides(offline: true),
  ),
};

class _SheetGround extends StatelessWidget {
  const _SheetGround(this.sheet);

  final Widget sheet;

  @override
  Widget build(BuildContext context) => Material(
    color: DialColors.of(context).scrim,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: SingleChildScrollView(child: sheet),
    ),
  );
}

void main() {
  setUpAll(loadRenderFonts);

  test('the year reads as meant', () {
    final ({List<SessionLog> logs, CoachState state}) y = _year();
    expect(y.logs.length, greaterThan(140));
    expect(y.logs.first.id, 'b');
  });

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness, double textScale, Size size)
        in <(String, Brightness, double, Size)>[
          ('light', Brightness.light, 1, const Size(390, 844)),
          ('dark', Brightness.dark, 1, const Size(390, 844)),
          if (scene.value.large)
            ('large', Brightness.light, 2, const Size(390, 844)),
          if (scene.value.large)
            ('still', Brightness.light, 1, const Size(390, 844)),
          if (scene.value.wide)
            ('wide', Brightness.dark, 1, const Size(1280, 800)),
        ]) {
      testWidgets('Train 2 progress, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        final _Scene s = scene.value;
        debugDefaultTargetPlatformOverride = s.platform;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = size * 2;
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        final bool still = look == 'still';
        if (still) {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
        }
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final GlobalKey frame = GlobalKey();

        Future<void> shoot(String name) => tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          final File file = File('$_dir/train2-$name.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(png!.buffer.asUint8List());
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: s.overrides?.call() ?? _overrides(),
            child: RepaintBoundary(
              key: frame,
              child: MaterialApp(
                debugShowCheckedModeBanner: false,
                theme: appTheme(Brightness.light, _theme),
                darkTheme: appTheme(Brightness.dark, _theme),
                builder: (BuildContext context, Widget? child) =>
                    SkinHost(child: child!),
                home: s.card
                    ? Scaffold(
                        body: SingleChildScrollView(
                          padding: const EdgeInsets.all(DialSpace.gutter),
                          child: s.build(),
                        ),
                      )
                    : s.build(),
              ),
            ),
          ),
        );
        // Health answers off the fake clock; then every one-shot animation
        // is let finish.
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        // Under reduce motion everything is in place within the short fade.
        if (still) {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 200));
        } else {
          await tester.pump(const Duration(seconds: 2));
          await tester.pump(const Duration(seconds: 2));
        }
        await s.act?.call(tester);
        expect(tester.takeException(), isNull);
        final bool whole = textScale == 1 && s.act == null;
        if (textScale == 1) await shoot('${scene.key}-$look');

        final Iterable<ScrollableState> scrolls = tester
            .stateList<ScrollableState>(find.byType(Scrollable))
            .where(
              (ScrollableState s) =>
                  s.position.axis == Axis.vertical &&
                  s.position.maxScrollExtent > 0,
            );
        if (scrolls.isNotEmpty && (whole || textScale != 1)) {
          // Progress lays out more weeks as its end comes near, so its full
          // height stops at the first four.
          final double extra = scrolls.first.position.maxScrollExtent;
          tester.view.physicalSize = Size(size.width, size.height + extra) * 2;
          await tester.pump(const Duration(milliseconds: 200));
          if (!still) await tester.pump(const Duration(seconds: 2));
          await shoot(
            textScale == 1 ? '${scene.key}-$look-full' : '${scene.key}-$look',
          );
        } else if (textScale != 1) {
          await shoot('${scene.key}-$look');
        }
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        debugDefaultTargetPlatformOverride = null;
      }, skip: _dir.isEmpty);
    }
  }
}
