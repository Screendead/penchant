// The run's clock, and what the player does that no render shows: the log
// it saves at the end and the debrief it opens, what a discarded session
// leaves, the workout it starts and follows on the Watch, and a workout
// started on the wrist bringing the phone into step.

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/debrief/debrief_page.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_follow.dart';
import 'package:tracker/train/player/breach_flow.dart';
import 'package:tracker/train/player/breach_overlay.dart';
import 'package:tracker/train/player/player_frame.dart';
import 'package:tracker/train/player/player_pulse.dart';
import 'package:tracker/train/player/player_views.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/player/session_run.dart';
import 'package:tracker/train/train_actions.dart';

import 'fake_writes.dart';
import 'train_player_harness.dart';

const SessionPlan _strength = SessionPlan(
  key: 'n-w05-str-a',
  kind: SessionKind.strength,
  title: 'Strength A',
  minutes: 10,
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        Block(
          name: 'Goblet squat 2×8–12',
          sets: 2,
          reps: '8–12',
          restSeconds: 60,
          figure: 'squat',
          howTo: <String>['Feet wide.', 'Sit down between your heels.'],
        ),
        Block(
          name: 'Side plank 1×20–30 s',
          sets: 1,
          reps: '20–30 s each side',
          restSeconds: 60,
          figure: 'sidePlank',
          howTo: <String>['Elbow under shoulder.', 'Hips up.'],
        ),
      ],
    ),
  ],
);

