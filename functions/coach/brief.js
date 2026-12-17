'use strict';

// The request as the model reads it: a brief in plain lines, slow-changing
// parts first so a second message minutes later re-reads them from the
// cache, and the bulky rest in PARTS for look_up and the guides. The
// server's checks read the request itself, never this.

const { KEYS, LABEL, LEAVES_OUT, nutrientWords, totalsOf } = require('./food.js');
const { dependentsWords, householdWords, kitchenBrief, kitchenItemsWords, kitchenView, plansWords } = require('./kitchen.js');

const DAY_MS = 86400000;
const dayMs = (d) => Date.parse(`${d}T00:00:00Z`);
const daysApart = (a, b) => Math.round((dayMs(b) - dayMs(a)) / DAY_MS);
const dayBefore = (d, n) => new Date(dayMs(d) - n * DAY_MS).toISOString().slice(0, 10);
const WEEKDAYS = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
const weekday = (d) => WEEKDAYS[new Date(dayMs(d)).getUTCDay()];
const monday = (d) => dayBefore(d, (new Date(dayMs(d)).getUTCDay() + 6) % 7);
const dated = (d) => `${weekday(d)} ${d}`;

const flat = (s) => String(s).replace(/\s+/g, ' ').trim();
const join = (parts, sep = '; ') => parts.filter((p) => p != null && p !== '' && p !== false).join(sep);
const range = (r, unit = '') => (r.low == null ? `up to ${r.high}${unit}` : r.high == null ? `from ${r.low}${unit}`
  : r.low === r.high ? `${r.low}${unit}` : `${r.low}-${r.high}${unit}`);
const block = (title, lines) => {
  const kept = lines.filter(Boolean);
  return kept.length ? `${title}\n${kept.join('\n')}` : null;
};

// Whether the app, by its caps, takes photos and food (coach-food-photos.md).
const train3 = (input) => (input.caps || []).includes('train3');
// And what was logged since the coach last spoke (one-event.md).
const train4 = (input) => train3(input) && input.caps.includes('train4');
// And creatine, which an older app's nutrients refuse (coach-food-photos.md, "Supplements").
const train5 = (input) => train4(input) && input.caps.includes('train5');
// And weigh-ins (the body block and log_weight; training.md, "Weigh-ins"), each intake answer's date,
// mark_stale and log_habit (coach-contract.md).
const train6 = (input) => (input.caps || []).includes('train6');
// And the kitchen and the week's meals (docs/fitness/coach-kitchen.md).
const train7 = (input) => (input.caps || []).includes('train7');
// And buying, the budget and a plan's prices (coach-kitchen.md, "Buying and
// the budget"); in a household turn, its shared kitchen and plan too
// (coach-kitchen.md, "In a household").
const train8 = (input) => train7(input) && input.caps.includes('train8');
// And the children a household cooks for, a plan's servings for them and the
// parents' milk-free meals (coach-kitchen.md, "Children").
const train9 = (input) => train8(input) && input.caps.includes('train9');
// And a batch they cooked saved as a food (save_batch; coach-food-photos.md,
// "A cooked batch").
const train10 = (input) => train9(input) && train4(input) && input.caps.includes('train10');
// And the person's daily mood, while they share it (coach-contract.md, "What
// is sent").
const train11 = (input) => (input.caps || []).includes('train11');
// A turn that plans for children: train9 and at least one child sent.
const withChildren = (input) => train9(input) && (input.dependents || []).length > 0;
const hasPhotos = (input) => (input.photos || []).length > 0;

