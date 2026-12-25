'use strict';

const { verifiedCaller } = require('../caller.js');
const noteReader = require('../note_reader.js');
const tagTidy = require('../tag_tidy.js');
const allowance = require('./allowance.js');
const entryReader = require('../entry_reader.js');
const { ACTS_CAP, DESKS, DESK_NAMES, MORE_TABLES, NEEDS_AREAS, PRICES, ROUTER, SPECIALISTS, VARIANTS, settingValue, variantOf } = require('./abilities.js');
const { logRows, logSpec } = require('./log_rows.js');
const { blockFields } = require('./blocks.js');
const { addDays, checkView, readInput, refusal } = require('./desks.js');
const { OPENINGS, SEARCH_TOOL, openGuides, opensSearch } = require('./guides.js');
const { localNow, logFromCard, validLogPart } = require('./log_part.js');
const {
  ABILITIES, CAPS_FAMILY, MAX_SEEN_PHOTOS, MOVES_CAP, NEW_PHOTOS, PART_AREAS, PHONE_TOOLS, PHOTOS, PHOTOS_CAP, PHOTO_ID, TRAIN_TRIGGERS, areasCarried, validRequest,
  withoutImages,
} = require('./wire.js');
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
// What a variant's turn has to end with: the call, and how it is asked for once.
const ENDS_WITH = { plan: ['plan.setWeek', 'End with set_week.'], review: ['coach.weeklyVerdict', 'End with weekly_verdict.'] };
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
const YES_NO = /^(?:am|are|is|was|were|do|does|did|have|has)\b/i;
const answeredByView = (asked) => ASKS_A_FIGURE.test(asked) && !COMPARES.test(asked);

// For ask: a sentence that points at a place on the screen (the phone lays blocks out, not the model) is dropped.
const PLACE = /\b(above|below|beneath|underneath)\b/i;
// A sentence ends where a space or the text does: the point in "2.4 units" is not one.
const without = (what, text) => (text.match(/\s*\S[^]*?(?:[.?!]+(?=\s|$)|$)/g) || []).filter((s) => !what.test(s)).join('').trim();
const withoutPlaceWords = (text) => without(PLACE, text);
// Beside a change: a sentence about the card that asks for their tap says what the card does.
const CARD = /\b(a|the|this|that) card\b|\bto confirm\b/i;

// Whether a message asks something, whatever else it tells: a change answers "had a coffee", never "and should I train
// tonight?". "Can you log it?" asks for the change itself.
const CLAUSES = /(?<=[.?!;\n])\s+|[,;]?\s+(?:and|but|so|also|then)\s+(?=(?:what|how|why|which|who|when|where|should|shall|can|could|do|does|did|is|am|are|will|would)\b)/i;
const QUESTION = /\?\s*$|^i(?:'m trying| want| need|'d like) to (?!log|add|delete|remove|change|move|set|see)|^(?:what(?! an? )|how|why|which|who|should|shall|can i|could i|do i|does|did i|is|am i|are)\b/i;
const REQUEST = /^(?:please\s+)?(?:can|could|will|would) you (?!tell|explain|say|show|suggest|recommend|help|remind me what)/i;
// "Logged the cider.", "I've also set Booze to 13.5%": the app shows it, often on a card still to be tapped, and it answers
// nothing. Beside an answer such a sentence goes; "Set your hands on a bench." and "Saved foods are under Food." are answers.
const DONE = new RegExp('^\\s*(?:' + [
  '(?:(?:and|also)\\s+)?(?:i(?:[\'\u2019]ve| have)?|both(?: are)?)\\s+(?:(?:also|now|just|both)\\s+)*(?:logged|noted|saved|added(?! (?:\\w+ )?up\\b)|recorded|set|changed|updated|deleted|removed)\\b',
  '(?:logged|noted|saved|added|recorded|updated|deleted|removed)(?=\\s+(?:the|your|both|it|that|those|them|as|an?|one|two|three|\\d+)\\b|\\s*[.,!:]|\\s*$)',
  '(?:done|got it)(?=\\s*[.,!:]|\\s*$)',
].join('|') + ')', 'i');
const WHERE = /\b(where|how (?:do|can|would) i|open|show me|take me|go to|find)\b/i;
const asksSomething = (text) => (text ?? '').split(CLAUSES).some((c) => QUESTION.test(c.trim()) && !REQUEST.test(c.trim()));