const SessionPlan _intervals = SessionPlan(
  key: 'n-w10-int',
  kind: SessionKind.intervals,
  title: '2×1 intervals',
  minutes: 5,
  warmup: <Block>[
    Block(name: 'Warm-up', duration: Duration(minutes: 1), figure: 'walk'),
  ],
  groups: <BlockGroup>[
    BlockGroup(
      iterations: 2,
      blocks: <Block>[
        Block(
          name: 'Hard pace',
          duration: Duration(minutes: 1),
          figure: 'run',
          target: Target(TargetType.hrPctMax, 0.85, 0.9),
        ),
        Block(name: 'Easy pace', duration: Duration(minutes: 1)),
      ],
    ),
  ],
  cooldown: <Block>[Block(name: 'Cool-down', duration: Duration(minutes: 1))],
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('a strength block becomes its sets, a rest after each but the last', () {
    final List<PlayerStep> steps = playerSteps(_strength);
    expect(steps.map((PlayerStep s) => s.kind), <PlayerStepKind>[
      PlayerStepKind.set,
      PlayerStepKind.rest,
      PlayerStepKind.set,
      PlayerStepKind.rest,
      PlayerStepKind.timed,
      PlayerStepKind.timed,
    ]);
    expect(steps[4].duration, const Duration(seconds: 30));
    expect(steps.sublist(4).map((PlayerStep s) => s.side), <int>[1, 2]);
  });

  test('the clock catches up through steps that ended while away', () {
    DateTime t = DateTime(2026, 12, 8, 18);
    final SessionRun run = SessionRun(playerSteps(_intervals), now: () => t);
    run.start();
    expect(run.phase, PlayerPhase.leadIn);
    // Lead-in 3 s, warm-up 60 s, lead-in 3 s, then 30 s into the first work.
    t = t.add(const Duration(seconds: 96));
    run.tick();
    expect(run.index, 1);
    expect(run.phase, PlayerPhase.running);
    expect(run.remaining, const Duration(seconds: 30));
    run.pause();
    t = t.add(const Duration(minutes: 10));
    run.tick();
    expect(run.remaining, const Duration(seconds: 30));
    expect(run.elapsed, const Duration(seconds: 96));
    run.resume();
    t = t.add(const Duration(hours: 1));
    run.tick();
    expect(run.finished, isTrue);
  });

  test('a rest and a set pause: the rest holds, the clock stops', () {
    DateTime t = DateTime(2026, 12, 8, 18);
    final SessionRun run = SessionRun(playerSteps(_strength), now: () => t);
    run.start();
    t = t.add(const Duration(seconds: 40));
    run.pause();
    t = t.add(const Duration(minutes: 3));
    run.tick();
    expect(run.phase, PlayerPhase.waiting);
    expect(run.elapsed, const Duration(seconds: 40));
    run.done();
    expect(run.index, 0);
    run.resume();
    run.done();
    expect(run.step.kind, PlayerStepKind.rest);

    t = t.add(const Duration(seconds: 20));
    run.tick();
    run.pause();
    run.addRest();
    t = t.add(const Duration(minutes: 5));
    run.tick();
    expect(run.step.kind, PlayerStepKind.rest);
    expect(run.remaining, const Duration(seconds: 55));
    run.resume();
    t = t.add(const Duration(seconds: 55));
    run.tick();
    expect(run.index, 2);
    expect(run.phase, PlayerPhase.waiting);
  });

  testWidgets('the log saved at the end holds the run, the Watch saves its '
      'workout and the debrief opens on the log', (WidgetTester tester) async {
    final PlayerRig rig = PlayerRig();
    await rig.open(tester, makesUp: '2026-12-06/1');
    await rig.tap(tester, PlayerViews.startLabel);
    // Through the lead-in and the warm-up to the first set.
    await rig.after(tester, 64);
    await tester.tap(find.byTooltip(PlayerViews.moreReps));
    await rig.tap(tester, PlayerViews.doneLabel);

    // The Watch stops the session at its ceiling: a breach, marked, which
    // the device answers itself with no coach and the wrist accepts.
    await rig.after(tester, 10);
    rig.live.send(RemoteCommand.stopCeiling(185, at: rig.t));
    await rig.after(tester, 1);
    expect(rig.effects.calls, contains('breach'));
    rig.live.send(const RemoteCommand(RemoteCommandKind.resume));
    await rig.after(tester, 1);

    // The cool-down it was sent to runs on past its time until Finish.
    await rig.after(tester, 70);
    expect(rig.writes.sessionLogs, isEmpty);
    expect(rig.live.ended, isEmpty);
    await rig.tap(tester, PlayerViews.finishLabel);
    await tester.pumpAndSettle();

    final SessionLog log = rig.writes.sessionLogs.values.single;
    expect(log.outcome, SessionOutcome.partial);
    // A make-up is logged against the session it makes up, not its own slot.
    expect((log.ref, log.makesUp), (null, '2026-12-06/1'));
    expect(log.startedAt, playerT0);
    expect(log.results.map((SetLog s) => s.toJson()), <Object?>[
      <String, Object?>{'step': 1, 'reps': 9, 'kg': 16.0},
    ]);
    expect(
      log.breaches.map((BreachRecord r) => (r.kind, r.verdict, r.by)),
      <Object?>[(BreachKind.hrStop, BreachVerdict.cooldown, BreachBy.device)],
    );
    // The warm-up, the set and its rest, and the cool-down it was cut to.
    expect(log.timeline.map((StepMark m) => m.step), <int>[0, 1, 1, 2]);
    expect(
      rig.writes.writes.where((Write w) => w.op == 'recordSessionLog'),
      hasLength(1),
    );
    expect(rig.live.ended, <bool>[true]);

    expect(find.byType(SessionPlayerPage), findsNothing);
    final DebriefPage debrief = tester.widget(find.byType(DebriefPage));
    expect((debrief.logId, debrief.celebrate), (log.id, true));
  });

  testWidgets('a breach covers the player with its panel, whose End session '
      'asks before it ends', (WidgetTester tester) async {
    final PlayerRig rig = PlayerRig();
    await rig.open(tester);
    await rig.tap(tester, PlayerViews.startLabel);
    await rig.after(tester, 64);
    await rig.tap(tester, PlayerViews.doneLabel);
    await rig.after(tester, 10);
    rig.live.send(RemoteCommand.stopCeiling(185, at: rig.t));
    await rig.after(tester, 1);

    final BreachOverlay panel = tester.widget(find.byType(BreachOverlay));
    expect(panel.title, rig.plan.title);
    expect(panel.elapsed, isNotNull);
    // Nothing of the player beneath can be reached.
    expect(
      find.byTooltip(PlayerFrame.closeTooltip).hitTestable(),
      findsNothing,
    );

    // End session asks the player's one leave question; staying ends nothing.
    await tester.tap(
      find.descendant(
        of: find.byType(BreachOverlay),
        matching: find.text(BreachFlow.endLabel),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(SessionPlayerPage.leaveTitle), findsOneWidget);
    await rig.tap(tester, SessionPlayerPage.leaveStay);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(BreachOverlay), findsOneWidget);
    expect(rig.writes.writes, isEmpty);

    // The panel's own button takes it away and the session goes on.
    await rig.tap(tester, BreachFlow.cooldownLabel);
    await rig.after(tester, 1);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(BreachOverlay), findsNothing);
    expect(find.byType(SessionPlayerPage), findsOneWidget);

    await tester.tap(find.byTooltip(PlayerFrame.closeTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await rig.tap(tester, SessionPlayerPage.leaveDiscard);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(SessionPlayerPage), findsNothing);
  });

  testWidgets('a discarded session saves nothing and discards the Watch’s '
      'workout', (WidgetTester tester) async {
    final PlayerRig rig = PlayerRig();
    await rig.open(tester);
    await rig.tap(tester, PlayerViews.startLabel);
    await rig.after(tester, 64);
    await rig.tap(tester, PlayerViews.doneLabel);

    await tester.tap(find.byTooltip(PlayerFrame.closeTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await rig.tap(tester, SessionPlayerPage.leaveDiscard);
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(SessionPlayerPage), findsNothing);
    expect(find.byType(DebriefPage), findsNothing);
    expect(find.text('home'), findsOneWidget);
    expect(rig.writes.writes, isEmpty);
    expect(rig.live.ended, <bool>[false]);
  });

  testWidgets('Start starts the workout on the Watch with the stop ceiling '
      'and follows it', (WidgetTester tester) async {
    final PlayerRig rig = PlayerRig();
    await rig.open(tester);
    expect(rig.live.started, isEmpty);
    await rig.tap(tester, PlayerViews.startLabel);

    expect(rig.live.started.single.id, rig.session.id);
    expect(rig.live.startedStopBpm, <int?>[stopBpmOf(rig.plan, 180)]);
    expect(rig.live.startedStopBpm.single, 180);
    // Attached: the Watch is sent the step, and a pause there pauses here.
    expect(rig.live.cues, isNotEmpty);
    await rig.after(tester, 20);
    rig.live.send(const RemoteCommand(RemoteCommandKind.pause));
    await rig.after(tester, 1);
    expect(find.text(PlayerViews.resumeLabel), findsOneWidget);

    await tester.tap(find.byTooltip(PlayerFrame.closeTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await rig.tap(tester, SessionPlayerPage.leaveDiscard);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets(
    'a Watch start that fails says why, and one begun later is followed',
    (WidgetTester tester) async {
      final PlayerRig rig = PlayerRig()
        ..live.starts = false
        ..live.failsWith = LiveStartProblem.noAnswer;
      await rig.open(tester);
      await rig.tap(tester, PlayerViews.startLabel);
      await rig.after(tester, 1);
      expect(find.text(LiveStartProblem.noAnswer.words), findsOneWidget);
      expect(rig.live.cues, isEmpty);

      // Started again on the wrist, as the words say: followed from then.
      rig.live.startFromWatch(rig.session.id);
      await rig.after(tester, 1);
      expect(find.text(LiveStartProblem.noAnswer.words), findsNothing);
      expect(rig.live.cues, isNotEmpty);

      await tester.tap(find.byTooltip(PlayerFrame.closeTooltip));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await rig.tap(tester, SessionPlayerPage.leaveDiscard);
      await tester.pump(const Duration(seconds: 1));
    },
  );

  testWidgets('a start the Watch opened for and then refused says why', (
    WidgetTester tester,
  ) async {
    final PlayerRig rig = PlayerRig();
    await rig.open(tester);
    await rig.tap(tester, PlayerViews.startLabel);
    expect(rig.live.started, hasLength(1));
    rig.live.failStart(LiveStartProblem.watchHealth);
    await rig.after(tester, 1);
    expect(find.text(LiveStartProblem.watchHealth.words), findsOneWidget);
    expect(find.text(WatchLink.lost.words!), findsNothing);

    await tester.tap(find.byTooltip(PlayerFrame.closeTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await rig.tap(tester, SessionPlayerPage.leaveDiscard);
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('with no Watch to start, the session runs and saves the same', (
    WidgetTester tester,
  ) async {
    final DateTime before = playerT0.subtract(const Duration(days: 2));
    final PlayerRig rig = PlayerRig(
      plan: coachedPlan(kg: null),
      logs: <SessionLog>[
        loggedRun(
          id: 'earlier',
          session: ScheduledSession(plan: coachedPlan(kg: null), at: before),
          run: (
            outcome: SessionOutcome.done,
            results: const <SetLog>[SetLog(step: 1, reps: 10, kg: 12)],
            breaches: const <BreachRecord>[],
            startedAt: before,
            timeline: const <StepMark>[],
          ),
          now: before,
        ),
      ],
    )..live.available = LiveAvailability.noWatch;
    await rig.open(tester);
    await rig.tap(tester, PlayerViews.startLabel);
    expect(rig.live.started, isEmpty);
    expect(find.text(WatchLink.noWatch.words!), findsOneWidget);

    // The set starts as last time's, 10 at 12 kg, and the load stepper
    // offers the rack's loads: one up is 16 kg.
    await rig.after(tester, 64);
    await tester.tap(find.byTooltip(PlayerViews.heavier));
    await rig.tap(tester, PlayerViews.doneLabel);
    await tester.tap(find.byTooltip(PlayerFrame.closeTooltip));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await rig.tap(tester, SessionPlayerPage.leaveSave);
    await tester.pumpAndSettle();

    final SessionLog log = rig.writes.sessionLogs.values.single;
    expect(log.outcome, SessionOutcome.partial);
    expect((log.results.single.reps, log.results.single.kg), (10, 16));
    expect(rig.live.ended, isEmpty);
    expect(find.byType(DebriefPage), findsOneWidget);
  });

  for (final bool atLaunch in <bool>[true, false]) {
    testWidgets('a workout started on the wrist '
        '${atLaunch ? 'before the app opened' : 'while the app is open'} '
        'opens the player in step', (WidgetTester tester) async {
      final PlayerRig rig = PlayerRig();
      DateTime now = playerT0.add(const Duration(seconds: 90));
      await withClock(Clock(() => now), () async {
        if (atLaunch) rig.live.startFromWatch(rig.session.id, at: playerT0);
        await tester.pumpWidget(
          ProviderScope(
            overrides: rig.overrides,
            child: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                ref.listen<WatchStarted?>(watchStartedProvider, (
                  _,
                  WatchStarted? next,
                ) {
                  openWatchStarted(rig.navigator.currentState!, next);
                });
                return MaterialApp(
                  navigatorKey: rig.navigator,
                  home: const Scaffold(body: Text('home')),
                );
              },
            ),
          ),
        );
        await tester.pump();
        if (!atLaunch) rig.live.startFromWatch(rig.session.id, at: playerT0);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));

        // One player, already at the set the 90 s since the wrist's start
        // reach, following the Watch's workout and starting no other.
        expect(find.byType(SessionPlayerPage), findsOneWidget);
        expect(find.text(PlayerViews.doneLabel), findsOneWidget);
        expect(rig.live.started, isEmpty);
        expect(rig.live.cues, isNotEmpty);

        await tester.tap(find.text(PlayerViews.doneLabel));
        await tester.pump();
        now = now.add(const Duration(seconds: 5));
        rig.live.finish();
        await tester.pump();
        await tester.pumpAndSettle();
      });

      expect(rig.writes.sessionLogs.values.single.startedAt, playerT0);
      expect(find.byType(DebriefPage), findsOneWidget);
    });
  }
}
