import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/watch_workouts.dart';

const SessionPlan _intervals = SessionPlan(
  key: 'n-w03-int',
  kind: SessionKind.intervals,
  title: '4×4 intervals',
  minutes: 38,
  warmup: <Block>[
    Block(
      name: 'Easy pace',
      duration: Duration(minutes: 10),
      target: Target(TargetType.hrPctMax, 0.6, 0.7),
    ),
  ],
  groups: <BlockGroup>[
    BlockGroup(
      iterations: 4,
      blocks: <Block>[
        Block(
          name: 'Hard',
          duration: Duration(minutes: 4),
          target: Target(TargetType.hrPctMax, 0.85, 0.95),
        ),
        Block(
          name: 'Easy',
          duration: Duration(minutes: 3),
          target: Target(TargetType.hrPctMax, 0.6, 0.7),
        ),
      ],
    ),
  ],
);

const SessionPlan _strength = SessionPlan(
  key: 'n-w03-strA',
  kind: SessionKind.strength,
  title: 'Strength A',
  minutes: 30,
  groups: <BlockGroup>[
    BlockGroup(
      blocks: <Block>[
        Block(
          name: 'Goblet squat 3×10',
          sets: 3,
          reps: '10',
          target: Target(TargetType.rir, 2, 3),
        ),
        Block(
          name: 'Push-up 3×8',
          sets: 3,
          reps: '8',
          target: Target(TargetType.rir, 1, 2),
        ),
      ],
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('heart-rate targets reach the Watch in bpm; efforts and recoveries '
      'are told apart', () {
    final ScheduledSession s = ScheduledSession(
      plan: _intervals,
      at: DateTime(2026, 12, 8, 18, 30),
    );
    final Map<String, Object?> map = watchSessionMap(
      s,
      hrMax: 180,
      cardio: CardioActivity.running,
    );
    final List<Map<String, Object?>> steps =
        ((map['groups']! as List<Object?>).single!
                as Map<String, Object?>)['steps']!
            as List<Map<String, Object?>>;
    final ({int low, int high}) hard = bpmFor(
      _intervals.groups.single.blocks.first.target,
      180,
    );
    expect(map['id'], '2026-12-08_n-w03-int');
    expect(map['at'], <String, int>{
      'year': 2026,
      'month': 12,
      'day': 8,
      'hour': 18,
      'minute': 30,
    });
    expect(steps[0]['purpose'], 'work');
    expect(steps[0]['bpmLow'], hard.low);
    expect(steps[0]['bpmHigh'], hard.high);
    expect(steps[0]['seconds'], 240);
    expect(steps[1]['purpose'], 'recovery');
  });

  test('strength exercises are open work steps, never recoveries', () {
    final Map<String, Object?> map = watchSessionMap(
      ScheduledSession(plan: _strength, at: DateTime(2026, 12, 9, 18)),
      hrMax: 180,
      cardio: CardioActivity.walking,
    );
    final List<Map<String, Object?>> steps =
        ((map['groups']! as List<Object?>).single!
                as Map<String, Object?>)['steps']!
            as List<Map<String, Object?>>;
    expect(map['kind'], 'strength');
    for (final Map<String, Object?> step in steps) {
      expect(step['purpose'], 'work');
      expect(step['seconds'], isNull);
      expect(step.containsKey('bpmLow'), isFalse);
    }
  });

  test('snacks are never sent to the Watch', () async {
    final List<MethodCall> calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('com.screendead.penchant/workouts'),
          (MethodCall call) async {
            calls.add(call);
            return null;
          },
        );
    const SessionPlan snack = SessionPlan(
      key: 'snack',
      kind: SessionKind.snack,
      title: 'Movement snack',
      minutes: 2,
    );
    const WatchWorkouts watch = MethodChannelWatchWorkouts();
    final DateTime at = DateTime(2026, 12, 8, 12);
    await watch.scheduleWeek(
      <ScheduledSession>[
        ScheduledSession(plan: snack, at: at),
        ScheduledSession(plan: _intervals, at: at),
      ],
      hrMax: 180,
      cardio: CardioActivity.walking,
    );
    await watch.preview(
      ScheduledSession(plan: snack, at: at),
      hrMax: 180,
      cardio: CardioActivity.walking,
    );
    expect(calls, hasLength(1));
    final List<Object?> sent =
        (calls.single.arguments as Map<Object?, Object?>)['sessions']!
            as List<Object?>;
    expect(sent, hasLength(1));
    expect((sent.single! as Map<Object?, Object?>)['kind'], 'intervals');
  });
}
