'use strict';

// A coach request as large as a real one gets: about 100 menu items, 70-odd
// answered intake questions, 28 days of logs with their specs and results,
// 14 planned days the coach wrote, and everything shared. The menu and the
// questions' wording are read from the app's source; the person is made up.
// Run it to see what each part of the request costs in tokens (free:
// count_tokens): ANTHROPIC_API_KEY=... node functions/tools/coach-full-request.js

const fs = require('node:fs');
const path = require('node:path');
const { addDays, mondayOf, weekday } = require('./coach-talk-sim.js');

const LIB = path.join(__dirname, '..', '..', 'lib', 'train');
const read = (file) => fs.readFileSync(path.join(LIB, file), 'utf8');
const quoted = (s) => [...s.matchAll(/'((?:[^'\\]|\\.)*)'/g)].map((m) => m[1].replace(/\\'/g, '\'')).join('');

const KIT = ['dumbbells', 'band', 'bench', 'gym'];
const LOADS = {
  db: [2.5, 5, 7.5, 10, 12.5, 15, 17.5, 20, 22.5, 25, 27.5, 30],
  db2: [2.5, 5, 7.5, 10, 12.5, 15, 17.5, 20, 22.5, 25, 27.5, 30],
};

function fullMenu() {
  const items = new Map();
  const add = (chunk, name, cls) => {
    const id = /\bid: '([^']+)'/.exec(chunk)?.[1];
    if (!id || !name || items.has(id)) return;
    const needs = [...(/needs: <Equipment>\{([^}]*)\}/.exec(chunk)?.[1] ?? '').matchAll(/Equipment\.(\w+)/g)].map((m) => m[1]);
    if (!needs.every((n) => KIT.includes(n))) return;
    const load = /load: LoadKind\.(\w+)/.exec(chunk)?.[1];
    items.set(id, {
      id, name, class: cls, ...(needs.length ? { needs } : {}),
      ...(/perSide: true/.test(chunk) ? { perSide: true } : {}), ...(load ? { load } : {}),
    });
  };
  for (const c of read('programme.dart').split('_Variant(').slice(1)) add(c, /^\s*'([^']+)'/.exec(c)?.[1], 'strength');
  for (const [file, cls] of [['home_menu.dart', 'HomeVariant'], ['gym_menu.dart', 'GymVariant']]) {
    for (const c of read(file).split(`  ${cls}(\n`).slice(1)) add(c, /name: '([^']+)'/.exec(c)?.[1], 'strength');
  }
  for (const c of read('timed_menu.dart').split('  TimedMove(\n').slice(1)) {
    add(c, /name: '([^']+)'/.exec(c)?.[1], /VariantClass\.(\w+)/.exec(c)?.[1]);
  }
  return [...items.values()];
}

