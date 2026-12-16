import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';

import 'synthetic_person.dart';

// The streams family whole, every registered comparison together, on made-up
// people with no link between any habit and any stream. No piece's own test
// can measure this: the family's false share is a property of them all at
// once. The figures are measured, never tuned: a share over the line means a
// comparison is not holding something fixed, and that is what to fix.

// 400, not 200: on 200 the share measured 0.100, the line itself, where one
// person either way decides the test (docs/design/mood/stage-2.md, 9).
const int _people = int.fromEnvironment(
  'FAMILY_NULL_PEOPLE',
  defaultValue: 400,
);

void main() {
  test('every registered comparison has an id of its own', () {
    final List<String> ids = <String>[for (final LinkTest t in linkTests) t.id];
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('the made-up person carries the week: a comparison that holds '
      'nothing fixed finds alcohol with dinner on Wine’s days at least four '
      'times as often as chance would', () {
    final Random r = Random(41);
    int under5 = 0;
    const int people = 200;
    for (int p = 0; p < people; p++) {
      final SyntheticPerson person = syntheticPerson(r);
      final DailyHabitSeries habits = DailyHabitSeries.fromUses(person.uses);
      final Set<DateTime> withAlcohol = <DateTime>{
        for (final FoodItem f in person.streams.food)
          if (f.alcoholG != null && !foodCountsAs(f, 'wine')) f.day,
      };
      final Set<DateTime> logged = <DateTime>{
        for (final FoodItem f in person.streams.food) f.day,
      };
      final List<DateTime> days = <DateTime>[
        for (final DateTime d in daysFrom(personStart, person.through))
          if (logged.contains(d)) d,
      ];
      final LinearFit fit = fitLeastSquares(
        <List<double>>[
          for (final DateTime d in days)
            <double>[1, withAlcohol.contains(d) ? 1 : 0],
        ],
        <double>[
          for (final DateTime d in days)
            habits.lateDayTotal('wine', d) > 0 ? 1 : 0,
        ],
      )!;
      if (fit.pValue(1) < 0.05) under5++;
    }
    // By chance alone it would be 0.05.
    printOnFailure('under 5%: ${under5 / people}');
    expect(under5 / people, greaterThan(0.2));
  });

  test('with no link anywhere, the family shows a card to at most one '
      'person in ten', () {
    final Random r = Random(42);
    int withCard = 0, tested = 0, under5 = 0, found = 0;
    final Map<String, int> byTest = <String, int>{};
    for (int p = 0; p < _people; p++) {
      final StreamsReport report = streamsReport(
        contextFor(syntheticPerson(r)),
      );
      for (final Link l in report.links) {
        if (l.pValue case final double pValue) {
          tested++;
          if (pValue < 0.05) under5++;
        }
        if (l.found) {
          found++;
          byTest[l.test] = (byTest[l.test] ?? 0) + 1;
        }
      }
      if (report.links.any((Link l) => l.found)) withCard++;
    }
    final double share = withCard / _people;
    // Read these when a piece lands: which comparison the cards came from.
    printOnFailure(
      'people $_people, comparisons tested $tested, under 5% alone '
      '${tested == 0 ? 0 : under5 / tested}, cards $found, by test $byTest, '
      'people with a card $share',
    );
    if (tested > 0) expect(under5 / tested, lessThan(0.07));
    expect(share, lessThanOrEqualTo(0.1));
  }, timeout: const Timeout(Duration(minutes: 20)));
}
