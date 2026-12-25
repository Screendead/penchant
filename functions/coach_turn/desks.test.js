'use strict';

// Talk's desks with the phone's real capability list (contract/caps.json). A fake model; no API calls.

const test = require('node:test');
const assert = require('node:assert');
const { coachTurn, decodeCarry } = require('./turn.js');
const { Allowance } = require('./allowance.js');
const { SPECIALISTS, VARIANTS } = require('./abilities.js');
const { zoned } = require('./desks.js');
const { AREAS } = require('./wire.js');
const { logFields } = require('./log.js');
const CAPS = require('./contract/caps.json');

const NOW = Date.UTC(2026, 11, 19, 12, 0, 0); // a Saturday; this week's Monday is 2026-12-14
const TURN = '0b9a3c1e-5f2d-4c7a-9e1b-2d3f4a5b6c7d';

function fakeClient(replies) {
  const requests = [];
  return {
    requests,
    messages: {
      stream(req, opts) {
        requests.push(structuredClone(req));
        const next = replies.shift();
        return {
          on() { return this; },
          async finalMessage() {
            if (next === 'hang') {
              await new Promise((_, no) => opts.signal.addEventListener('abort', () => no(Object.assign(new Error('aborted'), { name: 'AbortError' }))));
            }
            return { usage: { input_tokens: 1, output_tokens: 1 }, ...next };
          },
        };
      },
    },
  };
}

const text = (t) => ({ stop_reason: 'end_turn', content: [{ type: 'text', text: t }] });
const uses = (...calls) => ({
  stop_reason: 'tool_use',
  content: calls.map((c) => (typeof c === 'string' ? { type: 'text', text: c } : { type: 'tool_use', id: c[0], name: c[1], input: c[2] })),
});
const routed = (ability, domain) => text(JSON.stringify({ ability, domain, sure: 'yes', short: false, clarify: [], clarifyQuestion: '', why_none: '' }));

const SQUATS = { kind: 'strength', title: 'Strength A', warmup: [], cooldown: [], groups: [{ rounds: 1, steps: [{ variant: 'goblet-squat-db', sets: 3, reps: '8-12', kg: 16 }] }] };
const PARTS = {
  habits: { from: '2026-11-22', days: 28, habits: [{ n: 1, id: 'h-booze', totals: [] }] },
  entries: [{ id: 'e-1', habit: 1, amount: 2, at: '2026-12-18T21:00' }],
  trainingNow: { setUp: true, equipment: ['dumbbells'] },
  plan: { weekStarts: ['2026-12-14', '2026-12-21'], kit: ['dumbbells'], loads: { db: [12, 16, 20], db2: [12, 16, 20] }, days: [{ date: '2026-12-20', sessions: [{ ref: '2026-12-20/1', spec: SQUATS }] }] },
  meals: { meals: [{ id: 'meal-1', day: '2026-12-19', text: 'Wrap', items: [] }] },
  descriptions: [{ id: 'd1', text: 'Mostly on Fridays.' }],
};

const data = (extra = {}) => ({
  v: 1, caps: CAPS, turnId: TURN, round: 0, ability: 'talk', domain: 'general', trigger: 'message', text: 'do it', parts: PARTS, carry: null, toolResults: [],
  card: {
    now: NOW, timeZone: 'Europe/London', locale: 'en_GB', units: 'kilograms', country: 'GB', areas: AREAS, has: {}, needs: [], recent: [], hint: null,
    habits: [{ n: 1, name: 'Booze', unit: 'drinks', archived: false }],
  },
  ...extra,
});

async function run(replies, asked = data(), areas = AREAS) {
  const client = fakeClient(replies);
  const reqData = { ...asked, card: { ...asked.card, areas } };
  const chunks = [];
  const result = await coachTurn(
    { auth: { uid: 'u1', token: { email_verified: true, firebase: { sign_in_provider: 'password' } } }, app: {}, data: reqData, acceptsStreaming: true },
    { sendChunk: (c) => chunks.push(c) },
    { allowance: new Allowance(), client, now: () => NOW, requireAppCheck: true, unauthenticated: () => new Error('unauthenticated'), log: () => {} },
  );
  return { result, done: result.done, reply: result.done?.reply, client, chunks };
}
const answers = (r, i = 1) => r.client.requests[i].messages.at(-1).content;

test('the phone names the desk and the router is skipped; the router\'s domain picks it otherwise', async () => {
  const named = await run([uses(['a', 'habit_edit', { habitId: 'h-booze', name: 'Alcohol' }], ['b', 'entry_delete', { entryId: 'e-1' }])]);
  assert.equal(named.client.requests.length, 1);
  assert.deepEqual(named.reply.actions, [
    { tool: 'habit.edit', input: { habitId: 'h-booze', name: 'Alcohol' } }, { tool: 'entry.delete', input: { entryId: 'e-1' } },
  ]);
  assert.equal(named.reply.text, '');
  const train = await run([routed('talk', 'train'), text('Fine.')], data({ ability: null, domain: undefined }));
  assert.equal(train.done.variant, 'train');
  assert.equal((await run([], data({ domain: 'sideways' }))).done.reason, 'invalid');
});

test('a desk the router found is given what it can\'t advise without, before a word is written', async () => {
  const about = { ability: null, domain: undefined, text: 'what gets me to five pull-ups?', parts: { trainingNow: PARTS.trainingNow } };
  const asked = await run([routed('talk', 'train')], data(about));
  assert.deepEqual(asked.result.tools.map((t) => t.input.part), ['plan', 'logs', 'outsideTraining', 'intake']);
  assert.equal(asked.client.requests.length, 1);
  const read = asked.result.tools.map((t) => ({ id: t.id, tool: t.tool, output: [], areas: ['training'], refused: null }));
  const then = await run([text('Negatives.')], data({ round: 1, domain: undefined, parts: {}, carry: asked.result.carry, toolResults: read }));
  assert.equal(then.reply.text, 'Negatives.');
  assert.equal(then.client.requests[0].messages.at(-1).content.length, 4);
  // Not what consent holds back, nor before training is set up, nor when the phone sent it.
  const held = await run([routed('talk', 'train')], data(about), AREAS.filter((a) => a !== 'health'));
  assert.deepEqual(held.result.tools.map((t) => t.input.part), ['plan', 'logs', 'intake']);
  for (const parts of [{ trainingNow: { setUp: false } }, PARTS]) {
    assert.equal((await run([routed('talk', 'train'), text('Negatives.')], data({ ...about, parts }))).reply.text, 'Negatives.');
  }
});

