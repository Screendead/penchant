// One invented day for the screens of "one event, logged once": the habits,
// their entries, and the foods and meals that went with them.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/intake/intake_store.dart' show IntakeSave;
import 'package:tracker/writes/tracker_writes.dart';

import 'fakes.dart';
import 'train_food_ui_fixtures.dart' show food, oats, of, skyr, soya;

/// A Wednesday.
final DateTime eventDay = DateTime(2026, 12, 9);
DateTime at(int hour, int minute) => DateTime(2026, 12, 9, hour, minute);
final DateTime drinkAt = at(14, 10);

Vice _habit(
  String id,
  String name,
  int order, {
  Unit unit = Unit.item,
  String? many,
  String? one,
  ViceCategory category = ViceCategory.other,
  bool archived = false,
}) => Vice(
  id: id,
  name: name,
  unit: unit,
  unitLabel: many,
  unitSingular: one,
  category: category,
  categoryStored: true,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, order)),
  archived: archived,
);

final Vice coffee = _habit(
  'coffee',
  'Coffee',
  1,
  many: 'cups',
  one: 'cup',
  category: ViceCategory.caffeine,
);
final Vice junk = _habit('junk', 'Junk food', 2, category: ViceCategory.food);
final Vice alcohol = _habit(
  'alcohol',
  'Alcohol',
  3,
  unit: Unit.drink,
  category: ViceCategory.alcohol,
);
final Vice late = _habit('late', 'Late nights', 4, unit: Unit.time);
final Vice energy = _habit(
  'energy',
  'Energy drinks',
  5,
  many: 'cans',
  one: 'can',
  category: ViceCategory.caffeine,
);
final List<Vice> habits = <Vice>[coffee, junk, alcohol, late, energy];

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

List<ViceActivity> entriesAt(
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

const FoodCounts _drinkCounts = FoodCounts(
  size: 500,
  habits: <HabitAmount>[HabitAmount('energy', 1), HabitAmount('junk', 1)],
);
final Food countedDrink = drinkFood.copyWith(counts: _drinkCounts);
final Food countedFlatWhite = flatWhite.copyWith(
  counts: const FoodCounts(
    size: 200,
    habits: <HabitAmount>[HabitAmount('coffee', 1)],
  ),
);
final List<Food> savedFoods = <Food>[
  oats,
  skyr,
  soya,
  wrap,
  countedFlatWhite,
  countedDrink,
];

Usual usual(Food f) => Usual(
  food: f.name,
  amount: 1,
  unit: AmountUnit.serving,
  at: DateTime(2026, 12, 1),
);

/// The state with both drinks answered for.
CoachState eventState({
  List<Food>? foods,
  Map<String, Usual>? usuals,
  Set<String> unshared = const <String>{},
  List<UndoRecord> undos = const <UndoRecord>[],
}) => CoachState(
  foods: foods ?? savedFoods,
  usuals:
      usuals ??
      <String, Usual>{
        'coffee': usual(countedFlatWhite),
        'energy': usual(countedDrink),
      },
  unshared: unshared,
  undos: undos,
);

String entryId(Vice v, DateTime t) => '${v.id}-1-${t.toIso8601String()}';

LoggedMeal _drank(
  Food f,
  String id,
  DateTime t,
  List<Vice> as, {
  bool guess = true,
  MealVia? via = MealVia.tap,
}) => LoggedMeal(
  MealEntry(
    day: eventDay,
    time: '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}',
    text: '${f.name}, ${f.serving!.round()} ${f.unit.name}',
    items: <MealItem>[
      of(f, 1, AmountUnit.serving).counting(<ItemCount>[
        for (final Vice v in as)
          ItemCount(habit: v.id, amount: 1, entry: entryId(v, t)),
      ], guess: guess),
    ],
    at: t,
    via: via,
  ),
  id: id,
  createdAt: t,
);

LoggedMeal drinkMeal({bool guess = true, MealVia? via = MealVia.tap}) => _drank(
  countedDrink,
  'drink',
  drinkAt,
  <Vice>[energy, junk],
  guess: guess,
  via: via,
);

/// The day's meals, newest logged first.
List<LoggedMeal> mealsOfDay({LoggedMeal? drink}) => <LoggedMeal>[
  drink ?? drinkMeal(),
  LoggedMeal(
    MealEntry(
      day: eventDay,
      time: '13:05',
      text: 'Chicken wrap',
      items: <MealItem>[of(wrap, 220)],
      at: at(13, 5),
    ),
    id: 'lunch',
    createdAt: at(13, 5),
  ),
  _drank(countedFlatWhite, 'cup2', at(10, 45), <Vice>[coffee]),
  LoggedMeal(
    MealEntry(
      day: eventDay,
      time: '08:10',
      text: 'Porridge with skyr',
      items: <MealItem>[
        of(oats, 60),
        of(skyr, 150),
        of(soya, 1, AmountUnit.serving),
      ],
      at: at(8, 10),
    ),
    id: 'porridge',
    createdAt: at(8, 10),
  ),
  _drank(countedFlatWhite, 'cup1', at(7, 40), <Vice>[coffee]),
];

/// Says yes to everything and writes nothing; [calls] names what was asked.
class FakeOneEvent implements OneEvent {
  FakeOneEvent({this.logged, this.coachs});

  final LoggedMeal? logged;
  final CoachHas? coachs;
  final List<String> calls = <String>[];

  late final FakeLogged event = FakeLogged(logged, coachs);

  @override
  LoggedEvent tap({
    required Vice vice,
    required num amount,
    required DateTime at,
    required LoggedVia via,
    String? id,
    List<String> triggers = const <String>[],
    int? urge,
    String? note,
    double? abv,
    double? caffeineMg,
  }) => event;

  @override
  Future<LoggedEvent> pickFood(
    Food food,
    double amount,
    AmountUnit unit, {
    DateTime? at,
  }) async {
    calls.add('pick ${food.name} $amount ${unit.name}');
    return event;
  }

  @override
  Future<EventEdit?> setFood(
    String entry, {
    Food? food,
    double? amount,
    AmountUnit? unit,
  }) async {
    calls.add('set ${food?.name}');
    return event;
  }

  @override
  Future<EventEdit> deleteMeal(LoggedMeal meal) async {
    calls.add('delete ${meal.id}');
    return event;
  }

  @override
  Future<EventEdit?> itWasAnother(String meal) async {
    calls.add('another $meal');
    return event;
  }

  @override
  Future<EventEdit?> itWasAnotherEntry(String undo) async {
    calls.add('another entry $undo');
    return event;
  }

  @override
  Future<IntakeSave> setShared(String habit, {required bool shared}) async {
    calls.add('share $habit $shared');
    return IntakeSave.saved;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class FakeLogged implements LoggedEvent, EventEdit {
  FakeLogged(this.meal, this._coachs);

  final CoachHas? _coachs;
  bool undone = false;

  @override
  final LoggedMeal? meal;

  @override
  String get id => entryId(energy, drinkAt);

  @override
  SentWrite? get sent => null;

  @override
  List<ItemCount> get also => <ItemCount>[
    for (final ItemCount c
        in meal?.entry.items.firstOrNull?.counts ?? const <ItemCount>[])
      if (c.entry != id) c,
  ];

  @override
  Future<CoachHas?> get coachHas async => _coachs;

  @override
  Future<void> undo() async => undone = true;
}
