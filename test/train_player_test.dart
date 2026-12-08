import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_effects.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/player/session_run.dart';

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

  Future<Future<SessionOutcome?> Function()> pumpPlayer(
    WidgetTester tester,
    SessionPlan plan,
    DateTime Function() now,
  ) async {
    SessionOutcome? result;
    bool popped = false;
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(
          size: Size(390, 844),
          disableAnimations: true,
        ),
        child: MaterialApp(
          home: Builder(
            builder: (BuildContext context) => TextButton(
              onPressed: () async {
                result = await Navigator.of(context).push<SessionOutcome>(
                  MaterialPageRoute<SessionOutcome>(
                    builder: (_) => SessionPlayerPage(
                      plan: plan,
                      now: now,
                      effects: PlayerEffects.none,
                    ),
                  ),
                );
                popped = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    return () async {
      expect(popped, isTrue);
      return result;
    };
  }

  Future<void> step(WidgetTester tester) async {
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> tap(WidgetTester tester, String text) async {
    final Finder f = find.text(text);
    await tester.ensureVisible(f);
    await tester.tap(f);
    await step(tester);
  }

  testWidgets('steps through sets, rests that start themselves, and done', (
    WidgetTester tester,
  ) async {
    DateTime t = DateTime(2026, 12, 8, 18);
    final Future<SessionOutcome?> Function() result = await pumpPlayer(
      tester,
      _strength,
      () => t,
    );
    await tester.pump();
    await tap(tester, 'open');
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('Goblet squat'), findsOneWidget);
    expect(find.text('Sit down between your heels.'), findsOneWidget);
    await tap(tester, SessionPlayerPage.startLabel);
    expect(find.text('1/2'), findsOneWidget);
    expect(find.text('8–12 reps'), findsOneWidget);

    await tap(tester, SessionPlayerPage.doneLabel);
    expect(find.text('1:00'), findsOneWidget);
    expect(find.text(SessionPlayerPage.skipRestLabel), findsOneWidget);

    t = t.add(const Duration(seconds: 61));
    await step(tester);
    expect(find.text('2/2'), findsOneWidget);
    expect(find.text(SessionPlayerPage.doneLabel), findsOneWidget);

    await tap(tester, SessionPlayerPage.doneLabel);
    await tester.tap(find.byTooltip(SessionPlayerPage.pauseTooltip));
    await step(tester);
    t = t.add(const Duration(minutes: 2));
    await step(tester);
    expect(find.text('1:00'), findsOneWidget);
    expect(find.text(SessionPlayerPage.skipRestLabel), findsNothing);
    await tap(tester, SessionPlayerPage.resumeTooltip);
    await tap(tester, SessionPlayerPage.addRestLabel);
    expect(find.text('1:15'), findsOneWidget);
    await tap(tester, SessionPlayerPage.skipRestLabel);
    expect(find.text('Side plank'), findsOneWidget);
    expect(find.text(SessionPlayerPage.getReady), findsOneWidget);

    t = t.add(const Duration(seconds: 3));
    await step(tester);
    expect(find.text('0:30'), findsOneWidget);
    t = t.add(const Duration(seconds: 33));
    await step(tester);
    expect(find.text('Set 1 of 1 · Side 2 of 2'), findsOneWidget);
    t = t.add(const Duration(seconds: 30));
    await step(tester);

    expect(find.text(SessionPlayerPage.finishedTitle), findsOneWidget);
    await tap(tester, SessionPlayerPage.logLabel);
    await tester.pump(const Duration(seconds: 1));
    expect(await result(), SessionOutcome.done);
  });

  testWidgets(
    'a cardio session counts down its rounds; ending early is partial',
    (WidgetTester tester) async {
      DateTime t = DateTime(2026, 12, 8, 18);
      final Future<SessionOutcome?> Function() result = await pumpPlayer(
        tester,
        _intervals,
        () => t,
      );
      await tester.pump();
      await tap(tester, 'open');
      await tester.pump(const Duration(seconds: 1));

      await tap(tester, SessionPlayerPage.startLabel);
      expect(find.text('Warm-up'), findsWidgets);
      t = t.add(const Duration(seconds: 96));
      await step(tester);
      expect(find.text('Hard pace'), findsOneWidget);
      expect(find.text('Round 1 of 2'), findsOneWidget);
      expect(find.text('0:30'), findsOneWidget);

      await tap(tester, SessionPlayerPage.pauseTooltip);
      t = t.add(const Duration(minutes: 5));
      await step(tester);
      expect(find.text('0:30'), findsOneWidget);
      await tap(tester, SessionPlayerPage.resumeTooltip);

      t = t.add(const Duration(seconds: 33));
      await step(tester);
      expect(find.text('Easy pace'), findsOneWidget);

      await tap(tester, SessionPlayerPage.endEarlyLabel);
      await tester.pump(const Duration(seconds: 1));
      expect(await result(), SessionOutcome.partial);
    },
  );
}
