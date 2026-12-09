// Set results, training outside the plan, commitments and readiness under
// the coach (docs/fitness/coach-contract.md).

import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/training.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/apply.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart' show ActionOutcome;
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart' show maxStateBytes;
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/player/player_effects.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart' show applyReadiness;
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/rewards_source.dart'
    show healthWorkoutsFrom, logFact;
import 'package:tracker/train/train_actions.dart' show lastSetsOf;

import 'fake_sealer.dart';

// Monday 7 December 2026.
final DateTime mon = DateTime(2026, 12, 7);
DateTime d(int offset) => addDays(mon, offset);

final SessionSpec strength = SessionSpec.fromJson(<String, Object?>{
  'kind': 'strength',
  'title': 'Strength A',
  'warmup': <Object?>[
    <String, Object?>{'variant': 'warm-up', 'seconds': 300},
  ],
  'groups': <Object?>[
    <String, Object?>{
      'rounds': 1,
      'steps': <Object?>[
        <String, Object?>{
          'variant': 'goblet-squat-db',
          'sets': 3,
          'reps': '8-12',
          'restSec': 90,
        },
        <String, Object?>{
          'variant': 'side-plank',
          'sets': 2,
          'reps': '20-40 s',
        },
      ],
    },
  ],
})!;

SessionSnapshot snapOf(String key) =>
    SessionSnapshot(key: key, spec: strength, minutes: 30);

SessionLog log(
  DateTime day, {
  String id = 'l',
  List<SetLog> results = const <SetLog>[],
  DateTime? loggedAt,
  String? ref,
  SessionOutcome outcome = SessionOutcome.done,
}) => SessionLog(
  id: id,
  sessionKey: 'c-x',
  plannedFor: day,
  outcome: outcome,
  loggedAt: loggedAt ?? day.add(const Duration(hours: 19)),
  served: snapOf('c-x'),
  ref: ref,
  results: results,
);

WorkoutRecord workout(
  String id,
  DateTime start, {
  int minutes = 40,
  WorkoutCredit? credit,
  SessionRef? creditRef,
  double? km,
}) => WorkoutRecord(
  id: id,
  start: start,
  minutes: minutes,
  activity: 'swimming',
  km: km,
  credit: credit,
  creditRef: creditRef,
);

int points(RewardsReport r) => r.stats.points;

