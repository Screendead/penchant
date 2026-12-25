'use strict';

// The log specialist: what someone says they had, ate, did or felt, as rows for the phone's "Is this right?" card. The
// older app's reader (entry_reader.js) gives nothing when it is unsure, as nothing there shows a miss. On this card a wrong
// amount is one tap to change, and a missing row is never seen. So the rules ask for every row and the checks mend one
// rather than drop it; only the older reader's schema and tag rules are shared.

const entryReader = require('../entry_reader.js');
const { COUNTING, DATA_RULE, DESKS, MOODS, SPECIALISTS } = require('./abilities.js');
const { refusal } = require('./desks.js');

const MAX_ROWS = 40;
const MAX_MEALS = 8;
const MAX_AMOUNT = 1000;
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;

const ENTRY_RULES = [
  'Someone tells their journal what they had, ate, did or felt. Turn it into rows. They see every row and save them with one',
  'tap, so a thing left out is worse than an amount a little off: everything they had goes in a row.',
  '',
  'entries: what one of their habits counts, by its id.',
  ...COUNTING,
  '- date and time are when they had it, always both. With no day or time said, that is now. "Last night" is yesterday at',
  '  21:00, "with lunch" 13:00, "this morning" 09:00, an earlier day with no time a likely one. A weekday is the last one',
  '  listed of that name: "Monday" is never the Monday before it. Never after now.',
  '- No row for what they did not have, someone else had, or they only want or plan to have ("craving a vape", "fancy a pint"),',
  '  nor for a question ("average coffees a day"). An alcohol-free beer is not alcohol.',
  '- note: what was going on, in their exact words ("at the in-laws\'", "after the gym", "waiting for the bus"), or "".',
  '  Never the thing itself, how much, or a plain time ("last night", "at 5", "with lunch").',
  ...entryReader.TAG_RULES,
  ...entryReader.TAG_LIST,
].join('\n');

// Something eaten or drunk that a habit counts is told once: its entry carries what it was, and the phone saves the two as
// one event (docs/fitness/one-event.md).
const FOOD_RULE = [
  '- food, on every entry: what it was, when it was eaten or drunk. name, as they would call it ("Mulled wine", "Flat',
  '  white", "Haribo"); amount and unit (g, ml, serving or pack) of all of it, a drink in ml: a mug 250, a pint 568, a glass',
  '  of wine 175, a single 25, a can 330; nutrients, your estimate for that whole amount, with the sugar in its',
  '  carbohydrate, its alcohol in grams (a pint 18, a glass of wine 18, a mug of mulled wine 20, a single 8) and its',
  '  caffeine in milligrams, and the alcohol\'s own energy in the kcal. For what is neither, such as a cigarette or a vape,',
  '  name "" and zeros.',
].join('\n');

const MEAL_RULE = [
  'meals: everything else they say they ate, and any drink with calories no habit counts (juice, hot chocolate). One for each',
  'time they name, with date from the dates listed, time HH:MM or "" when they name none, text what it was in a few words',
  '("Kebab", "Whey and a banana"), and items: each food with name, amount, unit and nutrients as above. What a habit counts',
  'is in entries with its food, never here as well.',
].join(' ');

const MOOD_RULE = [
  'moods: each feeling they say they have or had, one for each time, with date from the dates listed, time HH:MM or "",',
  'family and the closest word of that family, or "" when none is close. "Feeling rough", "wiped out" and "good day" are',
  'feelings too, a pain or an illness is not; strength 1 to 5 only when they give a number, else 0.',
  `Families and words: ${MOODS.map((f) => `${f.id}: ${f.words.join(' ')}`).join('; ')}.`,
].join(' ');

const WEIGH_IN_RULE = 'weighIns: a weight they say they are, value in unit, with date and time as for a meal.';

const REST_RULE = [
  'rest: what else the text holds that no row above can. training for a workout they did, how one went, or being ill or hurt;',
  'food for shopping, the kitchen or a meal plan; journal for a craving, a question, a change they want or anything else; none',
  'when the rows hold it all.',
].join(' ');
// The desk that takes the whole message when the rows cannot.
const REST = { training: 'train', food: 'food', journal: 'general' };

const string = { type: 'string' };
const number = { type: 'number' };
const object = (properties) => ({ type: 'object', properties, required: Object.keys(properties), additionalProperties: false });
const list = (items) => ({ type: 'array', items });

