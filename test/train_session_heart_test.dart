// Heart rate against a session's targets (lib/train/session_heart.dart): the
// arithmetic, the workout match, the stored shape, the background fill, and,
// given RENDER_DIR, the after-session sheet and log lines as PNGs:
//   flutter test test/train_session_heart_test.dart --dart-define=RENDER_DIR=<dir>
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/watch_workouts.dart';

import 'fake_writes.dart';

// hrMax 180: 60-70 % is 108-126 bpm, 90-95 % is 162-171.
const Target _z2 = Target(TargetType.hrPctMax, 0.6, 0.7);
const Target _hard = Target(TargetType.hrPctMax, 0.9, 0.95);

const SessionPlan _intervals = SessionPlan(
  key: 'n-w10-int',
  kind: SessionKind.intervals,
  title: '2×4 intervals',
  minutes: 16,
  warmup: <Block>[
    Block(name: 'Warm-up', duration: Duration(minutes: 4), target: _z2),
  ],
  groups: <BlockGroup>[
    BlockGroup(
      iterations: 2,
      blocks: <Block>[
        Block(name: 'Work', duration: Duration(minutes: 4), target: _hard),
        Block(name: 'Walk', duration: Duration(minutes: 2)),
      ],
    ),
  ],
);

HeartMinute _m(double bpm) => (mean: bpm, max: bpm + 3);

final DateTime _day = DateTime(2026, 12, 8);

SessionLog _log({SessionHeart? heart, SessionOutcome? outcome}) => SessionLog(
  id: 'log-1',
  sessionKey: _intervals.key,
  plannedFor: _day,
  outcome: outcome ?? SessionOutcome.done,
  loggedAt: DateTime(2026, 12, 8, 19),
  heart: heart,
);

class _FakeHeart implements WorkoutHeartSource {
  _FakeHeart(this.spans, this.minutes);

  final List<WorkoutSpan> spans;
  final List<HeartMinute> minutes;
  int reads = 0;

  @override
  Future<List<WorkoutSpan>?> workouts(DateTime from, DateTime to) async {
    reads++;
    return spans.where((WorkoutSpan w) => !w.start.isBefore(from)).toList();
  }

  @override
  Future<List<HeartMinute>?> byMinute(WorkoutSpan span) async => minutes;

  @override
  Future<List<HeartBucket>?> series(
    WorkoutSpan span, {
    Duration bucket = const Duration(seconds: 10),
  }) async => minutes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('sessionHeartFrom', () {
    test('counts each minute against the step its middle falls in', () {
      final SessionHeart heart = sessionHeartFrom(
        minutes: <HeartMinute>[
          // Warm-up, 108-126: below, in, in, above.
          _m(100), _m(110), _m(126), _m(130),
          // Work, 162-171: in, in, above, gap.
          _m(165), _m(170), _m(175), (mean: double.nan, max: double.nan),
          // Walk, no target.
          _m(120), _m(118),
          // Work again: below, below, in, in.
          _m(150), _m(160), _m(162), _m(171),
          // Walk, then past the plan's end: counted in the mean only.
          _m(130), _m(125), _m(110),
        ],
        plan: _intervals,
        hrMax: 180,
        workoutMinutes: 17,
      )!;
      expect(heart.below, 3);
      expect(heart.within, 6);
      expect(heart.above, 2);
      expect(heart.minutes, 17);
      expect(heart.maxBpm, 178);
      expect(heart.avgBpm, 139);
    });

    test('a plan without heart-rate steps keeps the mean and peak alone', () {
      const SessionPlan strength = SessionPlan(
        key: 's',
        kind: SessionKind.strength,
        title: 'Strength',
        minutes: 30,
        groups: <BlockGroup>[
          BlockGroup(blocks: <Block>[Block(name: 'Squat', sets: 3)]),
        ],
      );
      final SessionHeart heart = sessionHeartFrom(
        minutes: <HeartMinute>[_m(100), _m(120)],
        plan: strength,
        hrMax: 180,
        workoutMinutes: 31,
      )!;
      expect(heart.targeted, 0);
      expect(heart.toJson().keys.toSet(), <String>{'m', 'a', 'x'});
    });

    test('a workout ending mid-minute keeps its summary', () async {
      final DateTime start = DateTime(2026, 12, 8, 18);
      final WorkoutSpan span = WorkoutSpan(
        start: start,
        end: start.add(const Duration(minutes: 30, seconds: 40)),
      );
      final SessionHeart heart = (await readSessionHeart(
        _FakeHeart(
          <WorkoutSpan>[span],
          <HeartMinute>[for (int i = 0; i < 31; i++) _m(120)],
        ),
        _log(),
        TrainingProfile(weekSetAt: _day, startedOn: _day, birthYear: 1996),
        plan: const SessionPlan(
          key: 'z',
          kind: SessionKind.easy,
          title: 'Easy 45',
          minutes: 45,
          groups: <BlockGroup>[
            BlockGroup(
              blocks: <Block>[
                Block(
                  name: 'Steady',
                  duration: Duration(minutes: 45),
                  target: _z2,
                ),
              ],
            ),
          ],
        ),
      ))!;
      expect(heart.minutes, 31);
      expect(heart.within, 31);
    });

    test('no reading at all is no summary', () {
      expect(
        sessionHeartFrom(
          minutes: <HeartMinute>[(mean: double.nan, max: double.nan)],
          plan: _intervals,
          hrMax: 180,
          workoutMinutes: 10,
        ),
        isNull,
      );
    });
  });

