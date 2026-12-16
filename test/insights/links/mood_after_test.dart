import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/mood_after.dart';
import 'package:tracker/insights/links/mood_base.dart';

import 'mood_people.dart';
import 'synthetic_person.dart';

// The made-up person's mood has no link with any habit, so every card is
// false. Wine and mood share a week, mood carries over from day to day, and
// Wine comes in runs. The figures are measured, never tuned
// (docs/design/mood/stage-2-mood.md holds them).

// Wine's link with [subject] the day after, over [people] made-up people
// from [person]: the share shown a card when the comparison is judged alone,
// and the mean difference fitted.
({double cards, double effect}) _afterWine(
  int seed,
  String subject, {
  required int people,
  required SyntheticPerson Function(Random r) person,
}) {
  final Random r = Random(seed);
  int cards = 0, fitted = 0;
  double effect = 0;
  for (int k = 0; k < people; k++) {
    final List<Link> links = judgeLinks(
      runLinkTests(contextFor(person(r)), tests: <LinkTest>[moodAfterUse]),
    ).links;
    final Link wine = links.singleWhere(
      (Link l) => l.habitId == 'wine' && l.subject == subject,
    );
    if (wine.found) cards++;
    if (wine.effect case final double e) {
      effect += e;
      fitted++;
    }
  }
  return (cards: cards / people, effect: effect / fitted);
}

void main() {
  // The other direction: a low day makes Wine likelier that day, the mood
  // carries into the next day, and nothing follows Wine. Without the mood on
  // Wine's own day held, the day after reads as less pleasant, the same
  // correlation `mood.before.day` already counts, said the wrong way round.
  test('a low day that brings Wine on is not Wine lowering the day after', () {
    final ({double cards, double effect}) got = _afterWine(
      20261220,
      valenceSubject,
      people: 300,
      person: (Random r) => syntheticPerson(r, lowDaysBringWine: 0.2),
    );
    // ignore: avoid_print
    print('after use, low days bring Wine: $got');
    expect(got.cards, lessThanOrEqualTo(0.02));
  });

  // The same feelings, asked for later: after Wine the morning's prompts go
  // unanswered, energy falls through every day, and a day's plain mean would
  // be lower for the hours its answers came at.
  test('mornings missed after Wine are not a day of less energy', () {
    final ({double cards, double effect}) got = _afterWine(
      20261221,
      energySubject,
      people: 300,
      person: (Random r) => syntheticPerson(r, morningsMissedAfterWine: 0.8),
    );
    // ignore: avoid_print
    print('after use, mornings missed after Wine: $got');
    expect(got.effect.abs(), lessThan(0.02));
  });

  for (final (String name, SyntheticPerson Function(SyntheticPerson)? change)
      in <(String, SyntheticPerson Function(SyntheticPerson)?)>[
        ('the made-up person', null),
        ('a stronger week, in both subjects', strongerWeek),
      ]) {
    test('mood the day after a habit, with no link: $name', () {
      final NullShares use = nullShares(
        moodAfterUse,
        20261216,
        people: 500,
        change: change,
      );
      final NullShares amount = nullShares(
        moodAfterAmount,
        20261217,
        people: 500,
        change: change,
      );
      // ignore: avoid_print
      print('after, $name: use $use, amount $amount');
      expect(use.tested, greaterThanOrEqualTo(2000));
      expect(use.under5, lessThan(under5Line));
      expect(use.cards, lessThanOrEqualTo(0.1));
      expect(amount.tested, greaterThanOrEqualTo(2000));
      expect(amount.under5, lessThan(under5Line));
      expect(amount.cards, lessThanOrEqualTo(0.1));
    });
  }

  test('a mood 0.3 less pleasant the day after Wine is found', () {
    final ({double found, double floor}) got = power(
      moodAfterUse,
      20261218,
      habit: 'wine',
      subject: valenceSubject,
      people: 200,
      plant: (SyntheticPerson p) => changed(
        p,
        (MoodMoment m, DailyHabitSeries habits) =>
            habits.lateDayTotal('wine', addDays(m.day, -1)) > 0
            ? moved(m, valence: -0.3)
            : m,
      ),
    );
    // ignore: avoid_print
    print('after use, -0.3 after Wine: $got');
    expect(got.found, greaterThan(0.8));
  });

  // Wine's days differ by a glass or two between a lighter and a heavier
  // one, so 0.1 a glass sits near the floor and 0.2 a glass clear of it.
  test('a mood less pleasant for each glass the day before is found', () {
    ({double found, double floor}) planted(double aGlass) => power(
      moodAfterAmount,
      20261219,
      habit: 'wine',
      subject: valenceSubject,
      people: 150,
      plant: (SyntheticPerson p) => changed(
        p,
        (MoodMoment m, DailyHabitSeries habits) => moved(
          m,
          valence: -aGlass * habits.lateDayTotal('wine', addDays(m.day, -1)),
        ),
      ),
    );
    final ({double found, double floor}) small = planted(0.1);
    final ({double found, double floor}) large = planted(0.2);
    // ignore: avoid_print
    print('after amount, -0.1 a glass: $small, -0.2 a glass: $large');
    expect(large.found, greaterThan(small.found));
    expect(large.found, greaterThan(0.5));
  });
}
