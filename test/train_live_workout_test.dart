import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/live/live_channel.dart';
import 'package:tracker/train/live/live_wire.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';

// test/train_live_fixture.json is what crosses between the app and the
// Apple Watch app, one of each shape. tools/watch-model.test.sh reads the
// same file from the Swift side: a change to a shape is a change to both.
final Map<String, Object?> _fixture =
    jsonDecode(File('test/train_live_fixture.json').readAsStringSync())
        as Map<String, Object?>;

Map<String, Object?> _fromWatch(String name) =>
    (_fixture['fromWatch']! as Map<String, Object?>)[name]!
        as Map<String, Object?>;

Object? _json(Object? value) => jsonDecode(jsonEncode(value));

ScheduledSession _session(
  String key,
  SessionKind kind,
  String title,
  int minutes,
  DateTime at,
) => ScheduledSession(
  plan: SessionPlan(key: key, kind: kind, title: title, minutes: minutes),
  at: at,
);

final ScheduledSession _intervals = _session(
  'n-w07-int',
  SessionKind.intervals,
  'Intervals 4×4',
  38,
  DateTime(2026, 12, 9, 7, 30),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the Watch is told today’s sessions and nothing else', () {
    final Map<String, Object?> wire = liveTodayWire(
      <ScheduledSession>[
        _intervals,
        _session(
          'n-w07-snack',
          SessionKind.snack,
          'Movement snack',
          2,
          DateTime(2026, 12, 9, 11),
        ),
        _session(
          'n-w07-str',
          SessionKind.strength,
          'Strength A',
          45,
          DateTime(2026, 12, 9, 18),
        ),
        _session(
          'n-w07-walk',
          SessionKind.walk,
          'Walk',
          30,
          DateTime(2026, 12, 10, 8),
        ),
      ],
      now: DateTime(2026, 12, 9, 10),
      cardio: CardioActivity.running,
      hrMax: 186,
      stopBpm: (ScheduledSession s) => 181,
    );
    expect(_json(wire), _fixture['today']);
    expect(utf8.encode(jsonEncode(wire)).length, lessThan(4096));
  });

  test('a list of long titles stays inside the Watch’s 4 KiB', () {
    final Map<String, Object?> wire = liveTodayWire(
      <ScheduledSession>[
        for (int i = 0; i < 9; i++)
          _session(
            'k$i' * 40,
            SessionKind.easy,
            'é' * 300,
            240,
            DateTime(2026, 12, 9, 6 + i),
          ),
      ],
      now: DateTime(2026, 12, 9),
      cardio: CardioActivity.elliptical,
      hrMax: 186,
      stopBpm: (ScheduledSession s) => 181,
    );
    expect((wire['sessions']! as List<Object?>).length, liveTodayMax);
    expect(utf8.encode(jsonEncode(wire)).length, lessThan(4096));
  });

  test('a start and a cue as the Watch reads them', () {
    expect(
      _json(liveBeginWire(_intervals, hrMax: 186, stopBpm: 181)),
      _fixture['begin'],
    );
    expect(
      _json(
        liveCueWire(
          LiveCue(
            title: 'Hard effort',
            label: 'Round 2 of 4',
            endsAt: DateTime.fromMillisecondsSinceEpoch(1765274552000),
            totalSeconds: 240,
            bpmLow: 158,
            bpmHigh: 171,
            next: 'Easy jog',
            step: '4.0',
            sayNow: 'Hard effort',
            ahead: <LiveStep>[
              LiveStep(
                step: '5.0',
                title: 'Easy jog',
                label: 'Round 2 of 4',
                seconds: 180,
                lead: 3,
                saySoon: 'Easy jog next, 3 minutes',
                sayNow: 'Easy jog',
              ),
              LiveStep(
                step: '6.0',
                title: 'Goblet squat',
                label: '8 reps · 16 kg',
                set: 1,
                sets: 3,
                saySoon: 'Goblet squat next, set 1 of 3, 8 reps',
                sayNow: 'Goblet squat, set 1 of 3',
              ),
            ],
            taps: false,
          ),
          n: 1765274400000,
        ),
      ),
      _fixture['cue'],
    );
    // Held: the seconds left stand in for the end time.
    expect(
      _json(
        liveCueWire(
          LiveCue(
            title: 'Goblet squat',
            label: 'Paused',
            endsAt: DateTime.fromMillisecondsSinceEpoch(1765274552000),
            secondsLeft: 42,
            totalSeconds: 60,
            set: 2,
            sets: 3,
            paused: true,
          ),
          n: 1765274400001,
        ),
      ),
      _fixture['cueHeld'],
    );
  });

  test('what the Watch says is read, and what is not understood dropped', () {
    final LiveEvent vitals = liveEventFrom(_fromWatch('vitals'))!;
    expect(
      vitals.sample,
      VitalSample(
        at: DateTime.fromMillisecondsSinceEpoch(1765274410000),
        bpm: 163,
        kcal: 141.5,
      ),
    );
    expect(vitals.sessionId, '2026-12-09_n-w07-int');
    expect(vitals.state, LiveWorkoutState.running);
    expect(vitals.startedOnWatch, isTrue);
    expect(
      vitals.startedAt,
      DateTime.fromMillisecondsSinceEpoch(1765273800000),
    );

    expect(liveEventFrom(_fromWatch('state'))!.state, LiveWorkoutState.paused);
    expect(
      liveEventFrom(_fromWatch('command'))!.command!.kind,
      RemoteCommandKind.done,
    );
    final RemoteCommand stop = liveEventFrom(_fromWatch('stop'))!.command!;
    expect(stop.kind, RemoteCommandKind.stopCeiling);
    expect(stop.bpm, 183);

    final LiveEvent ended = liveEventFrom(_fromWatch('ended'))!;
    expect(ended.state, LiveWorkoutState.ended);
    expect(ended.summary!.saved, isTrue);
    expect(ended.summary!.length, const Duration(seconds: 2284));
    expect(ended.summary!.avgBpm, 148);
    expect(ended.summary!.peakBpm, 176);

    for (final Object? bad in <Object?>[
      null,
      'v',
      <String, Object?>{'t': 'later-kind', 'bpm': 120},
      <String, Object?>{'t': 'v', 'bpm': 120},
      <String, Object?>{'t': 'v', 'at': 1765274410.0, 'bpm': 900},
      <String, Object?>{'t': 'v', 'at': 'now', 'bpm': 120},
      <String, Object?>{'t': 'c', 'c': 'self-destruct'},
      <String, Object?>{'t': 'stop'},
    ]) {
      expect(liveEventFrom(bad), isNull, reason: '$bad');
    }
    // A key from a later Watch app is read past.
    expect(
      liveEventFrom(<String, Object?>{
        ..._fromWatch('vitals'),
        'cadence': 172,
      })!.sample!.bpm,
      163,
    );
  });

  group('ChannelLiveWorkout', () {
    const MethodChannel methods = MethodChannel('test/live_workout');
    const EventChannel events = EventChannel('test/live_workout/events');
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    late List<MethodCall> calls;

    // The native side, with [held] waiting for Dart as after a launch by
    // the Watch.
    void native({
      List<Object?> held = const <Object?>[],
      bool access = true,
      Future<Object?> Function()? start,
    }) {
      calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(methods, (MethodCall call) async {
        calls.add(call);
        return switch (call.method) {
          'availability' => 'ready',
          'status' => <String, Object?>{'t': 's', 'st': 'idle'},
          'requestAccess' => access,
          'start' => start == null ? true : await start(),
          _ => null,
        };
      });
      messenger.setMockStreamHandler(
        events,
        MockStreamHandler.inline(
          onListen: (Object? arguments, MockStreamHandlerEventSink sink) {
            held.forEach(sink.success);
          },
        ),
      );
      addTearDown(() {
        messenger.setMockMethodCallHandler(methods, null);
        messenger.setMockStreamHandler(events, null);
      });
    }

    ChannelLiveWorkout made({
      Duration startTimeout = ChannelLiveWorkout.liveStartTimeout,
    }) {
      final ChannelLiveWorkout live = ChannelLiveWorkout(
        methods: methods,
        events: events,
        startTimeout: startTimeout,
      );
      addTearDown(live.dispose);
      return live;
    }

    test('a workout begun on the wrist with the app closed is found', () async {
      native(
        held: <Object?>[
          _fromWatch('vitals'),
          _fromWatch('vitals'),
          _fromWatch('state'),
        ],
      );
      final ChannelLiveWorkout live = made();
      await pumpEventQueue();
      expect(live.state, LiveWorkoutState.paused);
      expect(live.sessionId, '2026-12-09_n-w07-int');
      expect(live.startedOnWatch, isTrue);
      expect(live.samples, hasLength(2));
    });

    test(
      'a wrist start is announced once; the next session starts clean',
      () async {
        native();
        final ChannelLiveWorkout live = made();
        await pumpEventQueue();
        final List<RemoteCommand> commands = <RemoteCommand>[];
        live.commands.listen(commands.add);
        live.take(liveEventFrom(_fromWatch('vitals')));
        live.take(liveEventFrom(_fromWatch('vitals')));
        live.take(liveEventFrom(_fromWatch('command')));
        await pumpEventQueue();
        expect(commands, <RemoteCommand>[
          const RemoteCommand.start('2026-12-09_n-w07-int'),
          RemoteCommand(
            RemoteCommandKind.done,
            at: DateTime.fromMillisecondsSinceEpoch(1765274430000),
          ),
        ]);
        expect(live.state, LiveWorkoutState.running);

        live.take(liveEventFrom(_fromWatch('ended')));
        expect(live.state, LiveWorkoutState.ended);
        expect(live.summary!.saved, isTrue);
        // The same end by the second road changes nothing.
        live.take(liveEventFrom(_fromWatch('ended')));
        expect(live.samples, hasLength(2));

        live.take(
          liveEventFrom(<String, Object?>{
            ..._fromWatch('vitals'),
            'id': '2026-12-09_n-w07-str',
            'by': 'phone',
          }),
        );
        await pumpEventQueue();
        expect(live.samples, hasLength(1));
        expect(live.summary, isNull);
        expect(live.startedOnWatch, isFalse);
        expect(commands, hasLength(2));
      },
    );

    test(
      'a start carries the session, and one never answered ends idle',
      () async {
        native();
        final ChannelLiveWorkout live = made();
        await pumpEventQueue();
        expect(
          await live.start(
            _intervals,
            cardio: CardioActivity.running,
            hrMax: 186,
            stopBpm: 181,
          ),
          isTrue,
        );
        final Map<Object?, Object?> sent =
            calls.singleWhere((MethodCall c) => c.method == 'start').arguments
                as Map<Object?, Object?>;
        expect(sent['activity'], 'running');
        expect(sent['indoor'], isFalse);
        expect(jsonDecode(sent['begin']! as String), _fixture['begin']);

        live.take(
          liveEventFrom(<String, Object?>{
            't': 's',
            'st': 'starting',
            'id': _intervals.id,
            'by': 'phone',
          }),
        );
        expect(live.state, LiveWorkoutState.starting);
        live.take(liveEventFrom(<String, Object?>{'t': 'fail'}));
        expect(live.state, LiveWorkoutState.idle);
        expect(live.sessionId, isNull);
        expect(live.startProblem, LiveStartProblem.noAnswer);
      },
    );

    test('a native side that never answers is given up on, and told so', () {
      fakeAsync((FakeAsync async) {
        native(start: () => Completer<Object?>().future);
        final ChannelLiveWorkout live = made(
          startTimeout: const Duration(seconds: 30),
        );
        async.flushMicrotasks();
        bool? started;
        unawaited(
          live
              .start(_intervals, cardio: CardioActivity.running)
              .then((bool v) => started = v),
        );
        async.flushMicrotasks();
        live.take(
          liveEventFrom(<String, Object?>{
            't': 's',
            'st': 'starting',
            'id': _intervals.id,
            'by': 'phone',
          }),
        );
        async.elapse(const Duration(seconds: 29));
        expect(started, isNull);
        async.elapse(const Duration(seconds: 2));
        expect(started, isFalse);
        expect(live.startProblem, LiveStartProblem.noAnswer);
        expect(live.state, LiveWorkoutState.idle);
        expect(calls.map((MethodCall c) => c.method), contains('end'));
      });
    });

    test(
      'Health is asked first, and a refusal asks the Watch nothing',
      () async {
        native(access: false);
        final ChannelLiveWorkout live = made();
        await pumpEventQueue();
        expect(
          await live.start(_intervals, cardio: CardioActivity.running),
          isFalse,
        );
        expect(live.startProblem, LiveStartProblem.phoneHealth);
        expect(calls.map((MethodCall c) => c.method), isNot(contains('start')));
      },
    );

    test('the native side’s reason is kept, and the Watch’s own', () async {
      native(start: () async => 'notLaunched');
      final ChannelLiveWorkout live = made();
      await pumpEventQueue();
      expect(
        await live.start(_intervals, cardio: CardioActivity.running),
        isFalse,
      );
      expect(live.startProblem, LiveStartProblem.notLaunched);

      // A start the Watch app opened for, which it then could not begin.
      native();
      expect(
        await live.start(_intervals, cardio: CardioActivity.running),
        isTrue,
      );
      expect(live.startProblem, isNull);
      live.take(
        liveEventFrom(<String, Object?>{
          't': 's',
          'st': 'starting',
          'id': _intervals.id,
          'by': 'phone',
        }),
      );
      live.take(
        liveEventFrom(<String, Object?>{'t': 'fail', 'why': 'watchHealth'}),
      );
      expect(live.state, LiveWorkoutState.idle);
      expect(live.startProblem, LiveStartProblem.watchHealth);
    });

    test('an end heard before how it ended is said again with it', () async {
      native();
      final ChannelLiveWorkout live = made();
      await pumpEventQueue();
      final List<LiveWorkoutState> states = <LiveWorkoutState>[];
      live.states.listen(states.add);
      live.take(liveEventFrom(_fromWatch('vitals')));
      live.take(
        liveEventFrom(<String, Object?>{
          't': 's',
          'st': 'ended',
          'id': '2026-12-09_n-w07-int',
        }),
      );
      expect(live.summary, isNull);
      live.take(liveEventFrom(_fromWatch('ended')));
      await pumpEventQueue();
      expect(states, <LiveWorkoutState>[
        LiveWorkoutState.running,
        LiveWorkoutState.ended,
        LiveWorkoutState.ended,
      ]);
      expect(live.summary!.length, const Duration(seconds: 2284));
    });

    test('with no native side it is unavailable and starts nothing', () async {
      final ChannelLiveWorkout live = made();
      await pumpEventQueue();
      expect(live.state, LiveWorkoutState.unavailable);
      expect(
        await live.start(_intervals, cardio: CardioActivity.running),
        isFalse,
      );
    });
  });
}
