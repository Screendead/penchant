// Invented foods and meals for the Food page's tests, and the stores under
// it.

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/one_event/event_reads.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/writes/queued_write_journal.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'fake_intake_store.dart';
import 'fake_sealer.dart';
import 'fakes.dart';

final DateTime foodNow = DateTime(2026, 12, 9, 20, 10);
final DateTime foodToday = startOfDay(foodNow);

Food food(
  String name,
  Map<Nutrient, double> per100, {
  String? brand,
  double? serving,
  double? pack,
  FoodUnit unit = FoodUnit.g,
  FoodSource source = FoodSource.label,
}) => Food(
  name: name,
  brand: brand,
  unit: unit,
  per100: Nutrients(per100),
  serving: serving,
  pack: pack,
  source: source,
  at: DateTime(2026, 12, 3),
);

final Food skyr = food(
  'Skyr, plain',
  const <Nutrient, double>{
    Nutrient.kcal: 63,
    Nutrient.proteinG: 11,
    Nutrient.carbG: 4,
    Nutrient.sugarG: 4,
    Nutrient.fatG: 0.2,
    Nutrient.satFatG: 0.1,
    Nutrient.fibreG: 0,
    Nutrient.saltG: 0.1,
    Nutrient.calciumMg: 150,
    Nutrient.b12Ug: 0.4,
  },
  brand: 'Northfold',
  serving: 150,
  pack: 450,
);
final Food oats = food('Rolled oats', const <Nutrient, double>{
  Nutrient.kcal: 374,
  Nutrient.proteinG: 11,
  Nutrient.carbG: 60,
  Nutrient.sugarG: 1.1,
  Nutrient.fatG: 8,
  Nutrient.satFatG: 1.5,
  Nutrient.fibreG: 9,
  Nutrient.saltG: 0.01,
  Nutrient.ironMg: 4.2,
  Nutrient.magnesiumMg: 138,
}, serving: 40);
final Food soya = food(
  'Soya milk, unsweetened',
  const <Nutrient, double>{
    Nutrient.kcal: 33,
    Nutrient.proteinG: 3.3,
    Nutrient.carbG: 0.2,
    Nutrient.sugarG: 0.1,
    Nutrient.fatG: 1.8,
    Nutrient.satFatG: 0.3,
    Nutrient.fibreG: 0.5,
    Nutrient.saltG: 0.1,
    Nutrient.calciumMg: 120,
    Nutrient.vitDUg: 0.8,
    Nutrient.b12Ug: 0.4,
    Nutrient.iodineUg: 23,
  },
  unit: FoodUnit.ml,
  serving: 200,
  pack: 1000,
);
final Food chilli = food('Leftover bean chilli', const <Nutrient, double>{
  Nutrient.kcal: 110,
  Nutrient.proteinG: 6,
  Nutrient.carbG: 14,
  Nutrient.fatG: 3,
}, source: FoodSource.estimate);

final List<Food> foods = <Food>[chilli, soya, oats, skyr];

MealItem of(Food f, double amount, [AmountUnit? unit]) {
  final AmountUnit u =
      unit ?? (f.unit == FoodUnit.g ? AmountUnit.g : AmountUnit.ml);
  return MealItem(
    name: f.name,
    saved: true,
    amount: amount,
    unit: u,
    est: f.source == FoodSource.estimate,
    nutrients: f.nutrientsFor(amount, u)!,
  );
}

MealItem guess(
  String name,
  double amount,
  AmountUnit unit,
  Map<Nutrient, double> n,
) => MealItem(
  name: name,
  amount: amount,
  unit: unit,
  est: true,
  nutrients: Nutrients(n),
);

LoggedMeal meal(
  String id,
  DateTime day,
  String text,
  List<MealItem> items, {
  String? time,
}) => LoggedMeal(
  MealEntry(day: day, time: time, text: text, items: items, at: day),
  id: id,
  createdAt: day.add(const Duration(hours: 12)),
);

final LoggedMeal breakfast = meal(
  'breakfast',
  foodToday,
  'Porridge with skyr',
  <MealItem>[of(oats, 60), of(skyr, 150), of(soya, 1, AmountUnit.serving)],
  time: '08:10',
);
final LoggedMeal lunch = meal(
  'lunch',
  foodToday,
  'Chicken wrap from the place by the station',
  <MealItem>[
    guess('Chicken wrap', 1, AmountUnit.serving, const <Nutrient, double>{
      Nutrient.kcal: 560,
      Nutrient.proteinG: 34,
      Nutrient.carbG: 52,
      Nutrient.fatG: 22,
      Nutrient.saltG: 2.1,
    }),
  ],
  time: '13:05',
);
final LoggedMeal dinner = meal(
  'dinner',
  foodToday,
  'Salmon, potatoes and greens',
  <MealItem>[
    guess('Salmon fillet', 130, AmountUnit.g, const <Nutrient, double>{
      Nutrient.kcal: 270,
      Nutrient.proteinG: 28,
      Nutrient.carbG: 0,
      Nutrient.fatG: 17,
      Nutrient.satFatG: 3,
      Nutrient.omega3G: 2.6,
      Nutrient.vitDUg: 9,
      Nutrient.b12Ug: 4,
      Nutrient.seleniumUg: 30,
    }),
    guess('Potatoes, boiled', 250, AmountUnit.g, const <Nutrient, double>{
      Nutrient.kcal: 215,
      Nutrient.proteinG: 4.5,
      Nutrient.carbG: 47,
      Nutrient.fatG: 0.3,
      Nutrient.fibreG: 4.5,
      Nutrient.vitCMg: 22,
      Nutrient.potassiumMg: 900,
    }),
  ],
  time: '19:20',
);

