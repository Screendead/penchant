'use strict';

// What they eat (docs/fitness/coach-food-photos.md): nutrients, saved foods
// and logged meals, and what each food action does to them. The arithmetic,
// the checks and their order are lib/train/food/{nutrients,food,meal}.dart's
// and lib/train/coach/apply.dart's, pinned for both sides by
// coach_talk_fixture.json's `train3`.

// key: [unit, words]. The first 8 in LABEL are what a UK or EU label prints.
const NUTRIENTS = {
  kcal: ['kcal', 'kcal'],
  proteinG: ['g', 'protein'],
  carbG: ['g', 'carbohydrate'],
  sugarG: ['g', 'sugars'],
  fatG: ['g', 'fat'],
  satFatG: ['g', 'saturated fat'],
  monoFatG: ['g', 'monounsaturated fat'],
  polyFatG: ['g', 'polyunsaturated fat'],
  transFatG: ['g', 'trans fat'],
  omega3G: ['g', 'omega-3'],
  fibreG: ['g', 'fibre'],
  saltG: ['g', 'salt'],
  alcoholG: ['g', 'alcohol'],
  cholesterolMg: ['mg', 'cholesterol'],
  caffeineMg: ['mg', 'caffeine'],
  vitAUg: ['µg', 'vitamin A'],
  vitCMg: ['mg', 'vitamin C'],
  vitDUg: ['µg', 'vitamin D'],
  vitEMg: ['mg', 'vitamin E'],
  vitKUg: ['µg', 'vitamin K'],
  b1Mg: ['mg', 'B1'],
  b2Mg: ['mg', 'B2'],
  b3Mg: ['mg', 'B3'],
  b5Mg: ['mg', 'B5'],
  b6Mg: ['mg', 'B6'],
  b7Ug: ['µg', 'biotin'],
  folateUg: ['µg', 'folate'],
  b12Ug: ['µg', 'B12'],
  calciumMg: ['mg', 'calcium'],
  ironMg: ['mg', 'iron'],
  magnesiumMg: ['mg', 'magnesium'],
  phosphorusMg: ['mg', 'phosphorus'],
  potassiumMg: ['mg', 'potassium'],
  zincMg: ['mg', 'zinc'],
  copperMg: ['mg', 'copper'],
  manganeseMg: ['mg', 'manganese'],
  seleniumUg: ['µg', 'selenium'],
  iodineUg: ['µg', 'iodine'],
  chlorideMg: ['mg', 'chloride'],
  cholineMg: ['mg', 'choline'],
  creatineG: ['g', 'creatine'],
};
const KEYS = Object.keys(NUTRIENTS);
const LABEL = ['kcal', 'proteinG', 'carbG', 'sugarG', 'fatG', 'satFatG', 'fibreG', 'saltG'];
const MOST = { kcal: 8000, g: 5000, mg: 100000, 'µg': 1000000 };

const FOOD_UNITS = ['g', 'ml'];
const AMOUNT_UNITS = ['g', 'ml', 'serving', 'pack'];
const SOURCES = ['label', 'estimate'];
const PHOTO_KINDS = ['label', 'meal', 'kit', 'body', 'other'];
const PHOTO_ID = /^f\d{1,6}$/;
const MEAL_ID = /^e\d{1,3}$/;
const MAX_AMOUNT = 5000;
const MAX_BASIS = 2000;
const MAX_ITEMS = 12;
// A cooked batch (save_batch, train10): what went into the pot, and how many
// portions it made.
const MAX_BATCH_ITEMS = 30;
const MAX_SERVINGS = 40;
const BATCH_KEYS = ['kcal', 'proteinG', 'carbG', 'fatG', 'fibreG'];

const KJ_PER_KCAL = 4.184;
const SALT_PER_SODIUM = 2.5;
// Grams in a millilitre of alcohol.
const ALCOHOL_DENSITY = 0.789;

// What is said of a day the person keeps something of to themselves
// (one-event.md): the rule goes with the fact, wherever the day is shown.
const LEAVES_OUT = 'leaves something out (their choice: quote no figure for the day without saying so, and never ask or guess what)';

const figure = (v) => Number(v.toPrecision(5));
const isMap = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const isAmount = (v) => typeof v === 'number' && Number.isFinite(v) && v >= 0;
const amountIn = (v, max) => typeof v === 'number' && Number.isFinite(v) && v > 0 && v <= max;
const own = (o, k) => Object.prototype.hasOwnProperty.call(o, k);
const same = (a, b) => a.trim().toLowerCase() === b.trim().toLowerCase();

