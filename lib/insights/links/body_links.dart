// The streams family's food, training and weight comparisons
// (docs/design/mood/stage-2.md, "Food, training and weight"). Owned by the
// food, training and weight piece; where it departs from the contract, and
// what its simulations measured, is in docs/design/mood/stage-2-body.md.

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/body_days.dart';
import 'package:tracker/insights/links/body_judge.dart';
import 'package:tracker/insights/links/body_words.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/what_follows.dart' show sleepOnsetId;

const List<LinkTest> bodyLinkTests = <LinkTest>[
  LinkTest(id: foodDayCaffeineId, run: _caffeineDay, words: bodyWords),
  LinkTest(id: foodDayAlcoholId, run: _alcoholDay, words: bodyWords),
  LinkTest(id: foodDayEnergyId, run: _energyDay, words: bodyWords),
  LinkTest(id: foodDayLastMealId, run: _lastMealDay, words: bodyWords),
  LinkTest(id: foodAfterEnergyId, run: _energyAfter, words: bodyWords),
  LinkTest(id: trainingDaySessionId, run: _sessionDay, words: bodyWords),
  LinkTest(id: trainingDayEffortId, run: _effortDay, words: bodyWords),
  LinkTest(id: trainingAfterEffortId, run: _effortAfter, words: bodyWords),
  LinkTest(id: weightDayTrendId, run: _trendDay, words: bodyWords),
  LinkTest(id: weightAfterScaleId, run: _scaleAfter, words: bodyWords),
];

/// The fewest days with a session done before a habit is set against them.
const int minSessionDays = 14;

/// The fewest weigh-ins before a habit is set against their trend.
const int minWeighIns = 14;

/// The smallest difference in a session's effort worth showing, in points of
/// Borg's 6 to 20 scale.
const double effortFloor = 1;

/// The smallest difference on the scale worth showing, in kilograms.
const double scaleFloorKg = 0.2;

// The day's meals as [habitId] is set against them: an item that is also an
// entry of the habit is that entry, not something beside it.
Map<DateTime, FoodDay> _mealsBeside(LinkContext c, String habitId) => foodDays(
  c.streams.food,
  through: c.through,
  leaveOut: (FoodItem item) => foodCountsAs(item, habitId),
);

Map<String, double> _leftOut(LinkContext c, String habitId) {
  final DateTime through = startOfDay(c.through);
  return <String, double>{
    leftOutFigure: c.streams.food
        .where(
          (FoodItem item) =>
              foodCountsAs(item, habitId) &&
              !startOfDay(item.day).isAfter(through),
        )
        .length
        .toDouble(),
  };
}

// One amount logged with meals against each habit but those of [same]: a
// habit that is the substance would be set against itself logged twice.
List<Link> _amountDay(
  LinkContext c, {
  required String test,
  required String subject,
  required double Function(FoodDay day) amount,
  required List<String> same,
}) => <Link>[
  for (final String id in c.habitIds)
    if (!same.contains(id))
      sameDayLink(
        c,
        test: test,
        subject: subject,
        habitId: id,
        values: <DateTime, double>{
          for (final MapEntry<DateTime, FoodDay> d in _mealsBeside(
            c,
            id,
          ).entries)
            d.key: amount(d.value),
        },
        cut: true,
        anyDays: bodyStreamMinDays,
        figures: _leftOut(c, id),
      ),
];

List<Link> _caffeineDay(LinkContext c) => _amountDay(
  c,
  test: foodDayCaffeineId,
  subject: 'caffeine',
  amount: (FoodDay day) => day.caffeineMg,
  same: c.streams.caffeineHabits,
);

List<Link> _alcoholDay(LinkContext c) => _amountDay(
  c,
  test: foodDayAlcoholId,
  subject: 'alcohol',
  amount: (FoodDay day) => day.alcoholG,
  same: c.streams.alcoholHabits,
);

List<Link> _energyDay(LinkContext c) => <Link>[
  for (final String id in c.habitIds)
    sameDayLink(
      c,
      test: foodDayEnergyId,
      subject: 'energy',
      habitId: id,
      values: <DateTime, double>{
        for (final MapEntry<DateTime, FoodDay> d in _mealsBeside(c, id).entries)
          if (d.value.kcal case final double kcal) d.key: kcal,
      },
      cut: true,
      figures: _leftOut(c, id),
    ),
];

