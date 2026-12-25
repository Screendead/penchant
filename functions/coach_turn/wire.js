'use strict';

// The request and result shapes of coachTurn, as the Swift app encodes them.
// The validator returns null for anything outside the shape; it never throws.

const AREAS = ['habits', 'food', 'training', 'mood', 'notes', 'health', 'calendar', 'findings'];
const ABILITIES = ['talk', 'log', 'ask', 'notes', 'tags', 'names', 'label'];
// With ability talk: the coach the phone chose itself, which skips the router.
const DOMAINS = ['general', 'food', 'train'];
const TRIGGERS = [
  'message', 'note', 'retry', 'notWhatIMeant', 'olderNotes', 'tidyTags', 'habitNames', 'breach', 'weekStart', 'intakeDone',
  'planDay', 'afterSession', 'weekReview', 'checkInDue',
];
// Turns with no text that talk's train variant answers.
const TRAIN_TRIGGERS = ['breach', 'weekStart', 'intakeDone', 'afterSession', 'weekReview', 'checkInDue'];
const VARIANTS = ['general', 'food', 'train'];
// The phone has words for these and no others.
const REASONS = [
  'ok', 'clarify', 'stopped', 'unverified', 'guest', 'noConsent', 'areaMissing', 'offline', 'timeout', 'busy',
  'full', 'noKey', 'enough', 'refusal', 'notAboutJournalOrApp', 'unsafe', 'unclear', 'needsUpdate', 'invalid',
  'apiError', 'appCheck', 'other',
];
const STAGES = ['routing', 'reading', 'counting', 'writing'];
const PHONE_TOOLS = ['run_queries', 'look_up', 'see_photos'];
const CAPS_FAMILY = 'coach1';
// A phone that keeps the photos it sends: several a message, an album, and see_photos.
const PHOTOS_CAP = 'photos1';
// The phone follows a turn it gave to one ability when another answers it.
const MOVES_CAP = 'moves1';

// Each part a phone may attach, and the consent area it draws on.
const PART_AREAS = {
  sessions: 'training', logs: 'training', plan: 'training', intake: 'training', workouts: 'training',
  ledger: 'training', medals: 'training', trainingNow: 'training', kitPhoto: 'training', remembered: 'training',
  coachBook: 'training', trainPhotos: 'training', album: 'training',
  outsideTraining: 'health',
  meals: 'food', kitchen: 'food', household: 'food', foods: 'food', aim: 'food', shopping: 'food', foodToday: 'food', labelPhoto: 'food', foodPhotos: 'food',
  health: 'health', body: 'health', breach: 'health',
  habits: 'habits', habit: 'habits', log: 'habits', entries: 'habits', urges: 'habits', checkIns: 'habits',
  mood: 'mood',
  notes: 'notes', note: 'notes', labels: 'notes',
  findings: 'findings',
  descriptions: 'habits', letters: 'habits', markers: 'habits', moments: 'habits',
  calendar: 'calendar',
};
// The parts look_up may name; the phone answers each (App/Coach/TalkParts.swift).
const LOOK_UP_PARTS = [
  'habits', 'entries', 'urges', 'checkIns', 'mood', 'notes', 'body', 'meals', 'foods', 'aim', 'kitchen', 'household', 'shopping',
  'plan', 'logs', 'ledger', 'intake', 'medals', 'remembered', 'coachBook', 'outsideTraining', 'findings', 'descriptions', 'letters', 'moments', 'markers',
];
const PHOTOS = ['labelPhoto', 'kitPhoto'];
// A message's new photos, each {id, day, data}. A later round brings them again: the carry holds none.
const NEW_PHOTOS = ['foodPhotos', 'trainPhotos'];
const MAX_NEW_PHOTOS = 6;
const MAX_SEEN_PHOTOS = 4;
const MAX_ALBUM = 60;
const PHOTO_ID = /^f\d{1,6}$/;
const PHOTO_KINDS = ['label', 'meal', 'kit', 'body', 'other'];

