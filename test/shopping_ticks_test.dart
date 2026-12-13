// Ticking a shopping line marks it bought and puts it in the kitchen;
// unticking takes back what the tick added. Both go through the stores'
// plain writes, which Firestore queues offline.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/train/kitchen/ui/shopping_page.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;

final DateTime _today = DateTime(2026, 12, 9);

final MealPlan _plan = MealPlan.read(<String, Object?>{
  'weekStart': '2026-12-07',
  'kcal': 2300,
  'days': <Object?>[
    <String, Object?>{
      'day': '2026-12-09',
      'meals': <Object?>[
        <String, Object?>{
          'slot': 'dinner',
          'name': 'Chilli',
          'servings': 2,
          'per': <String, Object?>{
            'kcal': 600,
            'proteinG': 40,
            'carbG': 60,
            'fatG': 20,
            'fibreG': 8,
          },
          'minutes': 20,
          'ingredients': <Object?>[
            <String, Object?>{'name': 'Beef mince', 'amount': 500, 'unit': 'g'},
            <String, Object?>{'name': 'Cumin', 'amount': 1, 'unit': 'tsp'},
          ],
          'steps': <String>['One.', 'Two.', 'Three.'],
        },
      ],
    },
  ],
}, DateTime(2026, 12, 6))!;

class _Kitchen implements KitchenStore {
  final Map<String, LoggedKitchenItem> items = <String, LoggedKitchenItem>{};
  final StreamController<List<LoggedKitchenItem>> _out =
      StreamController<List<LoggedKitchenItem>>.broadcast();
  int _next = 0;

  List<LoggedKitchenItem> get all => items.values.toList();

  @override
  Stream<List<LoggedKitchenItem>> watch(String uid) async* {
    yield all;
    yield* _out.stream;
  }

  @override
  String newId() => 'k${_next++}';

  @override
  Future<SentWrite> write(String uid, KitchenWrite change) async {
    final KitchenItem? entry = change.entry;
    if (entry == null) {
      items.remove(change.id);
    } else {
      items[change.id] = LoggedKitchenItem(
        entry,
        id: change.id,
        createdAt: change.createdAt,
      );
    }
    _out.add(all);
    return SentWrite(
      Future<void>.value(),
      collection: kitchenItemsCollection,
      id: change.id,
      op: WriteOp.update,
    );
  }
}

class _Plans implements MealPlanStore {
  LoggedMealPlan plan = LoggedMealPlan(
    _plan,
    id: 'p1',
    createdAt: DateTime(2026, 12, 7),
  );
  final StreamController<List<LoggedMealPlan>> _out =
      StreamController<List<LoggedMealPlan>>.broadcast();

  @override
  Stream<List<LoggedMealPlan>> watch(String uid, DateTime since) async* {
    yield <LoggedMealPlan>[plan];
    yield* _out.stream;
  }

  @override
  String newId() => 'p2';

  @override
  Future<SentWrite> write(String uid, MealPlanWrite change) =>
      throw UnimplementedError();

  @override
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks) async {
    plan = LoggedMealPlan(
      plan.plan,
      id: plan.id,
      createdAt: plan.createdAt,
      storedTicks: ticks,
    );
    _out.add(<LoggedMealPlan>[plan]);
    return SentWrite(
      Future<void>.value(),
      collection: mealPlansCollection,
      id: planId,
      op: WriteOp.update,
    );
  }
}

class _Rejected extends RejectedWrites {
  @override
  List<RejectedWrite> build() => const <RejectedWrite>[];

  @override
  Future<bool> settle(SentWrite write, String what) async => true;

  @override
  void Function(Object) reporter(
    String what, {
    String? creates,
    String? changes,
  }) => (_) {};
}

