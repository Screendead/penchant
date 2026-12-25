'use strict';

const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const { coachTurn, decodeCarry, plainText, numeralsFromSent, withoutPlaceWords } = require('./turn.js');
const allowance = require('./allowance.js');
const { logFields } = require('./log.js');
const { SPECIALISTS, ROUTER } = require('./abilities.js');

const NOW = Date.UTC(2026, 11, 19, 12, 0, 0);
const TURN = '0b9a3c1e-5f2d-4c7a-9e1b-2d3f4a5b6c7d';

// A client whose replies come from a queue; records every request.
function fakeClient(replies, slowMs = 0) {
  const requests = [];
  return {
    requests,
    messages: {
      stream(req) {
        requests.push(structuredClone(req));
        const next = replies.shift();
        const handlers = {};
        return {
          on(ev, fn) { handlers[ev] = fn; return this; },
          async finalMessage() {
            if (slowMs) await new Promise((r) => { setTimeout(r, slowMs); });
            if (next instanceof Error) throw next;
            const text = (next.content || []).filter((b) => b.type === 'text').map((b) => b.text).join('');
            if (handlers.text && text) handlers.text(text);
            return { usage: { input_tokens: 10, output_tokens: 5 }, ...next };
          },
        };
      },
    },
  };
}

const text = (t, stop = 'end_turn') => ({ stop_reason: stop, content: [{ type: 'text', text: t }] });
const json = (o) => text(JSON.stringify(o));
const routed = (ability, extra = {}) =>
  json({ ability, domain: 'general', sure: 'yes', short: false, clarify: [], clarifyQuestion: '', why_none: '', ...extra });

function card(extra = {}) {
  return {
    now: NOW, timeZone: 'Europe/London', locale: 'en_GB', units: 'metric', country: 'GB',
    areas: ['habits', 'notes'], has: { training: false }, habits: [{ n: 1, name: 'Coffee', unit: 'cups', archived: false }],
    needs: [], recent: [], hint: null, ...extra,
  };
}

function data(extra = {}) {
  return {
    v: 1, caps: ['coach1', 'block.review', 'block.link', 'route.settings.privacy', 'block.table'], turnId: TURN, round: 0,
    ability: null, trigger: 'message', text: 'had 2 coffees', card: card(), parts: {}, carry: null, toolResults: [], ...extra,
  };
}

const verified = { uid: 'u1', token: { email_verified: true, firebase: { sign_in_provider: 'password' } } };

async function run({ reqData = data(), replies = [], spent = 0, auth = verified, app = {}, signal, streaming = true, slowMs, quietMs } = {}) {
  const points = new allowance.Allowance();
  if (spent > 0) points.charge('u1', 'earlier', spent, NOW);
  const client = replies === null ? null : fakeClient(replies, slowMs);
  const chunks = [];
  const logs = [];
  const result = await coachTurn(
    { auth, app, data: reqData, acceptsStreaming: streaming },
    { sendChunk: async (c) => chunks.push(c), signal },
    { allowance: points, client, now: () => NOW, requireAppCheck: true, unauthenticated: () => new Error('unauthenticated'), log: (f) => logs.push(f), quietMs },
  );
  return { result, used: points.read('u1', NOW).used - spent, client, chunks, logs };
}

test('a quiet stream says its last status again, as data: the phone drops a turn on the callable\'s own heartbeat', async () => {
  const quiet = await run({ replies: [routed('talk'), text('Two coffees.')], slowMs: 60, quietMs: 15 });
  const stages = quiet.chunks.filter((c) => c.type === 'status').map((c) => c.stage);
  assert.ok(stages.length >= 4, `${stages}`);
  const before = quiet.chunks.length;
  await new Promise((r) => { setTimeout(r, 40); });
  assert.equal(quiet.chunks.length, before);
  const index = fs.readFileSync(path.join(__dirname, '..', 'index.js'), 'utf8');
  assert.match(index, /const STREAMED = \{ \.\.\.CALLABLE, heartbeatSeconds: null \};/);
  for (const name of ['coachTurn', 'coachLong']) assert.match(index, new RegExp(`exports\\.${name} = onCall\\(\\{ \\.\\.\\.STREAMED,`));
});

