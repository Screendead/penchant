'use strict';

// The server is built from the files the Swift build writes (fixtures/coach/): its copies match them byte for byte, and
// nothing it offers the phone is outside them.

const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const { DESKS, NOT_TALKED } = require('./desks.js');
const { GUIDES: GUIDES_NAMED, LIVE, OPENINGS, SEARCH_TOOL } = require('./guides.js');
const { SETTINGS, VARIANTS } = require('./abilities.js');
const { LOOK_UP_PARTS, MAX_CAPS, PART_AREAS } = require('./wire.js');
const catalogue = require('./catalogue.js');

const shared = path.join(__dirname, '..', '..', 'fixtures', 'coach');
const copies = path.join(__dirname, 'contract');
const caps = JSON.parse(fs.readFileSync(path.join(copies, 'caps.json'), 'utf8'));

test('every copy is the shared file, byte for byte', () => {
  const names = fs.readdirSync(copies);
  assert.deepEqual(names, ['actions.schema.json', 'app-guide.json', 'caps.json', 'intake.json', 'menu.json', 'moods.json']);
  for (const n of names) assert.ok(fs.readFileSync(path.join(copies, n)).equals(fs.readFileSync(path.join(shared, n))), n);
});

test('everything the phone lets the coach do is on a desk, or left out on purpose', () => {
  const offered = new Set(Object.values(DESKS).flat().map((t) => t.id));
  const { actions, pageOnly } = catalogue.CATALOGUE;
  for (const id of Object.keys(actions)) assert.equal(offered.has(id), !(id in NOT_TALKED), id);
  for (const id of pageOnly) assert.ok(NOT_TALKED[id], `${id}: put it on a desk, or say why not`);
});

test('the schema gives each shared case its recorded outcome', () => {
  const { cases } = JSON.parse(fs.readFileSync(path.join(shared, 'actions.fixture.json'), 'utf8'));
  for (const c of cases) assert.equal(catalogue.check(catalogue.CATALOGUE.actions[c.tool].input, c.input), c.stateless, c.name);
});

test('the phone\'s capabilities open every desk and draw every block', () => {
  assert.ok(caps.length <= MAX_CAPS);
  for (const c of ['coach1', 'acts1', 'tables2', 'block.confirm', 'block.review', 'route.training', 'route.food']) assert.ok(caps.includes(c), c);
  const show = VARIANTS.general.tools.find((t) => t.name === 'show_block').input_schema.properties.kind.enum;
  for (const kind of show) assert.ok(caps.includes(`block.${kind}`), kind);
  const routes = JSON.parse(fs.readFileSync(path.join(copies, 'app-guide.json'), 'utf8')).entries.map((e) => e.route).filter(Boolean);
  for (const r of routes) assert.ok(caps.includes(`route.${r}`), r);
});

test('the coach\'s words name only tools and parts it has', () => {
  const tools = new Set([...VARIANTS.general.tools, ...VARIANTS.breach.tools, SEARCH_TOOL].map((t) => t.name));
  const words = [...Object.values(VARIANTS).flatMap((v) => v.system), ...Object.values(GUIDES_NAMED).map((g) => g.text), ...Object.values(OPENINGS), LIVE].join('\n');
  // Evidence is prose about people and programmes; anything snake_cased in it is a field, checked by eye.
  const named = new Set(words.match(/\b[a-z]+(?:_[a-z]+)+\b/g));
  const fields = new Set(['about_them', 'hr_high', 'hr_low', 'hr_stop', 'kg_high', 'kg_low', 'reps_high', 'reps_low', 'carry_on']);
  assert.deepEqual([...named].filter((n) => !tools.has(n) && !fields.has(n)), []);
  for (const [, part] of words.matchAll(/\bparts\.([a-zA-Z]+)/g)) assert.ok(part in PART_AREAS, part);
  for (const p of LOOK_UP_PARTS) assert.ok(p in PART_AREAS, p);
});

test('no evidence section a guide names is missing, and no prompt holds a date', () => {
  for (const [name, g] of Object.entries(GUIDES_NAMED)) assert.ok(g.text.length > 200, name);
  for (const v of Object.values(VARIANTS)) for (const s of v.system) assert.doesNotMatch(s, /20\d\d-\d\d-\d\dT/);
  assert.ok(Object.keys(SETTINGS).length >= 13);
});
