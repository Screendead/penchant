import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/urge_entry_amount.dart';

import 'synthetic_person.dart';
import 'urge_support.dart';

DateTime _at(int day, int hour, [int minute = 0]) =>
    addDays(personStart, day).add(Duration(hours: hour, minutes: minute));

HabitUse _wine(DateTime at, {int? urge, num amount = 1}) =>
    HabitUse(habitId: 'wine', at: at, amount: amount, urge: urge);

bool _weekend(DateTime day) =>
    day.weekday == DateTime.friday || day.weekday == DateTime.saturday;

SyntheticPerson _urges(SyntheticPerson p, int Function(HabitUse u) urge) =>
    withChanged(
      p,
      uses: <HabitUse>[
        for (final HabitUse u in p.uses)
          if (u.habitId == 'wine')
            HabitUse(
              habitId: u.habitId,
              at: u.at,
              amount: u.amount,
              urge: urge(u),
            )
          else
            u,
      ],
    );

// An urge that is usually low and now and then high, the same at every
// entry whatever the day holds: the more entries a day has, the likelier one
// of them is high.
SyntheticPerson _skewed(SyntheticPerson p, Random r) => _urges(
  p,
  (HabitUse u) => switch (r.nextDouble()) {
    < 0.55 => 1,
    < 0.75 => 2,
    < 0.85 => 3,
    < 0.95 => 4,
    _ => 5,
  },
);

// A point more on Fridays and Saturdays, Wine's heavy days.
SyntheticPerson _weekendUrge(SyntheticPerson p, Random r) =>
    _urges(p, (HabitUse u) => min(5, u.urge! + (_weekend(u.day) ? 1 : 0)));

// On a day whose first entry put the urge at 4 or 5, [more] glasses more,
// with no urge noted on them.
SyntheticPerson Function(SyntheticPerson p, Random r) _planted(int more) =>
    (SyntheticPerson p, Random r) {
      final Map<DateTime, HabitUse> first = <DateTime, HabitUse>{};
      for (final HabitUse u in p.uses) {
        if (u.habitId != 'wine') continue;
        final HabitUse? earlier = first[u.day];
        if (earlier == null || u.at.isBefore(earlier.at)) first[u.day] = u;
      }
      return withChanged(
        p,
        uses: <HabitUse>[
          ...p.uses,
          for (final HabitUse u in first.values)
            if (u.urge! >= 4)
              for (int g = 0; g < more; g++)
                _wine(u.day.add(Duration(hours: 23, minutes: 10 * g))),
        ],
      );
    };

void main() {
  test('only days with an urge on an entry are compared, each on its whole '
      'total and by its first urge', () {
    final LinkContext c = contextOf(
      uses: <HabitUse>[
        for (int k = 0; k < 90; k++) ...<HabitUse>[
          if (k % 3 == 0) _wine(_at(k, 19), urge: 1 + k % 5),
          if (k % 3 == 0 && k % 2 == 0) _wine(_at(k, 21), urge: 5 - k % 5),
          if (k % 3 == 1) _wine(_at(k, 19)),
          if (k % 3 == 2) _wine(_at(k, 19), urge: 5, amount: 0),
        ],
      ],
      through: addDays(personStart, 100),
    );
    final Link link = urgeEntryAmount(c).single;
    expect(link.units, 30);
    // The first urges are 1 to 5, six days each; with the second entry's
    // every other day would average 3.
    expect(link.figures['cut'], 3);
    expect(link.exposed, 12);
    expect(link.pValue, isNotNull);
    expect(link.figures['higher']! + link.figures['other']!, greaterThan(2));
  });

  test('totals that never vary are refused before any model', () {
    final Link link = urgeEntryAmount(
      contextOf(
        uses: <HabitUse>[
          for (int k = 0; k < 60; k++) _wine(_at(k, 19), urge: 1 + k % 5),
        ],
        through: addDays(personStart, 70),
      ),
    ).single;
    expect(link.refusal, LinkRefusal.steady);
    expect(link.pValue, isNull);
  });

  // Nothing ties an entry's urge to the day's total, so every card is false.
  test('with no link, false cards stay within the family’s rate', () {
    final NullShares got = nullShares(20261221, urgeEntryAmount);
    // ignore: avoid_print
    print('urge.entry.amount, as made: $got');
    expect(got.tested, greaterThan(800));
    expect(got.under5, lessThan(0.06));
    expect(got.cards, lessThanOrEqualTo(0.1));
  });

  test('a stronger urge on Wine’s heavy weekdays is not taken for their '
      'drinking', () {
    final NullShares got = nullShares(
      20261221,
      urgeEntryAmount,
      change: _weekendUrge,
    );
    // ignore: avoid_print
    print('urge.entry.amount, weekend urge: $got');
    expect(got.tested, greaterThan(800));
    expect(got.under5, lessThan(0.06));
    expect(got.cards, lessThanOrEqualTo(0.1));
  });

  test('a day of more entries is not taken for a day of stronger urges', () {
    final NullShares got = nullShares(
      20261221,
      urgeEntryAmount,
      change: _skewed,
    );
    // ignore: avoid_print
    print('urge.entry.amount, skewed urge: $got');
    expect(got.tested, greaterThan(800));
    expect(got.under5, lessThan(0.06));
    expect(got.cards, lessThanOrEqualTo(0.1));
  });

  test('a glass or two more on days of a stronger first urge is found, more '
      'often the more it is', () {
    final Power one = power(51, urgeEntryAmount, _planted(1));
    final Power two = power(52, urgeEntryAmount, _planted(2));
    // ignore: avoid_print
    print('urge.entry.amount power: one $one, two $two');
    expect(one.shown, greaterThan(0.7));
    expect(two.found, greaterThan(one.found));
    expect(two.found, greaterThan(0.8));
  });
}
