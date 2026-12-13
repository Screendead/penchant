'use strict';

// The kitchen and the week's meals (docs/fitness/coach-kitchen.md): the
// stateless checks of kitchen_set, kitchen_add, kitchen_use and
// set_meal_plan, the same as lib/train/kitchen/ (plan_check.dart is the
// plan's), pinned for both by coach_talk_fixture.json; and the words an
// accepted call is answered with, so the coach quotes figures and never adds
// them up.

const PLACES = ['fridge', 'freezer', 'cupboard'];
const KITCHEN_UNITS = ['g', 'ml', 'item'];
const SLOTS = ['breakfast', 'lunch', 'dinner', 'snack'];
const INGREDIENT_UNITS = ['g', 'ml', 'item', 'tsp', 'tbsp'];
const KITCHEN_TYPES = ['kitchen_set', 'kitchen_add', 'kitchen_use', 'set_meal_plan'];

const MAX_AMOUNT = 100000;
const MAX_INGREDIENT = 5000;
const PER_MAX = { kcal: 2500, proteinG: 300, carbG: 500, fatG: 300, fibreG: 100 };
const PLAN = {
  minKcal: 1200, maxKcal: 6000, why: 400, offTarget: 200, maxAvoid: 20, avoidMin: 2, avoidMax: 40, maxDays: 7,
  maxMeals: 8, maxServings: 12, maxMinutes: 240, maxIngredients: 15, minSteps: 3, maxSteps: 6, step: 200,
  maxPrices: 60, maxPrice: 500,
};
const BUYING = ['kitchen', 'few', 'free'];
// Names never bought (plan_check.dart's freeIngredients).
const FREE = ['water', 'tap water'];
const ITEM_ID = /^i\d{1,5}$/;
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;
const NAME_CONTROL = /[\u0000-\u001F\u007F]/;
const TEXT_CONTROL = /[\u0000-\u001F\u007F\u0080-\u009F]/;
const DAY_MS = 86400000;

const isObject = (v) => v !== null && typeof v === 'object' && !Array.isArray(v);
const onlyKeys = (o, keys) => Object.keys(o).every((k) => keys.includes(k));

// A real yyyy-MM-dd as a UTC midnight, or null.
function dayOf(key) {
  if (typeof key !== 'string' || !DAY.test(key)) return null;
  const [y, m, d] = key.split('-').map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  return date.getUTCFullYear() === y && date.getUTCMonth() === m - 1 && date.getUTCDate() === d ? date : null;
}
const keyOf = (date) => date.toISOString().slice(0, 10);
const addDays = (date, n) => new Date(date.getTime() + n * DAY_MS);
const daysBetween = (a, b) => Math.round((b - a) / DAY_MS);
const weekdayIndex = (date) => (date.getUTCDay() + 6) % 7;
const WEEKDAYS = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const dated = (key) => `${WEEKDAYS[weekdayIndex(dayOf(key))]} ${key}`;

// kitchen_item.dart's kitchenName: trimmed, spaces single, 1 to 60.
function kitchenName(v) {
  if (typeof v !== 'string') return null;
  const t = v.trim().replace(/\s+/g, ' ');
  return t.length === 0 || t.length > 60 || NAME_CONTROL.test(t) ? null : t;
}
const sameName = (name) => name.trim().replace(/\s+/g, ' ').toLowerCase();
const amountIn = (v, max) => (typeof v === 'number' && Number.isFinite(v) && v > 0 && v <= max ? v : null);
// meal_plan.dart's _text.
function textIn(v, max, min = 1) {
  if (typeof v !== 'string') return null;
  const t = v.trim();
  return t.length < min || t.length > max || TEXT_CONTROL.test(t) ? null : t;
}
const intIn = (v, min, max) => Number.isInteger(v) && v >= min && v <= max;

// -------------------------------------------------------------- the kitchen

