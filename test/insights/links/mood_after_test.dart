import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/mood_after.dart';
import 'package:tracker/insights/links/mood_base.dart';

import 'mood_people.dart';
import 'synthetic_person.dart';

// The made-up person's mood has no link with any habit, so every card is
// false. Wine and mood share a week, mood carries over from day to day, and
// Wine comes in runs. The figures are measured, never tuned
// (docs/design/mood/stage-2-mood.md holds them).

void main() {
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