// textIn (lib/train/coach/read.dart): trimmed, or null.
const CONTROL = /[\p{Cc}\p{Cf}]/u;
function textIn(v, max) {
  if (typeof v !== 'string') return null;
  const t = v.trim();
  return t === '' || t.length > max || CONTROL.test(t) ? null : t;
}

// ------------------------------------------------------------- nutrients

// A tool call's figures in the app's units: [values, null], or [null, what
// is wrong with them].
function readNutrients(raw) {
  const out = {};
  const other = {};
  for (const [k, v] of Object.entries(raw)) {
    if (v == null) continue;
    if (!isAmount(v)) return [null, `${k} is not a number of 0 or more`];
    if (k === 'sodiumMg' || k === 'kj') other[k] = v;
    else if (own(NUTRIENTS, k)) out[k] = v;
    else return [null, `no nutrient is called ${k.slice(0, 30)}`];
  }
  const join = (key, from, converted, rounding) => {
    if (other[from] == null) return null;
    if (out[key] == null) {
      out[key] = figure(converted);
      return null;
    }
    const apart = Math.abs(out[key] - converted);
    return apart <= rounding || apart <= 0.05 * Math.max(out[key], converted) ? null
      : `${from} ${other[from]} is ${figure(converted)} as ${key}, not ${out[key]}`;
  };
  const wrong = join('saltG', 'sodiumMg', (other.sodiumMg * SALT_PER_SODIUM) / 1000, 0.05) ??
    join('kcal', 'kj', other.kj / KJ_PER_KCAL, 2);
  if (wrong) return [null, wrong];
  return Object.keys(out).length ? [out, null] : [null, 'no figure given'];
}

const scaled = (n, by) => Object.fromEntries(KEYS.filter((k) => n[k] != null).map((k) => [k, figure(n[k] * by)]));

function macroKcal(n) {
  if (n.proteinG == null || n.carbG == null || n.fatG == null) return null;
  return 4 * n.proteinG + 4 * n.carbG + 9 * n.fatG + 2 * (n.fibreG ?? 0) + 7 * (n.alcoholG ?? 0);
}

// Why [n], the figures for [weight] g or ml (null when the weight is not
// known), cannot be right: [code, words], or null. [rounded] allows an
// estimate for a small amount its rounding.
function checkNutrients(n, { weight = null, rounded = false, per = '' } = {}) {
  const given = Object.entries(n);
  const over = given.find(([k, v]) => v > MOST[NUTRIENTS[k][0]]);
  if (over) return ['nutrients', `${over[0]} ${over[1]} is too much`];
  if (weight != null) {
    const slack = rounded ? 1 : 0;
    if ((n.kcal ?? 0) > 9 * weight + 10 * slack) return ['nutrients', `${n.kcal} kcal is more than ${weight} of pure fat holds`];
    const heavy = given.find(([k, v]) => NUTRIENTS[k][0] === 'g' && v > weight + slack);
    if (heavy) return ['nutrients', `${heavy[0]} ${heavy[1]} weighs more than the ${weight} it is in`];
    const all = ['proteinG', 'carbG', 'fatG', 'fibreG', 'saltG', 'alcoholG'].reduce((sum, k) => sum + (n[k] ?? 0), 0);
    if (all > 1.05 * weight + slack) {
      return ['nutrients', `protein, carbohydrate, fat, fibre, salt and alcohol add up to ${figure(all)} in ${weight}`];
    }
  }
  for (const [part, whole] of [['sugarG', 'carbG'], ['satFatG', 'fatG']]) {
    if (n[part] != null && n[whole] != null && n[part] > n[whole] + 0.5) {
      return ['nutrients', `${part} ${n[part]} is more than ${whole} ${n[whole]}`];
    }
  }
  const sum = macroKcal(n);
  if (n.kcal != null && sum != null) {
    const apart = Math.abs(n.kcal - sum);
    if (apart > 30 && apart > 0.25 * sum) {
      return ['energy', `the macros add up to ${Math.round(sum)} kcal${per}, not ${Math.round(n.kcal)}`];
    }
  }
  return null;
}

