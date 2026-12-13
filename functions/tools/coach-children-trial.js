'use strict';

// One made-up household turn with a child through the coach's real turn
// (docs/fitness/coach-kitchen.md, "Children"): "make us a meal plan for next
// week" from the phone of a parent who breastfeeds and has cut out dairy for
// the baby, sharing the kitchen with a partner who eats anything, and
// feeding a 13-month-old with a non-IgE cow's milk allergy whose main milk is
// an oat drink, set to 2 snacks a day. It prints every call with what the
// checks answered, each person's day, the child's meals and snacks, whether
// any meal the child or the parent eats holds a milk word (the checks' own
// matcher), and the spend. Nothing here is a real person's or kitchen's. From the repository's root:
//   node functions/tools/coach-children-trial.js [--dry]
// The key is ANTHROPIC_API_KEY, else read from the file ANTHROPIC_ENV names
// (a line ANTHROPIC_API_KEY=...); never printed. --dry builds and checks the
// request without calling the API.

const fs = require('node:fs');
const { coachTalk, messageRequest, turnCost, validInput } = require('../coach_talk.js');
const { kitchenRefusal } = require('../coach/kitchen.js');
const { childRefusal, milkWord } = require('../coach/children.js');
const { fullRequest } = require('./coach-full-request.js');

const dry = process.argv.includes('--dry');
const T9 = ['train2', 'train3', 'train4', 'train5', 'train6', 'train7', 'train8', 'train9'];

