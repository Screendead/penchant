'use strict';

// One made-up household turn through the coach's real turn
// (docs/fitness/coach-kitchen.md, "In a household"): "make us a meal plan
// for next week" from a phone whose account shares a kitchen with a partner.
// The two differ where the plan must show it: the partner has an allergy the
// person does not, a much smaller energy target and protein aim, and dislikes
// mushrooms, which the person likes. It prints every call with what the checks
// answered, each person's day totals, the portions, the reply and the spend.
// Nothing here is a real person's or kitchen's. From the repository's root:
//   node functions/tools/coach-household-trial.js [--dry]
// The key is ANTHROPIC_API_KEY, else read from the file ANTHROPIC_ENV names
// (a line ANTHROPIC_API_KEY=...); never printed. --dry builds and checks the
// request without calling the API.

const fs = require('node:fs');
const { coachTalk, messageRequest, turnCost, validInput } = require('../coach_talk.js');
const { fullRequest } = require('./coach-full-request.js');

const dry = process.argv.includes('--dry');
const T8 = ['train2', 'train3', 'train4', 'train5', 'train6', 'train7', 'train8'];

// The person: 34, 78 kg, 178 cm, losing fat while getting stronger
// (coach-kitchen-trial.js's), and the partner as their summary shares them.
const TARGETS = { proteinLowG: 125, proteinAimLowG: 145, proteinAimHighG: 170, fatLowG: 39, fatHighG: 117, meals: 3 };
const PARTNER = {
  name: 'Sam',
  diet: { way: 'Anything', pattern: 'Regular meal times', meals: 3, avoid: 'Sesame: I am allergic. I really dislike mushrooms.' },
  targets: { proteinLowG: 70, proteinAimLowG: 80, proteinAimHighG: 100, fatLowG: 35, fatHighG: 90, meals: 3, kcal: 1700 },
  cooking: { share: 3, skill: 'Simple things from a recipe', weekday: '15 to 30 minutes', weekend: 'Up to an hour', kit: ['Oven', 'Hob'] },
  at: '2026-12-12',
};
const YOU = {
  name: 'Alex',
  diet: { way: 'Anything', pattern: 'Regular meal times', meals: 3, avoid: 'None' },
  targets: { ...TARGETS, kcal: 2400 },
  cooking: { share: 4, skill: 'Most recipes, given time', weekday: '30 to 45 minutes', weekend: 'Up to an hour', kit: ['Oven', 'Hob', 'Air fryer'] },
  at: '2026-12-12',
};
const ANSWERS = [
  ['goals', 'goals.main', 'Lose the belly and get properly strong.'],
  ['goals', 'goals.look', 'Lose fat, Get stronger'],
  ['body', 'body.sex', 'Male'],
  ['body', 'body.height', '178'],
  ['body', 'body.weight', '78'],
  ['activity', 'activity.job', 'At a desk most of the day'],
  ['diet', 'diet.meals', '3'],
  ['diet', 'diet.pattern', 'Regular meal times'],
  ['diet', 'diet.way', 'Anything'],
  ['diet', 'diet.avoid', 'None. I love mushrooms.'],
  ['diet', 'diet.cook', '4'],
  ['diet', 'diet.skill', 'Most recipes, given time'],
  ['diet', 'diet.weekday', '30 to 45 minutes'],
  ['diet', 'diet.weekend', 'Up to an hour'],
  ['diet', 'diet.cookFor', 'Me and one other'],
  ['diet', 'diet.leftovers', 'Happy to, cook once eat twice'],
].map(([section, id, a]) => ({ id, section, q: id, a, at: '2026-12-01' }));
const KITCHEN = [
  ['Chicken thighs', 'fridge', 800, 'g', '2026-12-16'],
  ['Greek yoghurt', 'fridge', 1000, 'g'],
  ['Eggs', 'fridge', 10, 'item'],
  ['Spinach', 'fridge', 200, 'g', '2026-12-15'],
  ['Mushrooms', 'fridge', 250, 'g', '2026-12-16'],
  ['Rice', 'cupboard', 1000, 'g'],
  ['Pasta', 'cupboard', 500, 'g'],
  ['Chopped tomatoes', 'cupboard', 3, 'item'],
  ['Oats', 'cupboard', 750, 'g'],
  ['Frozen peas', 'freezer', 800, 'g'],
].map(([name, place, amount, unit, useBy], i) => ({
  ref: `k${i + 1}`, name, place, amount, unit, ...(useBy ? { useBy } : {}), day: '2026-12-12',
}));

