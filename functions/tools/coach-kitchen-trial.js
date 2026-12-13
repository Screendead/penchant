'use strict';

// Made-up turns of the kitchen and the week's meals through the coach's real
// turn (docs/fitness/coach-kitchen.md): a drawn fridge photo, "make me a meal
// plan for next week", a dish from the plan cooked, and (d, e) a plan from a
// small kitchen alone and one within a 40 GBP budget. A simulated
// device applies each reply and builds the next request from it, as
// lib/train/coach does. It prints every call with what the checks answered,
// the plan's day totals against the targets, the replies and the spend.
// Nothing here is a real person's, product's or kitchen's. From the
// repository's root:
//   node functions/tools/coach-kitchen-trial.js [--turn a,b,c,d,e] [--dry] [folder]
// The key is ANTHROPIC_API_KEY, else read from the file ANTHROPIC_ENV names
// (a line ANTHROPIC_API_KEY=...); never printed. --dry builds and checks the
// requests without calling the API. It stops once TRIAL_BUDGET dollars
// (default 3) are spent. The drawn photo goes in [folder] (default: a folder
// in the system's temporary one).

const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { execFileSync } = require('node:child_process');
const { coachTalk, messageRequest, turnCost, validInput } = require('../coach_talk.js');
const { FoodState, totalsOf } = require('../coach/food.js');
const { totalOf } = require('../coach/kitchen.js');
const { fullRequest } = require('./coach-full-request.js');

const args = process.argv.slice(2);
const dry = args.includes('--dry');
const only = args.includes('--turn') ? args[args.indexOf('--turn') + 1].split(',') : null;
const folder = args.find((a, i) => !a.startsWith('--') && args[i - 1] !== '--turn') ?? path.join(os.tmpdir(), 'coach-kitchen-trial');

const T8 = ['train2', 'train3', 'train4', 'train5', 'train6', 'train7', 'train8'];
// A small kitchen for the plan from it alone.
const SMALL = [
  { name: 'Chicken thighs', place: 'fridge', amount: 1000, unit: 'g' },
  { name: 'Eggs', place: 'fridge', amount: 12, unit: 'item' },
  { name: 'Greek yoghurt', place: 'fridge', amount: 1000, unit: 'g' },
  { name: 'Milk', place: 'fridge', amount: 2000, unit: 'ml' },
  { name: 'Cheddar', place: 'fridge', amount: 300, unit: 'g' },
  { name: 'Rice', place: 'cupboard', amount: 1000, unit: 'g' },
  { name: 'Oats', place: 'cupboard', amount: 750, unit: 'g' },
  { name: 'Chopped tomatoes', place: 'cupboard', amount: 2, unit: 'item' },
  { name: 'Onion', place: 'cupboard', amount: 3, unit: 'item' },
  { name: 'Olive oil', place: 'cupboard' },
  { name: 'Frozen peas', place: 'freezer', amount: 800, unit: 'g' },
  { name: 'Frozen berries', place: 'freezer', amount: 500, unit: 'g' },
].map((i) => ({ ...i, day: '2026-12-12' }));

// The person: 34, 78 kg, 178 cm, losing fat while getting stronger. The meal
// guide's figures are nutritionFor's for them (training protein 1.6, aim
// 1.85 to 2.15 g/kg; fat 0.5 to 1.5 g/kg).
const TARGETS = { proteinLowG: 125, proteinAimLowG: 145, proteinAimHighG: 170, fatLowG: 39, fatHighG: 117, meals: 3 };
const GUIDE = [
  'Protein: at least 125 g a day, aiming for 145–170 g.',
  'Over 3 meals, about 50–55 g in each.',
  'Use two or more sources, such as meat or fish, eggs, and skyr, Greek yoghurt or milk. Add it up from the labels.',
  'Eat a little less than you burn: a small deficit keeps your strength. Keep fat at 39 g or more.',
  'Creatine: 3–5 g a day, if you like. It adds a little scale weight.',
  'Weigh yourself weekly under the same conditions: aim to lose 0.39–0.55 kg a week.',
];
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
  ['diet', 'diet.avoid', 'Mushrooms. I am allergic to peanuts.'],
  ['diet', 'diet.cook', '4'],
  ['diet', 'diet.skill', 'Most recipes, given time'],
  ['diet', 'diet.weekday', '15 to 30 minutes'],
  ['diet', 'diet.weekend', 'Up to an hour'],
  ['diet', 'diet.kit', 'Oven, Hob, Microwave, Air fryer'],
  ['diet', 'diet.cookFor', 'Just me'],
  ['diet', 'diet.leftovers', 'Happy to, cook once eat twice'],
  ['diet', 'diet.budget', 'Middling'],
  ['push', 'push.food', '6'],
].map(([section, id, a]) => ({ id, section, q: id, a, at: '2026-12-01' }));