test('the coach opens no database: its identity holds no role on one, which the emulators never show', () => {
  const index = fs.readFileSync(path.join(__dirname, '..', 'index.js'), 'utf8');
  assert.doesNotMatch(index.slice(index.indexOf('exports.coachTurn')), /getFirestore/);
  for (const f of fs.readdirSync(__dirname).filter((n) => n.endsWith('.js') && !n.endsWith('.test.js'))) {
    assert.doesNotMatch(fs.readFileSync(path.join(__dirname, f), 'utf8'), /firebase-admin/, f);
  }
});

test('gates in order', async () => {
  assert.equal((await run({ app: null })).result.done.reason, 'appCheck');
  await assert.rejects(run({ auth: null }), /unauthenticated/);
  const guest = { uid: 'u1', token: { firebase: { sign_in_provider: 'anonymous' } } };
  assert.equal((await run({ auth: guest })).result.done.reason, 'guest');
  assert.equal((await run({ auth: { uid: 'u1', token: { email_verified: false, firebase: {} } } })).result.done.reason, 'unverified');
  assert.equal((await run({ reqData: { ...data(), v: 2 } })).result.done.reason, 'invalid');
  assert.equal((await run({ reqData: data({ caps: [] }) })).result.done.reason, 'needsUpdate');
  assert.equal((await run({ replies: null })).result.done.reason, 'noKey');
  const withNote = data({ ability: 'notes', trigger: 'note', parts: { note: { text: 'at the pub' } }, card: card({ areas: ['habits'] }) });
  assert.equal((await run({ reqData: withNote })).result.done.reason, 'areaMissing');
  const r = await run({ spent: 200 });
  assert.equal(r.result.done.reason, 'enough');
  assert.equal(r.result.done.left.level, 'spent');
  assert.equal(r.result.done.left.returnsAt, Date.UTC(2026, 11, 20));
});

test('routes a log to haiku and charges it', async () => {
  const replies = [routed('log'), json({ entries: [{ habit: 1, amount: 2, date: '2026-12-19', time: '11:00', note: '', tags: [] }] })];
  const { result, used, client, chunks } = await run({ replies });
  assert.equal(result.done.reason, 'ok');
  assert.equal(result.done.ability, 'log');
  assert.deepEqual(result.done.reply.blocks, []);
  assert.deepEqual(result.done.reply.actions, [
    { tool: 'entry.log', input: { habit: 1, amount: 2, date: '2026-12-19', time: '11:00', note: '', tags: [] } },
  ]);
  // Built from the card: fifteen dates up to the local today.
  assert.match(client.requests[1].messages[0].content, /2026-12-05: Saturday[\s\S]*2026-12-19: Saturday/);
  assert.equal(client.requests[0].model, ROUTER.model);
  assert.equal(client.requests[0].output_config.effort, 'low');
  assert.equal(client.requests[1].model, 'claude-haiku-5-5');
  assert.equal(used, 2);
  assert.equal(chunks[0].type, 'status');
});

test('a clarify, a refusal and a failure are not charged', async () => {
  const unsure = await run({ replies: [routed('log', { sure: 'no', clarify: ['log', 'ask'], clarifyQuestion: 'Log it or ask?' })] });
  assert.equal(unsure.result.done.reason, 'clarify');
  assert.deepEqual(unsure.result.done.clarify, { question: 'Log it or ask?', options: ['log', 'ask'] });
  assert.equal(unsure.used, 0);
  const refused = await run({ reqData: data({ ability: 'talk' }), replies: [{ stop_reason: 'refusal', content: [] }] });
  assert.equal(refused.result.done.reason, 'refusal');
  assert.equal(refused.used, 0);
  const failed = await run({ reqData: data({ ability: 'talk' }), replies: [Object.assign(new Error('x'), { status: 529 })] });
  assert.equal(failed.result.done.reason, 'apiError');
  const full = Object.assign(new Error('x'), { status: 529, error: { error: { type: 'overloaded_error' } } });
  assert.equal((await run({ reqData: data({ ability: 'talk' }), replies: [full] })).result.done.reason, 'busy');
  assert.equal(failed.used, 0);
});

test('a stopped turn is not charged', async () => {
  const ac = new AbortController();
  ac.abort();
  const r = await run({ reqData: data({ ability: 'talk' }), replies: [text('Hi.')], signal: ac.signal });
  assert.equal(r.result.done.reason, 'stopped');
  assert.equal(r.used, 0);
});

test('router none maps to its reason', async () => {
  const r = await run({ replies: [routed('none', { why_none: 'not_about_journal_or_app' })] });
  assert.equal(r.result.done.reason, 'notAboutJournalOrApp');
});

