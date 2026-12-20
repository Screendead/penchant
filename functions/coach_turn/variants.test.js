'use strict';

const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const { coachTurn, decodeCarry } = require('./turn.js');
const { SPECIALISTS, VARIANTS } = require('./abilities.js');
const { logFields } = require('./log.js');
const catalogue = require('./catalogue.js');

const NOW = Date.UTC(2026, 11, 19, 12, 0, 0);
const TURN = '0b9a3c1e-5f2d-4c7a-9e1b-2d3f4a5b6c7d';
const SWITCH_CAPS = [
  'coach1', 'block.review', 'block.confirm', 'block.link', 'block.replies', 'block.meal', 'block.aim', 'block.planPreview',
  'block.sessionPreview', 'block.progress', 'route.training', 'route.food', 'route.training.plan',
];
const M3_CAPS = ['coach1', 'block.review', 'block.confirm', 'block.link', 'block.replies'];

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
    store,
    collection: (c) => ({ doc: (id) => docRef(`${c}/${id}`) }),
    async runTransaction(fn) {
      return fn({ get: (ref) => ref.get(), set: (ref, data) => store.set(ref.key, data) });
    },
  };
}

// Replies from a queue; a reply 'hang' waits for the request's signal.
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
              await new Promise((_, reject) => opts.signal.addEventListener('abort', () => reject(Object.assign(new Error('aborted'), { name: 'AbortError' }))));
            }
            return { usage: { input_tokens: 1, output_tokens: 1 }, ...next };
          },
        };
      },
    },
  };
}

const text = (t) => ({ stop_reason: 'end_turn', content: [{ type: 'text', text: t }] });
const json = (o) => text(JSON.stringify(o));
const uses = (...calls) => ({
  stop_reason: 'tool_use',
  content: calls.map(([id, name, input]) => ({ type: 'tool_use', id, name, input })),
});
const routed = (ability, domain) =>
  json({ ability, domain, sure: 'yes', short: false, clarify: [], clarifyQuestion: '', why_none: '' });

function data(extra = {}) {
  return {
    v: 1, caps: SWITCH_CAPS, turnId: TURN, round: 0, ability: null, trigger: 'message', text: 'what did I eat',
    card: {
      now: NOW, timeZone: 'Europe/London', locale: 'en_GB', units: 'metric', country: 'GB', areas: ['habits', 'food'],
      has: {}, habits: [{ n: 1, name: 'Coffee', unit: 'cups', archived: false }], needs: [], recent: [], hint: null,
    },
    parts: {}, carry: null, toolResults: [], ...extra,
  };
}

const consentOf = (areas) => ({ 'accountState/u1': { consent: { version: 1, areas, at: NOW } } });
const ALL = consentOf(['habits', 'food', 'training', 'health', 'notes']);
const verified = { uid: 'u1', token: { email_verified: true, firebase: { sign_in_provider: 'password' } } };

async function run({ reqData = data(), replies = [], docs = ALL } = {}) {
  const client = fakeClient(replies);
  const logs = [];
  const result = await coachTurn(
    { auth: verified, app: {}, data: reqData, acceptsStreaming: false },
    { sendChunk: async () => {} },
    { db: fakeDb(docs), client, now: () => NOW, requireAppCheck: true, unauthenticated: () => new Error('no'), log: (f) => logs.push(f) },
  );
  return { result, client, logs };
}

test('a build without the switch caps gets today\'s talk for a food question, with no new area asked', async () => {
  const r = await run({ reqData: data({ caps: M3_CAPS }), replies: [routed('talk', 'food'), text('Protein.')], docs: consentOf(['habits']) });
  assert.equal(r.result.done.reason, 'ok');
  assert.equal(r.result.done.variant, 'general');
  assert.deepEqual(r.client.requests[1].tools.map((t) => t.name), SPECIALISTS.talk.tools.map((t) => t.name));
  assert.deepEqual(r.client.requests[1].system, r.client.requests[1].system.slice(0, 2));
  assert.equal(r.client.requests[1].system[0].text.includes('about food'), false);
});

