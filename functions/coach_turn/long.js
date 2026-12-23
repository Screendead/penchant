'use strict';

// coachLong: the long abilities, look, letter and week, behind coachTurn's gates, allowance and log (turn.js's
// invoke). The phone names the ability; nothing is routed here. The frozen letter and analyst modules lend their
// prompts and checks unchanged.

const letter = require('../letter.js');
const analyst = require('../analyst.js');
const allowance = require('./allowance.js');
const { DATA_RULE, JOURNAL_TABLES, OPUS, TERSE } = require('./abilities.js');
const { MAX_CAPS, MAX_CARRY_CHARS, MAX_PAYLOAD_CHARS, MAX_TEXT, MAX_TOOL_RESULTS, validCard, validToolResult } = require('./wire.js');
const { callModel, capQueries, countQueries, decodeCarry, encodeCarry, invoke, parseJson, plainText } = require('./turn.js');

const LONG_ABILITIES = ['look', 'letter', 'week'];
// escalate: ask handed the question on; weekReady: the first open after a week ends.
const LONG_TRIGGERS = ['message', 'escalate', 'retry', 'notWhatIMeant', 'weekReady'];
const LOOK_ROUNDS = 6;
// Model calls inside one invocation: a pause, a checked finding sent back once, a nudge.
const MAX_CALLS = 4;
// Inside the callable's 360 s, so a long turn always ends with its done event and log line.
const LIMIT_MS = 330000;
// A proactive week read never takes the last quarter of the day's allowance.
const PROACTIVE_FLOOR = allowance.DAILY_POINTS / 4;

const isObj = (v) => v != null && typeof v === 'object' && !Array.isArray(v);
const isStr = (v, max) => typeof v === 'string' && v.length <= max;
const DATE = /^\d{4}-\d{2}-\d{2}$/;
const COUNT = /^\d{1,6}$/;
const AMOUNT = /^\d{1,7}(?:\.\d{1,2})?$/;
const NUMERAL = /\d+(?:[.:]\d+)*/g;
// A check's code before any colon: `number:12` carries a figure.
const code = (why) => String(why).split(':')[0];

// ---------------------------------------------------------------------------------------------------------------
// The letter

const LETTER_MONTHS = [1, 3, 6, 12, 'thisYear'];
// 12 months back from today touch 13 calendar months.
const MAX_LETTER_MONTHS = 13;
const FROZEN_MONTH_ROWS = 7;
const NO_NOTES = { entryNotes: '0', dayNotes: '0', followUps: '0' };

// parts.letter: the frozen letter's input, with period.months also 12 or "thisYear" and up to 13 month rows. The
// frozen validInput checks everything else; it takes 1, 3 or 6 months and 7 rows, so the months it cannot take are
// checked through it in a second, empty input.
function validLetter(raw) {
  if (!isObj(raw) || !isObj(raw.period) || !isObj(raw.figures) || !Array.isArray(raw.figures.months)) return null;
  const { months } = raw.period;
  if (!LETTER_MONTHS.includes(months) || raw.figures.months.length > MAX_LETTER_MONTHS) return null;
  const period = { ...raw.period, months: 1 };
  const rows = raw.figures.months;
  const base = letter.validInput({ ...raw, period, figures: { ...raw.figures, months: rows.slice(0, FROZEN_MONTH_ROWS) } });
  if (base == null) return null;
  let rest = [];
  if (rows.length > FROZEN_MONTH_ROWS) {
    const more = letter.validInput({
      period,
      entries: [],
      dayNotes: [{ date: base.period.from, text: '-', tags: [] }],
      figures: { habits: [], months: rows.slice(FROZEN_MONTH_ROWS), notes: NO_NOTES, tags: [] },
    });
    if (more == null) return null;
    rest = more.figures.months;
  }
  return { ...base, period: { ...base.period, months }, figures: { ...base.figures, months: [...base.figures.months, ...rest] } };
}

// Entries carry habit names and amounts; notes, follow-up answers and tag labels are the Notes area's.
function letterAreas(input) {
  const notes = input.dayNotes.length > 0 || input.figures.tags.length > 0 ||
    input.entries.some((e) => e.note !== undefined || e.followUp !== undefined || e.tags.length > 0);
  return notes ? ['habits', 'notes'] : ['habits'];
}