const image = (data) => ({ type: 'image', source: { type: 'base64', media_type: 'image/jpeg', data } });
// A photo of an album stands after the line that names it.
const photoLine = ({ id, day }) => `${id}, ${weekday(day, 'long')} ${day}:`;
const photoIds = (content) => (Array.isArray(content) ? content : [])
  .flatMap((b) => (b?.type === 'text' ? /^(f\d{1,6}), \w+ [\d-]+:$/.exec(b.text)?.[1] ?? [] : []));
const shown = (photos) => photos.flatMap((p) => [{ type: 'text', text: photoLine(p) }, image(p.data)]);

// The carry holds words where each photo stood, a tool result's photos among them.
const inWords = (content) => (Array.isArray(content) ? content.map((b) => {
  if (b?.type === 'image') return { type: 'text', text: PHOTO_SEEN };
  return b?.type === 'tool_result' ? { ...b, content: inWords(b.content) } : b;
}) : content);
const withoutPhotos = (messages) => messages.map((m) => ({ ...m, content: inWords(m.content) }));

// The message's own photos, which a later round brings again, back where they stood: the coach goes on seeing them, and
// what was cached of the turn still matches.
function photosBack(messages, req) {
  const data = new Map(NEW_PHOTOS.flatMap((p) => req.parts[p] ?? []).map((p) => [p.id, p.data]));
  if (data.size === 0) return messages;
  const [{ content, ...first }, ...rest] = messages;
  return [{
    ...first,
    content: content.map((b, i) => {
      const id = b.text === PHOTO_SEEN ? photoIds(content.slice(i - 1, i))[0] : undefined;
      return data.has(id) ? image(data.get(id)) : b;
    }),
  }, ...rest];
}

// see_photos' answer as the model reads it: each photo, then what is gone.
function seenResult({ photos, gone }) {
  const instead = photos.length === 0 ? '. Say so, and look at the nearest one that is left if it can answer them.' : '';
  const lost = gone.length > 0 ? [{ type: 'text', text: `No longer kept, they deleted it: ${gone.join(', ')}${instead}` }] : [];
  return [...shown(photos), ...lost, ...(photos.length + lost.length === 0 ? [{ type: 'text', text: 'None could be opened.' }] : [])];
}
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

// A photo's id is for tools: "f3 says 12 g" is the photo's figure all the same.
function withoutPhotoIds(text, parts) {
  const ids = new Set(['album', 'seenPhotos', ...NEW_PHOTOS].flatMap((p) => (Array.isArray(parts[p]) ? parts[p] : [])).map((p) => p.id));
  if (ids.size === 0) return text;
  return text.replace(/\s*\(f\d{1,6}\)/g, (s) => (ids.has(s.trim().slice(1, -1)) ? '' : s))
    .replace(/\bf\d{1,6}\b/g, (id, at, all) => (!ids.has(id) ? id : /(^|[.?!]\s+)$/.test(all.slice(0, at)) ? 'That photo' : 'that photo'));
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

const weekday = (day, style) => new Date(`${day}T00:00:00Z`).toLocaleDateString('en-GB', { weekday: style, timeZone: 'UTC' });

// Each row that is about a day says which weekday it was: told only the date, a model calls a Tuesday's session Monday's.
function dated(value) {
  if (Array.isArray(value)) return value.map(dated);
  if (value == null || typeof value !== 'object') return value;
  const out = Object.fromEntries(Object.entries(value).map(([k, v]) => [k, dated(v)]));
  const day = [value.day, value.date, value.ref].find((d) => typeof d === 'string' && /^\d{4}-\d{2}-\d{2}(\/|$)/.test(d));
  return day == null || 'weekday' in out ? out : { weekday: weekday(day.slice(0, 10), 'short'), ...out };
}

// What a habit came to, by the name of the day. The phone sends a row of numbers, oldest first; counting along it, a model
// put yesterday's wine on the 8th, on Tuesday and two days ago, and took today's figure for a finished day.
function daysNamed(value, today) {
  if (!Array.isArray(value?.habits) || !/^\d{4}-\d{2}-\d{2}$/.test(value.from)) return value;
  const named = (day) => (day === today ? 'today so far'
    : `${weekday(day, 'short')} ${Number(day.slice(8))} ${MONTHS[Number(day.slice(5, 7)) - 1]}${day === addDays(today, -1) ? ', yesterday' : ''}`);
  return { ...value, habits: value.habits.map((h) => {
    if (!Array.isArray(h.totals)) return h;
    const days = h.totals.map((n, i) => [addDays(value.from, i), n]);
    const had = days.filter(([day, n]) => n > 0 || day === today).map(([day, n]) => [named(day), n]);
    return { ...h, totals: Object.fromEntries(had.length < days.length ? [...had, ['every other day', 0]] : had) };
  }) };
}
const MONTHS = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

function firstMessage(req) {
  // `log` is the logging step's own copy of the words, with what the phone made of them.
  const { log: _, ...parts } = withoutImages(req.parts);
  const added = NEW_PHOTOS.flatMap((p) => req.parts[p] ?? []);
  const content = [...PHOTOS.filter((p) => req.parts[p] !== undefined).map((p) => image(req.parts[p])), ...shown(added)];
  // Weekdays are where a model slips, so the days either side are spelt out.
  const { day, time } = localNow(req.card.now, req.card.timeZone);
  const named = (d) => `${weekday(d, 'long')} ${d}`;
  const span = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => named(addDays(day, from + i))).join(', ');
  const now = { today: `${named(day)}, ${time}`, coming: span(1, 13), past: span(-7, -1) };
  content.push({ type: 'text', text: JSON.stringify({ now, trigger: req.trigger, text: req.text, card: req.card, parts: dated(parts.habits ? { ...parts, habits: daysNamed(parts.habits, day) } : parts) }) });
  if (Object.hasOwn(OPENINGS, req.trigger)) content.push({ type: 'text', text: OPENINGS[req.trigger] });
  if (added.length > 0) content.push({ type: 'text', text: openGuides(['photos'], true) });
  return [{ role: 'user', content }];
}

