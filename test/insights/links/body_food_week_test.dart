import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/body_days.dart';
import 'package:tracker/insights/links/body_words.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';

import 'body_support.dart';
import 'synthetic_person.dart';

// The food comparisons of the streams family against the confound most
// likely to fool them, the week, and how often each finds a difference of a
// stated size. The shares are measured, never tuned.

const List<String> _sameDay = <String>[
  foodDayCaffeineId,
  foodDayAlcoholId,
  foodDayEnergyId,
  foodDayLastMealId,
];
const List<String> _all = <String>[..._sameDay, foodAfterEnergyId];

const int _people = 1000;
const int _powerPeople = 200;

// Minutes from the day's last meal to the night's onset, negated.
Map<DateTime, double> _closer(SyntheticPerson p, List<DailyOutcome> onsets) {
  final Map<DateTime, double> onset = <DateTime, double>{
    for (final DailyOutcome o in onsets) o.date: o.value,
  };
  return <DateTime, double>{
    for (final MapEntry<DateTime, FoodDay> d in mealsOf(p).entries)
      if (onset[addDays(d.key, 1)] case final double night)
        d.key: -(720 + night - d.value.lastMinutes!),
  };
}

// The week Wine has, put into every food figure: breakfast comes with two
// coffees' caffeine on three in five Fridays and Saturdays and on one other
// day in seven, and dinner on those two days is 400 kcal larger. Alcohol
// with dinner is already commoner then. No habit is named as alcohol or
// caffeine, so Wine is set against them all.
SyntheticPerson _weekInFood(SyntheticPerson p, Random r) => personWith(
  p,
  streams: streamsWith(
    p.streams,
    food: <FoodItem>[
      for (final FoodItem f in p.streams.food)
        if (f.countsAs.isNotEmpty)
          f
        else
          (
            day: f.day,
            minutes: f.minutes,
            kcal:
                f.kcal! + (heavyDay(f.day) && f.minutes! >= 19 * 60 ? 400 : 0),
            caffeineMg:
                f.minutes! < 10 * 60 &&
                    r.nextDouble() < (heavyDay(f.day) ? 0.6 : 0.15)
                ? 160
                : f.caffeineMg,
            alcoholG: f.alcoholG,
            countsAs: f.countsAs,
          ),
    ],
    alcoholHabits: const <String>[],
    caffeineHabits: const <String>[],
  ),
);

