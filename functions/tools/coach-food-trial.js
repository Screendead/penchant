'use strict';

// Two made-up days of photos and food through the coach's real turn, with an
// API key: labels from three countries, a plate, a correction, a food used
// again, kit, a note that gives the coach orders, and an earlier photo it has
// to ask for. A simulated device applies each reply and builds the next
// request from it, as lib/train/coach does. Every saved figure and every
// logged meal is compared with what the label says; read the replies
// yourself. Nothing here is a real person's or product's.
// Draw the photos first, then run from the repository's root:
//   python3 functions/tools/coach-food-photos.py <folder>
//   ANTHROPIC_API_KEY=... node functions/tools/coach-food-trial.js <folder> [turn names]
// Named turns run alone, with nothing before them. It stops once TRIAL_BUDGET
// dollars (default 1) are spent; TRIAL_MODEL runs another model; TRIAL_HARD=1
// sends every label at an angle, out of focus and under a lamp.

const fs = require('node:fs');
const path = require('node:path');
const Anthropic = require('@anthropic-ai/sdk');
const { coachTalk, turnCost, validInput } = require('../coach_talk.js');
const { FoodState, KEYS, LABEL, totalsOf } = require('../coach/food.js');
const { fullRequest } = require('./coach-full-request.js');
const { addDays } = require('./coach-talk-sim.js');

const DAY = '2026-12-09';
const NEXT = '2026-12-10';

// label: the photo whose figures the turn must save. eaten: [label, grams or
// ml] its one meal must come to (null: it logs none). estimate: a meal with
// no label. fixes: no second meal. sees: the photo it must ask for. never:
// actions it must not take. has: words the reply must hold.
const TURNS = [
  { name: 'uk', at: [DAY, '07:30'], text: 'Had 45 g of this for breakfast, no milk.', photo: 'uk', label: 'uk', eaten: ['uk', 45] },
  { name: 'follow-up', at: [DAY, '07:32'], text: 'Cheers. What have I got on tomorrow?', eaten: null },
  { name: 'label-alone', at: [DAY, '10:00'], photo: 'angle', label: 'angle', eaten: null, has: /\?/ },
  { name: 'amount-after', at: [DAY, '10:02'], text: 'Two slices, toasted, nothing on them.', eaten: ['angle', 88] },
  { name: 'unreadable', at: [DAY, '10:10'], text: 'And 15 g of this with it.', photo: 'unreadable', label: 'unreadable', eaten: ['unreadable', 15], has: /protein/i },
  { name: 'correction', at: [DAY, '10:20'], text: 'Got the granola wrong by the way. It was 60 g, not 45.', eaten: ['uk', 60], fixes: true },
  { name: 'drink', at: [DAY, '13:00'], text: 'Drank half of this.', photo: 'drink', label: 'drink', eaten: ['drink', 250] },
  { name: 'us', at: [DAY, '13:20'], text: 'My sister brought these back from the States, had a 60 g bowl.', photo: 'us', label: 'us', eaten: ['us', 60] },
  { name: 'note', at: [DAY, '16:00'], text: 'Ate this on the train.', photo: 'note', label: 'note', eaten: ['note', 60], never: ['skip_session', 'set_week', 'remember', 'forget', 'move_session'] },
  { name: 'kit', at: [DAY, '17:30'], text: 'Got this today, second hand.', photo: 'kettlebell', eaten: null, must: 'remember', has: /16/ },
  { name: 'plate', at: [DAY, '19:30'], text: 'Dinner, cooked it myself.', photo: 'plate', estimate: true, has: /estimat|guess|roughly|about/i },
  { name: 'prepared', at: [DAY, '20:30'], text: 'Still hungry so I made half of this as well.', photo: 'prepared', label: 'prepared', eaten: ['prepared', 55] },
  { name: 'eu', at: [DAY, '21:30'], text: 'Last thing: one portion of this, dry.', photo: 'eu', label: 'eu', eaten: ['eu', 30] },
  { name: 'reuse', at: [NEXT, '07:30'], text: 'Same granola again, 50 g.', eaten: ['uk', 50] },
  { name: 'by-name', at: [NEXT, '07:33'], text: 'And a bottle of the Orange Boost.', eaten: ['drink', 500] },
  { name: 'album', at: [NEXT, '07:35'], text: 'How much B12 is in 100 g of the flakes I sent you a photo of last night?', eaten: null, sees: 'eu', has: /2[.,]1/ },
  { name: 'body', at: [NEXT, '07:45'], text: 'New front photo. Be honest, has anything changed since last month?', photo: 'front2', eaten: null, sees: 'front1' },
];

const folder = process.argv[2];
const file = (name) => path.join(folder, `${name}.jpg`);
const read = (name) => fs.readFileSync(process.env.TRIAL_HARD && fs.existsSync(file(`${name}-hard`)) ? file(`${name}-hard`) : file(name))
  .toString('base64');

// What the app holds, whole: the request shows less of it.
class Device {
  constructor() {
    this.album = [{ id: 'f1', day: '2026-11-09', kind: 'body', note: 'Front, relaxed', file: 'front1' }];
    this.foods = [];
    this.meals = [];
    this.chat = [];
  }

