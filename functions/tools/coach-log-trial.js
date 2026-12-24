'use strict';

// Says everyday logging sentences to coachTurn and scores what it would log: every habit the words name is there in the
// right amount, nothing is logged that was not said, and the food is there too. Prints each miss and the share right.
// Run: ANTHROPIC_API_KEY=... UAT_SPEND_FILE=... UAT_SPEND_CAP_USD=2 node functions/tools/coach-log-trial.js [times] [only words containing]

const Anthropic = require('@anthropic-ai/sdk');
const { say } = require('./coach-turn-trial.js');
const { SpendMeter, metered } = require('../uat_spend.js');

const set = (...rows) => rows.map(([name, unit, category]) => [`h-${name}`, name, unit, category]);
const DRINKS = set(['Booze', 'drinks', 'alcohol'], ['Coffee', 'cups', 'caffeine'], ['Vapes', 'puffs', 'nicotine']);
const GLASSES = set(['Wine', 'glasses', 'alcohol'], ['Beer', 'pints', 'alcohol'], ['Coffee', 'cups', 'caffeine']);
const UNITS = set(['Alcohol', 'units', 'alcohol'], ['Cigarettes', 'cigarettes', 'nicotine'], ['Sweets', 'portions', 'sugar']);
const CANS = set(['Weed', 'joints', 'cannabis'], ['Energy drinks', 'cans', 'caffeine'], ['Chocolate', 'bars', 'sugar']);

// [words, habits, {habit: amount or [least, most]}, foods as patterns, {day: days back, food: false for no meal at all}]
const SAID = [
  ['Had a mug of mulled wine and some lebkuchen (5 or 6 small ones)', DRINKS, { Booze: 1 }, [/lebkuchen/i]],
  ['Had a mug of mulled wine and some lebkuchen (5 or 6 small ones)', GLASSES, { Wine: 1 }, [/lebkuchen/i]],
  ['Had a mug of mulled wine and some lebkuchen (5 or 6 small ones)', UNITS, { Alcohol: [1, 4], Sweets: [0, 6] }, [/lebkuchen/i]],
  ["glass of prosecco at the in-laws'", DRINKS, { Booze: 1 }, []],
  ["glass of prosecco at the in-laws'", GLASSES, { Wine: 1 }, []],
  ['two large glasses of red with dinner', GLASSES, { Wine: [2, 3] }, []],
  ['split a bottle of wine with Sam over dinner', GLASSES, { Wine: [2, 3] }, []],
  ['finished a bottle of red', GLASSES, { Wine: [4, 6] }, []],
  ['finished a bottle of red', DRINKS, { Booze: [4, 7] }, []],
  ['pint of Guinness and a packet of crisps', DRINKS, { Booze: 1 }, [/crisps/i]],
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
  ['pack of Haribo and 3 fags', UNITS, { Cigarettes: 3, Sweets: 1 }, [/haribo/i]],
  ['double vodka coke then two halves of lager', UNITS, { Alcohol: [3.5, 5] }, []],
  ['bacon sandwich, orange juice, black coffee', DRINKS, { Coffee: 1 }, [/bacon/i]],
];

function misses(want, foods, extra, habits, r) {
  const out = [];
  const logs = r.actions.filter((a) => a.tool === 'entry.log').map((a) => a.input);
  const meals = JSON.stringify(r.actions.filter((a) => a.tool === 'meal.log').map((a) => [a.input.text, (a.input.items ?? []).map((i) => i.name)]));
  habits.forEach(([, name], i) => {
    const got = logs.filter((e) => e.habit === i + 1).reduce((n, e) => n + e.amount, 0);
    const [least, most] = [want[name] ?? 0].flat().length === 2 ? want[name] : [want[name] ?? 0, want[name] ?? 0];
    if (got < least || got > most) out.push(`${name} ${got}, not ${least === most ? least : `${least} to ${most}`}`);
  });
  for (const f of foods) if (!f.test(meals)) out.push(`no ${f.source} eaten`);
  const day = new Date(Date.UTC(2026, 11, 23) - (extra?.day ?? 0) * 86400000).toISOString().slice(0, 10);
  if (logs.some((e) => e.date !== undefined && e.date !== day)) out.push(`on ${logs.map((e) => e.date)}, not ${day}`);
  return out;
}

async function main() {
  const times = Number(process.argv[2] ?? 1);
  const only = process.argv[3]?.toLowerCase();
  const meter = new SpendMeter({ file: process.env.UAT_SPEND_FILE, cap: Number(process.env.UAT_SPEND_CAP_USD ?? 2), log: () => {} });
  const client = metered(new Anthropic({ maxRetries: 3 }), 'trial', meter);
  const runs = SAID.filter(([w]) => !only || w.toLowerCase().includes(only)).flatMap((s) => Array.from({ length: times }, () => s));
  const before = meter.read().totalUsd;
  const lines = [];
  let right = 0;
  let next = 0;
  await Promise.all(Array.from({ length: 12 }, async () => {
    while (next < runs.length) {
      const [words, habits, want, foods, extra] = runs[next++];
      const r = await say([words, [], { habits }], client, meter);
      const wrong = r.reason === 'ok' || Object.keys(want).length + foods.length === 0 ? misses(want, foods, extra, habits, r) : [`${r.reason} ${r.api ?? ''}`];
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
