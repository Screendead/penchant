'use strict';

const { verifiedCaller } = require('../caller.js');
const noteReader = require('../note_reader.js');
const tagTidy = require('../tag_tidy.js');
const allowance = require('./allowance.js');
const entryReader = require('../entry_reader.js');
const { NEEDS_AREAS, ROUTER, SPECIALISTS, VARIANTS, generalTalk, logSpec, settingValue } = require('./abilities.js');
const { FOOD_TOOLS, PATTERN_CAP, blockFields, checkView, patternBlock, patternRefusal, planDayRefusal } = require('./variants.js');
const { localNow, logFromCard, validLogPart } = require('./log_part.js');
const { ABILITIES, AREAS, CAPS_FAMILY, PHONE_TOOLS, TRAIN_TRIGGERS, areasCarried, validRequest } = require('./wire.js');
const { durationBucket, logFields } = require('./log.js');
const { chartSpec } = require('./chart.js');

const MAX_TEXT = 1500;
const MAX_BLOCKS = 12;
const MAX_QUERIES = 3;
const MAX_REPLIES = 2;
const SHORT_WORDS = 25;
// Model calls inside one invocation, whatever the rounds.
const MAX_CALLS = 6;
const UNCHARGED_TRIGGERS = ['retry', 'notWhatIMeant'];
const MAX_ACTIONS = 12;
// A phone holding these is a switch build, which applies the variant's actions; any other gets today's talk.
const VARIANT_CAPS = { food: 'route.food', train: 'route.training' };
const PLAN_TRIGGERS = ['weekStart', 'intakeDone'];
// The phone asks for each further day of a meal plan with this trigger; the food variant answers it unrouted.
const PLAN_DAY = 'planDay';
const PHOTO_SEEN = '(the label photo, seen in an earlier round)';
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

// For ask: a sentence that points at a place on the screen (the phone lays blocks out, not the model) is dropped.
const PLACE = /\b(above|below|beneath|underneath)\b/i;
function withoutPlaceWords(text) {
  const sentences = text.match(/[^.?!]+(?:[.?!]+|$)/g) || [];
  return sentences.filter((s) => !PLACE.test(s)).join('').trim();
}

// A photo goes to the model once; later rounds carry words in its place, so the carry stays inside its cap.
const withoutPhotos = (messages) => messages.map((m) => ({
  ...m,
  content: Array.isArray(m.content) ? m.content.map((b) => (b && b.type === 'image' ? { type: 'text', text: PHOTO_SEEN } : b)) : m.content,
}));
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

function decodeCarry(s) {
  try {
    const c = JSON.parse(Buffer.from(s, 'base64').toString('utf8'));
    if (c == null || typeof c !== 'object' || !Array.isArray(c.m) || c.m.length === 0) return null;
    if (!c.m.every((m) => m && (m.role === 'user' || m.role === 'assistant') && Array.isArray(m.content))) return null;
    const v = ['food', 'train', 'breach', 'plan'].includes(c.v) ? c.v : 'general';
    return { a: c.a, s: c.s === true, n: Number.isInteger(c.n) ? c.n : 0, m: c.m, v };
  } catch {
    return null;
  }
}

function modelRequest(spec, messages) {
  const system = spec.system.map((text) => ({ type: 'text', text }));
  system[system.length - 1] = { ...system[system.length - 1], cache_control: { type: 'ephemeral' } };
  const output_config = { effort: spec.effort };
  if (spec.schema) output_config.format = { type: 'json_schema', schema: spec.schema };
  const req = { model: spec.model, max_tokens: spec.maxTokens, thinking: { type: 'adaptive' }, output_config, system, messages };
  if (spec.tools) req.tools = spec.tools;
  return req;
}

function firstMessage(req) {
  const card = { ...req.card };
  const { labelPhoto, ...parts } = req.parts;
  const body = { trigger: req.trigger, text: req.text, card, parts };
  const content = [{ type: 'text', text: JSON.stringify(body) }];
  if (labelPhoto !== undefined) content.push({ type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data: labelPhoto } });
  return [{ role: 'user', content }];
}