const ANSWERS = {
  'goals.main': 'I want to run a 10k without walking, lose the weight I put on since I changed jobs, and stop feeling wrecked by 3pm.',
  'goals.look': 'Lose fat, Get stronger, Go further or faster',
  'goals.more': 'An event or a race, Better health overall',
  'goals.first': 'What I can do',
  'goals.sport': 'Running',
  'goals.number': '10 km in under 60 minutes by spring, and 70 kg on the scales.',
  'goals.date': 'A local 10k on 14 March.',
  'goals.win': 'Nine sessions done out of twelve and no week with nothing in it.',
  'history.peak': 'At 27. Netball twice a week, ran a half marathon in 2:05.',
  'history.yearsOff': '6',
  'history.longest': 'Six months to a year',
  'history.tried': 'Couch to 5k twice, both times stopped at week 6 when work got busy. A gym plan from a magazine, bored in three weeks.',
  'health.conditions': 'Mild asthma, I carry a blue inhaler and use it maybe twice a month in winter.',
  'health.injuries': 'Rolled my right ankle in 2019, stiff on uneven ground. Left knee aches going downstairs after long runs.',
  'health.pain': 'Knees, Neck',
  'health.painMoves': 'Deep lunges and running downhill. Squats to a box are fine, cycling is fine.',
  'health.meds': 'Inhaler, vitamin D.',
  'health.hrMeds': 'No',
  'health.stairs': 'A bit out of breath',
  'health.restingHr': '64',
  'health.energy': '5',
  'body.sex': 'Female',
  'body.pregnancy': 'No',
  'body.menopause': 'Not there yet',
  'body.cycle': 'Regular',
  'body.weight': '76',
  'body.height': '168',
  'body.goalWeight': '70',
  'activity.now': 'A walk at lunch if it is dry. Nothing else most weeks.',
  'activity.steps': '3,000 to 6,000',
  'activity.job': 'Sitting',
  'activity.sitting': '10',
  'activity.best': '5 km in 34 minutes, in September.',
  'strength.pushUps': '4',
  'strength.squats': '30',
  'strength.lifts': 'Deadlift 60 kg x 5 in the gym last winter.',
  'diet.yesterday': 'Two coffees, no breakfast. Meal deal sandwich and crisps at 1. Biscuits at 4. Pasta with pesto and chicken at 8, two glasses of wine.',
  'diet.meals': '3',
  'diet.protein': 'Once a day',
  'diet.alcohol': '8',
  'diet.caffeine': '4',
  'diet.way': 'Anything',
  'diet.avoid': 'Prawns, I am allergic. Not a fan of cottage cheese.',
  'sleep.hours': '6.5',
  'habits.share': 'Yes',
  'habits.worst': 'Wine on a weeknight. I skip the next morning every time.',
  'schedule.days': 'Tuesday, Thursday, Saturday, Sunday',
  'schedule.time': 'Before work',
  'schedule.minutes': '45',
  'schedule.sessions': '4',
  'schedule.busy': 'Last week of every month, month-end close.',
  'kit.have': 'Dumbbells, Resistance bands, A bench',
  'kit.gym': 'Yes',
  'kit.gymKind': 'A chain gym ten minutes from work',
  'kit.outside': 'Flat canal path from the door, a hilly park a mile away.',
  'kit.budget': 'Up to 100',
  'push.overall': '7',
  'push.cardio': '8',
  'push.strength': '7',
  'push.food': '4',
  'push.sleep': '5',
  'push.noExcuses': 'No',
  'style.tone': 'Straight, with some warmth',
  'style.swearing': 'No',
  'style.skip': 'Ask why, then hold me to it',
  'style.excuses': 'Hear me out once',
  'style.praise': 'When I have earned it',
  'style.quiet': 'After a couple of days',
  'motivation.why': 'My sister signed us both up for the 10k and I do not want to walk it.',
  'motivation.quit': 'Month-end at work, missed two weeks, felt like I had blown it.',
  'now.stress': '6',
  'now.barrier': 'Getting out of bed in the dark.',
};
const IDS = { hrMedsId: 'health.hrMeds', sexId: 'body.sex', pregnancyId: 'body.pregnancy', menopauseId: 'body.menopause', cycleId: 'body.cycle' };

function fullIntake() {
  const out = [];
  for (const c of read('coach/intake_bank.dart').split('\n  IntakeQuestion(').slice(1)) {
    const m = /\bid:\s*(?:'([^']+)'|(\w+))/.exec(c);
    const id = m[1] ?? IDS[m[2]];
    const q = quoted(/\btext:\s*((?:\s*'(?:[^'\\]|\\.)*')+)/.exec(c)[1]).slice(0, 200);
    out.push({ id, section: /IntakeSection\.(\w+)/.exec(c)[1], q, ...(ANSWERS[id] != null ? { a: ANSWERS[id] } : { skipped: true }) });
  }
  return out;
}

