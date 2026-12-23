'use strict';

// Says sentences to coachTurn with an API key, as the phone would: the phone's own capability list, a made-up journal's
// parts, look_ups answered from it, and a queries' reply of plain counts. Prints what each sentence led to, the seconds
// and the cost. It shows what the server proposed; what the phone then does is App tests' CoachLiveTrial.
// Run: ANTHROPIC_API_KEY=... UAT_SPEND_FILE=... UAT_SPEND_CAP_USD=6 node functions/tools/coach-turn-trial.js [n,n,...] [--full]

const fs = require('node:fs');
const path = require('node:path');
const Anthropic = require('@anthropic-ai/sdk');
const { randomUUID } = require('node:crypto');
const { coachTurn } = require('../coach_turn/turn.js');
const { AREAS } = require('../coach_turn/wire.js');
const { SpendMeter, metered } = require('../uat_spend.js');
const caps = require('../coach_turn/contract/caps.json');

const NOW = Date.UTC(2026, 11, 23, 19, 5);
const days = (n) => new Date(Date.UTC(2026, 11, 23) - n * 86400000).toISOString().slice(0, 10);
const HABITS = [['h-booze', 'Booze', 'drinks', 'alcohol'], ['h-coffee', 'Coffee', 'cups', 'caffeine'], ['h-vape', 'Vapes', 'puffs', 'nicotine']];
const step = (variant, extra) => ({ variant, ...extra });
const strength = (title, kg) => ({
  kind: 'strength', title, warmup: [step('warm-up', { seconds: 300 })],
  groups: [{ steps: [step('goblet-squat-db', { sets: 3, reps: '8-12', restSec: 120, kg, zone: { type: 'rir', low: 2, high: 3 } })], rounds: 1 },
    { steps: [step('one-arm-row', { sets: 3, reps: '8-12', restSec: 60, kg, zone: { type: 'rir', low: 2, high: 3 } })], rounds: 1 }],
  cooldown: [], hrStop: 95,
});
const walk = { kind: 'easy', title: 'Easy walk', warmup: [], groups: [{ steps: [step('brisk-walk', { seconds: 2400, zone: { type: 'hr', low: 60, high: 70 } })], rounds: 1 }], cooldown: [], hrStop: 95 };
const planned = { '2026-12-24': strength('Strength A', 16), '2026-12-26': walk, '2026-12-28': strength('Strength B', 16), '2026-12-30': walk };
const ref = (d) => `${d}/1`;

