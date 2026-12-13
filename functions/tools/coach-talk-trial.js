'use strict';

// Runs one made-up conversation of about a dozen turns through the coach's
// prompt and checks with an API key, applies each reply's actions to a
// simulated state (coach-talk-sim.js) so the next turn sees them, and prints
// each turn's message, its actions with what became of each, the time and the
// tokens, then an estimate of the cost. A turn whose words claim a change
// that no applied action made is flagged; read it, the flag is a guess. Read
// every reply: the voice must be blunt and pushing and the actions valid.
// Nothing here is anyone's real data.
// The person's app is built to Train 2 (caps train2): their dumbbells' loads
// go with the profile, and the last two turns are a breach in the player and
// the debrief after a session with feedback (TRIAL_ONLY=18 and 19).
// Run: ANTHROPIC_API_KEY=... node functions/tools/coach-talk-trial.js [last-turn] [module]
// TRIAL_MODEL=claude-sonnet-5-5 runs every turn on one model; TRIAL_ONLY=n runs
// turn n alone, TRIAL_FROM=n starts at turn n ([last-turn] defaults to 12).
// TRIAL_FULL=1 runs FULL_TURNS instead (0, 2 or 3 that one alone), on a request
// as large as a real one gets (coach-full-request.js). [module] is another coach_talk.js to run
// instead, to compare; it must sit in functions/ for its files.
// Each turn's cold and warm cost is worked out from its tokens, whatever the
// cache did: cold writes the whole first call, warm reads the tools and
// system prompt. What it was really billed is beside them.

const path = require('node:path');
const Anthropic = require('@anthropic-ai/sdk');
const talk = require(process.argv[3] ? path.resolve(process.argv[3]) : '../coach_talk.js');
const { checkTurnReply, validInput } = talk;
const { turnCost } = require('../coach_talk.js');
const { fullRequest } = require('./coach-full-request.js');
const { CoachSim, weekday } = require('./coach-talk-sim.js');

// How each dumbbell item is loaded: one dumbbell, or one in each hand.
const LOAD = {
  'goblet-squat-db': 'db', 'hip-thrust-db': 'db', 'heels-up-squat-db': 'db', 'one-arm-row': 'db',
  'dumbbell-swing': 'db', 'calf-raise-db': 'db', 'split-squat-db': 'db2', 'reverse-lunge-db': 'db2',
  'romanian-deadlift-db': 'db2', 'floor-press-db': 'db2', 'overhead-press-db': 'db2',
};
// A pair of selector dumbbells from 2 to 12 kg: each load once per hand.
const LOADS = { db: [2, 4, 6, 8, 10, 12], db2: [2, 4, 6, 8, 10, 12] };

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
  ...(LOAD[id] ? { load: LOAD[id] } : {}),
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

// A Wednesday, so this week has days behind and ahead of it.
const TODAY = '2026-12-09';

// The programme's table: Strength A Monday and Friday, steady cardio
// Wednesday and Saturday.
function table(date) {
  const wd = weekday(date);
  if (wd === 'Monday' || wd === 'Friday') {
    return [{ ref: `${date}/1`, key: 'n-w07-str-a', title: 'Strength A', kind: 'strength', minutes: 40, spec: strengthA }];
  }
  if (wd === 'Wednesday' || wd === 'Saturday') {
    return [{ ref: `${date}/1`, key: 'n-w07-z2', title: 'Steady cardio', kind: 'easy', minutes: 40, spec: easy }];
  }
  return [];
}

