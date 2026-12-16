import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/ghost/ghost_track.dart';
import 'package:tracker/train/model.dart';

void main() {
  test('a rest that ran 40 s long last time does not shift later steps', () {
    final DateTime start = DateTime(2026, 12, 1, 18);
    // Last time step 2's rest ran 100 s, 40 s longer than this time's.
    const List<StepMark> then = <StepMark>[
      StepMark(step: 0, atSec: 0),
      StepMark(step: 1, atSec: 100),
      StepMark(step: 2, atSec: 200),
      StepMark(step: 2, atSec: 260, rest: true),
      StepMark(step: 3, atSec: 360),
      StepMark(step: 4, atSec: 460),
    ];
    // Each step's readings carry the step: 100 + 10 per step, a rest 5 more.
    double bpmAt(double t) {
      final StepMark m = then.lastWhere((StepMark m) => m.atSec <= t);
      return 100 + 10.0 * m.step + (m.rest ? 5 : 0);
    }

    final GhostTrack track = GhostTrack(
      log: SessionLog(
        id: 'before',
        sessionKey: 'n-w10-int',
        plannedFor: DateTime(2026, 12, 1),
        outcome: SessionOutcome.done,
        startedAt: start,
        timeline: then,
      ),
      workoutStart: start,
      series: <({double mean, double max})>[
        for (int i = 0; i < 60; i++)
          (mean: bpmAt(i * 10 + 5), max: bpmAt(i * 10 + 5)),
      ],
    );

    const List<StepMark> now = <StepMark>[
      StepMark(step: 0, atSec: 0),
      StepMark(step: 1, atSec: 100),
      StepMark(step: 2, atSec: 200),
      StepMark(step: 2, atSec: 260, rest: true),
      StepMark(step: 3, atSec: 320),
      StepMark(step: 4, atSec: 420),
    ];
    final GhostNow at = track.at(now, 480);

    expect(at.bpm, 140);
    expect(at.aheadSec, 40);
    expect(at.intoSec, 60);
    final Iterable<GhostPoint> step4 = at.points.where(
      (GhostPoint p) => p.seconds >= 420,
    );
    expect(step4, isNotEmpty);
    expect(step4.every((GhostPoint p) => p.bpm == 140), isTrue);
    // The long rest is cut where this time's ended, not carried into step 3.
    expect(
      at.points
          .where((GhostPoint p) => p.seconds >= 320 && p.seconds < 420)
          .every((GhostPoint p) => p.bpm == 130),
      isTrue,
    );
  });

  group('lastRunOf', () {
    SessionLog log(String id, String key, int day) => SessionLog(
      id: id,
      sessionKey: key,
      plannedFor: DateTime(2026, 12, day),
      outcome: SessionOutcome.done,
      startedAt: DateTime(2026, 12, day, 18),
      timeline: const <StepMark>[StepMark(step: 0, atSec: 0)],
    );
    // Titles and shapes by key, as the plan of each log would give them.
    const Map<String, String> titles = <String, String>{
      'w9-int': '4×4 intervals',
      'w10-int': '4×4 intervals',
      'w10-hill': 'Hill repeats',
      'w10-easy': 'Easy 30',
    };
    const Map<String, Object> shapes = <String, Object>{
      'w9-int': (SessionKind.intervals, 10),
      'w10-int': (SessionKind.intervals, 10),
      'w10-hill': (SessionKind.intervals, 10),
      'w10-easy': (SessionKind.easy, 3),
    };
    ({SessionLog log, GhostMatch match})? pick(List<SessionLog> logs) =>
        lastRunOf(
          key: 'w11-int',
          title: '4×4 intervals',
          shape: (SessionKind.intervals, 10),
          logs: logs,
          titleOf: (SessionLog l) => titles[l.sessionKey],
          shapeOf: (SessionLog l) => shapes[l.sessionKey],
        );

    test('the same title wins over a more recent run of the same shape', () {
      final ({SessionLog log, GhostMatch match})? last = pick(<SessionLog>[
        log('a', 'w9-int', 1),
        log('b', 'w10-int', 4),
        log('c', 'w10-hill', 8),
      ]);
      expect(last?.log.id, 'b');
      expect(last?.match, GhostMatch.title);
    });

    test('with no run by that title, the last of the same shape', () {
      final ({SessionLog log, GhostMatch match})? last = pick(<SessionLog>[
        log('c', 'w10-hill', 8),
        log('d', 'w10-easy', 9),
      ]);
      expect(last?.log.id, 'c');
      expect(last?.match, GhostMatch.shape);
    });

    test('none found', () {
      expect(pick(<SessionLog>[log('d', 'w10-easy', 9)]), isNull);
      expect(pick(const <SessionLog>[]), isNull);
    });
  });
}
