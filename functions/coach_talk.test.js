'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const fixture = require('./coach_talk_fixture.json');
const talk = require('./coach_talk.js');
const { PARTS, person } = require('./coach/brief.js');
const { FoodState, totalsOf } = require('./coach/food.js');
const { EVIDENCE, GUIDES, GUIDES3, GUIDES4, GUIDES5, GUIDES7, READS, askedFor, preload, sectionsOf, systemFor } = require('./coach/guides.js');
const { buildEvidence } = require('./tools/coach-evidence.js');

const request = () => JSON.parse(JSON.stringify({
  v: 1,
  triggers: ['message'],
  text: 'Skipping today, wiped out.',
  now: fixture.now,
  profile: { age: 40, bodyKg: 82, weekdays: ['Monday', 'Wednesday', 'Friday'], time: '18:00', kit: ['dumbbells'] },
  intake: { answers: [{ id: 'push.overall', section: 'push', q: 'How hard should I push you?', a: '9' }] },
  memory: [{ id: 'm1', topic: 'injury', note: 'Left knee clicks.', at: '2026-12-01' }],
  plan: {
    readiness: 'go',
    authored: { thisWeek: false, nextWeek: false },
    days: [{ date: '2026-12-09', weekday: 'Wednesday', sessions: [{ ref: '2026-12-09/1', title: 'Strength A', kind: 'strength', minutes: 40 }] }],
  },
  logs: [],
  ledger: [],
  stats: null,
  records: { verdicts: [], commendations: [], purchases: [], checkIns: [] },
  meals: { recent: [], guide: ['Protein 104-143 g.'] },
  chat: [{ role: 'person', at: '2026-12-08 19:00', text: 'Done.' }],
  refused: [],
  menu: fixture.menu,
}));

test('the committed evidence bundle is the tool\'s output from evidence.md', () => {
  const committed = fs.readFileSync(path.join(__dirname, 'coach_evidence.md'), 'utf8');
  assert.equal(committed, buildEvidence());
});

test('the evidence bundle and the prompt hold none of the removed screen\'s words', () => {
  for (const banned of ['DSQ', 'Safety gate', 'PAR-Q', 'PACING', 'post-exertional', 'see a doctor', 'GP visit']) {
    assert.ok(!talk.SYSTEM.includes(banned), banned);
    for (const [name, g] of Object.entries(GUIDES)) assert.ok(!g.rules.includes(banned), `${name}: ${banned}`);
    for (const e of EVIDENCE.values()) assert.ok(!e.text.includes(banned), `${e.id}: ${banned}`);
  }
});

// Turns of every kind, and people whose answers change what a guide brings.
const told = (id, a) => {
  const r = request();
  r.intake.answers = [...(r.intake.answers || []), { id, section: 'body', q: 'Asked.', a }];
  return r;
};
const turns = () => [
  ...['message', 'afterSession', 'weekStart', 'verdictDue', 'quiet', 'checkIn', 'intakeDone'].map((t) => ({ ...request(), triggers: [t] })),
  told('body.pregnancy', 'Pregnant: second trimester'), told('body.pregnancy', 'I had a baby in the last year'),
  told('body.menopause', 'Past it'), told('health.hrMeds', 'Yes'), train2(),
];

test('the tools and system prompt are byte-identical for every turn of a model from one kind of app', () => {
  const prefix = (input) => JSON.stringify([talk.messageRequest(input).system, talk.messageRequest(input).tools]);
  for (const input of turns()) {
    assert.equal(prefix(input), prefix(request()));
    assert.equal(prefix({ ...input, caps: ['train2', 'train3'] }), prefix(food()));
  }
  assert.ok(!/save_food|see_photos|note_photo/.test(prefix(request())));
});

test('web search is in the request only while the buying guide is open', async () => {
  const names = (body) => body.tools.map((t) => t.name);
  const asked = talk.messageRequest({ ...request(), text: 'Should I buy a kettlebell?' });
  assert.deepEqual(names(asked), [...names(talk.messageRequest(request())), 'web_search']);
  assert.ok(!names(talk.messageRequest({ ...train2(), text: 'Should I buy one?' })).includes('web_search'));
  const client = scripted([
    { stop_reason: 'tool_use', usage, content: [{ type: 'thinking', thinking: '', signature: 's' }, use('a', 'open_guide', { names: ['buying'] })] },
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'No. You have not outgrown the dumbbells.' }] },
  ]);
  await talk.coachTalk(client, request());
  const [first, second] = client.sent;
  assert.ok(!names(first).includes('web_search'));
  assert.deepEqual(names(second), [...names(first), 'web_search']);
  // The API refuses thinking written under another set of tools.
  assert.deepEqual(second.messages[1].content.map((b) => b.type), ['tool_use']);
});

test('every guide is in the index, and its rules, evidence and data resolve', () => {
  for (const [name, g] of [...Object.entries(GUIDES), ...Object.entries(GUIDES3)]) {
    assert.ok(g.rules.length > 100 && !g.rules.includes('<!--'), name);
    assert.ok((GUIDES[name] === g ? talk.SYSTEM : systemFor(food())).includes(`- ${name}: ${g.when}`), name);
    for (const part of g.data || []) assert.ok(Object.hasOwn(PARTS, part), `${name}: ${part}`);
    const caps = GUIDES[name] === g ? ['train2'] : ['train2', 'train3'];
    for (const input of turns()) for (const id of sectionsOf(name, { ...input, caps })) assert.ok(EVIDENCE.has(id), `${name}: ${id}`);
  }
  const files = fs.readdirSync(path.join(__dirname, 'coach', 'guides')).map((f) => path.parse(f).name);
  assert.deepEqual(files.sort(), Object.keys(GUIDES7).sort());
  const seven = { ...food(), caps: ['train2', 'train3', 'train4', 'train5', 'train6', 'train7'] };
  assert.ok(systemFor(seven).includes(`- kitchen: ${GUIDES7.kitchen.when}`) && !systemFor(food()).includes('- kitchen:'));
  assert.ok(GUIDES7.kitchen.rules.length > 100 && GUIDES7.kitchen.data.every((p) => Object.hasOwn(PARTS, p)));
  for (const id of sectionsOf('kitchen', seven)) assert.ok(EVIDENCE.has(id), `kitchen: ${id}`);
  assert.ok(GUIDES4.food.rules.startsWith(GUIDES3.food.rules) && !GUIDES4.food.rules.includes('<!--'));
  // Every line of the bundle but its rules is in some section.
  const kept = [...EVIDENCE.values()].map((e) => e.text).join('\n');
  for (const line of buildEvidence().split('\n')) assert.ok(line === '---' || kept.includes(line), line);
});

test('a turn comes with its guides, and a breach turn with no other', () => {
  const on = (triggers, extra = {}) => preload({ ...request(), triggers, ...extra });
  assert.deepEqual(on(['message']), []);
  assert.deepEqual(on(['message'], { live: live() }), ['live']);
  assert.deepEqual(on(['weekStart']), ['plan', 'blocks', 'pain']);
  assert.deepEqual(on(['intakeDone']), ['plan', 'blocks', 'pain']);
  assert.deepEqual(on(['afterSession']), ['debrief']);
  assert.deepEqual(on(['verdictDue']), ['week-review']);
  assert.deepEqual(on(['retry'], { retryOf: 'weekStart' }), ['plan', 'blocks', 'pain']);
  assert.deepEqual(preload(train2()), ['breach']);
  const asks = (text) => askedFor({ ...request(), text });
  assert.deepEqual(asks('Set my first week properly.'), ['plan']);
  assert.deepEqual(asks('Plan me a proper block with a test.'), ['plan', 'blocks']);
  assert.deepEqual(asks('Should I buy a kettlebell?'), ['buying']);
  assert.deepEqual(asks('Skipping today. Slept badly.'), []);
  assert.deepEqual(askedFor({ ...train2(), text: 'Plan my week.' }), []);
  assert.deepEqual(preload(told('health.hrMeds', 'Yes')), ['body']);
  assert.deepEqual(preload(told('body.menopause', 'Past it')), []);
  assert.ok(preload({ ...told('body.menopause', 'Past it'), triggers: ['weekStart'] }).includes('body'));
});

test('the plan in the brief shows each step\'s number, dose and bounds', () => {
  const stands = talk.messageRequest(train2()).messages[0].content[1].text;
  assert.match(stands, /1 goblet-squat-db 3x8-12 @10 kg, bounds kg 7\.5-12\.5, reps from 5/);
});

const lunges = (note) => {
  const spec = { groups: [{ steps: ['goblet-squat-db', 'reverse-lunge-db', 'split-squat-db'].map((variant) => ({ variant, sets: 2, reps: '8-12' })) }] };
  const r = request();
  r.menu = [['goblet-squat-db', 'Goblet squat'], ['reverse-lunge-db', 'Reverse lunge'], ['split-squat-db', 'Split squat']].map(([id, name]) => ({ id, name }));
  r.plan.days[0].sessions[0].spec = spec;
  r.logs = [{
    ref: '2026-12-09/2', day: r.now.date, title: 'Strength B', kind: 'strength', outcome: 'done', note,
    feedback: { pain: ['knee'], blockers: ['time'] },
    breaches: [{ kind: 'hr_high', step: 1, value: 165, verdict: 'rest', by: 'coach' }],
  }];
  return r;
};

test('a planned exercise their log calls dull says so, and no other does', () => {
  const steps = (note) => PARTS.sessions.words(lunges(note)).match(/\d [a-z-]+-db [^;\n]*/g);
  const flagged = (note) => steps(note).filter((s) => s.includes('leave it out')).map((s) => s.split(' ')[1]);
  assert.deepEqual(flagged('Lunges are dull. Squats were fine.'), ['reverse-lunge-db']);
  assert.deepEqual(flagged('Goblet squats bored me, lunges good'), ['goblet-squat-db']);
  assert.deepEqual(flagged('Lunges not dull this time.'), []);
  assert.deepEqual(flagged('Dull day.'), []);
  const planning = (text) => JSON.stringify(talk.messageRequest({ ...lunges('Lunges are dull.'), text }).messages);
  assert.match(planning('Write next week for me.'), /leave it out/);
  assert.doesNotMatch(planning('Remind me on Friday.'), /leave it out/);
});

test('the debrief is told what its message must answer, and no other turn is', () => {
  const now = (triggers) => talk.messageRequest({ ...lunges('Lunges are dull.'), triggers }).messages[0].content[2].text;
  assert.match(now(['afterSession']), /Just logged: 2026-12-09\/2 Strength B.*\npain in the knee\ntime got in the way.*\na bound broke: hr_high on step 1, at 165\n"Lunges are dull"/);
  assert.doesNotMatch(now(['message']), /Just logged/);
});

test('a first message holds its guides and stays within the breakpoints the API takes', () => {
  const body = talk.messageRequest({ ...request(), triggers: ['weekStart'] });
  const [who, stands, now] = body.messages[0].content;
  assert.ok(stands.text.includes(GUIDES.plan.rules) && stands.text.includes(EVIDENCE.get('default-bounds').text));
  assert.ok(!who.text.includes('<guide') && !now.text.includes('<guide'));
  assert.equal(body.system.length + body.messages[0].content.length, 4);
  assert.ok([...body.system, ...body.messages[0].content].every((b) => b.cache_control));
});

test('validInput takes a request in the contract\'s shape', () => {
  assert.deepEqual(talk.validInput(request()), request());
});

test('validInput refuses any key the contract does not list, at any level', () => {
  const extras = [
    (r) => { r.uid = 'someone'; },
    (r) => { r.email = 'a@b.c'; },
    (r) => { r.profile.birthYear = 1985; },
    (r) => { r.plan.days[0].sessions[0].id = 'abc'; },
    (r) => { r.memory[0].docId = 'x'; },
    (r) => { r.now.zone = 'Europe/London'; },
    (r) => { r.readinessReasons = ['Low HRV']; },
    (r) => { r.urges = []; },
  ];
  for (const add of extras) {
    const r = request();
    add(r);
    assert.equal(talk.validInput(r), null);
  }
});

test('validInput takes the device\'s request with every switch on', () => {
  // test/train_coach_turn_test.dart builds this request from coachTurnRequest.
  assert.deepEqual(talk.validInput(fixture.request), fixture.request);
});