  test('matchWorkout takes the planned day’s workout nearest in length', () {
    WorkoutSpan span(
      int day,
      int hour,
      int minutes, {
      bool own = false,
      String? session,
    }) {
      final DateTime start = DateTime(2026, 12, day, hour);
      return WorkoutSpan(
        start: start,
        end: start.add(Duration(minutes: minutes)),
        own: own,
        sessionId: session,
      );
    }

    final List<WorkoutSpan> all = <WorkoutSpan>[
      span(7, 18, 16),
      span(8, 7, 3),
      span(8, 8, 60),
      span(8, 18, 20),
    ];
    expect(matchWorkout(all, _log(), 16), span(8, 18, 20));
    // Started well after the log was saved at 19:00: another workout.
    expect(matchWorkout(<WorkoutSpan>[span(8, 20, 16)], _log(), 16), isNull);
    expect(matchWorkout(<WorkoutSpan>[span(8, 7, 3)], _log(), 16), isNull);

    // The Watch app's own workout for this session beats a Workout-app run
    // nearer the plan's length; one it saved for another session is never
    // this log's; one of its own with no session named beats another app's.
    final String id = sessionIdOfLog(_log());
    final WorkoutSpan mine = span(8, 17, 40, own: true, session: id);
    expect(matchWorkout(<WorkoutSpan>[...all, mine], _log(), 16), mine);
    final WorkoutSpan other = span(8, 12, 16, own: true, session: 'x');
    expect(matchWorkout(<WorkoutSpan>[other], _log(), 16), isNull);
    expect(matchWorkout(<WorkoutSpan>[...all, other], _log(), 16), all.last);
    final WorkoutSpan unnamed = span(8, 12, 45, own: true);
    expect(matchWorkout(<WorkoutSpan>[...all, unnamed], _log(), 16), unnamed);
  });

  test('workout rows from the channel: marks read, malformed rows dropped', () {
    expect(
      workoutSpansFrom(<Object?>[
        <Object?, Object?>{'start': 1000.0, 'end': 61000.0},
        <Object?, Object?>{
          'start': 2000.0,
          'end': 62000.0,
          'own': true,
          'session': '2026-12-08_k',
        },
        <Object?, Object?>{'start': 5000.0, 'end': 1.0},
        <Object?, Object?>{'start': 'soon', 'end': 2.0},
        'nonsense',
        null,
      ]),
      <WorkoutSpan>[
        WorkoutSpan(
          start: DateTime.fromMillisecondsSinceEpoch(1000),
          end: DateTime.fromMillisecondsSinceEpoch(61000),
        ),
        WorkoutSpan(
          start: DateTime.fromMillisecondsSinceEpoch(2000),
          end: DateTime.fromMillisecondsSinceEpoch(62000),
          own: true,
          sessionId: '2026-12-08_k',
        ),
      ],
    );
  });

