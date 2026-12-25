'use strict';

// Says everyday logging sentences to coachTurn and scores what it would log: every habit the words name is there in the
// right amount, nothing is logged that was not said, the food is there too, and what a habit counts that is eaten or drunk
// is one row with its figures, never two. Prints each miss and the share right.
// Run: ANTHROPIC_API_KEY=... UAT_SPEND_FILE=... UAT_SPEND_CAP_USD=2 node functions/tools/coach-log-trial.js [times] [only words containing, or --read]

const Anthropic = require('@anthropic-ai/sdk');
const { say } = require('./coach-turn-trial.js');
const { SpendMeter, metered } = require('../uat_spend.js');

const set = (...rows) => rows.map(([name, unit, category]) => [`h-${name}`, name, unit, category]);
const DRINKS = set(['Booze', 'drinks', 'alcohol'], ['Coffee', 'cups', 'caffeine'], ['Vapes', 'puffs', 'nicotine']);
const GLASSES = set(['Wine', 'glasses', 'alcohol'], ['Beer', 'pints', 'alcohol'], ['Coffee', 'cups', 'caffeine']);
const UNITS = set(['Alcohol', 'units', 'alcohol'], ['Cigarettes', 'cigarettes', 'nicotine'], ['Sweets', 'portions', 'sugar']);
const SMOKES = set(['Cigarettes', 'cigarettes', 'nicotine'], ['Coffee', 'cups', 'caffeine']);
const CANS = set(['Weed', 'joints', 'cannabis'], ['Energy drinks', 'cans', 'caffeine'], ['Chocolate', 'bars', 'sugar']);