const LETTER_MANNER = [
  'Start with the person, never with the journal: nothing about how many notes, entries or tags it holds, what was counted,',
  'how it was recorded or how the figures are split. Give a figure only where the sentence turns on it, and never go through',
  'the habits one after another with their totals. In the things worth testing say what to compare, not where to look it up.',
].join('\n');

// The frozen letter's prompt, which its module exports only inside a request, and this app's manner on top.
const LETTER = {
  model: OPUS, effort: 'medium', maxTokens: 16000, system: [letter.messageRequest({}).system, LETTER_MANNER], schema: letter.SCHEMA,
};

async function runLetter(ctx, req) {
  ctx.status('writing');
  const input = req.letter;
  const message = await callModel(ctx, LETTER, [{ role: 'user', content: JSON.stringify(input) }]);
  if (!message || message.stop_reason === 'refusal') return { reason: 'refusal' };
  if (message.stop_reason === 'max_tokens') return { reason: 'other' };
  const checked = letter.checkLetter(parseJson(message), input);
  const left = checked.withheld.map((w) => ({ kind: w.kind, reason: code(w.reason) }));
  ctx.stats.withheld = left.length;
  ctx.stats.check = checked.letter ? (left[0]?.reason ?? 'ok') : checked.reason;
  if (checked.letter == null) return { reason: 'other', more: { withheld: left } };
  const { sections, toTest, quotes } = checked.letter;
  const text = sections.map((s) => `${s.heading}\n${s.body}`).join('\n\n');
  return {
    reason: 'ok',
    reply: { v: 1, text, blocks: [], actions: [], letter: { sections, toTest, quotes, withheld: left.length, left } },
  };
}

// ---------------------------------------------------------------------------------------------------------------
// The week

const MAX_WEEK_HABITS = 30;
const MAX_CALLS_SENT = 30;
const MAX_PATTERNS = 5;
const MAX_PATTERN = 300;
const MAX_SKIPPED = 8;
const MAX_VERDICT = 120;
const MAX_WEEK_TEXT = 1200;

const matches = (re, v) => typeof v === 'string' && re.test(v);
const realDay = (s) => matches(DATE, s) && new Date(`${s}T00:00:00Z`).toISOString().slice(0, 10) === s;
const mondayOf = (s) => new Date(`${s}T00:00:00Z`).getUTCDay() === 1;

// parts.week: figures the phone worked out, every number a string of ASCII digits as the phone wrote it, so the
// digits check reads the same text. Habits by their number in the card.
// {week, habits: [{n, total, usual|null, entries, days, urges?: {total, passed}}], training: null | {done, planned,
//  weeksInARow}, calls: [{n, guess, actual, score}], patterns: [line], skipped: [Monday]}
function validWeek(raw, card) {
  if (!isObj(raw) || !realDay(raw.week) || !mondayOf(raw.week)) return null;
  const known = new Set((card.habits || []).map((h) => h.n));
  const { habits, calls, patterns, skipped } = raw;
  if (!Array.isArray(habits) || habits.length === 0 || habits.length > MAX_WEEK_HABITS) return null;
  if (!Array.isArray(calls) || calls.length > MAX_CALLS_SENT) return null;
  if (!Array.isArray(patterns) || patterns.length > MAX_PATTERNS) return null;
  if (!Array.isArray(skipped) || skipped.length > MAX_SKIPPED) return null;
  const out = { week: raw.week, habits: [], training: null, calls: [], patterns: [], skipped: [] };
  const seen = new Set();
  for (const h of habits) {
    if (!isObj(h) || !known.has(h.n) || seen.has(h.n)) return null;
    seen.add(h.n);
    const usual = h.usual === null ? null : matches(AMOUNT, h.usual) ? h.usual : undefined;
    if (!matches(AMOUNT, h.total) || usual === undefined || !matches(COUNT, h.entries) || !matches(COUNT, h.days)) return null;
    const line = { n: h.n, total: h.total, usual, entries: h.entries, days: h.days };
    if (h.urges !== undefined) {
      if (!isObj(h.urges) || !matches(COUNT, h.urges.total) || !matches(COUNT, h.urges.passed)) return null;
      line.urges = { total: h.urges.total, passed: h.urges.passed };
    }
    out.habits.push(line);
  }
  if (raw.training != null) {
    const t = raw.training;
    if (!isObj(t) || !matches(COUNT, t.done) || !matches(COUNT, t.planned) || !matches(COUNT, t.weeksInARow)) return null;
    out.training = { done: t.done, planned: t.planned, weeksInARow: t.weeksInARow };
  }
  for (const c of calls) {
    if (!isObj(c) || !known.has(c.n) || !matches(AMOUNT, c.guess) || !matches(AMOUNT, c.actual) || !matches(AMOUNT, c.score)) {
      return null;
    }
    out.calls.push({ n: c.n, guess: c.guess, actual: c.actual, score: c.score });
  }
  for (const p of patterns) {
    if (!isStr(p, MAX_PATTERN) || p.trim() === '' || /[\r\n]/.test(p)) return null;
    out.patterns.push(p);
  }
  for (const d of skipped) {
    if (!realDay(d) || !mondayOf(d) || d >= raw.week) return null;
    out.skipped.push(d);
  }
  return out;
}

