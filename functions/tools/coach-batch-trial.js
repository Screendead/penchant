'use strict';

// Two made-up turns of a cooked batch through the coach's real turn
// (docs/fitness/coach-food-photos.md, "A cooked batch"): what went into a
// pot of chilli and what it weighed, then a portion of it by grams. The
// second request carries the batch as the device would have saved it. It
// prints every call with what the checks answered, the saved figures, the
// replies and the spend. Nothing here is a real person's or kitchen's. From
// the repository's root:
//   node functions/tools/coach-batch-trial.js [--dry]
// The key is ANTHROPIC_API_KEY, else read from the file ANTHROPIC_ENV names
// (a line ANTHROPIC_API_KEY=...); never printed. --dry builds and checks the
// requests without calling the API.

const fs = require('node:fs');
const { coachTalk, messageRequest, turnCost, validInput } = require('../coach_talk.js');
const { FoodState } = require('../coach/food.js');
const { fullRequest } = require('./coach-full-request.js');

const dry = process.argv.includes('--dry');
const T10 = ['train2', 'train3', 'train4', 'train5', 'train6', 'train7', 'train8', 'train9', 'train10'];
const DATE = '2026-12-14';
const TURNS = [
  { time: '19:30', text: 'I made a chilli: 500 g beef mince 5% fat, 2 onions, 1 red pepper, 2 x 400 g tins chopped tomatoes, 400 g tin kidney beans drained, 1 tbsp olive oil, spices. It made about 2.1 kg.' },
  { time: '20:15', text: 'I had 450 g of the chilli' },
];
const KITCHEN = [
  ['Beef mince 5% fat', 'fridge', 500, 'g'],
  ['Onions', 'cupboard', 5, 'item'],
  ['Red peppers', 'fridge', 3, 'item'],
  ['Chopped tomatoes', 'cupboard', 4, 'item'],
  ['Kidney beans', 'cupboard', 2, 'item'],
  ['Olive oil', 'cupboard', 500, 'ml'],
  ['Rice', 'cupboard', 1000, 'g'],
].map(([name, place, amount, unit], i) => ({ id: `i${i + 1}`, name, place, amount, unit }));
const TARGETS = { proteinLowG: 110, proteinAimLowG: 130, proteinAimHighG: 160, fatLowG: 50, fatHighG: 100, meals: 3 };
const ANSWERS = [
  ['goals', 'goals.main', 'Lose a bit of fat and get stronger.'],
  ['body', 'body.sex', 'Male'],
  ['body', 'body.height', '180'],
  ['body', 'body.weight', '84'],
  ['diet', 'diet.meals', '3'],
  ['diet', 'diet.way', 'Anything'],
  ['diet', 'diet.cook', '4'],
  ['diet', 'diet.leftovers', 'Happy to, cook once eat twice'],
].map(([section, id, a]) => ({ id, section, q: id, a, at: '2026-12-01' }));