const FOOD_TALK = /\b(ate|eat|eaten|eating|had (?!(to|been|enough|no)\b|a (bad|rough|good|great|hard|long|busy|bit)\b)|breakfast|lunch|dinner|supper|for tea|snack|meals?|foods?|drank|drink|calories|kcal|macros|protein|carbs?|sugar|fibre|fiber|vitamins?|creatine|supplements?|breast ?feed\w*|nursing|bulk(y|ing)?|label|packs?|servings?|portion|scoops?|slices?|\d+ ?(g|grams?|ml))\b/i;
const MORE_TALK = /\b(another|one more|a second)\b/i;
// "How am I doing today?"
const DAY_TALK = /\bhow (am i|are we|are things)\b[^.?!]*\b(doing|going|looking)\b[^.?!]*\btoday\b|\bhow('?s| is) (today|my day)\b/i;
const PHOTO_TALK = /\b(photos?|pictures?|pics?)\b|\[Photos: /i;

// Whether a message is about [words] in itself or in the last few said, which
// "half of it" or "no, the other one" answers. What they ate and their album
// are shown then and in a turn with a photo, and no other: shown in every turn,
// they would be acted on unasked.
function about(words, input) {
  const turns = [...input.triggers, input.retryOf];
  if (turns.includes('breach')) return false;
  if (hasPhotos(input)) return true;
  if (!turns.includes('message') || input.live != null) return false;
  return [input.text, ...(input.chat || []).slice(-3).map((m) => m.text)].some((t) => t != null && words.test(t));
}
// A saved food's name is food talk too: "same granola as yesterday".
const aboutFood = (input) => {
  if (!train3(input)) return false;
  const names = (input.food?.foods || []).flatMap((f) => f.name.toLowerCase().match(/\p{L}{4,}/gu) ?? []);
  return about({ test: (t) => FOOD_TALK.test(t) || (freshMeals(input).length > 0 && MORE_TALK.test(t)) || (t.toLowerCase().match(/\p{L}{4,}/gu) ?? []).some((w) => names.includes(w)) }, input);
};
const aboutPhotos = (input) => train3(input) && about(PHOTO_TALK, input);

// The meals logged since the coach's last message, oldest first.
const freshMeals = (input) => (input.food?.new ? input.food.meals.filter((m) => input.food.new.includes(m.id)) : []);

// The ids of the photos this message brought. A turn sent `again` has others
// from the album beside them, which its own line in the chat does not name.
function newPhotos(input) {
  const ids = (input.photos || []).map((p) => p.id);
  if (!input.again) return ids;
  const line = /\[Photos: ([^\]]*)\]$/.exec((input.chat || []).findLast((m) => m.role === 'person')?.text ?? '');
  const own = line ? line[1].split(', ') : [];
  return ids.filter((id) => own.includes(id));
}

// ------------------------------------------------------------- sessions

function zoneWords(z) {
  if (z == null) return null;
  return z.type === 'hr' ? `hr ${range(z, '%')}` : `${z.type} ${range(z)}`;
}

function boundsWords(b) {
  if (b == null) return null;
  const all = join([b.hr && `hr ${range(b.hr, '%')}`, b.kg && `kg ${range(b.kg)}`, b.reps && `reps ${range(b.reps)}`], ', ');
  return all && `bounds ${all}`;
}

// One step: the dose and its bounds, since a changed dose needs them changed
// too, and with [full] everything else it was written with.
function stepWords(x, i, full, aside) {
  const dose = join([
    x.sets != null ? `${x.sets}x${x.reps ?? ''}` : x.reps,
    x.kg != null && `@${x.kg} kg`, x.seconds != null && `${x.seconds} s`, zoneWords(x.zone),
  ], ' ');
  return join([
    `${i} ${x.variant}${dose ? ` ${dose}` : ''}`,
    boundsWords(x.bounds),
    aside?.get(x.variant),
    ...(full ? [
      x.restSec != null && `rest ${x.restSec} s`,
      x.moves?.length && `moves ${x.moves.map((m) => `${m.id} ${m.seconds} s`).join(' + ')}`,
      x.cue && `cue "${flat(x.cue)}"`,
    ] : []),
  ], ', ');
}

// A session's steps, numbered as adjust_dose counts them.
function specWords(spec, full = false, aside = null) {
  let i = 0;
  const steps = (list) => (list || []).map((x) => stepWords(x, i++, full, aside)).join('; ');
  const warmup = steps(spec.warmup);
  const groups = spec.groups.map((g) => ((g.rounds ?? 1) > 1 ? `${g.rounds} rounds of [${steps(g.steps)}]` : steps(g.steps)));
  const cooldown = steps(spec.cooldown);
  return join([
    warmup && `warm-up: ${warmup}`, `work: ${groups.join('; ')}`, cooldown && `cool-down: ${cooldown}`,
    spec.hrStop != null && `hrStop ${spec.hrStop}%`, full && spec.why && `why: ${flat(spec.why)}`,
  ], ' | ');
}

const workSteps = (spec) => {
  const before = (spec.warmup || []).length;
  return spec.groups.flatMap((g) => g.steps).map((x, k) => ({ ...x, at: before + k }));
};

// Session words already written in this part, so a repeat only names the
// first: cardio weeks are mostly the same session.
function once(seen, words, ref) {
  const same = seen.get(words);
  if (same) return `same as ${same}`;
  if (ref) seen.set(words, ref);
  return words;
}

// What their logs call dull, word for word: [{day, ref, words}].
function dullWords(logs) {
  return (logs || []).flatMap((l) => (l.note || '').split(/[.!?;,\n]|\bbut\b/i)
    .filter((w) => /\b(dull|bor(ed|es|ing)|tedious|hate[ds]?|can'?t stand)\b/i.test(w) && !/\b(not?|never|less)\b|n't (dull|bor)/i.test(w))
    .map((w) => ({ day: l.day, ref: l.ref, words: flat(w) })));
}

// The planned exercises those words are about, so the step itself says it:
// variant to what they wrote. "Goblet squats" is not every squat.
function dullSteps(input) {
  const said = dullWords(input.logs);
  const found = new Map();
  if (said.length === 0) return found;
  const names = new Map((input.menu || []).map((m) => [m.id, m.name]));
  const specs = (input.plan?.days || []).flatMap((d) => d.sessions.map((s) => s.spec).filter(Boolean));
  const variants = [...new Set(specs.flatMap((s) => workSteps(s).map((x) => x.variant)))];
  const singular = (w) => w.toLowerCase().replace(/([^s])s$/, '$1');
  for (const { day, words } of said) {
    const theirs = new Set(words.split(/[^a-z]+/i).map(singular));
    const hits = variants.flatMap((v) => {
      const name = (names.get(v) ?? v).split(/[^a-z]+/i).filter(Boolean).map(singular);
      return theirs.has(name.at(-1)) ? [[v, name.filter((w) => theirs.has(w)).length]] : [];
    });
    const most = Math.max(...hits.map(([, n]) => n));
    for (const [v, n] of hits) if (n === most) found.set(v, `they wrote on ${day} "${words}": leave it out of a week you write`);
  }
  return found;
}

// Each planned session with its steps; one written the same as an earlier
// one says so instead.
function planned(input, full) {
  const seen = new Map();
  // Only beside the steps in full, which come with the plan guide: on every
  // turn it had the coach swapping exercises nobody had asked about.
  const dull = full ? dullSteps(input) : null;
  return (input.plan?.days || []).flatMap((d) => d.sessions.map((s) => {
    const away = daysApart(input.now.date, d.date);
    const day = weekday(d.date) + (away === 0 ? ' (today)' : away === 1 ? ' (tomorrow)' : '');
    const head = `${s.ref} ${day} ${s.title} (${join([s.kind, s.minutes != null && `${s.minutes} min`, s.logged && 'logged already'], ', ')})`;
    if (!s.spec) return head;
    return `${head}: ${once(seen, specWords(s.spec, full, dull), s.ref)}`;
  }));
}

// ----------------------------------------------------------------- logs

function resultWords(log, full) {
  const sets = new Map();
  for (const r of log.results || []) sets.set(r.step, [...(sets.get(r.step) || []), r]);
  const did = (rs) => {
    const loads = [...new Set(rs.map((r) => r.kg).filter((kg) => kg != null))];
    const one = (r) => (r.seconds != null ? `${r.seconds} s` : `${r.reps ?? '?'}`) + (loads.length > 1 && r.kg != null ? `@${r.kg}` : '');
    return `did ${rs.map(one).join(', ')}${loads.length === 1 ? ` at ${loads[0]} kg` : ''}`;
  };
  if (!log.spec) return [...sets].map(([step, rs]) => `step ${step} ${did(rs)}`).join('; ');
  if (full) {
    return join([specWords(log.spec, true), [...sets].map(([step, rs]) => `step ${step} ${did(rs)}`).join('; ')], ' | ');
  }
  if (sets.size === 0) {
    const bare = (steps) => (steps || []).map(({ bounds: _b, ...x }) => x);
    return specWords({ warmup: bare(log.spec.warmup), groups: log.spec.groups.map((g) => ({ ...g, steps: bare(g.steps) })) });
  }
  return workSteps(log.spec).map(({ bounds: _b, ...x }) => join([stepWords(x, x.at), sets.has(x.at) && did(sets.get(x.at))], ': ')).join('; ');
}

// One log; [seen] (once) adds its steps.
function logWords(log, seen, full = false) {
  const f = log.feedback;
  const h = log.heart;
  return join([
    `${log.ref ?? log.day} ${weekday(log.day)} ${log.title} ${log.outcome}`,
    log.minutes != null && `${log.minutes} min`, log.makesUp && `makes up ${log.makesUp}`, log.effort != null && `effort ${log.effort}/20`,
    log.after && `after: ${log.after}`, log.nextDay && `next day: ${log.nextDay}`,
    h && join([
      `heart ${h.avgBpm} bpm mean, ${h.maxBpm} peak`,
      h.inMin != null && `${h.belowMin ?? 0} min below target, ${h.inMin} in, ${h.aboveMin ?? 0} above`,
    ], ', '),
    f && join([
      f.enjoy != null && `enjoyed ${f.enjoy}/5`, f.load && `load ${f.load}`, f.next && `wants ${f.next} next time`,
      f.steps?.length && `felt: ${f.steps.map((s) => `step ${s.step} ${s.feel}`).join(', ')}`,
      f.pain?.length && `pain in: ${f.pain.join(', ')}`, f.blockers?.length && `in the way: ${f.blockers.join(', ')}`,
    ], ', '),
    log.breaches?.length && `bounds broken: ${log.breaches.map((b) => `${b.kind} on step ${b.step}${b.value != null ? ` (${b.value})` : ''}, ${b.verdict} by ${b.by === 'coach' ? 'you' : 'the device'}`).join('; ')}`,
    log.note && `they wrote: "${flat(log.note)}"`,
    seen && (log.spec || log.results?.length) && `steps: ${once(seen, resultWords(log, full), log.ref)}`,
  ]);
}

const byDay = (list) => [...(list || [])].sort((a, b) => (a.day < b.day ? -1 : a.day > b.day ? 1 : 0));
const DETAILED_DAYS = 14;

// ------------------------------------------------------------ the parts

const pair = (p, now, before, unit = '') => p && join([
  p[now] != null && `${p[now]}${unit}`, p[before] != null && `was ${p[before]}${unit}`,
], ', ');
const series = (list, key = 'date', value = 'value') => (list || []).map((x) => `${x[key].slice(5)} ${x[value]}`).join(', ');
const mealWords = (m) => join([
  `${dated(m.day)}${m.time ? ` ${m.time}` : ''}: ${flat(m.text)}`, m.proteinG != null && `${m.proteinG} g protein`, m.kcal != null && `${m.kcal} kcal`,
], ', ');
const workoutWords = (w) => join([
  `${w.id} ${dated(w.date)}${w.time ? ` ${w.time}` : ''} ${w.activity} ${w.minutes} min`, w.km != null && `${w.km} km`, w.avgHr != null && `${w.avgHr} bpm mean`,
  w.planned ? 'a logged session' : 'outside the plan', w.credit && `credited: ${w.credit}${w.creditRef ? ` for ${w.creditRef}` : ''}`,
], ', ');

// The food log (coach-food-photos.md), its totals worked out by the device.
const HEADLINE = ['kcal', 'proteinG'];
const DRUGS = ['caffeineMg', 'alcoholG'];
const SUPPLEMENTS = ['creatineG'];
// A supplement's share of the day's energy says nothing of how much was taken.
const partly = (d) => new Set(d.partial ? KEYS : Object.keys(d.known || {}).filter((k) => !SUPPLEMENTS.includes(k)));
const foodDay = (d, keys) => `${dated(d.date)}: ${nutrientWords(d.totals, keys, partly(d)) || 'nothing logged'}${d.partial ? `, which ${LEAVES_OUT}` : ''}`;
const itemWords = (i) => {
  const figures = join([i.tap && 'tapped', i.est && 'estimate', nutrientWords(i, [...HEADLINE, ...DRUGS, ...SUPPLEMENTS])], ', ');
  return `${i.amount} ${i.unit} ${flat(i.name)}${figures ? ` (${figures})` : ''}`;
};
const loggedWords = (m) => `${m.id} ${dated(m.day)}${m.time ? ` ${m.time}` : ''} "${flat(m.text)}"${m.items.length ? `: ${m.items.map(itemWords).join(', ')}` : ''}`;
// [from]: a batch's ingredients too.
const savedWords = (f, keys, from = false) => (f.batch == null ? `${join([
  `${flat(f.name)}${f.brand ? ` (${flat(f.brand)})` : ''}, per 100 ${f.unit}: ${nutrientWords(f.per100, keys) || 'no figures'}`,
  f.serving != null && `serving ${f.serving} ${f.unit}`, f.pack != null && `pack ${f.pack} ${f.unit}`, f.source === 'estimate' && 'estimate',
], ', ')}` : join([
  f.batch.madeG != null
    ? `${flat(f.name)}, a batch they cooked, per 100 g: ${nutrientWords(f.per100, keys) || 'no figures'}, made ${f.batch.madeG} g${f.batch.servings != null ? ` in ${f.batch.servings} servings of ${f.serving} g` : ''}`
    : `${flat(f.name)}, a batch they cooked, per serving: ${nutrientWords(f.per100, keys) || 'no figures'}, made ${f.batch.servings} servings, weight not known (log by serving or pack)`,
  f.source === 'estimate' && 'estimate',
  from && (f.batch.items?.length ?? 0) > 0 && `from ${f.batch.items.map((i) => `${i.amount} ${i.unit} ${flat(i.name)}`).join('; ')}`,
], ', '));

// [meals] in one line's figures: what is eaten, and caffeine, alcohol and
// creatine where there is any.
function sumWords(meals) {
  const { sum, known } = totalsOf(meals.flatMap((m) => m.items));
  return nutrientWords(sum, [...HEADLINE, ...[...DRUGS, ...SUPPLEMENTS].filter((k) => sum[k] > 0)], new Set(HEADLINE.filter((k) => known[k] < 1)));
}

const MAX_FRESH = 12;

// What was logged since the coach last spoke. Its title carries the rule, so
// that a turn with nothing new holds no word of it. The day's total only when
// they ask how they are doing, where these lines alone were taken for the day:
// on every turn it had the coach talk of protein when they moved a run (trial,
// 2026-12-10). [ids]: the turn is about food, where a meal may need correcting
// and the day is shown below.
function freshWords(input, ids) {
  const fresh = freshMeals(input);
  const shown = fresh.slice(-MAX_FRESH);
  const rest = fresh.slice(0, -MAX_FRESH);
  const before = input.food?.meals.filter((m) => m.day === input.now.date && !shown.includes(m)).map((m) => flat(m.text)) ?? [];
  const today = !ids && shown.some((m) => m.day === input.now.date);
  const when = (m) => join([m.day === input.now.date ? 'today' : dated(m.day), m.time], ' ');
  return block('In their food log since you last spoke: part of what they had, counted already (look_up meals has whole days). Background, not ' +
    'news: leave it out of your message unless it changes what you are telling them anyway, and never reproach them for it', [
    rest.length > 0 && `${rest.length} more before these: ${sumWords(rest) || 'no figures'}`,
    ...shown.map((m) => join([
      `${ids ? `${m.id} ` : ''}${when(m)} ${m.items.length ? m.items.map((i) => `${i.amount} ${i.unit} ${flat(i.name)}`).join(' + ') : flat(m.text)}`,
      m.items.some((i) => i.tap) && 'tapped', sumWords([m]),
    ], ', ')),
    today && (DAY_TALK.test(input.text ?? '') ? `All of today${before.length ? `, with ${before.join(' and ')} before these` : ''}: ${foodDay(input.food.today, [...HEADLINE, ...SUPPLEMENTS])}`
      : input.food.today.partial && `Today's log ${LEAVES_OUT}.`),
  ]);
}

// What the brief leaves out: {holds (for look_up's description, so never
// varying), title, words(input): the part, or null when there is none}.
const PARTS = {
  sessions: {
    holds: 'the planned sessions in full, with rests, bounds, warm-up moves, cues and whys',
    title: 'The planned sessions in full',
    words: (r) => block(PARTS.sessions.title, planned(r, true)),
  },
  logs: {
    holds: 'every logged session of the last 28 days in full',
    title: 'Every log of the last 28 days in full',
    words: (r) => {
      const seen = new Map();
      return block(PARTS.logs.title, byDay(r.logs).map((l) => logWords(l, seen, true)));
    },
  },
  intake: {
    holds: 'every intake question in its full wording, with the answer or that they skipped it',
    title: 'The intake, question by question',
    words: (r) => block(PARTS.intake.title, (r.intake?.answers || []).map((a) => `${a.id}${a.at ? ` (${join([a.at, a.stale && 'out of date'], ', ')})` : ''} "${flat(a.q ?? '')}" ${a.a != null && !a.skipped ? flat(a.a) : '(skipped)'}`)),
  },
  meals: {
    holds: 'every recent meal they logged',
    title: 'Recent meals',
    words: (r) => join([
      block(PARTS.meals.title, [...byDay(r.meals?.recent).map(mealWords), ...(r.food?.meals || []).map(loggedWords)]),
      r.food && block('Totals by day', [...r.food.days.map((d) => foodDay(d, LABEL)), foodDay(r.food.today, KEYS)]),
      block('Saved foods, the main figures of each (its vitamins and minerals are saved too, and not shown)', (r.food?.foods || []).map((f) => savedWords(f, LABEL, true))),
    ], '\n\n') || null,
  },
  health: {
    holds: 'daily steps and workout minutes for two weeks, and weekly mean weight for twelve',
    title: 'Health, day by day',
    words: (r) => r.health && block(PARTS.health.title, [
      r.health.steps?.length && `Steps: ${series(r.health.steps)}`,
      r.health.workoutMinutes?.length && `Workout minutes: ${series(r.health.workoutMinutes)}`,
      r.health.bodyKg?.length && `Weekly mean weight in kg, by the week's Monday: ${series(r.health.bodyKg, 'weekStart', 'meanKg')}`,
    ]),
  },
  habits: {
    holds: 'each habit\'s daily totals for 28 days',
    title: 'Habits, daily totals',
    words: (r) => block(PARTS.habits.title, (r.habits || []).map((h) => `${h.name}${h.unit ? ` (${h.unit})` : ''}: ${series(h.days, 'date', 'total')}`)),
  },
  kitchen: {
    holds: 'what is in their kitchen, with ids for kitchen_use, and their meal plans day by day with ingredients; in a household, what the partner shares and the last 48 hours of uses; the children they cook for',
    title: 'Their kitchen and meal plans',
    words: (r) => {
      const view = kitchenView(r);
      return view ? join([householdWords(view), dependentsWords(view), kitchenItemsWords(view), plansWords(view)], '\n\n') || null : null;
    },
  },
  workouts: {
    holds: 'every workout Health recorded lately, with its id for credit_workout',
    title: 'Workouts Health recorded',
    words: (r) => block(PARTS.workouts.title, (r.workouts || []).map(workoutWords)),
  },
};

// The parts this request has something in.
const lookUps = (input) => Object.keys(PARTS).filter((k) => PARTS[k].words(input) != null);

// ------------------------------------------------------------- the brief

const LOAD_NAMES = { db: 'one dumbbell [db]', db2: 'one in each hand [db2]', kb: 'a kettlebell [kb]' };

function menuWords(menu) {
  const line = (cls) => {
    const items = menu.filter((m) => m.class === cls).map((m) => {
      const tags = join([m.load, m.perSide && 'each side', m.needs?.includes('gym') && 'gym'], ', ');
      return m.id + (tags ? ` [${tags}]` : '');
    });
    return items.length ? `${cls}: ${items.join(', ')}` : null;
  };
  return block('The menu: every exercise their kit allows, by id', ['strength', 'cardio', 'mobility'].map(line));
}

function intakeWords(intake) {
  if (intake == null) return null;
  const answers = intake.answers || [];
  const bySection = new Map();
  for (const a of answers.filter((x) => x.a != null && !x.skipped)) {
    const [section, key] = /^[a-z]+\.\w+$/i.test(a.id) ? a.id.split('.') : [a.section, `${a.id} "${flat(a.q ?? a.id)}"`];
    const when = join([a.at, a.stale && 'out of date'], ', ');
    bySection.set(section, [...(bySection.get(section) || []), `${key}${when ? ` (${when})` : ''}: ${flat(a.a)}`]);
  }
  const skipped = answers.filter((x) => x.skipped).map((x) => x.id);
  const open = (intake.coachQuestions || []).filter((q) => q.state === 'open').map((q) => `"${flat(q.q)}"`);
  const dated = answers.some((x) => x.at != null);
  return block(`Their intake, answer by answer (an id is section.name; push is out of 10${dated ? '; the date each was given' : ''})`, [
    ...[...bySection].map(([section, list]) => `${section}. ${list.join(' | ')}`),
    skipped.length && `Skipped: ${skipped.join(', ')}`,
    open.length && `Your questions still open: ${open.join(', ')}`,
    intake.finished === false && 'They have not finished the intake.',
    intake.reaskDue && 'It is a while since they answered: what may have changed is worth asking again.',
  ]);
}

// The meal guide the app shows them. A newer app sends each item with the
// reasons it gives (coach-contract.md, `meals.items`); an older one its
// sentences alone.
function mealGuideWords(meals) {
  const items = meals?.items;
  if (!items?.length) return block('Their meal guide', (meals?.guide || []).map(flat));
  return block('Their meal guide, as the app shows it: each item, then the reason it gives them with their own figures, what it does, what it won\'t do, and how strong the evidence is', items.map((i) => join([
    flat(i.text), i.why && `Why: ${flat(i.why)}`, i.does && `Does: ${flat(i.does)}`,
    i.wont && `Won't: ${flat(i.wont)}`, i.evidence && `Evidence: ${flat(i.evidence)}`,
  ], ' ')));
}

// Who they are: the part that stays the same from message to message.
function person(input) {
  const p = input.profile || {};
  return join([
    input.profile == null && 'Train is not set up: they have no training plan, programme, kit or sessions, and nothing ' +
      'of their training is shared. Answer what they ask; any call that changes sessions, the block or the ledger, ' +
      'or plans meals, is refused. If training comes up, you may suggest they set up Train in the app.',
    block('The person', [
      join([
        p.age != null && `${p.age} years old`, p.bodyKg != null && `${p.bodyKg} kg`, p.restingHr != null && `resting heart rate ${p.restingHr}`,
        p.weekdays?.length && `trains ${p.weekdays.join(', ')}${p.time ? ` at ${p.time}` : ''}`, p.cardio && `cardio: ${p.cardio}`,
        p.kit?.length && `kit: ${p.kit.join(', ')}`, p.week != null && `week ${p.week}${p.weeks != null ? ` of ${p.weeks}` : ''} of the programme`,
      ], ', '),
      p.loads && `Loads they can set, kg: ${Object.entries(p.loads).map(([k, l]) => `${LOAD_NAMES[k]}: ${l.join(', ') || 'none'}`).join('; ')}`,
    ]),
    intakeWords(input.intake),
    mealGuideWords(input.meals),
    menuWords(input.menu || []),
  ], '\n\n');
}

function planWords(input) {
  const plan = input.plan;
  if (plan == null) return null;
  const days = plan.days || [];
  return join([
    block('The plan, next 14 days (steps numbered as adjust_dose counts them)', [
      plan.weekStarts?.length && `Weeks set_week can write: ${plan.weekStarts.join(' and ')}`,
      plan.authored && `Written by you: this week ${plan.authored.thisWeek ? 'yes' : 'no'}, next week ${plan.authored.nextWeek ? 'yes' : 'no'}; the rest is the programme's table`,
      plan.lighterWeek && 'This is a lighter week.',
      ...planned(input, false),
    ]),
    plan.readiness && plan.readiness !== 'go' && (plan.runsPlan
      ? `Readiness today: ${plan.readiness}. It no longer eases the sessions you wrote: today's is your call. Change it or keep it, and say which.`
      : `Readiness today: ${plan.readiness}; the app eases today's session by itself.`),
    plan.readiness === 'go' && 'Readiness today: go.',
    days.length > 0 && `Nothing is planned on: ${days.filter((d) => d.sessions.length === 0).map((d) => dated(d.date)).join(', ') || 'no day'}`,
  ], '\n');
}

function calendarWords(input) {
  if (input.calendar == null) return null;
  const days = new Map();
  for (const b of [...input.calendar.busy].sort((x, y) => (x.start < y.start ? -1 : 1))) {
    const day = b.start.slice(0, 10);
    const end = b.end.slice(0, 10) === day ? b.end.slice(11) : b.end.replace('T', ' ');
    const spans = days.get(day) || [];
    const last = spans.at(-1);
    if (last && last[1].length === 5 && b.start.slice(11) <= last[1]) {
      if (end.length > 5 || end > last[1]) last[1] = end;
    } else {
      spans.push([b.start.slice(11), end]);
    }
    days.set(day, spans);
  }
  return block('Their calendar, when they are busy (free otherwise; place sessions outside these)',
    days.size ? [...days].map(([d, spans]) => `${dated(d)}: ${spans.map((s) => s.join('-')).join(', ')}`) : ['Nothing in the next two weeks.']);
}

function ledgerWords(ledger) {
  const weeks = new Map();
  for (const e of ledger || []) {
    const week = monday(e.ref.slice(0, 10));
    weeks.set(week, [...(weeks.get(week) || []), `${weekday(e.ref.slice(0, 10))} ${e.ref}${e.title ? ` ${e.title}` : ''}: ${e.status}${e.why ? ` ("${flat(e.why)}")` : ''}`]);
  }
  return block('The ledger: what was scheduled and what became of it, by week', [...weeks].sort().map(([w, l]) => `Week of ${w}. ${l.join('; ')}`));
}

function healthWords(h) {
  if (h == null) return null;
  const mean = (list) => (list?.length ? Math.round(list.reduce((n, x) => n + x.value, 0) / list.length) : null);
  const kg = h.bodyKg || [];
  return block('Health, this week against last', [join([
    h.hrvMs && `HRV ${pair(h.hrvMs, 'thisWeek', 'lastWeek', ' ms')}`, h.restingHr && `resting heart rate ${pair(h.restingHr, 'thisWeek', 'lastWeek')}`,
    h.sleepHours && `sleep ${pair(h.sleepHours, 'thisWeek', 'lastWeek', ' h')}`,
    h.vo2Max && `VO2 max ${pair(h.vo2Max, 'last4Weeks', 'previous4Weeks')} (four weeks against the four before)`,
    h.steps?.length && `${mean(h.steps)} steps a day over two weeks`,
    kg.length > 1 && `weight ${kg[0].meanKg} kg in the week of ${kg[0].weekStart}, ${kg.at(-1).meanKg} kg in the week of ${kg.at(-1).weekStart}`,
  ])]);
}

// What they spent on food shopping, by week (train7).
function spendWords(spend) {
  if (spend == null) return null;
  return block(`Food shopping spend in ${spend.currency}, background for meal plans and shopping; never reproach them for it`, [
    spend.weeks.length > 0 && `By the week's Monday: ${series(spend.weeks, 'weekStart', 'total')}`,
    spend.thisWeek != null && `This week so far: ${spend.thisWeek}`,
    spend.budget != null && `Their weekly budget: ${spend.budget}`,
  ]);
}

// Weigh-ins they logged and body fat, always an estimate (training.md,
// "Weigh-ins").
function bodyWords(body, today) {
  if (body == null) return null;
  const tape = (w) => join([w.waistCm != null && `waist ${w.waistCm}`, w.neckCm != null && `neck ${w.neckCm}`, w.hipsCm != null && `hips ${w.hipsCm}`], ', ');
  const weighIns = body.weighIns || [];
  const last = weighIns[0];
  const METHOD = {
    tape: 'from a tape measure by the US Navy formula, within about 3 to 4 points of a lab test',
    scale: 'from a scale through Health, which moves with how much water they hold',
  };
  return join([
    block('Their weigh-ins, newest first (log_weight adds one)', weighIns.map((w) =>
      `${dated(w.at.slice(0, 10))} ${w.at.slice(11)}: ${w.kg} kg${tape(w) ? ` (${tape(w)} cm)` : ''}`)) ?? 'Their weigh-ins: none logged yet.',
    last && `Last weighed ${dated(last.at.slice(0, 10))}, ${daysApart(last.at.slice(0, 10), today)} days ago.`,
    body.weeks?.length && `Weekly mean of their weigh-ins in kg, by the week's Monday: ${series(body.weeks, 'weekStart', 'meanKg')}`,
    block('Body fat, estimates only (never call one a measurement, never a figure from a photo)', (body.fat || []).map((f) =>
      `about ${f.pct}% on ${dated(f.date)}, ${METHOD[f.method]}`)),
  ], '\n');
}

function habitWords(input) {
  const today = input.now.date;
  const total = (h, from, to) => Math.round(h.days.filter((d) => {
    const ago = daysApart(d.date, today);
    return ago >= from && ago < to;
  }).reduce((n, d) => n + d.total, 0) * 10) / 10;
  return block('Habits they log, last 7 days against the 7 before', (input.habits || []).map((h) =>
    `${h.name}: ${total(h, 0, 7)}, was ${total(h, 7, 14)}${h.unit ? ` (${h.unit})` : ''}`));
}

// Each day's mood as the app summed it: never a log's time or what it was
// about.
function moodWords(input) {
  if (input.mood == null) return null;
  const day = (d) => join([
    `${d.logs} ${d.logs === 1 ? 'log' : 'logs'}`,
    d.pleasantness != null && `pleasantness ${d.pleasantness}`,
    d.energy != null && `energy ${d.energy}`,
    d.words.length > 0 && `most picked: ${d.words.join(', ')}`,
    `${Math.round(d.prompted * 100)}% asked for by the app`,
  ], ', ');
  return block('How they felt, the days they logged a mood in the last 14 (pleasantness and energy run -1 to 1, ' +
    'worked out from the feeling words they picked; logs the app asked for are the fairer sample, since people log ' +
    'on their own at chosen moments; this is how they felt, not what caused it)',
    input.mood.days.map((d) => `${dated(d.date)}: ${day(d)}`)) ?? 'How they felt: no mood logged in the last 14 days.';
}

function statsWords(s) {
  if (s == null) return null;
  return block('Standing', [join([
    s.points != null && `${s.points} of 1000${s.level ? `, ${s.level}` : ''}${s.changeThisWeek != null ? `, ${s.changeThisWeek >= 0 ? '+' : ''}${s.changeThisWeek} this week` : ''}`,
    s.streak != null && `streak ${s.streak} weeks${s.longestStreak != null ? `, longest ${s.longestStreak}` : ''}`,
    s.sessionsThisWeek != null && `sessions this week ${s.sessionsThisWeek}, last week ${s.sessionsLastWeek ?? '?'}`,
    s.minutesThisWeek != null && `minutes this week ${s.minutesThisWeek}, last week ${s.minutesLastWeek ?? '?'}`,
    s.doneShare4Weeks != null && `${Math.round(s.doneShare4Weeks * 100)}% of sessions done in four weeks`,
    s.owed != null && `${s.owed} owed`, s.moves14Days != null && `${s.moves14Days} moved in 14 days`,
    s.medals14Days?.length && `medals in 14 days: ${s.medals14Days.join(', ')}`,
    s.nextMedals?.length && `next medals: ${s.nextMedals.map((m) => `${m.title ?? m.id}${m.progress ? ` (${m.progress})` : ''}`).join(', ')}`,
  ])]);
}

function recordWords(r) {
  if (r == null) return null;
  return block('What you have given them', [
    r.verdicts?.length && `Verdicts: ${r.verdicts.map((v) => `week of ${v.week} ${v.grade}`).join(', ')}`,
    r.commendations?.length && `Commendations: ${r.commendations.join('; ')}`,
    r.purchases?.length && `Suggested buys: ${r.purchases.map((p) => `${p.item} (${p.status ?? 'open'})`).join(', ')}`,
    r.checkIns?.length && `Check-ins set: ${r.checkIns.map((c) => `${c.at} ${c.topic}`).join(', ')}`,
  ]);
}

function blockWords(b) {
  if (b == null) return 'Training block: none set.';
  return block(`Training block: ${b.weeks} weeks from ${b.start}${b.week != null ? `, now week ${b.week}` : ''}${b.goal ? `. ${flat(b.goal)}` : ''}`, [
    b.phases?.length && `Phases: ${b.phases.map((p) => `${p.name}, ${p.weeks} weeks${p.focus ? ` (${flat(p.focus)})` : ''}`).join('; ')}`,
    b.retests?.length && `Re-tests: ${b.retests.map((t) => `${t.id} "${t.title}" on ${dated(t.day)} in ${t.measure}, ${t.result != null ? `result ${t.result}` : t.placed ? 'placed in the plan' : 'not yet in the plan'}`).join('; ')}`,
    b.results?.length && `Results so far: ${b.results.map((t) => `${t.title} ${t.day}: ${t.value} ${t.measure}`).join('; ')}`,
  ]) ?? `Training block: ${b.weeks ?? '?'} weeks.`;
}

// Where things stand: changes when something is logged or changed, not
// from one message to the next.
function state(input) {
  const today = input.now.date;
  const seen = new Map();
  const logs = byDay(input.logs);
  const recent = logs.filter((l) => daysApart(l.day, today) <= DETAILED_DAYS);
  const older = logs.filter((l) => !recent.includes(l));
  const meals = byDay(input.meals?.recent).filter((m) => daysApart(m.day, today) <= 1);
  const workouts = (input.workouts || []).filter((w) => !w.planned && w.credit == null);
  const absent = [
    ['Health figures', input.health ?? input.workouts], ['habits', input.habits], ['what Insights found', input.findings], ['calendar', input.calendar],
    ...(train11(input) ? [['mood', input.mood]] : []),
  ].filter(([, v]) => v == null).map(([k]) => k);
  const parts = lookUps(input);
  return join([
    block('Your memory of them', (input.memory || []).map((m) => `${m.id} [${m.topic}${m.at ? `, ${m.at}` : ''}] ${flat(m.note)}`)) ?? 'Your memory of them: nothing yet.',
    input.profile == null ? null : blockWords(input.block),
    planWords(input),
    calendarWords(input),
    block('Logged, last 14 days, oldest first', recent.map((l) => logWords(l, seen))) ?? 'Logged in the last 14 days: nothing.',
    block('Logged before that', older.map((l) => logWords(l))),
    ledgerWords(input.ledger),
    block('Commitments they made', (input.commitments || []).map((c) =>
      `${c.id} ${flat(c.what)}: ${c.have ?? 0} of ${c.target} ${c.measure} by ${dated(c.by)}, ${c.status}`)),
    statsWords(input.stats),
    recordWords(input.records),
    block('Meals, yesterday and today', meals.map(mealWords)),
    healthWords(input.health),
    bodyWords(input.body, today),
    kitchenBrief(kitchenView(input), today),
    spendWords(input.spend),
    block('Workouts outside the plan, not yet credited', workouts.map(workoutWords)),
    habitWords(input),
    moodWords(input),
    block('What Insights found in their own data (associations: use them plainly, never as more than they say)',
      (input.findings || []).map((f) => `${f.statement ? flat(f.statement) : `${f.habit} and ${f.outcome}: ${f.effect}${f.unit ? ` ${f.unit}` : ''}`} (95% interval ${f.low} to ${f.high}, p ${f.pValue}${f.days != null ? `, ${f.days} days` : ''})`)),
    absent.length > 0 && `Not shared with you: ${absent.join(', ')}.`,
    parts.length > 0 && `This is the short form. look_up has the rest: ${parts.join(', ')}.`,
  ], '\n\n');
}

// ---------------------------------------------------------- this turn

function liveWords(live) {
  if (live == null) return null;
  const { hr, breach } = live;
  const share = (bpm) => (hr?.max ? ` (${Math.round((bpm / hr.max) * 100)}% of max)` : '');
  const bpm = breach != null && breach.kind.startsWith('hr');
  const unit = bpm ? ' bpm' : breach?.kind.startsWith('kg') ? ' kg' : ' reps';
  const value = (v) => `${v}${unit}${bpm ? share(v) : ''}`;
  return block(`Mid-session: ${live.ref} ${live.spec.title}, under way now`, [
    specWords(live.spec, true),
    join([
      `On step ${live.step}${live.variant ? ` (${live.variant})` : ''}`, live.round != null && `round ${live.round}${live.rounds != null ? ` of ${live.rounds}` : ''}`,
      live.set != null && `set ${live.set}${typeof live.sets === 'number' ? ` of ${live.sets}` : ''}`, live.side != null && `side ${live.side}`,
      live.state, live.elapsedSec != null && `${Math.round(live.elapsedSec / 60)} min in`,
    ], ', '),
    live.done?.length && `Sets done: ${live.done.map((d) => `step ${d.step}: ${d.sets}`).join(', ')}`,
    Array.isArray(live.sets) && live.sets.length > 0 && `Sets confirmed: ${live.sets.map((s) => join([
      `step ${s.step}`, s.reps != null && `${s.reps} reps`, s.seconds != null && `${s.seconds} s`, s.kg != null && `at ${s.kg} kg`,
    ], ' ')).join('; ')}`,
    hr && `Heart rate, bpm: ${join([
      hr.now != null && `now ${hr.now}${share(hr.now)}`, hr.mean30 != null && `mean of 30 s ${hr.mean30}`, hr.peak != null && `peak ${hr.peak}${share(hr.peak)}`,
      hr.max != null && `their HRmax ${hr.max}`,
    ], ', ')}${hr.series?.length ? `. One reading per 10 s, oldest first: ${hr.series.join(' ')}` : ''}`,
    breach && `The breach: ${breach.kind} on step ${breach.step}, measured ${value(breach.value)}, ${join([
      breach.low != null && `low bound ${value(breach.low)}`, breach.high != null && `high bound ${value(breach.high)}`,
    ], ', ') || 'no range given'}; breach number ${breach.count} this session`,
  ]);
}

function foodWords(input) {
  const { food } = input;
  const above = freshMeals(input).slice(-MAX_FRESH);
  if (food == null) return 'Their food log could not be read for this turn: what they ate and their saved foods are missing.';
  return join([
    block('What they ate, kcal and protein (look_up meals has every figure)', [
      ...food.days.map((d) => foodDay(d, HEADLINE)), `${foodDay(food.today, [...LABEL, ...SUPPLEMENTS])} so far today`,
    ]),
    block(`${above.length ? 'Other meals' : 'Meals'} logged yesterday and today, by id`, food.meals.filter((m) => daysApart(m.day, input.now.date) <= 1 && !above.includes(m)).map(loggedWords)),
    block('Their saved foods, the last used first', food.foods.map((f) => savedWords(f, HEADLINE))),
  ], '\n\n');
}

function albumWords(input) {
  const here = (input.photos || []).map((p) => p.id);
  return block('Their photo album, oldest first', (input.album || []).filter((p) => !here.includes(p.id)).map((p) =>
    `${p.id} ${dated(p.day)}${p.kind ? `, ${p.kind}` : ''}${p.note ? `: ${flat(p.note)}` : ''}`));
}

function photoWords(input) {
  const ids = (input.photos || []).map((p) => p.id);
  const fresh = newPhotos(input);
  return join([
    fresh.length > 0 && `New photos with this turn, above: ${fresh.join(', ')}.`,
    input.again && `You asked to see photos from their album again. ${ids.length > fresh.length
      ? `Above: ${ids.filter((id) => !fresh.includes(id)).join(', ')}. Any other could not be opened.` : 'None could be opened.'}`,
  ], ' ');
}

// After a session: what they reported that this reply has to take up.
function owedAnswers(input) {
  if (![...input.triggers, input.retryOf].includes('afterSession')) return null;
  const log = byDay(input.logs).filter((l) => l.day <= input.now.date).at(-1);
  if (log == null) return null;
  const f = log.feedback;
  return block(`Just logged: ${log.ref ?? log.day} ${log.title}. They reported this, and your message answers every line of it by name`, [
    ...(f?.pain || []).map((p) => `pain in the ${p}`),
    ...(f?.blockers || []).map((b) => `${b} got in the way: say what you change for it, or ask the one question that would let you`),
    ...(log.breaches || []).map((b) => `a bound broke: ${b.kind} on step ${b.step}${b.value != null ? `, at ${b.value}` : ''}`),
    ...dullWords([log]).map((d) => `"${d.words}"`),
  ]);
}

const TURN_WORDS = {
  message: 'they wrote to you',
  afterSession: 'a session has just been logged: the debrief',
  weekStart: 'a week is starting: plan it',
  verdictDue: 'the weekly verdict is due',
  quiet: 'they have gone quiet',
  checkIn: 'the check-in you set is due',
  intakeDone: 'they have finished the intake: plan from it',
  breach: 'a session bound has broken and the player is paused',
};

function turn(input) {
  const said = input.text != null ? input.text.trim() : null;
  const turns = [...input.triggers, input.retryOf];
  let chat = input.chat || [];
  const last = chat.at(-1);
  // A photo message ends in a line of its photos' ids, which this turn names.
  const before = last?.role === 'person' ? last.text.replace(hasPhotos(input) ? /\n?\[Photos: [^\]]*\]$/ : '', '').trim() : null;
  if (before != null && before === (said ?? '')) chat = chat.slice(0, -1);
  const who = { person: 'them', coach: 'you', event: 'event' };
  const triggers = input.triggers.map((t) => (t === 'retry'
    ? `your last try at this failed; again: ${TURN_WORDS[input.retryOf] ?? input.retryOf}` : TURN_WORDS[t]));
  return join([
    !(input.caps || []).includes('train2') && 'Their app is an older one. It takes no kg, moves, bounds, hrStop or decide: leave those out, whatever the guides ' +
      'say, keep sessions to 150 minutes and timed steps to 7200 s, and say a load or a range in words if it matters.',
    block('The conversation so far', chat.map((c) => `[${join([c.at, who[c.role]], ' ')}] ${flat(c.text)}`)),
    block('Applied last turn', (input.applied || []).map((a) => `${a.type}${a.summary ? `: ${flat(a.summary)}` : ''}`)),
    block('Refused last turn, so it did not happen', (input.refused || []).map((a) => `${a.type}: ${a.reason}`)),
    !turns.includes('breach') && input.live == null && freshWords(input, aboutFood(input)),
    aboutFood(input) && foodWords(input),
    (aboutPhotos(input) || aboutFood(input)) && albumWords(input),
    liveWords(input.live),
    `Now: ${input.now.weekday} ${input.now.date}, ${input.now.time}`,
    `This turn: ${triggers.join('; ')}${input.checkInTopic ? ` (about: ${input.checkInTopic})` : ''}`,
    photoWords(input),
    owedAnswers(input),
    said && `They say:\n${said}`,
  ], '\n\n');
}

module.exports = { PARTS, aboutFood, aboutPhotos, albumWords, hasPhotos, lookUps, newPhotos, person, state, train3, train4, train5, train6, train7, train8, train9, train10, train11, turn, withChildren };