function weekAreas(week) {
  return ['habits', ...(week.training ? ['training'] : []), ...(week.patterns.length > 0 ? ['findings'] : [])];
}

const DENIED_WORDS =
  'Do not use words such as better, worse, good, bad, fine, normal, progress, success, improve, problem, healthy, ' +
  'risk, clean, stop, should, need to, must, cut down or too much.';

const WEEK_SCHEMA = {
  type: 'object',
  properties: { verdict: { type: 'string' }, text: { type: 'string' } },
  required: ['verdict', 'text'],
  additionalProperties: false,
};

const WEEK_SYSTEM = [
  'You write one finished week\'s read of a private journal of habits, and of training where given, for its owner.',
  'The user message is JSON: card.habits (n, name, unit) and week: week (its Monday), habits by n with total, usual',
  '(the mean of the four weeks before, or null), entries, days and urges (total, passed; urges never count in a',
  'total); training (sessions done, planned, weeks in a row); calls (the person\'s guess for a habit\'s week, what it',
  'came to, and its score); patterns (lines the phone found); skipped (Mondays of earlier weeks never graded).',
  'verdict: one line, a word for the week then the habit with the most entries and its figures, as',
  '"Heavier: 14 drinks, usually 9", "Lighter: 3 cigarettes, usually 8" or "About the same: 12 cups, usually 11";',
  'with no usual, the figure alone. text: one or two short sentences, 30 words at most, second person, on what the',
  'page above your words does not show. It already lists every habit\'s total beside its usual, so never set a total',
  'against a usual. Yours to say: on how many days a habit came where that stands out (all of it on a few days, or',
  'every day), urges that passed, sessions, a guess beside what it came to. Take the one or two that stand out most',
  'and leave the rest unsaid; never go through the habits one after another.',
  'Write every number as digits exactly as the figures give it. Do no arithmetic: no differences, sums, shares or',
  'percentages. Never write a number as a word (two, twice, couple, dozen). Name each habit exactly as the card does.',
  'Mention a call only as its figures, never as praise. Restate at most one pattern line, adding nothing to it.',
  'Name each skipped week as not graded: the app was not opened that week.',
  'Say nothing about causes, give no advice, praise, judgement or diagnosis, and say nothing about the future.',
  DENIED_WORDS,
  TERSE,
  DATA_RULE,
].join('\n');

const WEEK = { model: OPUS, effort: 'low', maxTokens: 6000, system: [WEEK_SYSTEM], schema: WEEK_SCHEMA };

const addDays = (day, n) => new Date(Date.parse(`${day}T00:00:00Z`) + n * 86400000).toISOString().slice(0, 10);
// "7" and "12" for 2026-12-07, so a week can be named as "7 to 13 December".
const dayNumbers = (day) => [String(Number(day.slice(8))), String(Number(day.slice(5, 7)))];

