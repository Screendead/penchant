// What the coach is sent of weigh-ins and body fat (docs/fitness/
// coach-contract.md, `body`): Train's own data, sent as the food log is; a
// scale's body fat from Health only while the person shares Health at the
// words that name it.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/body/body_fat.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weight_trend.dart';

/// The latest weigh-ins the coach sees.
const int coachWeighIns = 8;

/// Weeks of weigh-in means the coach sees.
const int coachWeighInWeeks = 12;

double _one(double v) => double.parse(v.toStringAsFixed(1));

String _two(int n) => n.toString().padLeft(2, '0');

String _stamp(DateTime t) => '${dayKey(t)}T${_two(t.hour)}:${_two(t.minute)}';

/// [newestFirst] weigh-ins as the request's `body`; [tape] the latest Navy
/// estimate, [scale] Health's latest, already gated on its switch.
Map<String, Object?> coachBodyJson({
  required List<LoggedWeighIn> newestFirst,
  required DateTime today,
  BodyFatEstimate? tape,
  BodyFatEstimate? scale,
}) => <String, Object?>{
  'weighIns': <Map<String, Object?>>[
    for (final LoggedWeighIn w in newestFirst.take(coachWeighIns))
      <String, Object?>{
        'at': _stamp(w.at),
        'kg': _one(w.kg),
        'waistCm': ?w.entry.waistCm,
        'neckCm': ?w.entry.neckCm,
        'hipsCm': ?w.entry.hipsCm,
      },
  ],
  'weeks': <Map<String, Object?>>[
    for (final w in weeklyMeans(
      newestFirst,
      today: startOfDay(today),
      weeks: coachWeighInWeeks,
    ))
      <String, Object?>{
        'weekStart': dayKey(w.weekStart),
        'meanKg': _one(w.meanKg),
        'count': w.count.clamp(1, 100),
      },
  ],
  'fat': <Map<String, Object?>>[
    // The server refuses the whole request over a figure past its 2 to 60.
    for (final BodyFatEstimate e in <BodyFatEstimate>[?tape, ?scale])
      if (e.pct >= 2 && e.pct <= 60)
        <String, Object?>{
          'pct': _one(e.pct),
          'date': dayKey(e.at),
          'method': e.method.name,
        },
  ],
};