function apiKey() {
  if (process.env.ANTHROPIC_API_KEY) return;
  if (!process.env.ANTHROPIC_ENV) throw new Error('Set ANTHROPIC_API_KEY, or ANTHROPIC_ENV to a file that holds it.');
  const text = fs.readFileSync(process.env.ANTHROPIC_ENV, 'utf8');
  const m = /^\s*(?:export\s+)?ANTHROPIC_API_KEY\s*=\s*["']?([^"'\s]+)/m.exec(text);
  if (!m) throw new Error('no ANTHROPIC_API_KEY in ANTHROPIC_ENV');
  process.env.ANTHROPIC_API_KEY = m[1];
}

// The request for [turn], with the foods saved and the chat so far.
function request(turn, foods, chat) {
  const said = [...chat, { role: 'person', at: `${DATE} ${turn.time}`, text: turn.text }];
  const full = fullRequest({ date: DATE, time: turn.time, text: turn.text, chat: said });
  const {
    health: _h, habits: _hb, findings: _f, calendar: _c, block: _b, workouts: _w, commitments: _k, ...rest
  } = full;
  return {
    ...rest,
    caps: T10,
    intake: { answers: ANSWERS, coachQuestions: [], finished: true, reaskDue: false },
    memory: [],
    food: { today: { date: DATE, totals: {} }, days: [], meals: [], foods },
    kitchen: { targets: TARGETS, items: KITCHEN },
  };
}

// A saved food as the device sends it back (lib/train/coach/food_request.dart).
const sent = ({ name, unit, per100, serving, pack, source, batch }) => ({
  name, unit, per100, ...(serving != null ? { serving } : {}), ...(pack != null ? { pack } : {}), source, ...(batch ? { batch } : {}),
});

async function main() {
  const api = dry ? null : (apiKey(), new (require('@anthropic-ai/sdk'))({ maxRetries: 0, timeout: 240000 }));
  let foods = [{ name: 'Olive oil', unit: 'ml', per100: { kcal: 824, proteinG: 0, carbG: 0, sugarG: 0, fatG: 91.6, satFatG: 13, fibreG: 0, saltG: 0 }, source: 'label' }];
  const chat = [];
  let spent = 0;
  for (const turn of TURNS) {
    const input = validInput(request(turn, foods, chat));
    if (input == null) throw new Error('the request does not pass validInput');
    console.log(`\n> ${turn.text}`);
    if (dry) {
      const body = messageRequest(input);
      console.log(`  request ok: ${body.tools.length} tools, save_batch offered: ${body.tools.some((t) => t.name === 'save_batch')}`);
      continue;
    }
    const named = new Map();
    const heard = new Set();
    const create = (body, o) => {
      for (const m of body.messages) {
        if (m.role !== 'assistant' || !Array.isArray(m.content)) continue;
        for (const b of m.content) if (b.type === 'tool_use') named.set(b.id, b);
      }
      for (const b of [body.messages.at(-1).content].flat()) {
        if (b.type !== 'tool_result' || heard.has(b.tool_use_id)) continue;
        heard.add(b.tool_use_id);
        const call = named.get(b.tool_use_id);
        const words = typeof b.content === 'string' ? b.content : JSON.stringify(b.content);
        console.log(`  call ${call?.name} ${JSON.stringify(call?.input)}\n    -> ${words.slice(0, 1200)}`);
      }
      return api.messages.stream(body, o).finalMessage();
    };
    const result = await coachTalk({ messages: { stream: (body, o) => ({ finalMessage: () => create(body, o) }) } }, input);
    const cost = turnCost(result.usage, result.model) ?? 0;
    spent += cost;
    console.log(`  ${result.reason}: ${result.model}, ${result.rounds} calls, guides ${JSON.stringify(result.guides)}` +
      `${result.reason === 'api_error' ? ` (${result.apiStatus ?? ''} ${result.apiError ?? ''})` : ''}`);
    if (result.reason !== 'ok') break;
    const { message, actions } = result.reply;
    console.log(`  accepted: ${actions.map((a) => a.type).join(', ') || 'none'}; refused ${result.refused}\n\n${message}\n`);
    // What the device saves: the same arithmetic, applied to the foods sent.
    const state = new FoodState({ foods });
    for (const a of actions) if (a.type === 'save_batch' || a.type === 'save_food') state.apply(a);
    // The kitchen as the device keeps it: what was added stays for the next turn.
    for (const a of actions.filter((x) => x.type === 'kitchen_add')) {
      for (const i of a.items) KITCHEN.push({ id: `i${KITCHEN.length + 1}`, ...i });
    }
    foods = state.foods.map(sent);
    for (const f of foods.filter((x) => x.batch)) console.log(`  saved ${f.name}: per 100 g ${JSON.stringify(f.per100)}, serving ${f.serving ?? '-'}, pack ${f.pack}`);
    chat.push({ role: 'person', at: `${DATE} ${turn.time}`, text: turn.text }, { role: 'coach', at: `${DATE} ${turn.time}`, text: message });
  }
  if (!dry) console.log(`\nabout $${spent.toFixed(4)} spent`);
}

main().catch((e) => {
  console.error(e.message);
  process.exitCode = 1;
});
