'use strict';

// Train's coach in conversation (docs/fitness/coach-contract.md): one turn is
// one request the device built (lib/train/coach/turn.dart) and one reply,
// {message, actions}, that the device checks again and applies. The model
// carries out each action as a tool call, hears whether the stateless checks
// took it, and writes its message last. The server holds no key and no
// state; it refuses any key the contract does not list, and checks the
// reply's shape and each action's stateless bounds. Both sides run
// coach_talk_fixture.json.

const { hasPhotos, newPhotos, person, state, train3, train4, train5, train6, train7, train8, train9, train10, train11, turn, withChildren } = require('./coach/brief.js');
const {
  AMOUNT_UNITS, FOOD_UNITS, FoodState, KEYS, MAX_BATCH_ITEMS, MAX_SERVINGS, MEAL_ID, PHOTO_ID, PHOTO_KINDS, SOURCES, figuresRefusal,
  foodReads, labelled,
} = require('./coach/food.js');
const { READS, Reading, SYSTEM, askedFor, preload, readTools, systemFor } = require('./coach/guides.js');
const {
  BUYING, CHILD_MAX, COOKS, INGREDIENT_UNITS, KITCHEN_TYPES, KITCHEN_UNITS, KitchenState, PLACES, SLOTS, WHO, heldAfter, heldOf, kitchenReads,
  kitchenRefusal, kitchenView, planShapeHint, usesChildren, usesHousehold,
} = require('./coach/kitchen.js');

// Chat on Sonnet; the week's plan, the verdict and a week of meals on Opus.
const MODEL = 'claude-sonnet-5-5';
const PLAN_MODEL = 'claude-opus-5-5';
// Dollars a million tokens: input, output, cache reads. Cache writes (the
// five-minute kind) are 1.25x input; a web search is $0.01.
const PRICES = { [MODEL]: [2, 10, 0.1], [PLAN_MODEL]: [4, 20, 0.2] };
const PLAN_TRIGGERS = ['weekStart', 'verdictDue', 'intakeDone'];
const DAILY_CAP = 60;
const MAX_TOKENS = 8000;
const PLAN_MAX_TOKENS = 16000;
// A week of meals asked for: the whole week took nearly 16000 in one call
// (trial, 2026-12-13), leaving no room for a retry; a household's two
// people's portions over the same dishes ran out at 16000 too.
const MEAL_PLAN_MAX_TOKENS = 24000;
// The same with children to plan for (train9): their meals and snacks on top
// of a household's ran a first call to 23763 tokens, then past 24000 in its
// thinking alone (trials, 2026-12-13).
const CHILD_MEAL_PLAN_MAX_TOKENS = 32000;
// Model calls in one turn: actions, their results, the message; a search
// that pauses takes another.
const MAX_ROUNDS = 5;
// Calls that only read (open_guide, read_evidence, look_up) come on top of
// MAX_ROUNDS, up to this many.
const MAX_READ_ROUNDS = 3;
const MAX_SEARCHES = 3;
const MAX_NOTICE = 120;
const MAX_MESSAGE = 1500;
// Every call of one turn, inside the callable's timeout (index.js).
const TURN_BUDGET_MS = 110000;
// With photos, less: the device's one wait covers their upload too.
const PHOTO_TURN_BUDGET_MS = 90000;
// A week of meals asked for (asksMealPlan): Opus writes the whole week in one
// call, which took over 100 s in trials. The device waits longer for these
// alone (coachMealPlanTimeout).
const MEAL_PLAN_TURN_BUDGET_MS = 330000;
const MEAL_PLAN_PHOTO_TURN_BUDGET_MS = 310000;
// Without the photos' own data.
const MAX_REQUEST_CHARS = 200000;
const MAX_PHOTOS = 6;
const MAX_PHOTO_BYTES = 520000;
const MAX_SEEN_AGAIN = 4;

// ---------------------------------------------------------------- the reply

const ZONE = {
  type: 'object',
  properties: {
    type: { type: 'string', enum: ['hr', 'rpe', 'rir'] },
    low: { type: 'integer' },
    high: { type: 'integer' },
  },
  required: ['type', 'low', 'high'],
  additionalProperties: false,
};

const RANGE = {
  type: 'object',
  properties: { low: { type: 'number' }, high: { type: 'number' } },
  additionalProperties: false,
};

const BOUNDS = {
  type: 'object',
  properties: { hr: { $ref: '#/$defs/range' }, kg: { $ref: '#/$defs/range' }, reps: { $ref: '#/$defs/range' } },
  additionalProperties: false,
};

const STEP = {
  type: 'object',
  properties: {
    variant: { type: 'string' },
    sets: { type: 'integer' },
    reps: { type: 'string' },
    kg: { type: 'number' },
    restSec: { type: 'integer' },
    seconds: { type: 'integer' },
    zone: { $ref: '#/$defs/zone' },
    bounds: { $ref: '#/$defs/bounds' },
    moves: {
      type: 'array',
      items: {
        type: 'object',
        properties: { id: { type: 'string' }, seconds: { type: 'integer' } },
        required: ['id', 'seconds'],
        additionalProperties: false,
      },
    },
    cue: { type: 'string' },
  },
  required: ['variant'],
  additionalProperties: false,
};

const SESSION = {
  type: 'object',
  properties: {
    kind: { type: 'string', enum: ['walk', 'easy', 'intervals', 'strength'] },
    title: { type: 'string' },
    warmup: { type: 'array', items: { $ref: '#/$defs/step' } },
    groups: {
      type: 'array',
      items: {
        type: 'object',
        properties: { rounds: { type: 'integer' }, steps: { type: 'array', items: { $ref: '#/$defs/step' } } },
        required: ['rounds', 'steps'],
        additionalProperties: false,
      },
    },
    cooldown: { type: 'array', items: { $ref: '#/$defs/step' } },
    hrStop: { type: 'integer' },
    why: { type: 'string' },
  },
  required: ['kind', 'title', 'groups'],
  additionalProperties: false,
};

const SECTIONS = [
  'goals', 'history', 'health', 'body', 'activity', 'strength', 'diet', 'sleep', 'habits', 'schedule', 'kit',
  'push', 'style', 'motivation', 'now',
];
const MEMORY_TOPICS = ['health', 'injury', 'body', 'food', 'schedule', 'preference', 'life', 'goal', 'other'];
const CHECK_IN_TOPICS = ['session', 'week', 'food', 'general'];
// A commitment's measure and the targets it may ask for (Claude's choice).
const COMMIT_TARGETS = { sessions: [1, 14], workouts: [1, 14], minutes: [10, 1500], km: [1, 500] };
const COMMIT_MEASURES = Object.keys(COMMIT_TARGETS);
const MEASURES = ['minutes', 'reps', 'kg', 'km'];
const RETEST_ID = /^t\d{1,6}$/;
// What a breach is, and what the coach may answer it with (coach-contract.md, Train 2).
const BREACH_KINDS = ['hr_high', 'hr_low', 'hr_stop', 'kg_high', 'kg_low', 'reps_high', 'reps_low'];
const VERDICTS = ['carry_on', 'rest', 'ease', 'push', 'skip', 'cooldown', 'end'];
// The ways a menu item takes a load, and the profile.loads list each reads.
const LOAD_KINDS = ['db', 'db2', 'kb', 'bar', 'machine'];
const LOAD_LISTS = ['db', 'db2', 'kb'];
// The capability a device built to Train 2 sends, and the limits without it.
const TRAIN2 = 'train2';
const MAX_STALE = 12;
const MAX_HABIT_AMOUNT = 1000;
const OLD_MAX_MINUTES = 150;
const MAX_MINUTES = 240;
const OLD_MAX_SECONDS = 7200;
const MAX_SECONDS = 14400;
// A breach turn: one call to act and one to write, inside the device's 30 s.
const BREACH_ROUNDS = 2;
const BREACH_BUDGET_MS = 25000;
// lib/train/coach/turn.dart's coachFindingOutcomes.
const FINDING_OUTCOMES = [
  'sleepAsleep', 'sleepInBed', 'sleepAwake', 'sleepCore', 'sleepDeep', 'sleepREM', 'heartRateVariabilitySDNN',
  'restingHeartRate', 'sleepingHeartRate', 'workoutMinutes', 'trainMissed',
];
const FINDING_KINDS = ['use', 'dose', 'lastUse', 'hoursAfter', 'doseLine', 'lastUseLine'];

function action(type, properties, required) {
  return {
    type: 'object',
    properties: { type: { type: 'string', const: type }, ...properties },
    required: ['type', ...required],
    additionalProperties: false,
  };
}

const str = { type: 'string' };
const int = { type: 'integer' };

const ACTIONS = [
  action(
    'set_week',
    {
      weekStart: str,
      sessions: {
        type: 'array',
        items: {
          type: 'object',
          properties: { day: str, session: { $ref: '#/$defs/session' } },
          required: ['day', 'session'],
          additionalProperties: false,
        },
      },
      why: str,
    },
    ['weekStart', 'sessions', 'why'],
  ),
  action('move_session', { session: str, to: str }, ['session', 'to']),
  action('skip_session', { session: str, owed: { type: 'boolean' }, why: str }, ['session', 'owed', 'why']),
  action('swap_exercise', { session: str, from: str, to: str }, ['session', 'from', 'to']),
  action(
    'adjust_dose',
    {
      session: str, step: int, sets: int, reps: str, kg: { type: 'number' }, restSec: int, seconds: int,
      zone: { $ref: '#/$defs/zone' }, bounds: { $ref: '#/$defs/bounds' }, rounds: int,
    },
    ['session', 'step'],
  ),
  action('log_meal', { day: str, time: str, text: str, proteinG: int, kcal: int }, ['day', 'text']),
  action('remember', { note: str, topic: { type: 'string', enum: MEMORY_TOPICS } }, ['note', 'topic']),
  action('forget', { memory: str }, ['memory']),
  action(
    'ask_intake',
    {
      section: { type: 'string', enum: SECTIONS },
      kind: { type: 'string', enum: ['text', 'choice', 'multi', 'scale', 'number', 'yesNo'] },
      text: str,
      choices: { type: 'array', items: str },
      low: int, high: int, lowWord: str, highWord: str, unit: str, why: str,
    },
    ['section', 'kind', 'text'],
  ),
  action('commend', { title: str, text: str }, ['title', 'text']),
  action(
    'weekly_verdict',
    { week: str, grade: { type: 'string', enum: ['A', 'B', 'C', 'D', 'F'] }, text: str },
    ['week', 'grade', 'text'],
  ),
  action('write_off_owed', { owed: str, why: str }, ['owed', 'why']),
  action(
    'suggest_purchase',
    {
      item: str, why: str, basis: str, costLow: int, costHigh: int, currency: str, url: str,
      price: { type: 'number' },
    },
    ['item', 'why', 'basis', 'costLow', 'costHigh', 'currency', 'url', 'price'],
  ),
  action(
    'schedule_check_in',
    { at: str, topic: { type: 'string', enum: CHECK_IN_TOPICS } },
    ['at', 'topic'],
  ),
  action('notify', { at: str, text: str, topic: { type: 'string', enum: CHECK_IN_TOPICS } }, ['text']),
  action('credit_workout', { workout: str, session: str, bonus: { type: 'boolean' }, why: str }, ['workout', 'why']),
  action(
    'commit',
    { what: str, by: str, measure: { type: 'string', enum: COMMIT_MEASURES }, target: int },
    ['what', 'by', 'measure', 'target'],
  ),
  action(
    'set_block',
    {
      start: str,
      weeks: int,
      goal: str,
      phases: {
        type: 'array',
        items: {
          type: 'object',
          properties: { weeks: int, name: str, focus: str },
          required: ['weeks', 'name', 'focus'],
          additionalProperties: false,
        },
      },
      retests: {
        type: 'array',
        items: {
          type: 'object',
          properties: { day: str, title: str, measure: { type: 'string', enum: MEASURES } },
          required: ['day', 'title', 'measure'],
          additionalProperties: false,
        },
      },
      why: str,
    },
    ['start', 'weeks', 'goal', 'phases', 'why'],
  ),
  action('record_retest', { retest: str, day: str, value: { type: 'number' } }, ['retest', 'day', 'value']),
  action('end_session', { why: str }, ['why']),
  action(
    'decide',
    { verdict: { type: 'string', enum: VERDICTS }, why: str, restSec: int },
    ['verdict', 'why'],
  ),
];

