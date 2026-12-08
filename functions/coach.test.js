'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');

const fixture = require('./coach_fixture.json');
const coach = require('./coach.js');

const ask = () => JSON.parse(JSON.stringify(fixture.payload));
const week = () => {
  const p = ask();
  p.mode = 'week';
  delete p.question;
  return p;
};

test('the lists equal the fixture the device test reads', () => {
  assert.deepEqual(coach.RED_FLAG_TERMS, fixture.redFlagTerms);
  assert.deepEqual(coach.DENIED_TERMS, fixture.deniedTerms);
  assert.deepEqual(coach.OFF_MENU_TERMS, fixture.offMenuTerms);
  assert.deepEqual(coach.NUMBER_WORDS, fixture.numberWords);
  assert.deepEqual(coach.EXERCISES, fixture.exercises);
  assert.deepEqual(coach.CARDIO, fixture.cardio);
});

test('validInput copies the known fields and nothing else', () => {
  assert.deepEqual(coach.validInput(ask()), fixture.payload);
  const extra = ask();
  extra.uid = 'someone';
  extra.plan.bodyKg = 80;
  extra.logs[0].id = 'abc';
  assert.deepEqual(coach.validInput(extra), fixture.payload);
});

test('validInput takes Health only in its own shape', () => {
  const health = {
    hrvMs: { thisWeek: '48', lastWeek: null },
    restingHr: { thisWeek: '61', lastWeek: '63' },
    sleepHours: { thisWeek: '7.1', lastWeek: '6.4' },
    vo2Max: { last4Weeks: '34.2', previous4Weeks: null },
  };
  assert.deepEqual(coach.validInput({ ...week(), health }).health, health);
  for (const bad of [
    { ...health, hrvMs: { thisWeek: 48, lastWeek: null } },
    { ...health, vo2Max: { last4Weeks: '34.25', previous4Weeks: null } },
    { hrvMs: health.hrvMs },
    'all of it',
  ]) {
    assert.equal(coach.validInput({ ...week(), health: bad }), null);
  }
});

test('validInput refuses a request out of its mode or bounds', () => {
  const withQuestion = { ...week(), question: 'Why?' };
  const noQuestion = ask();
  delete noQuestion.question;
  const unknownMove = ask();
  unknownMove.menu.exercises.push('Bench press');
  const longNote = ask();
  longNote.logs[0].note = 'x'.repeat(501);
  for (const bad of [withQuestion, noQuestion, unknownMove, longNote, { ...ask(), mode: 'chat' }, null]) {
    assert.equal(coach.validInput(bad), null);
  }
});

test('red-flag terms read each fixture case', () => {
  for (const { text, flag } of fixture.redFlagCases) {
    assert.equal(coach.firstTerm(text, coach.RED_FLAG_TERMS) !== null, flag, text);
  }
});

test('redFlagIn reads the question, the notes and a recorded warning sign', () => {
  assert.equal(coach.redFlagIn(coach.validInput(ask())), false);
  const q = ask();
  q.question = 'Is chest pain on the hill normal?';
  assert.equal(coach.redFlagIn(coach.validInput(q)), true);
  const note = week();
  note.logs[1].note = 'Got palpitations walking home.';
  assert.equal(coach.redFlagIn(coach.validInput(note)), true);
  const sign = week();
  sign.logs[0].after = 'warningSign';
  assert.equal(coach.redFlagIn(coach.validInput(sign)), true);
});

test('checkReply gives each fixture case its reason', () => {
  for (const { mode, question, reply, expect } of fixture.checkCases) {
    const data = mode === 'week' ? week() : ask();
    if (question !== undefined) data.question = question;
    const input = coach.validInput(data);
    assert.equal(coach.checkReply(reply, input), expect, JSON.stringify(reply));
  }
});

test('messageRequest caches the fixed system prompt and keeps the schema fixed per mode', () => {
  const a = coach.messageRequest(coach.validInput(ask()));
  const other = ask();
  other.menu.exercises = ['Push-up'];
  const b = coach.messageRequest(coach.validInput(other));
  assert.equal(a.model, 'claude-sonnet-5-5');
  assert.deepEqual(a.thinking, { type: 'between_tools' });
  assert.equal(a.output_config.effort, 'low');
  assert.deepEqual(a.system, [{ type: 'text', text: coach.SYSTEM, cache_control: { type: 'ephemeral' } }]);
  assert.deepEqual(a.output_config, b.output_config);
  assert.deepEqual(Object.keys(coach.messageRequest(coach.validInput(week())).output_config.format.schema.properties), [
    'stop', 'wentWell', 'watch', 'focus', 'meal',
  ]);
});

function client(reply, { stopReason = 'end_turn', fail = false } = {}) {
  const calls = [];
  return {
    calls,
    messages: {
      async create(request) {
        calls.push(request);
        if (fail) throw new Error('down');
        return { stop_reason: stopReason, content: [{ type: 'text', text: JSON.stringify(reply) }] };
      },
    },
  };
}

test('coach answers a red flag without a model call', async () => {
  const q = ask();
  q.question = 'I fainted after the last set, should I carry on?';
  const c = client({});
  assert.deepEqual(await coach.coach(c, coach.validInput(q)), { reason: 'red_flag' });
  assert.equal(c.calls.length, 0);
});

test('coach returns a checked answer, or only why there is none', async () => {
  const input = coach.validInput(ask());
  const good = client({ stop: false, answer: ' Swap to the Goblet squat today. ', swapTo: 'Goblet squat' });
  assert.deepEqual(await coach.coach(good, input), {
    answer: 'Swap to the Goblet squat today.',
    swapTo: 'Goblet squat',
    reason: 'ok',
  });
  assert.deepEqual(await coach.coach(client({ stop: true, answer: '', swapTo: '' }), input), { reason: 'stop' });
  assert.deepEqual(await coach.coach(client({ stop: false, answer: 'Go swimming.', swapTo: '' }), input), {
    reason: 'off_menu:swim*',
  });
  assert.deepEqual(await coach.coach(client({}, { fail: true }), input), { reason: 'api_error' });
  assert.deepEqual(await coach.coach(client({}, { stopReason: 'refusal' }), input), { reason: 'refusal' });
  const w = coach.validInput(week());
  const note = { wentWell: 'You did Strength B.', watch: 'Wednesday was skipped.', focus: 'Keep it easy.', meal: '' };
  assert.deepEqual(await coach.coach(client({ stop: false, ...note }), w), { note, reason: 'ok' });
});
