'use strict';

// The kitchen and the week's meals (docs/fitness/coach-kitchen.md): the
// stateless checks of kitchen_set, kitchen_add, kitchen_use, set_meal_plan
// and cooked, the same as lib/train/kitchen/ (plan_check.dart is the plan's),
// pinned for both by coach_talk_fixture.json; and the words an accepted call
// is answered with, so the coach quotes figures and never adds them up. In a
// household turn (train8) the request's `household` carries the shared
// kitchen and plans in place of kitchen.items and kitchen.plans; kitchenView
// reads either as one.

const { childRefusal, milkWord } = require('./children.js');

const PLACES = ['fridge', 'freezer', 'cupboard'];
const KITCHEN_UNITS = ['g', 'ml', 'item'];
const SLOTS = ['breakfast', 'lunch', 'dinner', 'snack'];
const INGREDIENT_UNITS = ['g', 'ml', 'item', 'tsp', 'tbsp'];
const KITCHEN_TYPES = ['kitchen_set', 'kitchen_add', 'kitchen_use', 'set_meal_plan', 'cooked'];
const WHO = ['you', 'partner'];
const COOKS = ['you', 'partner', 'both'];

const MAX_AMOUNT = 100000;
const MAX_INGREDIENT = 5000;
const PER_MAX = { kcal: 2500, proteinG: 300, carbG: 500, fatG: 300, fibreG: 100 };
const PLAN = {
  minKcal: 1200, maxKcal: 6000, why: 400, offTarget: 200, maxAvoid: 20, avoidMin: 2, avoidMax: 40, maxDays: 7,
  maxMeals: 8, maxServings: 24, maxPortion: 12, maxMinutes: 240, maxIngredients: 15, minSteps: 3, maxSteps: 6, step: 200,
  maxPrices: 60, maxPrice: 500,
};
const BUYING = ['kitchen', 'few', 'free'];
// Names never bought (plan_check.dart's freeIngredients).
const FREE = ['water', 'tap water'];
// i<n> in a kitchen of one, k<n> in a household's.
const ITEM_ID = /^[ik]\d{1,5}$/;
const SLOT_ID = /^s\d{1,4}$/;
const MAX_COOKED_USES = 15;
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;
const NAME_CONTROL = /[\u0000-\u001F\u007F]/;
const TEXT_CONTROL = /[\u0000-\u001F\u007F\u0080-\u009F]/;
const DAY_MS = 86400000;
// A child's handle in the request (train9), and how much of a recipe's
// serving they eat: a quarter to 4, in quarters.
const CHILD_REF = /^c[1-4]$/;
const CHILD_MAX = 4;
// The meals a child eats from the plan on a day held to its targets, snacks
// apart (NHS: 3 meals a day from about 10 months).
const CHILD_MEALS = 3;
// A child's snacks a day as the parent set them (0 to 2); a request from an
// app without the setting sends none, and then snacks go unchecked.
const CHILD_SNACKS_MAX = 2;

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

// A household plan's servings for one person: 0 (they do not eat it) to 12,
// in quarters.
const servingsReads = (v) => typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= PLAN.maxPortion &&
  Math.abs(v * 4 - Math.round(v * 4)) < 1e-9;
const figureReads = (v, max) => v === undefined || (typeof v === 'number' && Number.isFinite(v) && v >= 0 && v <= max);

// A portion's kcal and proteinG, as the request shows them, may come back
// with it; the code works them out from servings, so they are only bounded.
function portionsReads(p) {
  if (!isObject(p) || !onlyKeys(p, WHO) || Object.keys(p).length === 0) return false;
  return Object.values(p).every((x) => isObject(x) && onlyKeys(x, ['servings', 'kcal', 'proteinG']) && servingsReads(x.servings) &&
    figureReads(x.kcal, 30000) && figureReads(x.proteinG, 3600));
}

// A meal's children (train9): each child's handle to their servings of the
// recipe, a quarter to 4 in quarters.
function childrenReads(c) {
  if (!isObject(c) || Object.keys(c).length === 0 || !Object.keys(c).every((k) => CHILD_REF.test(k))) return false;
  return Object.values(c).every((v) => servingsReads(v) && v > 0 && v <= CHILD_MAX);
}

// A meal only the children eat takes children and no portions.
const childPartsRead = (m) => (m.children === undefined || childrenReads(m.children)) &&
  (m.childOnly === undefined || (m.childOnly === true && m.children !== undefined && m.portions === undefined));

function mealReads(m) {
  if (!isObject(m) || !SLOTS.includes(m.slot) || kitchenName(m.name) == null) return false;
  if (m.time != null && (typeof m.time !== 'string' || !TIME.test(m.time))) return false;
  if (m.portions !== undefined && !portionsReads(m.portions)) return false;
  if (!childPartsRead(m)) return false;
  if (m.leftover != null) return dayOf(m.leftover) != null && onlyKeys(m, ['slot', 'time', 'name', 'leftover', 'portions', 'children', 'childOnly']);
  if (m.cook !== undefined && !COOKS.includes(m.cook)) return false;
  if (!onlyKeys(m, ['slot', 'time', 'name', 'servings', 'per', 'minutes', 'ingredients', 'steps', 'portions', 'cook', 'children', 'childOnly'])) return false;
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
  if (a.partnerKcal !== undefined && !kcalReads(a.partnerKcal)) return false;
  if (a.prices != null && !(Array.isArray(a.prices) && a.prices.length >= 1 && a.prices.length <= PLAN.maxPrices &&
    a.prices.every(priceReads))) return false;
  if (a.why != null && textIn(a.why, PLAN.why) == null) return false;
  if (a.avoid != null && !(Array.isArray(a.avoid) && a.avoid.length >= 1 && a.avoid.length <= PLAN.maxAvoid &&
    a.avoid.every((t) => textIn(t, PLAN.avoidMax, PLAN.avoidMin) != null))) return false;
  return Array.isArray(a.days) && a.days.length >= 1 && a.days.length <= PLAN.maxDays && a.days.every(dayReads);
}