const MAX_TEXT = 2000;
const MAX_CAPS = 120;
const MAX_HABITS = 200;
const MAX_RECENT = 6;
const MAX_RECENT_TEXT = 2000;
const MAX_TOOL_RESULTS = 8;
// Parts and tool outputs together, as JSON characters, photos apart.
const MAX_PAYLOAD_CHARS = 400000;
const MAX_CARRY_CHARS = 300000;
// One photo as base64 JPEG; the carry holds it as words.
const MAX_PHOTO_CHARS = 200000;
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const BASE64 = /^[A-Za-z0-9+/]+={0,2}$/;
const BREACH_KINDS = ['hr_high', 'hr_low', 'hr_stop', 'kg_high', 'kg_low', 'reps_high', 'reps_low'];

const isObj = (v) => v != null && typeof v === 'object' && !Array.isArray(v);
const isStr = (v, max) => typeof v === 'string' && v.length <= max;
const isInt = (v) => Number.isInteger(v);
const isAreaList = (v) => Array.isArray(v) && v.length <= AREAS.length && v.every((a) => AREAS.includes(a));
const optStr = (v, max) => v == null || isStr(v, max);
// The phone's Codable leaves a nil optional out rather than sending null.
const orNull = (v) => (v === undefined ? null : v);

function validCard(c) {
  if (!isObj(c)) return null;
  if (!isInt(c.now) || c.now <= 0) return null;
  if (!isStr(c.timeZone, 64) || !isStr(c.locale, 35) || !isStr(c.units, 16)) return null;
  if (c.country !== null && c.country !== undefined && !isStr(c.country, 8)) return null;
  if (!isAreaList(c.areas)) return null;
  if (!isObj(c.has) || Object.keys(c.has).length > 20 || !Object.values(c.has).every((b) => typeof b === 'boolean')) {
    return null;
  }
  let habits = null;
  if (c.habits !== null && c.habits !== undefined) {
    if (!Array.isArray(c.habits) || c.habits.length > MAX_HABITS) return null;
    const ok = c.habits.every(
      (h) => isObj(h) && isInt(h.n) && isStr(h.name, 80) && isStr(h.unit, 40) && typeof h.archived === 'boolean',
    );
    if (!ok) return null;
    habits = c.habits.map((h) => ({ n: h.n, name: h.name, unit: h.unit, archived: h.archived }));
  }
  if (!Array.isArray(c.needs) || c.needs.length > 20 || !c.needs.every((n) => isStr(n, 80))) return null;
  if (!Array.isArray(c.recent) || c.recent.length > MAX_RECENT) return null;
  const recentOk = c.recent.every(
    (r) =>
      isObj(r) &&
      (r.who === 'person' || r.who === 'coach') &&
      (r.ability == null || isStr(r.ability, 20)) &&
      isStr(r.text, MAX_RECENT_TEXT) &&
      isAreaList(r.areas),
  );
  if (!recentOk) return null;
  return {
    now: c.now,
    timeZone: c.timeZone,
    locale: c.locale,
    units: c.units,
    country: c.country ?? null,
    areas: [...c.areas],
    has: { ...c.has },
    habits,
    needs: [...c.needs],
    recent: c.recent.map((r) => ({ who: r.who, ability: r.ability ?? null, text: r.text, areas: [...r.areas] })),
    hint: c.hint ?? null,
  };
}

function validToolResult(t) {
  if (!isObj(t) || !isStr(t.id, 128) || t.id === '' || !PHONE_TOOLS.includes(t.tool)) return null;
  if (!isAreaList(t.areas)) return null;
  if (t.refused != null && !isStr(t.refused, 40)) return null;
  if (t.tool === 'see_photos' && t.refused == null && !validSeen(t.output)) return null;
  return { id: t.id, tool: t.tool, output: t.output ?? null, areas: [...t.areas], refused: t.refused ?? null };
}

