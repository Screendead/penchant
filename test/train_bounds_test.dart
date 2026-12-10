import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/bounds_watch.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/model.dart';

class _Clock {
  DateTime t = DateTime(2026, 12, 8, 18);
  DateTime call() => t;
  void by(int seconds) => t = t.add(Duration(seconds: seconds));
}

const Block _timed = Block(name: 'Easy pace', duration: Duration(minutes: 10));

LiveBounds _hr(StepKind kind, {num? low = 100, num? high = 140}) => LiveBounds(
  kind: kind,
  hr: Range(low: low, high: high),
);

/// A reading of [bpm] every [every] seconds for [seconds]; the first breach
/// and when it came, in seconds since [from].
({Breach breach, int at})? _feed(
  BoundsWatch watch,
  _Clock clock,
  int bpm,
  int seconds, {
  int every = 5,
  DateTime? from,
}) {
  final DateTime start = from ?? clock.t;
  for (int s = every; s <= seconds; s += every) {
    clock.by(every);
    final Breach? b = watch.reading(bpm, clock.t);
    if (b != null) return (breach: b, at: clock.t.difference(start).inSeconds);
  }
  return null;
}

void main() {
  group('the default bounds', () {
    test('each kind has its row of the evidence table', () {
      expect(
        <StepKind, (int?, int?, int)>{
          for (final StepKind k in StepKind.values)
            k: (k.low, k.high, k.windowSec),
        },
        <StepKind, (int?, int?, int)>{
          StepKind.warmup: (50, 70, 90),
          StepKind.easy: (57, 70, 90),
          StepKind.steady: (64, 76, 60),
          StepKind.tempo: (77, 87, 60),
          StepKind.intervalWork: (80, 95, 20),
          StepKind.recovery: (null, 70, 30),
          StepKind.strength: (null, null, 60),
          StepKind.cooldown: (null, 65, 120),
        },
      );
      expect(boundQuiet, const Duration(seconds: 30));
      expect(boundQuietWorkHigh, const Duration(seconds: 60));
      expect(stopWindow, const Duration(seconds: 20));
      expect(defaultHrStopPct, 105);
      expect(pregnantHrStopPct, 90);
    });

    test('a step is the kind its session, place and target make it', () {
      StepKind kind(
        SessionKind session, {
        StepPlace place = StepPlace.main,
        Target target = const Target.none(),
        bool first = true,
        Block? block,
      }) => stepKind(
        session: session,
        place: place,
        first: first,
        block:
            block ??
            Block(
              name: 'Step',
              duration: const Duration(minutes: 5),
              target: target,
            ),
      );

      expect(kind(SessionKind.easy, place: StepPlace.warmup), StepKind.warmup);
      expect(
        kind(SessionKind.intervals, place: StepPlace.cooldown),
        StepKind.cooldown,
      );
      expect(kind(SessionKind.walk), StepKind.easy);
      expect(
        kind(
          SessionKind.easy,
          target: const Target(TargetType.hrPctMax, 0.6, 0.7),
        ),
        StepKind.easy,
      );
      expect(
        kind(SessionKind.walk, target: const Target(TargetType.rpe, 12, 14)),
        StepKind.steady,
      );
      expect(
        kind(
          SessionKind.easy,
          target: const Target(TargetType.hrPctMax, 0.64, 0.76),
        ),
        StepKind.steady,
      );
      expect(
        kind(
          SessionKind.easy,
          target: const Target(TargetType.hrPctMax, 0.77, 0.87),
        ),
        StepKind.tempo,
      );
      expect(
        kind(
          SessionKind.intervals,
          target: const Target(TargetType.hrPctMax, 0.8, 0.88),
          first: false,
        ),
        StepKind.intervalWork,
      );
      expect(
        kind(
          SessionKind.intervals,
          target: const Target(TargetType.hrPctMax, 0.65, 0.75),
        ),
        StepKind.recovery,
      );
      expect(kind(SessionKind.intervals), StepKind.intervalWork);
      expect(kind(SessionKind.intervals, first: false), StepKind.recovery);
      // A set or a hold is strength wherever it sits.
      expect(
        kind(
          SessionKind.intervals,
          place: StepPlace.warmup,
          block: const Block(name: 'Squat', sets: 2, reps: '8–12'),
        ),
        StepKind.strength,
      );
    });

    test('heart rate: the own target, else the row, less for a stretch', () {
      expect(
        defaultBounds(_timed, StepKind.easy)!.hr,
        const Range(low: 57, high: 70),
      );
      expect(
        defaultBounds(_timed, StepKind.recovery)!.hr,
        const Range(high: 70),
      );
      expect(
        defaultBounds(
          const Block(
            name: 'Hard pace',
            duration: Duration(minutes: 4),
            target: Target(TargetType.hrPctMax, 0.9, 0.95),
          ),
          StepKind.intervalWork,
        )!.hr,
        const Range(low: 90, high: 95),
      );
      // Nobody is told to get their heart rate up while stretching.
      expect(defaultBounds(_timed, StepKind.easy, cardio: false), isNull);
      expect(
        defaultBounds(_timed, StepKind.warmup, cardio: false)!.hr,
        const Range(high: 70),
      );
      expect(
        defaultBounds(_timed, StepKind.cooldown, cardio: false)!.hr,
        const Range(high: 65),
      );
    });

    test('strength: reps 2 either side of the range, load within 10 %', () {
      final StepBounds b = defaultBounds(
        const Block(name: 'Squat', sets: 3, reps: '8–12', kg: 16),
        StepKind.strength,
      )!;
      expect(b.hr, isNull);
      expect(b.reps, const Range(low: 6, high: 14));
      expect(b.kg, const Range(low: 14.4, high: 17.6));
      expect(
        defaultBounds(
          const Block(name: 'Lunge', sets: 1, reps: '10 each side'),
          StepKind.strength,
        )!.reps,
        const Range(low: 8, high: 12),
      );
      expect(
        defaultBounds(
          const Block(name: 'Push-up', sets: 1, reps: '1'),
          StepKind.strength,
        )!.reps,
        const Range(low: 0, high: 3),
      );
      // As many as possible, and a hold, have no count to be outside.
      expect(
        defaultBounds(
          const Block(name: 'Push-up', sets: 1, reps: 'AMRAP'),
          StepKind.strength,
        ),
        isNull,
      );
      expect(
        defaultBounds(
          const Block(name: 'Plank', sets: 2, reps: '20–40 s'),
          StepKind.strength,
        ),
        isNull,
      );
    });

    test('pregnancy and a heart-rate medicine take the ranges away', () {
      const Block squat = Block(name: 'Squat', sets: 3, reps: '8–12');
      for (final (bool pregnant, bool hrMeds) in <(bool, bool)>[
        (true, false),
        (false, true),
      ]) {
        expect(
          defaultBounds(
            _timed,
            StepKind.easy,
            pregnant: pregnant,
            hrMeds: hrMeds,
          ),
          isNull,
        );
        expect(
          defaultBounds(
            squat,
            StepKind.strength,
            pregnant: pregnant,
            hrMeds: hrMeds,
          )!.reps,
          const Range(low: 6, high: 14),
        );
      }
      expect(hrStopPct(null), 105);
      expect(hrStopPct(null, pregnant: true), 90);
      expect(hrStopPct(null, hrMeds: true), isNull);
      expect(hrStopPct(null, pregnant: true, hrMeds: true), 90);
      // The coach's own stands whatever the answers.
      expect(hrStopPct(98, pregnant: true), 98);
      expect(hrStopPct(98, hrMeds: true), 98);
    });

    test('a session is held to them in beats per minute', () {
      expect(bpmOfPct(105, 186), 195);
      const SessionPlan plan = SessionPlan(
        key: 'k',
        kind: SessionKind.easy,
        title: 'Easy',
        minutes: 10,
      );
      expect(stopBpmOf(plan, 186), 195);
      expect(stopBpmOf(plan, 186, pregnant: true), 167);
      expect(stopBpmOf(plan, 186, hrMeds: true), isNull);
      expect(
        stopBpmOf(
          const SessionPlan(
            key: 'k',
            kind: SessionKind.easy,
            title: 'Easy',
            minutes: 10,
            hrStop: 100,
          ),
          186,
          hrMeds: true,
        ),
        186,
      );

      final LiveBounds easy = liveBounds(_timed, StepKind.easy, hrMax: 180);
      expect(easy.hr, const Range(low: 103, high: 126));
      expect(liveBounds(_timed, StepKind.easy, hrMax: null).hr, isNull);
      // The coach's bounds stand in place of the defaults.
      final LiveBounds coach = liveBounds(
        const Block(
          name: 'Squat',
          sets: 3,
          reps: '8–12',
          kg: 16,
          bounds: StepBounds(hr: Range(high: 80), kg: Range(low: 12, high: 20)),
        ),
        StepKind.strength,
        hrMax: 180,
        pregnant: true,
      );
      expect(coach.hr, const Range(high: 144));
      expect(coach.kg, const Range(low: 12, high: 20));
      expect(coach.reps, isNull);
    });

    test('the two intake answers are read as the intake reads them', () {
      final DateTime at = DateTime(2026, 12);
      IntakeState of(Map<String, IntakeAnswer> answers) =>
          IntakeState(answers: answers);
      expect(boundsAnswers(const IntakeState()), (
        pregnant: false,
        hrMeds: false,
      ));
      expect(
        boundsAnswers(
          of(<String, IntakeAnswer>{
            pregnancyId: IntakeAnswer(
              at: at,
              choices: const <String>[pregnantSecond],
            ),
            hrMedsId: IntakeAnswer(at: at, yes: true),
          }),
        ),
        (pregnant: true, hrMeds: true),
      );
      expect(
        boundsAnswers(
          of(<String, IntakeAnswer>{
            pregnancyId: IntakeAnswer(at: at, choices: const <String>[hadBaby]),
            hrMedsId: IntakeAnswer.skipped(at),
          }),
        ),
        (pregnant: false, hrMeds: false),
      );
      // Answered before saying Male: the question no longer applies.
      expect(
        boundsAnswers(
          of(<String, IntakeAnswer>{
            sexId: IntakeAnswer(at: at, choices: const <String>[sexMale]),
            pregnancyId: IntakeAnswer(
              at: at,
              choices: const <String>[pregnantFirst],
            ),
          }),
        ).pregnant,
        isFalse,
      );
    });
  });

  group('a heart-rate range', () {
    test('breaks after the kind’s window outside it, past the quiet', () {
      for (final StepKind kind in <StepKind>[
        StepKind.warmup,
        StepKind.easy,
        StepKind.steady,
        StepKind.tempo,
        StepKind.recovery,
        StepKind.strength,
        StepKind.cooldown,
      ]) {
        for (final (int bpm, BreachKind side) in <(int, BreachKind)>[
          (150, BreachKind.hrHigh),
          (90, BreachKind.hrLow),
        ]) {
          final _Clock clock = _Clock();
          final BoundsWatch watch = BoundsWatch(now: clock.call)
            ..enter(2, _hr(kind));
          final ({Breach breach, int at})? got = _feed(watch, clock, bpm, 600);
          expect(got, isNotNull, reason: '$kind $side');
          expect(got!.at, 30 + kind.windowSec, reason: '$kind $side');
          expect(got.breach.kind, side);
          expect(got.breach.step, 2);
          expect(got.breach.value, bpm);
          expect(got.breach.low, 100);
          expect(got.breach.high, 140);
          expect(got.breach.outside, kind.window);
          expect(got.breach.count, 1);
        }
      }
    });

    test('an interval’s work waits 60 s for its high end, 30 for its low', () {
      final _Clock high = _Clock();
      final BoundsWatch a = BoundsWatch(now: high.call)
        ..enter(1, _hr(StepKind.intervalWork));
      expect(_feed(a, high, 150, 300)!.at, 80);

      final _Clock low = _Clock();
      final BoundsWatch b = BoundsWatch(now: low.call)
        ..enter(1, _hr(StepKind.intervalWork));
      expect(_feed(b, low, 90, 300)!.at, 50);
    });

    test('one reading back inside, or on the other side, starts it over', () {
      final _Clock clock = _Clock();
      final DateTime from = clock.t;
      final BoundsWatch watch = BoundsWatch(now: clock.call)
        ..enter(0, _hr(StepKind.steady));
      expect(_feed(watch, clock, 150, 85), isNull);
      expect(watch.side, 1);
      expect(watch.outside, const Duration(seconds: 55));
      clock.by(5);
      expect(watch.reading(130, clock.t), isNull);
      expect(watch.side, 0);
      // 60 s more from the first reading outside again, at 95.
      expect(_feed(watch, clock, 150, 300, from: from)!.at, 155);

      final _Clock other = _Clock();
      final DateTime start = other.t;
      final BoundsWatch flip = BoundsWatch(now: other.call)
        ..enter(0, _hr(StepKind.steady, low: 125));
      expect(_feed(flip, other, 150, 85), isNull);
      final ({Breach breach, int at}) low = _feed(
        flip,
        other,
        122,
        300,
        from: start,
      )!;
      expect(low.breach.kind, BreachKind.hrLow);
      expect(low.at, 150);
    });

    test('a jump no heart makes is dropped, either way', () {
      // Inside, with one reading 45 above the last within 5 s: nothing
      // starts.
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)
        ..enter(0, _hr(StepKind.recovery));
      expect(_feed(watch, clock, 130, 40), isNull);
      clock.by(3);
      expect(watch.reading(175, clock.t), isNull);
      expect(watch.side, 0);

      // Outside, with one reading 35 below the last: the stretch holds, and
      // breaks when it would have.
      final _Clock held = _Clock();
      final DateTime from = held.t;
      final BoundsWatch steady = BoundsWatch(now: held.call)
        ..enter(0, _hr(StepKind.recovery));
      expect(_feed(steady, held, 150, 45), isNull);
      held.by(2);
      expect(steady.reading(115, held.t), isNull);
      expect(steady.side, 1);
      held.by(3);
      expect(steady.reading(150, held.t), isNull);
      expect(_feed(steady, held, 150, 60, from: from)!.at, 60);

      // A level that holds for longer than 5 s is believed.
      final _Clock slow = _Clock();
      final BoundsWatch real = BoundsWatch(now: slow.call)
        ..enter(0, _hr(StepKind.recovery));
      expect(_feed(real, slow, 130, 40), isNull);
      slow.by(6);
      expect(real.reading(175, slow.t), isNull);
      expect(real.side, 1);
    });

    test('needs three readings, none more than 20 s after the last', () {
      // Two readings 20 s apart span an interval's window, and are not
      // enough.
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)
        ..enter(0, _hr(StepKind.intervalWork));
      clock.by(40);
      expect(watch.reading(90, clock.t), isNull);
      clock.by(20);
      expect(watch.reading(90, clock.t), isNull);
      clock.by(5);
      expect(watch.reading(90, clock.t)?.kind, BreachKind.hrLow);

      // The Watch out of reach for 25 s: what came before does not count.
      final _Clock gap = _Clock();
      final DateTime from = gap.t;
      final BoundsWatch away = BoundsWatch(now: gap.call)
        ..enter(0, _hr(StepKind.steady));
      expect(_feed(away, gap, 150, 80), isNull);
      gap.by(25);
      expect(away.reading(150, gap.t), isNull);
      expect(away.outside, Duration.zero);
      expect(_feed(away, gap, 150, 300, from: from)!.at, 165);
    });

    test('a reading out of order is dropped', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)
        ..enter(0, _hr(StepKind.recovery));
      expect(_feed(watch, clock, 150, 50), isNull);
      // Inside, but stamped before the last one taken.
      expect(
        watch.reading(120, clock.t.subtract(const Duration(seconds: 2))),
        isNull,
      );
      expect(watch.side, 1);
    });

    test('breaks once for a step and side, whatever the round', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)
        ..enter(3, _hr(StepKind.recovery));
      expect(_feed(watch, clock, 150, 300)!.breach.count, 1);
      expect(_feed(watch, clock, 150, 300), isNull);
      // The other side of the same step still can.
      final ({Breach breach, int at}) low = _feed(watch, clock, 90, 300)!;
      expect(low.breach.kind, BreachKind.hrLow);
      expect(low.breach.count, 2);
      // The same step next round does not; another step does.
      watch.enter(3, _hr(StepKind.recovery), round: 2);
      expect(_feed(watch, clock, 150, 300), isNull);
      watch.enter(4, _hr(StepKind.recovery), round: 2);
      expect(_feed(watch, clock, 150, 300)!.breach.count, 3);
      expect(watch.count, 3);
    });

    test('is not judged in a lead-in, and the quiet seconds follow it', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)
        ..enter(0, _hr(StepKind.recovery), leadIn: true);
      expect(_feed(watch, clock, 150, 120), isNull);
      watch.began();
      expect(_feed(watch, clock, 150, 300)!.at, 60);
    });

    test('is not judged while paused, and the pause is not the step', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)
        ..enter(0, _hr(StepKind.recovery));
      expect(_feed(watch, clock, 150, 10), isNull);
      watch
        ..pause()
        ..pause();
      expect(watch.paused, isTrue);
      expect(_feed(watch, clock, 150, 300), isNull);
      watch.resume();
      // 20 of the 30 quiet seconds are still to come, then the window.
      expect(_feed(watch, clock, 150, 300)!.at, 50);
    });

    test('a strength exercise is one stretch across its sets and rests', () {
      final _Clock clock = _Clock();
      const LiveBounds bounds = LiveBounds(
        kind: StepKind.strength,
        hr: Range(high: 140),
      );
      final BoundsWatch watch = BoundsWatch(now: clock.call)..enter(5, bounds);
      final DateTime from = clock.t;
      expect(_feed(watch, clock, 150, 60), isNull);
      // On to the rest, then the next set: the same step.
      watch.enter(5, bounds);
      expect(_feed(watch, clock, 150, 300, from: from)!.at, 90);
    });

    test('a carry on moves the bound out to what was measured', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)
        ..enter(0, _hr(StepKind.recovery));
      final Breach high = _feed(watch, clock, 150, 300)!.breach;
      watch.loosen(high);
      expect(watch.bounds!.hr, const Range(low: 100, high: 150));
      // For that step only, for the rest of the session.
      watch.enter(1, _hr(StepKind.recovery));
      expect(watch.bounds!.hr, const Range(low: 100, high: 140));
      watch.enter(0, _hr(StepKind.recovery), round: 2);
      expect(watch.bounds!.hr, const Range(low: 100, high: 150));
    });

    test('the coach’s new range is the one judged from then on', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)
        ..enter(0, _hr(StepKind.recovery));
      expect(_feed(watch, clock, 150, 55), isNull);
      watch.rangeMoved(_hr(StepKind.recovery, high: 160));
      expect(_feed(watch, clock, 150, 300), isNull);
      // The quiet seconds were not started over: the window alone.
      expect(_feed(watch, clock, 170, 300)!.at, 35);
    });
  });

  group('the stop ceiling', () {
    test('breaks on 20 s at or over it, whatever the step', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call, stopBpm: 190);
      // No step entered, then one in its lead-in with no range.
      expect(_feed(watch, clock, 189, 60), isNull);
      watch.enter(4, const LiveBounds(kind: StepKind.strength), leadIn: true);
      final ({Breach breach, int at}) got = _feed(watch, clock, 190, 300)!;
      // The first reading at it is at 5 s; 20 s on from there.
      expect(got.at, 25);
      expect(got.breach.kind, BreachKind.hrStop);
      expect(got.breach.step, 4);
      expect(got.breach.value, 190);
      expect(got.breach.high, 190);
      expect(got.breach.low, isNull);
      expect(got.breach.outside, const Duration(seconds: 20));
    });

    test('needs three readings with no gap over 20 s', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call, stopBpm: 190);
      clock.by(5);
      expect(watch.reading(195, clock.t), isNull);
      clock.by(20);
      expect(watch.reading(195, clock.t), isNull);
      clock.by(21);
      // Over 20 s since the last: a new stretch.
      expect(watch.reading(195, clock.t), isNull);
      clock.by(10);
      expect(watch.reading(195, clock.t), isNull);
      clock.by(10);
      expect(watch.reading(195, clock.t)?.kind, BreachKind.hrStop);
    });

    test('fires again only once a reading is 10 under it', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call, stopBpm: 190);
      expect(_feed(watch, clock, 192, 60)!.breach.count, 1);
      expect(_feed(watch, clock, 192, 120), isNull);
      // Down to 181 and up again: not settled.
      expect(_feed(watch, clock, 181, 30), isNull);
      expect(_feed(watch, clock, 192, 120), isNull);
      expect(_feed(watch, clock, 180, 5), isNull);
      final ({Breach breach, int at}) again = _feed(watch, clock, 192, 120)!;
      expect(again.breach.kind, BreachKind.hrStop);
      expect(again.breach.count, 2);
    });

    test('the Watch’s stop and this one are one stop, never two', () {
      // The Watch says it first: this side's own check stays quiet.
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call, stopBpm: 190)
        ..enter(1, const LiveBounds(kind: StepKind.easy));
      expect(_feed(watch, clock, 192, 15), isNull);
      final Breach first = watch.watchStop(193, at: clock.t)!;
      expect(first.kind, BreachKind.hrStop);
      expect(first.value, 193);
      expect(first.high, 190);
      expect(first.step, 1);
      expect(_feed(watch, clock, 192, 120), isNull);
      expect(watch.watchStop(193, at: clock.t), isNull);
      expect(watch.count, 1);

      // This side says it first: the Watch's report of the same stop is
      // dropped, even arriving after the heart rate has settled.
      final _Clock mine = _Clock();
      final BoundsWatch own = BoundsWatch(now: mine.call, stopBpm: 190);
      expect(_feed(own, mine, 192, 60), isNotNull);
      final DateTime fired = mine.t;
      expect(own.watchStop(192, at: fired), isNull);
      expect(_feed(own, mine, 170, 10), isNull);
      expect(own.watchStop(192, at: fired), isNull);
      // A new one from the Watch, after that, counts.
      mine.by(30);
      expect(own.watchStop(194, at: mine.t)?.count, 2);
    });

    test('is not judged while paused', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call, stopBpm: 190)
        ..pause();
      expect(_feed(watch, clock, 195, 120), isNull);
      expect(watch.watchStop(195, at: clock.t), isNull);
      watch.resume();
      expect(_feed(watch, clock, 195, 120)!.at, 25);
    });

    test('a carry on never loosens it', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call, stopBpm: 190);
      final Breach stop = _feed(watch, clock, 195, 60)!.breach;
      watch.loosen(stop);
      expect(_feed(watch, clock, 170, 5), isNull);
      expect(_feed(watch, clock, 192, 60), isNotNull);
    });
  });

  group('a confirmed set', () {
    const LiveBounds squat = LiveBounds(
      kind: StepKind.strength,
      reps: Range(low: 6, high: 14),
      kg: Range(low: 14.4, high: 17.6),
    );

    test('breaks on a count or a load beyond its range, once each side', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)..enter(2, squat);
      expect(watch.setDone(reps: 6, kg: 14.5), isNull);
      expect(watch.setDone(reps: 14, kg: 17.5), isNull);
      expect(watch.setDone(reps: 10), isNull);

      final Breach low = watch.setDone(reps: 5, kg: 16)!;
      expect(low.kind, BreachKind.repsLow);
      expect(low.value, 5);
      expect((low.low, low.high), (6, 14));
      expect(low.outside, isNull);
      expect(watch.setDone(reps: 4, kg: 16), isNull);
      expect(watch.setDone(reps: 15, kg: 16)?.kind, BreachKind.repsHigh);

      final Breach heavy = watch.setDone(reps: 10, kg: 20)!;
      expect(heavy.kind, BreachKind.kgHigh);
      expect((heavy.low, heavy.high), (14.4, 17.6));
      expect(watch.setDone(reps: 10, kg: 12)?.kind, BreachKind.kgLow);
      expect(watch.count, 4);
    });

    test('the load is said before the count', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)..enter(2, squat);
      expect(watch.setDone(reps: 3, kg: 22)?.kind, BreachKind.kgHigh);
      // The load has had its say: the count now.
      expect(watch.setDone(reps: 3, kg: 22)?.kind, BreachKind.repsLow);
    });

    test('a wrong number taken back can break again, and is not counted', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)..enter(2, squat);
      final Breach typo = watch.setDone(reps: 10, kg: 61)!;
      expect(watch.count, 1);
      watch.retract(typo);
      expect(watch.count, 0);
      // Corrected to a load still outside, after the session moved on.
      watch.enter(3, const LiveBounds(kind: StepKind.strength));
      final Breach real = watch.setDoneAt(2, squat, reps: 10, kg: 20)!;
      expect(real.kind, BreachKind.kgHigh);
      expect(real.step, 2);
      expect(real.count, 1);
    });

    test('a carry on moves the load’s bound for the sets to come', () {
      final _Clock clock = _Clock();
      final BoundsWatch watch = BoundsWatch(now: clock.call)..enter(2, squat);
      watch.loosen(watch.setDone(reps: 10, kg: 20)!);
      expect(watch.bounds!.kg, const Range(low: 14.4, high: 20));
      expect(watch.bounds!.reps, const Range(low: 6, high: 14));
    });
  });
}