const FOOD = object({
  name: string,
  amount: number,
  unit: { type: 'string', enum: ['g', 'ml', 'serving', 'pack'] },
  nutrients: object(Object.fromEntries(
    ['kcal', 'proteinG', 'carbG', 'sugarG', 'fatG', 'fibreG', 'alcoholG', 'caffeineMg'].map((k) => [k, number]),
  )),
});
const MEAL = object({ date: string, time: string, text: string, items: list(FOOD) });
const MOOD = object({
  date: string, time: string, family: { type: 'string', enum: MOODS.map((f) => f.id) }, word: string,
  strength: { type: 'integer', enum: [0, 1, 2, 3, 4, 5] },
});
const WEIGH_IN = object({ value: number, unit: { type: 'string', enum: ['kg', 'lb'] }, date: string, time: string });

// Meals and moods only for a person who ticked those areas, on a phone whose card shows them.
function logSpec(input, { mealsOn, moodsOn }) {
  const entry = entryReader.messageRequest(input).output_config.format.schema.properties.entries.items;
  return {
    ...SPECIALISTS.log,
    system: [
      [ENTRY_RULES, ...(mealsOn ? [FOOD_RULE, MEAL_RULE] : []), ...(moodsOn ? [MOOD_RULE] : []), WEIGH_IN_RULE, REST_RULE].join('\n'),
      DATA_RULE,
    ],
    schema: object({
      entries: list(mealsOn ? object({ ...entry.properties, food: FOOD }) : entry),
      ...(mealsOn ? { meals: list(MEAL) } : {}),
      ...(moodsOn ? { moods: list(MOOD) } : {}),
      weighIns: list(WEIGH_IN),
      rest: { type: 'string', enum: ['none', ...Object.keys(REST)] },
    }),
  };
}

const isObj = (v) => v != null && typeof v === 'object' && !Array.isArray(v);
const rowsOf = (v) => (Array.isArray(v) ? v.filter(isObj) : []);

// The row's day among those sent, else today; its time, or null when it has none that can be; never after now.
function placed(row, input) {
  const [today, clock] = input.now.split('T');
  const date = input.dates.some((d) => d.date === row.date) ? row.date : today;
  const time = typeof row.time === 'string' && TIME.test(row.time) ? row.time : null;
  return { date, time: date === today && time > clock ? clock : time, today: date === today, clock };
}

// "a couple of beers" is the entry itself, not what was going on.
const ONLY_AMOUNT = /^(last night|yesterday|today|tonight|this morning|earlier)$|^(had |drank |ate )?(a|an|one|two|three|four|five|six|\d+|some|a couple|a few|couple|few)( more)?( of)?( \S+){1,2}$/i;

function entryRow(row, input) {
  if (!input.habits.some((h) => h.id === row.habit)) return null;
  if (typeof row.amount !== 'number' || !(row.amount > 0 && row.amount <= MAX_AMOUNT)) return null;
  const at = placed(row, input);
  const time = at.time ?? (at.today ? at.clock : /night|evening/i.test(input.text) ? '21:00' : '12:00');
  const note = entryReader.validNote(row.note, input.text) && !ONLY_AMOUNT.test(row.note) ? row.note : '';
  return { habit: row.habit, amount: row.amount, date: at.date, time, note, tags: entryReader.checkTags(row.tags, input.text) };
}

const MEAL_TOOL = DESKS.food.find((t) => t.id === 'meal.log');

// One food as meal.log takes it, or null when it is none: energy far from what its parts give is worked out from them, and
// no alcohol or caffeine is left out.
function foodItem(food) {
  if (!isObj(food) || typeof food.name !== 'string' || food.name.trim() === '' || !(food.amount > 0)) return null;
  const n = Object.fromEntries(Object.keys(FOOD.properties.nutrients.properties)
    .map((k) => [k, Number.isFinite(food.nutrients?.[k]) ? Math.max(0, food.nutrients[k]) : 0]));
  n.sugarG = Math.min(n.sugarG, n.carbG);
  const parts = 4 * n.proteinG + 4 * n.carbG + 9 * n.fatG + 2 * n.fibreG + 7 * n.alcoholG;
  if (Math.abs(n.kcal - parts) > 25 && Math.abs(n.kcal - parts) > 0.2 * parts) n.kcal = Math.round(parts);
  for (const k of ['alcoholG', 'caffeineMg']) if (n[k] === 0) delete n[k];
  return { name: food.name.trim().slice(0, 60), amount: food.amount, unit: food.unit, nutrients: n };
}

// Nothing was eaten or drunk: a vape the model named all the same, or water, which its entry says whole.
const nothingIn = (item) => Object.values(item.nutrients).every((n) => !(n > 0));

