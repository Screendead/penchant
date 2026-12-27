'use strict';

// What a meal the coach logs comes to, worked out here from what the phone sent, so that it quotes figures and adds none
// up: a saved food by its own figures, the rest by the coach's estimate. The phone works out what it keeps by itself.

const { LABEL, nutrientWords, totalsOf } = require('../coach/food.js');

const HEADLINE = ['kcal', 'proteinG'];
// Said only when there is any.
const WITH_IT = ['caffeineMg', 'alcoholG', 'creatineG'];
// Words that give a size or a count, whatever they are about: the coach reads what they mean.
const SIZED = /\d|\b(two|three|four|five|six|couple|few|half|third|quarter|most|some of|bit|rest|sips?|large|small|big|little|glass(es)?|mugs?|bowls?|scoops?|slices?|handful|pints?|portions?|pieces?|share[d]?|nearly|almost)\b/i;
const WHOLE = /\b(whole|entire|packs?|packets?|cans?|tins?|bottles?|cartons?|pouch)\b/i;

const norm = (s) => String(s ?? '').trim().toLowerCase();

// The foods they keep, with those this turn saves.
function savedFoods(parts, actions) {
  const kept = (parts.foods?.foods ?? []).filter((f) => f?.per100);
  const now = actions.filter((a) => a.tool === 'food.save').map(({ input: f }) => ({
    name: f.name, brand: f.brand, unit: f.figures.unit, serving: f.serving, pack: f.pack,
    per100: Object.fromEntries(Object.entries(f.figures.nutrients).map(([k, v]) => [k, (v * 100) / f.figures.basis])),
  }));
  return [...now.reverse(), ...kept];
}
const named = (foods, name) => foods.find((f) => norm(f.name) === norm(name)) ??
  foods.find((f) => f.brand && norm(`${f.brand} ${f.name}`) === norm(name));

function sizeOf(food, { amount, unit }) {
  if (unit === food.unit) return amount;
  return food[unit] == null ? null : amount * food[unit];
}

// Why a saved food's size cannot stand, or null. With none said it is one serving: "a can 330" is never assumed.
function sizeRefusal(input, foods, text) {
  for (const item of input.items ?? []) {
    const food = named(foods, item.name);
    if (food == null) continue;
    if (sizeOf(food, item) == null) {
      const sizes = [food.serving && `serving (${food.serving} ${food.unit})`, food.pack && `pack (${food.pack} ${food.unit})`, food.unit].filter(Boolean);
      return `unit: ${food.name} is logged by ${sizes.join(', ')}`;
    }
    const one = food.serving ?? food.counts?.size ?? (food.unit === 'ml' ? food.pack : null);
    const is = (size) => size != null && Math.abs(sizeOf(food, item) - size) < 0.02 * size;
    if (one == null || is(one) || SIZED.test(text ?? '') || (WHOLE.test(text ?? '') && is(food.pack))) continue;
    return `size: they gave no size of ${food.name}, so it is ${food.serving ? '1 serving' : food.pack === one ? '1 pack' : `${one} ${food.unit}`}`;
  }
  return null;
}


function figuresOf(item, foods) {
  const food = named(foods, item.name);
  const size = food && sizeOf(food, item);
  if (size == null) return item.nutrients ?? {};
  return Object.fromEntries(Object.entries(food.per100).map(([k, v]) => [k, (v * size) / 100]));
}

const words = (sum, known, keys) => nutrientWords(sum, [...keys, ...WITH_IT.filter((k) => sum[k] > 0)], new Set(keys.filter((k) => known[k] < 1)));

// What a meal comes to and where it leaves its day, against their aim. [was] is the logged meal a correction replaces.
function comesTo(input, { parts, foods, actions, today }) {
  const was = input.mealId ? (parts.meals?.meals ?? []).find((m) => m.id === input.mealId) : null;
  const items = (input.items ?? was?.items ?? []).map((i) => (input.items ? figuresOf(i, foods) : flat(i)));
  const meal = totalsOf(items);
  if (Object.keys(meal.sum).length === 0) return '';
  const day = input.day ?? was?.day ?? today;
  const kept = day === today ? parts.meals?.today ?? parts.foodToday : (parts.meals?.days ?? []).find((d) => d.date === day);
  const others = actions.filter((a) => a.tool === 'meal.log' && a.input !== input && a.input.day === day)
    .flatMap((a) => a.input.items.map((i) => figuresOf(i, foods)));
  const rows = [kept?.totals ?? {}, ...others, ...items].filter((n) => Object.keys(n).length > 0);
  const sum = {};
  for (const n of rows) for (const [k, v] of Object.entries(n)) sum[k] = (sum[k] ?? 0) + v;
  for (const [k, v] of Object.entries(was && was.day === day ? totalsOf(was.items.map(flat)).sum : {})) sum[k] = Math.max(0, (sum[k] ?? 0) - v);
  const said = [`It comes to ${words(meal.sum, meal.known, HEADLINE)}.`];
  said.push(`${day === today ? 'Today' : day} then stands at ${words(sum, {}, day === today ? LABEL : HEADLINE)}.`);
  const low = parts.aim?.proteinG?.low;
  if (day === today && low != null) {
    const left = Math.round(low - (sum.proteinG ?? 0));
    said.push(left > 0 ? `Their protein aim starts at ${low} g: ${left} g to go.` : `That is past their protein aim's low end, ${low} g.`);
  }
  return said.join(' ');
}

// An entry a meal counts says so: one without is a bare tap, whose food the coach may still be told.
function withTheirFood(entries, meals) {
  const fed = new Set(meals.flatMap((m) => m.items ?? []).flatMap((i) => i.counts ?? []).map((c) => c.entryId));
  return entries.map((e) => (fed.has(e.id) ? { ...e, food: true } : e));
}

// The app gives a drink to a bare tap within two hours of it (`ToldTwice.swift`, whose words for another one these are).
const ANOTHER = /\b(another|one more|a (second|third|fourth)|(one|two|three|\d+) more|make (it|that) (two|three|four|five|\d+)|same again|again|so far)\b/i;
function takesATap(input, parts, req, now) {
  if (ANOTHER.test(req.text ?? '') || (input.time == null && input.day !== now.day)) return '';
  const minutes = (at) => Date.parse(`${at}:00Z`) / 60000;
  const at = minutes(`${input.day}T${input.time ?? now.time}`);
  const habits = new Set((input.items ?? []).flatMap((i) => i.counts ?? []).map((c) => c.habitId));
  const mine = new Set((parts.habits?.habits ?? []).filter((h) => habits.has(h.id)).map((h) => h.n));
  const tap = withTheirFood(parts.entries ?? [], parts.meals?.meals ?? [])
    .find((e) => !e.food && mine.has(e.habit) && Math.abs(minutes(e.at) - at) <= 120);
  return tap ? ` They had tapped it themselves at ${tap.at.slice(11, 16)}: the app joins the two and counts it once, so it is not one more today.` : '';
}

// A logged item's figures stand beside its name on the wire.
const flat = ({ name: _n, amount: _a, unit: _u, est: _e, tap: _t, counts: _c, ...n }) => n;

module.exports = { comesTo, savedFoods, sizeRefusal, takesATap, withTheirFood };