test('a turn with no training profile is taken, told Train is not set up, and refused any plan or kitchen change', async () => {
  // test/train_coach_turn_test.dart builds noPlan from coachTurnRequest.
  const input = fixture.noPlan.request;
  assert.deepEqual(talk.validInput(input), input);
  assert.deepEqual(talk.NO_PLAN_TYPES, fixture.noPlan.types);
  assert.deepEqual(talk.KITCHEN_TYPES, fixture.noPlan.kitchenTypes);
  const brief = JSON.stringify(talk.messageRequest(input));
  assert.match(brief, /Train is not set up/);
  assert.doesNotMatch(brief, /of the programme|The plan, next 14 days|Training block/);
  const client = scripted([
    {
      stop_reason: 'tool_use',
      usage,
      content: [
        use('r', 'look_up', { parts: Object.keys(PARTS) }),
        use('g', 'open_guide', { names: ['plan', 'kitchen', 'food'] }),
      ],
    },
    {
      stop_reason: 'tool_use',
      usage,
      content: [
        use('a', 'set_week', { weekStart: '2026-12-07', sessions: [] }),
        use('k', 'kitchen_add', { items: [{ name: 'Eggs', place: 'fridge' }] }),
        use('b', 'remember', { note: 'Asks about eggs.', topic: 'food' }),
      ],
    },
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Eggs are fine.' }] },
  ]);
  const turn = await talk.coachTalk(client, input);
  assert.equal(turn.reason, 'ok');
  assert.deepEqual(turn.types, ['remember']);
  assert.ok(client.sent[1].messages.at(-1).content.every((r) => r.is_error === undefined));
  const results = client.sent[2].messages.at(-1).content;
  assert.match(results[0].content, /^Refused: no_plan \(they have not set up Train/);
  assert.match(results[1].content, /^Refused: no_kitchen \(they have not set up Train/);
  assert.equal(results[2].content, 'Accepted.');
});

test('validInput holds Health and habits to their allowlist', () => {
  const all = () => JSON.parse(JSON.stringify(fixture.request));
  const bad = [
    (r) => { r.health.distanceKm = 5; },
    (r) => { r.health.steps[0].source = 'Watch'; },
    (r) => { r.health.steps = Array(15).fill(r.health.steps[0]); },
    (r) => { r.health.workoutMinutes[0].value = -1; },
    (r) => { r.habits[0].notes = ['x']; },
    (r) => { r.habits[0].id = 'v1'; },
    (r) => { r.habits[0].days[0].time = '21:00'; },
    (r) => { r.habits[0].days[0].urges = 2; },
    (r) => { r.habits[0].days = Array(29).fill(r.habits[0].days[0]); },
    (r) => { r.habits[0].days[0].total = 2e6; },
    (r) => { r.habits[0].name = 'Coffee\u200D'; },
    (r) => { r.habits = Array(21).fill(r.habits[0]); },
    (r) => { r.health.bodyKg[0].day = 'Monday'; },
    (r) => { r.health.bodyKg = Array(13).fill(r.health.bodyKg[0]); },
    (r) => { r.findings[0].habitId = 'v-beer'; },
    (r) => { r.findings[0].outcome = 'respiratoryRate'; },
    (r) => { r.findings[0].days = [{ date: '2026-12-01' }]; },
    (r) => { r.findings = Array(13).fill(r.findings[0]); },
    (r) => { r.calendar.busy[0].title = 'Dentist'; },
    (r) => { r.calendar.busy[0].attendees = 3; },
    (r) => { r.calendar.busy[0].start = '2026-12-09 09:00'; },
    (r) => { r.calendar.location = 'Office'; },
    (r) => { r.block.retests[0].result = -1; },
    (r) => { r.block.weeks = 20; },
  ];
  for (const change of bad) {
    const r = all();
    change(r);
    assert.equal(talk.validInput(r), null, change.toString());
  }
});

test('validInput refuses values out of bounds and incoherent turns', () => {
  const bad = [
    (r) => { r.text = 'x'.repeat(1001); },
    (r) => { r.triggers = []; },
    (r) => { r.triggers = ['retry']; },
    (r) => { delete r.text; },
    (r) => { r.chat = Array(21).fill(r.chat[0]); },
    (r) => { r.menu[0].id = 'Goblet Squat'; },
    (r) => { r.now.date = '9 Dec'; },
    (r) => { r.text = 'hi\u0000'; },
  ];
  for (const change of bad) {
    const r = request();
    change(r);
    assert.equal(talk.validInput(r), null);
  }
  const retry = request();
  retry.triggers = ['retry'];
  retry.retryOf = 'message';
  assert.notEqual(talk.validInput(retry), null);
});

const live = () => ({
  ref: '2026-12-09/1',
  spec: {
    kind: 'strength',
    title: 'Strength A',
    groups: [{ rounds: 1, steps: [{ variant: 'goblet-squat-db', name: 'Goblet squat', sets: 3, reps: '8-12', restSec: 90 }] }],
  },
  step: 0,
  variant: 'goblet-squat-db',
  set: 2,
  sets: 3,
  state: 'working',
  elapsedSec: 420,
  done: [{ step: 0, sets: 1 }],
});

test('validInput takes the session under way and holds it to its keys', () => {
  const r = request();
  r.live = live();
  assert.deepEqual(talk.validInput(r), r);
  const bad = [
    (l) => { l.reps = [10, 8]; },
    (l) => { l.state = 'sprinting'; },
    (l) => { l.ref = 'today'; },
    (l) => { l.done[0].weightKg = 20; },
    (l) => { delete l.spec; },
  ];
  for (const change of bad) {
    const x = request();
    x.live = live();
    change(x.live);
    assert.equal(talk.validInput(x), null, change.toString());
  }
});

test('end_session applies only in a turn from the player', () => {
  const reply = { message: 'Stop there.', actions: [{ type: 'end_session', why: 'Knee hurts on everything.' }] };
  assert.deepEqual(talk.checkTurnReply(reply, fixture.menu, fixture.now).actions, ['no_live']);
  assert.deepEqual(talk.checkTurnReply(reply, fixture.menu, fixture.now, { live: live() }).actions, [null]);
  const blank = { message: 'Stop.', actions: [{ type: 'end_session' }] };
  assert.deepEqual(talk.checkTurnReply(blank, fixture.menu, fixture.now, { live: live() }).actions, ['shape']);
});

// A case's context is the request's caps, profile.loads and live, as the turn
// would carry them; without one the case stands for any app.
test('checkTurnReply gives the fixture\'s outcome for every case', () => {
  for (const c of fixture.cases) {
    const got = talk.checkTurnReply(c.reply, fixture.menu, fixture.now, { habits: fixture.habits, ...c.context });
    assert.equal(got.reason, c.expect, c.name);
    if (c.expect === 'ok') assert.deepEqual(got.actions, c.actions, c.name);
  }
});

test('the reply schema is a union of one closed object per action', () => {
  const union = talk.REPLY_SCHEMA.properties.actions.items.anyOf;
  assert.deepEqual(
    union.map((a) => a.properties.type.const),
    [
      'set_week', 'move_session', 'skip_session', 'swap_exercise', 'adjust_dose', 'log_meal', 'fix_meal', 'save_food',
      'note_photo', 'remember', 'forget', 'ask_intake', 'commend', 'weekly_verdict', 'write_off_owed', 'suggest_purchase', 'schedule_check_in', 'notify',
      'credit_workout', 'commit',
      'set_block', 'record_retest',
      'end_session', 'decide', 'mark_stale', 'log_habit', 'log_weight',
      'kitchen_set', 'kitchen_add', 'kitchen_use', 'set_meal_plan', 'cooked',
    ],
  );
  for (const a of union) assert.equal(a.additionalProperties, false);
});

test('the tools are one per action the model may take, the reads and the photos, standing alone', () => {
  const six = ['mark_stale', 'log_habit', 'log_weight'];
  const seven = ['kitchen_set', 'kitchen_add', 'kitchen_use', 'set_meal_plan'];
  const names = talk.TOOLS3.map((t) => t.name);
  const actions = talk.REPLY_SCHEMA.properties.actions.items.anyOf.map((a) => a.properties.type.const);
  assert.deepEqual(names, [
    ...actions.filter((t) => t !== 'schedule_check_in' && !six.includes(t) && !seven.includes(t) && t !== 'cooked'), ...READS, 'see_photos',
  ]);
  const food = ['fix_meal', 'save_food', 'note_photo', 'see_photos'];
  assert.deepEqual(talk.TOOLS.map((t) => t.name), names.filter((n) => !food.includes(n)));
  const at = names.indexOf(READS[0]);
  assert.deepEqual(talk.TOOLS6.map((t) => t.name), [...names.slice(0, at), ...six, ...names.slice(at)]);
  assert.deepEqual(talk.TOOLS7.map((t) => t.name), [...names.slice(0, at), ...six, ...seven, ...names.slice(at)]);
  assert.deepEqual(talk.TOOLS8.map((t) => t.name), [...names.slice(0, at), ...six, ...seven, ...names.slice(at)]);
  assert.deepEqual(talk.TOOLS8H.map((t) => t.name), [...names.slice(0, at), ...six, ...seven, 'cooked', ...names.slice(at)]);
  const plan8 = talk.TOOLS8.find((t) => t.name === 'set_meal_plan').input_schema;
  const plan8h = talk.TOOLS8H.find((t) => t.name === 'set_meal_plan').input_schema;
  assert.ok('partnerKcal' in plan8h.properties);
  assert.ok('prices' in plan8h.properties);
  assert.ok('portions' in plan8h.properties.days.items.properties.meals.items.properties);
  assert.ok('prices' in plan8.properties);
  assert.ok(!('partnerKcal' in plan8.properties));
  assert.ok(!('partnerKcal' in talk.TOOLS7.find((t) => t.name === 'set_meal_plan').input_schema.properties));
  assert.ok(talk.TOOLS7.find((t) => t.name === 'open_guide').input_schema.properties.names.items.enum.includes('kitchen'));
  assert.ok(!talk.TOOLS6.find((t) => t.name === 'open_guide').input_schema.properties.names.items.enum.includes('kitchen'));
  for (const t of [...talk.TOOLS, ...talk.TOOLS3, ...talk.TOOLS6, ...talk.TOOLS7, ...talk.TOOLS8, ...talk.TOOLS8H]) {
    assert.equal(t.input_schema.additionalProperties, false, t.name);
    assert.ok(!JSON.stringify(t.input_schema).includes('$ref'), t.name);
    assert.ok(!('type' in t.input_schema.properties), t.name);
  }
});

test('the week\'s plan and the verdict go to Opus, the rest to Sonnet', () => {
  const r = request();
  assert.equal(talk.modelFor(r), talk.MODEL);
  for (const trigger of ['weekStart', 'verdictDue', 'intakeDone']) {
    assert.equal(talk.modelFor({ ...r, triggers: [trigger] }), talk.PLAN_MODEL, trigger);
  }
  assert.equal(talk.modelFor({ ...r, triggers: ['retry'], retryOf: 'verdictDue' }), talk.PLAN_MODEL);
  assert.equal(talk.messageRequest({ ...r, triggers: ['weekStart'] }).output_config.effort, 'medium');
  assert.equal(talk.messageRequest(r).output_config.effort, 'low');
  // A week of meals asked for, by an app that can take one: Opus, with room
  // and five and a half minutes; any other turn keeps its model and time.
  const T7 = ['train2', 'train3', 'train4', 'train5', 'train6', 'train7'];
  const plan = { ...r, caps: T7, text: 'Make me a meal plan for next week.' };
  assert.equal(talk.modelFor(plan), talk.PLAN_MODEL);
  assert.equal(talk.messageRequest(plan).max_tokens, 24000);
  assert.equal(talk.messageRequest({ ...plan, triggers: ['retry'], retryOf: 'message' }).max_tokens, 24000);
  assert.equal(talk.messageRequest({ ...r, triggers: ['weekStart'] }).max_tokens, 16000);
  assert.equal(talk.messageRequest(plan).output_config.effort, 'medium');
  assert.equal(talk.budgetFor(plan), 330000);
  assert.equal(talk.budgetFor({ ...plan, triggers: ['retry'], retryOf: 'message' }), 330000);
  for (const other of [{ ...plan, caps: T7.slice(0, 5) }, { ...plan, text: 'I cooked the chicken tonight.' }]) {
    assert.equal(talk.modelFor(other), talk.MODEL);
    assert.equal(talk.messageRequest(other).max_tokens, 8000);
    assert.equal(talk.budgetFor(other), 110000);
  }
  assert.equal(talk.budgetFor({ ...r, triggers: ['weekStart'] }), 110000);
});

// A client that answers each call with the next of [replies], keeping what
// it was sent.
function scripted(replies) {
  const sent = [];
  return {
    sent,
    messages: {
      stream: (body) => {
        sent.push(JSON.parse(JSON.stringify(body)));
        const next = replies.shift();
        return { finalMessage: async () => {
          if (next instanceof Error) throw next;
          return next;
        } };
      },
    },
  };
}

const use = (id, name, input) => ({ type: 'tool_use', id, name, input });
const usage = { input_tokens: 1, output_tokens: 1 };

test('coachTalk takes the calls, tells the model which the checks refused, and keeps its last words', async () => {
  const client = scripted([
    {
      stop_reason: 'tool_use',
      usage,
      content: [
        use('a', 'skip_session', { session: '2026-12-09/1', owed: true, why: 'Tired is not ill.' }),
        use('b', 'move_session', { session: '2026-12-09/1', to: '2026-12-01' }),
      ],
    },
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Owed, not excused.' }] },
  ]);
  const turn = await talk.coachTalk(client, request());
  assert.equal(turn.reason, 'ok');
  assert.deepEqual(turn.reply, {
    message: 'Owed, not excused.',
    actions: [{ session: '2026-12-09/1', owed: true, why: 'Tired is not ill.', type: 'skip_session' }],
  });
  assert.deepEqual(turn.types, ['skip_session']);
  assert.equal(turn.refused, 1);
  assert.equal(turn.rounds, 2);
  const results = client.sent[1].messages.at(-1).content;
  assert.equal(results[0].content, 'Accepted.');
  assert.match(results[1].content, /^Refused: past/);
  assert.equal(results[1].is_error, true);
});

test('reads are served in the turn, are no actions, and take no round from them', async () => {
  const read = (...calls) => ({ stop_reason: 'tool_use', usage, content: calls });
  const client = scripted([
    read(use('a', 'open_guide', { names: ['food', 'nope'] }), use('b', 'look_up', { parts: ['logs'] })),
    read(use('c', 'read_evidence', { sections: ['6.3', '6.1'] })),
    read(use('d', 'open_guide', { names: ['secret'] })),
    read(use('e', 'open_guide', { names: ['buying'] })),
    ...['Monday', 'Wednesday', 'Friday'].map((x, i) => read(use(`r${i}`, 'remember', { note: `Trains on ${x}.`, topic: 'schedule' }))),
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Eat more protein.' }] },
  ]);
  const turn = await talk.coachTalk(client, request());
  assert.equal(turn.reason, 'ok');
  assert.equal(turn.reply.message, 'Eat more protein.');
  assert.deepEqual(turn.types, ['remember', 'remember', 'remember']);
  assert.equal(turn.refused, 0);
  assert.deepEqual(turn.guides, ['food']);
  const results = (call) => client.sent[call].messages.at(-1).content;
  assert.ok(results(1)[0].content.includes(GUIDES.food.rules) && results(1)[0].content.includes(EVIDENCE.get('6.3').text));
  assert.match(results(1)[0].content, /1 of the names asked for do not exist/);
  assert.equal(results(1)[1].is_error, undefined);
  // 6.3 came with the guide, so only 6.1 is given.
  assert.equal(results(2)[0].content, EVIDENCE.get('6.1').text);
  assert.equal(results(3)[0].is_error, true);
  // The fourth reading call is past the cap: it is refused and takes a round.
  assert.match(results(4)[0].content, /^No more reading/);
  for (const { system, messages } of client.sent) {
    const marks = [...system, ...messages.flatMap((m) => m.content)].filter((b) => b.cache_control);
    assert.ok(marks.length <= 4);
  }
  assert.ok(results(2)[0].cache_control);
});

test('words written beside the calls give way to the message after their results', async () => {
  const draft = 'Excused Friday for the trip.';
  const turn = await talk.coachTalk(
    scripted([
      {
        stop_reason: 'tool_use',
        usage,
        content: [
          { type: 'text', text: draft },
          use('a', 'remember', { note: 'Away Thursday to Sunday.', topic: 'schedule' }),
        ],
      },
      { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: `${draft} Noted the trip too.` }] },
    ]),
    request(),
  );
  assert.equal(turn.reply.message, `${draft} Noted the trip too.`);
  const kept = await talk.coachTalk(
    scripted([
      { stop_reason: 'tool_use', usage, content: [{ type: 'text', text: draft }, use('a', 'remember', { note: 'Away.', topic: 'schedule' })] },
      { stop_reason: 'end_turn', usage, content: [] },
    ]),
    request(),
  );
  assert.equal(kept.reply.message, draft);
});