function itemReads(i, withPlace) {
  if (!isObject(i) || !onlyKeys(i, ['name', 'amount', 'unit', 'opened', 'useBy', ...(withPlace ? ['place'] : [])])) return false;
  if (kitchenName(i.name) == null) return false;
  if (withPlace && !PLACES.includes(i.place)) return false;
  if ((i.amount == null) !== (i.unit == null)) return false;
  if (i.amount != null && (amountIn(i.amount, MAX_AMOUNT) == null || !KITCHEN_UNITS.includes(i.unit))) return false;
  if (i.opened != null && i.opened !== true) return false;
  return i.useBy == null || dayOf(i.useBy) != null;
}

function useReads(u) {
  if (!isObject(u) || !onlyKeys(u, ['item', 'amount', 'all'])) return false;
  if (typeof u.item !== 'string' || !ITEM_ID.test(u.item)) return false;
  if ((u.amount == null) === (u.all == null)) return false;
  return u.amount == null ? u.all === true : amountIn(u.amount, MAX_AMOUNT) != null;
}

// ------------------------------------------------------------------ a plan

function figuresRead(p) {
  if (!isObject(p) || !onlyKeys(p, Object.keys(PER_MAX))) return null;
  for (const [k, max] of Object.entries(PER_MAX)) {
    if (typeof p[k] !== 'number' || !Number.isFinite(p[k]) || p[k] < 0 || p[k] > max) return null;
  }
  return p;
}

function ingredientReads(i) {
  return isObject(i) && onlyKeys(i, ['name', 'amount', 'unit']) && kitchenName(i.name) != null &&
    amountIn(i.amount, MAX_INGREDIENT) != null && INGREDIENT_UNITS.includes(i.unit);
}

function mealReads(m) {
  if (!isObject(m) || !SLOTS.includes(m.slot) || kitchenName(m.name) == null) return false;
  if (m.time != null && (typeof m.time !== 'string' || !TIME.test(m.time))) return false;
  if (m.leftover != null) return dayOf(m.leftover) != null && onlyKeys(m, ['slot', 'time', 'name', 'leftover']);
  if (!onlyKeys(m, ['slot', 'time', 'name', 'servings', 'per', 'minutes', 'ingredients', 'steps'])) return false;
  return intIn(m.servings, 1, PLAN.maxServings) && intIn(m.minutes, 0, PLAN.maxMinutes) && figuresRead(m.per) != null &&
    Array.isArray(m.ingredients) && m.ingredients.length >= 1 && m.ingredients.length <= PLAN.maxIngredients &&
    m.ingredients.every(ingredientReads) &&
    Array.isArray(m.steps) && m.steps.length >= PLAN.minSteps && m.steps.length <= PLAN.maxSteps &&
    m.steps.every((s) => textIn(s, PLAN.step) != null);
}

const kcalReads = (v) => intIn(v, PLAN.minKcal, PLAN.maxKcal);

function dayReads(d) {
  return isObject(d) && onlyKeys(d, ['day', 'kcal', 'offTarget', 'meals']) && dayOf(d.day) != null &&
    (d.kcal == null || kcalReads(d.kcal)) && (d.offTarget == null || textIn(d.offTarget, PLAN.offTarget) != null) &&
    Array.isArray(d.meals) && d.meals.length >= 1 && d.meals.length <= PLAN.maxMeals && d.meals.every(mealReads);
}

const priceReads = (p) => isObject(p) && onlyKeys(p, ['name', 'price']) && kitchenName(p.name) != null &&
  typeof p.price === 'number' && Number.isFinite(p.price) && p.price >= 0 && p.price <= PLAN.maxPrice;

function planReads(a) {
  if (dayOf(a.weekStart) == null || !kcalReads(a.kcal)) return false;
  if (a.prices != null && !(Array.isArray(a.prices) && a.prices.length >= 1 && a.prices.length <= PLAN.maxPrices &&
    a.prices.every(priceReads))) return false;
  if (a.why != null && textIn(a.why, PLAN.why) == null) return false;
  if (a.avoid != null && !(Array.isArray(a.avoid) && a.avoid.length >= 1 && a.avoid.length <= PLAN.maxAvoid &&
    a.avoid.every((t) => textIn(t, PLAN.avoidMax, PLAN.avoidMin) != null))) return false;
  return Array.isArray(a.days) && a.days.length >= 1 && a.days.length <= PLAN.maxDays && a.days.every(dayReads);
}

