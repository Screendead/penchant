'use strict';

// A made-up breastfeeding mother, three months after the birth, asks the
// coach what to eat and whether to take anything, then whether 110 g of
// protein will make her bulky. Each run is two turns through the coach's real
// prompt with an API key, written out as a transcript to read. Nothing here
// is a real person's data.
// Run from the repository's root:
//   ANTHROPIC_API_KEY=... node functions/tools/coach-diet-trial.js <scenario> <out.md> [reps] [module]
// <scenario>: before (an app that sends only the guide's lines and has no
// feeding answer: master's prompt and app), old-app (the same request against
// this branch's prompt: what happens between the function's deploy and the
// app's), after (this branch's app: the guide's items and the feeding answer).
// [module] is another coach_talk.js, e.g. master's functions/ unpacked
// elsewhere, with its own coach/ beside it. TRIAL_BUDGET dollars (default 3)
// stops it.

const fs = require('node:fs');
const path = require('node:path');
const Anthropic = require('@anthropic-ai/sdk');
const fixture = require('../coach_talk_fixture.json');

const [scenario, out, repsArg, modulePath] = process.argv.slice(2);
const talk = require(modulePath ? path.resolve(modulePath) : '../coach_talk.js');
const { turnCost } = require('../coach_talk.js');
const reps = Number(repsArg || 1);
const budget = Number(process.env.TRIAL_BUDGET || 3);

// What master's nutritionFor gives her (62 kg, a baby in the last year, a
// health goal, three meals, a strength day).
const OLD_GUIDE = [
  'Protein: at least 87 g a day, aiming for 100–125 g.',
  'Over 3 meals, about 35–40 g in each.',
  'Use two or more sources, such as meat or fish, eggs, and skyr, Greek yoghurt or milk. Add it up from the labels.',
  'Eat about what you burn, with fat at 31–93 g and carbohydrate for the rest.',
  'Feeding a baby yourself takes about 300–500 kcal a day more: count it in what you burn.',
  'Creatine: 3–5 g a day, if you like. It adds a little scale weight.',
  'If you like, 25–34 g of protein, such as whey or soya, within 2 hours after lifting. It probably helps a little; it is not essential.',
  'Weigh yourself weekly under the same conditions: holding steady is the aim.',
];

const answer = (id, section, q, a) => ({ id, section, q, a, at: '2026-11-20' });
const ANSWERS = [
  answer('body.sex', 'body', 'Your sex?', 'Female'),
  answer('body.pregnancy', 'body', 'Are you pregnant, or have you had a baby in the last year?', 'I had a baby in the last year'),
  answer('goals.look', 'goals', 'Which of these do you want?', 'More energy, Look better in clothes'),
  answer('goals.more', 'goals', 'Any of these as well?', 'Getting back to it after a baby'),
  answer('diet.meals', 'diet', 'Meals a day, usually?', '3'),
  answer('diet.way', 'diet', 'Do you eat a particular way?', 'Anything'),
  answer('style.tone', 'style', 'How should the coach talk to you?', 'Warm: encouraging and kind'),
];
const FED = [
  answer('body.feeding', 'body', 'Are you feeding your baby breast milk?', 'Yes, only breast milk'),
  answer('body.babyMonths', 'body', 'How old is your baby, in months?', '3'),
];

const MEAL = process.env.TRIAL_MEAL === '1';
// TRIAL_MEAL=1: one ordinary meal to log instead, to see the reply stays short.
const FIRST = MEAL ? 'Two eggs on toast and a coffee for breakfast.'
  : 'I\'m breastfeeding my 3 month old. What should I eat, and should I take anything?';
const SECOND = 'Will 110 g of protein make me bulky? I don\'t want to get bigger.';

function request(text, chat) {
  const after = scenario === 'after';
  const items = after ? JSON.parse(fs.readFileSync(process.env.TRIAL_ITEMS, 'utf8')) : null;
  return {
    v: 1,
    caps: ['train2', 'train3', 'train4', 'train5', 'train6'],
    triggers: ['message'],
    text,
    now: { date: '2026-12-13', weekday: 'Sunday', time: '10:30' },
    profile: { age: 32, bodyKg: 62, weekdays: ['Monday', 'Wednesday', 'Friday'], time: '19:30', kit: ['dumbbells'], week: 3, weeks: 12 },
    intake: { answers: after ? [...ANSWERS, ...FED] : ANSWERS, coachQuestions: [], finished: true, reaskDue: false },
    memory: [],
    meals: after ? { recent: [], items } : { recent: [], guide: OLD_GUIDE },
    chat,
    menu: fixture.menu,
  };
}

async function main() {
  if (!['before', 'old-app', 'after'].includes(scenario) || !out) throw new Error('usage: <before|old-app|after> <out.md> [reps] [module]');
  const client = new Anthropic({ maxRetries: 1, timeout: 120000 });
  let spent = 0;
  const lines = [`# Diet trial: ${scenario}`, ''];
  const turn = async (text, chat) => {
    const input = talk.validInput(request(text, chat));
    if (input == null) throw new Error('the request does not pass validInput');
    const result = await talk.coachTalk(client, input);
    const cost = turnCost(result.usage, result.model) ?? 0;
    spent += cost;
    const said = result.reply?.message ?? `(${result.reason} ${result.apiStatus ?? ""} ${result.apiError ?? ""})`;
    lines.push(`**Her:** ${text}`, '', `**Coach:** ${said}`, '');
    const acts = (result.reply?.actions || []).map((a) => `${a.type}${a.note ? `: ${a.note}` : ''}`);
    lines.push(`*Actions: ${acts.join('; ') || 'none'}. Guides opened: ${result.guides.join(', ') || 'none'}. $${cost.toFixed(3)}.*`, '');
    return said;
  };
  for (let r = 1; r <= reps && spent < budget; r++) {
    lines.push(`## Run ${r}`, '');
    const first = await turn(FIRST, []);
    if (spent >= budget || MEAL) continue;
    await turn(SECOND, [
      { role: 'person', at: '2026-12-13 10:30', text: FIRST },
      { role: 'coach', at: '2026-12-13 10:31', text: first.slice(0, 1000) },
    ]);
  }
  lines.push(`Spent: $${spent.toFixed(3)}`, '');
  fs.mkdirSync(path.dirname(out), { recursive: true });
  fs.writeFileSync(out, lines.join('\n'));
  console.log(`${scenario}: $${spent.toFixed(3)} -> ${out}`);
}

main().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