test('a question beside a change is answered, and a plain change still says nothing', async () => {
  const drop = ['a', 'entry_delete', { entryId: 'e-1' }];
  const said = (t, replies) => run(replies, data({ domain: 'train', text: t }));
  const both = await said('scrap that last drink, and what should I do about push-ups with this shoulder?', [uses(drop), text('Do them against a wall.')]);
  assert.deepEqual([both.reply.actions.length, both.reply.text], [1, 'Do them against a wall.']);
  const late = await said('scrap that last drink. how is my week going', [uses(drop), text('Done.'), text('Two of three done.')]);
  assert.deepEqual([late.reply.text, late.client.requests.length], ['Two of three done.', 3]);
  assert.match(late.client.requests[2].messages.at(-1).content[0].text, /answer what they asked/);
  const claims = 'That is 2.4 units. I\'ve logged it as one glass. I\'ve also set Booze to 13.5% in 175 ml glasses. Easy on the next one.';
  const honest = await said('scrap that last drink. how many units was it', [uses(claims, drop)]);
  assert.equal(honest.reply.text, 'That is 2.4 units. Easy on the next one.');
  const advice = 'Set your hands on a bench. Done slowly, that spares the shoulder. Saved foods are under Food. I\'ve added those up: five.';
  const kept = await said('scrap that last drink. what about push-ups', [uses(`Got it. ${advice} Logged both. I\u2019ve also logged the crisps.`, drop)]);
  assert.equal(kept.reply.text, advice);
  const beside = await said('scrap that last drink. how is my week going', [uses('Two of three done.', drop)]);
  assert.deepEqual([beside.reply.text, beside.client.requests.length], ['Two of three done.', 1]);
  for (const t of ['scrap that last drink', 'can you scrap that last drink?', 'what a night, scrap that last drink']) {
    const plain = await said(t, [uses('I have taken it out.', drop)]);
    assert.deepEqual([plain.reply.text, plain.client.requests.length], ['', 1], t);
  }
});

test('ask: a yes or no is counted before a chart alone goes, and a figure is one cell', async () => {
  const chart = uses(['s', 'show_result', { as: 'chart', alt: 'Drinks', spec: { series: [{ habit: 1 }], range: 'this month' } }]);
  const asks = (t) => data({ ability: 'ask', domain: undefined, text: t });
  const yesNo = await run([chart, uses(['q', 'run_queries', { queries: [{ id: 'q1', sql: 'SELECT 1' }] }])], asks('do I drink more at weekends?'));
  assert.deepEqual(yesNo.result.tools.map((t) => t.tool), ['run_queries']);
  assert.equal((await run([chart], asks('show me my drinks'))).done.reason, 'ok');
  const counted = await run([uses(['q', 'run_queries', { queries: [{ id: 'q1', sql: 'SELECT 1' }] }])], asks('how much protein today?'));
  const rows = (columns) => data({ ability: 'ask', domain: undefined, text: 'how much protein today?', round: 1, parts: {}, carry: counted.result.carry,
    toolResults: [{ id: 'q', tool: 'run_queries', output: { results: [{ id: 'q1', rows: 1, columns }] }, areas: ['food'], refused: null }] });
  const stat = uses(['s', 'show_result', { as: 'stat', alt: 'Protein today', label: 'g protein today', query: 'q1' }]);
  assert.equal((await run([stat], rows(['protein']))).reply.blocks[0].type, 'stat');
  const two = await run([stat, text('')], rows(['day', 'protein']));
  assert.match(answers(two)[0].content, /one cell/);
});

test('a page to open answers where something is, and nothing else', async () => {
  const link = ['l', 'show_link', { route: 'settings.privacy', label: 'Privacy', style: 'chip' }];
  const said = (t) => run([uses(link), text('Yes, it is on.')], data({ text: t }));
  assert.equal((await said('where is my privacy page?')).reply.text, '');
  assert.equal((await said('does my wine go into apple health?')).reply.text, 'Yes, it is on.');
});

test('a habit\'s totals are told by the name of the day', async () => {
  const habits = (from) => ({ from, days: 3, habits: [{ n: 1, id: 'h-booze', totals: [0, 2, 1] }] });
  const sent = async (from) => {
    const r = await run([text('Fine.')], data({ domain: 'train', parts: { ...PARTS, habits: habits(from) } }));
    return JSON.parse(r.client.requests[0].messages[0].content.find((b) => b.text?.startsWith('{')).text).parts.habits.habits[0];
  };
  assert.deepEqual((await sent('2026-12-17')).totals, { 'Fri 18 Dec, yesterday': 2, 'today so far': 1, 'every other day': 0 });
  assert.deepEqual((await sent('2026-12-10')).totals, { 'Fri 11 Dec': 2, 'Sat 12 Dec': 1, 'every other day': 0 });
  // The same of habits looked up part way.
  const asked = await run([uses(['l', 'look_up', { part: 'habits' }])], data({ parts: {} }));
  const then = await run([text('Fine.')], data({ round: 1, domain: undefined, parts: {}, carry: asked.result.carry,
    toolResults: [{ id: 'l', tool: 'look_up', output: habits('2026-12-17'), areas: ['habits'], refused: null }] }));
  assert.equal(JSON.parse(then.client.requests[0].messages.at(-1).content[0].content).habits[0].totals['today so far'], 1);
});

test('a record about a day says its weekday, and keeps its id', async () => {
  const r = await run([text('Fine.')], data({ domain: 'train', parts: { ...PARTS, logs: [{ id: 'l-1', day: '2026-12-15' }, { ref: '2026-12-17/1' }] } }));
  const { parts } = JSON.parse(r.client.requests[0].messages[0].content[0].text);
  assert.deepEqual(parts.logs, [{ weekday: 'Tue', id: 'l-1', day: '2026-12-15' }, { weekday: 'Thu', ref: '2026-12-17/1' }]);
  assert.equal(parts.plan.days[0].weekday, 'Sun');
  assert.equal('weekday' in parts.entries[0], false);
});

test('an app without the actions gets the base tools and no desk', async () => {
  const r = await run([routed('talk', 'food'), text('Eggs.')], data({ ability: null, domain: undefined, caps: CAPS.filter((c) => c !== 'acts1') }));
  assert.deepEqual(r.client.requests[1].tools, SPECIALISTS.talk.tools);
});

test('an id is taken only when the phone sent it, a look-up\'s included', async () => {
  const unknown = await run([uses(['a', 'entry_delete', { entryId: 'e-9' }]), text('Which one?')]);
  assert.match(answers(unknown)[0].content, /^refused: gone/);
  assert.deepEqual(unknown.reply.actions, []);

  const first = await run([uses(['b', 'habit_archive', { habitId: 'h-booze' }], ['l', 'look_up', { part: 'mood' }])]);
  assert.deepEqual(first.result.tools, [{ id: 'l', tool: 'look_up', input: { part: 'mood' } }]);
  // What was proposed beside the read is kept through the round.
  assert.equal(decodeCarry(first.result.carry).p[0].tool, 'habit.archive');
  const next = data({ round: 1, domain: undefined, parts: {}, carry: first.result.carry, toolResults: [{ id: 'l', tool: 'look_up', output: [{ id: 'm-7', family: 'joy' }], areas: ['mood'], refused: null }] });
  const second = await run([uses(['c', 'mood_delete', { moodId: 'm-7' }])], next);
  assert.deepEqual(second.reply.actions.map((a) => a.tool), ['habit.archive', 'mood.delete']);
  assert.deepEqual(answers(second, 0).map((c) => c.tool_use_id), ['b', 'l']);
});