test('a purchase must link a page this turn\'s search returned', async () => {
  const kettlebell = {
    item: 'A 16 kg kettlebell', why: 'Outgrown the dumbbells.', basis: 'RIR 0 at 12 kg.', costLow: 40, costHigh: 70,
    currency: 'GBP', price: 54.99,
  };
  const client = scripted([
    {
      stop_reason: 'tool_use',
      usage: { ...usage, server_tool_use: { web_search_requests: 1 } },
      content: [
        { type: 'server_tool_use', id: 's', name: 'web_search', input: { query: '16 kg kettlebell' } },
        {
          type: 'web_search_tool_result',
          tool_use_id: 's',
          content: [{ type: 'web_search_result', url: 'https://shop.example.com/kb-16', title: 'KB' }],
        },
        use('a', 'suggest_purchase', { ...kettlebell, url: 'https://shop.example.com/made-up' }),
        use('b', 'suggest_purchase', { ...kettlebell, url: 'https://shop.example.com/kb-16/' }),
        use('c', 'suggest_purchase', { ...kettlebell }),
      ],
    },
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Buy it.' }] },
  ]);
  const turn = await talk.coachTalk(client, request());
  assert.equal(turn.reason, 'ok');
  assert.equal(turn.searches, 1);
  assert.deepEqual(turn.reply.actions.map((a) => a.url), ['https://shop.example.com/kb-16/']);
  const results = client.sent[1].messages.at(-1).content.map((r) => r.content);
  assert.match(results[0], /link_unseen/);
  assert.match(results[2], /no_link/);
});

test('coachTalk goes on after a paused search and refuses a link in the message', async () => {
  const paused = await talk.coachTalk(
    scripted([
      { stop_reason: 'pause_turn', usage, content: [{ type: 'server_tool_use', id: 's', name: 'web_search', input: {} }] },
      { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Nothing worth buying.' }] },
    ]),
    request(),
  );
  assert.equal(paused.reason, 'ok');
  assert.equal(paused.rounds, 2);
  const linked = await talk.coachTalk(
    scripted([{ stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'See www.example.com' }] }]),
    request(),
  );
  assert.equal(linked.reason, 'shape');
});

test('a notification never names a habit the request carries', async () => {
  const r = JSON.parse(JSON.stringify(fixture.request));
  const name = r.habits[0].name;
  const client = scripted([
    { stop_reason: 'tool_use', usage, content: [use('a', 'notify', { text: `No ${name} tonight. Train.` })] },
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Set.' }] },
  ]);
  const turn = await talk.coachTalk(client, r);
  assert.equal(turn.refused, 1);
  assert.deepEqual(turn.reply.actions, []);
});

test('a list in the message loses its markers and keeps its words', async () => {
  const turn = await talk.coachTalk(
    scripted([{ stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'This week:\n- **Monday**: strength.\n- Friday: a 5-minute walk - easy.' }] }]),
    request(),
  );
  assert.equal(turn.reply.message, 'This week:\nMonday: strength.\nFriday: a 5-minute walk - easy.');
});

test('a message past the limit is cut after a sentence, and its turn kept', async () => {
  const long = `${'Push hard this week. '.repeat(90)}End.`;
  const turn = await talk.coachTalk(
    scripted([{ stop_reason: 'end_turn', usage, content: [{ type: 'text', text: long }] }]),
    request(),
  );
  assert.equal(turn.reason, 'ok');
  assert.ok(turn.reply.message.length <= 1500 && turn.reply.message.length > 1450);
  assert.ok(turn.reply.message.endsWith('Push hard this week.'));
});

test('coachTalk never throws', async () => {
  assert.equal((await talk.coachTalk(scripted([new Error('down')]), request())).reason, 'api_error');
  assert.equal((await talk.coachTalk(scripted([{ stop_reason: 'end_turn', usage, content: [] }]), request())).reason, 'empty');
  assert.equal((await talk.coachTalk(scripted([{ stop_reason: 'refusal', content: [] }]), request())).reason, 'refusal');
  assert.equal((await talk.coachTalk(scripted([{ stop_reason: 'max_tokens', usage, content: [] }]), request())).reason, 'max_tokens');
  assert.equal((await talk.coachTalk(scripted([null]), request())).reason, 'refusal');
});

// A Train 2 device's request: every new key, a breach under way.
const train2 = () => {
  const r = request();
  r.caps = ['train2'];
  r.triggers = ['breach'];
  delete r.text;
  r.profile.loads = { db: [2.5, 5, 7.5, 10, 12.5], db2: [2.5, 5], kb: [] };
  r.menu = JSON.parse(JSON.stringify(fixture.menu));
  r.plan.days[0].sessions[0].spec = {
    kind: 'strength',
    title: 'Strength A',
    warmup: [{ variant: 'warm-up', seconds: 300, moves: [{ id: 'mobility', seconds: 120 }, { id: 'walk', seconds: 180 }] }],
    groups: [{ rounds: 1, steps: [{ variant: 'goblet-squat-db', sets: 3, reps: '8-12', kg: 10, bounds: { kg: { low: 7.5, high: 12.5 }, reps: { low: 5 } } }] }],
    hrStop: 90,
  };
  r.logs = [{
    ref: '2026-12-07/1', day: '2026-12-07', title: 'Strength A', outcome: 'done',
    feedback: { enjoy: 4, load: 'easy', steps: [{ step: 1, feel: 'pain' }], pain: ['knee'], blockers: ['sleep'], next: 'more' },
    breaches: [{ kind: 'reps_high', step: 1, value: 18, verdict: 'carry_on', by: 'coach' }, { kind: 'hr_high', step: 2, verdict: 'rest', by: 'device' }],
  }];
  r.live = {
    ...live(),
    spec: r.plan.days[0].sessions[0].spec,
    step: 1,
    sets: [{ step: 1, reps: 10, kg: 10 }],
    hr: { now: 171, mean30: 168.5, peak: 174, max: 182, series: [150, 158, 166, 171] },
    breach: { kind: 'hr_stop', step: 1, value: 171, high: 164, count: 1 },
  };
  return r;
};

test('validInput takes a Train 2 request and holds its new keys to the contract', () => {
  assert.deepEqual(talk.validInput(train2()), train2());
  const bad = [
    (r) => { delete r.live.breach; },
    (r) => { r.caps = ['Train 2']; },
    (r) => { r.caps = Array(13).fill('x'); },
    (r) => { r.profile.loads.db = [10, 5]; },
    (r) => { r.profile.loads.bar = [20]; },
    (r) => { r.menu[0].load = 'cable'; },
    (r) => { r.logs[0].feedback.mood = 3; },
    (r) => { r.logs[0].feedback.pain = ['heart']; },
    (r) => { r.logs[0].breaches[0].verdict = 'panic'; },
    (r) => { r.live.hr.series = Array(61).fill(150); },
    (r) => { r.live.hr.series = [150.5]; },
    (r) => { r.live.breach.kind = 'pace_low'; },
    (r) => { r.live.sets = Array(25).fill({ step: 0 }); },
    (r) => { r.plan.days[0].sessions[0].spec.hrStop = 130; },
    (r) => { r.plan.days[0].sessions[0].spec.groups[0].steps[0].bounds.pace = { low: 5 }; },
  ];
  for (const change of bad) {
    const r = train2();
    change(r);
    assert.equal(talk.validInput(r), null, change.toString());
  }
  const retry = train2();
  retry.triggers = ['retry'];
  retry.retryOf = 'breach';
  delete retry.live.breach;
  assert.equal(talk.validInput(retry), null);
});

test('the fixture\'s meal-plan words are the ones MEAL_PLAN_ASK matches', () => {
  for (const words of fixture.mealPlanAsks.yes) assert.ok(talk.MEAL_PLAN_ASK.test(words), words);
  for (const words of fixture.mealPlanAsks.no) assert.ok(!talk.MEAL_PLAN_ASK.test(words), words);
});

test('a model call still writing at the deadline is stopped and the turn times out', async (t) => {
  t.mock.timers.enable({ apis: ['setTimeout', 'Date'] });
  const client = {
    messages: {
      stream: (body, options) => ({
        finalMessage: () => new Promise((_, reject) => options.signal.addEventListener('abort', () => reject(new Error('aborted')))),
      }),
    },
  };
  const pending = talk.coachTalk(client, request(), { budgetMs: 5050 });
  t.mock.timers.tick(5050);
  const turn = await pending;
  assert.equal(turn.reason, 'timeout');
});

