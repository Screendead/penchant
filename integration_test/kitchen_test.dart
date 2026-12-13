import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart' hide Settings;
import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/crypto/journal_field_sealer.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/sealed.dart';
import 'package:tracker/firebase_init.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/ui/kitchen_page.dart';
import 'package:tracker/train/kitchen/ui/meal_sheet.dart' show MealSheet;
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/kitchen/ui/shopping_page.dart' show ShoppingPage;
import 'package:tracker/train/ui/train_chips.dart';
import 'package:tracker/widgets/place_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';

import 'support.dart';

const GetOptions _server = GetOptions(source: Source.server);

// The kitchen and meal plans are sealed with the file envelope, which
// e2eSealer does not make; the stores get the app's sealer under its key.
final JournalFieldSealer _sealer = JournalFieldSealer(
  Sealer(aes: AesGcm.with256bits(), key: List<int>.filled(32, 7)),
);

Map<String, Object?> _cooked(
  String slot,
  String time,
  String name,
  List<num> per,
  List<(String, num, String)> ingredients,
) => <String, Object?>{
  'slot': slot,
  'time': time,
  'name': name,
  'servings': 1,
  'per': <String, Object?>{
    'kcal': per[0],
    'proteinG': per[1],
    'carbG': per[2],
    'fatG': per[3],
    'fibreG': per[4],
  },
  'minutes': 15,
  'ingredients': <Object?>[
    for (final (String n, num a, String u) in ingredients)
      <String, Object?>{'name': n, 'amount': a, 'unit': u},
  ],
  'steps': <String>[
    'Get everything out.',
    'Cook it through.',
    'Plate it up and eat.',
  ],
};

// Today's meals are named apart from the rest of the week's, so each is one
// row on the page.
const String _todayBreakfast = 'Greek yoghurt, oats and berries';
const String _todayLunch = 'Chicken, rice and peas';
const String _todayDinner = 'Beef chilli with rice';

List<Map<String, Object?>> _todaysMeals() => <Map<String, Object?>>[
  _cooked(
    'breakfast',
    '07:30',
    _todayBreakfast,
    <num>[520, 40, 62, 12, 8],
    <(String, num, String)>[
      ('Greek yoghurt', 250, 'g'),
      ('Oats', 50, 'g'),
      ('Frozen berries', 100, 'g'),
    ],
  ),
  _cooked(
    'lunch',
    '12:30',
    _todayLunch,
    <num>[780, 55, 90, 20, 7],
    <(String, num, String)>[
      ('Chicken thighs', 200, 'g'),
      ('Rice', 75, 'g'),
      ('Frozen peas', 100, 'g'),
    ],
  ),
  _cooked(
    'dinner',
    '19:00',
    _todayDinner,
    <num>[950, 62, 85, 38, 16],
    <(String, num, String)>[
      ('Beef mince', 250, 'g'),
      ('Kidney beans', 1, 'item'),
      ('Rice', 75, 'g'),
    ],
  ),
];

List<Map<String, Object?>> _otherMeals() => <Map<String, Object?>>[
  _cooked(
    'breakfast',
    '07:30',
    'Eggs on sourdough',
    <num>[540, 32, 45, 24, 6],
    <(String, num, String)>[('Eggs', 3, 'item'), ('Sourdough', 2, 'item')],
  ),
  _cooked(
    'lunch',
    '12:30',
    'Tuna and bean salad',
    <num>[690, 48, 55, 28, 14],
    <(String, num, String)>[
      ('Tuna', 1, 'item'),
      ('Cannellini beans', 1, 'item'),
      ('Cherry tomatoes', 150, 'g'),
    ],
  ),
  _cooked(
    'dinner',
    '19:00',
    'Salmon, potatoes and greens',
    <num>[820, 50, 70, 34, 10],
    <(String, num, String)>[
      ('Salmon fillet', 1, 'item'),
      ('New potatoes', 300, 'g'),
      ('Green beans', 100, 'g'),
    ],
  ),
];