test('food: the switch build gets the food tools, needs the food area, and a meal is a meal.log proposal', async () => {
  const meal = { day: '2026-12-19', time: '08:00', text: 'two eggs', items: [{ name: 'egg', amount: 2, unit: 'serving', nutrients: { kcal: 140, proteinG: 12 } }] };
  const r = await run({ replies: [routed('talk', 'food'), uses(['t1', 'log_meal', meal], ['t2', 'show_block', { kind: 'aim', alt: 'Your day against the aim' }]), text('Logged?')] });
  assert.equal(r.result.done.reason, 'ok');
  assert.equal(r.result.done.variant, 'food');
  const names = r.client.requests[1].tools.map((t) => t.name);
  for (const n of ['log_meal', 'fix_meal', 'save_food', 'weight_log', 'set_area', 'show_block']) assert.ok(names.includes(n), n);
  assert.deepEqual(r.result.done.reply.actions, [{ tool: 'meal.log', input: meal }]);
  assert.deepEqual(r.result.done.reply.blocks, [{ type: 'aim', id: 'b1', alt: 'Your day against the aim' }]);
  assert.deepEqual(r.logs.at(-1).variant, 'food');

  const noFood = await run({ replies: [routed('talk', 'food')], docs: consentOf(['habits']) });
  assert.equal(noFood.result.done.reason, 'areaMissing');
});

test('food: a meal too old is refused by the frozen check; weight.log takes the catalogue\'s shape', async () => {
  const old = { day: '2026-12-01', text: 'pie', items: [{ name: 'pie', amount: 1, unit: 'serving', nutrients: { kcal: 400 } }] };
  const r = await run({ replies: [routed('talk', 'food'), uses(['t1', 'log_meal', old], ['t2', 'weight_log', { value: 80, unit: 'kg' }], ['t3', 'weight_log', { kg: 80 }]), text('Done?')] });
  assert.deepEqual(r.result.done.reply.actions, [{ tool: 'weight.log', input: { value: 80, unit: 'kg' } }]);
  const results = r.client.requests[2].messages.at(-1).content;
  assert.deepEqual(results.map((x) => x.content), ['refused: too_old', 'proposed: the person confirms it on a card', 'refused: shape']);
});

test('every variant\'s tool names are ones the API takes, and none is strict', () => {
  for (const spec of Object.values(VARIANTS)) {
    for (const t of spec.tools) {
      assert.match(t.name, /^[a-zA-Z0-9_-]{1,64}$/);
      if (spec.actionTools.some((a) => a.name === t.name)) assert.notEqual(t.strict, true, t.name);
    }
    assert.equal(new Set(spec.tools.map((t) => t.name)).size, spec.tools.length);
  }
});

test('train: set_week is checked by the frozen checks; the need names the variant and the carry keeps it', async () => {
  const caps = SWITCH_CAPS;
  const first = await run({ replies: [routed('talk', 'train'), uses(['l1', 'look_up', { part: 'habits', range: { days: 7 } }])], reqData: data({ caps }) });
  assert.equal(first.result.type, 'need');
  assert.equal(first.result.variant, 'train');
  assert.equal(decodeCarry(first.result.carry).v, 'train');
  const next = data({
    round: 1, ability: 'talk', carry: first.result.carry,
    toolResults: [{ id: 'l1', tool: 'look_up', output: { habits: [] }, areas: ['habits'] }],
  });
  const r = await run({ reqData: next, replies: [
    uses(['s1', 'set_week', { weekStart: '2026-12-22', sessions: [], why: 'Rest.' }], ['s2', 'set_week', { weekStart: '2026-12-21', sessions: [], why: 'Rest.' }]),
    text('Next week is rest.'),
  ] });
  assert.equal(r.result.done.variant, 'train');
  assert.ok(r.client.requests[0].tools.some((t) => t.name === 'set_week'));
  assert.deepEqual(r.result.done.reply.actions, [{ tool: 'plan.setWeek', input: { weekStart: '2026-12-21', sessions: [], why: 'Rest.' } }]);
  assert.equal(r.client.requests[1].messages.at(-1).content[0].content, 'refused: week_start');

  const noTraining = await run({ replies: [routed('talk', 'train')], docs: consentOf(['habits', 'food']) });
  assert.equal(noTraining.result.done.reason, 'areaMissing');
});