// Whether the action's fields are all in their bounds (CoachAction.read).
function kitchenReads(a) {
  switch (a.type) {
    case 'kitchen_set':
      return onlyKeys(a, ['type', 'place', 'items']) && PLACES.includes(a.place) && Array.isArray(a.items) &&
        a.items.length <= 80 && a.items.every((i) => itemReads(i, false));
    case 'kitchen_add':
      return onlyKeys(a, ['type', 'items']) && Array.isArray(a.items) && a.items.length >= 1 && a.items.length <= 40 &&
        a.items.every((i) => itemReads(i, true));
    case 'kitchen_use':
      return onlyKeys(a, ['type', 'items', 'why']) && Array.isArray(a.items) && a.items.length >= 1 && a.items.length <= 30 &&
        a.items.every(useReads) && new Set(a.items.map((u) => u.item)).size === a.items.length &&
        (a.why == null || textIn(a.why, 200) != null);
    case 'set_meal_plan':
      return onlyKeys(a, ['type', 'weekStart', 'kcal', 'why', 'avoid', 'days', 'prices']) && planReads(a);
    default:
      return false;
  }
}

// Whether a diet.avoid answer says anything: guides.js's `said`.
function avoidSays(intake) {
  const found = (intake?.answers || []).find((x) => x.id === 'diet.avoid');
  const answer = found && !found.skipped && typeof found.a === 'string' ? found.a.trim() : '';
  return !/^(|no|none|nothing|n\/a)[.!]?$/i.test(answer);
}

const escapeRegExp = (s) => s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');

// Whether [name] holds [term] as a whole word, or its plural.
function holdsTerm(name, term) {
  const t = term.trim().toLowerCase();
  const forms = [t, ...(t.endsWith('s') ? [t.slice(0, -1)] : []), ...(t.endsWith('es') ? [t.slice(0, -2)] : [])]
    .filter((f) => f.length >= 3);
  return forms.some((f) => new RegExp(`\\b${escapeRegExp(f)}(e?s)?\\b`, 'i').test(name));
}

const round = (v) => Math.round(v);

// The bounds a day is held to, from the request's targets.
function boundsOf(t) {
  return {
    proteinMin: Math.max(round(t.proteinAimLowG * 0.9), t.proteinLowG),
    proteinMax: round(t.proteinAimHighG * 1.15),
    fatMin: round(t.fatLowG * 0.9),
    fatMax: round(t.fatHighG * 1.2),
  };
}

// The cooked meal [m] is, or is eaten from (MealPlan.cookedOf).
function cookedOf(plan, m) {
  if (m.leftover == null) return m;
  const day = plan.days.find((d) => d.day === m.leftover);
  return day?.meals.find((c) => c.leftover == null && sameName(c.name) === sameName(m.name)) ?? null;
}

const ZERO = { kcal: 0, proteinG: 0, carbG: 0, fatG: 0, fibreG: 0 };
// A serving of each of [day]'s meals.
function totalOf(plan, day) {
  return day.meals.reduce((sum, m) => {
    const per = cookedOf(plan, m)?.per ?? ZERO;
    return Object.fromEntries(Object.keys(ZERO).map((k) => [k, sum[k] + per[k]]));
  }, { ...ZERO });
}
const fromMacros = (p) => 4 * p.proteinG + 4 * p.carbG + 9 * p.fatG + 2 * p.fibreG;

// The names each place holds, as sameName reads them (KitchenContext.held):
// place to Set, or null when the request could not say.
function heldOf(kitchen) {
  if (kitchen?.items == null) return null;
  const held = new Map();
  for (const i of kitchen.items) {
    if (!held.has(i.place)) held.set(i.place, new Set());
    held.get(i.place).add(sameName(i.name));
  }
  return held;
}

