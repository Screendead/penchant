// The words that refuse a meal a child eats, and a milk-free parent's
// (docs/fitness/coach-kitchen.md, "Children"): the same lists and rules as
// functions/coach/children.js, held to them by coach_talk_fixture.json's
// `childFood`. Every list is lower case and matched as whole words, a plural
// too, so "butternut" is not butter and "eggplant" is not egg.

/// What a label calls cow's milk protein, with the named cheeses and dishes
/// a label's word list misses. Lactose-free, goat's and sheep's milk hold it
/// too: "milk" in them is never excused.
const List<String> milkWords = <String>[
  'milk', 'dairy', 'buttermilk', 'butter', 'buttered', 'buttery', 'butterfat', //
  'ghee', 'cream', 'creamed', 'creamy', 'crème fraîche', 'creme fraiche',
  'cheese', 'cheesy', 'curd', 'yoghurt', 'yogurt', 'fromage frais', 'casein',
  'caseinate', 'whey', 'lactalbumin', 'lactoglobulin', 'lactoferrin',
  'lactose', 'margarine', 'custard', 'kefir', 'quark', 'skyr', 'labneh',
  'paneer', 'ricotta', 'mascarpone', 'mozzarella', 'parmesan', 'cheddar',
  'feta', 'halloumi', 'brie', 'camembert', 'gouda', 'edam', 'emmental',
  'gruyère', 'gruyere', 'stilton', 'burrata', 'pecorino', 'béchamel',
  'bechamel', 'tzatziki', 'raita', 'lassi', 'ice cream',
];
const List<String> soyaWords = <String>[
  'soya', 'soy', 'soybean', 'edamame', 'tofu', 'tempeh', 'miso', 'tamari', //
];
const List<String> eggWords = <String>[
  'egg', 'mayonnaise', 'mayo', 'meringue', 'albumen', //
];

/// An allergy's own words by the name it is given; any other allergy is its
/// name and the aliases the parent gave.
const Map<String, List<String>> allergenWords = <String, List<String>>{
  'milk': milkWords,
  'soya': soyaWords,
  'egg': eggWords,
};

/// A milk word is excused only right after one of these ("oat milk",
/// "coconut cream", "peanut butter", "bean curd"), or right before one of
/// [milkAfter].
const List<String> plantWords = <String>[
  'oat', 'oats', 'almond', 'coconut', 'soya', 'soy', 'rice', 'hemp', 'pea', //
  'cashew', 'hazelnut', 'peanut', 'nut', 'cocoa', 'shea', 'plant',
  'plant-based', 'vegan', 'dairy-free', 'dairy free', 'milk-free', 'bean',
];
const List<String> milkAfter = <String>[
  '-free', ' free', ' bean', ' beans', ' of tartar', //
];

/// Words a child's plate refuses, the words that excuse one, and the
/// hint's way out.
class ChildFoodRule {
  const ChildFoodRule(
    this.words,
    this.instead, {
    this.before = const <String>[],
    this.after = const <String>[],
  });

  final List<String> words;
  final String instead;
  final List<String> before;
  final List<String> after;

  Map<String, Object?> toJson() => <String, Object?>{
    'words': words,
    'before': before,
    'after': after,
  };
}

/// What no child under 5 eats (NHS foods to avoid; FSA choking hazards;
/// First Steps).
const List<ChildFoodRule> underFiveRules = <ChildFoodRule>[
  ChildFoodRule(<String>[
    'rice milk',
    'rice drink',
  ], 'no rice drink under 5: an unsweetened fortified oat drink instead'),
  ChildFoodRule(
    <String>[
      'nut', 'peanut', 'almond', 'cashew', 'walnut', 'hazelnut', 'pecan', //
      'pistachio', 'macadamia', 'brazil nut', 'pine nut',
    ],
    'no whole nuts under 5: ground nuts or a smooth nut butter spread '
    'thinly, if they eat nuts',
    before: <String>['ground', 'crushed', 'milled'],
    after: <String>[
      ' butter', ' flour', ' milk', ' drink', ' oil', ' paste', ' extract', //
    ],
  ),
  ChildFoodRule(
    <String>['honey', 'syrup', 'sugar', 'icing', 'juice', 'jam'],
    'no added sugar, honey or juice: sweeten with whole fruit',
    before: <String>['lemon', 'lime'],
    after: <String>[' snap'],
  ),
  ChildFoodRule(
    <String>[
      'salt', 'salted', 'salty', 'stock', 'bouillon', 'gravy', 'soy sauce', //
      'fish sauce', 'bacon', 'ham', 'gammon', 'salami', 'chorizo',
      'pepperoni', 'pancetta', 'prosciutto', 'sausage', 'crisps',
    ],
    'no added salt, stock, gravy or processed meat: plate their portion '
    'before seasoning, water for stock',
  ),
  ChildFoodRule(<String>[
    'jelly cube',
  ], 'no raw jelly cubes: jelly made up as the packet says'),
];

/// What no child under 16 eats (NHS: mercury).
const List<ChildFoodRule> underSixteenRules = <ChildFoodRule>[
  ChildFoodRule(<String>[
    'shark',
    'swordfish',
    'marlin',
  ], 'no shark, swordfish or marlin under 16'),
];

