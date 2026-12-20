'use strict';

const test = require('node:test');
const assert = require('node:assert');
const { coachLong, cutResult, validLong } = require('./long.js');
const { coachTurn, decodeCarry } = require('./turn.js');
const { logFields } = require('./log.js');

const NOW = Date.UTC(2026, 11, 21, 9, 0, 0);
const TURN = '1c2d3e4f-5a6b-4c7d-8e9f-0a1b2c3d4e5f';

function fakeDb(docs = {}) {
  const store = new Map(Object.entries(docs));
  const docRef = (key) => ({
    key,
    async get() {
      const data = store.get(key);
      return { exists: data !== undefined, data: () => data, get: (f) => data?.[f] };
    },
  });
  return {
    store,
    collection: (c) => ({ doc: (id) => docRef(`${c}/${id}`) }),
    async runTransaction(fn) {
      return fn({ get: (ref) => ref.get(), set: (ref, data) => store.set(ref.key, data) });
    },
  };
}

// Replies from a queue; every request recorded.
function fakeClient(replies) {
  const requests = [];
  return {
    requests,
    messages: {
      stream(req) {
        // A real request: every system block is non-empty text.
        assert.ok(req.system.length > 0 && req.system.every((b) => typeof b.text === 'string' && b.text.trim() !== ''));
        requests.push(structuredClone(req));
        const next = replies.shift();
        return {
          on() { return this; },
          async finalMessage() {
            if (next instanceof Error) throw next;
            return { usage: { input_tokens: 10, output_tokens: 5 }, ...next };
          },
        };
      },
    },
  };
}

const json = (o) => ({ stop_reason: 'end_turn', content: [{ type: 'text', text: JSON.stringify(o) }] });
const toolUse = (calls) => ({
  stop_reason: 'tool_use',
  content: calls.map(([id, name, input]) => ({ type: 'tool_use', id, name, input })),
});

function card(extra = {}) {
  return {
    now: NOW, timeZone: 'Europe/London', locale: 'en_GB', units: 'metric', country: 'GB', areas: ['habits', 'notes'],
    has: {}, habits: [{ n: 1, name: 'Wine', unit: 'glasses', archived: false }, { n: 2, name: 'Vape 2', unit: 'puffs', archived: false }],
    needs: [], recent: [], hint: null, ...extra,
  };
}

function data(extra = {}) {
  return {
    v: 1, caps: ['coach1', 'block.table'], turnId: TURN, round: 0, ability: 'look', trigger: 'message',
    text: 'What changed in October?', card: card(), parts: {}, carry: null, toolResults: [], ...extra,
  };
}

const verified = { uid: 'u1', token: { email_verified: true, firebase: { sign_in_provider: 'password' } } };
const consent = (areas = ['habits', 'notes']) => ({ 'accountState/u1': { consent: { version: 1, areas, at: NOW } } });

async function run({ fn = coachLong, reqData = data(), replies = [], docs = consent(), auth = verified } = {}) {
  const db = fakeDb(docs);
  const client = replies === null ? null : fakeClient(replies);
  const chunks = [];
  const logs = [];
  const result = await fn(
    { auth, app: {}, data: reqData, acceptsStreaming: true },
    { sendChunk: async (c) => chunks.push(c) },
    { db, client, now: () => NOW, requireAppCheck: true, unauthenticated: () => new Error('unauthenticated'), log: (f) => logs.push(f) },
  );
  return { result, db, client, chunks, logs };
}

const used = (db) => db.store.get('allowances/u1')?.used ?? 0;

// Every log line is only codes, counts and booleans: logFields passes it through unchanged.
function assertCodesOnly(logs) {
  for (const l of logs) assert.deepEqual(logFields(l), l);
}

function letterInput(extra = {}) {
  const months = ['Dec 2025', 'Jan 2026', 'Feb 2026', 'Mar 2026', 'Apr 2026', 'May 2026', 'Jun 2026', 'Jul 2026', 'Aug 2026']
    .map((m) => ({ month: m.replace('Dec', 'December').replace('Jan', 'January').replace('Feb', 'February').replace('Mar', 'March')
      .replace('Apr', 'April').replace('Jun', 'June').replace('Jul', 'July').replace('Aug', 'August'),
    habits: [{ habit: 'Wine', total: '12', entries: '8', days: '6' }] }));
  return {
    period: { from: '2025-12-22', to: '2026-12-21', months: 12, shortened: false },
    entries: [{ date: '2026-10-03', time: '20:15', habit: 'Wine', amount: '2', unit: 'glasses', tags: [] }],
    dayNotes: [],
    figures: {
      habits: [{ habit: 'Wine', unit: 'glasses', total: '96', entries: '61', days: '44' }],
      months,
      notes: { entryNotes: '0', dayNotes: '0', followUps: '0' },
      tags: [],
    },
    ...extra,
  };
}