test('show_block: each kind needs its cap and its fields', async () => {
  const caps = SWITCH_CAPS.filter((c) => c !== 'block.progress');
  const r = await run({ reqData: data({ caps }), replies: [routed('talk', 'train'), uses(
    ['b1', 'show_block', { kind: 'progress', alt: 'Progress' }],
    ['b2', 'show_block', { kind: 'planPreview', weekStart: '2026-12-22', alt: 'Next week' }],
    ['b3', 'show_block', { kind: 'planPreview', weekStart: '2026-12-21', alt: 'Next week' }],
    ['b4', 'show_block', { kind: 'sessionPreview', ref: '2026-12-21/0', alt: 'Monday' }],
    ['b5', 'show_block', { kind: 'meal', meal: 'e1', alt: 'Breakfast' }],
  ), text('Here.')] });
  assert.deepEqual(r.result.done.reply.blocks, [
    { type: 'planPreview', id: 'b1', alt: 'Next week', weekStart: '2026-12-21' },
    { type: 'sessionPreview', id: 'b2', alt: 'Monday', ref: '2026-12-21/0' },
  ]);
  const results = r.client.requests[2].messages.at(-1).content.map((x) => x.content);
  assert.match(results[0], /^needs_update/);
  assert.match(results[1], /Monday/);
  assert.match(results[4], /not a block this coach shows/);
});

test('weekStart: a plan turn with no text runs on opus and must end with set_week', async () => {
  const reqData = data({ trigger: 'weekStart', ability: 'talk', text: null });
  const r = await run({ reqData, replies: [text('All set.'), uses(['s1', 'set_week', { weekStart: '2026-12-21', sessions: [], why: 'Rest.' }]), text('Next week planned.')] });
  assert.equal(r.result.done.reason, 'ok');
  assert.equal(r.result.done.variant, 'train');
  assert.equal(r.client.requests[0].model, 'claude-opus-5-5');
  assert.equal(r.client.requests[0].output_config.effort, 'medium');
  assert.equal(r.client.requests[1].messages.at(-1).content[0].text, 'End with set_week.');
  assert.equal(r.result.done.reply.actions[0].tool, 'plan.setWeek');
  const never = await run({ reqData, replies: [text('a'), text('b')] });
  assert.equal(never.result.done.reason, 'other');
  assert.equal((await run({ reqData: data({ trigger: 'intakeDone', ability: null, text: null }) })).result.done.reason, 'invalid');
});

const breachData = (extra = {}) => data({
  trigger: 'breach', ability: 'talk', text: null,
  parts: { breach: { kind: 'hr_high', step: 2, value: 182, bpm: 182 }, plan: { live: { ref: '2026-12-19/0' }, menu: [] } },
  ...extra,
});

test('breach: sonnet low, exactly one decide, needs the health area', async () => {
  const r = await run({ reqData: breachData(), replies: [
    uses(['d1', 'decide', { verdict: 'rest', why: 'Heart rate is high, take a minute.', restSec: 60 }], ['d2', 'decide', { verdict: 'end', why: 'Stop.' }]),
    text(''),
  ] });
  assert.equal(r.result.done.reason, 'ok');
  assert.equal(r.result.done.variant, 'train');
  assert.equal(r.client.requests[0].model, 'claude-sonnet-5-5');
  assert.equal(r.client.requests[0].output_config.effort, 'low');
  assert.deepEqual(r.client.requests[0].tools.map((t) => t.name), ['decide', 'adjust_dose', 'swap_exercise']);
  assert.deepEqual(r.result.done.reply.actions, [{ tool: 'session.decide', input: { verdict: 'rest', why: 'Heart rate is high, take a minute.', restSec: 60 } }]);
  assert.equal(r.result.done.reply.text, 'Heart rate is high, take a minute.');
  assert.equal(r.client.requests[1].messages.at(-1).content[1].content, 'one_decide');

  const none = await run({ reqData: breachData(), replies: [text('Keep going.')] });
  assert.equal(none.result.done.reason, 'other');
  const stopCarryOn = await run({ reqData: breachData({ parts: { breach: { kind: 'hr_stop', step: 0, value: 200, bpm: 200 } } }), replies: [uses(['d1', 'decide', { verdict: 'carry_on', why: 'Fine.' }]), text('')] });
  assert.equal(stopCarryOn.result.done.reason, 'other');
  assert.equal((await run({ reqData: breachData(), docs: consentOf(['habits', 'food', 'training']) })).result.done.reason, 'areaMissing');
  assert.equal((await run({ reqData: breachData({ parts: {} }) })).result.done.reason, 'invalid');
});

test('breach: past its limit the turn ends as timeout', async () => {
  const was = VARIANTS.breach.limitMs;
  VARIANTS.breach.limitMs = 20;
  try {
    const r = await run({ reqData: breachData(), replies: ['hang'] });
    assert.equal(r.result.done.reason, 'timeout');
  } finally {
    VARIANTS.breach.limitMs = was;
  }
});

