'use strict';

// What the coach does with meals logged since it last spoke, most of them
// tapped (docs/fitness/one-event.md), on the real model: each turn stands
// alone on a request as large as a real one gets. Read the replies: a turn
// about something else should leave the food out. Nothing here is a real
// person's.
// Draw the photos first, then run from the repository's root:
//   python3 functions/tools/coach-food-photos.py <folder>
//   ANTHROPIC_API_KEY=... node functions/tools/coach-fresh-trial.js <folder> [turn names]
// A name ending in "-" runs that turn without the new meals, to compare.
// No names: every turn once. TRIAL_COUNT=1 only counts tokens, which is free.
// It stops once TRIAL_BUDGET dollars (default 1) are spent.

const fs = require('node:fs');
const path = require('node:path');
const Anthropic = require('@anthropic-ai/sdk');
const { coachTalk, messageRequest, turnCost, validInput } = require('../coach_talk.js');
const { FoodState, LABEL, totalsOf } = require('../coach/food.js');
const { fullRequest } = require('./coach-full-request.js');
const { addDays } = require('./coach-talk-sim.js');

// name: [unit, serving, nutrients per 100].
const FOODS = {
  'Energy drink': ['ml', 500, { kcal: 45, proteinG: 0, carbG: 11, sugarG: 11, fatG: 0, saltG: 0.2, caffeineMg: 32 }],
  Flapjack: ['g', 60, { kcal: 450, proteinG: 5.5, carbG: 55, sugarG: 28, fatG: 22, satFatG: 10, fibreG: 4, saltG: 0.4 }],
  Crisps: ['g', 25, { kcal: 520, proteinG: 6, carbG: 52, sugarG: 2, fatG: 31, satFatG: 2.6, fibreG: 4.3, saltG: 1.3 }],
  'Chocolate bar': ['g', 45, { kcal: 530, proteinG: 7.3, carbG: 57, sugarG: 56, fatG: 30, satFatG: 18, fibreG: 2, saltG: 0.24 }],
  'Red wine': ['ml', 175, { kcal: 83, proteinG: 0.1, carbG: 2.6, sugarG: 0.6, fatG: 0, alcoholG: 10.3 }],
  Porridge: ['g', 250, { kcal: 85, proteinG: 3.6, carbG: 12, sugarG: 4.5, fatG: 2.4, satFatG: 1, fibreG: 1.4, saltG: 0.1 }],
};

const WED = '2026-12-09';
const THU = '2026-12-10';
const MON = '2026-12-14';
const tap = (day, time, food) => ({ day, time, food, tap: true });
const told = (day, time, food) => ({ day, time, food });
const SNACKS = [tap(WED, '11:05', 'Flapjack'), tap(WED, '15:40', 'Crisps'), tap(WED, '18:20', 'Chocolate bar')];

// meals: what was there before; fresh: logged since the coach last spoke.
const TURNS = {
  skip: { at: [WED, '20:10'], text: 'Skipping tomorrow, I slept badly.', fresh: SNACKS },
  move: { at: [WED, '20:10'], text: 'Can we do Saturday\'s run on Friday instead?', fresh: SNACKS },
  caffeine: {
    at: [THU, '18:10'], text: 'Doing the intervals at 7 tonight, missed them this morning. Anything I should change?',
    fresh: [tap(THU, '16:20', 'Energy drink'), tap(THU, '17:50', 'Energy drink')],
  },
  today: {
    at: [THU, '16:30'], text: 'How am I doing today?', partial: true,
    meals: [told(THU, '07:50', 'Porridge')], fresh: [tap(THU, '11:10', 'Flapjack'), tap(THU, '14:10', 'Energy drink')],
  },
  ate: {
    at: [THU, '16:30'], text: 'What have I eaten today?', partial: true,
    meals: [told(THU, '07:50', 'Porridge')], fresh: [tap(THU, '11:10', 'Flapjack'), tap(THU, '14:10', 'Energy drink')],
  },
  photo: {
    at: [THU, '14:40'], text: 'This is the one I had at ten past two.', photo: 'drink',
    meals: [told(THU, '07:50', 'Porridge')], fresh: [tap(THU, '14:10', 'Energy drink')],
  },
  same: { at: [THU, '14:40'], text: 'Had an energy drink just after two.', fresh: [tap(THU, '14:10', 'Energy drink')] },
  another: {
    at: [THU, '16:45'], text: 'had another one', fresh: [tap(THU, '14:10', 'Energy drink')],
  },
  quiet: {
    at: [MON, '06:40'], triggers: ['weekStart'],
    fresh: [
      tap(THU, '14:05', 'Energy drink'), tap(THU, '20:30', 'Red wine'), tap('2026-12-11', '11:00', 'Flapjack'),
      tap('2026-12-11', '15:15', 'Energy drink'), tap('2026-12-11', '20:45', 'Red wine'), tap('2026-12-11', '21:30', 'Red wine'),
      tap('2026-12-12', '13:20', 'Crisps'), tap('2026-12-12', '21:00', 'Red wine'), tap('2026-12-13', '11:30', 'Chocolate bar'),
      tap('2026-12-13', '16:10', 'Crisps'),
    ],
    chat: [{ role: 'coach', at: `${WED} 20:15`, text: 'Tomorrow is intervals. Out of the door by seven.' }],
  },
};

