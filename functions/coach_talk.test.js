'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const fixture = require('./coach_talk_fixture.json');
const talk = require('./coach_talk.js');
const { PARTS } = require('./coach/brief.js');
const { EVIDENCE, GUIDES, READS, askedFor, preload, sectionsOf } = require('./coach/guides.js');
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

test('the tools and system prompt are byte-identical for every turn of a model', () => {
  const prefix = (input) => JSON.stringify([talk.messageRequest(input).system, talk.messageRequest(input).tools]);
  for (const input of turns()) assert.equal(prefix(input), prefix(request()));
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
  for (const [name, g] of Object.entries(GUIDES)) {
    assert.ok(g.rules.length > 100, name);
    assert.ok(talk.SYSTEM.includes(`- ${name}: ${g.when}`), name);
    for (const part of g.data || []) assert.ok(Object.hasOwn(PARTS, part), `${name}: ${part}`);
    for (const input of turns()) for (const id of sectionsOf(name, input)) assert.ok(EVIDENCE.has(id), `${name}: ${id}`);
  }
  const files = fs.readdirSync(path.join(__dirname, 'coach', 'guides')).map((f) => path.parse(f).name);
  assert.deepEqual(files.sort(), Object.keys(GUIDES).sort());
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
      'set_week', 'move_session', 'skip_session', 'swap_exercise', 'adjust_dose', 'log_meal', 'remember', 'forget',
      'ask_intake', 'commend', 'weekly_verdict', 'write_off_owed', 'suggest_purchase', 'schedule_check_in', 'notify',
      'credit_workout', 'commit',
      'set_block', 'record_retest',
      'end_session', 'decide',
    ],
  );
  for (const a of union) assert.equal(a.additionalProperties, false);
});

test('the tools are one per action the model may take, and the reads, standing alone', () => {
  const names = talk.TOOLS.map((t) => t.name);
  assert.ok(!names.includes('schedule_check_in'));
  const actions = talk.REPLY_SCHEMA.properties.actions.items.anyOf.map((a) => a.properties.type.const);
  assert.deepEqual(names, [...actions.filter((t) => t !== 'schedule_check_in'), ...READS]);
  for (const t of talk.TOOLS) {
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
});

// A client that answers each call with the next of [replies], keeping what
// it was sent.
function scripted(replies) {
  const sent = [];
  return {
    sent,
    messages: {
      create: async (body) => {
        sent.push(JSON.parse(JSON.stringify(body)));
        const next = replies.shift();
        if (next instanceof Error) throw next;
        return next;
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
    (r) => { r.caps = Array(9).fill('x'); },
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
  const create = client.messages.create;
  client.messages.create = (body, options) => {
    timeouts.push(options.timeout);
    return create(body);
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