function specFor(ability, variant, caps) {
  if (ability === 'talk' && caps.includes(ACTS_CAP)) return variantOf(variant, caps);
  if (ability === 'ask' && caps.includes('tables2')) return caps.includes('tables3') ? ASK_WITH_PRICES : ASK_WITH_TABLES;
  return SPECIALISTS[ability];
}
const ASK_WITH_TABLES = { ...SPECIALISTS.ask, system: [...SPECIALISTS.ask.system, MORE_TABLES] };
const ASK_WITH_PRICES = { ...SPECIALISTS.ask, system: [...SPECIALISTS.ask.system, `${MORE_TABLES}\n${PRICES}`] };

// The pages this turn's searches returned: only one of them can be suggested.
const pagesFound = (messages) => new Set(messages.flatMap((m) => (Array.isArray(m.content) ? m.content : []))
  .filter((b) => b?.type === 'web_search_tool_result' && Array.isArray(b.content)).flatMap((b) => b.content.map((r) => r?.url)));

// The desk's tools, with the web once a guide that searches is open.
function toolsNow(spec, messages) {
  const open = messages.some((m) => Array.isArray(m.content) &&
    m.content.some((b) => b?.type === 'tool_use' && b.name === 'open_guide' && opensSearch(b.input?.names)));
  return open ? { ...spec, tools: [...spec.tools, SEARCH_TOOL] } : spec;
}