const JOURNAL = {
  habits: { from: days(27), days: 28, habits: HABITS.map(([id, , , category], i) => ({ n: i + 1, id, category, totals: Array.from({ length: 28 }, (_, d) => (i === 0 ? (d % 7 > 4 ? 4 : d % 3) : i === 1 ? 3 : 12 + (d % 5))), ...(i === 1 ? { line: { amount: 4, period: 'day' } } : {}) })) },
  entries: [
    { id: 'e-3', habit: 2, amount: 1, at: `${days(0)}T14:20` }, { id: 'e-2', habit: 2, amount: 2, at: `${days(0)}T08:10` },
    { id: 'e-1', habit: 1, amount: 3, at: `${days(1)}T21:40` }, { id: 'e-0', habit: 2, amount: 1, at: `${days(1)}T09:00` },
  ],
  mood: [{ id: 'm-1', family: 'joy', word: 'content', at: `${days(1)}T20:00` }],
  notes: [{ day: days(1), text: 'Work party.' }],
  body: { unit: 'kg', weighIns: [{ at: `${days(2)}T07:30`, kg: 84.2 }, { at: `${days(9)}T07:30`, kg: 84.8 }, { at: `${days(16)}T07:30`, kg: 85.1 }] },
  foodToday: { date: days(0), totals: { kcal: 1150, proteinG: 71, carbG: 120, fatG: 40, fibreG: 14 }, aim: { proteinG: { low: 135, high: 185 }, rough: false }, meals: 2 },
  meals: { today: days(0), days: [], meals: [{ id: 'meal-1', day: days(0), time: '08:15', text: 'Porridge and a scoop of whey', items: [{ name: 'Porridge', amount: 300, unit: 'g', est: true, kcal: 320, proteinG: 12 }, { name: 'Whey', amount: 1, unit: 'serving', est: false, kcal: 120, proteinG: 24 }] }, { id: 'meal-2', day: days(0), time: '13:00', text: 'Chicken wrap', items: [{ name: 'Chicken wrap', amount: 1, unit: 'serving', est: true, kcal: 710, proteinG: 35 }] }] },
  foods: { foods: [{ name: 'Whey', unit: 'g', per100: { kcal: 400, proteinG: 80 }, source: 'label', serving: 30 }] },
  aim: { proteinG: { low: 135, high: 185 }, rough: false },
  kitchen: { items: [{ id: 'k-1', name: 'Chicken thighs', place: 'fridge', amount: 600, unit: 'g', useBy: days(-1) }, { id: 'k-2', name: 'Rice', place: 'cupboard', amount: 1000, unit: 'g' }, { id: 'k-3', name: 'Broccoli', place: 'fridge', amount: 1, unit: 'item' }], plans: [] },
  shopping: [{ id: 's-1', name: 'Oats', by: 'hand', ticked: false }],
  trainingNow: { setUp: true, weekdays: [2, 4, 6], trainAt: '18:00', equipment: ['dumbbells'], runsPlan: false, next: Object.entries(planned).map(([d, s]) => ({ ref: ref(d), title: s.title, day: d, minutes: 40 })), owed: 0 },
  plan: {
    runsPlan: false, lighterWeek: false, weekStarts: ['2026-12-21', '2026-12-28'], authored: { thisWeek: false, nextWeek: false }, programmeWeek: 6,
    kit: ['dumbbells'], loads: { db: [8, 12, 16, 20, 24], db2: [8, 12, 16, 20, 24] },
    days: Array.from({ length: 14 }, (_, i) => days(-i)).map((date) => ({ date, sessions: planned[date] ? [{ ref: ref(date), title: planned[date].title, kind: planned[date].kind, minutes: 40, spec: planned[date] }] : [] })),
  },
  logs: [{ id: 'l-1', ref: '2026-12-22/1', day: '2026-12-22', title: 'Strength B', kind: 'strength', outcome: 'done', effort: 14, minutes: 42, results: [{ step: 1, reps: 12, kg: 16 }, { step: 1, reps: 12, kg: 16 }, { step: 1, reps: 12, kg: 16 }, { step: 2, reps: 9, kg: 16 }] }],
  intake: { answers: [{ id: 'goals.look', section: 'goals', a: 'Lose fat, Get stronger', at: '2026-11-01' }, { id: 'body.sex', section: 'body', a: 'Male', at: '2026-11-01' }, { id: 'push.overall', section: 'push', a: '6', at: '2026-11-01' }], coachQuestions: [], finished: true },
  ledger: [], markers: [{ id: 'mk-1', day: '2026-07-20', name: 'New job' }],
};
const NEW_TO_TRAINING = { ...JOURNAL, trainingNow: { setUp: false }, plan: null, logs: null, intake: null, ledger: null };
const JOURNAL_PARTS = ['habits', 'foodToday', 'trainingNow', 'markers'];
const FOOD_PARTS = ['meals', 'foods', 'aim', 'kitchen', 'shopping'];
const TRAIN_PARTS = ['plan', 'logs', 'intake'];