// What an app with train3 may be sent besides (coach-food-photos.md), its
// log_meal in place of the one above.
const FIGURES = { type: 'object', additionalProperties: { type: 'number' } };
const MEAL_ITEMS = {
  type: 'array',
  items: {
    type: 'object',
    properties: {
      food: str, name: str, amount: { type: 'number' }, unit: { type: 'string', enum: AMOUNT_UNITS }, nutrients: FIGURES,
    },
    required: ['amount', 'unit'],
    additionalProperties: false,
  },
};
const FOOD_ACTIONS = [
  action('log_meal', { day: str, time: str, text: str, items: MEAL_ITEMS }, ['day', 'text', 'items']),
  action('fix_meal', { meal: str, day: str, time: str, text: str, items: MEAL_ITEMS, remove: { type: 'boolean' } }, ['meal']),
  action(
    'save_food',
    {
      name: str, brand: str, unit: { type: 'string', enum: FOOD_UNITS }, basis: { type: 'number' }, nutrients: FIGURES,
      serving: { type: 'number' }, pack: { type: 'number' }, source: { type: 'string', enum: SOURCES }, photo: str,
    },
    ['name', 'unit', 'basis', 'nutrients', 'source'],
  ),
  action('note_photo', { photo: str, kind: { type: 'string', enum: PHOTO_KINDS }, note: str }, ['photo', 'kind', 'note']),
];
const typeOf = (a) => a.properties.type.const;
// log_meal for an app with train4, whose items may be a further one.
const LOG_MEAL4 = action('log_meal', {
  day: str, time: str, text: str,
  items: { ...MEAL_ITEMS, items: { ...MEAL_ITEMS.items, properties: { ...MEAL_ITEMS.items.properties, another: { type: 'boolean', enum: [true] } } } },
}, ['day', 'text', 'items']);
const ACTIONS3 = ACTIONS.flatMap((a) => (typeOf(a) === 'log_meal' ? FOOD_ACTIONS : [a]));
const ACTIONS4 = ACTIONS3.map((a) => (typeOf(a) === 'log_meal' ? LOG_MEAL4 : a));
// What an app with train6 may be sent besides.
const num = { type: 'number' };
const LOG_WEIGHT = action('log_weight', { kg: num, waistCm: num, neckCm: num, hipsCm: num, at: str }, ['kg']);
// A weigh-in's bounds, as lib/train/body/weigh_in.dart's.
const WEIGH_BOUNDS = { kg: [20, 400], waistCm: [40, 250], neckCm: [20, 80], hipsCm: [50, 250] };
const ACTIONS6_MORE = [
  action('mark_stale', { answers: { type: 'array', items: str }, why: str }, ['answers']),
  action(
    'log_habit',
    { habit: str, amount: num, day: str, time: str, another: { type: 'boolean', enum: [true] } },
    ['habit', 'amount', 'day'],
  ),
  LOG_WEIGHT,
];
const TRAIN6_TYPES = ACTIONS6_MORE.map(typeOf);
const ACTIONS6 = [...ACTIONS4, ...ACTIONS6_MORE];
// What an app with train7 may be sent besides (coach-kitchen.md).
const KITCHEN_ITEM = {
  name: str, amount: num, unit: { type: 'string', enum: KITCHEN_UNITS }, opened: { type: 'boolean', enum: [true] }, useBy: str,
};
const closed = (properties, required) => ({ type: 'object', properties, required, additionalProperties: false });
const PLANNED_MEAL = closed({
  slot: { type: 'string', enum: SLOTS },
  time: str,
  name: str,
  servings: int,
  leftover: str,
  per: closed({ kcal: num, proteinG: num, carbG: num, fatG: num, fibreG: num }, ['kcal', 'proteinG', 'carbG', 'fatG', 'fibreG']),
  minutes: int,
  ingredients: { type: 'array', items: closed({ name: str, amount: num, unit: { type: 'string', enum: INGREDIENT_UNITS } }, ['name', 'amount', 'unit']) },
  steps: { type: 'array', items: str },
}, ['slot', 'name']);
const ACTIONS7_MORE = [
  action('kitchen_set', {
    place: { type: 'string', enum: PLACES }, items: { type: 'array', items: closed(KITCHEN_ITEM, ['name']) },
  }, ['place', 'items']),
  action('kitchen_add', {
    items: { type: 'array', items: closed({ ...KITCHEN_ITEM, place: { type: 'string', enum: PLACES } }, ['name', 'place']) },
  }, ['items']),
  action('kitchen_use', {
    items: { type: 'array', items: closed({ item: str, amount: num, all: { type: 'boolean', enum: [true] } }, ['item']) },
    why: str,
  }, ['items']),
  action('set_meal_plan', {
    weekStart: str, kcal: int, why: str, avoid: { type: 'array', items: str },
    days: { type: 'array', items: closed({ day: str, kcal: int, offTarget: str, meals: { type: 'array', items: PLANNED_MEAL } }, ['day', 'meals']) },
  }, ['weekStart', 'kcal', 'why', 'days']),
];
const ACTIONS7 = [...ACTIONS6, ...ACTIONS7_MORE];
// train8: a plan's prices.
const PLAN_PRICES = { type: 'array', items: closed({ name: str, price: num }, ['name', 'price']) };
const ACTIONS8 = ACTIONS7.map((a) => (typeOf(a) !== 'set_meal_plan' ? a : {
  ...a, properties: { ...a.properties, prices: PRICES },
}));
// What an app with train8 may be sent besides in a household turn: a
// plan's portions and cook, and cooked.
const PORTION = closed({ servings: num, kcal: num, proteinG: num }, ['servings']);
const PLANNED_MEAL8 = {
  ...PLANNED_MEAL,
  properties: {
    ...PLANNED_MEAL.properties,
    cook: { type: 'string', enum: COOKS },
    portions: closed(Object.fromEntries(WHO.map((w) => [w, PORTION])), []),
  },
};
// train9 with children sent: each meal's children and childOnly.
const CHILD_PARTS = {
  children: { type: 'object', properties: Object.fromEntries(['c1', 'c2', 'c3', 'c4'].map((c) => [c, num])), additionalProperties: false },
  childOnly: { type: 'boolean', enum: [true] },
};
const withChildMeals = (actions) => actions.map((a) => (typeOf(a) !== 'set_meal_plan' ? a : {
  ...a,
  properties: {
    ...a.properties,
    days: {
      ...a.properties.days,
      items: {
        ...a.properties.days.items,
        properties: {
          ...a.properties.days.items.properties,
          meals: {
            ...a.properties.days.items.properties.meals,
            items: {
              ...a.properties.days.items.properties.meals.items,
              properties: { ...a.properties.days.items.properties.meals.items.properties, ...CHILD_PARTS },
            },
          },
        },
      },
    },
  },
}));
const ACTIONS8H = [
  ...ACTIONS8.filter((a) => typeOf(a) !== 'set_meal_plan'),
  action('set_meal_plan', {
    weekStart: str, kcal: int, partnerKcal: int, why: str, avoid: { type: 'array', items: str },
    days: { type: 'array', items: closed({ day: str, kcal: int, offTarget: str, meals: { type: 'array', items: PLANNED_MEAL8 } }, ['day', 'meals']) },
    prices: PLAN_PRICES,
  }, ['weekStart', 'kcal', 'why', 'days']),
  action('cooked', {
    slot: str,
    uses: { type: 'array', items: closed({ item: str, amount: num, all: { type: 'boolean', enum: [true] } }, ['item']) },
    why: str,
  }, ['slot']),
];

const ACTIONS9 = withChildMeals(ACTIONS8);
const ACTIONS9H = withChildMeals(ACTIONS8H);
// train10: never in FOOD_ACTIONS, whose tools every app with train3 has.
const SAVE_BATCH = action('save_batch', { name: str, items: MEAL_ITEMS, madeG: num, servings: int }, ['name', 'items']);

// What each tool is for, beside the prompt's rules.
const TOOL_WORDS = {
  set_week: 'Replace every session from today on in one Monday-to-Sunday week (weekStart is one of the two weeks the plan says it can write) with these. Open the plan guide first unless it came with the brief.',
  move_session: 'Move a session (by its ref) to another day.',
  skip_session: 'Skip a session: owed unless excused for illness, travel or injury.',
  swap_exercise: 'Swap one exercise variant for another of the same class in a session.',
  adjust_dose: 'Change one step of a session (its number in the plan: counted from 0 over warmup, groups, cooldown), or a group\'s rounds. bounds changes only the ranges it names (hr, kg, reps), each replaced whole; the step keeps the others.',
  log_meal: 'Log a meal they told you about: text up to 300 characters, a day up to 6 days back.',
  remember: 'Keep a note about them.',
  forget: 'Drop a stale memory note by id.',
  ask_intake: 'Ask them a follow-up question; it joins their intake.',
  commend: 'Commend something hard they did (at most once a week).',
  weekly_verdict: 'Grade a week that has ended or ends today.',
  write_off_owed: 'Write off an owed session.',
  suggest_purchase: 'Suggest something to buy, with a product page and price from your web search. The buying guide brings the search.',
  notify: 'Set a notification\'s words. With "at" (yyyy-MM-ddTHH:mm, 07:00 to 21:59, 15 minutes to 14 days ahead) a check-in at that time; without it, the notice they get after two days without a word, worth setting when you have something sharper to say than the app\'s plain one. It shows on their lock screen: one line in your voice, up to 120 characters, no digits, no links, no habit\'s name, nothing from Health.',
  credit_workout: 'Credit a Health workout (by id) against a planned session it replaced, or as bonus work.',
  commit: 'Hold them to something countable they said they would do by a day, today to 28 days ahead: 1 to 14 sessions or workouts, 10 to 1500 minutes, or 1 to 500 km; at most 5 open at once. Kept, it earns standing; broken, it costs 40 and stays on their record.',
  set_block: 'Set their multi-week training block: phases and dated re-tests. Replaces the current block.',
  record_retest: 'Record the result of a re-test in the block, by its id.',
  end_session: 'End the session under way now (only when the brief has one under Mid-session).',
  decide: 'Answer a broken session bound (only in a breach turn, exactly once): one verdict, why in a sentence they hear, restSec with rest.',
};

const FOOD_WORDS = {
  log_meal: 'Log what they ate: day up to 6 days back, text what they said (300 characters), items 1 to 12. An item is food (a saved food\'s name) with amount and unit, or, when it is not saved, name, amount, unit and nutrients: your estimate for that whole amount, keys as in save_food. A supplement they took is an item too, with kcal 0. The result gives the totals.',
  fix_meal: 'Correct a logged meal by its id (e1): give only what changes (items replaces them all), or remove: true.',
  save_food: `Save a food by name, replacing one of that name. nutrients are the figures for basis g or ml of it: 100 from a per-100 column, else the serving the label prints them for. Keys, each in the unit it ends in: ${KEYS.join(', ')}; or, as the label prints it, kj, sodiumMg, totalCarbG (US Total Carbohydrate, fibre included), abv (% vol). serving and pack are sizes in the food's unit. photo is the label's id.`,
  note_photo: 'Say what a photo shows, for their album: 120 characters.',
  see_photos: 'See up to 4 photos from their album again, by id. Call it before anything else in the turn, and only when the words about a photo are not enough.',
};

const WORDS6 = {
  mark_stale: 'Mark intake answers out of date, by the ids the intake gives (1 to 12 answered ones): their questions come back on their "bring up to date" card and they are told so, while each answer stands until they give a new one. For an answer old enough, or that what they have told you since contradicts; not for one you could simply ask about in the chat. Say in your message why.',
  log_habit: 'Log an entry on one of their habits, by its name as the habits list gives it: amount in its unit, day up to 6 days back, time HH:mm when they said. Only while you can see their habits. Food and drink go through log_meal, which counts them on their habits already; this is for the rest (a late night, a cigarette), or a habit entry they ask for by name. another: true when they say it is one more of something they logged already; else it takes their own entry of that habit within 2 hours, so it counts once.',
  log_weight: 'Log a weigh-in they tell you: kg, 20 to 400 (convert pounds or stones), and waistCm, neckCm and hipsCm only when they give a tape measurement. at is when they weighed (yyyy-MM-ddTHH:mm, up to 6 days back), left out for just now.',
};

const WORDS7 = {
  kitchen_set: 'Record everything in one place of their kitchen, replacing what it held: only from a photo of the whole place, or when they say it is everything (else kitchen_add). Each item: name as they would say it; amount with unit (g, ml, or item for a count), a rough judgement, left out when you cannot tell; opened: true and useBy (yyyy-MM-dd) only when the photo shows them. Up to 80 items; none for an empty place.',
  kitchen_add: 'Add items to their kitchen, each with its place (fridge, freezer or cupboard): from a photo of part of a place, shopping, or their words. An item of that name already in that place takes the new amount, added when the unit is the same.',
  kitchen_use: 'Take what they used out of their kitchen, by the ids the kitchen list gives: amount in that item\'s own unit, or all: true when it is used up; an item with no amount takes only all. A leftover meal uses nothing.',
  set_meal_plan: 'Plan their meals for one Monday-to-Sunday week, this one (today on) or next. kcal: the day\'s energy target you worked out, why: how, in a sentence. avoid: what they avoid or are allergic to, as plain food terms. Each day lists the meals they eat: cooked, {slot, time HH:mm, name, servings the recipe makes, per (one serving: kcal, proteinG, carbG, fatG, fibreG), minutes active, ingredients for the whole recipe (g, ml, item, tsp or tbsp), steps: 3 to 6 of a few words}; or eaten from a dish cooked earlier that week, {slot, time, name, leftover: the day it was cooked}. Write each recipe once: a meal eaten on several days (the same breakfast, a batch dish) is one cooked meal with servings for every day, and a leftover on each later day; about 8 recipes a week at most. offTarget on a day not held to the targets (a meal out, a fast day). Open the kitchen guide first. The result gives each day\'s totals.',
};

const WORDS8 = {
  set_meal_plan: `${WORDS7.set_meal_plan} prices: your estimate of what buying each thing costs for the week, in the currency the shopping line names, from usual supermarket prices you know (UK ones for GBP): whole packs, each thing once however many meals use it, nothing for what the kitchen already holds enough of, nor spoonfuls or water. Required for everything they buy when they set a budget. The result adds them up.`,
};
const WORDS8H = {
  kitchen_use: `${WORDS7.kitchen_use} In a household the ids are the shared kitchen's (k1, k2).`,
  set_meal_plan: `${WORDS8.set_meal_plan} In a household (the request has household) the plan is both people's: kcal is theirs and partnerKcal the partner's, days take no kcal of their own, and every meal has portions, the servings each eats ({you: {servings: 1.5}, partner: {servings: 1}}, in quarters, a person left out or 0 when they do not eat it; the app works out each portion's kcal and protein); cook on a cooked meal says who cooks it (you, partner or both). Servings eaten of a dish, its leftovers included, never pass what it makes. The result gives each person's totals.`,
  cooked: 'In a household, mark a planned meal cooked by its ref in the plan (s1), taking what it used out of the shared kitchen in the same step: uses as kitchen_use\'s items, by the kitchen\'s ids (k1). Refused as already_cooked when either coach marked it; then take nothing out. Not for a leftover meal.',
};

const WORDS9 = {
  set_meal_plan: ' children: each child who eats a meal, by handle, with their servings of the recipe ({c1: 0.25}, a quarter to 4 in quarters); childOnly: true on a meal or snack only the children eat (it takes no portions and is no meal of the adults\'). A child who eats from the plan has at least 3 meals a day, and exactly the snacks a day their line gives, in the snack slot. The kitchen guide says what the checks refuse on a child\'s plate.',
};

const WORDS10 = {
  save_batch: `Save a batch they cooked as a food by name, the dish and the day ("Chilli, 14 Dec"), replacing one of that name. items 1 to ${MAX_BATCH_ITEMS}: what went into the pot, each as in log_meal: food (a saved food's name) with amount and unit, or, when it is not saved, name, amount, unit and nutrients, your estimate for that whole amount, with kcal, proteinG, carbG, fatG and fibreG at least, 0 where it has none. madeG: what the whole batch weighed cooked, servings: the portions it made (1 to ${MAX_SERVINGS}); one or both. The app adds the items up and divides by what it made; the result gives the figures, so work out none yourself. Then kitchen_use what went in, by the kitchen list's ids, and kitchen_add the batch under its name with its cooked weight (fridge unless they say freezer). A portion later is a log_meal of it.`,
};

const FOOD_WORDS4 = {
  ...FOOD_WORDS,
  log_meal: `${FOOD_WORDS.log_meal} another: true on an item when they say it is one more of something logged already.`,
};

const DEFS = { zone: ZONE, range: RANGE, bounds: BOUNDS, step: STEP, session: SESSION };

// $ref resolved: a tool's schema stands alone.
function inline(schema, defs) {
  if (Array.isArray(schema)) return schema.map((s) => inline(s, defs));
  if (!isObject(schema)) return schema;
  if (typeof schema.$ref === 'string') return inline(defs[schema.$ref.split('/').pop()], defs);
  return Object.fromEntries(Object.entries(schema).map(([k, v]) => [k, inline(v, defs)]));
}

// One tool per action the model may take, the three it reads with
// (coach/guides.js).
// Never strict: the set_week grammar is the one the API refused as too large.
// The list is the same every turn for an app's caps, so it caches with the
// system prompt.
const actionTools = (actions, words) => actions.filter((a) => words[typeOf(a)]).map((a) => {
  const name = typeOf(a);
  const { type: _type, ...properties } = a.properties;
  return {
    name,
    description: words[name],
    input_schema: inline(
      {
        type: 'object',
        properties,
        required: a.required.filter((k) => k !== 'type'),
        additionalProperties: false,
      },
      DEFS,
    ),
  };
});
const TOOLS = [
  ...actionTools(ACTIONS, TOOL_WORDS),
  ...readTools([]),
];
// Only while a guide that searches is open (Reading.searches): its definition
// is 2,500 tokens, twice that when called from code instead of directly.
const SEARCH_TOOL = { type: 'web_search_20260209', name: 'web_search', max_uses: MAX_SEARCHES, allowed_callers: ['direct'] };

