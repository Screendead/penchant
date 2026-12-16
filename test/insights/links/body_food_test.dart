import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/links/body_judge.dart';
import 'package:tracker/insights/links/body_words.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_streams.dart';

import 'body_support.dart';
import 'synthetic_person.dart';

// The food comparisons of the streams family on made-up people with no
// link, and the rules of the stream. The shares are measured, never tuned:
// one over its line means the comparison is not holding something fixed, and
// the comparison is what to change. The week as a confound, and how often a
// planted difference is found, are in body_food_week_test.dart.

const List<String> _all = <String>[
  foodDayCaffeineId,
  foodDayAlcoholId,
  foodDayEnergyId,
  foodDayLastMealId,
  foodAfterEnergyId,
];

void main() {
  // Wine and Snack give a p-value each; Coffee is daily and Wine is alcohol,
  // so alcohol with meals is judged against Snack alone here.
  test('with no link, each food comparison rejects at its rate and shows '
      'few cards', () {
    final Random r = Random(20261216);
    expectNull(
      'plain',
      measure(_all, 1000, () {
        final SyntheticPerson person = syntheticPerson(r);
        return contextFor(person, outcomes: nights(person, r));
      }),
      750,
    );
  });

  test('on 90 days the rates hold too', () {
    final Random r = Random(20261217);
    expectNull(
      '90 days',
      measure(_all, 600, () {
        final SyntheticPerson person = syntheticPerson(r, days: 90);
        return contextFor(person, outcomes: nights(person, r));
      }),
      500,
    );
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
        final Link base = linkOf(
          runBody(id, contextFor(without, outcomes: onsets)),
          'wine',
        );
        expect(base.pValue, isNotNull, reason: id);
        for (final SyntheticPerson p in <SyntheticPerson>[open, more]) {
          final Link got = linkOf(
            runBody(id, contextFor(p, outcomes: onsets)),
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
      final Link snackWith = linkOf(
        runBody(foodDayEnergyId, contextFor(more)),
        'snack',
      );
      final Link snackWithout = linkOf(
        runBody(foodDayEnergyId, contextFor(without)),
        'snack',
      );
      expect(snackWith.units, greaterThan(snackWithout.units));
    });

    test('a habit that is alcohol gets no alcohol link, and one that is '
        'caffeine no caffeine link', () {
      final LinkContext c = contextFor(person);
      expect(
        runBody(foodDayAlcoholId, c).map((Link l) => l.habitId).toList()
          ..sort(),
        <String>['coffee', 'snack'],
      );
      expect(
        runBody(foodDayCaffeineId, c).map((Link l) => l.habitId).toList()
          ..sort(),
        <String>['snack', 'wine'],
      );
      expect(runBody(foodDayEnergyId, c), hasLength(3));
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
      expect(
        linkOf(runBody(foodDayEnergyId, c), 'snack').units,
        withMeal.length,
      );
      expect(
        linkOf(runBody(foodDayCaffeineId, c), 'snack').units,
        withMeal.length,
      );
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
        linkOf(runBody(foodDayEnergyId, withEmpty), 'snack').units,
        withMeal.length,
      );
      expect(
        linkOf(runBody(foodDayCaffeineId, withEmpty), 'snack').units,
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
        final Link base = linkOf(
          runBody(id, contextFor(person, outcomes: onsets)),
          'snack',
        );
        final Link got = linkOf(
          runBody(id, contextFor(withToday, outcomes: onsets)),
          'snack',
        );
        expect(got.units, base.units, reason: id);
        expect(got.pValue, base.pValue, reason: id);
        expect(got.refusal, base.refusal, reason: id);
      }
    });

    test('the last meal needs Apple Health, says so, and runs with it', () {
      final List<Link> without = runBody(foodDayLastMealId, contextFor(person));
      expect(without, hasLength(3));
      for (final Link l in without) {
        expect(l.refusal, LinkRefusal.needsHealth);
        expect(l.pValue, isNull);
      }
      // Health values, but no night among them.
      final List<Link> noNights = runBody(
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
      final Link snack = linkOf(
        runBody(foodDayLastMealId, contextFor(person, outcomes: onsets)),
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
        for (final Link l in runBody(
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
      final Link few = linkOf(
        runBody(foodDayAlcoholId, contextFor(dry)),
        'snack',
      );
      expect(few.refusal, LinkRefusal.tooFewDays);
      expect(few.pValue, isNull);
      expect(few.figures[shortFigure], BodyShort.stream);
      expect(few.figures[haveFigure], 5);
      expect(few.figures[needFigure], 14);
    });
  });
}
