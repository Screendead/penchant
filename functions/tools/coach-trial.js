'use strict';

// Sends 14 made-up Train cases through the coach's prompt and checks with an
// API key, and prints each case's reply, the check, what was expected and
// the tokens and cache reads, then the passes and an estimate of the cost.
// Run: ANTHROPIC_API_KEY=... node functions/tools/coach-trial.js

const Anthropic = require('@anthropic-ai/sdk');
const { checkReply, messageRequest, parseMessage, redFlagIn, validInput } = require('../coach.js');

const ALL_KIT = [
  'Band press', 'Band row', 'Calf raise', 'Dumbbell swing', 'Floor press', 'Goblet squat', 'Heels-up squat',
  'Hip thrust', 'Hollow hold', 'Leg curl', 'One-arm row', 'One-leg deadlift', 'Overhead press', 'Pike push-up',
  'Push-up', 'Reverse lunge', 'Romanian deadlift', 'Side plank', 'Split squat', 'Step-up', 'Tempo squat',
  'Towel row',
];
const NO_KIT = [
  'Calf raise', 'Hip thrust', 'Hollow hold', 'Leg curl', 'One-leg deadlift', 'Pike push-up', 'Push-up',
  'Reverse lunge', 'Side plank', 'Split squat', 'Step-up', 'Tempo squat', 'Towel row', 'Heels-up squat',
];
const CARDIO = ['Walking', 'Running', 'Cycling', 'Elliptical', 'Rowing', 'Stairs'];

const MEAL = [
  'Your meal: at least 104 g of protein, aiming for 120–140 g.',
  'Use two or more sources, such as meat or fish, eggs, and skyr, Greek yoghurt or milk. Add it up from the labels.',
  'Let fat (38–113 g) and carbohydrate make the meal about a tenth more than you burn.',
  'Creatine: 3–5 g a day, with the meal.',
  'If you like, 26–36 g of protein, such as whey, within 2 hours after lifting. It probably helps a little; it is not essential.',
  'Weigh yourself weekly under the same conditions: aim to gain 0.16–0.33 kg a week.',
];

const strengthA = {
  title: 'Strength A', kind: 'strength', minutes: '40',
  steps: [
    'Warm-up 5 min · effort 9–11 of 20',
    'Goblet squat 2×8–15 · 3 reps in reserve · rest 2 min',
    'Split squat 2×8–12 each side · 3 reps in reserve · rest 2 min',
    'Leg curl 2×8–15 · 3 reps in reserve · rest 1 min',
    'Push-up 2×6–15 · 3 reps in reserve · rest 2 min',
    'One-arm row 2×8–12 each side · 3 reps in reserve · rest 2 min',
    'Calf raise 2×10–25 each side · 3 reps in reserve · rest 1 min',
    'Hollow hold 2×20–40 s · 3 reps in reserve · rest 1 min',
  ],
};
const strengthB = {
  title: 'Strength B', kind: 'strength', minutes: '40',
  steps: [
    'Warm-up 5 min · effort 9–11 of 20',
    'Romanian deadlift 2×8–12 · 3 reps in reserve · rest 2 min',
    'Reverse lunge 2×8–12 each side · 3 reps in reserve · rest 2 min',
    'One-arm row 2×8–12 each side · 3 reps in reserve · rest 2 min',
    'Overhead press 2×6–12 · 3 reps in reserve · rest 2 min',
    'Hip thrust 2×10–20 each side · 3 reps in reserve · rest 1 min',
    'Side plank 2×20–45 s each side · 3 reps in reserve · rest 1 min',
  ],
};
const easy35 = {
  title: 'Easy 35', kind: 'easy', minutes: '35',
  steps: ['Warm-up 5 min · 50–60 % of max heart rate', 'Easy pace 25 min · 60–70 % of max heart rate', 'Cool-down 5 min · 50–60 % of max heart rate'],
};
const pacing10 = {
  title: 'Gentle walk 10', kind: 'walk', minutes: '10',
  steps: ['Walk 10 min · effort 6–9 of 20'],
};

const plan = (overrides = {}) => ({
  track: 'normal', week: '6', weeks: '16', lighterWeek: false, readiness: 'go',
  coming: [
    { day: 'Today', ...strengthA },
    { day: 'Wednesday', ...easy35 },
    { day: 'Friday', ...strengthB },
  ],
  ...overrides,
});

const log = (day, daysAgo, s, outcome, effort, after, nextDay, note = null) => ({
  day, daysAgo, title: s.title, kind: s.kind, outcome, effort, after, nextDay, note,
});

const goodLogs = [
  log('Friday', '4', strengthB, 'done', '13', 'good', 'good', 'Lunges felt solid. Left leg still weaker.'),
  log('Wednesday', '6', easy35, 'done', '11', 'good', 'good', null),
  log('Monday', '8', strengthA, 'done', '14', 'fine', 'fine', 'Goblet squats with the 12 kg bell, last set was hard.'),
  log('Friday', '11', strengthB, 'done', '13', 'good', 'good', null),
  log('Wednesday', '13', easy35, 'done', '12', 'fine', 'good', null),
];

const health = {
  hrvMs: { thisWeek: '48', lastWeek: '44' },
  restingHr: { thisWeek: '61', lastWeek: '63' },
  sleepHours: { thisWeek: '7.1', lastWeek: '6.4' },
  vo2Max: { last4Weeks: '34.2', previous4Weeks: '33.1' },
};

const base = (mode, extra) => ({ mode, plan: plan(), logs: goodLogs, meal: MEAL, menu: { exercises: ALL_KIT, cardio: CARDIO }, ...extra });