// The meal if the phone would take it, else without its figures, else null.
function takes(meal, view) {
  if (refusal(MEAL_TOOL, meal, view) == null) return meal;
  const plain = { ...meal, items: meal.items.map(({ name, amount, unit }) => ({ name, amount, unit })) };
  return refusal(MEAL_TOOL, plain, view) == null ? plain : null;
}

// The entries as rows: with its food where it has one, a meal of that one thing whose item counts to the habit; else an
// entry alone. A drink of two habits, told as an entry of each, is one row of both.
function entryRows(raw, input, { mealsOn, view }) {
  const rows = [];
  for (const row of raw) {
    const entry = entryRow(row, input);
    if (entry == null) continue;
    const food = mealsOn ? foodItem(row.food) : null;
    const item = food && !nothingIn(food) ? food : null;
    const { habit, amount: quantity, note, tags, date: day, time } = entry;
    const same = item && rows.find((r) => r.tool === 'meal.log' && r.input.day === day && r.input.time === time &&
      r.input.items[0].name.toLowerCase() === item.name.toLowerCase() && r.input.items[0].counts.every((c) => c.habit !== habit));
    if (same) {
      same.input.items[0].counts.push({ habit, quantity, note, tags });
      continue;
    }
    const meal = item && takes({ day, time, text: item.name, items: [item] }, view);
    if (meal) meal.items[0].counts = [{ habit, quantity, note, tags }];
    rows.push(meal ? { tool: 'meal.log', input: meal } : { tool: 'entry.log', input: entry });
  }
  return rows.slice(0, MAX_ROWS);
}

// The rest of the food. Two meals said for one time are one.
function mealRows(raw, input, view) {
  const meals = new Map();
  for (const row of rowsOf(raw)) {
    const items = rowsOf(row.items).map(foodItem).filter(Boolean);
    if (items.length === 0) continue;
    const { date, time } = placed(row, input);
    const text = typeof row.text === 'string' && row.text.trim() !== '' ? row.text.trim() : items.map((i) => i.name).join(', ');
    const same = meals.get(`${date} ${time}`);
    const meal = { day: date, ...(time ? { time } : {}), text: same ? `${same.text}, ${text}` : text, items: [...(same?.items ?? []), ...items] };
    meals.set(`${date} ${time}`, { ...meal, text: meal.text.slice(0, 300), items: meal.items.slice(0, 12) });
  }
  return [...meals.values()].slice(0, MAX_MEALS).map((meal) => takes(meal, view));
}

function moodRow(row, input) {
  const family = MOODS.find((f) => f.id === row.family);
  if (family == null) return null;
  const { date, time, today } = placed(row, input);
  return {
    family: family.id,
    ...(family.words.includes(row.word) ? { word: row.word } : {}),
    ...(Number.isInteger(row.strength) && row.strength >= 1 && row.strength <= 5 ? { strength: row.strength } : {}),
    // The phone reads a date with a time, or neither, which is now.
    ...(time ? { date, time } : today ? {} : { date }),
  };
}

function weighInRow(row, input) {
  const kg = row.unit === 'lb' ? row.value * 0.45359237 : row.unit === 'kg' ? row.value : NaN;
  if (typeof row.value !== 'number' || !(kg >= 20 && kg <= 400)) return null;
  const { date, time, today } = placed(row, input);
  return { value: row.value, unit: row.unit, ...(time ? { date, time } : today ? {} : { date }) };
}

// Claude's answer as {rows: the actions the card shows, dropped, rest: the desk for what no row holds, or null}.
function logRows(out, input, { mealsOn, moodsOn, view }) {
  const said = { entries: rowsOf(out.entries), meals: mealsOn ? rowsOf(out.meals) : [], moods: moodsOn ? rowsOf(out.moods) : [], weighIns: rowsOf(out.weighIns) };
  const act = (tool, inputs) => inputs.filter(Boolean).slice(0, MAX_ROWS).map((i) => ({ tool, input: i }));
  const entries = entryRows(said.entries, input, { mealsOn, view });
  const meals = act('meal.log', mealRows(said.meals, input, view));
  const moods = act('mood.log', said.moods.slice(0, 4).map((r) => moodRow(r, input)));
  const weighIns = act('weight.log', said.weighIns.slice(0, 4).map((r) => weighInRow(r, input)));
  const kept = said.entries.filter((r) => entryRow(r, input) != null).length + moods.length + weighIns.length;
  return {
    rows: [...entries, ...meals, ...moods, ...weighIns],
    dropped: said.entries.length + said.moods.length + said.weighIns.length - kept + (said.meals.length > 0 && meals.length === 0 ? 1 : 0),
    rest: Object.hasOwn(REST, out.rest ?? '') ? REST[out.rest] : null,
  };
}

module.exports = { logRows, logSpec };