Future<(_Kitchen, _Plans)> _pump(WidgetTester tester) async {
  final _Kitchen kitchen = _Kitchen();
  final _Plans plans = _Plans();
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        userProvider.overrideWith(
          (ref) => Stream<FakeUser>.value(FakeUser('u')),
        ),
        todayProvider.overrideWith(() => FixedToday(_today)),
        offlineProvider.overrideWith((ref) => Stream<bool>.value(true)),
        sealerProvider.overrideWithValue(FakeSealer()),
        kitchenStoreProvider.overrideWithValue(kitchen),
        mealPlanStoreProvider.overrideWithValue(plans),
        rejectedWritesProvider.overrideWith(_Rejected.new),
      ],
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        home: const ShoppingPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (kitchen, plans);
}

Checkbox _box(WidgetTester tester, String name) => tester.widget<Checkbox>(
  find.descendant(
    of: find.ancestor(of: find.text(name), matching: find.byType(InkWell)),
    matching: find.byType(Checkbox),
  ),
);

void main() {
  testWidgets('with an empty kitchen, a spoonful is to check, not to buy', (
    WidgetTester tester,
  ) async {
    await _pump(tester);
    final double buy = tester
        .getTopLeft(find.text(ShoppingWords.buy.toUpperCase()))
        .dy;
    final double check = tester
        .getTopLeft(find.text(ShoppingWords.check.toUpperCase()))
        .dy;
    expect(
      tester.getTopLeft(find.text('Beef mince')).dy,
      inInclusiveRange(buy, check),
    );
    expect(tester.getTopLeft(find.text('Cumin')).dy, greaterThan(check));
    expect(find.text(ShoppingWords.notInKitchen), findsOneWidget);
  });

  testWidgets('ticking puts the line in the kitchen; unticking takes it out', (
    WidgetTester tester,
  ) async {
    final (_Kitchen kitchen, _Plans plans) = await _pump(tester);

    await tester.tap(find.text('Beef mince'));
    await tester.pumpAndSettle();
    final LoggedKitchenItem mince = kitchen.all.single;
    expect(mince.entry.name, 'Beef mince');
    expect((mince.entry.amount, mince.entry.unit), (500, KitchenUnit.g));
    expect(mince.entry.via, KitchenVia.person);
    expect(plans.plan.ticks.ticked('beef mince|g'), isTrue);
    // Still on the list, ticked, and as much as before.
    expect(_box(tester, 'Beef mince').value, isTrue);
    expect(find.text('500 g'), findsOneWidget);

    await tester.tap(find.text('Cumin'));
    await tester.pumpAndSettle();
    expect(
      kitchen.all.map((k) => (k.name, k.entry.unit)),
      unorderedEquals(<(String, KitchenUnit?)>[
        ('Beef mince', KitchenUnit.g),
        ('Cumin', null),
      ]),
    );
    expect(_box(tester, 'Cumin').value, isTrue);

    await tester.tap(find.text('Beef mince'));
    await tester.pumpAndSettle();
    expect(kitchen.all.map((k) => k.name), <String>['Cumin']);
    expect(plans.plan.ticks.ticked('beef mince|g'), isFalse);
    expect(_box(tester, 'Beef mince').value, isFalse);

    await tester.tap(find.text('Cumin'));
    await tester.pumpAndSettle();
    expect(kitchen.all, isEmpty);
    expect(plans.plan.ticks.lines, isEmpty);
  });

  testWidgets('unticking leaves what the kitchen held before the tick', (
    WidgetTester tester,
  ) async {
    final (_Kitchen kitchen, _) = await _pump(tester);
    await kitchen.write(
      'u',
      KitchenWrite(
        'held',
        createdAt: DateTime(2026, 12, 1),
        creates: true,
        entry: KitchenItem(
          name: 'beef mince',
          place: KitchenPlace.fridge,
          amount: 200,
          unit: KitchenUnit.g,
          at: DateTime(2026, 12, 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('300 g'), findsOneWidget);

    await tester.tap(find.text('Beef mince'));
    await tester.pumpAndSettle();
    expect(kitchen.all.single.entry.amount, 500);
    expect(find.text('300 g'), findsOneWidget);

    await tester.tap(find.text('Beef mince'));
    await tester.pumpAndSettle();
    expect(kitchen.all.single.entry.amount, 200);
  });
}
