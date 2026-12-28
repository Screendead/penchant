'use strict';

// The phone's action catalogue (Catalogue.schemaFile, a copy of fixtures/coach/actions.schema.json: deploys upload
// functions/ only) and the stateless check every proposed action passes before it reaches a reply.

const fs = require('node:fs');
const path = require('node:path');

const CATALOGUE = JSON.parse(fs.readFileSync(path.join(__dirname, 'contract', 'actions.schema.json'), 'utf8'));

const dateTime = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?(Z|[+-]\d{2}:\d{2})$/;

const typeOf = (v) => {
  if (v === null) return 'null';
  if (Array.isArray(v)) return 'array';
  if (typeof v === 'number') return Number.isInteger(v) ? 'integer' : 'number';
  return typeof v;
};
const typeMatches = (want, v) => want === typeOf(v) || (want === 'number' && typeOf(v) === 'integer');

// Null when [v] fits [node], else the refusal code of the first failing node, depth first in property order: a wrong
// type or a missing property is shape; an unknown property or a broken bound refuses with the node's x-refusal. String lengths
// count UTF-16 units, as JavaScript's do.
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
      for (const key of node.required || []) if (!(key in v)) return 'shape';
      if (node.additionalProperties === false) for (const key of Object.keys(v)) if (!(key in props)) return refusal;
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
      if (node['x-minUtf16'] !== undefined && v.length < node['x-minUtf16']) return refusal;
      if (node['x-maxUtf16'] !== undefined && v.length > node['x-maxUtf16']) return refusal;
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

// The schema as a tool's input_schema: the x- keys are the phone's, not JSON Schema's, and a bound nobody means to reach (forty
// nutrients have one each) is held by `check` alone, not read by the model on every message.
function modelSchema(node) {
  if (Array.isArray(node)) return node.map(modelSchema);
  if (node == null || typeof node !== 'object') return node;
  return Object.fromEntries(Object.entries(node).filter(([k, v]) => !k.startsWith('x-') && !(k === 'maximum' && v >= 5000)).map(([k, v]) => [k, modelSchema(v)]));
}

const entry = (id) => CATALOGUE.actions[id] ?? null;

module.exports = { CATALOGUE, check, entry, modelSchema };