// A whole week from this Monday, as the coach's set_meal_plan writes it.
MealPlan _thisWeek(DateTime today) {
  final DateTime monday = addDays(today, -(today.weekday - 1));
  final MealPlan? plan = MealPlan.fromJson(<String, Object?>{
    'v': 1,
    'weekStart': dayKey(monday),
    'kcal': 2300,
    'why': 'Built around what is in the kitchen.',
    'days': <Object?>[
      for (int i = 0; i < 7; i++)
        <String, Object?>{
          'day': dayKey(addDays(monday, i)),
          'meals': addDays(monday, i) == today ? _todaysMeals() : _otherMeals(),
        },
    ],
    'at': DateTime.now().millisecondsSinceEpoch,
  });
  return plan!;
}

KitchenItem _item(String name, KitchenPlace place, double amount) =>
    KitchenItem(
      name: name,
      place: place,
      amount: amount,
      unit: KitchenUnit.g,
      at: DateTime.now(),
    );

// By the owner query, as the app reads the kitchen: the rules refuse a get
// of a document that is gone, since it has no owner to match.
Future<KitchenItem?> _onServer(String id) async {
  final QuerySnapshot<Map<String, dynamic>> kitchen = await FirebaseFirestore
      .instance
      .collection(kitchenItemsCollection)
      .where('ownerID', isEqualTo: FirebaseAuth.instance.currentUser!.uid)
      .get(_server);
  final QueryDocumentSnapshot<Map<String, dynamic>>? doc = kitchen.docs
      .where((QueryDocumentSnapshot<Map<String, dynamic>> d) => d.id == id)
      .firstOrNull;
  if (doc == null) return null;
  final Blob sealed = doc.data()[sealedField] as Blob;
  return KitchenItem.fromJson(
    jsonDecode(
      utf8.decode(
        await _sealer.openFile(
          sealed.bytes,
          context: sealContext(kitchenItemsCollection, id),
        ),
      ),
    ),
  );
}

final Finder _refused = find.textContaining(RegExp('^Not (saved|deleted)'));

Finder _foodTab(String label) => find.descendant(
  of: find.byType(TrainChoiceChips<FoodTab>),
  matching: find.text(label),
);

