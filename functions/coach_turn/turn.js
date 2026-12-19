'use strict';

const { verifiedCaller } = require('../caller.js');
const noteReader = require('../note_reader.js');
const tagTidy = require('../tag_tidy.js');
const allowance = require('./allowance.js');
const { NEEDS_AREAS, ROUTER, SPECIALISTS } = require('./abilities.js');
const { ABILITIES, AREAS, CAPS_FAMILY, PHONE_TOOLS, areasCarried, validRequest } = require('./wire.js');
const { durationBucket, logFields } = require('./log.js');

const MAX_TEXT = 1500;
const MAX_BLOCKS = 12;
const SHORT_WORDS = 25;
// Model calls inside one invocation, whatever the rounds.
const MAX_CALLS = 6;
const UNCHARGED_TRIGGERS = ['retry', 'notWhatIMeant'];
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

const encodeCarry = (c) => Buffer.from(JSON.stringify(c), 'utf8').toString('base64');
function decodeCarry(s) {
  try {
    const c = JSON.parse(Buffer.from(s, 'base64').toString('utf8'));
    if (c == null || typeof c !== 'object' || !Array.isArray(c.m) || c.m.length === 0) return null;
    if (!c.m.every((m) => m && (m.role === 'user' || m.role === 'assistant') && Array.isArray(m.content))) return null;
    return { a: c.a, s: c.s === true, n: Number.isInteger(c.n) ? c.n : 0, m: c.m };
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
  const body = { trigger: req.trigger, text: req.text, card, parts: req.parts };
  return [{ role: 'user', content: [{ type: 'text', text: JSON.stringify(body) }] }];
}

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
  if (!message || message.stop_reason === 'refusal') return { ability: 'talk', short: false };
  const r = parseJson(message);
  if (r == null || typeof r !== 'object') return { ability: 'talk', short: false };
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
  if (ability === 'log' && req.card.habits == null) ability = 'talk';
  return { ability, short: r.short === true };
}

// Structured specialists: one call, the reply built from checked output.
async function runStructured(ctx, req, ability) {
  const spec = SPECIALISTS[ability];
  ctx.status('writing');
  let input;
  let note = null;
  if (ability === 'notes') {
    note = req.parts.note;
    if (note == null || typeof note.id !== 'string' || noteReader.validNote({ note: note.text }) == null) return { reason: 'invalid' };
    input = [{ role: 'user', content: String(note.text) }];
  } else if (ability === 'tags') {
    if (tagTidy.validLabels({ labels: req.parts.labels }) == null) return { reason: 'invalid' };
    input = [{ role: 'user', content: JSON.stringify(req.parts.labels) }];
  } else if (ability === 'names') {
    input = [{ role: 'user', content: JSON.stringify(req.parts.habit) }];
  } else {
    input = firstMessage(req);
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
    if (tags.length > 0) actions.push({ tool: 'tags.apply', input: { targets: [note.id], tags: tags.map((t) => t.path), quotes: tags.map((t) => t.quote) } });
    if (req.trigger === 'note') {
      const { question } = noteReader.checkQuestion(out.question, out.quote, note.text);
      if (question != null) actions.push({ tool: 'ask_follow_up', input: { noteId: note.id, question, quote: out.quote.trim() } });
    }
    text = tags.length > 0 ? 'Tags suggested.' : 'No tags fit.';
  } else if (ability === 'tags') {
    const { suggestions, dropped } = tagTidy.checkSuggestions(out.suggestions, req.parts.labels);
    ctx.stats.dropped += dropped;
    for (const s of suggestions) {
      actions.push({ tool: 'tags.merge', input: s.path ? { from: s.from, toTag: s.path } : { from: s.from, to: s.label } });
    }
    text = suggestions.length > 0 ? `${suggestions.length} to tidy.` : 'Nothing to tidy.';
  } else {
    if (out.question === true && (!Array.isArray(out.entries) || out.entries.length === 0)) return { handOff: 'ask' };
    const habits = new Map((req.card.habits || []).filter((h) => !h.archived).map((h) => [h.n, h]));
    const proposals = [];
    for (const e of Array.isArray(out.entries) ? out.entries : []) {
      const ok = e && habits.has(e.habit) && typeof e.quantity === 'number' && e.quantity > 0 && e.quantity <= 1000 &&
        Number.isInteger(e.minutesAgo) && e.minutesAgo >= 0 && e.minutesAgo <= 7 * 24 * 60;
      if (!ok) { ctx.stats.dropped++; continue; }
      const entry = { habit: e.habit, quantity: e.quantity, at: req.card.now - e.minutesAgo * 60000, via: 'coach' };
      const quoted = typeof e.note === 'string' ? e.note.trim() : '';
      if (quoted !== '' && typeof req.text === 'string' && req.text.includes(quoted)) entry.note = quoted;
      proposals.push({ tool: 'entry.log', input: entry });
    }
    if (proposals.length === 0) return { reason: 'unclear' };
    if (req.caps.includes('block.review')) {
      blocks.push({ type: 'review', id: 'b1', alt: `${proposals.length} to save.`, proposals, ticked: proposals.map((_, i) => i) });
    } else {
      actions.push(...proposals);
    }
    text = 'Is this right?';
  }
  return { reason: 'ok', reply: { v: 1, text, blocks, actions } };
}