const goodLetter = {
  sections: [
    { heading: 'Wine across the year', body: 'You logged 96 glasses of Wine over the year.' },
    { heading: 'Where it sat', body: 'Most entries came on 44 days.' },
    { heading: 'October', body: 'In October you logged Wine in the evening.' },
  ],
  toTest: [],
  quotes: [],
};

test('coachTurn still refuses the long abilities', async () => {
  for (const ability of ['look', 'letter', 'week']) {
    const { result } = await run({ fn: coachTurn, reqData: data({ ability }), replies: [] });
    assert.equal(result.done.reason, 'invalid');
  }
});

test('the shared gates run first', async () => {
  assert.equal((await run({ auth: { uid: 'u1', token: { email_verified: false, firebase: {} } } })).result.done.reason, 'unverified');
  assert.equal((await run({ reqData: data({ ability: null }) })).result.done.reason, 'invalid');
  assert.equal((await run({ reqData: data({ caps: [] }) })).result.done.reason, 'needsUpdate');
  assert.equal((await run({ replies: null })).result.done.reason, 'noKey');
  assert.equal((await run({ docs: {} })).result.done.reason, 'noConsent');
  const spent = { ...consent(), 'allowances/u1': { day: '2026-12-21', used: 195, turns: [] } };
  assert.equal((await run({ docs: spent })).result.done.reason, 'enough');
});

test('a 12-month letter on Opus, checked, charged 20, status only', async () => {
  const reqData = data({ ability: 'letter', text: null, parts: { letter: letterInput() } });
  const { result, client, chunks, db, logs } = await run({ reqData, replies: [json(goodLetter)] });
  assert.equal(result.done.reason, 'ok');
  assert.equal(result.done.ability, 'letter');
  assert.equal(result.done.reply.letter.sections.length, 3);
  assert.equal(result.done.reply.letter.withheld, 0);
  assert.match(result.done.reply.text, /^Wine across the year\nYou logged 96 glasses/);
  const req = client.requests[0];
  assert.equal(req.model, 'claude-opus-5-5');
  assert.equal(req.output_config.effort, 'medium');
  assert.equal(JSON.parse(req.messages[0].content).figures.months.length, 9);
  assert.equal(JSON.parse(req.messages[0].content).period.months, 12);
  assert.ok(chunks.every((c) => c.type === 'status'));
  assert.equal(used(db), 20);
  assertCodesOnly(logs);
  assert.equal(logs.at(-1).ability, 'letter');
});

test('a letter: periods, month rows and the Notes area', async () => {
  assert.ok(validLong(data({ ability: 'letter', parts: { letter: letterInput({ period: { ...letterInput().period, months: 'thisYear' } }) } })));
  assert.equal(validLong(data({ ability: 'letter', parts: { letter: letterInput({ period: { ...letterInput().period, months: 2 } }) } })), null);
  const bad = letterInput();
  bad.figures.months[8].habits[0].total = 'many';
  assert.equal(validLong(data({ ability: 'letter', parts: { letter: bad } })), null);
  const noted = letterInput({ dayNotes: [{ date: '2026-10-03', text: 'long day', tags: [] }] });
  const r = await run({ reqData: data({ ability: 'letter', parts: { letter: noted } }), docs: consent(['habits']) });
  assert.equal(r.result.done.reason, 'areaMissing');
});

test('a letter whose passages fail says which kinds, never what broke them', async () => {
  const broken = {
    ...goodLetter,
    sections: goodLetter.sections.map((s) => ({ ...s, body: 'You logged 97 glasses.' })),
  };
  const { result, db, logs } = await run({ reqData: data({ ability: 'letter', parts: { letter: letterInput() } }), replies: [json(broken)] });
  assert.equal(result.done.reason, 'other');
  assert.deepEqual(result.done.withheld, [0, 1, 2].map(() => ({ kind: 'section', reason: 'number' })));
  assert.equal(used(db), 0);
  assert.equal(logs.at(-1).check, 'too_few_sections');
  assertCodesOnly(logs);
});

function weekPart(extra = {}) {
  return {
    week: '2026-12-14',
    habits: [{ n: 1, total: '14', usual: '9', entries: '6', days: '5' }, { n: 2, total: '120', usual: null, entries: '30', days: '7' }],
    training: null, calls: [{ n: 1, guess: '10', actual: '14', score: '6' }], patterns: [], skipped: ['2026-12-07'],
    ...extra,
  };
}