test('a shop is corrected and a child taken off a meal only by the ids sent; a morning check only while one is open', async () => {
  const parts = {
    kitchen: { items: [], plans: [{ planID: 'p-1', weekStart: '2026-12-14', meals: [{ day: '2026-12-20', slot: 'dinner', name: 'Curry', mealID: 'm-1', children: ['c1'] }] }], shops: [{ id: 's-1', at: '2026-12-18T18:00', total: 40, currency: 'GBP' }] },
    household: { members: [], children: [{ id: 'c1', ageMonths: 40, eats: true, allergies: [] }] }, trainingNow: { setUp: true, equipment: [] },
  };
  const food = await run([uses(['a', 'shop_log', { total: 12.5 }], ['b', 'shop_log', { id: 's-9', total: 45 }], ['c', 'child_off_meals', { childId: 'c1', planId: 'p-1', meals: ['m-1'] }], ['d', 'child_off_meals', { childId: 'c1', planId: 'p-1', meals: ['m-2'] }]), text('Done.')], data({ domain: 'food', parts }));
  assert.deepEqual(answers(food).filter((x) => /^refused: gone/.test(x.content)).map((x) => x.tool_use_id), ['b', 'd']);
  assert.deepEqual(food.reply.actions.map((x) => x.tool), ['spend.log', 'child.offMeals']);
  const check = { logID: 'l-1', felt: 'fine' };
  const shut = await run([uses(['a', 'morning_check', check]), text('No.')], data({ domain: 'train', parts: { ...parts, logs: [{ id: 'l-1' }] } }));
  assert.match(answers(shut)[0].content, /^refused: no_check/);
  const open = await run([uses(['a', 'morning_check', check])], data({ domain: 'train', parts: { ...parts, logs: [{ id: 'l-1' }], trainingNow: { ...parts.trainingNow, morningCheck: { logID: 'l-1', title: 'Strength A' } } } }));
  assert.deepEqual(open.reply.actions.map((x) => x.tool), ['session.morningCheck']);
});

test('a change to what was done needs no words, and none are said about the card that asks', async () => {
  const parts = { ...PARTS, logs: [{ id: 'l-1' }] };
  const train = (replies) => run(replies, data({ domain: 'train', parts }));
  const gone = await train([uses('I\'ve put the delete on a card for you to confirm.', ['a', 'delete_log', { logId: 'l-1' }])]);
  assert.deepEqual([gone.reply.actions.map((x) => x.tool), gone.reply.text, gone.client.requests.length], [['session.deleteLog'], '', 1]);
  const plan = { weekStart: '2026-12-21', why: 'Go.', sessions: [{ day: '2026-12-21', session: SQUATS }] };
  const week = await train([uses('Two easier weeks before the test, as you asked. Confirm it on the card.', ['a', 'set_week', plan])]);
  assert.equal(week.reply.text, 'Two easier weeks before the test, as you asked.');
});

test('a day written down for them to read is in words, and one the app reads is not', async () => {
  const told = await run([uses(['a', 'intake_answer', { id: 'health.injuries', text: 'Knee fine as of 2026-12-24.' }])]);
  assert.equal(told.reply.actions[0].input.text, 'Knee fine as of 24 Dec 2026.');
  const plan = { weekStart: '2026-12-21', why: 'Easy until 2026-12-24.', sessions: [{ day: '2026-12-21', session: SQUATS }] };
  const { input } = (await run([uses('Two easier days first, then the full three.', ['a', 'set_week', plan])], data({ domain: 'train' }))).reply.actions[0];
  assert.deepEqual([input.weekStart, input.why, input.sessions[0].day], ['2026-12-21', 'Easy until 24 Dec 2026.', '2026-12-21']);
});

test('a time on their clock is sent with its zone', async () => {
  assert.equal(zoned('2026-07-01T08:30', 'Europe/London'), '2026-07-01T08:30:00+01:00');
  assert.equal(zoned('2026-12-01T08:30', 'America/New_York'), '2026-12-01T08:30:00-05:00');
  const r = await run([uses(['a', 'entry_edit', { entryId: 'e-1', at: '2026-12-18T22:15' }])]);
  assert.equal(r.reply.actions[0].input.at, '2026-12-18T22:15:00+00:00');
});

test('training: the menu, the kit and the loads hold a week, and a kit changed in the same turn counts', async () => {
  const week = (variant, kg) => ({ weekStart: '2026-12-21', why: 'Go.', sessions: [{ day: '2026-12-21', session: { ...SQUATS, groups: [{ rounds: 1, steps: [{ variant, sets: 3, reps: '8-12', ...(kg ? { kg } : {}) }] }] } }] });
  const train = (replies, extra) => run(replies, data({ domain: 'train', ...extra }));
  const r = await train([
    uses(['a', 'set_week', week('goblet-squat-db', 18)], ['b', 'set_week', week('kettlebell-swing')], ['c', 'swap_exercise', { session: '2026-12-20/1', from: 'goblet-squat-db', to: 'goblet-squat-kb' }], ['d', 'move_session', { session: '2026-12-22/4', to: '2026-12-23' }]),
    uses('Squats stay at 16 until you own something nearer.', ['e', 'set_week', week('goblet-squat-db', 16)]),
  ]);
  const said = answers(r).map((x) => x.content);
  assert.match(said[0], /^refused: load/);
  assert.equal(said[1], 'refused: off_menu: kettlebell-swing not on the menu with the kit they have');
  assert.match(said[3], /^refused: no_session/);
  assert.deepEqual(r.reply.actions.map((a) => a.tool), ['plan.setWeek']);
  assert.equal(r.reply.text, 'Squats stay at 16 until you own something nearer.');
  // The programme's own warm-up, as the plan shows it, can be written back.
  const own = week('goblet-squat-db', 16);
  own.sessions[0].session.warmup = [{
    variant: 'warm-up', seconds: 300, zone: { type: 'rpe', low: 9, high: 11 },
    moves: [['march', 60], ['leg-swings', 60], ['hip-circles', 45], ['arm-circles', 45], ['inchworm', 90]].map(([id, seconds]) => ({ id, seconds })),
  }];
  assert.deepEqual((await train([uses('Same warm-up as before.', ['a', 'set_week', own])])).reply.actions.map((x) => x.tool), ['plan.setWeek']);
  // The app shows a session's minutes itself.
  const titled = async (title) => {
    own.sessions[0].session.title = title;
    return (await train([uses('Go for it, three times this week.', ['a', 'set_week', own])])).reply.actions[0].input.sessions[0].session.title;
  };
  assert.equal(await titled('Strength A, 30 min'), 'Strength A');
  assert.equal(await titled('Legs (40 minutes)'), 'Legs');
  assert.equal(await titled('Minute by minute'), 'Minute by minute');

  const kettlebell = VARIANTS.train.actionTools.length && require('./contract/menu.json').find((m) => m.needs.join() === 'kettlebell');
  if (kettlebell) {
    const kit = await train([uses('Now with the bell.', ['a', 'set_training', { equipment: ['kettlebell'] }], ['b', 'set_loads', { kettlebells: [18] }], ['c', 'set_week', week(kettlebell.id, 18)])]);
    assert.deepEqual(kit.reply.actions.map((a) => a.tool), ['training.setProfile', 'training.setLoads', 'plan.setWeek']);
  }

  const none = await train([uses(['a', 'set_training', { weekdays: [1, 3, 5] }], ['b', 'set_week', week('goblet-squat-db')]), text('What year were you born?')], { parts: { trainingNow: { setUp: false } } });
  assert.match(answers(none)[0].content, /^refused: birth_year/);
  assert.match(answers(none)[1].content, /^refused: no_plan/);
});