const hr = (low, high) => ({ type: 'hr', low, high });
const rir = (low, high) => ({ type: 'rir', low, high });
const cool = { variant: 'walk', name: 'Walk', seconds: 300, zone: hr(50, 60), bounds: { hr: { high: 65 } }, cue: 'Let it come down. Breathe through your nose if you can.' };
const opener = {
  variant: 'warm-up', name: 'Warm-up', seconds: 300, zone: { type: 'rpe', low: 9, high: 11 },
  moves: [{ id: 'mobility', seconds: 120 }, { id: 'brisk-walk', seconds: 180 }],
};
const lift = (variant, name, sets, reps, kg, cue, low = 1, high = 2) => ({
  variant, name, sets, reps, ...(kg ? { kg } : {}), restSec: 90, zone: rir(low, high),
  bounds: { ...(kg ? { kg: { low: kg - 2.5, high: kg + 2.5 } } : {}), reps: { low: 6, high: 15 } }, cue,
});
const FULL = {
  kind: 'strength', title: 'Full body strength', warmup: [opener],
  groups: [{
    rounds: 1,
    steps: [
      lift('goblet-squat-db', 'Goblet squat', 3, '8-12', 15, 'Sit to the box. Stop the knee drifting in.'),
      lift('romanian-deadlift-db', 'Romanian deadlift', 3, '8-12', 15, 'Hips back, soft knees, long spine.'),
      lift('floor-press-db', 'Floor press', 3, '8-12', 10, 'Elbows at 45 degrees, pause on the floor.'),
      lift('one-arm-row', 'One-arm row', 3, '10-12', 12.5, 'Pull to the hip, not the shoulder.'),
      lift('side-plank', 'Side plank', 2, '20-30 s', null, 'Hips high, breathe.'),
    ],
  }],
  cooldown: [cool], hrStop: 95,
  why: 'Squat, hinge, push and pull twice a week keeps muscle on while the weight comes off and takes load off the knee.',
};
const EASY = {
  kind: 'easy', title: 'Easy run-walk', warmup: [{ variant: 'brisk-walk', name: 'Brisk walk', seconds: 300, zone: hr(50, 60) }],
  groups: [{
    rounds: 6,
    steps: [
      { variant: 'run', name: 'Run', seconds: 240, zone: hr(65, 75), bounds: { hr: { low: 57, high: 80 } }, cue: 'Slow enough to talk in sentences.' },
      { variant: 'walk', name: 'Walk', seconds: 60, zone: hr(50, 65), bounds: { hr: { high: 75 } } },
    ],
  }],
  cooldown: [cool], hrStop: 95, why: 'Four minutes running, one walking: more time on your feet without the knee paying for it.',
};
const INTERVALS = {
  kind: 'intervals', title: '3-minute intervals', warmup: [{ variant: 'brisk-walk', name: 'Brisk walk', seconds: 480, zone: hr(55, 70) }],
  groups: [{
    rounds: 5,
    steps: [
      { variant: 'run', name: 'Run', seconds: 180, zone: hr(85, 92), bounds: { hr: { low: 78, high: 95 } }, cue: 'Hard but even. The last one as fast as the first.' },
      { variant: 'walk', name: 'Walk', seconds: 120, zone: hr(55, 70), bounds: { hr: { high: 80 } }, cue: 'Walk it properly. Inhaler to hand if you need it.' },
    ],
  }],
  cooldown: [cool], hrStop: 98, why: 'Fifteen minutes of hard work a week is what moves your 10k pace.',
};
const LONG = {
  ...EASY, title: 'Long run-walk', groups: [{ ...EASY.groups[0], rounds: 10 }],
  why: 'The long one. Never more than a tenth longer than your longest in the last month.',
};
const WEEK = { Tuesday: FULL, Thursday: INTERVALS, Saturday: LONG, Sunday: FULL };
const MINUTES = { 'Full body strength': 45, 'Easy run-walk': 40, '3-minute intervals': 40, 'Long run-walk': 60 };