// Sums of [items] (nutrient maps), and for each the share of the energy that
// came from items giving it.
function totalsOf(items) {
  const given = items.map((n) => n.kcal).filter((v) => v != null);
  const mean = given.length ? given.reduce((a, b) => a + b) / given.length : 0;
  const weights = items.map((n) => (mean === 0 ? 1 : n.kcal ?? mean));
  const weight = weights.reduce((a, b) => a + b, 0);
  const sum = {};
  const known = {};
  for (const k of KEYS) {
    let total = 0;
    let share = 0;
    let any = false;
    items.forEach((n, i) => {
      if (n[k] == null) return;
      any = true;
      total += n[k];
      share += weights[i];
    });
    if (!any) continue;
    sum[k] = figure(total);
    known[k] = Math.round((share / weight) * 100) / 100;
  }
  return { sum, known };
}

// ---------------------------------------------------------- reading a call

// Input keys the server alone takes, turned into the device's before the
// action is checked or sent: a US label's Total Carbohydrate, which counts
// the fibre that carbG leaves out, and a drink's % vol.
function labelled(a) {
  if (a.type !== 'save_food' || !isMap(a.nutrients)) return a;
  const { totalCarbG, abv, ...nutrients } = a.nutrients;
  const { fibreG } = nutrients;
  if (isAmount(totalCarbG) && (fibreG == null || isAmount(fibreG))) {
    nutrients.carbG = figure(Math.max(0, totalCarbG - (fibreG ?? 0)));
  } else if (totalCarbG != null) {
    nutrients.totalCarbG = totalCarbG;
  }
  if (isAmount(abv) && abv <= 100 && amountIn(a.basis, MAX_BASIS)) {
    nutrients.alcoholG ??= figure((abv * ALCOHOL_DENSITY * a.basis) / 100);
  } else if (abv != null) {
    nutrients.abv = abv;
  }
  return { ...a, nutrients };
}

const itemName = (i) => i.food ?? i.name;

function itemReads(i) {
  if (!isMap(i) || (i.food != null) === (i.name != null)) return false;
  if (textIn(itemName(i), 60) == null || !amountIn(i.amount, MAX_AMOUNT) || !AMOUNT_UNITS.includes(i.unit)) return false;
  return i.food != null ? i.nutrients == null : isMap(i.nutrients);
}

const itemsRead = (items, max = MAX_ITEMS) => Array.isArray(items) && items.length >= 1 && items.length <= max && items.every(itemReads);

const opt = (v, ok) => v == null || ok(v);

// Whether a food action has the contract's shape; [dayReads] and [timeReads]
// are coach_talk.js's. log_meal's older shape is read there.
function foodReads(a, dayReads, timeReads) {
  switch (a.type) {
    case 'log_meal':
      return itemsRead(a.items);
    case 'fix_meal': {
      if (typeof a.meal !== 'string' || !MEAL_ID.test(a.meal)) return false;
      if (!opt(a.day, dayReads) || !opt(a.time, timeReads) || !opt(a.items, itemsRead) ||
        !opt(a.text, (t) => textIn(t, 300) != null)) return false;
      return (a.remove === true) !== ['day', 'time', 'text', 'items'].some((k) => a[k] != null);
    }
    case 'save_food':
      return textIn(a.name, 60) != null && opt(a.brand, (b) => textIn(b, 40) != null) && FOOD_UNITS.includes(a.unit) &&
        amountIn(a.basis, MAX_BASIS) && SOURCES.includes(a.source) && isMap(a.nutrients) &&
        opt(a.serving, (v) => amountIn(v, MAX_AMOUNT)) && opt(a.pack, (v) => amountIn(v, MAX_AMOUNT)) &&
        opt(a.photo, (p) => typeof p === 'string' && PHOTO_ID.test(p));
    case 'note_photo':
      return typeof a.photo === 'string' && PHOTO_ID.test(a.photo) && PHOTO_KINDS.includes(a.kind) && textIn(a.note, 120) != null;
    case 'save_batch':
      return textIn(a.name, 60) != null && itemsRead(a.items, MAX_BATCH_ITEMS) && (a.madeG != null || a.servings != null) &&
        opt(a.madeG, (v) => amountIn(v, MAX_AMOUNT)) &&
        opt(a.servings, (v) => Number.isInteger(v) && v >= 1 && v <= MAX_SERVINGS);
    default:
      return false;
  }
}