function validRequest(raw) {
  if (!isObj(raw) || raw.v !== 1) return null;
  const d = { ...raw, ability: orNull(raw.ability), text: orNull(raw.text), carry: orNull(raw.carry) };
  if (!Array.isArray(d.caps) || d.caps.length > MAX_CAPS || !d.caps.every((c) => isStr(c, 60))) return null;
  if (!isStr(d.turnId, 64) || !/^[0-9A-Fa-f-]{32,36}$/.test(d.turnId)) return null;
  if (!isInt(d.round) || d.round < 0 || d.round > 6) return null;
  if (d.ability !== null && !ABILITIES.includes(d.ability)) return null;
  if (d.domain != null && (d.ability !== 'talk' || !DOMAINS.includes(d.domain))) return null;
  if (!TRIGGERS.includes(d.trigger)) return null;
  if (!optStr(d.text, MAX_TEXT)) return null;
  const card = validCard(d.card);
  if (card == null) return null;
  if (!isObj(d.parts) || !Object.keys(d.parts).every((k) => k in PART_AREAS)) return null;
  if (!optStr(d.carry, MAX_CARRY_CHARS)) return null;
  if (!Array.isArray(d.toolResults) || d.toolResults.length > MAX_TOOL_RESULTS) return null;
  const toolResults = d.toolResults.map(validToolResult);
  if (toolResults.some((t) => t == null)) return null;
  const [parts, results] = [withoutImages(d.parts), toolResults.filter((t) => t.tool !== 'see_photos')];
  if (JSON.stringify([parts, results, card.hint]).length > MAX_PAYLOAD_CHARS) return null;
  // A later round continues a turn the server already routed; with no ability named, the carry's is used.
  if (d.round > 0 && (d.carry === null || toolResults.length === 0)) return null;
  if (d.round === 0 && (d.carry !== null || toolResults.length > 0)) return null;
  if (d.trigger === 'habitNames' && d.ability !== null && d.ability !== 'names') return null;
  if ((d.ability === 'names' || d.trigger === 'habitNames') && !validHabitPart(d.parts)) return null;
  if (TRAIN_TRIGGERS.includes(d.trigger) && d.ability !== 'talk') return null;
  if (d.trigger === 'planDay' && (d.ability !== 'talk' || d.text == null || d.text.trim() === '')) return null;
  if ((d.trigger === 'breach') !== (d.parts.breach !== undefined)) return null;
  if (d.parts.breach !== undefined && !validBreach(d.parts.breach)) return null;
  if (PHOTOS.some((p) => d.parts[p] !== undefined && !validPhoto(d.parts[p]))) return null;
  if (NEW_PHOTOS.some((p) => d.parts[p] !== undefined && !(d.ability === null || d.ability === 'talk'))) return null;
  if (NEW_PHOTOS.some((p) => d.parts[p] !== undefined && !validPhotos(d.parts[p], 1, MAX_NEW_PHOTOS))) return null;
  if (NEW_PHOTOS.every((p) => d.parts[p] !== undefined)) return null;
  if (d.parts.album !== undefined && !validAlbum(d.parts.album)) return null;
  if (d.ability === 'label' && (d.parts.labelPhoto === undefined || Object.keys(d.parts).length !== 1)) return null;
  if (d.ability === null && d.trigger !== 'habitNames' && (d.text == null || d.text.trim() === '')) return null;
  return {
    v: 1,
    caps: [...d.caps],
    turnId: d.turnId.toLowerCase(),
    round: d.round,
    ability: d.trigger === 'habitNames' ? 'names' : d.ability,
    domain: d.domain ?? null,
    trigger: d.trigger,
    text: d.text,
    card,
    parts: d.parts,
    carry: d.carry,
    toolResults,
  };
}

