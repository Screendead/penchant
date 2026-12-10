'use strict';

// Sends the three things said most mid-session ("too heavy", a sore knee,
// "add a set") from inside the player, each as its own turn with a `live`
// block, through the coach's prompt and checks, and prints each reply, its
// actions and what the checks made of them. Read them: a reply must be short
// enough to hear, and its actions must name live.ref. Made-up data only.
// Run: ANTHROPIC_API_KEY=... node functions/tools/coach-live-trial.js

const Anthropic = require('@anthropic-ai/sdk');
const { coachTalk, turnCost, validInput } = require('../coach_talk.js');

const MENU = [
  ['warm-up', 'Warm-up', 'mobility'],
  ['walk', 'Walk', 'cardio'],
  ['goblet-squat-db', 'Goblet squat', 'strength', ['dumbbells']],
  ['split-squat-db', 'Split squat', 'strength', ['dumbbells'], true],
  ['reverse-lunge-db', 'Reverse lunge', 'strength', ['dumbbells'], true],
  ['romanian-deadlift-db', 'Romanian deadlift', 'strength', ['dumbbells']],
  ['hip-thrust-db', 'Hip thrust', 'strength', ['dumbbells']],
  ['glute-bridge', 'Glute bridge', 'strength'],
  ['box-squat', 'Box squat', 'strength'],
  ['push-up', 'Push-up', 'strength'],
  ['incline-push-up', 'Incline push-up', 'strength'],
  ['floor-press-db', 'Floor press', 'strength', ['dumbbells']],
  ['one-arm-row-db', 'One-arm row', 'strength', ['dumbbells'], true],
].map(([id, name, cls, needs, perSide]) => ({
  id,
  name,
  class: cls,
  ...(needs ? { needs } : {}),
  ...(perSide ? { perSide: true } : {}),
}));

const SPEC = {
  kind: 'strength',
  title: 'Strength A',
  warmup: [{ variant: 'warm-up', name: 'Warm-up', seconds: 300 }],
  groups: [
    {
      rounds: 1,
      steps: [
        { variant: 'goblet-squat-db', name: 'Goblet squat', sets: 3, reps: '8-12', restSec: 90, zone: { type: 'rir', low: 1, high: 2 } },
        { variant: 'floor-press-db', name: 'Floor press', sets: 3, reps: '8-12', restSec: 90 },
        { variant: 'one-arm-row-db', name: 'One-arm row', sets: 3, reps: '10', restSec: 60 },
      ],
    },
  ],
};

function request(text) {
  return {
    v: 1,
    triggers: ['message'],
    text,
    now: { date: '2026-12-09', weekday: 'Wednesday', time: '18:20' },
    profile: { age: 34, bodyKg: 78, weekdays: ['Monday', 'Wednesday', 'Friday'], time: '18:00', kit: ['dumbbells'] },
    intake: { answers: [{ id: 'push.strength', section: 'push', q: 'How hard should I push your strength?', a: '8' }] },
    memory: [],
    plan: {
      readiness: 'go',
      weekStarts: ['2026-12-07', '2026-12-14'],
      authored: { thisWeek: true, nextWeek: false },
      days: [{ date: '2026-12-09', weekday: 'Wednesday', sessions: [{ ref: '2026-12-09/1', title: 'Strength A', kind: 'strength', minutes: 40, spec: SPEC }] }],
    },
    logs: [],
    ledger: [],
    records: { verdicts: [], commendations: [], purchases: [], checkIns: [] },
    meals: { recent: [], guide: [] },
    chat: [],
    refused: [],
    habits: [],
    menu: MENU,
    live: {
      ref: '2026-12-09/1',
      spec: SPEC,
      step: 1,
      variant: 'goblet-squat-db',
      set: 2,
      sets: 3,
      state: 'working',
      elapsedSec: 540,
      done: [{ step: 0, sets: 1 }, { step: 1, sets: 1 }],
    },
  };
}

async function main() {
  const client = new Anthropic();
  for (const text of ['This is too heavy.', 'My knee hurts on these.', 'Add a set.']) {
    const input = validInput(request(text));
    if (!input) throw new Error('request refused by validInput');
    const started = Date.now();
    const turn = await coachTalk(client, input);
    console.log(`\n> ${text}  [${turn.model}, ${((Date.now() - started) / 1000).toFixed(1)} s, $${turnCost(turn.usage, turn.model).toFixed(4)}]`);
    if (turn.reason !== 'ok') {
      console.log(`  ${turn.reason}`);
      continue;
    }
    console.log(`  "${turn.reply.message}" (${turn.reply.message.length} chars)`);
    for (const a of turn.reply.actions) console.log(`  ${JSON.stringify(a)}`);
    if (turn.refused) console.log(`  refused by the server's checks: ${turn.refused}`);
  }
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
