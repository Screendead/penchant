'use strict';

// Sends the three things said most mid-session ("too heavy", a sore knee,
// "add a set") from inside the player, each as its own turn with a `live`
// block, through the coach's prompt and checks, and prints each reply, its
// actions and what the checks made of them. Read them: a reply must be short
// enough to hear, and its actions must name live.ref. Made-up data only.
// Run: ANTHROPIC_API_KEY=... node functions/tools/coach-live-trial.js

const Anthropic = require('@anthropic-ai/sdk');
const { checkTurnReply, messageRequest, parseMessage, validInput } = require('../coach_talk.js');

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
    profile: { age: 36, bodyKg: 84, weekdays: ['Monday', 'Wednesday', 'Friday'], time: '18:00', kit: ['dumbbells'] },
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
    const message = await client.messages.create(messageRequest(input));
    const parsed = parseMessage(message);
    console.log(`\n> ${text}`);
    if (parsed.reason !== 'ok') {
      console.log(`  ${parsed.reason}`);
      continue;
    }
    const check = checkTurnReply(parsed.reply, input.menu, input.now, input.live);
    console.log(`  "${parsed.reply.message}" (${parsed.reply.message.length} chars)`);
    (parsed.reply.actions || []).forEach((a, i) => {
      console.log(`  ${JSON.stringify(a)} -> ${check.actions[i] ?? 'ok'}`);
    });
  }
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
