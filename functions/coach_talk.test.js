'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const fixture = require('./coach_talk_fixture.json');
const talk = require('./coach_talk.js');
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
  }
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
  assert.deepEqual(talk.checkTurnReply(reply, fixture.menu, fixture.now, live()).actions, [null]);
  const blank = { message: 'Stop.', actions: [{ type: 'end_session' }] };
  assert.deepEqual(talk.checkTurnReply(blank, fixture.menu, fixture.now, live()).actions, ['shape']);
});

test('checkTurnReply gives the fixture\'s outcome for every case', () => {
  for (const c of fixture.cases) {
    const got = talk.checkTurnReply(c.reply, fixture.menu, fixture.now);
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
      'ask_intake', 'commend', 'weekly_verdict', 'write_off_owed', 'suggest_purchase', 'schedule_check_in',
      'end_session',
    ],
  );
  for (const a of union) assert.equal(a.additionalProperties, false);
});

test('coachTalk returns the reply and counts what the checks refused', async () => {
  const reply = { message: 'Owed, not excused.', actions: [{ type: 'skip_session', session: '2026-12-09/1', owed: true, why: 'Tired is not ill.' }, { type: 'dance' }] };
  const client = { messages: { create: async () => ({ stop_reason: 'end_turn', content: [{ type: 'text', text: JSON.stringify(reply) }] }) } };
  const turn = await talk.coachTalk(client, request());
  assert.equal(turn.reason, 'ok');
  assert.deepEqual(turn.reply, reply);
  assert.deepEqual(turn.types, ['skip_session', 'dance']);
  assert.equal(turn.refused, 1);
});

test('coachTalk never throws', async () => {
  const failing = { messages: { create: async () => { throw new Error('down'); } } };
  assert.deepEqual(await talk.coachTalk(failing, request()), { reason: 'api_error' });
  const bad = { messages: { create: async () => ({ stop_reason: 'end_turn', content: [{ type: 'text', text: '{' }] }) } };
  assert.deepEqual(await talk.coachTalk(bad, request()), { reason: 'bad_json' });
});
