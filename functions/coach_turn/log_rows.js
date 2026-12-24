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
  '  21:00, "with lunch" 13:00, "this morning" 09:00, an earlier day with no time a likely one. Never after now.',
  '- No row for what they did not have, someone else had or they only plan to have. An alcohol-free beer is not alcohol.',
  '- note: what was going on, in their exact words ("at the in-laws\'", "after a long day"), or "". Never the thing itself,',
  '  how much or when.',
  '- Entries listed under "Already read" were read by the phone: never give them again.',
  ...entryReader.TAG_RULES,
  ...entryReader.TAG_LIST,
].join('\n');

const MEAL_RULE = [
  'meals: everything they say they ate, one for each time they name, with date from the dates listed, time HH:MM or "" when',
  'they name none, text what it was in a few words ("Kebab", "Whey and a banana"), and items: each food with name, amount,',
  'unit (g, ml, serving or pack) and nutrients, your estimate for that whole amount. A drink with calories that no habit',
  'counts is here too (juice, hot chocolate); a drink a habit counts never is. A food a habit counts is in both: Haribo is an',
  'entry for Sweets and a meal.',
].join(' ');

const MOOD_RULE = [
  'moods: each feeling they say they have or had, one for each time, with date from the dates listed, time HH:MM or "",',
  'family and the closest word of that family, or "" when none is close. "Feeling rough", "wiped out" and "good day" are',
  'feelings too, a pain is not; strength 1 to 5 only when they give a number, else 0.',
  `Families and words: ${MOODS.map((f) => `${f.id}: ${f.words.join(' ')}`).join('; ')}.`,
].join(' ');

const WEIGH_IN_RULE = 'weighIns: a weight they say they are, value in unit, with date and time as for a meal.';

const REST_RULE = [
  'rest: what else the text holds that no row above can. training for a workout they did or how one went; food for shopping,',
  'the kitchen or a meal plan; journal for a question, a change they want or anything else; none when the rows hold it all.',
].join(' ');
// The desk that takes the whole message when the rows cannot.
const REST = { training: 'train', food: 'food', journal: 'general' };

const string = { type: 'string' };
const number = { type: 'number' };
const object = (properties) => ({ type: 'object', properties, required: Object.keys(properties), additionalProperties: false });
const list = (items) => ({ type: 'array', items });

const MEAL = object({
  date: string,
  time: string,
  text: string,
  items: list(object({
    name: string,
    amount: number,
    unit: { type: 'string', enum: ['g', 'ml', 'serving', 'pack'] },
    nutrients: object(Object.fromEntries(['kcal', 'proteinG', 'carbG', 'fatG', 'fibreG'].map((k) => [k, number]))),
  })),
});
const MOOD = object({
  date: string, time: string, family: { type: 'string', enum: MOODS.map((f) => f.id) }, word: string,
  strength: { type: 'integer', enum: [0, 1, 2, 3, 4, 5] },
});
const WEIGH_IN = object({ value: number, unit: { type: 'string', enum: ['kg', 'lb'] }, date: string, time: string });

// Meals and moods only for a person who ticked those areas, on a phone whose card shows them.
function logSpec(input, { mealsOn, moodsOn }) {
  const entries = entryReader.messageRequest(input).output_config.format.schema.properties.entries;
  return {
    ...SPECIALISTS.log,
    system: [
      [ENTRY_RULES, ...(mealsOn ? [MEAL_RULE] : []), ...(moodsOn ? [MOOD_RULE] : []), WEIGH_IN_RULE, REST_RULE].join('\n'),
      DATA_RULE,
    ],
    schema: object({
      entries,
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

// The meals as meal.log takes them. Two said for one time are one meal; figures the phone would refuse go, not the meal.
const MEAL_TOOL = DESKS.food.find((t) => t.id === 'meal.log');
function mealRows(raw, input, view) {
  const meals = new Map();
  for (const row of rowsOf(raw)) {
    const items = rowsOf(row.items).filter((i) => typeof i.name === 'string' && i.name.trim() !== '');
    if (items.length === 0) continue;
    const { date, time } = placed(row, input);
    const text = typeof row.text === 'string' && row.text.trim() !== '' ? row.text.trim() : items.map((i) => i.name).join(', ');
    const same = meals.get(`${date} ${time}`);
    const meal = { day: date, ...(time ? { time } : {}), text: same ? `${same.text}, ${text}` : text, items: [...(same?.items ?? []), ...items] };
    meals.set(`${date} ${time}`, { ...meal, text: meal.text.slice(0, 300), items: meal.items.slice(0, 12) });
  }
  return [...meals.values()].slice(0, MAX_MEALS).flatMap((meal) => {
    if (refusal(MEAL_TOOL, meal, view) == null) return [meal];
    const plain = { ...meal, items: meal.items.map(({ name, amount, unit }) => ({ name: name.slice(0, 60), amount, unit })) };
    return refusal(MEAL_TOOL, plain, view) == null ? [plain] : [];
  });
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
  const entries = act('entry.log', said.entries.map((r) => entryRow(r, input)));
  const meals = act('meal.log', mealRows(said.meals, input, view));
  const moods = act('mood.log', said.moods.slice(0, 4).map((r) => moodRow(r, input)));
  const weighIns = act('weight.log', said.weighIns.slice(0, 4).map((r) => weighInRow(r, input)));
  const kept = entries.length + moods.length + weighIns.length;
  return {
    rows: [...entries, ...meals, ...moods, ...weighIns],
    dropped: said.entries.length + said.moods.length + said.weighIns.length - kept + (said.meals.length > 0 && meals.length === 0 ? 1 : 0),
    rest: Object.hasOwn(REST, out.rest ?? '') ? REST[out.rest] : null,
  };
}

module.exports = { logRows, logSpec };