const SEE_PHOTOS = {
  name: 'see_photos',
  description: FOOD_WORDS.see_photos,
  input_schema: { type: 'object', properties: { photos: { type: 'array', items: str } }, required: ['photos'], additionalProperties: false },
};
const TOOLS3 = [...actionTools(ACTIONS3, { ...TOOL_WORDS, ...FOOD_WORDS }), ...readTools(['train3']), SEE_PHOTOS];
const TOOLS4 = [...actionTools(ACTIONS4, { ...TOOL_WORDS, ...FOOD_WORDS4 }), ...readTools(['train3', 'train4']), SEE_PHOTOS];
// An app with train6 but not train4 is no build there is.
const TOOLS6 = [...actionTools(ACTIONS6, { ...TOOL_WORDS, ...FOOD_WORDS4, ...WORDS6 }), ...readTools(['train3', 'train4']), SEE_PHOTOS];
const TOOLS7 = [
  ...actionTools(ACTIONS7, { ...TOOL_WORDS, ...FOOD_WORDS4, ...WORDS6, ...WORDS7 }), ...readTools(['train3', 'train4', 'train5', 'train7']), SEE_PHOTOS,
];
const TOOLS8 = [
  ...actionTools(ACTIONS8, { ...TOOL_WORDS, ...FOOD_WORDS4, ...WORDS6, ...WORDS7, ...WORDS8 }),
  ...readTools(['train3', 'train4', 'train5', 'train7']), SEE_PHOTOS,
];
const TOOLS8H = [
  ...actionTools(ACTIONS8H, { ...TOOL_WORDS, ...FOOD_WORDS4, ...WORDS6, ...WORDS7, ...WORDS8, ...WORDS8H }),
  ...readTools(['train3', 'train4', 'train5', 'train7', 'train8']), SEE_PHOTOS,
];
const words9 = (words) => ({ ...words, set_meal_plan: `${words.set_meal_plan}${WORDS9.set_meal_plan}` });
const TOOLS9 = [
  ...actionTools(ACTIONS9, words9({ ...TOOL_WORDS, ...FOOD_WORDS4, ...WORDS6, ...WORDS7, ...WORDS8 })),
  ...readTools(['train3', 'train4', 'train5', 'train7']), SEE_PHOTOS,
];
const TOOLS9H = [
  ...actionTools(ACTIONS9H, words9({ ...TOOL_WORDS, ...FOOD_WORDS4, ...WORDS6, ...WORDS7, ...WORDS8, ...WORDS8H })),
  ...readTools(['train3', 'train4', 'train5', 'train7', 'train8']), SEE_PHOTOS,
];
const BATCH_TOOL = actionTools([SAVE_BATCH], WORDS10)[0];
// A household's tools only in a household turn: train8 is in every new
// build's caps, and a person in none is offered nothing of it.
const toolsFor = (input) => (train10(input) ? [...toolsBefore10(input), BATCH_TOOL] : toolsBefore10(input));
const toolsBefore10 = (input) => (train4(input) && train6(input) && withChildren(input) && input.household != null ? TOOLS9H
  : train4(input) && train6(input) && withChildren(input) ? TOOLS9
  : train4(input) && train6(input) && train8(input) && input.household != null ? TOOLS8H
  : train4(input) && train6(input) && train8(input) ? TOOLS8
    : train4(input) && train6(input) && train7(input) ? TOOLS7
      : train4(input) && train6(input) ? TOOLS6 : train4(input) ? TOOLS4 : train3(input) ? TOOLS3 : TOOLS);

// The reply's shape as a JSON schema: a union of one closed object per
// action. Not sent (messageRequest says why); kept as the shape's one
// statement, which the prompt's reply format follows.
const REPLY_SCHEMA = {
  type: 'object',
  $defs: DEFS,
  properties: {
    message: { type: 'string' },
    actions: { type: 'array', items: { anyOf: ACTIONS9H } },
  },
  required: ['message', 'actions'],
  additionalProperties: false,
};

// -------------------------------------------------------- the request's shape

const TRIGGERS = [
  'message', 'afterSession', 'weekStart', 'verdictDue', 'quiet', 'checkIn', 'intakeDone', 'retry', 'breach',
];
const KINDS = ['walk', 'easy', 'intervals', 'strength', 'snack', 'rest'];
const WEEKDAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;
const STAMP = /^\d{4}-\d{2}-\d{2} ([01]\d|2[0-3]):[0-5]\d$/;
const REF = /^\d{4}-\d{2}-\d{2}\/\d{1,2}$/;
const BUSY_STAMP = /^\d{4}-\d{2}-\d{2}T([01]\d|2[0-3]):[0-5]\d$/;
const VARIANT = /^[a-z][a-z0-9]*(?:-[a-z0-9]+)*$/;
const CAP = /^[a-z0-9]{1,16}$/;
// A mood vocabulary id (docs/design/mood/vocabulary.json): a word or a family.
const MOOD_WORD = /^[a-z]{1,40}$/;
const CONTROL = /[\p{Cc}\p{Cf}]/u;
const LINE_CONTROL = /[\p{Cf}\u0000-\u0009\u000B-\u001F\u007F]/u;
const LINK = /https?:\/\/|www\./i;

// A tiny schema language for what the device may send: every object lists
// its keys, and any other key refuses the whole request.
const S = {
  str: (max, { lines = false, pattern = null } = {}) => ({ t: 'str', max, lines, pattern }),
  oneOf: (values) => ({ t: 'enum', values }),
  int: (min, max) => ({ t: 'int', min, max }),
  num: (min, max) => ({ t: 'num', min, max }),
  bool: () => ({ t: 'bool' }),
  arr: (of, max) => ({ t: 'arr', of, max }),
  obj: (keys, required = []) => ({ t: 'obj', keys, required }),
  opt: (spec) => ({ ...spec, nullable: true }),
  either: (...specs) => ({ t: 'either', specs }),
};

const ZONE_IN = S.obj({ type: S.oneOf(['hr', 'rpe', 'rir']), low: S.int(0, 100), high: S.int(0, 100) }, [
  'type', 'low', 'high',
]);
const RANGE_IN = (min, max, of = S.num) => S.obj({ low: of(min, max), high: of(min, max) });
const BOUNDS_IN = S.obj({ hr: RANGE_IN(40, 110, S.int), kg: RANGE_IN(0, 500), reps: RANGE_IN(0, 100, S.int) });
const STEP_IN = S.obj(
  {
    variant: S.str(40, { pattern: VARIANT }),
    name: S.str(60),
    sets: S.int(1, 6),
    reps: S.str(12),
    kg: S.num(0.5, 500),
    restSec: S.int(0, 600),
    seconds: S.int(1, MAX_SECONDS),
    zone: ZONE_IN,
    bounds: BOUNDS_IN,
    moves: S.arr(S.obj({ id: S.str(40, { pattern: VARIANT }), seconds: S.int(10, 600) }, ['id', 'seconds']), 8),
    cue: S.str(120),
  },
  ['variant'],
);
const SPEC_IN = S.obj(
  {
    kind: S.oneOf(KINDS),
    title: S.str(60),
    warmup: S.arr(STEP_IN, 8),
    groups: S.arr(S.obj({ rounds: S.int(1, 12), steps: S.arr(STEP_IN, 16) }, ['steps']), 12),
    cooldown: S.arr(STEP_IN, 8),
    hrStop: S.int(60, 115),
    why: S.str(300, { lines: true }),
  },
  ['kind', 'title', 'groups'],
);
const BPM = S.num(30, 240);
const SET_IN = S.obj(
  { step: S.int(0, 19), reps: S.int(0, 500), kg: S.num(0, 1000), seconds: S.int(1, 3600) },
  ['step'],
);
// The session under way, when the turn is asked from inside the player.
const LIVE_IN = S.obj(
  {
    ref: S.str(14, { pattern: REF }),
    spec: SPEC_IN,
    step: S.int(0, 19),
    variant: S.str(40, { pattern: VARIANT }),
    round: S.int(1, 12),
    rounds: S.int(1, 12),
    set: S.int(1, 6),
    // The step's set count (every app), or this session's confirmed sets
    // (Train 2 names the list sets too).
    sets: S.either(S.int(1, 6), S.arr(SET_IN, 24)),
    side: S.int(1, 2),
    state: S.oneOf(['ready', 'working', 'resting', 'paused', 'finished']),
    elapsedSec: S.int(0, 36000),
    done: S.arr(S.obj({ step: S.int(0, 19), sets: S.int(0, 72) }, ['step', 'sets']), 20),
    hr: S.obj({ now: BPM, mean30: BPM, peak: BPM, max: S.num(100, 240), series: S.arr(S.int(30, 240), 60) }),
    breach: S.obj(
      {
        kind: S.oneOf(BREACH_KINDS),
        step: S.int(0, 19),
        value: S.num(0, 1000),
        low: S.num(0, 1000),
        high: S.num(0, 1000),
        count: S.int(1, 20),
      },
      ['kind', 'step', 'value', 'count'],
    ),
  },
  ['ref', 'spec', 'step', 'state'],
);
const PAIR = (a, b) => S.obj({ [a]: S.opt(S.num(0, 100000)), [b]: S.opt(S.num(0, 100000)) });
const SERIES = S.arr(S.obj({ date: S.str(10, { pattern: DAY }), value: S.num(0, 1000000) }, ['date', 'value']), 14);

const LOADS_IN = S.arr(S.num(0.5, 200), 40);
const FEELS = ['easy', 'right', 'hard'];
const PAIN_PLACES = [
  'neck', 'shoulder', 'elbow', 'wrist', 'upperBack', 'lowerBack', 'hip', 'knee', 'ankle', 'foot',
];
const BLOCKERS = [
  'time', 'energy', 'sleep', 'stress', 'kit', 'space', 'motivation', 'soreness', 'illness', 'weather',
];

const TOTALS_IN = S.obj(Object.fromEntries(KEYS.map((k) => [k, S.num(0, 1e9)])));
const SHARES_IN = S.obj(Object.fromEntries(KEYS.map((k) => [k, S.num(0, 1)])));
// [more]: the keys only an app with train4 sends.
const FOOD_DAY_IN = (more) => S.obj({ date: S.str(10, { pattern: DAY }), totals: TOTALS_IN, known: SHARES_IN, ...more.day }, ['date', 'totals']);
const AMOUNT_IN = S.num(0, 5000);
const FOOD_IN = (more = {}) => S.obj(
  {
    today: FOOD_DAY_IN(more),
    days: S.arr(FOOD_DAY_IN(more), 7),
    meals: S.arr(
      S.obj(
        {
          id: S.str(4, { pattern: MEAL_ID }),
          day: S.str(10, { pattern: DAY }),
          time: S.str(5, { pattern: TIME }),
          text: S.str(300),
          items: S.arr(
            S.obj(
              {
                name: S.str(60),
                amount: AMOUNT_IN,
                unit: S.oneOf(AMOUNT_UNITS),
                est: S.bool(),
                kcal: S.num(0, 1e6),
                proteinG: S.num(0, 1e6),
                ...more.item,
              },
              ['name', 'amount', 'unit', 'est'],
            ),
            12,
          ),
        },
        ['id', 'day', 'text', 'items'],
      ),
      60,
    ),
    foods: S.arr(
      S.obj(
        {
          name: S.str(60),
          brand: S.str(40),
          unit: S.oneOf(FOOD_UNITS),
          per100: TOTALS_IN,
          serving: AMOUNT_IN,
          pack: AMOUNT_IN,
          source: S.oneOf(SOURCES),
          // train10.
          batch: S.obj({
            madeG: S.num(0, 5000),
            servings: S.int(1, MAX_SERVINGS),
            items: S.arr(S.obj({ name: S.str(60), amount: AMOUNT_IN, unit: S.oneOf(AMOUNT_UNITS) }, ['name', 'amount', 'unit']), MAX_BATCH_ITEMS),
          }),
        },
        ['name', 'unit', 'per100', 'source'],
      ),
      80,
    ),
    ...more.food,
  },
  ['today', 'days', 'meals', 'foods'],
);
const FOOD4_IN = FOOD_IN({
  food: { new: S.arr(S.str(4, { pattern: MEAL_ID }), 60) },
  day: { partial: S.oneOf([true]) },
  item: { tap: S.oneOf([true]), caffeineMg: S.num(0, 1e6), alcoholG: S.num(0, 1e6), creatineG: S.num(0, 1e6) },
});
const ALBUM_KEYS = {
  id: S.str(7, { pattern: PHOTO_ID }),
  day: S.str(10, { pattern: DAY }),
  kind: S.oneOf(PHOTO_KINDS),
  note: S.str(120),
};

// Weigh-ins, the weeks' means and body-fat estimates (train6).
const WEIGH_IN = S.obj(
  {
    at: S.str(16, { pattern: BUSY_STAMP }),
    kg: S.num(20, 400),
    waistCm: S.num(40, 250),
    neckCm: S.num(20, 80),
    hipsCm: S.num(50, 250),
  },
  ['at', 'kg'],
);
const BODY_IN = S.obj({
  weighIns: S.arr(WEIGH_IN, 8),
  weeks: S.arr(
    S.obj({ weekStart: S.str(10, { pattern: DAY }), meanKg: S.num(20, 400), count: S.int(1, 100) }, ['weekStart', 'meanKg']),
    12,
  ),
  fat: S.arr(
    S.obj({ pct: S.num(2, 60), date: S.str(10, { pattern: DAY }), method: S.oneOf(['tape', 'scale']) }, ['pct', 'date', 'method']),
    2,
  ),
});

// The children a turn may name (train9).
const CHILD_REFS = ['c1', 'c2', 'c3', 'c4'];
const PLANT_DRINKS = ['oat', 'soya', 'pea', 'coconut', 'almond', 'hemp', 'other'];
// One child as the parent recorded them (coach-kitchen.md, "Children"): age
// in months, never a date of birth; a name only when the parent chose to
// send it.
const DEPENDENT_IN = S.obj({
  ref: S.oneOf(CHILD_REFS),
  name: S.str(40),
  ageMonths: S.int(0, 215),
  eats: S.bool(),
  allergies: S.arr(S.obj({
    name: S.str(40),
    kind: S.oneOf(['ige', 'non_ige', 'unknown']),
    aliases: S.arr(S.str(40), 20),
  }, ['name']), 12),
  mayContain: S.oneOf(['avoid', 'allow', 'ask']),
  soya: S.bool(),
  bakedMilk: S.bool(),
  ladder: S.obj({ step: S.int(0, 6), at: S.str(10, { pattern: DAY }), by: S.oneOf(['dietitian', 'doctor', 'parent']) }, ['step']),
  mainMilk: S.obj({
    kind: S.oneOf(['breast', 'formula', 'plant', 'cows', 'none']),
    formula: S.str(40),
    ml: S.int(0, 1500),
    plant: S.oneOf(PLANT_DRINKS),
  }, ['kind']),
  supplements: S.arr(S.str(40), 6),
  texture: S.oneOf(['smooth', 'mashed', 'soft', 'family']),
  dislikes: S.str(200),
  notes: S.str(300),
  checked: S.arr(S.str(60), 30),
  snacks: S.int(0, 2),
}, ['ref', 'ageMonths', 'eats']);

// The kitchen, the meal guide's targets and the stored plans (train7).
const KITCHEN_PER = S.obj(
  { kcal: S.num(0, 2500), proteinG: S.num(0, 300), carbG: S.num(0, 500), fatG: S.num(0, 300), fibreG: S.num(0, 100) },
  ['kcal', 'proteinG', 'carbG', 'fatG', 'fibreG'],
);
const KITCHEN_ITEM_IN = {
  name: S.str(60),
  place: S.oneOf(PLACES),
  amount: S.num(0, 100000),
  unit: S.oneOf(KITCHEN_UNITS),
  opened: S.oneOf([true]),
  useBy: S.str(10, { pattern: DAY }),
  day: S.str(10, { pattern: DAY }),
};
const PLANNED_MEAL_IN = {
  slot: S.oneOf(SLOTS),
  time: S.str(5, { pattern: TIME }),
  name: S.str(60),
  servings: S.int(1, 24),
  leftover: S.str(10, { pattern: DAY }),
  per: KITCHEN_PER,
  minutes: S.int(0, 240),
  ingredients: S.arr(S.obj({ name: S.str(60), amount: S.num(0, 5000), unit: S.oneOf(INGREDIENT_UNITS) }, ['name', 'amount', 'unit']), 15),
  // train9: each child's servings, and whether only the children eat it.
  children: S.obj(Object.fromEntries(CHILD_REFS.map((c) => [c, S.num(0.25, CHILD_MAX)]))),
  childOnly: S.oneOf([true]),
};
// A stored plan as the coach reads it, [plan] and [meal] the keys a
// household's adds.
const planIn = (plan = {}, meal = {}) => S.obj({
  weekStart: S.str(10, { pattern: DAY }),
  kcal: S.int(1200, 6000),
  avoid: S.arr(S.str(40), 20),
  ...plan,
  days: S.arr(S.obj({
    day: S.str(10, { pattern: DAY }),
    kcal: S.int(1200, 6000),
    offTarget: S.str(200),
    meals: S.arr(S.obj({ ...PLANNED_MEAL_IN, ...meal }, ['slot', 'name']), 8),
  }, ['day', 'meals']), 7),
}, ['weekStart', 'kcal', 'days']);
const TARGETS_IN = {
  proteinLowG: S.int(0, 1000), proteinAimLowG: S.int(0, 1000), proteinAimHighG: S.int(0, 1000),
  fatLowG: S.int(0, 1000), fatHighG: S.int(0, 1000), meals: S.int(1, 8),
};
const TARGETS_REQUIRED = ['proteinLowG', 'proteinAimLowG', 'proteinAimHighG', 'fatLowG', 'fatHighG'];
const KITCHEN_IN = S.obj({
  targets: S.obj(TARGETS_IN, TARGETS_REQUIRED),
  items: S.arr(S.obj({ id: S.str(6, { pattern: /^i\d{1,5}$/ }), ...KITCHEN_ITEM_IN }, ['id', 'name', 'place']), 300),
  plans: S.arr(planIn(), 2),
}, ['targets']);

