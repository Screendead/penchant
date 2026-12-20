'use strict';

// talk's food and train variants: the action tools each may call, the block it may show, and the check each proposal
// passes. An action's schema comes from the phone's catalogue when it lists the id (the phone checks the same
// schema); else from the frozen coachTalk's action of the same meaning, checked by its checkTurnAction (the checks
// coach_talk_fixture.json holds, coachState version 6). An id in neither is not offered until the catalogue carries it.

const coachTalk = require('../coach_talk.js');
const catalogue = require('./catalogue.js');
const { localNow } = require('./log_part.js');

const FROZEN = new Map(coachTalk.TOOLS6.map((t) => [t.name, t]));
// The frozen checks' feature gates that the switch build's shapes have: everything up to train6, no kitchen or household.
const FROZEN_CAPS = ['train2', 'train3', 'train4', 'train5', 'train6'];

// [action id, model tool name, frozen action type or null, the cap a phone must send to apply it]. Tool names allow
// no dots. A switch build that predates the meal plan sends route.food but cannot apply its actions.
const FOOD_ACTIONS = [
  ['meal.log', 'log_meal', 'log_meal'],
  ['meal.fix', 'fix_meal', 'fix_meal'],
  ['meal.delete', 'meal_delete', null],
  ['meal.countAs', 'meal_count_as', null],
  ['food.save', 'save_food', 'save_food'],
  ['food.edit', 'food_edit', null],
  ['food.delete', 'food_delete', null],
  ['weight.log', 'weight_log', 'log_weight'],
  ['areas.set', 'set_area', null],
  ['mealPlan.editMeal', 'plan_meal', null, 'meals1'],
  ['mealPlan.had', 'meal_had', null, 'meals1'],
  ['mealPlan.setCook', 'set_cook', null, 'meals1'],
  ['kitchen.add', 'kitchen_add', null, 'meals1'],
  ['kitchen.set', 'kitchen_set', null, 'meals1'],
  ['kitchen.edit', 'kitchen_edit', null, 'meals1'],
  ['kitchen.use', 'kitchen_use', null, 'meals1'],
  ['kitchen.remove', 'kitchen_remove', null, 'meals1'],
  ['child.draft', 'child_draft', null, 'meals1'],
];

const TRAIN_ACTIONS = [
  ['training.setProfile', 'training_set_profile', null],
  ['training.setLoads', 'training_set_loads', null],
  ['training.setStartWeek', 'training_set_start_week', null],
  ['plan.setWeek', 'set_week', 'set_week'],
  ['plan.setBlock', 'set_block', 'set_block'],
  ['plan.recordRetest', 'record_retest', 'record_retest'],
  ['session.move', 'move_session', 'move_session'],
  ['session.skip', 'skip_session', 'skip_session'],
  ['session.swapExercise', 'swap_exercise', 'swap_exercise'],
  ['session.adjustDose', 'adjust_dose', 'adjust_dose'],
  ['session.start', 'session_start', null],
  ['session.pause', 'session_pause', null],
  ['session.resume', 'session_resume', null],
  ['session.next', 'session_next', null],
  ['session.setDone', 'session_set_done', null],
  ['session.end', 'end_session', 'end_session'],
  ['session.logWithoutPlayer', 'session_log_without_player', null],
  ['session.feedback', 'session_feedback', null],
  ['session.morningCheck', 'session_morning_check', null],
  ['session.doToday', 'session_do_today', null],
  ['session.add', 'session_add', null],
  ['session.fixSet', 'session_fix_set', null],
  ['session.deleteLog', 'session_delete_log', null],
  ['coach.setRunsPlan', 'coach_set_runs_plan', null],
  ['intake.answer', 'intake_answer', null],
  ['intake.markStale', 'mark_stale', 'mark_stale'],
  ['coach.askQuestion', 'ask_intake', 'ask_intake'],
  ['coach.commend', 'commend', 'commend'],
  ['owed.writeOff', 'write_off_owed', 'write_off_owed'],
];

// A breach turn's actions: the frozen BREACH_TYPES that change the session.
const BREACH_ACTIONS = [
  ['session.decide', 'decide', 'decide'],
  ['session.adjustDose', 'adjust_dose', 'adjust_dose'],
  ['session.swapExercise', 'swap_exercise', 'swap_exercise'],
];

