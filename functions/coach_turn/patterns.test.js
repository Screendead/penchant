'use strict';

// General talk's M6 tools: marking dates, Call it guesses, and pattern, description and letter cards. A fake model;
// no API calls.

const test = require('node:test');
const assert = require('node:assert');
const { coachTurn } = require('./turn.js');
const { SPECIALISTS, VARIANTS } = require('./abilities.js');
const catalogue = require('./catalogue.js');

const NOW = Date.UTC(2026, 11, 19, 12, 0, 0); // a Saturday; this week's Monday is 2026-12-14
const TURN = '0b9a3c1e-5f2d-4c7a-9e1b-2d3f4a5b6c7d';
const M3_CAPS = ['coach1', 'block.review', 'block.confirm', 'block.link', 'block.replies'];
const SWITCH_CAPS = [...M3_CAPS, 'block.meal', 'block.aim', 'block.planPreview', 'block.sessionPreview', 'block.progress', 'route.training', 'route.food'];
const MEAL_CAPS = [...SWITCH_CAPS, 'meals1', 'block.mealDays'];
// What a rebuild phone sends today: the pattern blocks, no action cap.
const BLOCK_CAPS = [...M3_CAPS, 'block.finding', 'block.description', 'block.letter', 'block.moment'];
const M6_CAPS = [...BLOCK_CAPS, 'patterns1'];

function fakeDb(docs) {
  const store = new Map(Object.entries(docs));
  const docRef = (key) => ({
    key,
    async get() {
      const data = store.get(key);
      return { exists: data !== undefined, data: () => data, get: (f) => data?.[f] };
    },
  });
  return {
    collection: (c) => ({ doc: (id) => docRef(`${c}/${id}`) }),
    async runTransaction(fn) {
      return fn({ get: (ref) => ref.get(), set: (ref, data) => store.set(ref.key, data) });
    },
  };
}

function fakeClient(replies) {
  const requests = [];
  return {
    requests,
    messages: {
      stream(req) {
        requests.push(structuredClone(req));
        const next = replies.shift();
        return { on() { return this; }, async finalMessage() { return { usage: { input_tokens: 1, output_tokens: 1 }, ...next }; } };
      },
    },
  };
}

const text = (t) => ({ stop_reason: 'end_turn', content: [{ type: 'text', text: t }] });
const uses = (...calls) => ({ stop_reason: 'tool_use', content: calls.map(([id, name, input]) => ({ type: 'tool_use', id, name, input })) });
const routed = (ability, domain) =>
  text(JSON.stringify({ ability, domain, sure: 'yes', short: false, clarify: [], clarifyQuestion: '', why_none: '' }));

const PARTS = {
  habits: { from: '2026-11-22', days: 28, habits: [{ n: 1, id: 'h-coffee', totals: [] }] },
  markers: [{ id: 'm1', day: '2026-07-20', name: 'New job' }],
  findings: [{ id: 'f1', text: 'Coffee is higher after short nights' }],
  descriptions: [{ id: 'd1', text: 'Stressed comes with 40% of your late wine' }],
  letters: [{ id: 'l1', from: '2026-01-01', to: '2026-12-19' }],
};
const MOMENTS = [
  { id: 'w1', kind: 'week card', ref: '2026-12-07' },
  { id: 'y1', kind: 'year card', ref: '2026' },
  { id: 'bad1', kind: 'week card', ref: '2026-12-08' },
  { id: 'bad2', kind: 'medal', ref: 'x' },
  { id: 'bad3', kind: 'year card', ref: '26' },
];

function data(extra = {}) {
  return {
    v: 1, caps: M6_CAPS, turnId: TURN, round: 0, ability: null, trigger: 'message', text: 'mark the day I started the new job',
    card: {
      now: NOW, timeZone: 'Europe/London', locale: 'en_GB', units: 'metric', country: 'GB', areas: ['habits', 'findings'],
      has: {}, habits: [{ n: 1, name: 'Coffee', unit: 'cups', archived: false }], needs: [], recent: [], hint: null,
    },
    parts: PARTS, carry: null, toolResults: [], ...extra,
  };
}

