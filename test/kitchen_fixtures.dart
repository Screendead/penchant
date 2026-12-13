// The kitchen's invented week and kitchen, for its renders: Wednesday
// 9 December 2026, a plan of three meals a day near 2,300 kcal with
// leftovers and a Saturday out, and sixteen things across the three places.

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

final DateTime kitchenNow = DateTime(2026, 12, 9, 15);
final DateTime kitchenToday = startOfDay(kitchenNow);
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

DateTime kitchenPlanDay(int i) => addDays(_monday, i);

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

List<LoggedMealPlan> kitchenPlans({bool next = true}) => <LoggedMealPlan>[
  LoggedMealPlan(
    _week(_monday, at: addDays(_monday, -1)),
    id: 'p1',
    createdAt: _monday,
  ),
  if (next)
    LoggedMealPlan(
      _week(addDays(_monday, 7), at: kitchenNow),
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
    at: addDays(kitchenToday, -2),
  ),
  id: 'k${_ids++}',
  createdAt: addDays(kitchenToday, -2),
);

List<LoggedKitchenItem> kitchenItems() => byPlace(<LoggedKitchenItem>[
  _item(
    'Greek yoghurt',
    KitchenPlace.fridge,
    500,
    KitchenUnit.g,
    true,
    kitchenPlanDay(5),
  ),
  _item('Eggs', KitchenPlace.fridge, 6, KitchenUnit.item),
  _item(
    'Spinach',
    KitchenPlace.fridge,
    100,
    KitchenUnit.g,
    false,
    kitchenPlanDay(1),
  ),
  _item('Cheddar', KitchenPlace.fridge, 200, KitchenUnit.g, true),
  _item(
    'Milk',
    KitchenPlace.fridge,
    1000,
    KitchenUnit.ml,
    true,
    kitchenPlanDay(4),
  ),
  _item(
    'Salmon fillets',
    KitchenPlace.fridge,
    1,
    KitchenUnit.item,
    false,
    kitchenPlanDay(4),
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

CoachState kitchenCoach() => CoachState(
  intake: IntakeState(
    answers: <String, IntakeAnswer>{
      'goals.look': IntakeAnswer(
        at: kitchenToday,
        choices: <String>[goalLoseFat, goalBuildMuscle],
      ),
      'diet.meals': IntakeAnswer(at: kitchenToday, number: 3),
    },
  ),
);
