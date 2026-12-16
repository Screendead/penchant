// The day's mood on the day before, against whether the habit is used the
// next day (docs/design/mood/stage-2.md, section 5.1).

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/insights_recorder.dart' show TraceGate;
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/mood_base.dart';
import 'package:tracker/insights/links/mood_copy.dart';
import 'package:tracker/insights/stats.dart';

const String moodBeforeDayId = 'mood.before.day';

const LinkTest moodBeforeDay = LinkTest(
  id: moodBeforeDayId,
  run: _beforeDay,
  words: moodBeforeDayWords,
);

List<Link> _beforeDay(LinkContext c) => <Link>[
  for (final MoodSeries series in moodSeries(c))
    for (final String id in c.habitIds)
      series.refusal(
            test: moodBeforeDayId,
            habitId: id,
            direction: LinkDirection.beforeHabit,
          ) ??
          _habit(c, series, id),
];

// Rows are the days d of the habit's span whose day before and day before
// that both have a mood. The response is the mood on d - 1 and the column
// judged whether the habit is used on d, so nothing on the right of the
// model comes after the mood it explains except that one column.
Link _habit(LinkContext c, MoodSeries series, String id) {
  final List<DateTime> span = habitSpan(c, id);
  final Map<int, double> usualUse = usualUseByWeekday(c, id, span);
  final List<DateTime> days = <DateTime>[];
  final List<double> y = <double>[], earlier = <double>[];
  for (final DateTime d in span) {
    final double? before = series.days[addDays(d, -1)];
    final double? twoBefore = series.days[addDays(d, -2)];
    if (before == null || twoBefore == null) continue;
    days.add(d);
    y.add(before);
    earlier.add(twoBefore);
  }
  final List<double> x = <double>[
    for (final DateTime d in days) c.habits.lateDayTotal(id, d) > 0 ? 1 : 0,
  ];
  final int exposed = x.where((double v) => v == 1).length;
  final List<TraceGate> checks = <TraceGate>[
    series.gate,
    TraceGate(
      'days',
      days.length >= c.gates.minDays,
      value: days.length,
      limit: c.gates.minDays,
    ),
    TraceGate(
      'withDays',
      exposed >= c.gates.minExposedDays,
      value: exposed,
      limit: c.gates.minExposedDays,
    ),
    TraceGate(
      'withoutDays',
      days.length - exposed >= c.gates.minUnexposedDays,
      value: days.length - exposed,
      limit: c.gates.minUnexposedDays,
    ),
  ];
  Link link({LinkRefusal? refusal, MoodJudged? judged}) => Link(
    test: moodBeforeDayId,
    habitId: id,
    subject: series.subject,
    direction: LinkDirection.beforeHabit,
    units: days.length,
    exposed: exposed,
    effect: judged?.effect,
    interval: judged?.interval,
    pValue: judged?.pValue,
    floor: series.floor,
    figures: <String, double>{
      ...series.figures,
      othersHeldFigure: (judged?.others ?? 0).toDouble(),
    },
    refusal: refusal ?? judged?.refusal,
    checks: <TraceGate>[...checks, ...?judged?.checks],
  );

  if (checks.any((TraceGate g) => g.pass == false)) {
    return link(refusal: LinkRefusal.tooFewDays);
  }
  final List<double> amountBefore = <double>[
    for (final DateTime d in days) c.habits.lateDayTotal(id, addDays(d, -1)),
  ];
  return link(
    judged: judgeMoodColumn(
      days: days,
      y: y,
      x: x,
      fixed: <List<double>>[
        <double>[for (final double a in amountBefore) a > 0 ? 1 : 0],
        if (sampleVariance(amountBefore.where((double a) => a > 0).toList()) >
            1e-12)
          amountBefore,
        earlier,
        <double>[for (final DateTime d in days) usualUse[d.weekday]!],
        <double>[
          for (final DateTime d in days) series.usual[addDays(d, -1).weekday]!,
        ],
      ],
      others: otherHabitsUse(c, id, days, offset: -1),
      gates: c.gates,
    ),
  );
}