void main() {
  group('set results', () {
    test('round-trip through the log codec and the sealed fields', () {
      final SessionLog l = log(
        d(1),
        results: const <SetLog>[
          SetLog(step: 1, reps: 10, kg: 16),
          SetLog(step: 2, seconds: 35),
        ],
      );
      final Map<String, Object?> content = SessionLogContent(l).toMap();
      expect(content['results'], <Object?>[
        <String, Object?>{'step': 1, 'reps': 10, 'kg': 16.0},
        <String, Object?>{'step': 2, 'seconds': 35},
      ]);
      final SessionLog back = SessionLogContent.read('l', content)!.log;
      expect(back.results.map((SetLog s) => s.toJson()), <Object?>[
        <String, Object?>{'step': 1, 'reps': 10, 'kg': 16.0},
        <String, Object?>{'step': 2, 'seconds': 35},
      ]);
      expect(back.withNextDay(Felt.good).results, hasLength(2));
    });

    test('a log at every bound fits 4000 bytes after the drops', () async {
      final String cue = '𝄞' * 60;
      final StepSpec step = StepSpec(
        variant: 'goblet-squat-db',
        name: 'n' * 60,
        sets: 6,
        reps: '8-12',
        restSec: 600,
        zone: const Zone(ZoneType.rir, 1, 2),
        cue: cue,
      );
      final SessionSpec big = SessionSpec(
        kind: SessionKind.strength,
        title: 't' * 40,
        warmup: <StepSpec>[for (int i = 0; i < 4; i++) step],
        groups: <GroupSpec>[
          GroupSpec(steps: <StepSpec>[for (int i = 0; i < 8; i++) step]),
          GroupSpec(steps: <StepSpec>[for (int i = 0; i < 4; i++) step]),
        ],
        cooldown: <StepSpec>[for (int i = 0; i < 4; i++) step],
        why: 'w' * 300,
      );
      final SessionLog l = SessionLog(
        id: 'l',
        sessionKey: 'c-20261209-1',
        plannedFor: d(2),
        outcome: SessionOutcome.done,
        loggedAt: d(2),
        effort: 15,
        feltAfter: Felt.good,
        feltNextDay: Felt.fine,
        note: '😀' * 500,
        served: SessionSnapshot(key: 'c-20261209-1', spec: big, minutes: 150),
        ref: '2026-12-09/1',
        results: <SetLog>[
          for (int i = 0; i < 24; i++)
            SetLog(step: 19, reps: 500, kg: 999.99, seconds: 3600),
        ],
        heart: const SessionHeart(
          minutes: 600,
          avgBpm: 250,
          maxBpm: 250,
          below: 200,
          within: 200,
          above: 200,
        ),
      );
      final Map<String, Object?> content = SessionLogContent(
        l,
        zone: 'America/Argentina/ComodRivadavia',
        feltNextDayAt: d(3),
      ).toMap();
      expect(
        utf8.encode(jsonEncode(content)).length,
        lessThanOrEqualTo(maxLogContentBytes),
      );
      // firestore.rules bounds `sealed` to 4125 bytes.
      final Uint8List sealed = await FakeSealer().seal(
        content,
        context: 'trainingSessions/l',
      );
      expect(sealed.length, lessThanOrEqualTo(4125));
      final SessionLog back = SessionLogContent.read('l', content)!.log;
      expect(back.results, hasLength(24));
      expect(back.heart?.avgBpm, 250);
      expect(back.served!.spec.steps, hasLength(20));
      expect(back.served!.spec.steps.first.cue, isNull);
      // The note keeps whole characters.
      expect(back.note, isNotNull);
      expect(back.note!.runes.every((int r) => r == 0x1F600), isTrue);
    });

    test('a Train 2 log at every bound fits 4000 bytes: the timeline goes '
        'first, then the breaches, and the bounds are never kept', () async {
      const StepBounds bounds = StepBounds(
        hr: Range(low: 40, high: 110),
        kg: Range(low: 123.45, high: 499.99),
        reps: Range(low: 1, high: 100),
      );
      final StepSpec lift = StepSpec(
        variant: 'v' * 40,
        name: 'n' * 60,
        sets: 6,
        reps: '8-12',
        restSec: 600,
        zone: const Zone(ZoneType.rir, 1, 2),
        cue: 'c' * 120,
        kg: 499.99,
        bounds: bounds,
      );
      final StepSpec sequence = StepSpec(
        variant: 'w' * 40,
        name: 'n' * 60,
        seconds: 4800,
        zone: const Zone(ZoneType.rpe, 9, 11),
        cue: 'c' * 120,
        moves: <MoveSpec>[
          for (int i = 0; i < 8; i++) MoveSpec(id: 'm' * 40, seconds: 600),
        ],
        bounds: const StepBounds(hr: Range(low: 40, high: 110)),
      );
      SessionLog log(StepSpec step, {String? note}) => SessionLog(
        id: 'l',
        sessionKey: 'c-20261209-1',
        plannedFor: d(2),
        outcome: SessionOutcome.done,
        loggedAt: d(2),
        effort: 15,
        feltAfter: Felt.good,
        feltNextDay: Felt.fine,
        note: note,
        served: SessionSnapshot(
          key: 'c-20261209-1',
          spec: SessionSpec(
            kind: SessionKind.strength,
            title: 't' * 40,
            warmup: <StepSpec>[for (int i = 0; i < 4; i++) step],
            groups: <GroupSpec>[
              GroupSpec(steps: <StepSpec>[for (int i = 0; i < 8; i++) step]),
              GroupSpec(steps: <StepSpec>[for (int i = 0; i < 4; i++) step]),
            ],
            cooldown: <StepSpec>[for (int i = 0; i < 4; i++) step],
            why: 'w' * 300,
            hrStop: 115,
          ),
          minutes: 240,
        ),
        ref: '2026-12-09/1',
        results: <SetLog>[
          for (int i = 0; i < 24; i++)
            SetLog(step: 19, reps: 500, kg: 999.99, seconds: 3600),
        ],
        heart: const SessionHeart(
          minutes: 600,
          avgBpm: 250,
          maxBpm: 250,
          below: 200,
          within: 200,
          above: 200,
        ),
        feedback: SessionFeedback(
          enjoy: 5,
          load: LoadFeel.right,
          steps: <StepFeedback>[
            for (int i = 0; i < 12; i++) (step: 19, feel: StepFeel.right),
          ],
          pain: PainArea.values.take(6).toList(),
          blockers: Blocker.values.skip(4).take(6).toList(),
          next: NextWish.same,
        ),
        breaches: <BreachRecord>[
          for (int i = 0; i < 8; i++)
            const BreachRecord(
              kind: BreachKind.repsHigh,
              step: 19,
              value: 999.99,
              verdict: BreachVerdict.cooldown,
              by: BreachBy.device,
            ),
        ],
        startedAt: d(2),
        timeline: <StepMark>[
          for (int i = 0; i < 80; i++)
            const StepMark(step: 19, atSec: 14400, rest: true),
        ],
      );
      Future<Map<String, Object?>> stored(SessionLog l) async {
        final Map<String, Object?> content = SessionLogContent(
          l,
          zone: 'America/Argentina/ComodRivadavia',
          feltNextDayAt: d(3),
        ).toMap();
        expect(
          utf8.encode(jsonEncode(content)).length,
          lessThanOrEqualTo(maxLogContentBytes),
        );
        // firestore.rules bounds `sealed` to 4125 bytes.
        final Uint8List sealed = await FakeSealer().seal(
          content,
          context: 'trainingSessions/l',
        );
        expect(sealed.length, lessThanOrEqualTo(4125));
        expect(jsonEncode(content), isNot(contains('bounds')));
        return content;
      }

      for (final StepSpec step in <StepSpec>[lift, sequence]) {
        final Map<String, Object?> content = await stored(
          log(step, note: '😀' * 500),
        );
        expect(content.containsKey('tl'), isFalse);
        expect(content.containsKey('t0'), isFalse);
        expect(content.containsKey('br'), isFalse);
        final SessionLog back = SessionLogContent.read('l', content)!.log;
        expect(back.results, hasLength(24));
        expect(back.feedback!.steps, hasLength(12));
        expect(back.feedback!.blockers, hasLength(6));
        expect(back.served!.spec.steps, hasLength(20));
        expect(back.served!.spec.hrStop, 115);
      }
    });

    test('a log keeps its timeline and breaches while it fits', () {
      final SessionLog l = SessionLog(
        id: 'l',
        sessionKey: 'c-20261209-1',
        plannedFor: d(2),
        outcome: SessionOutcome.done,
        served: snapOf('c-20261209-1'),
        breaches: const <BreachRecord>[
          BreachRecord(
            kind: BreachKind.hrStop,
            step: 1,
            value: 181,
            verdict: BreachVerdict.end,
            by: BreachBy.device,
          ),
        ],
        startedAt: DateTime.utc(2026, 12, 9, 18),
        timeline: const <StepMark>[
          StepMark(step: 0, atSec: 0),
          StepMark(step: 1, atSec: 300),
          StepMark(step: 1, atSec: 340, rest: true),
        ],
        feedback: const SessionFeedback(next: NextWish.more),
      );
      final Map<String, Object?> content = SessionLogContent(l).toMap();
      expect(content['tl'], <int>[0, 0, 1, 300, 101, 340]);
      expect(content['fb'], <String, Object?>{'n': 'more'});
      final SessionLog back = SessionLogContent.read('l', content)!.log;
      expect(back.startedAt!.isAtSameMomentAs(l.startedAt!), isTrue);
      expect(
        <(int, int, bool)>[
          for (final StepMark m in back.timeline) (m.step, m.atSec, m.rest),
        ],
        <(int, int, bool)>[(0, 0, false), (1, 300, false), (1, 340, true)],
      );
      expect(back.breaches.single.toJson(), l.breaches.single.toJson());
      expect(back.feedback!.next, NextWish.more);
      // A correction keeps everything else the log holds.
      final SessionLog fixed = back.withResults(const <SetLog>[
        SetLog(step: 1, reps: 8, kg: 12.5),
      ]);
      expect(fixed.results.single.kg, 12.5);
      expect(fixed.timeline, hasLength(3));
      expect(fixed.breaches, hasLength(1));
      expect(fixed.feedback!.next, NextWish.more);
      expect(fixed.startedAt, back.startedAt);
    });

    test('the player names each set by its snapshot step', () {
      final SessionPlan plan = planFromSnapshot(
        snapOf('c-x'),
        coachMenu(Equipment.values.toSet()),
      );
      final List<PlayerStep> steps = playerSteps(plan);
      expect(
        <(PlayerStepKind, int?)>[
          for (final PlayerStep s in steps)
            if (s.recordable) (s.kind, s.stepIndex),
        ],
        <(PlayerStepKind, int?)>[
          (PlayerStepKind.set, 1),
          (PlayerStepKind.set, 1),
          (PlayerStepKind.set, 1),
          (PlayerStepKind.timed, 2),
          (PlayerStepKind.timed, 2),
          (PlayerStepKind.timed, 2),
          (PlayerStepKind.timed, 2),
        ],
      );
    });

    testWidgets('Done keeps the set as filled in, steppers and all', (
      WidgetTester tester,
    ) async {
      final SessionPlan plan = planFromSnapshot(
        SessionSnapshot(
          key: 'c-x',
          minutes: 10,
          spec: SessionSpec.fromJson(<String, Object?>{
            'kind': 'strength',
            'title': 'Squats',
            'groups': <Object?>[
              <String, Object?>{
                'steps': <Object?>[
                  <String, Object?>{
                    'variant': 'goblet-squat-db',
                    'sets': 1,
                    'reps': '8-12',
                  },
                ],
              },
            ],
          })!,
        ),
        coachMenu(Equipment.values.toSet()),
      );
      List<SetLog>? results;
      SessionOutcome? outcome;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () async {
                outcome = await Navigator.of(context).push<SessionOutcome>(
                  MaterialPageRoute<SessionOutcome>(
                    builder: (_) => SessionPlayerPage(
                      plan: plan,
                      now: () => d(1),
                      effects: PlayerEffects.none,
                      lastSets: const <String, LastSet>{
                        'goblet-squat-db': (reps: 10, kg: 16),
                      },
                      onResults: (List<SetLog> r) => results = r,
                    ),
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(SessionPlayerPage.startLabel));
      await tester.pump();
      expect(find.text('10'), findsOneWidget);
      expect(find.text('16'), findsOneWidget);
      await tester.tap(find.byTooltip(SessionPlayerPage.moreReps));
      await tester.tap(find.byTooltip(SessionPlayerPage.heavier));
      await tester.pump();
      await tester.tap(find.text(SessionPlayerPage.doneLabel));
      await tester.pump();
      await tester.tap(find.text(SessionPlayerPage.logLabel));
      await tester.pumpAndSettle();
      expect(outcome, SessionOutcome.done);
      expect(results!.map((SetLog s) => s.toJson()), <Object?>[
        <String, Object?>{'step': 0, 'reps': 11, 'kg': 18.5},
      ]);
    });

    test('a personal best fires from logged sets, after two sessions', () {
      List<SetLog> squat(int reps) => <SetLog>[
        SetLog(step: 1, reps: reps, kg: 16),
      ];
      final List<SessionLog> logs = <SessionLog>[
        log(d(0), id: 'a', results: squat(8)),
        log(d(2), id: 'b', results: squat(9)),
        log(d(4), id: 'c', results: squat(12)),
      ];
      final RewardsReport r = rewardsReport(
        state: CoachState(closedThrough: d(4)),
        logs: <LogFact>[for (final SessionLog l in logs) logFact(l)],
        now: d(5),
        nameOf: (String id) => variantName(id) ?? id,
      );
      final MedalAward pb = r.newMedals.firstWhere(
        (MedalAward m) => m.id == 'pb-goblet-squat-db',
      );
      expect(pb.detail, contains('12 reps at 16 kg'));
    });

    test('the player fills a set in with its variant’s last set', () {
      final Map<String, ({int? reps, double? kg})> last = lastSetsOf(
        <SessionLog>[
          log(
            d(0),
            id: 'old',
            results: const <SetLog>[SetLog(step: 1, reps: 8, kg: 12)],
          ),
          log(
            d(2),
            id: 'new',
            results: const <SetLog>[
              SetLog(step: 1, reps: 10, kg: 14),
              SetLog(step: 1, reps: 9, kg: 16),
            ],
          ),
        ],
      );
      expect(last['goblet-squat-db'], (reps: 9, kg: 16.0));
    });
  });

  group('training outside the plan', () {
    final HealthWorkout swim = HealthWorkout(
      start: d(1).add(const Duration(hours: 7)),
      end: d(1).add(const Duration(hours: 7, minutes: 45)),
      activity: 'swimming',
      km: 2,
      avgHr: 140,
    );

    test('Health’s workouts are recorded once each, numbered', () {
      CoachState s = recordWorkouts(const CoachState(), <HealthWorkout>[
        swim,
      ], since: d(0));
      s = recordWorkouts(s, <HealthWorkout>[swim], since: d(0));
      expect(s.workouts.map((WorkoutRecord w) => w.id), <String>['w1']);
      expect(s.workouts.single.minutes, 45);
      expect(s.nextWorkout, 2);
      expect(
        CoachState.fromJson(
          jsonDecode(jsonEncode(s.toJson())),
        ).workouts.single.toJson(),
        s.workouts.single.toJson(),
      );
    });

    test('a workout the watch app saved for a session is not recorded', () {
      final List<HealthWorkout> read = healthWorkoutsFrom(<Object?>[
        <Object?, Object?>{
          'start': swim.start.millisecondsSinceEpoch,
          'end': swim.end.millisecondsSinceEpoch,
          'activity': 'strength',
          'own': true,
        },
      ]);
      expect(read.single.own, isTrue);
      expect(
        recordWorkouts(const CoachState(), read, since: d(0)).workouts,
        isEmpty,
      );
    });

    test('earn standing, three a week, and a logged session is not one', () {
      final CoachState s = CoachState(
        closedThrough: d(6),
        workouts: <WorkoutRecord>[
          for (int i = 0; i < 5; i++)
            workout('w${i + 1}', d(i).add(const Duration(hours: 7))),
          workout('w9', d(5).add(const Duration(hours: 7)), minutes: 10),
        ],
      );
      expect(points(rewardsReport(state: s, logs: const [], now: d(7))), 30);
      // A log written right after w1 makes it that session.
      final RewardsReport r = rewardsReport(
        state: s,
        logs: <LogFact>[
          LogFact(
            day: d(0),
            key: 'k',
            outcome: SessionOutcome.done,
            loggedAt: d(0).add(const Duration(hours: 8)),
          ),
        ],
        now: d(7),
      );
      expect(r.outside.map((WorkoutRecord w) => w.id), isNot(contains('w1')));
    });

    test('counted against a missed session, it keeps that session', () {
      final SessionRef missed = SessionRef(d(1), 1);
      final CoachState s = CoachState(
        closedThrough: d(1),
        ledger: <LedgerEntry>[
          LedgerEntry(ref: missed, snapshot: snapOf('k'), closedAt: d(2)),
        ],
        workouts: <WorkoutRecord>[
          workout(
            'w1',
            d(1).add(const Duration(hours: 7)),
            credit: WorkoutCredit.counts,
            creditRef: missed,
          ),
        ],
      );
      final RewardsReport r = rewardsReport(
        state: s,
        logs: const [],
        now: d(2),
      );
      expect(r.statuses.single.$2, EntryStatus.kept);
      expect(r.owed, isEmpty);
      expect(points(r), standingKept);
    });

    test('a bonus earns a kept session’s points', () {
      final CoachState s = CoachState(
        closedThrough: d(1),
        workouts: <WorkoutRecord>[
          workout(
            'w1',
            d(1).add(const Duration(hours: 7)),
            minutes: 15,
            credit: WorkoutCredit.bonus,
          ),
        ],
      );
      expect(
        points(rewardsReport(state: s, logs: const [], now: d(2))),
        standingOutsideBonus,
      );
    });
  });

  group('commitments', () {
    Commitment three({CommitStatus status = CommitStatus.open}) => Commitment(
      id: 'k1',
      what: 'Three sessions by Sunday',
      made: d(0),
      by: d(6),
      measure: CommitMeasure.sessions,
      target: 3,
      status: status,
    );

    test('a broken one costs as a miss, and is settled for good', () {
      final List<LogFact> logs = <LogFact>[
        LogFact(day: d(1), key: 'k', outcome: SessionOutcome.done),
      ];
      final CoachState s = CoachState(
        closedThrough: d(6),
        commitments: <Commitment>[three()],
      );
      final RewardsReport during = rewardsReport(
        state: s,
        logs: logs,
        now: d(5),
      );
      expect(during.commitments.single.status, CommitStatus.open);
      expect(during.commitments.single.have, 1);
      final RewardsReport after = rewardsReport(
        state: s,
        logs: logs,
        now: d(7),
      );
      expect(after.commitments.single.status, CommitStatus.broken);
      expect(points(after), 0);
      final CoachState settled = settleCommitments(s, logs, d(7));
      expect(settled.commitments.single.status, CommitStatus.broken);
      expect(settled.commitments.single.settledOn, d(6));
      // A log added later does not reopen it.
      expect(
        settleCommitments(settled, <LogFact>[
          ...logs,
          LogFact(day: d(2), key: 'k', outcome: SessionOutcome.done),
          LogFact(day: d(3), key: 'k', outcome: SessionOutcome.done),
        ], d(8)).commitments.single.status,
        CommitStatus.broken,
      );
    });

    test('a kept one earns standing on the day it is met', () {
      final CoachState s = CoachState(
        closedThrough: d(3),
        commitments: <Commitment>[three()],
      );
      final RewardsReport r = rewardsReport(
        state: s,
        logs: <LogFact>[
          for (int i = 0; i < 3; i++)
            LogFact(day: d(i), key: 'k', outcome: SessionOutcome.done),
        ],
        now: d(3),
      );
      expect(r.commitments.single.status, CommitStatus.kept);
      expect(points(r), standingCommitKept);
    });

    test('minutes count outside workouts too', () {
      final Commitment c = Commitment(
        id: 'k1',
        what: '120 minutes',
        made: d(0),
        by: d(6),
        measure: CommitMeasure.minutes,
        target: 120,
      );
      expect(
        commitmentProgress(
          c,
          <LogFact>[
            LogFact(
              day: d(1),
              key: 'k',
              outcome: SessionOutcome.done,
              minutes: 30,
            ),
            LogFact(
              day: d(2),
              key: 'k',
              outcome: SessionOutcome.partial,
              minutes: 30,
            ),
          ],
          <WorkoutRecord>[workout('w1', d(3), minutes: 40)],
        ),
        85,
      );
    });
  });

  group('the applier', () {
    final DateTime now = d(2).add(const Duration(hours: 18));
    final SessionRef missed = SessionRef(d(1), 1);
    final CoachState state = CoachState(
      closedThrough: d(1),
      ledger: <LedgerEntry>[
        LedgerEntry(ref: missed, snapshot: snapOf('k'), closedAt: d(2)),
      ],
      workouts: <WorkoutRecord>[
        workout('w1', d(1).add(const Duration(hours: 7))),
        workout('w2', d(2).add(const Duration(hours: 7))),
      ],
    );

    Applied apply(List<Map<String, Object?>> actions, {CoachState? s}) =>
        applyActions(
          state: s ?? state,
          actions: <CoachAction>[
            for (final Map<String, Object?> a in actions) CoachAction.read(a),
          ],
          menu: coachMenu(Equipment.values.toSet()),
          now: now,
          table: const <ScheduledSession>[],
          logs: const <SessionLog>[],
          newMessageId: () => 'x',
        );

    List<String?> reasons(Applied a) => <String?>[
      for (final ActionOutcome o in a.outcomes) o.applied ? null : o.reason,
    ];

    test('credits a workout once, as a session or on top', () {
      final Applied a = apply(<Map<String, Object?>>[
        <String, Object?>{
          'type': 'credit_workout',
          'workout': 'w1',
          'session': '$missed',
          'why': 'Swam instead',
        },
        <String, Object?>{
          'type': 'credit_workout',
          'workout': 'w1',
          'bonus': true,
          'why': 'Again',
        },
        <String, Object?>{
          'type': 'credit_workout',
          'workout': 'w2',
          'session': '$missed',
          'why': 'Same session',
        },
        <String, Object?>{
          'type': 'credit_workout',
          'workout': 'w2',
          'bonus': true,
          'why': 'Hard ride',
        },
        <String, Object?>{
          'type': 'credit_workout',
          'workout': 'w7',
          'bonus': true,
          'why': 'None',
        },
      ]);
      expect(reasons(a), <String?>[
        null,
        'already_credited',
        'already_credited',
        null,
        'no_workout',
      ]);
      expect(a.state.workouts.first.credit, WorkoutCredit.counts);
      expect(a.state.workouts.first.creditRef, missed);
      expect(a.state.workouts.last.credit, WorkoutCredit.bonus);
    });

    test('refuses a session that is not owed or a logged workout', () {
      final Applied a = applyActions(
        state: state,
        actions: <CoachAction>[
          CoachAction.read(<String, Object?>{
            'type': 'credit_workout',
            'workout': 'w1',
            'bonus': true,
            'why': 'x',
          }),
          CoachAction.read(<String, Object?>{
            'type': 'credit_workout',
            'workout': 'w2',
            'session': '${SessionRef(d(0), 1)}',
            'why': 'x',
          }),
        ],
        menu: coachMenu(Equipment.values.toSet()),
        now: now,
        table: const <ScheduledSession>[],
        logs: <SessionLog>[
          log(d(1), loggedAt: d(1).add(const Duration(hours: 8))),
        ],
        newMessageId: () => 'x',
      );
      expect(reasons(a), <String?>['logged_session', 'no_session']);
    });

    test('holds at most five open commitments', () {
      final Applied a = apply(<Map<String, Object?>>[
        for (int i = 0; i < 6; i++)
          <String, Object?>{
            'type': 'commit',
            'what': 'Promise $i',
            'by': dayKey(d(6)),
            'measure': 'sessions',
            'target': 2,
          },
      ]);
      expect(reasons(a), <String?>[
        null,
        null,
        null,
        null,
        null,
        'too_many_open',
      ]);
      expect(a.state.commitments.map((Commitment c) => c.id).first, 'k1');
      expect(a.state.nextCommitment, 6);
    });
  });

  group('readiness under the coach', () {
    final TrainingProfile profile = TrainingProfile(
      weekSetAt: d(-14),
      startedOn: d(-14),
      birthYear: 1990,
      startWeek: 5,
      weekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
    );
    final AuthoredWeek week = AuthoredWeek(
      weekStart: mon,
      sessions: <PlannedSession>[
        PlannedSession(SessionRef(d(2), 1), snapOf('c-20261209-1')),
      ],
      setAt: mon,
    );

    String todays({
      required bool coachRuns,
      List<AuthoredWeek>? weeks,
      ReadinessLevel level = ReadinessLevel.rest,
    }) => upcoming(
      profile: profile,
      logs: const <SessionLog>[],
      readiness: Readiness(level),
      now: d(2).add(const Duration(hours: 6)),
      days: 1,
      authored: weeks ?? <AuthoredWeek>[week],
      menu: coachMenu(Equipment.values.toSet()),
      coachRuns: coachRuns,
    ).first.plan.key;

    test('leaves the coach’s session to the coach while it runs the plan', () {
      expect(todays(coachRuns: true), 'c-20261209-1');
    });

    test('still eases it while the person runs the plan', () {
      expect(todays(coachRuns: false), 'c-20261209-1~rest');
    });

    test('still eases the table’s sessions', () {
      final SessionPlan table = upcoming(
        profile: profile,
        logs: const <SessionLog>[],
        readiness: const Readiness(ReadinessLevel.go),
        now: d(2).add(const Duration(hours: 6)),
        days: 1,
      ).first.plan;
      expect(
        todays(coachRuns: true, weeks: const <AuthoredWeek>[]),
        applyReadiness(table, const Readiness(ReadinessLevel.rest)).key,
      );
    });
  });

  test('the new lists at their bounds take a small share of the state', () {
    final CoachState full = CoachState(
      workouts: <WorkoutRecord>[
        for (int i = 0; i < maxWorkouts; i++)
          WorkoutRecord(
            id: 'w${100000 + i}',
            start: DateTime(2026, 12, 1, 7, 30),
            minutes: 1440,
            activity: '𝄞' * 30,
            km: 999.99,
            avgHr: 250,
            credit: WorkoutCredit.counts,
            creditRef: SessionRef(DateTime(2026, 12, 1), 99),
          ),
      ],
      commitments: <Commitment>[
        for (int i = 0; i < maxCommitments; i++)
          Commitment(
            id: 'k${100000 + i}',
            what: '𝄞' * 200,
            made: DateTime(2026, 12, 1),
            by: DateTime(2026, 12, 29),
            measure: CommitMeasure.minutes,
            target: 1500,
            status: CommitStatus.broken,
            have: 1499,
            settledOn: DateTime(2026, 12, 30),
          ),
      ],
    );
    final int bytes = utf8.encode(jsonEncode(full.toJson())).length;
    expect(bytes, lessThan(maxStateBytes ~/ 4));
  });
}
