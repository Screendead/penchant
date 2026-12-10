// One invented day, used by every still of the one-app pitch. Every figure a
// still shows is worked out from here by the app's own arithmetic.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/widgets/day_dial.dart';

import '../fakes.dart';
import '../train_food_ui_fixtures.dart' show food, meal, oats, of, skyr, soya;

/// A Wednesday.
final DateTime today = DateTime(2026, 12, 9);
DateTime at(int hour, int minute) =>
    DateTime(today.year, today.month, today.day, hour, minute);

final DateTime afternoon = at(15, 30);
final DateTime drinkAt = at(14, 10);

Vice _habit(
  String id,
  String name,
  int order, {
  Unit unit = Unit.item,
  String? many,
  String? one,
}) => Vice(
  id: id,
  name: name,
  unit: unit,
  unitLabel: many,
  unitSingular: one,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, order)),
  archived: false,
);

final Vice coffee = _habit('coffee', 'Coffee', 1, many: 'cups', one: 'cup');
final Vice junk = _habit('junk', 'Junk food', 2);
final Vice alcohol = _habit('alcohol', 'Alcohol', 3, unit: Unit.drink);
final Vice late = _habit('late', 'Late nights', 4, unit: Unit.time);
final Vice energy = _habit(
  'energy',
  'Energy drinks',
  5,
  many: 'cans',
  one: 'can',
);
final List<Vice> habits = <Vice>[coffee, junk, alcohol, late, energy];
final Map<String, HabitMark> marks = habitMarks(habits);

List<ViceActivity> activitiesAt(
  DateTime now, {
  bool drink = true,
  bool second = false,
}) => <ViceActivity>[
  for (final (Vice v, DateTime t) in <(Vice, DateTime)>[
    (late, at(0, 40)),
    (coffee, at(7, 40)),
    (coffee, at(10, 45)),
    if (drink) ...<(Vice, DateTime)>[(energy, drinkAt), (junk, drinkAt)],
    if (second) ...<(Vice, DateTime)>[(energy, at(14, 20)), (junk, at(14, 20))],
  ])
    if (!t.isAfter(now)) fakeActivity(v.id, 1, t),
];

/// The day's beads. The drink's second bead takes the first one's habit for
/// its place only, so that the dial steps it out over the first at the one
/// time, as it does a habit's second entry in an hour.
List<DialEntry> beads(DateTime now) => <DialEntry>[
  for (final ViceActivity a in activitiesAt(now))
    DialEntry(
      id: a.id,
      vice: a.viceID == junk.id
          ? energy
          : habits.firstWhere((Vice v) => v.id == a.viceID),
      mark: marks[a.viceID]!,
      quantity: 1,
      at: a.createdAt.toDate(),
    ),
];

num totalOf(Vice v, DateTime now) =>
    activitiesAt(now).where((ViceActivity a) => a.viceID == v.id).length;

final Food drinkFood = food(
  'Energy drink',
  const <Nutrient, double>{
    Nutrient.kcal: 47,
    Nutrient.proteinG: 0,
    Nutrient.carbG: 11.6,
    Nutrient.sugarG: 11,
    Nutrient.fatG: 0,
    Nutrient.satFatG: 0,
    Nutrient.fibreG: 0,
    Nutrient.saltG: 0.2,
    Nutrient.caffeineMg: 32,
  },
  unit: FoodUnit.ml,
  serving: 500,
  pack: 500,
);
final Food flatWhite = food(
  'Flat white',
  const <Nutrient, double>{
    Nutrient.kcal: 45,
    Nutrient.proteinG: 2.6,
    Nutrient.carbG: 3.9,
    Nutrient.sugarG: 3.8,
    Nutrient.fatG: 2.1,
    Nutrient.satFatG: 1.3,
    Nutrient.fibreG: 0,
    Nutrient.saltG: 0.1,
    Nutrient.caffeineMg: 40,
  },
  unit: FoodUnit.ml,
  serving: 200,
);
final Food wrap = food('Chicken wrap', const <Nutrient, double>{
  Nutrient.kcal: 230,
  Nutrient.proteinG: 12,
  Nutrient.carbG: 25,
  Nutrient.sugarG: 2,
  Nutrient.fatG: 8.5,
  Nutrient.satFatG: 2,
  Nutrient.fibreG: 2,
  Nutrient.saltG: 1,
}, serving: 220);