const TURNS = [
  { name: 'a', at: ['2026-12-13', '16:00'], text: 'Here is my fridge, that is everything in it.', photo: true },
  { name: 'b', at: ['2026-12-13', '17:00'], text: 'Make me a meal plan for next week.' },
  { name: 'c', at: ['2026-12-14', '20:00'], text: 'I cooked the chicken dish from the plan tonight and had a portion.', needsPlan: '2026-12-14' },
  { name: 'd', at: ['2026-12-13', '17:30'], text: 'Make me a meal plan for next week.', fresh: SMALL, shop: { buying: 'kitchen' } },
  { name: 'e', at: ['2026-12-13', '18:00'], text: 'Make me a meal plan for next week.', fresh: SMALL, shop: { buying: 'few', budget: 40 } },
];

// A fridge drawn with labelled shelves, in the shapes and words a photo of
// one would show; made up, and not a photo.
const DRAW = `
import sys
from PIL import Image, ImageDraw, ImageFont
W, H = 1200, 1600
im = Image.new('RGB', (W, H), (236, 240, 242))
d = ImageDraw.Draw(im)
try:
    f = ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial Bold.ttf', 34)
    s = ImageFont.truetype('/System/Library/Fonts/Supplemental/Arial.ttf', 26)
except Exception:
    f = s = ImageFont.load_default()
d.rectangle([40, 40, W - 40, H - 40], outline=(150, 160, 165), width=8)
shelves = [380, 720, 1060, 1360]
for y in shelves:
    d.rectangle([40, y, W - 40, y + 14], fill=(200, 210, 215))
def item(x, y, w, h, colour, title, sub=''):
    d.rounded_rectangle([x, y - h, x + w, y], 16, fill=colour, outline=(60, 60, 60), width=3)
    d.text((x + 12, y - h + 14), title, fill=(20, 20, 20), font=f)
    if sub:
        d.text((x + 12, y - h + 58), sub, fill=(30, 30, 30), font=s)
item(70, 380, 300, 260, (250, 250, 245), 'MILK', 'Semi-skimmed 2 L')
item(400, 380, 340, 150, (255, 230, 200), 'EGGS', 'Box of 6, 4 left')
item(770, 380, 360, 200, (240, 240, 255), 'GREEK YOGHURT', '500 g, opened')
item(70, 720, 520, 170, (255, 205, 205), 'CHICKEN THIGHS', '600 g, use by 15 Dec')
item(620, 720, 260, 150, (255, 240, 170), 'CHEDDAR', 'about 200 g')
item(900, 720, 230, 120, (255, 250, 210), 'BUTTER', '250 g, opened')
item(70, 1060, 330, 200, (190, 235, 190), 'SPINACH', 'bag 200 g, use by 14 Dec')
item(430, 1060, 300, 150, (250, 120, 100), 'PEPPERS', '3 red')
item(760, 1060, 370, 160, (255, 220, 230), 'SALMON FILLETS', '2 x 120 g')
item(70, 1360, 300, 220, (230, 200, 160), 'ONIONS', '3')
item(400, 1360, 340, 200, (210, 230, 180), 'BROCCOLI', '1 head')
item(770, 1360, 360, 180, (250, 235, 210), 'HUMMUS', '200 g tub')
im.save(sys.argv[1], 'JPEG', quality=80)
`;

