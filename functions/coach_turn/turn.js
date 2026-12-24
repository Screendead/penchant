'use strict';

const { verifiedCaller } = require('../caller.js');
const noteReader = require('../note_reader.js');
const tagTidy = require('../tag_tidy.js');
const allowance = require('./allowance.js');
const entryReader = require('../entry_reader.js');
const { ACTS_CAP, DESKS, DESK_NAMES, MOODS, MORE_TABLES, NEEDS_AREAS, ROUTER, SPECIALISTS, VARIANTS, logSpec, settingValue } = require('./abilities.js');
const { blockFields } = require('./blocks.js');
const { addDays, checkView, readInput, refusal } = require('./desks.js');
const { openGuides } = require('./guides.js');
const { localNow, logFromCard, validLogPart } = require('./log_part.js');
const { ABILITIES, AREAS, CAPS_FAMILY, PHONE_TOOLS, PHOTOS, TRAIN_TRIGGERS, areasCarried, validRequest } = require('./wire.js');
const { durationBucket, logFields } = require('./log.js');
const { chartSpec } = require('./chart.js');

const MAX_TEXT = 1500;
const MAX_BLOCKS = 12;
const MAX_QUERIES = 3;
const MAX_REPLIES = 2;
const SHORT_WORDS = 25;
// Model calls inside one invocation, whatever the rounds.
const MAX_CALLS = 9;
const UNCHARGED_TRIGGERS = ['retry', 'notWhatIMeant'];
const MAX_ACTIONS = 12;
const PLAN_TRIGGERS = ['weekStart', 'intakeDone'];
// The phone asks for each further day of a meal plan with this trigger; the food variant answers it unrouted.
const PLAN_DAY = 'planDay';
const PHOTO_SEEN = '(the photo, seen in an earlier round)';
const WHY_NONE = { not_about_journal_or_app: 'notAboutJournalOrApp', unsafe: 'unsafe', unclear: 'unclear' };

class Stopped extends Error {}

const words = (s) => s.split(/\s+/).filter(Boolean).length;
const textOf = (content) =>
  (Array.isArray(content) ? content : [])
    .filter((b) => b && b.type === 'text' && typeof b.text === 'string')
    .map((b) => b.text)
    .join('')
    .trim();