// [held] after [a], accepted earlier in the same reply (KitchenContext.after).
function heldAfter(held, a) {
  if (a?.type === 'kitchen_set') {
    const next = new Map(held || []);
    next.set(a.place, new Set(a.items.map((i) => sameName(i.name))));
    return next;
  }
  if (a?.type === 'kitchen_add') {
    const next = new Map([...(held || new Map())].map(([p, names]) => [p, new Set(names)]));
    for (const i of a.items) {
      if (!next.has(i.place)) next.set(i.place, new Set());
      next.get(i.place).add(sameName(i.name));
    }
    return next;
  }
  return held;
}

const heldNames = (held) => (held == null ? null : new Set([...held.values()].flatMap((names) => [...names])));
const bought = (i) => i.unit !== 'tsp' && i.unit !== 'tbsp' && !FREE.includes(sameName(i.name));
const some = (names) => names.slice(0, 6).join(', ') + (names.length > 6 ? ` and ${names.length - 6} more` : '');
const money = (v) => v.toFixed(2);
// The plan's prices added up (MealPlan.estimatedCost), or null with none.
const costOf = (plan) => (plan.prices?.length ? plan.prices.reduce((sum, p) => sum + p.price, 0) : null);

// plan_check.dart's mealPlanRefusal: [code, hint] or null. [today] a UTC
// midnight; [targets] the request's, when it sent them; [held] the names the
// kitchen holds (a Set), or null; [buying] and [budget] the person's.
function planRefusal(plan, today, { targets, avoidAnswered, held = null, buying, budget }) {
  const monday = addDays(today, -weekdayIndex(today));
  const start = dayOf(plan.weekStart);
  if (start.getTime() !== monday.getTime() && start.getTime() !== addDays(monday, 7).getTime()) {
    return ['week_start', `weekStart is ${keyOf(monday)} or ${keyOf(addDays(monday, 7))}`];
  }
  const seen = new Set();
  for (const d of plan.days) {
    const day = dayOf(d.day);
    const offset = daysBetween(start, day);
    if (offset < 0 || offset > 6) return ['day', `${d.day} is not in the week of ${plan.weekStart}`];
    if (day < today) return ['past', `${d.day} has passed`];
    if (seen.has(d.day)) return ['same_day', `${d.day} is given twice`];
    seen.add(d.day);
  }

  const cooked = new Map();
  for (const d of plan.days) for (const m of d.meals) if (m.leftover == null) cooked.set(`${d.day} ${sameName(m.name)}`, m);
  const eaten = new Map([...cooked.keys()].map((k) => [k, 1]));
  for (const d of plan.days) {
    for (const m of d.meals) {
      if (m.leftover == null) continue;
      const key = `${m.leftover} ${sameName(m.name)}`;
      if (dayOf(m.leftover) > dayOf(d.day) || !cooked.has(key)) {
        return ['leftover', `${m.name} on ${d.day} is eaten from ${m.leftover}, which cooks no meal of that name`];
      }
      eaten.set(key, eaten.get(key) + 1);
      if (eaten.get(key) > cooked.get(key).servings) {
        return ['leftover', `${m.name} from ${m.leftover} makes ${cooked.get(key).servings} servings and is eaten ${eaten.get(key)} times`];
      }
    }
  }

  for (const d of plan.days) {
    for (const m of d.meals) {
      if (m.per == null) continue;
      const diff = Math.abs(m.per.kcal - fromMacros(m.per));
      if (!(diff <= 30 || diff <= 0.25 * fromMacros(m.per))) {
        return ['energy', `${m.name}: the macros add up to ${round(fromMacros(m.per))} kcal a serving, not ${round(m.per.kcal)}`];
      }
    }
  }

  const avoid = plan.avoid || [];
  if (avoidAnswered && avoid.length === 0) {
    return ['avoid_list', 'their intake names foods they avoid: give them as avoid terms'];
  }
  for (const d of plan.days) {
    for (const m of d.meals) {
      for (const name of [m.name, ...(m.ingredients || []).map((i) => i.name)]) {
        for (const term of avoid) {
          if (holdsTerm(name, term)) return ['avoid', `${name.trim().replace(/\s+/g, ' ')} on ${d.day} holds "${term.trim()}"`];
        }
      }
    }
  }

  const b = targets ? boundsOf(targets) : null;
  for (const d of plan.days) {
    if (d.offTarget != null) continue;
    if (targets?.meals != null && d.meals.length !== targets.meals) {
      return ['meals', `${d.day} has ${d.meals.length} meals and they eat ${targets.meals} a day; give offTarget when that is meant`];
    }
    const total = totalOf(plan, d);
    const target = d.kcal ?? plan.kcal;
    if (Math.abs(total.kcal - target) > target * 0.1) {
      return ['kcal', `${d.day} comes to ${round(total.kcal)} kcal against ${target} (within ${round(target * 0.1)})`];
    }
    if (b == null) continue;
    if (total.proteinG < b.proteinMin || total.proteinG > b.proteinMax) {
      return ['protein', `${d.day} has ${round(total.proteinG)} g of protein; it needs ${b.proteinMin} to ${b.proteinMax}`];
    }
    if (total.fatG < b.fatMin || total.fatG > b.fatMax) {
      return ['fat', `${d.day} has ${round(total.fatG)} g of fat; it needs ${b.fatMin} to ${b.fatMax}`];
    }
  }

  // What the meals use, each name once as the plan first gives it.
  const used = new Map();
  const buys = new Map();
  for (const d of plan.days) {
    for (const m of d.meals) {
      for (const i of m.ingredients || []) {
        const key = sameName(i.name);
        const name = i.name.trim().replace(/\s+/g, ' ');
        if (!used.has(key)) used.set(key, name);
        if (bought(i) && !buys.has(key)) buys.set(key, name);
      }
    }
  }

  if (buying === 'kitchen' && held != null) {
    const missing = [...buys].filter(([key]) => !held.has(key)).map(([, name]) => name);
    if (missing.length) {
      return ['kitchen_only', `they cook only from their kitchen, and it holds no ${some(missing)}: use the kitchen ` +
        'list\'s names as they are, spoonfuls aside, and plan fewer days when it cannot fill the week'];
    }
  }

  const priced = new Set();
  for (const p of plan.prices || []) {
    const key = sameName(p.name);
    const name = p.name.trim().replace(/\s+/g, ' ');
    if (!used.has(key)) return ['prices', `${name} is no ingredient of the plan`];
    if (priced.has(key)) return ['prices', `${name} is priced twice`];
    priced.add(key);
  }
  if (budget != null) {
    const unpriced = [...buys].filter(([key]) => !held?.has(key) && !priced.has(key)).map(([, name]) => name);
    if (unpriced.length) {
      return ['prices', `they set a budget: price everything they will buy; ${some(unpriced)} ${unpriced.length === 1 ? 'has' : 'have'} no price`];
    }
    const cost = costOf(plan) ?? 0;
    if (cost > budget * 1.1) {
      return ['over_budget', `the prices come to ${money(cost)} against their budget of ${money(budget)} (up to ` +
        `${money(budget * 1.1)}): cheaper ingredients, fewer of them, or more from the kitchen`];
    }
  }
  return null;
}

