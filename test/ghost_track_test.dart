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
}