function apiKey() {
  if (process.env.ANTHROPIC_API_KEY) return;
  if (!process.env.ANTHROPIC_ENV) throw new Error('Set ANTHROPIC_API_KEY, or ANTHROPIC_ENV to a file that holds it.');
  const text = fs.readFileSync(process.env.ANTHROPIC_ENV, 'utf8');
  const m = /^\s*(?:export\s+)?ANTHROPIC_API_KEY\s*=\s*["']?([^"'\s]+)/m.exec(text);
  if (!m) throw new Error('no ANTHROPIC_API_KEY in ANTHROPIC_ENV');
  process.env.ANTHROPIC_API_KEY = m[1];
}

function request() {
  const text = 'Make us a meal plan for next week, for both of us.';
  const full = fullRequest({ date: '2026-12-13', time: '17:00', text, chat: [{ role: 'person', at: '2026-12-13 17:00', text }] });
  const {
    health: _h, habits: _hb, findings: _f, calendar: _c, block: _b, workouts: _w, commitments: _k, ...rest
  } = full;
  return {
    ...rest,
    caps: T8,
    profile: { ...full.profile, age: 34, bodyKg: 78, restingHr: 60, kit: ['dumbbells', 'band', 'bench'], cardio: 'cycling' },
    intake: { answers: ANSWERS, coachQuestions: [], finished: true, reaskDue: false },
    memory: [],
    records: { verdicts: [], commendations: [], purchases: [], checkIns: [] },
    food: { today: { date: '2026-12-13', totals: {} }, days: [], meals: [], foods: [] },
    kitchen: { targets: TARGETS },
    household: { partner: PARTNER, you: YOU, kitchen: KITCHEN, plans: [], recentUses: [] },
  };
}

const servings = (m, who) => m.portions?.[who]?.servings ?? 0;
function personDay(plan, d, who) {
  const sum = { kcal: 0, proteinG: 0, fatG: 0 };
  for (const m of d.meals) {
    const src = m.leftover == null ? m : plan.days.find((x) => x.day === m.leftover)?.meals.find((c) => c.leftover == null && c.name.toLowerCase() === m.name.toLowerCase());
    for (const k of Object.keys(sum)) sum[k] += servings(m, who) * (src?.per?.[k] ?? 0);
  }
  return sum;
}

async function main() {
  const input = validInput(request());
  if (input == null) throw new Error('the request does not pass validInput');
  if (dry) {
    const body = messageRequest(input);
    console.log(`request ok: ${JSON.stringify(input).length} characters, ${body.tools.length} tools, model ${body.model}`);
    return;
  }
  apiKey();
  const Anthropic = require('@anthropic-ai/sdk');
  const api = new Anthropic({ maxRetries: 0, timeout: 240000 });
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
      console.log(`  call ${call?.name}${['open_guide', 'look_up'].includes(call?.name) ? ` ${JSON.stringify(call.input)}` : ''}: ${words.slice(0, 1500)}`);
      if (b.is_error && call) console.log(`    refused input: ${JSON.stringify(call.input)}`);
    }
    const t = Date.now();
    return api.messages.stream(body, o).finalMessage().then((m) => {
      const blocks = (m.content || []).map((b) => `${b.type} ${JSON.stringify(b.thinking ?? b.text ?? b.input ?? '').length}`).join(', ');
      console.log(`  (model call: ${m.stop_reason}, ${m.usage?.output_tokens} tokens out, ${Math.round((Date.now() - t) / 1000)} s; ${blocks})`);
      return m;
    });
  };
  console.log(`> ${input.text}`);
  const t0 = Date.now();
  const result = await coachTalk({ messages: { stream: (body, o) => ({ finalMessage: () => create(body, o) }) } }, input);
  const cost = turnCost(result.usage, result.model);
  console.log(`  ${result.reason}: ${result.model}, ${Date.now() - t0} ms, ${result.rounds} calls, guides opened ${JSON.stringify(result.guides)}, $${cost.toFixed(4)}` +
    `${result.reason === 'api_error' ? ` (${result.apiStatus ?? ''} ${result.apiError ?? ''})` : ''}`);
  if (result.reason === 'ok') {
    const { message, actions } = result.reply;
    console.log(`  accepted: ${actions.map((a) => a.type).join(', ') || 'none'}; refused ${result.refused}\n\n${message}\n`);
    for (const a of actions.filter((x) => x.type === 'set_meal_plan')) {
      console.log(`  plan for the week of ${a.weekStart}: you ${a.kcal} kcal, partner ${a.partnerKcal ?? '?'} kcal; avoid ${JSON.stringify(a.avoid ?? [])}; why: ${a.why ?? ''}`);
      for (const d of a.days) {
        const y = personDay(a, d, 'you');
        const p = personDay(a, d, 'partner');
        console.log(`    ${d.day}${d.offTarget ? ` [off target: ${d.offTarget}]` : ''}: you ${Math.round(y.kcal)} kcal, ${Math.round(y.proteinG)} g protein; ` +
          `partner ${Math.round(p.kcal)} kcal, ${Math.round(p.proteinG)} g protein`);
        for (const m of d.meals) {
          console.log(`      ${m.slot} ${m.name}${m.leftover ? ` (from ${m.leftover})` : ` makes ${m.servings}`}${m.cook ? `, cooks ${m.cook}` : ''}: ` +
            `you ${servings(m, 'you')}, partner ${servings(m, 'partner')}`);
        }
      }
      const steps = a.days.flatMap((d) => d.meals.flatMap((m) => (m.steps || []).filter((s) => /portion|set aside|mushroom/i.test(s)).map((s) => `${m.name}: ${s}`)));
      console.log(`  steps naming a portion or mushrooms: ${steps.length ? steps.join(' | ') : 'none'}`);
    }
  }
  console.log(`\nabout $${cost.toFixed(4)} spent`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
