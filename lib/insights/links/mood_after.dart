// The day's mood the day after a habit, and after more of it: the wheel's
// mood through the page's own machinery, on a series the page never sees
// (docs/design/mood/stage-2.md, section 5.1).

import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_recorder.dart';
import 'package:tracker/insights/insights_report.dart' show noiseShare;
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_week.dart';
import 'package:tracker/insights/links/mood_base.dart';
import 'package:tracker/insights/links/mood_copy.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

const String moodAfterUseId = 'mood.after.use';
const String moodAfterAmountId = 'mood.after.amount';

const String _stateOfMind = 'your State of Mind logs in Apple Health';

/// The id of the condition that holds the mood on the habit's own day.
const String moodThatDayConditionId = 'moodThatDay';

const LinkTest moodAfterUse = LinkTest(
  id: moodAfterUseId,
  run: _afterUse,
  words: moodAfterUseWords,
  echoes: <LinkEcho>[
    (
      subject: valenceSubject,
      metricId: 'moodValence',
      kind: InsightKind.use,
      source: _stateOfMind,
    ),
  ],
);

const LinkTest moodAfterAmount = LinkTest(
  id: moodAfterAmountId,
  run: _afterAmount,
  words: moodAfterAmountWords,
  echoes: <LinkEcho>[
    (
      subject: valenceSubject,
      metricId: 'moodValence',
      kind: InsightKind.dose,
      source: _stateOfMind,
    ),
  ],
);

List<Link> _afterUse(LinkContext c) => _after(c, moodAfterUseId, amount: false);

List<Link> _afterAmount(LinkContext c) =>
    _after(c, moodAfterAmountId, amount: true);

/// The mood of each day before [id] on it: the mean of [series]' logs at
/// drawn moments before the day's first use, or on a day without the habit
/// before the time its first use usually comes (the median over its span).
/// A day with no such log has no value, nor has a day whose uses were
/// caught up later, and a habit with no timed use has none at all.
///
/// The day-after comparisons read both days this way. A feeling the habit
/// brings on its own day (a lift after the first glass) is no part of the
/// day before it, and the next day's own use is no part of the day after.
Map<DateTime, double> moodBeforeHabit(
  LinkContext c,
  MoodSeries series,
  String id,
) {
  final List<DateTime> span = habitSpan(c, id);
  final List<double> firsts = <double>[
    for (final DateTime d in span)
      if (c.habits.firstUseMinutes(id, d) case final int minute)
        minute.toDouble(),
  ];
  if (firsts.isEmpty) return const <DateTime, double>{};
  final double usual = median(firsts);
  final Map<DateTime, double> before = <DateTime, double>{};
  for (final DateTime d in <DateTime>[...span, addDays(span.last, 1)]) {
    final List<({int minute, double value})>? logs = series.logs[d];
    if (logs == null) continue;
    final double? until = switch (c.habits.firstUseMinutes(id, d)) {
      final int first => first.toDouble(),
      null => c.habits.lateDayTotal(id, d) > 0 ? null : usual,
    };
    if (until == null) continue;
    final List<double> values = <double>[
      for (final ({int minute, double value}) log in logs)
        if (log.minute < until) log.value,
    ];
    if (values.isNotEmpty) before[d] = mean(values);
  }
  return before;
}

/// The days of [before] whose day before has a value too, each with how far
/// that earlier value sat from its own weekday's usual: the rows a day-after
/// comparison is made on, and the column it holds.
///
/// A mood carries over from day to day, and a low day can be why the habit
/// was used. Without the habit's own day held, the day after a use is less
/// pleasant for that alone, and the card would say the habit came first.
/// Less its weekday's usual, because a Saturday's lift is not carried into
/// Sunday, and a habit of the weekend would be charged with the difference.
Map<DateTime, double> moodThatDay(Map<DateTime, double> before) {
  final Map<int, double> usual = usualByWeekday(before);
  return <DateTime, double>{
    for (final DateTime d in before.keys)
      if (addDays(d, -1) case final DateTime earlier)
        if (before[earlier] case final double mood)
          d: mood - usual[earlier.weekday]!,
  };
}

