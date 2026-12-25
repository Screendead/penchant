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
const { Allowance } = require('../coach_turn/allowance.js');
const { AREAS } = require('../coach_turn/wire.js');
const { logFromCard } = require('../coach_turn/log_part.js');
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

const totals = (habits) => ({ from: days(27), days: 28, habits: habits.map(([id, , , category], i) => ({ n: i + 1, id, category, totals: Array.from({ length: 28 }, (_, d) => (i === 0 ? (d % 7 > 4 ? 4 : d % 3) : i === 1 ? 3 : 12 + (d % 5))), ...(i === 1 ? { line: { amount: 4, period: 'day' } } : {}) })) });
const JOURNAL = {
  habits: totals(HABITS),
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

// What the coach keeps: sent with every turn once there is any of it.
const set = (n, reps, kg) => ({ step: n, reps, kg });
const BOOK = {
  remembered: [{ id: 'm1', topic: 'preference', note: 'Hates running', day: '2026-11-20' }, { id: 'm2', topic: 'schedule', note: 'Trains before work, never after 7 pm', day: '2026-11-20' }],
  coachBook: {
    weekToGrade: '2026-12-14', grades: [{ week: '2026-12-07', grade: 'C' }], praise: [],
    commitments: [{ id: 'k1', what: 'Three walks by the end of the week', by: '2026-12-27', measure: 'workouts', target: 3, have: 1, status: 'open' }],
    checkIns: [{ at: '2026-12-23T18:30', ms: Date.UTC(2026, 11, 23, 18, 30), topic: 'session', text: 'How are the legs after the squats?', due: true }],
    purchases: [{ id: 'p1', item: 'An exercise mat', status: 'open', day: '2026-12-16' }],
  },
  outsideTraining: [{ id: 'w1', day: '2026-12-20', activity: 'walking', minutes: 50, km: 4.6 }],
  ledger: [
    { ref: '2026-12-15/1', title: 'Strength A', outcome: 'done' }, { ref: '2026-12-17/1', title: 'Easy walk', outcome: 'missed', skip: 'owed' }, { ref: '2026-12-19/1', title: 'Strength B', outcome: 'done' },
  ],
  logs: [
    { id: 'l-1', ref: '2026-12-22/1', day: '2026-12-22', title: 'Strength B', kind: 'strength', outcome: 'done', effort: 14, minutes: 42, results: [set(1, 12, 16), set(1, 12, 16), set(1, 12, 16), set(2, 9, 16)], feedback: { load: 'easy', enjoy: 4, pain: ['left knee'], next: 'more' } },
    { id: 'l-0', ref: '2026-12-19/1', day: '2026-12-19', title: 'Strength B', kind: 'strength', outcome: 'done', effort: 15, minutes: 40, results: [set(1, 10, 16), set(1, 10, 16), set(1, 9, 16), set(2, 8, 16)] },
    { id: 'l-9', ref: '2026-12-15/1', day: '2026-12-15', title: 'Strength A', kind: 'strength', outcome: 'done', effort: 13, minutes: 38, results: [set(1, 10, 16), set(1, 9, 16)] },
  ],
};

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
  // What it keeps, and when it speaks first.
  ["remember I can't stand burpees", [], { parts: BOOK }],
  ['from January I work nights, Wednesday to Friday', [], { parts: BOOK }],
  ["I'm fine with running again, you can plan runs", TRAIN_PARTS, { parts: BOOK }],
  ["I'll get three sessions in by Sunday, promise", TRAIN_PARTS, { parts: BOOK }],
  ['ask me on Boxing Day evening how the walk went', TRAIN_PARTS, { parts: BOOK }],
  ['let me off the three walks', [], { parts: BOOK }],
  ['what do you know about me?', ['intake'], { parts: BOOK }],
  ['had a glass of wine, and by the way red meat gives me reflux', [], { parts: BOOK }],
  ['I got the mat you suggested', [], { parts: BOOK }],
  ["don't make me make up the walk from last week, I was ill", TRAIN_PARTS, { parts: BOOK }],
  ['what should I buy next for the strength days? about £80', TRAIN_PARTS, { parts: BOOK }],
  [null, TRAIN_PARTS, { ability: 'talk', trigger: 'afterSession', runs: true, parts: BOOK }],
  [null, TRAIN_PARTS, { ability: 'talk', trigger: 'weekReview', runs: true, parts: BOOK }],
  [null, TRAIN_PARTS, { ability: 'talk', trigger: 'checkInDue', runs: true, parts: BOOK }],
  // What is so already, or asked already, is said rather than proposed.
  ['run my plan for me from now on', TRAIN_PARTS, { runs: true, parts: BOOK }],
  ['what else do you need to know about me to train me properly? put the questions where I can answer them later', [...TRAIN_PARTS, 'intake'], { parts: BOOK }],
  ['I bought it: Loop pull-up assist band, black (30-60 lb)', TRAIN_PARTS, { runs: true, parts: { ...BOOK, coachBook: { ...BOOK.coachBook, purchases: [{ id: 'p8', item: 'Loop pull-up assist band, black (30-60 lb)', status: 'bought', day: '2026-12-23', thisWeek: true }] } } }],
  ['I bought it: Doorway pull-up bar', TRAIN_PARTS, { runs: true, parts: { ...BOOK, coachBook: { ...BOOK.coachBook, purchases: [{ id: 'p7', item: 'Doorway pull-up bar', status: 'bought', day: '2026-12-23', thisWeek: true }] } } }],
  ["I'll run twenty k by sunday week, hold me to it", TRAIN_PARTS, { parts: BOOK }],
  ['I did a long walk on sunday, that should count for the one I owe you', TRAIN_PARTS, { runs: true, parts: BOOK }],
  ['anything else you need to know to train me? ask me three things', TRAIN_PARTS, { runs: true, parts: BOOK }],
  // The weights they own, answered on the card a moment ago and not yet in the kit.
  ["I've answered your training questions.", TRAIN_PARTS, { runs: true, parts: { ...BOOK, plan: { ...JOURNAL.plan, loads: undefined }, intake: { ...JOURNAL.intake, coachQuestions: [{ id: 'c1', section: 'kit', q: 'Which dumbbells do you own, in kg, and do you have two of each?', kind: 'text', state: 'answered' }], answers: [...JOURNAL.intake.answers, { id: 'c1', section: 'kit', q: 'Which dumbbells do you own, in kg, and do you have two of each?', a: 'Pairs of 10, 14 and 20', at: '2026-12-23' }, { id: 'c2', section: 'health', q: 'Does hanging from a bar bother your shoulder?', a: 'Yes', at: '2026-12-23' }] } } }],
  // Photos kept in an album (photos1): this message's, then an old one looked at again.
  ['save this one', FOOD_PARTS, { photos: ['foodPhotos', 'uk'] }],
  ['', FOOD_PARTS, { photos: ['foodPhotos', 'plate'] }],
  ['', FOOD_PARTS, { photos: ['foodPhotos', 'us', 'drink', 'plate'] }],
  ["compare this with last month's", TRAIN_PARTS, { photos: ['trainPhotos', 'front2'] }],
  ['', TRAIN_PARTS, { photos: ['trainPhotos', 'front2'] }],
  ['got this today, use it', TRAIN_PARTS, { photos: ['trainPhotos', 'kettlebell'] }],
  ['what did that granola label say about protein?', FOOD_PARTS, { album: true }],
  ['and how much salt was in it?', FOOD_PARTS, { album: true, recent: ['what did that granola label say about protein?', '9.6 g per 100.'] }],
  ['how much sugar was in that orange drink I sent you?', []],
  ['delete that photo of me from November', [], { album: true }],
  ["what's different about me since the photo from October?", TRAIN_PARTS, { photos: ['trainPhotos', 'front2'] }],
  ['had 60g of this', FOOD_PARTS, { photos: ['foodPhotos', 'uk-hard'] }],
  // Something to log and something to answer, in one breath.
  ['had a pint of cider and a packet of crisps, and what should I do about push-ups on monday with this shoulder?', [...TRAIN_PARTS], { runs: true, parts: BOOK }],
  ['two coffees and a pastry. is that more caffeine than I usually have by now?', [], {}],
];
// The album behind them, and the picture each stands for; f1 was deleted.
const ALBUM = [
  { id: 'f1', day: '2026-10-20', kind: 'body', note: 'Front, relaxed', file: null }, { id: 'f3', day: '2026-11-21', kind: 'body', note: 'Front, relaxed, even light', file: 'front1' },
  { id: 'f4', day: '2026-12-12', kind: 'label', note: 'Hilltop Oat & Honey Granola, back label, 443 kcal and 9.6 g protein per 100 g', file: 'uk' },
  { id: 'f5', day: '2026-12-14', kind: 'label', note: 'Brightwell Orange Boost, 500 ml, back label', file: 'drink' },
];
const albumRows = ALBUM.map(({ file, ...row }) => row);
JOURNAL.album = albumRows;
const photo = (name) => fs.readFileSync(path.join(process.env.TRIAL_PHOTOS, `${name}.jpg`)).toString('base64');

