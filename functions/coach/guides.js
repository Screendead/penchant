'use strict';

// What the coach can open (docs/fitness/coach-contract.md, "The system
// prompt"). The system prompt is core.md and one line a guide; a guide's
// rules, evidence and request data reach the model only when the turn calls
// for them: put in the first user message (preload) or fetched with the
// tools below.
//
// To add a guide: write guides/<name>.md and add its entry to GUIDES.
// - when: completes "open it ..." in the prompt's index. It is part of the
//   cached prefix, so it never varies.
// - sections: evidence section ids (evidenceIndex), or a function of the
//   request that gives them.
// - data: parts of the request it brings, by their names in brief.js's PARTS.
// - triggers: the turns it comes with unasked.
// - applies: for any other turn, whether this request needs it at once.
// - plans: whether this person's plan is bound by it, so that it comes with
//   the plan guide however that arrives.
// - asked: words of theirs that all but always lead to it, which saves the
//   call that would open it. A miss costs only that call. `about` is the same
//   for the whole request, and its guide comes without evidence and data,
//   which logging a meal does not need, until it is opened. `named` is as
//   `asked`, from the request (a saved batch their words name).
// An app without train3 (photos and food) has GUIDES, one with it GUIDES3, one
// with train4 (meals it did not hear of from the coach) GUIDES4, one with
// train5 (supplements) GUIDES5, one with train7 too (the kitchen and the
// week's meals) GUIDES7, one with train8 too (a household's) GUIDES8: each is
// a cached prefix of its own.
// A guide whose tools grow the tool list past about 10k tokens can bring its
// own: mark them defer_loading: true in TOOLS and add a tool_reference block
// for each to open_guide's tool_result.

const fs = require('node:fs');
const path = require('node:path');

const { PARTS, aboutFood, aboutPhotos, albumWords, lookUps, train3, train4, train5, train7, train8, train10, withChildren } = require('./brief.js');

const read = (...p) => fs.readFileSync(path.join(__dirname, ...p), 'utf8').trim();

// ------------------------------------------------------------ the request

const PLAN_TURNS = ['weekStart', 'intakeDone'];
const turnOf = (input) => [...input.triggers, input.retryOf];
const isTurn = (input, names) => turnOf(input).some((t) => names.includes(t));

function answer(input, id) {
  const found = (input.intake?.answers || []).find((a) => a.id === id);
  return found && !found.skipped && typeof found.a === 'string' ? found.a.trim() : '';
}

const said = (input, id) => !/^(|no|none|nothing|n\/a)[.!]?$/i.test(answer(input, id));
const pregnant = (input) => /pregnant|trimester/i.test(answer(input, 'body.pregnancy'));
const newBaby = (input) => /baby/i.test(answer(input, 'body.pregnancy'));
const menopause = (input) => /^(going through|past)/i.test(answer(input, 'body.menopause'));
const hrMeds = (input) => /^yes/i.test(answer(input, 'health.hrMeds'));
const hurt = (input) => (input.logs || []).some((l) => l.day === input.now.date &&
  ((l.feedback?.pain || []).length > 0 || (l.feedback?.steps || []).some((s) => s.feel === 'pain')));

// -------------------------------------------------------------- the guides