// What a catalogued action is for, when its schema is the phone's.
const WORDS = {
  'weight.log': 'Log a weigh-in they tell you: value in unit (kg or lb), waistCm, neckCm and hipsCm only from a tape measurement, at (ISO date-time) when they weighed, left out for just now.',
  'areas.set': 'Put the Food tab in their bar or take it out when they ask: area is food, on true or false.',
  'session.logWithoutPlayer': 'Log a session they did without the player: kind, start (ISO date-time), minutes, and distanceM and effort (6 to 20) when they say.',
  'mealPlan.editMeal':
    'Put one dish in one slot of one day of their meal plan: day (yyyy-MM-dd), slot, and dish: name, servings (how many it ' +
    'feeds), per (one serving\'s kcal, proteinG, carbG, fatG, fibreG), minutes to cook, 1 to 15 ingredients for the whole ' +
    'dish (unit g, ml, item, tsp or tbsp) and 3 to 6 short steps. mealID (parts.kitchen.plans) only to replace a planned meal.',
  'mealPlan.had': 'Mark a planned meal eaten when they say they had it: planID and mealID from parts.kitchen.plans.',
  'mealPlan.setCook': 'Set who cooks a planned meal in a household: planID and mealID from parts.kitchen.plans, cooks the member ids in parts.household.',
  'kitchen.add': 'Add food they say they have: each item\'s name, place (fridge, freezer or cupboard), amount with unit (g, ml or item), opened and useBy (yyyy-MM-dd) when they say.',
  'kitchen.set': 'Replace everything in one place (fridge, freezer or cupboard) when they list all of it.',
  'kitchen.edit': 'Change one kitchen item by its id in parts.kitchen: name, place, amount and unit, opened, useBy; null clears amount, unit or useBy.',
  'kitchen.use': 'Take an amount, in the item\'s own unit, out of kitchen items by id in parts.kitchen when they say they used it.',
  'kitchen.remove': 'Remove kitchen items by id in parts.kitchen when they say they are gone.',
  'child.draft':
    'Add a child, or change a child\'s everyday details by childId from parts.household: name, born (yyyy-MM-dd), texture, ' +
    'dislikes, notes, snacks (0 to 2), eats. Never allergies, diet rules or a milk ladder step: only a parent sets those, on the child\'s page.',
};
const proposeWords = (id) => WORDS[id] ?? `Propose ${id}; the person confirms it on a card.`;

// One resolved tool: {id, name, tool (the model's definition), check(input, view) -> refusal code or null}.
function resolve([id, name, frozen, cap]) {
  const listed = catalogue.entry(id);
  if (listed != null) {
    return {
      id,
      name,
      cap,
      tool: { name, description: proposeWords(id), input_schema: catalogue.modelSchema(listed.input) },
      check: (input) => catalogue.check(listed.input, input),
    };
  }
  const old = frozen ? FROZEN.get(frozen) : null;
  if (old == null) return null;
  return {
    id,
    name,
    tool: { name, description: old.description, input_schema: old.input_schema },
    check: (input, view) =>
      input != null && typeof input === 'object' && !Array.isArray(input)
        ? coachTalk.checkTurnAction({ ...input, type: frozen }, view.menu, view.now, view.context)
        : 'shape',
  };
}

const resolveAll = (list) => list.map(resolve).filter((t) => t != null);

const BLOCK_KINDS = { food: ['meal', 'aim', 'mealDays'], train: ['planPreview', 'sessionPreview', 'progress'] };

const showBlock = (variant) => ({
  name: 'show_block',
  description:
    'Show one of the app\'s own views under the reply; the phone draws every figure in it. ' +
    (variant === 'food'
      ? 'meal: a logged meal by its id (meal). aim: the day\'s food against their aim. mealDays: the days (yyyy-MM-dd) ' +
        'a meal plan they asked for covers, from today, at most 7.'
      : 'planPreview: the plan for the week starting weekStart (a Monday, yyyy-MM-dd). sessionPreview: one session by ' +
        'its ref (yyyy-MM-dd/n). progress: their progress.') +
    ' alt is a plain sentence without numbers for when it cannot.',
  input_schema: {
    type: 'object',
    properties: {
      kind: { type: 'string', enum: BLOCK_KINDS[variant] },
      meal: { type: 'string' },
      weekStart: { type: 'string' },
      ref: { type: 'string' },
      days: { type: 'array', items: { type: 'string' } },
      alt: { type: 'string' },
    },
    required: ['kind', 'alt'],
    additionalProperties: false,
  },
});

