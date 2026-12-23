'use strict';

// The phone's own views a talk reply may show, each named by an id or a day the phone sent; the phone draws every figure.

const { addDays, mondayOf, planDayRefusal, realDay } = require('./desks.js');

const REF = /^\d{4}-\d{2}-\d{2}\/\d{1,2}$/;
const MAX_PLAN_DAYS = 7;
const DESCRIPTION_LABEL = 'Description, not a finding';
const MAX_DESCRIPTION = 300;
// The part whose rows a kind names by id.
const ROWS = { finding: 'findings', description: 'descriptions', letter: 'letters', moment: 'moments' };
const KINDS = ['meal', 'aim', 'mealDays', 'planPreview', 'sessionPreview', 'progress', ...Object.keys(ROWS)];

const SHOW_BLOCK = {
  name: 'show_block',
  description:
    'Show one of the app\'s own views under the reply; the phone draws every figure in it. meal: a logged meal by its id ' +
    'in parts.meals. aim: the day\'s food against their aim. mealDays: the days a meal plan they asked for covers. ' +
    'planPreview: a week of training by weekStart, a Monday. sessionPreview: one session by its ref. progress: their ' +
    'training progress. finding, description, letter, moment: by id in parts.findings, descriptions, letters or moments (a ' +
    'moment is how a week or year went); a description is never a cause. Never state a figure the phone did not send. alt ' +
    'is a plain sentence without numbers for when it cannot be drawn.',
  input_schema: {
    type: 'object',
    properties: {
      kind: { type: 'string', enum: KINDS },
      id: { type: 'string' },
      weekStart: { type: 'string' },
      ref: { type: 'string' },
      days: { type: 'array', items: { type: 'string' } },
      alt: { type: 'string' },
    },
    required: ['kind', 'alt'],
    additionalProperties: false,
  },
};

const rowOf = (parts, kind, id) => {
  const rows = parts[ROWS[kind]];
  return Array.isArray(rows) ? rows.find((r) => r != null && typeof r === 'object' && r.id === id) : undefined;
};
const isMoment = (r) =>
  (r.kind === 'week card' && realDay(r.ref) != null && mondayOf(r.ref) === r.ref) ||
  (r.kind === 'year card' && typeof r.ref === 'string' && /^\d{4}$/.test(r.ref));

// {fields, alt?} of the block's wire shape beyond {type, id, alt}, or {why}. today: the person's local day.
function blockFields(input, parts, sent, today) {
  switch (input?.kind) {
    case 'meal': return sent.has(input.id) ? { fields: { meal: input.id } } : { why: 'invalid: name a meal by its id in parts.meals' };
    case 'aim':
    case 'progress': return { fields: {} };
    case 'planPreview':
      return realDay(input.weekStart) != null && mondayOf(input.weekStart) === input.weekStart
        ? { fields: { weekStart: input.weekStart } } : { why: 'invalid: weekStart is a Monday' };
    case 'sessionPreview':
      return typeof input.ref === 'string' && REF.test(input.ref) ? { fields: { ref: input.ref } } : { why: 'invalid: name a session by its ref' };
    case 'mealDays': {
      const days = Array.isArray(input.days) ? [...new Set(input.days)].sort() : [];
      if (days.length === 0 || days.length > MAX_PLAN_DAYS) return { why: 'invalid: one to seven days' };
      const bad = days.map((d) => planDayRefusal(d, today)).find((r) => r != null);
      return bad ? { why: `invalid: ${bad}` } : { fields: { days } };
    }
    case 'finding':
      return rowOf(parts, 'finding', input.id) ? { fields: { findingId: input.id }, alt: 'A pattern.' } : { why: 'invalid: name one by its id in parts.findings' };
    case 'letter':
      return rowOf(parts, 'letter', input.id) ? { fields: { letterId: input.id }, alt: 'A letter.' } : { why: 'invalid: name one by its id in parts.letters' };
    case 'description': {
      const text = rowOf(parts, 'description', input.id)?.text;
      if (typeof text !== 'string' || text.trim() === '' || text.length > MAX_DESCRIPTION) return { why: 'invalid: name one by its id in parts.descriptions' };
      return { fields: { text: text.trim() }, alt: `${DESCRIPTION_LABEL}: ${text.trim()}` };
    }
    case 'moment': {
      const row = rowOf(parts, 'moment', input.id);
      if (row == null || !isMoment(row)) return { why: 'invalid: name one by its id in parts.moments' };
      // `ref`, not `id`: on the flat wire `id` is the block's own.
      return { fields: { kind: row.kind, ref: row.ref }, alt: row.kind === 'week card' ? 'A week card.' : 'A year card.' };
    }
    default: return { why: 'invalid: not a block this coach shows' };
  }
}

module.exports = { SHOW_BLOCK, addDays, blockFields };
