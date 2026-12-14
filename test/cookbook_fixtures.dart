// The cookbook's invented household, for its renders: Thursday 17 December
// 2026, three weeks of shared plans from 30 November, with dishes that came
// round more than once and cooked marks by this member (`u`, the fake user)
// and the other (`m2`).

import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/train/kitchen/meal_plan.dart';

final DateTime cookbookNow = DateTime(2026, 12, 17, 18);
final DateTime cookbookToday = startOfDay(cookbookNow);

const String cookbookSelf = 'u';
const String cookbookOther = 'm2';

typedef _Dish = Map<String, Object?>;

_Dish _dish(
  String slot,
  String name, {
  required int servings,
  required List<num> per,
  required int minutes,
  required List<(String, num, String)> ingredients,
  required List<String> steps,
}) => <String, Object?>{
  'slot': slot,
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

final _Dish _yoghurt = _dish(
  'breakfast',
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

final _Dish _eggs = _dish(
  'breakfast',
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

final _Dish _soup = _dish(
  'lunch',
  'Lentil and tomato soup',
  servings: 4,
  per: <num>[430, 24, 62, 8, 14],
  minutes: 15,
  ingredients: <(String, num, String)>[
    ('Red lentils', 250, 'g'),
    ('Chopped tomatoes', 1, 'item'),
    ('Onion', 1, 'item'),
    ('Carrots', 2, 'item'),
    ('Vegetable stock', 1000, 'ml'),
  ],
  steps: <String>[
    'Soften the onion and carrots in a large pan for 5 minutes.',
    'Add the lentils, tomatoes and stock and simmer for 20 minutes.',
    'Blend half of it for body, and box what is left for later in the week.',
  ],
);

final _Dish _chicken = _dish(
  'lunch',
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

final _Dish _tuna = _dish(
  'lunch',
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

_Dish _chilli({int minutes = 30}) => _dish(
  'dinner',
  'Beef chilli with rice',
  servings: 4,
  per: <num>[950, 62, 85, 38, 16],
  minutes: minutes,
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
    'Cook the rice while it simmers.',
    'Serve two portions and box two for later in the week.',
  ],
);

final _Dish _salmon = _dish(
  'dinner',
  'Salmon, potatoes and greens',
  servings: 2,
  per: <num>[1020, 55, 80, 50, 10],
  minutes: 25,
  ingredients: <(String, num, String)>[
    ('Salmon fillets', 2, 'item'),
    ('New potatoes', 600, 'g'),
    ('Tenderstem broccoli', 240, 'g'),
    ('Olive oil', 1, 'tbsp'),
    ('Lemon', 1, 'item'),
  ],
  steps: <String>[
    'Boil the potatoes for 15 minutes.',
    'Roast the salmon at 200 °C for 12 minutes.',
    'Steam the broccoli for the last 4 minutes, then dress it all with '
        'the oil and lemon.',
  ],
);

final _Dish _traybake = _dish(
  'dinner',
  'Chicken and chickpea traybake',
  servings: 4,
  per: <num>[820, 58, 64, 32, 15],
  minutes: 20,
  ingredients: <(String, num, String)>[
    ('Chicken thighs', 800, 'g'),
    ('Chickpeas', 2, 'item'),
    ('Red peppers', 2, 'item'),
    ('Red onion', 2, 'item'),
    ('Smoked paprika', 2, 'tsp'),
    ('Olive oil', 2, 'tbsp'),
    ('Natural yoghurt', 150, 'g'),
  ],
  steps: <String>[
    'Heat the oven to 200 °C.',
    'Cut the peppers and onions into wedges and drain the chickpeas.',
    'Toss everything but the yoghurt with the oil, paprika and a pinch of '
        'salt in a large tray.',
    'Roast for 35 minutes, turning once halfway.',
    'Serve with a spoonful of yoghurt each.',
    'Box the other two portions once cool.',
  ],
);

final _Dish _stirFry = _dish(
  'dinner',
  'Tofu and vegetable stir-fry',
  servings: 2,
  per: <num>[900, 62, 86, 30, 12],
  minutes: 20,
  ingredients: <(String, num, String)>[
    ('Firm tofu', 400, 'g'),
    ('Egg noodles', 250, 'g'),
    ('Stir-fry vegetables', 600, 'g'),
    ('Soy sauce', 3, 'tbsp'),
  ],
  steps: <String>[
    'Press the tofu dry and cut it into cubes.',
    'Fry it until golden, then add the vegetables for 4 minutes.',
    'Toss in the cooked noodles and the soy sauce.',
  ],
);

final _Dish _hummus = _dish(
  'snack',
  'Hummus and carrot sticks',
  servings: 1,
  per: <num>[220, 7, 22, 11, 7],
  minutes: 5,
  ingredients: <(String, num, String)>[
    ('Hummus', 80, 'g'),
    ('Carrots', 2, 'item'),
  ],
  steps: <String>[
    'Peel the carrots.',
    'Cut them into sticks.',
    'Spoon the hummus into a pot beside them.',
  ],
);

/// [d] as a household plan stores it: each member's portion, and a cooked
/// mark by [by] at 19:30 on [day] when given.
_Dish _shared(_Dish d, DateTime day, {String? by}) => <String, Object?>{
  ...d,
  'portions': <String, Object?>{cookbookSelf: 1, cookbookOther: 1},
  if (by != null) 'cook': <String>[by],
  if (by != null)
    'made': <String, Object?>{
      'at': day
          .add(const Duration(hours: 19, minutes: 30))
          .millisecondsSinceEpoch,
      'by': by,
    },
};

_Dish _left(_Dish d, DateTime from) => <String, Object?>{
  'slot': d['slot'],
  'name': d['name'],
  'leftover': dayKey(from),
};

LoggedMealPlan _week(
  DateTime monday,
  List<List<_Dish> Function(DateTime day)> days,
) {
  final MealPlan plan = MealPlan.read(
    <String, Object?>{
      'weekStart': dayKey(monday),
      'kcal': 2300,
      'days': <Object?>[
        for (final (int i, List<_Dish> Function(DateTime) meals)
            in days.indexed)
          <String, Object?>{
            'day': dayKey(addDays(monday, i)),
            'meals': meals(addDays(monday, i)),
          },
      ],
    },
    addDays(monday, -1),
    stored: true,
  )!;
  return LoggedMealPlan(plan, id: dayKey(monday), createdAt: monday);
}

/// Three weeks of the household's plans, the last one still under way.
List<LoggedMealPlan> cookbookPlans() {
  const String u = cookbookSelf;
  const String o = cookbookOther;
  final DateTime w1 = DateTime(2026, 11, 30);
  final DateTime w2 = DateTime(2026, 12, 7);
  final DateTime w3 = DateTime(2026, 12, 14);
  return <LoggedMealPlan>[
    _week(w1, <List<_Dish> Function(DateTime)>[
      (DateTime d) => <_Dish>[
        _shared(_yoghurt, d),
        _shared(_soup, d, by: o),
        _shared(_chilli(minutes: 35), d, by: u),
      ],
      (DateTime d) => <_Dish>[
        _shared(_eggs, d),
        _left(_soup, w1),
        _shared(_salmon, d, by: u),
      ],
      (DateTime d) => <_Dish>[
        _shared(_yoghurt, d),
        _left(_soup, w1),
        _left(_chilli(), w1),
      ],
    ]),
    _week(w2, <List<_Dish> Function(DateTime)>[
      (DateTime d) => <_Dish>[
        _shared(_eggs, d),
        _shared(_chicken, d, by: u),
        _shared(_traybake, d, by: o),
      ],
      (DateTime d) => <_Dish>[
        _shared(_yoghurt, d),
        _left(_chicken, w2),
        _shared(_stirFry, d),
      ],
      (DateTime d) => <_Dish>[
        _shared(_eggs, d),
        _shared(_tuna, d),
        _left(_traybake, w2),
        _shared(_hummus, d),
      ],
    ]),
    _week(w3, <List<_Dish> Function(DateTime)>[
      (DateTime d) => <_Dish>[
        _shared(_yoghurt, d),
        _shared(_soup, d, by: u),
        _shared(_chilli(), d, by: o),
      ],
      (DateTime d) => <_Dish>[
        _shared(_eggs, d),
        _left(_soup, w3),
        _shared(_traybake, d, by: u),
      ],
      (DateTime d) => <_Dish>[
        _shared(_yoghurt, d),
        _left(_soup, w3),
        _left(_traybake, addDays(w3, 1)),
      ],
      (DateTime d) => <_Dish>[
        _shared(_eggs, d),
        _shared(_tuna, d),
        _shared(_chilli(), d),
      ],
      (DateTime d) => <_Dish>[
        _shared(_yoghurt, d),
        _left(_chilli(), addDays(w3, 3)),
        _shared(_salmon, d),
      ],
    ]),
  ];
}
