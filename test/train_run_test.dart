import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/player_cues.dart';
import 'package:tracker/train/player/session_run.dart';

class _Clock {
  DateTime t = DateTime(2026, 12, 8, 18);
  final DateTime t0 = DateTime(2026, 12, 8, 18);
  DateTime call() => t;
  void to(int seconds) => t = t0.add(Duration(seconds: seconds));
  DateTime at(int seconds) => t0.add(Duration(seconds: seconds));
}

const Block _squat = Block(
  name: 'Goblet squat 3×8–12',
  sets: 3,
  reps: '8–12',
  restSeconds: 60,
  variant: 'goblet-squat-db',
  kg: 16,
  load: LoadKind.db,
  needs: <Equipment>{Equipment.dumbbells},
);

// Player steps: 0 the warm-up; 1, 3, 5 the squat's sets with rests at 2, 4
// and 6; 7 and 9 the push-up's with rests at 8 and 10; 11 the plank; 12 the
// cool-down.
const SessionPlan _strength = SessionPlan(
  key: 'c-str',
  kind: SessionKind.strength,
  title: 'Strength',
  minutes: 20,
  warmup: <Block>[
    Block(
      name: 'Warm-up',
      duration: Duration(minutes: 2),
      variant: 'warm-up',
      moves: <BlockMove>[
        BlockMove(
          variant: 'arm-circles',
          name: 'Arm circles',
          duration: Duration(seconds: 40),
        ),
        BlockMove(
          variant: 'leg-swings',
          name: 'Leg swings',
          duration: Duration(seconds: 60),
        ),
        BlockMove(
          variant: 'hip-circles',
          name: 'Hip circles',
          duration: Duration(seconds: 20),
        ),
      ],
    ),
  ],
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        _squat,
        Block(
          name: 'Push-up 2×6–15',
          sets: 2,
          reps: '6–15',
          restSeconds: 45,
          variant: 'push-up',
        ),
        Block(
          name: 'Plank 1×20–30 s',
          sets: 1,
          reps: '20–30 s',
          variant: 'plank',
        ),
      ],
    ),
  ],
  cooldown: <Block>[
    Block(
      name: 'Cool-down',
      duration: Duration(minutes: 2),
      variant: 'stretch',
    ),
  ],
);

const KitLoads _kit = KitLoads(db: ListRack(weights: <double>[8, 12, 16, 20]));

SessionRun _run(
  _Clock clock, {
  SessionPlan plan = _strength,
  KitLoads? kit = _kit,
  Map<String, LastDone> lastSets = const <String, LastDone>{},
  bool inPounds = false,
}) => SessionRun(
  playerSteps(plan),
  now: clock.call,
  kit: kit,
  lastSets: lastSets,
  inPounds: inPounds,
);

/// Started and through the warm-up, at the squat's first set, 123 s in.
SessionRun _atSquat(_Clock clock, {KitLoads? kit = _kit}) {
  final SessionRun run = _run(clock, kit: kit)..start();
  clock.to(123);
  run.tick();
  expect(run.index, 1);
  return run;
}