// The first part of a set_meal_plan that is out of its bounds, in words, so
// a refused plan is fixed in one more call; null when none is found here.
function planShapeHint(a) {
  if (!isObject(a)) return null;
  const extra = Object.keys(a).filter((k) => !['type', 'weekStart', 'kcal', 'partnerKcal', 'why', 'avoid', 'days', 'prices'].includes(k));
  if (extra.length) return `no field ${extra.join(', ')}`;
  if (dayOf(a.weekStart) == null) return 'weekStart is a yyyy-MM-dd Monday';
  if (!kcalReads(a.kcal)) return `kcal is a whole number from ${PLAN.minKcal} to ${PLAN.maxKcal}`;
  if (a.partnerKcal !== undefined && !kcalReads(a.partnerKcal)) return `partnerKcal is a whole number from ${PLAN.minKcal} to ${PLAN.maxKcal}`;
  if (a.why != null && textIn(a.why, PLAN.why) == null) return `why is one line of up to ${PLAN.why} characters`;
  if (a.avoid != null && !(Array.isArray(a.avoid) && a.avoid.length >= 1 && a.avoid.length <= PLAN.maxAvoid &&
    a.avoid.every((t) => textIn(t, PLAN.avoidMax, PLAN.avoidMin) != null))) {
    return `avoid is 1 to ${PLAN.maxAvoid} terms of ${PLAN.avoidMin} to ${PLAN.avoidMax} characters`;
  }
  if (!Array.isArray(a.days) || a.days.length < 1 || a.days.length > PLAN.maxDays) return `days is 1 to ${PLAN.maxDays} days`;
  for (const d of a.days) {
    const day = isObject(d) && typeof d.day === 'string' ? d.day : 'a day';
    if (!isObject(d) || !Array.isArray(d.meals) || d.meals.length < 1 || d.meals.length > PLAN.maxMeals) return `${day}: 1 to ${PLAN.maxMeals} meals`;
    for (const m of d.meals) {
      if (mealReads(m)) continue;
      const name = isObject(m) && typeof m.name === 'string' ? m.name : 'a meal';
      if (isObject(m) && m.portions !== undefined && !portionsReads(m.portions)) {
        return `${name} on ${day}: portions is {you: {servings}, partner: {servings}}, each 0 to ${PLAN.maxPortion} in quarters (0.25, 0.5, 0.75, 1, 1.25...)`;
      }
      if (isObject(m) && m.children !== undefined && !childrenReads(m.children)) {
        return `${name} on ${day}: children is {c1: servings}, each a quarter to ${CHILD_MAX} in quarters, for the children the request names`;
      }
      if (isObject(m) && m.childOnly !== undefined && !childPartsRead(m)) return `${name} on ${day}: childOnly: true goes with children and no portions`;
      if (isObject(m) && m.leftover != null && m.cook !== undefined) return `${name} on ${day}: a leftover takes no cook`;
      if (isObject(m) && m.cook !== undefined && !COOKS.includes(m.cook)) return `${name} on ${day}: cook is you, partner or both`;
      const odd = isObject(m) && Array.isArray(m.ingredients) ? m.ingredients.find((i) => !ingredientReads(i)) : null;
      if (odd != null) {
        const stray = isObject(odd) ? Object.keys(odd).filter((k) => !['name', 'amount', 'unit'].includes(k)) : [];
        if (stray.length) return `${name} on ${day}: ingredient ${odd.name} has ${stray.join(', ')}, which an ingredient has not: only name, amount and unit`;
        if (isObject(odd) && typeof odd.amount === 'number' && odd.amount > MAX_INGREDIENT) {
          return `${name} on ${day}: ${odd.name} is ${odd.amount} ${odd.unit}, over ${MAX_INGREDIENT}: give it as items (cartons, packs) or make fewer servings`;
        }
        return `${name} on ${day}: ingredient ${isObject(odd) && typeof odd.name === 'string' ? odd.name : 'one'} is {name, amount above 0 to ` +
          `${MAX_INGREDIENT}, unit g, ml, item, tsp or tbsp} and nothing else`;
      }
      if (isObject(m) && m.per !== undefined && figuresRead(m.per) == null) {
        return `${name} on ${day}: per is all five of kcal, proteinG, carbG, fatG and fibreG, each within its bound`;
      }
      return `${name} on ${day}: a cooked meal has slot, name, whole servings 1 to ${PLAN.maxServings}, per, minutes, ` +
        `1 to ${PLAN.maxIngredients} ingredients and ${PLAN.minSteps} to ${PLAN.maxSteps} steps; a leftover has slot, time, name and leftover only`;
    }
    if (!dayReads(d)) return `${day}: day is a date, kcal ${PLAN.minKcal} to ${PLAN.maxKcal}, offTarget one line of up to ${PLAN.offTarget}`;
  }
  return null;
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
      return onlyKeys(a, ['type', 'weekStart', 'kcal', 'partnerKcal', 'why', 'avoid', 'days', 'prices']) && planReads(a);
    case 'cooked':
      return onlyKeys(a, ['type', 'slot', 'uses', 'why']) && typeof a.slot === 'string' && SLOT_ID.test(a.slot) &&
        (a.uses === undefined || (Array.isArray(a.uses) && a.uses.length <= MAX_COOKED_USES && a.uses.every(useReads) &&
          new Set(a.uses.map((u) => u.item)).size === a.uses.length)) &&
        (a.why == null || textIn(a.why, 200) != null);
    default:
      return false;
  }
}

