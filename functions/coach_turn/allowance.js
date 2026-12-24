'use strict';

// One allowance per account per UTC day, in points. It is held in memory, as the older callables' caps are: a cold start
// forgets it and each instance counts alone, so it bounds a day roughly, and the coach needs no access to the database.

const DAILY_POINTS = 200;
const WEIGHTS = { notes: 1, names: 1, label: 2, talk: 2, ask: 2, log: 2, tags: 2, week: 4, look: 10, letter: 20 };
const DAY_MS = 24 * 60 * 60 * 1000;

const utcDay = (ms) => new Date(ms).toISOString().slice(0, 10);
const nextUtcMidnight = (ms) => Math.floor(ms / DAY_MS) * DAY_MS + DAY_MS;

class Allowance {
  constructor() {
    this.day = null;
    this.states = new Map();
  }

  // The account's points used today and the turns they paid for.
  read(uid, now) {
    const day = utcDay(now);
    if (day !== this.day) {
      this.day = day;
      this.states.clear();
    }
    return this.states.get(uid) ?? { used: 0, turns: [] };
  }

  // Charges [weight] once per turnId; returns the state after.
  charge(uid, turnId, weight, now) {
    const state = this.read(uid, now);
    if (state.turns.includes(turnId)) return state;
    const next = { used: state.used + weight, turns: [...state.turns, turnId] };
    this.states.set(uid, next);
    return next;
  }
}

// `level` stays three-valued: the phone decodes it as a closed enum. `share` is the finer band Settings words
// ("about two thirds left"), a name never a number.
function band(used, now) {
  const left = DAILY_POINTS - used;
  if (left <= 0) return { level: 'spent', returnsAt: nextUtcMidnight(now), share: 'spent' };
  if (left < DAILY_POINTS * 0.2) return { level: 'low', returnsAt: nextUtcMidnight(now), share: 'low' };
  const share = left >= DAILY_POINTS * 0.8 ? 'plenty' : left >= DAILY_POINTS * 0.5 ? 'twoThirds' : 'oneThird';
  return { level: 'plenty', returnsAt: null, share };
}

// Whether a turn of [weight] may start: a turn already charged always may.
function admits(state, turnId, weight) {
  return state.turns.includes(turnId) || state.used + weight <= DAILY_POINTS;
}

module.exports = { Allowance, DAILY_POINTS, WEIGHTS, admits, band };