const DAY = /^\d{4}-\d{2}-\d{2}$/;
const REF = /^\d{4}-\d{2}-\d{2}\/\d{1,2}$/;
const MEAL_ID = /^[A-Za-z0-9_-]{1,64}$/;

const realDay = (s) => {
  if (typeof s !== 'string' || !DAY.test(s)) return null;
  const d = new Date(`${s}T00:00:00Z`);
  return Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s ? null : d;
};

// Planning reaches from today to the end of the week after next.
const PLAN_AHEAD_DAYS = 13;
const MAX_PLAN_DAYS = 7;

const addDays = (day, n) => new Date(Date.parse(`${day}T00:00:00Z`) + n * 86400000).toISOString().slice(0, 10);

// Null when [day] is one a plan may take, given the person's local today; else the refusal.
function planDayRefusal(day, today) {
  if (realDay(day) == null) return 'day: not a real date';
  if (day < today || day > addDays(today, PLAN_AHEAD_DAYS)) return 'day: plan from today to two weeks ahead';
  return null;
}

// A block's wire fields beyond {type, id, alt}, or a refusal code. today: the person's local day.
function blockFields(variant, input, today) {
  const kind = input?.kind;
  if (!BLOCK_KINDS[variant]?.includes(kind)) return { why: 'invalid: not a block this coach shows' };
  if (kind === 'meal') return typeof input.meal === 'string' && MEAL_ID.test(input.meal) ? { fields: { meal: input.meal } } : { why: 'invalid: name a meal by its id' };
  if (kind === 'planPreview') {
    const d = realDay(input.weekStart);
    return d != null && d.getUTCDay() === 1 ? { fields: { weekStart: input.weekStart } } : { why: 'invalid: weekStart is a Monday' };
  }
  if (kind === 'mealDays') {
    const days = Array.isArray(input.days) ? input.days : [];
    const sorted = [...new Set(days)].sort();
    if (days.length === 0 || days.length > MAX_PLAN_DAYS || sorted.length !== days.length) return { why: 'invalid: one to seven different days' };
    const bad = sorted.map((d) => planDayRefusal(d, today)).find((r) => r != null);
    return bad ? { why: `invalid: ${bad}` } : { fields: { days: sorted } };
  }
  if (kind === 'sessionPreview') {
    return typeof input.ref === 'string' && REF.test(input.ref) && realDay(input.ref.slice(0, 10)) != null
      ? { fields: { ref: input.ref } }
      : { why: 'invalid: name a session by its ref' };
  }
  return { fields: {} };
}

// What the frozen checks read, from the parts the phone sent: the exercise menu, the person's loads and plan weeks
// under parts.plan, the session under way there as live, a breach from parts.breach, intake answers under parts.intake.
function checkView(req) {
  const plan = req.parts.plan != null && typeof req.parts.plan === 'object' ? req.parts.plan : {};
  const menu = new Map((Array.isArray(plan.menu) ? plan.menu : []).filter((i) => i && typeof i.id === 'string').map((i) => [i.id, i]));
  const specs = new Map();
  for (const d of Array.isArray(plan.days) ? plan.days : []) {
    for (const p of Array.isArray(d?.sessions) ? d.sessions : []) if (p?.spec && typeof p.ref === 'string') specs.set(p.ref, p.spec);
  }
  let live = plan.live != null && typeof plan.live === 'object' ? { ...plan.live } : null;
  if (req.parts.breach != null) live = { ...(live || {}), breach: req.parts.breach };
  const now = localNow(req.card.now, req.card.timeZone);
  return {
    menu,
    now: { date: now.day, time: now.time },
    context: {
      caps: FROZEN_CAPS,
      habits: (req.card.habits || []).map((h) => h.name),
      intake: req.parts.intake,
      loads: plan.loads,
      specs,
      live,
      now: { date: now.day, time: now.time },
    },
  };
}

const FOOD_TOOLS = resolveAll(FOOD_ACTIONS);
const TRAIN_TOOLS = resolveAll(TRAIN_ACTIONS);
const BREACH_TOOLS = resolveAll(BREACH_ACTIONS);

module.exports = { BLOCK_KINDS, BREACH_TOOLS, FOOD_TOOLS, TRAIN_TOOLS, blockFields, checkView, planDayRefusal, showBlock };
