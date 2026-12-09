import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/live/live_heart.dart';
import 'package:tracker/train/player/live_coach.dart';

void main() {
  final DateTime t0 = DateTime(2026, 12, 8, 18);
  DateTime at(int seconds) => t0.add(Duration(seconds: seconds));

  test('a reading’s zone follows the Watch’s split of the maximum', () {
    expect(
      <int>[
        for (final int bpm in <int>[
          90,
          107,
          108,
          125,
          126,
          143,
          144,
          161,
          162,
          200,
        ])
          heartZone(bpm, 180),
      ],
      <int>[1, 1, 2, 2, 3, 3, 4, 4, 5, 5],
    );
    expect(HeartLog(hrMax: 180).zoneOf(130), 3);
    expect(HeartLog().zoneOf(130), isNull);
  });

  test('the summary: now, the last 30 s, the peak, ten minutes by 10 s', () {
    final HeartLog log = HeartLog(hrMax: 180);
    // A reading every 5 s for 15 minutes: 100 for five minutes, 150 for
    // 15 s, then 120. 100 to 150 is a jump no heart makes in 5 s, so one
    // reading steps there.
    for (int s = 0; s <= 900; s += 5) {
      final int bpm = s < 295
          ? 100
          : s == 295
          ? 125
          : s < 315
          ? 150
          : 120;
      expect(log.add(bpm, at(s)), isTrue);
    }
    final LiveHeart heart = log.summary(at(905))!;
    expect(heart.now, 120);
    expect(heart.mean30, 120);
    expect(heart.peak, 150);
    expect(heart.max, 180);
    // The ten minutes up to the last reading, oldest first: the reading at
    // 300 s is just outside them.
    expect(heart.series.length, 60);
    expect(heart.series.first, 150);
    expect(heart.series.sublist(1).toSet(), <int>{120});
    expect(log.peak, 150);
    expect(log.last, (at: at(900), bpm: 120));
    expect(log.readings.length, 181);
  });

  test('the last 30 s is a mean, and a 10 s with no reading is left out', () {
    final HeartLog log = HeartLog(hrMax: 180)
      ..add(100, at(0))
      ..add(110, at(4))
      // 26 s with nothing, then the last 30 s: 120, 130, 140.
      ..add(120, at(30))
      ..add(130, at(40))
      ..add(140, at(55));
    final LiveHeart heart = log.summary(at(60))!;
    expect(heart.now, 140);
    expect(heart.mean30, 130);
    // Buckets back from the last reading: 55 (140), 40 (130), 30 (120),
    // then one of 100 and 110; the empty one between is not a zero.
    expect(heart.series, <int>[105, 120, 130, 140]);
  });

  test('there is none without a maximum or a fresh reading', () {
    expect(HeartLog(hrMax: 180).summary(at(0)), isNull);
    final HeartLog stale = HeartLog(hrMax: 180)..add(120, at(0));
    expect(stale.at(at(30)), 120);
    expect(stale.summary(at(30)), isNotNull);
    expect(stale.at(at(31)), isNull);
    expect(stale.summary(at(31)), isNull);
    final HeartLog noMax = HeartLog()..add(120, at(0));
    expect(noMax.summary(at(1)), isNull);
    expect(noMax.zoneTimes, List<Duration>.filled(5, Duration.zero));
  });

  test('time in each zone: a reading stands until the next, 10 s at most', () {
    final HeartLog log = HeartLog(hrMax: 180)
      ..add(100, at(0)) // zone 1 for 5 s
      ..add(115, at(5)) // zone 2 for 5 s
      ..add(130, at(10)) // zone 3 for 3 s
      ..add(150, at(13)) // zone 4: 60 s to the next, of which 10 count
      ..add(165, at(73)); // zone 5: the last reading has stood for nothing
    expect(log.zoneTimes, const <Duration>[
      Duration(seconds: 5),
      Duration(seconds: 5),
      Duration(seconds: 3),
      Duration(seconds: 10),
      Duration.zero,
    ]);
  });

  test('a sensor jump and a reading out of order are not kept', () {
    final HeartLog log = HeartLog(hrMax: 180)..add(120, at(0));
    expect(log.add(155, at(3)), isFalse);
    expect(log.add(120, at(0)), isFalse);
    expect(log.add(118, at(-2)), isFalse);
    expect(log.readings.length, 1);
    expect(log.peak, 120);
    // The same level 6 s on from the last one kept is believed.
    expect(log.add(155, at(6)), isTrue);
    expect(log.peak, 155);

    final HeartGate gate = HeartGate();
    expect(gate.takes(120, at(0)), isTrue);
    expect(gate.takes(150, at(5)), isTrue);
    expect(gate.takes(181, at(10)), isFalse);
    expect(gate.lastAt, at(5));
  });
}