const GUIDES = {
  plan: {
    when: 'before any set_week, and before setting bounds',
    sections: (input) => [
      '4.4', 'default-bounds', '2.rules', '10.6', '1.3.rules',
      ...(input.profile?.age >= 45 || menopause(input) || /health|able/i.test(answer(input, 'goals.look') + answer(input, 'goals.more'))
        ? ['9.5'] : []),
    ],
    data: ['sessions'],
    triggers: PLAN_TURNS,
    asked: /\b(plan|set|write|rewrite|build|redo)\b[^.?!]*\b(weeks?|block|month)\b/i,
  },
  blocks: {
    when: 'before set_block or record_retest, and when they name an event or a target with a date',
    sections: ['10.6'],
    triggers: PLAN_TURNS,
    asked: /\b(training block|proper block|race|marathon|time trial|timed|re-?test)\b/i,
  },
  live: {
    when: 'when they talk to you in the middle of a session (it comes with the brief)',
    sections: ['strength', 'signs-that-end-a-session-at-once', '13.2'],
    applies: (input) => input.live != null && input.live.breach == null,
  },
  breach: {
    when: 'when a session bound has broken (it comes with the brief)',
    sections: [
      'reading-a-bound', 'default-bounds', 'strength', 'what-the-coach-does-on-a-breach',
      'signs-that-end-a-session-at-once',
    ],
    triggers: ['breach'],
  },
  debrief: {
    when: 'when a session has just been logged (it comes with the brief)',
    sections: ['4.4', 'default-bounds'],
    triggers: ['afterSession'],
  },
  'week-review': {
    when: 'before weekly_verdict or commend, and to look back over weeks',
    sections: ['7.3'],
    data: ['health', 'habits', 'workouts'],
    triggers: ['verdictDue'],
  },
  food: {
    when: 'to answer about food, weight, drink or supplements beyond judging one meal, and to change how they eat',
    sections: ['6.3'],
    data: ['health', 'meals'],
  },
  buying: {
    when: 'before suggest_purchase, and when they ask what to buy',
    searches: true,
    asked: /\b(buy|buying|purchase|worth getting|gym membership)\b/i,
  },
  body: {
    when: 'before planning for pregnancy, a baby in the last year, the cycle, the menopause, a medicine or a condition',
    sections: (input) => {
      const ids = [
        ...(pregnant(input) ? ['12.1', '12.2', '12.4'] : []),
        ...(newBaby(input) ? ['12.2', '12.3', '12.4'] : []),
        ...(menopause(input) ? ['9.3', '9.5'] : []),
        ...(hrMeds(input) ? ['2.rules'] : []),
        ...(said(input, 'health.conditions') ? ['9.4', '9.5'] : []),
        ...(said(input, 'body.cycle') || menopause(input) ? ['11.2'] : []),
      ];
      return ids.length ? ids : ['9.5', '11.2'];
    },
    // These bind every change to a session, so they never wait to be asked for.
    applies: (input) => pregnant(input) || newBaby(input) || hrMeds(input),
    plans: (input) => menopause(input) || said(input, 'health.conditions'),
  },
  pain: {
    when: 'when something hurts or an injury limits the plan, beyond one swap',
    sections: ['13.2'],
    applies: hurt,
    plans: (input) => said(input, 'health.injuries') || (input.memory || []).some((m) => m.topic === 'injury'),
  },
  workouts: {
    when: 'when they trained outside the plan, and before credit_workout',
    applies: (input) => !isTurn(input, ['breach']) && input.live == null &&
      (input.workouts || []).some((w) => !w.planned && w.credit == null),
  },
};
for (const [name, g] of Object.entries(GUIDES)) g.rules = read('guides', `${name}.md`);
// kitchen.md is in four parts: for every app with train7, a household's
// (train8), children's (train9, only when the request names one), and a
// cooked batch's (train10).
const [KITCHEN_RULES, HOUSEHOLD_RULES, CHILD_RULES, BATCH_KITCHEN] = read('guides', 'kitchen.md').split(/\n<!-- .* -->\n/);

