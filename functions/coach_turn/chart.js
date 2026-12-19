'use strict';

// A chart block's spec in the wire shape the phone's ChartSpec (Engine/Figures/ChartSpec.swift on rebuild)
// encodes. The phone drops a whole chart to its alt on any decode error, so anything it would not read is refused
// here rather than sent.

const KINDS = ['habit', 'category', 'mood', 'weight'];
const MEASURES = ['count', 'units', 'spend'];
const VIEWS = ['line', 'hours', 'weekdays'];
const SPANS = ['week', 'month', 'year'];
const SPEC_KEYS = ['series', 'range', 'view', 'compare', 'previous', 'line'];
const MAX_SERIES = 4;
const MAX_DAYS = 36500;
const PER = { '': 1, d: 1, day: 1, days: 1, w: 7, week: 7, weeks: 7, m: 30, month: 30, months: 30, y: 365, year: 365, years: 365 };

const isObj = (v) => v != null && typeof v === 'object' && !Array.isArray(v);

// The phone's ChartSpec.parseRange, written back as its rangeText.
function rangeText(raw) {
  if (raw === undefined) return '30d';
  if (Number.isInteger(raw)) return raw > 0 && raw <= MAX_DAYS ? `${raw}d` : null;
  if (typeof raw !== 'string') return null;
  const t = raw.toLowerCase().trim();
  if (t === 'all') return 'all';
  if (t.startsWith('this ')) return SPANS.includes(t.slice(5)) ? `this ${t.slice(5)}` : null;
  const m = /^(\d+)\s*([a-z]*)$/.exec(t);
  if (m == null || !(m[2] in PER)) return null;
  const n = Number(m[1]);
  if (n <= 0 || n > MAX_DAYS) return null;
  return `${n * PER[m[2]]}d`;
}

// A habit is named by its number in the card; the phone resolves it.
function series(raw, card) {
  if (!isObj(raw)) return null;
  const keys = Object.keys(raw);
  if (!keys.every((k) => k === 'measure' || KINDS.includes(k))) return null;
  const kinds = keys.filter((k) => KINDS.includes(k));
  if (kinds.length !== 1) return null;
  const kind = kinds[0];
  const measure = raw.measure ?? 'count';
  if (!MEASURES.includes(measure)) return null;
  const v = raw[kind];
  let id;
  if (kind === 'habit') {
    const n = typeof v === 'string' && /^\d{1,4}$/.test(v) ? Number(v) : v;
    if (!Number.isInteger(n) || n < 0) return null;
    if (Array.isArray(card?.habits) && !card.habits.some((h) => h.n === n)) return null;
    id = String(n);
  } else if (kind === 'category') {
    if (typeof v !== 'string' || v.trim() === '' || v.length > 40) return null;
    id = v.trim();
  } else if (v !== true) {
    return null;
  }
  return { [kind]: id ?? true, measure };
}

// Returns the spec as the phone encodes it, or null. A snapshot is the phone's own and is refused.
function chartSpec(raw, card) {
  if (!isObj(raw) || !Object.keys(raw).every((k) => SPEC_KEYS.includes(k))) return null;
  if (!Array.isArray(raw.series) || raw.series.length < 1 || raw.series.length > MAX_SERIES) return null;
  const list = raw.series.map((s) => series(s, card));
  if (list.some((s) => s == null)) return null;
  const range = rangeText(raw.range);
  if (range == null) return null;
  const view = raw.view ?? 'line';
  if (!VIEWS.includes(view)) return null;
  if (raw.line !== undefined && typeof raw.line !== 'boolean') return null;
  if (raw.previous !== undefined && typeof raw.previous !== 'boolean') return null;
  const spec = { series: list, range, view };
  if (typeof raw.compare === 'string') {
    if (!raw.compare.toLowerCase().startsWith('previous')) return null;
    spec.compare = 'previous';
  } else if (raw.compare !== undefined) {
    const compare = series(raw.compare, card);
    if (compare == null) return null;
    spec.compare = compare;
    if (raw.previous === true) spec.previous = true;
  } else if (raw.previous === true) {
    spec.compare = 'previous';
  }
  if (raw.line === true) spec.line = true;
  return spec;
}

module.exports = { chartSpec, rangeText };