void main() {
  ensureE2EBinding();

  setUpAll(() async {
    requireEmulators();
    await initializeFirebase();
    await clearEmulators();
  });

  testWidgets('the kitchen and a meal plan are written sealed, read back and '
      'changed under the rules', (WidgetTester tester) async {
    final FirebaseFirestore firestore = FirebaseFirestore.instance;
    await tester.pumpWidget(
      e2eApp(
        overrides: <Override>[
          kitchenStoreProvider.overrideWithValue(
            FirestoreKitchenStore(firestore, _sealer),
          ),
          mealPlanStoreProvider.overrideWithValue(
            FirestoreMealPlanStore(firestore, _sealer),
          ),
        ],
      ),
    );
    await register(tester, 'e2e-kitchen@example.com');
    final String uid = FirebaseAuth.instance.currentUser!.uid;
    final ProviderContainer container = ProviderScope.containerOf(
      tester.element(find.byType(Homepage)),
    );
    final RejectedWrites rejected = container.read(
      rejectedWritesProvider.notifier,
    );

    // What the coach's apply writes: new items, then the week's plan.
    final KitchenStore kitchen = container.read(kitchenStoreProvider);
    final Map<String, String> ids = <String, String>{};
    for (final KitchenItem item in <KitchenItem>[
      _item('Greek yoghurt', KitchenPlace.fridge, 500),
      _item('Frozen peas', KitchenPlace.freezer, 400),
      _item('Oats', KitchenPlace.cupboard, 1000),
    ]) {
      final KitchenWrite w = KitchenWrite(
        kitchen.newId(),
        createdAt: DateTime.now(),
        creates: true,
        entry: item,
      );
      ids[item.name] = w.id;
      expect(
        await settleKitchen(rejected, await kitchen.write(uid, w), w),
        isTrue,
      );
    }
    final MealPlanStore plans = container.read(mealPlanStoreProvider);
    final DateTime today = startOfDay(DateTime.now());
    final MealPlanWrite plan = MealPlanWrite(
      plans.newId(),
      creates: true,
      plan: _thisWeek(today),
    );
    expect(
      await settleMealPlan(rejected, await plans.write(uid, plan), plan),
      isTrue,
    );
    await firestore.waitForPendingWrites().timeout(timeout);
    expect((await _onServer(ids['Greek yoghurt']!))?.amount, 500);
    expect(
      (await firestore
              .collection(mealPlansCollection)
              .doc(plan.id)
              .get(_server))
          .exists,
      isTrue,
    );

    // Food › Kitchen: change the yoghurt's amount in its editor.
    await tap(
      tester,
      find.descendant(of: find.byType(PlaceBar), matching: find.text('Food')),
    );
    await tap(tester, _foodTab(FoodTab.kitchen.label));
    await pumpUntil(tester, find.text('Greek yoghurt'));
    expect(find.text('1 kg'), findsOneWidget);
    await tap(tester, find.text('Greek yoghurt'));
    final Finder sheet = find.byType(KitchenItemSheet);
    await pumpUntilRouteSettled(tester, sheet);
    final Finder amount = find.byKey(const ValueKey<String>('kitchen-amount'));
    await tester.enterText(amount, '250');
    await tester.pump();
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tap(
      tester,
      find.descendant(of: sheet, matching: find.text(KitchenWords.save)),
    );
    await pumpUntil(tester, sheet, present: false);
    await pumpUntil(tester, find.text('250 g'));
    await firestore.waitForPendingWrites().timeout(timeout);
    final KitchenItem? changed = await _onServer(ids['Greek yoghurt']!);
    expect(changed?.amount, 250);
    expect(changed?.via, KitchenVia.person);

    // Remove the oats.
    await tap(tester, find.text('Oats'));
    await pumpUntilRouteSettled(tester, sheet);
    await tap(
      tester,
      find.descendant(of: sheet, matching: find.text(KitchenWords.remove)),
    );
    await pumpUntil(tester, sheet, present: false);
    await pumpUntil(tester, find.text('Oats'), present: false);
    await firestore.waitForPendingWrites().timeout(timeout);
    expect(await _onServer(ids['Oats']!), isNull);
    expect(await _onServer(ids['Frozen peas']!), isNotNull);
    await pumpFor(tester, const Duration(seconds: 1));
    expect(_refused, findsNothing);
    await screenshot(tester, 'kitchen');

    // Food › Meals: today's meals, then one's recipe.
    await tap(tester, _foodTab(FoodTab.meals.label));
    await pumpUntil(tester, find.text(MealsWords.today));
    for (final String name in <String>[
      _todayBreakfast,
      _todayLunch,
      _todayDinner,
    ]) {
      await pumpUntil(tester, find.text(name));
    }
    await screenshot(tester, 'meals');
    await tap(tester, find.text(_todayLunch));
    final Finder recipe = find.byType(MealSheet);
    await pumpUntilRouteSettled(tester, recipe);
    // Section labels draw upper-cased, so the recipe is checked by its parts.
    expect(
      find.descendant(of: recipe, matching: find.text('Cook it through.')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: recipe, matching: find.text('Chicken thighs')),
      findsOneWidget,
    );
    await screenshot(tester, 'meal-sheet');
    Navigator.of(tester.element(recipe)).pop();
    await pumpUntil(tester, recipe, present: false);

    // The shopping list: chicken was never in the kitchen and the oats were
    // just removed, so both are to buy.
    await tap(tester, find.text(MealsWords.shopping));
    final Finder shopping = find.byType(ShoppingPage);
    await pumpUntilRouteSettled(tester, shopping);
    await pumpUntil(
      tester,
      find.descendant(of: shopping, matching: find.text('Chicken thighs')),
    );
    await pumpUntil(
      tester,
      find.descendant(of: shopping, matching: find.text('Oats')),
    );
    expect(_refused, findsNothing);
    await screenshot(tester, 'shopping-list');

    await FirebaseAuth.instance.signOut();
  });
}
