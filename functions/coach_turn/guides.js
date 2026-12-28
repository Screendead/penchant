'use strict';

// What the coach knows, read when a turn needs it: the rules of each area with the evidence they rest on, so the
// standing prompt stays small. The rules are the frozen coach's (functions/coach/), in this server's tools' names.

const fs = require('node:fs');
const path = require('node:path');
const { EVIDENCE } = require('../coach/guides.js');
const { INTAKE, MENU } = require('./desks.js');

const read = (...p) => fs.readFileSync(path.join(__dirname, ...p), 'utf8').trim();
const evidence = (ids) => ids.map((id) => EVIDENCE.get(id)).map((s) => `Evidence: ${s.title}\n${s.text}`).join('\n\n');

const menuLine = (m) =>
  `${m.id}: ${m.name}, ${m.class}${m.load ? `, load ${m.load}` : ''}${m.perSide ? ', per side' : ''}${m.needs.length ? `, needs ${m.needs.join(' and ')}` : ''}`;
const MENU_WORDS = `The menu\n${MENU.map(menuLine).join('\n')}`;
const questionLine = (q) =>
  `${q.id} (${q.kind}${q.low != null ? ` ${q.low} to ${q.high}` : ''}): ${q.text}${q.choices ? ` [${q.choices.join(' | ')}]` : ''}`;
const questions = (sections) => INTAKE.filter((q) => sections.includes(q.id.split('.')[0])).map(questionLine).join('\n');

const appWords = () => {
  const { entries } = JSON.parse(read('contract', 'app-guide.json'));
  return entries.map((e) => `${e.title}${e.route ? ` (route ${e.route})` : ''}: ${e.body}`).join('\n');
};

// name -> {when: completes "open it ...", text}
const GUIDES = {
  app: { when: 'to say how something in the app works or where it is', text: appWords() },
  plan: {
    when: 'before set_week, and before setting bounds',
    text: [read('know', 'plan.md'), MENU_WORDS, evidence(['4.4', 'default-bounds', '2.rules', '1.3.rules'])].join('\n\n'),
  },
  menu: { when: 'for a swap or an added session when you need an exercise\'s id', text: MENU_WORDS },
  blocks: { when: 'before set_block or record_retest, and for an event or a target with a date', text: `${read('know', 'blocks.md')}\n\n${evidence(['10.6'])}` },
  debrief: { when: 'when they talk about a session they have done', text: read('know', 'debrief.md') },
  pain: { when: 'when something hurts or an injury limits the plan', text: `${read('know', 'pain.md')}\n\n${evidence(['13.2'])}` },
  body: {
    when: 'for pregnancy, a baby in the last year, the cycle, the menopause, a medicine or a condition',
    text: `${read('know', 'body.md')}\n\n${evidence(['9.5', '11.2', '12.4'])}`,
  },
  food: { when: 'for advice on eating, weight, protein, energy or supplements', text: `${read('know', 'food.md')}\n\n${evidence(['6.3'])}` },
  about_them: { when: 'before intake_answer, for the questions\' ids', text: questions(['goals', 'health', 'body', 'schedule', 'kit', 'push', 'style', 'diet', 'activity']) },
  kitchen: { when: 'before you plan a meal, set what is in a whole kitchen place or touch the shopping list', text: read('know', 'kitchen.md') },
  photos: { when: 'when they send a photo', text: read('know', 'photos.md'), album: read('know', 'album.md') },
  buying: { when: 'whenever they ask what to buy or what it costs, and before you suggest anything that costs money. It gives you a web search for shops and prices, so never say you can\'t look one up', text: read('know', 'buying.md'), searches: true },
};

// What a turn with no words from them is for, sent with its first message.
const OPENINGS = {
  afterSession: `${read('know', 'after_session.md')}\n${read('know', 'debrief.md')}\n- Two to five sentences, 90 words at most. Start with what they did, not with hello.`,
  weekReview: read('know', 'week_review.md'),
  checkInDue: read('know', 'check_in.md'),
};

// What goes with their words while a session runs on the phone.
const LIVE = read('know', 'live.md');

// Only a guide that searches opens the web: the coach looks up what it would have them buy, and nothing else.
const SEARCH_TOOL = { type: 'web_search_20260209', name: 'web_search', max_uses: 3, allowed_callers: ['direct'] };
const opensSearch = (names) => Array.isArray(names) && names.some((n) => GUIDES[n]?.searches);

// The index lines of the guides a desk may want.
const indexOf = (names) => `Guides (open_guide, all you need in one call):\n${names.map((n) => `- ${n}: ${GUIDES[n].when}`).join('\n')}`;

const OPEN_GUIDE = {
  name: 'open_guide',
  description: 'Read guides the system prompt lists. Free and quick; ask for every one this message needs at once.',
  input_schema: {
    type: 'object',
    properties: { names: { type: 'array', items: { type: 'string', enum: Object.keys(GUIDES) } } },
    required: ['names'],
    additionalProperties: false,
  },
};

// kept: this phone keeps the photos it sends.
function openGuides(names, kept = false) {
  const known = [...new Set(Array.isArray(names) ? names : [])].filter((n) => Object.hasOwn(GUIDES, n));
  return known.length === 0 ? null : known.map((n) => `# ${n}\n${GUIDES[n].text}${kept && GUIDES[n].album ? `\n${GUIDES[n].album}` : ''}`).join('\n\n');
}

module.exports = { GUIDES, LIVE, OPENINGS, OPEN_GUIDE, SEARCH_TOOL, indexOf, openGuides, opensSearch, read };
