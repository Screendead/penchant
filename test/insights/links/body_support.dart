import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/body_days.dart';
import 'package:tracker/insights/links/body_links.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/link_streams.dart';

import 'synthetic_person.dart';

// What the food, training and weight simulations share: one comparison run
// alone on many made-up people, and the ways a person is changed to carry a
// confound or a planted effect.

LinkTest bodyTest(String id) =>
    bodyLinkTests.firstWhere((LinkTest t) => t.id == id);

Link linkOf(List<Link> links, String habit) =>
    links.singleWhere((Link l) => l.habitId == habit);

/// The links of the comparison called [id], unjudged.
List<Link> runBody(String id, LinkContext c) => bodyTest(id).run(c);

double normal(Random r) =>
    sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());

/// What one comparison did over many people: of its p-values, the share
/// under 0.05, and under 0.005, where a family of some twenty comparisons
/// draws its line; of the people, the share shown a card once the comparison
/// is judged as a family alone; and why the rest were refused.
class Measured {
  int people = 0, tested = 0, under5 = 0, underHalf = 0, withCard = 0;
  final Map<String, int> refusals = <String, int>{};

  /// For one habit, how often it was found, and found the planted way round.
  int found = 0;

  double get falseShare => tested == 0 ? 0 : under5 / tested;
  double get tailShare => tested == 0 ? 0 : underHalf / tested;
  double get cardShare => people == 0 ? 0 : withCard / people;
  double get foundShare => people == 0 ? 0 : found / people;

  /// [context]'s links of [test], judged alone. [habit] and [sign] say which
  /// link a power run counts.
  List<Link> add(
    LinkTest test,
    LinkContext context, {
    String habit = 'snack',
    int sign = 1,
  }) {
    final List<Link> links = streamsReport(
      context,
      tests: <LinkTest>[test],
    ).links;
    people++;
    for (final Link l in links) {
      if (l.pValue case final double p) {
        tested++;
        if (p < 0.05) under5++;
        if (p < 0.005) underHalf++;
      }
      final String why = l.refusal?.name ?? 'found';
      refusals[why] = (refusals[why] ?? 0) + 1;
      if (l.found && l.habitId == habit && (l.effect ?? 0) * sign > 0) {
        found++;
      }
    }
    if (links.any((Link l) => l.found)) withCard++;
    return links;
  }

  @override
  String toString() =>
      'people $people, p-values $tested, under 5% '
      '${falseShare.toStringAsFixed(4)}, under 0.5% '
      '${tailShare.toStringAsFixed(4)}, people with a card '
      '${cardShare.toStringAsFixed(4)}, verdicts $refusals';
}

/// Prints what each comparison of [got] did, then holds each to its lines:
/// of its p-values at most about 6% under 0.05, and a card for at most one
/// person in ten. [leastTested] is the fewest p-values the shares may rest
/// on.
void expectNull(String label, Map<String, Measured> got, int leastTested) {
  for (final MapEntry<String, Measured> e in got.entries) {
    // ignore: avoid_print
    print('$label ${e.key}: ${e.value}');
  }
  for (final MapEntry<String, Measured> e in got.entries) {
    expect(e.value.tested, greaterThan(leastTested), reason: e.key);
    expect(e.value.falseShare, lessThan(0.06), reason: e.key);
    expect(e.value.cardShare, lessThanOrEqualTo(0.10), reason: e.key);
  }
}

/// [people] made-up people from [make], each comparison of [ids] run alone
/// on each.
Map<String, Measured> measure(
  List<String> ids,
  int people,
  LinkContext Function() make,
) {
  final Map<String, Measured> got = <String, Measured>{
    for (final String id in ids) id: Measured(),
  };
  for (int p = 0; p < people; p++) {
    final LinkContext c = make();
    for (final String id in ids) {
      got[id]!.add(bodyTest(id), c);
    }
  }
  return got;
}

/// The day's meals of [p], less the items counted as [beside].
Map<DateTime, FoodDay> mealsOf(SyntheticPerson p, {String beside = ''}) =>
    foodDays(
      p.streams.food,
      through: p.through,
      leaveOut: (FoodItem item) => foodCountsAs(item, beside),
    );