// talk's spec for this turn's variant: general is today's talk, with M6's tools when caps and parts call for them.
function specFor(ability, variant, caps, parts) {
  if (ability === 'talk' && variant in VARIANTS) return VARIANTS[variant];
  if (ability === 'talk' && caps != null) return generalTalk(caps, parts);
  return SPECIALISTS[ability];
}

// The parts sent with round 0, which later rounds carry in the first message: the phone sends them once.
function partsSent(messages) {
  try {
    const parts = JSON.parse(messages[0].content[0].text).parts;
    return parts != null && typeof parts === 'object' && !Array.isArray(parts) ? parts : {};
  } catch {
    return {};
  }
}

// The variant a talk turn gets. 'breach' and 'plan' are the train variant's no-text turns; the phone is told 'train'.
function variantFor(req, domain) {
  if (req.trigger === 'breach') return 'breach';
  if (PLAN_TRIGGERS.includes(req.trigger)) return 'plan';
  if (domain === 'food' && req.caps.includes(VARIANT_CAPS.food)) return 'food';
  if (domain === 'train' && req.caps.includes(VARIANT_CAPS.train)) return 'train';
  return 'general';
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
  if ((ability === 'notes' && !req.parts.note) || (ability === 'tags' && !req.parts.labels)) ability = 'talk';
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
    const words = entryReader.messageRequest(logInput).messages[0].content;
    const read = logInput.read == null ? '' : `\nAlready read (habit by number):\n${JSON.stringify(logInput.read)}`;
    input = [{ role: 'user', content: words + read }];
  } else if (ability === 'tags') {
    if (tagTidy.validLabels({ labels: req.parts.labels }) == null) return { reason: 'invalid' };
    input = [{ role: 'user', content: JSON.stringify(req.parts.labels) }];
  } else if (ability === 'names') {
    input = [{ role: 'user', content: JSON.stringify(req.parts.habit) }];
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
  } else {
    // The review card is built on the phone from these actions.
    const { entries, dropped } = entryReader.checkEntries(out.entries, logInput);
    ctx.stats.dropped += dropped;
    const meals = ctx.mealsOn ? checkMeals(out.meals, logInput, req, ctx.stats) : [];
    if (entries.length === 0 && meals.length === 0) return { reason: 'unclear' };
    for (const e of entries) actions.push({ tool: 'entry.log', input: e });
    for (const m of meals) actions.push({ tool: 'meal.log', input: m });
    text = 'Is this right?';
  }
  return { reason: 'ok', reply: { v: 1, text, blocks, actions } };
}