test('talk streams prose, caches tools and system, and never forces a tool', async () => {
  const r = await run({ reqData: data({ ability: 'talk', text: 'how do I stop the coach reading notes' }), replies: [
    { stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 't1', name: 'show_link', input: { route: 'settings.privacy', label: 'Privacy', style: 'chip' } }] },
    text('Settings, Privacy.'),
  ] });
  assert.equal(r.result.done.reason, 'ok');
  assert.equal(r.result.done.reply.blocks[0].type, 'link');
  const req = r.client.requests[0];
  assert.equal(req.model, 'claude-sonnet-5-5');
  assert.equal(req.output_config.effort, 'medium');
  assert.deepEqual(req.thinking, { type: 'adaptive' });
  assert.ok(!('tool_choice' in req));
  assert.deepEqual(req.system.at(-1).cache_control, { type: 'ephemeral' });
  // The link is the whole answer: no second call to say so.
  assert.equal(r.client.requests.length, 1);
  const spoken = await run({ reqData: data({ ability: 'talk' }), replies: [text('Settings, Privacy.')] });
  assert.ok(spoken.chunks.some((c) => c.type === 'text' && c.text === 'Settings, Privacy.'));
});

test('a link to a place this build lacks is refused to the model as needs_update', async () => {
  const r = await run({ reqData: data({ ability: 'talk' }), replies: [
    { stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 't1', name: 'show_link', input: { route: 'trends', label: 'Trends', style: 'chip' } }] },
    text('Not yet.'),
  ] });
  const result = r.client.requests[1].messages.at(-1).content[0];
  assert.equal(result.is_error, true);
  assert.match(result.content, /^needs_update/);
  assert.equal(r.result.done.reply.blocks.length, 0);
});

test('ask asks the phone for queries, then answers from the carry', async () => {
  const first = await run({ reqData: data({ ability: 'ask', text: 'how many coffees this week' }), replies: [
    { stop_reason: 'tool_use', content: [{ type: 'thinking', thinking: 'x', signature: 's' }, { type: 'tool_use', id: 'q1', name: 'run_queries', input: { queries: [{ id: 'a', sql: 'select 1' }] } }] },
  ] });
  assert.equal(first.result.type, 'need');
  assert.equal(first.result.ability, 'ask');
  assert.equal(first.result.tools[0].tool, 'run_queries');
  assert.equal(first.used, 0);
  const carried = decodeCarry(first.result.carry);
  assert.equal(carried.m.at(-1).content[0].type, 'thinking');
  const second = await run({
    reqData: data({ ability: 'ask', round: 1, carry: first.result.carry, toolResults: [{ id: 'q1', tool: 'run_queries', output: { results: [{ id: 'a', rows: 14, columns: ['n'] }] }, areas: ['habits'], refused: null }] }),
    replies: [
      { stop_reason: 'tool_use', content: [{ type: 'text', text: '14 this week, 99 last.' }, { type: 'tool_use', id: 's1', name: 'show_result', input: { query: 'a', as: 'table', alt: 'Coffees this week' } }] },
    ],
  });
  assert.equal(second.result.done.reason, 'ok');
  // 99 was never sent, so the prose goes.
  assert.equal(second.result.done.reply.text, '');
  assert.equal(second.result.done.reply.blocks[0].type, 'table');
  assert.equal(second.client.requests[0].messages.at(-1).content[0].tool_use_id, 'q1');
  assert.equal(second.used, 2);
});

test('a figure asked for is left to the view, a comparison is answered in words too', async () => {
  const answered = async (asked) => {
    const first = await run({ reqData: data({ ability: 'ask', text: asked }), replies: [
      { stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 'q1', name: 'run_queries', input: { queries: [{ id: 'a', sql: 'select 1' }] } }] },
    ] });
    const output = { results: [{ id: 'a', rows: 2, columns: ['weekend', 'cups'], first: [0, 4] }] };
    const second = await run({
      reqData: data({ ability: 'ask', text: asked, round: 1, carry: first.result.carry, toolResults: [{ id: 'q1', tool: 'run_queries', output, areas: ['habits'], refused: null }] }),
      replies: [
        { stop_reason: 'tool_use', content: [{ type: 'text', text: 'About the same, 4 a day.' }, { type: 'tool_use', id: 's1', name: 'show_result', input: { query: 'a', as: 'table', alt: 'Coffee by day' } }] },
      ],
    });
    assert.equal(second.result.done.reply.blocks.length, 1);
    return second.result.done.reply.text;
  };
  assert.equal(await answered('how much coffee did I have yesterday?'), '');
  assert.equal(await answered('how much coffee do I have on weekdays compared to weekends?'), 'About the same, 4 a day.');
});

