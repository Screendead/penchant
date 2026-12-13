// Renders the week's meals, a meal opened, the kitchen and its editor, the
// shopping list and the Food page's way in to PNGs on invented data, 390x844
// in light and dark, and at full height where they scroll. Skipped unless a
// directory is given:
//   flutter test test/kitchen_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/ui/kitchen_page.dart';
import 'package:tracker/train/kitchen/ui/meal_plan_entry.dart';
import 'package:tracker/train/kitchen/ui/meal_sheet.dart';
import 'package:tracker/train/kitchen/ui/meals_page.dart';
import 'package:tracker/train/kitchen/ui/shopping_page.dart';
import 'package:tracker/train/model.dart';

import 'fake_sealer.dart';
import 'fakes.dart';
import 'insights_harness.dart' show FixedToday;
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// Wednesday afternoon: lunch eaten, dinner to come.
final DateTime _now = DateTime(2026, 12, 9, 15);
final DateTime _today = startOfDay(_now);
final DateTime _monday = DateTime(2026, 12, 7);

Map<String, Object?> _cooked(
  String slot,
  String time,
  String name, {
  required int servings,
  required List<num> per,
  required int minutes,
  required List<(String, num, String)> ingredients,
  required List<String> steps,
}) => <String, Object?>{
  'slot': slot,
  'time': time,
  'name': name,
  'servings': servings,
  'per': <String, Object?>{
    'kcal': per[0],
    'proteinG': per[1],
    'carbG': per[2],
    'fatG': per[3],
    'fibreG': per[4],
  },
  'minutes': minutes,
  'ingredients': <Object?>[
    for (final (String n, num a, String u) in ingredients)
      <String, Object?>{'name': n, 'amount': a, 'unit': u},
  ],
  'steps': steps,
};

Map<String, Object?> _left(Map<String, Object?> m, DateTime from) =>
    <String, Object?>{
      'slot': m['slot'],
      'time': m['time'],
      'name': m['name'],
      'leftover': dayKey(from),
    };

Map<String, Object?> _as(Map<String, Object?> m, String slot, String time) =>
    <String, Object?>{...m, 'slot': slot, 'time': time};

final Map<String, Object?> _yoghurt = _cooked(
  'breakfast',
  '07:30',
  'Greek yoghurt, oats and berries',
  servings: 1,
  per: <num>[520, 40, 62, 12, 8],
  minutes: 5,
  ingredients: <(String, num, String)>[
    ('Greek yoghurt', 250, 'g'),
    ('Oats', 50, 'g'),
    ('Frozen berries', 100, 'g'),
    ('Honey', 1, 'tsp'),
  ],
  steps: <String>[
    'Spoon the yoghurt into a bowl.',
    'Stir in the oats and leave them a minute to soften.',
    'Top with the berries, straight from the freezer, and the honey.',
  ],
);

final Map<String, Object?> _eggs = _cooked(
  'breakfast',
  '07:30',
  'Eggs on sourdough with spinach',
  servings: 1,
  per: <num>[540, 32, 45, 24, 6],
  minutes: 10,
  ingredients: <(String, num, String)>[
    ('Eggs', 3, 'item'),
    ('Sourdough', 2, 'item'),
    ('Spinach', 50, 'g'),
    ('Butter', 1, 'tsp'),
  ],
  steps: <String>[
    'Toast the sourdough.',
    'Wilt the spinach in the butter, then push it to one side.',
    'Scramble the eggs gently in the same pan and pile it all on the toast.',
  ],
);

final Map<String, Object?> _chicken = _cooked(
  'lunch',
  '12:30',
  'Chicken, rice and peas',
  servings: 2,
  per: <num>[780, 55, 90, 20, 7],
  minutes: 25,
  ingredients: <(String, num, String)>[
    ('Chicken thighs', 400, 'g'),
    ('Rice', 150, 'g'),
    ('Frozen peas', 200, 'g'),
    ('Soy sauce', 2, 'tbsp'),
    ('Garlic', 2, 'item'),
  ],
  steps: <String>[
    'Rinse the rice and simmer it for 12 minutes.',
    'Fry the chicken in strips until cooked through, about 10 minutes.',
    'Add the garlic, then the peas and soy sauce for 3 minutes.',
    'Serve half over the rice; box the rest for tomorrow.',
  ],
);

