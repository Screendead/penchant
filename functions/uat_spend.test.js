'use strict';

const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const { CeilingError, SpendMeter, costOf, metered } = require('./uat_spend.js');

function meterIn(cap) {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'uat-spend-'));
  return new SpendMeter({ file: path.join(dir, 'spend.json'), cap, log: () => {} });
}

const usage = { input_tokens: 1000, output_tokens: 100 };

function fakeClient() {
  return {
    messages: {
      create: async (body) => ({ model: body.model, usage }),
      stream: (body) => ({ finalMessage: async () => ({ model: body.model, usage }), signal: 'kept' }),
    },
  };
}

test('an unknown model is priced, never free', () => {
  assert.ok(costOf(usage, 'claude-unknown') > 0);
  assert.ok(costOf(usage, 'claude-unknown') >= costOf(usage, 'claude-sonnet-5-5'));
});

test('create and stream record per callable into the file', async () => {
  const meter = meterIn(15);
  const client = metered(fakeClient(), 'readNote', meter);
  await client.messages.create({ model: 'claude-haiku-5-5' });
  const stream = client.messages.stream({ model: 'claude-opus-5-5' });
  assert.strictEqual(stream.signal, 'kept');
  await stream.finalMessage();
  await stream.finalMessage();
  const state = meter.read();
  assert.strictEqual(state.calls, 2);
  assert.strictEqual(state.byCallable.readNote.calls, 2);
  assert.strictEqual(state.byCallable.readNote.inputTokens, 2000);
  const expected = costOf(usage, 'claude-haiku-5-5') + costOf(usage, 'claude-opus-5-5');
  assert.ok(Math.abs(state.totalUsd - expected) < 1e-12);
});

test('refuses at the ceiling before calling', async () => {
  const meter = meterIn(0.0001);
  let calls = 0;
  const inner = fakeClient();
  const counting = { messages: { create: async (b) => { calls++; return inner.messages.create(b); }, stream: inner.messages.stream } };
  const client = metered(counting, 'coachTalk', meter);
  await client.messages.create({ model: 'claude-opus-5-5' });
  assert.throws(() => client.messages.create({ model: 'claude-opus-5-5' }), CeilingError);
  assert.throws(() => client.messages.stream({ model: 'claude-opus-5-5' }), CeilingError);
  assert.strictEqual(calls, 1);
});

test('a corrupt spend file refuses rather than resetting', () => {
  const meter = meterIn(15);
  fs.writeFileSync(meter.file, 'not json');
  assert.throws(() => meter.check('askJournal'), CeilingError);
});
