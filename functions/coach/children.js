'use strict';

// Children a household cooks for (docs/fitness/coach-kitchen.md, "Children"):
// the words that refuse a meal a child eats, and the parent's milk-free
// meals. lib/train/kitchen/child_food.dart holds the same lists and rules;
// coach_talk_fixture.json's `childFood` pins both to them, and its cases pin
// the checks. Every list is lower case and matched as whole words, a plural
// too, so "butternut" is not butter and "eggplant" is not egg.

// What a label calls cow's milk protein (BDA, CUH, UH Sussex; evidence.md
// 6.8), with the named cheeses and dishes a label's word list misses.
// Lactose-free, goat's and sheep's milk all hold it: the word "milk" in
// them is never excused.
const MILK = [
  'milk', 'dairy', 'buttermilk', 'butter', 'buttered', 'buttery', 'butterfat', 'ghee', 'cream', 'creamed', 'creamy',
  'crème fraîche', 'creme fraiche', 'cheese', 'cheesy', 'curd', 'yoghurt', 'yogurt', 'fromage frais', 'casein',
  'caseinate', 'whey', 'lactalbumin', 'lactoglobulin', 'lactoferrin', 'lactose', 'margarine', 'custard', 'kefir', 'quark',
  'skyr', 'labneh', 'paneer', 'ricotta', 'mascarpone', 'mozzarella', 'parmesan', 'cheddar', 'feta', 'halloumi', 'brie',
  'camembert', 'gouda', 'edam', 'emmental', 'gruyère', 'gruyere', 'stilton', 'burrata', 'pecorino', 'béchamel', 'bechamel',
  'tzatziki', 'raita', 'lassi', 'ice cream', 'cheesecake', 'cheeseburger', 'milkshake', 'buttercream', 'butterscotch',
  'shortbread',
];
const SOYA = ['soya', 'soy', 'soybean', 'edamame', 'tofu', 'tempeh', 'miso', 'tamari'];
const EGG = ['egg', 'mayonnaise', 'mayo', 'meringue', 'albumen'];
const NUT = ['nut', 'almond', 'cashew', 'walnut', 'hazelnut', 'pecan', 'pistachio', 'macadamia', 'brazil nut', 'praline', 'marzipan', 'frangipane'];
const PEANUT = ['peanut', 'groundnut', 'monkey nut', 'satay'];
const SESAME = ['sesame', 'tahini', 'halva', 'hummus'];
// An allergy's own words by the name it is given (canonicalAllergen's);
// any other allergy is its name and the aliases the parent gave.
const ALLERGENS = { milk: MILK, soya: SOYA, egg: EGG, nut: NUT, peanut: PEANUT, sesame: SESAME };
// Other names a parent may give an allergy, to the name its words are under.
const SYNONYMS = {
  dairy: 'milk', 'cow\'s milk': 'milk', 'cows milk': 'milk', 'cows\' milk': 'milk', 'cow milk': 'milk', 'milk protein': 'milk',
  'cow\'s milk protein': 'milk', 'cows milk protein': 'milk', cmpa: 'milk', cmpi: 'milk',
  soy: 'soya', soybean: 'soya', 'soya bean': 'soya', 'soy bean': 'soya',
  'tree nut': 'nut', 'tree-nut': 'nut', groundnut: 'peanut',
};
// The name an allergy's words are under: synonyms folded, a plural made
// singular ("eggs", "peanuts", "tree nuts").
function canonicalAllergen(name) {
  const n = name.toLowerCase().replace(/[’']/g, '\'').replace(/\s+/g, ' ').trim();
  if (ALLERGENS[n] || SYNONYMS[n]) return SYNONYMS[n] ?? n;
  const one = n.length > 3 && n.endsWith('s') ? n.slice(0, -1) : n;
  return SYNONYMS[one] ?? one;
}

// A milk word is excused only right after one of these ("oat milk", "coconut
// cream", "peanut butter", "dairy-free cheese", "bean curd"), or right
// before "-free", "free", "bean(s)" or "of tartar". Never after
// "lactose-free", "goat's" or "sheep's".
const PLANT = [
  'oat', 'oats', 'almond', 'coconut', 'soya', 'soy', 'rice', 'hemp', 'pea', 'cashew', 'hazelnut', 'peanut', 'nut', 'cocoa',
  'shea', 'plant', 'plant-based', 'vegan', 'dairy-free', 'dairy free', 'milk-free', 'bean',
];
const AFTER = ['-free', ' free', ' bean', ' beans', ' of tartar'];

// What no child under 5 eats (NHS foods to avoid; FSA choking hazards;
// First Steps): [words, the hint's way out]. Nuts are excused ground,
// crushed or as a butter, flour, drink or oil; sugar in "sugar snap";
// juice in lemon or lime juice for cooking.
const UNDER_FIVE = [
  { words: ['rice milk', 'rice drink'], instead: 'no rice drink under 5: an unsweetened fortified oat drink instead' },
  {
    words: ['nut', 'peanut', 'almond', 'cashew', 'walnut', 'hazelnut', 'pecan', 'pistachio', 'macadamia', 'brazil nut', 'pine nut'],
    instead: 'no whole nuts under 5: ground nuts or a smooth nut butter spread thinly, if they eat nuts',
    before: ['ground', 'crushed', 'milled'],
    after: [' butter', ' flour', ' milk', ' drink', ' oil', ' paste', ' extract'],
  },
  { words: ['honey', 'syrup', 'sugar', 'icing', 'juice', 'jam'], instead: 'no added sugar, honey or juice: sweeten with whole fruit',
    before: ['lemon', 'lime'], after: [' snap'] },
  {
    words: ['salt', 'salted', 'salty', 'stock', 'bouillon', 'gravy', 'soy sauce', 'fish sauce', 'bacon', 'ham', 'gammon',
      'salami', 'chorizo', 'pepperoni', 'pancetta', 'prosciutto', 'sausage', 'crisps'],
    instead: 'no added salt, stock, gravy or processed meat: plate their portion before seasoning, water for stock',
  },
  { words: ['jelly cube'], instead: 'no raw jelly cubes: jelly made up as the packet says' },
];
// What no child under 16 eats (NHS: mercury).
const UNDER_SIXTEEN = [{ words: ['shark', 'swordfish', 'marlin'], instead: 'no shark, swordfish or marlin under 16' }];

// Foods whose ingredient lists vary and often hold milk: on the plate of a
// child with a milk allergy only by a free-from name, or a name the parent
// recorded as checked (UH Sussex; BDA: read every label).
const UNVERIFIED = [
  'bread', 'roll', 'brioche', 'naan', 'pesto', 'chocolate', 'biscuit', 'cake', 'cracker', 'pastry', 'croissant',
  'pancake', 'waffle', 'crumpet', 'wrap', 'breadcrumbs', 'batter', 'fish finger', 'nugget', 'spread', 'sauce mix',
  'flatbread', 'breadstick', 'scone', 'muffin',
];
const FREE_FROM = ['dairy-free', 'dairy free', 'milk-free', 'milk free', 'free-from', 'free from', 'vegan'];

const escapeRegExp = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
// Word edges that read accented letters as letters.
const L = 'a-z0-9à-ÿ';
function matchesOf(name, word) {
  const re = new RegExp(`(?<![${L}])${escapeRegExp(word)}(?:e?s)?(?![${L}])`, 'gi');
  return [...name.matchAll(re)].map((m) => ({ start: m.index, end: m.index + m[0].length }));
}
const lower = (s) => s.toLowerCase().replace(/[’']/g, '\'').replace(/\s+/g, ' ');

// The first of [words] that [name] holds and is not excused: a word right
// before it in [before], or right after it starting [after].
function firstHit(name, words, before = [], after = []) {
  const n = lower(name);
  for (const word of words) {
    for (const { start, end } of matchesOf(n, word)) {
      const head = n.slice(0, start).trimEnd();
      const tail = n.slice(end);
      if (before.some((b) => head === b || head.endsWith(` ${b}`) || head.endsWith(`-${b}`))) continue;
      if (after.some((a) => tail.startsWith(a))) continue;
      return word;
    }
  }
  return null;
}

const milkWord = (name) => firstHit(name, MILK, PLANT, AFTER);

// A child's exclusions: [{word list, what to call it, excusers}].
function exclusionsOf(child) {
  const out = [];
  for (const a of child.allergies || []) {
    const key = canonicalAllergen(a.name);
    const own = ALLERGENS[key] ?? [key];
    out.push({ words: [...own, ...(a.aliases || []).map((w) => lower(w).trim())], milk: key === 'milk' });
  }
  if (child.soya === false && !out.some((x) => x.words.includes('soya'))) out.push({ words: SOYA, milk: false });
  return out;
}
const allergicToMilk = (child) => (child.allergies || []).some((a) => canonicalAllergen(a.name) === 'milk');

// Why [name], on a meal [child] eats, is refused: [code, word, way out] or null.
function childRefusal(name, child) {
  for (const x of exclusionsOf(child)) {
    const hit = x.milk ? firstHit(name, x.words, PLANT, AFTER) : firstHit(name, x.words, [], ['-free', ' free']);
    if (hit) return ['child_allergen', hit, x.milk ? 'a plant version by name (oat drink, dairy-free spread, soya yoghurt where soya is allowed)' : 'leave it out of their portion'];
  }
  const rules = [...(child.ageMonths < 60 ? UNDER_FIVE : []), ...(child.ageMonths < 192 ? UNDER_SIXTEEN : [])];
  for (const r of rules) {
    const hit = firstHit(name, r.words, r.before, r.after);
    if (hit) return ['child_food', hit, r.instead];
  }
  if (allergicToMilk(child)) {
    const n = lower(name);
    const hit = firstHit(name, UNVERIFIED);
    const checked = (child.checked || []).some((c) => lower(c).trim() === n.trim());
    if (hit && !checked && !FREE_FROM.some((f) => n.includes(f))) {
      return ['child_unverified', hit, `name it dairy-free ("dairy-free ${hit}") or use one they recorded as checked`];
    }
  }
  return null;
}

module.exports = {
  ALLERGENS, AFTER, EGG, FREE_FROM, MILK, NUT, PEANUT, PLANT, SESAME, SOYA, SYNONYMS, UNDER_FIVE, UNDER_SIXTEEN, UNVERIFIED,
  canonicalAllergen, childRefusal, milkWord,
};