test('labelPhoto goes to the model as an image once; the carry holds words in its place', async () => {
  const photo = `/9j/${'A'.repeat(100)}`;
  const r = await run({ reqData: data({ parts: { labelPhoto: photo } }), replies: [routed('talk', 'food'), uses(['l1', 'look_up', { part: 'habits', range: { days: 7 } }])] });
  const content = r.client.requests[1].messages[0].content;
  assert.deepEqual(content[1], { type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: photo } });
  assert.equal(content[0].text.includes(photo), false);
  assert.equal(JSON.stringify(decodeCarry(r.result.carry).m).includes(photo), false);
  assert.equal((await run({ reqData: data({ parts: { labelPhoto: 'not a jpeg' } }) })).result.done.reason, 'invalid');
});

const logPart = () => {
  const dates = [];
  for (let d = 5; d <= 19; d++) {
    const date = `2026-12-${String(d).padStart(2, '0')}`;
    dates.push({ date, weekday: ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][(new Date(`${date}T00:00:00Z`).getUTCDay() + 6) % 7] });
  }
  return { mode: 'days', text: 'coffee and toast at 8, soup at 1', now: '2026-12-19T14:00', dates, habits: [{ id: 1, name: 'Coffee', unit: 'cups', unit_one: 'cup' }] };
};

test('log: meal.log beside entries for a switch build with food; none for any other', async () => {
  const n = (kcal) => ({ kcal, proteinG: 5, carbG: 30, fatG: 2, fibreG: 3 });
  const toast = { day: '2026-12-19', time: '08:00', text: 'toast', items: [{ name: 'toast', amount: 2, unit: 'serving', nutrients: n(160) }] };
  const out = {
    entries: [{ habit: 1, amount: 1, date: '2026-12-19', time: '08:00', note: '', tags: [] }],
    meals: [toast, { ...toast, text: 'again' }, { day: '2026-12-19', time: null, text: 'soup', items: [{ name: 'soup', amount: 300, unit: 'ml', nutrients: n(150) }] }, { day: '2026-11-01', time: null, text: 'old', items: [] }],
  };
  const reqData = data({ ability: 'log', parts: { log: logPart() } });
  const r = await run({ reqData, replies: [json(out)] });
  assert.equal(r.result.done.reason, 'ok');
  assert.ok('meals' in r.client.requests[0].output_config.format.schema.properties);
  assert.deepEqual(r.result.done.reply.actions.map((a) => a.tool), ['entry.log', 'meal.log', 'meal.log']);
  assert.deepEqual(r.result.done.reply.actions[1].input, toast);
  assert.deepEqual(r.result.done.reply.actions[2].input, { day: '2026-12-19', text: 'soup', items: [{ name: 'soup', amount: 300, unit: 'ml', nutrients: n(150) }] });

  const m3 = await run({ reqData: data({ ability: 'log', caps: M3_CAPS, parts: { log: logPart() } }), replies: [json(out)] });
  assert.equal('meals' in m3.client.requests[0].output_config.format.schema.properties, false);
  assert.deepEqual(m3.result.done.reply.actions.map((a) => a.tool), ['entry.log']);
  const noFood = await run({ reqData, replies: [json(out)], docs: consentOf(['habits']) });
  assert.deepEqual(noFood.result.done.reply.actions.map((a) => a.tool), ['entry.log']);
});

test('the vendored catalogue is the shared fixture, and its check gives each case its recorded outcome', () => {
  const here = fs.readFileSync(path.join(__dirname, 'actions.schema.json'));
  const folder = path.join(__dirname, '..', '..', 'fixtures', 'coach');
  assert.ok(here.equals(fs.readFileSync(path.join(folder, 'actions.schema.json'))));
  const cases = JSON.parse(fs.readFileSync(path.join(folder, 'actions.fixture.json'), 'utf8')).cases;
  for (const c of cases) assert.equal(catalogue.check(catalogue.CATALOGUE.actions[c.tool].input, c.input), c.stateless, c.name);
});

test('the log keeps variant and opus as codes', () => {
  assert.deepEqual(logFields({ variant: 'breach', model: 'claude-opus-5-5', trigger: 'weekStart' }), { variant: 'breach', model: 'claude-opus-5-5', trigger: 'weekStart' });
});

