import 'dart:math';

import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/mood_links.dart';

import 'synthetic_person.dart';

// What the mood comparisons' simulations share: the made-up person with a
// mood stream changed (a confound made stronger, or a link planted), and the
// two measurements every comparison reports.

double _clamp(double v) => v < -1 ? -1 : (v > 1 ? 1 : v);

/// [m] with its place on the wheel moved, kept on the wheel.
MoodMoment moved(MoodMoment m, {double valence = 0, double energy = 0}) => (
  at: m.at,
  day: m.day,
  valence: _clamp(m.valence + valence),
  energy: _clamp(m.energy + energy),
  source: m.source,
  overall: m.overall,
  habitId: m.habitId,
  odds: m.odds,
  promptedAt: m.promptedAt,
);

/// [p] with [moods] for its mood stream and every other stream as it was.
SyntheticPerson withMoods(SyntheticPerson p, List<MoodMoment> moods) => (
  uses: p.uses,
  streams: InsightStreams(
    moods: moods,
    food: p.streams.food,
    sessions: p.streams.sessions,
    weighIns: p.streams.weighIns,
    urges: p.streams.urges,
    checkIns: p.streams.checkIns,
    alcoholHabits: p.streams.alcoholHabits,
    caffeineHabits: p.streams.caffeineHabits,
  ),
  through: p.through,
);

/// [p] with every mood log changed by [change], which is given the person's
/// habits by day.
SyntheticPerson changed(
  SyntheticPerson p,
  MoodMoment Function(MoodMoment m, DailyHabitSeries habits) change,
) {
  final DailyHabitSeries habits = DailyHabitSeries.fromUses(p.uses);
  return withMoods(p, <MoodMoment>[
    for (final MoodMoment m in p.streams.moods) change(m, habits),
  ]);
}

/// A week more than twice as strong as the made-up person's, and in both
/// subjects: Fridays and Saturdays, Wine's days, another 0.3 up.
SyntheticPerson strongerWeek(SyntheticPerson p) => changed(p, (
  MoodMoment m,
  DailyHabitSeries _,
) {
  final bool weekend =
      m.day.weekday == DateTime.friday || m.day.weekday == DateTime.saturday;
  return weekend ? moved(m, valence: 0.3, energy: 0.3) : m;
});

/// A day that falls away more than twice as fast as the made-up person's,
/// and in both subjects: another 0.6 down from 09:00 to 21:00.
SyntheticPerson steeperDay(SyntheticPerson p) =>
    changed(p, (MoodMoment m, DailyHabitSeries _) {
      final double fall = -0.6 * (m.at.hour * 60 + m.at.minute - 540) / 720;
      return moved(m, valence: fall, energy: fall);
    });

typedef NullShares = ({double under5, double cards, int tested, int people});

/// The most of a comparison's p-values that may fall under 0.05 where there
/// is no link, as the family's own null run allows
/// (link_family_null_test.dart): 0.05, and what a few thousand p-values can
/// measure it by.
const double under5Line = 0.07;

/// [test] alone on [people] made-up people with no link: the share of its
/// p-values under 0.05, and the share of people it shows a card once its
/// links are judged as a family.
NullShares nullShares(
  LinkTest test,
  int seed, {
  required int people,
  int checkInsPerDay = 3,
  SyntheticPerson Function(SyntheticPerson p)? change,
}) {
  final Random r = Random(seed);
  int tested = 0, under5 = 0, withCard = 0;
  for (int k = 0; k < people; k++) {
    final SyntheticPerson made = syntheticPerson(
      r,
      checkInsPerDay: checkInsPerDay,
    );
    final List<Link> links = runLinkTests(
      contextFor(change == null ? made : change(made)),
      tests: <LinkTest>[test],
    );
    for (final Link l in links) {
      if (l.pValue case final double p) {
        tested++;
        if (p < 0.05) under5++;
      }
    }
    if (judgeLinks(links).links.any((Link l) => l.found)) withCard++;
  }
  return (
    under5: tested == 0 ? 0 : under5 / tested,
    cards: withCard / people,
    tested: tested,
    people: people,
  );
}

/// How often [test] shows a card for [habit] and [subject] on [people]
/// made-up people changed by [plant], judged among every mood comparison as
/// the page would judge them, and the mean floor it had to clear.
({double found, double floor}) power(
  LinkTest test,
  int seed, {
  required String habit,
  required String subject,
  required int people,
  int checkInsPerDay = 3,
  required SyntheticPerson Function(SyntheticPerson p) plant,
}) {
  final Random r = Random(seed);
  int found = 0;
  double floors = 0;
  for (int k = 0; k < people; k++) {
    final StreamsReport report = streamsReport(
      contextFor(plant(syntheticPerson(r, checkInsPerDay: checkInsPerDay))),
      tests: moodLinkTests,
    );
    final Link link = report.links.singleWhere(
      (Link l) =>
          l.test == test.id && l.habitId == habit && l.subject == subject,
    );
    if (link.found) found++;
    floors += link.floor ?? 0;
  }
  return (found: found / people, floor: floors / people);
}

/// What identifies a link's result, for tests that a change to the streams
/// changed nothing.
String resultOf(Link l) =>
    '${l.test} ${l.habitId} ${l.subject} ${l.units} ${l.exposed} '
    '${l.effect} ${l.pValue} ${l.refusal?.name}';