test('the same change to the same thing twice in a turn keeps the last', async () => {
  const r = await run([uses('Friday.', ['a', 'move_session', { session: '2026-12-20/1', to: '2026-12-22' }], ['b', 'move_session', { session: '2026-12-20/1', to: '2026-12-25' }])], data({ domain: 'train' }));
  assert.deepEqual(r.reply.actions, [{ tool: 'session.move', input: { session: '2026-12-20/1', to: '2026-12-25' } }]);
});

test('a second edit of the same thing adds to the first', async () => {
  const r = await run([uses(['a', 'set_training', { birthYear: 1991, equipment: ['dumbbells'] }], ['b', 'set_training', { weekdays: [1, 3] }]), text('Which days?')],
    data({ domain: 'train', parts: { ...PARTS, trainingNow: { setUp: false } } }));
  assert.deepEqual(r.reply.actions, [{ tool: 'training.setProfile', input: { birthYear: 1991, equipment: ['dumbbells'], weekdays: [1, 3] } }]);
});

test('another desk\'s tools are deferred and named by reference; a guide is read in place', async () => {
  const deferred = VARIANTS.general.tools.filter((t) => t.defer_loading).map((t) => t.name);
  assert.ok(deferred.includes('set_week') && !deferred.includes('habit_edit'));
  const r = await run([uses(['a', 'more_tools', { desk: 'food' }], ['b', 'open_guide', { names: ['food'] }]), uses(['c', 'shopping_add', { name: 'Milk' }])]);
  const [more, guide] = answers(r);
  assert.ok(more.content.some((c) => c.type === 'tool_reference' && c.tool_name === 'shopping_add'));
  assert.match(guide.content, /Protein/);
  assert.deepEqual(r.reply.actions, [{ tool: 'shopping.add', input: { name: 'Milk' } }]);
});

test('views stream as they are made, and a description\'s words are the phone\'s', async () => {
  const r = await run([uses(['a', 'show_block', { kind: 'description', id: 'd1', alt: 'x' }], ['b', 'show_chart', { alt: 'Drinks', spec: { series: [{ habit: 1 }], range: '30d' } }], ['c', 'show_block', { kind: 'letter', id: 'nope', alt: 'x' }]), text('Fridays.')]);
  assert.deepEqual(r.chunks.filter((c) => c.type === 'block').map((c) => c.block), r.reply.blocks);
  assert.equal(r.reply.blocks[0].text, 'Mostly on Fridays.');
  assert.equal(r.reply.blocks[1].type, 'chart');
  assert.equal(answers(r)[2].is_error, true);
});