const verified = { uid: 'u1', token: { email_verified: true, firebase: { sign_in_provider: 'password' } } };
const consent = (areas) => ({ 'accountState/u1': { consent: { version: 1, areas, at: NOW } } });

async function run({ reqData = data(), replies = [], docs = consent(['habits', 'findings', 'food', 'training']) } = {}) {
  const client = fakeClient(replies);
  const result = await coachTurn(
    { auth: verified, app: {}, data: reqData, acceptsStreaming: false },
    { sendChunk: async () => {} },
    { db: fakeDb(docs), client, now: () => NOW, requireAppCheck: true, unauthenticated: () => new Error('no'), log: () => {} },
  );
  return { result, client };
}

const resultsOf = (r, i) => r.client.requests[i].messages.at(-1).content.map((x) => x.content);

test('a request without the new caps gets master\'s talk, byte for byte, whatever parts it sends', async () => {
  for (const caps of [M3_CAPS, SWITCH_CAPS, MEAL_CAPS]) {
    const r = await run({ reqData: data({ caps }), replies: [routed('talk', 'general'), text('Fine.')] });
    assert.equal(r.result.done.reason, 'ok');
    assert.deepEqual(r.client.requests[1].tools, SPECIALISTS.talk.tools);
    assert.deepEqual(r.client.requests[1].system.map((s) => s.text), SPECIALISTS.talk.system);
  }
  // The food and train variants' tools stay as they were for a phone that also sends the M6 caps.
  const food = await run({ reqData: data({ caps: [...SWITCH_CAPS, ...M6_CAPS] }), replies: [routed('talk', 'food'), text('Eggs.')] });
  assert.deepEqual(food.client.requests[1].tools, VARIANTS.food.tools);
});

test('a phone with the block caps but no ids sent, and no action cap, gets master\'s talk', async () => {
  const r = await run({ reqData: data({ caps: BLOCK_CAPS, parts: {} }), replies: [routed('talk', 'general'), text('Fine.')] });
  assert.deepEqual(r.client.requests[1].tools, SPECIALISTS.talk.tools);
});

test('the three actions take the catalogue\'s schemas, gated on patterns1 and block.confirm', async () => {
  const r = await run({ replies: [routed('talk', 'general'), text('Fine.')] });
  const tools = new Map(r.client.requests[1].tools.map((t) => [t.name, t]));
  for (const [name, id] of [['mark_date', 'marker.add'], ['unmark_date', 'marker.remove'], ['call_it', 'callIt.guess']]) {
    assert.deepEqual(tools.get(name).input_schema, catalogue.modelSchema(catalogue.entry(id).input), id);
    assert.ok(!tools.get(name).description.startsWith('Propose '), id);
  }
  const blocksOnly = await run({ reqData: data({ caps: BLOCK_CAPS }), replies: [routed('talk', 'general'), text('Fine.')] });
  assert.equal(blocksOnly.client.requests[1].tools.some((t) => t.name === 'mark_date'), false);

  const noConfirm = await run({
    reqData: data({ caps: M6_CAPS.filter((c) => c !== 'block.confirm') }),
    replies: [routed('talk', 'general'), uses(['a1', 'mark_date', { day: '2026-07-20', name: 'New job' }]), text('Sorry.')],
  });
  assert.deepEqual(noConfirm.result.done.reply.actions, []);
  assert.match(resultsOf(noConfirm, 2)[0], /^needs_update/);
});