final Map<String, Object?> _tuna = _cooked(
  'lunch',
  '12:30',
  'Tuna and bean salad',
  servings: 1,
  per: <num>[690, 48, 55, 28, 14],
  minutes: 10,
  ingredients: <(String, num, String)>[
    ('Tuna', 1, 'item'),
    ('Cannellini beans', 1, 'item'),
    ('Red onion', 0.5, 'item'),
    ('Cherry tomatoes', 150, 'g'),
    ('Olive oil', 1, 'tbsp'),
  ],
  steps: <String>[
    'Drain the tuna and the beans.',
    'Slice the onion thinly and halve the tomatoes.',
    'Toss it all with the oil and a pinch of salt.',
  ],
);

final Map<String, Object?> _chilli = _cooked(
  'dinner',
  '19:00',
  'Beef chilli with rice',
  servings: 4,
  per: <num>[950, 62, 85, 38, 16],
  minutes: 30,
  ingredients: <(String, num, String)>[
    ('Beef mince', 500, 'g'),
    ('Onion', 1, 'item'),
    ('Kidney beans', 2, 'item'),
    ('Chopped tomatoes', 2, 'item'),
    ('Rice', 300, 'g'),
    ('Chilli powder', 2, 'tsp'),
  ],
  steps: <String>[
    'Soften the onion in a large pan for 5 minutes.',
    'Brown the mince, breaking it up, then stir in the chilli powder.',
    'Add the tomatoes and beans and simmer for 20 minutes.',
    'Cook the rice while it simmers; serve one portion and keep three.',
  ],
);

final Map<String, Object?> _salmon = _cooked(
  'dinner',
  '19:00',
  'Salmon, potatoes and greens',
  servings: 1,
  per: <num>[1020, 55, 80, 50, 10],
  minutes: 25,
  ingredients: <(String, num, String)>[
    ('Salmon fillets', 1, 'item'),
    ('New potatoes', 300, 'g'),
    ('Tenderstem broccoli', 120, 'g'),
    ('Olive oil', 1, 'tbsp'),
    ('Lemon', 0.5, 'item'),
  ],
  steps: <String>[
    'Boil the potatoes for 15 minutes.',
    'Roast the salmon at 200 °C for 12 minutes.',
    'Steam the broccoli for the last 4 minutes, then dress it all with '
        'the oil and lemon.',
  ],
);

final Map<String, Object?> _stirFry = _cooked(
  'dinner',
  '19:00',
  'Tofu and vegetable stir-fry',
  servings: 1,
  per: <num>[900, 62, 86, 30, 12],
  minutes: 20,
  ingredients: <(String, num, String)>[
    ('Firm tofu', 200, 'g'),
    ('Egg noodles', 125, 'g'),
    ('Stir-fry vegetables', 300, 'g'),
    ('Soy sauce', 2, 'tbsp'),
  ],
  steps: <String>[
    'Press the tofu dry and cut it into cubes.',
    'Fry it until golden, then add the vegetables for 4 minutes.',
    'Toss in the cooked noodles and the soy sauce.',
  ],
);

DateTime _d(int i) => addDays(_monday, i);

MealPlan _week(DateTime monday, {required DateTime at}) {
  DateTime d(int i) => addDays(monday, i);
  return MealPlan.read(<String, Object?>{
    'weekStart': dayKey(monday),
    'kcal': 2300,
    'why': 'About 2,700 kcal to stay level, less 15 % to lose fat slowly.',
    'days': <Object?>[
      <String, Object?>{
        'day': dayKey(d(0)),
        'meals': <Object?>[_yoghurt, _chicken, _chilli],
      },
      <String, Object?>{
        'day': dayKey(d(1)),
        'meals': <Object?>[_eggs, _left(_chicken, d(0)), _salmon],
      },
      <String, Object?>{
        'day': dayKey(d(2)),
        'meals': <Object?>[_yoghurt, _tuna, _left(_chilli, d(0))],
      },
      <String, Object?>{
        'day': dayKey(d(3)),
        'meals': <Object?>[_eggs, _tuna, _stirFry],
      },
      <String, Object?>{
        'day': dayKey(d(4)),
        'meals': <Object?>[
          _yoghurt,
          _as(_left(_chilli, d(0)), 'lunch', '12:30'),
          _salmon,
        ],
      },
      <String, Object?>{
        'day': dayKey(d(5)),
        'offTarget': 'Out for dinner with friends, so two meals here.',
        'meals': <Object?>[_eggs, _tuna],
      },
      <String, Object?>{
        'day': dayKey(d(6)),
        'meals': <Object?>[_yoghurt, _tuna, _left(_chilli, d(0))],
      },
    ],
  }, at)!;
}