function fullRequest({ date = '2026-12-09', time = '20:10', text, triggers = ['message'], chat = [] } = {}) {
  const days = [];
  for (let i = 0; i < 14; i++) {
    const d = addDays(date, i);
    const spec = WEEK[weekday(d)];
    days.push({
      date: d, weekday: weekday(d),
      sessions: spec ? [{ ref: `${d}/1`, key: `c-${d.replace(/-/g, '')}-1`, title: spec.title, kind: spec.kind, minutes: MINUTES[spec.title], spec }] : [],
    });
  }
  const logs = [];
  const ledger = [];
  for (let i = 1; i <= 28; i++) {
    const d = addDays(date, -i);
    const spec = WEEK[weekday(d)];
    if (!spec) continue;
    const ref = `${d}/1`;
    if (i === 10 || i === 17) {
      ledger.unshift({ ref, title: spec.title, status: i === 10 ? 'owed' : 'excused', why: i === 10 ? 'Overslept after wine.' : 'Month-end, worked to midnight.' });
      continue;
    }
    ledger.unshift({ ref, title: spec.title, status: i === 20 ? 'partial' : 'kept' });
    const strength = spec.kind === 'strength';
    logs.push({
      ref, day: d, title: spec.title, kind: spec.kind, outcome: i === 20 ? 'partial' : 'done', effort: strength ? 14 : spec.kind === 'intervals' ? 17 : 12,
      after: 'good', nextDay: i % 3 ? 'fine' : 'good', minutes: MINUTES[spec.title],
      ...(i === 4 ? { note: 'Knee was grumbly coming down the canal steps but fine on the flat.' } : {}),
      spec: i > 14 && strength ? { ...spec, groups: [{ rounds: 1, steps: spec.groups[0].steps.map((x) => (x.kg ? { ...x, kg: x.kg - 2.5 } : x)) }] } : spec,
      ...(strength ? {
        results: spec.groups[0].steps.slice(0, 4).flatMap((x, k) => [12, 11, 10].map((reps) => ({ step: k + 1, reps: i < 8 ? reps + 1 : reps, kg: i > 14 ? x.kg - 2.5 : x.kg }))),
      } : {}),
      heart: strength ? { minutes: 44, avgBpm: 118, maxBpm: 149 } : { minutes: 41, avgBpm: 146, maxBpm: 178, belowMin: 4, inMin: 28, aboveMin: 9 },
      feedback: { enjoy: spec === INTERVALS ? 3 : 4, load: i < 8 && strength ? 'easy' : 'right', next: i < 8 && strength ? 'more' : 'same', ...(i === 4 ? { pain: ['knee'] } : {}) },
    });
  }
  const series = (base, n, wobble) => Array.from({ length: n }, (_, i) => ({ date: addDays(date, i - n), value: base + ((i * 37) % wobble) }));
  return {
    v: 1, caps: ['train2'], triggers, ...(text ? { text } : {}),
    now: { date, weekday: weekday(date), time },
    profile: {
      age: 41, bodyKg: 75.2, restingHr: 64, weekdays: ['Tuesday', 'Thursday', 'Saturday', 'Sunday'], time: '07:00', kit: KIT,
      cardio: 'running', loads: LOADS,
    },
    intake: { answers: fullIntake(), coachQuestions: [{ id: 'c1', section: 'health', q: 'Does the knee hurt on the bike as well?', state: 'answered' }], finished: true, reaskDue: false },
    memory: [
      ['injury', 'Left knee aches on downhill running and deep lunges; box squats and cycling are fine.'],
      ['preference', 'Hates lunges of every kind. Never programme them.'],
      ['schedule', 'Month-end close: the last three working days of each month are late nights.'],
      ['life', 'Running the 10k on 14 March with her sister.'],
      ['health', 'Mild asthma; blue inhaler before hard intervals in the cold.'],
      ['food', 'Allergic to prawns.'],
      ['preference', 'Prefers the canal path; the park only when she wants hills.'],
      ['schedule', 'Trains before work, out of the door by 07:00.'],
    ].map(([topic, note], i) => ({ id: `m${i + 1}`, topic, note, at: addDays(date, -25 + i * 2) })),
    plan: { lighterWeek: false, runsPlan: true, readiness: 'go', weekStarts: [mondayOf(date), addDays(mondayOf(date), 7)], authored: { thisWeek: true, nextWeek: true }, days },
    logs, ledger,
    stats: {
      points: 640, level: 'Steady', changeThisWeek: 30, streak: 3, longestStreak: 5, sessionsThisWeek: 1, sessionsLastWeek: 4, minutesThisWeek: 45,
      minutesLastWeek: 190, doneShare4Weeks: 0.88, owed: 1, moves14Days: 1, medals14Days: ['First 5 km without a walk'],
      nextMedals: [{ id: 'week-4', title: 'Four clean weeks', progress: '3 of 4' }],
    },
    records: {
      verdicts: [['B', 2], ['C', 9], ['B', 16]].map(([grade, back]) => ({ week: mondayOf(addDays(date, -back - 5)), grade })),
      commendations: ['Finished the intervals in the rain'],
      purchases: [{ id: 'p1', item: 'Reflective running vest', costLow: 12, costHigh: 25, currency: 'GBP', status: 'bought' }], checkIns: [],
    },
    meals: {
      recent: Array.from({ length: 12 }, (_, i) => ({
        day: addDays(date, -Math.floor(i / 2) - 1), time: i % 2 ? '13:00' : '19:45',
        text: i % 2 ? 'Chicken salad wrap, an apple and a yoghurt' : 'Salmon, new potatoes and greens, one glass of wine', proteinG: i % 2 ? 32 : 41, kcal: i % 2 ? 520 : 690,
      })),
      guide: [
        'A day: at least 120 g of protein, aiming for 140-160 g.', 'Over 3 meals: about 50 g of protein in each.',
        'Sources: meat, fish, eggs, dairy, tofu, beans; add them up from labels.',
        'Eat a little below what you burn, with fat at 38 g or more.', 'Creatine: 3-5 g a day, optional.', 'Weight: down 0.4-0.5 kg a week, weighed under the same conditions.',
      ],
    },
    chat,
    refused: [],
    commitments: [{ id: 'k1', what: 'Three runs before the weekend after next', made: addDays(date, -3), by: addDays(date, 8), measure: 'sessions', target: 3, have: 1, status: 'open' }],
    menu: fullMenu(),
    health: {
      hrvMs: { thisWeek: 41, lastWeek: 44 }, restingHr: { thisWeek: 62, lastWeek: 61 }, sleepHours: { thisWeek: 6.4, lastWeek: 6.9 },
      vo2Max: { last4Weeks: 34.1, previous4Weeks: 33.2 }, steps: series(5200, 14, 4100), workoutMinutes: series(0, 14, 61),
      bodyKg: Array.from({ length: 12 }, (_, i) => ({ weekStart: addDays(mondayOf(date), (i - 11) * 7), meanKg: Math.round((77.6 - i * 0.22) * 10) / 10 })),
    },
    workouts: Array.from({ length: 10 }, (_, i) => ({
      id: `w${i + 1}`, date: addDays(date, -1 - i), time: i % 3 === 2 ? '14:30' : '07:05', activity: i % 3 === 2 ? 'walking' : i % 3 ? 'running' : 'strength', minutes: 40 + i,
      ...(i % 3 === 1 ? { km: 5.2 } : {}), avgHr: 120 + i * 2, planned: i % 3 !== 2,
    })),
    habits: [['Wine', 'glasses', 4], ['Coffee', 'cups', 5], ['Vape', 'puffs', 1], ['Phone in bed', 'times', 2]].map(([name, unit, max], k) => ({
      name, unit, days: Array.from({ length: 28 }, (_, i) => ({ date: addDays(date, i - 27), total: (i * 7 + k * 3) % max })),
    })),
    findings: [
      ['Wine', 'trainMissed', 'use', 0.31, 0.12, 0.5, 'share of sessions', 0.002, 'After evenings with Wine logged, you miss 31 % more of the next day\'s sessions.'],
      ['Wine', 'sleepAsleep', 'dose', -18, -29, -7, 'min', 0.004, 'Each glass of Wine goes with 18 min less sleep that night.'],
      ['Coffee', 'sleepAsleep', 'lastUse', -22, -38, -6, 'min', 0.01, 'On days your last Coffee is after 15:00 you sleep 22 min less.'],
    ].map(([habit, outcome, kind, effect, low, high, unit, pValue, statement]) => ({ habit, outcome, kind, lagDays: 1, effect, low, high, unit, days: 74, pValue, statement })),
    calendar: {
      busy: Array.from({ length: 14 }, (_, i) => addDays(date, i)).filter((d) => !['Saturday', 'Sunday'].includes(weekday(d)))
        .flatMap((d) => [['09:00', '11:30'], ['13:00', '14:00'], ['15:00', '16:30']].map(([a, b]) => ({ start: `${d}T${a}`, end: `${d}T${b}` }))),
    },
    block: {
      start: addDays(mondayOf(date), -28), weeks: 12, week: 5, goal: 'Run 10 km in under 60 minutes on 14 March.',
      phases: [{ weeks: 4, name: 'Base', focus: 'Easy time on feet, two strength days' }, { weeks: 5, name: 'Build', focus: 'One interval day, long run up to 70 minutes' }, { weeks: 3, name: 'Sharpen', focus: 'Race-pace work, less volume' }],
      retests: [{ id: 't1', day: addDays(mondayOf(date), 12), title: 'Timed 5 km', measure: 'minutes', placed: false }, { id: 't2', day: addDays(mondayOf(date), 47), title: 'Timed 5 km again', measure: 'minutes', placed: false }],
      results: [{ title: 'Timed 5 km', measure: 'minutes', day: addDays(mondayOf(date), -27), value: 34.2 }],
    },
  };
}