test('a yes or no is answered in words beside its chart', async () => {
  const asked = 'do I drink more at weekends';
  const first = await run({ reqData: data({ ability: 'ask', text: asked }), replies: [
    { stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 'q1', name: 'run_queries', input: { queries: [{ id: 'a', sql: 'select 1' }] } }] },
  ] });
  const output = { results: [{ id: 'a', rows: 2, columns: ['weekend', 'glasses'], first: [0, 4] }] };
  const answered = async (...words) => (await run({
    reqData: data({ ability: 'ask', text: asked, round: 1, carry: first.result.carry, toolResults: [{ id: 'q1', tool: 'run_queries', output, areas: ['habits'], refused: null }] }),
    replies: [{ stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 's1', name: 'show_result', input: { query: 'a', as: 'table', alt: 'Glasses by day' } }] }, ...words.map(text)],
  })).result.done.reply;
  const said = await answered('Yes, twice as much.');
  assert.equal(said.text, 'Yes, twice as much.');
  assert.equal(said.blocks.length, 1);
  // Asked once: a figure the phone never sent is still dropped.
  assert.equal((await answered('Yes, 99 glasses.')).text, '');
});

test('a later round with no ability takes the carry\'s, as the phone sends it', async () => {
  const first = await run({ reqData: data({ ability: 'ask', text: 'more than last month?' }), replies: [
    { stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 'q1', name: 'run_queries', input: { queries: [{ id: 'a', sql: 'select 1' }] } }] },
  ] });
  const results = [{ id: 'q1', tool: 'run_queries', output: { a: { rows: [[3]] } }, areas: ['habits'], refused: null }];
  const second = await run({
    reqData: data({ round: 1, carry: first.result.carry, toolResults: results }),
    replies: [text('Yes, a bit.')],
  });
  assert.equal(second.result.done.reason, 'ok');
  assert.equal(second.client.requests.length, 1);
  const forged = Buffer.from(JSON.stringify({ a: 'nope', m: [{ role: 'user', content: [] }] })).toString('base64');
  assert.equal((await run({ reqData: data({ round: 1, carry: forged, toolResults: results }) })).result.done.reason, 'invalid');
});

test('an unrouted question names the routed ability on its need and its result', async () => {
  const first = await run({ reqData: data({ text: 'how many coffees this week' }), replies: [
    routed('ask'),
    { stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 'q1', name: 'run_queries', input: { queries: [{ id: 'a', sql: 'select 1' }] } }] },
  ] });
  assert.equal(first.result.type, 'need');
  assert.equal(first.result.ability, 'ask');
  const results = [{ id: 'q1', tool: 'run_queries', output: { results: [{ id: 'a', rows: 1, columns: ['n'], more: false }] }, areas: ['habits'], refused: null }];
  const second = await run({
    reqData: data({ ability: first.result.ability, round: 1, carry: first.result.carry, toolResults: results }),
    replies: [text('Counted.')],
  });
  assert.equal(second.result.done.reason, 'ok');
  assert.equal(second.result.done.ability, 'ask');
});

test('the phone\'s query refusals reach the log as codes and counts', async () => {
  const first = await run({ reqData: data({ ability: 'ask', text: 'more than last month?' }), replies: [
    { stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 'q1', name: 'run_queries', input: { queries: [{ id: 'a', sql: 'select 1' }] } }] },
  ] });
  const output = { results: [{ id: 'a', refused: 'no_such_table' }, { id: 'b', rows: 2, columns: ['month', 'drinks'], more: false }] };
  const results = [{ id: 'q1', tool: 'run_queries', output, areas: ['habits'], refused: null }];
  const second = await run({
    reqData: data({ round: 1, carry: first.result.carry, toolResults: results }),
    replies: [text('Here it is.')],
  });
  const line = second.logs[second.logs.length - 1];
  assert.equal(line.queriesRun, 2);
  assert.equal(line.queriesRefused, 1);
  assert.equal(line.queryRefusal, 'no_such_table');
  assert.ok(!JSON.stringify(second.logs).includes('drinks'));
});

