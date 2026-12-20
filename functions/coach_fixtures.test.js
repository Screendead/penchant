'use strict';

// The shared coach fixtures under fixtures/coach/, read from outside this
// folder: the deploy uploads functions/ only, and *.test.js is ignored there.

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const folder = path.join(__dirname, '..', 'fixtures', 'coach');
const read = (name) => JSON.parse(fs.readFileSync(path.join(folder, name), 'utf8'));

const schema = read('actions.schema.json');
const actionCases = read('actions.fixture.json');
const blockCases = read('blocks.fixture.json');

// JavaScript string length counts UTF-16 units, as the schema's x-*Utf16 do.
const units = (s) => s.length;

const typeOf = (v) => {
  if (v === null) return 'null';
  if (Array.isArray(v)) return 'array';
  if (typeof v === 'number') return Number.isInteger(v) ? 'integer' : 'number';
  return typeof v;
};

const typeMatches = (want, v) => {
  const got = typeOf(v);
  return want === got || (want === 'number' && got === 'integer');
};

const dateTime = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$/;

// The stateless check: null when [v] fits [node], else the refusal code of
// the first failing node, depth first in property order. A wrong type or a
// missing property is always shape; an unknown property or a broken bound
// refuses with the node's x-refusal.
function check(node, v) {
  if (node.anyOf) {
    if (node.anyOf.some((n) => check(n, v) === null)) return null;
    const typed = node.anyOf.find((n) => n.type && typeMatches(n.type, v));
    return typed ? check(typed, v) : 'shape';
  }
  if (node.type && !typeMatches(node.type, v)) return 'shape';
  const refusal = node['x-refusal'] || 'shape';
  switch (node.type) {
    case 'object': {
      const props = node.properties || {};
      for (const key of node.required || []) {
        if (!(key in v)) return 'shape';
      }
      if (node.additionalProperties === false) {
        for (const key of Object.keys(v)) {
          if (!(key in props)) return refusal;
        }
      }
      for (const [key, sub] of Object.entries(props)) {
        if (key in v) {
          const r = check(sub, v[key]);
          if (r) return r;
        }
      }
      return null;
    }
    case 'array': {
      if (node.minItems !== undefined && v.length < node.minItems) return refusal;
      if (node.maxItems !== undefined && v.length > node.maxItems) return refusal;
      for (const item of v) {
        const r = check(node.items, item);
        if (r) return r;
      }
      return null;
    }
    case 'string': {
      if (node.enum && !node.enum.includes(v)) return refusal;
      if (node['x-minUtf16'] !== undefined && units(v) < node['x-minUtf16']) return refusal;
      if (node['x-maxUtf16'] !== undefined && units(v) > node['x-maxUtf16']) return refusal;
      if (node.pattern && !new RegExp(node.pattern, 'u').test(v)) return refusal;
      if (node.format === 'date-time' && (!dateTime.test(v) || Number.isNaN(Date.parse(v)))) return refusal;
      return null;
    }
    case 'integer':
    case 'number': {
      if (node.enum && !node.enum.includes(v)) return refusal;
      if (node.minimum !== undefined && v < node.minimum) return refusal;
      if (node.exclusiveMinimum !== undefined && v <= node.exclusiveMinimum) return refusal;
      if (node.maximum !== undefined && v > node.maximum) return refusal;
      return null;
    }
    default:
      if (node.enum && !node.enum.includes(v)) return refusal;
      return null;
  }
}

test('the action catalogue is one file of versioned schemas', () => {
  assert.equal(schema.v, 1);
  const names = Object.keys(schema.actions);
  assert.ok(names.length >= 20);
  for (const name of names) {
    const a = schema.actions[name];
    assert.match(name, /^[a-z][A-Za-z]*(\.[a-z][A-Za-z]*)?$/, name);
    assert.ok(['now', 'confirm'].includes(a.policy), name);
    assert.ok(a.refusals.includes('shape'), `${name} can refuse shape`);
    assert.equal(a.input.type, 'object', name);
    assert.equal(a.input.additionalProperties, false, name);
  }
});