async function main() {
  const Anthropic = require('@anthropic-ai/sdk');
  const { MODEL, validInput } = require('../coach_talk.js');
  const r = fullRequest({ text: 'Skipping tomorrow, I slept badly.' });
  if (validInput(r) == null) throw new Error('the request does not pass validInput');
  const client = new Anthropic();
  const count = async (v) => (await client.messages.countTokens({
    model: MODEL, messages: [{ role: 'user', content: typeof v === 'string' ? v : JSON.stringify(v) }],
  })).input_tokens;
  const parts = [['whole', r], ...Object.entries(r)];
  const noSpecs = { ...r.plan, days: r.plan.days.map((d) => ({ ...d, sessions: d.sessions.map(({ spec: _s, ...s }) => s) })) };
  parts.push(['plan without specs', noSpecs], ['logs without specs', r.logs.map(({ spec: _s, ...l }) => l)]);
  for (const [name, v] of parts) console.log(`${String(await count(v)).padStart(6)}  ${name}`);
  console.log(`menu items ${r.menu.length}, answers ${r.intake.answers.length}, logs ${r.logs.length}, ${JSON.stringify(r).length} characters`);
}

if (require.main === module) {
  main().catch((e) => {
    console.error(e.message);
    process.exit(1);
  });
}

module.exports = { fullRequest };