test('marker.add and marker.remove: a real day, a name, ids only from what the phone sent', async () => {
  const r = await run({ replies: [routed('talk', 'general'), uses(
    ['a1', 'mark_date', { day: '2026-07-20', name: 'New job' }],
    ['a2', 'mark_date', { day: '2026-02-30', name: 'New job' }],
    ['a3', 'mark_date', { day: '2026-07-20', name: '  ' }],
    ['a4', 'mark_date', { day: '2026-07-20', name: 'Quit', habitId: 'h-wine' }],
    ['a5', 'mark_date', { day: '2026-07-20', name: 'Quit', habitId: 'h-coffee' }],
    ['a6', 'unmark_date', { markerId: 'm9' }],
    ['a7', 'unmark_date', { markerId: 'm1' }],
    ['a8', 'mark_date', { day: '2026-07-20', name: 'x'.repeat(61) }],
  ), text('Marked?')] });
  assert.deepEqual(r.result.done.reply.actions, [
    { tool: 'marker.add', input: { day: '2026-07-20', name: 'New job' } },
    { tool: 'marker.add', input: { day: '2026-07-20', name: 'Quit', habitId: 'h-coffee' } },
    { tool: 'marker.remove', input: { markerId: 'm1' } },
  ]);
  assert.deepEqual(resultsOf(r, 2), [
    'proposed: the person confirms it on a card', 'refused: shape', 'refused: shape', 'refused: unknown_habit',
    'proposed: the person confirms it on a card', 'refused: gone', 'proposed: the person confirms it on a card', 'refused: long',
  ]);
});

test('callIt.guess: this week\'s Monday, low at or under high, a habit the phone sent', async () => {
  const guess = (extra) => ({ week: '2026-12-14', habitId: 'h-coffee', low: 8, high: 12, ...extra });
  const r = await run({ reqData: data({ text: 'about 10 coffees this week' }), replies: [routed('talk', 'general'), uses(
    ['c1', 'call_it', guess()],
    ['c2', 'call_it', guess({ week: '2026-12-15' })],
    ['c3', 'call_it', guess({ week: '2026-12-07' })],
    ['c4', 'call_it', guess({ low: 12, high: 8 })],
    ['c5', 'call_it', guess({ habitId: 'h-wine' })],
    ['c6', 'call_it', guess({ low: -1 })],
  ), text('Called.')] });
  assert.deepEqual(r.result.done.reply.actions, [{ tool: 'callIt.guess', input: guess() }]);
  assert.deepEqual(resultsOf(r, 2), [
    'proposed: the person confirms it on a card', 'refused: week_start', 'refused: closed', 'refused: range',
    'refused: unknown_habit', 'refused: range',
  ]);
});

test('show_block: a finding, a description and a letter by id, each needing its cap and its part; figures are the phone\'s', async () => {
  const r = await run({ reqData: data({ text: 'why is my coffee up' }), replies: [routed('talk', 'general'), uses(
    ['b1', 'show_block', { kind: 'finding', id: 'f1' }],
    ['b2', 'show_block', { kind: 'finding', id: 'f2' }],
    ['b3', 'show_block', { kind: 'description', id: 'd1' }],
    ['b4', 'show_block', { kind: 'letter', id: 'l1' }],
    ['b5', 'show_block', { kind: 'moment', id: '2026-12-07' }],
  ), text('Short nights.')] });
  const tool = r.client.requests[1].tools.find((t) => t.name === 'show_block');
  assert.deepEqual(tool.input_schema.properties.kind.enum, ['finding', 'description', 'letter']);
  assert.deepEqual(r.result.done.reply.blocks, [
    { type: 'finding', id: 'b1', alt: 'A pattern.', findingId: 'f1' },
    { type: 'description', id: 'b2', alt: 'Description, not a finding: Stressed comes with 40% of your late wine', text: 'Stressed comes with 40% of your late wine' },
    { type: 'letter', id: 'b3', alt: 'A letter.', letterId: 'l1' },
  ]);
  const results = resultsOf(r, 2);
  assert.match(results[1], /parts\.findings/);
  assert.match(results[4], /not a block this coach shows/);

  // Only kinds with both their cap and their part are offered.
  const some = await run({
    reqData: data({ caps: [...M3_CAPS, 'block.finding', 'block.letter'], parts: { findings: PARTS.findings, descriptions: PARTS.descriptions } }),
    replies: [routed('talk', 'general'), text('Fine.')],
  });
  const offered = some.client.requests[1].tools.find((t) => t.name === 'show_block');
  assert.deepEqual(offered.input_schema.properties.kind.enum, ['finding']);
});