test('ask: a sentence pointing at a place on the screen is dropped from the prose and the alt', async () => {
  assert.equal(withoutPlaceWords('Yes, a bit. The chart below shows both months.'), 'Yes, a bit.');
  assert.equal(withoutPlaceWords('Totals are in the table above'), '');
  assert.equal(withoutPlaceWords('No, about the same.'), 'No, about the same.');
  const first = await run({ reqData: data({ ability: 'ask', text: 'more than last month?' }), replies: [
    { stop_reason: 'tool_use', content: [{ type: 'tool_use', id: 'q1', name: 'run_queries', input: { queries: [{ id: 'a', sql: 'select 1' }] } }] },
  ] });
  const results = [{ id: 'q1', tool: 'run_queries', output: { results: [{ id: 'a', rows: 1, columns: ['more'], more: false }] }, areas: ['habits'], refused: null }];
  const answer = (words) => run({
    reqData: data({ ability: 'ask', round: 1, carry: first.result.carry, toolResults: results }),
    replies: [
      { stop_reason: 'tool_use', content: [{ type: 'text', text: words }, { type: 'tool_use', id: 's1', name: 'show_result', input: { as: 'table', query: 'a', alt: 'Both months, shown below.' } }] },
    ],
  });
  const kept = (await answer('Yes, a bit. See the table above.')).result.done.reply;
  assert.equal(kept.text, 'Yes, a bit.');
  assert.equal(kept.blocks[0].alt, 'Your results.');
  assert.equal((await answer('Totals are in the table above.')).result.done.reply.text, '');
});

test('a short question answered long is sent back once, then trimmed', async () => {
  const long = 'Yes. ' + 'word '.repeat(40);
  const r = await run({ replies: [routed('talk', { short: true }), text(long), text(long)] });
  assert.equal(r.result.done.reply.text, 'Yes.');
  assert.equal(r.client.requests[2].messages.at(-1).content[0].text, 'Shorter.');
});

test('names: router skipped, lowercase, at most ten, never its own name, weight 1', async () => {
  const names = ['Coffee', 'Flat White', 'latte', 'espresso', 'brew', 'joe', 'java', 'cuppa', 'americano', 'mocha', 'cortado', 'macchiato'];
  const reqData = data({ ability: null, trigger: 'habitNames', text: null, card: card({ habits: null }), parts: { habit: { name: 'Coffee', unit: 'cups' } } });
  const r = await run({ reqData, replies: [json({ names })] });
  assert.equal(r.result.done.reason, 'ok');
  const out = r.result.done.reply.actions[0];
  assert.equal(out.tool, 'habit.names');
  assert.equal(out.input.names.length, 10);
  assert.ok(!out.input.names.includes('coffee'));
  assert.ok(out.input.names.every((n) => n === n.toLowerCase()));
  assert.equal(r.client.requests.length, 1);
  assert.equal(r.used, 1);
  const extra = data({ trigger: 'habitNames', ability: null, text: null, parts: { habit: { name: 'Coffee', unit: 'cups' }, notes: [] } });
  assert.equal((await run({ reqData: extra })).result.done.reason, 'invalid');
});

test('notes keeps the frozen reader checks', async () => {
  const reqData = data({
    ability: 'notes', trigger: 'note', text: undefined, carry: undefined, caps: ['coach1', 'block.question'],
    parts: { note: { text: 'at the pub with friends' } },
  });
  const r = await run({ reqData, replies: [json({ tags: [{ path: 'social/friends', quote: 'with friends' }, { path: 'made/up', quote: 'x' }], question: 'Who suggested the pub?', quote: 'at the pub' })] });
  assert.equal(r.result.done.reason, 'ok');
  assert.deepEqual(r.result.done.reply.actions, [{ tool: 'tags.apply', input: { tags: [{ path: 'social/friends', quote: 'with friends' }] } }]);
  assert.deepEqual(r.result.done.reply.blocks, [
    { type: 'question', id: 'b1', alt: 'Who suggested the pub?', question: 'Who suggested the pub?', quote: 'at the pub' },
  ]);
  assert.equal(r.used, 1);
});

test('a retry trigger is not charged', async () => {
  const r = await run({ reqData: data({ ability: 'talk', trigger: 'retry' }), replies: [text('Hi.')] });
  assert.equal(r.result.done.reason, 'ok');
  assert.equal(r.used, 0);
});