void main() {
  // Snack is given Wine's heavy days too, so both habits meet the confound.
  test('the week Wine has, put into caffeine, alcohol, kcal and bedtime, is '
      'not taken for a habit', () {
    final Random r = Random(20261218);
    final Map<String, Measured> got = <String, Measured>{
      for (final String id in _all) id: Measured(),
    };
    int naiveUnder5 = 0;
    for (int p = 0; p < _people; p++) {
      final SyntheticPerson person = _weekInFood(
        weekendSnack(syntheticPerson(r), r),
        r,
      );
      final LinkContext c = contextFor(
        person,
        outcomes: nights(person, r, lateBy: 75),
      );
      for (final String id in _all) {
        got[id]!.add(bodyTest(id), c);
      }
      // The same days with nothing held fixed: Wine against a day's kcal.
      final Map<DateTime, double> kcal = <DateTime, double>{
        for (final MapEntry<DateTime, FoodDay> d in mealsOf(
          person,
          beside: 'wine',
        ).entries)
          d.key: d.value.kcal!,
      };
      final Set<DateTime> above = aboveUsual(kcal);
      final Set<DateTime> wine = useDays(person, 'wine');
      final List<DateTime> days = kcal.keys.toList()..sort();
      final LinearFit naive = fitLeastSquares(
        <List<double>>[
          for (final DateTime d in days) <double>[1, above.contains(d) ? 1 : 0],
        ],
        <double>[for (final DateTime d in days) wine.contains(d) ? 1 : 0],
      )!;
      if (naive.pValue(1) < 0.05) naiveUnder5++;
    }
    // ignore: avoid_print
    print('the week, nothing held fixed: ${naiveUnder5 / _people}');
    expect(naiveUnder5 / _people, greaterThan(0.2));
    expectNull('the week', got, _people * 3 ~/ 2);
  });

  // Snack is a coin's days: 50% of days. Planted, it comes on 75% of the
  // days on the side stated for, 25 points more.
  test('a habit planted on 25 points more of the days on one side is found '
      'most of the time', () {
    final Map<String, double> found = <String, double>{};
    for (final (int k, String id) in _sameDay.indexed) {
      final Random r = Random(31 + k);
      final Measured got = Measured();
      for (int p = 0; p < _powerPeople; p++) {
        final SyntheticPerson person = syntheticPerson(r);
        final List<DailyOutcome> onsets = nights(person, r);
        final Map<DateTime, FoodDay> meals = mealsOf(person);
        final Map<DateTime, double> values = switch (id) {
          foodDayCaffeineId => <DateTime, double>{
            for (final MapEntry<DateTime, FoodDay> d in meals.entries)
              d.key: d.value.caffeineMg,
          },
          foodDayAlcoholId => <DateTime, double>{
            for (final MapEntry<DateTime, FoodDay> d in meals.entries)
              d.key: d.value.alcoholG,
          },
          foodDayEnergyId => <DateTime, double>{
            for (final MapEntry<DateTime, FoodDay> d in meals.entries)
              d.key: d.value.kcal!,
          },
          _ => _closer(person, onsets),
        };
        got.add(
          bodyTest(id),
          contextFor(
            plantUse(person, r, aboveUsual(values), chance: 0.5),
            outcomes: onsets,
          ),
        );
      }
      found[id] = got.foundShare;
    }
    // ignore: avoid_print
    print('power, Snack on 25 points more of the days: $found');
    for (final MapEntry<String, double> e in found.entries) {
      expect(e.value, greaterThan(0.5), reason: e.key);
    }
  });

  // A day's kcal has a standard deviation near 400 here, so the floor is
  // about 200.
  test('300 kcal more the day after a habit is found most of the time', () {
    final Random r = Random(41);
    final Measured got = Measured();
    for (int p = 0; p < _powerPeople; p++) {
      final SyntheticPerson person = syntheticPerson(r);
      final Set<DateTime> after = <DateTime>{
        for (final DateTime d in useDays(person, 'snack')) addDays(d, 1),
      };
      final Set<DateTime> done = <DateTime>{};
      got.add(
        bodyTest(foodAfterEnergyId),
        contextFor(
          personWith(
            person,
            streams: streamsWith(
              person.streams,
              food: <FoodItem>[
                for (final FoodItem f in person.streams.food)
                  if (after.contains(f.day) &&
                      f.countsAs.isEmpty &&
                      done.add(f.day))
                    (
                      day: f.day,
                      minutes: f.minutes,
                      kcal: f.kcal! + 300,
                      caffeineMg: f.caffeineMg,
                      alcoholG: f.alcoholG,
                      countsAs: f.countsAs,
                    )
                  else
                    f,
              ],
            ),
          ),
        ),
      );
    }
    // ignore: avoid_print
    print('power, 300 kcal more the day after Snack: ${got.foundShare}');
    expect(got.foundShare, greaterThan(0.5));
  });

  // Wine has a week (four days in five on Fridays and Saturdays), and the
  // day after is held to its weekday by what kcal usually are then, one
  // column. The part of Wine's days that the weekday explains is not
  // compared, so the difference comes out a little under what was planted.
  test('300 kcal more the day after a habit with a week in it is found, '
      'sized a little under', () {
    final Random r = Random(42);
    final Measured got = Measured();
    double effects = 0;
    int fitted = 0;
    for (int p = 0; p < _powerPeople; p++) {
      final SyntheticPerson person = syntheticPerson(r);
      final Set<DateTime> after = <DateTime>{
        for (final DateTime d in useDays(person, 'wine')) addDays(d, 1),
      };
      final Set<DateTime> done = <DateTime>{};
      final Link wine = linkOf(
        got.add(
          bodyTest(foodAfterEnergyId),
          contextFor(
            personWith(
              person,
              streams: streamsWith(
                person.streams,
                food: <FoodItem>[
                  for (final FoodItem f in person.streams.food)
                    if (after.contains(f.day) &&
                        f.countsAs.isEmpty &&
                        done.add(f.day))
                      (
                        day: f.day,
                        minutes: f.minutes,
                        kcal: f.kcal! + 300,
                        caffeineMg: f.caffeineMg,
                        alcoholG: f.alcoholG,
                        countsAs: f.countsAs,
                      )
                    else
                      f,
                ],
              ),
            ),
          ),
          habit: 'wine',
        ),
        'wine',
      );
      if (wine.effect case final double effect when wine.pValue != null) {
        effects += effect;
        fitted++;
      }
    }
    // ignore: avoid_print
    print(
      'power, 300 kcal more the day after Wine: ${got.foundShare}, mean '
      'difference ${(effects / fitted).toStringAsFixed(0)} kcal over $fitted',
    );
    expect(got.foundShare, greaterThan(0.5));
    expect(effects / fitted, greaterThan(200));
    expect(effects / fitted, lessThan(310));
  });
}