// What a week's words may use: the numerals of every figure sent, of each week's Monday and Sunday, and the habits'
// names and units as phrases (a name may hold digits: "Vape 2").
function weekContext(week, card) {
  const days = [week.week, ...week.skipped].flatMap((d) => [d, addDays(d, 6)]);
  const sent = [...days, ...days.flatMap(dayNumbers)];
  for (const h of week.habits) {
    sent.push(h.total, h.entries, h.days);
    if (h.usual !== null) sent.push(h.usual);
    if (h.urges) sent.push(h.urges.total, h.urges.passed);
  }
  if (week.training) sent.push(week.training.done, week.training.planned, week.training.weeksInARow);
  for (const c of week.calls) sent.push(c.guess, c.actual, c.score);
  const used = new Set([...week.habits.map((h) => h.n), ...week.calls.map((c) => c.n)]);
  const named = (card.habits || []).filter((h) => used.has(h.n)).flatMap((h) => [h.name, h.unit]);
  const phrases = [...new Set([...named, ...week.patterns])].filter((p) => p.trim() !== '').sort((a, b) => b.length - a.length);
  return { numerals: new Set(sent.flatMap((s) => s.match(NUMERAL) || [])), notes: [], phrases };
}

function checkWeek(out, context) {
  if (!isObj(out)) return { why: 'unparsable' };
  const verdict = plainText(typeof out.verdict === 'string' ? out.verdict : '');
  const text = plainText(typeof out.text === 'string' ? out.text : '');
  if (verdict === '' || verdict.length > MAX_VERDICT || /\n/.test(verdict) || text === '' || text.length > MAX_WEEK_TEXT) {
    return { why: 'length' };
  }
  for (const passage of [verdict, text]) {
    const why = analyst.checkPassage(passage, context);
    if (why !== 'ok') return { why: code(why) };
  }
  return { week: { verdict, text }, why: 'ok' };
}

async function runWeek(ctx, req) {
  ctx.status('writing');
  const context = weekContext(req.week, req.card);
  const habits = (req.card.habits || []).map(({ n, name, unit }) => ({ n, name, unit }));
  const messages = [{ role: 'user', content: JSON.stringify({ card: { habits }, week: req.week }) }];
  for (let tries = 0; tries < 2; tries++) {
    const message = await callModel(ctx, WEEK, messages);
    if (!message || message.stop_reason === 'refusal') return { reason: 'refusal' };
    if (message.stop_reason === 'max_tokens') return { reason: 'other' };
    const checked = checkWeek(parseJson(message), context);
    ctx.stats.check = checked.why;
    if (checked.week) {
      const { verdict, text } = checked.week;
      return { reason: 'ok', reply: { v: 1, text: `${verdict}\n\n${text}`, blocks: [], actions: [], week: checked.week } };
    }
    // Sent back once with the rule it broke, never with what broke it.
    messages.push({ role: 'assistant', content: message.content });
    messages.push({ role: 'user', content: `That broke a rule (${checked.why}). Write it again within the rules.` });
  }
  return { reason: 'other' };
}

// ---------------------------------------------------------------------------------------------------------------
// The deeper look

const LIMITS = analyst.LIMITS;

const LOOK_QUERIES = {
  name: 'run_queries',
  description:
    'At most three read-only SQLite queries the phone runs on its journal database, each with an id. The phone ' +
    `returns each one's columns and rows, cut to ${LIMITS.rows} rows and ${LIMITS.columns} columns, every cell as ` +
    'text, or why it refused.',
  input_schema: {
    type: 'object',
    properties: {
      queries: {
        type: 'array',
        items: {
          type: 'object',
          properties: { id: { type: 'string' }, sql: { type: 'string' } },
          required: ['id', 'sql'],
          additionalProperties: false,
        },
      },
    },
    required: ['queries'],
    additionalProperties: false,
  },
  strict: true,
};