test('the allowance charges a turn once and starts again each UTC day', () => {
  const points = new allowance.Allowance();
  points.charge('u1', TURN, 150, NOW);
  assert.equal(points.charge('u1', TURN, 150, NOW).used, 150);
  assert.equal(points.read('u2', NOW).used, 0);
  assert.equal(allowance.admits(points.read('u1', NOW), 'next', 60), false);
  assert.equal(allowance.admits(points.read('u1', NOW), TURN, 60), true);
  assert.equal(points.read('u1', Date.UTC(2026, 11, 20)).used, 0);
});

test('allowance bands', () => {
  assert.deepEqual(allowance.band(0, NOW), { level: 'plenty', returnsAt: null, share: 'plenty' });
  assert.equal(allowance.band(60, NOW).share, 'twoThirds');
  assert.equal(allowance.band(110, NOW).share, 'oneThird');
  assert.equal(allowance.band(161, NOW).share, 'low');
  assert.equal(allowance.band(200, NOW).share, 'spent');
  assert.equal(allowance.band(161, NOW).level, 'low');
  assert.equal(allowance.band(200, NOW).level, 'spent');
});

test('reply text is plain', () => {
  assert.equal(plainText('**Yes**, see https://x.y [here](http://z)'), 'Yes, see here');
  assert.ok(plainText('a. '.repeat(1000)).length <= 1500);
  assert.equal(numeralsFromSent('14 cups', '[14]'), true);
  assert.equal(numeralsFromSent('15 cups', '[14]'), false);
});

test('each specialist prefix is byte-stable', () => {
  for (const spec of [ROUTER, ...Object.values(SPECIALISTS)]) {
    assert.equal(JSON.stringify(spec), JSON.stringify(spec));
    for (const s of [].concat(spec.system)) assert.doesNotMatch(s, /20\d\d-\d\d-\d\d/);
  }
});