test('a breach turn is Sonnet, two calls and 25 s at most', async () => {
  const r = train2();
  r.triggers = ['breach', 'weekStart'];
  assert.equal(talk.modelFor(r), talk.MODEL);
  const timeouts = [];
  const client = scripted([
    { stop_reason: 'tool_use', usage, content: [use('a', 'decide', { verdict: 'carry_on', why: 'Fine.' })] },
    { stop_reason: 'tool_use', usage, content: [use('b', 'decide', { verdict: 'rest', why: 'Sit and breathe for a minute.', restSec: 60 })] },
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Never sent.' }] },
  ]);
  const stream = client.messages.stream;
  client.messages.stream = (body, options) => {
    timeouts.push(options.timeout);
    return stream(body);
  };
  const turn = await talk.coachTalk(client, train2());
  assert.equal(turn.reason, 'ok');
  assert.equal(turn.rounds, 2);
  assert.ok(timeouts.every((t) => t <= 25000));
  assert.match(client.sent[1].messages.at(-1).content[0].content, /^Refused: stop_verdict/);
  assert.ok(client.sent[0].messages[0].content[1].text.includes(GUIDES.breach.rules));
  // The second call fixed the decide and had no call left for words.
  assert.deepEqual(turn.reply, {
    message: 'Sit and breathe for a minute.',
    actions: [{ verdict: 'rest', why: 'Sit and breathe for a minute.', restSec: 60, type: 'decide' }],
  });
});