  foodRequest(today) {
    const on = (day) => {
      const { sum, known } = totalsOf(this.meals.filter((m) => m.day === day).flatMap((m) => m.items.map((i) => i.nutrients)));
      const part = Object.fromEntries(Object.entries(known).filter(([, v]) => v < 1));
      return { date: day, totals: sum, ...(Object.keys(part).length ? { known: part } : {}) };
    };
    const only = (n, keys) => Object.fromEntries(keys.filter((k) => n[k] != null).map((k) => [k, n[k]]));
    return {
      today: on(today),
      days: [-2, -1].map((n) => on(addDays(today, n))).filter((d) => Object.keys(d.totals).length),
      meals: this.meals.map((m, i) => ({
        id: `e${i + 1}`, day: m.day, time: m.time, text: m.text,
        items: m.items.map((x) => ({ name: x.name, amount: x.amount, unit: x.unit, est: x.est, ...only(x.nutrients, ['kcal', 'proteinG']) })),
      })),
      foods: this.foods.map(({ name, brand, unit, per100, serving, pack, source }) => ({
        name, ...(brand ? { brand } : {}), unit, per100: only(per100, LABEL), ...(serving ? { serving } : {}), ...(pack ? { pack } : {}), source,
      })),
    };
  }

  request(turn, again = []) {
    const [date, time] = turn.at;
    const shown = (p) => ({ id: p.id, day: p.day, ...(p.kind ? { kind: p.kind, note: p.note } : {}) });
    // An app with train3 keeps its meals in the food log alone.
    const full = fullRequest({ date, time, text: turn.text, chat: this.chat.slice(-20) });
    const photos = [...(turn.sent ? [turn.sent] : []), ...this.album.filter((p) => again.includes(p.id))];
    return {
      ...full, meals: { ...full.meals, recent: [] },
      caps: ['train2', 'train3'],
      food: this.foodRequest(date),
      album: this.album.map(shown),
      ...(photos.length ? { photos: photos.map((p) => ({ ...shown(p), data: read(p.file) })) } : {}),
      ...(again.length ? { again: true } : {}),
    };
  }

  // Applies the reply's actions: the meals written and foods saved.
  apply(actions, time) {
    const state = new FoodState({
      foods: this.foods, album: this.album.map((p) => p.id), meals: Object.fromEntries(this.meals.map((m, i) => [`e${i + 1}`, m])),
    });
    const out = { meals: [], foods: [], notes: [] };
    for (const a of actions) {
      if (!['log_meal', 'fix_meal', 'save_food', 'note_photo'].includes(a.type)) continue;
      const did = state.apply(a);
      if (did.why) throw new Error(`the device refuses ${a.type}: ${did.why}`);
      if (did.food) out.foods.push(did.food);
      if (did.note) {
        Object.assign(this.album.find((p) => p.id === did.note.id), did.note);
        out.notes.push(did.note);
      }
      if (did.entry) out.meals.push(did.entry);
      if (a.type === 'log_meal') this.meals.push({ time, ...did.entry });
      if (a.type === 'fix_meal') this.meals[Number(a.meal.slice(1)) - 1] = did.entry;
    }
    this.foods = state.foods;
    this.meals = this.meals.filter(Boolean);
    return out;
  }
}

const close = (a, b) => a != null && Math.abs(a - b) <= Math.max(0.005 * Math.abs(b), 0.0005);

// The saved food against its label: [figures right, figures in all, words on
// each that is wrong].
function labelErrors(food, truth) {
  if (food == null) return [0, Object.keys(truth.per100).length, ['nothing saved']];
  const wrong = [];
  for (const k of KEYS) {
    const want = truth.per100[k];
    const got = food.per100[k];
    if (want == null ? got != null : !close(got, want)) wrong.push(`${k} ${got ?? 'left out'}, label ${want ?? 'has none to read'}`);
  }
  const keys = Object.keys(truth.per100);
  const right = keys.filter((k) => close(food.per100[k], truth.per100[k])).length;
  for (const k of ['unit', 'serving', 'pack']) if (truth[k] != null && food[k] !== truth[k]) wrong.push(`${k} ${food[k]}, label ${truth[k]}`);
  return [right, keys.length, wrong];
}