// Week planning: the meal plan's actions, a day a turn.
const MEAL_CAPS = [...SWITCH_CAPS, 'meals1', 'block.mealDays'];
const dish = (name) => ({
  name, servings: 2, per: { kcal: 550, proteinG: 38, carbG: 45, fatG: 20, fibreG: 5 }, minutes: 30,
  ingredients: [{ name: 'Cod', amount: 400, unit: 'g' }], steps: ['Heat the oven.', 'Bake the fish.', 'Serve.'],
});
const planMeal = (day, name = 'Fish pie', slot = 'dinner') => ({ day, slot, dish: dish(name) });

test('food: the frozen tools the food variant had keep their definitions', () => {
  const coachTalk = require('../coach_talk.js');
  const frozen = new Map(coachTalk.TOOLS6.map((t) => [t.name, t]));
  const tools = new Map(VARIANTS.food.tools.map((t) => [t.name, t]));
  for (const n of ['log_meal', 'fix_meal', 'save_food']) {
    assert.deepEqual(tools.get(n).input_schema, frozen.get(n).input_schema, n);
    assert.equal(tools.get(n).description, frozen.get(n).description, n);
  }
  for (const n of ['weight_log', 'set_area']) assert.ok(tools.has(n), n);
});

test('food: the meal plan, kitchen and child tools come from the catalogue, and no shopping or spend tool is offered', () => {
  const ids = VARIANTS.food.actionTools.map((t) => t.id);
  for (const id of ['mealPlan.editMeal', 'mealPlan.had', 'mealPlan.setCook', 'kitchen.add', 'kitchen.set', 'kitchen.edit', 'kitchen.use', 'kitchen.remove', 'child.draft']) {
    const t = VARIANTS.food.actionTools.find((a) => a.id === id);
    assert.ok(t, id);
    assert.equal(t.cap, 'meals1', id);
    assert.deepEqual(t.tool.input_schema, catalogue.modelSchema(catalogue.entry(id).input), id);
    assert.ok(!t.tool.description.startsWith('Propose '), `${id} has its own words`);
  }
  assert.ok(!ids.some((id) => id.startsWith('shopping.') || id.startsWith('spend.') || id === 'mealPlan.set'));
});

test('food: a plan shows its days and proposes one day; a second day in the turn is refused in words', async () => {
  const r = await run({
    reqData: data({ caps: MEAL_CAPS, text: 'plan dinners Saturday to Monday' }),
    replies: [
      routed('talk', 'food'),
      uses(
        ['b1', 'show_block', { kind: 'mealDays', days: ['2026-12-21', '2026-12-19', '2026-12-20'], alt: 'Dinners for three days' }],
        ['p1', 'plan_meal', planMeal('2026-12-19')],
        ['p2', 'plan_meal', planMeal('2026-12-20', 'Chilli')],
      ),
      uses(['p3', 'plan_meal', planMeal('2026-12-19', 'Fruit salad', 'snack')]),
      text('Saturday is fish pie.'),
    ],
  });
  assert.equal(r.result.done.reason, 'ok');
  assert.equal(r.result.done.variant, 'food');
  assert.deepEqual(r.result.done.reply.blocks, [{ type: 'mealDays', id: 'b1', alt: 'Dinners for three days', days: ['2026-12-19', '2026-12-20', '2026-12-21'] }]);
  assert.deepEqual(r.result.done.reply.actions, [
    { tool: 'mealPlan.editMeal', input: planMeal('2026-12-19') },
    { tool: 'mealPlan.editMeal', input: planMeal('2026-12-19', 'Fruit salad', 'snack') },
  ]);
  const results = r.client.requests[2].messages.at(-1).content.map((x) => x.content);
  assert.equal(results[0], 'shown');
  assert.match(results[1], /^proposed/);
  assert.equal(results[2], 'one_day: this turn plans 2026-12-19; the phone asks for the next day');
  assert.ok(r.client.requests[1].system[0].text.includes('one day per turn'));
});

test('food: a plan day before today or past two weeks is refused, and so are days a block cannot show', async () => {
  const r = await run({
    reqData: data({ caps: MEAL_CAPS }),
    replies: [
      routed('talk', 'food'),
      uses(
        ['p1', 'plan_meal', planMeal('2026-12-18')],
        ['p2', 'plan_meal', planMeal('2027-01-02')],
        ['p3', 'plan_meal', planMeal('2027-01-01')],
        ['b1', 'show_block', { kind: 'mealDays', days: ['2026-12-18'], alt: 'Days' }],
        ['b2', 'show_block', { kind: 'mealDays', days: ['2026-12-19', '2026-12-19'], alt: 'Days' }],
        ['b3', 'show_block', { kind: 'mealDays', days: [], alt: 'Days' }],
      ),
      text('New Year\'s Day is fish pie.'),
    ],
  });
  const results = r.client.requests[2].messages.at(-1).content.map((x) => x.content);
  assert.deepEqual(results.slice(0, 2), ['refused: day: plan from today to two weeks ahead', 'refused: day: plan from today to two weeks ahead']);
  assert.match(results[2], /^proposed/);
  assert.deepEqual(results.slice(3), ['invalid: day: plan from today to two weeks ahead', 'invalid: one to seven different days', 'invalid: one to seven different days']);
  assert.deepEqual(r.result.done.reply.actions.map((a) => a.input.day), ['2027-01-01']);
});

