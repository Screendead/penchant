import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/mood_base.dart';
import 'package:tracker/insights/links/mood_moments.dart';

import 'mood_people.dart';
import 'synthetic_person.dart';

// No habit of the made-up person follows a mood, so every card is false.
// Wine is an evening habit and energy falls through the day, so the hours
// before it are lower in energy for the time alone; and its days lean to
// Friday and Saturday, when mood is higher. With a prompt an hour the
// comparison has its days for every person.

SyntheticPerson _lowerBeforeWine(SyntheticPerson p) => changed(p, (
  MoodMoment m,
  DailyHabitSeries habits,
) {
  final int? first = habits.firstUseMinutes('wine', m.day);
  final int minute = m.at.hour * 60 + m.at.minute;
  return first != null && minute < first && minute >= first - beforeUseMinutes
      ? moved(m, valence: -0.3)
      : m;
});

void main() {
  // Judged alone this comparison sits not far under the line: on its few
  // days a difference clear of its noise is mostly over the floor already,
  // so the share shown a card is measured on enough people to tell it from
  // one in ten.
  for (final (
        String name,
        int perDay,
        int people,
        SyntheticPerson Function(SyntheticPerson)? change,
      )
      in <(String, int, int, SyntheticPerson Function(SyntheticPerson)?)>[
        ('the made-up person, three prompts a day', 3, 1500, null),
        ('a prompt an hour', 12, 1000, null),
        ('a prompt an hour and a steeper day', 12, 600, steeperDay),
      ]) {
    test('mood in the hours before a habit, with no link: $name', () {
      final NullShares got = nullShares(
        moodBeforeMoment,
        20261222,
        people: people,
        checkInsPerDay: perDay,
        change: change,
      );
      // ignore: avoid_print
      print('before moment, $name: $got');
      expect(got.tested, greaterThanOrEqualTo(2000));
      expect(got.under5, lessThan(under5Line));
      expect(got.cards, lessThanOrEqualTo(0.1));
    });
  }

  for (final int perDay in <int>[3, 12]) {
    test('a mood 0.3 less pleasant in the 3 hours before Wine, $perDay '
        'prompts a day', () {
      final ({double found, double floor}) got = power(
        moodBeforeMoment,
        20261223,
        habit: 'wine',
        subject: valenceSubject,
        people: 150,
        checkInsPerDay: perDay,
        plant: _lowerBeforeWine,
      );
      // ignore: avoid_print
      print('before moment, -0.3 before Wine, $perDay a day: $got');
      expect(got.found, greaterThan(0.5));
    });
  }
}