test('every refusal a schema node names is among its action\'s refusals', () => {
  const named = (node, out) => {
    if (Array.isArray(node)) node.forEach((n) => named(n, out));
    else if (node && typeof node === 'object') {
      if (node['x-refusal']) out.add(node['x-refusal']);
      Object.values(node).forEach((n) => named(n, out));
    }
    return out;
  };
  for (const [name, a] of Object.entries(schema.actions)) {
    for (const code of named(a.input, new Set())) {
      assert.ok(a.refusals.includes(code), `${name}: ${code}`);
    }
  }
});

test('every action case names a catalogued tool, and every tool has a case', () => {
  const tools = new Set(actionCases.cases.map((c) => c.tool));
  for (const c of actionCases.cases) assert.ok(c.tool in schema.actions, c.name);
  for (const name of Object.keys(schema.actions)) assert.ok(tools.has(name), `no case for ${name}`);
});

test('the server\'s stateless check gives each action case its recorded outcome', () => {
  for (const c of actionCases.cases) {
    assert.equal(check(schema.actions[c.tool].input, c.input), c.stateless, `${c.tool}: ${c.name}`);
  }
});

// The reply and block checks blocks.fixture.json's rules describe.
const linkInText = /(https?:\/\/|www\.|penchant:\/\/)/i;
const markdown = /(\*\*|__|`|\[[^\]]*\]\([^)]*\)|^\s*(#|[-*] |\d+\. ))/m;
const numerals = /\d+(?:\.\d+)?/g;

function checkReply(reply, caps, ability, cells) {
  const has = new Set(caps);
  if (typeOf(reply) !== 'object') return 'invalid';
  const keys = Object.keys(reply).sort().join(',');
  if (keys !== 'actions,blocks,text,v' || reply.v !== 1) return 'invalid';
  const { text, blocks, actions } = reply;
  if (typeof text !== 'string' || !Array.isArray(blocks) || !Array.isArray(actions)) return 'invalid';
  if (units(text) < 1 || units(text) > 1500 || linkInText.test(text) || markdown.test(text)) return 'invalid';
  if (blocks.length > 12) return 'invalid';
  const ids = new Set();
  for (const b of blocks) {
    if (typeOf(b) !== 'object') return 'invalid';
    for (const f of ['type', 'id', 'alt']) {
      if (typeof b[f] !== 'string' || b[f] === '') return 'invalid';
    }
    if (ids.has(b.id)) return 'invalid';
    ids.add(b.id);
    if (!has.has(`block.${b.type}`)) return 'needsUpdate';
    if (b.type === 'link') {
      if (!['chip', 'button'].includes(b.style) || typeOf(b.target) !== 'object') return 'invalid';
      const kinds = Object.keys(b.target).sort().join(',');
      if (kinds === 'params,route') {
        if (typeof b.target.route !== 'string' || typeOf(b.target.params) !== 'object') return 'invalid';
        if (!has.has(`route.${b.target.route}`)) return 'needsUpdate';
      } else if (kinds === 'day') {
        if (!/^\d{4}-\d{2}-\d{2}$/.test(b.target.day)) return 'invalid';
      } else if (kinds === 'record') {
        const r = b.target.record;
        if (typeOf(r) !== 'object' || typeof r.kind !== 'string' || typeof r.id !== 'string') return 'invalid';
      } else {
        return 'invalid';
      }
    }
    if (b.type === 'replies' && (!Array.isArray(b.options) || b.options.length > 2)) return 'invalid';
    if (b.type === 'table' && !(Number.isInteger(b.maxRows) && b.maxRows >= 1 && b.maxRows <= 20)) return 'invalid';
  }
  if (ability === 'ask') {
    const known = new Set((cells || []).map(String));
    const said = [text, ...blocks.map((b) => b.alt)].join(' ').match(numerals) || [];
    if (said.some((n) => !known.has(n))) return 'invalid';
  }
  return null;
}

test('the reply and block checks give each case its recorded outcome', () => {
  assert.equal(blockCases.v, 1);
  assert.ok(!blockCases.caps.includes('route.trends'));
  for (const c of blockCases.cases) {
    const caps = c.caps || blockCases.caps;
    assert.equal(checkReply(c.reply, caps, c.ability, c.cells), c.expect, c.name);
  }
});
