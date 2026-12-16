import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/urge.dart' show UrgeOutcome;
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/urge_before_day.dart';

import 'synthetic_person.dart';
import 'urge_support.dart';

DateTime _at(int day, int hour, [int minute = 0]) =>
    addDays(personStart, day).add(Duration(hours: hour, minutes: minute));

HabitUse _wine(DateTime at) => HabitUse(habitId: 'wine', at: at, amount: 1);

UrgeMoment _urge(DateTime at, {UrgeOutcome? outcome}) => (
  at: at,
  habitId: 'wine',
  strength: 3,
  outcome: outcome,
  outcomeAt: outcome == null ? null : at.add(const Duration(minutes: 15)),
);

bool _weekend(DateTime day) =>
    day.weekday == DateTime.friday || day.weekday == DateTime.saturday;

// Urges kept mostly for Fridays and Saturdays, Wine's heavy days.
SyntheticPerson _weekendUrges(SyntheticPerson p, Random r) => withChanged(
  p,
  urges: <UrgeMoment>[
    for (final UrgeMoment u in p.streams.urges)
      if (_weekend(lateDayOf(u.at)) || r.nextDouble() < 0.4) u,
  ],
);

// Urges noted mostly on days with Wine, which come in runs.
SyntheticPerson _urgesOnWineDays(SyntheticPerson p, Random r) {
  final DailyHabitSeries habits = DailyHabitSeries.fromUses(p.uses);
  return withChanged(
    p,
    urges: <UrgeMoment>[
      for (final UrgeMoment u in p.streams.urges)
        if (habits.lateDayTotal('wine', lateDayOf(u.at)) > 0 ||
            r.nextDouble() < 0.3)
          u,
    ],
  );
}

// The day after each day with a noted urge, a day without Wine gains one
// with chance [chance], late enough to turn no urge into a use.
SyntheticPerson Function(SyntheticPerson p, Random r) _planted(double chance) =>
    (SyntheticPerson p, Random r) {
      final DailyHabitSeries habits = DailyHabitSeries.fromUses(p.uses);
      final Set<DateTime> noted =
          notedUrgeDays(p.streams.urges, p.uses, through: p.through)['wine'] ??
          const <DateTime>{};
      return withChanged(
        p,
        uses: <HabitUse>[
          ...p.uses,
          for (final DateTime day in noted)
            if (!addDays(day, 1).isAfter(p.through) &&
                habits.lateDayTotal('wine', addDays(day, 1)) == 0 &&
                r.nextDouble() < chance)
              _wine(
                addDays(day, 1).add(const Duration(hours: 22, minutes: 30)),
              ),
        ],
      );
    };

void main() {
  test('an urge that became a use is not a noted urge: one marked Had one, '
      'or one with an entry in the half hour after it', () {
    final Map<String, Set<DateTime>> noted = notedUrgeDays(
      <UrgeMoment>[
        _urge(_at(1, 12), outcome: UrgeOutcome.passed),
        _urge(_at(2, 12), outcome: UrgeOutcome.hadOne),
        _urge(_at(3, 18)),
        _urge(_at(4, 18)),
        _urge(_at(5, 18)),
        // Counts on the evening before, as a use at 01:00 does.
        _urge(_at(8, 1), outcome: UrgeOutcome.stillThere),
        _urge(_at(11, 12)),
      ],
      <HabitUse>[
        _wine(_at(3, 18, 30)),
        _wine(_at(4, 18, 31)),
        _wine(_at(5, 17, 50)),
        HabitUse(habitId: 'coffee', at: _at(1, 12, 5), amount: 1),
      ],
      through: addDays(personStart, 10),
    );
    expect(noted['wine'], <DateTime>{
      addDays(personStart, 1),
      addDays(personStart, 4),
      addDays(personStart, 5),
      addDays(personStart, 7),
    });
  });

  test('the days compared follow the first noted urge, and a habit with no '
      'noted urge is refused before any model', () {
    final LinkContext c = contextOf(
      uses: <HabitUse>[
        for (int k = 0; k < 60; k++)
          if (k % 3 != 0) _wine(_at(k, 20)),
        for (int k = 0; k < 60; k++)
          HabitUse(habitId: 'coffee', at: _at(k, 8), amount: 1),
      ],
      urges: <UrgeMoment>[
        _urge(_at(5, 12), outcome: UrgeOutcome.hadOne),
        _urge(_at(8, 19, 50)),
        for (int k = 20; k < 60; k += 2) _urge(_at(k, 12)),
      ],
      through: addDays(personStart, 70),
    );
    final List<Link> links = urgeBeforeDay(c);
    final Link wine = links.singleWhere((Link l) => l.habitId == 'wine');
    // Days 21 to 59, 20 of them after an urge on days 20, 22, ... 58.
    expect(wine.units, 39);
    expect(wine.exposed, 20);
    expect(wine.pValue, isNotNull);
    final Link coffee = links.singleWhere((Link l) => l.habitId == 'coffee');
    expect(coffee.refusal, LinkRefusal.tooFewDays);
    expect(coffee.units, 0);
    expect(coffee.pValue, isNull);
  });

  // Nothing ties an urge to the next day's Wine, so every card is false. The
  // made-up person has urges commoner at weekends, Wine heavier then and in
  // runs, and a fifth of a Wine day's urges marked Had one.
  test('with no link, false cards stay within the family’s rate', () {
    final NullShares got = nullShares(20261216, urgeBeforeDay);
    // ignore: avoid_print
    print('urge.before.day, as made: $got');
    expect(got.tested, greaterThan(800));
    expect(got.under5, lessThan(0.06));
    expect(got.cards, lessThanOrEqualTo(0.1));
  });

  test('urges kept for Wine’s heavy weekdays are not taken for the '
      'weekday', () {
    final NullShares got = nullShares(
      20261216,
      urgeBeforeDay,
      change: _weekendUrges,
    );
    // ignore: avoid_print
    print('urge.before.day, weekend urges: $got');
    expect(got.tested, greaterThan(800));
    expect(got.under5, lessThan(0.06));
    expect(got.cards, lessThanOrEqualTo(0.1));
  });

  test('urges noted on days with Wine are not taken for a run of Wine '
      'days', () {
    final NullShares got = nullShares(
      20261216,
      urgeBeforeDay,
      change: _urgesOnWineDays,
    );
    // ignore: avoid_print
    print('urge.before.day, urges on Wine days: $got');
    expect(got.tested, greaterThan(800));
    expect(got.under5, lessThan(0.06));
    expect(got.cards, lessThanOrEqualTo(0.1));
  });

  test('Wine added the day after a noted urge is found, more often the more '
      'is added', () {
    final Power half = power(31, urgeBeforeDay, _planted(0.5));
    final Power most = power(32, urgeBeforeDay, _planted(0.8));
    // ignore: avoid_print
    print('urge.before.day power: half $half, most $most');
    expect(half.shown, greaterThan(0.15));
    expect(most.found, greaterThan(half.found));
    expect(most.found, greaterThan(0.6));
  });
}