void main() {
  test('each step knows its place, its kind for bounds and its class', () {
    final List<PlayerStep> steps = playerSteps(_strength);
    expect(steps.length, 13);
    expect(steps[0].place, StepPlace.warmup);
    expect(steps[0].boundsKind, StepKind.warmup);
    // A warm-up of mobility moves is not cardio: no low end to its range.
    expect(steps[0].cardio, isFalse);
    expect(steps[1].boundsKind, StepKind.strength);
    expect(steps[2].boundsKind, StepKind.strength);
    expect(steps[11].boundsKind, StepKind.strength);
    expect(steps[12].place, StepPlace.cooldown);
    expect(steps[12].boundsKind, StepKind.cooldown);
    expect(steps[12].cardio, isFalse);
    expect(
      <int>[for (final PlayerStep s in steps) s.specStep],
      <int>[
        0, 1, 1, 1, 1, 1, 1, 2, 2, 2, 2, 3, 4, //
      ],
    );

    final List<PlayerStep> intervals = playerSteps(
      const SessionPlan(
        key: 'c-int',
        kind: SessionKind.intervals,
        title: 'Intervals',
        minutes: 10,
        warmup: <Block>[
          Block(
            name: 'Warm-up',
            duration: Duration(minutes: 1),
            variant: 'run',
          ),
        ],
        groups: <BlockGroup>[
          BlockGroup(
            iterations: 2,
            blocks: <Block>[
              Block(
                name: 'Hard',
                duration: Duration(minutes: 1),
                variant: 'run',
              ),
              Block(
                name: 'Easy',
                duration: Duration(minutes: 1),
                variant: 'run',
              ),
            ],
          ),
          BlockGroup(
            blocks: <Block>[
              Block(
                name: 'Hard',
                duration: Duration(minutes: 1),
                variant: 'run',
              ),
            ],
          ),
        ],
      ),
    );
    expect(
      <StepKind>[for (final PlayerStep s in intervals) s.boundsKind],
      <StepKind>[
        StepKind.warmup,
        StepKind.intervalWork,
        StepKind.recovery,
        StepKind.intervalWork,
        StepKind.recovery,
        StepKind.intervalWork,
      ],
    );
    expect(intervals.every((PlayerStep s) => s.cardio), isTrue);
  });

  group('the moves of a timed step', () {
    test('follow the clock inside it, and are never steps of their own', () {
      final _Clock clock = _Clock();
      final SessionRun run = _run(clock);
      expect(run.move!.index, 0);
      expect(run.move!.endsAt, isNull);

      run.start();
      // The lead-in: the first move, its time not yet running.
      MoveNow move = run.move!;
      expect((move.index, move.count), (0, 3));
      expect(move.move.name, 'Arm circles');
      expect(move.next!.name, 'Leg swings');
      expect(move.left, const Duration(seconds: 40));
      expect(move.endsAt, clock.at(43));

      clock.to(42);
      run.tick();
      move = run.move!;
      expect(move.index, 0);
      expect(move.left, const Duration(seconds: 1));
      expect(move.endsAt, clock.at(43));

      clock.to(43);
      run.tick();
      move = run.move!;
      expect(move.index, 1);
      expect(move.length, const Duration(seconds: 60));
      expect(move.left, const Duration(seconds: 60));
      expect(move.next!.name, 'Hip circles');
      expect(move.endsAt, clock.at(103));

      // Paused part-way: the time left holds and there is no end time.
      clock.to(73);
      run.pause();
      clock.to(200);
      move = run.move!;
      expect(move.index, 1);
      expect(move.left, const Duration(seconds: 30));
      expect(move.endsAt, isNull);
      run.resume();
      expect(run.move!.endsAt, clock.at(230));

      clock.to(231);
      run.tick();
      move = run.move!;
      expect(move.index, 2);
      expect(move.next, isNull);
      expect(move.endsAt, run.endsAt);
      // Still the one step.
      expect(run.index, 0);

      clock.to(250);
      run.tick();
      expect(run.index, 1);
      expect(run.move, isNull);
    });

    test('the last runs to the step’s end whatever the moves add up to', () {
      final _Clock clock = _Clock();
      final SessionRun run = SessionRun(
        playerSteps(
          const SessionPlan(
            key: 'c-mob',
            kind: SessionKind.walk,
            title: 'Mobility',
            minutes: 1,
            groups: <BlockGroup>[
              BlockGroup(
                blocks: <Block>[
                  Block(
                    name: 'Mobility',
                    duration: Duration(seconds: 60),
                    variant: 'mobility',
                    moves: <BlockMove>[
                      BlockMove(
                        variant: 'a',
                        name: 'A',
                        duration: Duration(seconds: 20),
                      ),
                      BlockMove(
                        variant: 'b',
                        name: 'B',
                        duration: Duration(seconds: 20),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
        now: clock.call,
      )..start();
      clock.to(23);
      run.tick();
      expect(run.move!.index, 1);
      expect(run.move!.length, const Duration(seconds: 40));
      clock.to(62);
      run.tick();
      expect(run.move!.index, 1);
      expect(run.move!.left, const Duration(seconds: 1));
    });
  });

  test('the timeline marks each step and rest as it begins, on the wall', () {
    final _Clock clock = _Clock();
    final SessionRun run = _run(clock);
    expect(run.timeline, isEmpty);
    expect(run.startedAt, isNull);
    run.start();
    expect(run.startedAt, clock.t0);
    clock.to(123);
    run.tick();
    clock.to(150);
    run.confirm();
    // The rest ended at 210 while nobody looked.
    clock.to(220);
    run
      ..tick()
      ..pause();
    clock.to(250);
    run.resume();
    clock.to(260);
    run.confirm();
    expect(StepMark.toStored(run.timeline), <int>[
      0, 0, //
      1, 123,
      101, 150,
      1, 210,
      // Seconds since Start with the pause in them, as a heart-rate graph
      // has it; the time trained leaves it out.
      101, 260,
    ]);
    expect(run.elapsed, const Duration(seconds: 230));
  });

  test('a timeline too long for a log drops its rests', () {
    final _Clock clock = _Clock();
    final SessionRun run = SessionRun(
      playerSteps(
        SessionPlan(
          key: 'c-long',
          kind: SessionKind.strength,
          title: 'Long',
          minutes: 60,
          groups: <BlockGroup>[
            BlockGroup(
              blocks: <Block>[
                for (int i = 0; i < 8; i++)
                  Block(
                    name: 'Lift $i 6×5',
                    sets: 6,
                    reps: '5',
                    restSeconds: 30,
                    variant: 'v$i',
                  ),
              ],
            ),
          ],
        ),
      ),
      now: clock.call,
    )..start();
    int s = 0;
    while (!run.finished) {
      clock.to(s += 40);
      run
        ..tick()
        ..confirm();
    }
    // 48 sets and 47 rests began.
    final List<StepMark> marks = run.timeline;
    expect(marks.length, 8);
    expect(marks.any((StepMark m) => m.rest), isFalse);
    expect(
      <int>[for (final StepMark m in marks) m.step],
      <int>[
        0, 1, 2, 3, 4, 5, 6, 7, //
      ],
    );
    // The log keeps the first 24; a coach asked mid-session is sent the
    // last 24 of them all.
    expect(run.sets.length, 48);
    expect(run.results.length, maxSetResults);
  });

  group('a set', () {
    test('starts at the step’s load and the bottom of its rep range', () {
      final _Clock clock = _Clock();
      final SessionRun run = _run(clock);
      expect(run.draft(1)!.reps, 8);
      expect(run.draft(1)!.kg, 16);
      expect(run.draft(1)!.step, 1);
      // No load to a push-up; nothing to fill in for a timed step or a rest.
      expect(run.draft(7)!.kg, isNull);
      expect(run.draft(7)!.reps, 6);
      expect(run.draft(0), isNull);
      expect(run.draft(2), isNull);
      expect(run.draft(11), isNull);
    });

    test('else at last time’s, the load moved to one the kit makes', () {
      const SessionPlan plan = SessionPlan(
        key: 'c-row',
        kind: SessionKind.strength,
        title: 'Row',
        minutes: 5,
        groups: <BlockGroup>[
          BlockGroup(
            blocks: <Block>[
              Block(
                name: 'One-arm row 2×8–12',
                sets: 2,
                reps: '8–12',
                restSeconds: 60,
                variant: 'one-arm-row',
                load: LoadKind.db,
              ),
            ],
          ),
        ],
      );
      final _Clock clock = _Clock();
      const Map<String, LastDone> last = <String, LastDone>{
        'one-arm-row': (reps: 11, kg: 14.5),
      };
      final SessionRun run = _run(clock, plan: plan, lastSets: last);
      expect(run.draft(0)!.reps, 11);
      expect(run.draft(0)!.kg, 16);
      // With no list of loads, as it was logged.
      expect(
        _run(clock, plan: plan, lastSets: last, kit: null).draft(0)!.kg,
        14.5,
      );
      // Nothing known: no load until one is given.
      expect(_run(clock, plan: plan).draft(0)!.kg, isNull);
    });

    test('steps its load through the kit’s, else by 2.5 kg or 5 lb', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock);
      expect(run.loadsOf(_squat), <double>[8, 12, 16, 20]);
      expect(run.loadAfter(1, up: true), 20);
      run.bumpLoad(1, up: true);
      expect(run.draft(1)!.kg, 20);
      // The heaviest there is.
      run.bumpLoad(1, up: true);
      expect(run.draft(1)!.kg, 20);
      for (int i = 0; i < 3; i++) {
        run.bumpLoad(1, up: false);
      }
      expect(run.draft(1)!.kg, 8);
      // Under the lightest is no load at all, and up from there the lightest.
      run.bumpLoad(1, up: false);
      expect(run.draft(1)!.kg, isNull);
      run.bumpLoad(1, up: true);
      expect(run.draft(1)!.kg, 8);
      // A push-up takes none.
      run.bumpLoad(7, up: true);
      expect(run.draft(7)!.kg, isNull);

      final SessionRun free = _atSquat(_Clock(), kit: null)
        ..bumpLoad(1, up: true);
      expect(free.draft(1)!.kg, 18.5);
      free
        ..bumpLoad(1, up: false)
        ..bumpLoad(1, up: false);
      expect(free.draft(1)!.kg, 13.5);

      final _Clock c = _Clock();
      final SessionRun pounds = _run(c, kit: null, inPounds: true)
        ..fill(1, kg: 20 * kgPerPound)
        ..bumpLoad(1, up: true);
      expect(pounds.draft(1)!.kg, closeTo(25 * kgPerPound, 1e-9));
    });

    test('is kept as confirmed, and the next starts where it ended', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock)
        ..bumpReps(1, 2)
        ..bumpLoad(1, up: true);
      expect(run.isConfirmed(1), isFalse);
      expect(run.lastSet, isNull);
      clock.to(150);
      final SetLog set = run.confirm()!;
      expect((set.step, set.reps, set.kg), (1, 10, 20));
      expect(run.index, 2);
      expect(run.isConfirmed(1), isTrue);
      expect(run.lastSet, 1);
      expect(run.results.length, 1);
      // Set 2 starts at set 1's numbers.
      expect((run.draft(3)!.reps, run.draft(3)!.kg), (10, 20));
      // Nothing to confirm in a rest, or while paused at a set.
      expect(run.confirm(), isNull);
      expect(run.index, 2);
      clock.to(215);
      run
        ..tick()
        ..pause();
      expect(run.confirm(), isNull);
      expect(run.index, 3);
    });

    test('can be corrected or struck after it was confirmed', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock)..fill(1, reps: 61);
      clock.to(150);
      run.confirm();
      expect(run.results.single.reps, 61);

      // "Wrong number? Fix it": still confirmed, with the right number.
      run.fill(1, reps: 11);
      expect(run.isConfirmed(1), isTrue);
      expect(run.results.single.reps, 11);
      run.bumpLoad(1, up: false);
      expect(run.results.single.kg, 12);

      // "I didn't do this set": out of the results, and not where the next
      // set starts from.
      run.strike(1);
      expect(run.results, isEmpty);
      expect(run.doneSets.single.struck, isTrue);
      expect((run.draft(3)!.reps, run.draft(3)!.kg), (8, 16));
      run.restore(1);
      expect(run.results.single.reps, 11);
      // A set not yet confirmed cannot be struck.
      run.strike(3);
      expect(run.doneSets.length, 1);
    });

    test('a hold is kept by its time, part of it when left early', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock);
      while (run.index < 11) {
        run.next();
      }
      expect(run.results, isEmpty);
      // The plank: a 3 s lead-in, then 30 s.
      final DateTime entered = clock.t;
      clock.t = entered.add(const Duration(seconds: 2));
      run.tick();
      clock.t = entered.add(const Duration(seconds: 15));
      run
        ..tick()
        ..next();
      expect(run.index, 12);
      final SetLog hold = run.results.single;
      expect((hold.step, hold.seconds, hold.reps), (3, 12, null));

      // Back to it: timed afresh, and through to its end.
      run.previous();
      expect(run.index, 11);
      expect(run.results, isEmpty);
      clock.t = clock.t.add(const Duration(seconds: 33));
      run.tick();
      expect(run.index, 12);
      expect(run.results.single.seconds, 30);
    });
  });

  group('pausing', () {
    test('twice is once, and so is resuming', () {
      final _Clock clock = _Clock();
      final SessionRun run = _run(clock)..start();
      clock.to(13);
      run
        ..tick()
        ..pause();
      clock.to(20);
      // The Watch says it again as a change of state.
      run.pause();
      expect(run.paused, isTrue);
      expect(run.remaining, const Duration(seconds: 110));
      clock.to(43);
      run
        ..resume()
        ..resume();
      expect(run.paused, isFalse);
      expect(run.endsAt, clock.at(153));
      expect(run.elapsed, const Duration(seconds: 13));
    });

    test('a hold for a broken bound is lifted only by its release', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock)..hold();
      expect((run.paused, run.held), (true, true));
      clock.to(140);
      run
        ..resume()
        ..next()
        ..previous();
      expect((run.paused, run.held, run.index), (true, true, 1));
      expect(run.confirm(), isNull);
      run.release();
      expect((run.paused, run.held), (false, false));
      // Not a hold: nothing to release.
      run
        ..pause()
        ..release();
      expect(run.paused, isTrue);
    });
  });

  group('the verdicts', () {
    test('skip: the rest of this exercise goes, in every round', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock);
      clock.to(150);
      run.confirm();
      clock.to(160);
      // In the rest after set 1, held by a breach.
      run
        ..hold()
        ..skipExercise();
      expect(run.held, isFalse);
      expect(run.paused, isFalse);
      expect(stepName(run.step.block), 'Push-up');
      expect((run.step.set, run.index), (1, 3));
      expect(
        run.steps
            .where((PlayerStep s) => s.block.variant == 'goblet-squat-db')
            .length,
        2,
      );
      // The set done stays done.
      expect(run.results.single.step, 1);
      expect(run.outcome, SessionOutcome.partial);

      final _Clock c = _Clock();
      final SessionRun rounds = SessionRun(
        playerSteps(
          const SessionPlan(
            key: 'c-circuit',
            kind: SessionKind.strength,
            title: 'Circuit',
            minutes: 10,
            groups: <BlockGroup>[
              BlockGroup(
                iterations: 3,
                blocks: <Block>[
                  Block(
                    name: 'Squat 1×10',
                    sets: 1,
                    reps: '10',
                    variant: 'squat',
                  ),
                  Block(
                    name: 'Push-up 1×10',
                    sets: 1,
                    reps: '10',
                    variant: 'push-up',
                  ),
                ],
              ),
            ],
          ),
        ),
        now: c.call,
      )..start();
      rounds.confirm();
      expect(rounds.step.block.variant, 'push-up');
      rounds.skipExercise();
      expect(
        <String?>[for (final PlayerStep s in rounds.steps) s.block.variant],
        <String?>['squat', 'push-up', 'squat', 'squat'],
      );
      expect((rounds.index, rounds.step.round), (2, 2));
      // Skipping the last thing left ends the session.
      rounds
        ..confirm()
        ..skipExercise();
      expect(rounds.finished, isTrue);
      expect(rounds.endedEarly, isFalse);
    });

    test('cooldown: straight there, and the session reads as cut short', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock);
      clock.to(150);
      run.confirm();
      expect((run.cooldownAhead, run.inCooldown), (true, false));
      run
        ..hold()
        ..toCooldown();
      expect((run.held, run.paused), (false, false));
      expect(run.step.place, StepPlace.cooldown);
      expect(run.phase, PlayerPhase.leadIn);
      expect(run.steps.length, run.index + 1);
      expect((run.cooldownAhead, run.inCooldown), (false, true));
      expect(run.results.length, 1);
      expect(run.timeline.last.step, 4);

      // Asked again in the cool-down: it carries on.
      run
        ..hold()
        ..toCooldown();
      expect(run.step.place, StepPlace.cooldown);
      expect((run.held, run.finished), (false, false));
      clock.t = clock.t.add(const Duration(seconds: 130));
      run.tick();
      expect(run.finished, isTrue);
      expect(run.endedEarly, isFalse);
      expect(run.outcome, SessionOutcome.partial);
    });

    test('cooldown with none to go to ends the session', () {
      final _Clock clock = _Clock();
      final SessionRun run = SessionRun(
        playerSteps(
          const SessionPlan(
            key: 'c-bare',
            kind: SessionKind.strength,
            title: 'Bare',
            minutes: 5,
            groups: <BlockGroup>[
              BlockGroup(blocks: <Block>[_squat]),
            ],
          ),
        ),
        now: clock.call,
      )..start();
      run
        ..hold()
        ..toCooldown();
      expect((run.finished, run.endedEarly), (true, true));
    });

    test('end: ended early, and nothing starts it again', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock);
      clock.to(150);
      run.confirm();
      clock.to(170);
      run
        ..hold()
        ..endEarly();
      expect((run.finished, run.endedEarly, run.held), (true, true, false));
      expect(run.outcome, SessionOutcome.partial);
      expect(run.elapsed, const Duration(seconds: 170));
      run
        ..resume()
        ..release()
        ..start()
        ..next()
        ..previous()
        ..tick();
      expect(run.confirm(), isNull);
      expect(run.finished, isTrue);
      expect(run.index, 2);
      expect(run.results.length, 1);
    });

    test('a session run to its end is done', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock);
      expect(run.outcome, SessionOutcome.partial);
      while (!run.finished) {
        run.next();
      }
      expect(run.outcome, SessionOutcome.done);
      expect(run.endedEarly, isFalse);
    });

    test('a change of plan drops what was filled in ahead and swapped', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock);
      clock.to(150);
      run
        ..confirm()
        ..fill(3, reps: 9)
        ..fill(7, reps: 14);
      final SessionPlan swapped = SessionPlan(
        key: _strength.key,
        kind: _strength.kind,
        title: _strength.title,
        minutes: _strength.minutes,
        warmup: _strength.warmup,
        groups: <BlockGroup>[
          BlockGroup(
            blocks: <Block>[
              const Block(
                name: 'Split squat 3×8–12',
                sets: 3,
                reps: '8–12',
                restSeconds: 60,
                variant: 'split-squat',
              ),
              ..._strength.groups.single.blocks.skip(1),
            ],
          ),
        ],
        cooldown: _strength.cooldown,
      );
      run.revise(playerSteps(swapped));
      // The squat's set would read as the split squat's.
      expect(run.results, isEmpty);
      expect(run.draft(3)!.reps, 8);
      expect(run.draft(7)!.reps, 6);
      expect(run.step.kind, PlayerStepKind.rest);
    });
  });

  group('what the Watch shows', () {
    test('a step of moves is cued move by move, by its end on the wall', () {
      final _Clock clock = _Clock();
      final SessionRun run = _run(clock);
      expect(liveCue(run), isNull);
      run.start();
      final LiveCue lead = liveCue(run)!;
      expect(lead.title, 'Arm circles');
      expect(lead.label, 'Warm-up · 1 of 3');
      expect(lead.endsAt, clock.at(43));
      expect(lead.totalSeconds, 40);
      expect(lead.next, 'Leg swings');
      expect(lead.paused, isFalse);
      // The lead-in ending changes nothing the Watch draws.
      clock.to(3);
      run.tick();
      expect(sameLiveCue(lead, liveCue(run)), isTrue);
      clock.to(43);
      run.tick();
      final LiveCue second = liveCue(run)!;
      expect(sameLiveCue(lead, second), isFalse);
      expect(second.title, 'Leg swings');
      expect(second.endsAt, clock.at(103));

      clock.to(53);
      run.pause();
      final LiveCue paused = liveCue(run)!;
      expect(paused.paused, isTrue);
      expect(paused.endsAt, isNull);
      expect(paused.secondsLeft, 50);
    });

    test('a set, its rest, a plain timed step and the end', () {
      final _Clock clock = _Clock();
      final SessionRun run = _atSquat(clock);
      final LiveCue set = liveCue(
        run,
        bounds: const LiveBounds(kind: StepKind.strength, hr: Range(high: 150)),
      )!;
      expect(set.title, 'Goblet squat');
      expect(set.label, '8–12 reps · 16 kg');
      expect((set.set, set.sets), (1, 3));
      expect((set.bpmLow, set.bpmHigh), (null, 150));
      expect(set.endsAt, isNull);
      expect(set.next, 'Rest');
      expect(liveCue(run, inPounds: true)!.label, '8–12 reps · 35.5 lb');

      clock.to(150);
      run.confirm();
      final LiveCue rest = liveCue(run)!;
      expect(rest.title, 'Rest');
      expect(rest.label, 'Goblet squat, set 2 of 3');
      expect(rest.endsAt, clock.at(210));
      expect(rest.totalSeconds, 60);
      expect(rest.next, 'Goblet squat');
      run.addRest();
      expect(sameLiveCue(rest, liveCue(run)), isFalse);
      expect(liveCue(run)!.endsAt, clock.at(225));

      run.toCooldown();
      final LiveCue cool = liveCue(
        run,
        bounds: const LiveBounds(kind: StepKind.cooldown, hr: Range(high: 117)),
      )!;
      expect(cool.title, 'Cool-down');
      expect(cool.label, isNull);
      // From the lead-in on, the step's own end.
      expect(cool.endsAt, clock.at(150 + 3 + 120));
      expect(cool.totalSeconds, 120);
      expect(cool.bpmHigh, 117);
      expect(cool.next, isNull);

      run.endEarly();
      expect(liveCue(run)!.title, 'Ended early');
      final SessionRun whole = _atSquat(_Clock());
      while (!whole.finished) {
        whole.next();
      }
      expect(liveCue(whole)!.title, 'Session done');
    });

    test('loads and reps in words', () {
      expect(loadWords(16), '16 kg');
      expect(loadWords(12.5), '12.5 kg');
      expect(loadWords(35 * kgPerPound, pounds: true), '35 lb');
      expect(repsWords('8–12'), '8–12 reps');
      expect(repsWords('10 each side'), '10 reps each side');
      expect(repsWords('AMRAP'), 'As many as you can');
      expect(repsWords(null), '');
    });
  });

  group('the last step running on', () {
    // Player steps: 0 the warm-up (60 s), 1 the walk (120 s), 2 the
    // cool-down (60 s), each after a 3 s lead-in.
    const SessionPlan walk = SessionPlan(
      key: 'c-walk',
      kind: SessionKind.walk,
      title: 'Walk',
      minutes: 4,
      warmup: <Block>[Block(name: 'Warm-up', duration: Duration(minutes: 1))],
      groups: <BlockGroup>[
        BlockGroup(
          blocks: <Block>[Block(name: 'Walk', duration: Duration(minutes: 2))],
        ),
      ],
      cooldown: <Block>[
        Block(name: 'Cool-down', duration: Duration(minutes: 1)),
      ],
    );
    // The cool-down's planned end.
    const int end = 3 + 60 + 3 + 120 + 3 + 60;

    SessionRun walking(_Clock clock, {bool runsOn = true}) =>
        SessionRun(playerSteps(walk), now: clock.call, runsOn: runsOn)..start();

    test('goes past its planned time until it is finished, as done', () {
      final _Clock clock = _Clock();
      final SessionRun run = walking(clock);
      clock.to(end + 600);
      run.tick();
      expect((run.over, run.finished, run.index), (true, false, 2));
      expect(run.overBy, const Duration(minutes: 10));
      expect(run.remaining, isNull);
      expect(run.stepDone, 1);
      run.next();
      expect(run.finished, isTrue);
      expect(run.outcome, SessionOutcome.done);
      expect(run.elapsed, const Duration(seconds: end + 600));
    });

    test('without it the clock ends the session at its planned time', () {
      final _Clock clock = _Clock();
      final SessionRun run = walking(clock, runsOn: false);
      clock.to(end + 600);
      run.tick();
      expect(run.finished, isTrue);
      expect(run.elapsed, const Duration(seconds: end));
    });

    test('an End or a Done from the Watch over time is done, '
        'even before the clock caught up', () {
      final _Clock clock = _Clock();
      final SessionRun ended = walking(clock);
      clock.to(end + 300);
      ended.endEarly();
      expect((ended.finished, ended.endedEarly), (true, false));
      expect(ended.outcome, SessionOutcome.done);
      expect(ended.elapsed, const Duration(seconds: end + 300));

      final _Clock later = _Clock();
      final SessionRun done = walking(later);
      later.to(end + 420);
      done.done();
      expect(done.outcome, SessionOutcome.done);
      expect(done.elapsed, const Duration(seconds: end + 420));
    });

    test('a pause over time is not counted as over time', () {
      final _Clock clock = _Clock();
      final SessionRun run = walking(clock);
      clock.to(end + 60);
      run
        ..tick()
        ..pause();
      clock.to(end + 260);
      run.resume();
      clock.to(end + 290);
      expect(run.overBy, const Duration(seconds: 90));
      expect(run.overSince, clock.at(end + 200));
    });

    test('says so outside the app before its end, and counts up after', () {
      final _Clock clock = _Clock();
      final SessionRun run = walking(clock);
      clock.to(end - 30);
      run.tick();
      final SessionCue before = sessionCue(run, 'Walk')!;
      expect(before.runsOn, isTrue);
      expect(before.ends, clock.at(end));
      expect(before.over, overTimeLine);
      final StepAlert last = stepAlerts(run, 'Walk').last;
      expect(last.at, clock.at(end));
      expect(last.title, isNot('Session done'));

      clock.to(end + 45);
      run.tick();
      final SessionCue after = sessionCue(run, 'Walk')!;
      expect((after.runsOn, after.done), (true, false));
      expect(after.ends, clock.at(end));
      expect(stepAlerts(run, 'Walk'), isEmpty);
      final LiveCue watch = liveCue(run)!;
      expect(watch.label, 'Over time');
      expect((watch.endsAt, watch.secondsLeft), (null, null));
    });
  });
}
