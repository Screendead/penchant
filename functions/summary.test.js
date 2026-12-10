'use strict';

const assert = require('node:assert/strict');
const { Readable } = require('node:stream');
const { describe, it } = require('node:test');

const { Firestore, Timestamp } = require('firebase-admin/firestore');

const { recentActivities, summarise, typicalQuantity } = require('./summary.js');

describe('typicalQuantity', () => {
  it('takes the middle of an odd count', () => {
    assert.equal(typicalQuantity([30, 10, 20]), 20);
  });

  it('averages the two middles of an even count', () => {
    assert.equal(typicalQuantity([1, 2, 3, 10]), 2.5);
  });

  it('ignores zero and negative amounts', () => {
    assert.equal(typicalQuantity([0, -4, 3]), 3);
  });

  it('is 1 with nothing positive', () => {
    assert.equal(typicalQuantity([]), 1);
    assert.equal(typicalQuantity([0]), 1);
  });

  it('is not moved by one unusual entry', () => {
    assert.equal(typicalQuantity([2, 2, 2, 2, 200]), 2);
  });
});

describe('summarise', () => {
  it('is empty with no entries', () => {
    assert.deepEqual(summarise([]), {});
  });

  it('keeps each habit on its own', () => {
    assert.deepEqual(
      summarise([
        { viceID: 'a', quantity: 10 },
        { viceID: 'b', quantity: 1 },
        { viceID: 'a', quantity: 30 },
        { viceID: 'a', quantity: 20 },
      ]),
      { a: { typical: 20, count: 3 }, b: { typical: 1, count: 1 } },
    );
  });

  it('drops entries without a usable vice or amount', () => {
    assert.deepEqual(
      summarise([
        { viceID: 'a', quantity: 2 },
        { viceID: 'a', quantity: 0 },
        { viceID: 'a', quantity: '5' },
        { viceID: 'a', quantity: Number.NaN },
        { viceID: '', quantity: 3 },
        { quantity: 3 },
        { viceID: 'a' },
      ]),
      { a: { typical: 2, count: 1 } },
    );
  });

  it('accepts decimal amounts', () => {
    assert.deepEqual(summarise([{ viceID: 'a', quantity: 0.5 }, { viceID: 'a', quantity: 1.5 }]), {
      a: { typical: 1, count: 2 },
    });
  });
});

describe('recentActivities', () => {
  // The real client with its transport replaced: it answers each query with
  // only the fields selected, as Firestore does.
  function clientOver(total) {
    const db = new Firestore({ projectId: 'demo-tracker' });
    const cursors = [];
    db.initializeIfNeeded = async () => {};
    db.requestStream = async (method, _bidirectional, { structuredQuery }) => {
      assert.equal(method, 'runQuery');
      const { limit, select, startAt } = structuredQuery;
      const seconds = startAt ? Number(startAt.values[0].timestampValue.seconds) : total + 1;
      if (startAt) cursors.push(seconds);
      const selected = select.fields.map((f) => f.fieldPath);
      const readTime = { seconds: total + 1, nanos: 0 };
      const replies = [];
      for (let at = seconds - 1; at > 0 && replies.length < limit.value; at--) {
        const all = {
          viceID: { valueType: 'stringValue', stringValue: 'v' },
          quantity: { valueType: 'integerValue', integerValue: at },
          createdAt: { valueType: 'timestampValue', timestampValue: { seconds: at, nanos: 0 } },
        };
        replies.push({
          document: {
            name: `projects/demo-tracker/databases/(default)/documents/activities/a${at}`,
            fields: Object.fromEntries(selected.map((name) => [name, all[name]])),
            createTime: readTime,
            updateTime: readTime,
          },
          readTime,
        });
      }
      if (replies.length === 0) replies.push({ readTime });
      return Readable.from(replies);
    };
    return { db, cursors };
  }

  it('reads past the first page, each entry once', async () => {
    const { db, cursors } = clientOver(1001);
    const { rows, truncated } = await recentActivities(db, 'u', Timestamp.fromMillis(0));
    assert.equal(truncated, false);
    assert.deepEqual(cursors, [502, 2]);
    assert.deepEqual(rows.map((r) => r.quantity), Array.from({ length: 1001 }, (_, i) => 1001 - i));
  });
});