// Plain words only: no markdown, no links; 1500 characters, cut at a sentence.
function plainText(s) {
  let t = String(s)
    .replace(/\[([^\]]*)\]\([^)]*\)/g, '$1')
    .replace(/https?:\/\/\S+|www\.\S+/gi, '')
    .replace(/[*_`#>]+/g, '')
    .replace(/^[ \t]*(?:[-•]|\d+\.)[ \t]+/gm, '')
    .replace(/[ \t]+/g, ' ')
    .replace(/\n{3,}/g, '\n\n')
    .trim();
  if (t.length > MAX_TEXT) {
    const cut = t.slice(0, MAX_TEXT);
    const end = Math.max(cut.lastIndexOf('. '), cut.lastIndexOf('? '), cut.lastIndexOf('! '));
    t = end > 0 ? cut.slice(0, end + 1) : cut;
  }
  return t;
}

const firstSentence = (s) => {
  const m = s.match(/^.*?[.?!](\s|$)/s);
  return (m ? m[0] : s).trim();
};

// For ask: every numeral in the prose was in what the phone sent.
function numeralsFromSent(text, sent) {
  const nums = text.match(/\d+(?:[.,]\d+)?/g) || [];
  return nums.every((n) => sent.includes(n));
}

// Changes to what was done, not to the plan: like the journal's, they need no words.
const ON_LOG = new Set(['session.logWithoutPlayer', 'session.fixSet', 'session.deleteLog', 'session.feedback', 'session.morningCheck']);

const ASKS_A_FIGURE = /^\s*(how (many|much|often|long)|when|which|what (day|time|have|did))\b/i;
const COMPARES = /\b(compared?|than|versus|vs|or|between|against|differ\w*|more|less|fewer|usually|usual|average|normal|change[ds]?)\b/i;
// A figure or a day is on the view; which of two is the more is not.
const answeredByView = (asked) => ASKS_A_FIGURE.test(asked) && !COMPARES.test(asked);

// For ask: a sentence that points at a place on the screen (the phone lays blocks out, not the model) is dropped.
const PLACE = /\b(above|below|beneath|underneath)\b/i;
const without = (what, text) => (text.match(/[^.?!]+(?:[.?!]+|$)/g) || []).filter((s) => !what.test(s)).join('').trim();
const withoutPlaceWords = (text) => without(PLACE, text);
// Beside a change: a sentence about the card that asks for their tap says what the card does.
const CARD = /\b(a|the|this|that) card\b|\bto confirm\b/i;

// A photo goes to the model once; later rounds carry words in its place, so the carry stays inside its cap.
const withoutPhotos = (messages) => messages.map((m) => ({
  ...m,
  content: Array.isArray(m.content) ? m.content.map((b) => (b && b.type === 'image' ? { type: 'text', text: PHOTO_SEEN } : b)) : m.content,
}));
// A sentence holding one of the journal's own ids, or a day as the wire writes it, was the model talking to itself.
function withoutIds(text, parts) {
  const ids = new Set();
  const walk = (v, key) => {
    if (Array.isArray(v)) v.forEach((x) => walk(x, key));
    else if (v != null && typeof v === 'object') for (const [k, x] of Object.entries(v)) walk(x, k);
    else if (typeof v === 'string' && ['id', 'ref', 'planID', 'mealID', 'markerId'].includes(key)) ids.add(v);
  };
  walk(parts, '');
  const inward = (s) => /\b\d{4}-\d{2}-\d{2}\b/.test(s) || [...ids].some((id) => id.length > 2 && s.includes(id));
  if (!inward(text)) return text;
  return (text.match(/[^\n.?!]+(?:[.?!]+(?=\s|$)|(?=\n)|$|[.?!])\s*/g) || []).filter((s) => !inward(s)).join('').trim();
}

const encodeCarry = (c) => Buffer.from(JSON.stringify({ ...c, m: withoutPhotos(c.m) }), 'utf8').toString('base64');
// The phone's refusal codes for run_queries, whole call or per query: codes and counts only.
function countQueries(stats, toolResults) {
  for (const t of toolResults) {
    if (t.tool !== 'run_queries') continue;
    const each = Array.isArray(t.output?.results) ? t.output.results : [];
    const codes = t.refused ? [t.refused] : each.filter((r) => r && r.refused).map((r) => r.refused);
    stats.queriesRun = (stats.queriesRun ?? 0) + each.length;
    stats.queriesRefused = (stats.queriesRefused ?? 0) + codes.length;
    if (codes.length > 0 && stats.queryRefusal === undefined) stats.queryRefusal = String(codes[0]);
  }
}

// The rounds' transcript as the phone carries it: a: ability, s: short, m: messages, v: variant, and what this turn has
// already shown (b), proposed (p) and answered beside the reads it waits for (r).
function decodeCarry(s) {
  try {
    const c = JSON.parse(Buffer.from(s, 'base64').toString('utf8'));
    if (c == null || typeof c !== 'object' || !Array.isArray(c.m) || c.m.length === 0) return null;
    if (!c.m.every((m) => m && (m.role === 'user' || m.role === 'assistant') && Array.isArray(m.content))) return null;
    const list = (v) => (Array.isArray(v) ? v.filter((x) => x != null && typeof x === 'object') : []);
    return { a: c.a, s: c.s === true, m: c.m, v: Object.hasOwn(VARIANTS, c.v) ? c.v : 'general', b: list(c.b), p: list(c.p), r: list(c.r) };
  } catch {
    return null;
  }
}

// Each call of a tool turn re-reads the ones before it from the cache. The mark goes on a copy: it is not the transcript's.
function cachedToHere(messages) {
  const last = messages.at(-1);
  if (!Array.isArray(last.content) || last.content.length === 0) return messages;
  return [...messages.slice(0, -1), { ...last, content: [...last.content.slice(0, -1), { ...last.content.at(-1), cache_control: { type: 'ephemeral' } }] }];
}

function modelRequest(spec, messages) {
  const system = spec.system.map((text) => ({ type: 'text', text }));
  system[system.length - 1] = { ...system[system.length - 1], cache_control: { type: 'ephemeral' } };
  const output_config = { effort: spec.effort };
  if (spec.schema) output_config.format = { type: 'json_schema', schema: spec.schema };
  const req = { model: spec.model, max_tokens: spec.maxTokens, thinking: { type: 'adaptive' }, output_config, system, messages: spec.tools ? cachedToHere(messages) : messages };
  if (spec.tools) req.tools = spec.tools;
  return req;
}

function firstMessage(req) {
  const parts = Object.fromEntries(Object.entries(req.parts).filter(([k]) => !PHOTOS.includes(k)));
  const content = PHOTOS.filter((p) => req.parts[p] !== undefined)
    .map((p) => ({ type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: req.parts[p] } }));
  // Weekdays are where a model slips, so the days either side are spelt out.
  const { day, time } = localNow(req.card.now, req.card.timeZone);
  const named = (d) => `${new Date(`${d}T00:00:00Z`).toLocaleDateString('en-GB', { weekday: 'long', timeZone: 'UTC' })} ${d}`;
  const span = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => named(addDays(day, from + i))).join(', ');
  const now = { today: `${named(day)}, ${time}`, coming: span(1, 13), past: span(-7, -1) };
  content.push({ type: 'text', text: JSON.stringify({ now, trigger: req.trigger, text: req.text, card: req.card, parts }) });
  return [{ role: 'user', content }];
}

function specFor(ability, variant, caps) {
  if (ability === 'talk' && caps.includes(ACTS_CAP)) return VARIANTS[variant];
  if (ability === 'ask' && caps.includes('tables2')) return ASK_WITH_TABLES;
  return SPECIALISTS[ability];
}
const ASK_WITH_TABLES = { ...SPECIALISTS.ask, system: [...SPECIALISTS.ask.system, MORE_TABLES] };

// The queries the phone ran in this turn, by id: only their rows can be shown.
function queriesRan(messages) {
  const ran = new Set();
  for (const b of messages.flatMap((m) => m.content)) {
    if (b.type !== 'tool_result' || b.is_error || typeof b.content !== 'string' || !b.content.startsWith('{"results"')) continue;
    try {
      for (const r of JSON.parse(b.content).results) if (r?.id && !r.refused) ran.add(r.id);
    } catch {
      // Not a query's result.
    }
  }
  return ran;
}

// Every part the phone sent in this turn: round 0's, which the first message holds, and each look_up's result since.
function partsSent(messages) {
  let parts = {};
  try {
    parts = JSON.parse(messages[0].content.find((b) => b.type === 'text').text).parts ?? {};
  } catch {
    parts = {};
  }
  const asked = new Map();
  for (const m of messages) {
    for (const b of m.content) {
      if (b.type === 'tool_use' && b.name === 'look_up') asked.set(b.id, b.input?.part);
      if (b.type !== 'tool_result' || b.is_error || !asked.has(b.tool_use_id)) continue;
      try {
        const value = JSON.parse(b.content);
        if (value != null) parts[asked.get(b.tool_use_id)] = value;
      } catch {
        // A result that is not JSON holds no part.
      }
    }
  }
  return parts;
}

// The variant a talk turn gets. 'breach' and 'plan' are the train variant's no-text turns; the phone is told 'train'.
function variantFor(req, domain) {
  if (req.trigger === 'breach') return 'breach';
  if (PLAN_TRIGGERS.includes(req.trigger)) return 'plan';
  if (req.trigger === PLAN_DAY) return 'food';
  return domain === 'food' || domain === 'train' ? domain : 'general';
}

const wireVariant = (v) => (v === 'breach' || v === 'plan' ? 'train' : v);

function routerMessage(req) {
  const body = {
    text: req.text,
    recent: req.card.recent.slice(-3).map((r) => ({ who: r.who, ability: r.ability, firstLine: r.text.slice(0, 120) })),
    has: req.card.has,
    areas: req.card.areas,
    hint: req.card.hint,
  };
  return [{ role: 'user', content: JSON.stringify(body) }];
}

// One model call; talk's prose is streamed as it comes.
async function callModel(ctx, spec, messages, { stream = false } = {}) {
  if (ctx.signal?.aborted) throw new Stopped();
  ctx.stats.modelCalls++;
  ctx.stats.model = spec.model;
  ctx.stats.effort = spec.effort;
  const s = ctx.client.messages.stream(modelRequest(spec, messages), { signal: ctx.signal });
  if (stream && ctx.sendChunk) {
    s.on('text', (delta) => {
      ctx.stats.streamed = true;
      ctx.sendChunk({ type: 'text', text: delta });
    });
  }
  let message;
  try {
    message = await s.finalMessage();
  } catch (e) {
    if (ctx.signal?.aborted) throw new Stopped();
    ctx.stats.apiStatus = e?.status ?? undefined;
    ctx.stats.apiError = e?.error?.error?.type ?? e?.name;
    throw e;
  }
  const u = message?.usage || {};
  ctx.stats.tokensIn += u.input_tokens ?? 0;
  ctx.stats.tokensOut += u.output_tokens ?? 0;
  ctx.stats.cacheRead += u.cache_read_input_tokens ?? 0;
  ctx.stats.cacheWrite += u.cache_creation_input_tokens ?? 0;
  ctx.stats.stop = message?.stop_reason;
  return message;
}

function parseJson(message) {
  try {
    return JSON.parse(textOf(message.content));
  } catch {
    return null;
  }
}

async function route(ctx, req) {
  ctx.status('routing');
  const message = await callModel(ctx, ROUTER, routerMessage(req));
  ctx.stats.routed = true;
  // A router refusal falls through to talk.
  if (!message || message.stop_reason === 'refusal') return { ability: 'talk', short: false, domain: 'general' };
  const r = parseJson(message);
  if (r == null || typeof r !== 'object') return { ability: 'talk', short: false, domain: 'general' };
  ctx.stats.sure = r.sure;
  ctx.stats.domain = r.domain;
  ctx.stats.routedTo = r.ability;
  if (r.ability === 'none') return { reason: WHY_NONE[r.why_none] ?? 'unclear' };
  if (r.sure === 'no') {
    const options = [...new Set((Array.isArray(r.clarify) ? r.clarify : []).filter((a) => a in SPECIALISTS))];
    if (options.length < 2) options.push(...['talk', 'ask', 'log'].filter((a) => !options.includes(a)));
    const question = typeof r.clarifyQuestion === 'string' && r.clarifyQuestion.trim() !== ''
      ? plainText(r.clarifyQuestion).slice(0, 200)
      : 'Did you mean one of these?';
    return { reason: 'clarify', clarify: { question, options: options.slice(0, 2) } };
  }
  let ability = r.ability in SPECIALISTS ? r.ability : 'talk';
  // Notes and tags need the parts their triggers attach; log needs the habit list.
  if ((ability === 'notes' && !req.parts.note) || (ability === 'tags' && !req.parts.labels) || ability === 'label') ability = 'talk';
  if (ability === 'log' && req.parts.log == null && logFromCard(req.card, req.text) == null) ability = 'talk';
  return { ability, short: r.short === true, domain: r.domain };
}

// Structured specialists: one call, the reply built from checked output.
async function runStructured(ctx, req, ability) {
  let spec = SPECIALISTS[ability];
  ctx.status('writing');
  let input;
  let note = null;
  let logInput = null;
  if (ability === 'notes') {
    note = req.parts.note;
    if (note == null || typeof note !== 'object' || noteReader.validNote({ note: note.text }) == null) return { reason: 'invalid' };
    input = [{ role: 'user', content: note.text }];
  } else if (ability === 'log') {
    logInput = req.parts.log != null ? validLogPart(req.parts.log) : logFromCard(req.card, req.text);
    if (logInput == null) return { reason: 'invalid' };
    spec = logSpec(logInput);
    if (ctx.mealsOn) spec = withMeals(spec);
    if (ctx.moodsOn) spec = withMoods(spec);
    const words = entryReader.messageRequest(logInput).messages[0].content;
    const read = logInput.read == null ? '' : `\nAlready read (habit by number):\n${JSON.stringify(logInput.read)}`;
    input = [{ role: 'user', content: words + read }];
  } else if (ability === 'tags') {
    if (tagTidy.validLabels({ labels: req.parts.labels }) == null) return { reason: 'invalid' };
    input = [{ role: 'user', content: JSON.stringify(req.parts.labels) }];
  } else if (ability === 'names') {
    input = [{ role: 'user', content: JSON.stringify(req.parts.habit) }];
  } else if (ability === 'label') {
    input = [{ role: 'user', content: [{ type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: req.parts.labelPhoto } }, { type: 'text', text: 'The label.' }] }];
  }
  const message = await callModel(ctx, spec, input);
  if (!message || message.stop_reason === 'refusal') return { reason: 'refusal' };
  if (message.stop_reason === 'max_tokens') return { reason: 'other' };
  const out = parseJson(message);
  if (out == null) return { reason: 'other' };
  const actions = [];
  const blocks = [];
  let text;
  if (ability === 'names') {
    const own = req.parts.habit.name.trim().toLowerCase();
    const names = [...new Set((Array.isArray(out.names) ? out.names : [])
      .filter((n) => typeof n === 'string')
      .map((n) => n.trim().toLowerCase())
      .filter((n) => n !== '' && n.length <= 40 && n !== own && !/[\r\n]/.test(n)))].slice(0, 10);
    ctx.stats.dropped += (Array.isArray(out.names) ? out.names.length : 0) - names.length;
    actions.push({ tool: 'habit.names', input: { names } });
    text = names.length > 0 ? 'Other names added.' : 'No other names.';
  } else if (ability === 'notes') {
    const { tags, dropped } = noteReader.checkTags(out.tags, note.text);
    ctx.stats.dropped += dropped;
    if (tags.length > 0) actions.push({ tool: 'tags.apply', input: { tags: tags.map((t) => ({ path: t.path, quote: t.quote })) } });
    if (req.trigger === 'note' && req.caps.includes('block.question')) {
      const { question: asked } = noteReader.checkQuestion(out.question, out.quote, note.text);
      if (asked != null) blocks.push({ type: 'question', id: 'b1', alt: asked.question, question: asked.question, quote: asked.quote });
    }
    text = tags.length > 0 ? 'Tags suggested.' : 'No tags fit.';
  } else if (ability === 'tags') {
    const { suggestions, dropped } = tagTidy.checkSuggestions(out.suggestions, req.parts.labels);
    ctx.stats.dropped += dropped;
    for (const s of suggestions) {
      actions.push({ tool: 'tags.merge', input: { from: s.from, to: s.path ?? s.label } });
    }
    text = suggestions.length > 0 ? `${suggestions.length} to tidy.` : 'Nothing to tidy.';
  } else if (ability === 'label') {
    if (out.readable !== true) return { reason: 'unclear' };
    actions.push({ tool: 'label.read', input: labelFigures(out) });
    text = 'Read.';
  } else {
    // The review card is built on the phone from these actions.
    const { entries, dropped } = entryReader.checkEntries(out.entries, logInput);
    ctx.stats.dropped += dropped;
    const meals = ctx.mealsOn ? checkMeals(out.meals, logInput, req, ctx.stats) : [];
    const moods = ctx.moodsOn ? checkMoods(out.moods, logInput) : [];
    // Words routed here that record nothing were about something else.
    if (entries.length === 0 && meals.length === 0 && moods.length === 0) {
      return ctx.stats.routed && !ctx.handedOff ? { handOff: 'talk' } : { reason: 'unclear' };
    }
    for (const e of entries) actions.push({ tool: 'entry.log', input: { ...e, note: ONLY_AMOUNT.test(e.note ?? '') ? '' : e.note } });
    for (const m of meals) actions.push({ tool: 'meal.log', input: m });
    for (const m of moods) actions.push({ tool: 'mood.log', input: m });
    text = 'Is this right?';
  }
  return { reason: 'ok', reply: { v: 1, text, blocks, actions } };
}

// "a couple of beers" is the entry itself, not what was going on.
const ONLY_AMOUNT = /^(last night|yesterday|today|tonight|this morning|earlier)$|^(had |drank |ate )?(a|an|one|two|three|four|five|six|\d+|some|a couple|a few|couple|few)( more)?( of)?( \S+){1,2}$/i;

const MEAL_RULE = [
  'Also give meals: each meal or snack they say they ate, one per time they name, with day from the dates listed,',
  'time HH:mm or null when they name none, text what it was in a few words ("Kebab", "Whey and a banana"), and items: each',
  'food with name, amount, unit (g, ml, serving or pack) and nutrients, your estimate for that whole amount.',
  'Habit entries stay entries as before; meals [] when none.',
].join(' ');

const MEAL_ITEM = {
  type: 'object',
  properties: {
    name: { type: 'string' },
    amount: { type: 'number' },
    unit: { type: 'string', enum: ['g', 'ml', 'serving', 'pack'] },
    nutrients: {
      type: 'object',
      properties: Object.fromEntries(['kcal', 'proteinG', 'carbG', 'fatG', 'fibreG'].map((k) => [k, { type: 'number' }])),
      required: ['kcal', 'proteinG', 'carbG', 'fatG', 'fibreG'],
      additionalProperties: false,
    },
  },
  required: ['name', 'amount', 'unit', 'nutrients'],
  additionalProperties: false,
};
const MEAL = {
  type: 'object',
  properties: {
    day: { type: 'string' },
    time: { anyOf: [{ type: 'string' }, { type: 'null' }] },
    text: { type: 'string' },
    items: { type: 'array', items: MEAL_ITEM },
  },
  required: ['day', 'time', 'text', 'items'],
  additionalProperties: false,
};

// The log specialist with meals beside its entries.
function withMeals(spec) {
  const schema = {
    ...spec.schema,
    properties: { ...spec.schema.properties, meals: { type: 'array', items: MEAL } },
    required: [...spec.schema.required, 'meals'],
  };
  return { ...spec, schema, system: [...spec.system.slice(0, -1), MEAL_RULE, spec.system.at(-1)] };
}

const MOOD_RULE = [
  'Also give moods: each feeling they say they have or had, one per time, with day from the dates listed, time HH:mm or',
  'null, family and the closest word of that family, or null when none is close. "Feeling rough", "wiped out" and "good day"',
  'are feelings too, a pain is not; strength 1 to 5 only when they give a number; moods [] when they name none.',
  `Families and words: ${MOODS.map((f) => `${f.id}: ${f.words.join(' ')}`).join('; ')}.`,
].join(' ');
const MOOD = {
  type: 'object',
  properties: {
    day: { type: 'string' },
    time: { anyOf: [{ type: 'string' }, { type: 'null' }] },
    family: { type: 'string', enum: MOODS.map((f) => f.id) },
    word: { anyOf: [{ type: 'string' }, { type: 'null' }] },
    strength: { anyOf: [{ type: 'integer', enum: [1, 2, 3, 4, 5] }, { type: 'null' }] },
  },
  required: ['day', 'time', 'family', 'word', 'strength'],
  additionalProperties: false,
};
function withMoods(spec) {
  const schema = {
    ...spec.schema,
    properties: { ...spec.schema.properties, moods: { type: 'array', items: MOOD } },
    required: [...spec.schema.required, 'moods'],
  };
  return { ...spec, schema, system: [...spec.system.slice(0, -1), MOOD_RULE, spec.system.at(-1)] };
}

// mood.log proposals as the phone's review card reads them: a date it was sent, a family and a word of that family.
function checkMoods(raw, logInput) {
  const days = new Set(logInput.dates.map((d) => d.date));
  return (Array.isArray(raw) ? raw : []).filter((m) => m != null && typeof m === 'object' && days.has(m.day)).slice(0, 4).flatMap((m) => {
    const family = MOODS.find((f) => f.id === m.family);
    if (family == null) return [];
    const word = {
      ...(family.words.includes(m.word) ? { word: m.word } : {}), ...(Number.isInteger(m.strength) && m.strength >= 1 && m.strength <= 5 ? { strength: m.strength } : {}),
    };
    // The phone reads a date with a time, or neither, which is now.
    const at = typeof m.time === 'string' && TIME.test(m.time) ? { date: m.day, time: m.time } : m.day === logInput.now.slice(0, 10) ? {} : { date: m.day };
    return [{ family: family.id, ...word, ...at }];
  });
}

// The label's rows as the page's figures; one outside what a label can say is dropped.
const LABEL_MOST = { abv: 100, volumeMl: 5000, caffeineMg: 2000, nicotineMg: 100, servingAmount: 5000 };
function labelFigures(out) {
  const read = { per100: {}, perServing: {} };
  const name = plainText(typeof out.name === 'string' ? out.name : '').slice(0, 60);
  if (name) read.name = name;
  for (const { of, what, value } of Array.isArray(out.figures) ? out.figures : []) {
    const whole = what in LABEL_MOST;
    const most = whole ? LABEL_MOST[what] : what === 'kcal' ? (of === 'per100' ? 1000 : 8000) : of === 'per100' ? 100 : 1000;
    if ((of === 'whole') !== whole || typeof value !== 'number' || !(value >= 0 && value <= most)) continue;
    if (whole) read[what] = value;
    else read[of][what] = value;
  }
  return read;
}

const MEAL_TOOL = DESKS.food.find((t) => t.id === 'meal.log');
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;

// meal.log proposals from the log specialist: a day it was sent, the first meal of each time, each passing meal.log's check.
function checkMeals(raw, logInput, req, stats) {
  const days = new Set(logInput.dates.map((d) => d.date));
  const view = checkView(req.parts, req.card, []);
  const seen = new Set();
  const out = [];
  for (const m of Array.isArray(raw) ? raw : []) {
    const time = m?.time == null ? null : m.time;
    const ok = m != null && typeof m === 'object' && days.has(m.day) && (time === null || (typeof time === 'string' && TIME.test(time))) &&
      typeof m.text === 'string' && m.text.trim() !== '' && m.text.length <= 300 && Array.isArray(m.items) &&
      m.items.length >= 1 && m.items.length <= 12 && !seen.has(`${m.day} ${time}`);
    const input = ok ? { day: m.day, ...(time ? { time } : {}), text: m.text, items: m.items } : null;
    if (input == null || refusal(MEAL_TOOL, input, view) != null || out.length >= MAX_ACTIONS) {
      stats.dropped++;
      continue;
    }
    seen.add(`${m.day} ${time}`);
    out.push(input);
  }
  return out;
}

// The tools the server answers itself, each {content, error?}. A shown block or a proposed action joins the turn.
const proposed = 'proposed: the app shows it';
function serverTool(turn, call) {
  const { ctx, req, spec, actions, blocks } = turn;
  const { caps } = req;
  const no = (why) => ({ content: why, error: true });
  const show = (block) => {
    if (blocks.length >= MAX_BLOCKS) return no('too_many_blocks');
    const same = ({ id, alt, ...rest }) => JSON.stringify(rest);
    if (blocks.some((b) => same(b) === same(block))) return { content: 'shown already' };
    const whole = { type: block.type, id: `b${blocks.length + 1}`, ...block };
    blocks.push(whole);
    // Drawn while the words are still being written; the reply holds it too.
    if (caps.includes(ACTS_CAP)) ctx.sendChunk?.({ type: 'block', block: whole });
    return { content: 'shown' };
  };
  const input = call.input ?? {};
  switch (call.name) {
    case 'hand_off': return no('stay: answer it yourself');
    case 'open_guide': {
      const text = openGuides(input.names);
      return text == null ? no('no such guide') : { content: text, reads: true };
    }
    case 'more_tools': {
      const own = new Set(spec.tools.filter((t) => !t.defer_loading).map((t) => t.name));
      const more = (DESKS[DESK_NAMES[input.desk]] ?? []).filter((t) => !own.has(t.name));
      return more.length === 0 ? no('you have them already') : { content: more.map((t) => ({ type: 'tool_reference', tool_name: t.name })), reads: true };
    }
    case 'change_setting': {
      const value = settingValue(input.key, input.value);
      if (!caps.includes('block.confirm')) return no('needs_update: this app cannot confirm a change');
      if (value === undefined) return no('invalid: not a value that setting takes');
      actions.push({ tool: 'setting.set', input: { key: input.key, value } });
      return { content: proposed };
    }
    case 'reminders_all_off':
      if (!caps.includes('block.confirm')) return no('needs_update: this app cannot confirm a change');
      if (!actions.some((a) => a.tool === 'reminders.allOff')) actions.push({ tool: 'reminders.allOff', input: {} });
      return { content: proposed };
    case 'escalate':
      if (!actions.some((a) => a.tool === 'escalate')) actions.push({ tool: 'escalate', input: {} });
      return { content: 'escalated: end your turn in one short sentence' };
    case 'show_link': {
      if (!caps.includes('block.link')) return no('needs_update: this app cannot show links');
      const target = linkTarget(input, req);
      if (target == null) return no('needs_update: this app cannot open that place');
      const label = plainText(input.label || '').slice(0, 60) || 'Open';
      return show({ type: 'link', alt: label, label, style: input.style === 'button' ? 'button' : 'chip', target });
    }
    case 'show_replies': {
      if (!caps.includes('block.replies')) return no('needs_update: this app cannot show replies');
      const options = (Array.isArray(input.options) ? input.options : [])
        .map((o) => ({ label: plainText(o?.label || '').slice(0, 40), send: plainText(o?.send || '').slice(0, 200) }))
        .filter((o) => o.label !== '' && o.send !== '')
        .slice(0, MAX_REPLIES);
      if (options.length === 0) return no('invalid: no options');
      return show({ type: 'replies', alt: options.map((o) => o.label).join(' / '), options });
    }
    case 'show_block': {
      if (!caps.includes(`block.${input.kind}`)) return no('needs_update: this app cannot show that');
      const { fields, alt, why } = blockFields(input, turn.parts, turn.view().sent, turn.today);
      if (why) return no(why);
      return show({ type: input.kind, alt: alt ?? (plainText(input.alt || '').slice(0, 200) || 'Here it is.'), ...fields });
    }
    case 'show_chart':
    case 'show_result': return showResult(turn, call.name === 'show_chart' ? { ...input, as: 'chart' } : input, show, no);
    default: return propose(turn, call, no);
  }
}

function showResult({ req, ran }, input, show, no) {
  const kind = ['table', 'stat', 'chart'].includes(input.as) ? input.as : 'table';
  if (!req.caps.includes(`block.${kind}`)) return no('needs_update: this app cannot show that');
  const alt = plainText(input.alt || '').slice(0, 200);
  if (kind === 'chart' && input.spec !== undefined) {
    const spec = chartSpec(input.spec, req.card);
    return spec == null ? no('invalid: not a chart spec this app draws') : show({ type: kind, alt, spec });
  }
  if (typeof input.query !== 'string') return no('invalid: name a query');
  if (!ran.has(input.query)) return no('invalid: name a query the phone has run and not refused; show it once its count is back');
  const block = { type: kind, alt, query: input.query };
  if (kind === 'table') {
    block.maxRows = 20;
    const columns = Array.isArray(input.columns) ? input.columns : [];
    if (columns.length > 0 && columns.length <= 20 && columns.every((n) => typeof n === 'string' && n.length <= 40)) {
      block.columns = columns.map((n) => plainText(n));
    }
  }
  if (kind === 'stat') block.label = plainText(input.label || '').slice(0, 60);
  return show(block);
}

// What a change is to, for the actions a turn makes at most once of each thing.
const SUBJECT = {
  'plan.setWeek': ['weekStart'], 'plan.setBlock': [], 'session.move': ['session'], 'session.skip': ['session'], 'session.doToday': ['session'],
  'session.adjustDose': ['session', 'step'], 'session.swapExercise': ['session', 'from'], 'training.setProfile': [], 'training.setLoads': [],
  'intake.answer': ['id'], 'habit.edit': ['habitId'], 'habit.setLine': ['habitId'], 'habit.create': ['name'], 'entry.edit': ['entryId'],
  'entry.delete': ['entryId'], 'meal.fix': ['mealId'], 'meal.delete': ['mealId'], 'day.note': ['day'], 'food.save': ['name'], 'food.edit': ['food'],
};

function propose(turn, call, no) {
  const { req, spec, actions, today } = turn;
  const act = (spec.actionTools ?? []).find((t) => t.name === call.name);
  if (act == null) return no('unknown_tool');
  if (!req.caps.includes('block.confirm')) return no('needs_update: this app cannot confirm a change');
  if (actions.length >= MAX_ACTIONS) return no('too_many: twelve changes a turn at most');
  if (act.id === 'session.decide' && actions.some((a) => a.tool === 'session.decide')) return no('one_decide');
  const view = turn.view();
  const input = readInput(act, call.input, view);
  const why = refusal(act, input, view);
  if (why != null) return no(`refused: ${why}`);
  if (act.id === 'mealPlan.editMeal') {
    const planned = actions.find((a) => a.tool === act.id)?.input.day;
    if (planned != null && planned !== input.day) return no(`one_day: this turn plans ${planned}; the phone asks for the next day`);
    if (input.day < today) return no('refused: past');
  }
  // The same change to the same thing again in one turn is a correction, and takes the first one's place.
  const target = SUBJECT[act.id];
  const again = target ? actions.findIndex((a) => a.tool === act.id && target.every((k) => a.input[k] === input[k])) : -1;
  if (again >= 0) actions.splice(again, 1);
  actions.push({ tool: act.id, input });
  return { content: proposed };
}

// Tool-using specialists (talk, ask): rounds through the phone, carried in `carry`.
async function runTools(ctx, req, ability, short) {
  let messages;
  let shortened = false;
  let nudged = false;
  let explained = false;
  let calls = 0;
  let blocks = [];
  let actions = [];
  if (req.round === 0 || ctx.handedOff) {
    messages = firstMessage(req);
  } else {
    const carry = decodeCarry(req.carry);
    if (carry == null || carry.a !== ability) return { reason: 'invalid' };
    if (ability === 'talk') ctx.variant = carry.v;
    short = carry.s;
    messages = carry.m;
    blocks = carry.b;
    actions = carry.p;
    const last = messages[messages.length - 1];
    const pending = last.role === 'assistant' ? last.content.filter((b) => b && b.type === 'tool_use') : [];
    if (pending.length === 0) return { reason: 'invalid' };
    const answered = new Map(carry.r.map((r) => [r.tool_use_id, r]));
    const results = new Map(req.toolResults.map((t) => [t.id, t]));
    countQueries(ctx.stats, req.toolResults);
    messages.push({
      role: 'user',
      content: pending.map((call) => {
        if (answered.has(call.id)) return answered.get(call.id);
        const r = results.get(call.id);
        if (r == null) return { type: 'tool_result', tool_use_id: call.id, is_error: true, content: 'not_run' };
        if (r.refused) return { type: 'tool_result', tool_use_id: call.id, is_error: true, content: `refused: ${r.refused}` };
        return { type: 'tool_result', tool_use_id: call.id, content: JSON.stringify(r.output) };
      }),
    });
  }
  const variant = ability === 'talk' ? ctx.variant : 'general';
  const spec = specFor(ability, variant, req.caps);
  const parts = partsSent(messages);
  const turn = {
    ctx, req, spec, blocks, actions, parts, ran: queriesRan(messages), today: localNow(req.card.now, req.card.timeZone).day,
    view: () => checkView(parts, req.card, actions),
  };
  ctx.status(ability === 'ask' ? 'counting' : 'writing');
  const finish = (text) => ({ reason: 'ok', reply: { v: 1, text, blocks, actions } });
  const planned = () => actions.some((a) => /^(plan|session|training)\./.test(a.tool) && !ON_LOG.has(a.tool));
  for (;;) {
    if (++calls > MAX_CALLS) return actions.length > 0 ? finish('') : { reason: 'other' };
    const message = await callModel(ctx, spec, messages, { stream: spec.streams && !shortened });
    if (!message || message.stop_reason === 'refusal') return { reason: 'refusal' };
    if (message.stop_reason === 'max_tokens') return actions.length > 0 ? finish('') : { reason: 'other' };
    const content = Array.isArray(message.content) ? message.content : [];
    messages.push({ role: 'assistant', content });
    if (message.stop_reason === 'pause_turn') continue;
    const toolCalls = content.filter((b) => b && b.type === 'tool_use');
    let text = withoutIds(plainText(textOf(content)), parts);
    if (message.stop_reason === 'tool_use' && toolCalls.length > 0) {
      const handOff = toolCalls.find((c) => c.name === 'hand_off');
      if (handOff && !ctx.handedOff && actions.length === 0 && handOff.input?.ability in SPECIALISTS && handOff.input.ability !== ability) {
        return { handOff: handOff.input.ability };
      }
      const phone = toolCalls.filter((c) => PHONE_TOOLS.includes(c.name));
      const read = phone.length > 0 && req.round < spec.rounds;
      let ends = phone.length === 0;
      const results = toolCalls.filter((c) => !(read && phone.includes(c))).map((c) => {
        ctx.stats.serverTools++;
        const r = PHONE_TOOLS.includes(c.name)
          ? { content: 'no_more_reads: answer with what you have', error: true }
          : serverTool(turn, c);
        if (r.error) ctx.stats.refused++;
        if (r.error || r.reads) ends = false;
        return { type: 'tool_result', tool_use_id: c.id, content: r.content, ...(r.error ? { is_error: true } : {}) };
      });
      if (read) {
        ctx.stats.phoneTools += phone.length;
        return {
          need: {
            type: 'need',
            ability,
            tools: phone.map((c) => ({ id: c.id, tool: c.name, input: c.name === 'run_queries' ? capQueries(c.input) : c.input })),
            carry: encodeCarry({ a: ability, s: short, m: messages, v: variant, b: blocks, p: actions, r: results }),
          },
        };
      }
      messages.push({ role: 'user', content: results });
      // A change or a view the app shows needs no second call to say so. Training explains itself, so without words it
      // is asked for them. "Now next week." beside a call is not yet the message.
      const silent = variant !== 'breach' && (planned() ? words(text) < 8 : text === '' && ability === 'ask' && blocks.length === 0);
      if (!ends || silent || (variant === 'plan' && !actions.some((a) => a.tool === 'plan.setWeek'))) continue;
    }
    if (variant === 'breach') {
      const decide = actions.find((a) => a.tool === 'session.decide');
      return decide == null ? { reason: 'other' } : finish(plainText(decide.input.why).slice(0, 200));
    }
    if (variant === 'plan' && !actions.some((a) => a.tool === 'plan.setWeek')) {
      if (nudged) return { reason: 'other' };
      nudged = true;
      messages.push({ role: 'user', content: [{ type: 'text', text: 'End with set_week.' }] });
      continue;
    }
    // Given only its tools' results, a model may end there without a word.
    if (ability === 'talk' && text === '' && planned() && !explained) {
      explained = true;
      if (content.length === 0) messages.pop();
      messages.push({ role: 'user', content: [{ type: 'text', text: 'Say what you changed and why, in one or two short sentences.' }] });
      continue;
    }
    if (short && words(text) > SHORT_WORDS) {
      if (!shortened) {
        shortened = true;
        ctx.stats.shortened = true;
        messages.push({ role: 'user', content: [{ type: 'text', text: 'Shorter.' }] });
        continue;
      }
      text = firstSentence(text);
      ctx.stats.trimmed = true;
    }
    if (ability === 'ask') {
      const sent = JSON.stringify([req.text, req.toolResults.map((t) => t.output), messages.filter((m) => m.role === 'user')]);
      const counted = messages.some((m) => m.content.some?.((b) => b.type === 'tool_use' && b.name === 'run_queries'));
      const placed = withoutPlaceWords(text);
      const sound = numeralsFromSent(text, sent) && placed !== '';
      // The view alone answers how many or when; and words beside one are dropped when nothing was counted yet, which makes
      // a verdict a guess, or when they give a figure the phone never sent.
      if (blocks.length > 0) text = sound && counted && !answeredByView(req.text ?? '') ? placed : '';
      else if (text !== '') text = sound ? placed : 'I can\'t answer that from your journal.';
      for (const b of blocks) {
        const alt = withoutPlaceWords(b.alt);
        b.alt = !numeralsFromSent(b.alt, sent) || (alt === '' && b.alt !== '') ? 'Your results.' : alt;
      }
    }
    // The journal's changes speak for themselves; beside them the model only says what it looked at.
    // A question, or what could not be done, stays.
    const matters = /\?|\b(no|not|none|nothing|never|only|cannot|can't|couldn't|isn't|wasn't|didn't|don't|haven't)\b/i;
    if (ability === 'talk' && actions.length > 0) {
      if (CARD.test(text)) text = without(CARD, text);
      const alone = variant === 'general' || (variant === 'train' && !planned());
      if (alone && blocks.length === 0 && !matters.test(text)) text = '';
    }
    if (text === '' && actions.some((a) => a.tool === 'escalate')) text = 'That needs a longer look.';
    if (text === '' && blocks.length === 0 && actions.length === 0) return { reason: 'other' };
    return finish(text);
  }
}

// At most three queries reach the phone, as it runs no more.
function capQueries(input) {
  if (input == null || typeof input !== 'object' || !Array.isArray(input.queries)) return input;
  return { ...input, queries: input.queries.slice(0, MAX_QUERIES) };
}

// A link's wire target: {route, params} for a place this build has, {route: 'habit', params: {n}} for a habit in
// the card, {day} for today or an earlier day; null for anything else. Trends never (M5).
function linkTarget(input, req) {
  const route = input?.route;
  if (typeof route !== 'string') return null;
  if (route === 'day') {
    const day = input.day;
    if (typeof day !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(day)) return null;
    const real = new Date(`${day}T00:00:00Z`);
    if (Number.isNaN(real.getTime()) || real.toISOString().slice(0, 10) !== day) return null;
    return day <= localNow(req.card.now, req.card.timeZone).day ? { day } : null;
  }
  if (route.startsWith('trends') || !req.caps.includes(`route.${route}`)) return null;
  if (route === 'habit') {
    const n = input.n;
    const known = (req.card.habits || []).some((h) => h.n === n);
    return Number.isInteger(n) && known ? { route, params: { n } } : null;
  }
  return { route, params: {} };
}

async function runAbility(ctx, req, ability, short) {
  return SPECIALISTS[ability].tools ? runTools(ctx, req, ability, short) : runStructured(ctx, req, ability);
}

// The consent record on accountState/{uid}, or null.
async function readConsent(db, uid) {
  const snap = await db.collection('accountState').doc(uid).get();
  const c = snap.exists ? snap.get('consent') : null;
  if (c == null || typeof c !== 'object' || c.version !== 1 || !Array.isArray(c.areas)) return null;
  return c.areas.filter((a) => AREAS.includes(a));
}

// A stream quiet for this long says its last status again: a plan or a letter is a minute in the writing, and a phone's
// network lets go of a silent connection.
const QUIET_MS = 15000;

// The gates, the charge, the done event and its log line, shared by coachTurn and coachLong. kind: {validate(raw)
// -> req or null, setup(ctx, req, ticked), areas(ctx, ability) -> extra consent areas, limitMs(ctx, ability),
// answer(ctx, req, helpers) -> {out, ability} or {reason, extra}}. deps: {db, client (null if not configured), now(),
// requireAppCheck, unauthenticated() -> the error to throw, log(fields)}. Returns the final result; streams status
// and talk prose.
async function invoke(request, response, deps, kind) {
  const started = Date.now();
  const now = deps.now ? deps.now() : Date.now();
  const stats = {
    modelCalls: 0, phoneTools: 0, serverTools: 0, refused: 0, dropped: 0, tokensIn: 0, tokensOut: 0, cacheRead: 0, cacheWrite: 0,
    routed: false, charged: false, shortened: false, trimmed: false, streamed: false,
  };
  let quiet = null;
  let status = null;
  const chunks = response && request.acceptsStreaming ? (c) => {
    if (c.type === 'status') status = c;
    clearTimeout(quiet);
    if (status) quiet = setTimeout(() => chunks(status), deps.quietMs ?? QUIET_MS);
    return response.sendChunk(c);
  } : null;
  const ctx = {
    client: deps.client,
    signal: response?.signal,
    sendChunk: chunks,
    stats,
    status: (stage) => chunks && chunks({ type: 'status', stage, detail: null }),
  };
  let state = null;
  let req = null;
  const done = (reason, extra = {}) => {
    const left = allowance.band(state ? state.used : 0, now);
    const result = {
      type: 'done',
      done: {
        reason, reply: extra.reply ?? null, ability: extra.ability ?? null, clarify: extra.clarify ?? null, left,
        variant: extra.ability === 'talk' ? wireVariant(ctx.variant ?? 'general') : null,
        ...(extra.more ?? {}),
      },
    };
    deps.log?.(logFields({
      ...stats,
      reason,
      ability: extra.ability ?? undefined,
      variant: extra.ability === 'talk' ? ctx.variant : undefined,
      trigger: req?.trigger,
      round: req?.round,
      band: left.level,
      parts: req ? Object.keys(req.parts).length : undefined,
      toolResults: req ? req.toolResults.length : undefined,
      blocks: extra.reply ? extra.reply.blocks.length : undefined,
      actions: extra.reply ? extra.reply.actions.length : undefined,
      durationBucket: durationBucket(Date.now() - started),
    }));
    return result;
  };

  if (deps.requireAppCheck && !request.app) return done('appCheck');
  if (!request.auth) throw deps.unauthenticated();
  const uid = request.auth.uid;
  state = await allowance.read(deps.db, uid, now);
  if (request.auth.token?.firebase?.sign_in_provider === 'anonymous') return done('guest');
  if (!verifiedCaller(request.auth)) return done('unverified');
  req = kind.validate(request.data);
  if (req == null) return done('invalid');
  if (!req.caps.includes(CAPS_FAMILY)) return done('needsUpdate');
  if (ctx.client == null) return done('noKey');
  const ticked = await readConsent(deps.db, uid);
  if (ticked == null) return done('noConsent');
  kind.setup(ctx, req, ticked);
  const missing = (ability) =>
    [...areasCarried(req), ...(ability ? NEEDS_AREAS[ability] || [] : []), ...kind.areas(ctx, ability)]
      .some((a) => !ticked.includes(a));
  const admits = (ability) => allowance.admits(state, req.turnId, ability ? allowance.WEIGHTS[ability] : 1) &&
    (kind.admits ? kind.admits(req, state, ability) : true);
  if (missing(req.ability)) return done('areaMissing', { ability: req.ability });
  if (!admits(req.ability)) return done('enough', { ability: req.ability });

  let ability = req.ability;
  const limitMs = kind.limitMs(ctx, ability);
  let timer = null;
  if (limitMs) {
    const limit = new AbortController();
    timer = setTimeout(() => {
      ctx.timedOut = true;
      limit.abort();
    }, limitMs);
    ctx.signal = ctx.signal ? AbortSignal.any([ctx.signal, limit.signal]) : limit.signal;
  }
  try {
    const answered = await kind.answer(ctx, req, {
      missing,
      admits,
      track: (a) => {
        ability = a;
      },
    });
    if (answered.reason) return done(answered.reason, answered.extra);
    const { out } = answered;
    ability = answered.ability;
    if (out.need) {
      deps.log?.(logFields({ ...stats, ability, trigger: req.trigger, round: req.round, reason: 'ok', durationBucket: durationBucket(Date.now() - started) }));
      return ability === 'talk' ? { ...out.need, variant: wireVariant(ctx.variant) } : out.need;
    }
    if (out.reason !== 'ok') return done(out.reason, { ability, more: out.more });
    if (ctx.timedOut) return done('timeout', { ability });
    if (ctx.signal?.aborted) return done('stopped', { ability });
    if (!(kind.uncharged ?? UNCHARGED_TRIGGERS).includes(req.trigger)) {
      state = await allowance.charge(deps.db, uid, req.turnId, allowance.WEIGHTS[ability], now);
      stats.charged = true;
    }
    return done('ok', { ability, reply: out.reply });
  } catch (e) {
    if (ctx.timedOut) return done('timeout', { ability });
    if (e instanceof Stopped || ctx.signal?.aborted) return done('stopped', { ability });
    if (e?.name === 'APIConnectionTimeoutError' || e?.name === 'AbortError') return done('timeout', { ability });
    return done('apiError', { ability });
  } finally {
    clearTimeout(quiet);
    if (timer) clearTimeout(timer);
  }
}

const TURN = {
  validate(raw) {
    const req = validRequest(raw);
    // A phone that predates the need event's ability sends none on later rounds; the carry names it.
    if (req != null && req.round > 0 && req.ability === null) {
      const a = decodeCarry(req.carry)?.a;
      return ABILITIES.includes(a) ? { ...req, ability: a } : null;
    }
    return req;
  },
  setup(ctx, req, ticked) {
    ctx.variant = 'general';
    if (req.round > 0 && req.ability === 'talk') ctx.variant = decodeCarry(req.carry)?.v ?? 'general';
    else if (req.ability === 'talk') ctx.variant = variantFor(req, req.domain);
    ctx.mealsOn = req.caps.includes('block.review') && req.caps.includes(ACTS_CAP) && ticked.includes('food');
    ctx.moodsOn = req.caps.includes('block.review') && req.caps.includes(ACTS_CAP) && ticked.includes('mood');
  },
  // A turn with no words works on training itself. Any other desk answers with what is ticked: look_up refuses the rest.
  areas: (ctx, ability) => (ability === 'talk' && ['breach', 'plan'].includes(ctx.variant) ? ['training'] : []),
  // A breach turn answers within its limit, or the phone answers the breach alone.
  limitMs: (ctx, ability) => (ability === 'talk' ? VARIANTS[ctx.variant]?.limitMs : undefined),
  async answer(ctx, req, { missing, admits, track }) {
    let ability = req.ability;
    let short = false;
    // A photo is for food's desk or training's, whatever the words with it.
    const photo = PHOTOS.find((p) => req.parts[p] !== undefined);
    if (ability == null && photo) {
      ability = 'talk';
      track(ability);
      ctx.variant = photo === 'kitPhoto' ? 'train' : 'food';
    } else if (ability == null) {
      const routed = await route(ctx, req);
      if (routed.reason) return { reason: routed.reason, extra: { clarify: routed.clarify } };
      ability = routed.ability;
      track(ability);
      short = routed.short;
      ctx.domain = routed.domain;
      if (ability === 'talk') ctx.variant = variantFor(req, routed.domain);
      if (missing(ability)) return { reason: 'areaMissing', extra: { ability } };
      if (!admits(ability)) return { reason: 'enough', extra: { ability } };
    }
    let out = await runAbility(ctx, req, ability, short);
    if (out.handOff) {
      // One re-dispatch inside the turn, no second charge.
      ctx.stats.handOffTo = out.handOff;
      ctx.handedOff = true;
      ability = out.handOff;
      track(ability);
      if (ability === 'talk' && req.round === 0) ctx.variant = variantFor(req, ctx.domain);
      if (missing(ability)) return { reason: 'areaMissing', extra: { ability } };
      out = await runAbility(ctx, req, ability, short);
      if (out.handOff) return { reason: 'unclear', extra: { ability } };
    }
    return { out, ability };
  },
};

const coachTurn = (request, response, deps) => invoke(request, response, deps, TURN);

module.exports = {
  Stopped, callModel, capQueries, coachTurn, countQueries, decodeCarry, encodeCarry, firstSentence, invoke, modelRequest, numeralsFromSent, parseJson,
  plainText, readConsent, withoutPlaceWords,
};
