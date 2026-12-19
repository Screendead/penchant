'use strict';

// The log specialist's input: the phone's parts.log (EntryChecks.request's shape plus `read`), or, for a message
// the server routed to log, the same shape built from the card. The frozen entry reader's validInput is not used:
// the phone sends up to fifteen dates and numbers habits across the whole list, archived ones counted.

const MODES = ['now', 'days'];
const MAX_TEXT = 2000;
// EntryLimits.catchUpReach (14) days back, plus today.
const MAX_DATES = 15;
const MAX_HABITS = 200;
const MAX_NAME = 80;
const MAX_UNIT = 40;
const MAX_READ_CHARS = 8000;
const WEEKDAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;
const DAY_MS = 24 * 60 * 60 * 1000;

const isObj = (v) => v != null && typeof v === 'object' && !Array.isArray(v);
const isText = (v, max) => typeof v === 'string' && v.length <= max && v.trim() !== '';

// A real calendar date as a UTC midnight, or null.
function dateOf(s) {
  if (typeof s !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(s)) return null;
  const d = new Date(`${s}T00:00:00Z`);
  return Number.isNaN(d.getTime()) || d.toISOString().slice(0, 10) !== s ? null : d;
}

const weekdayOf = (d) => WEEKDAYS[(d.getUTCDay() + 6) % 7];

// The local date and time of [ms] in [timeZone] as 'YYYY-MM-DD' and 'HH:MM'; UTC when the zone is unknown.
function localNow(ms, timeZone) {
  let parts;
  try {
    parts = new Intl.DateTimeFormat('en-CA', {
      timeZone, year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23',
    }).formatToParts(new Date(ms));
  } catch {
    return localNow(ms, 'UTC');
  }
  const get = (type) => parts.find((p) => p.type === type).value;
  return { day: `${get('year')}-${get('month')}-${get('day')}`, time: `${get('hour')}:${get('minute')}` };
}

function validLogPart(part) {
  if (!isObj(part)) return null;
  const { mode, text, now, dates, habits } = part;
  if (!MODES.includes(mode) || !isText(text, MAX_TEXT)) return null;
  if (typeof now !== 'string' || now.length !== 16 || now[10] !== 'T' || dateOf(now.slice(0, 10)) == null) return null;
  if (!TIME.test(now.slice(11))) return null;
  const today = now.slice(0, 10);
  if (!Array.isArray(dates) || dates.length === 0 || dates.length > MAX_DATES) return null;
  let previous = '';
  for (const day of dates) {
    const d = isObj(day) ? dateOf(day.date) : null;
    if (d == null || day.weekday !== weekdayOf(d) || day.date <= previous || day.date > today) return null;
    previous = day.date;
  }
  if (!Array.isArray(habits) || habits.length === 0 || habits.length > MAX_HABITS) return null;
  const habitOk = (h) =>
    isObj(h) && Number.isInteger(h.id) && h.id >= 1 && h.id <= MAX_HABITS * 5 && isText(h.name, MAX_NAME) &&
    isText(h.unit, MAX_UNIT) && isText(h.unit_one, MAX_UNIT);
  if (!habits.every(habitOk) || new Set(habits.map((h) => h.id)).size !== habits.length) return null;
  const read = part.read ?? null;
  if (read != null && (!isObj(read) || JSON.stringify(read).length > MAX_READ_CHARS)) return null;
  return {
    mode,
    text,
    now,
    dates: dates.map(({ date, weekday }) => ({ date, weekday })),
    habits: habits.map(({ id, name, unit, unit_one }) => ({ id, name, unit, unit_one })),
    read,
  };
}

// parts.log for a message the server routed to log: the card's open habits, today and fourteen days back.
function logFromCard(card, text) {
  if (card.habits == null || typeof text !== 'string' || text.trim() === '') return null;
  const habits = card.habits
    .filter((h) => !h.archived && h.name.trim() !== '' && h.unit.trim() !== '')
    .map((h) => ({ id: h.n, name: h.name, unit: h.unit, unit_one: h.unit }));
  if (habits.length === 0) return null;
  const { day, time } = localNow(card.now, card.timeZone);
  const today = dateOf(day).getTime();
  const dates = [];
  for (let back = MAX_DATES - 1; back >= 0; back--) {
    const d = new Date(today - back * DAY_MS);
    dates.push({ date: d.toISOString().slice(0, 10), weekday: weekdayOf(d) });
  }
  return validLogPart({ mode: 'days', text: text.slice(0, MAX_TEXT), now: `${day}T${time}`, dates, habits, read: null });
}

module.exports = { localNow, logFromCard, validLogPart };