List<LoggedMealPlan> _plans({bool next = true}) => <LoggedMealPlan>[
  LoggedMealPlan(
    _week(_monday, at: addDays(_monday, -1)),
    id: 'p1',
    createdAt: _monday,
  ),
  if (next)
    LoggedMealPlan(
      _week(addDays(_monday, 7), at: _now),
      id: 'p2',
      createdAt: addDays(_monday, 7),
    ),
];

int _ids = 0;
LoggedKitchenItem _item(
  String name,
  KitchenPlace place, [
  num? amount,
  KitchenUnit? unit,
  bool opened = false,
  DateTime? useBy,
]) => LoggedKitchenItem(
  KitchenItem(
    name: name,
    place: place,
    amount: amount?.toDouble(),
    unit: unit,
    opened: opened,
    useBy: useBy,
    at: addDays(_today, -2),
  ),
  id: 'k${_ids++}',
  createdAt: addDays(_today, -2),
);

List<LoggedKitchenItem> _kitchen() => byPlace(<LoggedKitchenItem>[
  _item('Greek yoghurt', KitchenPlace.fridge, 500, KitchenUnit.g, true, _d(5)),
  _item('Eggs', KitchenPlace.fridge, 6, KitchenUnit.item),
  _item('Spinach', KitchenPlace.fridge, 100, KitchenUnit.g, false, _d(1)),
  _item('Cheddar', KitchenPlace.fridge, 200, KitchenUnit.g, true),
  _item('Milk', KitchenPlace.fridge, 1000, KitchenUnit.ml, true, _d(4)),
  _item(
    'Salmon fillets',
    KitchenPlace.fridge,
    1,
    KitchenUnit.item,
    false,
    _d(4),
  ),
  _item('Butter', KitchenPlace.fridge),
  _item('Frozen peas', KitchenPlace.freezer, 700, KitchenUnit.g),
  _item('Frozen berries', KitchenPlace.freezer, 400, KitchenUnit.g),
  _item('Rice', KitchenPlace.cupboard, 1200, KitchenUnit.g),
  _item('Oats', KitchenPlace.cupboard, 750, KitchenUnit.g),
  _item('Tuna', KitchenPlace.cupboard, 2, KitchenUnit.item),
  _item('Kidney beans', KitchenPlace.cupboard, 2, KitchenUnit.item),
  _item('Soy sauce', KitchenPlace.cupboard, null, null, true),
  _item('Olive oil', KitchenPlace.cupboard),
  _item('Chilli powder', KitchenPlace.cupboard),
]);

CoachState _coach() => CoachState(
  intake: IntakeState(
    answers: <String, IntakeAnswer>{
      'goals.look': IntakeAnswer(
        at: _today,
        choices: <String>[goalLoseFat, goalBuildMuscle],
      ),
      'diet.meals': IntakeAnswer(at: _today, number: 3),
    },
  ),
);

List<Override> _overrides({
  List<LoggedMealPlan>? plans,
  List<LoggedKitchenItem>? kitchen,
}) => <Override>[
  userProvider.overrideWith((ref) => Stream<FakeUser>.value(FakeUser('u'))),
  todayProvider.overrideWith(() => FixedToday(_today)),
  offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
  sealerProvider.overrideWithValue(FakeSealer()),
  trainingProfileProvider.overrideWithValue(
    AsyncData<TrainingProfile?>(
      TrainingProfile(weekSetAt: _today, startedOn: _today, birthYear: 1988),
    ),
  ),
  bodyKgProvider.overrideWithValue(80),
  coachStateProvider.overrideWithValue(AsyncData<CoachState?>(_coach())),
  mealPlansProvider.overrideWithValue(
    AsyncData<List<LoggedMealPlan>>(plans ?? _plans()),
  ),
  kitchenItemsProvider.overrideWithValue(
    AsyncData<List<LoggedKitchenItem>>(kitchen ?? _kitchen()),
  ),
];

class _Scene {
  const _Scene(this.build, {this.overrides, this.act, this.textScale = 1});

  final Widget Function() build;
  final List<Override> Function()? overrides;
  final Future<void> Function(WidgetTester tester)? act;
  final double textScale;
}

class _SheetGround extends StatelessWidget {
  const _SheetGround(this.sheet);

  final Widget sheet;

  @override
  Widget build(BuildContext context) => Material(
    color: DialColors.of(context).scrim,
    child: Align(
      alignment: Alignment.bottomCenter,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(DialRadius.sheet),
          ),
        ),
        child: sheet,
      ),
    ),
  );
}

