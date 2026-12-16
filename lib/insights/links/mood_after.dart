// The day's mood the day after a habit, and after more of it: the wheel's
// mood through the page's own machinery, on a series the page never sees
// (docs/design/mood/stage-2.md, section 5.1).

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_recorder.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_week.dart';
import 'package:tracker/insights/links/mood_base.dart';
import 'package:tracker/insights/links/mood_copy.dart';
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

/// The days of [series] whose day before has a mood too, each with how far
/// that earlier mood sat from its own weekday's usual: the rows a day-after
/// comparison is made on, and the column it holds.
///
/// A mood carries over from day to day, and a low day can be why the habit
/// was used. Without the habit's own day held, the day after a use is less
/// pleasant for that alone, and the card would say the habit came first.
/// Less its weekday's usual, because a Saturday's lift is not carried into
/// Sunday, and a habit of the weekend would be charged with the difference.
Map<DateTime, double> moodThatDay(MoodSeries series) => <DateTime, double>{
  for (final DateTime d in series.days.keys)
    if (addDays(d, -1) case final DateTime before)
      if (series.days[before] case final double mood)
        d: mood - series.usual[before.weekday]!,
};

// The outcome's id is this file's own: the series exists only inside these
// calls, so the page's family (which names Health's `moodValence`) never
// holds it.
List<Link> _after(LinkContext c, String test, {required bool amount}) {
  final List<Link> links = <Link>[];
  for (final MoodSeries series in moodSeries(c)) {
    if (series.floor case final double floor) {
      final String metricId = 'wheel.${series.subject}';
      final Map<DateTime, double> thatDay = moodThatDay(series);
      final OutcomeSeries outcomes = OutcomeSeries.fromOutcomes(<DailyOutcome>[
        for (final DateTime d in thatDay.keys)
          DailyOutcome(date: d, metricId: metricId, value: series.days[d]!),
      ]);
      final List<DayCondition> conditions = <DayCondition>[
        ...c.conditions,
        usualOnWeekday(series.days, from: c.from, through: c.through),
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
      for (final HabitInsight insight in insights) {
        if (!c.habitIds.contains(insight.habitId)) continue;
        links.add(
          linkOfInsight(
            insight,
            test: test,
            subject: series.subject,
            direction: LinkDirection.afterHabit,
            floor: floor,
            mustHold: const <String>{
              weekdayConditionId,
              moodThatDayConditionId,
            },
            figures: <String, double>{
              ...series.figures,
              othersHeldFigure: _othersHeld(
                c,
                insight.habitId,
                series,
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
    } else {
      for (final String id in c.habitIds) {
        links.add(
          series.refusal(
            test: test,
            habitId: id,
            direction: LinkDirection.afterHabit,
          )!,
        );
      }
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
  MoodSeries series, {
  required bool amount,
}) {
  final List<DateTime> days = <DateTime>[
    for (final DateTime d in habitSpan(c, id))
      if (series.days.containsKey(d) &&
          series.days.containsKey(addDays(d, 1)) &&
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
