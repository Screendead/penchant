import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/mood_base.dart';
import 'package:tracker/insights/links/mood_before_day.dart';

import 'mood_people.dart';
import 'synthetic_person.dart';

// No habit of the made-up person follows a mood, so every card is false.
// Friday's and Saturday's higher mood comes the day before Saturday's Wine
// and Sunday's lack of it: the week is what would fool this comparison.

void main() {
  for (final (String name, SyntheticPerson Function(SyntheticPerson)? change)
      in <(String, SyntheticPerson Function(SyntheticPerson)?)>[
        ('the made-up person', null),
        ('a stronger week, in both subjects', strongerWeek),
      ]) {
    test('mood the day before a habit, with no link: $name', () {
      final NullShares got = nullShares(
        moodBeforeDay,
        20261220,
        people: 600,
        change: change,
      );
      // ignore: avoid_print
      print('before day, $name: $got');
      expect(got.tested, greaterThanOrEqualTo(2000));
      expect(got.under5, lessThan(under5Line));
      expect(got.cards, lessThanOrEqualTo(0.1));
    });
  }

  test('a mood 0.3 less pleasant the day before a day with Wine is found', () {
    final ({double found, double floor}) got = power(
      moodBeforeDay,
      20261221,
      habit: 'wine',
      subject: valenceSubject,
      people: 200,
      plant: (SyntheticPerson p) => changed(
        p,
        (MoodMoment m, DailyHabitSeries habits) =>
            habits.lateDayTotal('wine', addDays(m.day, 1)) > 0
            ? moved(m, valence: -0.3)
            : m,
      ),
    );
    // ignore: avoid_print
    print('before day, -0.3 before Wine: $got');
    expect(got.found, greaterThan(0.8));
  });
}