// [words, habits, {habit: amount or [least, most]}, foods as patterns, {day: days back, now: said as just had, did: another action
// it needs, note: what the entry's note must hold, read: [[habit by number, amount]] and left: the words the phone could not
// place, for a message it read in part and sent straight to the step}]
const SAID = [
  ['A mug of hot spiced wine and some ginger biscuits (3 or 4 little ones)', DRINKS, { Booze: 1 }, [/ginger|biscuit/i], { now: true }],
  ['A mug of hot spiced wine and some ginger biscuits (3 or 4 little ones)', GLASSES, { Wine: 1 }, [/ginger|biscuit/i]],
  ['A mug of hot spiced wine and some ginger biscuits (3 or 4 little ones)', UNITS, { Alcohol: [1, 4], Sweets: [0, 6] }, [/ginger|biscuit/i]],
  ["glass of prosecco at the in-laws'", DRINKS, { Booze: 1 }, [], { now: true }],
  ["glass of prosecco at the in-laws'", GLASSES, { Wine: 1 }, []],
  ['two large glasses of red with dinner', GLASSES, { Wine: [2, 3] }, []],
  ['split a bottle of wine with Sam over dinner', GLASSES, { Wine: [2, 3] }, []],
  ['finished a bottle of red', GLASSES, { Wine: [4, 6] }, []],
  ['finished a bottle of red', DRINKS, { Booze: [4, 7] }, []],
  ['pint of Guinness and a packet of crisps', DRINKS, { Booze: 1 }, [/crisps/i], { now: true }],
  ['pint of Guinness and a packet of crisps', GLASSES, { Beer: 1 }, [/crisps/i]],
  ['some wine with lunch', GLASSES, { Wine: 1 }, []],
  ['flat white and a croissant', DRINKS, { Coffee: 1 }, [/croissant/i]],
  ['a mug of tea and two digestives', DRINKS, {}, [/digestive/i]],
  ['hot chocolate with a shot of Baileys in it', DRINKS, { Booze: 1 }, []],
  ['2 G&Ts and a bowl of olives', DRINKS, { Booze: 2 }, [/olive/i]],
  ['Irish coffee after dinner', DRINKS, { Booze: 1, Coffee: [0, 1] }, []],
  ['three mince pies and a sherry', DRINKS, { Booze: 1 }, [/mince pie/i]],
  ['can of Red Bull on the train', CANS, { 'Energy drinks': 1 }, []],
  ['ate a whole bar of Dairy Milk', CANS, { Chocolate: 1 }, [/dairy milk|chocolate/i]],
  ['shared a joint with Tom', CANS, { Weed: [0.5, 1] }, []],
  ['two alcohol free beers', DRINKS, {}, []],
  ['couple of cigs outside the pub', UNITS, { Cigarettes: 2 }, []],
  ['beers and a kebab last night, feeling rough', DRINKS, { Booze: [1, 3] }, [/kebab/i], { day: 1 }],
  ["didn't drink today", DRINKS, {}, []],
  ["didn't have the wine in the end, just the cheese board", GLASSES, {}, [/cheese/i]],
  ['a tequila shot and four beers', DRINKS, { Booze: 5 }, []],
  ['espresso martini', DRINKS, { Booze: 1, Coffee: [0, 1] }, []],
  ['cheeky half at the pub', GLASSES, { Beer: 0.5 }, []],
  ['Christmas dinner with all the trimmings and about 4 glasses of wine', GLASSES, { Wine: 4 }, [/christmas|dinner|turkey/i]],
  ['mulled cider x2', DRINKS, { Booze: 2 }, []],
  ['a Baileys', DRINKS, { Booze: 1 }, []],
  ['cafetiere of coffee this morning, had the lot', DRINKS, { Coffee: [2, 4] }, []],
  ['pack of Haribo and 3 fags', UNITS, { Cigarettes: 3, Sweets: [1, 6] }, [/haribo/i]],
  ['double vodka coke then two halves of lager', UNITS, { Alcohol: [3.5, 5] }, []],
  ['bacon sandwich, orange juice, black coffee', DRINKS, { Coffee: 1 }, [/bacon/i, /juice/i]],
  ['had 3 pints and a curry, was that over my limit this week?', DRINKS, { Booze: 3 }, [/curry/i]],
  ['5k run this morning, 28 minutes, then two flat whites', DRINKS, { Coffee: 2 }, [], { did: 'session.logWithoutPlayer' }],
  ['weighed 83.6 this morning, had a pint after work', DRINKS, { Booze: 1 }, [], { did: 'weight.log' }],
  ['cheeky glass of mulled wine at the christmas market with Sam and loads of roast chestnuts', DRINKS, { Booze: 1 }, [/chestnut/i], { now: true }],
  ['gluhwein and a bratwurst', GLASSES, { Wine: 1 }, [/bratwurst/i]],
  ['Mulled wine 🍷🍷', DRINKS, { Booze: 2 }, []],
  ['half a bottle of prosecco', GLASSES, { Wine: [2, 3] }, []],
  ['a bottle of Peroni', DRINKS, { Booze: 1 }, []],
  ['two bottles of Corona and some nachos', GLASSES, { Beer: [1, 2] }, [/nacho/i]],
  ['pornstar martini x2 and a sambuca shot', DRINKS, { Booze: 3 }, []],
  ['ate too much cheese and drank too much port', DRINKS, { Booze: [1, 4] }, [/cheese/i]],
  ['no coffee today but had 2 teas', DRINKS, {}, []],
  ['wine', GLASSES, { Wine: 1 }, []],
  ['smoked 4 and had about 10 Quality Street', UNITS, { Cigarettes: 4, Sweets: [1, 10] }, [/quality street/i]],
  ['skinny latte, banana and a protein bar for breakfast', DRINKS, { Coffee: 1 }, [/banana/i, /protein bar/i]],
  ['yesterday I had 2 pints at lunch and 3 glasses of wine at dinner', DRINKS, { Booze: 5 }, [], { day: 1 }],
  ['Monday I had 4 pints', GLASSES, { Beer: 4 }, [], { day: 2 }],
  ['glass of milk and three cookies before bed', DRINKS, {}, [/milk/i, /cookie/i]],
  ['a flat white at 8 and an espresso after lunch', DRINKS, { Coffee: 2 }, []],
  ['Dave had 6 pints, I just had the one', DRINKS, { Booze: 1 }, []],
  ['bout 20 puffs n a red bull', DRINKS, { Vapes: 20, Coffee: [0, 1] }, []],
  ['had some wine and a couple slices of pizza at Mias, feeling good', GLASSES, { Wine: 1 }, [/pizza/i], { did: 'mood.log' }],
  ['mug of mulled wine 🎄 and i am knackered', DRINKS, { Booze: 1 }, [], { did: 'mood.log' }],
  ['Had 2 coffees after the gym', DRINKS, { Coffee: 2 }, [], { read: [[2, 2]], left: ['after the gym'], note: /after the gym/i }],
  ['2 coffees and a croissant', DRINKS, { Coffee: 2 }, [/croissant/i], { read: [[2, 2]], left: ['a croissant'] }],
  ["had a glass of wine with dinner at Tom's", GLASSES, { Wine: 1 }, [], { read: [[1, 1]], left: ["at Tom's"], note: /tom's/i }],
  ['3 cigs and a coffee this morning waiting for the bus', SMOKES, { Cigarettes: 3, Coffee: 1 }, [], { read: [[1, 3], [2, 1]], left: ['waiting for the bus'], note: /waiting for the bus/i }],
  ['one coffee and a big glass of red watching telly', GLASSES, { Coffee: 1, Wine: [1, 2] }, [], { read: [[3, 1]], left: ['big glass of red watching telly'] }],
  ['2 beers and a kebab last night, feeling rough', DRINKS, { Booze: 2 }, [/kebab/i], { day: 1, read: [[1, 2]], back: 1, left: ['a kebab', 'rough'], did: 'mood.log' }],
  ['had a flat white and a chocolate brownie', DRINKS, { Coffee: 1 }, [/brownie/i], { read: [[2, 1]], left: ['a', 'chocolate brownie'] }],
  ['smoked 3 cigarettes, stressed about work', SMOKES, { Cigarettes: 3 }, [], { read: [[1, 3]], left: ['stressed about work'] }],
  ['2 pints at the pub with the lads yesterday', GLASSES, { Beer: 2 }, [], { day: 1, read: [[2, 2]], back: 1, left: ['at the pub with the lads'], note: /pub|lads/i }],
  ["another coffee because I'm knackered", DRINKS, { Coffee: 1 }, [], { read: [[2, 1]], left: ["because I'm knackered"] }],
  ['4 puffs outside work', DRINKS, { Vapes: 4 }, [], { read: [[3, 4]], left: ['outside work'], note: /outside work/i }],
  // Wanted, or asked after, and not had.
  ['craving a vape', DRINKS, {}, [], { did: 'urge.log', read: [[3, 1]], left: ['craving'] }],
  ['dying for a coffee', DRINKS, {}, [], { did: 'urge.log', read: [[2, 1]], left: ['dying'] }],
  ['fancy a pint', DRINKS, {}, [], { did: 'urge.log' }],
  ['average coffees a day', DRINKS, {}, [], { read: [[2, 1]], left: ['average'] }],
  // About the habit itself: nothing was had.
  ['My coffee is 95 mg of caffeine a cup', DRINKS, {}, [], { did: 'habit.edit', read: [[2, 95], [2, 1]], left: ['is', 'mg of caffeine'] }],
  ['my booze is 13% and a glass is 175 ml', DRINKS, {}, [], { did: 'habit.edit', read: [[1, 1]], left: ['is 13%', 'is 175 ml'] }],
  ['my limit is 3 coffees', DRINKS, {}, [], { did: 'habit.setLine', read: [[2, 3]], left: ['limit is'] }],
  ['coffee costs 3.50', DRINKS, {}, [], { did: 'habit.edit', read: [[2, 3.5]], left: ['costs'] }],
];

function misses(want, foods, extra, habits, r) {
  const out = [];
  // The log specialist names a habit by its number, a desk by its id.
  const number = (e) => e.habit ?? habits.findIndex(([id]) => id === e.habitId) + 1;
  const meals = r.actions.filter((a) => a.tool === 'meal.log').map((a) => a.input);
  const counted = meals.flatMap((m) => m.items.flatMap((item) => (item.counts ?? [])
    .map((c) => ({ habit: number(c), amount: c.quantity, date: m.day, time: m.time ?? '19:05', item }))));
  const alone = r.actions.filter((a) => a.tool === 'entry.log').map(({ input: e }) => ({ ...e, habit: number(e), amount: e.amount ?? e.quantity }));
  const logs = [...counted, ...alone];
  const eaten = JSON.stringify(meals.map((m) => [m.text, m.items.map((i) => i.name)]));
  habits.forEach(([, name], i) => {
    const got = logs.filter((e) => e.habit === i + 1).reduce((n, e) => n + e.amount, 0);
    const [least, most] = [want[name] ?? 0].flat().length === 2 ? want[name] : [want[name] ?? 0, want[name] ?? 0];
    if (got < least || got > most) out.push(`${name} ${got}, not ${least === most ? least : `${least} to ${most}`}`);
  });
  for (const f of foods) if (!f.test(eaten)) out.push(`no ${f.source} eaten`);
  const holds = { alcohol: ['alcoholG', 2], caffeine: ['caffeineMg', 20], sugar: ['kcal', 20] };
  for (const [i, [, name, , category]] of habits.entries()) {
    const [key, least] = holds[category] ?? [];
    if (key) for (const e of alone.filter((x) => x.habit === i + 1)) out.push(`${name} ${e.amount} with no food`);
    for (const { item } of counted.filter((x) => x.habit === i + 1)) {
      if (!key) out.push(`${item.name} is not food`);
      else if (!((item.nutrients?.[key] ?? 0) >= least && item.nutrients.kcal > 0)) out.push(`${item.name} has ${JSON.stringify(item.nutrients)}`);
    }
  }
  const named = meals.flatMap((m) => m.items.map((i) => i.name.toLowerCase()));
  if (new Set(named).size < named.length) out.push(`twice: ${named}`);
  const day = new Date(Date.UTC(2026, 11, 23) - (extra?.day ?? 0) * 86400000).toISOString().slice(0, 10);
  const when = logs.map((e) => (e.at ?? `${e.date}T${e.time}`).slice(0, 16));
  if (when.some((w) => w.slice(0, 10) !== day && /^\d{4}/.test(w))) out.push(`on ${when}, not ${day}`);
  if (extra?.now && when.some((w) => w.slice(11) < '18:50')) out.push(`at ${when}, not now`);
  if (extra?.did && !r.actions.some((a) => a.tool === extra.did)) out.push(`no ${extra.did}`);
  if (extra?.note && !logs.some((e) => extra.note.test(e.item ? e.item.counts.map((c) => c.note).join() : e.note))) out.push(`no note of ${extra.note.source}`);
  return out;
}

async function main() {
  const times = Number(process.argv[2] ?? 1);
  const only = process.argv[3]?.toLowerCase();
  const meter = new SpendMeter({ file: process.env.UAT_SPEND_FILE, cap: Number(process.env.UAT_SPEND_CAP_USD ?? 2), log: () => {} });
  const client = metered(new Anthropic({ maxRetries: 6 }), 'trial', meter);
  const runs = SAID.filter(([w, , , , extra]) => !only || (only === '--read' ? extra?.read : w.toLowerCase().includes(only))).flatMap((s) => Array.from({ length: times }, () => s));
  const before = meter.read().totalUsd;
  const lines = [];
  let right = 0;
  let next = 0;
  await Promise.all(Array.from({ length: 4 }, async () => {
    while (next < runs.length) {
      const [words, habits, want, foods, extra] = runs[next++];
      const day = new Date(Date.UTC(2026, 11, 23) - (extra?.back ?? 0) * 86400000).toISOString().slice(0, 10);
      const read = extra?.read && {
        reason: 'unreadWords', named: [], unread: extra.left, addHabit: null,
        entries: extra.read.map(([habit, amount]) => ({ habit, amount, date: day, time: extra.back ? '21:00' : '19:05' })),
      };
      const r = await say([words, [], { habits, read }], client, meter);
      const wrong = r.reason === 'ok' || !extra?.did && Object.keys(want).length + foods.length === 0 ? misses(want, foods, extra, habits, r) : [`${r.reason} ${r.api ?? ''}`];
      if (wrong.length === 0) right++;
      else lines.push(`"${words}" [${habits.map(([, n, u]) => `${n} in ${u}`).join(', ')}] ${r.ability}: ${wrong.join('; ')}`);
    }
  }));
  const counted = new Map();
  for (const l of lines.sort()) counted.set(l, (counted.get(l) ?? 0) + 1);
  for (const [l, n] of counted) console.log(`${n}x ${l}`);
  console.log(`\n${right} of ${runs.length} right, $${(meter.read().totalUsd - before).toFixed(3)}`);
}

if (require.main === module) main().catch((e) => { console.error(e.message); process.exit(1); });