// The names ability is sent the habit and nothing else of the journal.
function validHabitPart(parts) {
  const h = parts.habit;
  return (
    Object.keys(parts).length === 1 &&
    isObj(h) &&
    Object.keys(h).every((k) => k === 'name' || k === 'unit') &&
    isStr(h.name, 80) &&
    h.name.trim() !== '' &&
    isStr(h.unit, 40)
  );
}

// parts.breach: {kind, step, value, bpm}, bpm null when no heart rate is read.
function validBreach(b) {
  if (!isObj(b) || !Object.keys(b).every((k) => ['kind', 'step', 'value', 'bpm'].includes(k))) return false;
  const num = (v, lo, hi) => typeof v === 'number' && Number.isFinite(v) && v >= lo && v <= hi;
  return BREACH_KINDS.includes(b.kind) && isInt(b.step) && b.step >= 0 && b.step <= 200 && num(b.value, 0, 1000) &&
    (b.bpm == null || num(b.bpm, 20, 260));
}

// A photo part: one JPEG, base64.
const validPhoto = (p) => typeof p === 'string' && p.length <= MAX_PHOTO_CHARS && p.startsWith('/9j/') && BASE64.test(p);

const validPhotos = (list, least, most) => Array.isArray(list) && list.length >= least && list.length <= most &&
  new Set(list.map((p) => p?.id)).size === list.length &&
  list.every((p) => isObj(p) && PHOTO_ID.test(p.id) && isStr(p.day, 10) && DAY.test(p.day) && validPhoto(p.data));
const validSeen = (o) => isObj(o) && validPhotos(o.photos, 0, MAX_SEEN_PHOTOS) &&
  Array.isArray(o.gone) && o.gone.length <= MAX_SEEN_PHOTOS && o.gone.every((id) => PHOTO_ID.test(id));
const validAlbum = (list) => Array.isArray(list) && list.length <= MAX_ALBUM && list.every(
  (p) => isObj(p) && Object.keys(p).every((k) => ['id', 'day', 'kind', 'note'].includes(k)) && PHOTO_ID.test(p.id) &&
    isStr(p.day, 10) && DAY.test(p.day) && (p.kind == null || PHOTO_KINDS.includes(p.kind)) && optStr(p.note, 120),
);

// The parts as words: no photo's bytes, and a new one as its id and day.
function withoutImages(parts) {
  const rows = (v) => (Array.isArray(v) ? v.map((p) => ({ id: p?.id, day: p?.day })) : v);
  return Object.fromEntries(Object.entries(parts).filter(([k]) => !PHOTOS.includes(k))
    .map(([k, v]) => [k, NEW_PHOTOS.includes(k) ? rows(v) : v]));
}

// Every consent area this request carries content from.
function areasCarried(req) {
  const areas = new Set();
  for (const part of Object.keys(req.parts)) areas.add(PART_AREAS[part]);
  for (const t of req.toolResults) for (const a of t.areas) areas.add(a);
  for (const r of req.card.recent) for (const a of r.areas) areas.add(a);
  if (req.card.habits != null) areas.add('habits');
  return [...areas];
}

module.exports = {
  ABILITIES,
  AREAS,
  CAPS_FAMILY,
  LOOK_UP_PARTS,
  NEW_PHOTOS,
  PHOTOS,
  PHOTOS_CAP,
  MOVES_CAP,
  PHOTO_ID,
  PHOTO_KINDS,
  MAX_SEEN_PHOTOS,
  MAX_CAPS,
  MAX_CARRY_CHARS,
  MAX_PAYLOAD_CHARS,
  MAX_TEXT,
  MAX_TOOL_RESULTS,
  PART_AREAS,
  PHONE_TOOLS,
  REASONS,
  STAGES,
  TRAIN_TRIGGERS,
  TRIGGERS,
  VARIANTS,
  areasCarried,
  validCard,
  validRequest,
  validToolResult,
  withoutImages,
};
