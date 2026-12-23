'use strict';

// One allowance per account per UTC day, in points, kept exact in
// allowances/{uid} = {day, used, turns}. Only this module writes it.

const DAILY_POINTS = 200;
const WEIGHTS = { notes: 1, names: 1, label: 2, talk: 2, ask: 2, log: 2, tags: 2, week: 4, look: 10, letter: 20 };
// A turn charged today is never charged again; bounded by DAILY_POINTS / the smallest weight.
const MAX_TURNS = DAILY_POINTS;
const DAY_MS = 24 * 60 * 60 * 1000;

const utcDay = (ms) => new Date(ms).toISOString().slice(0, 10);
const nextUtcMidnight = (ms) => Math.floor(ms / DAY_MS) * DAY_MS + DAY_MS;

// Today's state from the stored document, or a fresh day.
function today(data, now) {
  const day = utcDay(now);
  if (data == null || data.day !== day) return { day, used: 0, turns: [] };
  const used = Number.isInteger(data.used) && data.used >= 0 ? data.used : 0;
  const turns = Array.isArray(data.turns) ? data.turns.filter((t) => typeof t === 'string') : [];
  return { day, used, turns };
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

const ref = (db, uid) => db.collection('allowances').doc(uid);

async function read(db, uid, now) {
  const snap = await ref(db, uid).get();
  return today(snap.exists ? snap.data() : null, now);
}

// Whether a turn of [weight] may start: a turn already charged always may.
function admits(state, turnId, weight) {
  return state.turns.includes(turnId) || state.used + weight <= DAILY_POINTS;
}

// Charges [weight] once per turnId; returns the state after.
async function charge(db, uid, turnId, weight, now) {
  return db.runTransaction(async (tx) => {
    const doc = ref(db, uid);
    const snap = await tx.get(doc);
    const state = today(snap.exists ? snap.data() : null, now);
    if (state.turns.includes(turnId)) return state;
    const next = {
      day: state.day,
      used: state.used + weight,
      turns: [...state.turns, turnId].slice(-MAX_TURNS),
    };
    tx.set(doc, next);
    return next;
  });
}

module.exports = { DAILY_POINTS, WEIGHTS, admits, band, charge, nextUtcMidnight, read, today, utcDay };
