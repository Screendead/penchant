import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/body_days.dart';
import 'package:tracker/insights/links/body_judge.dart';
import 'package:tracker/insights/links/body_words.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';

import 'body_support.dart';
import 'synthetic_person.dart';

// The food comparisons of the streams family on made-up people. The shares
// are measured, never tuned: one over its line means the comparison is not
// holding something fixed, and the comparison is what to change.

const List<String> _sameDay = <String>[
  foodDayCaffeineId,
  foodDayAlcoholId,
  foodDayEnergyId,
  foodDayLastMealId,
];
const List<String> _all = <String>[..._sameDay, foodAfterEnergyId];

const int _people = 1000;
const int _powerPeople = 200;

Map<DateTime, FoodDay> _meals(SyntheticPerson p, {String beside = ''}) =>
    foodDays(
      p.streams.food,
      through: p.through,
      leaveOut: (FoodItem item) => foodCountsAs(item, beside),
    );

Set<DateTime> _above(Map<DateTime, double> values) {
  final double cut = usualCut(values.values.toList(), least: 7);
  return <DateTime>{
    for (final MapEntry<DateTime, double> e in values.entries)
      if (e.value > cut) e.key,
  };
}

// Minutes from the day's last meal to the night's onset, negated.
Map<DateTime, double> _closer(SyntheticPerson p, List<DailyOutcome> onsets) {
  final Map<DateTime, double> onset = <DateTime, double>{
    for (final DailyOutcome o in onsets) o.date: o.value,
  };
  return <DateTime, double>{
    for (final MapEntry<DateTime, FoodDay> d in _meals(p).entries)
      if (onset[addDays(d.key, 1)] case final double night)
        d.key: -(720 + night - d.value.lastMinutes!),
  };
}

