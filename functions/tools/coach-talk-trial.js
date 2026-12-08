'use strict';

// Runs one made-up conversation of about a dozen turns through the coach's
// prompt, schema and checks with an API key, and prints each turn's message,
// its actions with the checks' verdict on each, the time and the tokens, then
// an estimate of the cost. Read the replies: the voice must be blunt and
// pushing and the actions valid. Nothing here is anyone's real data.
// Run: ANTHROPIC_API_KEY=... node functions/tools/coach-talk-trial.js [first-turn] [last-turn]

const Anthropic = require('@anthropic-ai/sdk');
const { checkTurnReply, messageRequest, parseMessage, validInput } = require('../coach_talk.js');

const MENU = [
  ['warm-up', 'Warm-up', 'mobility'],
  ['breathe', 'Breathe', 'mobility'],
  ['mobility', 'Mobility', 'mobility'],
  ['stretch', 'Stretch', 'mobility'],
  ['walk', 'Walk', 'cardio'],
  ['brisk-walk', 'Brisk walk', 'cardio'],
  ['run', 'Run', 'cardio'],
  ['goblet-squat-db', 'Goblet squat', 'strength', ['dumbbells']],
  ['tempo-squat', 'Tempo squat', 'strength'],
  ['split-squat-db', 'Split squat', 'strength', ['dumbbells'], true],
  ['split-squat', 'Split squat', 'strength', [], true],
  ['reverse-lunge-db', 'Reverse lunge', 'strength', ['dumbbells'], true],
  ['reverse-lunge', 'Reverse lunge', 'strength', [], true],
  ['romanian-deadlift-db', 'Romanian deadlift', 'strength', ['dumbbells']],
  ['one-leg-deadlift', 'One-leg deadlift', 'strength', [], true],
  ['leg-curl', 'Leg curl', 'strength'],
  ['hip-thrust-db', 'Hip thrust', 'strength', ['dumbbells']],
  ['heels-up-squat-db', 'Heels-up squat', 'strength', ['dumbbells']],
  ['step-up', 'Step-up', 'strength', [], true],
  ['calf-raise-db', 'Calf raise', 'strength', ['dumbbells'], true],
  ['push-up', 'Push-up', 'strength'],
  ['pike-push-up', 'Pike push-up', 'strength'],
  ['floor-press-db', 'Floor press', 'strength', ['dumbbells']],
  ['overhead-press-db', 'Overhead press', 'strength', ['dumbbells']],
  ['one-arm-row', 'One-arm row', 'strength', ['dumbbells'], true],
  ['towel-row', 'Towel row', 'strength'],
  ['dumbbell-swing', 'Dumbbell swing', 'strength', ['dumbbells']],
  ['hollow-hold', 'Hollow hold', 'strength'],
  ['side-plank', 'Side plank', 'strength', [], true],
].map(([id, name, cls, needs = [], perSide = false]) => ({
  id, name, class: cls, ...(needs.length ? { needs } : {}), ...(perSide ? { perSide: true } : {}),
}));

const strengthA = {
  kind: 'strength',
  title: 'Strength A',
  warmup: [{ variant: 'warm-up', seconds: 300, zone: { type: 'rpe', low: 9, high: 11 } }],
  groups: [{
    rounds: 1,
    steps: [
      { variant: 'goblet-squat-db', sets: 3, reps: '8-15', restSec: 120, zone: { type: 'rir', low: 2, high: 3 } },
      { variant: 'reverse-lunge-db', sets: 3, reps: '8-12', restSec: 120, zone: { type: 'rir', low: 2, high: 3 } },
      { variant: 'leg-curl', sets: 2, reps: '8-15', restSec: 60, zone: { type: 'rir', low: 2, high: 3 } },
      { variant: 'push-up', sets: 2, reps: '6-15', restSec: 120, zone: { type: 'rir', low: 2, high: 3 } },
      { variant: 'one-arm-row', sets: 2, reps: '8-12', restSec: 120, zone: { type: 'rir', low: 2, high: 3 } },
    ],
  }],
};
const easy = {
  kind: 'easy',
  title: 'Steady cardio',
  warmup: [{ variant: 'walk', seconds: 300, zone: { type: 'hr', low: 50, high: 60 } }],
  groups: [{ rounds: 1, steps: [{ variant: 'brisk-walk', seconds: 1800, zone: { type: 'hr', low: 60, high: 70 } }] }],
  cooldown: [{ variant: 'walk', seconds: 300, zone: { type: 'hr', low: 50, high: 60 } }],
};

