'use strict';

const test = require('node:test');
const assert = require('node:assert');
const { chartSpec } = require('./chart.js');

const card = { habits: [{ n: 0, name: 'Wine' }, { n: 3, name: 'Coffee' }] };

test('specs come out as the phone encodes them', () => {
  assert.deepEqual(
    chartSpec({ series: [{ habit: 3 }, { category: 'alcohol', measure: 'spend' }], range: 'this month', compare: 'previous month' }, card),
    { series: [{ habit: '3', measure: 'count' }, { category: 'alcohol', measure: 'spend' }], range: 'this month', view: 'line', compare: 'previous' },
  );
  assert.deepEqual(chartSpec({ series: [{ habit: '0' }], range: '1y', compare: { mood: true } }, card), {
    series: [{ habit: '0', measure: 'count' }], range: '365d', view: 'line', compare: { mood: true, measure: 'count' },
  });
  assert.deepEqual(chartSpec({ series: [{ weight: true }], view: 'weekdays', line: true }, card), {
    series: [{ weight: true, measure: 'count' }], range: '30d', view: 'weekdays', line: true,
  });
  assert.equal(chartSpec({ series: [{ mood: true }], range: 'all' }, card).range, 'all');
  assert.equal(chartSpec({ series: [{ mood: true }], range: 90 }, card).range, '90d');
  assert.equal(chartSpec({ series: [{ mood: true }], range: '12w' }, card).range, '84d');
  assert.equal(chartSpec({ series: [{ mood: true }], range: '6 months' }, card).range, '180d');
  assert.equal(chartSpec({ series: [{ mood: true }], range: 'This Week' }, card).range, 'this week');
  assert.deepEqual(chartSpec({ series: [{ mood: true }], compare: { habit: 3 }, previous: true }, card).previous, true);
  assert.equal(chartSpec({ series: [{ mood: true }], previous: true }, card).compare, 'previous');
});

test('anything the phone would not draw is refused', () => {
  const bad = [
    { series: [{ nutrient: 'protein' }] },
    { series: [{ habit: 3 }], snapshot: { figure: '5 cups', values: [1], at: 1 } },
    { series: [{ habit: 3 }], rangeDays: 30 },
    { series: [{ habit: 9 }] },
    { series: [{ habit: 'Wine' }] },
    { series: [{ habit: 3, mood: true }] },
    { series: [{ mood: 'happy' }] },
    { series: [{ habit: 3, measure: 'grams' }] },
    { series: [{ habit: 3 }], range: 'last month' },
    { series: [{ habit: 3 }], range: '0d' },
    { series: [{ habit: 3 }], range: '3 fortnights' },
    { series: [{ habit: 3 }], view: 'pie' },
    { series: [{ habit: 3 }], compare: 'next month' },
    { series: [{ habit: 3 }], line: 'yes' },
    { series: [] },
    { series: [{ mood: true }, { mood: true }, { mood: true }, { mood: true }, { mood: true }] },
    { series: [{ category: '' }] },
    null,
  ];
  for (const s of bad) assert.equal(chartSpec(s, card), null, JSON.stringify(s));
});

test('with no habit list on the card, a habit number is passed on unchecked', () => {
  assert.deepEqual(chartSpec({ series: [{ habit: 7 }] }, { habits: null }).series, [{ habit: '7', measure: 'count' }]);
});