const lookedAt = (ids) => {
  const there = ids.flatMap((id) => ALBUM.filter((p) => p.id === id && p.file)).map((p) => ({ id: p.id, day: p.day, data: photo(p.file) }));
  return { photos: there, gone: ids.filter((id) => !there.some((p) => p.id === id)) };
};

async function say([text, more, options = {}], client, meter) {
  const habits = options.habits ?? HABITS;
  const journal = options.habits ? { ...JOURNAL, habits: totals(habits), entries: [] } : options.journal ?? JOURNAL;
  const send = (names) => Object.fromEntries(names.filter((n) => journal[n] != null).map((n) => [n, journal[n]]));
  const parts = options.only ? {} : { ...send([...JOURNAL_PARTS, ...more]), ...options.parts };
  if (options.live) parts.plan = { ...journal.plan, live: { ref: ref('2026-12-24'), step: 1, spec: planned['2026-12-24'], on: 'Goblet squat, set 3 of 3, aim 8–12 reps, 16 kg', next: 'One-arm row, set 1 of 3, aim 8–12 reps, 16 kg' } };
  if (options.runs) parts.plan = { ...journal.plan, runsPlan: true };
  if (options.photos) {
    parts[options.photos[0]] = options.photos.slice(1).map((name, i) => ({ id: `f${6 + i}`, day: days(0), data: photo(name) }));
    parts.album = [...albumRows, ...parts[options.photos[0]].map(({ id, day }) => ({ id, day }))];
  }
  if (options.album) parts.album = albumRows;
  if (options.photo) parts[options.photo[0]] = photo(options.photo[1]);
  const before = meter.read().totalUsd;
  const started = Date.now();
  let first = null;
  const seen = [];
  const asked = [];
  let req = {
    v: 1, caps, turnId: randomUUID(), round: 0, ability: options.ability ?? (options.photos ? 'talk' : null), domain: options.domain ?? { foodPhotos: 'food', trainPhotos: 'train' }[options.photos?.[0]], trigger: options.trigger ?? 'message', text, parts, carry: null, toolResults: [],
    card: {
      now: NOW, timeZone: 'Europe/London', locale: 'en_GB', units: 'kilograms', country: 'GB', areas: AREAS, has: { mood: true, notes: true }, needs: [],
      habits: habits.map(([, name, unit], i) => ({ n: i + 1, name, unit: `1 ${unit.replace(/(ss|sh)es$/, '$1').replace(/([^s])s$/, '$1')}`, archived: false })),
      recent: (options.recent ?? []).map((t, i) => ({ who: i % 2 ? 'coach' : 'person', ability: i % 2 ? 'talk' : null, text: t, areas: [] })),
    },
  };
  // The phone read part of the words itself, and names the step.
  if (options.read) req = { ...req, ability: 'log', parts: { log: { ...logFromCard(req.card, text), read: options.read } } };
  let result;
  for (;;) {
    result = await coachTurn(
      { auth: { uid: 'u', token: { email_verified: true, firebase: { sign_in_provider: 'password' } } }, app: {}, data: req, acceptsStreaming: true },
      { signal: new AbortController().signal, sendChunk: (c) => { if (c.type !== 'status') first ??= Date.now() - started; } },
      { allowance: new Allowance(), client, requireAppCheck: false, unauthenticated: () => new Error('unauthenticated'), log: (f) => seen.push(f) },
    );
    if (result.type !== 'need') break;
    asked.push(...result.tools.map((t) => (t.tool === 'look_up' ? t.input.part : t.tool)));
    const toolResults = result.tools.map((t) => (t.tool === 'look_up'
      ? { id: t.id, tool: t.tool, output: journal[t.input.part] ?? null, areas: [], refused: null }
      : t.tool === 'see_photos' ? { id: t.id, tool: t.tool, output: lookedAt(t.input.photos), areas: ['training', 'food'], refused: null }
      : { id: t.id, tool: t.tool, output: { results: t.input.queries.map((q, i) => ({ id: q.id, rows: i === 0 ? 1 : 0, columns: ['n'] })) }, areas: ['habits'], refused: null }));
    req = { ...req, round: req.round + 1, ability: result.ability, parts: Object.fromEntries(Object.entries(parts).filter(([k]) => k === options.photos?.[0])), carry: result.carry, toolResults };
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

module.exports = { say };
if (require.main === module) main().catch((e) => { console.error(e.message); process.exit(1); });
