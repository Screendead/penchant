// A session in the player from Start to its log, with no screen
// (lib/train/player/session_engine.dart): the run, the bounds, the breach
// under way, the Watch and the coach's turn wired together.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/breach_flow.dart';
import 'package:tracker/train/player/session_engine.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_actions.dart';

class _Clock {
  final DateTime t0 = DateTime(2026, 12, 8, 18);
  late DateTime t = t0;
  DateTime call() => t;
  int get s => t.difference(t0).inSeconds;
  void to(int seconds) => t = t0.add(Duration(seconds: seconds));
}

final CoachMenu _menu = coachMenu(<Equipment>{Equipment.dumbbells});
const String _ref = '2026-12-08/1';
final SessionRef _session = SessionRef(DateTime(2026, 12, 8), 1);
const KitLoads _kit = KitLoads(db: ListRack(weights: <double>[8, 12, 16, 20]));

// Player steps: 0 the warm-up (60 s); 1, 3, 5 the squat's sets (16 kg, so
// 14.4 to 17.6, and 6 to 14 reps) with 90 s rests at 2, 4 and 6; 7 and 9
// the push-up's with a rest at 8; 10 the stretch.
SessionPlan _strength() => planFromSnapshot(
  const SessionSnapshot(
    key: 'c-20261208-1',
    minutes: 25,
    spec: SessionSpec(
      kind: SessionKind.strength,
      title: 'Strength A',
      warmup: <StepSpec>[StepSpec(variant: 'warm-up', seconds: 60)],
      groups: <GroupSpec>[
        GroupSpec(
          steps: <StepSpec>[
            StepSpec(
              variant: 'goblet-squat-db',
              sets: 3,
              reps: '8-12',
              restSec: 90,
              kg: 16,
            ),
            StepSpec(variant: 'push-up', sets: 2, reps: '10', restSec: 60),
          ],
        ),
      ],
      cooldown: <StepSpec>[StepSpec(variant: 'stretch', seconds: 60)],
    ),
  ),
  _menu,
);

// A 2 min walk (90 to 126 at a maximum of 180), runs of 10 and 5 min (103
// to 126) and a 2 min walk (117 at most); the coach's stop at 100 percent.
SessionPlan _easy() => planFromSnapshot(
  const SessionSnapshot(
    key: 'c-20261208-1',
    minutes: 19,
    spec: SessionSpec(
      kind: SessionKind.easy,
      title: 'Easy run',
      hrStop: 100,
      warmup: <StepSpec>[StepSpec(variant: 'walk', seconds: 120)],
      groups: <GroupSpec>[
        GroupSpec(steps: <StepSpec>[StepSpec(variant: 'run', seconds: 600)]),
        GroupSpec(steps: <StepSpec>[StepSpec(variant: 'run', seconds: 300)]),
      ],
      cooldown: <StepSpec>[StepSpec(variant: 'walk', seconds: 120)],
    ),
  ),
  _menu,
);

/// A second at a time up to [seconds] since Start, a reading of [bpm]
/// every 5 s when given.
void _runTo(
  SessionEngine engine,
  _Clock clock,
  int seconds, {
  int? bpm,
  FakeLiveWorkout? live,
}) {
  while (clock.s < seconds) {
    clock.to(clock.s + 1);
    engine.tick();
    if (bpm != null && clock.s % 5 == 0) {
      if (live != null) {
        live.addVital(bpm, at: clock.t);
      } else {
        engine.reading(bpm, clock.t);
      }
    }
  }
}

FakeLiveWorkout _watch() => FakeLiveWorkout()
  ..sessionId = 's1'
  ..setState(LiveWorkoutState.running);

