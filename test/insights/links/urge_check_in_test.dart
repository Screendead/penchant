import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/links/urge_check_in.dart';

import 'synthetic_person.dart';
import 'urge_support.dart';

DateTime _at(int day, int hour, [int minute = 0]) =>
    addDays(personStart, day).add(Duration(hours: hour, minutes: minute));

HabitUse _wine(DateTime at) => HabitUse(habitId: 'wine', at: at, amount: 1);

CheckInMoment _checkIn(DateTime at, int strength, {int late = 5}) => (
  at: at,
  promptedAt: at.subtract(Duration(minutes: late)),
  strength: strength,
);

// A prompt drawn in the hour before the evening's first glass and left
// alone is answered with the phone in hand for that glass, at the strength
// of that moment: an answer that exists only on a day with Wine, at its
// strongest hour, and within the hour that makes it a drawn moment.
SyntheticPerson _answeredAtTheGlass(SyntheticPerson p, Random r) {
  final Map<DateTime, DateTime> firstGlass = <DateTime, DateTime>{};
  for (final HabitUse u in p.uses) {
    if (u.habitId != 'wine') continue;
    final DateTime? first = firstGlass[u.day];
    if (first == null || u.at.isBefore(first)) firstGlass[u.day] = u.at;
  }
  return withChanged(
    p,
    checkIns: <CheckInMoment>[
      ...p.streams.checkIns,
      for (final DateTime glass in firstGlass.values)
        if (r.nextDouble() < 0.6)
          (
            at: glass,
            promptedAt: glass.subtract(Duration(minutes: 5 + r.nextInt(50))),
            strength: 3 + r.nextInt(3),
          ),
    ],
  );
}

// On a day with Wine, with chance [chance], every check-in before 18:00 is
// answered [points] higher.
SyntheticPerson Function(SyntheticPerson p, Random r) _planted(
  double chance, {
  int points = 1,
}) => (SyntheticPerson p, Random r) {
  final DailyHabitSeries habits = DailyHabitSeries.fromUses(p.uses);
  final Map<DateTime, bool> raised = <DateTime, bool>{};
  return withChanged(
    p,
    checkIns: <CheckInMoment>[
      for (final CheckInMoment m in p.streams.checkIns)
        if (m.at.hour < 18 &&
            habits.lateDayTotal('wine', lateDayOf(m.at)) > 0 &&
            raised.putIfAbsent(lateDayOf(m.at), () => r.nextDouble() < chance))
          (
            at: m.at,
            promptedAt: m.promptedAt,
            strength: min(5, m.strength + points),
          )
        else
          m,
    ],
  );
};

void main() {
  // Wine at 19:00 on two days in three, so T is 19:00. Check-ins at 13:00
  // every day, answered five minutes after they were drawn.
  LinkContext context({
    List<HabitUse> more = const <HabitUse>[],
    List<CheckInMoment> Function(int day)? checkIns,
  }) => contextOf(
    uses: <HabitUse>[
      for (int k = 0; k < 60; k++)
        if (k % 3 != 0) _wine(_at(k, 19)),
      ...more,
    ],
    checkIns: <CheckInMoment>[
      for (int k = 0; k < 60; k++)
        ...(checkIns ??
            (int k) => <CheckInMoment>[_checkIn(_at(k, 13), k % 5)])(k),
    ],
    through: addDays(personStart, 70),
  );
  Link wine(LinkContext c) =>
      checkInBeforeUse(c).singleWhere((Link l) => l.habitId == 'wine');

  test('reads every day up to the habit’s usual first use', () {
    final LinkContext c = context();
    expect(usualFirstUse(c.habits, 'wine', c.through), 19 * 60);
    final Link link = wine(c);
    // Days 1 to 59, Wine's span.
    expect(link.units, 59);
    expect(link.figures['before'], 19 * 60);
    expect(link.pValue, isNotNull);
  });

  test('a check-in answered long after it was drawn, after the usual first '
      'use, or after midnight is not read', () {
    final Link link = wine(
      context(
        checkIns: (int k) => <CheckInMoment>[
          if (k < 30)
            _checkIn(_at(k, 13), k % 5)
          else if (k < 40)
            _checkIn(_at(k, 13), 5, late: 61)
          else if (k < 50)
            _checkIn(_at(k, 19), 5)
          else
            _checkIn(_at(k + 1, 1), 5),
        ],
      ),
    );
    expect(link.units, 29);
  });

  test('a day with a use before the usual first use is not compared', () {
    final Link link = wine(
      context(
        more: <HabitUse>[for (int k = 1; k < 60; k += 6) _wine(_at(k, 15))],
      ),
    );
    // T stays 19:00: ten of the forty days with Wine start earlier.
    expect(link.figures['before'], 19 * 60);
    expect(link.units, 49);
  });

  test('a habit used first thing has too few days, and says how many', () {
    final Link link = checkInBeforeUse(
      contextOf(
        uses: <HabitUse>[
          for (int k = 0; k < 60; k++)
            HabitUse(habitId: 'coffee', at: _at(k, 7, 30), amount: 1),
        ],
        checkIns: <CheckInMoment>[
          for (int k = 0; k < 60; k++) _checkIn(_at(k, 13), k % 5),
        ],
        through: addDays(personStart, 70),
      ),
    ).single;
    expect(link.refusal, LinkRefusal.tooFewDays);
    expect(link.units, 0);
    expect(link.pValue, isNull);
  });

  // Nothing ties a check-in to the day's later use, so every card is false.
  // The made-up person's check-in urges rise through the day and at
  // weekends, carry over from the day before, and some prompts are answered
  // hours late at the evening's first glass.
  test('with no link, false cards stay within the family’s rate', () {
    final NullShares got = nullShares(20261219, checkInBeforeUse);
    // ignore: avoid_print
    print('checkIn.before.use, as made: $got');
    expect(got.tested, greaterThan(1600));
    expect(got.under5, lessThan(0.06));
    expect(got.cards, lessThanOrEqualTo(0.1));
  });

  test('prompts answered at the evening’s first glass, within the hour, are '
      'not taken for a stronger urge before it', () {
    final NullShares got = nullShares(
      20261220,
      checkInBeforeUse,
      change: _answeredAtTheGlass,
    );
    // ignore: avoid_print
    print('checkIn.before.use, answered at the glass: $got');
    expect(got.tested, greaterThan(1600));
    expect(got.under5, lessThan(0.06));
    expect(got.cards, lessThanOrEqualTo(0.1));
  });

  test('check-ins a point or two higher on days with Wine later are found, '
      'more often the stronger', () {
    final Power one = power(41, checkInBeforeUse, _planted(0.8));
    final Power two = power(42, checkInBeforeUse, _planted(0.8, points: 2));
    // ignore: avoid_print
    print('checkIn.before.use power: one point $one, two points $two');
    expect(one.shown, greaterThan(0.1));
    expect(two.found, greaterThan(one.found));
    expect(two.found, greaterThan(0.6));
  });
}
