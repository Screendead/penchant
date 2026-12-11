import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/train/body/body_fat.dart';
import 'package:tracker/train/body/coach_body.dart';
import 'package:tracker/train/body/weigh_in_notice.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weight_trend.dart';
import 'package:tracker/train/train_notices.dart';

LoggedWeighIn _w(String id, DateTime at, double kg) => LoggedWeighIn(
  WeighIn(at: at, kg: kg),
  id: id,
  createdAt: at,
);

void main() {
  group('the Navy formula', () {
    // Worked through DoD Instruction 1308.3's inch formulas by hand.
    test('a man: abdomen 90, neck 38, height 180 cm', () {
      expect(
        navyBodyFat(sex: NavySex.male, heightCm: 180, waistCm: 90, neckCm: 38),
        closeTo(19.93, 0.01),
      );
    });

    test('a woman: waist 75, hips 100, neck 33, height 165 cm', () {
      expect(
        navyBodyFat(
          sex: NavySex.female,
          heightCm: 165,
          waistCm: 75,
          neckCm: 33,
          hipsCm: 100,
        ),
        closeTo(29.74, 0.01),
      );
    });

    test('nothing without every measure, or with a neck past the waist', () {
      expect(
        navyBodyFat(
          sex: NavySex.female,
          heightCm: 165,
          waistCm: 75,
          neckCm: 33,
        ),
        isNull,
      );
      expect(
        navyBodyFat(sex: NavySex.male, heightCm: 180, waistCm: 38, neckCm: 40),
        isNull,
      );
      expect(
        tapeEstimates(
          <LoggedWeighIn>[
            LoggedWeighIn(
              WeighIn(
                at: DateTime(2026, 12, 7, 8),
                kg: 82,
                waistCm: 90,
                neckCm: 38,
              ),
              id: 'a',
              createdAt: DateTime(2026, 12, 7, 8),
            ),
          ],
          sex: null,
          heightCm: 180,
        ),
        isEmpty,
      );
    });
  });

  test(
    'a stored weigh-in out of bounds reads as none; a measure as absent',
    () {
      expect(WeighIn.fromJson(<String, Object?>{'at': 1, 'kg': 900}), isNull);
      final WeighIn? w = WeighIn.fromJson(<String, Object?>{
        'at': 1,
        'kg': 82.456,
        'waistCm': 400,
        'neckCm': 38.04,
      });
      expect(w?.kg, 82.46);
      expect(w?.waistCm, isNull);
      expect(w?.neckCm, 38);
    },
  );

  test('a Health day with a weigh-in on it is left out of the series', () {
    final List<WeightPoint> s = weightSeries(
      <LoggedWeighIn>[_w('a', DateTime(2026, 12, 7, 8), 82)],
      <DateTime, double>{
        DateTime(2026, 12, 7): 81.6,
        DateTime(2026, 12, 8): 81.9,
      },
    );
    expect(
      <(double, bool)>[for (final WeightPoint p in s) (p.kg, p.health)],
      <(double, bool)>[(82, false), (81.9, true)],
    );
  });

  test('the trend moves half way to a new level in a week', () {
    final DateTime start = DateTime(2026, 11, 2, 8);
    final List<double> t = weightTrend(<WeightPoint>[
      WeightPoint(start, 80, health: false),
      WeightPoint(start.add(const Duration(days: 7)), 82, health: false),
    ]);
    expect(t.first, 80);
    expect(t.last, closeTo(81, 0.01));
  });

  test('weekly means count each Monday-to-Sunday week', () {
    final List<({DateTime weekStart, double meanKg, int count})> m =
        weeklyMeans(<LoggedWeighIn>[
          _w('a', DateTime(2026, 11, 30, 8), 82),
          _w('b', DateTime(2026, 12, 6, 8), 81),
          _w('c', DateTime(2026, 12, 7, 8), 80),
        ], today: DateTime(2026, 12, 9));
    expect(m.map((e) => (e.weekStart, e.meanKg, e.count)), <Object>[
      (DateTime(2026, 11, 30), 81.5, 2),
      (DateTime(2026, 12, 7), 80.0, 1),
    ]);
  });

  group('the weekly weigh-in notification', () {
    // Wednesday 9 December 2026.
    final DateTime now = DateTime(2026, 12, 9, 18);

    test('the next four Mondays at 08:00, by default', () {
      final List<TrainNotice> n = weighInNotices(
        const WeighInNoticeSetting(),
        weighIns: const <LoggedWeighIn>[],
        now: now,
      );
      expect(n.map((TrainNotice t) => t.at), <DateTime>[
        DateTime(2026, 12, 14, 8),
        DateTime(2026, 12, 21, 8),
        DateTime(2026, 12, 28, 8),
        DateTime(2027, 1, 4, 8),
      ]);
      expect(n.every((TrainNotice t) => isTrainPayload(t.payload)), isTrue);
      expect(n.map((TrainNotice t) => t.body).toSet(), <String>{
        WeighInNoticeCopy.body,
      });
    });

    test('not on a day already weighed, and none when switched off', () {
      final DateTime monday = DateTime(2026, 12, 14, 7);
      final List<TrainNotice> n = weighInNotices(
        const WeighInNoticeSetting(),
        weighIns: <LoggedWeighIn>[_w('a', monday, 82)],
        now: monday,
      );
      expect(n.first.at, DateTime(2026, 12, 21, 8));
      expect(
        weighInNotices(
          const WeighInNoticeSetting(on: false),
          weighIns: const <LoggedWeighIn>[],
          now: now,
        ),
        isEmpty,
      );
    });

    test('a tap or Log weight opens the sheet; Later does nothing', () {
      expect(
        nudgeActionFor(null, payload: weighInPayload),
        NudgeAction.weighIn,
      );
      expect(
        nudgeActionFor('weigh-in-log', payload: weighInPayload),
        NudgeAction.weighIn,
      );
      expect(nudgeActionFor('weigh-in-later', payload: weighInPayload), isNull);
    });
  });

  test('the coach gets the body block functions/coach_talk.test.js sends', () {
    expect(
      coachBodyJson(
        newestFirst: <LoggedWeighIn>[
          LoggedWeighIn(
            WeighIn(
              at: DateTime(2026, 12, 7, 8, 12),
              kg: 82.4,
              waistCm: 90,
              neckCm: 38,
            ),
            id: 'b',
            createdAt: DateTime(2026, 12, 7, 8, 12),
          ),
          _w('a', DateTime(2026, 11, 30, 8, 5), 83.1),
        ],
        today: DateTime(2026, 12, 9, 18),
        tape: BodyFatEstimate(
          pct: 19.93,
          at: DateTime(2026, 12, 7, 8, 12),
          method: BodyFatMethod.tape,
        ),
      ),
      <String, Object?>{
        'weighIns': <Object?>[
          <String, Object?>{
            'at': '2026-12-07T08:12',
            'kg': 82.4,
            'waistCm': 90.0,
            'neckCm': 38.0,
          },
          <String, Object?>{'at': '2026-11-30T08:05', 'kg': 83.1},
        ],
        'weeks': <Object?>[
          <String, Object?>{
            'weekStart': '2026-11-30',
            'meanKg': 83.1,
            'count': 1,
          },
          <String, Object?>{
            'weekStart': '2026-12-07',
            'meanKg': 82.4,
            'count': 1,
          },
        ],
        'fat': <Object?>[
          <String, Object?>{
            'pct': 19.9,
            'date': '2026-12-07',
            'method': 'tape',
          },
        ],
      },
    );
  });
}