// Why [a] cannot apply whatever the stored kitchen: [code, hint] or null.
// [context].kitchen is the request's, [context].intake its intake.
function kitchenRefusal(a, today, context = {}) {
  const items = context.kitchen?.items;
  switch (a.type) {
    case 'kitchen_set': {
      const names = a.items.map((i) => sameName(i.name));
      if (new Set(names).size !== names.length) return ['same_name', 'each name once'];
      return null;
    }
    case 'kitchen_add': {
      const names = a.items.map((i) => `${i.place} ${sameName(i.name)}`);
      if (new Set(names).size !== names.length) return ['same_name', 'each name once in a place'];
      return null;
    }
    case 'kitchen_use': {
      for (const u of a.items) {
        const item = (items || []).find((i) => i.id === u.item);
        if (item == null) return ['no_item', `${u.item} is not in their kitchen list`];
        if (u.amount != null && item.amount == null) {
          return ['no_amount', `${item.name} has no amount: give all: true when it is used up, else leave it`];
        }
      }
      return null;
    }
    case 'set_meal_plan':
      return planRefusal(a, today, {
        targets: context.kitchen?.targets,
        avoidAnswered: avoidSays(context.intake),
        held: heldNames(context.held !== undefined ? context.held : heldOf(context.kitchen)),
        buying: context.kitchen?.buying,
        budget: context.kitchen?.budget,
      });
    default:
      return null;
  }
}