/// Foods whose ingredient lists vary and often hold milk: on the plate of a
/// child with a milk allergy only by a free-from name or one the parent
/// recorded as checked.
const List<String> unverifiedWords = <String>[
  'bread', 'roll', 'brioche', 'naan', 'pesto', 'chocolate', 'biscuit', //
  'cake', 'cracker', 'pastry', 'croissant', 'pancake', 'waffle', 'crumpet',
  'wrap', 'breadcrumbs', 'batter', 'fish finger', 'nugget', 'spread',
  'sauce mix',
];
const List<String> freeFromWords = <String>[
  'dairy-free', 'dairy free', 'milk-free', 'milk free', 'free-from', //
  'free from', 'vegan',
];

const String _letters = 'a-z0-9à-ÿ';

String _lower(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[’\']'), '\'')
    .replaceAll(RegExp(r'\s+'), ' ');

/// The first of [words] that [name] holds and is not excused: a word right
/// before it in [before], or right after it starting [after].
String? firstFoodHit(
  String name,
  List<String> words, {
  List<String> before = const <String>[],
  List<String> after = const <String>[],
}) {
  final String n = _lower(name);
  for (final String word in words) {
    final RegExp re = RegExp(
      '(?<![$_letters])${RegExp.escape(word)}(?:e?s)?(?![$_letters])',
      caseSensitive: false,
    );
    for (final RegExpMatch m in re.allMatches(n)) {
      final String head = n.substring(0, m.start).trimRight();
      final String tail = n.substring(m.end);
      if (before.any(
        (String b) =>
            head == b || head.endsWith(' $b') || head.endsWith('-$b'),
      )) {
        continue;
      }
      if (after.any(tail.startsWith)) continue;
      return word;
    }
  }
  return null;
}

/// The milk word [name] holds, plant versions excused; null when none.
String? milkWordIn(String name) =>
    firstFoodHit(name, milkWords, before: plantWords, after: milkAfter);

/// One allergy as the checks read it: its name and the parent's aliases.
typedef ChildAllergy = ({String name, List<String> aliases});

/// What the checks need of a child: their handle, age in months, whether
/// they eat from the plan, their allergies, whether soya is allowed (null:
/// not said) and the names the parent recorded as checked.
class ChildCheck {
  const ChildCheck({
    required this.ref,
    required this.ageMonths,
    required this.eats,
    this.allergies = const <ChildAllergy>[],
    this.soya,
    this.checked = const <String>[],
  });

  final String ref;
  final int ageMonths;
  final bool eats;
  final List<ChildAllergy> allergies;
  final bool? soya;
  final List<String> checked;

  bool get allergicToMilk =>
      allergies.any((ChildAllergy a) => _lower(a.name).trim() == 'milk');

  /// One of a request's `dependents`, or null.
  static ChildCheck? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? ref = json['ref'];
    final Object? age = json['ageMonths'];
    final Object? eats = json['eats'];
    if (ref is! String || age is! int || eats is! bool) return null;
    return ChildCheck(
      ref: ref,
      ageMonths: age,
      eats: eats,
      allergies: <ChildAllergy>[
        for (final Object? a in json['allergies'] as List<Object?>? ?? [])
          if (a case {'name': final String name})
            (
              name: name,
              aliases: <String>[
                for (final Object? w in (a as Map)['aliases'] as List? ?? [])
                  if (w is String) w,
              ],
            ),
      ],
      soya: json['soya'] as bool?,
      checked: <String>[
        for (final Object? c in json['checked'] as List<Object?>? ?? [])
          if (c is String) c,
      ],
    );
  }
}

/// Why [name], on a meal [child] eats, is refused: (code, word, way out),
/// or null.
(String, String, String)? childFoodRefusal(String name, ChildCheck child) {
  for (final ChildAllergy a in child.allergies) {
    final String key = _lower(a.name).trim();
    final bool milk = key == 'milk';
    final List<String> words = <String>[
      ...allergenWords[key] ?? <String>[key],
      for (final String w in a.aliases) _lower(w).trim(),
    ];
    final String? hit = milk
        ? firstFoodHit(name, words, before: plantWords, after: milkAfter)
        : firstFoodHit(name, words, after: const <String>['-free', ' free']);
    if (hit != null) {
      return (
        'child_allergen',
        hit,
        milk
            ? 'a plant version by name (oat drink, dairy-free spread, soya '
                  'yoghurt where soya is allowed)'
            : 'leave it out of their portion',
      );
    }
  }
  final bool soyaListed = child.allergies.any(
    (ChildAllergy a) =>
        (allergenWords[_lower(a.name).trim()] ?? <String>[_lower(a.name)])
            .contains('soya') ||
        a.aliases.contains('soya'),
  );
  if (child.soya == false && !soyaListed) {
    final String? hit = firstFoodHit(
      name,
      soyaWords,
      after: const <String>['-free', ' free'],
    );
    if (hit != null) {
      return ('child_allergen', hit, 'leave it out of their portion');
    }
  }
  for (final ChildFoodRule r in <ChildFoodRule>[
    if (child.ageMonths < 60) ...underFiveRules,
    if (child.ageMonths < 192) ...underSixteenRules,
  ]) {
    final String? hit = firstFoodHit(
      name,
      r.words,
      before: r.before,
      after: r.after,
    );
    if (hit != null) return ('child_food', hit, r.instead);
  }
  if (child.allergicToMilk) {
    final String n = _lower(name).trim();
    final String? hit = firstFoodHit(name, unverifiedWords);
    final bool checked = child.checked.any(
      (String c) => _lower(c).trim() == n,
    );
    if (hit != null && !checked && !freeFromWords.any(n.contains)) {
      return (
        'child_unverified',
        hit,
        'name it dairy-free ("dairy-free $hit") or use one they recorded as '
            'checked',
      );
    }
  }
  return null;
}