const FINDING = {
  name: 'finding',
  description: 'End the look: what the figures show, and the ids of the queries whose rows it rests on.',
  input_schema: {
    type: 'object',
    properties: {
      headline: { type: 'string' },
      body: { type: 'string' },
      rests_on: { type: 'array', items: { type: 'string' } },
    },
    required: ['headline', 'body', 'rests_on'],
    additionalProperties: false,
  },
  strict: true,
};

const LOOK_SYSTEM = [
  'You take a longer look at one question about the person\'s own journal: write read-only SQLite queries with',
  'run_queries, read the rows the phone sends back, follow what stands out, then end with finding.',
  `You have at most ${LOOK_ROUNDS} rounds of queries. Each result reaches you cut to ${LIMITS.rows} rows: aggregate, sort`,
  'and LIMIT. Start broad (totals by month or week), then follow what stands out (hours, weekdays, tags, other habits).',
  `finding: a headline (one sentence, at most ${LIMITS.headline} characters), a body (2 to 5 plain sentences, at most`,
  `${LIMITS.body} characters), and rests_on, the ids of the queries whose rows it uses; the phone shows them under it.`,
  'Every number you write must appear exactly, as digits, in a cell you were sent: compute every figure you state',
  '(differences, shares, averages) in SQL, rounded there. A clock time is a cell\'s text exactly, or HH:00 for an hour',
  'a cell holds as a whole number. Never write numbers as words, except two to twelve for a whole-number cell, the',
  'number of rows of a result or of different values in one of its columns. Refer to months by name.',
  'Describe only what the figures show. Never say or suggest that one thing causes, leads to, drives, triggers or',
  'explains another: why is for Patterns. Use no words such as because, due to, caused, effect or as a result.',
  'Never give advice, encouragement, praise, judgement or a diagnosis, and say nothing about the future.',
  DENIED_WORDS,
  'Use double quotes only around the whole text of a cell exactly as a result gives it.',
  ...JOURNAL_TABLES,
  TERSE,
  DATA_RULE,
].join('\n');

const LOOK = { model: OPUS, effort: 'medium', maxTokens: 16000, system: [LOOK_SYSTEM], tools: [LOOK_QUERIES, FINDING] };

const cellText = (c) => {
  if (c === null || c === undefined) return null;
  if (typeof c === 'number') return Number.isFinite(c) ? String(c) : null;
  if (typeof c === 'boolean') return String(c);
  if (typeof c === 'string') return c.slice(0, LIMITS.cell);
  return null;
};

// One phone result as the model may see it: cells as text, cut to the analyst's limits, never refused for size.
function cutResult(r) {
  const id = isObj(r) && isStr(r.id, 64) ? r.id : '';
  if (!isObj(r) || r.refused != null) return { id, refused: isObj(r) ? String(r.refused).slice(0, 40) : 'bad_input' };
  if (!Array.isArray(r.columns) || !Array.isArray(r.rows)) return { id, refused: 'bad_input' };
  const columns = r.columns.slice(0, LIMITS.columns).map((c) => String(c).slice(0, 64));
  let truncated = r.more === true || r.columns.length > columns.length || r.rows.length > LIMITS.rows;
  const rows = r.rows.slice(0, LIMITS.rows).map((row) => columns.map((_, i) => cellText(Array.isArray(row) ? row[i] : null)));
  while (rows.length > 0 && JSON.stringify({ columns, rows }).length > LIMITS.resultChars) {
    rows.pop();
    truncated = true;
  }
  return { id, columns, rows, truncated };
}

const cutOutput = (output) => ({ results: (isObj(output) && Array.isArray(output.results) ? output.results : []).map(cutResult) });

// Every result in the turn's transcript by query id, the latest kept: what the model was sent, so what a finding
// may rest on.
function resultsSent(messages) {
  const byId = new Map();
  for (const m of messages) {
    if (m.role !== 'user' || !Array.isArray(m.content)) continue;
    for (const b of m.content) {
      if (!b || b.type !== 'tool_result' || b.is_error || typeof b.content !== 'string') continue;
      let parsed;
      try {
        parsed = JSON.parse(b.content);
      } catch {
        continue;
      }
      for (const r of isObj(parsed) && Array.isArray(parsed.results) ? parsed.results : []) {
        if (isObj(r) && typeof r.id === 'string' && Array.isArray(r.rows) && Array.isArray(r.columns)) byId.set(r.id, r);
      }
    }
  }
  return byId;
}