const amountWords = (amount, unit) => `${Math.round(amount * 100) / 100}${unit === 'item' ? '' : ` ${unit}`}`;

// What is left of the request's items in one turn, as accepted kitchen_use
// calls take from them: id to the amount left, or null for "some", or
// undefined once used up.
class KitchenState {
  constructor(kitchen) {
    this.items = new Map((kitchen?.items || []).map((i) => [i.id, i]));
    this.left = new Map((kitchen?.items || []).map((i) => [i.id, i.amount ?? null]));
    this.targets = kitchen?.targets;
    this.budget = kitchen?.budget;
    this.currency = kitchen?.currency;
  }

  // {why?, words?} for an action that passed the stateless checks.
  apply(a) {
    switch (a.type) {
      case 'kitchen_set':
        return { words: `The ${a.place} holds ${a.items.length} item${a.items.length === 1 ? '' : 's'} now.` };
      case 'kitchen_add':
        return { words: `Added ${a.items.length}.` };
      case 'kitchen_use': {
        if (a.items.some((u) => this.left.get(u.item) === undefined)) {
          return { why: 'no_item', hint: 'used up earlier in this turn' };
        }
        const words = a.items.map((u) => {
          const item = this.items.get(u.item);
          const had = this.left.get(u.item);
          const rest = u.all ? 0 : had == null ? null : had - u.amount;
          if (rest != null && rest <= 0.0001) {
            this.left.set(u.item, undefined);
            return `${item.name} used up`;
          }
          this.left.set(u.item, rest);
          return rest == null ? `${item.name} kept, amount unknown` : `${item.name} ${amountWords(rest, item.unit)} left`;
        });
        return { words: `Left: ${words.join('; ')}.` };
      }
      case 'set_meal_plan':
        return { words: planWords(a, this.targets, this.budget, this.currency) };
      default:
        return {};
    }
  }
}

// An accepted plan's days, a serving of each meal, against their targets,
// and its prices added up against the budget.
function planWords(plan, targets, budget, currency) {
  const b = targets ? boundsOf(targets) : null;
  const days = plan.days.map((d) => {
    const t = totalOf(plan, d);
    const target = d.kcal ?? plan.kcal;
    return `${dated(d.day)} ${round(t.kcal)} kcal (target ${target}), protein ${round(t.proteinG)} g` +
      `${b ? ` (${b.proteinMin} to ${b.proteinMax})` : ''}, fat ${round(t.fatG)} g, carbohydrate ${round(t.carbG)} g, ` +
      `fibre ${round(t.fibreG)} g${d.offTarget != null ? `, off target: ${d.offTarget.trim()}` : ''}`;
  });
  const cost = costOf(plan);
  const costWords = cost == null ? '' : ` Estimated shopping: ${money(cost)} ${currency || ''}`.trimEnd() +
    `${budget != null ? ` against their budget of ${money(budget)}` : ''} (an estimate: say so).`;
  return `A serving of each meal a day: ${days.join('; ')}.${costWords}`;
}

// ------------------------------------------------------------- the brief

const amountOf = (i) => (i.amount != null ? amountWords(i.amount, i.unit) : 'some');

// One line an item: its handle, name, amount, opened and use-by.
const itemWords = (i) => `${i.id} ${i.name}: ${amountOf(i)}${i.opened ? ', opened' : ''}${i.useBy ? `, use by ${i.useBy}` : ''}`;

// The kitchen by place, for look_up and the kitchen guide.
function kitchenItemsWords(kitchen) {
  if (kitchen?.items == null) return null;
  if (kitchen.items.length === 0) return 'Their kitchen: nothing recorded yet.';
  return [
    'Their kitchen, by place (kitchen_use takes these ids)',
    ...PLACES.map((p) => {
      const here = kitchen.items.filter((i) => i.place === p);
      return here.length ? `${p}: ${here.map(itemWords).join('; ')}` : null;
    }).filter(Boolean),
  ].join('\n');
}