// Minutes from each day's last timed meal to the sleep that followed,
// negated so that more is closer to bed. Health dates a night's onset on the
// day it ends, in minutes after the noon before, which is the meal's day's.
Map<DateTime, double> _closerToBed(
  LinkContext c,
  String habitId,
) => <DateTime, double>{
  for (final MapEntry<DateTime, FoodDay> d in _mealsBeside(c, habitId).entries)
    if (d.value.lastMinutes case final int meal)
      if (c.outcomes.value(sleepOnsetId, addDays(d.key, 1))
          case final double onset when onset >= 0 && onset <= 1440)
        if (720 + onset - meal >= 0) d.key: -(720 + onset - meal),
};

List<Link> _lastMealDay(LinkContext c) {
  final bool nights = c.hasHealth && c.outcomes.days(sleepOnsetId).isNotEmpty;
  return <Link>[
    for (final String id in c.habitIds)
      if (!nights)
        Link(
          test: foodDayLastMealId,
          habitId: id,
          subject: 'lastMeal',
          direction: LinkDirection.sameDay,
          units: 0,
          exposed: 0,
          refusal: LinkRefusal.needsHealth,
        )
      else
        sameDayLink(
          c,
          test: foodDayLastMealId,
          subject: 'lastMeal',
          habitId: id,
          values: _closerToBed(c, id),
          cut: true,
          showCut: false,
          figures: _leftOut(c, id),
        ),
  ];
}

// Items counted as no habit: tomorrow's glass with dinner is tomorrow's use,
// and use comes in runs.
List<Link> _energyAfter(LinkContext c) => afterLinks(
  c,
  test: foodAfterEnergyId,
  subject: 'energy',
  series: <DateTime, double>{
    for (final MapEntry<DateTime, FoodDay> d in foodDays(
      c.streams.food,
      through: c.through,
      leaveOut: (FoodItem item) => item.countsAs.isNotEmpty,
    ).entries)
      if (d.value.kcal case final double kcal) d.key: kcal,
  },
);

List<Link> _sessionDay(LinkContext c) {
  final SessionDays s = sessionDays(c.streams.sessions, through: c.through);
  final DateTime? first = s.first, last = s.last;
  final Map<DateTime, double> values = <DateTime, double>{
    if (first != null && last != null)
      for (final DateTime d in daysFrom(first, last))
        d: s.done.contains(d) ? 1 : 0,
  };
  return <Link>[
    for (final String id in c.habitIds)
      sameDayLink(
        c,
        test: trainingDaySessionId,
        subject: 'session',
        habitId: id,
        values: values,
        cut: false,
        minHigh: minSessionDays,
      ),
  ];
}

List<Link> _effortDay(LinkContext c) {
  final Map<DateTime, double> effort = sessionDays(
    c.streams.sessions,
    through: c.through,
  ).doneEffort;
  return <Link>[
    for (final String id in c.habitIds)
      sameDayLink(
        c,
        test: trainingDayEffortId,
        subject: 'effort',
        habitId: id,
        values: effort,
        cut: true,
      ),
  ];
}

List<Link> _effortAfter(LinkContext c) => afterLinks(
  c,
  test: trainingAfterEffortId,
  subject: 'effort',
  series: sessionDays(c.streams.sessions, through: c.through).effort,
  minFloor: effortFloor,
);

List<Link> _trendDay(LinkContext c) {
  final WeightDays w = weightDays(c.streams.weighIns, through: c.through);
  final Map<DateTime, double> rising = <DateTime, double>{
    for (final MapEntry<DateTime, double> d in w.trend.entries)
      if (w.trend[addDays(d.key, -7)] case final double before)
        d.key: d.value > before ? 1 : 0,
  };
  return <Link>[
    for (final String id in c.habitIds)
      sameDayLink(
        c,
        test: weightDayTrendId,
        subject: 'trend',
        habitId: id,
        values: rising,
        cut: false,
        stream: (have: w.weighIns, need: minWeighIns),
      ),
  ];
}

List<Link> _scaleAfter(LinkContext c) => afterLinks(
  c,
  test: weightAfterScaleId,
  subject: 'scale',
  series: weightDays(c.streams.weighIns, through: c.through).morning,
  minFloor: scaleFloorKg,
);
