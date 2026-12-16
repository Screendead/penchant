import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/mood_base.dart';
import 'package:tracker/insights/links/mood_moments.dart';

import 'mood_people.dart';
import 'synthetic_person.dart';

// The made-up person's feeling on a Wine entry is drawn as any moment at
// that hour would be, so every card is false. An entry's log exists only on
// Wine's days, which lean to Friday and Saturday, and only in the evening,
// when energy is lower.

void main() {
  for (final (
        String name,
        int perDay,
        SyntheticPerson Function(SyntheticPerson)? change,
      )
      in <(String, int, SyntheticPerson Function(SyntheticPerson)?)>[
        ('the made-up person, three prompts a day', 3, null),
        ('a prompt an hour', 12, null),
        ('a prompt an hour and a steeper day', 12, steeperDay),
      ]) {
    test('mood on a habit’s entries, with no link: $name', () {
      final NullShares got = nullShares(
        moodAtEntry,
        20261224,
        people: 1000,
        checkInsPerDay: perDay,
        change: change,
      );
      // ignore: avoid_print
      print('at entry, $name: $got');
      expect(got.tested, greaterThanOrEqualTo(1900));
      expect(got.under5, lessThan(under5Line));
      expect(got.cards, lessThanOrEqualTo(cardLine(got.people)));
    });
  }

  test('a mood 0.3 more pleasant on Wine’s entries is found', () {
    final ({double found, double floor}) got = power(
      moodAtEntry,
      20261225,
      habit: 'wine',
      subject: valenceSubject,
      people: 200,
      plant: (SyntheticPerson p) => changed(
        p,
        (MoodMoment m, DailyHabitSeries _) =>
            m.source == MoodSource.entry ? moved(m, valence: 0.3) : m,
      ),
    );
    // ignore: avoid_print
    print('at entry, +0.3 on Wine entries: $got');
    expect(got.found, greaterThan(0.5));
  });
}