// A household member's shared summary (docs/design/household.md): each part
// present only while their switch for it is on.
const SUMMARY_IN = S.obj({
  name: S.str(40),
  diet: S.obj({ way: S.str(40), pattern: S.str(80), meals: S.int(1, 8), avoid: S.str(300), dairyFree: S.oneOf([true]) }),
  targets: S.obj({ ...TARGETS_IN, kcal: S.int(1200, 6000) }, TARGETS_REQUIRED),
  cooking: S.obj({
    share: S.int(1, 5), skill: S.str(80), weekday: S.str(40), weekend: S.str(40), kit: S.arr(S.str(40), 8), leftovers: S.str(80),
  }),
  at: S.str(10, { pattern: DAY }),
}, ['at']);
const PRICES_IN = S.arr(S.obj({ name: S.str(60), price: S.num(0, 500) }, ['name', 'price']), 60);
const CURRENCY_IN = S.str(3, { pattern: /^[A-Z]{3}$/ });
const PORTION_IN = S.obj({ servings: S.num(0, 12), kcal: S.num(0, 30000), proteinG: S.num(0, 3600) }, ['servings', 'kcal', 'proteinG']);
const KITCHEN_REF = /^k\d{1,5}$/;
// The household's shared kitchen and plans (train8), in place of
// kitchen.items and kitchen.plans, the partner's summary and the last 48
// hours of uses. No member's uid: k<n> and s<n> are the request's handles.
const HOUSEHOLD_IN = S.obj({
  partner: SUMMARY_IN,
  you: SUMMARY_IN,
  kitchen: S.arr(S.obj({ ref: S.str(6, { pattern: KITCHEN_REF }), ...KITCHEN_ITEM_IN }, ['ref', 'name', 'place']), 300),
  plans: S.arr(planIn({ partnerKcal: S.int(1200, 6000), prices: PRICES_IN, currency: CURRENCY_IN }, {
    ref: S.str(5, { pattern: /^s\d{1,4}$/ }),
    cook: S.oneOf(COOKS),
    portions: S.obj({ you: PORTION_IN, partner: PORTION_IN }),
    cooked: S.oneOf([true]),
  }), 2),
  recentUses: S.arr(S.obj({
    item: S.str(6, { pattern: KITCHEN_REF }),
    name: S.str(60),
    amount: S.num(0, 100000),
    unit: S.oneOf(KITCHEN_UNITS),
    all: S.oneOf([true]),
    dish: S.str(60),
    by: S.oneOf(WHO),
    at: S.str(16, { pattern: /^\d{4}-\d{2}-\d{2} ([01]\d|2[0-3]):[0-5]\d$/ }),
  }, ['name', 'by', 'at']), 40),
});
// train8: the person's buying level, budget and currency, and a stored plan's prices.
const KITCHEN8_IN = {
  ...KITCHEN_IN,
  keys: {
    ...KITCHEN_IN.keys,
    currency: CURRENCY_IN,
    buying: S.oneOf(BUYING),
    budget: S.num(1, 10000),
    plans: {
      ...KITCHEN_IN.keys.plans,
      of: { ...KITCHEN_IN.keys.plans.of, keys: { ...KITCHEN_IN.keys.plans.of.keys, prices: PRICES_IN, currency: CURRENCY_IN } },
    },
  },
};

// Food shopping's weekly totals, numbers only (train7; data-model.md, "Food
// spend"): never a shop's name, note or day.
const SPEND_IN = S.obj({
  currency: S.str(3, { pattern: /^[A-Z]{3}$/ }),
  weeks: S.arr(S.obj({ weekStart: S.str(10, { pattern: DAY }), total: S.num(0, 1000000) }, ['weekStart', 'total']), 4),
  thisWeek: S.num(0, 1000000),
  budget: S.num(0, 1000000),
}, ['currency', 'weeks']);

// Each day's mood as the app summed it (train11): counts, two means from
// the vocabulary's coordinates and vocabulary ids, never a time or a tag.
const MOOD_IN = S.obj({
  days: S.arr(
    S.obj(
      {
        date: S.str(10, { pattern: DAY }),
        logs: S.int(1, 200),
        pleasantness: S.num(-1, 1),
        energy: S.num(-1, 1),
        words: S.arr(S.str(40, { pattern: MOOD_WORD }), 3),
        prompted: S.num(0, 1),
      },
      ['date', 'logs', 'words', 'prompted'],
    ),
    14,
  ),
}, ['days']);

const REQUEST = S.obj(
  {
    v: S.int(1, 1),
    caps: S.arr(S.str(16, { pattern: CAP }), 12),
    triggers: S.arr(S.oneOf(TRIGGERS), 4),
    retryOf: S.oneOf(TRIGGERS),
    text: S.str(1000, { lines: true }),
    checkInTopic: S.oneOf(CHECK_IN_TOPICS),
    now: S.obj(
      { date: S.str(10, { pattern: DAY }), weekday: S.oneOf(WEEKDAYS), time: S.str(5, { pattern: TIME }) },
      ['date', 'weekday', 'time'],
    ),
    profile: S.obj({
      age: S.int(10, 110),
      bodyKg: S.num(20, 400),
      restingHr: S.int(20, 150),
      weekdays: S.arr(S.oneOf(WEEKDAYS), 7),
      time: S.str(5, { pattern: TIME }),
      kit: S.arr(S.str(40), 12),
      cardio: S.str(40),
      week: S.int(1, 52),
      weeks: S.int(1, 52),
      loads: S.obj({ db: LOADS_IN, db2: LOADS_IN, kb: LOADS_IN }),
    }),
    intake: S.obj({
      answers: S.arr(
        S.obj(
          {
            id: S.str(40),
            section: S.oneOf(SECTIONS),
            q: S.str(200),
            a: S.str(1000, { lines: true }),
            skipped: S.bool(),
          },
          ['id', 'section'],
        ),
        160,
      ),
      coachQuestions: S.arr(
        S.obj(
          {
            id: S.str(8),
            section: S.oneOf(SECTIONS),
            q: S.str(200),
            state: S.oneOf(['open', 'answered', 'skipped']),
          },
          ['id', 'section', 'q', 'state'],
        ),
        40,
      ),
      finished: S.bool(),
      reaskDue: S.bool(),
    }),
    memory: S.arr(
      S.obj(
        { id: S.str(8), topic: S.oneOf(MEMORY_TOPICS), note: S.str(200), at: S.str(10, { pattern: DAY }) },
        ['id', 'topic', 'note'],
      ),
      80,
    ),
    plan: S.obj({
      lighterWeek: S.bool(),
      runsPlan: S.bool(),
      readiness: S.oneOf(['go', 'easy', 'rest']),
      weekStarts: S.arr(S.str(10, { pattern: DAY }), 2),
      authored: S.obj({ thisWeek: S.bool(), nextWeek: S.bool() }),
      days: S.arr(
        S.obj(
          {
            date: S.str(10, { pattern: DAY }),
            weekday: S.oneOf(WEEKDAYS),
            sessions: S.arr(
              S.obj(
                {
                  ref: S.str(14, { pattern: REF }),
                  key: S.str(60),
                  title: S.str(60),
                  kind: S.oneOf(KINDS),
                  minutes: S.int(0, 600),
                  logged: S.bool(),
                  spec: SPEC_IN,
                },
                ['ref', 'title', 'kind'],
              ),
              4,
            ),
          },
          ['date', 'sessions'],
        ),
        14,
      ),
    }),
    logs: S.arr(
      S.obj(
        {
          ref: S.str(14, { pattern: REF }),
          day: S.str(10, { pattern: DAY }),
          title: S.str(60),
          kind: S.oneOf(KINDS),
          outcome: S.oneOf(['done', 'partial', 'skipped']),
          effort: S.int(6, 20),
          after: S.str(20),
          nextDay: S.str(20),
          note: S.str(500, { lines: true }),
          minutes: S.int(0, 600),
          makesUp: S.str(14, { pattern: REF }),
          spec: SPEC_IN,
          results: S.arr(
            S.obj({ step: S.int(0, 19), reps: S.int(0, 500), kg: S.num(0, 1000), seconds: S.int(1, 3600) }, ['step']),
            24,
          ),
          heart: S.obj(
            {
              minutes: S.int(1, 600),
              avgBpm: S.int(30, 250),
              maxBpm: S.int(30, 250),
              belowMin: S.int(0, 600),
              inMin: S.int(0, 600),
              aboveMin: S.int(0, 600),
            },
            ['minutes', 'avgBpm', 'maxBpm'],
          ),
          feedback: S.obj({
            enjoy: S.int(1, 5),
            load: S.oneOf(FEELS),
            steps: S.arr(S.obj({ step: S.int(0, 19), feel: S.oneOf([...FEELS, 'pain']) }, ['step', 'feel']), 12),
            pain: S.arr(S.oneOf(PAIN_PLACES), 6),
            blockers: S.arr(S.oneOf(BLOCKERS), 6),
            next: S.oneOf(['more', 'same', 'less']),
          }),
          breaches: S.arr(
            S.obj(
              {
                kind: S.oneOf(BREACH_KINDS),
                step: S.int(0, 19),
                value: S.num(0, 1000),
                verdict: S.oneOf(VERDICTS),
                by: S.oneOf(['coach', 'device']),
              },
              ['kind', 'step', 'verdict', 'by'],
            ),
            8,
          ),
        },
        ['day', 'title', 'outcome'],
      ),
      60,
    ),
    ledger: S.arr(
      S.obj(
        {
          ref: S.str(14, { pattern: REF }),
          title: S.str(60),
          status: S.oneOf(['kept', 'partial', 'missed', 'owed', 'excused', 'writtenOff', 'madeUp']),
          why: S.str(200),
        },
        ['ref', 'status'],
      ),
      200,
    ),
    stats: S.opt(
      S.obj({
        points: S.int(0, 1000),
        level: S.str(40),
        changeThisWeek: S.int(-1000, 1000),
        streak: S.int(0, 10000),
        longestStreak: S.int(0, 10000),
        sessionsThisWeek: S.int(0, 100),
        sessionsLastWeek: S.int(0, 100),
        minutesThisWeek: S.int(0, 10000),
        minutesLastWeek: S.int(0, 10000),
        doneShare4Weeks: S.num(0, 1),
        owed: S.int(0, 1000),
        moves14Days: S.int(0, 1000),
        medals14Days: S.arr(S.str(60), 20),
        nextMedals: S.arr(S.obj({ id: S.str(60), title: S.str(60), progress: S.str(60) }, ['id']), 2),
      }),
    ),
    records: S.obj({
      verdicts: S.arr(S.obj({ week: S.str(10, { pattern: DAY }), grade: S.oneOf(['A', 'B', 'C', 'D', 'F']) }), 8),
      commendations: S.arr(S.str(60), 4),
      purchases: S.arr(
        S.obj(
          {
            id: S.str(8),
            item: S.str(80),
            costLow: S.int(0, 100000),
            costHigh: S.int(0, 100000),
            currency: S.str(3),
            status: S.oneOf(['open', 'bought', 'declined']),
          },
          ['id', 'item'],
        ),
        30,
      ),
      checkIns: S.arr(
        S.obj({ at: S.str(16), topic: S.oneOf(CHECK_IN_TOPICS) }, ['at', 'topic']),
        3,
      ),
    }),
    meals: S.obj({
      recent: S.arr(
        S.obj(
          {
            day: S.str(10, { pattern: DAY }),
            time: S.str(5, { pattern: TIME }),
            text: S.str(300),
            proteinG: S.int(0, 400),
            kcal: S.int(0, 8000),
          },
          ['day', 'text'],
        ),
        60,
      ),
      guide: S.arr(S.str(300), 10),
      items: S.arr(
        S.obj({ text: S.str(300), why: S.str(300), does: S.str(300), wont: S.str(300), evidence: S.str(300) }, ['text']),
        10,
      ),
    }),
    chat: S.arr(
      S.obj(
        {
          role: S.oneOf(['person', 'coach', 'event']),
          at: S.str(16, { pattern: STAMP }),
          text: S.str(1000, { lines: true }),
        },
        ['role', 'text'],
      ),
      20,
    ),
    refused: S.arr(S.obj({ type: S.str(40), reason: S.str(40) }, ['type', 'reason']), 12),
    applied: S.arr(S.obj({ type: S.str(40), summary: S.str(200) }, ['type']), 12),
    commitments: S.arr(
      S.obj(
        {
          id: S.str(8),
          what: S.str(200),
          made: S.str(10, { pattern: DAY }),
          by: S.str(10, { pattern: DAY }),
          measure: S.oneOf(COMMIT_MEASURES),
          target: S.int(1, 100000),
          have: S.int(0, 100000),
          status: S.oneOf(['open', 'kept', 'broken']),
        },
        ['id', 'what', 'by', 'measure', 'target', 'status'],
      ),
      20,
    ),
    workouts: S.arr(
      S.obj(
        {
          id: S.str(8),
          date: S.str(10, { pattern: DAY }),
          time: S.str(5, { pattern: TIME }),
          activity: S.str(30),
          minutes: S.int(1, 1440),
          km: S.num(0, 1000),
          avgHr: S.int(30, 250),
          planned: S.bool(),
          credit: S.oneOf(['counts', 'bonus']),
          creditRef: S.str(14, { pattern: REF }),
        },
        ['id', 'date', 'activity', 'minutes'],
      ),
      40,
    ),
    menu: S.arr(
      S.obj(
        {
          id: S.str(40, { pattern: VARIANT }),
          name: S.str(60),
          class: S.oneOf(['strength', 'cardio', 'mobility']),
          needs: S.arr(S.str(30), 6),
          perSide: S.bool(),
          load: S.oneOf(LOAD_KINDS),
        },
        ['id', 'name', 'class'],
      ),
      120,
    ),
    health: S.obj({
      hrvMs: PAIR('thisWeek', 'lastWeek'),
      restingHr: PAIR('thisWeek', 'lastWeek'),
      sleepHours: PAIR('thisWeek', 'lastWeek'),
      vo2Max: PAIR('last4Weeks', 'previous4Weeks'),
      steps: SERIES,
      workoutMinutes: SERIES,
      bodyKg: S.arr(
        S.obj({ weekStart: S.str(10, { pattern: DAY }), meanKg: S.num(20, 400) }, ['weekStart', 'meanKg']),
        12,
      ),
    }),
    findings: S.arr(
      S.obj(
        {
          habit: S.str(60),
          outcome: S.oneOf(FINDING_OUTCOMES),
          kind: S.oneOf(FINDING_KINDS),
          lagDays: S.int(0, 7),
          effect: S.num(-100000, 100000),
          low: S.num(-100000, 100000),
          high: S.num(-100000, 100000),
          unit: S.str(30),
          days: S.int(0, 100000),
          pValue: S.num(0, 1),
          statement: S.str(300),
        },
        ['habit', 'outcome', 'effect', 'low', 'high', 'pValue'],
      ),
      12,
    ),
    mood: MOOD_IN,
    calendar: S.obj(
      {
        busy: S.arr(
          S.obj({ start: S.str(16, { pattern: BUSY_STAMP }), end: S.str(16, { pattern: BUSY_STAMP }) }, [
            'start', 'end',
          ]),
          150,
        ),
      },
      ['busy'],
    ),
    block: S.obj({
      start: S.str(10, { pattern: DAY }),
      weeks: S.int(8, 12),
      week: S.int(0, 13),
      goal: S.str(200),
      phases: S.arr(S.obj({ weeks: S.int(1, 12), name: S.str(40), focus: S.str(200) }, ['weeks', 'name']), 6),
      retests: S.arr(
        S.obj(
          {
            id: S.str(8, { pattern: RETEST_ID }),
            day: S.str(10, { pattern: DAY }),
            title: S.str(40),
            measure: S.oneOf(MEASURES),
            placed: S.bool(),
            result: S.num(0, 100000),
          },
          ['id', 'day', 'title', 'measure'],
        ),
        8,
      ),
      results: S.arr(
        S.obj(
          { title: S.str(40), measure: S.oneOf(MEASURES), day: S.str(10, { pattern: DAY }), value: S.num(0, 100000) },
          ['title', 'measure', 'day', 'value'],
        ),
        30,
      ),
    }),
    habits: S.arr(
      S.obj(
        {
          name: S.str(60),
          unit: S.str(20),
          days: S.arr(S.obj({ date: S.str(10, { pattern: DAY }), total: S.num(0, 1000000) }, ['date', 'total']), 28),
        },
        ['name', 'days'],
      ),
      20,
    ),
    live: LIVE_IN,
    food: FOOD_IN(),
    album: S.arr(S.obj(ALBUM_KEYS, ['id', 'day']), 60),
    photos: S.arr(S.obj({ ...ALBUM_KEYS, data: { t: 'jpeg' } }, ['id', 'day', 'data']), MAX_PHOTOS),
    again: S.oneOf([true]),
    body: BODY_IN,
    kitchen: KITCHEN_IN,
    household: HOUSEHOLD_IN,
    dependents: S.arr(DEPENDENT_IN, 4),
    spend: SPEND_IN,
  },
  ['v', 'triggers', 'now', 'menu'],
);
const REQUEST4 = { ...REQUEST, keys: { ...REQUEST.keys, food: FOOD4_IN } };
// train6: each answer's date, and whether the coach marked it out of date.
const withDatedAnswers = (r) => {
  const intake = r.keys.intake;
  const answers = intake.keys.answers;
  const answer = answers.of;
  return {
    ...r,
    keys: {
      ...r.keys,
      intake: {
        ...intake,
        keys: {
          ...intake.keys,
          answers: { ...answers, of: { ...answer, keys: { ...answer.keys, at: S.str(10, { pattern: DAY }), stale: S.oneOf([true]) } } },
        },
      },
    },
  };
};
const REQUEST6 = withDatedAnswers(REQUEST);
const REQUEST46 = withDatedAnswers(REQUEST4);