test('the week: a verdict from the figures, sent back once on a broken rule, charged 4', async () => {
  const reqData = data({ ability: 'week', trigger: 'weekReady', text: null, parts: { week: weekPart() } });
  const replies = [
    json({ verdict: 'Heavier: 14 glasses, usually 8', text: 'You guessed 10.' }),
    json({
      verdict: 'Heavier: 14 glasses, usually 9',
      text: 'You guessed 10 and it came to 14. Vape 2 came to 120 puffs. 7 to 13 December was not graded: the app was not opened that week.',
    }),
  ];
  const { result, client, db, logs } = await run({ reqData, replies });
  assert.equal(result.done.reason, 'ok');
  assert.deepEqual(result.done.reply.week, {
    verdict: 'Heavier: 14 glasses, usually 9',
    text: 'You guessed 10 and it came to 14. Vape 2 came to 120 puffs. 7 to 13 December was not graded: the app was not opened that week.',
  });
  assert.equal(client.requests.length, 2);
  assert.equal(client.requests[0].output_config.effort, 'low');
  assert.match(client.requests[1].messages.at(-1).content, /\(number\)/);
  assert.doesNotMatch(client.requests[1].messages.at(-1).content, /8/);
  assert.equal(used(db), 4);
  assertCodesOnly(logs);
});

test('the week: refused twice is no reply; unknown habits and late Mondays are invalid', async () => {
  const bad = json({ verdict: 'Heavier: 15 glasses', text: 'Because of work.' });
  const reqData = data({ ability: 'week', text: null, parts: { week: weekPart() } });
  const { result, db } = await run({ reqData, replies: [bad, bad] });
  assert.equal(result.done.reason, 'other');
  assert.equal(used(db), 0);
  const c = card();
  assert.equal(validLong(data({ ability: 'week', parts: { week: weekPart({ habits: [{ n: 9, total: '1', usual: null, entries: '1', days: '1' }] }) } })), null);
  assert.equal(validLong(data({ ability: 'week', parts: { week: weekPart({ week: '2026-12-15' }) } })), null);
  assert.equal(validLong(data({ ability: 'week', parts: { week: weekPart({ skipped: ['2026-12-21'] }) } })), null);
  assert.equal(validLong(data({ ability: 'week', card: { ...c, habits: null }, parts: { week: weekPart() } })), null);
});

test('a proactive week read leaves the last quarter alone', async () => {
  const docs = { ...consent(), 'allowances/u1': { day: '2026-12-21', used: 150, turns: [] } };
  const proactive = data({ ability: 'week', trigger: 'weekReady', text: null, parts: { week: weekPart() } });
  assert.equal((await run({ reqData: proactive, docs })).result.done.reason, 'enough');
  const asked = { ...proactive, trigger: 'message' };
  const ok = json({ verdict: 'Heavier: 14 glasses, usually 9', text: 'You guessed 10.' });
  assert.equal((await run({ reqData: asked, docs, replies: [ok] })).result.done.reason, 'ok');
});

test('the look: queries go to the phone, rows come back cut, the finding is checked against the cells', async () => {
  const first = await run({ replies: [toolUse([['t1', 'run_queries', { queries: [{ id: 'q1', sql: 'SELECT month, total FROM x' }] }]])] });
  assert.equal(first.result.type, 'need');
  assert.equal(first.result.ability, 'look');
  assert.deepEqual(first.result.tools.map((t) => t.tool), ['run_queries']);
  assert.equal(first.client.requests[0].model, 'claude-opus-5-5');
  assert.equal(used(first.db), 0);

  const output = {
    results: [{ id: 'q1', columns: ['month', 'total'], rows: [['2026-09', 31], ['2026-10', 44.5]], more: false }],
  };
  const second = data({
    round: 1, carry: first.result.carry, toolResults: [{ id: 't1', tool: 'run_queries', output, areas: ['habits'] }],
  });
  const finding = { headline: 'October had 44.5 glasses of Wine.', body: 'September had 31.', rests_on: ['q1'] };
  const { result, client, db, logs } = await run({ reqData: second, replies: [toolUse([['t2', 'finding', finding]])] });
  assert.equal(result.done.reason, 'ok');
  assert.equal(result.done.ability, 'look');
  assert.deepEqual(result.done.reply.finding, { headline: finding.headline, body: finding.body, restsOn: ['q1'] });
  assert.deepEqual(result.done.reply.blocks, [{ type: 'table', id: 'b1', alt: 'The rows this rests on.', query: 'q1', maxRows: 20 }]);
  const sent = JSON.parse(client.requests[0].messages.at(-1).content[0].content);
  assert.deepEqual(sent.results[0].rows, [['2026-09', '31'], ['2026-10', '44.5']]);
  assert.equal(used(db), 10);
  assertCodesOnly([...first.logs, ...logs]);
});