/// What a meal counted as, beside it: the join as the stills draw it.
typedef Eaten = ({LoggedMeal meal, List<Vice> counts});

Eaten _cup(String id, String time) => (
  meal: meal(id, today, 'Flat white', <MealItem>[
    of(flatWhite, 200),
  ], time: time),
  counts: <Vice>[coffee],
);
final Eaten porridge = (
  meal: meal('porridge', today, 'Porridge with skyr', <MealItem>[
    of(oats, 60),
    of(skyr, 150),
    of(soya, 1, AmountUnit.serving),
  ], time: '08:10'),
  counts: const <Vice>[],
);
final Eaten lunch = (
  meal: meal('lunch', today, 'Chicken wrap', <MealItem>[
    of(wrap, 220),
  ], time: '13:05'),
  counts: const <Vice>[],
);
final Eaten drink = (
  meal: meal('drink', today, 'Energy drink, 500 ml', <MealItem>[
    of(drinkFood, 500),
  ], time: '14:10'),
  counts: <Vice>[energy, junk],
);

/// All five things eaten or drunk, in time order.
final List<Eaten> eaten = <Eaten>[
  _cup('cup1', '07:40'),
  porridge,
  _cup('cup2', '10:45'),
  lunch,
  drink,
];
FoodDay foodDayOf(Iterable<Eaten> all) =>
    FoodDay.of(<LoggedMeal>[for (final Eaten e in all) e.meal], today);
final FoodDay foodDay = foodDayOf(eaten);

/// The minutes of what has no bead, which the dial's rim marks.
final List<double> rimMeals = <double>[
  for (final Eaten e in eaten)
    if (e.counts.isEmpty)
      int.parse(e.meal.entry.time!.substring(0, 2)) * 60.0 +
          int.parse(e.meal.entry.time!.substring(3)),
];

String dayFigure(FoodDay d, Nutrient n) => figureNumber(n, d.totals[n]!);
final Nutrients drinkFigures = drink.meal.entry.items.single.nutrients;

/// "235 kcal", "160 mg caffeine".
final String drinkKcal = figureWords(Nutrient.kcal, drinkFigures.kcal!);
final String drinkCaffeine =
    '${figureWords(Nutrient.caffeineMg, drinkFigures[Nutrient.caffeineMg]!)}'
    ' caffeine';
final String drinkSugar =
    '${figureWords(Nutrient.sugarG, drinkFigures[Nutrient.sugarG]!)} sugar';

final TrainingProfile profile = TrainingProfile(
  weekSetAt: DateTime(2026, 12, 7, 8),
  startedOn: DateTime(2026, 11, 2),
  birthYear: 1990,
  startWeek: 6,
  weekdays: const <int>{1, 2, 3, 5, 6},
  equipment: const <Equipment>{Equipment.dumbbells},
  bodyKg: 72,
);
final ScheduledSession session = upcoming(
  profile: profile,
  logs: const <SessionLog>[],
  readiness: const Readiness.unknown(),
  now: afternoon,
).first;

// Monday's and yesterday's, done; how yesterday's sits today is the one thing
// waiting on an answer.
final List<SessionLog> earlierSessions = <SessionLog>[
  for (final int back in const <int>[1, 2])
    if (upcoming(
          profile: profile,
          logs: const <SessionLog>[],
          readiness: const Readiness.unknown(),
          now: addDays(at(9, 0), -back),
        ).first
        case final ScheduledSession s)
      SessionLog(
        id: 'back$back',
        sessionKey: s.plan.key,
        plannedFor: startOfDay(s.at),
        outcome: SessionOutcome.done,
        startedAt: addDays(at(18, 0), -back),
        loggedAt: addDays(at(18, 45), -back),
        effort: 13,
        feltNextDay: back == 1 ? null : Felt.values.first,
        served: snapshotOf(s.plan)?.forLog,
        ref: s.ref,
      ),
];

const String coachWords = 'Take the 12.5s and stop two short of failure.';