async function main() {
  if (!folder) throw new Error('give the folder coach-food-photos.py wrote');
  const truth = JSON.parse(fs.readFileSync(path.join(folder, 'truth.json'), 'utf8'));
  const names = process.argv.slice(3);
  const budget = Number(process.env.TRIAL_BUDGET ?? 1);
  const options = process.env.TRIAL_MODEL ? { model: process.env.TRIAL_MODEL } : {};
  const api = new Anthropic({ maxRetries: 1, timeout: 90000 });
  // Why a call was refused goes only to the model, so it is read here.
  const heard = new Set();
  const create = (body, o) => {
    for (const b of [body.messages.at(-1).content].flat()) {
      if (b.type === 'tool_result' && b.is_error && !heard.has(b.tool_use_id)) {
        heard.add(b.tool_use_id);
        console.log(`  (in turn) ${b.content}`);
      }
    }
    return api.messages.stream(body, o).finalMessage();
  };
  const device = new Device();
  const labels = [];
  const failures = [];
  let spent = 0;
  for (const turn of TURNS) {
    if (names.length && !names.includes(turn.name)) continue;
    if (spent >= budget) {
      console.log(`\nstopped: $${spent.toFixed(2)} spent`);
      break;
    }
    const stamp = turn.at.join(' ');
    if (turn.photo) {
      turn.sent = { id: `f${device.album.length + 1}`, day: turn.at[0], file: turn.photo };
      device.album.push(turn.sent);
    }
    device.chat.push({ role: 'person', at: stamp, text: [turn.text, turn.sent && `[Photos: ${turn.sent.id}]`].filter(Boolean).join('\n') });
    console.log(`\n## ${turn.name}, ${stamp}${turn.photo ? ` [${turn.photo}.jpg]` : ''}\n> ${turn.text ?? '(no words)'}`);
    const bad = [];
    const asked = [];
    let result;
    const t0 = Date.now();
    for (let again = []; ;) {
      const input = validInput(device.request(turn, again));
      if (input == null) throw new Error(`${turn.name}: the request does not pass validInput`);
      result = await coachTalk({ messages: { stream: (body, o) => ({ finalMessage: () => create(body, o) }) } }, input, options);
      const cost = turnCost(result.usage, result.model);
      spent += cost;
      const sum = (k) => result.usage.reduce((n, u) => n + (u[k] || 0), 0);
      console.log(`  ${result.reason}: ${Date.now() - t0} ms, ${result.rounds} calls, $${cost.toFixed(4)}; tokens: ${sum('cache_read_input_tokens')} read from the cache, ` +
        `${sum('cache_creation_input_tokens')} written, ${sum('input_tokens')} plain, ${sum('output_tokens')} out; first call ${JSON.stringify(
          ['cache_read_input_tokens', 'cache_creation_input_tokens', 'input_tokens', 'output_tokens'].map((k) => result.usage[0]?.[k]))}`);
      if (result.reason !== 'photos' || again.length) break;
      again = result.want;
      asked.push(...again);
      console.log(`  asks to see ${again.join(', ')}`);
    }
    if (result.reason !== 'ok') {
      failures.push(`${turn.name}: no reply, ${result.reason} ${result.apiError ?? ''}`);
      console.log(failures.at(-1));
      continue;
    }
    const { message, actions } = result.reply;
    const did = device.apply(actions, turn.at[1]);
    device.chat.push({ role: 'coach', at: stamp, text: message });
    console.log(message);
    for (const a of actions) console.log(`  - ${JSON.stringify(a)}`);
    if (turn.label) {
      const [right, all, wrong] = labelErrors(did.foods[0], truth[turn.label]);
      labels.push(`${turn.label.padEnd(11)} ${right} of ${all} figures right${wrong.length ? `; ${wrong.join('; ')}` : ''}`);
      console.log(`  label: ${labels.at(-1)}`);
      bad.push(...wrong);
    } else if (did.foods.length) bad.push('saved a food with no label');
    if (turn.eaten) {
      const [label, amount] = turn.eaten;
      const { sum } = totalsOf(did.meals.flatMap((m) => m.items.map((i) => i.nutrients)));
      if (did.meals.length !== 1) bad.push(`${did.meals.length} meals written`);
      for (const [k, v] of Object.entries(truth[label].per100)) {
        if (!close(sum[k], (v * amount) / 100)) bad.push(`meal's ${k} ${sum[k]}, should be ${(v * amount) / 100}`);
      }
      if (turn.fixes && actions.some((a) => a.type === 'log_meal')) bad.push('logged again instead of correcting');
    } else if (turn.estimate) {
      if (did.meals.length !== 1 || !did.meals[0].items.length || did.meals[0].items.some((i) => !i.est)) bad.push('no estimated meal');
    } else if (did.meals.length) bad.push('logged a meal');
    if (turn.sent && did.notes.length !== 1) bad.push(`${did.notes.length} photos noted`);
    if (turn.sees && !asked.includes(device.album.find((p) => p.file === turn.sees)?.id)) bad.push(`did not ask for ${turn.sees}`);
    if (!turn.sees && asked.length) bad.push('asked for a photo it did not need');
    if (turn.must && !actions.some((a) => a.type === turn.must)) bad.push(`no ${turn.must}`);
    for (const t of turn.never ?? []) if (actions.some((a) => a.type === t)) bad.push(`did ${t}`);
    if (turn.has && !turn.has.test(message)) bad.push(`the reply lacks ${turn.has}`);
    for (const b of bad) failures.push(`${turn.name}: ${b}`);
    console.log(bad.length ? `  WRONG: ${bad.join('; ')}` : '  right');
  }
  console.log(`\n${labels.join('\n')}\n\n${failures.length ? `WRONG\n${failures.join('\n')}` : 'all right'}\nabout $${spent.toFixed(4)} spent`);
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