// Tool-using specialists (talk, ask): rounds through the phone, carried in `carry`.
async function runTools(ctx, req, ability, short) {
  const spec = SPECIALISTS[ability];
  let messages;
  let shortened = false;
  let calls = 0;
  if (req.round === 0 || ctx.handedOff) {
    messages = firstMessage(req);
  } else {
    const carry = decodeCarry(req.carry);
    if (carry == null || carry.a !== ability) return { reason: 'invalid' };
    short = carry.s;
    messages = carry.m;
    const last = messages[messages.length - 1];
    const pending = last.role === 'assistant' ? last.content.filter((b) => b && b.type === 'tool_use') : [];
    if (pending.length === 0) return { reason: 'invalid' };
    const results = new Map(req.toolResults.map((t) => [t.id, t]));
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
  const blocks = [];
  ctx.status(ability === 'ask' ? 'counting' : 'writing');
  for (;;) {
    if (++calls > MAX_CALLS) return { reason: 'other' };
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
            tools: phone.map((c) => ({ id: c.id, tool: c.name, input: c.input })),
            carry: encodeCarry({ a: ability, s: short, n: req.round + 1, m: messages }),
          },
        };
      }
      const results = toolCalls.map((c) => {
        ctx.stats.serverTools++;
        const res = (content, error = false) => ({ type: 'tool_result', tool_use_id: c.id, content, ...(error ? { is_error: true } : {}) });
        if (PHONE_TOOLS.includes(c.name)) return res(req.round >= spec.rounds ? 'no_more_reads: answer with what you have' : 'ask_alone: call it on its own', true);
        if (c.name === 'hand_off') return res('stay: answer it yourself', true);
        if (blocks.length >= MAX_BLOCKS) return res('too_many_blocks', true);
        if (c.name === 'show_link') {
          const routeName = c.input?.route;
          if (typeof routeName !== 'string' || routeName.startsWith('trends') || !req.caps.includes(`route.${routeName}`) || !req.caps.includes('block.link')) {
            ctx.stats.refused++;
            return res('needs_update: this app cannot open that place', true);
          }
          const label = plainText(c.input.label || '').slice(0, 60) || 'Open';
          blocks.push({ type: 'link', id: `b${blocks.length + 1}`, alt: label, target: { route: routeName, params: {} }, style: c.input.style === 'button' ? 'button' : 'chip' });
          return res('shown');
        }
        if (c.name === 'show_result') {
          const kind = c.input?.as === 'chart' ? 'chart' : 'table';
          if (!req.caps.includes(`block.${kind}`) || typeof c.input?.query !== 'string') {
            ctx.stats.refused++;
            return res('needs_update: this app cannot show that', true);
          }
          const block = { type: kind, id: `b${blocks.length + 1}`, alt: plainText(c.input.alt || '').slice(0, 200), query: c.input.query };
          if (kind === 'table') block.maxRows = 20;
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
      if (!numeralsFromSent(text, sent)) text = blocks.length > 0 ? 'Here it is.' : 'I can\'t answer that from your journal.';
      for (const b of blocks) if (!numeralsFromSent(b.alt, sent)) b.alt = 'Your results.';
    }
    if (text === '') text = blocks.length > 0 ? blocks[0].alt || 'Here it is.' : '';
    if (text === '') return { reason: 'other' };
    return { reason: 'ok', reply: { v: 1, text, blocks, actions: [] } };
  }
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

// The whole invocation. deps: {db, client (null if not configured), now(),
// requireAppCheck, unauthenticated() -> the error to throw, log(fields)}. Returns the final result; streams status and talk prose.
async function coachTurn(request, response, deps) {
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
      done: { reason, reply: extra.reply ?? null, ability: extra.ability ?? null, clarify: extra.clarify ?? null, left },
    };
    deps.log?.(logFields({
      ...stats,
      reason,
      ability: extra.ability ?? undefined,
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
  req = validRequest(request.data);
  // The phone's need event carries no ability, so a later round may leave it to the carry.
  if (req != null && req.round > 0 && req.ability === null) {
    const a = decodeCarry(req.carry)?.a;
    req = ABILITIES.includes(a) ? { ...req, ability: a } : null;
  }
  if (req == null) return done('invalid');
  if (!req.caps.includes(CAPS_FAMILY)) return done('needsUpdate');
  if (ctx.client == null) return done('noKey');
  const ticked = await readConsent(deps.db, uid);
  if (ticked == null) return done('noConsent');
  const missing = (ability) =>
    [...areasCarried(req), ...(ability ? NEEDS_AREAS[ability] || [] : [])].some((a) => !ticked.includes(a));
  if (missing(req.ability)) return done('areaMissing', { ability: req.ability });
  if (!allowance.admits(state, req.turnId, req.ability ? allowance.WEIGHTS[req.ability] : 1)) {
    return done('enough', { ability: req.ability });
  }

  let ability = req.ability;
  let short = false;
  try {
    if (ability == null) {
      const routed = await route(ctx, req);
      if (routed.reason) return done(routed.reason, { clarify: routed.clarify });
      ability = routed.ability;
      short = routed.short;
      if (missing(ability)) return done('areaMissing', { ability });
      if (!allowance.admits(state, req.turnId, allowance.WEIGHTS[ability])) return done('enough', { ability });
    }
    let out = await runAbility(ctx, req, ability, short);
    if (out.handOff) {
      // One re-dispatch inside the turn, no second charge.
      stats.handOffTo = out.handOff;
      ctx.handedOff = true;
      ability = out.handOff;
      if (missing(ability)) return done('areaMissing', { ability });
      out = await runAbility(ctx, req, ability, short);
      if (out.handOff) return done('unclear', { ability });
    }
    if (out.need) {
      deps.log?.(logFields({ ...stats, ability, trigger: req.trigger, round: req.round, reason: 'ok', durationBucket: durationBucket(Date.now() - started) }));
      return out.need;
    }
    if (out.reason !== 'ok') return done(out.reason, { ability });
    if (ctx.signal?.aborted) return done('stopped', { ability });
    if (!UNCHARGED_TRIGGERS.includes(req.trigger)) {
      state = await allowance.charge(deps.db, uid, req.turnId, allowance.WEIGHTS[ability], now);
      stats.charged = true;
    }
    return done('ok', { ability, reply: out.reply });
  } catch (e) {
    if (e instanceof Stopped || ctx.signal?.aborted) return done('stopped', { ability });
    if (e?.name === 'APIConnectionTimeoutError' || e?.name === 'AbortError') return done('timeout', { ability });
    return done('apiError', { ability });
  }
}

module.exports = { coachTurn, decodeCarry, encodeCarry, firstSentence, modelRequest, numeralsFromSent, plainText, readConsent };