// The week Wine has, put into every food figure: on Fridays and Saturdays
// breakfast nearly always comes with two coffees' caffeine and dinner is 400
// kcal larger. Alcohol with dinner is already commoner then. No habit is
// named as alcohol or caffeine, so Wine is set against them all.
SyntheticPerson _weekInFood(SyntheticPerson p, Random r) => personWith(
  p,
  streams: streamsWith(
    p.streams,
    food: <FoodItem>[
      for (final FoodItem f in p.streams.food)
        if (!heavyDay(f.day) || f.countsAs.isNotEmpty)
          f
        else
          (
            day: f.day,
            minutes: f.minutes,
            kcal: f.kcal! + (f.minutes! >= 19 * 60 ? 400 : 0),
            caffeineMg: f.minutes! < 10 * 60 && r.nextDouble() < 0.9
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

Link _of(List<Link> links, String habit) =>
    links.singleWhere((Link l) => l.habitId == habit);

List<Link> _run(String id, LinkContext c) => bodyTest(id).run(c);

void _expectNull(String label, Map<String, Measured> got, int leastTested) {
  for (final MapEntry<String, Measured> e in got.entries) {
    // ignore: avoid_print
    print('$label ${e.key}: ${e.value}');
  }
  for (final MapEntry<String, Measured> e in got.entries) {
    expect(e.value.tested, greaterThan(leastTested), reason: e.key);
    expect(e.value.falseShare, lessThan(0.06), reason: e.key);
    expect(e.value.cardShare, lessThanOrEqualTo(0.10), reason: e.key);
  }
}

void main() {
  // Wine and Snack give a p-value each; Coffee is daily and Wine is alcohol,
  // so alcohol with meals is judged against Snack alone here.
  test('with no link, each food comparison rejects at its rate and shows '
      'few cards', () {
    final Random r = Random(20261216);
    final Map<String, Measured> got = <String, Measured>{
      for (final String id in _all) id: Measured(),
    };
    for (int p = 0; p < _people; p++) {
      final SyntheticPerson person = syntheticPerson(r);
      final LinkContext c = contextFor(person, outcomes: nights(person, r));
      for (final String id in _all) {
        got[id]!.add(bodyTest(id), c);
      }
    }
    _expectNull('plain', got, _people * 3 ~/ 4);
  });

  test('on 90 days the rates hold too', () {
    final Random r = Random(20261217);
    final Map<String, Measured> got = <String, Measured>{
      for (final String id in _all) id: Measured(),
    };
    for (int p = 0; p < _people; p++) {
      final SyntheticPerson person = syntheticPerson(r, days: 90);
      final LinkContext c = contextFor(person, outcomes: nights(person, r));
      for (final String id in _all) {
        got[id]!.add(bodyTest(id), c);
      }
    }
    _expectNull('90 days', got, _people ~/ 2);
  });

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
        for (final MapEntry<DateTime, FoodDay> d in _meals(
          person,
          beside: 'wine',
        ).entries)
          d.key: d.value.kcal!,
      };
      final Set<DateTime> above = _above(kcal);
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
    _expectNull('the week', got, _people * 3 ~/ 2);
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
        final Map<DateTime, FoodDay> meals = _meals(person);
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
            plantUse(person, r, _above(values), chance: 0.5),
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

  group('the rules of the stream', () {
    final SyntheticPerson person = syntheticPerson(Random(7));
    final List<DailyOutcome> onsets = nights(person, Random(8));
    // Wine named as nothing, so every comparison judges it.
    final SyntheticPerson open = personWith(
      person,
      streams: streamsWith(person.streams, alcoholHabits: const <String>[]),
    );

    test('an item that is also an entry of the habit changes nothing set '
        'against that habit, and its day is no row for being logged', () {
      final List<FoodItem> counted = <FoodItem>[
        for (final FoodItem f in open.streams.food)
          if (foodCountsAs(f, 'wine')) f,
      ];
      expect(counted, isNotEmpty);
      final Set<DateTime> withMeal = <DateTime>{
        for (final FoodItem f in open.streams.food) f.day,
      };
      final List<DateTime> bare = <DateTime>[
        for (final DateTime d in useDays(open, 'wine'))
          if (!withMeal.contains(d)) d,
      ];
      expect(bare, isNotEmpty);
      final SyntheticPerson without = personWith(
        open,
        streams: streamsWith(
          open.streams,
          food: <FoodItem>[
            for (final FoodItem f in open.streams.food)
              if (!foodCountsAs(f, 'wine')) f,
          ],
        ),
      );
      // A late glass on a day with no meal, logged as food and as Wine.
      final SyntheticPerson more = personWith(
        open,
        streams: streamsWith(
          open.streams,
          food: <FoodItem>[
            ...open.streams.food,
            for (final DateTime d in bare)
              (
                day: d,
                minutes: 23 * 60,
                kcal: 130,
                caffeineMg: null,
                alcoholG: 15,
                countsAs: 'coffee/wine',
              ),
          ],
        ),
      );
      for (final String id in _all) {
        final Link base = _of(
          _run(id, contextFor(without, outcomes: onsets)),
          'wine',
        );
        expect(base.pValue, isNotNull, reason: id);
        for (final SyntheticPerson p in <SyntheticPerson>[open, more]) {
          final Link got = _of(
            _run(id, contextFor(p, outcomes: onsets)),
            'wine',
          );
          expect(got.units, base.units, reason: id);
          expect(got.exposed, base.exposed, reason: id);
          expect(got.effect, base.effect, reason: id);
          expect(got.pValue, base.pValue, reason: id);
          expect(got.shown, base.shown, reason: id);
        }
      }
      // Set against another habit, the same glass is part of the day.
      final Link snackWith = _of(
        _run(foodDayEnergyId, contextFor(more)),
        'snack',
      );
      final Link snackWithout = _of(
        _run(foodDayEnergyId, contextFor(without)),
        'snack',
      );
      expect(snackWith.units, greaterThan(snackWithout.units));
    });

    test('a habit that is alcohol gets no alcohol link, and one that is '
        'caffeine no caffeine link', () {
      final LinkContext c = contextFor(person);
      expect(
        _run(foodDayAlcoholId, c).map((Link l) => l.habitId).toList()..sort(),
        <String>['coffee', 'snack'],
      );
      expect(
        _run(foodDayCaffeineId, c).map((Link l) => l.habitId).toList()..sort(),
        <String>['snack', 'wine'],
      );
      expect(_run(foodDayEnergyId, c), hasLength(3));
    });

    test('a day with no meal is no row, and a meal with no kcal is no day '
        'of kcal', () {
      final DateTime first = person.uses
          .where((HabitUse u) => u.habitId == 'snack')
          .map((HabitUse u) => u.day)
          .reduce((DateTime a, DateTime b) => a.isBefore(b) ? a : b);
      final DateTime last = person.uses
          .where((HabitUse u) => u.habitId == 'snack')
          .map((HabitUse u) => u.day)
          .reduce((DateTime a, DateTime b) => a.isAfter(b) ? a : b);
      final Set<DateTime> withMeal = <DateTime>{
        for (final FoodItem f in person.streams.food)
          if (!f.day.isBefore(first) && !f.day.isAfter(last)) f.day,
      };
      expect(withMeal.length, lessThan(daysBetween(first, last) + 1));
      final LinkContext c = contextFor(person);
      expect(_of(_run(foodDayEnergyId, c), 'snack').units, withMeal.length);
      expect(_of(_run(foodDayCaffeineId, c), 'snack').units, withMeal.length);
      // A meal logged with nothing in it on a day without one: a day with a
      // meal, of no caffeine, and no day of kcal.
      final DateTime empty = daysFrom(
        first,
        last,
      ).firstWhere((DateTime d) => !withMeal.contains(d));
      final LinkContext withEmpty = contextFor(
        personWith(
          person,
          streams: streamsWith(
            person.streams,
            food: <FoodItem>[
              ...person.streams.food,
              (
                day: empty,
                minutes: 12 * 60,
                kcal: null,
                caffeineMg: null,
                alcoholG: null,
                countsAs: '',
              ),
            ],
          ),
        ),
      );
      expect(
        _of(_run(foodDayEnergyId, withEmpty), 'snack').units,
        withMeal.length,
      );
      expect(
        _of(_run(foodDayCaffeineId, withEmpty), 'snack').units,
        withMeal.length + 1,
      );
    });

    test('today is never a row: a meal after the last whole day changes '
        'nothing', () {
      final DateTime today = addDays(person.through, 1);
      final SyntheticPerson withToday = personWith(
        person,
        streams: streamsWith(
          person.streams,
          food: <FoodItem>[
            ...person.streams.food,
            (
              day: today,
              minutes: 8 * 60,
              kcal: 5000,
              caffeineMg: 900,
              alcoholG: 90,
              countsAs: '',
            ),
          ],
        ),
      );
      for (final String id in _all) {
        final Link base = _of(
          _run(id, contextFor(person, outcomes: onsets)),
          'snack',
        );
        final Link got = _of(
          _run(id, contextFor(withToday, outcomes: onsets)),
          'snack',
        );
        expect(got.units, base.units, reason: id);
        expect(got.pValue, base.pValue, reason: id);
        expect(got.refusal, base.refusal, reason: id);
      }
    });

    test('the last meal needs Apple Health, says so, and runs with it', () {
      final List<Link> without = _run(foodDayLastMealId, contextFor(person));
      expect(without, hasLength(3));
      for (final Link l in without) {
        expect(l.refusal, LinkRefusal.needsHealth);
        expect(l.pValue, isNull);
      }
      // Health values, but no night among them.
      final List<Link> noNights = _run(
        foodDayLastMealId,
        contextFor(
          person,
          outcomes: <DailyOutcome>[
            DailyOutcome(date: personStart, metricId: 'steps', value: 4000),
          ],
        ),
      );
      expect(
        noNights.every((Link l) => l.refusal == LinkRefusal.needsHealth),
        isTrue,
      );
      final Link snack = _of(
        _run(foodDayLastMealId, contextFor(person, outcomes: onsets)),
        'snack',
      );
      expect(snack.pValue, isNotNull);
      expect(snack.units, greaterThan(100));
      // Nothing of the night is kept with the link.
      expect(snack.figures.keys, isNot(contains(cutFigure)));
      expect(snack.figures.keys, isNot(contains(leastFigure)));
    });

    test('too little of a stream is refused before it is tested, with what '
        'is short', () {
      final SyntheticPerson brief = syntheticPerson(Random(9), days: 12);
      for (final String id in _all) {
        for (final Link l in _run(
          id,
          contextFor(brief, outcomes: nights(brief, Random(1))),
        )) {
          expect(l.refusal, LinkRefusal.tooFewDays, reason: id);
          expect(l.pValue, isNull, reason: id);
          expect(l.figures[shortFigure], isNotNull, reason: id);
        }
      }
      // Alcohol logged on five days only: the days are there, the stream
      // is not.
      int kept = 0;
      final SyntheticPerson dry = personWith(
        person,
        streams: streamsWith(
          person.streams,
          food: <FoodItem>[
            for (final FoodItem f in person.streams.food)
              if (f.alcoholG == null || (f.countsAs.isEmpty && kept++ < 5))
                f
              else
                (
                  day: f.day,
                  minutes: f.minutes,
                  kcal: f.kcal,
                  caffeineMg: f.caffeineMg,
                  alcoholG: null,
                  countsAs: f.countsAs,
                ),
          ],
        ),
      );
      final Link few = _of(_run(foodDayAlcoholId, contextFor(dry)), 'snack');
      expect(few.refusal, LinkRefusal.tooFewDays);
      expect(few.pValue, isNull);
      expect(few.figures[shortFigure], BodyShort.stream);
      expect(few.figures[haveFigure], 5);
      expect(few.figures[needFigure], 14);
    });
  });
}