/// What an older build kept in the coach's state.
final MealRecord older = MealRecord(
  day: foodToday,
  time: '16:30',
  text: 'Protein bar and a coffee',
  at: foodToday.add(const Duration(hours: 16)),
  proteinG: 20,
  kcal: 210,
);

/// Some 60 of the last 90 days, some only part known.
List<LoggedMeal> past() => <LoggedMeal>[
  for (int i = 1; i < 90; i++)
    if (i % 7 != 3 && i % 11 != 5)
      meal('past$i', addDays(foodToday, -i), 'The day’s food', <MealItem>[
        of(skyr, 300.0 + (i * 37) % 200),
        of(oats, 80.0 + (i * 23) % 90),
        of(soya, 400),
        if (i % 4 != 0)
          guess('Dinner', 1, AmountUnit.serving, <Nutrient, double>{
            Nutrient.kcal: 700.0 + (i * 53) % 500,
            if (i % 5 != 0) Nutrient.proteinG: 40.0 + (i * 13) % 35,
          }),
      ], time: '18:00'),
];

TrainingProfile foodProfile() => TrainingProfile(
  birthYear: 1990,
  weekdays: const <int>{1, 3, 5},
  equipment: const <Equipment>{Equipment.dumbbells},
  startedOn: DateTime(2026, 11, 2),
  weekSetAt: DateTime(2026, 11, 2),
  bodyKg: 72,
);

/// A log held in memory; [refuse] is thrown by the next write.
class FakeMealStore implements MealStore {
  final List<MealWrite> writes = <MealWrite>[];
  Object? refuse;

  /// The server's answer to the next writes.
  Future<void> Function() server = () async {};

  @override
  Future<SentWrite> write(String uid, MealWrite change) async {
    if (refuse case final Object e) throw e;
    writes.add(change);
    return SentWrite(
      server(),
      collection: 'meals',
      id: change.id,
      op: change.entry == null
          ? WriteOp.delete
          : change.creates
          ? WriteOp.create
          : WriteOp.update,
    );
  }

  @override
  Stream<List<LoggedMeal>> watch(String uid, DateTime since) =>
      const Stream<List<LoggedMeal>>.empty();

  @override
  Future<LoggedMeal?> read(String id) async => null;

  @override
  String newId() => 'new';
}

/// No entries anywhere, for a log whose meals name none.
class NoEntries implements EventReads {
  const NoEntries();

  @override
  Future<List<ViceActivity>> entries(
    String uid,
    Iterable<String> ids, {
    bool fresh = false,
  }) async => const <ViceActivity>[];

  @override
  Future<List<ViceActivity>?> between(
    String uid,
    DateTime from,
    DateTime to, {
    required bool server,
  }) async => const <ViceActivity>[];

  @override
  Future<List<LoggedMeal>?> mealsSince(
    String uid,
    DateTime since, {
    required bool server,
  }) async => const <LoggedMeal>[];

  @override
  Future<bool> gone(String uid, String id) async => false;
}

List<Override> foodOverrides({
  required List<LoggedMeal> log,
  CoachState state = const CoachState(),
  MealStore? store,
  FakeIntakeStore? foods,
}) {
  final User user = FakeUser('someone');
  return <Override>[
    userProvider.overrideWith((Ref ref) => Stream<User?>.value(user)),
    offlineProvider.overrideWith((Ref ref) => Stream<bool>.value(false)),
    memoryJournal(),
    sealerProvider.overrideWithValue(FakeSealer()),
    // Watches the user as the real one does, which keeps the uid to hand.
    mealsProvider.overrideWith((Ref ref) {
      ref.watch(userProvider);
      return AsyncData<List<LoggedMeal>>(log);
    }),
    mealStoreProvider.overrideWithValue(store ?? FakeMealStore()),
    eventReadsProvider.overrideWithValue(const NoEntries()),
    intakeStoreProvider.overrideWithValue(foods ?? FakeIntakeStore(state)),
    coachStateProvider.overrideWithValue(AsyncData<CoachState?>(state)),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(foodProfile()),
    ),
  ];
}