// What is wrong with the figures in a call that reads, whatever is saved:
// [code, words], or null.
function figuresRefusal(a) {
  if (a.type === 'save_food') {
    const [n, wrong] = readNutrients(a.nutrients);
    const found = n ? checkNutrients(scaled(n, 100 / a.basis), { weight: 100, per: ` per 100 ${a.unit}` }) : ['nutrients', wrong];
    return found && [found[0], `${a.name.trim()}: ${found[1]}`];
  }
  for (const i of Array.isArray(a.items) ? a.items : []) {
    if (i.food != null) continue;
    const [n, wrong] = readNutrients(i.nutrients);
    // A batch keeps only what every item gives, so one estimate short of these would take them from the whole pot.
    const short = a.type === 'save_batch' && n ? BATCH_KEYS.filter((k) => n[k] == null) : [];
    if (short.length) return ['nutrients', `${i.name.trim()}: give ${short.join(', ')}, 0 where it has none`];
    const found = n ? checkNutrients(n, { weight: FOOD_UNITS.includes(i.unit) ? i.amount : null, rounded: true }) : ['nutrients', wrong];
    if (found) return [found[0], `${i.name.trim()}: ${found[1]}`];
  }
  return null;
}

// --------------------------------------------------------- what they have

// A batch saved by its portions alone: its serving and pack stand for them,
// and no weight of it is known.
const weightless = (food) => food.batch != null && food.batch.madeG == null;

// A saved food's size in its own unit for [amount] of [unit], or null.
function amountOf(food, amount, unit) {
  if (FOOD_UNITS.includes(unit)) return food.unit === unit && !weightless(food) ? amount : null;
  return food[unit] == null ? null : amount * food[unit];
}

const sizes = (f) => (weightless(f) ? `it made ${f.batch.servings} servings and has no weight: log it by serving or pack`
  : [f.serving != null && `a serving is ${f.serving} ${f.unit}`, f.pack != null && `a pack ${f.pack} ${f.unit}`]
    .filter(Boolean).join(', '));

// The foods, meals and photos a turn's actions are checked against, changed
// by each as the device will change its own. [days] are the totals the
// request gives by date, null where the food log could not be read.
class FoodState {
  constructor({ foods = [], album = [], meals = {}, days = null }) {
    this.foods = foods.map((f) => ({ ...f }));
    this.album = new Set(album);
    this.meals = new Map(Object.entries(meals));
    this.days = days;
    this.saved = new Set();
  }

  static of(input) {
    const { food } = input;
    const days = food && new Map([...(food.days || []), food.today].filter(Boolean)
      .map((d) => [d.date, { sum: d.totals, part: new Set(Object.keys(d.known || {})), only: null, partial: d.partial === true }]));
    return new FoodState({
      foods: food?.foods,
      album: [...(input.album || []), ...(input.photos || [])].map((p) => p.id),
      meals: Object.fromEntries((food?.meals || []).map((m) => [m.id, {
        ...m, items: m.items.map(({ name, amount, unit, est, tap: _t, ...n }) => ({ name, amount, unit, est, nutrients: n })),
      }])),
      days,
    });
  }

  named(name) {
    return this.foods.find((f) => same(f.name, name));
  }

  items(list) {
    const out = [];
    for (const i of list) {
      if (i.food == null) {
        out.push({ name: i.name.trim(), amount: i.amount, unit: i.unit, est: true, nutrients: readNutrients(i.nutrients)[0] });
        continue;
      }
      const food = this.named(i.food);
      if (food == null) return { why: 'no_food', hint: `${i.food.trim()} is not among their saved foods${this.foods.length ? `: ${this.foods.map((f) => f.name).join(', ')}` : ''}` };
      const of = amountOf(food, i.amount, i.unit);
      if (of == null || of > MAX_AMOUNT) {
        return {
          why: 'unit',
          hint: weightless(food) ? `${food.name}: ${sizes(food)}; ask what the whole batch weighed to log grams`
            : `${food.name} is measured in ${food.unit}${sizes(food) ? `; ${sizes(food)}` : ' and has no serving or pack size'}`,
        };
      }
      out.push({
        name: food.name, food: true, amount: i.amount, unit: i.unit, est: food.source === 'estimate', nutrients: scaled(food.per100, of / 100),
      });
    }
    return { items: out };
  }