// Whether [a] holds a household's: cooked, or a plan with a household's fields.
function usesHousehold(a) {
  if (a.type === 'cooked') return true;
  if (a.type !== 'set_meal_plan') return false;
  return a.partnerKcal !== undefined || (Array.isArray(a.days) && a.days.some((d) => Array.isArray(d?.meals) &&
    d.meals.some((m) => isObject(m) && (m.portions !== undefined || m.cook !== undefined))));
}

// Whether [a] gives a child servings or a meal only children eat (train9).
const usesChildren = (a) => isObject(a) && a.type === 'set_meal_plan' && Array.isArray(a.days) &&
  a.days.some((d) => Array.isArray(d?.meals) && d.meals.some((m) => isObject(m) && (m.children !== undefined || m.childOnly !== undefined)));

// Whether the intake says they cut out dairy for their baby (body.dairyFree).
function dairyFreeSays(intake) {
  const found = (intake?.answers || []).find((x) => x.id === 'body.dairyFree');
  return found != null && !found.skipped && found.a === 'Yes';
}

// Whether a diet.avoid answer says anything: guides.js's `said`.
const saysSomething = (answer) => !/^(|no|none|nothing|n\/a)[.!]?$/i.test(typeof answer === 'string' ? answer.trim() : '');
function avoidSays(intake) {
  const found = (intake?.answers || []).find((x) => x.id === 'diet.avoid');
  return saysSomething(found && !found.skipped ? found.a : '');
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
// A serving of each of [day]'s meals the person eats: not one only the
// children eat.
function totalOf(plan, day) {
  return day.meals.filter((m) => m.childOnly !== true).reduce((sum, m) => {
    const per = cookedOf(plan, m)?.per ?? ZERO;
    return Object.fromEntries(Object.keys(ZERO).map((k) => [k, sum[k] + per[k]]));
  }, { ...ZERO });
}
const fromMacros = (p) => 4 * p.proteinG + 4 * p.carbG + 9 * p.fatG + 2 * p.fibreG;

// One person's servings of [m] in a household plan.
const servingsOf = (m, who) => m.portions?.[who]?.servings ?? 0;
// The children's servings of [m].
const childServings = (m) => Object.values(m.children || {}).reduce((s, v) => s + v, 0);

// [who]'s day in a household plan: their servings of each meal.
function personTotalOf(plan, day, who) {
  return day.meals.reduce((sum, m) => {
    const per = cookedOf(plan, m)?.per ?? ZERO;
    const n = servingsOf(m, who);
    return Object.fromEntries(Object.keys(ZERO).map((k) => [k, sum[k] + n * per[k]]));
  }, { ...ZERO });
}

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
// midnight; [targets] the request's, when it sent them; [household] the
// request's, in a household turn, when each person's day is held to their
// own servings and targets; [held] the names the kitchen holds (a Set), or
// null; [buying] and [budget] the person's.
function planRefusal(plan, today, { targets, avoidAnswered, household, held = null, buying, budget, dependents, milkFree }) {
  const shared = household != null;
  if (!shared && usesHousehold(plan)) {
    return ['no_household', 'they share no kitchen: give no portions, cook or partnerKcal'];
  }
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
  if (shared) {
    for (const d of plan.days) {
      if (d.kcal != null) {
        return ['day_kcal', `${d.day}: a shared plan's days take no kcal of their own; give kcal and partnerKcal, and offTarget for a day off them`];
      }
      for (const m of d.meals) {
        if (m.portions == null && m.childOnly !== true) return ['portions', `${m.name} on ${d.day} needs portions: servings for you, the partner or both`];
      }
    }
  }

  const cooked = new Map();
  for (const d of plan.days) for (const m of d.meals) if (m.leftover == null) cooked.set(`${d.day} ${sameName(m.name)}`, m);
  const servings = (m) => (shared ? servingsOf(m, 'you') + servingsOf(m, 'partner') : m.childOnly === true ? 0 : 1) + childServings(m);
  const eaten = new Map([...cooked.entries()].map(([k, m]) => [k, servings(m)]));
  for (const d of plan.days) {
    for (const m of d.meals) {
      if (m.leftover == null) continue;
      const key = `${m.leftover} ${sameName(m.name)}`;
      if (dayOf(m.leftover) > dayOf(d.day) || !cooked.has(key)) {
        return ['leftover', `${m.name} on ${d.day} is eaten from ${m.leftover}, which cooks no meal of that name`];
      }
      eaten.set(key, eaten.get(key) + servings(m));
      if (eaten.get(key) > cooked.get(key).servings + 1e-9) {
        return ['leftover', shared
          ? `${m.name} from ${m.leftover} makes ${cooked.get(key).servings} servings and ${eaten.get(key)} are eaten`
          : `${m.name} from ${m.leftover} makes ${cooked.get(key).servings} servings and is eaten ${eaten.get(key)} times`];
      }
    }
  }
  for (const [key, m] of cooked) {
    if (eaten.get(key) > m.servings + 1e-9) {
      return ['leftover', `${m.name} makes ${m.servings} servings and ${eaten.get(key)} are eaten`];
    }
  }

  const energy = [];
  for (const d of plan.days) {
    for (const m of d.meals) {
      if (m.per == null) continue;
      const diff = Math.abs(m.per.kcal - fromMacros(m.per));
      if (!(diff <= 30 || diff <= 0.25 * fromMacros(m.per))) {
        energy.push(['energy', `${m.name}: the macros add up to ${round(fromMacros(m.per))} kcal a serving, not ${round(m.per.kcal)}`]);
      }
    }
  }
  if (energy.length) return allOf(energy);

  const avoid = plan.avoid || [];
  if (avoidAnswered && avoid.length === 0) {
    return ['avoid_list', shared
      ? 'one of them names foods they avoid: give what either avoids as avoid terms'
      : 'their intake names foods they avoid: give them as avoid terms'];
  }
  const avoided = [];
  for (const d of plan.days) {
    for (const m of d.meals) {
      for (const name of [m.name, ...(m.ingredients || []).map((i) => i.name)]) {
        const term = avoid.find((t) => holdsTerm(name, t));
        if (term == null) continue;
        const clean = name.trim().replace(/\s+/g, ' ');
        // A plant milk or dairy-free name, which the milk-free checks pass,
        // caught by a "milk" or "dairy" term.
        const plant = milkWord(term) != null && milkWord(name) == null && (dependents?.length || milkFree?.you || milkFree?.partner);
        avoided.push(['avoid', `${clean} on ${d.day} holds "${term.trim()}"${plant ? `: the milk-free checks already hold every milk word, and pass plant milks and dairy-free names, so give dairy as the one avoid term "cow's milk"` : ''}`]);
      }
    }
  }
  if (avoided.length) return allOf(avoided);

  const child = childPlanRefusal(plan, { shared, dependents, milkFree });
  if (child) return child;

  const missed = [];
  if (shared) {
    const people = [
      ['you', '', targets, plan.kcal],
      ['partner', 'partner_', household.partner?.targets, plan.partnerKcal],
    ];
    for (const d of plan.days) {
      if (d.offTarget != null) continue;
      for (const [who, code, t, kcal] of people) {
        const theirs = d.meals.filter((m) => servingsOf(m, who) > 0).length;
        if (t?.meals != null && theirs !== t.meals) {
          missed.push([`${code}meals`, `${d.day} gives ${who === 'you' ? 'them' : 'the partner'} ${theirs} meals and they eat ${t.meals} a day; give offTarget when that is meant`]);
        }
        const total = personTotalOf(plan, d, who);
        if (kcal != null && Math.abs(total.kcal - kcal) > kcal * 0.1) {
          missed.push([`${code}kcal`, `${d.day} comes to ${round(total.kcal)} kcal for ${who === 'you' ? 'them' : 'the partner'} against ${kcal} (within ${round(kcal * 0.1)})`]);
        }
        if (t == null) continue;
        const b = boundsOf(t);
        if (total.proteinG < b.proteinMin || total.proteinG > b.proteinMax) {
          missed.push([`${code}protein`, `${d.day} gives ${who === 'you' ? 'them' : 'the partner'} ${round(total.proteinG)} g of protein; it needs ${b.proteinMin} to ${b.proteinMax}`]);
        }
        if (total.fatG < b.fatMin || total.fatG > b.fatMax) {
          missed.push([`${code}fat`, `${d.day} gives ${who === 'you' ? 'them' : 'the partner'} ${round(total.fatG)} g of fat; it needs ${b.fatMin} to ${b.fatMax}`]);
        }
      }
    }
  }

  const b = targets ? boundsOf(targets) : null;
  for (const d of shared ? [] : plan.days) {
    if (d.offTarget != null) continue;
    const theirs = d.meals.filter((m) => m.childOnly !== true).length;
    if (targets?.meals != null && theirs !== targets.meals) {
      missed.push(['meals', `${d.day} has ${theirs} meals for them and they eat ${targets.meals} a day; give offTarget when that is meant`]);
    }
    const total = totalOf(plan, d);
    const target = d.kcal ?? plan.kcal;
    if (Math.abs(total.kcal - target) > target * 0.1) {
      missed.push(['kcal', `${d.day} comes to ${round(total.kcal)} kcal against ${target} (within ${round(target * 0.1)})`]);
    }
    if (b == null) continue;
    if (total.proteinG < b.proteinMin || total.proteinG > b.proteinMax) {
      missed.push(['protein', `${d.day} has ${round(total.proteinG)} g of protein; it needs ${b.proteinMin} to ${b.proteinMax}`]);
    }
    if (total.fatG < b.fatMin || total.fatG > b.fatMax) {
      missed.push(['fat', `${d.day} has ${round(total.fatG)} g of fat; it needs ${b.fatMin} to ${b.fatMax}`]);
    }
  }
  if (missed.length) return allOf(missed);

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

// One refusal for every failure of a check found across the plan: the
// first's code (the device's, which stops at the first) and each hint,
// the same name and day once, so one more call fixes them all.
const ALL_HINTS = 10;
function allOf(found) {
  const hints = [...new Set(found.map(([, hint]) => hint))];
  const more = hints.length > ALL_HINTS ? `; and ${hints.length - ALL_HINTS} more like these` : '';
  return [found[0][0], hints.length === 1 ? hints[0] : `${hints.length} to fix: ${hints.slice(0, ALL_HINTS).join(' | ')}${more}`];
}

// The children's and the milk-free parents' checks, after the avoid terms:
// [code, hint] or null. A leftover is checked by its source's ingredients.
function childPlanRefusal(plan, { shared, dependents, milkFree }) {
  const kids = new Map((dependents || []).map((c) => [c.ref, c]));
  const found = [];
  for (const d of plan.days) {
    for (const m of d.meals) {
      for (const ref of Object.keys(m.children || {})) {
        // The device stops at the first failure, so a later meal's stops here.
        if (!kids.has(ref)) return found.length ? allOf(found) : ['no_child', `${ref} is not one of the children they cook for`];
        if (!kids.get(ref).eats) return found.length ? allOf(found) : ['child_meals', `${ref} does not eat from the plan: give them no servings`];
      }
      const source = cookedOf(plan, m);
      const names = [m.name, ...(source?.ingredients || []).map((i) => i.name.trim().replace(/\s+/g, ' '))];
      for (const ref of Object.keys(m.children || {})) {
        for (const name of names) {
          const no = childRefusal(name, kids.get(ref));
          if (no) found.push([no[0], `${name} on ${d.day} holds "${no[1]}", and ${ref} eats it: ${no[2]}`]);
        }
      }
      const eats = [
        ['you', '', shared ? servingsOf(m, 'you') > 0 : m.childOnly !== true, 'they eat'],
        ['partner', 'partner_', shared && servingsOf(m, 'partner') > 0, 'the partner eats'],
      ];
      for (const [who, code, eaten, words] of eats) {
        if (!eaten || !milkFree?.[who]) continue;
        for (const name of names) {
          const word = milkWord(name);
          if (word) {
            found.push([`${code}milk_free`, `${name} on ${d.day} holds "${word}", and ${words} milk-free: a plant version by name (oat drink, dairy-free spread)`]);
          }
        }
      }
    }
  }
  if (found.length) return allOf(found);
  const ways = new Set();
  for (const [ref, kid] of kids) {
    if (!kid.eats) continue;
    for (const d of plan.days) {
      if (d.offTarget != null) continue;
      const theirs = d.meals.filter((m) => (m.children?.[ref] ?? 0) > 0);
      const n = theirs.filter((m) => m.slot !== 'snack').length;
      if (n < CHILD_MEALS) {
        found.push(['child_meals', `${d.day} gives ${ref} ${n} meals`]);
        ways.add(`a child who eats from the plan has at least ${CHILD_MEALS} meals (breakfast, lunch, tea), on the family's dishes where they can`);
      }
      const snacks = theirs.length - n;
      if (kid.snacks != null && snacks !== kid.snacks) {
        found.push(['child_snacks', `${d.day} gives ${ref} ${snacks} snacks and they have ${kid.snacks}`]);
        ways.add(kid.snacks === 0 ? `${ref} has no snacks` : `${ref}'s snacks are snack-slot meals, a plain childOnly food (banana, oatcakes) written once and eaten as leftovers`);
      }
    }
  }
  if (!found.length) return null;
  const [code, hint] = allOf(found);
  return [code, `${hint}; ${[...ways].join('; ')}`];
}

// The kitchen a turn works on, from [r]'s kitchen and household (a request,
// or a context holding both): in a household turn the shared items, by
// their k<n> handles, and the shared plans, else the person's own. Null
// when the request sent neither.
function kitchenView(r) {
  const k = r?.kitchen;
  const h = r?.household;
  const shopping = {
    buying: k?.buying,
    budget: k?.budget,
    currency: k?.currency,
    dependents: r?.dependents,
    milkFree: { you: dairyFreeSays(r?.intake), partner: h?.partner?.diet?.dairyFree === true },
  };
  if (h == null) return k == null ? null : { targets: k.targets, items: k.items, plans: k.plans, ...shopping };
  return {
    targets: k?.targets,
    items: h.kitchen?.map(({ ref, ...i }) => ({ id: ref, ...i })),
    plans: h.plans,
    household: h,
    ...shopping,
  };
}

// The meal [ref] names in [view]'s plans, with its day: {meal, day} or null.
function slotOf(view, ref) {
  for (const plan of view?.plans || []) {
    for (const d of plan.days) {
      const meal = d.meals.find((m) => m.ref === ref);
      if (meal) return { meal, day: d.day };
    }
  }
  return null;
}

// Why [uses] (kitchen_use's items, or a cooked slot's uses) cannot apply to
// [items]: [code, hint] or null.
function usesRefusal(uses, items) {
  for (const u of uses) {
    const item = (items || []).find((i) => i.id === u.item);
    if (item == null) return ['no_item', `${u.item} is not in their kitchen list`];
    if (u.amount != null && item.amount == null) {
      return ['no_amount', `${item.name} has no amount: give all: true when it is used up, else leave it`];
    }
  }
  return null;
}

// Why [a] cannot apply whatever the stored kitchen: [code, hint] or null.
// [context] holds the request's kitchen, household and intake.
function kitchenRefusal(a, today, context = {}) {
  const view = kitchenView(context);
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
    case 'kitchen_use':
      return usesRefusal(a.items, view?.items);
    case 'set_meal_plan': {
      const household = view?.household;
      const partnerAvoids = household != null && saysSomething(household.partner?.diet?.avoid);
      return planRefusal(a, today, {
        targets: view?.targets,
        avoidAnswered: avoidSays(context.intake) || partnerAvoids,
        household,
        held: heldNames(context.held !== undefined ? context.held : heldOf(view)),
        buying: view?.buying,
        budget: view?.budget,
        dependents: view?.dependents,
        milkFree: view?.milkFree,
      });
    }
    case 'cooked': {
      if (view?.household == null) return ['no_household', 'they share no kitchen: kitchen_use takes out what a dish used'];
      const found = slotOf(view, a.slot);
      if (found == null) return ['no_slot', `${a.slot} is not a meal of the household's plans`];
      if (found.meal.leftover != null) {
        return ['leftover', `${found.meal.name} on ${found.day} is eaten from ${found.meal.leftover}: nothing is cooked`];
      }
      if (found.meal.cooked === true) return ['already_cooked', `${found.meal.name} on ${found.day} is marked cooked already`];
      return usesRefusal(a.uses || [], view.items);
    }
    default:
      return null;
  }
}

const amountWords = (amount, unit) => `${Math.round(amount * 100) / 100}${unit === 'item' ? '' : ` ${unit}`}`;

// What is left of the request's items in one turn, as accepted kitchen_use
// and cooked calls take from them: id to the amount left, or null for
// "some", or undefined once used up; and the household's slots cooked.
// [view] is kitchenView's.
class KitchenState {
  constructor(view) {
    this.items = new Map((view?.items || []).map((i) => [i.id, i]));
    this.left = new Map((view?.items || []).map((i) => [i.id, i.amount ?? null]));
    this.targets = view?.targets;
    this.view = view;
    this.cooked = new Set();
    this.budget = view?.budget;
    this.currency = view?.currency;
  }

  // What [uses] leave of each item, taken off.
  take(uses) {
    return uses.map((u) => {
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
        return { words: `Left: ${this.take(a.items).join('; ')}.` };
      }
      case 'cooked': {
        if (this.cooked.has(a.slot)) return { why: 'already_cooked', hint: 'marked cooked earlier in this turn' };
        const uses = a.uses || [];
        if (uses.some((u) => this.left.get(u.item) === undefined)) {
          return { why: 'no_item', hint: 'used up earlier in this turn' };
        }
        this.cooked.add(a.slot);
        const words = this.take(uses);
        return { words: `${slotOf(this.view, a.slot).meal.name} marked cooked.${words.length ? ` Left: ${words.join('; ')}.` : ''}` };
      }
      case 'set_meal_plan':
        return { words: planWords(a, this.targets, this.view?.household, this.budget, this.currency) };
      default:
        return {};
    }
  }
}

// An accepted plan's days against their targets: a serving of each meal,
// or in a household each person's servings; and its prices added up against
// the budget.
function planWords(plan, targets, household, budget, currency) {
  const b = targets ? boundsOf(targets) : null;
  const cost = costOf(plan);
  const costWords = cost == null ? '' : ` Estimated shopping: ${money(cost)} ${currency || ''}`.trimEnd() +
    `${budget != null ? ` against their budget of ${money(budget)}` : ''} (an estimate: say so).`;
  if (household != null) {
    const pt = household.partner?.targets;
    const pb = pt ? boundsOf(pt) : null;
    const person = (d, who, kcal, bounds) => {
      const t = personTotalOf(plan, d, who);
      return `${who} ${round(t.kcal)} kcal${kcal != null ? ` (target ${kcal})` : ''}, protein ${round(t.proteinG)} g` +
        `${bounds ? ` (${bounds.proteinMin} to ${bounds.proteinMax})` : ''}, fat ${round(t.fatG)} g, fibre ${round(t.fibreG)} g`;
    };
    const days = plan.days.map((d) => `${dated(d.day)}: ${person(d, 'you', plan.kcal, b)}; ${person(d, 'partner', plan.partnerKcal, pb)}` +
      `${d.offTarget != null ? `; off target: ${d.offTarget.trim()}` : ''}`);
    return `Each person's servings a day: ${days.join(' | ')}.${costWords}`;
  }
  const days = plan.days.map((d) => {
    const t = totalOf(plan, d);
    const target = d.kcal ?? plan.kcal;
    return `${dated(d.day)} ${round(t.kcal)} kcal (target ${target}), protein ${round(t.proteinG)} g` +
      `${b ? ` (${b.proteinMin} to ${b.proteinMax})` : ''}, fat ${round(t.fatG)} g, carbohydrate ${round(t.carbG)} g, ` +
      `fibre ${round(t.fibreG)} g${d.offTarget != null ? `, off target: ${d.offTarget.trim()}` : ''}`;
  });
  return `A serving of each meal a day: ${days.join('; ')}.${costWords}`;
}

// ------------------------------------------------------------- the brief

const amountOf = (i) => (i.amount != null ? amountWords(i.amount, i.unit) : 'some');

// One line an item: its handle, name, amount, opened and use-by.
const itemWords = (i) => `${i.id} ${i.name}: ${amountOf(i)}${i.opened ? ', opened' : ''}${i.useBy ? `, use by ${i.useBy}` : ''}`;

// The kitchen by place, for look_up and the kitchen guide. [kitchen] is
// kitchenView's.
function kitchenItemsWords(kitchen) {
  if (kitchen?.items == null) return null;
  const whose = kitchen.household ? 'The household\'s kitchen, shared with the partner' : 'Their kitchen';
  if (kitchen.items.length === 0) return `${whose}: nothing recorded yet.`;
  return [
    `${whose}, by place (kitchen_use${kitchen.household ? ' and cooked take' : ' takes'} these ids)`,
    ...PLACES.map((p) => {
      const here = kitchen.items.filter((i) => i.place === p);
      return here.length ? `${p}: ${here.map(itemWords).join('; ')}` : null;
    }).filter(Boolean),
  ].join('\n');
}

const perWords = (p) => (p ? `${round(p.kcal)} kcal, ${round(p.proteinG)} g protein a serving` : '');
const ingredientWords = (i) => `${amountWords(i.amount, i.unit === 'item' ? 'item' : i.unit)} ${i.name}`;
const portionWords = (portions) => WHO.filter((w) => portions?.[w])
  .map((w) => `${w} ${portions[w].servings} (${round(portions[w].kcal)} kcal, ${round(portions[w].proteinG)} g protein)`).join(', ');

// The stored plans day by day, for look_up and the kitchen guide. In a
// household each meal has its ref for cooked, who cooks, each person's
// portion and whether it is cooked.
function plansWords(kitchen) {
  if (kitchen?.plans == null) return null;
  const shared = kitchen.household != null;
  if (kitchen.plans.length === 0) return `${shared ? 'The household\'s' : 'Their'} meal plans: none for this week or next.`;
  return kitchen.plans.map((plan) => [
    `${shared ? 'The household\'s meal' : 'Meal'} plan for the week of ${plan.weekStart}, ${plan.kcal} kcal a day${shared ? ` for them${plan.partnerKcal ? `, ${plan.partnerKcal} for the partner` : ''}` : ''}` +
      `${plan.avoid?.length ? `, avoiding ${plan.avoid.join(', ')}` : ''}` +
      `${plan.prices?.length ? `, estimated shopping ${money(costOf(plan))}${plan.currency ? ` ${plan.currency}` : ''} (${plan.prices.map((p) => `${p.name} ${money(p.price)}`).join(', ')})` : ''}`,
    ...plan.days.map((d) => `${dated(d.day)}${d.kcal ? ` (${d.kcal} kcal)` : ''}${d.offTarget ? ` (off target: ${d.offTarget})` : ''}: ${
      d.meals.map((m) => `${m.ref ? `${m.ref} ` : ''}${m.slot}${m.time ? ` ${m.time}` : ''} ${m.name}${m.leftover ? ` (from ${m.leftover})` : ''}` +
        `${m.servings ? `, makes ${m.servings}` : ''}${m.per ? `, ${perWords(m.per)}` : ''}` +
        `${m.cook ? `, cooks: ${m.cook}` : ''}${m.portions ? `, portions: ${portionWords(m.portions)}` : ''}${m.cooked ? ', cooked' : ''}` +
        `${m.children ? `, children: ${Object.entries(m.children).map(([c, n]) => `${c} ${n}`).join(', ')}` : ''}${m.childOnly ? ' (children only)' : ''}` +
        `${m.ingredients?.length ? ` [${m.ingredients.map(ingredientWords).join(', ')}]` : ''}`).join(' | ')}`),
  ].join('\n')).join('\n\n');
}

// One member's shared summary, each part only as their switches allow.
function summaryWords(label, s) {
  if (s == null) return `${label}: shares nothing yet.`;
  const diet = s.diet && [
    s.diet.way && `eats: ${s.diet.way}`, s.diet.pattern && `pattern: ${s.diet.pattern}`,
    s.diet.meals && `${s.diet.meals} meals a day`, s.diet.avoid && `won't, can't or are allergic to: "${s.diet.avoid}"`,
  ].filter(Boolean).join(', ');
  const t = s.targets;
  const targets = t && [
    t.kcal && `${t.kcal} kcal a day (their last plan)`,
    `protein ${t.proteinAimLowG} to ${t.proteinAimHighG} g (at least ${t.proteinLowG})`,
    `fat ${t.fatLowG} to ${t.fatHighG} g`, t.meals && `${t.meals} meals`,
  ].filter(Boolean).join(', ');
  const c = s.cooking;
  const cooking = c && [
    c.share && `cooks ${c.share} of 5 of their food`, c.skill && `skill: ${c.skill}`,
    c.weekday && `weekday: ${c.weekday}`, c.weekend && `weekend: ${c.weekend}`,
    c.kit?.length && `kit: ${c.kit.join(', ')}`, c.leftovers && `same dish twice: ${c.leftovers}`,
  ].filter(Boolean).join(', ');
  return `${label}${s.name ? ` (${s.name})` : ''}, as of ${s.at}: diet ${diet || 'not shared'}; targets ${targets || 'not shared'}; ` +
    `cooking ${cooking || 'not shared'}.`;
}

// The household's people and the last 48 hours of uses, for look_up and the
// kitchen guide.
function householdWords(kitchen) {
  const h = kitchen?.household;
  if (h == null) return null;
  const uses = (h.recentUses || []).map((u) => `${u.at} ${u.by}: ${u.all ? 'all of' : u.amount != null ? amountWords(u.amount, u.unit) : 'some'} ` +
    `${u.name}${u.item ? ` (${u.item})` : ''}${u.dish ? ` for ${u.dish}` : ''}`);
  return [
    'The household: two people, one kitchen, one plan; the partner\'s coach plans from the same.',
    summaryWords('The partner', h.partner),
    summaryWords('What the partner\'s coach sees of them', h.you),
    uses.length ? `Taken from the kitchen in the last 48 hours, newest first: ${uses.join('; ')}.` : 'Nothing taken from the kitchen in the last 48 hours.',
  ].join('\n');
}

const MILK_WORDS = { breast: 'breast milk', formula: 'formula', plant: 'a plant drink', cows: 'cow\'s milk', none: 'no main milk' };
const KIND_WORDS = { ige: 'IgE, quick reactions', non_ige: 'non-IgE, delayed', unknown: 'type not known' };
const TEXTURE_WORDS = { smooth: 'smooth purées', mashed: 'mashed with soft lumps', soft: 'soft finger foods', family: 'chopped family food' };
const MAY_CONTAIN_WORDS = { avoid: 'avoid "may contain" foods', allow: '"may contain" foods are fine', ask: 'ask them about "may contain" foods' };

// One child as the coach reads them: never more than the parent recorded.
function childWords(c) {
  const age = c.ageMonths < 24 ? `${c.ageMonths} months` : `${Math.floor(c.ageMonths / 12)} years ${c.ageMonths % 12} months`;
  const m = c.mainMilk;
  const milk = m && `main milk: ${m.kind === 'plant' && m.plant ? `${m.plant} drink` : MILK_WORDS[m.kind]}` +
    `${m.formula ? ` (${m.formula})` : ''}${m.ml != null ? `, about ${m.ml} ml a day` : ''}`;
  const allergies = (c.allergies || []).map((a) => `${a.name}${a.kind ? ` (${KIND_WORDS[a.kind]})` : ''}` +
    `${a.aliases?.length ? `, also called ${a.aliases.join(', ')}` : ''}`);
  return `${c.ref}${c.name ? ` (${c.name})` : ''}, ${age}, ${c.eats ? `eats from the plan${c.snacks != null ? `, ${c.snacks} snacks a day` : ''}` : 'does not eat from the plan'}: ` + [
    allergies.length ? `allergic to ${allergies.join('; ')}` : 'no allergies recorded',
    c.mayContain && MAY_CONTAIN_WORDS[c.mayContain],
    c.soya === true && 'soya allowed', c.soya === false && 'no soya',
    c.bakedMilk === true && 'baked milk allowed by their clinician (kept out of the plan)',
    c.ladder && `milk ladder step ${c.ladder.step} as the parent reports it${c.ladder.at ? ` (${c.ladder.at}${c.ladder.by ? `, set by ${c.ladder.by}` : ''})` : ''}: never suggest a step`,
    milk,
    c.supplements?.length && `takes ${c.supplements.join(', ')}`,
    c.texture && `eats ${TEXTURE_WORDS[c.texture]}`,
    c.dislikes && `dislikes: ${c.dislikes}`,
    c.notes && `their clinician's notes: "${c.notes}"`,
    c.checked?.length && `labels the parent checked: ${c.checked.join(', ')}`,
  ].filter(Boolean).join('; ') + '.';
}

// The children they cook for, for look_up and the kitchen guide.
function dependentsWords(kitchen) {
  const kids = kitchen?.dependents;
  if (!kids?.length) return null;
  return ['Children they cook for (children takes these handles):', ...kids.map(childWords)].join('\n');
}

// One or two short lines for where things stand. [kitchen] is kitchenView's.
function kitchenBrief(kitchen, today) {
  if (kitchen == null) return null;
  const lines = [];
  if (kitchen.household) {
    lines.push(`Household: kitchen and meal plan shared with ${kitchen.household.partner?.name ?? 'their partner'}; plan for both (the kitchen guide says how).`);
  }
  if (kitchen.dependents?.length) {
    lines.push(`Children: ${kitchen.dependents.map((c) => `${c.ref} ${c.ageMonths} months${(c.allergies || []).length ? `, allergic to ${c.allergies.map((a) => a.name).join(', ')}` : ''}${c.eats ? (c.snacks != null ? `, ${c.snacks} snacks a day` : '') : ', not from the plan'}`).join('; ')} (the kitchen guide says how to plan for them).`);
  }
  if (kitchen.milkFree?.you) lines.push('They cut out dairy for their baby: every meal they eat is milk-free.');
  if (kitchen.milkFree?.partner) lines.push('The partner cuts out dairy for their baby: every meal the partner eats is milk-free.');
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
  BUYING, CHILD_MAX, CHILD_MEALS, CHILD_SNACKS_MAX, COOKS, INGREDIENT_UNITS, KITCHEN_TYPES, KITCHEN_UNITS, KitchenState, PER_MAX, PLACES, SLOTS, WHO,
  avoidSays, dependentsWords, heldAfter, heldOf, holdsTerm, householdWords, kitchenBrief, kitchenItemsWords, kitchenReads, kitchenRefusal, kitchenView,
  dairyFreeSays, planShapeHint, plansWords, totalOf, usesChildren, usesHousehold,
};
