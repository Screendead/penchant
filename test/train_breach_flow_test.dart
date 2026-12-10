import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/player/breach_flow.dart';

class _Clock {
  DateTime t = DateTime(2026, 12, 8, 18);
  DateTime call() => t;
  void by(int seconds) => t = t.add(Duration(seconds: seconds));
}

class _Doer implements BreachDoer {
  @override
  CoolNext coolNext = CoolNext.cooldown;
  final List<String> did = <String>[];

  @override
  void fix(Breach breach) => did.add('fix');

  @override
  void carryOn(Breach breach, {required bool loosen}) =>
      did.add(loosen ? 'carry on, loosened' : 'carry on');

  @override
  void skip(Breach breach) => did.add('skip');

  @override
  void cooldown(Breach breach) => did.add('cooldown');

  @override
  void end(Breach breach) => did.add('end');
}

const Breach _high = Breach(
  kind: BreachKind.hrHigh,
  step: 2,
  value: 168,
  low: 120,
  high: 140,
  count: 1,
  outside: Duration(seconds: 60),
);

const Breach _stop = Breach(
  kind: BreachKind.hrStop,
  step: 2,
  value: 193,
  high: 190,
  count: 1,
  outside: Duration(seconds: 20),
);

const Breach _heavy = Breach(
  kind: BreachKind.kgHigh,
  step: 1,
  value: 61,
  low: 14.4,
  high: 17.6,
  count: 1,
);

const Breach _few = Breach(
  kind: BreachKind.repsLow,
  step: 1,
  value: 3,
  low: 6,
  high: 14,
  count: 1,
);

/// One flow with everything it touches.
class _Case {
  _Case(
    Breach breach, {
    BreachBook? book,
    bool coach = true,
    bool heartShared = true,
    bool inPounds = false,
    bool fixable = true,
    _Clock? clock,
    _Doer? doer,
  }) : book = book ?? BreachBook(),
       clock = clock ?? _Clock(),
       doer = doer ?? _Doer() {
    flow = BreachFlow(
      breach: breach,
      book: this.book,
      doer: this.doer,
      now: this.clock.call,
      ask: coach
          ? (Breach b) {
              asked.add(b);
              return (answer = Completer<CoachAnswer?>()).future;
            }
          : null,
      heartShared: heartShared,
      inPounds: inPounds,
      stopBpm: 190,
      fixable: fixable,
      onChange: () => changes++,
    )..start();
  }

  final BreachBook book;
  final _Clock clock;
  final _Doer doer;
  final List<Breach> asked = <Breach>[];
  Completer<CoachAnswer?>? answer;
  int changes = 0;
  late final BreachFlow flow;

  BreachPanel get panel => flow.panel;

  Future<void> decide(
    BreachVerdict verdict, {
    int? restSec,
    bool edited = false,
    String? message = 'Take it down a notch.',
  }) async {
    answer!.complete((
      decide: Decide(verdict: verdict, why: 'Because.', restSec: restSec),
      message: message,
      edited: edited,
    ));
    await pumpEventQueue();
  }

  (BreachKind, BreachVerdict, BreachBy) get record {
    final BreachRecord r = book.records.single;
    return (r.kind, r.verdict, r.by);
  }
}