  // What [a], which reads and passes figuresRefusal, comes to: {why, hint}
  // when refused; else the entry written (null for a deletion) or the food
  // saved, and the words the model is told.
  apply(a) {
    switch (a.type) {
      case 'note_photo':
        return this.album.has(a.photo) ? { note: { id: a.photo, kind: a.kind, note: a.note.trim() } } : { why: 'no_photo' };
      case 'save_food': {
        if (a.photo != null && !this.album.has(a.photo)) return { why: 'no_photo' };
        const { type: _t, basis, nutrients, ...rest } = a;
        const food = { ...rest, name: a.name.trim(), per100: scaled(readNutrients(nutrients)[0], 100 / basis) };
        this.foods = [...this.foods.filter((f) => !same(f.name, food.name)), food];
        this.saved.add(food.name.toLowerCase());
        return {
          food,
          words: `Saved per 100 ${food.unit}: ${nutrientWords(food.per100)}${sizes(food) ? `; ${sizes(food)}` : ''}.`,
        };
      }
      case 'save_batch':
        return this.batch(a);
      case 'log_meal': {
        const made = this.eaten(a);
        if (made.why) return made;
        const entry = { day: a.day, ...(a.time != null ? { time: a.time } : {}), text: a.text.trim(), items: made.items };
        this.add(entry);
        return { entry, words: [mealWords('This meal', entry), this.dayWords(a.day)].filter(Boolean).join(' ') };
      }
      case 'fix_meal': {
        const was = this.meals.get(a.meal);
        if (was == null) return { why: 'no_meal' };
        if (a.remove === true) {
          this.meals.delete(a.meal);
          this.take(was);
          return { entry: null, words: ['Deleted.', this.dayWords(was.day)].filter(Boolean).join(' ') };
        }
        const made = a.items == null ? { items: was.items } : this.items(a.items);
        if (made.why) return made;
        const entry = { ...was, items: made.items };
        for (const k of ['day', 'time']) if (a[k] != null) entry[k] = a[k];
        if (a.text != null) entry.text = a.text.trim();
        if (this.unchanged(was, entry)) return { why: 'same' };
        this.meals.set(a.meal, entry);
        // Its other figures are the device's alone, so a change of words or
        // time leaves the day's totals as they were.
        if (a.items == null && entry.day === was.day) return { entry, words: '' };
        this.take(was);
        this.add(entry, a.items == null);
        return {
          entry,
          words: [
            a.items != null && mealWords('The meal is now', entry), this.dayWords(entry.day), was.day !== entry.day && this.dayWords(was.day),
          ].filter(Boolean).join(' '),
        };
      }
      default:
        return {};
    }
  }

  // save_batch: the items added up and divided by what the pot made. With
  // its cooked weight, figures per 100 g, the pack the whole batch and a
  // serving its share; with portions alone, "per 100" holds one portion,
  // serving 100 and pack 100 a portion (weightless).
  batch(a) {
    const made = this.items(a.items);
    if (made.why) return made;
    const { sum, known } = totalsOf(made.items.map((i) => i.nutrients));
    const whole = Object.fromEntries(Object.entries(sum).filter(([k]) => known[k] === 1));
    const name = a.name.trim();
    const weighed = a.madeG != null;
    const per100 = scaled(whole, weighed ? 100 / a.madeG : 1 / a.servings);
    const found = !Object.keys(per100).length ? ['nutrients', 'no figure is known for every item']
      : checkNutrients(per100, weighed ? { weight: 100, per: ' per 100 g' } : { per: ' a serving' });
    if (found) {
      return { why: found[0], hint: `${name}: ${found[1]}${weighed ? '; check what it weighed cooked' : ''}` };
    }
    const food = {
      name,
      unit: 'g',
      per100,
      ...(weighed ? (a.servings != null ? { serving: figure(a.madeG / a.servings) } : {}) : { serving: 100 }),
      pack: weighed ? a.madeG : 100 * a.servings,
      source: made.items.some((i) => i.est) ? 'estimate' : 'label',
      batch: {
        items: made.items.map((i) => ({ name: i.name, amount: i.amount, unit: i.unit })),
        ...(weighed ? { madeG: a.madeG } : {}),
        ...(a.servings != null ? { servings: a.servings } : {}),
      },
    };
    this.foods = [...this.foods.filter((f) => !same(f.name, name)), food];
    this.saved.add(name.toLowerCase());
    const lost = LABEL.filter((k) => sum[k] != null && whole[k] == null).map((k) => NUTRIENTS[k][1]);
    const left = lost.length ? ` Left out, as not every item gives it: ${lost.join(', ')}.` : '';
    const serving = weighed && food.serving != null ? ` A serving: ${nutrientWords(scaled(per100, food.serving / 100), LABEL)}.` : '';
    return {
      food,
      words: `Saved per ${weighed ? '100 g' : 'serving'}: ${nutrientWords(per100, LABEL)}; ${sizes(food)}.${serving}${left} Quote only these; a portion's figures come from its log_meal.`,
    };
  }