  group('stored', () {
    const SessionHeart heart = SessionHeart(
      minutes: 31,
      avgBpm: 142,
      maxBpm: 171,
      below: 4,
      within: 16,
      above: 11,
    );

    test('a log keeps its heart rate through the sealed content', () {
      final Map<String, Object?> content = SessionLogContent(
        _log(heart: heart),
      ).toMap();
      expect(content['hr'], <String, Object?>{
        'm': 31,
        'a': 142,
        'x': 171,
        'b': 4,
        'i': 16,
        'o': 11,
      });
      expect(jsonEncode(content['hr']).length, lessThan(60));
      final SessionLog read = SessionLogContent.read('log-1', content)!.log;
      expect(read.heart, heart);
      expect(read.withNextDay(Felt.fine).heart, heart);
    });

    test('the largest programme session, a long note and its heart rate '
        'fit the sealed field', () {
      int largest = 0;
      for (int week = 1; week <= programmeWeeks(); week++) {
        for (final CardioActivity cardio in CardioActivity.values) {
          for (final Set<Equipment> kit in <Set<Equipment>>[
            const <Equipment>{},
            Equipment.values.toSet(),
          ]) {
            for (final SessionPlan plan in weekSessions(
              week,
              equipment: kit,
              cardio: cardio,
            )) {
              final SessionLog log = SessionLog(
                id: 'log-1',
                sessionKey: '${plan.key}~easy',
                plannedFor: _day,
                outcome: SessionOutcome.done,
                loggedAt: _day,
                effort: 20,
                feltAfter: Felt.drained,
                feltNextDay: Felt.drained,
                note: 'x' * 500,
                served: snapshotOf(plan),
                ref: '2026-12-08/1',
                makesUp: '2026-12-07/1',
                heart: heart,
              );
              expect(fitsSealedLog(log), isTrue, reason: plan.key);
              final int size = jsonEncode(
                SessionLogContent(log).toMap(),
              ).length;
              if (size > largest) largest = size;
            }
          }
        }
      }
      expect(largest, greaterThan(1000));
    });

    test('a bad stored value reads as none', () {
      for (final Object? bad in <Object?>[
        'x',
        <String, Object?>{'m': 31, 'a': 142},
        <String, Object?>{'m': 31, 'a': 142, 'x': 120},
        <String, Object?>{'m': 10, 'a': 142, 'x': 150, 'b': 8, 'o': 8},
        <String, Object?>{'m': 0, 'a': 142, 'x': 150},
      ]) {
        expect(SessionHeart.fromJson(bad), isNull, reason: '$bad');
      }
    });
  });

  group('SessionHeartFill', () {
    late ProviderContainer container;
    late FakeTrackerWrites writes;

    ProviderContainer startWith(List<SessionLog> logs, _FakeHeart source) {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      writes = FakeTrackerWrites();
      return ProviderContainer(
        overrides: <Override>[
          sessionLogsProvider.overrideWithValue(
            AsyncValue<List<SessionLog>>.data(logs),
          ),
          trainingProfileProvider.overrideWithValue(
            AsyncValue<TrainingProfile?>.data(
              TrainingProfile(
                weekSetAt: DateTime(2026, 11, 1),
                startedOn: DateTime(2026, 11, 1),
                birthYear: 1996,
              ),
            ),
          ),
          workoutHeartSourceProvider.overrideWithValue(source),
          watchWorkoutsProvider.overrideWithValue(null),
          trackerWritesProvider.overrideWithValue(writes),
        ],
      );
    }

    tearDown(() {
      container.dispose();
      debugDefaultTargetPlatformOverride = null;
    });

    test('writes a found heart rate onto a log that has none, once', () async {
      final DateTime start = DateTime(2026, 12, 8, 18);
      final _FakeHeart source = _FakeHeart(
        <WorkoutSpan>[
          WorkoutSpan(
            start: start,
            end: start.add(const Duration(minutes: 17)),
          ),
        ],
        <HeartMinute>[_m(120), _m(165)],
      );
      await withClock(Clock.fixed(DateTime(2026, 12, 8, 20)), () async {
        container = startWith(<SessionLog>[
          _log(),
          _log(outcome: SessionOutcome.skipped),
        ], source);
        container.listen(sessionHeartFillProvider, (_, _) {});
        await pumpEventQueue();
      });
      final SessionHeart heart = writes.sessionLogs['log-1']!.heart!;
      expect(heart.minutes, 17);
      expect(heart.within, 1);
      expect(source.reads, 1);
    });

    test('leaves a log from before the window', () async {
      final _FakeHeart source = _FakeHeart(<WorkoutSpan>[], <HeartMinute>[]);
      await withClock(Clock.fixed(DateTime(2026, 12, 12)), () async {
        container = startWith(<SessionLog>[_log()], source);
        container.listen(sessionHeartFillProvider, (_, _) {});
        await pumpEventQueue();
      });
      expect(source.reads, 0);
      expect(writes.sessionLogs, isEmpty);
    });
  });
}
