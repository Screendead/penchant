'use strict';

// Under the functions emulator only: an API-key client whose every Messages
// call is priced and added to a running total in a file, refused once the
// total reaches a ceiling. index.js requires this only when FUNCTIONS_EMULATOR
// is 'true' and ANTHROPIC_API_KEY is set; production never loads it.

const fs = require('node:fs');
const path = require('node:path');

const { MODEL, PLAN_MODEL } = require('./coach_talk.js');

// Dollars a million tokens: input, output, cache reads (coach_talk.js's table,
// plus Haiku at its dearer long-prompt rate so the meter never undercounts).
// Cache writes are 1.25x input; a web search is $0.01.
const PRICES = {
  [MODEL]: [2, 10, 0.1],
  [PLAN_MODEL]: [4, 20, 0.2],
  'claude-haiku-5-5': [0.5, 2.5, 0.05],
};
// A model missing above is priced as the dearest one, never as free.
const FALLBACK_PRICE = PRICES[PLAN_MODEL];
const DEFAULT_CAP_USD = 15;

function costOf(usage, model) {
  if (usage == null) return 0;
  const [input, output, read] = PRICES[model] || FALLBACK_PRICE;
  return ((usage.input_tokens || 0) * input +
    (usage.cache_creation_input_tokens || 0) * input * 1.25 +
    (usage.cache_read_input_tokens || 0) * read +
    (usage.output_tokens || 0) * output) / 1e6 +
    (usage.server_tool_use?.web_search_requests || 0) * 0.01;
}

class CeilingError extends Error {
  constructor(total, cap) {
    super(`spend ceiling reached: ${total.toFixed(4)} of ${cap}`);
    this.name = 'CeilingError';
  }
}

// The emulator may run each function in its own worker, so the file is the
// total: read before every check, rewritten after every call. A file that
// exists but does not parse refuses rather than starting again from zero.
class SpendMeter {
  constructor({ file, cap = DEFAULT_CAP_USD, log = console.log } = {}) {
    if (!file) throw new Error('UAT_SPEND_FILE is not set');
    this.file = file;
    this.cap = Number.isFinite(cap) ? cap : DEFAULT_CAP_USD;
    this.log = log;
  }

  read() {
    let text;
    try {
      text = fs.readFileSync(this.file, 'utf8');
    } catch (e) {
      if (e.code === 'ENOENT') return { totalUsd: 0, calls: 0, byCallable: {} };
      throw e;
    }
    const state = JSON.parse(text);
    if (!Number.isFinite(state?.totalUsd) || typeof state.byCallable !== 'object') {
      throw new Error('spend file is not in the expected form');
    }
    return state;
  }

  // Throws CeilingError at or above the cap, or when the total cannot be read.
  check(name) {
    let state;
    try {
      state = this.read();
    } catch (e) {
      this.log(`[uat-spend] ${name} refused: spend file unreadable (${e.message})`);
      throw new CeilingError(Infinity, this.cap);
    }
    if (state.totalUsd >= this.cap) {
      this.log(`[uat-spend] ${name} refused: total $${state.totalUsd.toFixed(4)} at or over cap $${this.cap}`);
      throw new CeilingError(state.totalUsd, this.cap);
    }
  }

  record(name, model, usage) {
    const cost = costOf(usage, model);
    const state = this.read();
    const one = state.byCallable[name] || { usd: 0, calls: 0, inputTokens: 0, outputTokens: 0, cacheReadTokens: 0, cacheWriteTokens: 0 };
    one.usd += cost;
    one.calls += 1;
    one.inputTokens += usage?.input_tokens || 0;
    one.outputTokens += usage?.output_tokens || 0;
    one.cacheReadTokens += usage?.cache_read_input_tokens || 0;
    one.cacheWriteTokens += usage?.cache_creation_input_tokens || 0;
    state.byCallable[name] = one;
    state.totalUsd += cost;
    state.calls = (state.calls || 0) + 1;
    state.capUsd = this.cap;
    state.updatedAt = new Date().toISOString();
    fs.mkdirSync(path.dirname(this.file), { recursive: true });
    const tmp = `${this.file}.${process.pid}.tmp`;
    fs.writeFileSync(tmp, JSON.stringify(state, null, 2));
    fs.renameSync(tmp, this.file);
    this.log(`[uat-spend] ${name} ${model}: +$${cost.toFixed(4)} (in ${usage?.input_tokens || 0}, out ${usage?.output_tokens || 0}, ` +
      `cache r ${usage?.cache_read_input_tokens || 0} w ${usage?.cache_creation_input_tokens || 0}); ` +
      `total $${state.totalUsd.toFixed(4)} of $${this.cap} over ${state.calls} calls`);
    return cost;
  }
}

// A per-callable view of [client]: the cached client is shared, so it is
// wrapped, never changed. stream() returns the real stream, so its options and
// abort signal pass through; only that stream's finalMessage records.
function metered(client, name, meter) {
  const messages = {
    create(body, options) {
      meter.check(name);
      return client.messages.create(body, options).then((message) => {
        meter.record(name, message?.model || body?.model, message?.usage);
        return message;
      });
    },
    stream(body, options) {
      meter.check(name);
      const stream = client.messages.stream(body, options);
      const finalMessage = stream.finalMessage.bind(stream);
      let recorded = null;
      stream.finalMessage = () => {
        recorded ??= finalMessage().then((message) => {
          meter.record(name, message?.model || body?.model, message?.usage);
          return message;
        });
        return recorded;
      };
      return stream;
    },
  };
  return { messages };
}

function meterFromEnv(env = process.env) {
  const cap = env.UAT_SPEND_CAP_USD == null || env.UAT_SPEND_CAP_USD === '' ? DEFAULT_CAP_USD : Number(env.UAT_SPEND_CAP_USD);
  return new SpendMeter({ file: env.UAT_SPEND_FILE, cap });
}

module.exports = { CeilingError, PRICES, SpendMeter, costOf, meterFromEnv, metered };