// A turn the player asks because a session bound broke.
function isBreachTurn(input) {
  return input.triggers.includes('breach') || input.retryOf === 'breach';
}

function isObject(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

// Base64 of at most MAX_PHOTO_BYTES that start as a JPEG does.
function isJpeg(data) {
  if (typeof data !== 'string' || data.length % 4 !== 0 || !data.startsWith('/9j/')) return false;
  const bytes = (data.length / 4) * 3 - (data.endsWith('==') ? 2 : data.endsWith('=') ? 1 : 0);
  return bytes <= MAX_PHOTO_BYTES && /^[A-Za-z0-9+/]+={0,2}$/.test(data);
}

// Whether [value] fits [spec]; never throws.
function fits(spec, value) {
  if (value === null) return spec.nullable === true;
  switch (spec.t) {
    case 'str':
      if (typeof value !== 'string' || value.length > spec.max) return false;
      if ((spec.lines ? LINE_CONTROL : CONTROL).test(value)) return false;
      return spec.pattern == null || spec.pattern.test(value);
    case 'enum':
      return spec.values.includes(value);
    case 'int':
      return Number.isInteger(value) && value >= spec.min && value <= spec.max;
    case 'num':
      return typeof value === 'number' && Number.isFinite(value) && value >= spec.min && value <= spec.max;
    case 'bool':
      return typeof value === 'boolean';
    case 'jpeg':
      return isJpeg(value);
    case 'either':
      return spec.specs.some((s) => fits(s, value));
    case 'arr':
      return Array.isArray(value) && value.length <= spec.max && value.every((v) => fits(spec.of, v));
    case 'obj':
      if (!isObject(value)) return false;
      for (const key of Object.keys(value)) {
        if (!Object.prototype.hasOwnProperty.call(spec.keys, key)) return false;
        if (!fits(spec.keys[key], value[key])) return false;
      }
      return spec.required.every((key) => value[key] !== undefined);
    default:
      return false;
  }
}

// A household turn: train8, the person's own targets, and the shared kitchen
// and plans in place of their own; amounts with units.
function householdReads(data) {
  const h = data.household;
  if (!train8(data) || data.kitchen === undefined || data.kitchen.items !== undefined || data.kitchen.plans !== undefined) return false;
  if ((h.kitchen || []).some((i) => (i.amount == null) !== (i.unit == null))) return false;
  if (new Set((h.kitchen || []).map((i) => i.ref)).size !== (h.kitchen || []).length) return false;
  const refs = (h.plans || []).flatMap((p) => p.days.flatMap((d) => d.meals.map((m) => m.ref))).filter((r) => r != null);
  if (new Set(refs).size !== refs.length) return false;
  return (h.recentUses || []).every((u) => (u.amount == null || u.unit != null) && !(u.all && u.amount != null));
}

// Whether [data] carries anything of train9's: children, a meal's servings
// for them, or a member's dairyFree.
function usesTrain9(data) {
  if (data.dependents !== undefined) return true;
  if (data.household?.partner?.diet?.dairyFree !== undefined || data.household?.you?.diet?.dairyFree !== undefined) return true;
  const plans = [...(data.kitchen?.plans || []), ...(data.household?.plans || [])];
  return plans.some((p) => p.days.some((d) => d.meals.some((m) => m.children !== undefined || m.childOnly !== undefined)));
}

// The request as sent, or null when any key is unknown, any value out of
// bounds, or the whole is too long.
function validInput(data) {
  if (!isObject(data)) return null;
  let size;
  try {
    size = JSON.stringify(data, (key, value) => (key === 'data' ? undefined : value)).length;
  } catch {
    return null;
  }
  if (size > MAX_REQUEST_CHARS) return null;
  const caps = Array.isArray(data.caps);
  const four = caps && train4(data);
  const six = caps && train6(data);
  const spec = four ? (six ? REQUEST46 : REQUEST4) : six ? REQUEST6 : REQUEST;
  if (!fits(train8(data) ? { ...spec, keys: { ...spec.keys, kitchen: KITCHEN8_IN } } : spec, data)) return null;
  if ((data.food?.new || []).some((id) => !data.food.meals.some((m) => m.id === id))) return null;
  if (data.triggers.length === 0) return null;
  if (data.triggers.includes('retry') !== (data.retryOf !== undefined)) return null;
  if (!train3(data) && ['food', 'album', 'photos', 'again'].some((k) => data[k] !== undefined)) return null;
  if (!train6(data) && data.body !== undefined) return null;
  if (data.spend !== undefined && !train7(data)) return null;
  if (data.mood !== undefined && (!train11(data) || new Set(data.mood.days.map((d) => d.date)).size !== data.mood.days.length)) return null;
  if (data.kitchen !== undefined && (!train7(data) || (data.kitchen.items || []).some((i) => (i.amount == null) !== (i.unit == null)))) return null;
  if (data.household !== undefined && !householdReads(data)) return null;
  if (!train9(data) && usesTrain9(data)) return null;
  if ((data.food?.foods || []).some((f) => f.batch !== undefined && (!train10(data) || (f.batch.madeG == null && f.batch.servings == null)))) return null;
  if (new Set((data.dependents || []).map((c) => c.ref)).size !== (data.dependents || []).length) return null;
  if (data.triggers.includes('message') && typeof data.text !== 'string' && !hasPhotos(data)) return null;
  if (new Set((data.photos || []).map((p) => p.id)).size !== (data.photos || []).length) return null;
  if (isBreachTurn(data) && data.live?.breach == null) return null;
  const loads = data.profile?.loads;
  if (loads != null && Object.values(loads).some((l) => l.some((kg, i) => i > 0 && kg < l[i - 1]))) return null;
  return data;
}

// ------------------------------------------------------- checking the reply

function dayOf(key) {
  if (typeof key !== 'string' || !DAY.test(key)) return null;
  const [y, m, d] = key.split('-').map(Number);
  const date = new Date(Date.UTC(y, m - 1, d));
  return date.getUTCFullYear() === y && date.getUTCMonth() === m - 1 && date.getUTCDate() === d ? date : null;
}

function daysBetween(a, b) {
  return Math.round((b - a) / 86400000);
}

// Monday 0 to Sunday 6.
function weekdayIndex(day) {
  return (day.getUTCDay() + 6) % 7;
}

function text(value, max, { lines = false } = {}) {
  if (typeof value !== 'string') return null;
  const t = value.trim();
  if (t === '' || t.length > max) return null;
  if (CONTROL.test(lines ? t.replace(/\n/g, '') : t)) return null;
  return t;
}

function intIn(value, min, max) {
  return Number.isInteger(value) && value >= min && value <= max ? value : null;
}

const REPS = /^(?:AMRAP|(\d{1,3})(?:[–-](\d{1,3}))?( s)?)$/;

function repsInBounds(reps) {
  const m = typeof reps === 'string' ? REPS.exec(reps) : null;
  if (m == null) return false;
  if (reps === 'AMRAP') return true;
  const low = Number(m[1]);
  const high = m[2] == null ? low : Number(m[2]);
  const hold = m[3] != null;
  return low >= (hold ? 5 : 1) && high <= (hold ? 180 : 50) && low <= high;
}

const ZONE_BOUNDS = { hr: [40, 100], rpe: [6, 20], rir: [0, 5] };

function zoneReads(z) {
  if (!isObject(z) || !ZONE_BOUNDS[z.type]) return false;
  const [min, max] = ZONE_BOUNDS[z.type];
  const low = intIn(z.low, min, max);
  const high = intIn(z.high, min, max);
  return low != null && high != null && low <= high;
}

// StepSpec.fromJson: null when a given dose is out of bounds.
function stepReads(s) {
  if (!isObject(s) || typeof s.variant !== 'string' || s.variant.length > 40 || !VARIANT.test(s.variant)) {
    return false;
  }
  const checks = {
    name: (v) => text(v, 60) != null,
    sets: (v) => intIn(v, 1, 6) != null,
    reps: (v) => repsInBounds(v),
    restSec: (v) => intIn(v, 0, 600) != null,
    seconds: (v) => intIn(v, 10, MAX_SECONDS) != null,
    zone: (v) => zoneReads(v),
    cue: (v) => text(v, 120) != null,
  };
  return Object.entries(checks).every(([k, ok]) => s[k] == null || ok(s[k]));
}

function sessionReads(spec) {
  if (!isObject(spec) || !['walk', 'easy', 'intervals', 'strength'].includes(spec.kind)) return false;
  if (text(spec.title, 40) == null) return false;
  const list = (raw, max) => raw == null || (Array.isArray(raw) && raw.length <= max && raw.every(stepReads));
  if (!list(spec.warmup, 4) || !list(spec.cooldown, 4)) return false;
  if (!Array.isArray(spec.groups) || spec.groups.length < 1 || spec.groups.length > 8) return false;
  for (const g of spec.groups) {
    if (!isObject(g) || intIn(g.rounds ?? 1, 1, 12) == null) return false;
    if (!Array.isArray(g.steps) || g.steps.length < 1 || g.steps.length > 8 || !g.steps.every(stepReads)) {
      return false;
    }
  }
  return spec.why == null || text(spec.why, 300) != null;
}

function allSteps(spec) {
  return [...(spec.warmup || []), ...spec.groups.flatMap((g) => g.steps), ...(spec.cooldown || [])];
}

function train2(context) {
  return Array.isArray(context.caps) && context.caps.includes(TRAIN2);
}

// Why a timed step's seconds cannot be: past the old limit on an older app,
// or past it on anything but cardio.
function secondsRefusal(seconds, item, context) {
  if (seconds == null || seconds <= OLD_MAX_SECONDS) return null;
  if (!train2(context)) return 'needs_update';
  return item && item.class !== 'cardio' ? 'dose' : null;
}

// A load of one implement: 0.5 to 500 kg to at most 2 decimals.
function kgReads(kg) {
  return typeof kg === 'number' && Number.isFinite(kg) && kg >= 0.5 && kg <= 500 &&
    Math.abs(kg * 100 - Math.round(kg * 100)) < 1e-6;
}

// The person's loads for [item], or null when any load is allowed.
function loadsFor(item, context) {
  const list = LOAD_LISTS.includes(item?.load) ? context.loads?.[item.load] : null;
  return Array.isArray(list) ? list : null;
}

function loadRefusal(kg, item, context) {
  if (!kgReads(kg)) return 'load';
  if (!item || item.class !== 'strength' || !LOAD_KINDS.includes(item.load)) return 'load';
  const list = loadsFor(item, context);
  return list == null || list.some((x) => Math.abs(x - kg) < 0.005) ? null : 'load';
}

// The two loads in [list] nearest [kg], ascending.
function nearestLoads(list, kg) {
  return [...list].sort((a, b) => Math.abs(a - kg) - Math.abs(b - kg) || a - b).slice(0, 2).sort((a, b) => a - b);
}

const BOUND_LIMITS = { hr: [40, 110, true], kg: [0, 500, false], reps: [0, 100, true] };

// StepSpec.bounds on a step of [item] (null when unknown): at least one
// range, each with at least one end, low no greater than high; kg and reps
// on strength steps only.
function boundsReads(b, item) {
  if (!isObject(b)) return false;
  const keys = Object.keys(b);
  if (keys.length === 0) return false;
  for (const key of keys) {
    const limits = BOUND_LIMITS[key];
    if (!limits) return false;
    if (key !== 'hr' && item && item.class !== 'strength') return false;
    const r = b[key];
    if (!isObject(r) || Object.keys(r).some((k) => k !== 'low' && k !== 'high')) return false;
    if (r.low == null && r.high == null) return false;
    const [min, max, whole] = limits;
    const end = (v) => v == null ||
      (typeof v === 'number' && Number.isFinite(v) && v >= min && v <= max && (!whole || Number.isInteger(v)));
    if (!end(r.low) || !end(r.high)) return false;
    if (r.low != null && r.high != null && r.low > r.high) return false;
  }
  return true;
}

// StepSpec.moves: 2 to 8 mobility or cardio moves of 10 to 600 s, adding
// up to the timed step's seconds.
function movesRefusal(step, item, menu) {
  const moves = step.moves;
  if (!Array.isArray(moves) || moves.length < 2 || moves.length > 8) return 'moves';
  if (item.class === 'strength' || step.seconds == null) return 'moves';
  let sum = 0;
  for (const m of moves) {
    if (!isObject(m) || typeof m.id !== 'string' || intIn(m.seconds, 10, 600) == null) return 'moves';
    if (Object.keys(m).some((k) => k !== 'id' && k !== 'seconds')) return 'moves';
    sum += m.seconds;
  }
  for (const m of moves) {
    const it = menu.get(m.id);
    if (!it) return 'off_menu';
    if (it.class === 'strength') return 'moves';
  }
  return sum === step.seconds ? null : 'moves';
}

function checkStep(step, menu, context = {}) {
  const item = menu.get(step.variant);
  if (!item) return 'off_menu';
  const zone = step.zone && step.zone.type;
  if (item.class === 'strength') {
    if (step.sets == null || step.reps == null || step.seconds != null) return 'dose';
    if (zone && zone !== 'rir' && zone !== 'rpe') return 'zone';
  } else if (item.class === 'cardio') {
    if (step.seconds == null || step.sets != null || step.reps != null) return 'dose';
    if (zone === 'rir') return 'zone';
  } else {
    if (step.seconds == null || step.sets != null) return 'dose';
    if (zone && zone !== 'rpe') return 'zone';
  }
  const seconds = secondsRefusal(step.seconds, item, context);
  if (seconds) return seconds;
  if (step.kg != null) {
    const why = loadRefusal(step.kg, item, context);
    if (why) return why;
  }
  if (step.moves != null) {
    const why = movesRefusal(step, item, menu);
    if (why) return why;
  }
  if (step.bounds != null && !boundsReads(step.bounds, item)) return 'bounds';
  return null;
}

function estimateMinutes(spec, menu) {
  const stepSeconds = (s) => {
    if (s.seconds != null) return s.seconds;
    const m = REPS.exec(s.reps || '');
    const hold = m != null && m[3] != null;
    let work = hold ? Number(m[2] ?? m[1]) : 40;
    if (menu.get(s.variant)?.perSide) work *= 2;
    return (s.sets ?? 1) * (work + (s.restSec ?? 60));
  };
  let seconds = 0;
  for (const s of spec.warmup || []) seconds += stepSeconds(s);
  for (const g of spec.groups) for (const s of g.steps) seconds += (g.rounds ?? 1) * stepSeconds(s);
  for (const s of spec.cooldown || []) seconds += stepSeconds(s);
  const minutes = Math.round(seconds / 60);
  return Math.floor((minutes + 2) / 5) * 5;
}

function checkSession(spec, menu, context = {}) {
  const all = allSteps(spec);
  if (all.length > 20) return 'steps';
  for (const s of all) {
    const why = checkStep(s, menu, context);
    if (why) return why;
  }
  const anyStrength = all.some((s) => menu.get(s.variant).class === 'strength');
  if ((spec.kind === 'strength') !== anyStrength) return 'kind';
  if (spec.hrStop != null && intIn(spec.hrStop, 60, 115) == null) return 'bounds';
  const minutes = estimateMinutes(spec, menu);
  if (minutes < 5 || minutes > MAX_MINUTES) return 'minutes';
  if (minutes > OLD_MAX_MINUTES && !train2(context)) return 'needs_update';
  return null;
}

function refOf(value) {
  if (typeof value !== 'string' || !REF.test(value)) return null;
  return dayOf(value.split('/')[0]);
}

const INTAKE_KINDS = ['text', 'choice', 'multi', 'scale', 'number', 'yesNo'];
// lib/train/coach/intake.dart's intakeIdPattern.
const INTAKE_ID = /^(?:[a-z]+\.[a-z][a-zA-Z0-9]{0,30}|c\d{1,4})$/;

const AT = /^(\d{4}-\d{2}-\d{2})T([01]\d|2[0-3]):([0-5]\d)$/;

function atReads(at) {
  return typeof at === 'string' && AT.test(at) && dayOf(at.slice(0, 10)) != null;
}

// A product page: https, no spaces or controls, a sane length.
function productLink(url) {
  return typeof url === 'string' && url.length <= 500 && /^https:\/\/[^\s/]+\.[^\s]*$/.test(url) && !CONTROL.test(url);
}

function escapeRegExp(s) {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

// Why a notification's words may not show on a lock screen, or null: one
// line, no figure (no digit at all), no link, no habit's name as a word.
function noticeRefusal(words, habits) {
  const t = words.trim();
  if (/[\n\r]/.test(t)) return 'notice_words';
  if (/\p{Nd}/u.test(t) || LINK.test(t)) return 'notice_words';
  for (const name of habits || []) {
    const n = typeof name === 'string' ? name.trim() : '';
    if (n.length < 2) continue;
    if (new RegExp(`(?<![\\p{L}\\p{N}])${escapeRegExp(n)}(?![\\p{L}\\p{N}])`, 'iu').test(t)) return 'notice_habit';
  }
  return null;
}

function checkInTime(at, now, today) {
  const [, d, h, m] = AT.exec(at);
  const [nh, nm] = now.time.split(':').map(Number);
  const minutes = daysBetween(today, dayOf(d)) * 1440 + (Number(h) * 60 + Number(m)) - (nh * 60 + nm);
  if (minutes < 15) return 'past';
  if (minutes > 14 * 1440) return 'too_far';
  if (Number(h) < 7 || Number(h) >= 22) return 'hour';
  return null;
}

// CoachAction.read: null when the action does not read.
function readsAs(a) {
  if (KITCHEN_TYPES.includes(a.type)) return kitchenReads(a);
  switch (a.type) {
    case 'set_week':
      return (
        dayOf(a.weekStart) != null && text(a.why, 400) != null && Array.isArray(a.sessions) &&
        a.sessions.length <= 14 &&
        a.sessions.every((p) => isObject(p) && dayOf(p.day) != null && sessionReads(p.session))
      );
    case 'move_session':
      return refOf(a.session) != null && dayOf(a.to) != null;
    case 'skip_session':
      return refOf(a.session) != null && typeof a.owed === 'boolean' && text(a.why, 200) != null;
    case 'swap_exercise':
      return refOf(a.session) != null && typeof a.from === 'string' && VARIANT.test(a.from) &&
        typeof a.to === 'string' && VARIANT.test(a.to);
    case 'adjust_dose': {
      if (refOf(a.session) == null || intIn(a.step, 0, 19) == null) return false;
      const checks = {
        sets: (v) => intIn(v, 1, 6) != null,
        reps: (v) => repsInBounds(v),
        restSec: (v) => intIn(v, 0, 600) != null,
        seconds: (v) => intIn(v, 10, MAX_SECONDS) != null,
        zone: (v) => zoneReads(v),
        rounds: (v) => intIn(v, 1, 12) != null,
      };
      const given = Object.keys(checks).filter((k) => a[k] != null);
      // kg and bounds have their own refusals (checkTurnAction).
      return (given.length > 0 || a.kg != null || a.bounds != null) && given.every((k) => checks[k](a[k]));
    }
    case 'log_meal':
      return (
        dayOf(a.day) != null && text(a.text, 300) != null && (a.time == null || TIME.test(a.time)) && (a.items != null
          ? foodReads(a)
          : (a.proteinG == null || intIn(a.proteinG, 0, 400) != null) && (a.kcal == null || intIn(a.kcal, 0, 8000) != null))
      );
    case 'fix_meal':
    case 'save_food':
    case 'note_photo':
    case 'save_batch':
      return foodReads(a, (d) => dayOf(d) != null, (t) => typeof t === 'string' && TIME.test(t));
    case 'log_weight':
      return Object.entries(WEIGH_BOUNDS).every(([k, [min, max]]) => (a[k] == null && k !== 'kg') ||
        (typeof a[k] === 'number' && Number.isFinite(a[k]) && a[k] >= min && a[k] <= max)) &&
        (a.at == null || (typeof a.at === 'string' && BUSY_STAMP.test(a.at) && dayOf(a.at.slice(0, 10)) != null));
    case 'remember':
      return text(a.note, 200) != null && MEMORY_TOPICS.includes(a.topic);
    case 'forget':
      return typeof a.memory === 'string' && /^m\d{1,6}$/.test(a.memory);
    case 'ask_intake': {
      if (!SECTIONS.includes(a.section) || !INTAKE_KINDS.includes(a.kind) || text(a.text, 200) == null) return false;
      if (a.kind === 'choice' || a.kind === 'multi') {
        if (!Array.isArray(a.choices) || a.choices.length < 2 || a.choices.length > 8) return false;
        if (!a.choices.every((c) => text(c, 60) != null)) return false;
      }
      if (a.kind === 'scale' || a.kind === 'number') {
        const low = intIn(a.low, -100000, 100000);
        const high = intIn(a.high, -100000, 100000);
        if (low == null || high == null || low >= high) return false;
        if (a.kind === 'scale' && high - low > 10) return false;
      }
      return true;
    }
    case 'commend':
      return text(a.title, 60) != null && text(a.text, 400, { lines: true }) != null;
    case 'weekly_verdict':
      return dayOf(a.week) != null && ['A', 'B', 'C', 'D', 'F'].includes(a.grade) &&
        text(a.text, 1500, { lines: true }) != null;
    case 'write_off_owed':
      return refOf(a.owed) != null && text(a.why, 200) != null;
    case 'suggest_purchase': {
      const item = text(a.item, 80);
      const why = text(a.why, 400);
      const basis = text(a.basis, 200);
      const low = intIn(a.costLow, 0, 100000);
      const high = intIn(a.costHigh, 0, 100000);
      if (item == null || why == null || basis == null || low == null || high == null || low > high) return false;
      if (typeof a.currency !== 'string' || !/^[A-Z]{3}$/.test(a.currency)) return false;
      if (a.url != null && !productLink(a.url)) return false;
      if (a.price != null && !(typeof a.price === 'number' && Number.isFinite(a.price) && a.price >= 0 &&
        a.price <= 100000)) return false;
      return ![item, why, basis].some((t) => LINK.test(t));
    }
    case 'end_session':
      return text(a.why, 200) != null;
    case 'decide':
      return VERDICTS.includes(a.verdict) && text(a.why, 240) != null;
    case 'schedule_check_in':
      return atReads(a.at) && CHECK_IN_TOPICS.includes(a.topic);
    case 'notify':
      return text(a.text, MAX_NOTICE) != null && (a.at == null || atReads(a.at)) &&
        (a.topic == null || CHECK_IN_TOPICS.includes(a.topic));
    case 'credit_workout': {
      if (typeof a.workout !== 'string' || !/^w\d{1,6}$/.test(a.workout) || text(a.why, 200) == null) return false;
      const bonus = a.bonus === true;
      if (bonus === (a.session != null)) return false;
      return bonus || refOf(a.session) != null;
    }
    case 'commit': {
      const bounds = COMMIT_TARGETS[a.measure];
      return text(a.what, 200) != null && dayOf(a.by) != null && bounds != null &&
        Object.prototype.hasOwnProperty.call(COMMIT_TARGETS, a.measure) &&
        intIn(a.target, bounds[0], bounds[1]) != null;
    }
    case 'set_block': {
      if (dayOf(a.start) == null || intIn(a.weeks, 8, 12) == null) return false;
      if (text(a.goal, 200) == null || text(a.why, 300) == null) return false;
      if (!Array.isArray(a.phases) || a.phases.length < 1 || a.phases.length > 6) return false;
      const retests = a.retests === undefined ? [] : a.retests;
      if (!Array.isArray(retests) || retests.length > 8) return false;
      return a.phases.every((p) => isObject(p) && intIn(p.weeks, 1, 12) != null && text(p.name, 40) != null &&
        text(p.focus, 200) != null) &&
        retests.every((t) => isObject(t) && t.id === undefined && dayOf(t.day) != null && text(t.title, 40) != null &&
          MEASURES.includes(t.measure));
    }
    case 'mark_stale':
      return Array.isArray(a.answers) && a.answers.length >= 1 && a.answers.length <= MAX_STALE &&
        a.answers.every((id) => typeof id === 'string' && INTAKE_ID.test(id)) &&
        new Set(a.answers).size === a.answers.length && (a.why == null || text(a.why, 200) != null);
    case 'log_habit':
      return text(a.habit, 60) != null && typeof a.amount === 'number' && Number.isFinite(a.amount) && a.amount > 0 &&
        a.amount <= MAX_HABIT_AMOUNT && dayOf(a.day) != null && (a.time == null || (typeof a.time === 'string' && TIME.test(a.time))) &&
        (a.another == null || a.another === true);
    case 'record_retest':
      return typeof a.retest === 'string' && RETEST_ID.test(a.retest) && dayOf(a.day) != null &&
        typeof a.value === 'number' && Number.isFinite(a.value) && a.value > 0 && a.value <= 100000;
    default:
      return false;
  }
}

// Whether [a] carries anything an app without train2 would drop.
function usesTrain2(a) {
  if (a.type === 'decide') return true;
  if (a.type === 'adjust_dose') return a.kg != null || a.bounds != null;
  if (a.type !== 'set_week' || !Array.isArray(a.sessions)) return false;
  const list = (v) => (Array.isArray(v) ? v : []);
  return a.sessions.some((p) => {
    const spec = isObject(p) ? p.session : null;
    if (!isObject(spec)) return false;
    if (spec.hrStop != null) return true;
    const steps = [
      ...list(spec.warmup), ...list(spec.groups).flatMap((g) => (isObject(g) ? list(g.steps) : [])), ...list(spec.cooldown),
    ];
    return steps.some((x) => isObject(x) && (x.kg != null || x.bounds != null || x.moves != null));
  });
}

const FOOD_TYPES = [...FOOD_ACTIONS.map(typeOf), 'save_batch'];

// Whether [a] carries anything an app without train3 would drop.
function usesTrain3(a) {
  return FOOD_TYPES.includes(a.type) && (a.type !== 'log_meal' || a.items != null);
}

// Whether [a] gives creatine, which an app without train5 refuses as a
// nutrient it does not know.
function usesTrain5(a) {
  if (!FOOD_TYPES.includes(a.type)) return false;
  const gives = (n) => isObject(n) && n.creatineG != null;
  return gives(a.nutrients) || (Array.isArray(a.items) && a.items.some((i) => isObject(i) && gives(i.nutrients)));
}

// In a breach turn an end_session is the decide "end" (coach-contract.md).
function asTurnAction(a, context = {}) {
  if (context.live?.breach != null && isObject(a) && a.type === 'end_session') {
    return { type: 'decide', verdict: 'end', why: a.why };
  }
  return a;
}

const BREACH_TYPES = ['decide', 'adjust_dose', 'swap_exercise', 'remember'];

// What a turn with no `profile` refuses as no_plan: the person never set
// Train up, so there is no plan, block or ledger to change. The app refuses
// the same (noPlanTypes); the fixture's noPlan.types holds both to it.
const NO_PLAN_TYPES = [
  'set_week', 'move_session', 'skip_session', 'swap_exercise', 'adjust_dose', 'set_block', 'record_retest',
  'credit_workout', 'write_off_owed', 'weekly_verdict', 'decide', 'end_session',
];

// Why [a] cannot apply in a turn with no `profile`, before checkTurnAction:
// the person never set Train up, so there is no plan, and no meal guide for
// the kitchen the request then leaves out. The app refuses the same
// (noProfileRefusal).
function noProfileRefusal(a, input) {
  if (input.profile != null) return null;
  if (NO_PLAN_TYPES.includes(a?.type)) return 'no_plan';
  if (KITCHEN_TYPES.includes(a?.type)) return 'no_kitchen';
  return null;
}

// The step [index] of the session [ref] as the request holds it: the one
// under way, or one in the plan. Null when the request does not hold it.
function stepAt(ref, index, context) {
  const spec = context.live?.ref === ref ? context.live.spec : context.specs?.get(ref);
  if (!isObject(spec) || !Array.isArray(spec.groups)) return null;
  const step = allSteps(spec)[index];
  return isObject(step) ? step : null;
}

// checkAction: why [a] cannot apply whatever the stored state, or null.
// [now] is the request's {date, time}. [context] holds the habits' names
// notifications may not use and, in a live turn, the urls this turn's
// searches returned (a purchase must link one of them), the request's live
// block when the person is mid-session, its caps, profile.loads, and its
// plan's specs by ref (specs, a Map).
function checkTurnAction(a, menu, now, context = {}) {
  if (!isObject(a) || typeof a.type !== 'string') return 'shape';
  if (a.type !== 'save_batch' && !ACTIONS8H.some((s) => typeOf(s) === a.type)) return 'unknown_type';
  if ((!train2(context) && usesTrain2(a)) || (!train3(context) && usesTrain3(a)) ||
    (!train5(context) && usesTrain5(a)) || (!train6(context) && TRAIN6_TYPES.includes(a.type)) ||
    (!train7(context) && KITCHEN_TYPES.includes(a.type)) ||
    (!train8(context) && isObject(a) && (usesHousehold(a) || (a.type === 'set_meal_plan' && a.prices !== undefined))) ||
    (!train9(context) && usesChildren(a)) || (!train10(context) && a.type === 'save_batch')) return 'needs_update';
  const live = context.live;
  if (live?.breach != null) {
    if (!BREACH_TYPES.includes(a.type)) return 'breach_turn';
    if ((a.type === 'adjust_dose' || a.type === 'swap_exercise') && a.session !== live.ref) return 'breach_turn';
  }
  if (!readsAs(a)) return 'shape';
  if (train4(context) && (a.items || []).some((i) => i.another != null && (i.another !== true || a.type !== 'log_meal'))) return 'shape';
  const today = dayOf(now.date);
  const past = (day) => daysBetween(today, day) < 0;
  const tooFar = (day) => daysBetween(today, day) > 13;
  switch (a.type) {
    case 'set_week': {
      const start = dayOf(a.weekStart);
      if (weekdayIndex(start) !== 0) return 'week_start';
      const ahead = daysBetween(new Date(today - weekdayIndex(today) * 86400000), start);
      if (ahead !== 0 && ahead !== 7) return 'week_start';
      const perDay = new Map();
      for (const p of a.sessions) {
        const day = dayOf(p.day);
        const offset = daysBetween(start, day);
        if (offset < 0 || offset > 6) return 'day';
        if (past(day)) return 'past';
        perDay.set(p.day, (perDay.get(p.day) || 0) + 1);
        if (perDay.get(p.day) > 2) return 'per_day';
        const why = checkSession(p.session, menu, context);
        if (why) return why;
      }
      return null;
    }
    case 'move_session': {
      const from = refOf(a.session);
      const to = dayOf(a.to);
      if (past(from) || past(to)) return 'past';
      if (tooFar(to)) return 'too_far';
      if (daysBetween(from, to) === 0) return 'same_day';
      return null;
    }
    case 'skip_session': {
      const day = refOf(a.session);
      if (past(day)) return 'past';
      if (tooFar(day)) return 'too_far';
      return null;
    }
    case 'swap_exercise': {
      if (past(refOf(a.session))) return 'past';
      const item = menu.get(a.to);
      if (!item) return 'off_menu';
      const was = menu.get(a.from);
      if (was && was.class !== item.class) return 'kind';
      if (a.from === a.to) return 'same';
      return null;
    }
    case 'adjust_dose': {
      if (past(refOf(a.session))) return 'past';
      const step = stepAt(a.session, a.step, context);
      const item = step ? menu.get(step.variant) : null;
      const seconds = secondsRefusal(a.seconds, item, context);
      if (seconds) return seconds;
      if (a.kg != null) {
        const why = item ? loadRefusal(a.kg, item, context) : kgReads(a.kg) ? null : 'load';
        if (why) return why;
      }
      if (a.bounds != null && !boundsReads(a.bounds, item)) return 'bounds';
      return null;
    }
    case 'decide': {
      const breach = live?.breach;
      if (breach == null) return 'no_breach';
      if (a.restSec != null && intIn(a.restSec, 15, 600) == null) return 'rest_sec';
      if (a.verdict === 'rest' && a.restSec == null) return 'rest_sec';
      if (breach.kind === 'hr_stop' && (a.verdict === 'carry_on' || a.verdict === 'push')) return 'stop_verdict';
      return null;
    }
    case 'log_meal':
    case 'fix_meal': {
      const day = a.day == null ? today : dayOf(a.day);
      if (daysBetween(day, today) > 6) return 'too_old';
      if (daysBetween(today, day) > 0) return 'future';
      return figuresRefusal(a)?.[0] ?? null;
    }
    case 'save_food':
    case 'save_batch':
      return figuresRefusal(a)?.[0] ?? null;
    case 'log_weight': {
      if (a.at == null) return null;
      const day = dayOf(a.at.slice(0, 10));
      if (daysBetween(today, day) > 0 || (daysBetween(today, day) === 0 && a.at.slice(11) > now.time)) return 'future';
      if (daysBetween(day, today) > 6) return 'too_old';
      return null;
    }
    case 'weekly_verdict': {
      const week = dayOf(a.week);
      if (weekdayIndex(week) !== 0) return 'week_start';
      if (daysBetween(week, today) < 6) return 'early';
      if (daysBetween(week, today) > 13) return 'late';
      return null;
    }
    case 'end_session':
      return context.live ? null : 'no_live';
    case 'schedule_check_in':
      return checkInTime(a.at, now, today);
    case 'notify': {
      const words = noticeRefusal(a.text, context.habits);
      if (words != null || a.at == null) return words;
      const when = checkInTime(a.at, now, today);
      if (when != null) return when;
      const pending = context.pending;
      if (pending != null && !pending.includes(a.at) && pending.length >= 3) return 'three_pending';
      return null;
    }
    case 'suggest_purchase': {
      if (context.urls == null) return null;
      if (a.url == null || a.price == null) return 'no_link';
      const seen = (u) => u.replace(/\/+$/, '');
      return context.urls.some((u) => seen(u) === seen(a.url)) ? null : 'link_unseen';
    }
    case 'credit_workout': {
      if (a.session == null) return null;
      const day = refOf(a.session);
      if (daysBetween(today, day) > 0) return 'future';
      if (daysBetween(day, today) > 13) return 'too_old';
      return null;
    }
    case 'set_block': {
      const start = dayOf(a.start);
      if (weekdayIndex(start) !== 0) return 'week_start';
      const ahead = daysBetween(new Date(today - weekdayIndex(today) * 86400000), start);
      if (ahead !== 0 && ahead !== 7) return 'week_start';
      if (a.phases.reduce((n, p) => n + p.weeks, 0) !== a.weeks) return 'phases';
      for (const t of a.retests || []) {
        const offset = daysBetween(start, dayOf(t.day));
        if (offset < 0 || offset >= a.weeks * 7) return 'day';
        if (past(dayOf(t.day))) return 'past';
      }
      return null;
    }
    case 'record_retest': {
      const day = dayOf(a.day);
      if (daysBetween(today, day) > 0) return 'future';
      if (daysBetween(day, today) > 13) return 'too_old';
      return null;
    }
    case 'commit': {
      const by = dayOf(a.by);
      if (past(by)) return 'past';
      if (daysBetween(today, by) > 28) return 'too_far';
      return null;
    }
    case 'kitchen_set':
    case 'kitchen_add':
    case 'kitchen_use':
    case 'set_meal_plan':
    case 'cooked':
      return kitchenRefusal(a, today, context)?.[0] ?? null;
    case 'mark_stale': {
      const answers = context.intake?.answers;
      if (answers == null) return null;
      const given = new Set(answers.filter((x) => x.a != null && !x.skipped).map((x) => x.id));
      return a.answers.every((id) => given.has(id)) ? null : 'no_answer';
    }
    case 'log_habit': {
      const day = dayOf(a.day);
      if (daysBetween(day, today) > 6) return 'too_old';
      if (daysBetween(today, day) > 0) return 'future';
      const habits = context.habits || [];
      if (habits.length === 0) return 'no_habits';
      const named = habits.filter((h) => h.toLowerCase() === a.habit.toLowerCase()).length;
      return named === 0 ? 'unknown_habit' : named > 1 ? 'same_name' : null;
    }
    default:
      return null;
  }
}

// The whole reply's check, and one reason (or null) per action. The reply
// is refused only for its shape; refused actions are marked and the rest
// kept. [context].food, a FoodState, is changed by each action that applies.
function checkTurnReply(reply, menuList, now, context = {}) {
  if (!isObject(reply)) return { reason: 'shape', actions: [] };
  const message = text(reply.message, MAX_MESSAGE, { lines: true });
  const raw = reply.actions === undefined ? [] : reply.actions;
  if (message == null || !Array.isArray(raw) || LINK.test(message)) return { reason: 'shape', actions: [] };
  const menu = new Map((menuList || []).map((i) => [i.id, i]));
  let decided = false;
  // What the kitchen holds as the reply's accepted sets and adds leave it.
  const ctx = { ...context, held: context.held !== undefined ? context.held : heldOf(kitchenView(context)) };
  return {
    reason: 'ok',
    actions: raw.map((raw, i) => {
      if (i >= 12) return 'too_many';
      const a = asTurnAction(raw, ctx);
      const why = checkTurnAction(a, menu, now, ctx);
      if (why == null && a.type === 'decide') {
        if (decided) return 'one_decide';
        decided = true;
      }
      const out = why ?? ctx.food?.apply(a).why ?? null;
      if (out == null) ctx.held = heldAfter(ctx.held, a);
      return out;
    }),
  };
}

// A cooked batch is kitchen stock (the food guide, "Cooking a batch"): the
// result of saving one or logging a portion says so where it is read.
function stockWords(a, input, context) {
  if (!train10(input) || context.kitchenState == null) return '';
  if (a.type === 'save_batch') return ' Now, in one call each this turn: kitchen_use each thing that went in, by the ids in their kitchen list above, and kitchen_add the batch as stock.';
  const batch = a.type === 'log_meal' && (a.items || []).some((i) => i.food != null && context.food?.named(i.food)?.batch != null);
  return batch ? ' Now, in this turn, kitchen_use the portion from the batch\'s kitchen item, if the kitchen holds it.' : '';
}

// ------------------------------------------------------------- the call

// Their words asking for a week of meals (coach-kitchen.md, "Models"): Opus
// with PLAN_MAX_TOKENS and MEAL_PLAN_TURN_BUDGET_MS. The device matches the
// same words (lib/train/coach/talk.dart, asksMealPlan; the fixture's
// mealPlanAsks) to wait as long.
const MEAL_PLAN_ASK = /\b(meal ?plan|plan (my|our) meals|meals for (the|this|next) week|plan (my|the|next|this) week'?s? (meals|food|eating))\b/i;
const asksMealPlan = (input) => train7(input) && input.live == null && typeof input.text === 'string' && MEAL_PLAN_ASK.test(input.text);

// A breach turn is Sonnet whatever else it carries: the player waits on it.
function modelFor(input) {
  if (isBreachTurn(input)) return MODEL;
  if (asksMealPlan(input)) return PLAN_MODEL;
  const asked = [...input.triggers, input.retryOf].filter((t) => typeof t === 'string');
  return asked.some((t) => PLAN_TRIGGERS.includes(t)) ? PLAN_MODEL : MODEL;
}

// A week of meals with children to plan for: Opus at effort low, since at
// medium its first call thought for 206 to 257 s of the 330 s, leaving no
// time to fix a refusal (trials, 2026-12-13; coach-kitchen.md, "Children").
const childWeek = (input) => asksMealPlan(input) && withChildren(input);

// One model call of a turn, thinking adaptive: with it off ('between_tools')
// Sonnet 5.5 once wrote its plan as the message and made no call (trial,
// 2026-12-08). Sonnet at effort low for chat; Opus 5.5 at medium for the
// plan, with room for thinking in max_tokens. Four breakpoints, the most
// the API takes: the tools and system prompt, the same for every turn of a
// model; then firstMessage's three.
function messageRequest(input, messages, model = modelFor(input), reading = new Reading(input)) {
  const content = messages ?? [firstMessage(input, reading)];
  const opus = model === PLAN_MODEL;
  return {
    model,
    max_tokens: opus ? (asksMealPlan(input) ? (childWeek(input) ? CHILD_MEAL_PLAN_MAX_TOKENS : MEAL_PLAN_MAX_TOKENS) : PLAN_MAX_TOKENS) : MAX_TOKENS,
    thinking: { type: 'adaptive' },
    output_config: { effort: opus && !childWeek(input) ? 'medium' : 'low' },
    system: [{ type: 'text', text: systemFor(input), cache_control: { type: 'ephemeral' } }],
    tools: reading.searches ? [...toolsFor(input), SEARCH_TOOL] : toolsFor(input),
    messages: content,
  };
}

const EPHEMERAL = { cache_control: { type: 'ephemeral' } };

function photoBlocks(input) {
  const fresh = newPhotos(input);
  return (input.photos || []).flatMap((p) => [
    { type: 'text', text: `Photo ${p.id}, sent ${p.day}${fresh.includes(p.id) ? '' : ', which you asked to see again'}:` },
    { type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: p.data } },
  ]);
}

// The request as the model reads it, slowest-changing first: who they are;
// the guides the turn comes with and where things stand, the same from one
// message to the next while nothing changes; then this turn, its photos
// first. They come after the parts a follow-up without them reads from the
// cache, and before the last breakpoint, which the turn's own later calls
// read them from.
function firstMessage(input, reading = new Reading(input)) {
  const part = (...words) => ({ type: 'text', text: words.filter(Boolean).join('\n\n'), ...EPHEMERAL });
  return {
    role: 'user',
    content: [
      part(person(input)),
      part(reading.guides(preload(input)), state(input)),
      ...photoBlocks(input),
      part(reading.guides(askedFor(input), { light: true }), turn(input)),
    ],
  };
}

// What a refused call's result says, beside its code, so the model can fix it.
const HINTS = {
  no_link: 'open the buying guide, search the web, then give url and price from a result',
  link_unseen: 'url must be one of this turn\'s search results, copied exactly',
  notice_words: 'one line, no digits, no links',
  notice_habit: 'it names a habit; leave habits out of notifications',
  too_many: 'twelve actions a turn at most',
  three_pending: 'three check-ins are already set; use one of their times to change its words',
  off_menu: 'use a variant id from the menu',
  week_start: 'weekStart must be one of the two weeks the plan names and a day in that week; a block starts this Monday or next',
  no_live: 'end_session only works while they are mid-session',
  phases: 'the phases\' weeks must add up to the block\'s weeks',
  past: 'that day has passed',
  too_far: 'too far ahead',
  too_old: 'more than 13 days back',
  future: 'a day still to come',
  minutes: 'a session lasts 5 to 240 minutes, each strength set counting 40 s (doubled per side) plus its rest',
  needs_update: 'their app is older and would drop it: leave out kg, bounds, moves, hrStop and decide, keep ' +
    'sessions to 150 minutes and timed steps to 7200 s, and say any load or range in your message instead',
  load: 'kg goes only on a strength step whose menu item has a load tag, 0.5 to 500 to 2 decimals, and must be one ' +
    'of their loads for that item',
  moves: '2 to 8 mobility or cardio moves of 10 to 600 s each, on a timed step, adding up to its seconds',
  bounds: 'bounds holds hr (whole % of HRmax, 40 to 110), kg (0 to 500) or reps (whole, 0 to 100), kg and reps ' +
    'on strength steps only, each {low, high} with at least one end and low no greater than high; hrStop is ' +
    'a whole 60 to 115',
  no_breach: 'decide answers a broken bound only, in a breach turn',
  rest_sec: 'rest needs restSec, 15 to 600',
  stop_verdict: 'past hrStop the verdict is rest, ease, skip, cooldown or end',
  one_decide: 'one decide a turn, and yours is already taken',
  no_food: 'use a saved food\'s name, save it first, or give name and nutrients as an estimate',
  unit: 'give the amount in the food\'s own unit',
  nutrients: 'read the figure, its unit and its column again; leave out one you cannot read',
  energy: 'a misread figure, kJ taken for kcal, or two columns mixed: look again; leave out one you cannot read',
  no_photo: 'no photo in this turn or their album has that id',
  no_meal: 'no logged meal has that id',
  same: 'that changes nothing',
  breach_turn: 'a breach turn takes only decide, remember, and adjust_dose or swap_exercise on the session under way',
  no_answer: 'name answered intake questions by the ids the intake gives',
  no_habits: 'they do not share their habits with you, so none can be logged',
  unknown_habit: 'use a habit\'s name as their habits list gives it',
  same_name: 'two of their habits have that name: ask them to rename one',
  no_plan: 'they have not set up Train, so there is no plan to change: answer in words, and if training comes up you may suggest setting it up in Train',
  no_kitchen: 'they have not set up Train, so you are not shown their kitchen and cannot change it or plan meals: you may suggest setting it up in Train',
};

// The hint for a refused call: for a load, the two of their loads nearest
// the kg it gave.
function hintFor(why, a, menu, context) {
  if (isObject(a) && KITCHEN_TYPES.includes(a.type)) {
    if (why === 'needs_update' && usesChildren(a)) return 'their app is older and cannot keep a child\'s servings: leave children and childOnly out, or tell them to update the app';
    if (why === 'needs_update' && usesHousehold(a)) return 'their app is older and cannot keep a household\'s plan: plan for them alone, or tell them to update the app';
    if (why === 'needs_update' && train7(context)) return 'their app is older and cannot keep prices: leave prices out';
    if (why === 'needs_update') return 'their app is older and cannot keep the kitchen or a meal plan: tell them to update the app';
    if (why === 'shape') {
      const base = context.household != null ? WORDS8H[a.type] ?? WORDS8[a.type] ?? WORDS7[a.type]
        : (train8(context) ? WORDS8[a.type] : null) ?? WORDS7[a.type];
      const words = withChildren(context) && a.type === 'set_meal_plan' ? `${base}${WORDS9.set_meal_plan}` : base;
      const part = a.type === 'set_meal_plan' ? planShapeHint(a) : null;
      return part ? `${part}. ${words}` : words;
    }
    const found = context.now ? kitchenRefusal(a, dayOf(context.now.date), context) : null;
    if (found?.[0] === why) return found[1];
  }
  // A batch's own figures are refused when it is saved; its hint says why.
  if ((why === 'nutrients' || why === 'energy') && figuresRefusal(a) != null) return `${figuresRefusal(a)[1]}; ${HINTS[why]}`;
  if (why === 'needs_update' && a?.type === 'save_batch') return 'their app is older and cannot save a batch: tell them to update the app';
  if (why === 'needs_update' && a?.type === 'log_weight') {
    return 'their app is older and cannot keep a weigh-in: tell them to log it in the app once they update it';
  }
  if (why === 'needs_update' && isObject(a) && TRAIN6_TYPES.includes(a.type)) {
    return 'their app is older and cannot take it: ask the question again in the chat, or tell them to update the app to log it';
  }
  if (a?.type === 'log_weight' && why === 'shape') return WORDS6.log_weight;
  if ((a?.type === 'log_habit' || a?.type === 'log_weight') && why === 'too_old') return 'more than 6 days back';
  if (why === 'needs_update' && isObject(a) && train3(context) && usesTrain5(a)) {
    return 'their app is older and cannot keep creatine: leave creatineG out, and tell them it will count once they update the app';
  }
  if (train3(context) && FOOD_TYPES.includes(a?.type)) {
    if (why === 'too_old') return 'more than 6 days back';
    if (why === 'shape') return (train4(context) ? FOOD_WORDS4 : FOOD_WORDS)[a.type] ?? WORDS10[a.type];
  }
  if (why === 'load' && isObject(a)) {
    const near = (variant, kg) => {
      const item = menu.get(variant);
      if (!item) return null;
      if (item.class !== 'strength' || !LOAD_KINDS.includes(item.load)) return `${item.name} takes no kg`;
      const list = loadsFor(item, context);
      if (list == null || !kgReads(kg)) return null;
      if (list.length === 0) return `they have no loads for ${item.name}: leave kg out`;
      return `their nearest loads for ${item.name} are ${nearestLoads(list, kg).join(' and ')} kg`;
    };
    let found = null;
    if (a.type === 'adjust_dose') {
      const step = stepAt(a.session, a.step, context);
      if (step) found = near(step.variant, a.kg);
    } else if (a.type === 'set_week' && Array.isArray(a.sessions)) {
      for (const p of a.sessions) {
        for (const x of isObject(p) && isObject(p.session) && Array.isArray(p.session.groups) ? allSteps(p.session) : []) {
          if (found == null && isObject(x) && x.kg != null && loadRefusal(x.kg, menu.get(x.variant), context) != null) {
            found = near(x.variant, x.kg);
          }
        }
      }
    }
    if (found) return `${HINTS.load}; ${found}`;
  }
  return HINTS[why];
}

function refusal(why, hint) {
  return `Refused: ${why}${hint ? ` (${hint})` : ''}.`;
}

function searchUrls(content) {
  const urls = [];
  for (const block of content) {
    if (!block || block.type !== 'web_search_tool_result' || !Array.isArray(block.content)) continue;
    for (const r of block.content) if (r && typeof r.url === 'string') urls.push(r.url);
  }
  return urls;
}

// The chat shows markdown's characters as they are, and the model still
// writes a list now and then.
function plainWords(words) {
  return words.replace(/\*\*/g, '').replace(/^[ \t]*[-*•][ \t]+/gm, '');
}

// [words] within the reply's limit, cut after the last whole sentence that
// fits: the plan the turn made is worth more than its closing lines.
function withinMessage(words) {
  if (words.length <= MAX_MESSAGE) return words;
  const head = words.slice(0, MAX_MESSAGE);
  const end = [...head.matchAll(/[.!?…]["”’)]*(?=\s)/g)].at(-1);
  return end ? head.slice(0, end.index + end[0].length) : head.slice(0, head.lastIndexOf(' '));
}

// What a see_photos call comes to: {want}, the ids the device must send
// again, which stops the turn; or the result it is answered with.
function seePhotos(raw, input) {
  const no = (content) => ({ content, is_error: true });
  const ids = Array.isArray(raw?.photos) ? [...new Set(raw.photos)].slice(0, MAX_SEEN_AGAIN) : [];
  const here = (input.photos || []).map((p) => p.id);
  const missing = ids.filter((id) => !here.includes(id));
  if (ids.length === 0) return no('Give 1 to 4 ids from their album.');
  if (missing.length === 0) return { content: 'Above, in this turn.' };
  const album = (input.album || []).map((p) => p.id);
  if (missing.some((id) => !album.includes(id))) return no('Their album has no photo with that id.');
  if (input.again || isBreachTurn(input)) return no(`${missing.join(', ')} cannot be opened in this turn: go by the words about it.`);
  if (here.length >= MAX_PHOTOS) return no('This turn holds its six photos already: go by the words about it.');
  return { want: missing };
}

// What a turn logs: its triggers, reason code, model, counts, guide names and
// action types, and whether a kind of data was there. Never the request, the
// reply, or anything of a photo but how many there were.
function logFields(input, turn) {
  return {
    triggers: input.triggers,
    reason: turn.reason,
    model: turn.model,
    calls: turn.rounds,
    searches: turn.searches,
    guides: turn.guides || [],
    types: turn.types || [],
    refused: turn.refused || 0,
    health: input.health != null,
    habits: input.habits != null,
    mood: input.mood != null,
    food: input.food != null,
    kitchen: input.kitchen?.items != null || input.household?.kitchen != null,
    household: input.household != null,
    children: (input.dependents || []).length,
    photos: (input.photos || []).length,
    again: input.again === true,
    ...(turn.reason === 'photos' ? { want: turn.want.length } : {}),
    ...(turn.reason === 'api_error' ? { apiStatus: turn.apiStatus, apiError: turn.apiError } : {}),
  };
}

// What a turn's calls cost in US dollars, from their usage; null for a model
// without a price here. A call that failed or timed out reports no usage.
function turnCost(usage, model) {
  const price = PRICES[model];
  if (price == null) return null;
  const [input, output, read] = price;
  const one = (u) =>
    ((u.input_tokens || 0) * input +
      (u.cache_creation_input_tokens || 0) * input * 1.25 +
      (u.cache_read_input_tokens || 0) * read +
      (u.output_tokens || 0) * output) / 1e6 +
    (u.server_tool_use?.web_search_requests || 0) * 0.01;
  return usage.reduce((sum, u) => sum + one(u), 0);
}

// One turn for [input] (validInput's output). Never throws. Returns
// {reason, reply?, types?, refused?, model, rounds, searches, guides, reads,
// usage}: guides are the ones the model opened, by name, and reads every
// read it made; the reply is the turn's words (every round's, in order) and the calls the checks took (the device reads and
// checks them again); refused counts the calls they did not. {reason:
// 'photos', want} asks the device for photos from the album (seePhotos).
function budgetFor(input) {
  if (isBreachTurn(input)) return BREACH_BUDGET_MS;
  if (asksMealPlan(input)) return hasPhotos(input) ? MEAL_PLAN_PHOTO_TURN_BUDGET_MS : MEAL_PLAN_TURN_BUDGET_MS;
  return hasPhotos(input) ? PHOTO_TURN_BUDGET_MS : TURN_BUDGET_MS;
}

async function coachTalk(client, input, options = {}) {
  const breach = isBreachTurn(input);
  const {
    model = modelFor(input), budgetMs = budgetFor(input),
  } = options;
  const maxRounds = breach ? BREACH_ROUNDS : MAX_ROUNDS;
  const deadline = Date.now() + budgetMs;
  const menu = new Map((input.menu || []).map((i) => [i.id, i]));
  const stamp = `${input.now.date}T${input.now.time}`;
  const specs = new Map();
  for (const d of input.plan?.days || []) for (const p of d.sessions || []) if (p.spec) specs.set(p.ref, p.spec);
  const context = {
    habits: (input.habits || []).map((h) => h.name),
    intake: input.intake,
    urls: [],
    pending: (input.records?.checkIns || []).map((c) => c.at).filter((at) => at > stamp),
    live: input.live,
    caps: input.caps || [],
    loads: input.profile?.loads,
    specs,
    food: train3(input) ? FoodState.of(input) : null,
    now: input.now,
    kitchen: input.kitchen,
    household: input.household,
    dependents: input.dependents,
    kitchenState: train7(input) ? new KitchenState(kitchenView(input)) : null,
    // What the kitchen holds as this turn's accepted sets and adds leave it.
    held: heldOf(kitchenView(input)),
  };
  const reading = new Reading(input);
  const messages = [firstMessage(input, reading)];
  const actions = [];
  const usage = [];
  let refused = 0;
  let searches = 0;
  let said = '';
  let afterTools = false;
  let rounds = 0;
  let readRounds = 0;
  const out = (reason, extra = {}) => ({
    reason, model, rounds, searches, guides: reading.opened, reads: reading.asked, usage, ...extra,
  });
  // A breach turn whose decide was taken before a call failed still answers
  // the breach, in the decide's own words.
  const failed = (reason, extra = {}) => {
    const decision = breach ? actions.find((a) => a.type === 'decide') : null;
    if (decision == null) return out(reason, extra);
    return out('ok', { reply: { message: decision.why, actions }, types: actions.map((a) => a.type), refused, salvaged: reason });
  };
  while (rounds - readRounds < maxRounds) {
    rounds++;
    const left = deadline - Date.now();
    if (left < 5000) return failed('timeout');
    let message;
    // Streamed, so a long write keeps the connection busy; the SDK's timeout
    // covers only the wait for headers, so the abort holds the deadline.
    const stop = new AbortController();
    const timer = setTimeout(() => stop.abort(), left);
    try {
      message = await client.messages.stream(messageRequest(input, messages, model, reading), { timeout: left, signal: stop.signal })
        .finalMessage();
    } catch (e) {
      if (stop.signal.aborted) return failed('timeout');
      // The status and Anthropic's error type only: never the message text.
      return failed('api_error', { apiStatus: e?.status ?? null, apiError: e?.error?.error?.type ?? e?.name ?? null });
    } finally {
      clearTimeout(timer);
    }
    if (message?.usage) usage.push(message.usage);
    if (!message || message.stop_reason === 'refusal') return out('refusal');
    if (message.stop_reason === 'max_tokens') return out('max_tokens');
    const content = Array.isArray(message.content) ? message.content : [];
    const found = searchUrls(content);
    context.urls.push(...found);
    searches += message.usage?.server_tool_use?.web_search_requests ?? 0;
    const words = content
      .filter((b) => b && b.type === 'text' && typeof b.text === 'string')
      .map((b) => b.text)
      .join('')
      .trim();
    // Words after the tool results are the whole message; any written beside
    // the calls were a draft of it (the model has sent both, word for word).
    if (words !== '') said = said === '' || afterTools ? words : `${said}\n\n${words}`;
    afterTools = false;
    if (message.stop_reason === 'pause_turn') {
      messages.push({ role: 'assistant', content });
      continue;
    }
    const calls = content.filter((b) => b && b.type === 'tool_use');
    if (message.stop_reason !== 'tool_use' || calls.length === 0) break;
    afterTools = true;
    messages.push({ role: 'assistant', content });
    const seen = new Map(calls.filter((c) => c.name === SEE_PHOTOS.name && train3(input)).map((c) => [c, seePhotos(c.input, input)]));
    const want = [...new Set([...seen.values()].flatMap((s) => s.want || []))];
    if (want.length) return out('photos', { want: want.slice(0, MAX_PHOTOS - (input.photos || []).length) });
    const onlyReads = calls.every((c) => READS.includes(c.name) || seen.has(c));
    const searched = reading.searches;
    // A breach turn has the calls it needs and no time for another.
    const mayRead = !breach && (!onlyReads || readRounds < MAX_READ_ROUNDS);
    if (onlyReads && mayRead) readRounds++;
    messages.push({
      role: 'user',
      content: calls.map((call) => {
        if (READS.includes(call.name)) {
          const read = mayRead ? reading.serve(call.name, call.input)
            : { content: 'No more reading this turn: act and write with what you have.', is_error: true };
          return { type: 'tool_result', tool_use_id: call.id, ...read };
        }
        if (seen.has(call)) return { type: 'tool_result', tool_use_id: call.id, ...seen.get(call) };
        const a = asTurnAction(labelled({ ...(isObject(call.input) ? call.input : {}), type: call.name }), context);
        let why = actions.length >= 12 ? 'too_many' : noProfileRefusal(a, input) ?? checkTurnAction(a, menu, input.now, context);
        if (why == null && a.type === 'decide' && actions.some((x) => x.type === 'decide')) why = 'one_decide';
        const did = why != null ? null : FOOD_TYPES.includes(a.type) ? context.food?.apply(a)
          : KITCHEN_TYPES.includes(a.type) ? context.kitchenState?.apply(a) : null;
        why ??= did?.why;
        if (why == null) {
          actions.push(a);
          context.held = heldAfter(context.held, a);
          if (a.type === 'notify' && a.at != null && !context.pending.includes(a.at)) context.pending.push(a.at);
        } else {
          refused++;
        }
        return {
          type: 'tool_result',
          tool_use_id: call.id,
          content: why == null ? `Accepted.${did?.words ? ` ${did.words}` : ''}${stockWords(a, input, context)}`
            : refusal(why, [did?.hint, hintFor(why, a, menu, context)].filter(Boolean).join('; ')),
          ...(why == null ? {} : { is_error: true }),
        };
      }),
    });
    // Thinking is bound to the tools it was written under, so it goes when
    // the search joins them.
    if (reading.searches && !searched) {
      for (const m of messages) {
        if (m.role === 'assistant') m.content = m.content.filter((b) => !/thinking$/.test(b.type));
      }
    }
    // What was read is read again by every call to come: the turn's own
    // breakpoint moves to it, since the API takes no fifth.
    if (onlyReads && mayRead) {
      const marked = messages.findLast((m) => m.role === 'user' && m.content.at(-1).cache_control);
      delete marked.content.at(-1).cache_control;
      Object.assign(messages.at(-1).content.at(-1), EPHEMERAL);
    }
  }
  const decision = actions.find((a) => a.type === 'decide');
  // Without a decide the device answers the breach itself.
  if (breach && decision == null) return out('no_decide', { refused });
  // A decide fixed in the second call leaves no call for words: its why,
  // which the panel shows anyway, is the message.
  if (said === '' && decision != null) said = decision.why;
  if (said === '') return out('empty', { refused });
  const message = text(withinMessage(plainWords(said)), MAX_MESSAGE, { lines: true });
  if (message == null || LINK.test(message)) return out('shape', { refused });
  return out('ok', {
    reply: { message, actions },
    types: actions.map((a) => a.type),
    refused,
  });
}

module.exports = {
  DAILY_CAP,
  MODEL,
  PLAN_MODEL,
  REPLY_SCHEMA,
  SYSTEM,
  TURN_BUDGET_MS,
  MEAL_PLAN_TURN_BUDGET_MS,
  MEAL_PLAN_ASK,
  KITCHEN_TYPES,
  NO_PLAN_TYPES,
  asksMealPlan,
  budgetFor,
  TOOLS,
  TOOLS3,
  TOOLS4,
  TOOLS6,
  TOOLS7,
  TOOLS8,
  TOOLS8H,
  TOOLS9,
  TOOLS9H,
  checkTurnAction,
  checkTurnReply,
  coachTalk,
  estimateMinutes,
  logFields,
  messageRequest,
  modelFor,
  noticeRefusal,
  turnCost,
  validInput,
};