const MEAL_RULE = [
  'Also give meals: each meal or snack they say they ate, one per time they name, with day from the dates listed,',
  'time HH:mm or null when they name none, text their words for that meal (at most 300 characters), and items: each',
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

const MEAL_TOOL = FOOD_TOOLS.find((t) => t.id === 'meal.log');
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;

// meal.log proposals from the log specialist: a day it was sent, the first meal of each time, each passing meal.log's check.
function checkMeals(raw, logInput, req, stats) {
  const days = new Set(logInput.dates.map((d) => d.date));
  const view = checkView(req);
  const seen = new Set();
  const out = [];
  for (const m of Array.isArray(raw) ? raw : []) {
    const time = m?.time == null ? null : m.time;
    const ok = m != null && typeof m === 'object' && days.has(m.day) && (time === null || (typeof time === 'string' && TIME.test(time))) &&
      typeof m.text === 'string' && m.text.trim() !== '' && m.text.length <= 300 && Array.isArray(m.items) &&
      m.items.length >= 1 && m.items.length <= 12 && !seen.has(`${m.day} ${time}`);
    const input = ok ? { day: m.day, ...(time ? { time } : {}), text: m.text, items: m.items } : null;
    if (input == null || MEAL_TOOL == null || MEAL_TOOL.check(input, view) != null || out.length >= MAX_ACTIONS) {
      stats.dropped++;
      continue;
    }
    seen.add(`${m.day} ${time}`);
    out.push(input);
  }
  return out;
}

// Tool-using specialists (talk, ask): rounds through the phone, carried in `carry`.
async function runTools(ctx, req, ability, short) {
  let variant = ability === 'talk' ? ctx.variant : 'general';
  let messages;
  let shortened = false;
  let calls = 0;
  if (req.round === 0 || ctx.handedOff) {
    messages = firstMessage(req);
  } else {
    const carry = decodeCarry(req.carry);
    if (carry == null || carry.a !== ability) return { reason: 'invalid' };
    if (ability === 'talk') {
      variant = carry.v;
      ctx.variant = variant;
    }
    short = carry.s;
    messages = carry.m;
    const last = messages[messages.length - 1];
    const pending = last.role === 'assistant' ? last.content.filter((b) => b && b.type === 'tool_use') : [];
    if (pending.length === 0) return { reason: 'invalid' };
    const results = new Map(req.toolResults.map((t) => [t.id, t]));
    countQueries(ctx.stats, req.toolResults);
    messages.push({
      role: 'user',
      content: pending.map((call) => {
        const r = results.get(call.id);
        if (r == null) return { type: 'tool_result', tool_use_id: call.id, is_error: true, content: 'not_run' };
        if (r.refused) return { type: 'tool_result', tool_use_id: call.id, is_error: true, content: `refused: ${r.refused}` };
        return { type: 'tool_result', tool_use_id: call.id, content: JSON.stringify(r.output) };
      }),
    });
  }
  const sent = partsSent(messages);
  const spec = specFor(ability, variant, req.caps, sent);
  const blocks = [];
  const actions = [];
  const byName = new Map((spec.actionTools || []).map((t) => [t.name, t]));
  const view = byName.size > 0 ? checkView(req) : null;
  let nudged = false;
  ctx.status(ability === 'ask' ? 'counting' : 'writing');
  const today = localNow(req.card.now, req.card.timeZone).day;
  for (;;) {
    if (++calls > MAX_CALLS) {
      // A planning turn that runs out keeps the day it proposed; the phone asks for the rest.
      if (variant === 'food' && actions.length > 0) return { reason: 'ok', reply: { v: 1, text: 'Change this?', blocks, actions } };
      return { reason: 'other' };
    }
    const message = await callModel(ctx, spec, messages, { stream: spec.streams && !shortened });
    if (!message || message.stop_reason === 'refusal') return { reason: 'refusal' };
    if (message.stop_reason === 'max_tokens') return { reason: 'other' };
    const content = Array.isArray(message.content) ? message.content : [];
    messages.push({ role: 'assistant', content });
    if (message.stop_reason === 'pause_turn') continue;
    const toolCalls = content.filter((b) => b && b.type === 'tool_use');
    if (message.stop_reason === 'tool_use' && toolCalls.length > 0) {
      const handOff = toolCalls.find((c) => c.name === 'hand_off');
      if (handOff && !ctx.handedOff && handOff.input?.ability in SPECIALISTS && handOff.input.ability !== ability) {
        return { handOff: handOff.input.ability };
      }
      const phone = toolCalls.filter((c) => PHONE_TOOLS.includes(c.name));
      if (phone.length > 0 && req.round < spec.rounds && phone.length === toolCalls.length) {
        ctx.stats.phoneTools += phone.length;
        return {
          need: {
            type: 'need',
            ability,
            tools: phone.map((c) => ({ id: c.id, tool: c.name, input: c.name === 'run_queries' ? capQueries(c.input) : c.input })),
            carry: encodeCarry({ a: ability, s: short, n: req.round + 1, m: messages, v: variant }),
          },
        };
      }
      const results = toolCalls.map((c) => {
        ctx.stats.serverTools++;
        const res = (content, error = false) => ({ type: 'tool_result', tool_use_id: c.id, content, ...(error ? { is_error: true } : {}) });
        if (PHONE_TOOLS.includes(c.name)) return res(req.round >= spec.rounds ? 'no_more_reads: answer with what you have' : 'ask_alone: call it on its own', true);
        if (c.name === 'hand_off') return res('stay: answer it yourself', true);
        const refuse = (why) => {
          ctx.stats.refused++;
          return res(why, true);
        };
        if (c.name === 'change_setting') {
          const value = settingValue(c.input?.key, c.input?.value);
          if (!req.caps.includes('block.confirm')) return refuse('needs_update: this app cannot confirm a change');
          if (value === undefined) return refuse('invalid: not a value that setting takes');
          actions.push({ tool: 'setting.set', input: { key: c.input.key, value } });
          return res('proposed: the person confirms it on a card');
        }
        if (c.name === 'reminders_all_off') {
          if (!req.caps.includes('block.confirm')) return refuse('needs_update: this app cannot confirm a change');
          if (!actions.some((a) => a.tool === 'reminders.allOff')) actions.push({ tool: 'reminders.allOff', input: {} });
          return res('proposed: the person confirms it on a card');
        }
        const act = byName.get(c.name);
        if (act) {
          if (!req.caps.includes('block.confirm')) return refuse('needs_update: this app cannot confirm a change');
          if (actions.length >= MAX_ACTIONS) return refuse('too_many');
          if (act.cap && !req.caps.includes(act.cap)) return refuse('needs_update: this app cannot make that change');
          if (act.id === 'session.decide' && actions.some((a) => a.tool === 'session.decide')) return refuse('one_decide');
          const why = act.check(c.input, view) ?? (act.cap === PATTERN_CAP ? patternRefusal(act.id, c.input, sent, today) : null);
          if (why != null) return refuse(`refused: ${why}`);
          if (act.id === 'mealPlan.editMeal') {
            const dayWhy = planDayRefusal(c.input.day, today);
            if (dayWhy != null) return refuse(`refused: ${dayWhy}`);
            const planned = actions.find((a) => a.tool === 'mealPlan.editMeal')?.input.day;
            if (planned != null && planned !== c.input.day) return refuse(`one_day: this turn plans ${planned}; the phone asks for the next day`);
            actions.push({ tool: act.id, input: c.input });
            return res('proposed: the person sees this day; plan another slot of it or end your turn in one short sentence');
          }
          actions.push({ tool: act.id, input: c.input });
          return res(act.id === 'session.decide' ? 'decided' : 'proposed: the person confirms it on a card');
        }
        if (c.name === 'escalate') {
          if (!actions.some((a) => a.tool === 'escalate')) actions.push({ tool: 'escalate', input: {} });
          return res('escalated: end your turn in one short sentence');
        }
        if (blocks.length >= MAX_BLOCKS) return res('too_many_blocks', true);
        const id = `b${blocks.length + 1}`;
        if (c.name === 'show_link') {
          if (!req.caps.includes('block.link')) return refuse('needs_update: this app cannot show links');
          const target = linkTarget(c.input, req);
          if (target == null) return refuse('needs_update: this app cannot open that place');
          const label = plainText(c.input.label || '').slice(0, 60) || 'Open';
          blocks.push({ type: 'link', id, alt: label, label, style: c.input.style === 'button' ? 'button' : 'chip', target });
          return res('shown');
        }
        if (c.name === 'show_block' && (variant === 'food' || variant === 'train' || variant === 'plan')) {
          const { fields, why } = blockFields(variant === 'food' ? 'food' : 'train', c.input, today);
          if (why) return refuse(why);
          if (!req.caps.includes(`block.${c.input.kind}`)) return refuse('needs_update: this app cannot show that');
          const alt = plainText(c.input.alt || '').slice(0, 200);
          if (alt === '') return refuse('invalid: give alt');
          blocks.push({ type: c.input.kind, id, alt, ...fields });
          return res('shown');
        }
        if (c.name === 'show_block' && variant === 'general' && spec.patternKinds) {
          const { fields, alt, why } = patternBlock(spec.patternKinds, c.input, sent);
          if (why) return refuse(why);
          blocks.push({ type: c.input.kind, id, alt, ...fields });
          return res('shown');
        }
        if (c.name === 'show_replies') {
          if (!req.caps.includes('block.replies')) return refuse('needs_update: this app cannot show replies');
          const options = (Array.isArray(c.input?.options) ? c.input.options : [])
            .map((o) => ({ label: plainText(o?.label || '').slice(0, 40), send: plainText(o?.send || '').slice(0, 200) }))
            .filter((o) => o.label !== '' && o.send !== '')
            .slice(0, MAX_REPLIES);
          if (options.length === 0) return refuse('invalid: no options');
          blocks.push({ type: 'replies', id, alt: options.map((o) => o.label).join(' / '), options });
          return res('shown');
        }
        if (c.name === 'show_result') {
          const kind = ['table', 'stat', 'chart'].includes(c.input?.as) ? c.input.as : 'table';
          if (!req.caps.includes(`block.${kind}`)) return refuse('needs_update: this app cannot show that');
          const alt = plainText(c.input?.alt || '').slice(0, 200);
          if (kind === 'chart' && c.input?.spec !== undefined) {
            const spec = chartSpec(c.input.spec, req.card);
            if (spec == null) return refuse('invalid: not a chart spec this app draws');
            blocks.push({ type: kind, id, alt, spec });
            return res('shown');
          }
          if (typeof c.input?.query !== 'string') return refuse('invalid: name a query');
          const block = { type: kind, id, alt, query: c.input.query };
          if (kind === 'table') {
            block.maxRows = 20;
            const columns = Array.isArray(c.input.columns) ? c.input.columns : [];
            if (columns.length > 0 && columns.length <= 20 && columns.every((n) => typeof n === 'string' && n.length <= 40)) {
              block.columns = columns.map((n) => plainText(n));
            }
          }
          if (kind === 'stat') block.label = plainText(c.input.label || '').slice(0, 60);
          blocks.push(block);
          return res('shown');
        }
        ctx.stats.refused++;
        return res('unknown_tool', true);
      });
      messages.push({ role: 'user', content: results });
      continue;
    }
    let text = plainText(textOf(content));
    if (variant === 'breach') {
      const decide = actions.find((a) => a.tool === 'session.decide');
      if (decide == null) return { reason: 'other' };
      return { reason: 'ok', reply: { v: 1, text: text || plainText(decide.input.why || '').slice(0, 200) || 'Decided.', blocks, actions } };
    }
    if (variant === 'plan' && !actions.some((a) => a.tool === 'plan.setWeek')) {
      if (nudged) return { reason: 'other' };
      nudged = true;
      messages.push({ role: 'user', content: [{ type: 'text', text: 'End with set_week.' }] });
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
      const placed = withoutPlaceWords(text);
      if (!numeralsFromSent(text, sent) || (placed === '' && text !== '')) text = blocks.length > 0 ? 'Here it is.' : 'I can\'t answer that from your journal.';
      else text = placed;
      for (const b of blocks) {
        const alt = withoutPlaceWords(b.alt);
        b.alt = !numeralsFromSent(b.alt, sent) || (alt === '' && b.alt !== '') ? 'Your results.' : alt;
      }
    }
    if (text === '') text = blocks.length > 0 ? blocks[0].alt || 'Here it is.' : '';
    if (text === '' && actions.length > 0) text = actions.some((a) => a.tool === 'escalate') ? 'That needs a longer look.' : 'Change this?';
    if (text === '') return { reason: 'other' };
    return { reason: 'ok', reply: { v: 1, text, blocks, actions } };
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
  return specFor(ability, ctx.variant).tools ? runTools(ctx, req, ability, short) : runStructured(ctx, req, ability);
}

// The consent record on accountState/{uid}, or null.
async function readConsent(db, uid) {
  const snap = await db.collection('accountState').doc(uid).get();
  const c = snap.exists ? snap.get('consent') : null;
  if (c == null || typeof c !== 'object' || c.version !== 1 || !Array.isArray(c.areas)) return null;
  return c.areas.filter((a) => AREAS.includes(a));
}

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
  const chunks = response && request.acceptsStreaming ? (c) => response.sendChunk(c) : null;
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
    else if (TRAIN_TRIGGERS.includes(req.trigger)) ctx.variant = variantFor(req, 'train');
    else if (req.trigger === PLAN_DAY) ctx.variant = variantFor(req, 'food');
    ctx.mealsOn = req.caps.includes('block.review') && req.caps.includes(VARIANT_CAPS.food) && ticked.includes('food');
  },
  areas: (ctx, ability) => (ability === 'talk' && VARIANTS[ctx.variant]?.area ? [VARIANTS[ctx.variant].area] : []),
  // A breach turn answers within its limit, or the phone answers the breach alone.
  limitMs: (ctx, ability) => (ability === 'talk' ? VARIANTS[ctx.variant]?.limitMs : undefined),
  async answer(ctx, req, { missing, admits, track }) {
    let ability = req.ability;
    let short = false;
    if (ability == null) {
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