void main() {
  test('the panel carries the zone of a heart rate, and none for a set', () {
    BreachPanel panelOf(Breach breach, {int? hrMax}) => (BreachFlow(
      breach: breach,
      book: BreachBook(),
      doer: _Doer(),
      now: _Clock().call,
      hrMax: hrMax,
    )..start()).panel;
    // 168 of 185 is 91 %: zone 5; 3 reps has no zone.
    expect(panelOf(_high, hrMax: 185).zone, 5);
    expect(panelOf(_high, hrMax: 200).zone, 4);
    expect(panelOf(_high, hrMax: 185).hrMax, 185);
    expect(panelOf(_high).zone, isNull);
    expect(panelOf(_few, hrMax: 185).zone, isNull);
  });

  group('a load or a rep count', () {
    test('first offers a few seconds to say the number was wrong', () {
      final _Case c = _Case(_heavy);
      final BreachPanel panel = c.panel;
      expect(panel.stage, BreachStage.fixing);
      expect(panel.kind, BreachKind.kgHigh);
      expect(
        (panel.value, panel.low, panel.high, panel.unit),
        (61, 14.4, 17.6, 'kg'),
      );
      expect(panel.headline, 'Heavier than planned');
      expect(panel.valueWords, '61 kg');
      expect(panel.rangeWords, '14.4–17.6 kg');
      expect(panel.outside, isNull);
      expect((panel.left, panel.of), (breachFixWindow, breachFixWindow));
      expect(panel.button, BreachFlow.fixLabel);
      expect(panel.verdict, isNull);
      expect(c.flow.wristActs, isFalse);

      c.clock.by(3);
      expect(c.panel.left, const Duration(seconds: 5));
      c.flow.fix();
      expect(c.flow.over, isTrue);
      expect(c.doer.did, <String>['fix']);
      // Never a breach: nothing asked, nothing for the log.
      expect(c.asked, isEmpty);
      expect(c.book.asked, 0);
      expect(c.book.records, isEmpty);
      // The panel is closed: nothing more happens.
      c.flow
        ..act()
        ..end()
        ..keep();
      c.clock.by(60);
      expect(c.flow.tick(), isFalse);
      expect(c.doer.did, <String>['fix']);
    });

    test('goes on to the coach when the seconds run out, or at once', () {
      final _Case waited = _Case(_few);
      expect(waited.panel.unit, 'reps');
      expect(waited.panel.rangeWords, '6–14 reps');
      waited.clock.by(7);
      expect(waited.flow.tick(), isFalse);
      waited.clock.by(1);
      expect(waited.flow.tick(), isTrue);
      expect(waited.panel.stage, BreachStage.asking);
      expect(waited.asked.single, _few);

      final _Case kept = _Case(_few)..flow.keep();
      expect(kept.panel.stage, BreachStage.asking);
      expect(kept.panel.button, isNull);
      // Too late to call it a wrong number.
      kept.flow.fix();
      expect(kept.flow.over, isFalse);
      expect(kept.doer.did, isEmpty);

      // Its one button, while fixing, is the fix.
      final _Case tapped = _Case(_few)..flow.act();
      expect(tapped.doer.did, <String>['fix']);
    });

    test('corrected once already, it is not offered again', () {
      final _Case c = _Case(_heavy, fixable: false);
      expect(c.panel.stage, BreachStage.asking);
    });

    test('shows a load in the person’s unit', () {
      final _Case c = _Case(
        const Breach(
          kind: BreachKind.kgLow,
          step: 1,
          value: 10 * kgPerPound,
          low: 20 * kgPerPound,
          high: 30 * kgPerPound,
          count: 1,
        ),
        inPounds: true,
      );
      expect(
        (c.panel.value, c.panel.low, c.panel.high, c.panel.unit),
        (10, 20, 30, 'lb'),
      );
      expect(c.panel.valueWords, '10 lb');
    });
  });

  group('the coach’s verdict', () {
    test('is asked for at once on a heart rate, with 30 s to answer', () {
      final _Case c = _Case(_high);
      final BreachPanel panel = c.panel;
      expect(panel.stage, BreachStage.asking);
      expect(
        (panel.value, panel.low, panel.high, panel.unit),
        (168, 120, 140, 'bpm'),
      );
      expect(panel.headline, 'Heart rate above your range');
      expect(panel.rangeWords, '120–140 bpm');
      expect(panel.outside, const Duration(seconds: 60));
      expect(panel.stopBpm, 190);
      expect(
        (panel.left, panel.of),
        (const Duration(seconds: 30), const Duration(seconds: 30)),
      );
      expect(panel.button, isNull);
      expect(c.flow.asking, isTrue);
      expect(c.book.asked, 1);
      c.clock.by(12);
      expect(c.panel.left, const Duration(seconds: 18));
      // The one button does nothing while there is none.
      c.flow.act();
      expect(c.flow.over, isFalse);
    });

    test('carry on resumes with the bound moved out', () async {
      final _Case c = _Case(_high);
      await c.decide(BreachVerdict.carryOn);
      expect(c.changes, 1);
      final BreachPanel panel = c.panel;
      expect(panel.stage, BreachStage.verdict);
      expect(
        (panel.verdict, panel.by),
        (BreachVerdict.carryOn, BreachBy.coach),
      );
      expect(panel.verdictWords, 'Carry on');
      expect((panel.why, panel.message), ('Because.', 'Take it down a notch.'));
      expect(panel.noCoach, isNull);
      expect(panel.left, isNull);
      expect(panel.button, BreachFlow.carryOnLabel);
      expect(c.flow.wristActs, isTrue);
      expect(c.doer.did, isEmpty);
      c.flow.act();
      expect(c.doer.did, <String>['carry on, loosened']);
      expect(c.flow.over, isTrue);
      expect(c.record, (
        BreachKind.hrHigh,
        BreachVerdict.carryOn,
        BreachBy.coach,
      ));
      expect(c.book.records.single.value, 168);
      expect(c.book.records.single.step, 2);
    });

    test('rest counts down, then resumes; the button resumes early', () async {
      final _Case c = _Case(_high);
      await c.decide(BreachVerdict.rest, restSec: 90);
      BreachPanel panel = c.panel;
      expect(panel.stage, BreachStage.resting);
      expect(
        (panel.left, panel.of),
        (const Duration(seconds: 90), const Duration(seconds: 90)),
      );
      expect(panel.button, BreachFlow.resumeLabel);
      expect(c.flow.until, c.clock.t.add(const Duration(seconds: 90)));
      c.clock.by(89);
      expect(c.flow.tick(), isFalse);
      panel = c.panel;
      expect(panel.left, const Duration(seconds: 1));
      c.clock.by(1);
      expect(c.flow.tick(), isTrue);
      expect(c.flow.over, isTrue);
      // The range stands after a rest.
      expect(c.doer.did, <String>['carry on']);
      expect(c.record.$2, BreachVerdict.rest);

      final _Case early = _Case(_high);
      await early.decide(BreachVerdict.rest, restSec: 90);
      early.clock.by(20);
      early.flow.act();
      expect(early.doer.did, <String>['carry on']);
      expect(early.flow.over, isTrue);
    });

    test(
      'ease and push resume on the coach’s change, else as carry on',
      () async {
        for (final BreachVerdict verdict in <BreachVerdict>[
          BreachVerdict.ease,
          BreachVerdict.push,
        ]) {
          final _Case edited = _Case(_high);
          await edited.decide(verdict, edited: true);
          expect(edited.panel.edited, isTrue);
          expect(edited.panel.button, BreachFlow.carryOnLabel);
          edited.flow.act();
          expect(edited.doer.did, <String>['carry on']);

          final _Case bare = _Case(_high);
          await bare.decide(verdict);
          expect(bare.panel.edited, isFalse);
          bare.flow.act();
          expect(bare.doer.did, <String>['carry on, loosened']);
          expect(bare.record.$2, verdict);
        }
      },
    );

    test('skip skips the rest of the exercise', () async {
      final _Case c = _Case(_few, fixable: false);
      await c.decide(BreachVerdict.skip);
      expect(c.panel.button, BreachFlow.skipLabel);
      expect(c.panel.verdictWords, 'Skip this exercise');
      c.flow.act();
      expect(c.doer.did, <String>['skip']);
    });

    test('cooldown goes there, or says what that means from here', () async {
      final _Case c = _Case(_high);
      await c.decide(BreachVerdict.cooldown);
      expect(c.panel.button, BreachFlow.cooldownLabel);
      expect(c.panel.verdictWords, 'Go to the cool-down');
      c.doer.coolNext = CoolNext.carryOn;
      expect(c.panel.button, BreachFlow.carryOnLabel);
      expect(c.panel.verdictWords, 'Finish the cool-down');
      c.doer.coolNext = CoolNext.end;
      expect(c.panel.button, BreachFlow.endLabel);
      expect(c.panel.verdictWords, 'End the session');
      c.flow.act();
      // Where it leads is the run's to say.
      expect(c.doer.did, <String>['cooldown']);
    });

    test('end ends the session as it is decided', () async {
      final _Case c = _Case(_stop);
      expect(c.panel.rangeWords, 'limit 190 bpm');
      expect(c.panel.headline, 'Heart rate over your limit');
      await c.decide(BreachVerdict.end);
      expect(c.doer.did, <String>['end']);
      final BreachPanel panel = c.panel;
      expect(panel.stage, BreachStage.ended);
      expect((panel.verdict, panel.by), (BreachVerdict.end, BreachBy.coach));
      expect(panel.why, 'Because.');
      expect(panel.button, BreachFlow.closeLabel);
      expect(c.flow.over, isFalse);
      expect(c.flow.wristActs, isFalse);
      c.flow.act();
      expect(c.flow.over, isTrue);
      expect(c.doer.did, <String>['end']);
      expect(c.record, (BreachKind.hrStop, BreachVerdict.end, BreachBy.coach));
    });
  });

  group('the device answers itself', () {
    test('when the coach has not answered in 30 s', () async {
      final _Case c = _Case(_high);
      c.clock.by(29);
      expect(c.flow.tick(), isFalse);
      c.clock.by(1);
      expect(c.flow.tick(), isTrue);
      final BreachPanel panel = c.panel;
      expect(panel.stage, BreachStage.resting);
      expect((panel.verdict, panel.by), (BreachVerdict.rest, BreachBy.device));
      expect(panel.noCoach, NoCoach.unreachable);
      expect(panel.noCoach!.words, 'Your coach couldn’t be reached');
      expect(panel.why, isNotEmpty);
      expect(panel.message, isNull);
      expect(panel.left, const Duration(seconds: deviceRestSec));
      expect(c.flow.asking, isFalse);

      // The answer comes after all: too late.
      await c.decide(BreachVerdict.end);
      expect(c.panel.verdict, BreachVerdict.rest);
      expect(c.doer.did, isEmpty);
      expect(c.changes, 0);
      expect(c.record, (
        BreachKind.hrHigh,
        BreachVerdict.rest,
        BreachBy.device,
      ));
    });

    test('when the reply held no decision, or the turn failed', () async {
      final _Case none = _Case(_high);
      none.answer!.complete(null);
      await pumpEventQueue();
      expect(none.panel.by, BreachBy.device);
      expect(none.panel.noCoach, NoCoach.unreachable);
      expect(none.changes, 1);

      final _Case failed = _Case(_high);
      failed.answer!.completeError(StateError('offline'));
      await pumpEventQueue();
      expect(failed.panel.by, BreachBy.device);
      expect(failed.panel.stage, BreachStage.resting);
    });

    test('when the coach cannot be called at all', () {
      final _Case c = _Case(_high, coach: false);
      expect(c.panel.stage, BreachStage.resting);
      expect(c.panel.noCoach, NoCoach.unreachable);
      expect(c.book.asked, 0);
    });

    test('on a heart rate the coach is not sent', () {
      final _Case c = _Case(_high, heartShared: false);
      expect(c.asked, isEmpty);
      expect(c.book.asked, 0);
      expect(c.panel.by, BreachBy.device);
      expect(c.panel.noCoach, NoCoach.notShared);
      // A load is not a heart rate: it still goes.
      final _Case load = _Case(_heavy, heartShared: false)..flow.keep();
      expect(load.asked.single, _heavy);
    });

    test('past six breaches sent to the coach in a session', () async {
      final BreachBook book = BreachBook();
      for (int i = 1; i <= maxBreachAsks; i++) {
        final _Case c = _Case(_high, book: book);
        expect(c.panel.stage, BreachStage.asking, reason: 'breach $i');
        await c.decide(BreachVerdict.carryOn);
        c.flow.act();
      }
      expect(book.asked, 6);
      expect(book.canAsk, isFalse);
      final _Case seventh = _Case(_few, book: book)..flow.keep();
      expect(seventh.asked, isEmpty);
      expect(seventh.panel.by, BreachBy.device);
      expect(seventh.panel.noCoach, NoCoach.tooMany);
      expect(seventh.panel.verdict, BreachVerdict.carryOn);
      expect(book.asked, 6);
      expect(book.records.length, 7);
      // One the device answered without asking is not one of the six.
      final BreachBook other = BreachBook();
      _Case(_high, book: other, heartShared: false);
      expect(other.canAsk, isTrue);
      expect(other.asked, 0);
    });

    test('above the range: a minute’s rest, the second time the cool-down', () {
      final BreachBook book = BreachBook();
      final _Case first = _Case(_high, book: book, coach: false);
      expect(first.panel.verdict, BreachVerdict.rest);
      expect(first.panel.of, const Duration(seconds: 60));
      first.clock.by(60);
      first.flow.tick();
      expect(first.doer.did, <String>['carry on']);

      final _Case second = _Case(_high, book: book, coach: false);
      expect(second.panel.stage, BreachStage.verdict);
      expect(second.panel.verdict, BreachVerdict.cooldown);
      expect(second.panel.button, BreachFlow.cooldownLabel);
      expect(second.panel.why, isNot(first.panel.why));
      second.flow.act();
      expect(second.doer.did, <String>['cooldown']);
      expect(
        <(BreachVerdict, BreachBy)>[
          for (final BreachRecord r in book.records) (r.verdict, r.by),
        ],
        <(BreachVerdict, BreachBy)>[
          (BreachVerdict.rest, BreachBy.device),
          (BreachVerdict.cooldown, BreachBy.device),
        ],
      );
    });

    test('one the coach answered is not the device’s first', () async {
      final BreachBook book = BreachBook();
      final _Case coach = _Case(_high, book: book);
      await coach.decide(BreachVerdict.carryOn);
      coach.flow.act();
      final _Case device = _Case(_high, book: book, coach: false);
      expect(device.panel.verdict, BreachVerdict.rest);
    });

    test('over the limit: the cool-down, the second time the end', () {
      final BreachBook book = BreachBook();
      final _Case first = _Case(_stop, book: book, coach: false);
      expect(first.panel.verdict, BreachVerdict.cooldown);
      expect(first.panel.stage, BreachStage.verdict);
      first.flow.act();
      expect(first.doer.did, <String>['cooldown']);

      final _Case second = _Case(_stop, book: book, coach: false);
      expect(second.panel.verdict, BreachVerdict.end);
      expect(second.panel.stage, BreachStage.ended);
      expect(second.doer.did, <String>['end']);
      expect(second.panel.button, BreachFlow.closeLabel);
    });

    test('anything else carries on', () {
      for (final BreachKind kind in <BreachKind>[
        BreachKind.hrLow,
        BreachKind.kgHigh,
        BreachKind.kgLow,
        BreachKind.repsHigh,
        BreachKind.repsLow,
      ]) {
        final BreachBook book = BreachBook();
        for (int i = 0; i < 2; i++) {
          final _Case c = _Case(
            Breach(kind: kind, step: 1, value: 5, low: 6, high: 14, count: 1),
            book: book,
            coach: false,
            fixable: false,
          );
          expect(c.panel.verdict, BreachVerdict.carryOn, reason: kind.wire);
          expect(c.panel.why, isNotEmpty);
          c.flow.act();
          expect(c.doer.did, <String>['carry on, loosened']);
        }
      }
    });
  });

  group('the person ends the session from the panel', () {
    test('while the coach is asked: logged as ended, by the device', () async {
      final _Case c = _Case(_high);
      c.flow.end();
      expect(c.flow.over, isTrue);
      expect(c.doer.did, <String>['end']);
      expect(c.record, (BreachKind.hrHigh, BreachVerdict.end, BreachBy.device));
      await c.decide(BreachVerdict.carryOn);
      expect(c.book.records.length, 1);
      expect(c.doer.did, <String>['end']);
    });

    test('before the number was called wrong', () {
      final _Case c = _Case(_heavy)..flow.end();
      expect(c.doer.did, <String>['end']);
      expect(c.record, (BreachKind.kgHigh, BreachVerdict.end, BreachBy.device));
    });

    test('after a verdict: the verdict stays the record', () async {
      final _Case resting = _Case(_high);
      await resting.decide(BreachVerdict.rest, restSec: 60);
      resting.flow.end();
      expect(resting.doer.did, <String>['end']);
      expect(resting.record, (
        BreachKind.hrHigh,
        BreachVerdict.rest,
        BreachBy.coach,
      ));

      final _Case waiting = _Case(_stop, coach: false)..flow.end();
      expect(waiting.doer.did, <String>['end']);
      expect(waiting.record.$2, BreachVerdict.cooldown);
    });

    test('once it has ended there is only closing the panel', () async {
      final _Case c = _Case(_stop);
      await c.decide(BreachVerdict.end);
      c.flow.end();
      expect(c.flow.over, isTrue);
      expect(c.doer.did, <String>['end']);
      expect(c.book.records.length, 1);
    });
  });
}