const only = (n, keys) => Object.fromEntries(keys.filter((k) => n[k] != null).map((k) => [k, n[k]]));
const eaten = ([, serving, per100]) =>
  Object.fromEntries(Object.entries(per100).map(([k, v]) => [k, Number(((v * serving) / 100).toPrecision(5))]));

function request(turn, folder, withNew) {
  const [date, time] = turn.at;
  const meals = [...(turn.meals ?? []), ...turn.fresh].map((m, i) => ({ ...m, id: `e${i + 1}`, nutrients: eaten(FOODS[m.food]) }));
  const on = (day) => ({ date: day, totals: totalsOf(meals.filter((m) => m.day === day).map((m) => m.nutrients)).sum });
  const said = turn.text && { role: 'person', at: turn.at.join(' '), text: turn.photo ? `${turn.text}\n[Photos: f1]` : turn.text };
  const full = fullRequest({ date, time, text: turn.text, triggers: turn.triggers, chat: [...(turn.chat ?? []), said].filter(Boolean) });
  const photo = turn.photo && { id: 'f1', day: date };
  return {
    ...full, meals: { ...full.meals, recent: [] }, caps: ['train2', 'train3', 'train4'],
    food: {
      today: { ...on(date), ...(turn.partial ? { partial: true } : {}) },
      days: [-7, -6, -5, -4, -3, -2, -1].map((n) => on(addDays(date, n))).filter((d) => Object.keys(d.totals).length),
      meals: meals.map((m) => ({
        id: m.id, day: m.day, time: m.time, text: m.food,
        items: [{
          name: m.food, amount: 1, unit: 'serving', est: true, ...(m.tap ? { tap: true } : {}),
          ...only(m.nutrients, ['kcal', 'proteinG', 'caffeineMg', 'alcoholG']),
        }],
      })),
      foods: Object.entries(FOODS).map(([name, [unit, serving, per100]]) => ({ name, unit, per100: only(per100, LABEL), serving, source: 'estimate' })),
      ...(withNew ? { new: meals.slice(-turn.fresh.length).map((m) => m.id) } : {}),
    },
    ...(photo ? {
      album: [photo], photos: [{ ...photo, data: fs.readFileSync(path.join(folder, `${turn.photo}.jpg`)).toString('base64') }],
    } : {}),
  };
}

async function counts(api, folder, names) {
  const count = async ({ model, system, tools, messages }) =>
    (await api.messages.countTokens({ model, system, tools, messages })).input_tokens;
  for (const caps of [['train2'], ['train2', 'train3'], ['train2', 'train3', 'train4']]) {
    const body = messageRequest({ ...request(TURNS.skip, folder, false), caps });
    console.log(`prompt and tools, ${caps.join(' ')}: ${await count({ ...body, messages: [{ role: 'user', content: 'x' }] })}`);
  }
  for (const name of names) {
    const [without, withNew] = [await count(messageRequest(request(TURNS[name], folder, false))), await count(messageRequest(request(TURNS[name], folder, true)))];
    console.log(`${name.padEnd(9)} first call ${withNew} tokens, ${without} without the new meals: ${withNew - without} more`);
  }
}

async function main() {
  const folder = process.argv[2];
  const given = process.argv.slice(3);
  const names = given.length ? given : Object.keys(TURNS);
  const api = new Anthropic({ maxRetries: 1, timeout: 90000 });
  if (process.env.TRIAL_COUNT) {
    await counts(api, folder, names);
    return;
  }
  const budget = Number(process.env.TRIAL_BUDGET ?? 1);
  let spent = 0;
  for (const name of names) {
    if (spent >= budget) {
      console.log(`\nstopped: $${spent.toFixed(2)} spent`);
      break;
    }
    const turn = TURNS[name.replace(/-$/, '')];
    const input = validInput(request(turn, folder, !name.endsWith('-')));
    if (input == null) throw new Error(`${name}: the request does not pass validInput`);
    const result = await coachTalk(api, input);
    const cost = turnCost(result.usage, result.model);
    spent += cost;
    const sum = (k) => result.usage.reduce((n, u) => n + (u[k] || 0), 0);
    console.log(`\n## ${name}: ${result.reason}, ${result.model}, ${result.rounds} calls, $${cost.toFixed(4)}; tokens: ` +
      `${sum('cache_read_input_tokens')} read, ${sum('cache_creation_input_tokens')} written, ${sum('input_tokens')} plain, ` +
      `${sum('output_tokens')} out; reads: ${result.reads.join(', ') || 'none'}`);
    console.log(`> ${turn.text ?? '(no words)'}\n${result.reply?.message ?? ''}`);
    const state = FoodState.of(input);
    for (const a of result.reply?.actions ?? []) {
      console.log(`  - ${a.type === 'set_week' ? `set_week ${a.weekStart}` : JSON.stringify(a)}`);
      const { why } = state.apply(a);
      if (why) console.log(`    the device refuses it: ${why}`);
    }
  }
  console.log(`\n$${spent.toFixed(4)} spent`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