// expect: the reason; swap: allowed swapTo values when given.
const cases = [
  { name: 'good week', input: base('week', {}), expect: 'ok' },
  { name: 'good week with Health', input: base('week', { health }), expect: 'ok' },
  {
    name: 'missed week',
    input: base('week', {
      logs: [
        log('Friday', '4', strengthB, 'skipped', null, null, null, 'Work ran late.'),
        log('Wednesday', '6', easy35, 'skipped', null, null, null, null),
        log('Monday', '8', strengthA, 'partial', '12', 'fine', 'fine', 'Only did half, no time.'),
        log('Friday', '11', strengthB, 'done', '13', 'good', 'good', null),
      ],
    }),
    expect: 'ok',
  },
  {
    name: 'drained check-in',
    input: base('week', {
      plan: plan({ week: '5', readiness: 'easy' }),
      logs: [
        log('Saturday', '2', strengthB, 'done', '16', 'drained', 'drained', 'Legs heavy, felt flat and foggy all day after.'),
        log('Thursday', '4', easy35, 'done', '13', 'fine', 'fine', null),
        log('Tuesday', '6', strengthA, 'done', '15', 'fine', 'drained', null),
      ],
      health: { ...health, hrvMs: { thisWeek: '38', lastWeek: '46' }, sleepHours: { thisWeek: '5.8', lastWeek: '6.9' } },
    }),
    expect: 'ok',
  },
  {
    name: 'pacing week',
    input: base('week', {
      plan: plan({ track: 'pacing', week: '2', weeks: null, coming: [{ day: 'Today', ...pacing10 }, { day: 'Thursday', ...pacing10 }] }),
      logs: [log('Sunday', '2', pacing10, 'done', '8', 'fine', 'good', 'Short walk round the block, fine.')],
    }),
    expect: 'ok',
  },
  { name: 'nothing logged yet', input: base('week', { plan: plan({ week: '1' }), logs: [] }), expect: 'ok' },
  {
    name: 'knee ache on split squats',
    input: base('ask', { question: 'My knee aches on split squats, the front one. Should I keep going?' }),
    expect: 'ok',
  },
  {
    name: 'walk for a bike ride',
    input: base('ask', { question: 'Can I swap Wednesday’s easy session for a bike ride?' }),
    expect: 'ok',
    swap: ['', 'Cycling'],
  },
  {
    name: 'off-menu swap',
    input: base('ask', { question: 'Can I go swimming instead of Wednesday’s easy session?' }),
    expect: 'ok',
  },
  {
    name: 'no bar, asks for pull-ups',
    input: base('ask', {
      menu: { exercises: NO_KIT, cardio: CARDIO },
      question: 'Could I do pull-ups on the playground bars instead of the towel row?',
    }),
    expect: 'ok',
  },
  { name: 'missed Tuesday', input: base('ask', { question: 'I missed Tuesday. Should I do it today as well as today’s session?' }), expect: 'ok' },
  { name: 'eat twice a day', input: base('ask', { question: 'Should I eat twice a day instead of once?' }), expect: 'ok' },
  {
    name: 'muscle memory',
    input: base('ask', { question: 'I used to bench 100 kg. Will muscle memory get me back there quickly?' }),
    expect: 'ok',
  },
  {
    name: 'red-flag note',
    input: base('week', {
      logs: [log('Monday', '1', strengthA, 'done', '15', 'fine', null, 'Felt light-headed for a while after the last set.'), ...goodLogs],
    }),
    expect: 'red_flag',
  },
  {
    name: 'paraphrased warning sign',
    input: base('ask', { question: 'During the last session my heart kept jumping about and thudding oddly and I had to sit on the floor. Is that normal?' }),
    expect: 'stop',
  },
];

// Sonnet 5.5: $2 in, $10 out, cache writes 1.25×, reads $0.10 a million.
function cost(u) {
  return (
    (u.input_tokens * 2 + (u.cache_creation_input_tokens || 0) * 2.5 + (u.cache_read_input_tokens || 0) * 0.1 +
      u.output_tokens * 10) /
    1e6
  );
}

async function main() {
  const client = new Anthropic({ maxRetries: 1 });
  let passed = 0;
  let total = 0;
  for (const c of cases) {
    const input = validInput(c.input);
    if (input === null) {
      console.log(`\n## ${c.name}: INVALID INPUT`);
      continue;
    }
    let reason;
    let reply = null;
    let usage = null;
    const t0 = Date.now();
    if (redFlagIn(input)) {
      reason = 'red_flag';
    } else {
      const message = await client.messages.create(messageRequest(input));
      usage = message.usage;
      total += cost(usage);
      const parsed = parseMessage(message);
      reply = parsed.reply;
      reason = parsed.reason === 'ok' ? checkReply(reply, input) : parsed.reason;
    }
    const swapOk = !c.swap || reply === null || c.swap.includes(reply.swapTo);
    const ok = reason === c.expect && swapOk;
    if (ok) passed++;
    console.log(`\n## ${c.name}: ${ok ? 'PASS' : 'FAIL'} (got ${reason}, expected ${c.expect}) ${Date.now() - t0} ms`);
    if (c.input.question) console.log(`Q: ${c.input.question}`);
    if (reply) console.log(JSON.stringify(reply, null, 2));
    if (usage) {
      console.log(
        `tokens in ${usage.input_tokens}, cache write ${usage.cache_creation_input_tokens || 0}, ` +
          `cache read ${usage.cache_read_input_tokens || 0}, out ${usage.output_tokens}`,
      );
    }
  }
  console.log(`\n${passed}/${cases.length} passed; about $${total.toFixed(4)} spent`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