test('a later round keeps the tools and checks ids against the parts round 0 sent', async () => {
  const first = await run({ replies: [routed('talk', 'general'), uses(['l1', 'look_up', { part: 'habits', range: { days: 7 } }])] });
  assert.equal(first.result.type, 'need');
  const next = data({
    round: 1, ability: 'talk', carry: first.result.carry, parts: {},
    toolResults: [{ id: 'l1', tool: 'look_up', output: { habits: [] }, areas: ['habits'] }],
  });
  const r = await run({ reqData: next, replies: [
    uses(['b1', 'show_block', { kind: 'finding', id: 'f1' }], ['c1', 'call_it', { week: '2026-12-14', habitId: 'h-coffee', low: 10, high: 10 }]),
    text('Here.'),
  ] });
  assert.deepEqual(r.client.requests[0].tools, first.client.requests[1].tools);
  assert.deepEqual(r.result.done.reply.blocks, [{ type: 'finding', id: 'b1', alt: 'A pattern.', findingId: 'f1' }]);
  assert.deepEqual(r.result.done.reply.actions.map((a) => a.tool), ['callIt.guess']);
});

test('the new parts are accepted and draw on the habits area', async () => {
  const card = { ...data().card, habits: null, areas: ['findings'] };
  for (const part of ['markers', 'descriptions', 'letters']) {
    const reqData = data({ card, parts: { [part]: PARTS[part] } });
    const noHabits = await run({ reqData, replies: [routed('talk', 'general')], docs: consent(['findings']) });
    assert.equal(noHabits.result.done.reason, 'areaMissing', part);
  }
  const ok = await run({ reqData: data({ card, parts: { findings: PARTS.findings } }), replies: [routed('talk', 'general'), text('Fine.')], docs: consent(['findings']) });
  assert.equal(ok.result.done.reason, 'ok');
});

test('show_block moment: a week or year card from parts.moments, only with block.moment and the part', async () => {
  const withMoments = data({ parts: { ...PARTS, moments: MOMENTS } });
  const r = await run({ reqData: withMoments, replies: [routed('talk', 'general'), uses(
    ['b1', 'show_block', { kind: 'moment', id: 'w1' }],
    ['b2', 'show_block', { kind: 'moment', id: 'y1' }],
    ['b3', 'show_block', { kind: 'moment', id: 'bad1' }],
    ['b4', 'show_block', { kind: 'moment', id: 'bad2' }],
    ['b5', 'show_block', { kind: 'moment', id: 'nope' }],
  ), text('Here.')] });
  const tool = r.client.requests[1].tools.find((t) => t.name === 'show_block');
  assert.deepEqual(tool.input_schema.properties.kind.enum, ['finding', 'description', 'letter', 'moment']);
  assert.deepEqual(r.result.done.reply.blocks, [
    { type: 'moment', id: 'b1', alt: 'A week card.', kind: 'week card', ref: '2026-12-07' },
    { type: 'moment', id: 'b2', alt: 'A year card.', kind: 'year card', ref: '2026' },
  ]);

  // The part without the cap, or the cap without the part: no moment tool.
  const noCap = await run({ reqData: data({ caps: [...M3_CAPS, 'block.letter'], parts: { ...PARTS, moments: MOMENTS } }), replies: [routed('talk', 'general'), text('Fine.')] });
  assert.deepEqual(noCap.client.requests[1].tools.find((t) => t.name === 'show_block').input_schema.properties.kind.enum, ['letter']);
  const noPart = await run({ reqData: data({ parts: { ...PARTS, moments: [MOMENTS[2], MOMENTS[3]] } }), replies: [routed('talk', 'general'), text('Fine.')] });
  assert.ok(!noPart.client.requests[1].tools.find((t) => t.name === 'show_block').input_schema.properties.kind.enum.includes('moment'));
  const onlyMoments = await run({ reqData: data({ parts: { moments: MOMENTS } }), replies: [routed('talk', 'general'), text('Fine.')] });
  assert.deepEqual(onlyMoments.client.requests[1].tools.find((t) => t.name === 'show_block').input_schema.properties.kind.enum, ['moment']);
  assert.equal(onlyMoments.result.done.reason, 'ok');
});
