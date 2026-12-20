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

// General talk's M6 actions, offered only to a phone that sends this cap (it applies them from a talk reply).
const PATTERN_CAP = 'patterns1';
const PATTERN_ACTIONS = [
  ['marker.add', 'mark_date', null, PATTERN_CAP],
  ['marker.remove', 'unmark_date', null, PATTERN_CAP],
  ['callIt.guess', 'call_it', null, PATTERN_CAP],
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
  'marker.add':
    'Mark a date they name ("mark the day I started the new job"): day (yyyy-MM-dd), name in a few words of theirs, ' +
    'and habitId from parts.habits only when they tie it to one habit.',
  'marker.remove': 'Remove a marked date they name: markerId from parts.markers.',
  'callIt.guess':
    'Their guess for this week when they say how many they expect ("about 10 coffees this week"): week (this ' +
    'week\'s Monday, yyyy-MM-dd), habitId from parts.habits, low and high whole numbers, the same for one number.',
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

// The ids a part lists: [{id, ...}], or under parts.habits.habits for habits. Bounded as the catalogue bounds a
// record id, in UTF-16 units.
const isId = (v) => typeof v === 'string' && v.length >= 1 && v.length <= 1500;
const listed = (list) => (Array.isArray(list) ? list.filter((r) => r != null && typeof r === 'object' && isId(r.id)) : []);
const habitIds = (parts) => new Set(listed(parts?.habits?.habits).map((h) => h.id));
const mondayOf = (day) => {
  const d = realDay(day);
  return addDays(day, -((d.getUTCDay() + 6) % 7));
};

// The phone's own checks on an M6 action that the schema cannot make, against what it sent; a refusal code or null.
function patternRefusal(id, input, parts, today) {
  if (id === 'marker.add') {
    if (realDay(input.day) == null || input.name.trim() === '') return 'shape';
    return input.habitId !== undefined && !habitIds(parts).has(input.habitId) ? 'unknown_habit' : null;
  }
  if (id === 'marker.remove') return listed(parts?.markers).some((m) => m.id === input.markerId) ? null : 'gone';
  if (id === 'callIt.guess') {
    if (realDay(input.week) == null || mondayOf(input.week) !== input.week) return 'week_start';
    if (input.week !== mondayOf(today)) return 'closed';
    if (input.low > input.high) return 'range';
    return habitIds(parts).has(input.habitId) ? null : 'unknown_habit';
  }
  return null;
}

// M6's blocks in general talk, each by an id from the part named here. A kind is offered only when the phone sends
// its cap and that part lists one, so a build that sends neither gets today's tools.
const PATTERN_BLOCKS = { finding: 'findings', description: 'descriptions', letter: 'letters', moment: 'moments' };
const MOMENT_KINDS = ['week card', 'year card'];
const DESCRIPTION_LABEL = 'Description, not a finding';
const MAX_DESCRIPTION = 300;

// A moment row is a week card (ref: the week's Monday) or a year card (ref: the year), as the phone's `moment` block reads them.
const momentRow = (r) =>
  (r.kind === 'week card' && typeof r.ref === 'string' && realDay(r.ref) != null && mondayOf(r.ref) === r.ref) ||
  (r.kind === 'year card' && typeof r.ref === 'string' && /^\d{4}$/.test(r.ref));

const shownIn = (kind, parts) =>
  listed(parts?.[PATTERN_BLOCKS[kind]]).filter((r) => {
    if (kind === 'description') return typeof r.text === 'string' && r.text.trim() !== '' && r.text.length <= MAX_DESCRIPTION;
    if (kind === 'moment') return momentRow(r);
    return true;
  });

const patternKinds = (caps, parts) => Object.keys(PATTERN_BLOCKS).filter((k) => caps.includes(`block.${k}`) && shownIn(k, parts).length > 0);

const patternBlockTool = (kinds) => ({
  name: 'show_block',
  description:
    'Show one of the app\'s own cards under the reply, by an id from what the phone sent; the phone draws it. ' +
    [
      kinds.includes('finding') ? 'finding: a pattern by its id in parts.findings.' : null,
      kinds.includes('description') ? `description: a plain average, split or count by its id in parts.descriptions; it is "${DESCRIPTION_LABEL}", never a cause.` : null,
      kinds.includes('letter') ? 'letter: a saved letter by its id in parts.letters.' : null,
      kinds.includes('moment') ? 'moment: a week card or a year card by its id in parts.moments, when they ask how that week or year went.' : null,
    ].filter(Boolean).join(' ') +
    ' Never state a figure that is not in what the phone sent.',
  input_schema: {
    type: 'object',
    properties: { kind: { type: 'string', enum: kinds }, id: { type: 'string' } },
    required: ['kind', 'id'],
    additionalProperties: false,
  },
});

// A pattern block's wire fields with its alt (the phone's own words for each), or a refusal.
function patternBlock(kinds, input, parts) {
  const kind = input?.kind;
  if (!kinds.includes(kind)) return { why: 'invalid: not a block this coach shows' };
  const row = shownIn(kind, parts).find((r) => r.id === input.id);
  if (row == null) return { why: `invalid: name one by its id in parts.${PATTERN_BLOCKS[kind]}` };
  if (kind === 'finding') return { fields: { findingId: row.id }, alt: 'A pattern.' };
  if (kind === 'letter') return { fields: { letterId: row.id }, alt: 'A letter.' };
  // `ref`, not `id`: on the flat wire `id` is the block's own.
  if (kind === 'moment') return { fields: { kind: row.kind, ref: row.ref }, alt: row.kind === 'week card' ? 'A week card.' : 'A year card.' };
  const words = row.text.trim();
  return { fields: { text: words }, alt: `${DESCRIPTION_LABEL}: ${words}` };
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
const PATTERN_TOOLS = resolveAll(PATTERN_ACTIONS);

module.exports = {
  BLOCK_KINDS, BREACH_TOOLS, FOOD_TOOLS, PATTERN_BLOCKS, PATTERN_CAP, PATTERN_TOOLS, TRAIN_TOOLS, blockFields, checkView,
  patternBlock, patternBlockTool, patternKinds, patternRefusal, planDayRefusal, showBlock,
};