const perWords = (p) => (p ? `${round(p.kcal)} kcal, ${round(p.proteinG)} g protein a serving` : '');
const ingredientWords = (i) => `${amountWords(i.amount, i.unit === 'item' ? 'item' : i.unit)} ${i.name}`;

// The stored plans day by day, for look_up and the kitchen guide.
function plansWords(kitchen) {
  if (kitchen?.plans == null) return null;
  if (kitchen.plans.length === 0) return 'Their meal plans: none for this week or next.';
  return kitchen.plans.map((plan) => [
    `Meal plan for the week of ${plan.weekStart}, ${plan.kcal} kcal a day${plan.avoid?.length ? `, avoiding ${plan.avoid.join(', ')}` : ''}` +
      `${plan.prices?.length ? `, estimated shopping ${money(costOf(plan))}${plan.currency ? ` ${plan.currency}` : ''} (${plan.prices.map((p) => `${p.name} ${money(p.price)}`).join(', ')})` : ''}`,
    ...plan.days.map((d) => `${dated(d.day)}${d.kcal ? ` (${d.kcal} kcal)` : ''}${d.offTarget ? ` (off target: ${d.offTarget})` : ''}: ${
      d.meals.map((m) => `${m.slot}${m.time ? ` ${m.time}` : ''} ${m.name}${m.leftover ? ` (from ${m.leftover})` : ''}` +
        `${m.servings ? `, makes ${m.servings}` : ''}${m.per ? `, ${perWords(m.per)}` : ''}` +
        `${m.ingredients?.length ? ` [${m.ingredients.map(ingredientWords).join(', ')}]` : ''}`).join(' | ')}`),
  ].join('\n')).join('\n\n');
}

// One or two short lines for where things stand.
function kitchenBrief(kitchen, today) {
  if (kitchen == null) return null;
  const lines = [];
  if (kitchen.items != null) {
    const count = (p) => kitchen.items.filter((i) => i.place === p).length;
    const soon = kitchen.items.filter((i) => i.useBy && daysBetween(dayOf(today), dayOf(i.useBy)) <= 3)
      .sort((x, y) => (x.useBy < y.useBy ? -1 : 1)).slice(0, 6);
    lines.push(kitchen.items.length
      ? `Kitchen: ${PLACES.map((p) => `${count(p)} in the ${p}`).join(', ')}${soon.length ? `; use by soon: ${soon.map((i) => `${i.name} ${i.useBy}`).join(', ')}` : ''}.`
      : 'Kitchen: nothing recorded yet.');
  } else {
    lines.push('Their kitchen could not be read for this turn.');
  }
  const buyingWords = {
    kitchen: 'only what their kitchen holds (spoonfuls aside)',
    few: 'a few things, about 3 to 8',
    free: 'whatever the plan needs',
  };
  if (kitchen.currency != null) {
    lines.push(`Shopping: they buy ${buyingWords[kitchen.buying] || 'as they have not said'}; ` +
      `${kitchen.budget != null ? `weekly food budget ${money(kitchen.budget)} ${kitchen.currency}` : 'no budget set'}; ` +
      `prices in ${kitchen.currency}.`);
  }
  if (kitchen.plans != null) {
    const monday = keyOf(addDays(dayOf(today), -weekdayIndex(dayOf(today))));
    const next = keyOf(addDays(dayOf(monday), 7));
    const has = (w) => kitchen.plans.some((p) => p.weekStart === w);
    lines.push(`Meal plan: this week ${has(monday) ? 'planned' : 'none'}, next week ${has(next) ? 'planned' : 'none'} (set_meal_plan takes ${monday} or ${next}).`);
  }
  return lines.join('\n');
}

module.exports = {
  BUYING, INGREDIENT_UNITS, KITCHEN_TYPES, KITCHEN_UNITS, KitchenState, PER_MAX, PLACES, SLOTS,
  avoidSays, heldAfter, heldOf, holdsTerm, kitchenBrief, kitchenItemsWords, kitchenReads, kitchenRefusal, plansWords, totalOf,
};