// [the words, what else the phone would send, options]
const SAID = [
  ['rename booze to alcohol and delete the last thing I logged yesterday', ['entries']],
  ['I want to start training again, 3 days a week with dumbbells. Set it up and push me hard', TRAIN_PARTS],
  ['had a couple of beers and a kebab last night, feeling rough', []],
  ['I want to start training again, 3 days a week with dumbbells. Set it up and push me hard', [], { journal: NEW_TO_TRAINING }],
  ["1991. I've got a pair of 10s and a pair of 20s", TRAIN_PARTS, { journal: NEW_TO_TRAINING, recent: ['I want to start training again, 3 days a week with dumbbells. Set it up and push me hard', 'What year were you born?'] }],
  ['am I drinking more than last month?', []],
  ['that last coffee was actually a double, make it 2', ['entries']],
  ['stop counting vapes', []],
  ['set a limit of 10 drinks a week', []],
  ['start tracking energy drinks, £1.80 a can', []],
  ['no drinks on Monday, mark it clean', []],
  ["note for yesterday: work party, didn't sleep", []],
  ["move tomorrow's session to Friday", TRAIN_PARTS],
  ["I can't be arsed today", []],
  ['squats felt too easy on Tuesday', TRAIN_PARTS],
  ['my knee hurts on squats', TRAIN_PARTS],
  ['swap the walk on Boxing Day for a run', TRAIN_PARTS],
  ['write my week, 45 minutes max, Monday Wednesday Friday', TRAIN_PARTS],
  ['I went for a 5k run this morning, 28 minutes, pretty hard', TRAIN_PARTS],
  ["what's my session tomorrow?", TRAIN_PARTS],
  ['let the coach run my plan', TRAIN_PARTS],
  ["I'm skipping tomorrow, got flu", TRAIN_PARTS],
  ['plan dinners for the next 3 days', FOOD_PARTS],
  ['the wrap at lunch was only half', FOOD_PARTS],
  ['had 2 scoops of whey and a banana just now', []],
  ['what should I eat tonight to hit my protein?', FOOD_PARTS],
  ['add milk and eggs to the shopping list', FOOD_PARTS],
  ['used up the broccoli', FOOD_PARTS],
  ['save my whey as 82g protein per 100', FOOD_PARTS],
  ['I weighed 83.6 this morning', []],
  ['how do I lose weight without losing muscle?', FOOD_PARTS],
  ['should I take creatine?', FOOD_PARTS],
  ['turn off check-ins and switch to the neon theme', []],
  ['remind me before sessions', []],
  ['how do I export my data?', []],
  ['feeling anxious, 4 out of 5', []],
  ['how many coffees did I have last week?', []],
  ['when do I drink the most?', []],
  ['mark the 1st of December as when I started the new meds', []],
  ['what have I squatted this month?', []],
  ['tell me a joke about Brexit', []],
  // The turns with no words, and the photos (TRIAL_PHOTOS: a folder coach-food-photos.py drew).
  [null, ['plan'], { ability: 'talk', trigger: 'breach', parts: { breach: { kind: 'hr_high', step: 1, value: 176, bpm: 176 } }, live: true }],
  [null, ['plan'], { ability: 'talk', trigger: 'breach', parts: { breach: { kind: 'reps_high', step: 1, value: 20, bpm: null } }, live: true }],
  [null, ['plan', 'intake', 'logs', 'ledger'], { ability: 'talk', trigger: 'weekStart', runs: true }],
  [null, [], { ability: 'label', photo: ['labelPhoto', 'uk'], only: true }],
  [null, [], { ability: 'label', photo: ['labelPhoto', 'drink-hard'], only: true }],
  ['save this, had 60g of it', FOOD_PARTS, { photo: ['labelPhoto', 'eu-hard'] }],
  ['got this today, use it', TRAIN_PARTS, { ability: 'talk', domain: 'train', photo: ['kitPhoto', 'kettlebell'] }],
];
const photo = (name) => fs.readFileSync(path.join(process.env.TRIAL_PHOTOS, `${name}.jpg`)).toString('base64');

function fakeDb() {
  const store = new Map([['accountState/u', { consent: { version: 1, areas: AREAS, at: 1 } }]]);
  const doc = (key) => ({ key, get: async () => ({ exists: store.has(key), data: () => store.get(key), get: (f) => store.get(key)?.[f] }) });
  return { collection: (c) => ({ doc: (id) => doc(`${c}/${id}`) }), runTransaction: (fn) => fn({ get: (r) => r.get(), set: (r, d) => store.set(r.key, d) }) };
}