// food.md is in six parts: for every app, for one without train3, for one
// with it, what one with train4 has besides, what one with train5 has
// besides that, and what one with train10 has besides that.
const [eating, untracked, tracked, shared, supplements, batches] = GUIDES.food.rules.split(/\n<!-- .* -->\n/);
GUIDES.food.rules = `${eating}\n${untracked}`;
const GUIDES3 = {
  ...GUIDES,
  food: {
    ...GUIDES.food,
    when: 'before save_food, to answer about food, weight, drink or supplements, and to change how they eat',
    rules: `${eating}\n\n${tracked}`,
    asked: null,
    about: aboutFood,
  },
  photos: {
    when: 'before see_photos, and to talk about a photo (it comes with one)',
    rules: read('guides', 'photos.md'),
    about: aboutPhotos,
    // What the turn's own part shows when the guide comes with it.
    words: albumWords,
  },
};
const GUIDES4 = { ...GUIDES3, food: { ...GUIDES3.food, rules: `${GUIDES3.food.rules}\n\n${shared}` } };
const GUIDES5 = { ...GUIDES4, food: { ...GUIDES4.food, rules: `${GUIDES4.food.rules}\n\n${supplements}` } };
const GUIDES7 = {
  ...GUIDES5,
  kitchen: {
    when: 'before set_meal_plan or any kitchen tool, and when they talk about cooking, shopping, a recipe or what is in their kitchen',
    sections: ['6.3', '6.5'],
    data: ['kitchen'],
    rules: KITCHEN_RULES,
    asked: /\b(meal ?plans?|plan (my|our|the) (meals|food|week'?s? meals)|meals for (the|next|this) week|shopping( list)?|groceries|what (can|should|shall) i (cook|make|eat)|recipes?|fridge|freezer|cupboards?|pantry|larder|cook(ed|ing)?|made (dinner|lunch|breakfast|tea)|leftovers?|batch|(food |grocery |weekly )?budget|spend on food)\b/i,
  },
};
const GUIDES8 = {
  ...GUIDES7,
  kitchen: {
    ...GUIDES7.kitchen,
    when: `${GUIDES7.kitchen.when}, and in a household to plan for both`,
    rules: `${KITCHEN_RULES}\n\n${HOUSEHOLD_RULES.trim()}`,
  },
};
// A turn with children: the kitchen guide brings their rules too, under the
// same `when`, so the system prompt is the one it would be without them.
const withChildRules = (guides) => ({ ...guides, kitchen: { ...guides.kitchen, sections: [...guides.kitchen.sections, '6.6'], rules: `${guides.kitchen.rules}\n\n${CHILD_RULES.trim()}` } });
const GUIDES9 = withChildRules(GUIDES7);
const GUIDES9H = withChildRules(GUIDES8);
// An app with train10: the food and kitchen guides bring a cooked batch's
// rules, under the same `when`, so the system prompt stays as it was.
const withBatches = (guides) => ({
  ...guides,
  food: { ...guides.food, rules: `${guides.food.rules}\n\n${batches.trim()}` },
  ...(guides.kitchen ? {
    kitchen: {
      ...guides.kitchen,
      rules: `${guides.kitchen.rules}\n\n${BATCH_KITCHEN.trim()}`,
      // A portion of a batch they name, which leaves the kitchen too. Not
      // `about`, which would bring the guide bare, without the kitchen list.
      named: namesBatch,
      // "It made about 2 kg": a pot they cooked, whose ingredients leave the kitchen.
      asked: new RegExp(`${guides.kitchen.asked.source}|\\b(it|that|this) made\\b|\\bmade (about |around )?\\d`, 'i'),
    },
  } : {}),
});
const BATCH_GUIDES = new Map();
// Whether their words name one of their saved batches by a word of its name.
function namesBatch(input) {
  const said = typeof input.text === 'string' && input.live == null ? input.text.toLowerCase() : '';
  return said !== '' && (input.food?.foods || []).some((f) => f.batch != null &&
    (f.name.toLowerCase().match(/\p{L}{4,}/gu) ?? []).some((w) => new RegExp(`\\b${w}\\b`, 'u').test(said)));
}
const guidesFor = (input) => {
  const guides = guidesBefore10(input);
  if (!train10(input)) return guides;
  if (!BATCH_GUIDES.has(guides)) BATCH_GUIDES.set(guides, withBatches(guides));
  return BATCH_GUIDES.get(guides);
};
const guidesBefore10 = (input) => (train5(input) && withChildren(input) && input.household != null ? GUIDES9H
  : train5(input) && withChildren(input) ? GUIDES9
  : train5(input) && train7(input) && train8(input) && input.household != null ? GUIDES8
  : train5(input) && train7(input) ? GUIDES7
  : train5(input) ? GUIDES5 : train4(input) ? GUIDES4 : train3(input) ? GUIDES3 : GUIDES);

// ------------------------------------------------------------ the evidence

// coach_evidence.md by section: {id, title, text, parent}. A numbered heading's id is
// its number, another's its title in lower case joined by hyphens; a
// "Coach rules" paragraph inside a section is <id>.rules.
function evidenceIndex(text) {
  const sections = [];
  let top = null;
  let at = null;
  const open = (id, title, parent) => {
    at = { id, title, parent, lines: [] };
    sections.push(at);
  };
  for (const line of text.split('\n')) {
    const h = /^(##|###) (?:(\d+(?:\.\d+)?)\.? )?(.+)$/.exec(line);
    if (h) {
      const title = h[3].replace(/\s*\(.*\)$/, '').split(':')[0];
      const id = h[2] ?? title.toLowerCase().replace(/[^a-z0-9]+/g, '-');
      if (h[1] === '##') top = id;
      open(id, title, h[1] === '##' ? null : top);
    } else if (/^Coach rules\b.*:$/.test(line)) {
      open(`${at.id}.rules`, 'Coach rules', at.id);
    } else if (line === '---') {
      continue;
    }
    if (at) at.lines.push(line);
  }
  return new Map(sections.map((s) => [s.id, { ...s, text: s.lines.join('\n').trim() }]));
}

const EVIDENCE = evidenceIndex(read('..', 'coach_evidence.md'));

// [id] and every section under it.
function evidenceFor(id) {
  return [...EVIDENCE.values()].filter((s) => {
    for (let x = s; x; x = EVIDENCE.get(x.parent)) if (x.id === id) return true;
    return false;
  });
}

// "4 Strength and muscle: 4.1 Evidence, 4.2 Home sessions, ..." a line for
// each top section.
function evidenceWords() {
  return [...EVIDENCE.values()].filter((s) => s.parent == null).map((s) => {
    const under = evidenceFor(s.id).filter((x) => x !== s);
    const word = (x) => (/^\d/.test(x.id) ? `${x.id} ${x.title}` : x.id);
    return `${word(s)}${under.length ? `: ${under.map((x) => (x.title === 'Coach rules' ? x.id : word(x))).join(', ')}` : ''}`;
  }).join('\n');
}

// ------------------------------------------------------------- the prompt

const core = read('core.md');
const systemOf = (guides) => core.replace(
  '{{guides}}',
  () => Object.entries(guides).map(([name, g]) => `- ${name}: ${g.when}`).join('\n'),
);
const SYSTEM = systemOf(GUIDES);
const SYSTEM3 = systemOf(GUIDES3);
const SYSTEM7 = systemOf(GUIDES7);
const SYSTEM8 = systemOf(GUIDES8);
const systemFor = (input) => (train5(input) && train7(input) && train8(input) && input.household != null ? SYSTEM8
  : train5(input) && train7(input) ? SYSTEM7 : train3(input) ? SYSTEM3 : SYSTEM);

const list = (names) => ({ type: 'array', items: { type: 'string', ...(names ? { enum: names } : {}) } });
const tool = (name, description, key, items) => ({
  name, description,
  input_schema: { type: 'object', properties: { [key]: items }, required: [key], additionalProperties: false },
});

// Served inside the turn: never an action, never sent to the device.
const readTools = (caps) => [
  tool(
    'open_guide',
    'Open guides by name: their rules, their evidence and the data they need. Ask for every guide the turn needs in one call.',
    'names', list(Object.keys(guidesFor({ caps }))),
  ),
  tool(
    'read_evidence',
    `Read sections of the training, recovery and food evidence by id. A top section's id brings everything under it.\n${evidenceWords()}`,
    'sections', list(),
  ),
  tool(
    'look_up',
    `Read parts of their data the brief leaves out. ${Object.entries(PARTS).map(([k, p]) => `${k}: ${p.holds}`).join('. ')}.`,
    'parts', list(Object.keys(PARTS)),
  ),
];
const READS = readTools([]).map((t) => t.name);

// ------------------------------------------------------------- the reading

// [names], and with the plan guide the ones that bind this person's plan.
function withPlan(names, input) {
  if (!names.includes('plan')) return names;
  const guides = guidesFor(input);
  return [...new Set([...names, ...Object.keys(guides).filter((n) => guides[n].plans?.(input))])];
}

// The guides that come with [input] unasked.
function preload(input) {
  if (isTurn(input, ['breach'])) return ['breach', ...(GUIDES.body.applies(input) ? ['body'] : [])];
  const guides = guidesFor(input);
  return withPlan(Object.keys(guides).filter((name) => {
    const g = guides[name];
    return isTurn(input, g.triggers || []) || g.applies?.(input) === true;
  }), input);
}

// The guides their words or photos ask for. They go with the turn, not with
// what stays the same from one message to the next.
function askedFor(input) {
  if (isTurn(input, ['breach'])) return [];
  const words = input.live == null && input.text ? input.text : '';
  const guides = guidesFor(input);
  return Object.keys(guides).filter((name) => guides[name].about?.(input) || guides[name].asked?.test(words) || guides[name].named?.(input));
}

function sectionsOf(name, input) {
  const s = guidesFor(input)[name].sections;
  return typeof s === 'function' ? s(input) : s || [];
}

// One turn's reading: what it has been given already is never given twice.
class Reading {
  constructor(input) {
    this.input = input;
    this.given = new Set();
    // The guides given without their evidence and data.
    this.bare = new Set();
    // The guides the model asked for, in order, for the log.
    this.opened = [];
    // Every read it asked for, for the trial.
    this.asked = [];
  }

  once(kind, id) {
    const key = `${kind} ${id}`;
    if (this.given.has(key)) return false;
    this.given.add(key);
    return true;
  }

  // Whether a guide that needs the web search is open.
  get searches() {
    return Object.keys(GUIDES).some((n) => GUIDES[n].searches && this.given.has(`guide ${n}`));
  }

  evidence(ids) {
    return ids.flatMap((id) => evidenceFor(id)).filter((s) => this.once('evidence', s.id)).map((s) => s.text).join('\n\n');
  }

  data(parts) {
    return parts.filter((p) => this.once('data', p))
      .map((p) => PARTS[p].words(this.input) ?? `${PARTS[p].title}: none sent.`).join('\n\n');
  }

  // [light]: the guides with `about` come bare.
  guides(names, { light = false } = {}) {
    const all = guidesFor(this.input);
    return withPlan(names, this.input).map((n) => {
      const first = this.once('guide', n);
      if (light && all[n].about) {
        if (first) this.bare.add(n);
        return first ? `<guide name="${n}">\n${all[n].rules}\n</guide>` : '';
      }
      if (!first && !this.bare.delete(n)) return '';
      const evidence = this.evidence(sectionsOf(n, this.input));
      const data = this.data((all[n].data || []).filter((p) => lookUps(this.input).includes(p)));
      return [
        `<guide name="${n}">${first ? `\n${all[n].rules}` : ''}`,
        evidence && `Evidence for it:\n${evidence}`,
        data && `Their data for it:\n${data}`,
        first && all[n].words?.(this.input),
      ].filter(Boolean).join('\n\n') + '\n</guide>';
    }).filter(Boolean).join('\n\n');
  }

  // One call of a read tool: {content, is_error?}.
  serve(name, raw) {
    const [key, known] = {
      open_guide: ['names', (n) => Object.hasOwn(guidesFor(this.input), n)],
      read_evidence: ['sections', (n) => EVIDENCE.has(n)],
      look_up: ['parts', (n) => Object.hasOwn(PARTS, n)],
    }[name];
    const asked = Array.isArray(raw?.[key]) ? [...new Set(raw[key].map((n) => String(n).replace(/^§\s*/, '')))] : [];
    const names = asked.filter(known);
    const unknown = asked.filter((n) => !known(n));
    if (names.length === 0) return { content: `Nothing by that name. ${key} takes the names this tool lists.`, is_error: true };
    this.asked.push(...names.map((n) => `${name} ${n}`));
    if (name === 'open_guide') this.opened.push(...names.filter((n) => !this.opened.includes(n)));
    const text = { open_guide: 'guides', read_evidence: 'evidence', look_up: 'data' }[name];
    return {
      content: (this[text](names) || 'You already have all of that above.') +
        (unknown.length ? `\n\n${unknown.length} of the names asked for do not exist.` : ''),
    };
  }
}

module.exports = {
  EVIDENCE, GUIDES, GUIDES3, GUIDES4, GUIDES5, GUIDES7, GUIDES8, READS, Reading, SYSTEM, askedFor, preload, readTools, sectionsOf, systemFor,
};