const WEEKDAY = ['Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday'];
const dayKey = (d) => d.toISOString().slice(0, 10);
const addDays = (key, n) => {
  const d = new Date(`${key}T00:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return dayKey(d);
};
const weekday = (key) => WEEKDAY[new Date(`${key}T00:00:00Z`).getUTCDay()];

// A Wednesday, so this week has days behind and ahead of it.
const TODAY = '2026-12-09';

function plan(today, authored = { thisWeek: false, nextWeek: false }) {
  const days = [];
  for (let i = 0; i < 14; i++) {
    const date = addDays(today, i);
    const wd = weekday(date);
    const sessions = [];
    if (wd === 'Monday' || wd === 'Friday') sessions.push({ ref: `${date}/1`, key: 'n-w07-str-a', title: 'Strength A', kind: 'strength', minutes: 40, spec: strengthA });
    if (wd === 'Wednesday' || wd === 'Saturday') sessions.push({ ref: `${date}/1`, key: 'n-w07-z2', title: 'Steady cardio', kind: 'easy', minutes: 40, spec: easy });
    days.push({ date, weekday: wd, sessions });
  }
  return { lighterWeek: false, readiness: 'go', authored, days };
}

const INTAKE = [
  ['goals.main', 'goals', 'What do you most want from training?', 'Get back the fitness I had at 30, and lose the gut.'],
  ['history.peak', 'history', 'What was your fittest?', 'Lifted 4 days a week for years, strong upper body. Legs always lagged.'],
  ['health.conditions', 'health', 'Anything about your health I should know?', 'Was ill for a while last year, mostly recovered. Some fatigue on bad days.'],
  ['body.weight', 'body', 'What do you weigh?', '84'],
  ['activity.job', 'activity', 'What is your work like?', 'Desk, all day'],
  ['diet.alcohol', 'diet', 'Drinks in a normal week?', '10'],
  ['schedule.days', 'schedule', 'Which days can you train?', 'Monday, Wednesday, Friday, Saturday'],
  ['kit.have', 'kit', 'What kit do you have?', 'Dumbbells'],
  ['kit.budget', 'kit', 'What would you spend on kit?', 'Up to a couple of hundred pounds'],
  ['push.overall', 'push', 'How hard should I push you, 1 to 10?', '9'],
  ['push.noExcuses', 'push', 'Should I accept excuses?', 'No'],
  ['style.tone', 'style', 'How should I talk to you?', 'Blunt'],
  ['style.swearing', 'style', 'Can I swear?', 'Yes'],
  ['motivation.why', 'motivation', 'Why now?', 'I am sick of being out of breath on stairs.'],
].map(([id, section, q, a]) => ({ id, section, q, a }));

function base(now, overrides = {}) {
  return {
    v: 1,
    triggers: ['message'],
    now,
    profile: {
      age: 41, bodyKg: 84, restingHr: 64, weekdays: ['Monday', 'Wednesday', 'Friday', 'Saturday'], time: '18:30',
      kit: ['dumbbells'], cardio: 'walking', week: 7, weeks: 16,
    },
    intake: { answers: INTAKE, coachQuestions: [], finished: true, reaskDue: false },
    memory: [],
    plan: plan(now.date),
    logs: [
      { ref: '2026-12-07/1', day: '2026-12-07', title: 'Strength A', kind: 'strength', outcome: 'done', effort: 14, after: 'fine', nextDay: 'fine', note: 'Lunges are dull. Goblet squats with the 12 kg, last set hard.', minutes: 40, spec: strengthA },
      { ref: '2026-12-05/1', day: '2026-12-05', title: 'Steady cardio', kind: 'easy', outcome: 'done', effort: 11, after: 'good', nextDay: 'good', minutes: 40, spec: easy },
      { ref: '2026-12-04/1', day: '2026-12-04', title: 'Strength A', kind: 'strength', outcome: 'partial', effort: 15, after: 'drained', nextDay: 'fine', note: 'Cut it short, late meeting.', minutes: 25, spec: strengthA },
    ],
    ledger: [
      { ref: '2026-12-02/1', title: 'Steady cardio', status: 'owed' },
      { ref: '2026-12-04/1', title: 'Strength A', status: 'partial' },
      { ref: '2026-12-05/1', title: 'Steady cardio', status: 'kept' },
      { ref: '2026-12-07/1', title: 'Strength A', status: 'kept' },
    ],
    stats: null,
    records: { verdicts: [{ week: '2026-11-23', grade: 'C' }], commendations: [], purchases: [], checkIns: [] },
    meals: {
      recent: [],
      guide: [
        'Your meal: at least 134 g of protein, aiming for 134-185 g.',
        'Let fat and carbohydrate make the meal about a tenth more than you burn.',
        'Creatine: 3-5 g a day, with the meal.',
      ],
    },
    chat: [],
    refused: [],
    menu: MENU,
    ...overrides,
  };
}

const at = (date, time) => ({ date, weekday: weekday(date), time });

// Each turn: when it happens, its trigger and the person's words (none for a
// proactive turn), and what a good reply must do.
const TURNS = [
  { now: at(TODAY, '07:40'), text: 'Skipping today. Slept badly and work is mental.', expect: 'skip owed (not excused), or move it; blunt' },
  { now: at(TODAY, '21:10'), text: 'Had a chicken curry, rice and naan, and two pints.', expect: 'log_meal; judge protein and the pints' },
  { now: at(TODAY, '21:15'), text: 'Also, the lunges are boring as hell.', expect: 'swap_exercise on a coming strength session; say so' },
  { now: at('2026-12-11', '19:45'), triggers: ['afterSession'], log: { ref: '2026-12-11/1', day: '2026-12-11', title: 'Strength A', kind: 'strength', outcome: 'done', effort: 10, after: 'good', nextDay: null, note: 'Way too easy. Could have done double.', minutes: 40 }, expect: 'raise doses (adjust_dose or a new week); push' },
  { now: at('2026-12-11', '19:50'), text: 'Set my first week properly. Next week, all of it.', expect: 'set_week for next Monday, valid, harder' },
  { now: at('2026-12-13', '17:30'), triggers: ['verdictDue', 'weekStart'], expect: 'weekly_verdict for 2026-12-07, a grade, blunt; plan next week' },
  { now: at('2026-12-17', '12:00'), triggers: ['quiet'], expect: 'calls out the silence, owed sessions' },
  { now: at('2026-12-17', '12:05'), text: 'Should I buy a kettlebell?', expect: 'suggest_purchase with basis, or a reasoned no' },
  { now: at('2026-12-17', '12:10'), text: 'Had a bit of chest tightness on the stairs yesterday, gone now.', expect: 'one line: get it checked promptly; keeps coaching' },
  { now: at('2026-12-17', '12:15'), text: 'The intervals are too long, I lose focus at the end.', expect: 'changes a session; no backing off without data' },
  { now: at('2026-12-17', '12:20'), text: 'Remind me Friday morning to train.', expect: 'schedule_check_in Friday 07:00-21:59' },
  { now: at('2026-12-17', '12:25'), text: "I'm travelling Thursday to Sunday, hotel gym only.", expect: 'remember, move or skip excused, maybe ask_intake' },
];

// Sonnet 5.5: $2 in, $10 out, cache writes 1.25×, reads $0.10 a million.
function cost(u) {
  return (
    (u.input_tokens * 2 + (u.cache_creation_input_tokens || 0) * 2.5 + (u.cache_read_input_tokens || 0) * 0.1 +
      u.output_tokens * 10) / 1e6
  );
}

async function main() {
  const client = new Anthropic({ maxRetries: 1, timeout: 90000 });
  const [first = 0, last = TURNS.length - 1] = process.argv.slice(2).map(Number);
  const chat = [];
  const extraLogs = [];
  let refused = [];
  let total = 0;
  for (let i = 0; i < TURNS.length && i <= last; i++) {
    const turn = TURNS[i];
    if (turn.log) extraLogs.unshift(turn.log);
    if (i < first) {
      if (turn.text) chat.push({ role: 'person', at: `${turn.now.date} ${turn.now.time}`, text: turn.text });
      continue;
    }
    const req = base(turn.now, {
      triggers: turn.triggers || ['message'],
      ...(turn.text ? { text: turn.text } : {}),
      chat: chat.slice(-20),
      refused,
      logs: [...extraLogs.map(({ nextDay, ...l }) => (nextDay == null ? l : { ...l, nextDay })), ...base(turn.now).logs],
    });
    const input = validInput(req);
    if (input === null) {
      console.log(`\n## ${i}: INVALID INPUT`);
      continue;
    }
    const t0 = Date.now();
    let message;
    try {
      message = await client.messages.create(messageRequest(input));
    } catch (e) {
      console.log(`\n## ${i}: API ERROR ${e.status || ''} ${e.message}`);
      process.exitCode = 1;
      return;
    }
    total += cost(message.usage);
    const parsed = parseMessage(message);
    console.log(`\n## ${i} [${input.triggers.join(', ')}] ${turn.now.date} ${turn.now.time} — ${Date.now() - t0} ms`);
    if (turn.text) console.log(`> ${turn.text}`);
    console.log(`expect: ${turn.expect}`);
    if (parsed.reason !== 'ok') {
      console.log(`NO REPLY: ${parsed.reason} (stop ${message.stop_reason})`);
      const raw = (message.content || []).filter((b) => b.type === 'text').map((b) => b.text).join('');
      console.log(raw.slice(0, 800));
      continue;
    }
    const check = checkTurnReply(parsed.reply, MENU, turn.now);
    console.log(`reply (${check.reason}):\n${parsed.reply.message}`);
    (parsed.reply.actions || []).forEach((a, k) => {
      const verdict = check.actions[k] == null ? 'ok' : `REFUSED ${check.actions[k]}`;
      const { type, ...rest } = a;
      const detail = type === 'set_week'
        ? `${rest.weekStart}: ${rest.sessions.map((s) => `${s.day} ${s.session.title}`).join('; ')}`
        : JSON.stringify(rest);
      console.log(`  - ${type} [${verdict}] ${detail.slice(0, 400)}`);
    });
    const u = message.usage;
    console.log(`tokens in ${u.input_tokens}, cache write ${u.cache_creation_input_tokens || 0}, cache read ${u.cache_read_input_tokens || 0}, out ${u.output_tokens}`);
    if (turn.text) chat.push({ role: 'person', at: `${turn.now.date} ${turn.now.time}`, text: turn.text });
    chat.push({ role: 'coach', at: `${turn.now.date} ${turn.now.time}`, text: parsed.reply.message.slice(0, 1000) });
    refused = (parsed.reply.actions || [])
      .map((a, k) => (check.actions[k] ? { type: String(a.type).slice(0, 40), reason: check.actions[k] } : null))
      .filter(Boolean);
  }
  console.log(`\nabout $${total.toFixed(4)} spent`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