test('a breach turn without a decide is refused, and an end_session there is its decide', async () => {
  const none = await talk.coachTalk(
    scripted([{ stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Slow down.' }] }]),
    train2(),
  );
  assert.equal(none.reason, 'no_decide');
  const ended = await talk.coachTalk(
    scripted([
      { stop_reason: 'tool_use', usage, content: [use('a', 'end_session', { why: 'Your heart stays at the ceiling.' })] },
      { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'That is enough for today.' }] },
    ]),
    train2(),
  );
  assert.deepEqual(ended.reply.actions, [{ type: 'decide', verdict: 'end', why: 'Your heart stays at the ceiling.' }]);
});

test('a load they do not have is refused with their two nearest, found through the plan', async () => {
  const r = train2();
  r.triggers = ['message'];
  r.text = 'Heavier on Wednesday.';
  delete r.live;
  const client = scripted([
    { stop_reason: 'tool_use', usage, content: [use('a', 'adjust_dose', { session: '2026-12-09/1', step: 1, kg: 11 })] },
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Kept at 10 kg.' }] },
  ]);
  const turn = await talk.coachTalk(client, r);
  assert.equal(turn.refused, 1);
  assert.match(client.sent[1].messages.at(-1).content[0].content, /^Refused: load .*nearest loads for Goblet squat are 10 and 12\.5 kg/);
  const week = {
    weekStart: '2026-12-14',
    why: 'Heavier.',
    sessions: [{
      day: '2026-12-14',
      session: {
        kind: 'strength',
        title: 'Strength A',
        groups: [{
          rounds: 1,
          steps: [
            { variant: 'goblet-squat-db', sets: 3, reps: '8-12', kg: 10 },
            { variant: 'romanian-deadlift-db', sets: 3, reps: '8-12', kg: 4 },
          ],
        }],
      },
    }],
  };
  const named = scripted([
    { stop_reason: 'tool_use', usage, content: [use('a', 'set_week', week)] },
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Set.' }] },
  ]);
  await talk.coachTalk(named, r);
  assert.match(named.sent[1].messages.at(-1).content[0].content, /nearest loads for Romanian deadlift are 2\.5 and 5 kg/);
});

test('a load in the plan the kit cannot make holds back no change but one setting it', async () => {
  const r = train2();
  r.triggers = ['message'];
  r.text = 'Use my weights.';
  delete r.live;
  r.profile.loads = { db: [7.5, 9, 12], db2: [7.5, 9, 12] };
  r.plan.days[0].sessions[0].spec = {
    kind: 'strength',
    title: 'Strength B',
    groups: [{
      rounds: 1,
      steps: [
        { variant: 'goblet-squat-db', sets: 3, reps: '8-12', kg: 8 },
        { variant: 'romanian-deadlift-db', sets: 3, reps: '8-12', kg: 8 },
      ],
    }],
  };
  const client = scripted([
    {
      stop_reason: 'tool_use',
      usage,
      content: [
        use('a', 'adjust_dose', { session: '2026-12-09/1', step: 0, kg: 7.5 }),
        use('b', 'adjust_dose', { session: '2026-12-09/1', step: 1, kg: 8 }),
        use('c', 'adjust_dose', { session: '2026-12-09/1', step: 1, kg: 9 }),
      ],
    },
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Set to 7.5 and 9 kg.' }] },
  ]);
  const turn = await talk.coachTalk(client, r);
  const results = client.sent[1].messages.at(-1).content.map((c) => c.content);
  assert.equal(results[0], 'Accepted.');
  assert.match(results[1], /^Refused: load .*nearest loads for Romanian deadlift are 7\.5 and 9 kg/);
  assert.equal(results[2], 'Accepted.');
  assert.deepEqual(turn.reply.actions.map((a) => a.kg), [7.5, 9]);
});

test('a breach turn keeps its taken decide when the call for words fails', async () => {
  const turn = await talk.coachTalk(
    scripted([
      { stop_reason: 'tool_use', usage, content: [use('a', 'decide', { verdict: 'cooldown', why: 'Your heart is at the ceiling: cool down now.' })] },
      new Error('down'),
    ]),
    train2(),
  );
  assert.equal(turn.reason, 'ok');
  assert.equal(turn.reply.message, 'Your heart is at the ceiling: cool down now.');
  assert.equal(turn.salvaged, 'api_error');
});

test('turnCost prices every call of a turn, cache and searches included', () => {
  const calls = [
    { input_tokens: 1000, cache_creation_input_tokens: 20000, cache_read_input_tokens: 0, output_tokens: 500 },
    { input_tokens: 100, cache_read_input_tokens: 20000, output_tokens: 200, server_tool_use: { web_search_requests: 2 } },
  ];
  assert.equal(talk.turnCost(calls, 'claude-sonnet-5-5').toFixed(6), '0.081200');
  assert.equal(talk.turnCost(calls, 'claude-opus-5-5').toFixed(6), '0.142400');
  assert.equal(talk.turnCost(calls, 'claude-unpriced'), null);
});

// ------------------------------------------------------- photos and food

const f3 = fixture.train3;
const food = (over = {}) => JSON.parse(JSON.stringify({ ...request(), ...f3.request, ...over }));

test('the food actions give the fixture\'s outcome for every case, as the device does', () => {
  const each = (f) => f.cases.map((c) => ({ c, foods: f.foods, album: (f.album ?? []).map((p) => p.id), meals: f.meals, caps: c.caps ?? f.request.caps }));
  for (const { c, caps, ...has } of [...each(f3), ...each(fixture.train4)]) {
    const state = new FoodState(has);
    const apply = state.apply.bind(state);
    const done = [];
    state.apply = (a) => {
      const did = apply(a);
      if (did.why == null) done.push(did);
      return did;
    };
    const got = talk.checkTurnReply({ message: 'Done.', actions: c.actions }, fixture.menu, fixture.now, {
      caps, food: state,
    });
    assert.deepEqual(got.actions, c.expect, c.name);
    const meals = done.filter((d) => d.entry !== undefined).map(({ entry: e }) => {
      if (e == null) return null;
      const { sum, known } = totalsOf(e.items.map((i) => i.nutrients));
      const part = Object.fromEntries(Object.entries(known).filter(([, v]) => v < 1));
      return {
        day: e.day, ...(e.time ? { time: e.time } : {}), items: e.items, totals: sum, ...(Object.keys(part).length ? { known: part } : {}),
      };
    });
    assert.deepEqual(meals, c.meals ?? [], c.name);
    for (const f of c.foods ?? []) {
      const saved = state.foods.filter((x) => x.name.toLowerCase() === f.name.toLowerCase());
      // A batch's serving, pack and what went in too, where the case gives them.
      assert.deepEqual(saved.map((x) => Object.fromEntries(Object.keys(f).map((k) => [k, x[k]]))), [f], c.name);
    }
    if (c.album) assert.deepEqual(done.map((d) => d.note), [c.album], c.name);
  }
});

const jpeg = (bytes) => Buffer.concat([Buffer.from([0xff, 0xd8, 0xff]), Buffer.alloc(bytes - 3, 7)]).toString('base64');
const photo = (n, data = jpeg(90)) => ({ id: `f${n}`, day: '2026-12-09', data });

test('validInput takes the device\'s photos and food, and six photos of the full size', () => {
  const whole = { ...JSON.parse(JSON.stringify(fixture.request)), ...f3.request };
  assert.deepEqual(talk.validInput(whole), whole);
  const six = food({ photos: [1, 2, 3, 4, 5, 6].map((n) => photo(n, jpeg(520000))) });
  assert.equal(talk.validInput(six), six);
  const alone = food();
  delete alone.text;
  assert.equal(talk.validInput(alone), alone);
});

test('validInput refuses what is no photo, too many or too large, and any of it without train3', () => {
  const bad = [
    (r) => { r.photos = [photo(1, jpeg(520001))]; },
    (r) => { r.photos = [1, 2, 3, 4, 5, 6, 7].map((n) => photo(n)); },
    (r) => { r.photos = [photo(1), photo(1)]; },
    (r) => { r.photos[0].data = Buffer.from('GIF89a').toString('base64'); },
    (r) => { r.photos[0].data = '/9j/4AA!'; },
    (r) => { r.photos[0].data = '/9j/4A'; },
    (r) => { r.photos[0].doc = 'photo-two'; },
    (r) => { r.photos[0].id = 'photo-two'; },
    (r) => { r.album = Array(61).fill(r.album[0]); },
    (r) => { r.again = false; },
    (r) => { r.food.today.totals.proteins = 1; },
    (r) => { r.food.meals[0].id = 'meal-one'; },
    (r) => { r.food.foods = Array(81).fill(r.food.foods[0]); },
    (r) => { delete r.text; delete r.photos; },
    (r) => { r.caps = ['train2']; },
  ];
  for (const change of bad) {
    const r = food();
    change(r);
    assert.equal(talk.validInput(r), null, change.toString());
  }
  for (const key of ['food', 'album', 'photos', 'again']) {
    assert.equal(talk.validInput({ ...request(), caps: ['train2'], [key]: f3.request[key] ?? true }), null, key);
  }
});

const turnOf = async (input, ...rounds) => {
  const client = scripted([
    ...rounds.map((content) => ({ stop_reason: 'tool_use', usage, content })),
    { stop_reason: 'end_turn', usage, content: [{ type: 'text', text: 'Logged.' }] },
  ]);
  const turn = await talk.coachTalk(client, input);
  return { turn, sent: client.sent, results: (call) => client.sent[call].messages.at(-1).content.map((r) => r.content) };
};

const granola = {
  name: 'Granola', unit: 'g', basis: 100, source: 'label', photo: 'f2', serving: 40,
  nutrients: { kcal: 450, proteinG: 9, carbG: 60, sugarG: 12, fatG: 18, satFatG: 2.5, fibreG: 7, saltG: 0.5, ironMg: 4 },
};

test('an app without train3 is refused the food actions', async () => {
  const { turn, results } = await turnOf(request(), [
    use('a', 'save_food', granola),
    use('b', 'log_meal', { day: '2026-12-08', text: 'Granola', items: [{ food: 'Granola', amount: 40, unit: 'g' }] }),
    use('c', 'log_meal', { day: '2026-12-08', text: 'Granola', kcal: 180 }),
  ]);
  assert.deepEqual(turn.types, ['log_meal']);
  assert.match(results(1)[0], /^Refused: needs_update/);
  assert.equal(results(1)[2], 'Accepted.');
  const old = await turnOf(request(), [use('a', 'log_meal', { day: '2026-12-08' }), use('b', 'log_meal', { day: '2026-11-01', text: 'Soup' })]);
  assert.deepEqual(old.results(1), ['Refused: shape.', 'Refused: too_old (more than 13 days back).']);
});

test('creatine is kept only by an app with train5, and the guide says how to log it only to one', async () => {
  const dose = { day: '2026-12-08', text: 'Creatine', items: [{ name: 'Creatine', amount: 5, unit: 'g', nutrients: { kcal: 0, creatineG: 5 } }] };
  const b12 = { day: '2026-12-08', text: 'B12', items: [{ name: 'B12 tablet', amount: 1, unit: 'serving', nutrients: { kcal: 0, b12Ug: 25 } }] };
  const old = await turnOf(food({ caps: ['train2', 'train3', 'train4'] }), [use('a', 'log_meal', dose), use('b', 'log_meal', b12)]);
  assert.deepEqual(old.turn.types, ['log_meal']);
  assert.match(old.results(1)[0], /^Refused: needs_update \(their app is older and cannot keep creatine/);
  const now = await turnOf(food({ caps: ['train2', 'train3', 'train4', 'train5'] }), [use('a', 'log_meal', dose)]);
  assert.deepEqual(now.turn.types, ['log_meal']);
  assert.ok(GUIDES5.food.rules.startsWith(GUIDES4.food.rules) && !GUIDES5.food.rules.includes('<!--'));
  assert.ok(GUIDES5.food.rules.includes('creatineG') && !GUIDES4.food.rules.includes('creatineG'));
});

const T6 = ['train2', 'train3', 'train4', 'train5', 'train6'];
const body = () => ({
  weighIns: [{ at: '2026-12-07T08:12', kg: 82.4, waistCm: 90, neckCm: 38 }, { at: '2026-11-30T08:05', kg: 83.1 }],
  weeks: [{ weekStart: '2026-11-30', meanKg: 83.1, count: 1 }, { weekStart: '2026-12-07', meanKg: 82.4, count: 1 }],
  fat: [{ pct: 19.9, date: '2026-12-07', method: 'tape' }],
});

test('log_weight is offered to, and kept by, only an app with train6', async () => {
  const weigh = { kg: 82.4, waistCm: 90, neckCm: 38, at: '2026-12-09T07:40' };
  const old = await turnOf(food({ caps: ['train2', 'train3', 'train4', 'train5'] }), [use('a', 'log_weight', weigh)]);
  assert.deepEqual(old.turn.types, []);
  assert.match(old.results(1)[0], /^Refused: needs_update \(their app is older and cannot keep a weigh-in/);
  assert.ok(!old.sent[0].tools.some((t) => t.name === 'log_weight'));
  const now = await turnOf(food({ caps: T6 }), [
    use('a', 'log_weight', weigh),
    use('b', 'log_weight', { kg: 82, at: '2026-12-09T18:30' }),
    use('c', 'log_weight', { kg: 82, at: '2026-12-01T08:00' }),
    use('d', 'log_weight', { kg: 900 }),
  ]);
  assert.ok(now.sent[0].tools.some((t) => t.name === 'log_weight'));
  assert.deepEqual(now.turn.types, ['log_weight']);
  assert.equal(now.results(1)[0], 'Accepted.');
  assert.match(now.results(1)[1], /^Refused: future/);
  assert.match(now.results(1)[2], /^Refused: too_old \(more than 6 days back\)/);
  assert.match(now.results(1)[3], /^Refused: shape/);
});

test('weigh-ins and body fat reach the brief only from an app with train6', () => {
  assert.equal(talk.validInput(food({ caps: ['train2', 'train3', 'train4', 'train5'], body: body() })), null);
  const input = food({ caps: T6, body: body() });
  assert.ok(talk.validInput(input));
  const sent = JSON.stringify(talk.messageRequest(input));
  assert.match(sent, /Their weigh-ins, newest first/);
  assert.match(sent, /82.4 kg \(waist 90, neck 38 cm\)/);
  assert.match(sent, /about 19.9% on Mon 2026-12-07, from a tape measure by the US Navy formula/);
  assert.equal(talk.validInput(food({ caps: T6, body: { ...body(), fat: [{ pct: 80, date: '2026-12-07', method: 'tape' }] } })), null);
});

test('a food saved and eaten in one turn gives the totals, the meal\'s and the day\'s', async () => {
  const { turn, results } = await turnOf(food(), [
    use('a', 'save_food', granola),
    use('b', 'log_meal', { day: '2026-12-08', text: 'Granola', items: [{ food: 'granola', amount: 40, unit: 'g' }] }),
    use('c', 'log_meal', { day: '2026-12-08', text: 'More', items: [{ food: 'Quark', amount: 40, unit: 'g' }] }),
  ]);
  assert.deepEqual(turn.types, ['save_food', 'log_meal']);
  assert.match(results(1)[0], /per 100 g: 450 kcal, .*4 mg iron; a serving is 40 g\.$/);
  assert.match(results(1)[1], /This meal: 180 kcal, 3\.6 g protein, 24 g carbohydrate/);
  assert.match(results(1)[1], /2026-12-08 with that: 380 kcal, at least 20\.1 g protein, at least 24 g carbohydrate/);
  assert.match(results(1)[2], /^Refused: no_food \(Quark is not/);
});

test('a corrected meal replaces its kcal and protein in the day, and says no more than it knows', async () => {
  const r = food();
  r.food.today.totals.fibreG = 4;
  const { results } = await turnOf(r, [use('a', 'fix_meal', { meal: 'e2', items: [{ food: 'Skyr', amount: 300, unit: 'g' }] })]);
  assert.match(results(1)[0], /The meal is now: 186 kcal, 33 g protein\. Their total for 2026-12-08 with that: 186 kcal, at least 33 g protein\.$/);
});

test('a US label\'s total carbohydrate and a drink\'s % vol reach the device as its own figures', async () => {
  const { turn, results } = await turnOf(food(), [
    use('a', 'save_food', { name: 'Bran', unit: 'g', basis: 40, source: 'label', nutrients: { kcal: 110, totalCarbG: 32, fibreG: 12, proteinG: 4, fatG: 1.5, sodiumMg: 160 } }),
    use('b', 'save_food', { name: 'Red wine', unit: 'ml', basis: 100, source: 'label', nutrients: { kcal: 83, carbG: 2.6, proteinG: 0.1, fatG: 0, abv: 13 } }),
    use('c', 'save_food', { ...granola, nutrients: { ...granola.nutrients, kcal: 150 } }),
  ]);
  assert.deepEqual(turn.reply.actions.map((a) => a.nutrients), [
    { kcal: 110, carbG: 20, fibreG: 12, proteinG: 4, fatG: 1.5, sodiumMg: 160 }, { kcal: 83, carbG: 2.6, proteinG: 0.1, fatG: 0, alcoholG: 10.257 },
  ]);
  assert.match(results(1)[2], /^Refused: energy \(Granola: the macros add up to 452 kcal per 100 g, not 150; /);
  assert.equal(f3.cases.find((c) => c.name === 'kcal misread by a digit').hint, 'Granola: the macros add up to 452 kcal per 100 g, not 150');
});

test('photos come labelled before this turn\'s words, after the parts a follow-up reads from the cache', () => {
  const r = food({ text: 'What is this?' });
  r.chat = [{ role: 'person', text: 'What is this?\n[Photos: f2]' }];
  const { content } = talk.messageRequest(r).messages[0];
  assert.deepEqual(content.map((b) => b.type), ['text', 'text', 'text', 'image', 'text']);
  assert.equal(content[2].text, 'Photo f2, sent 2026-12-08:');
  assert.deepEqual(content[3].source, { type: 'base64', media_type: 'image/jpeg', data: '/9j/4AAQ' });
  assert.deepEqual(content.map((b) => b.cache_control != null), [true, true, false, false, true]);
  const now = content[4].text;
  assert.ok(now.includes(GUIDES3.photos.rules) && now.includes(GUIDES3.food.rules) && !now.includes('[Photos: f2]'));
  const next = food({ text: 'Thanks.' });
  delete next.photos;
  const after = talk.messageRequest(next).messages[0].content;
  assert.deepEqual(after.slice(0, 2), content.slice(0, 2));
  assert.ok(!after[2].text.includes('<guide'));
});

test('a guide that came with the words alone gives its evidence when opened', async () => {
  const { results } = await turnOf(food({ text: 'I ate nothing.' }), [use('a', 'open_guide', { names: ['food'] })]);
  assert.ok(results(1)[0].includes(EVIDENCE.get('6.3').text) && !results(1)[0].includes(GUIDES3.food.rules));
});

test('opening the food guide from a turn about something else brings the log and the saved foods', async () => {
  const r = food({ text: 'Skipping tomorrow.', chat: [], meals: { recent: [], guide: [] } });
  delete r.photos;
  const { sent, results } = await turnOf(r, [use('a', 'open_guide', { names: ['food'] })]);
  assert.match(sent[0].messages[0].content[1].text, /look_up has the rest: .*\bmeals\b/);
  for (const part of ['Reading a label', 'Saved foods', 'Totals by day', r.food.foods[0].name]) assert.ok(results(1)[0].includes(part), part);
});

// --------------------------------- what was logged since the coach spoke

// The fixture's two meals, the second tapped since, with caffeine.
const fresh = (over = {}) => {
  const r = food({ caps: ['train2', 'train3', 'train4'], text: 'Skipping tomorrow.', chat: [], now: { date: '2026-12-08', weekday: 'Tuesday', time: '18:00' }, ...over });
  delete r.photos;
  r.food.new = ['e2'];
  Object.assign(r.food.meals[1].items[0], { tap: true, caffeineMg: 160 });
  return r;
};
const last = (input) => talk.messageRequest(input).messages[0].content.at(-1).text;
const SINCE = 'In their food log since you last spoke';

test('validInput takes train4\'s keys from an app with it, and from no other', () => {
  const whole = { ...JSON.parse(JSON.stringify(fixture.request)), ...fixture.train4.request };
  assert.deepEqual(talk.validInput(whole), whole);
  const r = fresh();
  r.food.today.partial = true;
  r.food.meals[0].items[0].alcoholG = 14;
  assert.equal(talk.validInput(r), r);
  assert.equal(talk.validInput({ ...r, caps: ['train2', 'train4'] }), null);
  const alone = [
    (f) => { f.new = ['e2']; }, (f) => { f.today.partial = true; }, (f) => { f.meals[0].items[0].tap = true; },
    (f) => { f.meals[0].items[0].caffeineMg = 80; }, (f) => { f.meals[0].items[0].alcoholG = 14; },
  ];
  for (const change of alone) {
    const old = food();
    change(old.food);
    assert.equal(talk.validInput(old), null, change.toString());
    assert.notEqual(talk.validInput({ ...old, caps: ['train2', 'train3', 'train4'] }), null, change.toString());
  }
  for (const change of [(f) => { f.new = ['e9']; }, (f) => { f.today.partial = false; }, (f) => { f.meals[1].items[0].tap = false; }]) {
    const bad = fresh();
    change(bad.food);
    assert.equal(talk.validInput(bad), null, change.toString());
  }
});

test('the meals logged since the coach spoke are in every turn but a breach or a live one', () => {
  const said = last(fresh());
  assert.ok(said.includes(`${SINCE}:`) && !said.includes('e2 '), said);
  assert.match(said, /\ntoday 08:00 1 serving Skyr \+ 1 serving Banana, tapped, 200 kcal, at least 16\.5 g protein, 160 mg caffeine\n/);
  for (const t of ['afterSession', 'weekStart', 'verdictDue', 'quiet', 'checkIn']) assert.ok(last(fresh({ triggers: [t] })).includes(SINCE), t);
  assert.ok(!last(fresh({ live: live() })).includes(SINCE));
  assert.ok(!last({ ...train2(), ...fresh(), live: train2().live, triggers: ['breach'] }).includes(SINCE));
  const none = fresh();
  none.food.new = [];
  assert.ok(!last(none).includes(SINCE));
  // Nothing before the last block may change with them, or the cache goes.
  const before = (r) => talk.messageRequest(r).messages[0].content.slice(0, -1);
  assert.deepEqual(before(fresh()), before(none));
});

test('a turn about food names each meal once, by id', () => {
  const said = last(fresh({ text: 'Had half of it.' }));
  assert.equal(said.match(/\be2\b/g).length, 1);
  assert.equal(said.match(/\be1\b/g).length, 1);
  assert.ok(said.includes(GUIDES4.food.rules) && said.includes('Other meals logged yesterday and today'));
  assert.ok(last(fresh({ text: 'another one' })).includes(GUIDES4.food.rules));
});

test('past twelve, the oldest are a count and their totals', () => {
  const r = fresh();
  const one = r.food.meals[0];
  r.food.meals = Array.from({ length: 15 }, (_, i) => ({ ...one, id: `e${i + 1}`, time: `08:${10 + i}` }));
  r.food.new = r.food.meals.map((m) => m.id);
  const said = last(r);
  assert.match(said, /\n3 more before these: 279 kcal, 49\.5 g protein\n/);
  assert.ok(!said.includes('08:12') && said.includes('08:13') && said.includes('08:24'));
});

test('a day that leaves something out says so wherever it is totalled', async () => {
  const r = fresh({ text: 'How am I doing today?' });
  r.food.today.partial = true;
  r.food.meals[0].day = '2026-12-08';
  assert.match(last(r), /All of today, with Skyr and a banana before these: .*: at least 200 kcal, at least 16\.5 g protein, which leaves something out/);
  for (const about of ['Skipping tomorrow.', 'How am I doing on the 10k?']) {
    r.text = about;
    assert.match(last(r), /Today's log leaves something out/);
    assert.ok(!last(r).includes('All of today'));
  }
  const { results } = await turnOf(r, [
    use('a', 'look_up', { parts: ['meals'] }), use('b', 'log_meal', { day: '2026-12-08', text: 'Skyr', items: [{ food: 'Skyr', amount: 100, unit: 'g' }] }),
  ]);
  for (const said of results(1)) assert.match(said, /at least 2\d\d kcal.*leaves something out|leaves something out.*at least 2\d\d kcal/);
});

test('another reaches the device as given, on log_meal alone', async () => {
  const items = [{ food: 'Skyr', amount: 1, unit: 'serving', another: true }];
  const { turn, results } = await turnOf(fresh(), [
    use('a', 'log_meal', { day: '2026-12-08', text: 'Another', items }),
    use('b', 'fix_meal', { meal: 'e2', items }),
    use('c', 'log_meal', { day: '2026-12-08', text: 'Another', items: [{ ...items[0], another: 'yes' }] }),
  ]);
  assert.deepEqual(turn.reply.actions, [{ type: 'log_meal', day: '2026-12-08', text: 'Another', items }]);
  assert.match(results(1)[1], /^Refused: shape/);
  assert.match(results(1)[2], /^Refused: shape .*another: true/);
  assert.ok(!JSON.stringify(talk.TOOLS3).includes('"another"') && JSON.stringify(talk.TOOLS4).includes('"another"'));
});

test('a photo from the album stops the turn with nothing applied, once', async () => {
  const look = (...photos) => use('s', 'see_photos', { photos });
  const meal = use('m', 'remember', { note: 'Likes skyr.', topic: 'food' });
  const asked = await turnOf(food(), [meal], [look('f2', 'f1')]);
  assert.deepEqual([asked.turn.reason, asked.turn.want, asked.turn.reply], ['photos', ['f1'], undefined]);
  assert.equal(asked.turn.usage.length, 2);
  const here = await turnOf(food(), [look('f2')]);
  assert.deepEqual([here.turn.reason, here.results(1)[0]], ['ok', 'Above, in this turn.']);
  assert.match((await turnOf(food(), [look('f9')])).results(1)[0], /no photo with that id/);
  const gone = await turnOf(food({ again: true }), [look('f1')]);
  assert.equal(gone.turn.reason, 'ok');
  assert.match(gone.results(1)[0], /^f1 cannot be opened/);
  const seen = food({ again: true, chat: [{ role: 'person', text: 'This one?\n[Photos: f2]' }], photos: [photo(2), photo(1)] });
  const { content } = talk.messageRequest(seen).messages[0];
  assert.match(content[4].text, /^Photo f1, .*asked to see again/);
  assert.match(content.at(-1).text, /New photos with this turn, above: f2\. You asked .* Above: f1\./);
  const r = { ...train2(), ...f3.request, triggers: ['breach'] };
  const breach = await turnOf(r, [look('f1'), use('d', 'decide', { verdict: 'rest', why: 'Breathe.', restSec: 60 })]);
  assert.equal(breach.turn.reason, 'ok');
});

test('the log says how many photos there were and nothing else of them', async () => {
  const r = food({ photos: [photo(2, jpeg(90))] });
  const { turn } = await turnOf(r, [use('n', 'note_photo', { photo: 'f2', kind: 'body', note: 'Front, relaxed' }), use('a', 'save_food', granola)]);
  const fields = talk.logFields(r, turn);
  assert.equal(fields.photos, 1);
  assert.deepEqual(fields.types, ['note_photo', 'save_food']);
  const line = JSON.stringify(fields);
  for (const secret of [r.photos[0].data, 'f2', 'body', 'relaxed', 'Granola', 'Skyr', r.text]) assert.ok(!line.includes(secret), secret);
  assert.deepEqual(Object.keys(talk.logFields(r, { ...turn, reason: 'photos', want: ['f1'] })).filter((k) => !(k in fields)), ['want']);
});

test('the food log and the album are shown only where food or photos come up', () => {
  const shown = (over) => {
    const r = food(over);
    delete r.photos;
    const words = JSON.stringify(talk.messageRequest(r).messages);
    return [words.includes('What they ate'), words.includes('Their photo album'), words.includes('Reading a label')];
  };
  const all = [true, true, true];
  assert.deepEqual(shown({ text: 'Skipping tomorrow.', chat: [] }), [false, false, false]);
  assert.deepEqual(shown({ text: 'Two slices of toast.', chat: [] }), all);
  assert.deepEqual(shown({ text: 'About half.', chat: [{ role: 'coach', text: 'How much of the pack?' }] }), all);
  assert.deepEqual(shown({ text: 'Same granola as yesterday.', chat: [] }), [false, false, false]);
  const saved = food().food;
  saved.foods[0].name = 'Honey Granola';
  assert.deepEqual(shown({ text: 'Same granola as yesterday.', chat: [], food: saved }), all);
  assert.deepEqual(shown({ triggers: ['retry'], retryOf: 'message', text: 'Two slices of toast.', chat: [] }), all);
  assert.deepEqual(shown({ triggers: ['weekStart'], chat: [{ role: 'person', text: 'I ate a pack.' }] }), [false, false, false]);
});

test('an app with train6 dates each answer, and the brief and tools follow', () => {
  const six = () => JSON.parse(JSON.stringify({ ...fixture.request, ...fixture.train6.request }));
  assert.deepEqual(talk.validInput(six()), six());
  const marked = six();
  marked.intake.answers[0].stale = true;
  assert.ok(talk.validInput(marked));
  marked.intake.answers[0].stale = false;
  assert.equal(talk.validInput(marked), null);
  const old = six();
  old.caps = ['train2'];
  assert.equal(talk.validInput(old), null);
  const dated = six();
  dated.intake.answers[0].stale = true;
  const words = person(dated);
  assert.match(words, /overall \(2026-12-01, out of date\): 9/);
  assert.match(words, /the date each was given/);
  assert.doesNotMatch(person(fixture.request), /\(20\d\d-/);
  assert.deepEqual(talk.messageRequest(six()).tools.map((t) => t.name).filter((n) => ['mark_stale', 'log_habit'].includes(n)), ['mark_stale', 'log_habit']);
  assert.ok(!talk.messageRequest(fixture.request).tools.some((t) => t.name === 'log_habit'));
});

test('the meal guide\'s items and their reasons reach the brief from any app; an older app\'s sentences still do', () => {
  const now = () => JSON.parse(JSON.stringify({ ...fixture.request, ...fixture.train6.request, ...fixture.mealItems.request }));
  assert.deepEqual(talk.validInput(now()), now());
  const words = person(now());
  assert.match(words, /Their meal guide, as the app shows it/);
  assert.match(words, /Protein 104-143 g\. Why: 1\.3–1\.75 g per kg × your 81\.5 kg\. Won't: It won’t make you bigger\./);
  assert.match(person(fixture.request), /Their meal guide\nProtein 104-143 g\./);
  const old = { ...JSON.parse(JSON.stringify(fixture.request)), ...fixture.mealItems.request };
  old.caps = ['train2'];
  assert.ok(talk.validInput(old));
  const long = now();
  long.meals.items[0].why = 'x'.repeat(301);
  assert.equal(talk.validInput(long), null);
  const bare = now();
  delete bare.meals.items[0].text;
  assert.equal(talk.validInput(bare), null);
  const many = now();
  many.meals.items = Array.from({ length: 11 }, () => ({ text: 'Eat.' }));
  assert.equal(talk.validInput(many), null);
});

// The kitchen and the week's meals (coach-kitchen.md).
const T7 = ['train2', 'train3', 'train4', 'train5', 'train6', 'train7'];
const seven = (more = {}) => ({ ...JSON.parse(JSON.stringify({ ...fixture.request, ...fixture.train7.request })), ...more });
const mealPlan = () => fixture.cases.find((c) => c.name === 'a week of meals (train7)').reply.actions[0];

test('the kitchen reaches the server only from an app with train7, and shows in the brief', () => {
  assert.ok(talk.validInput(seven()));
  assert.equal(talk.validInput(seven({ caps: T7.slice(0, 5) })), null);
  const odd = seven();
  delete odd.kitchen.items[0].unit;
  assert.equal(talk.validInput(odd), null);
  const brief = JSON.stringify(talk.messageRequest(seven()));
  assert.match(brief, /Kitchen: 1 in the fridge, 1 in the freezer, 2 in the cupboard; use by soon: Chicken thighs 2026-12-11/);
  assert.match(brief, /Meal plan: this week planned, next week none \(set_meal_plan takes 2026-12-07 or 2026-12-14\)/);
  assert.ok(talk.messageRequest(seven()).tools.some((t) => t.name === 'set_meal_plan'));
  assert.ok(!talk.messageRequest(seven({ caps: T7.slice(0, 5) })).tools.some((t) => t.name === 'set_meal_plan'));
  // Their words bring the guide with the kitchen and the plans in full.
  const asked = JSON.stringify(talk.messageRequest(seven({ text: 'Make me a meal plan for next week.' })));
  assert.match(asked, /<guide name=\\"kitchen\\">/);
  assert.match(asked, /i1 Chicken thighs: 600 g, use by 2026-12-11/);
  assert.match(asked, /lunch Chicken, rice and peas, makes 2, 780 kcal, 55 g protein a serving \[400 g Chicken thighs/);
});

test('food spend reaches the server only from an app with train7, as weekly numbers, and shows in the brief', () => {
  assert.ok(talk.validInput(seven()));
  assert.equal(talk.validInput(seven({ caps: T7.slice(0, 5) })), null);
  assert.equal(talk.validInput(seven({ spend: { ...seven().spend, shop: 'Tesco' } })), null);
  assert.equal(talk.validInput(seven({ spend: { ...seven().spend, currency: 'pounds' } })), null);
  const five = seven();
  five.spend.weeks.push({ weekStart: '2026-12-07', total: 1 });
  assert.equal(talk.validInput(five), null);
  const brief = JSON.stringify(talk.messageRequest(seven()));
  assert.match(brief, /Food shopping spend in GBP[^\\]*\\nBy the week's Monday: 11-09 61\.4, 11-16 48\.25, 11-23 0, 11-30 72\.9\\nThis week so far: 23\.45/);
  assert.doesNotMatch(brief, /weekly budget/);
  assert.match(JSON.stringify(talk.messageRequest(seven({ spend: { ...seven().spend, budget: 60 } }))), /Their weekly budget: 60/);
});

test('an accepted meal plan is answered with each day\'s totals, and kitchen_use with what is left', async () => {
  const { turn, results } = await turnOf(seven({ text: 'Plan next week, I cooked the chicken.' }), [
    use('a', 'set_meal_plan', (({ type: _t, ...a }) => a)(mealPlan())),
    use('b', 'kitchen_use', { items: [{ item: 'i1', amount: 400 }, { item: 'i2', amount: 3 }, { item: 'i3', all: true }] }),
    use('c', 'kitchen_use', { items: [{ item: 'i2', amount: 1 }] }),
    use('d', 'set_meal_plan', { ...(({ type: _t, ...a }) => a)(mealPlan()), kcal: 3000 }),
  ]);
  assert.deepEqual(turn.types, ['set_meal_plan', 'kitchen_use']);
  const [plan, used, again, low] = results(1);
  assert.match(plan, /^Accepted\. A serving of each meal a day: Mon 2026-12-14 2250 kcal \(target 2300\), protein 157 g \(135 to 201\), fat 70 g, carbohydrate 237 g, fibre 31 g; Tue 2026-12-15 2250 kcal/);
  assert.equal(used, 'Accepted. Left: Chicken thighs 200 g left; Onion used up; Soy sauce used up.');
  assert.match(again, /^Refused: no_item \(used up earlier in this turn/);
  assert.equal(low, 'Refused: kcal (2 to fix: 2026-12-14 comes to 2250 kcal against 3000 (within 300) | 2026-12-15 comes to 2250 kcal against 3000 (within 300)).');
});

const T8 = [...T7, 'train8'];
const eight = (kitchen = {}, more = {}) => {
  const r = seven({ caps: T8, ...more });
  r.kitchen = { ...r.kitchen, currency: 'GBP', ...kitchen };
  return r;
};
const PRICES = [
  { name: 'Greek yoghurt', price: 3.5 }, { name: 'Oats', price: 1.5 }, { name: 'Frozen berries', price: 3 },
  { name: 'Rice', price: 2 }, { name: 'Beef mince', price: 5 }, { name: 'Kidney beans', price: 1.5 },
  { name: 'Chopped tomatoes', price: 1.5 },
];

test('buying, the budget and prices reach the server only from an app with train8, and show in the brief', () => {
  assert.ok(talk.validInput(eight({ buying: 'kitchen', budget: 40 })));
  for (const k of [{ buying: 'kitchen' }, { budget: 40 }, { currency: 'GBP' }]) {
    const old = seven();
    old.kitchen = { ...old.kitchen, ...k };
    assert.equal(talk.validInput(old), null, JSON.stringify(k));
  }
  assert.equal(talk.validInput(eight({ buying: 'some' })), null);
  assert.equal(talk.validInput(eight({ budget: 0 })), null);
  const priced = eight();
  priced.kitchen.plans[0].prices = [{ name: 'Rice', price: 2 }];
  priced.kitchen.plans[0].currency = 'GBP';
  assert.ok(talk.validInput(priced));
  const oldPriced = seven();
  oldPriced.kitchen.plans[0].prices = [{ name: 'Rice', price: 2 }];
  assert.equal(talk.validInput(oldPriced), null);

  const brief = JSON.stringify(talk.messageRequest(eight({ buying: 'few', budget: 40 })));
  assert.match(brief, /Shopping: they buy a few things, about 3 to 8; weekly food budget 40\.00 GBP; prices in GBP\./);
  assert.doesNotMatch(JSON.stringify(talk.messageRequest(seven())), /Shopping: they buy/);
  const plan = (r) => talk.messageRequest(r).tools.find((t) => t.name === 'set_meal_plan');
  assert.ok(plan(eight()).input_schema.properties.prices);
  assert.ok(!plan(seven()).input_schema.properties.prices);
  // A budget question brings the kitchen guide.
  assert.match(JSON.stringify(talk.messageRequest(eight({}, { text: 'What should my food budget be?' }))), /<guide name=\\"kitchen\\">/);
});

test('an accepted priced plan is answered with its estimate against the budget; one over is refused with a hint', async () => {
  const body = (({ type: _t, ...a }) => a)(mealPlan());
  const { results } = await turnOf(eight({ budget: 40 }, { text: 'Plan next week.' }), [
    use('a', 'set_meal_plan', { ...body, prices: PRICES.map((p) => (p.name === 'Beef mince' ? { ...p, price: 32 } : p)) }),
    use('b', 'set_meal_plan', { ...body, prices: PRICES }),
  ]);
  const [over, ok] = results(1);
  assert.match(over, /^Refused: over_budget \(the prices come to 45\.00 against their budget of 40\.00 \(up to 44\.00\)/);
  assert.match(ok, /Estimated shopping: 18\.00 GBP against their budget of 40\.00 \(an estimate: say so\)\.$/);
});

test('from the kitchen alone, a plan may use what a kitchen_add earlier in the turn put there', async () => {
  const body = (({ type: _t, ...a }) => a)(mealPlan());
  const r = eight({ buying: 'kitchen' }, { text: 'Plan next week from what I have.' });
  const { results } = await turnOf(r, [
    use('a', 'set_meal_plan', body),
    use('b', 'kitchen_add', { items: ['Greek yoghurt', 'Oats', 'Frozen berries', 'Rice', 'Beef mince', 'Kidney beans', 'Chopped tomatoes'].map((name) => ({ name, place: 'cupboard' })) }),
    use('c', 'set_meal_plan', body),
  ]);
  const [refused, added, ok] = results(1);
  assert.match(refused, /^Refused: kitchen_only \(they cook only from their kitchen, and it holds no Greek yoghurt, Oats, Frozen berries, Rice, Beef mince, Kidney beans and 1 more/);
  assert.match(added, /^Accepted/);
  assert.match(ok, /^Accepted/);
});

// A household's shared kitchen and plan (coach-kitchen.md, "In a household"), under the same train8.
const household = (more = {}) => ({ ...JSON.parse(JSON.stringify({ ...fixture.request, ...fixture.train8.request })), ...more });
const sharedPlan = () => fixture.cases.find((c) => c.name === 'a household\'s week of meals (train8)').reply.actions[0];

test('a household reaches the server only from an app with train8, in place of the kitchen\'s own items and plans', () => {
  assert.ok(talk.validInput(household()));
  assert.equal(household().kitchen.currency, 'GBP');
  assert.ok(talk.validInput(household({ kitchen: { ...household().kitchen, buying: 'few', budget: 40 } })));
  assert.equal(talk.validInput(household({ caps: T7 })), null);
  const both = household();
  both.kitchen.items = fixture.train7.request.kitchen.items;
  assert.equal(talk.validInput(both), null);
  const noTargets = household();
  delete noTargets.kitchen;
  assert.equal(talk.validInput(noTargets), null);
  const uid = household();
  uid.household.partner.uid = 'abc';
  assert.equal(talk.validInput(uid), null);
  const weight = household();
  weight.household.partner.targets.bodyKg = 70;
  assert.equal(talk.validInput(weight), null);
  const twice = household();
  twice.household.kitchen[1].ref = 'k1';
  assert.equal(talk.validInput(twice), null);
  const odd = household();
  delete odd.household.kitchen[0].unit;
  assert.equal(talk.validInput(odd), null);
});

test('a household turn briefs the shared kitchen, and its guide brings the partner\'s summary, the refs and the uses', () => {
  const brief = JSON.stringify(talk.messageRequest(household()));
  assert.match(brief, /Household: kitchen and meal plan shared with Sam/);
  assert.match(brief, /Kitchen: 1 in the fridge, 1 in the freezer, 2 in the cupboard/);
  assert.ok(talk.messageRequest(household()).tools.some((t) => t.name === 'cooked'));
  assert.ok(!talk.messageRequest(seven()).tools.some((t) => t.name === 'cooked'));
  const asked = JSON.stringify(talk.messageRequest(household({ text: 'Make us a meal plan for next week.' })));
  assert.match(asked, /cook once, portion two ways/);
  assert.match(asked, /The partner \(Sam\), as of 2026-12-08: diet eats: Anything, pattern: Regular meal times, 3 meals a day, won't, can't or are allergic to: \\"Peanuts: allergic/);
  assert.match(asked, /targets 1800 kcal a day \(their last plan\), protein 80 to 105 g \(at least 70\)/);
  assert.match(asked, /k1 Chicken thighs: 600 g, use by 2026-12-11/);
  assert.match(asked, /s2 dinner 19:00 Chicken stir fry, makes 3, 610 kcal, 45 g protein a serving, cooks: you, portions: you 1.5 \(915 kcal, 67.5 g protein\)|portions: you 1.5 \(915 kcal, 68 g protein\)/);
  assert.match(asked, /s1 lunch 12:30 Chicken soup.*, cooked/);
  assert.match(asked, /2026-12-09 12:10 partner: 200 g Chicken thighs \(k1\) for Chicken soup/);
  assert.match(asked, /for them, 1800 for the partner, avoiding peanut/);
});

test('a household plan is answered with each person\'s totals, and cooked once a turn', async () => {
  const { turn, results } = await turnOf(household({ text: 'Plan next week for us, I cooked the stir fry.' }), [
    use('a', 'set_meal_plan', (({ type: _t, ...a }) => a)(sharedPlan())),
    use('b', 'cooked', { slot: 's2', uses: [{ item: 'k1', amount: 400 }, { item: 'k2', amount: 1 }] }),
    use('c', 'cooked', { slot: 's2' }),
    use('d', 'kitchen_use', { items: [{ item: 'k1', amount: 300 }] }),
  ]);
  assert.deepEqual(turn.types, ['set_meal_plan', 'cooked', 'kitchen_use']);
  const [plan, cooked, again, over] = results(1);
  assert.match(plan, /^Accepted\. Each person's servings a day: Mon 2026-12-14: you 2250 kcal \(target 2300\), protein 157 g \(135 to 201\), fat 70 g, fibre 31 g; partner 1688 kcal \(target 1800\), protein 118 g \(72 to 121\)/);
  assert.equal(cooked, 'Accepted. Chicken stir fry marked cooked. Left: Chicken thighs 200 g left; Onion 2 left.');
  assert.match(again, /^Refused: already_cooked \(marked cooked earlier in this turn/);
  assert.match(over, /^Accepted\. Left: Chicken thighs used up/);
});

test('a household plan refused for its shape says which part, so one more call fixes it', () => {
  const { planShapeHint } = require('./coach/kitchen.js');
  const plan = sharedPlan();
  assert.equal(planShapeHint(plan), null);
  const odd = JSON.parse(JSON.stringify(plan));
  odd.days[0].meals[0].portions.partner.servings = 0.7;
  assert.match(planShapeHint(odd), /^Greek yoghurt, oats and berries on 2026-12-14: portions is .* in quarters/);
  const cook = JSON.parse(JSON.stringify(plan));
  cook.days[0].meals[1].cook = 'everyone';
  assert.match(planShapeHint(cook), /cook is you, partner or both/);
  const ctx = { caps: T8, kitchen: fixture.train8.request.kitchen, household: fixture.train8.request.household, now: fixture.now };
  const got = talk.checkTurnReply({ message: 'Done.', actions: [odd] }, fixture.menu, fixture.now, ctx);
  assert.deepEqual(got.actions, ['shape']);
});

test('an app with train8 but in no household is offered nothing of a household\'s', () => {
  const lone = seven({ caps: T8 });
  assert.ok(talk.validInput(lone));
  const body = talk.messageRequest(lone);
  assert.ok(!body.tools.some((t) => t.name === 'cooked'));
  assert.deepEqual(body.tools.map((t) => t.name), talk.TOOLS8.map((t) => t.name));
  const asked = JSON.stringify(talk.messageRequest(seven({ caps: T8, text: 'Make me a meal plan for next week.' })));
  assert.doesNotMatch(asked, /cook once, portion two ways/);
  assert.equal(talk.messageRequest(lone).max_tokens, 8000);
  assert.equal(talk.messageRequest(household({ text: 'Make us a meal plan for next week.' })).max_tokens, 24000);
  assert.equal(talk.messageRequest(seven({ caps: T8, text: 'Make me a meal plan for next week.' })).max_tokens, 24000);
});

// ------------------------------------------------- children (train9)

const T9 = [...T8, 'train9'];
const nine = (more = {}) => ({ ...JSON.parse(JSON.stringify({ ...fixture.request, ...fixture.train9.request })), ...more });
const childPlan = () => fixture.cases.find((c) => c.name === 'a week of meals with a child who has a milk allergy (train9)').reply.actions[0];

test('children reach the server only from an app with train9, as age in months and what the parent recorded', () => {
  assert.ok(talk.validInput(nine()));
  assert.equal(talk.validInput(nine({ caps: T8 })), null);
  const born = nine();
  born.dependents[0].birthday = '2025-11-01';
  assert.equal(talk.validInput(born), null);
  const twice = nine();
  twice.dependents[1].ref = 'c1';
  assert.equal(talk.validInput(twice), null);
  const fifth = nine();
  fifth.dependents[0].ref = 'c5';
  assert.equal(talk.validInput(fifth), null);
  const partner = household();
  partner.household.partner.diet.dairyFree = true;
  assert.equal(talk.validInput(partner), null);
  assert.ok(talk.validInput({ ...partner, caps: T9 }));
  const stored = seven({ caps: T8 });
  stored.kitchen.plans = [JSON.parse(JSON.stringify(childPlan()))];
  delete stored.kitchen.plans[0].type;
  delete stored.kitchen.plans[0].why;
  for (const d of stored.kitchen.plans[0].days) for (const m of d.meals) delete m.steps && delete m.minutes;
  assert.equal(talk.validInput(stored), null);
  assert.ok(talk.validInput({ ...stored, caps: T9 }));
});

test('a turn with children offers their servings and brings their rules; one without offers neither', () => {
  const body = talk.messageRequest(nine());
  const plan = body.tools.find((t) => t.name === 'set_meal_plan');
  assert.ok(plan.input_schema.properties.days.items.properties.meals.items.properties.children);
  assert.match(plan.description, /childOnly: true/);
  const none = talk.messageRequest(nine({ dependents: undefined }));
  assert.ok(!none.tools.find((t) => t.name === 'set_meal_plan').input_schema.properties.days.items.properties.meals.items.properties.children);
  assert.deepEqual(none.system, body.system);
  const brief = JSON.stringify(body);
  assert.match(brief, /Children: c1 13 months, allergic to milk, 2 snacks a day; c2 60 months, not from the plan/);
  const asked = JSON.stringify(talk.messageRequest(nine({ text: 'Make us a meal plan for next week.' })));
  assert.match(asked, /Children they cook for/);
  assert.match(asked, /c1, 13 months, eats from the plan, 2 snacks a day: allergic to milk \(non-IgE, delayed\); ask them about \\"may contain\\" foods; soya allowed; main milk: oat drink, about 350 ml a day; takes Vitamin D drops; eats soft finger foods\./);
  assert.doesNotMatch(JSON.stringify(talk.messageRequest(seven({ caps: T9, text: 'Make me a meal plan for next week.' }))), /Children they cook for/);
});

test('a parent cutting out dairy is briefed, and their meals held milk-free', () => {
  const r = nine({ dependents: undefined, intake: { answers: [{ id: 'body.dairyFree', section: 'body', a: 'Yes', at: '2026-12-01' }] } });
  assert.match(JSON.stringify(talk.messageRequest(r)), /They cut out dairy for their baby: every meal they eat is milk-free/);
});

test('the words that refuse a child\'s meal are the fixture\'s, which the device holds too', () => {
  const c = require('./coach/children.js');
  const f = fixture.childFood;
  assert.deepEqual(f.milk, c.MILK);
  assert.deepEqual(f.soya, c.SOYA);
  assert.deepEqual(f.egg, c.EGG);
  assert.deepEqual(f.nut, c.NUT);
  assert.deepEqual(f.peanut, c.PEANUT);
  assert.deepEqual(f.sesame, c.SESAME);
  assert.deepEqual(f.synonyms, c.SYNONYMS);
  assert.deepEqual(f.plant, c.PLANT);
  assert.deepEqual(f.after, c.AFTER);
  assert.deepEqual(f.unverified, c.UNVERIFIED);
  assert.deepEqual(f.freeFrom, c.FREE_FROM);
  assert.deepEqual(f.underFive, c.UNDER_FIVE.map((r) => ({ words: r.words, before: r.before || [], after: r.after || [] })));
  assert.deepEqual(f.underSixteen, c.UNDER_SIXTEEN.map((r) => ({ words: r.words, before: r.before || [], after: r.after || [] })));
  const kid = { ageMonths: 13, allergies: [{ name: 'milk' }], soya: false };
  const no = (name) => c.childRefusal(name, kid)?.[0] ?? null;
  for (const name of ['Coconut milk', 'Cocoa butter', 'Butter beans', 'Butternut squash', 'Cream of tartar', 'Oat cream', 'Dairy-free cheese', 'Eggplant']) {
    assert.equal(no(name), null, name);
  }
  for (const name of ['Lactose-free milk', 'Goat\'s milk', 'Sheep milk yoghurt', 'Buttered toast', 'Crème fraîche', 'Parmesan', 'Whey protein', 'Soya yoghurt', 'Tofu']) {
    assert.equal(no(name), 'child_allergen', name);
  }
  for (const name of ['Whole almonds', 'Maple syrup', 'Chicken stock', 'Sausages', 'Orange juice', 'Swordfish steak']) assert.equal(no(name), 'child_food', name);
  for (const name of ['Ground almonds', 'Lemon juice', 'Sugar snap peas', 'Unsalted cashew butter']) assert.equal(no(name), null, name);
  assert.equal(no('Naan'), 'child_unverified');
  assert.equal(c.childRefusal('Naan', { ...kid, checked: ['naan'] }), null);
  assert.equal(c.childRefusal('Naan', { ageMonths: 13 }), null);
  assert.equal(c.childRefusal('Honey', { ageMonths: 72 }), null);
  assert.equal(c.childRefusal('Egg noodles', { ageMonths: 72, allergies: [{ name: 'egg' }] })?.[0], 'child_allergen');
  assert.equal(c.childRefusal('Sesame bagel', { ageMonths: 72, allergies: [{ name: 'sesame', aliases: ['tahini'] }] })?.[0], 'child_allergen');
  // An allergy by another name, or a plural, holds the same words.
  const as = (name, food) => c.childRefusal(food, { ageMonths: 72, allergies: [{ name }] })?.[0] ?? null;
  assert.equal(as('dairy', 'Butter'), 'child_allergen');
  assert.equal(as('Cow\'s milk', 'Butter'), 'child_allergen');
  assert.equal(as('eggs', 'Egg noodles'), 'child_allergen');
  assert.equal(as('soy', 'Tofu'), 'child_allergen');
  assert.equal(as('peanuts', 'Peanut butter'), 'child_allergen');
  assert.equal(as('nuts', 'Ground almonds'), 'child_allergen');
  assert.equal(as('tree nuts', 'Coconut milk'), null);
  assert.equal(as('nuts', 'Nutmeg'), null);
  for (const name of ['Cheesecake', 'Cheeseburger', 'Milkshake', 'Buttercream', 'Shortbread']) assert.equal(no(name), 'child_allergen', name);
  for (const name of ['Flatbread', 'Breadsticks']) assert.equal(no(name), 'child_unverified', name);
  assert.equal(c.childRefusal('Hummus with tahini', { ageMonths: 72, allergies: [{ name: 'sesame', aliases: ['tahini'] }] })?.[0], 'child_allergen');
});

test('a plan refused for an ingredient\'s shape names the ingredient', () => {
  const { planShapeHint } = require('./coach/kitchen.js');
  const odd = JSON.parse(JSON.stringify(childPlan()));
  odd.days[0].meals[1].ingredients[0] = { name: 'Chicken thighs', amount: 600, tbsp: 0, unit: 'g' };
  assert.equal(planShapeHint(odd), 'Chicken, rice and peas on 2026-12-14: ingredient Chicken thighs has tbsp, which an ingredient has not: only name, amount and unit');
  odd.days[0].meals[1].ingredients[0] = { name: 'Chicken thighs', amount: 6000, unit: 'g' };
  assert.match(planShapeHint(odd), /Chicken thighs is 6000 g, over 5000: give it as items/);
  odd.days[0].meals[1].ingredients[0] = { name: 'Chicken thighs', amount: 600, unit: 'cup' };
  assert.match(planShapeHint(odd), /ingredient Chicken thighs is \{name, amount above 0 to 5000/);
});

test('a week of meals with a child runs at effort low; the refusal lists every failure, and a milk term on a plant milk says why', () => {
  const asked = nine({ text: 'Make us a meal plan for next week.' });
  assert.equal(talk.messageRequest(asked).output_config.effort, 'low');
  assert.equal(talk.messageRequest(asked).max_tokens, 32000);
  assert.equal(talk.messageRequest(seven({ caps: T9, text: 'Make me a meal plan for next week.' })).output_config.effort, 'medium');
  const { kitchenRefusal } = require('./coach/kitchen.js');
  const plan = JSON.parse(JSON.stringify(childPlan()));
  const meal = plan.days[0].meals.find((m) => m.leftover == null && (m.children?.c1 ?? 0) > 0);
  meal.ingredients.push({ name: 'Butter', amount: 10, unit: 'g' }, { name: 'Cheddar', amount: 40, unit: 'g' });
  const [code, hint] = kitchenRefusal(plan, new Date(Date.UTC(2026, 11, 13)), asked);
  assert.equal(code, 'child_allergen');
  assert.match(hint, /^2 to fix: Butter on .* \| Cheddar on /);
  const milky = JSON.parse(JSON.stringify(childPlan()));
  milky.avoid = ['milk'];
  milky.days[0].meals.find((m) => m.leftover == null).ingredients.push({ name: 'Coconut milk', amount: 200, unit: 'ml' });
  assert.match(kitchenRefusal(milky, new Date(Date.UTC(2026, 11, 13)), asked)[1], /Coconut milk on .* holds "milk": .* the one avoid term "cow's milk"/);
});

// ------------------------------------------------- a cooked batch (train10)

const T10 = [...T9, 'train10'];
const chilli = {
  name: 'Chilli, 8 Dec', unit: 'g', per100: { kcal: 95, proteinG: 8 }, serving: 350, pack: 2100, source: 'estimate',
  batch: { madeG: 2100, servings: 6, items: [{ name: 'Beef mince', amount: 500, unit: 'g' }, { name: 'Kidney beans', amount: 240, unit: 'g' }] },
};
const ten = (more = {}) => {
  const r = JSON.parse(JSON.stringify({ ...fixture.request, ...f3.request, ...fixture.train9.request, caps: T10, text: 'What did I have this week?' }));
  delete r.dependents;
  r.food.foods.push(JSON.parse(JSON.stringify(chilli)));
  return { ...r, ...more };
};

test('a batch reaches the server, and save_batch is offered and kept, only from an app with train10', async () => {
  assert.ok(talk.validInput(ten()));
  assert.equal(talk.validInput(ten({ caps: T9 })), null);
  const neither = ten();
  delete neither.food.foods[1].batch.madeG;
  delete neither.food.foods[1].batch.servings;
  assert.equal(talk.validInput(neither), null);
  const plain = ten({ caps: T9 });
  delete plain.food.foods[1].batch;
  const old = talk.messageRequest(plain);
  const now = talk.messageRequest(ten());
  assert.ok(!old.tools.some((t) => t.name === 'save_batch'));
  assert.ok(now.tools.some((t) => t.name === 'save_batch'));
  assert.deepEqual(now.system, old.system);
  const brief = JSON.stringify(now);
  assert.match(brief, /Chilli, 8 Dec, a batch they cooked, per 100 g: 95 kcal, 8 g protein, made 2100 g in 6 servings of 350 g/);
  const pot = { name: 'Soup, 9 Dec', items: [{ name: 'Lentils', amount: 200, unit: 'g', nutrients: { kcal: 700, proteinG: 48, carbG: 100, fatG: 3, fibreG: 22 } }], servings: 4 };
  const refused = talk.checkTurnReply({ message: 'Saved.', actions: [{ type: 'save_batch', ...pot }] }, fixture.menu, fixture.now, { caps: T9, food: FoodState.of(plain) });
  assert.deepEqual(refused.actions, ['needs_update']);
  const { turn, results } = await turnOf(ten(), [
    use('a', 'save_batch', pot),
    use('b', 'log_meal', { day: ten().now.date, text: 'Soup', items: [{ food: 'Soup, 9 Dec', amount: 300, unit: 'g' }] }),
    use('c', 'log_meal', { day: ten().now.date, text: 'Soup', items: [{ food: 'Soup, 9 Dec', amount: 1, unit: 'serving' }] }),
  ]);
  assert.deepEqual(turn.types, ['save_batch', 'log_meal']);
  assert.match(results(1)[0], /^Accepted\. Saved per serving: 175 kcal, 12 g protein/);
  assert.match(results(1)[1], /^Refused: unit \(Soup, 9 Dec: it made 4 servings and has no weight: log it by serving or pack; ask what the whole batch weighed/);
  assert.match(results(1)[2], /^Accepted\. This meal, part or all an estimate: 175 kcal, 12 g protein/);
});

// ------------------------------------------------------ mood (train11)

const eleven = (more = {}) => ({ ...JSON.parse(JSON.stringify({ ...fixture.request, ...fixture.train11.request })), ...more });

test('mood reaches the server only from an app with train11, as each day\'s numbers and vocabulary ids', () => {
  assert.ok(talk.validInput(eleven()));
  assert.equal(talk.validInput(eleven({ caps: fixture.train11.request.caps.filter((c) => c !== 'train11') })), null);
  const changed = (edit) => {
    const r = eleven();
    edit(r.mood.days[0], r);
    return talk.validInput(r);
  };
  assert.equal(changed((d) => { d.at = '09:10'; }), null);
  assert.equal(changed((d) => { d.about = ['work']; }), null);
  assert.equal(changed((d) => { d.pleasantness = 1.2; }), null);
  assert.equal(changed((d) => { d.prompted = 2; }), null);
  assert.equal(changed((d) => { d.logs = 0; }), null);
  assert.equal(changed((d) => { d.words = ['habit:vice1']; }), null);
  assert.equal(changed((d) => { d.words = ['a', 'b', 'c', 'd']; }), null);
  assert.equal(changed((d, r) => { r.mood.days[1].date = d.date; }), null);
  assert.equal(changed((d, r) => { r.mood.days = Array.from({ length: 15 }, (_, i) => ({ ...d, date: `2026-11-${String(10 + i).padStart(2, '0')}` })); }), null);
  assert.ok(changed((d) => { delete d.pleasantness; delete d.energy; d.words = []; }));
});

test('mood shows in the brief as how they felt, and as not shared only to an app that could share it', () => {
  const brief = JSON.stringify(talk.messageRequest(eleven()));
  assert.match(brief, /How they felt, the days they logged a mood in the last 14 /);
  assert.match(brief, /Mon 2026-12-07: 2 logs, pleasantness -0\.3, energy -0\.65, most picked: flat, 50% asked for by the app/);
  assert.match(brief, /Tue 2026-12-08: 2 logs, pleasantness -0\.29, energy 0\.41, most picked: anxious, content, 50% asked for by the app/);
  assert.match(JSON.stringify(talk.messageRequest(eleven({ mood: undefined }))), /Not shared with you: [^.]*mood\./);
  assert.doesNotMatch(JSON.stringify(talk.messageRequest(fixture.request)), /Not shared with you: [^.]*mood/);
  assert.equal(talk.logFields(eleven(), { reason: 'ok' }).mood, true);
  assert.equal(talk.logFields(fixture.request, { reason: 'ok' }).mood, false);
  assert.ok(!JSON.stringify(talk.logFields(eleven(), { reason: 'ok' })).includes('anxious'));
});