void main() {
  group('a set outside its bounds', () {
    test('a wrong number, fixed, was never a breach', () {
      final _Clock clock = _Clock();
      final SessionEngine engine = SessionEngine(
        plan: _strength(),
        now: clock.call,
        hrMax: 180,
        kit: _kit,
      )..start();
      _runTo(engine, clock, 63);
      expect(engine.run.index, 1);
      expect(engine.watch.bounds!.kg, const Range(low: 14.4, high: 17.6));
      expect(engine.watch.bounds!.reps, const Range(low: 6, high: 14));

      // 61 where 16 was meant.
      engine.run.fill(1, kg: 61);
      clock.to(90);
      engine.done();
      final BreachPanel panel = engine.breach!.panel;
      expect(panel.hrMax, 180);
      expect(panel.stage, BreachStage.fixing);
      expect((panel.kind, panel.value), (BreachKind.kgHigh, 61));
      // The set is kept and the session waits in its rest.
      expect(engine.run.index, 2);
      expect((engine.run.paused, engine.run.held), (true, true));
      expect(engine.fixing, isNull);
      // Nothing moves on under the panel.
      engine
        ..resume()
        ..next()
        ..previous();
      expect((engine.run.index, engine.run.paused), (2, true));

      engine.breach!.fix();
      expect(engine.breach, isNull);
      expect(engine.fixing, 1);
      expect(engine.run.paused, isFalse);
      expect(engine.watch.count, 0);
      engine.run.fill(1, kg: 16);

      // On from the rest, the set is judged as corrected: nothing.
      _runTo(engine, clock, 181);
      expect(engine.run.index, 3);
      expect(engine.fixing, isNull);
      expect(engine.breach, isNull);
      expect(engine.log.breaches, isEmpty);
      expect(engine.log.results.single.kg, 16);
    });

    test(
      'still out when corrected, it goes to the coach, who decides',
      () async {
        final _Clock clock = _Clock();
        final SessionPlan plan = _strength();
        final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
        int changes = 0;
        late final SessionEngine engine;
        engine = SessionEngine(
          plan: plan,
          now: clock.call,
          hrMax: 180,
          kit: _kit,
          onChange: () => changes++,
          talk: (TurnAsk ask) async {
            expect(ask.triggers, <CoachTrigger>[CoachTrigger.breach]);
            expect(ask.live, same(engine));
            sent.add(ask.live!.toJson(_ref)!);
            final ActionOutcome taken = engine.apply(
              const Decide(verdict: BreachVerdict.carryOn, why: 'You have it.'),
              _menu,
            );
            expect(taken.applied, isTrue);
            expect(taken.summary, 'Carry on: You have it.');
            // One decision a turn.
            expect(
              engine
                  .apply(
                    const Decide(verdict: BreachVerdict.end, why: 'No.'),
                    _menu,
                  )
                  .reason,
              'one_decide',
            );
            return const TalkResult.ok(message: 'Twenty it is.');
          },
        )..start();
        _runTo(engine, clock, 63);
        engine.run.fill(1, kg: 61);
        engine.done();
        engine.breach!.fix();
        engine.run.fill(1, kg: 20);
        _runTo(engine, clock, 153);

        // At set 2, the first is judged again: no second "wrong number".
        expect(engine.run.index, 3);
        expect(engine.breach!.panel.stage, BreachStage.asking);
        expect(engine.run.held, isTrue);
        await pumpEventQueue();
        expect(changes, 1);
        final Map<String, Object?> live = sent.single;
        expect(live['breach'], <String, Object?>{
          'kind': 'kg_high',
          'step': 1,
          'value': 20,
          'low': 14.4,
          'high': 17.6,
          'count': 1,
        });
        expect(live['sets'], <Map<String, Object?>>[
          <String, Object?>{'step': 1, 'reps': 8, 'kg': 20},
        ]);
        expect(live.containsKey('hr'), isFalse);
        expect(live['ref'], _ref);

        final BreachPanel panel = engine.breach!.panel;
        expect(panel.stage, BreachStage.verdict);
        expect(
          (panel.verdict, panel.by),
          (BreachVerdict.carryOn, BreachBy.coach),
        );
        expect((panel.why, panel.message), ('You have it.', 'Twenty it is.'));
        engine.breach!.act();
        expect(engine.breach, isNull);
        expect((engine.run.paused, engine.run.held), (false, false));
        // The bound moved out to 20, so set 2 at 20 is inside it.
        expect(engine.watch.bounds!.kg, const Range(low: 14.4, high: 20));
        expect(engine.run.draft(3)!.kg, 20);
        engine.done();
        expect(engine.breach, isNull);

        // A turn that is not a breach's carries none, and takes no decision.
        expect(engine.toJson(_ref)!.containsKey('breach'), isFalse);
        expect(
          engine
              .apply(
                const Decide(verdict: BreachVerdict.carryOn, why: 'x'),
                _menu,
              )
              .reason,
          'no_breach',
        );

        final RunLog log = engine.log;
        expect(log.breaches.single.toJson(), <String, Object?>{
          'kind': 'kg_high',
          'step': 1,
          'value': 20,
          'verdict': 'carry_on',
          'by': 'coach',
        });
      },
    );

    test('the coach’s change ahead comes with its verdict', () async {
      final _Clock clock = _Clock();
      final SessionPlan opened = _strength();
      final List<String?> refused = <String?>[];
      late final SessionEngine engine;
      engine = SessionEngine(
        plan: opened,
        now: clock.call,
        hrMax: 180,
        kit: _kit,
        talk: (TurnAsk ask) async {
          // 13 kg is no load this kit makes.
          refused.add(
            engine
                .apply(AdjustDose(session: _session, step: 1, kg: 13), _menu)
                .reason,
          );
          expect(
            engine
                .apply(AdjustDose(session: _session, step: 1, kg: 12), _menu)
                .applied,
            isTrue,
          );
          engine.apply(
            const Decide(verdict: BreachVerdict.ease, why: 'Too heavy today.'),
            _menu,
          );
          return const TalkResult.ok(message: 'Down to 12.');
        },
      )..start();
      _runTo(engine, clock, 63);
      engine.run.fill(1, reps: 3);
      engine.done();
      expect(engine.breach!.panel.kind, BreachKind.repsLow);
      engine.breach!.keep();
      await pumpEventQueue();

      expect(refused, <String?>['load']);
      final BreachPanel panel = engine.breach!.panel;
      expect((panel.verdict, panel.edited), (BreachVerdict.ease, true));
      expect(engine.plan, isNot(same(opened)));
      expect(servedInPlayer[opened], same(engine.plan));
      engine.breach!.act();
      // The sets ahead are the coach's, and held to its load.
      expect(engine.run.steps[3].block.kg, 12);
      _runTo(engine, clock, 160);
      expect(engine.run.index, 3);
      expect(engine.watch.bounds!.kg, const Range(low: 10.8, high: 13.2));
      // The count's bound stands: the coach eased the load, not the range.
      expect(engine.watch.bounds!.reps, const Range(low: 6, high: 14));
      expect(engine.log.breaches.single.verdict, BreachVerdict.ease);
    });

    test('a reply after the device answered changes nothing', () async {
      final _Clock clock = _Clock();
      final Completer<void> slow = Completer<void>();
      final List<String?> reasons = <String?>[];
      late final SessionEngine engine;
      engine = SessionEngine(
        plan: _strength(),
        now: clock.call,
        hrMax: 180,
        kit: _kit,
        talk: (TurnAsk ask) async {
          await slow.future;
          reasons
            ..add(
              engine
                  .apply(AdjustDose(session: _session, step: 1, kg: 12), _menu)
                  .reason,
            )
            ..add(
              engine
                  .apply(
                    const Decide(verdict: BreachVerdict.end, why: 'Stop.'),
                    _menu,
                  )
                  .reason,
            );
          return const TalkResult.ok(message: 'Late.');
        },
      )..start();
      _runTo(engine, clock, 63);
      engine.run.fill(1, reps: 3);
      engine.done();
      engine.breach!.keep();
      expect(engine.breach!.panel.stage, BreachStage.asking);

      _runTo(engine, clock, 93);
      final BreachPanel panel = engine.breach!.panel;
      expect(
        (panel.verdict, panel.by),
        (BreachVerdict.carryOn, BreachBy.device),
      );
      expect(panel.noCoach, NoCoach.unreachable);
      slow.complete();
      await pumpEventQueue();
      expect(reasons, <String?>['late', 'late']);
      expect(engine.breach!.panel.by, BreachBy.device);
      expect(engine.run.steps[3].block.kg, 16);
      expect(engine.run.finished, isFalse);
      engine.breach!.act();
      expect(engine.log.breaches.single.by, BreachBy.device);
    });
  });

  group('a heart rate outside its range', () {
    test('not shared: the device rests it, then sends it to the cool-down', () {
      final _Clock clock = _Clock();
      final FakeLiveWorkout live = _watch();
      int asked = 0;
      final SessionEngine engine = SessionEngine(
        plan: _easy(),
        now: clock.call,
        hrMax: 180,
        talk: (TurnAsk ask) async {
          asked++;
          return const TalkResult.failed(TalkFailure.other);
        },
      )..attach(live, sessionId: 's1');
      expect(engine.stopBpm, 180);
      engine.start();
      expect(live.cues.single.title, 'Walk');
      expect((live.cues.single.bpmLow, live.cues.single.bpmHigh), (90, 126));

      // The first run starts at 123 s and its work at 126; quiet until 156,
      // so the 90 s outside count from the reading at 160.
      _runTo(engine, clock, 249, bpm: 150, live: live);
      expect(engine.breach, isNull);
      expect(engine.watch.side, 1);
      _runTo(engine, clock, 250, bpm: 150, live: live);
      final BreachPanel panel = engine.breach!.panel;
      expect(panel.kind, BreachKind.hrHigh);
      expect(
        (panel.value, panel.low, panel.high, panel.unit),
        (150, 103, 126, 'bpm'),
      );
      expect(panel.outside, const Duration(seconds: 90));
      expect(panel.stopBpm, 180);
      expect(panel.stage, BreachStage.resting);
      expect((panel.verdict, panel.by), (BreachVerdict.rest, BreachBy.device));
      expect(panel.noCoach, NoCoach.notShared);
      expect(asked, 0);
      expect(engine.run.held, isTrue);
      // The Watch counts the rest down.
      expect(live.cues.last.title, 'Rest');
      expect(live.cues.last.endsAt, clock.t0.add(const Duration(seconds: 310)));
      // Nothing of the heart rate would go to the coach.
      expect(engine.toJson(_ref)!.containsKey('hr'), isFalse);

      // Still high through the rest: nothing more is judged while it holds.
      _runTo(engine, clock, 310, bpm: 150, live: live);
      expect(engine.breach, isNull);
      expect((engine.run.paused, engine.run.index), (false, 1));
      expect(live.cues.last.title, 'Run');
      expect(live.cues.last.paused, isFalse);

      // The same step does not break again; the next one does, 90 s past
      // its own quiet seconds, and the device's second answer is the
      // cool-down.
      _runTo(engine, clock, 786, bpm: 150, live: live);
      expect(engine.breach, isNull);
      expect(engine.run.index, 2);
      _runTo(engine, clock, 910, bpm: 150, live: live);
      expect(engine.breach!.panel.verdict, BreachVerdict.cooldown);
      expect(engine.breach!.panel.stage, BreachStage.verdict);
      expect(engine.breach!.panel.button, BreachFlow.cooldownLabel);
      expect(live.cues.last.title, 'Heart rate above your range');
      expect(live.cues.last.label, 'Go to the cool-down');
      expect(live.cues.last.paused, isTrue);

      // Resume on the wrist is the panel's one button.
      live.send(const RemoteCommand(RemoteCommandKind.resume));
      expect(engine.breach, isNull);
      expect(engine.run.inCooldown, isTrue);
      expect(engine.run.paused, isFalse);
      expect(live.stopsCleared, 0);

      // The cool-down runs on past its time until the session is finished.
      _runTo(engine, clock, 1040);
      expect(engine.run.over, isTrue);
      engine.next();
      expect(engine.run.finished, isTrue);
      final RunLog log = engine.log;
      expect(log.outcome, SessionOutcome.partial);
      expect(
        <(BreachKind, int, num, BreachVerdict, BreachBy)>[
          for (final BreachRecord r in log.breaches)
            (r.kind, r.step, r.value, r.verdict, r.by),
        ],
        <(BreachKind, int, num, BreachVerdict, BreachBy)>[
          (BreachKind.hrHigh, 1, 150, BreachVerdict.rest, BreachBy.device),
          (BreachKind.hrHigh, 2, 150, BreachVerdict.cooldown, BreachBy.device),
        ],
      );
      expect(StepMark.toStored(log.timeline), <int>[
        0, 0, //
        1, 123,
        2, 786,
        3, 910,
      ]);
      expect(log.startedAt, clock.t0);
    });

    test('shared: the coach is sent it, with the heart rate so far', () async {
      final _Clock clock = _Clock();
      final List<Map<String, Object?>> sent = <Map<String, Object?>>[];
      late final SessionEngine engine;
      engine = SessionEngine(
        plan: _easy(),
        now: clock.call,
        hrMax: 180,
        heartShared: true,
        talk: (TurnAsk ask) async {
          sent.add(ask.live!.toJson(_ref)!);
          engine.apply(
            const Decide(
              verdict: BreachVerdict.rest,
              why: 'Let it come down.',
              restSec: 45,
            ),
            _menu,
          );
          return const TalkResult.ok(message: 'Walk for a bit.');
        },
      )..start();
      _runTo(engine, clock, 250, bpm: 150);
      expect(engine.breach!.panel.stage, BreachStage.asking);
      await pumpEventQueue();
      final Map<String, Object?> live = sent.single;
      expect(live['breach'], <String, Object?>{
        'kind': 'hr_high',
        'step': 1,
        'value': 150,
        'low': 103,
        'high': 126,
        'count': 1,
      });
      final Map<String, Object?> hr = live['hr']! as Map<String, Object?>;
      expect(
        (hr['now'], hr['mean30'], hr['peak'], hr['max']),
        (150, 150, 150, 180),
      );
      expect(hr['series'], List<int>.filled(25, 150));
      expect(live['state'], 'paused');

      final BreachPanel panel = engine.breach!.panel;
      expect(panel.stage, BreachStage.resting);
      expect(
        (panel.by, panel.of),
        (BreachBy.coach, const Duration(seconds: 45)),
      );
      _runTo(engine, clock, 295);
      expect(engine.breach, isNull);
      expect(engine.run.paused, isFalse);
      // The range stands after a rest, and has had its one breach.
      expect(engine.watch.bounds!.hr, const Range(low: 103, high: 126));
    });
  });

  group('the stop ceiling', () {
    test('the Watch’s stop is this side’s stop, answered once', () async {
      final _Clock clock = _Clock();
      final FakeLiveWorkout live = _watch();
      int asked = 0;
      final SessionEngine engine = SessionEngine(
        plan: _easy(),
        now: clock.call,
        hrMax: 180,
        heartShared: true,
        talk: (TurnAsk ask) async {
          asked++;
          return const TalkResult.failed(TalkFailure.offline);
        },
      )..attach(live, sessionId: 's1');
      engine.start();

      // 15 s at 182: not yet this side's 20 when the Watch says it.
      _runTo(engine, clock, 20, bpm: 182, live: live);
      expect(engine.breach, isNull);
      live.send(RemoteCommand.stopCeiling(183, at: clock.t));
      expect(engine.breach!.panel.kind, BreachKind.hrStop);
      expect(engine.breach!.panel.stage, BreachStage.asking);
      expect(
        (engine.breach!.panel.value, engine.breach!.panel.high),
        (183, 180),
      );
      expect(engine.breach!.panel.low, isNull);
      await pumpEventQueue();
      expect(asked, 1);
      BreachPanel panel = engine.breach!.panel;
      expect(
        (panel.verdict, panel.by),
        (BreachVerdict.cooldown, BreachBy.device),
      );
      expect(panel.noCoach, NoCoach.unreachable);

      // Still over it, on both devices: the same stop, never a second.
      _runTo(engine, clock, 60, bpm: 182, live: live);
      live.send(RemoteCommand.stopCeiling(182, at: clock.t));
      expect(engine.watch.count, 1);
      expect(engine.book.records.length, 1);

      // The wearer taps Carry on at the wrist: the verdict is done.
      live.send(const RemoteCommand(RemoteCommandKind.resume));
      expect(engine.breach, isNull);
      expect(engine.run.inCooldown, isTrue);
      expect(live.stopsCleared, 1);

      // Settled 10 under, then over again for 20 s: a second stop ends it.
      _runTo(engine, clock, 65, bpm: 168, live: live);
      _runTo(engine, clock, 90, bpm: 185, live: live);
      expect(engine.breach!.panel.stage, BreachStage.asking);
      await pumpEventQueue();
      panel = engine.breach!.panel;
      expect(panel.stage, BreachStage.ended);
      expect((panel.verdict, panel.by), (BreachVerdict.end, BreachBy.device));
      expect((engine.run.finished, engine.run.endedEarly), (true, true));
      expect(live.cues.last.title, 'Ended early');
      // An end takes the Watch's stop screen down by itself.
      expect(live.stopsCleared, 1);
      engine.breach!.act();
      expect(engine.breach, isNull);

      final SessionLog log = loggedRun(
        id: 'l1',
        session: ScheduledSession(plan: engine.plan, at: clock.t0, ref: _ref),
        run: engine.log,
        now: clock.t,
        effort: 7,
      );
      expect(log.outcome, SessionOutcome.partial);
      expect(log.startedAt, clock.t0);
      expect(log.breaches.map((BreachRecord r) => r.verdict), <BreachVerdict>[
        BreachVerdict.cooldown,
        BreachVerdict.end,
      ]);
      expect(log.timeline.map((StepMark m) => m.step), <int>[0, 3]);

      engine.close(save: true);
      expect(live.ended, <bool>[true]);
    });
  });

  group('the stop ceiling, off the usual path', () {
    test('a stop under another breach’s panel is the next breach', () {
      final _Clock clock = _Clock();
      final FakeLiveWorkout live = _watch();
      final SessionEngine engine = SessionEngine(
        plan: _strength(),
        now: clock.call,
        hrMax: 180,
        kit: _kit,
      )..attach(live, sessionId: 's1');
      expect(engine.stopBpm, 189);
      engine.start();
      _runTo(engine, clock, 63);
      engine.run.fill(1, reps: 3);
      engine.done();
      engine.breach!.keep();
      expect(engine.breach!.panel.verdict, BreachVerdict.carryOn);

      live.send(RemoteCommand.stopCeiling(191, at: clock.t));
      expect(engine.breach!.panel.kind, BreachKind.repsLow);
      expect(engine.book.records.length, 1);
      engine.breach!.act();
      final BreachPanel panel = engine.breach!.panel;
      expect(
        (panel.kind, panel.value, panel.high),
        (BreachKind.hrStop, 191, 189),
      );
      expect(panel.verdict, BreachVerdict.cooldown);
      expect(engine.run.held, isTrue);
      expect(live.stopsCleared, 0);
      engine.breach!.act();
      expect(engine.breach, isNull);
      expect(engine.run.inCooldown, isTrue);
      expect(live.stopsCleared, 1);
      expect(engine.log.breaches.map((BreachRecord r) => r.kind), <BreachKind>[
        BreachKind.repsLow,
        BreachKind.hrStop,
      ]);
    });

    test('no verdict carries a stop on, and none moves the ceiling', () async {
      final _Clock clock = _Clock();
      final List<String?> refused = <String?>[];
      late final SessionEngine engine;
      engine = SessionEngine(
        plan: _easy(),
        now: clock.call,
        hrMax: 180,
        heartShared: true,
        talk: (TurnAsk ask) async {
          for (final Decide d in const <Decide>[
            Decide(verdict: BreachVerdict.carryOn, why: 'Fine.'),
            Decide(verdict: BreachVerdict.push, why: 'More.'),
            Decide(verdict: BreachVerdict.rest, why: 'Rest.'),
          ]) {
            refused.add(engine.apply(d, _menu).reason);
          }
          engine.apply(
            const Decide(verdict: BreachVerdict.ease, why: 'Slower.'),
            _menu,
          );
          return const TalkResult.ok(message: 'Ease off.');
        },
      )..start();
      _runTo(engine, clock, 10);
      engine.command(RemoteCommand.stopCeiling(185, at: clock.t));
      await pumpEventQueue();
      expect(refused, <String?>['stop_verdict', 'stop_verdict', 'rest_sec']);
      expect(engine.breach!.panel.verdict, BreachVerdict.ease);
      // With no change ahead it resumes as a carry on, the ceiling where
      // it was.
      engine.breach!.act();
      expect(engine.run.paused, isFalse);
      expect(engine.watch.stopBpm, 180);
      _runTo(engine, clock, 15, bpm: 168);
      _runTo(engine, clock, 45, bpm: 185);
      expect(
        (engine.breach!.panel.kind, engine.breach!.panel.high),
        (BreachKind.hrStop, 180),
      );
    });

    test('the Watch ending a session already done changes nothing', () {
      final _Clock clock = _Clock();
      final FakeLiveWorkout live = _watch();
      final SessionEngine engine = SessionEngine(
        plan: _easy(),
        now: clock.call,
        hrMax: 180,
      )..attach(live, sessionId: 's1');
      // Nothing to end before Start.
      engine.endEarly();
      expect((engine.run.started, engine.run.finished), (false, false));
      engine.start();
      _runTo(engine, clock, 1200);
      expect((engine.run.over, live.cues.last.label), (true, 'Over time'));
      // Done on the wrist finishes it.
      live.send(const RemoteCommand(RemoteCommandKind.done));
      expect(engine.run.finished, isTrue);
      expect(engine.log.outcome, SessionOutcome.done);
      expect(live.cues.last.title, 'Session done');
      // Ending the workout comes back as its state.
      engine.close(save: true);
      expect(live.ended, <bool>[true]);
      expect(live.state, LiveWorkoutState.ended);
      expect(
        (engine.log.outcome, engine.run.endedEarly),
        (SessionOutcome.done, false),
      );
    });
  });

  group('the Watch', () {
    test(
      'each tap at the wrist is taken once, and the phone’s are told',
      () async {
        final _Clock clock = _Clock();
        final FakeLiveWorkout live = _watch()..addVital(95, at: clock.t0);
        final SessionEngine engine = SessionEngine(
          plan: _strength(),
          now: clock.call,
          hrMax: 180,
          kit: _kit,
        )..attach(live, sessionId: 's1');
        // What the Watch read before the player opened.
        expect(engine.heart.readings.length, 1);
        expect(live.cues, isEmpty);
        engine.start();
        _runTo(engine, clock, 63);
        final int cued = live.cues.length;
        expect(live.cues.last.title, 'Goblet squat');
        expect(live.cues.last.label, '8-12 reps · 16 kg');
        // Nothing changed: nothing more is sent.
        engine
          ..tick()
          ..tick();
        expect(live.cues.length, cued);

        // A pause at the wrist arrives as a change of state and a command.
        live.send(const RemoteCommand(RemoteCommandKind.pause));
        expect(engine.run.paused, isTrue);
        expect(live.cues.last.paused, isTrue);
        clock.to(80);
        live.send(const RemoteCommand(RemoteCommandKind.resume));
        expect(engine.run.paused, isFalse);
        expect(engine.run.elapsed, const Duration(seconds: 63));

        // Paused on the phone: the Watch is told, and its saying so back
        // changes nothing. Its workout running again does not undo a pause
        // made here; Resume tapped on it does.
        engine.pause();
        expect(live.state, LiveWorkoutState.paused);
        expect(engine.run.paused, isTrue);
        engine.watchState(LiveWorkoutState.running);
        expect(engine.run.paused, isTrue);
        engine.resume();
        expect(live.state, LiveWorkoutState.running);
        expect(engine.run.paused, isFalse);

        // Done at the wrist confirms the set as it stands.
        live.send(const RemoteCommand(RemoteCommandKind.done));
        expect(engine.run.index, 2);
        expect(engine.log.results.single.reps, 8);
        expect(live.cues.last.title, 'Rest');
        live.send(const RemoteCommand(RemoteCommandKind.next));
        expect(engine.run.index, 3);

        // Another session's workout is not this one's.
        live.sessionId = 'other';
        live.send(const RemoteCommand(RemoteCommandKind.done));
        expect(engine.run.index, 3);
        live.sessionId = 's1';

        // End at the wrist: ended early, said twice, taken once.
        live.send(const RemoteCommand(RemoteCommandKind.end));
        expect((engine.run.finished, engine.run.endedEarly), (true, true));
        expect(engine.log.outcome, SessionOutcome.partial);
        // The Watch ended it itself: there is nothing left to end.
        engine.close(save: true);
        expect(live.ended, isEmpty);
        live.addVital(120, at: clock.t);
        expect(engine.heart.readings.length, 1);
      },
    );

    test('before a verdict the wrist cannot move a breach on', () {
      final _Clock clock = _Clock();
      final FakeLiveWorkout live = _watch();
      final SessionEngine engine = SessionEngine(
        plan: _strength(),
        now: clock.call,
        hrMax: 180,
        kit: _kit,
        talk: (TurnAsk ask) => Completer<TalkResult>().future,
      )..attach(live, sessionId: 's1');
      engine.start();
      _runTo(engine, clock, 63);
      engine.run.fill(1, reps: 3);
      live.send(const RemoteCommand(RemoteCommandKind.done));
      expect(engine.breach!.panel.stage, BreachStage.fixing);
      expect(live.cues.last.label, 'Look at your iPhone');
      live
        ..send(const RemoteCommand(RemoteCommandKind.resume))
        ..send(const RemoteCommand(RemoteCommandKind.done))
        ..send(const RemoteCommand(RemoteCommandKind.next));
      expect(engine.breach!.panel.stage, BreachStage.fixing);
      _runTo(engine, clock, 72);
      expect(engine.breach!.panel.stage, BreachStage.asking);
      expect(live.cues.last.label, BreachFlow.askingLine);
      live.send(const RemoteCommand(RemoteCommandKind.resume));
      expect(engine.breach!.panel.stage, BreachStage.asking);
      expect(engine.run.held, isTrue);

      // End at the wrist always ends.
      live.send(const RemoteCommand(RemoteCommandKind.end));
      expect(engine.breach, isNull);
      expect(engine.run.endedEarly, isTrue);
      expect(engine.log.breaches.single.toJson(), <String, Object?>{
        'kind': 'reps_low',
        'step': 1,
        'value': 3,
        'verdict': 'end',
        'by': 'device',
      });
    });
  });

  group('the coach, asked mid-session', () {
    test('ends the session, or changes what is ahead with the kit’s loads', () {
      final _Clock clock = _Clock();
      final SessionPlan opened = _strength();
      final SessionEngine engine = SessionEngine(
        plan: opened,
        now: clock.call,
        hrMax: 180,
        kit: _kit,
        heartShared: true,
      );
      expect(servedInPlayer[opened], isNull);
      expect(
        engine.apply(const EndSession(why: 'Enough.'), _menu).reason,
        'not_started',
      );
      engine.start();
      _runTo(engine, clock, 63);
      engine.reading(118, clock.t);
      engine.done();

      final Map<String, Object?> live = engine.toJson(_ref)!;
      expect(live['sets'], <Map<String, Object?>>[
        <String, Object?>{'step': 1, 'reps': 8, 'kg': 16},
      ]);
      expect((live['hr']! as Map<String, Object?>)['now'], 118);
      expect(live.containsKey('breach'), isFalse);

      expect(
        engine
            .apply(AdjustDose(session: _session, step: 1, kg: 14), _menu)
            .reason,
        'load',
      );
      final ActionOutcome heavier = engine.apply(
        AdjustDose(session: _session, step: 1, kg: 20),
        _menu,
      );
      expect(heavier.applied, isTrue);
      expect(engine.run.steps[3].block.kg, 20);
      expect(servedInPlayer[opened], same(engine.plan));
      // The sets to come start at the coach's load, not the last one done.
      _runTo(engine, clock, 160);
      expect(engine.run.index, 3);
      expect(engine.watch.bounds!.kg, const Range(low: 18, high: 22));

      final ActionOutcome ended = engine.apply(
        const EndSession(why: 'Enough.'),
        _menu,
      );
      expect(ended.applied, isTrue);
      expect((engine.run.finished, engine.run.endedEarly), (true, true));
      expect(
        engine.apply(const EndSession(why: 'Enough.'), _menu).reason,
        'ended',
      );
    });
  });

  group('the stop the Watch is given', () {
    int? stop(CoachState? state, {int? hrStop}) {
      final ProviderContainer container = ProviderContainer(
        overrides: [
          coachStateProvider.overrideWithValue(
            state == null
                ? const AsyncValue<CoachState?>.loading()
                : AsyncValue<CoachState?>.data(state),
          ),
        ],
      );
      addTearDown(container.dispose);
      return container.read(liveStopBpmProvider)(
        ScheduledSession(
          plan: SessionPlan(
            key: 'k',
            kind: SessionKind.easy,
            title: 'Easy',
            minutes: 20,
            hrStop: hrStop,
          ),
          at: DateTime(2026, 12, 8),
        ),
        186,
      );
    }

    CoachState answered(Map<String, IntakeAnswer> answers) =>
        CoachState(intake: IntakeState(answers: answers));

    test('is the coach’s, else the default the intake answers leave', () {
      final DateTime at = DateTime(2026, 12);
      expect(stop(const CoachState()), 195);
      expect(stop(const CoachState(), hrStop: 96), 179);
      // Until the answers have loaded they read as unanswered.
      expect(stop(null), 195);
      expect(
        stop(
          answered(<String, IntakeAnswer>{
            'body.pregnancy': IntakeAnswer(
              at: at,
              choices: const <String>['Pregnant: first trimester'],
            ),
          }),
        ),
        167,
      );
      final CoachState meds = answered(<String, IntakeAnswer>{
        'health.hrMeds': IntakeAnswer(at: at, yes: true),
      });
      expect(stop(meds), isNull);
      expect(stop(meds, hrStop: 90), 167);
    });
  });
}
