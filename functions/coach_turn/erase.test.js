const test = require('node:test');
const assert = require('node:assert/strict');
const { eraseAllowance } = require('./erase.js');

function fakeDb(docs) {
  const deleted = [];
  return {
    deleted,
    collection: (c) => ({
      doc: (id) => ({
        get: async () => ({ exists: docs.has(`${c}/${id}`) }),
        delete: async () => { deleted.push(`${c}/${id}`); docs.delete(`${c}/${id}`); },
      }),
    }),
  };
}

test('erase: removes the allowance once the key is gone', async () => {
  const db = fakeDb(new Set(['allowances/u1']));
  assert.equal(await eraseAllowance('u1', db), null);
  assert.deepEqual(db.deleted, ['allowances/u1']);
});

test('erase: refused while the key exists, so it cannot reset the day', async () => {
  const db = fakeDb(new Set(['keys/u1', 'allowances/u1']));
  assert.equal(await eraseAllowance('u1', db), 'keyPresent');
  assert.deepEqual(db.deleted, []);
});

test('erase: refused without a signed-in caller', async () => {
  const db = fakeDb(new Set(['allowances/u1']));
  assert.equal(await eraseAllowance(undefined, db), 'unauthenticated');
  assert.deepEqual(db.deleted, []);
});