test('the look: a finding with a figure no cell holds is sent back, then refused', async () => {
  const first = await run({ replies: [toolUse([['t1', 'run_queries', { queries: [{ id: 'q1', sql: 'SELECT 1' }] }]])] });
  const output = { results: [{ id: 'q1', columns: ['n'], rows: [['31']], more: false }] };
  const second = data({ round: 1, carry: first.result.carry, toolResults: [{ id: 't1', tool: 'run_queries', output, areas: ['habits'] }] });
  const caused = { headline: 'Work drove 31 glasses.', body: 'Because of work.', rests_on: ['q1'] };
  const wrong = { headline: 'There were 32 glasses.', body: 'That is all.', rests_on: ['q1'] };
  const { result, client, db } = await run({ reqData: second, replies: [toolUse([['t2', 'finding', caused]]), toolUse([['t3', 'finding', wrong]])] });
  assert.equal(result.done.reason, 'other');
  assert.match(client.requests[1].messages.at(-1).content[0].content, /^refused: cause;/);
  assert.equal(used(db), 0);
  const restsOnNothing = { headline: 'There were 31 glasses.', body: 'That is all.', rests_on: ['q9'] };
  const third = await run({ reqData: second, replies: [toolUse([['t2', 'finding', restsOnNothing]]), toolUse([['t3', 'finding', restsOnNothing]])] });
  assert.equal(third.result.done.reason, 'other');
  assert.equal(third.logs.at(-1).check, 'rests_on');
});

test('the look: a result is cut to 50 rows, 20 columns and 8,000 characters', () => {
  const columns = Array.from({ length: 25 }, (_, i) => `c${i}`);
  const rows = Array.from({ length: 80 }, (_, r) => columns.map((_, c) => (c === 0 ? 'x'.repeat(300) : r * c)));
  const cut = cutResult({ id: 'q1', columns, rows, more: false });
  assert.equal(cut.columns.length, 20);
  assert.ok(cut.rows.length <= 50);
  assert.ok(cut.rows.every((row) => row.length === 20 && row[0].length === 200));
  assert.ok(JSON.stringify({ columns: cut.columns, rows: cut.rows }).length <= 8000);
  assert.equal(cut.truncated, true);
  assert.deepEqual(cutResult({ id: 'q2', refused: 'area' }), { id: 'q2', refused: 'area' });
});

test('the look: the last round asks for the finding, and a carry from another ability is refused', async () => {
  const first = await run({ replies: [toolUse([['t1', 'run_queries', { queries: [{ id: 'q1', sql: 'SELECT 1' }] }]])] });
  const carry = decodeCarry(first.result.carry);
  const output = { results: [{ id: 'q1', columns: ['n'], rows: [['31']], more: false }] };
  const last = data({ round: 6, carry: first.result.carry, toolResults: [{ id: 't1', tool: 'run_queries', output, areas: ['habits'] }] });
  const more = toolUse([['t2', 'run_queries', { queries: [{ id: 'q2', sql: 'SELECT 2' }] }]]);
  const done = toolUse([['t3', 'finding', { headline: 'There were 31 glasses.', body: 'That is all.', rests_on: ['q1'] }]]);
  const r = await run({ reqData: last, replies: [more, done] });
  assert.equal(r.result.done.reason, 'ok');
  assert.match(r.client.requests[1].messages.at(-1).content[0].content, /^no_more_reads/);
  const { encodeCarry } = require('./turn.js');
  const asks = encodeCarry({ ...carry, a: 'ask' });
  const wrong = await run({ reqData: { ...last, round: 1, carry: asks }, replies: [] });
  assert.equal(wrong.result.done.reason, 'invalid');
});

test('coachLong charges a retry once, unlike coachTurn', async () => {
  const reqData = data({ ability: 'week', trigger: 'retry', text: null, parts: { week: weekPart() } });
  const ok = json({ verdict: 'Heavier: 14 glasses, usually 9', text: 'You guessed 10.' });
  const { result, db } = await run({ reqData, replies: [ok] });
  assert.equal(result.done.reason, 'ok');
  assert.equal(used(db), 4);
});