test('logs hold codes, counts and booleans only', async () => {
  const r = await run({ replies: [routed('log'), json({ entries: [{ habit: 1, amount: 2, date: '2026-12-19', time: '11:00', note: 'secret words', tags: [] }] })] });
  const line = JSON.stringify(r.logs);
  assert.doesNotMatch(line, /secret|coffee|u1/i);
  assert.deepEqual(logFields({ reason: 'ok', text: 'hi', uid: 'u1', ability: 'made up', modelCalls: 2 }), { reason: 'ok', modelCalls: 2 });
  const dir = __dirname;
  for (const f of fs.readdirSync(dir).filter((f) => f.endsWith('.js') && !f.endsWith('.test.js'))) {
    const src = fs.readFileSync(path.join(dir, f), 'utf8');
    assert.doesNotMatch(src, /logger\.|console\./, `${f} logs outside log.js`);
    for (const call of src.match(/deps\.log\?\.\(([^;]*)/g) || []) assert.match(call, /^deps\.log\?\.\(logFields\(/, f);
  }
});

// The shapes the Swift app sends and reads on rebuild (M3).

const toolUse = (id, name, input) => ({ stop_reason: 'tool_use', content: [{ type: 'tool_use', id, name, input }] });

function logPart(extra = {}) {
  const dates = [];
  for (let d = 5; d <= 19; d++) {
    const date = `2026-12-${String(d).padStart(2, '0')}`;
    dates.push({ date, weekday: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][(new Date(`${date}T00:00:00Z`).getUTCDay() + 6) % 7] });
  }
  return {
    mode: 'days', text: 'had 2 coffees after the gym', now: '2026-12-19T12:00', dates,
    habits: [{ id: 60, name: 'Coffee', unit: 'cups', unit_one: 'cup' }],
    read: { reason: 'leftover', entries: [], named: [60], unread: ['after the gym'], addHabit: null }, ...extra,
  };
}

test('log reads parts.log as the phone sends it and proposes entry.log in the reader shape', async () => {
  const reqData = data({ ability: 'log', parts: { log: logPart() }, card: card({ habits: [{ n: 60, name: 'Coffee', unit: 'cups', archived: false }] }) });
  const r = await run({ reqData, replies: [json({ entries: [
    { habit: 60, amount: 2, date: '2026-12-19', time: '11:30', note: 'after the gym', tags: [{ path: 'body/exercise', quote: 'after the gym' }] },
    { habit: 60, amount: 1, date: '2026-12-19', time: '13:00', note: '', tags: [] },
  ] })] });
  assert.equal(r.result.done.reason, 'ok');
  const [e, later] = r.result.done.reply.actions;
  assert.equal(later.input.time, '12:00', 'a time still to come is now');
  assert.equal(e.tool, 'entry.log');
  assert.deepEqual(Object.keys(e.input), ['habit', 'amount', 'date', 'time', 'note', 'tags']);
  assert.equal(e.input.habit, 60);
  assert.equal(e.input.note, 'after the gym');
  assert.doesNotMatch(JSON.stringify(r.client.requests[0]), /already read|leftover/i);
  assert.deepEqual(r.client.requests[0].output_config.format.schema.properties.entries.items.properties.habit.enum, [60]);
  const bad = data({ ability: 'log', parts: { log: logPart({ dates: [{ date: '2026-12-19', weekday: 'Monday' }] }) } });
  assert.equal((await run({ reqData: bad })).result.done.reason, 'invalid');
});

test('talk: look_up asks for habits over a range; links carry label, habit n and day targets', async () => {
  const caps = ['coach1', 'block.link', 'block.replies', 'block.confirm', 'route.habit', 'route.settings.privacy'];
  const first = await run({ reqData: data({ ability: 'talk', caps }), replies: [toolUse('l1', 'look_up', { part: 'habits', range: { days: 14 } })] });
  assert.equal(first.result.type, 'need');
  assert.deepEqual(first.result.tools[0], { id: 'l1', tool: 'look_up', input: { part: 'habits', range: { days: 14 } } });
  const look = SPECIALISTS.talk.tools.find((t) => t.name === 'look_up').input_schema;
  assert.equal(look.properties.range.properties.days.maximum, 56);

  const r = await run({ reqData: data({ ability: 'talk', caps }), replies: [
    { stop_reason: 'tool_use', content: [
      { type: 'tool_use', id: 'a', name: 'show_link', input: { route: 'habit', n: 1, label: 'Coffee', style: 'chip' } },
      { type: 'tool_use', id: 'b', name: 'show_link', input: { route: 'day', day: '2026-12-18', label: 'Yesterday', style: 'button' } },
      { type: 'tool_use', id: 'c', name: 'show_link', input: { route: 'day', day: '2026-12-20', label: 'Tomorrow', style: 'chip' } },
      { type: 'tool_use', id: 'd', name: 'show_link', input: { route: 'habit', n: 9, label: 'Nope', style: 'chip' } },
      { type: 'tool_use', id: 'e', name: 'show_replies', input: { options: [{ label: 'Yes', send: 'Yes please' }, { label: 'No', send: 'No' }, { label: 'Maybe', send: 'Maybe' }] } },
      { type: 'tool_use', id: 'f', name: 'change_setting', input: { key: 'moodPrompts', value: 'always' } },
      { type: 'tool_use', id: 'g', name: 'change_setting', input: { key: 'weighInDay', value: 9 } },
      { type: 'tool_use', id: 'h', name: 'reminders_all_off', input: {} },
    ] },
    text('Done as asked.'),
  ] });
  const { blocks, actions } = r.result.done.reply;
  assert.deepEqual(blocks[0], { type: 'link', id: 'b1', alt: 'Coffee', label: 'Coffee', style: 'chip', target: { route: 'habit', params: { n: 1 } } });
  assert.deepEqual(blocks[1].target, { day: '2026-12-18' });
  assert.equal(blocks[1].style, 'button');
  assert.deepEqual(blocks[2], { type: 'replies', id: 'b3', alt: 'Yes / No', options: [{ label: 'Yes', send: 'Yes please' }, { label: 'No', send: 'No' }] });
  assert.equal(blocks.length, 3);
  assert.deepEqual(actions, [
    { tool: 'setting.set', input: { key: 'moodPrompts', value: 'always' } },
    { tool: 'reminders.allOff', input: {} },
  ]);
  const results = r.client.requests[1].messages.at(-1).content;
  assert.equal(results.filter((x) => x.is_error).length, 3);
});

test('ask: at most three queries reach the phone; stat, columns and escalate', async () => {
  const caps = ['coach1', 'block.table', 'block.stat', 'block.chart'];
  const queries = ['a', 'b', 'c', 'd'].map((id) => ({ id, sql: 'select 1' }));
  const first = await run({ reqData: data({ ability: 'ask', caps }), replies: [toolUse('q1', 'run_queries', { queries })] });
  assert.equal(first.result.tools[0].input.queries.length, 3);
  const output = { results: [{ id: 'a', rows: 1, columns: ['cups'], more: false }, { id: 'b', refused: 'area' }] };
  const r = await run({
    reqData: data({ ability: 'ask', caps, round: 1, carry: first.result.carry, toolResults: [{ id: 'q1', tool: 'run_queries', output, areas: ['habits'] }] }),
    replies: [
      { stop_reason: 'tool_use', content: [
        { type: 'tool_use', id: 's1', name: 'show_result', input: { query: 'a', as: 'stat', alt: 'Coffees this week', label: 'cups this week' } },
        { type: 'tool_use', id: 's2', name: 'show_result', input: { query: 'a', as: 'table', alt: 'By day', columns: ['Day', 'Cups'] } },
        { type: 'tool_use', id: 's3', name: 'escalate', input: {} },
      ] },
      text('Here it is.'),
    ],
  });
  const { blocks, actions } = r.result.done.reply;
  assert.deepEqual(blocks[0], { type: 'stat', id: 'b1', alt: 'Coffees this week', query: 'a', label: 'cups this week' });
  assert.deepEqual(blocks[1], { type: 'table', id: 'b2', alt: 'By day', query: 'a', maxRows: 20, columns: ['Day', 'Cups'] });
  assert.deepEqual(actions, [{ tool: 'escalate', input: {} }]);
  assert.match(SPECIALISTS.ask.system.join('\n'), /entries\(id, habit, at/);
});

test('ask: a chart spec reaches the phone in its own shape; a snapshot is refused', async () => {
  const caps = ['coach1', 'block.chart'];
  const habits = [{ n: 2, name: 'Wine', unit: 'glass', archived: false }];
  const reqData = data({ ability: 'ask', caps });
  reqData.card.habits = habits;
  const r = await run({
    reqData,
    replies: [
      { stop_reason: 'tool_use', content: [
        { type: 'tool_use', id: 'c1', name: 'show_result', input: { as: 'chart', alt: 'Wine this month', spec: { series: [{ habit: 2 }], range: 'this month', compare: 'previous' } } },
        { type: 'tool_use', id: 'c2', name: 'show_result', input: { as: 'chart', alt: 'Wine', spec: { series: [{ habit: 2 }], snapshot: { figure: '', values: [], at: 1 } } } },
        { type: 'tool_use', id: 'c3', name: 'show_result', input: { as: 'chart', alt: 'Wine' } },
      ] },
      text('Here it is.'),
    ],
  });
  assert.deepEqual(r.result.done.reply.blocks, [{
    type: 'chart', id: 'b1', alt: 'Wine this month',
    spec: { series: [{ habit: '2', measure: 'count' }], range: 'this month', view: 'line', compare: 'previous' },
  }]);
  const results = r.client.requests[1].messages.at(-1).content;
  assert.deepEqual(results.map((x) => x.is_error === true), [false, true, true]);
});

test('tags: labels are Notes; tags.merge names its target as to', async () => {
  const reqData = data({ ability: 'tags', trigger: 'tidyTags', text: undefined, parts: { labels: ['stressed', 'stress', 'tired'] } });
  const r = await run({ reqData, replies: [json({ suggestions: [{ from: ['stressed', 'stress'], path: '', label: 'stress' }, { from: ['tired'], path: 'body/tired', label: '' }] })] });
  assert.equal(r.result.done.reason, 'ok');
  assert.deepEqual(r.result.done.reply.actions, [
    { tool: 'tags.merge', input: { from: ['stressed', 'stress'], to: 'stress' } },
    { tool: 'tags.merge', input: { from: ['tired'], to: 'body/tired' } },
  ]);
  const habitsOnly = { ...reqData, card: { ...reqData.card, areas: ['habits'] } };
  assert.equal((await run({ reqData: habitsOnly })).result.done.reason, 'areaMissing');
});

test('names: the phone\'s exact request, with nil fields left out', async () => {
  const reqData = {
    v: 1, caps: ['coach1'], turnId: TURN, round: 0, ability: 'names', trigger: 'habitNames',
    card: { now: NOW, timeZone: 'Europe/London', locale: 'en_GB', units: 'kilograms', country: 'GB', areas: ['habits'], has: {}, needs: [], recent: [] },
    parts: { habit: { name: 'Coffee', unit: '1 cup' } }, toolResults: [],
  };
  const r = await run({ reqData, replies: [json({ names: ['brew'] })] });
  assert.equal(r.result.done.reason, 'ok');
  assert.deepEqual(r.result.done.reply.actions, [{ tool: 'habit.names', input: { names: ['brew'] } }]);
});
