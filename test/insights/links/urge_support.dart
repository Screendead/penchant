import 'dart:math';

import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/link_streams.dart';

import 'synthetic_person.dart';

// What the urge and check-in comparisons' tests share: a made-up person with
// some of it changed, and the two measurements every comparison reports.

SyntheticPerson withChanged(
  SyntheticPerson p, {
  List<HabitUse>? uses,
  List<UrgeMoment>? urges,
  List<CheckInMoment>? checkIns,
}) => (
  uses: uses ?? p.uses,
  streams: InsightStreams(
    moods: p.streams.moods,
    food: p.streams.food,
    sessions: p.streams.sessions,
    weighIns: p.streams.weighIns,
    urges: urges ?? p.streams.urges,
    checkIns: checkIns ?? p.streams.checkIns,
    alcoholHabits: p.streams.alcoholHabits,
    caffeineHabits: p.streams.caffeineHabits,
  ),
  through: p.through,
);

LinkContext contextOf({
  required List<HabitUse> uses,
  required DateTime through,
  List<UrgeMoment> urges = const <UrgeMoment>[],
  List<CheckInMoment> checkIns = const <CheckInMoment>[],
}) => LinkContext(
  uses: uses,
  streams: InsightStreams(urges: urges, checkIns: checkIns),
  outcomes: OutcomeSeries.fromOutcomes(const <DailyOutcome>[]),
  from: personStart,
  through: through,
  hasHealth: false,
);

typedef NullShares = ({double under5, double cards, int tested, int people});

/// On [people] made-up people with no link, each passed through [change]:
/// the share of [run]'s p-values under 0.05, and the share of people shown a
/// card once its links are judged as a family. [change] draws from a
/// generator of its own, so one [seed] gives the same people with it and
/// without: the two results differ by what was changed and nothing else.
NullShares nullShares(
  int seed,
  List<Link> Function(LinkContext c) run, {
  SyntheticPerson Function(SyntheticPerson p, Random r)? change,
  int people = 1000,
}) {
  final Random r = Random(seed), changes = Random(seed + 1);
  int tested = 0, under5 = 0, withCard = 0;
  for (int k = 0; k < people; k++) {
    SyntheticPerson person = syntheticPerson(r);
    if (change != null) person = change(person, changes);
    final List<Link> judged = judgeLinks(run(contextFor(person))).links;
    for (final Link l in judged) {
      if (l.pValue case final double p) {
        tested++;
        if (p < 0.05) under5++;
      }
    }
    if (judged.any((Link l) => l.found)) withCard++;
  }
  return (
    under5: tested == 0 ? 0 : under5 / tested,
    cards: withCard / people,
    tested: tested,
    people: people,
  );
}

typedef Power = ({double found, double shown, int people});

/// On [people] made-up people each given a link by [plant]: how often
/// [run] shows a card for Wine in the planted direction, and the mean plain
/// difference its links state.
Power power(
  int seed,
  List<Link> Function(LinkContext c) run,
  SyntheticPerson Function(SyntheticPerson p, Random r) plant, {
  int people = 300,
}) {
  final Random r = Random(seed);
  int found = 0;
  double shown = 0;
  for (int k = 0; k < people; k++) {
    final SyntheticPerson person = plant(syntheticPerson(r), r);
    final Link wine = judgeLinks(
      run(contextFor(person)),
    ).links.singleWhere((Link l) => l.habitId == 'wine');
    if (wine.found && wine.effect! > 0) found++;
    shown += wine.shown ?? 0;
  }
  return (found: found / people, shown: shown / people, people: people);
}