  eaten(a) {
    if (a.items != null) return this.items(a.items);
    const n = Object.fromEntries(['kcal', 'proteinG'].filter((k) => a[k] != null).map((k) => [k, a[k]]));
    if (!Object.keys(n).length) return { items: [] };
    const text = a.text.trim();
    const cut = text.length <= 60 ? text : text.slice(0, /[\uD800-\uDBFF]/.test(text[59]) ? 59 : 60).trim();
    return { items: [{ name: cut, amount: 1, unit: 'serving', est: true, nutrients: n }] };
  }

  // As far as the request shows a meal: one of its foods saved again this
  // turn may have changed figures it does not.
  unchanged(was, now) {
    if (now.items !== was.items && now.items.some((i) => i.food && this.saved.has(i.name.toLowerCase()))) return false;
    const shown = (e) => JSON.stringify([e.day, e.time, e.text, e.items.map((i) => [
      i.name, i.amount, i.unit, i.est, i.nutrients.kcal, i.nutrients.proteinG,
    ])]);
    return shown(was) === shown(now);
  }

  // ---------------------------------------------------- the day's totals

  record(day) {
    if (this.days == null) return null;
    if (!this.days.has(day)) this.days.set(day, { sum: {}, part: new Set(), only: null });
    return this.days.get(day);
  }

  // [partly]: the entry's own figures are only those the request showed.
  add(entry, partly = false) {
    const d = this.record(entry.day);
    if (d == null || entry.items.length === 0) return;
    const { sum, known } = totalsOf(entry.items.map((i) => i.nutrients));
    const before = Object.keys(d.sum).length > 0;
    const next = {};
    for (const k of KEYS) {
      if (d.sum[k] == null && sum[k] == null) continue;
      next[k] = figure((d.sum[k] ?? 0) + (sum[k] ?? 0));
      if ((before && d.sum[k] == null) || (known[k] ?? 0) < 1) d.part.add(k);
    }
    d.sum = next;
    if (partly) d.only = SHOWN;
  }

  // Takes a logged meal out: the request gives its kcal and protein alone,
  // so nothing else of that day's totals is known any more.
  take(entry) {
    const d = this.record(entry.day);
    if (d == null) return;
    const { sum } = totalsOf(entry.items.map((i) => i.nutrients));
    d.sum = Object.fromEntries(SHOWN.filter((k) => d.sum[k] != null).map((k) => [k, figure(Math.max(0, d.sum[k] - (sum[k] ?? 0)))]));
    d.only = SHOWN;
  }

  dayWords(day) {
    const d = this.days?.get(day);
    if (d == null) return null;
    const keys = (d.only ?? LABEL).filter((k) => d.sum[k] != null);
    return `Their total for ${day} with that${d.partial ? `, which ${LEAVES_OUT}` : ''}: ${keys.length ? nutrientWords(d.sum, keys, d.partial ? new Set(keys) : d.part) : 'nothing logged'}.`;
  }
}

const SHOWN = ['kcal', 'proteinG'];

// ------------------------------------------------------------------ words

const shownFigure = (k, v) => (k === 'kcal' || v >= 100 ? Math.round(v) : v >= 10 ? Math.round(v * 10) / 10 : Math.round(v * 100) / 100);

// "62 kcal, 11 g protein"; "at least" a total only part of which is known.
function nutrientWords(n, keys = KEYS, part = new Set()) {
  return keys.filter((k) => n[k] != null).map((k) => {
    const [unit, name] = NUTRIENTS[k];
    const amount = k === 'kcal' ? `${shownFigure(k, n[k])} kcal` : `${shownFigure(k, n[k])} ${unit} ${name}`;
    return part.has(k) ? `at least ${amount}` : amount;
  }).join(', ');
}

function mealWords(head, entry) {
  const { sum, known } = totalsOf(entry.items.map((i) => i.nutrients));
  if (!Object.keys(sum).length) return '';
  const part = new Set(KEYS.filter((k) => known[k] < 1));
  return `${head}${entry.items.some((i) => i.est) ? ', part or all an estimate' : ''}: ${nutrientWords(sum, LABEL, part)}.`;
}

module.exports = {
  AMOUNT_UNITS, FOOD_UNITS, FoodState, KEYS, LABEL, LEAVES_OUT, MAX_BATCH_ITEMS, MAX_SERVINGS, MEAL_ID, PHOTO_ID, PHOTO_KINDS, SOURCES,
  weightless,
  checkNutrients, figuresRefusal, foodReads, labelled, nutrientWords, readNutrients, totalsOf,
};