// The queries the phone ran in this turn, by id, with how many columns each has: only their rows can be shown.
function queriesRan(messages) {
  const ran = new Map();
  for (const b of messages.flatMap((m) => m.content)) {
    if (b.type !== 'tool_result' || b.is_error || typeof b.content !== 'string' || !b.content.startsWith('{"results"')) continue;
    try {
      for (const r of JSON.parse(b.content).results) if (r?.id && !r.refused) ran.set(r.id, r.columns?.length);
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
    parts = JSON.parse(messages[0].content.find((b) => b.type === 'text' && b.text.startsWith('{')).text).parts ?? {};
  } catch {
    parts = {};
  }
  const asked = new Map();
  for (const m of messages) {
    for (const b of m.content) {
      if (b.type === 'tool_use' && b.name === 'look_up') asked.set(b.id, b.input?.part);
      if (b.type === 'tool_result') parts.seenPhotos = [...(parts.seenPhotos ?? []), ...photoIds(b.content).map((id) => ({ id }))];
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

// The variant a talk turn gets. 'breach', 'plan' and 'review' are the train variant's no-text turns; the phone is told 'train'.
function variantFor(req, domain) {
  if (req.trigger === 'breach') return 'breach';
  if (PLAN_TRIGGERS.includes(req.trigger)) return 'plan';
  if (req.trigger === 'weekReview') return 'review';
  if (Object.hasOwn(OPENINGS, req.trigger)) return 'train';
  if (req.trigger === PLAN_DAY) return 'food';
  return domain === 'food' || domain === 'train' ? domain : 'general';
}

const wireVariant = (v) => (v === 'breach' || v === 'plan' || v === 'review' ? 'train' : v);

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
    spec = logSpec(logInput, ctx);
    // Never what the phone made of the words (`read`): its card shows this answer's rows alone, so every one is given here.
    input = [{ role: 'user', content: entryReader.messageRequest(logInput).messages[0].content }];
  } else if (ability === 'tags') {
    if (tagTidy.validLabels({ labels: req.parts.labels }) == null) return { reason: 'invalid' };
    input = [{ role: 'user', content: JSON.stringify(req.parts.labels) }];
  } else if (ability === 'names') {
    input = [{ role: 'user', content: JSON.stringify(req.parts.habit) }];
  } else if (ability === 'label') {
    input = [{ role: 'user', content: [image(req.parts.labelPhoto), { type: 'text', text: 'The label.' }] }];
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
    const { rows, dropped, rest } = logRows(out, logInput, { ...ctx, view: checkView(req.parts, req.card, []) });
    ctx.stats.dropped += dropped;
    // What no row can hold, or words that record nothing ("my coffee is 95 mg a cup"), go to a desk, which does it all in one
    // go. What the phone read whole stays here: it logs that itself when this finds nothing.
    if (rows.length === 0 || rest != null) {
      const moves = ctx.stats.routed || (logInput.read != null && req.caps.includes(MOVES_CAP));
      if (moves && !ctx.handedOff) {
        ctx.domain = rest ?? ctx.domain;
        return { handOff: 'talk' };
      }
      if (rows.length === 0) return { reason: 'unclear' };
    }
    actions.push(...rows);
    text = 'Is this right?';
  }
  return { reason: 'ok', reply: { v: 1, text, blocks, actions } };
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
      const text = openGuides(input.names, caps.includes(PHOTOS_CAP));
      return text == null ? no('no such guide') : { content: text, reads: true };
    }
    case 'more_tools': {
      const own = new Set(spec.tools.filter((t) => !t.defer_loading).map((t) => t.name));
      const held = new Set(spec.tools.map((t) => t.name));
      const more = (DESKS[DESK_NAMES[input.desk]] ?? []).filter((t) => held.has(t.name) && !own.has(t.name));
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
  if (kind === 'stat' && ran.get(input.query) > 1) return no('invalid: a stat shows one cell, so its query returns that one column');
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
  'coach.weeklyVerdict': ['week'], 'coach.commend': [], 'coach.forget': ['noteId'], 'commitment.drop': ['commitmentId'],
  'purchase.mark': ['purchaseId'], 'reminder.coachCheckIn': ['at'], 'owed.writeOff': ['owed'], 'workout.credit': ['workoutId'],
  'coach.suggestPurchase': ['item'],
  'photo.note': ['photo'], 'photo.delete': ['photo'], 'entry.delete': ['entryId'], 'meal.fix': ['mealId'], 'meal.delete': ['mealId'], 'day.note': ['day'], 'food.save': ['name'], 'food.edit': ['food'],
};

// What a photo shows is written on the photo's own page: no change to tell them of.
const changesOf = (actions) => actions.filter((a) => a.tool !== 'photo.note');

// These say only what changes, so a second one to the same thing adds to the first.
const EDITS = new Set(['training.setProfile', 'training.setLoads', 'habit.edit', 'entry.edit', 'meal.fix', 'food.edit']);

function propose(turn, call, no) {
  const { req, spec, actions, today } = turn;
  const act = (spec.actionTools ?? []).find((t) => t.name === call.name);
  if (act == null) return no('unknown_tool');
  if (!req.caps.includes('block.confirm')) return no('needs_update: this app cannot confirm a change');
  if (act.id !== 'photo.note' && changesOf(actions).length >= MAX_ACTIONS) return no('too_many: twelve changes a turn at most');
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
  const first = again >= 0 ? actions.splice(again, 1)[0].input : null;
  // A drink's entry carries its food with it, so a change to the food alone, made before, gives way.
  if (act.id === 'entry.edit' || act.id === 'entry.delete') {
    const food = view.twins.filter((t) => t.entryId === input.entryId).map((t) => t.mealId);
    for (let i = actions.length - 1; i >= 0; i--) {
      if (/^meal\.(fix|delete)$/.test(actions[i].tool) && food.includes(actions[i].input.mealId)) actions.splice(i, 1);
    }
  }
  actions.push({ tool: act.id, input: EDITS.has(act.id) ? { ...first, ...input } : input });
  return { content: act.id === 'photo.note' ? 'noted' : proposed };
}

// What a desk can't advise without. The phone sends it when the words make the desk plain; when the router found the desk
// instead, none of it came, and it is read from the phone before a word is written.
const DESK_PARTS = {
  train: ['plan', 'logs', 'outsideTraining', 'intake'],
  food: ['meals', 'foods', 'aim', 'kitchen', 'household', 'shopping', 'intake'],
};
function unread(req, variant) {
  // A message that came here from the logging step brought nothing else, and a habit is changed by its id.
  const own = DESK_PARTS[variant] ?? (req.parts.log === undefined ? null : ['habits']);
  if (own == null || req.trigger !== 'message' || own.some((p) => p in req.parts)) return [];
  if (variant === 'train' && req.parts.trainingNow?.setUp === false) return [];
  return own.filter((p) => !(p in req.parts) && req.card.areas.includes(PART_AREAS[p]));
}

// Tool-using specialists (talk, ask): rounds through the phone, carried in `carry`.
async function runTools(ctx, req, ability, short) {
  const today = localNow(req.card.now, req.card.timeZone).day;
  let messages;
  let shortened = false;
  let nudged = false;
  let explained = false;
  const asked = ability === 'talk' && req.trigger === 'message' && asksSomething(req.text);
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
    messages = photosBack(carry.m, req);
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
        if (r.tool === 'see_photos') {
          ctx.stats.photosSeen = r.output.photos.length;
          return { type: 'tool_result', tool_use_id: call.id, content: seenResult(r.output) };
        }
        return { type: 'tool_result', tool_use_id: call.id, content: JSON.stringify(dated(daysNamed(r.output, today))) };
      }),
    });
  }
  const news = NEW_PHOTOS.flatMap((p) => req.parts[p] ?? []).map((p) => p.id);
  if (req.round === 0 && news.length > 0) ctx.stats.photos = news.length;
  const variant = ability === 'talk' ? ctx.variant : 'general';
  const spec = specFor(ability, variant, req.caps);
  const parts = partsSent(messages);
  const turn = {
    ctx, req, spec, blocks, actions, parts, ran: queriesRan(messages), today,
    view: () => ({ ...checkView(parts, req.card, actions), pages: pagesFound(messages) }),
  };
  const opens = Object.hasOwn(OPENINGS, req.trigger);
  const [must, ask] = ENDS_WITH[variant] ?? [];
  const missing = () => must != null && !actions.some((a) => a.tool === must);
  ctx.status(ability === 'ask' ? 'counting' : 'writing');
  const finish = (text) => ({ reason: 'ok', reply: { v: 1, text, blocks, actions } });
  // A photo looked at and noted has still to be answered, replies to tap answer nothing by themselves, and a page to open
  // answers only where something is.
  const said = () => blocks.some((b) => b.type !== 'replies' && (b.type !== 'link' || WHERE.test(req.text ?? '')));
  const onlyNoted = () => actions.length + blocks.length > 0 && changesOf(actions).length === 0 && !said();
  const planned = () => actions.some((a) => /^(plan|session|training)\./.test(a.tool) && !ON_LOG.has(a.tool));
  const first = ability === 'talk' && req.round === 0 ? unread(req, variant) : [];
  if (first.length > 0) {
    const reads = first.map((part) => ({ type: 'tool_use', id: `read_${part}`, name: 'look_up', input: { part } }));
    ctx.stats.phoneTools += reads.length;
    messages.push({ role: 'assistant', content: reads });
    return {
      need: {
        type: 'need', ability, tools: reads.map((c) => ({ id: c.id, tool: c.name, input: c.input })),
        carry: encodeCarry({ a: ability, s: short, m: messages, v: variant, b: blocks, p: actions, r: [] }),
      },
    };
  }
  for (;;) {
    if (++calls > MAX_CALLS) return changesOf(actions).length > 0 ? finish('') : { reason: 'other' };
    const message = await callModel(ctx, toolsNow(spec, messages), messages, { stream: spec.streams && !shortened });
    if (!message || message.stop_reason === 'refusal') return { reason: 'refusal' };
    if (message.stop_reason === 'max_tokens') return changesOf(actions).length > 0 ? finish('') : { reason: 'other' };
    const content = Array.isArray(message.content) ? message.content : [];
    ctx.stats.searches = (ctx.stats.searches ?? 0) + content.filter((b) => b?.type === 'server_tool_use' && b.name === 'web_search').length;
    messages.push({ role: 'assistant', content });
    if (message.stop_reason === 'pause_turn') continue;
    const toolCalls = content.filter((b) => b && b.type === 'tool_use');
    let text = withoutIds(withoutPhotoIds(plainText(textOf(content)), parts), parts);
    if (message.stop_reason === 'tool_use' && toolCalls.length > 0) {
      const handOff = toolCalls.find((c) => c.name === 'hand_off');
      if (handOff && !ctx.handedOff && news.length === 0 && actions.length === 0 && handOff.input?.ability in SPECIALISTS && handOff.input.ability !== ability) {
        return { handOff: handOff.input.ability };
      }
      const looks = lookAgain(messages, toolCalls, news, req.caps.includes(PHOTOS_CAP));
      const phone = toolCalls.filter((c) => PHONE_TOOLS.includes(c.name) && !looks.has(c.id));
      const read = phone.length > 0 && req.round < spec.rounds;
      let ends = phone.length === 0;
      const results = toolCalls.filter((c) => !(read && phone.includes(c))).map((c) => {
        ctx.stats.serverTools++;
        const r = looks.get(c.id) ?? (PHONE_TOOLS.includes(c.name)
          ? { content: 'no_more_reads: answer with what you have', error: true }
          : serverTool(turn, c));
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
            tools: phone.map((c) => ({ id: c.id, tool: c.name, input: c.name === 'run_queries' ? capQueries(c.input) : c.name === 'see_photos' ? { photos: albumIds(c.input, news) } : c.input })),
            carry: encodeCarry({ a: ability, s: short, m: messages, v: variant, b: blocks, p: actions, r: results }),
          },
        };
      }
      messages.push({ role: 'user', content: results });
      // A change or a view the app shows needs no second call to say so. Training explains itself, so without words it
      // is asked for them. "Now next week." beside a call is not yet the message.
      if (asked && !planned()) text = without(DONE, text);
      const silent = variant !== 'breach' && (planned() ? words(text) < 8 : text === '' && (ability === 'ask' ? blocks.length === 0 : onlyNoted() || (asked && !said())));
      if (!ends || silent || missing() || (opens && must == null && text === '')) continue;
    }
    if (asked && actions.length > 0 && !planned()) text = without(DONE, text);
    if (variant === 'breach') {
      const decide = actions.find((a) => a.tool === 'session.decide');
      return decide == null ? { reason: 'other' } : finish(plainText(decide.input.why).slice(0, 200));
    }
    if (missing()) {
      if (nudged) return { reason: 'other' };
      nudged = true;
      messages.push({ role: 'user', content: [{ type: 'text', text: ask }] });
      continue;
    }
    // The verdict's own text is the message.
    if (variant === 'review') return finish('');
    // Given only its tools' results, a model may end there without a word.
    if (ability === 'talk' && text === '' && (planned() || opens || onlyNoted() || (asked && !said())) && !explained) {
      explained = true;
      if (content.length === 0) messages.pop();
      messages.push({ role: 'user', content: [{ type: 'text', text: blocks.length > 0 && blocks.every((b) => b.type === 'replies') ? 'Ask them, in one short line, what those replies answer.' : opens || onlyNoted() ? 'Say it to them.' : asked && !planned() ? 'Now answer what they asked.' : 'Say what you changed and why, in one or two short sentences.' }] });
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
      // A yes or no with a chart, and nothing counted or no verdict, has still to be answered.
      if (blocks.length > 0 && !(counted && sound) && !explained && YES_NO.test((req.text ?? '').trim()) && (counted || req.round < spec.rounds)) {
        explained = true;
        if (content.length === 0) messages.pop();
        messages.push({ role: 'user', content: [{ type: 'text', text: counted
          ? 'Now the verdict in one sentence, yes or no, with no figure the phone did not send.' : 'Run what settles it, then open with the verdict.' }] });
        continue;
      }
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
    // A question, the answer to one, or what could not be done, stays.
    const matters = /\?|\b(no|not|none|nothing|never|only|cannot|can't|couldn't|isn't|wasn't|didn't|don't|haven't)\b/i;
    if (ability === 'talk' && changesOf(actions).length > 0 && !opens) {
      if (CARD.test(text)) text = without(CARD, text);
      const alone = ['general', 'train'].includes(variant) && !planned();
      if (alone && blocks.length === 0 && !asked && !matters.test(text)) text = '';
    }
    if (text === '' && actions.some((a) => a.tool === 'escalate')) text = 'That needs a longer look.';
    if (text === '' && blocks.length === 0 && changesOf(actions).length === 0) return { reason: 'other' };
    return finish(text);
  }
}