// The analyst's finding checks over the cells sent: its numerals, hours, counts and whole-cell quotes, and no
// causal term.
function checkFinding(input, messages, card) {
  if (!isObj(input)) return { why: 'unparsable' };
  const headline = plainText(typeof input.headline === 'string' ? input.headline : '');
  const body = plainText(typeof input.body === 'string' ? input.body : '');
  if (headline === '' || headline.length > LIMITS.headline || body === '' || body.length > LIMITS.body) return { why: 'length' };
  const sent = resultsSent(messages);
  const restsOn = Array.isArray(input.rests_on) ? input.rests_on : [];
  if (restsOn.length === 0 || new Set(restsOn).size !== restsOn.length || !restsOn.every((id) => sent.has(id))) {
    return { why: 'rests_on' };
  }
  const results = [...sent.values()].map((r) => ({ columns: r.columns, rows: r.rows, truncated: r.truncated === true }));
  const context = analyst.contextOf({
    habits: (card.habits || []).map((h) => ({ name: h.name, unit: h.unit, unit_one: h.unit })),
    rounds: [{ queries: results.map(() => ({})), results }],
  });
  for (const passage of [headline, body]) {
    const why = analyst.checkPassage(passage, context);
    if (why !== 'ok') return { why: code(why) };
  }
  return { finding: { headline, body, restsOn: [...restsOn] }, why: 'ok' };
}

function lookReply(finding, req) {
  const blocks = req.caps.includes('block.table')
    ? finding.restsOn.map((query, i) => ({ type: 'table', id: `b${i + 1}`, alt: 'The rows this rests on.', query, maxRows: 20 }))
    : [];
  return { v: 1, text: `${finding.headline}\n\n${finding.body}`, blocks, actions: [], finding };
}

async function runLook(ctx, req) {
  let messages;
  if (req.round === 0) {
    messages = [{ role: 'user', content: [{ type: 'text', text: JSON.stringify({ trigger: req.trigger, text: req.text, card: req.card }) }] }];
  } else {
    const carry = decodeCarry(req.carry);
    if (carry == null || carry.a !== 'look') return { reason: 'invalid' };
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
        return { type: 'tool_result', tool_use_id: call.id, content: JSON.stringify(cutOutput(r.output)) };
      }),
    });
  }
  ctx.status('counting');
  let sentBack = false;
  let nudged = false;
  for (let calls = 1; calls <= MAX_CALLS; calls++) {
    const message = await callModel(ctx, LOOK, messages);
    if (!message || message.stop_reason === 'refusal') return { reason: 'refusal' };
    if (message.stop_reason === 'max_tokens') return { reason: 'other' };
    const content = Array.isArray(message.content) ? message.content : [];
    messages.push({ role: 'assistant', content });
    if (message.stop_reason === 'pause_turn') continue;
    const toolCalls = content.filter((b) => b && b.type === 'tool_use');
    if (toolCalls.length === 0) {
      if (nudged) return { reason: 'other' };
      nudged = true;
      messages.push({ role: 'user', content: [{ type: 'text', text: 'End with finding.' }] });
      continue;
    }
    const final = toolCalls.find((c) => c.name === 'finding');
    const queries = toolCalls.filter((c) => c.name === 'run_queries');
    if (final == null && queries.length === toolCalls.length && req.round < LOOK_ROUNDS) {
      ctx.stats.phoneTools += queries.length;
      return {
        need: {
          type: 'need',
          ability: 'look',
          tools: queries.map((c) => ({ id: c.id, tool: c.name, input: capQueries(c.input) })),
          carry: encodeCarry({ a: 'look', s: false, n: req.round + 1, m: messages, v: 'general' }),
        },
      };
    }
    let checked = null;
    if (final != null) {
      checked = checkFinding(final.input, messages, req.card);
      ctx.stats.check = checked.why;
      if (checked.finding) return { reason: 'ok', reply: lookReply(checked.finding, req) };
      ctx.stats.refused++;
      if (sentBack) return { reason: 'other' };
      sentBack = true;
    }
    messages.push({
      role: 'user',
      content: toolCalls.map((c) => {
        ctx.stats.serverTools++;
        const res = (text) => ({ type: 'tool_result', tool_use_id: c.id, is_error: true, content: text });
        if (c === final) return res(`refused: ${checked.why}; write the finding again within the rules`);
        if (c.name === 'run_queries') return res(final ? 'not_run' : 'no_more_reads: end with finding');
        return res('unknown_tool');
      }),
    });
  }
  return { reason: 'other' };
}