// The outcome's id is this file's own: the series exists only inside these
// calls, so the page's family (which names Health's `moodValence`) never
// holds it. The series is one habit's (what came before it each day), so
// the machinery runs once a habit and only that habit's result is kept.
List<Link> _after(LinkContext c, String test, {required bool amount}) {
  final List<Link> links = <Link>[];
  for (final MoodSeries series in moodSeries(c)) {
    final double? floor = series.floor;
    for (final String id in c.habitIds) {
      if (floor == null) {
        links.add(
          series.refusal(
            test: test,
            habitId: id,
            direction: LinkDirection.afterHabit,
          )!,
        );
        continue;
      }
      final String metricId = 'wheel.${series.subject}';
      final Map<DateTime, double> before = moodBeforeHabit(c, series, id);
      final Map<DateTime, double> thatDay = moodThatDay(before);
      // The part of a day before the habit rests on fewer logs than the
      // whole day and so scatters more: the floor is its own spread's when
      // that is the larger, or noise would clear the day's floor too often.
      final double own = before.length < minMoodStreamDays
          ? floor
          : max(
              floor,
              noiseShare * sqrt(sampleVariance(before.values.toList())),
            );
      final OutcomeSeries outcomes = OutcomeSeries.fromOutcomes(<DailyOutcome>[
        for (final DateTime d in thatDay.keys)
          DailyOutcome(date: d, metricId: metricId, value: before[d]!),
      ]);
      final List<DayCondition> conditions = <DayCondition>[
        ...c.conditions,
        usualOnWeekday(before, from: c.from, through: c.through),
        DayCondition.measure(id: moodThatDayConditionId, value: thatDay),
      ];
      final List<HabitInsight> insights = amount
          ? doseFollows(
              habits: c.habits,
              outcomes: outcomes,
              metricId: metricId,
              from: c.from,
              through: c.through,
              gates: c.gates,
              conditions: conditions,
            )
          : whatFollows(
              habits: c.habits,
              outcomes: outcomes,
              metricId: metricId,
              from: c.from,
              through: c.through,
              gates: c.gates,
              conditions: conditions,
            );
      final HabitInsight insight = insights.singleWhere(
        (HabitInsight i) => i.habitId == id,
      );
      links.add(
        linkOfInsight(
          insight,
          test: test,
          subject: series.subject,
          direction: LinkDirection.afterHabit,
          floor: own,
          mustHold: const <String>{weekdayConditionId, moodThatDayConditionId},
          figures: <String, double>{
            ...series.figures,
            othersHeldFigure: _othersHeld(
              c,
              id,
              thatDay,
              amount: amount,
            ).toDouble(),
          },
          checks: <TraceGate>[
            series.gate,
            ...?insightsRecorder?.gatesOf(insight),
          ],
        ),
      );
    }
  }
  return links;
}

// How many other habits have a week of days with and without them among the
// days compared, which is when the machinery holds one fixed: for the card's
// words, which must not claim more.
int _othersHeld(
  LinkContext c,
  String id,
  Map<DateTime, double> thatDay, {
  required bool amount,
}) {
  final List<DateTime> days = <DateTime>[
    for (final DateTime d in habitSpan(c, id))
      if (thatDay.containsKey(addDays(d, 1)) &&
          (!amount || c.habits.lateDayTotal(id, d) > 0))
        d,
  ];
  int held = 0;
  for (final String other in c.habits.habitIds) {
    if (other == id) continue;
    final int on = days
        .where((DateTime d) => c.habits.total(other, d) > 0)
        .length;
    if (on >= c.gates.minExposedDays &&
        days.length - on >= c.gates.minUnexposedDays) {
      held++;
    }
  }
  return held;
}