function drawFridge() {
  fs.mkdirSync(folder, { recursive: true });
  const file = path.join(folder, 'fridge.jpg');
  if (!fs.existsSync(file)) execFileSync('python3', ['-c', DRAW, file]);
  return fs.readFileSync(file).toString('base64');
}

function apiKey() {
  if (process.env.ANTHROPIC_API_KEY) return;
  if (!process.env.ANTHROPIC_ENV) throw new Error('Set ANTHROPIC_API_KEY, or ANTHROPIC_ENV to a file that holds it.');
  const text = fs.readFileSync(process.env.ANTHROPIC_ENV, 'utf8');
  const m = /^\s*(?:export\s+)?ANTHROPIC_API_KEY\s*=\s*["']?([^"'\s]+)/m.exec(text);
  if (!m) throw new Error('no ANTHROPIC_API_KEY in ANTHROPIC_ENV');
  process.env.ANTHROPIC_API_KEY = m[1];
}

const same = (s) => s.trim().replace(/\s+/g, ' ').toLowerCase();

// What the app holds, whole: the request shows less of it.
class Device {
  constructor() {
    this.items = [
      { name: 'Rice', place: 'cupboard', amount: 1000, unit: 'g', day: '2026-12-06' },
      { name: 'Pasta', place: 'cupboard', amount: 500, unit: 'g', day: '2026-12-06' },
      { name: 'Chopped tomatoes', place: 'cupboard', amount: 2, unit: 'item', day: '2026-12-06' },
      { name: 'Oats', place: 'cupboard', amount: 750, unit: 'g', day: '2026-12-06' },
      { name: 'Olive oil', place: 'cupboard', day: '2026-12-06' },
      { name: 'Frozen peas', place: 'freezer', amount: 800, unit: 'g', day: '2026-12-06' },
      { name: 'Frozen berries', place: 'freezer', amount: 500, unit: 'g', day: '2026-12-06' },
    ];
    this.plans = [];
    this.meals = [];
    this.album = [];
    this.chat = [];
    this.handles = new Map();
  }

  kitchen(shop = {}) {
    this.handles = new Map(this.items.map((item, i) => [`i${i + 1}`, item]));
    return {
      targets: TARGETS,
      currency: 'GBP',
      ...shop,
      items: [...this.handles].map(([id, i]) => ({
        id, name: i.name, place: i.place, ...(i.amount != null ? { amount: i.amount, unit: i.unit } : {}),
        ...(i.opened ? { opened: true } : {}), ...(i.useBy ? { useBy: i.useBy } : {}), day: i.day,
      })),
      plans: this.plans.map((p) => ({
        weekStart: p.weekStart, kcal: p.kcal, ...(p.avoid?.length ? { avoid: p.avoid } : {}),
        days: p.days.map((d) => ({
          day: d.day, ...(d.kcal ? { kcal: d.kcal } : {}), ...(d.offTarget ? { offTarget: d.offTarget } : {}),
          meals: d.meals.map(({ steps: _s, ...m }) => m),
        })),
        ...(p.prices?.length ? { prices: p.prices, currency: 'GBP' } : {}),
      })),
    };
  }

  request(turn, photo) {
    const [date, time] = turn.at;
    const full = fullRequest({ date, time, text: turn.text, chat: this.chat.slice(-20) });
    const {
      health: _h, habits: _hb, findings: _f, calendar: _c, block: _b, workouts: _w, commitments: _k, ...rest
    } = full;
    const food = (() => {
      const { sum } = totalsOf(this.meals.filter((m) => m.day === date).flatMap((m) => m.items.map((i) => i.nutrients)));
      return {
        today: { date, totals: sum }, days: [],
        meals: this.meals.map((m, i) => ({
          id: `e${i + 1}`, day: m.day, text: m.text,
          items: m.items.map((x) => ({ name: x.name, amount: x.amount, unit: x.unit, est: x.est, kcal: x.nutrients.kcal, proteinG: x.nutrients.proteinG })),
        })),
        foods: [],
      };
    })();
    return {
      ...rest,
      caps: T8,
      profile: { ...full.profile, age: 34, bodyKg: 78, restingHr: 60, kit: ['dumbbells', 'band', 'bench'], cardio: 'cycling' },
      intake: { answers: ANSWERS, coachQuestions: [], finished: true, reaskDue: false },
      memory: [],
      records: { verdicts: [], commendations: [], purchases: [], checkIns: [] },
      meals: { recent: [], guide: GUIDE },
      food,
      kitchen: this.kitchen(turn.shop),
      album: this.album.map(({ data: _d, ...p }) => p),
      ...(photo ? { photos: [photo] } : {}),
    };
  }

  // Applies the reply's actions as the device does, simply.
  apply(actions, turn) {
    const state = new FoodState({ foods: [], album: this.album.map((p) => p.id), meals: {} });
    for (const a of actions) {
      if (a.type === 'kitchen_set') {
        this.items = [...this.items.filter((i) => i.place !== a.place), ...a.items.map((i) => ({ ...i, place: a.place, day: turn.at[0] }))];
      } else if (a.type === 'kitchen_add') {
        for (const i of a.items) {
          const had = this.items.find((x) => x.place === i.place && same(x.name) === same(i.name));
          if (had && had.unit != null && had.unit === i.unit) had.amount += i.amount;
          else if (had) Object.assign(had, i);
          else this.items.push({ ...i, day: turn.at[0] });
        }
      } else if (a.type === 'kitchen_use') {
        for (const u of a.items) {
          const item = this.handles.get(u.item);
          if (!item) continue;
          if (u.all || item.amount == null || item.amount - u.amount <= 0.0001) this.items = this.items.filter((x) => x !== item);
          else item.amount -= u.amount;
        }
      } else if (a.type === 'set_meal_plan') {
        this.plans = [...this.plans.filter((p) => p.weekStart !== a.weekStart), a];
      } else if (a.type === 'log_meal') {
        const did = state.apply(a);
        if (did.entry) this.meals.push(did.entry);
      } else if (a.type === 'note_photo') {
        const p = this.album.find((x) => x.id === a.photo);
        if (p) Object.assign(p, { kind: a.kind, note: a.note });
      }
    }
  }
}

const shorten = (s, n = 600) => (s.length > n ? `${s.slice(0, n)}...` : s);

async function main() {
  const budget = Number(process.env.TRIAL_BUDGET ?? 3);
  let api = null;
  if (!dry) {
    apiKey();
    const Anthropic = require('@anthropic-ai/sdk');
    api = new Anthropic({ maxRetries: 0, timeout: 330000 });
  }
  // Each call's name, then what the checks answered it, as the model reads it.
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
      console.log(`  call ${call?.name}${call?.name === 'open_guide' || call?.name === 'look_up' ? ` ${JSON.stringify(call.input)}` : ''}: ` +
        `${call?.name === 'set_meal_plan' || call?.name?.startsWith('kitchen') ? words : shorten(words, 160)}`);
    }
    const t = Date.now();
    return api.messages.stream(body, o).finalMessage().then((m) => {
      console.log(`  (model call: ${m.stop_reason}, ${m.usage?.output_tokens} tokens out, ${Math.round((Date.now() - t) / 1000)} s)`);
      return m;
    });
  };
  const device = new Device();
  let spent = 0;
  for (const turn of TURNS) {
    if (only && !only.includes(turn.name)) continue;
    if (turn.fresh) {
      device.items = turn.fresh.map((i) => ({ ...i }));
      device.plans = [];
      device.chat = [];
    }
    if (spent >= budget) {
      console.log(`\nstopped: $${spent.toFixed(2)} spent`);
      break;
    }
    const stamp = turn.at.join(' ');
    // A dish from the plan means nothing without one: run blind, the coach writes the plan instead.
    if (turn.needsPlan && !dry && !device.plans.some((p) => p.weekStart === turn.needsPlan)) {
      console.log(`\n## ${turn.name}: skipped, no plan for the week of ${turn.needsPlan} (turn b made none)`);
      continue;
    }
    let photo = null;
    if (turn.photo) {
      photo = { id: `f${device.album.length + 1}`, day: turn.at[0], data: drawFridge() };
      device.album.push({ id: photo.id, day: photo.day });
    }
    device.chat.push({ role: 'person', at: stamp, text: [turn.text, photo && `[Photos: ${photo.id}]`].filter(Boolean).join('\n') });
    console.log(`\n## ${turn.name}, ${stamp}${photo ? ' [fridge.jpg]' : ''}\n> ${turn.text}`);
    const input = validInput(device.request(turn, photo));
    if (input == null) throw new Error(`${turn.name}: the request does not pass validInput`);
    if (dry) {
      const body = messageRequest(input);
      console.log(`  request ok: ${JSON.stringify(input, (k, v) => (k === 'data' ? '…' : v)).length} characters, ${body.tools.length} tools, ` +
        `${body.tools.some((t) => t.name === 'set_meal_plan') ? 'with' : 'without'} set_meal_plan; brief ${JSON.stringify(body.messages).length} characters`);
      const words = body.messages[0].content.filter((b) => b.type === 'text').map((b) => b.text).join('\n');
      for (const line of words.split('\n').filter((l) => /^(Kitchen|Meal plan|<guide name="kitchen">)/.test(l))) console.log(`  | ${line}`);
      continue;
    }
    const t0 = Date.now();
    const result = await coachTalk({ messages: { stream: (body, o) => ({ finalMessage: () => create(body, o) }) } }, input);
    const cost = turnCost(result.usage, result.model);
    spent += cost;
    console.log(`  ${result.reason}: ${result.model}, ${Date.now() - t0} ms, ${result.rounds} calls, guides opened ${JSON.stringify(result.guides)}, $${cost.toFixed(4)}`);
    if (result.reason !== 'ok') continue;
    const { message, actions } = result.reply;
    device.apply(actions, turn);
    device.chat.push({ role: 'coach', at: stamp, text: message });
    console.log(`  accepted: ${actions.map((a) => a.type).join(', ') || 'none'}; refused ${result.refused}`);
    console.log(`\n${message}\n`);
    for (const a of actions.filter((x) => x.type === 'set_meal_plan')) {
      console.log(`  plan for the week of ${a.weekStart}, ${a.kcal} kcal a day; avoid ${JSON.stringify(a.avoid ?? [])}; why: ${a.why ?? ''}`);
      if (a.prices?.length) {
        console.log(`  prices (GBP): ${a.prices.map((p) => `${p.name} ${p.price.toFixed(2)}`).join(', ')}; ` +
          `total ${a.prices.reduce((t, p) => t + p.price, 0).toFixed(2)}${turn.shop?.budget ? ` against ${turn.shop.budget}` : ''}`);
      }
      const held = new Set(device.items.map((i) => same(i.name)));
      const bought = [...new Set(a.days.flatMap((d) => d.meals.flatMap((m) => (m.ingredients || [])
        .filter((i) => !['tsp', 'tbsp'].includes(i.unit)).map((i) => i.name))))];
      console.log(`  ingredients not in the kitchen: ${bought.filter((n) => !held.has(same(n))).join(', ') || 'none'}`);
      for (const d of a.days) {
        const t = totalOf(a, d);
        console.log(`    ${d.day}: ${Math.round(t.kcal)} kcal (target ${d.kcal ?? a.kcal}), protein ${Math.round(t.proteinG)} g ` +
          `(aim ${TARGETS.proteinAimLowG}-${TARGETS.proteinAimHighG}), fat ${Math.round(t.fatG)} g, carbohydrate ${Math.round(t.carbG)} g, ` +
          `fibre ${Math.round(t.fibreG)} g${d.offTarget ? ` [off target: ${d.offTarget}]` : ''}: ${d.meals.map((m) => `${m.slot} ${m.name}${m.leftover ? ` (from ${m.leftover})` : ` x${m.servings}`}`).join('; ')}`);
      }
    }
    console.log(`  kitchen now: ${device.items.map((i) => `${i.name} ${i.amount != null ? `${i.amount}${i.unit === 'item' ? '' : ` ${i.unit}`}` : 'some'} (${i.place})`).join(', ')}`);
  }
  if (!dry) console.log(`\nabout $${spent.toFixed(4)} spent`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