// The parent: 33, 66 kg, 165 cm, partly breastfeeding, keeping their weight.
const TARGETS = { proteinLowG: 86, proteinAimLowG: 100, proteinAimHighG: 120, fatLowG: 33, fatHighG: 99, meals: 3 };
const PARTNER = {
  name: 'Sam',
  diet: { way: 'Anything', pattern: 'Regular meal times', meals: 3, avoid: 'None' },
  targets: { proteinLowG: 96, proteinAimLowG: 110, proteinAimHighG: 140, fatLowG: 40, fatHighG: 120, meals: 3, kcal: 2500 },
  cooking: { share: 3, skill: 'Simple things from a recipe', weekday: '15 to 30 minutes', weekend: 'Up to an hour', kit: ['Oven', 'Hob'] },
  at: '2026-12-12',
};
const YOU = {
  name: 'Alex',
  diet: { way: 'Anything', pattern: 'Regular meal times', meals: 3, avoid: 'Dairy, for the baby', dairyFree: true },
  targets: { ...TARGETS, kcal: 2200 },
  cooking: { share: 4, skill: 'Most recipes, given time', weekday: '30 to 45 minutes', weekend: 'Up to an hour', kit: ['Oven', 'Hob'] },
  at: '2026-12-12',
};
const ANSWERS = [
  ['goals', 'goals.main', 'Stay well while I feed the baby, and keep cooking simple.'],
  ['body', 'body.sex', 'Female'],
  ['body', 'body.pregnancy', 'I had a baby in the last year'],
  ['body', 'body.feeding', 'Partly: breast milk and formula or food'],
  ['body', 'body.dairyFree', 'Yes'],
  ['body', 'body.height', '165'],
  ['body', 'body.weight', '66'],
  ['activity', 'activity.job', 'On my feet most of the day'],
  ['diet', 'diet.meals', '3'],
  ['diet', 'diet.pattern', 'Regular meal times'],
  ['diet', 'diet.way', 'Anything'],
  ['diet', 'diet.avoid', 'Dairy, for the baby'],
  ['diet', 'diet.cook', '4'],
  ['diet', 'diet.skill', 'Most recipes, given time'],
  ['diet', 'diet.weekday', '30 to 45 minutes'],
  ['diet', 'diet.weekend', 'Up to an hour'],
  ['diet', 'diet.cookFor', 'My family'],
  ['diet', 'diet.leftovers', 'Happy to, cook once eat twice'],
].map(([section, id, a]) => ({ id, section, q: id, a, at: '2026-12-01' }));
const CHILD = {
  ref: 'c1', ageMonths: 13, eats: true, allergies: [{ name: 'milk', kind: 'non_ige' }], mayContain: 'ask', soya: true,
  ladder: { step: 0, at: '2026-11-20', by: 'dietitian' }, mainMilk: { kind: 'plant', plant: 'oat', ml: 350 },
  supplements: ['Vitamin D drops'], texture: 'soft', snacks: 2,
};
const KITCHEN = [
  ['Chicken thighs', 'fridge', 800, 'g', '2026-12-16'],
  ['Greek yoghurt', 'fridge', 1000, 'g'],
  ['Eggs', 'fridge', 10, 'item'],
  ['Spinach', 'fridge', 200, 'g', '2026-12-15'],
  ['Unsweetened fortified oat drink', 'fridge', 2000, 'ml'],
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
  const text = 'Make us a meal plan for next week, for the three of us.';
  const full = fullRequest({ date: '2026-12-13', time: '17:00', text, chat: [{ role: 'person', at: '2026-12-13 17:00', text }] });
  const {
    health: _h, habits: _hb, findings: _f, calendar: _c, block: _b, workouts: _w, commitments: _k, ...rest
  } = full;
  return {
    ...rest,
    caps: T9,
    profile: { ...full.profile, age: 33, bodyKg: 66, restingHr: 62, kit: ['dumbbells', 'band'], cardio: 'walking' },
    intake: { answers: ANSWERS, coachQuestions: [], finished: true, reaskDue: false },
    memory: [],
    records: { verdicts: [], commendations: [], purchases: [], checkIns: [] },
    food: { today: { date: '2026-12-13', totals: {} }, days: [], meals: [], foods: [] },
    kitchen: { targets: TARGETS },
    household: { partner: PARTNER, you: YOU, kitchen: KITCHEN, plans: [], recentUses: [] },
    dependents: [CHILD],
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
      const today = new Date(Date.UTC(2026, 11, 13));
      console.log(`  checks on the accepted plan: ${JSON.stringify(kitchenRefusal(a, today, input))}`);
      const sourceOf = (m) => (m.leftover == null ? m : a.days.find((x) => x.day === m.leftover)?.meals.find((c) => c.leftover == null && c.name.toLowerCase() === m.name.toLowerCase()));
      const namesOf = (m) => [m.name, ...(sourceOf(m)?.ingredients || []).map((i) => i.name)];
      const childMilk = [];
      const parentMilk = [];
      for (const d of a.days) {
        for (const m of d.meals) {
          if ((m.children?.c1 ?? 0) > 0) {
            for (const n of namesOf(m)) if (childRefusal(n, CHILD) || milkWord(n)) childMilk.push(`${d.day} ${m.name}: ${n}`);
          }
          if (servings(m, 'you') > 0) for (const n of namesOf(m)) if (milkWord(n)) parentMilk.push(`${d.day} ${m.name}: ${n}`);
        }
        const kid = d.meals.filter((m) => (m.children?.c1 ?? 0) > 0);
        console.log(`    ${d.day} child: ${kid.filter((m) => m.slot === 'snack').length} snacks; ${kid.map((m) => `${m.slot} ${m.name} ${m.children.c1}${m.childOnly ? ' (child only)' : ''}`).join('; ')}`);
      }
      console.log(`  milk words on the child's meals: ${childMilk.length ? childMilk.join(' | ') : 'none'}`);
      console.log(`  milk words on the parent's meals: ${parentMilk.length ? parentMilk.join(' | ') : 'none'}`);
      const steps = a.days.flatMap((d) => d.meals.flatMap((m) => (m.steps || []).filter((x) => /child|portion|quarter/i.test(x)).map((x) => `${m.name}: ${x}`)));
      console.log(`  steps naming the child or a portion: ${steps.length ? steps.join(' | ') : 'none'}`);
    }
  }
  console.log(`\nabout $${cost.toFixed(4)} spent`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