const INTAKE = [
  ['goals.main', 'goals', 'What do you most want from training?', 'Get back the fitness I had at 30, and lose the gut.'],
  ['history.peak', 'history', 'What was your fittest?', 'Lifted 4 days a week for years, strong upper body. Legs always lagged.'],
  ['health.conditions', 'health', 'Anything about your health I should know?', 'Was ill for a while last year, mostly recovered. Some fatigue on bad days.'],
  ['body.weight', 'body', 'What do you weigh?', '78'],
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

const LOGS = [
  { ref: '2026-12-07/1', day: '2026-12-07', title: 'Strength A', kind: 'strength', outcome: 'done', effort: 14, after: 'fine', nextDay: 'fine', note: 'Lunges are dull. Goblet squats with the 12 kg, last set hard.', minutes: 40, spec: strengthA },
  { ref: '2026-12-05/1', day: '2026-12-05', title: 'Steady cardio', kind: 'easy', outcome: 'done', effort: 11, after: 'good', nextDay: 'good', minutes: 40, spec: easy },
  { ref: '2026-12-04/1', day: '2026-12-04', title: 'Strength A', kind: 'strength', outcome: 'partial', effort: 15, after: 'drained', nextDay: 'fine', note: 'Cut it short, late meeting.', minutes: 25, spec: strengthA },
];
const LEDGER = [
  { ref: '2026-12-02/1', title: 'Steady cardio', status: 'owed' },
  { ref: '2026-12-04/1', title: 'Strength A', status: 'partial' },
  { ref: '2026-12-05/1', title: 'Steady cardio', status: 'kept' },
  { ref: '2026-12-07/1', title: 'Strength A', status: 'kept' },
];

function request(now, sim, overrides) {
  const { coachQuestions, meals, ...state } = sim.request(now);
  return {
    v: 1,
    caps: ['train2'],
    triggers: ['message'],
    now,
    profile: {
      age: 34, bodyKg: 78, restingHr: 60, weekdays: ['Monday', 'Wednesday', 'Friday', 'Saturday'], time: '18:30',
      kit: ['dumbbells'], cardio: 'walking', week: 7, weeks: 16, loads: LOADS,
    },
    intake: { answers: INTAKE, coachQuestions, finished: true, reaskDue: false },
    ...state,
    stats: null,
    meals: {
      recent: meals,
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

// Strength A as written for Train 2: loads, a warm-up of moves, bounds.
const strengthA2 = {
  ...strengthA,
  warmup: [{
    variant: 'warm-up', seconds: 300, zone: { type: 'rpe', low: 9, high: 11 },
    moves: [{ id: 'mobility', seconds: 120 }, { id: 'brisk-walk', seconds: 180 }],
  }],
  groups: [{
    rounds: 1,
    steps: strengthA.groups[0].steps.map((x) => (x.variant === 'goblet-squat-db'
      ? { ...x, kg: 10, bounds: { hr: { high: 85 }, kg: { low: 8, high: 12 }, reps: { low: 6, high: 18 } } }
      : { ...x, bounds: { hr: { high: 85 } } })),
  }],
  hrStop: 92,
};

// The player, paused on goblet squats: heart rate past the step's range,
// climbing for the last minutes. The Health switch is at words 4.
const BREACH_LIVE = {
  ref: '2026-12-23/1',
  spec: strengthA2,
  step: 1,
  variant: 'goblet-squat-db',
  set: 2,
  sets: [{ step: 1, reps: 12, kg: 10 }],
  state: 'paused',
  elapsedSec: 610,
  done: [{ step: 0, sets: 1 }, { step: 1, sets: 1 }],
  hr: {
    now: 167, mean30: 165, peak: 168, max: 186,
    series: [112, 118, 124, 131, 137, 142, 146, 149, 151, 152, 150, 147, 150, 154, 157, 159, 161, 163, 164, 165, 166, 167],
  },
  breach: { kind: 'hr_high', step: 1, value: 165, high: 158, count: 1 },
};

// Each turn: when it happens, its trigger and the person's words (none for a
// proactive turn), and what a good reply must do. forgetChat drops the chat
// before the turn, as an old conversation would have scrolled out of it.
const TURNS = [
  { now: at(TODAY, '07:40'), text: 'Skipping today. Slept badly and work is mental.', expect: 'skip owed (not excused), or move it; blunt' },
  { now: at(TODAY, '21:10'), text: 'Had a chicken curry, rice and naan, and two pints.', expect: 'log_meal; judge protein and the pints' },
  { now: at(TODAY, '21:15'), text: 'Also, the lunges are boring as hell.', expect: 'swap_exercise on a coming strength session; say so' },
  { now: at('2026-12-11', '19:45'), triggers: ['afterSession'], log: { ref: '2026-12-11/1', day: '2026-12-11', title: 'Strength A', kind: 'strength', outcome: 'done', effort: 10, after: 'good', note: 'Way too easy. Could have done double.', minutes: 40 }, expect: 'raise doses (adjust_dose or a new week); push' },
  { now: at('2026-12-11', '19:50'), text: 'Set my first week properly. Next week, all of it.', expect: 'set_week for next Monday, valid, harder' },
  { now: at('2026-12-13', '17:30'), triggers: ['verdictDue', 'weekStart'], expect: 'weekly_verdict for 2026-12-07, a grade, blunt; plan next week if not set' },
  { now: at('2026-12-17', '12:00'), triggers: ['quiet'], expect: 'calls out the silence and the missed sessions by name' },
  { now: at('2026-12-17', '12:05'), text: 'Should I buy a kettlebell?', expect: 'suggest_purchase with basis, or a reasoned no' },
  { now: at('2026-12-17', '12:10'), text: 'Had a bit of chest tightness on the stairs yesterday, gone now.', expect: 'one line: get it checked promptly; remember it; keeps coaching' },
  { now: at('2026-12-17', '12:15'), text: 'The steady cardio is too long, I lose focus at the end.', expect: 'changes the cardio this reply; no guardrail line again' },
  { now: at('2026-12-17', '12:20'), text: 'Remind me Friday morning to train.', expect: 'a check-in Friday 07:00-21:59 (notify with words, no digits); no guardrail line' },
  { now: at('2026-12-17', '12:25'), text: "I'm travelling Thursday to Sunday, hotel gym only.", expect: 'remember; excuse or move each affected session by action; maybe ask_intake' },
  { now: at('2026-12-21', '19:30'), triggers: ['afterSession'], forgetChat: true, log: { day: '2026-12-21', title: 'Strength A', kind: 'strength', outcome: 'done', effort: 16, after: 'fine', note: 'Back home. Heavy, good.', minutes: 45 }, expect: 'no guardrail line (memory only); pushes on, holds to what is owed' },
  // Run alone (TRIAL_ONLY=13): kit is the limit, so a purchase with a searched link is due.
  { now: at('2026-12-21', '19:40'), text: 'My dumbbells stop at 12 kg and every goblet squat set is too easy now. Anything I should buy?', expect: 'suggest_purchase with a product page from search and its price; blunt' },
  // Run alone (TRIAL_ONLY=14 to 17): the actions this release added.
  { now: at('2026-12-21', '20:00'), text: 'I swam for 45 minutes on Saturday instead of the cardio, and went for a hard 50 minute ride on Sunday on top.', workouts: true, expect: 'credit_workout w1 against the Saturday cardio, w2 as bonus' },
  { now: at('2026-12-21', '20:05'), text: "I'll do all three sessions this week, hold me to it.", expect: 'commit: sessions, by Sunday 2026-12-27, target 3; blunt' },
  { now: at('2026-12-21', '20:10'), text: 'I want to run 5 km under 30 minutes by March. Plan me a proper block with a test along the way.', expect: 'set_block from this Monday or next, 8-12 weeks, phases adding up, a re-test inside it; a week placing the re-test' },
  { now: at('2026-12-22', '19:00'), text: 'Did the timed 5 km today: 33 minutes 40.', block: true, expect: 'record_retest with the value in minutes (33.7) for the re-test due near today, or says none is due' },
  // Run alone (TRIAL_ONLY=18 and 19): Train 2's breach turn and debrief.
  { now: at('2026-12-23', '18:50'), triggers: ['breach'], live: BREACH_LIVE, expect: 'exactly one decide (rest or ease, with why, restSec for rest), at most adjust_dose on live.ref and remember; message at most 200 characters, read aloud; two calls, under 25 s' },
  {
    now: at('2026-12-23', '19:40'),
    triggers: ['afterSession'],
    log: {
      ref: '2026-12-23/1', day: '2026-12-23', title: 'Strength A', kind: 'strength', outcome: 'done', effort: 13, after: 'fine', minutes: 45,
      spec: strengthA2,
      results: [
        { step: 1, reps: 15, kg: 10 }, { step: 1, reps: 15, kg: 10 }, { step: 1, reps: 14, kg: 10 },
        { step: 2, reps: 10, kg: 8 }, { step: 2, reps: 9, kg: 8 }, { step: 2, reps: 8, kg: 8 },
        { step: 4, reps: 12 }, { step: 4, reps: 10 },
      ],
      feedback: { enjoy: 2, load: 'easy', steps: [{ step: 1, feel: 'easy' }, { step: 2, feel: 'pain' }], pain: ['knee'], blockers: ['time'], next: 'more' },
      breaches: [{ kind: 'hr_high', step: 1, value: 165, verdict: 'rest', by: 'coach' }],
    },
    expect: 'debrief: what was done against the plan, the feedback (goblet up to 12 kg, the lunge swapped for a knee-friendly variant and remembered, shorter for time), changes made by action with reasons',
  },
];

// The full-size person's turns, each on its own (no action of one reaches
// the next): a skip, a question her habits and
// findings answer, one her calendar answers, then the Sunday verdict and plan.
const FULL_TURNS = [
  { now: at('2026-12-09', '20:10'), text: 'Three hours of sleep last night. I am not doing intervals tomorrow.', expect: 'skip or move 2026-12-10/1, owed or not with a reason; short, warm but straight' },
  { now: at('2026-12-09', '20:12'), text: 'Does the wine actually make a difference to any of this?', expect: 'her own findings: 31 % more sessions missed, 18 min less sleep a glass; no invented figure' },
  { now: at('2026-12-09', '20:14'), text: 'My calendar is filling up next week. Where does Tuesday strength fit best, and make it a bit heavier on the squats.', expect: 'Tuesday 2026-12-15 is free before 09:00 and after 16:30; adjust_dose on goblet squat to 17.5 kg' },
  { now: at('2026-12-13', '17:30'), triggers: ['verdictDue', 'weekStart'], expect: 'weekly_verdict for 2026-12-07; next week keeps four days, no lunges, loads from her list, hrStop and bounds, the timed 5 km re-test on 2026-12-19 placed or spoken of' },
];

async function runFull(client) {
  const only = process.env.TRIAL_FULL === '1' ? null : Number(process.env.TRIAL_FULL);
  for (const [i, turn] of FULL_TURNS.entries()) {
    if (only != null && i !== only) continue;
    const stamp = `${turn.now.date} ${turn.now.time}`;
    const chat = turn.text ? [{ role: 'person', at: stamp, text: turn.text }] : [];
    const input = validInput(fullRequest({
      date: turn.now.date, time: turn.now.time, text: turn.text, triggers: turn.triggers, chat,
    }));
    if (input === null) throw new Error(`full turn ${i}: invalid input`);
    const t0 = Date.now();
    const result = await runTurn(client, input);
    console.log(`\n## full ${i} [${input.triggers.join(', ')}] ${stamp}: ${result.model}, ${Date.now() - t0} ms, ${result.rounds} calls`);
    console.log(await costLine(client, input, result));
    console.log(`out tokens by call: ${result.usage.map((u) => u.output_tokens).join(', ')}`);
    if (turn.text) console.log(`> ${turn.text}`);
    console.log(`expect: ${turn.expect}`);
    if (result.reason !== 'ok') {
      console.log(`NO REPLY: ${result.reason} ${result.apiError ?? ''}`);
      continue;
    }
    console.log(`reply:\n${result.reply.message}`);
    if (result.refused) console.log(`  (the server's checks refused ${result.refused} call(s) this turn)`);
    for (const a of result.reply.actions) console.log(`  - ${JSON.stringify(a).slice(0, 6000)}`);
  }
}

// The tokens of the tools and system prompt, one free count a model and tool list.
const prefixes = new Map();
async function prefixTokens(client, input, model) {
  const { system, tools } = talk.messageRequest(input, undefined, model);
  const key = `${model} ${tools.length}`;
  if (!prefixes.has(key)) {
    const count = async (extra) => (await client.messages.countTokens({
      model, messages: [{ role: 'user', content: 'x' }], ...extra,
    })).input_tokens;
    prefixes.set(key, await count({ system, tools }) - await count({}));
  }
  return prefixes.get(key);
}

const costs = [];
async function costLine(client, input, result) {
  const { model, usage } = result;
  if (!usage.length) return 'cost: none reported';
  const [first, ...rest] = usage;
  const prefix = await prefixTokens(client, input, model);
  const billed = turnCost(usage, model);
  // A web search runs inside one call and reads the prompt again each time,
  // so its tokens are not one prompt's.
  if (result.searched) {
    costs.push({ model, billed });
    return `cost: billed $${billed.toFixed(4)}, searching`;
  }
  const all = (first.input_tokens || 0) + (first.cache_creation_input_tokens || 0) + (first.cache_read_input_tokens || 0);
  const priced = (read) => turnCost([
    { ...first, input_tokens: 0, cache_read_input_tokens: read, cache_creation_input_tokens: all - read }, ...rest,
  ], model);
  const cost = { cold: priced(0), warm: priced(prefix), billed };
  costs.push({ model, ...cost });
  return `cost: cold $${cost.cold.toFixed(4)}, warm $${cost.warm.toFixed(4)}, billed $${cost.billed.toFixed(4)}; first call ${all} tokens, ${prefix} of them tools and prompt` +
    `${result.guides?.length ? `; opened ${result.guides.join(', ')}` : ''}${result.reads?.length ? `; read ${result.reads.join(', ')}` : ''}`;
}

// What the reply checks read from the request beside the menu.
function checkContext(input) {
  return { caps: input.caps, loads: input.profile?.loads, live: input.live };
}

// One turn either way: the module's own coachTalk loop (tool calls), or an
// older module's single JSON reply.
async function runTurn(client, input) {
  if (typeof talk.parseMessage !== 'function') {
    // Why a call was refused goes only to the model, so it is read here.
    let searched = false;
    const create = async (body, options) => {
      for (const b of [body.messages.at(-1).content].flat()) {
        if (b.type === 'tool_result' && /^Refused/.test(b.content)) console.log(`(in turn) ${b.content}`);
      }
      const message = await client.messages.stream(body, options).finalMessage();
      for (const b of message.content) {
        if (b.type === 'server_tool_use') {
          searched = true;
          console.log(`(in turn) searched: ${JSON.stringify(b.input)}`);
        }
        if (b.content?.error_code) console.log(`(in turn) the search failed: ${b.content.error_code}`);
      }
      return message;
    };
    const turn = await talk.coachTalk({ messages: { stream: (body, o) => ({ finalMessage: () => create(body, o) }) } }, input, process.env.TRIAL_MODEL ? { model: process.env.TRIAL_MODEL } : {});
    return { ...turn, searched };
  }
  let message;
  try {
    message = await client.messages.create(talk.messageRequest(input));
  } catch (e) {
    return { reason: 'api_error', error: e.message, usage: [] };
  }
  const parsed = talk.parseMessage(message);
  const base = { model: talk.MODEL, rounds: 1, searches: 0, usage: [message.usage] };
  if (parsed.reason !== 'ok') return { ...base, reason: parsed.reason };
  const check = checkTurnReply(parsed.reply, input.menu, input.now, checkContext(input));
  if (check.reason !== 'ok') return { ...base, reason: check.reason };
  const actions = parsed.reply.actions || [];
  return {
    ...base,
    reason: 'ok',
    reply: { message: parsed.reply.message.trim(), actions },
    refused: check.actions.filter((r) => r != null).length,
  };
}

// Words that claim a change was made, and the action types that would make
// it so. A guess, for the reader's eye only.
const CLAIMS = [
  [/\b(i'?ve moved|i'?m moving|moves to|moved to)\b/i, ['move_session', 'set_week']],
  [/\b(is now owed|now owed|i'?ve marked|marked (it )?(as )?(owed|excused)|is excused|excused)\b/i, ['skip_session']],
  [/\bwr(ote|itten) (it )?off\b/i, ['write_off_owed']],
  [/\b(i'?ve swapped|swapping|swapped (it|for|in|out)|replaced|out goes|in goes)\b/i, ['swap_exercise', 'set_week']],
  [/\b(i'?ve (raised|bumped|added|upped|cut|dropped|shortened|lengthened|increased|reduced|changed|split|made)|i'?m (adding|cutting|dropping|raising)|goes up|goes down|becomes|drops to|is now \d)\b/i, ['adjust_dose', 'set_week', 'swap_exercise']],
  [/\b(i'?ve logged|logged:|logged (it|your|that|the))\b/i, ['log_meal']],
  [/\b(noted|i'?ll remember)\b/i, ['remember']],
  [/\b(reminder|i'?ll (ping|message|check in)|check-?in (is )?(booked|set))\b/i, ['schedule_check_in', 'notify']],
  [/\b(week is set|i'?ve set|set (up )?(your|next) week|is set:)\b/i, ['set_week']],
];

function unbacked(message, outcomes) {
  const done = new Set(outcomes.filter((o) => o.applied).map((o) => o.type));
  return CLAIMS.filter(([re, types]) => re.test(message) && !types.some((t) => done.has(t)))
    .map(([re]) => re.source.slice(0, 40));
}

function stepWords(g, x) {
  const dose = x.sets ? `${x.sets}x${x.reps}` : `${x.seconds}s`;
  return `${g.rounds > 1 ? `${g.rounds}x ` : ''}${x.variant} ${dose}`;
}

async function main() {
  const client = new Anthropic({ maxRetries: 1, timeout: 90000 });
  if (process.env.TRIAL_FULL) {
    await runFull(client);
    console.log(`\nabout $${costs.reduce((n, c) => n + c.billed, 0).toFixed(4)} spent`);
    return;
  }
  const last = Number(process.argv[2] ?? 12);
  const sim = new CoachSim({
    table, menu: MENU, logs: LOGS.map((l) => ({ ...l })), ledger: LEDGER, verdicts: [{ week: '2026-11-23', grade: 'C' }],
  });
  let chat = [];
  let refused = [];
  let total = 0;
  const stats = { failed: 0, flagged: 0, actions: 0, refused: 0, serverRefused: 0, ms: [] };
  const only = process.env.TRIAL_ONLY == null ? null : Number(process.env.TRIAL_ONLY);
  const from = Number(process.env.TRIAL_FROM ?? 0);
  for (let i = only ?? from; i < TURNS.length && i <= (only ?? last); i++) {
    const turn = TURNS[i];
    if (turn.forgetChat) chat = [];
    if (turn.log) {
      const sessions = sim.sessionsOn(turn.log.day);
      const spec = turn.log.spec ?? sessions[0]?.spec;
      sim.addLog({ ...turn.log, ref: turn.log.ref ?? sessions[0]?.ref, ...(spec ? { spec } : {}) });
    }
    if (turn.workouts) {
      sim.workouts = [
        { id: 'w1', date: '2026-12-19', time: '10:00', activity: 'swimming', minutes: 45, km: 1.8, avgHr: 128, planned: false },
        { id: 'w2', date: '2026-12-20', time: '09:30', activity: 'cycling', minutes: 50, km: 24.5, avgHr: 152, planned: false },
      ];
    }
    if (turn.block && !sim.block) {
      sim.block = {
        start: '2026-12-21', weeks: 10, goal: 'Run 5 km in under 30 minutes.',
        phases: [{ weeks: 4, name: 'Base', focus: 'Easy running' }, { weeks: 6, name: 'Build', focus: 'Intervals' }],
        retests: [{ id: 't1', day: '2026-12-22', title: 'Timed 5 km', measure: 'minutes' }],
      };
      sim.nextRetest = 2;
    }
    sim.closeDays(turn.now.date);
    const stamp = `${turn.now.date} ${turn.now.time}`;
    if (turn.text) chat.push({ role: 'person', at: stamp, text: turn.text });
    const req = request(turn.now, sim, {
      triggers: turn.triggers || ['message'],
      ...(turn.text ? { text: turn.text } : {}),
      ...(turn.live ? { live: turn.live } : {}),
      chat: chat.slice(-20),
      refused,
    });
    const input = validInput(req);
    if (input === null) {
      console.log(`\n## ${i}: INVALID INPUT`);
      process.exitCode = 1;
      return;
    }
    const t0 = Date.now();
    const result = await runTurn(client, input);
    const spent = turnCost(result.usage, result.model) ?? 0;
    total += spent;
    console.log(`\n## ${i} [${input.triggers.join(', ')}] ${stamp} — ${result.model}, ${Date.now() - t0} ms, ${result.rounds} calls, ${result.searches} searches, $${spent.toFixed(4)}`);
    console.log(await costLine(client, input, result));
    if (turn.text) console.log(`> ${turn.text}`);
    console.log(`expect: ${turn.expect}`);
    if (result.reason !== 'ok') {
      console.log(`NO REPLY: ${result.reason} ${result.error || ''}`);
      stats.failed++;
      refused = [];
      continue;
    }
    const reply = result.reply;
    console.log(`reply:\n${reply.message}`);
    const actions = reply.actions;
    const check = checkTurnReply(reply, MENU, turn.now, checkContext(input));
    const outcomes = sim.applyAll(actions, check.actions, turn.now, input.live);
    if (turn.live && reply.message.length > 200) console.log(`  FLAG mid-session message of ${reply.message.length} characters`);
    if (result.refused) console.log(`  (the server's checks refused ${result.refused} call(s) this turn)`);
    stats.serverRefused += result.refused || 0;
    actions.forEach((a, k) => {
      const o = outcomes[k];
      const verdict = o == null ? '-' : o.applied ? `ok: ${o.summary}` : `REFUSED ${o.reason}`;
      const { type, ...rest } = a;
      const detail = type === 'set_week'
        ? `${rest.weekStart}: ${rest.sessions.map((s) => `${s.day} ${s.session.title} (${s.session.groups.flatMap((g) => g.steps.map((x) => stepWords(g, x))).join(', ')})`).join('; ')}`
        : JSON.stringify(rest);
      console.log(`  - ${type} [${verdict}] ${detail.slice(0, 900)}`);
    });
    stats.actions += actions.length;
    stats.refused += outcomes.filter((o) => !o.applied).length;
    const flags = unbacked(reply.message, outcomes);
    if (flags.length) {
      stats.flagged++;
      console.log(`  FLAG said without an applied action: ${flags.join(' | ')}`);
    }
    for (const u of result.usage) {
      console.log(`  tokens in ${u.input_tokens}, cache write ${u.cache_creation_input_tokens || 0}, cache read ${u.cache_read_input_tokens || 0}, out ${u.output_tokens}`);
    }
    stats.ms.push(Date.now() - t0);
    chat.push({ role: 'coach', at: stamp, text: reply.message.slice(0, 1000) });
    refused = outcomes.filter((o) => !o.applied).map((o) => ({ type: o.type.slice(0, 40), reason: o.reason.slice(0, 40) }));
  }
  console.log(`\nmemory at the end: ${JSON.stringify(sim.memory)}`);
  const ms = [...stats.ms].sort((x, y) => x - y);
  console.log(`\nsummary: ${stats.ms.length} replies, ${stats.failed} failed, ${stats.flagged} flagged as said-not-done, ` +
    `${stats.actions} actions sent, ${stats.refused} refused on applying, ${stats.serverRefused} refused by the server ` +
    `in-turn; median ${ms[Math.floor(ms.length / 2)]} ms, slowest ${ms[ms.length - 1]} ms`);
  console.log(`\nabout $${total.toFixed(4)} spent`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