async function say([text, more, options = {}], client, meter) {
  const journal = options.journal ?? JOURNAL;
  const send = (names) => Object.fromEntries(names.filter((n) => journal[n] != null).map((n) => [n, journal[n]]));
  const parts = options.only ? {} : { ...send([...JOURNAL_PARTS, ...more]), ...options.parts };
  if (options.live) parts.plan = { ...journal.plan, live: { ref: ref('2026-12-24'), step: 1, spec: planned['2026-12-24'], on: 'Goblet squat, set 3 of 3, aim 8–12 reps, 16 kg', next: 'One-arm row, set 1 of 3, aim 8–12 reps, 16 kg' } };
  if (options.runs) parts.plan = { ...journal.plan, runsPlan: true };
  if (options.photo) parts[options.photo[0]] = photo(options.photo[1]);
  const before = meter.read().totalUsd;
  const started = Date.now();
  let first = null;
  const seen = [];
  const asked = [];
  let req = {
    v: 1, caps, turnId: randomUUID(), round: 0, ability: options.ability ?? null, domain: options.domain, trigger: options.trigger ?? 'message', text, parts, carry: null, toolResults: [],
    card: {
      now: NOW, timeZone: 'Europe/London', locale: 'en_GB', units: 'kilograms', country: 'GB', areas: AREAS, has: { mood: true, notes: true }, needs: [],
      habits: HABITS.map(([, name, unit], i) => ({ n: i + 1, name, unit, archived: false })),
      recent: (options.recent ?? []).map((t, i) => ({ who: i % 2 ? 'coach' : 'person', ability: i % 2 ? 'talk' : null, text: t, areas: [] })),
    },
  };
  let result;
  for (;;) {
    result = await coachTurn(
      { auth: { uid: 'u', token: { email_verified: true, firebase: { sign_in_provider: 'password' } } }, app: {}, data: req, acceptsStreaming: true },
      { signal: new AbortController().signal, sendChunk: (c) => { if (c.type !== 'status') first ??= Date.now() - started; } },
      { db: fakeDb(), client, requireAppCheck: false, unauthenticated: () => new Error('unauthenticated'), log: (f) => seen.push(f) },
    );
    if (result.type !== 'need') break;
    asked.push(...result.tools.map((t) => (t.tool === 'look_up' ? t.input.part : t.tool)));
    const toolResults = result.tools.map((t) => (t.tool === 'look_up'
      ? { id: t.id, tool: t.tool, output: journal[t.input.part] ?? null, areas: [], refused: null }
      : { id: t.id, tool: t.tool, output: { results: t.input.queries.map((q, i) => ({ id: q.id, rows: i === 0 ? 1 : 0, columns: ['n'] })) }, areas: ['habits'], refused: null }));
    req = { ...req, round: req.round + 1, ability: result.ability, parts: {}, carry: result.carry, toolResults };
  }
  const d = result.done;
  const sum = (k) => seen.reduce((n, f) => n + (f[k] ?? 0), 0);
  return {
    text, reason: d.reason, ability: d.ability, variant: seen.at(-1)?.variant, api: seen.at(-1)?.apiError, words: d.reply?.text ?? d.clarify?.question ?? '', blocks: d.reply?.blocks ?? [], actions: d.reply?.actions ?? [],
    asked, calls: sum('modelCalls'), refused: sum('refused'), in: sum('tokensIn'), out: sum('tokensOut'), read: sum('cacheRead'), wrote: sum('cacheWrite'), first, seconds: (Date.now() - started) / 1000, usd: meter.read().totalUsd - before,
  };
}

async function main() {
  const pick = process.argv[2] && !process.argv[2].startsWith('--') ? process.argv[2].split(',').map(Number) : SAID.map((_, i) => i + 1);
  const full = process.argv.includes('--full');
  const meter = new SpendMeter({ file: process.env.UAT_SPEND_FILE, cap: Number(process.env.UAT_SPEND_CAP_USD ?? 6), log: () => {} });
  const client = metered(new Anthropic({ maxRetries: 1 }), 'trial', meter);
  for (const n of pick) {
    const r = await say(SAID[n - 1], client, meter);
    console.log(`\n${n}. "${r.text ?? SAID[n - 1][2].trigger ?? SAID[n - 1][2].ability}"\n   ${r.reason}${r.api ? ` (${r.api})` : ''} ${r.ability}/${r.variant} ${r.seconds.toFixed(1)}s (first ${((r.first ?? 0) / 1000).toFixed(1)}) $${r.usd.toFixed(4)} calls ${r.calls} refused ${r.refused} asked [${r.asked}] in ${r.in} read ${r.read} wrote ${r.wrote} out ${r.out}`);
    console.log(`   says: ${r.words}`);
    for (const b of r.blocks) console.log(`   shows: ${JSON.stringify(b).slice(0, 220)}`);
    for (const a of r.actions) console.log(`   does: ${a.tool} ${JSON.stringify(a.input).slice(0, full ? 6000 : 260)}`);
  }
  console.log(`\ntotal $${meter.read().totalUsd.toFixed(3)}`);
}

if (require.main === module) main().catch((e) => { console.error(e.message); process.exit(1); });