test('food: a switch build without the meal plan cap is refused the new tools; a draft child with a ladder step is clinical', async () => {
  const old = await run({ replies: [routed('talk', 'food'), uses(['p1', 'plan_meal', planMeal('2026-12-19')], ['k1', 'kitchen_add', { items: [{ name: 'Rice', place: 'cupboard' }] }]), text('Fish pie?')] });
  assert.deepEqual(old.client.requests[2].messages.at(-1).content.map((x) => x.content), [
    'needs_update: this app cannot make that change', 'needs_update: this app cannot make that change',
  ]);
  assert.deepEqual(old.result.done.reply.actions, []);

  const r = await run({
    reqData: data({ caps: MEAL_CAPS }),
    replies: [routed('talk', 'food'), uses(['c1', 'child_draft', { childId: 'c1', ladder: { step: 3 } }], ['k1', 'kitchen_add', { items: [{ name: 'Rice', place: 'cupboard', amount: 1000, unit: 'g' }] }]), text('Added.')],
  });
  assert.deepEqual(r.client.requests[2].messages.at(-1).content.map((x) => x.content), ['refused: clinical', 'proposed: the person confirms it on a card']);
  assert.deepEqual(r.result.done.reply.actions.map((a) => a.tool), ['kitchen.add']);
});

test('planDay: the phone\'s ask for the next day goes to the food variant unrouted, and needs words', async () => {
  const ask = data({ caps: MEAL_CAPS, ability: 'talk', trigger: 'planDay', text: 'Plan Sunday 20 December (2026-12-20) only, as asked: "dinners to Monday".' });
  const r = await run({ reqData: ask, replies: [uses(['p1', 'plan_meal', planMeal('2026-12-20', 'Chilli')]), text('Sunday is chilli.')] });
  assert.equal(r.client.requests.length, 2);
  assert.ok(r.client.requests[0].tools.some((t) => t.name === 'plan_meal'));
  assert.equal(r.result.done.variant, 'food');
  assert.deepEqual(r.result.done.reply.actions, [{ tool: 'mealPlan.editMeal', input: planMeal('2026-12-20', 'Chilli') }]);

  for (const bad of [{ text: null }, { text: '  ' }, { ability: null }, { ability: 'ask' }]) {
    assert.equal((await run({ reqData: { ...ask, ...bad } })).result.done.reason, 'invalid', JSON.stringify(bad));
  }
});

test('food: a planning turn that runs out of model calls keeps the day it proposed', async () => {
  const again = () => uses([`s${Math.random()}`, 'show_block', { kind: 'aim', alt: 'Your aim' }]);
  const r = await run({
    reqData: data({ caps: MEAL_CAPS, ability: 'talk', trigger: 'planDay', text: 'Plan Sunday (2026-12-20) only.' }),
    replies: [uses(['p1', 'plan_meal', planMeal('2026-12-20')]), again(), again(), again(), again(), again()],
  });
  assert.equal(r.result.done.reason, 'ok');
  assert.deepEqual(r.result.done.reply.actions.map((a) => a.tool), ['mealPlan.editMeal']);

  const none = await run({ replies: [routed('talk', 'food'), again(), again(), again(), again(), again(), again()] });
  assert.equal(none.result.done.reason, 'other');
});

test('no strict tool carries numeric bounds, which the API refuses in a strict schema', () => {
  const bounded = (node) => node != null && typeof node === 'object' &&
    (['minimum', 'maximum', 'exclusiveMinimum', 'exclusiveMaximum'].some((k) => k in node) || Object.values(node).some(bounded));
  for (const spec of [...Object.values(SPECIALISTS), ...Object.values(VARIANTS)]) {
    for (const t of spec.tools || []) if (t.strict) assert.equal(bounded(t.input_schema), false, t.name);
  }
});