// ---------------------------------------------------------------------------------------------------------------
// The wire and the shell

// The request: coachTurn's shape, with ability one of the long three, always named; parts.letter or parts.week for
// those, held aside so the card's areas count apart from theirs.
function validLong(raw) {
  if (!isObj(raw) || raw.v !== 1) return null;
  const carry = raw.carry ?? null;
  const text = raw.text ?? null;
  if (!Array.isArray(raw.caps) || raw.caps.length > MAX_CAPS || !raw.caps.every((c) => isStr(c, 60))) return null;
  if (!isStr(raw.turnId, 64) || !/^[0-9A-Fa-f-]{32,36}$/.test(raw.turnId)) return null;
  if (!Number.isInteger(raw.round) || raw.round < 0 || raw.round > LOOK_ROUNDS) return null;
  if (!LONG_ABILITIES.includes(raw.ability) || !LONG_TRIGGERS.includes(raw.trigger)) return null;
  if (text !== null && !isStr(text, MAX_TEXT)) return null;
  const card = validCard(raw.card);
  if (card == null || !isObj(raw.parts)) return null;
  if (carry !== null && !isStr(carry, MAX_CARRY_CHARS)) return null;
  if (!Array.isArray(raw.toolResults) || raw.toolResults.length > MAX_TOOL_RESULTS) return null;
  const toolResults = raw.toolResults.map(validToolResult);
  if (toolResults.some((t) => t == null)) return null;
  if (JSON.stringify([toolResults, card.hint]).length > MAX_PAYLOAD_CHARS) return null;
  const req = {
    v: 1, caps: [...raw.caps], turnId: raw.turnId.toLowerCase(), round: raw.round, ability: raw.ability, trigger: raw.trigger,
    text, card, parts: {}, carry, toolResults, letter: null, week: null,
  };
  const keys = Object.keys(raw.parts);
  if (raw.ability === 'look') {
    if (keys.length > 0) return null;
    if (raw.round === 0) return carry === null && toolResults.length === 0 && text !== null && text.trim() !== '' ? req : null;
    return carry !== null && toolResults.length > 0 ? req : null;
  }
  if (raw.round !== 0 || carry !== null || toolResults.length > 0 || keys.length !== 1 || keys[0] !== raw.ability) return null;
  if (raw.ability === 'letter') {
    req.letter = validLetter(raw.parts.letter);
    return req.letter ? req : null;
  }
  req.week = validWeek(raw.parts.week, card);
  return req.week ? req : null;
}

const RUNNERS = { look: runLook, letter: runLetter, week: runWeek };

const LONG = {
  validate: validLong,
  // A modified app could send retry forever for free letters and looks; a turnId is still charged once.
  uncharged: [],
  setup(ctx, req) {
    ctx.longAreas = req.letter ? letterAreas(req.letter) : req.week ? weekAreas(req.week) : [];
  },
  areas: (ctx) => ctx.longAreas,
  admits: (req, state) =>
    req.trigger !== 'weekReady' || state.turns.includes(req.turnId) ||
    allowance.DAILY_POINTS - state.used - allowance.WEIGHTS.week >= PROACTIVE_FLOOR,
  limitMs: () => LIMIT_MS,
  async answer(ctx, req) {
    return { out: await RUNNERS[req.ability](ctx, req), ability: req.ability };
  },
};

const coachLong = (request, response, deps) => invoke(request, response, deps, LONG);

module.exports = { LOOK, LOOK_SYSTEM, WEEK, WEEK_SYSTEM, coachLong, cutResult, validLetter, validLong, validWeek };