/// The days of [values] above the person's usual.
Set<DateTime> aboveUsual(Map<DateTime, double> values) {
  final double cut = usualCut(values.values.toList(), least: 7);
  return <DateTime>{
    for (final MapEntry<DateTime, double> e in values.entries)
      if (e.value > cut) e.key,
  };
}

InsightStreams streamsWith(
  InsightStreams s, {
  List<FoodItem>? food,
  List<SessionMoment>? sessions,
  List<WeightMoment>? weighIns,
  List<String>? alcoholHabits,
  List<String>? caffeineHabits,
}) => InsightStreams(
  moods: s.moods,
  food: food ?? s.food,
  sessions: sessions ?? s.sessions,
  weighIns: weighIns ?? s.weighIns,
  urges: s.urges,
  checkIns: s.checkIns,
  alcoholHabits: alcoholHabits ?? s.alcoholHabits,
  caffeineHabits: caffeineHabits ?? s.caffeineHabits,
);

SyntheticPerson personWith(
  SyntheticPerson p, {
  List<HabitUse>? uses,
  InsightStreams? streams,
}) => (uses: uses ?? p.uses, streams: streams ?? p.streams, through: p.through);

bool heavyDay(DateTime day) =>
    day.weekday == DateTime.friday || day.weekday == DateTime.saturday;

/// [p] with a use of [habit] added, with chance [chance], on each of [days]
/// that has none: the share of those days with a use rises by [chance] of
/// the share without one.
SyntheticPerson plantUse(
  SyntheticPerson p,
  Random r,
  Iterable<DateTime> days, {
  String habit = 'snack',
  required double chance,
}) {
  final Set<DateTime> used = <DateTime>{
    for (final HabitUse u in p.uses)
      if (u.habitId == habit) u.day,
  };
  return personWith(
    p,
    uses: <HabitUse>[
      ...p.uses,
      for (final DateTime d in days)
        if (!used.contains(d) && r.nextDouble() < chance)
          HabitUse(
            habitId: habit,
            at: DateTime(d.year, d.month, d.day, 15, 30),
            amount: 1,
          ),
    ],
  );
}

/// The days [habit] was used on, as a use's day counts.
Set<DateTime> useDays(SyntheticPerson p, String habit) => <DateTime>{
  for (final HabitUse u in p.uses)
    if (u.habitId == habit) u.day,
};

/// [p] with Snack on the heavy days too: a use added on four in five of the
/// Fridays and Saturdays without one, so that Snack carries the week Wine
/// has and both habits meet a confound that runs through the week.
SyntheticPerson weekendSnack(SyntheticPerson p, Random r) => plantUse(
  p,
  r,
  daysFrom(personStart, p.through).where(heavyDay),
  chance: 0.8,
);

/// [p] with every use of [habit] on day k dropped unless a draw falls under
/// [keep] of k: the habit thinned over time.
SyntheticPerson thinned(
  SyntheticPerson p,
  Random r,
  String habit,
  double Function(int k) keep,
) {
  final Map<DateTime, bool> kept = <DateTime, bool>{};
  return personWith(
    p,
    uses: <HabitUse>[
      for (final HabitUse u in p.uses)
        if (u.habitId != habit ||
            kept.putIfAbsent(
              u.day,
              () => r.nextDouble() < keep(daysBetween(personStart, u.day)),
            ))
          u,
    ],
  );
}

/// A night's sleep onset for each day of [p], dated on the day it ends, in
/// minutes after the noon before: about 23:00, [lateBy] minutes later on
/// Friday and Saturday nights.
List<DailyOutcome> nights(SyntheticPerson p, Random r, {double lateBy = 0}) =>
    <DailyOutcome>[
      for (final DateTime d in daysFrom(personStart, p.through))
        DailyOutcome(
          date: addDays(d, 1),
          metricId: 'sleepOnset',
          value: 660 + (heavyDay(d) ? lateBy : 0) + 40 * normal(r),
        ),
    ];