test('a chart and the counts it waits for go in one message', async () => {
  const first = await run([uses(['s', 'show_result', { as: 'chart', alt: 'Drinks', spec: { series: [{ habit: 1 }], range: 'this month', compare: 'previous' } }], ['q', 'run_queries', { queries: [{ id: 'a', sql: 'SELECT 1' }] }])], data({ ability: 'ask', domain: undefined }));
  assert.equal(first.result.type, 'need');
  assert.equal(first.chunks.filter((c) => c.type === 'block').length, 1);
  assert.match(first.client.requests[0].system.at(-1).text, /meals\(/);
  const second = await run([text('Yes, a bit.')], data({ ability: 'ask', domain: undefined, round: 1, parts: {}, carry: first.result.carry, toolResults: [{ id: 'q', tool: 'run_queries', output: { results: [{ id: 'a', rows: 1, columns: ['n'] }] }, areas: ['habits'], refused: null }] }));
  assert.equal(second.reply.text, 'Yes, a bit.');
  assert.equal(second.reply.blocks[0].type, 'chart');
});

test('a meal plan is a day a turn, from today, and the phone\'s next day goes to food unrouted', async () => {
  const dish = { name: 'Fish pie', servings: 2, per: { kcal: 550, proteinG: 38, carbG: 45, fatG: 20, fibreG: 5 }, minutes: 30, ingredients: [{ name: 'Cod', amount: 400, unit: 'g' }], steps: ['Heat the oven.', 'Bake.', 'Serve.'] };
  const plan = (day) => ({ day, slot: 'dinner', dish });
  const r = await run([uses(['b', 'show_block', { kind: 'mealDays', days: ['2026-12-20', '2026-12-19'], alt: 'Two dinners' }], ['p', 'plan_meal', plan('2026-12-19')], ['q', 'plan_meal', plan('2026-12-20')], ['o', 'plan_meal', plan('2026-12-18')]), text('')], data({ domain: 'food' }));
  assert.deepEqual(r.reply.blocks[0].days, ['2026-12-19', '2026-12-20']);
  assert.deepEqual(r.reply.actions.map((a) => a.input.day), ['2026-12-19']);
  const next = await run([uses(['p', 'plan_meal', plan('2026-12-20')])], data({ domain: undefined, trigger: 'planDay', text: '2026-12-20' }));
  assert.equal(next.done.variant, 'food');
});

test('a week turn runs on opus and ends with a week; a breach is one decide, inside its limit, under Health', async () => {
  const week = { weekStart: '2026-12-21', why: 'Go.', sessions: [] };
  const planned = await run([text('Hello.'), uses('Rest week.', ['a', 'set_week', week])], data({ trigger: 'weekStart', text: null, domain: undefined }));
  assert.equal(planned.client.requests[0].model, 'claude-opus-5-5');
  assert.equal(planned.client.requests[1].messages.at(-1).content[0].text, 'End with set_week.');
  assert.equal(planned.reply.actions[0].tool, 'plan.setWeek');
  const why = 'Three short strength days next week, since you trained twice today.';
  const mute = await run([uses(['a', 'set_week', week]), { stop_reason: 'end_turn', content: [] }, text(why)], data({ trigger: 'weekStart', text: null, domain: undefined }));
  assert.equal(mute.reply.text, why);
  const last = mute.client.requests[2].messages;
  assert.ok(last.every((m) => m.content.length > 0));
  assert.match(last.at(-1).content[0].text, /what you changed and why/);

  const parts = { ...PARTS, plan: { ...PARTS.plan, live: { ref: '2026-12-20/1', step: 0, spec: SQUATS, on: 'Goblet squat, set 3 of 3, aim 8–12 reps, 16 kg', next: 'One-arm row, set 1 of 3' } }, breach: { kind: 'reps_high', step: 0, value: 20, bpm: null } };
  const breach = (replies, areas) => run(replies, data({ trigger: 'breach', text: null, domain: undefined, parts }), areas);
  const r = await breach([uses(['d', 'decide', { verdict: 'push', why: 'Too light. 20 kg next.' }], ['e', 'adjust_dose', { session: '2026-12-20/1', step: 0, kg: 20 }])]);
  assert.equal(r.client.requests.length, 1);
  const sent = JSON.stringify(r.client.requests[0].messages);
  for (const line of ['Goblet squat, set 3 of 3, aim 8–12 reps, 16 kg', 'One-arm row, set 1 of 3']) assert.ok(sent.includes(line), line);
  assert.equal(r.reply.text, 'Too light. 20 kg next.');
  assert.deepEqual(r.reply.actions.map((a) => a.tool), ['session.decide', 'session.adjustDose']);
  assert.equal((await breach([text('Keep going.')])).done.reason, 'other');
  assert.equal((await breach([], ['habits', 'training', 'food', 'notes', 'findings'])).done.reason, 'areaMissing');
  const was = VARIANTS.breach.limitMs;
  VARIANTS.breach.limitMs = 20;
  try {
    assert.equal((await breach(['hang'])).done.reason, 'timeout');
  } finally {
    VARIANTS.breach.limitMs = was;
  }
});

test('a photo goes to the model once and skips the router; a label\'s figures come back alone', async () => {
  const photo = `/9j/${'A'.repeat(100)}`;
  const r = await run([uses(['l', 'look_up', { part: 'foods' }])], data({ ability: null, domain: undefined, parts: { ...PARTS, labelPhoto: photo } }));
  assert.equal(r.result.variant, 'food');
  assert.equal(r.client.requests[0].messages[0].content[0].source.data, photo);
  assert.equal(JSON.stringify(decodeCarry(r.result.carry)).includes(photo), false);

  const figures = [{ of: 'per100', what: 'kcal', value: 443 }, { of: 'whole', what: 'abv', value: 5 }, { of: 'per100', what: 'fatG', value: 400 }, { of: 'per100', what: 'abv', value: 5 }];
  const label = (reply, parts = { labelPhoto: photo }, areas) => run([text(JSON.stringify(reply))], data({ ability: 'label', domain: undefined, text: null, parts }), areas);
  const read = await label({ readable: true, name: 'Granola', figures });
  assert.deepEqual(read.reply.actions, [{ tool: 'label.read', input: { per100: { kcal: 443 }, perServing: {}, name: 'Granola', abv: 5 } }]);
  assert.equal((await label({ readable: false, name: '', figures: [] })).done.reason, 'unclear');
  assert.equal((await label({}, { ...PARTS, labelPhoto: photo })).done.reason, 'invalid');
  assert.equal((await label({}, undefined, ['habits'])).done.reason, 'areaMissing');
});

const JPEG = (n) => `/9j/${String(n).repeat(100)}`;
const added = (...ids) => ids.map((id) => ({ id, day: '2026-12-19', data: JPEG(id.slice(1)) }));
const ALBUM = [{ id: 'f3', day: '2026-11-20', kind: 'body', note: 'Front, relaxed' }];
const inOrder = (content) => content.map((b) => (b.type === 'image' ? b.source.data : b.text));

test('several photos: each after its id and day, the guide with them, and back where they stood in the next round', async () => {
  const parts = { ...PARTS, trainPhotos: added('f4', 'f5'), album: ALBUM };
  const r = await run([uses(['s', 'see_photos', { photos: ['f3', 'f4', 'f3'] }], ['n', 'note_photo', { photo: 'f4', kind: 'body', note: 'Front' }])],
    data({ domain: 'train', text: '', parts }));
  const first = r.client.requests[0].messages[0].content;
  assert.deepEqual(inOrder(first).slice(0, 4), ['f4, Saturday 2026-12-19:', JPEG(4), 'f5, Saturday 2026-12-19:', JPEG(5)]);
  assert.deepEqual(JSON.parse(first[4].text).parts.trainPhotos, [{ weekday: 'Sat', id: 'f4', day: '2026-12-19' }, { weekday: 'Sat', id: 'f5', day: '2026-12-19' }]);
  assert.match(first[5].text, /^# photos\n[^]*note_photo/);
  assert.deepEqual(r.result.tools, [{ id: 's', tool: 'see_photos', input: { photos: ['f3'] } }]);
  assert.doesNotMatch(Buffer.from(r.result.carry, 'base64').toString(), /9j/);

  const seen = { id: 's', tool: 'see_photos', output: { photos: [{ id: 'f3', day: '2026-11-20', data: JPEG(3) }], gone: ['f2'] }, areas: ['training'], refused: null };
  const later = { round: 1, domain: undefined, text: '', parts: { trainPhotos: parts.trainPhotos }, carry: r.result.carry, toolResults: [seen] };
  const then = await run([uses(['a', 'look_up', { part: 'mood' }], ['b', 'see_photos', { photos: ['f3'] }])], data(later));
  const [asked] = then.client.requests;
  const unmarked = (blocks) => blocks.map(({ cache_control, ...b }) => b);
  assert.deepEqual(unmarked(asked.messages[0].content), unmarked(first));
  assert.deepEqual(inOrder(asked.messages.at(-1).content[0].content), ['f3, Friday 2026-11-20:', JPEG(3), 'No longer kept, they deleted it: f2']);
  assert.deepEqual(then.result.tools.map((t) => t.tool), ['look_up']);
  assert.doesNotMatch(Buffer.from(then.result.carry, 'base64').toString(), /9j/);
  const end = await run([text('Shoulders are wider than in f3.')], data({ ...later, round: 2, carry: then.result.carry, toolResults: [{ id: 'a', tool: 'look_up', output: null, areas: [], refused: null }] }));
  assert.equal(end.reply.text, 'Shoulders are wider than in that photo.');
  assert.deepEqual(end.reply.actions, [{ tool: 'photo.note', input: { photo: 'f4', kind: 'body', note: 'Front' } }]);
  assert.equal(end.client.requests[0].messages.at(-1).content.find((b) => b.tool_use_id === 'b').is_error, true);
});

test('a photo only noted is still answered, its words stand beside the note, and only a photo sent can be deleted', async () => {
  const parts = { ...PARTS, foodPhotos: added('f4') };
  const note = ['n', 'note_photo', { photo: 'f4', kind: 'other', note: 'A cat' }];
  const r = await run([uses(note), text('A cat.')], data({ domain: 'train', text: 'look', parts }));
  assert.equal(r.reply.text, 'A cat.');
  assert.equal((await run([uses('A cat.', note)], data({ domain: 'train', text: 'look', parts }))).reply.text, 'A cat.');
  const gone = await run([uses(['d', 'delete_photo', { photo: 'f9' }], ['e', 'delete_photo', { photo: 'f3' }]), text('')], data({ text: 'delete it', parts: { ...PARTS, album: ALBUM } }));
  assert.match(answers(gone)[0].content, /^refused: no_photo/);
  assert.deepEqual(gone.reply.actions, [{ tool: 'photo.delete', input: { photo: 'f3' } }]);
});

test('photos outside the shape are refused, and one app\'s limit is not the parts\'', async () => {
  const big = `/9j/${'A'.repeat(199996)}`;
  const six = ['f1', 'f2', 'f3', 'f4', 'f5', 'f6'].map((id) => ({ id, day: '2026-12-19', data: big }));
  assert.equal((await run([text('Six.')], data({ domain: 'food', parts: { ...PARTS, foodPhotos: six } }))).done.reason, 'ok');
  const bad = [[], [...six, { ...six[0], id: 'f7' }], [six[0], six[0]], [{ ...six[0], id: 'g1' }], [{ ...six[0], data: `${big}A` }], [{ ...six[0], day: 'today' }]];
  for (const foodPhotos of bad) assert.equal((await run([], data({ domain: 'food', parts: { foodPhotos } }))).done.reason, 'invalid');
  assert.equal((await run([], data({ parts: { album: [{ id: 'f1', day: '2026-12-19', doc: 'x' }] } }))).done.reason, 'invalid');
  assert.equal((await run([], data({ parts: { trainPhotos: added('f1') } }), ['habits', 'food'])).done.reason, 'areaMissing');
});

test('an app that keeps no photos is offered nothing of them', async () => {
  const caps = CAPS.filter((c) => c !== 'photos1');
  const r = await run([uses(['g', 'open_guide', { names: ['photos'] }], ['m', 'more_tools', { desk: 'training' }], ['s', 'see_photos', { photos: ['f1'] }]), text('Fine.')], data({ domain: 'food', caps }));
  const [asked] = r.client.requests;
  assert.doesNotMatch(JSON.stringify([asked.tools, asked.system]), /note_photo|see_photos|delete_photo|album/);
  assert.doesNotMatch(JSON.stringify(answers(r).slice(0, 2)), /note_photo|album/);
  assert.equal(answers(r)[2].content, 'unknown_tool');
});

test('figures that cannot be right go back to be read again, before the phone would refuse them', async () => {
  const us = (carbG) => ({ name: 'Bran twigs', figures: { unit: 'g', basis: 40, nutrients: { kcal: 110, proteinG: 4, carbG, fatG: 1.5, fibreG: 12, saltG: 0.4 } } });
  const r = await run([uses(['a', 'save_food', us(32)]), uses(['b', 'save_food', us(20)])], data({ domain: 'food' }));
  assert.match(answers(r)[0].content, /^refused: figures: .* add up to 124/);
  assert.deepEqual(r.reply.actions.map((a) => a.input.figures.nutrients.carbG), [20]);
  const meal = (kcal) => ({ day: '2026-12-19', text: 'Rice', items: [{ name: 'Rice', amount: 100, unit: 'g', est: true, nutrients: { kcal } }] });
  const m = await run([uses(['a', 'log_meal', meal(1300)]), uses(['b', 'log_meal', meal(130)])], data({ domain: 'food' }));
  assert.match(answers(m)[0].content, /pure fat/);
  assert.equal(m.reply.actions.length, 1);
});

test('log: meals and moods beside entries, each only under its tick; words that record nothing go to talk', async () => {
  const out = {
    entries: [{ habit: 1, amount: 2, date: '2026-12-18', time: '21:00', note: 'a couple of beers', tags: [] }],
    meals: [{ date: '2026-12-18', time: '', text: 'a kebab', items: [{ name: 'Kebab', amount: 1, unit: 'serving', nutrients: { kcal: 700, proteinG: 30, carbG: 60, fatG: 35, fibreG: 4 } }] }],
    moods: [{ date: '2026-12-19', time: '', family: 'fear', word: 'anxious', strength: 4 }, { date: '2026-12-19', time: '', family: 'nope', word: '', strength: 0 }],
    weighIns: [{ value: 83.6, unit: 'kg', date: '2026-12-19', time: '' }, { value: 8, unit: 'kg', date: '2026-12-19', time: '' }],
    rest: 'none',
  };
  const req = data({ ability: null, domain: undefined, parts: {}, text: 'a couple of beers and a kebab last night, feeling anxious' });
  const r = await run([routed('log', 'habits'), text(JSON.stringify(out))], req);
  assert.deepEqual(r.reply.actions.map((a) => a.tool), ['entry.log', 'meal.log', 'mood.log', 'weight.log']);
  assert.equal(r.reply.actions[0].input.note, '');
  assert.deepEqual(r.reply.actions[2].input, { family: 'fear', word: 'anxious', strength: 4 });
  const fewer = await run([routed('log', 'habits'), text(JSON.stringify(out))], req, ['habits']);
  assert.deepEqual(fewer.reply.actions.map((a) => a.tool), ['entry.log', 'weight.log']);
  const nothing = await run([routed('log', 'habits'), text(JSON.stringify({ entries: [], meals: [], moods: [] })), text('Go anyway.')], req);
  assert.equal(nothing.reply.text, 'Go anyway.');
});

test('log: a row with a gap is mended, never lost without a word', async () => {
  const said = 'beers and a kebab last night, then toast';
  const kebab = { name: 'Kebab', amount: 1, unit: 'serving', nutrients: { kcal: 700, proteinG: 30, carbG: 60, fatG: 35, fibreG: 4 } };
  const out = {
    entries: [
      { habit: 1, amount: 2, date: '2026-12-18', time: '', note: 'not their words', tags: 'none' },
      { habit: 1, amount: 1, date: '2027-01-01', time: '23:59', note: '', tags: [] },
      { habit: 99, amount: 1, date: '2026-12-18', time: '21:00', note: '', tags: [] },
    ],
    meals: [
      { date: '2026-12-18', time: '', text: 'Kebab', items: [kebab] },
      { date: '2026-12-18', time: '', text: 'Toast', items: [{ ...kebab, name: 'Toast', nutrients: { ...kebab.nutrients, kcal: 99999 } }] },
    ],
    moods: [], weighIns: [], rest: 'none',
  };
  const r = await run([routed('log', 'habits'), text(JSON.stringify(out))], data({ ability: null, domain: undefined, parts: {}, text: said }));
  const [night, now, meal] = r.reply.actions.map((a) => a.input);
  assert.deepEqual(night, { habit: 1, amount: 2, date: '2026-12-18', time: '21:00', note: '', tags: [] });
  assert.deepEqual([now.date, now.time], ['2026-12-19', '12:00']);
  assert.equal(r.reply.actions.length, 3);
  assert.equal(meal.text, 'Kebab, Toast');
  assert.deepEqual(meal.items.map((i) => i.name), ['Kebab', 'Toast']);
  assert.equal(meal.items[1].nutrients.kcal, 683, 'energy no toast has is worked out from the rest');
});

test('log: a drink a habit counts is one row, food and entry both', async () => {
  const wine = { name: 'Mulled wine', amount: 250, unit: 'ml', nutrients: { kcal: 90, proteinG: 0, carbG: 22, sugarG: 30, fatG: 0, fibreG: 0, alcoholG: 20, caffeineMg: 0 } };
  const none = { name: '', amount: 0, unit: 'g', nutrients: {} };
  // Named and given an amount all the same, as a model did for a vape.
  const vape = { name: 'Vape', amount: 2, unit: 'serving', nutrients: { kcal: 0, proteinG: 0, carbG: 0, sugarG: 0, fatG: 0, fibreG: 0, alcoholG: 0, caffeineMg: 0 } };
  const at = { date: '2026-12-19', time: '11:30' };
  const out = {
    entries: [
      { habit: 1, amount: 1, ...at, note: 'at the market', tags: [], food: wine },
      { habit: 2, amount: 1, ...at, note: '', tags: [], food: { ...wine, name: 'mulled wine' } },
      { habit: 1, amount: 3, ...at, note: '', tags: [], food: none },
      { habit: 1, amount: 1, ...at, note: '', tags: [], food: { ...wine, name: 'Port', unit: 'ml', amount: 99999 } },
      { habit: 2, amount: 2, ...at, note: '', tags: [], food: vape },
    ],
    meals: [], moods: [], weighIns: [], rest: 'none',
  };
  const habits = [{ n: 1, name: 'Booze', unit: '1 drink', archived: false }, { n: 2, name: 'Sugar', unit: '1 time', archived: false }];
  const req = (text) => data({ ability: null, domain: undefined, parts: {}, text, card: { ...data().card, habits } });
  const r = await run([routed('log', 'habits'), text(JSON.stringify(out))], req('mulled wine at the market'));
  const [drink, cigs, port] = r.reply.actions;
  assert.deepEqual(r.reply.actions.map((a) => a.tool), ['meal.log', 'entry.log', 'entry.log', 'entry.log']);
  const { counts, ...item } = drink.input.items[0];
  assert.deepEqual(counts, [
    { habit: 1, quantity: 1, note: 'at the market', tags: [] }, { habit: 2, quantity: 1, note: '', tags: [] },
  ]);
  assert.deepEqual(item, { name: 'Mulled wine', amount: 250, unit: 'ml', nutrients: { kcal: 228, proteinG: 0, carbG: 22, sugarG: 22, fatG: 0, fibreG: 0, alcoholG: 20 } });
  assert.equal(cigs.input.amount, 3);
  assert.equal(port.input.amount, 1, 'food the phone would refuse never costs the entry');

  const unticked = await run([routed('log', 'habits'), text(JSON.stringify(out))], req('mulled wine'), ['habits']);
  assert.ok(unticked.reply.actions.every((a) => a.tool === 'entry.log'));
  assert.equal(JSON.stringify(unticked.client.requests[1]).includes('alcoholG'), false);
});

test('a drink is changed once: by its entry, whichever way round the two are called', async () => {
  const wine = { name: 'Mulled wine', amount: 250, unit: 'ml', counts: [{ habitId: 'h-booze', quantity: 1, entryId: 'e-1' }] };
  const parts = { ...PARTS, meals: { meals: [{ id: 'e-1', day: '2026-12-19', text: 'Mulled wine', items: [wine] }, ...PARTS.meals.meals] } };
  const entry = ['a', 'entry_edit', { entryId: 'e-1', quantity: 2 }];
  const food = ['b', 'fix_meal', { mealId: 'e-1', items: [{ name: 'Mulled wine', amount: 500, unit: 'ml' }] }];
  const other = ['c', 'fix_meal', { mealId: 'meal-1', text: 'Two wraps' }];
  for (const calls of [[entry, food, other], [food, entry, other]]) {
    const r = await run([uses(...calls), text('')], data({ parts, text: 'that was 2 mugs, and I had two wraps' }));
    assert.deepEqual(r.reply.actions.map((a) => [a.tool, a.input.entryId ?? a.input.mealId]), [['entry.edit', 'e-1'], ['meal.fix', 'meal-1']]);
  }
});

test('a desk\'s log_meal may only count a habit the phone sent', async () => {
  const drink = (habitId) => ['a', 'log_meal', { day: '2026-12-19', text: 'Port', items: [{ name: 'Port', amount: 50, unit: 'ml', counts: [{ habitId, quantity: 1 }] }] }];
  const req = data({ domain: 'food', text: 'and a port', parts: PARTS });
  const r = await run([uses(drink('nope')), uses(drink(PARTS.habits.habits[0].id)), text('')], req);
  assert.deepEqual(r.reply.actions.map((a) => a.input.items[0].counts[0].habitId), [PARTS.habits.habits[0].id]);
});

test('log: what no row holds takes the whole message to its desk', async () => {
  const out = { entries: [{ habit: 1, amount: 2, date: '2026-12-19', time: '11:00', note: '', tags: [] }], meals: [], moods: [], weighIns: [], rest: 'training' };
  const req = data({ ability: null, domain: undefined, text: '5k this morning then two coffees' });
  const r = await run([routed('log', 'habits'), text(JSON.stringify(out)), text('Which did you run?')], req);
  assert.equal(r.done.ability, 'talk');
  assert.equal(r.done.variant, 'train');
});

test('a drink\'s strength needs the size of one, unless the habit has it', async () => {
  const edit = (strength) => ['a', 'habit_edit', { habitId: 'h-booze', strength }];
  const said = async (strength, has) => {
    const parts = structuredClone(PARTS);
    parts.habits.habits.find((h) => h.id === 'h-booze').strength = has;
    const r = await run([uses(edit(strength)), text('How big is a glass?')], data({ parts, text: 'my booze is 14%' }));
    return r.reply.actions.length === 1 ? 'taken' : answers(r)[0].content.split(':')[1].trim();
  };
  assert.equal(await said({ unit: 'ukUnit', abv: 14 }), 'serving');
  assert.equal(await said({ unit: 'standardDrink', abv: 14, servingMl: 175 }), 'grams');
  assert.equal(await said({ unit: 'ukUnit', abv: 14, servingMl: 175 }), 'taken');
  assert.equal(await said({ unit: 'standardDrink', abv: 14 }, { unit: 'standardDrink', abv: 5, servingMl: 330, drinkGrams: 14 }), 'taken');
});

test('log: words that record nothing go on to talk, where the phone can follow', async () => {
  const log = {
    mode: 'days', text: 'my coffee is 95 mg a cup', now: '2026-12-19T12:00', dates: [{ date: '2026-12-19', weekday: 'Saturday' }],
    habits: [{ id: 1, name: 'Coffee', unit: 'cups', unit_one: 'cup' }],
    read: { reason: 'unreadWords', entries: [{ habit: 1, amount: 95 }], named: [], unread: ['is'], addHabit: null },
  };
  const nothing = text(JSON.stringify({ entries: [], meals: [], moods: [], weighIns: [], rest: 'journal' }));
  const said = (extra) => data({ ability: 'log', domain: undefined, text: log.text, parts: { log }, ...extra });
  const { result: on } = await run([nothing], said());
  assert.deepEqual([on.ability, on.tools.map((t) => t.input.part)], ['talk', ['habits']]);
  assert.doesNotMatch(JSON.stringify(decodeCarry(on.carry)), /unreadWords/);
  const stay = async (extra) => (await run([nothing], said(extra))).done.reason;
  assert.equal(await stay({ caps: CAPS.filter((c) => c !== 'moves1') }), 'unclear');
  assert.equal(await stay({ parts: { log: { ...log, read: null } } }), 'unclear');
});

test('the log line keeps the desk, the model and the trigger as codes', () => {
  const fields = { variant: 'breach', model: 'claude-opus-5-5', trigger: 'weekStart', ability: 'label' };
  assert.deepEqual(logFields({ ...fields, words: 'secret' }), fields);
});

// ------------------------------------------------ what the coach keeps, and when it speaks first

const BOOK = {
  ...PARTS,
  remembered: [{ id: 'm1', topic: 'preference', note: 'Hates running', day: '2026-12-01' }],
  coachBook: {
    weekToGrade: '2026-12-07', grades: [{ week: '2026-11-30', grade: 'B' }], praise: [],
    commitments: [{ id: 'k1', what: 'Three walks', by: '2026-12-20', measure: 'workouts', target: 3, have: 1, status: 'open' }],
    checkIns: [{ at: '2026-12-20T18:00', ms: 1797789600000, topic: 'session', text: 'How did it go?', due: false }],
    purchases: [{ id: 'p1', item: 'A mat', status: 'open', thisWeek: true }],
  },
  intake: { answers: [], coachQuestions: [{ id: 'c1', section: 'goals', kind: 'yesNo', q: 'Is the race still on?', state: 'open' }], finished: true },
  logs: [{ id: 'log-1', day: '2026-12-19', title: 'Strength A' }],
};
const opening = (trigger) => data({ trigger, text: null, domain: undefined, parts: BOOK });
const refusals = (r, i = 1) => answers(r, i).map((c) => (c.is_error ? c.content.match(/^refused: (\w+)/)?.[1] ?? c.content : 'ok'));

test('a note is kept once, and dropped by an id it holds', async () => {
  const r = await run([uses(
    ['a', 'remember', { note: 'hates running ', topic: 'preference' }], ['b', 'remember', { note: 'Works nights Wed to Fri', topic: 'schedule' }],
    ['c', 'forget', { noteId: 'm1' }], ['d', 'forget', { noteId: 'm9' }],
  ), text('Which note?')], data({ parts: BOOK }));
  assert.deepEqual(refusals(r), ['noted', 'ok', 'ok', 'gone']);
  assert.deepEqual(r.reply.actions.map((a) => a.tool), ['coach.remember', 'coach.forget']);
});

test('what they said they would do, and when it asks after them, stay inside the phone\'s limits', async () => {
  const commit = (by, target) => ({ what: 'Sessions', by, measure: 'sessions', target });
  const ask = (at, words = 'How did it go?') => ({ at, topic: 'session', text: words });
  const r = await run([uses(
    ['a', 'commit', commit('2026-12-27', 3)], ['b', 'commit', commit('2026-12-18', 3)], ['c', 'commit', commit('2026-12-27', 60)],
    ['d', 'check_in_later', ask('2026-12-22T18:00')], ['e', 'check_in_later', ask('2026-12-20T09:00')], ['f', 'check_in_later', ask('2026-12-21T23:00')],
    ['g', 'check_in_later', ask('2026-12-23T18:00', 'Any booze tonight?')], ['h', 'check_in_later', ask('2026-12-23T18:00', 'Did you do all 3?')],
    ['i', 'cancel_check_in', { at: 1797789600000 }], ['j', 'cancel_check_in', { at: 5 }],
  ), text('Which one?')], data({ parts: BOOK, domain: 'train' }));
  assert.deepEqual(refusals(r), ['ok', 'commit_day', 'commit_target', 'ok', 'check_in_day', 'check_in_time', 'notice_words', 'notice_words', 'ok', 'gone']);
  assert.equal(r.reply.actions.find((a) => a.tool === 'reminder.coachCheckIn').input.at, '2026-12-22T18:00:00+00:00');
});

test('a question of its own is asked once and answered under its id', async () => {
  const r = await run([uses(
    ['a', 'intake_answer', { id: 'c1', yes: true }], ['b', 'intake_answer', { id: 'c2', yes: true }],
    ['c', 'ask_question', { section: 'goals', kind: 'yesNo', text: 'is the race still on?' }], ['d', 'ask_question', { section: 'goals', kind: 'choice', text: 'Which?', choices: ['10k'] }],
    ['e', 'ask_question', { section: 'goals', kind: 'text', text: 'What would a good year look like?' }],
    ['f', 'ask_question', { section: 'diet', kind: 'number', text: 'Meals a day, usually?', low: 1, high: 8 }],
  ), text('Which race?')], data({ parts: BOOK, domain: 'train' }));
  assert.deepEqual(refusals(r), ['ok', 'answer', 'asked', 'choices', 'ok', 'on_page']);
});

test('what is so already is not proposed again', async () => {
  const bought = { ...BOOK, plan: { ...BOOK.plan, runsPlan: true }, coachBook: { ...BOOK.coachBook, purchases: [{ id: 'p1', item: 'A mat', status: 'bought', thisWeek: true }] } };
  const r = await run([uses(['a', 'run_my_plan', { on: true }], ['b', 'purchase_answer', { purchaseId: 'p1', bought: true }], ['c', 'run_my_plan', { on: false }]), text('I run it already.')], data({ parts: bought, domain: 'train' }));
  assert.deepEqual(refusals(r), ['already_so', 'already_so', 'ok']);
});

test('the week\'s verdict is asked for until it is given, once a week, and is the whole message', async () => {
  const grade = (week) => ['a', 'weekly_verdict', { week, grade: 'B', text: 'B. Two of three, and the long one in the rain.' }];
  const r = await run([text('Not bad.'), uses(grade('2026-11-30')), uses(grade('2026-12-14')), uses('There you go.', grade('2026-12-07'))], opening('weekReview'));
  assert.match(r.client.requests[0].messages[0].content[1].text, /verdict on a week that is over/);
  assert.equal(r.client.requests[0].model, VARIANTS.review.model);
  assert.match(r.client.requests[1].messages.at(-1).content[0].text, /weekly_verdict/);
  assert.deepEqual([refusals(r, 2), refusals(r, 3)], [['graded'], ['not_over']]);
  assert.deepEqual([r.reply.text, r.reply.actions.map((a) => a.input.week), r.done.variant], ['', ['2026-12-07'], 'train']);
  assert.equal(r.reply.actions[0].input.text, 'Two of three, and the long one in the rain.');
});

test('after a session it speaks first, in words, whatever else it does', async () => {
  const note = ['a', 'remember', { note: 'Left knee sore on lunges', topic: 'injury' }];
  const r = await run([uses('Twelve reps on every set, two more than Monday. Lunges are out until the knee settles.', note)], opening('afterSession'));
  assert.match(r.client.requests[0].messages[0].content[1].text, /Debrief it now/);
  assert.match(r.reply.text, /^Twelve reps/);
  const mute = await run([uses(note), { stop_reason: 'end_turn', content: [] }, text('Twelve reps on every set.')], opening('checkInDue'));
  assert.equal(mute.reply.text, 'Twelve reps on every set.');
});

test('the web opens with the buying guide, and only a page it found can be suggested', async () => {
  const names = (req) => req.tools.map((t) => t.name);
  const suggest = (id, url, item = '24 kg dumbbell') => [id, 'suggest_purchase', { item, why: 'You have reps left at 20 kg.', basis: 'Four sessions', costLow: 45, costHigh: 70, currency: 'GBP', price: 55, url }];
  const found = uses(suggest('b', 'https://shop.example.com/other'), suggest('c', 'https://shop.example.com/db24'), suggest('d', 'https://shop.example.com/db24', 'a mat'));
  found.content.unshift(
    { type: 'server_tool_use', id: 's', name: 'web_search', input: { query: '24 kg dumbbell UK £' } },
    { type: 'web_search_tool_result', tool_use_id: 's', content: [{ type: 'web_search_result', url: 'https://shop.example.com/db24', title: '24 kg dumbbell' }] },
  );
  const r = await run([uses(['a', 'open_guide', { names: ['buying'] }]), found, text('A 24 kg dumbbell, £55. You have had reps to spare at 20 for four sessions.')], data({ parts: BOOK, domain: 'train', text: 'what should I buy?' }));
  assert.equal(names(r.client.requests[0]).includes('web_search'), false);
  assert.equal(names(r.client.requests[1]).includes('web_search'), true);
  assert.deepEqual(refusals(r, 2), ['page', 'ok', 'suggested']);
  assert.equal(r.reply.actions[0].input.url, 'https://shop.example.com/db24');
});