MealPlan get _thisWeek => _plans().first.plan;

final Map<String, _Scene> _scenes = <String, _Scene>{
  'meals': _Scene(() => const MealsPage()),
  'meals-next': _Scene(
    () => const MealsPage(),
    act: (WidgetTester t) async {
      await t.tap(find.text(PlanWeek.nextWeek.label));
      await t.pump(const Duration(seconds: 1));
    },
  ),
  'meals-large': _Scene(() => const MealsPage(), textScale: 2),
  'meals-empty': _Scene(
    () => const MealsPage(),
    overrides: () => _overrides(plans: const <LoggedMealPlan>[]),
  ),
  'meal-sheet': _Scene(
    () => _SheetGround(
      MealSheet(
        plan: _thisWeek,
        day: _thisWeek.dayOf(_d(0))!,
        meal: _thisWeek.dayOf(_d(0))!.meals[2],
      ),
    ),
  ),
  'meal-sheet-leftover': _Scene(
    () => _SheetGround(
      MealSheet(
        plan: _thisWeek,
        day: _thisWeek.dayOf(_today)!,
        meal: _thisWeek.dayOf(_today)!.meals[2],
      ),
    ),
  ),
  'kitchen': _Scene(() => const KitchenPage()),
  'kitchen-large': _Scene(() => const KitchenPage(), textScale: 2),
  'kitchen-empty': _Scene(
    () => const KitchenPage(),
    overrides: () => _overrides(kitchen: const <LoggedKitchenItem>[]),
  ),
  'kitchen-edit': _Scene(
    () => _SheetGround(KitchenItemSheet(item: _kitchen()[3])),
  ),
  'shopping': _Scene(() => const ShoppingPage()),
  'shopping-next': _Scene(
    () => const ShoppingPage(),
    act: (WidgetTester t) async {
      await t.tap(find.text(PlanWeek.nextWeek.label));
      await t.pump(const Duration(seconds: 1));
    },
  ),
  'food-entry': _Scene(
    () => const Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(DialSpace.gutter),
          child: Column(children: <Widget>[MealPlanEntry()]),
        ),
      ),
    ),
  ),
  'food-entry-empty': _Scene(
    () => const Scaffold(
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(DialSpace.gutter),
          child: Column(children: <Widget>[MealPlanEntry()]),
        ),
      ),
    ),
    overrides: () => _overrides(
      plans: const <LoggedMealPlan>[],
      kitchen: const <LoggedKitchenItem>[],
    ),
  ),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness) in <(String, Brightness)>[
      ('light', Brightness.light),
      ('dark', Brightness.dark),
    ]) {
      testWidgets('kitchen, ${scene.key}, $look', (WidgetTester tester) async {
        await withClock(Clock.fixed(_now), () async {
          const Size size = Size(390, 844);
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          tester.view.devicePixelRatio = 2;
          tester.view.physicalSize = size * 2;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          tester.platformDispatcher.textScaleFactorTestValue =
              scene.value.textScale;
          addTearDown(tester.view.reset);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final GlobalKey frame = GlobalKey();

          Future<void> shoot(String name) => tester.runAsync(() async {
            final ui.Image image =
                await (frame.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final ByteData? png = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final File file = File('$_dir/$name.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(png!.buffer.asUint8List());
          });

          await tester.pumpWidget(
            ProviderScope(
              overrides: scene.value.overrides?.call() ?? _overrides(),
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light),
                  darkTheme: appTheme(Brightness.dark),
                  home: scene.value.build(),
                ),
              ),
            ),
          );
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(seconds: 1));
          await scene.value.act?.call(tester);
          await tester.pump(const Duration(seconds: 1));
          expect(tester.takeException(), isNull);
          await shoot('${scene.key}-$look');
          final Iterable<ScrollableState> scrolls = tester
              .stateList<ScrollableState>(find.byType(Scrollable))
              .where(
                (ScrollableState s) =>
                    s.position.axis == Axis.vertical &&
                    s.position.maxScrollExtent > 0,
              );
          if (scrolls.isNotEmpty) {
            final double extra = scrolls.first.position.maxScrollExtent;
            tester.view.physicalSize =
                Size(size.width, size.height + extra) * 2;
            await tester.pump(const Duration(seconds: 1));
            await shoot('${scene.key}-$look-full');
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          debugDefaultTargetPlatformOverride = null;
        });
      }, skip: _dir.isEmpty);
    }
  }
}
