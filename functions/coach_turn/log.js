'use strict';

const { ABILITIES, REASONS, TRIGGERS } = require('./wire.js');

const LONG_ABILITIES = ['look', 'letter', 'week'];
const LONG_TRIGGERS = ['escalate', 'weekReady'];

// The only fields coachTurn logs, each a code from a fixed set, a count or a
// boolean. Anything else is dropped here, so no content can reach the log.
const CODES = {
  ability: [...ABILITIES, ...LONG_ABILITIES, 'none'],
  routedTo: [...ABILITIES, 'none'],
  handOffTo: [...ABILITIES],
  trigger: [...TRIGGERS, ...LONG_TRIGGERS],
  reason: REASONS,
  model: ['claude-haiku-5-5', 'claude-sonnet-5-5', 'claude-opus-5-5'],
  variant: ['general', 'food', 'train', 'breach', 'plan', 'review'],
  effort: ['low', 'medium'],
  sure: ['yes', 'fairly', 'no'],
  domain: ['train', 'food', 'habits', 'mood', 'general'],
  band: ['plenty', 'low', 'spent'],
  stop: ['end_turn', 'tool_use', 'max_tokens', 'refusal', 'pause_turn', 'stop_sequence'],
  apiError: [
    'invalid_request_error', 'authentication_error', 'permission_error', 'not_found_error', 'request_too_large',
    'rate_limit_error', 'api_error', 'overloaded_error', 'timeout_error', 'AbortError', 'APIConnectionError',
  ],
  queryRefusal: [
    'no_such_table', 'no_such_column', 'function', 'syntax', 'area', 'too_slow', 'too_big', 'not_read_only',
    'bad_input', 'no_database', 'other',
  ],
  durationBucket: ['<2s', '<5s', '<10s', '<30s', '<60s', '>=60s'],
  check: ['ok', 'quote', 'number', 'number_word', 'term', 'cause', 'mistyped', 'sections', 'too_few_sections', 'unparsable', 'rests_on', 'length'],
};
const COUNTS = [
  'round', 'modelCalls', 'phoneTools', 'serverTools', 'searches', 'blocks', 'actions', 'refused', 'dropped', 'tokensIn',
  'tokensOut', 'cacheRead', 'cacheWrite', 'apiStatus', 'parts', 'toolResults',
  'queriesRun', 'queriesRefused', 'withheld', 'photos', 'photosSeen',
];
const FLAGS = ['routed', 'charged', 'shortened', 'trimmed', 'streamed', 'repeat'];

function logFields(fields) {
  const out = {};
  for (const [key, value] of Object.entries(fields)) {
    if (key in CODES) {
      if (CODES[key].includes(value)) out[key] = value;
    } else if (COUNTS.includes(key)) {
      if (Number.isInteger(value)) out[key] = value;
    } else if (FLAGS.includes(key)) {
      if (typeof value === 'boolean') out[key] = value;
    }
  }
  return out;
}

function durationBucket(ms) {
  if (ms < 2000) return '<2s';
  if (ms < 5000) return '<5s';
  if (ms < 10000) return '<10s';
  if (ms < 30000) return '<30s';
  if (ms < 60000) return '<60s';
  return '>=60s';
}

module.exports = { logFields, durationBucket };