// The album ids a see_photos call asks for, less the message's own photos, which the coach has before it.
const albumIds = (input, news) => [...new Set(Array.isArray(input?.photos) ? input.photos : [])]
  .filter((id) => typeof id === 'string' && PHOTO_ID.test(id) && !news.includes(id)).slice(0, MAX_SEEN_PHOTOS);

// The see_photos calls answered here rather than by the phone, by id: a turn is shown old photos once.
function lookAgain(messages, toolCalls, news, kept) {
  const shownOnce = messages.some((m) => m.role === 'user' && m.content.some((b) => b?.type === 'tool_result' && photoIds(b.content).length > 0));
  const [first, ...rest] = toolCalls.filter((t) => t.name === 'see_photos');
  const out = new Map();
  for (const c of first ? [first, ...rest] : []) {
    if (!kept) out.set(c.id, { content: 'unknown_tool', error: true });
    else if (shownOnce || c !== first) out.set(c.id, { content: 'once a turn: answer with what you have seen', error: true });
    else if (albumIds(c.input, news).length > 0) continue;
    else if ((c.input?.photos ?? []).some?.((id) => news.includes(id))) out.set(c.id, { content: 'it is in this message, above', reads: true });
    else out.set(c.id, { content: 'give 1 to 4 ids from parts.album', error: true });
  }
  return out;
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

// A stream quiet for this long says its last status again: a plan or a letter is a minute in the writing, and a phone's
// network lets go of a silent connection.
const QUIET_MS = 15000;

// Claude's own words for too many calls at once; every other failure is not Claude being busy.
const BUSY = ['rate_limit_error', 'overloaded_error'];

// The gates, the charge, the done event and its log line, shared by coachTurn and coachLong. kind: {validate(raw)
// -> req or null, setup(ctx, req, ticked), areas(ctx, ability) -> extra consent areas, limitMs(ctx, ability),
// answer(ctx, req, helpers) -> {out, ability} or {reason, extra}}. deps: {allowance, client (null if not configured), now(),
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
  state = deps.allowance.read(uid, now);
  if (request.auth.token?.firebase?.sign_in_provider === 'anonymous') return done('guest');
  if (!verifiedCaller(request.auth)) return done('unverified');
  req = kind.validate(request.data);
  if (req == null) return done('invalid');
  if (!req.caps.includes(CAPS_FAMILY)) return done('needsUpdate');
  if (ctx.client == null) return done('noKey');
  // What the person ticked, as their phone states it: the phone holds the consent and sends nothing outside it.
  const ticked = req.card.areas;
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
      state = deps.allowance.charge(uid, req.turnId, allowance.WEIGHTS[ability], now);
      stats.charged = true;
    }
    return done('ok', { ability, reply: out.reply });
  } catch (e) {
    if (ctx.timedOut) return done('timeout', { ability });
    if (e instanceof Stopped || ctx.signal?.aborted) return done('stopped', { ability });
    if (e?.name === 'APIConnectionTimeoutError' || e?.name === 'AbortError') return done('timeout', { ability });
    return done(BUSY.includes(ctx.stats.apiError) ? 'busy' : 'apiError', { ability });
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
    const photo = [...PHOTOS, ...NEW_PHOTOS].find((p) => req.parts[p] !== undefined);
    if (ability == null && photo) {
      ability = 'talk';
      track(ability);
      ctx.variant = PART_AREAS[photo] === 'training' ? 'train' : 'food';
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
  plainText, withoutPlaceWords,
};
