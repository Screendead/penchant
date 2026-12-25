import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import { after, before, beforeEach, describe, it } from 'node:test';

import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  Bytes,
  Timestamp,
  addDoc,
  collection,
  deleteDoc,
  deleteField,
  disableNetwork,
  doc,
  documentId,
  enableNetwork,
  getCountFromServer,
  getDoc,
  getDocs,
  limit,
  onSnapshot,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  endAt,
  startAfter,
  startAt,
  updateDoc,
  waitForPendingWrites,
  where,
  writeBatch,
} from 'firebase/firestore';

// Without an explicit host the library falls back to the default port, which may
// belong to an unrelated emulator; only run under `firebase emulators:exec`.
const emulatorHost = process.env.FIRESTORE_EMULATOR_HOST;
if (!emulatorHost) {
  throw new Error('FIRESTORE_EMULATOR_HOST is unset; run via `npm test`.');
}
const separator = emulatorHost.lastIndexOf(':');

const ALICE = 'alice';
const BOB = 'bob';
const createdAt = Timestamp.fromDate(new Date('2026-01-01T12:00:00Z'));

let testEnv;

const asAlice = () => testEnv.authenticatedContext(ALICE).firestore();
const asBob = () => testEnv.authenticatedContext(BOB).firestore();
const asGuest = () => testEnv.unauthenticatedContext().firestore();

const vice = (overrides = {}) => ({
  name: 'Coffee',
  unit: 'drink',
  ownerID: ALICE,
  createdAt: serverTimestamp(),
  archived: false,
  category: 'caffeine',
  ...overrides,
});

const activity = (overrides = {}) => ({
  createdAt: new Date('2026-01-02T08:30:00Z'),
  ownerID: ALICE,
  quantity: 2,
  viceID: 'aliceVice',
  ...overrides,
});

// A Sealer envelope's size: 29 bytes of version, nonce and tag around a padded plaintext.
const bytesOf = (length, fill = 1) => Bytes.fromUint8Array(new Uint8Array(length).fill(fill));
const envelope = bytesOf(29 + 64);

// What the app creates: content only inside `sealed`.
const newVice = (overrides = {}) => ({
  sealed: envelope,
  ownerID: ALICE,
  createdAt: serverTimestamp(),
  archived: false,
  ...overrides,
});

const newActivity = (overrides = {}) => activity({ sealed: envelope, ...overrides });

const without = (data, key) => {
  const copy = { ...data };
  delete copy[key];
  return copy;
};

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: 'demo-tracker',
    firestore: {
      rules: readFileSync(new URL('../../firestore.rules', import.meta.url), 'utf8'),
      host: emulatorHost.slice(0, separator),
      port: Number(emulatorHost.slice(separator + 1)),
    },
  });
});

beforeEach(async () => {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'vices/aliceVice'), vice({ createdAt }));
    // admin/populateFirestore.js shape, written before `archived` existed.
    await setDoc(doc(db, 'vices/aliceLegacyVice'), {
      name: 'Booze',
      unit: 'drink',
      ownerID: ALICE,
      createdAt,
    });
    await setDoc(doc(db, 'vices/aliceUnknownUnitVice'), {
      name: 'Snus',
      unit: 'pouch',
      ownerID: ALICE,
      createdAt,
    });
    // Written before names were capped at 60.
    await setDoc(doc(db, 'vices/aliceLongNameVice'), vice({ name: 'x'.repeat(61), createdAt }));
    await setDoc(doc(db, 'vices/bobVice'), vice({ ownerID: BOB, createdAt }));
    await setDoc(doc(db, 'activities/aliceActivity'), activity({ createdAt }));
    await setDoc(doc(db, 'activities/aliceLegacyActivity'), {
      ...activity({ createdAt }),
      note: 'written from the console',
    });
    // Written before quantities had to be positive.
    await setDoc(doc(db, 'activities/aliceZeroActivity'), activity({ quantity: 0, createdAt }));
    // Written before an activity's vice had to exist and belong to its owner.
    await setDoc(doc(db, 'activities/aliceOrphanActivity'), activity({ viceID: 'gone', createdAt }));
    await setDoc(
      doc(db, 'activities/aliceForeignViceActivity'),
      activity({ viceID: 'bobVice', createdAt }),
    );
    await setDoc(
      doc(db, 'activities/bobActivity'),
      activity({ ownerID: BOB, viceID: 'bobVice', createdAt }),
    );
  });
});

after(async () => {
  await testEnv?.cleanup();
});

describe('vices', () => {
  describe('create', () => {
    it('allows the sealed shape TrackerWrites.addVice writes, with a server timestamp', async () => {
      await assertSucceeds(addDoc(collection(asAlice(), 'vices'), newVice()));
      await assertSucceeds(setDoc(doc(collection(asAlice(), 'vices')), newVice()));
    });

    it('allows an envelope at either padding bound (64 and 4096 bytes of plaintext)', async () => {
      for (const sealed of [bytesOf(29 + 64), bytesOf(29 + 4096)]) {
        await assertSucceeds(addDoc(collection(asAlice(), 'vices'), newVice({ sealed })));
      }
    });

    it('denies a plaintext vice, however valid its content', async () => {
      const plaintext = [
        vice(),
        without(vice(), 'category'),
        ...['item', 'time', 'puff', 'drink', 'minute', 'hour'].map((unit) => vice({ unit })),
      ];
      for (const data of plaintext) {
        await assertFails(addDoc(collection(asAlice(), 'vices'), data));
      }
    });

    it('denies plaintext content beside the envelope', async () => {
      for (const content of [{ name: 'Coffee' }, { unit: 'drink' }, { category: 'caffeine' }]) {
        await assertFails(addDoc(collection(asAlice(), 'vices'), newVice(content)));
      }
    });

    it('denies creating a vice owned by someone else', async () => {
      await assertFails(addDoc(collection(asAlice(), 'vices'), newVice({ ownerID: BOB })));
    });

    it('denies unauthenticated creates', async () => {
      await assertFails(addDoc(collection(asGuest(), 'vices'), newVice()));
    });

    it('denies a missing required field', async () => {
      for (const key of ['sealed', 'ownerID', 'createdAt', 'archived']) {
        await assertFails(addDoc(collection(asAlice(), 'vices'), without(newVice(), key)));
      }
    });

    it('denies an unknown field', async () => {
      await assertFails(addDoc(collection(asAlice(), 'vices'), newVice({ colour: 'red' })));
    });

    it('denies wrong types and invalid values', async () => {
      const bad = [
        { createdAt: '2026-01-01' },
        { archived: 'false' },
        { ownerID: null },
        { sealed: 'not bytes' },
        { sealed: bytesOf(29) },
        { sealed: bytesOf(4126) },
      ];
      for (const overrides of bad) {
        await assertFails(addDoc(collection(asAlice(), 'vices'), newVice(overrides)));
      }
    });
  });

  describe('read', () => {
    it('allows the owner to get their vice', async () => {
      await assertSucceeds(getDoc(doc(asAlice(), 'vices/aliceVice')));
    });

    it('allows the owner to get a legacy vice', async () => {
      await assertSucceeds(getDoc(doc(asAlice(), 'vices/aliceLegacyVice')));
    });

    it('allows the owner to get a legacy vice whose name is over 60', async () => {
      await assertSucceeds(getDoc(doc(asAlice(), 'vices/aliceLongNameVice')));
    });

    it('allows the vice list query', async () => {
      await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'vices'),
            orderBy('createdAt', 'desc'),
            where('ownerID', '==', ALICE),
          ),
        ),
      );
    });

    it('allows the unarchived vice list query', async () => {
      await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'vices'),
            where('ownerID', '==', ALICE),
            where('archived', '==', false),
            orderBy('createdAt', 'desc'),
          ),
        ),
      );
    });

    it('denies a query not constrained to the caller', async () => {
      await assertFails(getDocs(collection(asAlice(), 'vices')));
      await assertFails(
        getDocs(query(collection(asAlice(), 'vices'), where('ownerID', '==', BOB))),
      );
    });

    it('denies a non-owner get', async () => {
      await assertFails(getDoc(doc(asBob(), 'vices/aliceVice')));
    });

    it('denies an unauthenticated get', async () => {
      await assertFails(getDoc(doc(asGuest(), 'vices/aliceVice')));
    });
  });

  describe('update', () => {
    it('allows the owner to archive and unarchive', async () => {
      const ref = doc(asAlice(), 'vices/aliceVice');
      await assertSucceeds(updateDoc(ref, { archived: true }));
      await assertSucceeds(updateDoc(ref, { archived: false }));
    });

    it('allows archiving a legacy vice that lacks `archived`', async () => {
      await assertSucceeds(updateDoc(doc(asAlice(), 'vices/aliceLegacyVice'), { archived: true }));
    });

    it('allows archiving a vice whose unit is outside the enum', async () => {
      await assertSucceeds(
        updateDoc(doc(asAlice(), 'vices/aliceUnknownUnitVice'), { archived: true }),
      );
    });

    it('allows archiving or changing the unit of a vice whose name is over 60', async () => {
      const ref = doc(asAlice(), 'vices/aliceLongNameVice');
      await assertSucceeds(updateDoc(ref, { archived: true }));
      await assertSucceeds(updateDoc(ref, { unit: 'item' }));
      await assertSucceeds(updateDoc(ref, { name: 'x'.repeat(60) }));
    });

    // Mirrors lib/data/limits.dart; the app writes these only sealed.
    it('bounds a plaintext unit label, its singular, cost per unit and currency', async () => {
      const ref = doc(asAlice(), 'vices/aliceVice');
      await assertSucceeds(updateDoc(ref, { unitLabel: 'x'.repeat(20) }));
      await assertSucceeds(updateDoc(ref, { unitSingular: 'x'.repeat(20) }));
      await assertSucceeds(updateDoc(ref, { costPerUnit: 2.5 }));
      await assertSucceeds(updateDoc(ref, { costPerUnit: 100000 }));
      await assertSucceeds(updateDoc(ref, { currency: 'GBP' }));
      for (const bad of [
        { unitLabel: '' },
        { unitLabel: 'x'.repeat(21) },
        { unitLabel: 3 },
        { unitSingular: '' },
        { unitSingular: 'x'.repeat(21) },
        { unitSingular: 3 },
        { costPerUnit: 0 },
        { costPerUnit: -1 },
        { costPerUnit: 100001 },
        { costPerUnit: '2' },
        { currency: 'gbp' },
        { currency: 'GBPX' },
        { currency: 'GB' },
      ]) {
        await assertFails(updateDoc(ref, bad));
      }
      await assertFails(updateDoc(ref, { unitLabel: deleteField() }));
      await assertFails(updateDoc(ref, { unitSingular: deleteField() }));
    });

    it('bounds a plaintext line amount and period', async () => {
      const ref = doc(asAlice(), 'vices/aliceVice');
      await assertSucceeds(updateDoc(ref, { lineAmount: 2.5 }));
      await assertSucceeds(updateDoc(ref, { lineAmount: 100000 }));
      await assertSucceeds(updateDoc(ref, { linePeriod: 'day' }));
      await assertSucceeds(updateDoc(ref, { linePeriod: 'week' }));
      for (const bad of [
        { lineAmount: 0 },
        { lineAmount: -1 },
        { lineAmount: 100001 },
        { lineAmount: '2' },
        { linePeriod: 'month' },
        { linePeriod: 'Day' },
        { linePeriod: '' },
        { linePeriod: 1 },
      ]) {
        await assertFails(updateDoc(ref, bad));
      }
    });

    it('denies renaming to more than 60 characters', async () => {
      await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), { name: 'x'.repeat(61) }));
      await assertFails(
        updateDoc(doc(asAlice(), 'vices/aliceLongNameVice'), { name: 'x'.repeat(62) }),
      );
    });

    // Pins the unit lib/data/limits.dart measures in: each emoji is two UTF-16 code units.
    it('counts a new name in UTF-16 code units', async () => {
      const ref = doc(asAlice(), 'vices/aliceVice');
      await assertSucceeds(updateDoc(ref, { name: '😀'.repeat(30) }));
      await assertFails(updateDoc(ref, { name: '😀'.repeat(31) }));
    });

    it('denies a non-bool archived', async () => {
      await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), { archived: 'yes' }));
    });

    it('allows adding a category to a legacy vice and changing it', async () => {
      const ref = doc(asAlice(), 'vices/aliceLegacyVice');
      await assertSucceeds(updateDoc(ref, { category: 'alcohol' }));
      await assertSucceeds(updateDoc(ref, { category: 'other' }));
      await assertSucceeds(
        updateDoc(doc(asAlice(), 'vices/aliceUnknownUnitVice'), { category: 'nicotine' }),
      );
    });

    it('denies an invalid category on update', async () => {
      const ref = doc(asAlice(), 'vices/aliceVice');
      await assertFails(updateDoc(ref, { category: 'sugar' }));
      await assertFails(updateDoc(ref, { category: 1 }));
      await assertFails(updateDoc(doc(asBob(), 'vices/aliceVice'), { category: 'food' }));
    });

    it('denies an invalid rename', async () => {
      await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), { name: '' }));
      await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), { unit: 'pouch' }));
    });

    it('denies changing createdAt or adding a field', async () => {
      const ref = doc(asAlice(), 'vices/aliceVice');
      await assertFails(updateDoc(ref, { createdAt: Timestamp.now() }));
      await assertFails(updateDoc(ref, { colour: 'red' }));
    });

    it('denies the owner reassigning ownerID', async () => {
      const ref = doc(asAlice(), 'vices/aliceVice');
      await assertFails(updateDoc(ref, { ownerID: BOB }));
      await assertFails(setDoc(ref, vice({ ownerID: BOB, createdAt })));
    });

    it('denies a non-owner update', async () => {
      await assertFails(updateDoc(doc(asBob(), 'vices/aliceVice'), { archived: true }));
    });

    it("denies a non-owner overwriting with their own ownerID", async () => {
      await assertFails(setDoc(doc(asBob(), 'vices/aliceVice'), vice({ ownerID: BOB })));
      await assertFails(updateDoc(doc(asBob(), 'vices/aliceVice'), { ownerID: BOB }));
    });

    it('denies an unauthenticated update', async () => {
      await assertFails(updateDoc(doc(asGuest(), 'vices/aliceVice'), { archived: true }));
    });
  });

  describe('delete', () => {
    it('allows the owner to delete, including a legacy vice', async () => {
      await assertSucceeds(deleteDoc(doc(asAlice(), 'vices/aliceVice')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'vices/aliceLegacyVice')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'vices/aliceLongNameVice')));
    });

    it('denies a non-owner delete', async () => {
      await assertFails(deleteDoc(doc(asBob(), 'vices/aliceVice')));
    });

    it('denies an unauthenticated delete', async () => {
      await assertFails(deleteDoc(doc(asGuest(), 'vices/aliceVice')));
    });

    // resource is null, so ownsExisting() cannot hold: a repeat delete is denied, not a no-op.
    it('denies deleting a missing document, even its last owner', async () => {
      const ref = doc(asAlice(), 'vices/aliceVice');
      await assertSucceeds(deleteDoc(ref));
      await assertFails(deleteDoc(ref));
    });
  });
});

describe('activities', () => {
  describe('create', () => {
    it('allows the sealed shape TrackerWrites.recordActivity writes, with add()', async () => {
      await assertSucceeds(addDoc(collection(asAlice(), 'activities'), newActivity()));
    });

    it('allows the same shape written with doc().set()', async () => {
      await assertSucceeds(setDoc(doc(collection(asAlice(), 'activities')), newActivity()));
    });

    it('allows an envelope at either padding bound (64 and 4096 bytes of plaintext)', async () => {
      for (const sealed of [bytesOf(29 + 64), bytesOf(29 + 4096)]) {
        await assertSucceeds(addDoc(collection(asAlice(), 'activities'), newActivity({ sealed })));
      }
    });

    it('allows a quantity of 1', async () => {
      await assertSucceeds(addDoc(collection(asAlice(), 'activities'), newActivity({ quantity: 1 })));
    });

    it('denies a zero or negative quantity', async () => {
      await assertFails(addDoc(collection(asAlice(), 'activities'), newActivity({ quantity: 0 })));
      await assertFails(addDoc(collection(asAlice(), 'activities'), newActivity({ quantity: -1 })));
    });

    it("allows recording against the owner's legacy or archived vice", async () => {
      await assertSucceeds(
        addDoc(collection(asAlice(), 'activities'), newActivity({ viceID: 'aliceLegacyVice' })),
      );
      await assertSucceeds(updateDoc(doc(asAlice(), 'vices/aliceVice'), { archived: true }));
      await assertSucceeds(addDoc(collection(asAlice(), 'activities'), newActivity()));
    });

    it("denies recording against another user's vice", async () => {
      await assertFails(
        addDoc(collection(asAlice(), 'activities'), newActivity({ viceID: 'bobVice' })),
      );
    });

    it('denies recording against a vice that does not exist', async () => {
      for (const viceID of ['gone', '', 'aliceVice/activities/x']) {
        await assertFails(addDoc(collection(asAlice(), 'activities'), newActivity({ viceID })));
      }
    });

    it('denies recording against a vice deleted earlier', async () => {
      await assertSucceeds(deleteDoc(doc(asAlice(), 'vices/aliceVice')));
      await assertFails(addDoc(collection(asAlice(), 'activities'), newActivity()));
    });

    // get() reads committed state; seeing the batch's own vice would need getAfter().
    it('denies a batch that creates the vice and its first activity together', async () => {
      const db = asAlice();
      const viceRef = doc(collection(db, 'vices'));
      const batch = writeBatch(db);
      batch.set(viceRef, newVice());
      batch.set(doc(collection(db, 'activities')), newActivity({ viceID: viceRef.id }));
      await assertFails(batch.commit());
    });

    it('denies creating an activity owned by someone else', async () => {
      await assertFails(addDoc(collection(asAlice(), 'activities'), newActivity({ ownerID: BOB })));
    });

    it('denies unauthenticated creates', async () => {
      await assertFails(addDoc(collection(asGuest(), 'activities'), newActivity()));
    });

    it('denies a missing required field', async () => {
      for (const key of ['viceID', 'quantity', 'ownerID', 'createdAt', 'sealed']) {
        await assertFails(addDoc(collection(asAlice(), 'activities'), without(newActivity(), key)));
      }
    });

    it('denies an unknown field', async () => {
      await assertFails(addDoc(collection(asAlice(), 'activities'), newActivity({ note: 'hi' })));
    });

    it('allows an optional positive amount, whole or decimal', async () => {
      for (const amount of [1.5, 0.25, 2]) {
        await assertSucceeds(
          addDoc(collection(asAlice(), 'activities'), newActivity({ amount, quantity: Math.ceil(amount) })),
        );
      }
    });

    it('denies a zero, negative or non-number amount', async () => {
      for (const amount of [0, -1.5, '1.5', null, true]) {
        await assertFails(addDoc(collection(asAlice(), 'activities'), newActivity({ amount })));
      }
    });

    it('denies wrong types', async () => {
      const bad = [
        { quantity: 2.5 },
        { quantity: '2' },
        { viceID: 7 },
        { createdAt: '2026-01-02' },
        { sealed: 'not bytes' },
        { sealed: bytesOf(29) },
        { sealed: bytesOf(4126) },
      ];
      for (const overrides of bad) {
        await assertFails(addDoc(collection(asAlice(), 'activities'), newActivity(overrides)));
      }
    });

    it('denies a plaintext activity, with or without triggers', async () => {
      for (const data of [activity(), activity({ triggers: ['work/meeting'] }), activity({ triggers: [] })]) {
        await assertFails(addDoc(collection(asAlice(), 'activities'), data));
      }
    });

    it('denies plaintext triggers beside the envelope, valid or not', async () => {
      for (const triggers of [[], ['work/meeting'], ['feeling/stressed', 'Late train'], [''], 'work/meeting']) {
        await assertFails(addDoc(collection(asAlice(), 'activities'), newActivity({ triggers })));
      }
    });
  });

  describe('read', () => {
    it('allows the owner to get their activity', async () => {
      await assertSucceeds(getDoc(doc(asAlice(), 'activities/aliceActivity')));
    });

    it('allows the owner to get a legacy activity with a zero quantity', async () => {
      await assertSucceeds(getDoc(doc(asAlice(), 'activities/aliceZeroActivity')));
    });

    it("allows the owner to get a legacy activity whose vice is missing or someone else's", async () => {
      await assertSucceeds(getDoc(doc(asAlice(), 'activities/aliceOrphanActivity')));
      await assertSucceeds(getDoc(doc(asAlice(), 'activities/aliceForeignViceActivity')));
    });

    it('allows the day-window query, across every vice', async () => {
      const day = await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'activities'),
            where('ownerID', '==', ALICE),
            where('createdAt', '>=', Timestamp.fromDate(new Date('2026-01-01T00:00:00Z'))),
            where('createdAt', '<', Timestamp.fromDate(new Date('2026-01-02T00:00:00Z'))),
            orderBy('createdAt', 'desc'),
          ),
        ),
      );
      assert.ok(day.docs.length > 0);
      assert.ok(day.docs.every((d) => d.get('ownerID') === ALICE));
    });

    it('allows a page of the history query', async () => {
      await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'activities'),
            where('viceID', '==', 'aliceVice'),
            where('ownerID', '==', ALICE),
            orderBy('createdAt', 'desc'),
            limit(51),
          ),
        ),
      );
    });

    it("allows counting a vice's activities on the server", async () => {
      const counted = await assertSucceeds(
        getCountFromServer(
          query(
            collection(asAlice(), 'activities'),
            where('viceID', '==', 'aliceVice'),
            where('ownerID', '==', ALICE),
          ),
        ),
      );
      assert.ok(counted.data().count > 0);
    });

    it("denies counting someone else's activities", async () => {
      await assertFails(
        getCountFromServer(
          query(collection(asAlice(), 'activities'), where('viceID', '==', 'bobVice')),
        ),
      );
    });

    it("fails the editor's listener once its activity is deleted", async () => {
      const db = asAlice();
      const seen = [];
      const errors = [];
      let first;
      const firstSnapshot = new Promise((resolve) => {
        first = resolve;
      });
      const unsubscribe = onSnapshot(
        doc(db, 'activities/aliceActivity'),
        { includeMetadataChanges: true },
        (snapshot) => {
          seen.push({ exists: snapshot.exists(), fromCache: snapshot.metadata.fromCache });
          first();
        },
        (error) => errors.push(error.code),
      );
      try {
        await firstSnapshot;
        // Resolves on the server's acknowledgement, not the local write.
        await deleteDoc(doc(db, 'activities/aliceActivity'));
        await waitForPendingWrites(db);
        await new Promise((resolve) => setTimeout(resolve, 500));
      } finally {
        unsubscribe();
      }
      // The local delete reports the document gone; the server then re-runs the
      // get rule against a missing document and denies it.
      assert.equal(seen[0].exists, true);
      assert.equal(seen.at(-1).exists, false);
      assert.deepEqual(errors, ['permission-denied']);
    });

    it('denies getting a missing activity, even to a signed-in user', async () => {
      await assertFails(getDoc(doc(asAlice(), 'activities/missing')));
      await assertFails(
        getDocs(
          query(
            collection(asAlice(), 'activities'),
            where('ownerID', '==', ALICE),
            where(documentId(), '==', 'missing'),
          ),
        ),
      );
    });

    // TrackerWrites.serverDocument: how a launch checks what became of a write
    // an earlier launch queued, where a get of a missing document is denied.
    for (const [path, id] of [
      ['vices', 'aliceVice'],
      ['activities', 'aliceActivity'],
    ]) {
      it(`allows the owner to look up one ${path} document by id, there or missing`, async () => {
        const lookUp = (documentID) =>
          getDocs(
            query(
              collection(asAlice(), path),
              where('ownerID', '==', ALICE),
              orderBy(documentId()),
              startAt(documentID),
              endAt(documentID),
            ),
          );
        assert.equal((await assertSucceeds(lookUp(id))).size, 1);
        assert.equal((await assertSucceeds(lookUp('missing'))).size, 0);
      });
    }

    it('denies a query not constrained to the caller', async () => {
      await assertFails(getDocs(collection(asAlice(), 'activities')));
      await assertFails(
        getDocs(
          query(
            collection(asAlice(), 'activities'),
            where('viceID', '==', 'bobVice'),
            where('ownerID', '==', BOB),
          ),
        ),
      );
    });

    it('denies a non-owner get', async () => {
      await assertFails(getDoc(doc(asBob(), 'activities/aliceActivity')));
    });

    it('denies an unauthenticated get', async () => {
      await assertFails(getDoc(doc(asGuest(), 'activities/aliceActivity')));
    });
  });

  describe('update', () => {
    it('allows the shape the activity editor writes', async () => {
      await assertSucceeds(
        updateDoc(doc(asAlice(), 'activities/aliceActivity'), {
          createdAt: new Date('2026-01-03T09:00:00Z'),
          quantity: 5,
        }),
      );
    });

    it("allows editing a legacy activity whose vice is missing or someone else's", async () => {
      for (const id of ['aliceOrphanActivity', 'aliceForeignViceActivity']) {
        const ref = doc(asAlice(), `activities/${id}`);
        await assertSucceeds(updateDoc(ref, { quantity: 4 }));
        await assertSucceeds(updateDoc(ref, { createdAt: new Date('2026-01-03T09:00:00Z') }));
      }
    });

    it('allows editing a legacy activity carrying an extra field', async () => {
      await assertSucceeds(
        updateDoc(doc(asAlice(), 'activities/aliceLegacyActivity'), { quantity: 3 }),
      );
    });

    it('allows moving a legacy zero-quantity activity, or fixing its quantity', async () => {
      const ref = doc(asAlice(), 'activities/aliceZeroActivity');
      await assertSucceeds(updateDoc(ref, { createdAt: new Date('2026-01-03T09:00:00Z') }));
      await assertSucceeds(updateDoc(ref, { quantity: 1 }));
    });

    it('allows the editor writing back an unchanged zero quantity with a new time', async () => {
      await assertSucceeds(
        updateDoc(doc(asAlice(), 'activities/aliceZeroActivity'), {
          createdAt: new Date('2026-01-03T09:00:00Z'),
          quantity: 0,
        }),
      );
    });

    it('denies changing a quantity to zero or below', async () => {
      const ref = doc(asAlice(), 'activities/aliceActivity');
      await assertFails(updateDoc(ref, { quantity: 0 }));
      await assertFails(updateDoc(ref, { quantity: -1 }));
      await assertFails(updateDoc(doc(asAlice(), 'activities/aliceZeroActivity'), { quantity: -1 }));
    });

    it('allows adding, changing or removing an amount', async () => {
      const ref = doc(asAlice(), 'activities/aliceActivity');
      await assertSucceeds(updateDoc(ref, { amount: 1.5, quantity: 2 }));
      await assertSucceeds(updateDoc(ref, { amount: 0.75 }));
      await assertSucceeds(updateDoc(ref, { amount: deleteField() }));
    });

    it('allows adding an amount to a legacy activity', async () => {
      for (const id of ['aliceZeroActivity', 'aliceLegacyActivity', 'aliceOrphanActivity']) {
        await assertSucceeds(updateDoc(doc(asAlice(), `activities/${id}`), { amount: 2.5 }));
      }
    });

    it('denies changing an amount to zero, below or a non-number', async () => {
      const ref = doc(asAlice(), 'activities/aliceActivity');
      for (const amount of [0, -0.5, '2', null]) {
        await assertFails(updateDoc(ref, { amount }));
      }
    });

    it('denies wrong types', async () => {
      const ref = doc(asAlice(), 'activities/aliceActivity');
      await assertFails(updateDoc(ref, { quantity: '3' }));
      await assertFails(updateDoc(ref, { quantity: 1.5 }));
      await assertFails(updateDoc(ref, { createdAt: 'yesterday' }));
    });

    it('allows setting, changing and clearing triggers', async () => {
      const ref = doc(asAlice(), 'activities/aliceActivity');
      await assertSucceeds(updateDoc(ref, { triggers: ['work/meeting', 'Late train'] }));
      await assertSucceeds(updateDoc(ref, { triggers: ['body/tired'], quantity: 3 }));
      await assertSucceeds(updateDoc(ref, { triggers: [] }));
    });

    it('allows adding triggers to legacy activities that never had them', async () => {
      for (const id of ['aliceLegacyActivity', 'aliceZeroActivity', 'aliceOrphanActivity']) {
        await assertSucceeds(
          updateDoc(doc(asAlice(), `activities/${id}`), { triggers: ['routine/morning'] }),
        );
      }
    });

    it('denies invalid triggers on update', async () => {
      const ref = doc(asAlice(), 'activities/aliceActivity');
      for (const triggers of [
        'work',
        [7],
        [''],
        ['x'.repeat(61)],
        Array.from({ length: 11 }, (_, i) => `t${i}`),
      ]) {
        await assertFails(updateDoc(ref, { triggers }));
      }
    });

    it('denies moving the activity to another vice', async () => {
      await assertFails(updateDoc(doc(asAlice(), 'activities/aliceActivity'), { viceID: 'other' }));
    });

    it('denies the owner reassigning ownerID', async () => {
      const ref = doc(asAlice(), 'activities/aliceActivity');
      await assertFails(updateDoc(ref, { ownerID: BOB }));
      await assertFails(setDoc(ref, activity({ ownerID: BOB })));
    });

    it('denies a non-owner update', async () => {
      await assertFails(updateDoc(doc(asBob(), 'activities/aliceActivity'), { quantity: 9 }));
    });

    it("denies a non-owner overwriting with their own ownerID", async () => {
      await assertFails(
        setDoc(doc(asBob(), 'activities/aliceActivity'), activity({ ownerID: BOB })),
      );
    });

    it('denies an unauthenticated update', async () => {
      await assertFails(updateDoc(doc(asGuest(), 'activities/aliceActivity'), { quantity: 9 }));
    });
  });

  describe('delete', () => {
    it('allows Undo: the owner deletes the activity they just recorded', async () => {
      const ref = doc(collection(asAlice(), 'activities'));
      await assertSucceeds(setDoc(ref, newActivity()));
      await assertSucceeds(deleteDoc(ref));
    });

    it('allows the owner to delete an existing activity', async () => {
      await assertSucceeds(deleteDoc(doc(asAlice(), 'activities/aliceActivity')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'activities/aliceLegacyActivity')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'activities/aliceZeroActivity')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'activities/aliceOrphanActivity')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'activities/aliceForeignViceActivity')));
    });

    it('denies a non-owner delete', async () => {
      await assertFails(deleteDoc(doc(asBob(), 'activities/aliceActivity')));
    });

    it('denies an unauthenticated delete', async () => {
      await assertFails(deleteDoc(doc(asGuest(), 'activities/aliceActivity')));
    });

    // resource is null, so ownsExisting() cannot hold: a repeat delete is denied, not a no-op.
    it('denies deleting a missing document, even its last owner', async () => {
      const ref = doc(asAlice(), 'activities/aliceActivity');
      await assertSucceeds(deleteDoc(ref));
      await assertFails(deleteDoc(ref));
    });
  });
});

// The query shapes lib/account/account.dart uses for export and deletion.
describe('account export and deletion', () => {
  const owned = (db, collectionName) =>
    query(collection(db, collectionName), where('ownerID', '==', ALICE));

  it('allows the export query, one page after another, and returns only the owner\'s documents', async () => {
    const ids = [];
    let page = query(owned(asAlice(), 'activities'), orderBy(documentId()), limit(2));
    for (;;) {
      const snapshot = await assertSucceeds(getDocs(page));
      ids.push(...snapshot.docs.map((d) => d.id));
      if (snapshot.docs.length < 2) break;
      page = query(
        owned(asAlice(), 'activities'),
        orderBy(documentId()),
        startAfter(snapshot.docs.at(-1)),
        limit(2),
      );
    }
    assert.deepEqual(ids, [
      'aliceActivity',
      'aliceForeignViceActivity',
      'aliceLegacyActivity',
      'aliceOrphanActivity',
      'aliceZeroActivity',
    ]);
  });

  it('allows a batch deleting every document the owner holds, legacy ones included', async () => {
    const db = asAlice();
    for (const collectionName of ['activities', 'vices']) {
      const snapshot = await assertSucceeds(getDocs(query(owned(db, collectionName), limit(500))));
      const batch = writeBatch(db);
      snapshot.docs.forEach((d) => batch.delete(d.ref));
      await assertSucceeds(batch.commit());
      assert.equal((await getDocs(owned(db, collectionName))).size, 0);
    }
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const admin = context.firestore();
      assert.ok((await getDoc(doc(admin, 'vices/bobVice'))).exists());
      assert.ok((await getDoc(doc(admin, 'activities/bobActivity'))).exists());
    });
  });

  it('denies a deletion batch that reaches another owner\'s document', async () => {
    const db = asAlice();
    const batch = writeBatch(db);
    batch.delete(doc(db, 'vices/aliceVice'));
    batch.delete(doc(db, 'vices/bobVice'));
    await assertFails(batch.commit());
  });
});

// lib/crypto/plaintext_migrator.dart's one update per legacy document. An
// activity seals only its triggers; its quantity and amount stay plaintext.
describe('sealing plaintext on first launch', () => {
  const sealed = (fill = 1) => Bytes.fromUint8Array(new Uint8Array(29 + 64).fill(fill));
  // Deleting a field the document lacks changes nothing, as the migrator's
  // update for a vice without a category does not delete one.
  const sealVice = (extra = {}) => ({
    sealed: sealed(),
    name: deleteField(),
    unit: deleteField(),
    category: deleteField(),
    ...extra,
  });

  it('seals a legacy activity\'s triggers, keeping its quantity and amount', async () => {
    await testEnv.withSecurityRulesDisabled((context) =>
      setDoc(doc(context.firestore(), 'activities/aliceLegacyTriggered'), {
        viceID: 'aliceVice',
        quantity: 0,
        amount: 0.5,
        ownerID: ALICE,
        createdAt,
        triggers: ['social'],
      }),
    );
    const ref = doc(asAlice(), 'activities/aliceLegacyTriggered');
    await assertFails(updateDoc(ref, { sealed: sealed() }));
    await assertSucceeds(updateDoc(ref, { sealed: sealed(), triggers: deleteField() }));
    const stored = (await getDoc(ref)).data();
    assert.deepEqual(Object.keys(stored).sort(), [
      'amount',
      'createdAt',
      'ownerID',
      'quantity',
      'sealed',
      'viceID',
    ]);
  });

  it('allows the owner to seal a vice, removing name, unit and category', async () => {
    const ref = doc(asAlice(), 'vices/aliceVice');
    await assertSucceeds(updateDoc(ref, sealVice()));
    const stored = (await getDoc(ref)).data();
    assert.deepEqual(Object.keys(stored).sort(), ['archived', 'createdAt', 'ownerID', 'sealed']);
  });

  it('allows sealing legacy vices: no `archived`, a unit outside the enum, a long name', async () => {
    for (const id of ['aliceLegacyVice', 'aliceUnknownUnitVice', 'aliceLongNameVice']) {
      await assertSucceeds(updateDoc(doc(asAlice(), `vices/${id}`), sealVice()));
    }
  });

  it('allows sealing a vice that has no unit', async () => {
    await testEnv.withSecurityRulesDisabled((context) =>
      setDoc(doc(context.firestore(), 'vices/aliceNoUnit'), {
        name: 'Tea',
        ownerID: ALICE,
        createdAt,
      }),
    );
    await assertSucceeds(
      updateDoc(doc(asAlice(), 'vices/aliceNoUnit'), { sealed: sealed(), name: deleteField() }),
    );
  });

  it('allows sealing in a batch, as the migrator commits', async () => {
    const db = asAlice();
    const batch = writeBatch(db);
    batch.update(doc(db, 'vices/aliceVice'), sealVice());
    batch.update(doc(db, 'vices/aliceLegacyVice'), sealVice());
    await assertSucceeds(batch.commit());
  });

  it('keeps a plaintext and a sealed vice of one user readable side by side', async () => {
    await assertSucceeds(updateDoc(doc(asAlice(), 'vices/aliceVice'), sealVice()));
    await assertSucceeds(getDoc(doc(asAlice(), 'vices/aliceVice')));
    await assertSucceeds(getDoc(doc(asAlice(), 'vices/aliceLegacyVice')));
    await assertSucceeds(updateDoc(doc(asAlice(), 'vices/aliceLegacyVice'), { name: 'Tea' }));
  });

  // lib/writes/tracker_writes.dart's sealed update deletes every content
  // field, the unit label and price included, whether or not they exist.
  it('allows a sealed update that also deletes an absent unit label and price', async () => {
    await assertSucceeds(updateDoc(doc(asAlice(), 'vices/aliceVice'), sealVice()));
    await assertSucceeds(
      updateDoc(
        doc(asAlice(), 'vices/aliceVice'),
        sealVice({
          unitLabel: deleteField(),
          unitSingular: deleteField(),
          costPerUnit: deleteField(),
          currency: deleteField(),
        }),
      ),
    );
  });

  it('denies a unit label or price in plaintext beside the envelope', async () => {
    await assertSucceeds(updateDoc(doc(asAlice(), 'vices/aliceVice'), sealVice()));
    for (const extra of [{ unitLabel: 'cups' }, { unitSingular: 'cup' }, { costPerUnit: 4.5 }, { currency: 'GBP' }]) {
      await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), extra));
    }
  });

  it('converts a vice holding a plaintext unit label and price', async () => {
    await testEnv.withSecurityRulesDisabled((context) =>
      setDoc(doc(context.firestore(), 'vices/alicePriced'), {
        ...vice({ createdAt }),
        unitLabel: 'cups',
        unitSingular: 'cup',
        costPerUnit: 3.2,
        currency: 'GBP',
      }),
    );
    const ref = doc(asAlice(), 'vices/alicePriced');
    await assertFails(updateDoc(ref, sealVice()));
    await assertSucceeds(
      updateDoc(
        ref,
        sealVice({
          unitLabel: deleteField(),
          unitSingular: deleteField(),
          costPerUnit: deleteField(),
          currency: deleteField(),
        }),
      ),
    );
  });

  it('denies a line in plaintext beside the envelope', async () => {
    await assertSucceeds(updateDoc(doc(asAlice(), 'vices/aliceVice'), sealVice()));
    for (const extra of [{ lineAmount: 3 }, { linePeriod: 'day' }]) {
      await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), extra));
    }
  });

  it('denies sealing that keeps any plaintext', async () => {
    await assertFails(
      updateDoc(doc(asAlice(), 'vices/aliceVice'), { sealed: sealed(), unit: deleteField() }),
    );
    await assertFails(
      updateDoc(doc(asAlice(), 'vices/aliceVice'), { sealed: sealed(), name: deleteField() }),
    );
  });

  it('denies removing plaintext without adding sealed', async () => {
    await assertFails(
      updateDoc(doc(asAlice(), 'vices/aliceVice'), { name: deleteField(), unit: deleteField() }),
    );
    await assertFails(
      updateDoc(doc(asAlice(), 'activities/aliceActivity'), { quantity: deleteField() }),
    );
  });

  it('denies a sealed value that is not bytes', async () => {
    await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), sealVice({ sealed: 'AQID' })));
  });

  it('denies changing a structural field while sealing', async () => {
    const vices = [
      { ownerID: BOB },
      { createdAt: Timestamp.fromDate(new Date('2025-01-01T00:00:00Z')) },
      { note: 'x' },
    ];
    for (const extra of vices) {
      await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), sealVice(extra)));
    }
  });

  it('denies removing sealed once it is there', async () => {
    const ref = doc(asAlice(), 'vices/aliceVice');
    await assertSucceeds(updateDoc(ref, sealVice()));
    await assertFails(updateDoc(ref, { sealed: deleteField() }));
    await assertFails(updateDoc(ref, { sealed: deleteField(), name: 'Tea', unit: 'drink' }));
  });

  it("denies sealing another user's documents", async () => {
    await assertFails(updateDoc(doc(asAlice(), 'vices/bobVice'), sealVice()));
    await assertFails(updateDoc(doc(asGuest(), 'vices/aliceVice'), sealVice()));
  });
});

// New documents may hold their content in one `sealed` envelope instead
// (lib/data/sealed.dart); the structural fields stay plaintext. An envelope is
// bytes: 29 bytes of version, nonce and tag around a padded plaintext of at
// most 4096 (lib/crypto/sealer.dart).
describe('sealed documents', () => {
  const resealed = bytesOf(29 + 256, 2);
  const sealedVice = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    createdAt: serverTimestamp(),
    archived: false,
    ...overrides,
  });
  const sealedActivity = (overrides = {}) => ({
    sealed: envelope,
    quantity: 1,
    createdAt: new Date('2026-01-02T08:30:00Z'),
    ownerID: ALICE,
    viceID: 'aliceVice',
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'vices/aliceSealedVice'), sealedVice({ createdAt }));
      await setDoc(doc(db, 'activities/aliceSealedActivity'), sealedActivity({ createdAt }));
    });
  });

  describe('vices', () => {
    it('creates a sealed vice', async () => {
      await assertSucceeds(setDoc(doc(asAlice(), 'vices/new'), sealedVice()));
    });

    it('refuses a plaintext vice', async () => {
      await assertFails(setDoc(doc(asAlice(), 'vices/new'), vice()));
    });

    it('refuses a sealed vice that also carries a plaintext name or unit', async () => {
      await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice({ name: 'Coffee' })));
      await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice({ unit: 'drink' })));
    });

    it('refuses a sealed vice that carries a plaintext unit label or price', async () => {
      for (const extra of [{ unitLabel: 'cups' }, { unitSingular: 'cup' }, { costPerUnit: 4.5 }, { currency: 'GBP' }]) {
        await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice(extra)));
      }
    });

    it('refuses a sealed vice that carries a plaintext line', async () => {
      for (const extra of [{ lineAmount: 3 }, { linePeriod: 'day' }]) {
        await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice(extra)));
      }
    });

    // lib/data/habit_strength.dart: born sealed, so no plaintext write of
    // it is allowed at all, on a sealed vice or a legacy plaintext one.
    const strengthFields = [
      { strengthUnit: 'ukUnit' },
      { servingMl: 568 },
      { abv: 4.5 },
      { drinkGrams: 14 },
      { caffeineMg: 95 },
    ];

    it('refuses a sealed vice that carries a plaintext strength', async () => {
      for (const extra of strengthFields) {
        await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice(extra)));
      }
    });

    it('refuses a strength written in plaintext to a vice, sealed or not', async () => {
      for (const extra of strengthFields) {
        await assertFails(updateDoc(doc(asAlice(), 'vices/aliceSealedVice'), extra));
        await assertFails(
          updateDoc(doc(asAlice(), 'vices/aliceSealedVice'), { sealed: resealed, ...extra }),
        );
        await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), extra));
      }
      await assertSucceeds(updateDoc(doc(asAlice(), 'vices/aliceSealedVice'), { sealed: resealed }));
    });

    it('refuses a sealed vice without its structural fields', async () => {
      for (const field of ['ownerID', 'createdAt', 'archived']) {
        await assertFails(setDoc(doc(asAlice(), 'vices/new'), without(sealedVice(), field)));
      }
    });

    it('refuses a short, oversized or non-bytes envelope', async () => {
      await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice({ sealed: bytesOf(29) })));
      await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice({ sealed: bytesOf(29 + 4097) })));
      await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice({ sealed: 'A'.repeat(120) })));
      await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice({ sealed: 7 })));
      await assertSucceeds(setDoc(doc(asAlice(), 'vices/new'), sealedVice({ sealed: bytesOf(29 + 4096) })));
    });

    it('refuses a sealed vice for another owner', async () => {
      await assertFails(setDoc(doc(asAlice(), 'vices/new'), sealedVice({ ownerID: BOB })));
    });

    it('reseals and archives a sealed vice', async () => {
      const db = asAlice();
      await assertSucceeds(updateDoc(doc(db, 'vices/aliceSealedVice'), { sealed: resealed }));
      await assertSucceeds(updateDoc(doc(db, 'vices/aliceSealedVice'), { archived: true }));
    });

    it('refuses removing the envelope or adding plaintext beside it', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, 'vices/aliceSealedVice'), { sealed: deleteField() }));
      await assertFails(updateDoc(doc(db, 'vices/aliceSealedVice'), { name: 'Coffee' }));
      await assertFails(updateDoc(doc(db, 'vices/aliceSealedVice'), { sealed: bytesOf(29 + 4097) }));
    });

    it('converts a plaintext vice by sealing it and removing its name, unit and category', async () => {
      await assertSucceeds(
        updateDoc(doc(asAlice(), 'vices/aliceVice'), {
          sealed: envelope,
          name: deleteField(),
          unit: deleteField(),
          category: deleteField(),
        }),
      );
    });

    it('converts a legacy vice whose unit is outside the enum', async () => {
      await assertSucceeds(
        updateDoc(doc(asAlice(), 'vices/aliceUnknownUnitVice'), {
          sealed: envelope,
          name: deleteField(),
          unit: deleteField(),
          category: deleteField(),
        }),
      );
    });

    it('refuses removing a plaintext name without sealing', async () => {
      await assertFails(updateDoc(doc(asAlice(), 'vices/aliceVice'), { name: deleteField() }));
    });

    it('refuses sealing a plaintext vice that keeps its name', async () => {
      await assertFails(
        updateDoc(doc(asAlice(), 'vices/aliceVice'), { sealed: envelope, unit: deleteField() }),
      );
    });

    it('seals a vice category with the name and unit', async () => {
      await assertFails(
        setDoc(doc(asAlice(), 'vices/new'), sealedVice({ category: 'caffeine' })),
      );
      await assertFails(
        updateDoc(doc(asAlice(), 'vices/aliceSealedVice'), { category: 'caffeine' }),
      );
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(
          doc(context.firestore(), 'vices/aliceCategoryVice'),
          vice({ category: 'caffeine' }),
        );
      });
      await assertFails(
        updateDoc(doc(asAlice(), 'vices/aliceCategoryVice'), {
          sealed: envelope,
          name: deleteField(),
          unit: deleteField(),
        }),
      );
      await assertFails(
        updateDoc(doc(asAlice(), 'vices/aliceCategoryVice'), { category: deleteField() }),
      );
      await assertSucceeds(
        updateDoc(doc(asAlice(), 'vices/aliceCategoryVice'), {
          sealed: envelope,
          name: deleteField(),
          unit: deleteField(),
          category: deleteField(),
        }),
      );
    });

    it("refuses Bob's reads and writes of Alice's sealed vice", async () => {
      await assertFails(getDoc(doc(asBob(), 'vices/aliceSealedVice')));
      await assertFails(updateDoc(doc(asBob(), 'vices/aliceSealedVice'), { sealed: resealed }));
    });
  });

  // The quantity and amount stay plaintext beside the envelope (Jack, 2026-11-06).
  describe('activities', () => {
    it('creates an activity with an envelope beside its plaintext quantity', async () => {
      const db = asAlice();
      await assertSucceeds(setDoc(doc(db, 'activities/new'), sealedActivity()));
      await assertSucceeds(
        setDoc(doc(db, 'activities/new2'), sealedActivity({ viceID: 'aliceSealedVice' })),
      );
    });

    it('refuses a plaintext activity', async () => {
      await assertFails(setDoc(doc(asAlice(), 'activities/new'), activity()));
    });

    it("refuses an activity on a vice the writer doesn't own or that is gone", async () => {
      await assertFails(setDoc(doc(asAlice(), 'activities/new'), sealedActivity({ viceID: 'bobVice' })));
      await assertFails(setDoc(doc(asAlice(), 'activities/new'), sealedActivity({ viceID: 'gone' })));
    });

    it('refuses a sealed activity without its quantity or structural fields', async () => {
      for (const field of ['quantity', 'viceID', 'ownerID', 'createdAt']) {
        await assertFails(setDoc(doc(asAlice(), 'activities/new'), without(sealedActivity(), field)));
      }
    });

    it('refuses an oversized or non-bytes envelope', async () => {
      await assertFails(
        setDoc(doc(asAlice(), 'activities/new'), sealedActivity({ sealed: bytesOf(29 + 4097) })),
      );
      await assertFails(setDoc(doc(asAlice(), 'activities/new'), sealedActivity({ sealed: 'x' })));
    });

    it('reseals, requantifies and moves an activity with an envelope', async () => {
      const db = asAlice();
      await assertSucceeds(
        updateDoc(doc(db, 'activities/aliceSealedActivity'), {
          sealed: resealed,
          quantity: 3,
          createdAt: Timestamp.fromDate(new Date('2026-01-03T08:30:00Z')),
        }),
      );
    });

    it('refuses removing the envelope or the quantity', async () => {
      const db = asAlice();
      await assertFails(
        updateDoc(doc(db, 'activities/aliceSealedActivity'), { sealed: deleteField() }),
      );
      await assertFails(
        updateDoc(doc(db, 'activities/aliceSealedActivity'), { quantity: deleteField() }),
      );
    });

    it('keeps an entry\'s own strength inside the envelope', async () => {
      const db = asAlice();
      for (const extra of [{ abv: 6.5 }, { caffeineMg: 120 }]) {
        await assertFails(setDoc(doc(db, 'activities/new'), sealedActivity(extra)));
        await assertFails(updateDoc(doc(db, 'activities/aliceSealedActivity'), extra));
        await assertFails(
          updateDoc(doc(db, 'activities/aliceSealedActivity'), { sealed: resealed, ...extra }),
        );
        await assertFails(updateDoc(doc(db, 'activities/aliceActivity'), extra));
      }
    });

    it('keeps triggers inside the envelope', async () => {
      const db = asAlice();
      await assertFails(
        setDoc(doc(db, 'activities/new'), sealedActivity({ triggers: ['social'] })),
      );
      await assertSucceeds(
        setDoc(doc(db, 'activities/new'), sealedActivity({ amount: 1.5, quantity: 2 })),
      );
      await assertFails(
        updateDoc(doc(db, 'activities/aliceSealedActivity'), { triggers: ['social'] }),
      );
      await assertSucceeds(
        updateDoc(doc(db, 'activities/aliceSealedActivity'), { amount: 2.5, quantity: 3 }),
      );
    });

    it('converts an activity by sealing its triggers and removing them', async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        await setDoc(
          doc(context.firestore(), 'activities/aliceTriggeredActivity'),
          activity({ triggers: ['social', 'Long day'] }),
        );
      });
      const ref = doc(asAlice(), 'activities/aliceTriggeredActivity');
      await assertFails(updateDoc(ref, { sealed: envelope }));
      await assertSucceeds(
        updateDoc(ref, { sealed: envelope, triggers: deleteField(), quantity: 2 }),
      );
      await assertFails(updateDoc(ref, { triggers: ['social'] }));
      await assertSucceeds(updateDoc(ref, { sealed: resealed }));
    });

    it("refuses Bob's reads of Alice's sealed activity", async () => {
      await assertFails(getDoc(doc(asBob(), 'activities/aliceSealedActivity')));
    });

    it('counts sealed and plaintext activities together', async () => {
      const snapshot = await assertSucceeds(
        getCountFromServer(
          query(
            collection(asAlice(), 'activities'),
            where('viceID', '==', 'aliceVice'),
            where('ownerID', '==', ALICE),
          ),
        ),
      );
      assert.equal(snapshot.data().count, 4);
    });
  });
});

// lib/data/day_note.dart: one sealed note per user per local day, under
// `{uid}_{day}`. Text and triggers live only inside the envelope.
describe('dayNotes', () => {
  const DAY = '2026-11-15';
  const aliceNote = `dayNotes/${ALICE}_${DAY}`;
  const newDayNote = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    day: DAY,
    createdAt: serverTimestamp(),
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, `dayNotes/${ALICE}_2026-11-14`), newDayNote({ day: '2026-11-14', createdAt }));
      await setDoc(doc(db, `dayNotes/${BOB}_${DAY}`), newDayNote({ ownerID: BOB, createdAt }));
    });
  });

  describe('create', () => {
    it('allows the owner a sealed note under its day\'s id', async () => {
      await assertSucceeds(setDoc(doc(asAlice(), aliceNote), newDayNote()));
    });

    it('denies a note under another id, another day\'s or another user\'s', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'dayNotes/random'), newDayNote()));
      await assertFails(setDoc(doc(db, `dayNotes/${ALICE}_2026-11-16`), newDayNote()));
      await assertFails(setDoc(doc(db, `dayNotes/${BOB}_2026-11-16`), newDayNote({ day: '2026-11-16' })));
      await assertFails(addDoc(collection(db, 'dayNotes'), newDayNote()));
    });

    it('denies a note owned by someone else, or written signed out', async () => {
      await assertFails(
        setDoc(doc(asAlice(), `dayNotes/${BOB}_2026-11-16`), newDayNote({ ownerID: BOB, day: '2026-11-16' })),
      );
      await assertFails(setDoc(doc(asGuest(), aliceNote), newDayNote()));
    });

    it('denies a note without its envelope, or with content beside it', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, aliceNote), without(newDayNote(), 'sealed')));
      await assertFails(setDoc(doc(db, aliceNote), newDayNote({ text: 'a long day' })));
      await assertFails(setDoc(doc(db, aliceNote), newDayNote({ triggers: ['work/meeting'] })));
      await assertFails(
        setDoc(doc(db, aliceNote), { ...without(newDayNote(), 'sealed'), text: 'a long day', triggers: [] }),
      );
    });

    it('denies a missing or extra field', async () => {
      const db = asAlice();
      for (const key of ['ownerID', 'day', 'createdAt']) {
        await assertFails(setDoc(doc(db, aliceNote), without(newDayNote(), key)));
      }
      await assertFails(setDoc(doc(db, aliceNote), newDayNote({ mood: 3 })));
    });

    it('denies a mistyped or malformed field', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, aliceNote), newDayNote({ createdAt: '2026-11-15' })));
      await assertFails(setDoc(doc(db, aliceNote), newDayNote({ sealed: 'not bytes' })));
      for (const day of ['2026-11-5', '15/11/2026', '2026-11-15T00:00', '']) {
        await assertFails(setDoc(doc(db, `dayNotes/${ALICE}_${day}`), newDayNote({ day })));
      }
    });

    it('bounds the envelope as the other collections do', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, aliceNote), newDayNote({ sealed: bytesOf(29) })));
      await assertFails(setDoc(doc(db, aliceNote), newDayNote({ sealed: bytesOf(4126) })));
      await assertSucceeds(setDoc(doc(db, aliceNote), newDayNote({ sealed: bytesOf(4125) })));
    });
  });

  describe('read', () => {
    it('lets the owner read their note by the query the app makes, and not by others\'', async () => {
      const id = `${ALICE}_2026-11-14`;
      const snapshot = await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'dayNotes'),
            where('ownerID', '==', ALICE),
            orderBy(documentId()),
            startAt(id),
            endAt(id),
          ),
        ),
      );
      assert.deepEqual(snapshot.docs.map((d) => d.id), [id]);
      const missing = `${ALICE}_2026-11-01`;
      const none = await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'dayNotes'),
            where('ownerID', '==', ALICE),
            orderBy(documentId()),
            startAt(missing),
            endAt(missing),
          ),
        ),
      );
      assert.equal(none.size, 0);
    });

    it('denies reading another user\'s note, a missing one, or listing them all', async () => {
      await assertFails(getDoc(doc(asAlice(), `dayNotes/${BOB}_${DAY}`)));
      await assertFails(getDoc(doc(asGuest(), `dayNotes/${ALICE}_2026-11-14`)));
      await assertFails(getDoc(doc(asAlice(), aliceNote)));
      await assertFails(getDocs(collection(asAlice(), 'dayNotes')));
      await assertFails(getDocs(query(collection(asAlice(), 'dayNotes'), where('ownerID', '==', BOB))));
    });
  });

  describe('update', () => {
    const existing = `dayNotes/${ALICE}_2026-11-14`;

    it('lets the owner replace the envelope', async () => {
      await assertSucceeds(updateDoc(doc(asAlice(), existing), { sealed: bytesOf(29 + 256, 2) }));
    });

    it('denies changing the owner, day or creation time', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, existing), { ownerID: BOB }));
      await assertFails(updateDoc(doc(db, existing), { day: DAY }));
      await assertFails(updateDoc(doc(db, existing), { createdAt: serverTimestamp() }));
      // A whole new note over the old one is an update that moves createdAt.
      await assertFails(setDoc(doc(db, existing), newDayNote({ day: '2026-11-14' })));
    });

    it('denies plaintext content, removing the envelope, or an envelope out of bounds', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, existing), { text: 'in plaintext' }));
      await assertFails(updateDoc(doc(db, existing), { triggers: ['work/meeting'] }));
      await assertFails(updateDoc(doc(db, existing), { sealed: deleteField() }));
      await assertFails(updateDoc(doc(db, existing), { sealed: bytesOf(29) }));
      await assertFails(updateDoc(doc(db, existing), { sealed: bytesOf(4126) }));
      await assertFails(updateDoc(doc(db, existing), { sealed: 'not bytes' }));
    });

    it('denies changing another user\'s note', async () => {
      await assertFails(updateDoc(doc(asAlice(), `dayNotes/${BOB}_${DAY}`), { sealed: envelope }));
      await assertFails(updateDoc(doc(asGuest(), existing), { sealed: envelope }));
    });
  });

  describe('delete', () => {
    it('lets the owner delete their note, and nobody else', async () => {
      await assertFails(deleteDoc(doc(asBob(), `dayNotes/${ALICE}_2026-11-14`)));
      await assertFails(deleteDoc(doc(asGuest(), `dayNotes/${ALICE}_2026-11-14`)));
      await assertFails(deleteDoc(doc(asAlice(), `dayNotes/${BOB}_${DAY}`)));
      await assertSucceeds(deleteDoc(doc(asAlice(), `dayNotes/${ALICE}_2026-11-14`)));
    });

    it('allows the account deletion sweep over the owner\'s notes', async () => {
      const db = asAlice();
      const snapshot = await assertSucceeds(
        getDocs(query(collection(db, 'dayNotes'), where('ownerID', '==', ALICE), limit(500))),
      );
      const batch = writeBatch(db);
      snapshot.docs.forEach((d) => batch.delete(d.ref));
      await assertSucceeds(batch.commit());
      assert.equal((await getDocs(query(collection(db, 'dayNotes'), where('ownerID', '==', ALICE)))).size, 0);
    });
  });
});

// data-sync-and-sealing.md section 8: a saved clean day, one per user per
// local day under `{uid}_{day}`, born sealed. Which habits and how it was
// saved live only inside the envelope; `day` is plaintext for the id check.
// Never stamped: it is listened whole by ownerID, with no delta read.
describe('dayStates', () => {
  const DAY = '2026-11-15';
  const aliceState = `dayStates/${ALICE}_${DAY}`;
  const newDayState = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    day: DAY,
    createdAt,
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, `dayStates/${ALICE}_2026-11-14`), newDayState({ day: '2026-11-14' }));
      await setDoc(doc(db, `dayStates/${BOB}_${DAY}`), newDayState({ ownerID: BOB }));
    });
  });

  describe('create', () => {
    it('allows the owner a sealed mark under its day\'s id, with a device or server time', async () => {
      await assertSucceeds(setDoc(doc(asAlice(), aliceState), newDayState()));
      await assertSucceeds(
        setDoc(doc(asAlice(), `dayStates/${ALICE}_2026-11-16`), newDayState({ day: '2026-11-16', createdAt: serverTimestamp() })),
      );
    });

    it('denies a mark under another id, another day\'s or another user\'s', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'dayStates/random'), newDayState()));
      await assertFails(setDoc(doc(db, `dayStates/${ALICE}_2026-11-16`), newDayState()));
      await assertFails(setDoc(doc(db, `dayStates/${BOB}_2026-11-16`), newDayState({ day: '2026-11-16' })));
      await assertFails(setDoc(doc(db, `dayStates/${ALICE}${DAY}`), newDayState()));
      await assertFails(addDoc(collection(db, 'dayStates'), newDayState()));
    });

    it('denies a mark owned by someone else, or written signed out', async () => {
      await assertFails(
        setDoc(doc(asAlice(), `dayStates/${BOB}_2026-11-16`), newDayState({ ownerID: BOB, day: '2026-11-16' })),
      );
      await assertFails(setDoc(doc(asGuest(), aliceState), newDayState()));
    });

    it('denies a mark without its envelope, or with content beside it', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, aliceState), without(newDayState(), 'sealed')));
      await assertFails(setDoc(doc(db, aliceState), newDayState({ clean: ['h-gum'] })));
      await assertFails(setDoc(doc(db, aliceState), newDayState({ clean: 'all' })));
      await assertFails(setDoc(doc(db, aliceState), newDayState({ via: 'need' })));
      await assertFails(setDoc(doc(db, aliceState), newDayState({ v: 1 })));
      await assertFails(
        setDoc(doc(db, aliceState), { ...without(newDayState(), 'sealed'), v: 1, clean: 'all', via: 'need' }),
      );
    });

    it('denies a missing or extra field, an update stamp among them', async () => {
      const db = asAlice();
      for (const key of ['ownerID', 'day', 'createdAt']) {
        await assertFails(setDoc(doc(db, aliceState), without(newDayState(), key)));
      }
      await assertFails(setDoc(doc(db, aliceState), newDayState({ updatedAt: serverTimestamp() })));
      await assertFails(setDoc(doc(db, aliceState), newDayState({ viceID: 'h-gum' })));
    });

    it('denies a mistyped or malformed field', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, aliceState), newDayState({ createdAt: '2026-11-15' })));
      await assertFails(setDoc(doc(db, aliceState), newDayState({ sealed: 'not bytes' })));
      for (const day of ['2026-11-5', '15/11/2026', '2026-11-15T00:00', '']) {
        await assertFails(setDoc(doc(db, `dayStates/${ALICE}_${day}`), newDayState({ day })));
      }
    });

    it('bounds the envelope as the other collections do', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, aliceState), newDayState({ sealed: bytesOf(29) })));
      await assertFails(setDoc(doc(db, aliceState), newDayState({ sealed: bytesOf(4126) })));
      await assertSucceeds(setDoc(doc(db, aliceState), newDayState({ sealed: bytesOf(4125) })));
    });
  });

  describe('read', () => {
    it('lets the owner listen to their marks by ownerID', async () => {
      const snapshot = await assertSucceeds(
        getDocs(query(collection(asAlice(), 'dayStates'), where('ownerID', '==', ALICE))),
      );
      assert.deepEqual(snapshot.docs.map((d) => d.id), [`${ALICE}_2026-11-14`]);
      await assertSucceeds(getDoc(doc(asAlice(), `dayStates/${ALICE}_2026-11-14`)));
    });

    it('denies reading another user\'s mark, a missing one, or listing them all', async () => {
      await assertFails(getDoc(doc(asAlice(), `dayStates/${BOB}_${DAY}`)));
      await assertFails(getDoc(doc(asGuest(), `dayStates/${ALICE}_2026-11-14`)));
      await assertFails(getDoc(doc(asAlice(), aliceState)));
      await assertFails(getDocs(collection(asAlice(), 'dayStates')));
      await assertFails(getDocs(query(collection(asAlice(), 'dayStates'), where('ownerID', '==', BOB))));
      await assertFails(getDocs(query(collection(asGuest(), 'dayStates'), where('ownerID', '==', ALICE))));
    });
  });

  describe('update', () => {
    const existing = `dayStates/${ALICE}_2026-11-14`;

    it('lets the owner replace the envelope', async () => {
      await assertSucceeds(updateDoc(doc(asAlice(), existing), { sealed: bytesOf(29 + 256, 2) }));
    });

    it('denies an update stamp, alone or beside the envelope', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, existing), { sealed: envelope, updatedAt: serverTimestamp() }));
      await assertFails(updateDoc(doc(db, existing), { updatedAt: serverTimestamp() }));
    });

    it('denies changing the owner, day or creation time', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, existing), { ownerID: BOB }));
      await assertFails(updateDoc(doc(db, existing), { day: DAY }));
      await assertFails(updateDoc(doc(db, existing), { createdAt: serverTimestamp() }));
      // A whole new mark over the old one is an update that moves createdAt.
      await assertFails(
        setDoc(doc(db, existing), newDayState({ day: '2026-11-14', createdAt: Timestamp.fromDate(new Date()) })),
      );
    });

    it('denies plaintext content, removing the envelope, or an envelope out of bounds', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, existing), { clean: ['h-gum'] }));
      await assertFails(updateDoc(doc(db, existing), { via: 'need' }));
      await assertFails(updateDoc(doc(db, existing), { sealed: deleteField() }));
      await assertFails(updateDoc(doc(db, existing), { sealed: bytesOf(29) }));
      await assertFails(updateDoc(doc(db, existing), { sealed: bytesOf(4126) }));
      await assertFails(updateDoc(doc(db, existing), { sealed: 'not bytes' }));
    });

    it('denies changing another user\'s mark', async () => {
      await assertFails(updateDoc(doc(asAlice(), `dayStates/${BOB}_${DAY}`), { sealed: envelope }));
      await assertFails(updateDoc(doc(asBob(), existing), { sealed: envelope }));
      await assertFails(updateDoc(doc(asGuest(), existing), { sealed: envelope }));
    });
  });

  describe('delete', () => {
    it('lets the owner delete their mark (Undo), and nobody else', async () => {
      await assertFails(deleteDoc(doc(asBob(), `dayStates/${ALICE}_2026-11-14`)));
      await assertFails(deleteDoc(doc(asGuest(), `dayStates/${ALICE}_2026-11-14`)));
      await assertFails(deleteDoc(doc(asAlice(), `dayStates/${BOB}_${DAY}`)));
      await assertSucceeds(deleteDoc(doc(asAlice(), `dayStates/${ALICE}_2026-11-14`)));
    });

    it('allows the account deletion sweep over the owner\'s marks', async () => {
      const db = asAlice();
      const snapshot = await assertSucceeds(
        getDocs(query(collection(db, 'dayStates'), where('ownerID', '==', ALICE), limit(500))),
      );
      const batch = writeBatch(db);
      snapshot.docs.forEach((d) => batch.delete(d.ref));
      await assertSucceeds(batch.commit());
      assert.equal((await getDocs(query(collection(db, 'dayStates'), where('ownerID', '==', ALICE)))).size, 0);
    });
  });
});

// lib/data/urge.dart: an urge noted for a habit, born sealed. Strength and
// outcome live only inside the envelope; only the envelope ever changes.
describe('urges', () => {
  const at = new Date('2026-11-15T14:05:00Z');
  const newUrge = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    viceID: 'aliceVice',
    createdAt: at,
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'urges/aliceUrge'), newUrge());
      await setDoc(doc(db, 'urges/aliceEarlierUrge'), newUrge({ createdAt: new Date('2026-11-01T09:00:00Z') }));
      await setDoc(doc(db, 'urges/bobUrge'), newUrge({ ownerID: BOB, viceID: 'bobVice' }));
    });
  });

  describe('create', () => {
    it('allows the owner a sealed urge for their own habit', async () => {
      await assertSucceeds(setDoc(doc(asAlice(), 'urges/new'), newUrge()));
      await assertSucceeds(addDoc(collection(asAlice(), 'urges'), newUrge()));
    });

    it('denies an urge for another user\'s habit or a missing one', async () => {
      await assertFails(setDoc(doc(asAlice(), 'urges/new'), newUrge({ viceID: 'bobVice' })));
      await assertFails(setDoc(doc(asAlice(), 'urges/new'), newUrge({ viceID: 'noSuchVice' })));
    });

    it('denies an urge owned by someone else, or written signed out', async () => {
      await assertFails(setDoc(doc(asAlice(), 'urges/new'), newUrge({ ownerID: BOB, viceID: 'bobVice' })));
      await assertFails(setDoc(doc(asGuest(), 'urges/new'), newUrge()));
    });

    it('denies an urge without its envelope, or with content beside it', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'urges/new'), without(newUrge(), 'sealed')));
      await assertFails(setDoc(doc(db, 'urges/new'), newUrge({ strength: 3 })));
      await assertFails(setDoc(doc(db, 'urges/new'), newUrge({ outcome: 'passed' })));
      await assertFails(setDoc(doc(db, 'urges/new'), { ...without(newUrge(), 'sealed'), strength: 3 }));
    });

    it('denies a missing, extra or mistyped field', async () => {
      const db = asAlice();
      for (const key of ['ownerID', 'viceID', 'createdAt']) {
        await assertFails(setDoc(doc(db, 'urges/new'), without(newUrge(), key)));
      }
      await assertFails(setDoc(doc(db, 'urges/new'), newUrge({ updatedAt: serverTimestamp() })));
      await assertFails(setDoc(doc(db, 'urges/new'), newUrge({ createdAt: '2026-11-15' })));
      await assertFails(setDoc(doc(db, 'urges/new'), newUrge({ viceID: 7 })));
      await assertFails(setDoc(doc(db, 'urges/new'), newUrge({ sealed: 'not bytes' })));
    });

    it('bounds the envelope as the other collections do', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'urges/new'), newUrge({ sealed: bytesOf(29) })));
      await assertFails(setDoc(doc(db, 'urges/new'), newUrge({ sealed: bytesOf(4126) })));
      await assertSucceeds(setDoc(doc(db, 'urges/new'), newUrge({ sealed: bytesOf(4125) })));
    });
  });

  describe('read', () => {
    it('lets the owner read a window of their urges by the query the app makes', async () => {
      const snapshot = await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'urges'),
            where('ownerID', '==', ALICE),
            where('createdAt', '>=', Timestamp.fromDate(new Date('2026-11-10T00:00:00Z'))),
            where('createdAt', '<', Timestamp.fromDate(new Date('2026-11-17T00:00:00Z'))),
            orderBy('createdAt', 'desc'),
          ),
        ),
      );
      assert.deepEqual(snapshot.docs.map((d) => d.id), ['aliceUrge']);
      await assertSucceeds(getDoc(doc(asAlice(), 'urges/aliceUrge')));
    });

    it('denies reading another user\'s urge, a missing one, or listing them all', async () => {
      await assertFails(getDoc(doc(asAlice(), 'urges/bobUrge')));
      await assertFails(getDoc(doc(asGuest(), 'urges/aliceUrge')));
      await assertFails(getDoc(doc(asAlice(), 'urges/missing')));
      await assertFails(getDocs(collection(asAlice(), 'urges')));
      await assertFails(getDocs(query(collection(asAlice(), 'urges'), where('ownerID', '==', BOB))));
    });
  });

  describe('update', () => {
    it('lets the owner replace the envelope', async () => {
      await assertSucceeds(updateDoc(doc(asAlice(), 'urges/aliceUrge'), { sealed: bytesOf(29 + 256, 2) }));
    });

    it('denies changing the owner, habit or time', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, 'urges/aliceUrge'), { ownerID: BOB }));
      await assertFails(updateDoc(doc(db, 'urges/aliceUrge'), { viceID: 'aliceLegacyVice' }));
      await assertFails(updateDoc(doc(db, 'urges/aliceUrge'), { createdAt: new Date() }));
      await assertFails(updateDoc(doc(db, 'urges/aliceUrge'), { updatedAt: serverTimestamp() }));
    });

    it('denies plaintext content, removing the envelope, or an envelope out of bounds', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, 'urges/aliceUrge'), { outcome: 'passed' }));
      await assertFails(updateDoc(doc(db, 'urges/aliceUrge'), { sealed: deleteField() }));
      await assertFails(updateDoc(doc(db, 'urges/aliceUrge'), { sealed: bytesOf(29) }));
      await assertFails(updateDoc(doc(db, 'urges/aliceUrge'), { sealed: bytesOf(4126) }));
    });

    it('denies changing another user\'s urge', async () => {
      await assertFails(updateDoc(doc(asAlice(), 'urges/bobUrge'), { sealed: envelope }));
      await assertFails(updateDoc(doc(asGuest(), 'urges/aliceUrge'), { sealed: envelope }));
    });
  });

  describe('delete', () => {
    it('lets the owner delete their urge, and nobody else', async () => {
      await assertFails(deleteDoc(doc(asBob(), 'urges/aliceUrge')));
      await assertFails(deleteDoc(doc(asGuest(), 'urges/aliceUrge')));
      await assertFails(deleteDoc(doc(asAlice(), 'urges/bobUrge')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'urges/aliceUrge')));
    });

    it('allows the account deletion sweep over the owner\'s urges', async () => {
      const db = asAlice();
      const snapshot = await assertSucceeds(
        getDocs(query(collection(db, 'urges'), where('ownerID', '==', ALICE), limit(500))),
      );
      const batch = writeBatch(db);
      snapshot.docs.forEach((d) => batch.delete(d.ref));
      await assertSucceeds(batch.commit());
      assert.equal((await getDocs(query(collection(db, 'urges'), where('ownerID', '==', ALICE)))).size, 0);
    });
  });
});

// lib/data/check_in.dart: a random check-in's answer, born sealed, naming no
// habit. Created and deleted, never changed.
describe('checkIns', () => {
  const at = new Date('2026-11-15T14:05:00Z');
  const newCheckIn = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    createdAt: at,
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'checkIns/aliceCheckIn'), newCheckIn());
      await setDoc(doc(db, 'checkIns/bobCheckIn'), newCheckIn({ ownerID: BOB }));
    });
  });

  describe('create', () => {
    it('allows the owner a sealed check-in', async () => {
      await assertSucceeds(setDoc(doc(asAlice(), 'checkIns/new'), newCheckIn()));
      await assertSucceeds(addDoc(collection(asAlice(), 'checkIns'), newCheckIn()));
    });

    it('denies a check-in owned by someone else, or written signed out', async () => {
      await assertFails(setDoc(doc(asAlice(), 'checkIns/new'), newCheckIn({ ownerID: BOB })));
      await assertFails(setDoc(doc(asGuest(), 'checkIns/new'), newCheckIn()));
    });

    it('denies a check-in without its envelope, or with content beside it', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'checkIns/new'), without(newCheckIn(), 'sealed')));
      await assertFails(setDoc(doc(db, 'checkIns/new'), newCheckIn({ strength: 3 })));
      await assertFails(setDoc(doc(db, 'checkIns/new'), newCheckIn({ promptedAt: at })));
      await assertFails(setDoc(doc(db, 'checkIns/new'), { ...without(newCheckIn(), 'sealed'), strength: 0 }));
    });

    it('denies a habit, a missing, extra or mistyped field', async () => {
      const db = asAlice();
      for (const key of ['ownerID', 'createdAt']) {
        await assertFails(setDoc(doc(db, 'checkIns/new'), without(newCheckIn(), key)));
      }
      await assertFails(setDoc(doc(db, 'checkIns/new'), newCheckIn({ viceID: 'aliceVice' })));
      await assertFails(setDoc(doc(db, 'checkIns/new'), newCheckIn({ updatedAt: serverTimestamp() })));
      await assertFails(setDoc(doc(db, 'checkIns/new'), newCheckIn({ createdAt: '2026-11-15' })));
      await assertFails(setDoc(doc(db, 'checkIns/new'), newCheckIn({ sealed: 'not bytes' })));
    });

    it('bounds the envelope as the other collections do', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'checkIns/new'), newCheckIn({ sealed: bytesOf(29) })));
      await assertFails(setDoc(doc(db, 'checkIns/new'), newCheckIn({ sealed: bytesOf(4126) })));
      await assertSucceeds(setDoc(doc(db, 'checkIns/new'), newCheckIn({ sealed: bytesOf(4125) })));
    });
  });

  describe('read', () => {
    it('lets the owner read their check-ins and nobody else', async () => {
      await assertSucceeds(getDoc(doc(asAlice(), 'checkIns/aliceCheckIn')));
      await assertSucceeds(getDocs(query(collection(asAlice(), 'checkIns'), where('ownerID', '==', ALICE))));
      await assertFails(getDoc(doc(asAlice(), 'checkIns/bobCheckIn')));
      await assertFails(getDoc(doc(asGuest(), 'checkIns/aliceCheckIn')));
      await assertFails(getDoc(doc(asAlice(), 'checkIns/missing')));
      await assertFails(getDocs(collection(asAlice(), 'checkIns')));
      await assertFails(getDocs(query(collection(asAlice(), 'checkIns'), where('ownerID', '==', BOB))));
    });
  });

  describe('update', () => {
    it('denies every change, the envelope included', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, 'checkIns/aliceCheckIn'), { sealed: bytesOf(29 + 256, 2) }));
      await assertFails(updateDoc(doc(db, 'checkIns/aliceCheckIn'), { createdAt: new Date() }));
      await assertFails(updateDoc(doc(db, 'checkIns/aliceCheckIn'), { ownerID: BOB }));
      await assertFails(setDoc(doc(db, 'checkIns/aliceCheckIn'), newCheckIn()));
    });
  });

  describe('delete', () => {
    it('lets the owner delete their check-in, and nobody else', async () => {
      await assertFails(deleteDoc(doc(asBob(), 'checkIns/aliceCheckIn')));
      await assertFails(deleteDoc(doc(asGuest(), 'checkIns/aliceCheckIn')));
      await assertFails(deleteDoc(doc(asAlice(), 'checkIns/bobCheckIn')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'checkIns/aliceCheckIn')));
    });

    it('allows the account deletion sweep over the owner\'s check-ins', async () => {
      const db = asAlice();
      const snapshot = await assertSucceeds(
        getDocs(query(collection(db, 'checkIns'), where('ownerID', '==', ALICE), limit(500))),
      );
      const batch = writeBatch(db);
      snapshot.docs.forEach((d) => batch.delete(d.ref));
      await assertSucceeds(batch.commit());
      assert.equal((await getDocs(query(collection(db, 'checkIns'), where('ownerID', '==', ALICE)))).size, 0);
    });
  });
});

// lib/data/mood.dart: a mood log or an unanswered prompt, born sealed, naming
// no habit in plaintext. Only the envelope ever changes.
describe('moods', () => {
  const at = new Date('2026-12-15T20:05:00Z');
  const newMood = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    createdAt: at,
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'moods/aliceMood'), newMood());
      await setDoc(doc(db, 'moods/bobMood'), newMood({ ownerID: BOB }));
    });
  });

  describe('create', () => {
    it('allows the owner a sealed mood', async () => {
      await assertSucceeds(setDoc(doc(asAlice(), 'moods/new'), newMood()));
      await assertSucceeds(addDoc(collection(asAlice(), 'moods'), newMood()));
    });

    it('denies a mood owned by someone else, or written signed out', async () => {
      await assertFails(setDoc(doc(asAlice(), 'moods/new'), newMood({ ownerID: BOB })));
      await assertFails(setDoc(doc(asGuest(), 'moods/new'), newMood()));
    });

    it('denies a mood without its envelope, or with content beside it', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'moods/new'), without(newMood(), 'sealed')));
      for (const [key, value] of [
        ['kind', 'log'],
        ['feelings', [{ family: 'fear', strength: 3 }]],
        ['cantSay', false],
        ['span', 'now'],
        ['day', '2026-12-15'],
        ['about', ['work']],
        ['via', 'wheel'],
        ['prompted', true],
        ['promptKind', 'checkIn'],
        ['promptedAt', at],
        ['odds', 0.33],
        ['activity', 'aliceActivity'],
        ['vocab', 1],
        ['zone', 'Europe/London'],
        ['note', 'What was going on'],
      ]) {
        await assertFails(setDoc(doc(db, 'moods/new'), newMood({ [key]: value })));
      }
      await assertFails(setDoc(doc(db, 'moods/new'), { ...without(newMood(), 'sealed'), span: 'now' }));
    });

    it('denies a habit, a day, a missing, extra or mistyped field', async () => {
      const db = asAlice();
      for (const key of ['ownerID', 'createdAt']) {
        await assertFails(setDoc(doc(db, 'moods/new'), without(newMood(), key)));
      }
      await assertFails(setDoc(doc(db, 'moods/new'), newMood({ viceID: 'aliceVice' })));
      await assertFails(setDoc(doc(db, 'moods/new'), newMood({ updatedAt: serverTimestamp() })));
      await assertFails(setDoc(doc(db, 'moods/new'), newMood({ createdAt: '2026-12-15' })));
      await assertFails(setDoc(doc(db, 'moods/new'), newMood({ sealed: 'not bytes' })));
    });

    it('bounds the envelope as the other collections do', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'moods/new'), newMood({ sealed: bytesOf(29) })));
      await assertFails(setDoc(doc(db, 'moods/new'), newMood({ sealed: bytesOf(4126) })));
      await assertSucceeds(setDoc(doc(db, 'moods/new'), newMood({ sealed: bytesOf(4125) })));
    });
  });

  describe('read', () => {
    it('lets the owner read their moods and nobody else', async () => {
      await assertSucceeds(getDoc(doc(asAlice(), 'moods/aliceMood')));
      await assertSucceeds(getDocs(query(collection(asAlice(), 'moods'), where('ownerID', '==', ALICE))));
      await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'moods'),
            where('ownerID', '==', ALICE),
            where('createdAt', '>=', new Date('2026-12-15T00:00:00Z')),
            where('createdAt', '<', new Date('2026-12-16T00:00:00Z')),
            orderBy('createdAt', 'desc'),
          ),
        ),
      );
      await assertFails(getDoc(doc(asAlice(), 'moods/bobMood')));
      await assertFails(getDoc(doc(asGuest(), 'moods/aliceMood')));
      await assertFails(getDoc(doc(asAlice(), 'moods/missing')));
      await assertFails(getDocs(collection(asAlice(), 'moods')));
      await assertFails(getDocs(query(collection(asAlice(), 'moods'), where('ownerID', '==', BOB))));
    });
  });

  describe('update', () => {
    it('lets the owner replace the envelope', async () => {
      await assertSucceeds(updateDoc(doc(asAlice(), 'moods/aliceMood'), { sealed: bytesOf(29 + 256, 2) }));
    });

    it('denies changing the owner or time, or adding a field', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, 'moods/aliceMood'), { ownerID: BOB }));
      await assertFails(updateDoc(doc(db, 'moods/aliceMood'), { createdAt: new Date() }));
      await assertFails(updateDoc(doc(db, 'moods/aliceMood'), { updatedAt: serverTimestamp() }));
      await assertFails(updateDoc(doc(db, 'moods/aliceMood'), { viceID: 'aliceVice' }));
    });

    it('denies plaintext content, removing the envelope, or an envelope out of bounds', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, 'moods/aliceMood'), { about: ['work'] }));
      await assertFails(updateDoc(doc(db, 'moods/aliceMood'), { sealed: deleteField() }));
      await assertFails(updateDoc(doc(db, 'moods/aliceMood'), { sealed: bytesOf(29) }));
      await assertFails(updateDoc(doc(db, 'moods/aliceMood'), { sealed: bytesOf(4126) }));
    });

    it('denies changing another user\'s mood', async () => {
      await assertFails(updateDoc(doc(asAlice(), 'moods/bobMood'), { sealed: envelope }));
      await assertFails(updateDoc(doc(asGuest(), 'moods/aliceMood'), { sealed: envelope }));
    });
  });

  describe('delete', () => {
    it('lets the owner delete their mood (Undo), and nobody else', async () => {
      await assertFails(deleteDoc(doc(asBob(), 'moods/aliceMood')));
      await assertFails(deleteDoc(doc(asGuest(), 'moods/aliceMood')));
      await assertFails(deleteDoc(doc(asAlice(), 'moods/bobMood')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'moods/aliceMood')));
    });

    it('allows the account deletion sweep over the owner\'s moods', async () => {
      const db = asAlice();
      const snapshot = await assertSucceeds(
        getDocs(query(collection(db, 'moods'), where('ownerID', '==', ALICE), limit(500))),
      );
      const batch = writeBatch(db);
      snapshot.docs.forEach((d) => batch.delete(d.ref));
      await assertSucceeds(batch.commit());
      assert.equal((await getDocs(query(collection(db, 'moods'), where('ownerID', '==', ALICE)))).size, 0);
    });
  });
});

// lib/data/training.dart: Train's settings, one born-sealed document per
// person under their uid. Only the envelope ever changes.
describe('trainingProfiles', () => {
  const at = new Date('2026-12-01T09:30:00Z');
  const newProfile = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    createdAt: at,
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, `trainingProfiles/${ALICE}`), newProfile());
      await setDoc(doc(db, `trainingProfiles/${BOB}`), newProfile({ ownerID: BOB }));
    });
  });

  const clearAlice = () =>
    testEnv.withSecurityRulesDisabled((context) => deleteDoc(doc(context.firestore(), `trainingProfiles/${ALICE}`)));

  describe('create', () => {
    it('allows the owner a sealed profile under their own uid', async () => {
      await clearAlice();
      await assertSucceeds(setDoc(doc(asAlice(), `trainingProfiles/${ALICE}`), newProfile()));
    });

    it('denies a profile under any other id, owned by someone else, or written signed out', async () => {
      await clearAlice();
      await assertFails(setDoc(doc(asAlice(), 'trainingProfiles/other'), newProfile()));
      await assertFails(addDoc(collection(asAlice(), 'trainingProfiles'), newProfile()));
      await assertFails(setDoc(doc(asAlice(), `trainingProfiles/${ALICE}`), newProfile({ ownerID: BOB })));
      await assertFails(setDoc(doc(asGuest(), `trainingProfiles/${ALICE}`), newProfile()));
    });

    it('denies a profile without its envelope, or with content beside it', async () => {
      await clearAlice();
      const db = asAlice();
      const path = `trainingProfiles/${ALICE}`;
      await assertFails(setDoc(doc(db, path), without(newProfile(), 'sealed')));
      await assertFails(setDoc(doc(db, path), newProfile({ birthYear: 1990 })));
      await assertFails(setDoc(doc(db, path), newProfile({ gate: 'normal' })));
      await assertFails(setDoc(doc(db, path), { ...without(newProfile(), 'sealed'), bodyKg: 70 }));
    });

    it('denies a missing, extra or mistyped field', async () => {
      await clearAlice();
      const db = asAlice();
      const path = `trainingProfiles/${ALICE}`;
      for (const key of ['ownerID', 'createdAt']) {
        await assertFails(setDoc(doc(db, path), without(newProfile(), key)));
      }
      await assertFails(setDoc(doc(db, path), newProfile({ viceID: 'aliceVice' })));
      await assertFails(setDoc(doc(db, path), newProfile({ updatedAt: serverTimestamp() })));
      await assertFails(setDoc(doc(db, path), newProfile({ createdAt: '2026-12-01' })));
      await assertFails(setDoc(doc(db, path), newProfile({ sealed: 'not bytes' })));
    });

    it('bounds the envelope as the other collections do', async () => {
      await clearAlice();
      const db = asAlice();
      const path = `trainingProfiles/${ALICE}`;
      await assertFails(setDoc(doc(db, path), newProfile({ sealed: bytesOf(29) })));
      await assertFails(setDoc(doc(db, path), newProfile({ sealed: bytesOf(4126) })));
      await assertSucceeds(setDoc(doc(db, path), newProfile({ sealed: bytesOf(4125) })));
    });
  });

  describe('read', () => {
    it('lets the owner read their profile by the query the app makes, and nobody else', async () => {
      const snapshot = await assertSucceeds(
        getDocs(query(collection(asAlice(), 'trainingProfiles'), where('ownerID', '==', ALICE), limit(1))),
      );
      assert.deepEqual(snapshot.docs.map((d) => d.id), [ALICE]);
      await assertSucceeds(getDoc(doc(asAlice(), `trainingProfiles/${ALICE}`)));
      await assertFails(getDoc(doc(asAlice(), `trainingProfiles/${BOB}`)));
      await assertFails(getDoc(doc(asGuest(), `trainingProfiles/${ALICE}`)));
      await assertFails(getDocs(collection(asAlice(), 'trainingProfiles')));
      await assertFails(getDocs(query(collection(asAlice(), 'trainingProfiles'), where('ownerID', '==', BOB))));
    });

    it('answers the query with nothing, not a denial, before setup', async () => {
      await clearAlice();
      const snapshot = await assertSucceeds(
        getDocs(query(collection(asAlice(), 'trainingProfiles'), where('ownerID', '==', ALICE), limit(1))),
      );
      assert.equal(snapshot.size, 0);
    });
  });

  describe('update', () => {
    it('lets the owner replace the envelope', async () => {
      await assertSucceeds(updateDoc(doc(asAlice(), `trainingProfiles/${ALICE}`), { sealed: bytesOf(29 + 256, 2) }));
    });

    it('denies changing the owner or time, so a second full save must be an update', async () => {
      const db = asAlice();
      const path = `trainingProfiles/${ALICE}`;
      await assertFails(updateDoc(doc(db, path), { ownerID: BOB }));
      await assertFails(updateDoc(doc(db, path), { createdAt: new Date() }));
      await assertFails(updateDoc(doc(db, path), { updatedAt: serverTimestamp() }));
      await assertFails(setDoc(doc(db, path), newProfile({ createdAt: new Date('2026-12-08T10:00:00Z') })));
    });

    it('denies plaintext content, removing the envelope, or an envelope out of bounds', async () => {
      const db = asAlice();
      const path = `trainingProfiles/${ALICE}`;
      await assertFails(updateDoc(doc(db, path), { bodyKg: 70 }));
      await assertFails(updateDoc(doc(db, path), { sealed: deleteField() }));
      await assertFails(updateDoc(doc(db, path), { sealed: bytesOf(29) }));
      await assertFails(updateDoc(doc(db, path), { sealed: bytesOf(4126) }));
    });

    it('denies changing another user\'s profile', async () => {
      await assertFails(updateDoc(doc(asAlice(), `trainingProfiles/${BOB}`), { sealed: envelope }));
      await assertFails(updateDoc(doc(asGuest(), `trainingProfiles/${ALICE}`), { sealed: envelope }));
    });
  });

  describe('delete', () => {
    it('lets the owner delete their profile, and nobody else', async () => {
      await assertFails(deleteDoc(doc(asBob(), `trainingProfiles/${ALICE}`)));
      await assertFails(deleteDoc(doc(asGuest(), `trainingProfiles/${ALICE}`)));
      await assertFails(deleteDoc(doc(asAlice(), `trainingProfiles/${BOB}`)));
      await assertSucceeds(deleteDoc(doc(asAlice(), `trainingProfiles/${ALICE}`)));
    });

    it('allows the account deletion sweep over the owner\'s profile', async () => {
      const db = asAlice();
      const owned = query(collection(db, 'trainingProfiles'), where('ownerID', '==', ALICE));
      const snapshot = await assertSucceeds(getDocs(query(owned, limit(500))));
      const batch = writeBatch(db);
      snapshot.docs.forEach((d) => batch.delete(d.ref));
      await assertSucceeds(batch.commit());
      assert.equal((await getDocs(owned)).size, 0);
    });
  });
});

// lib/data/training.dart: one logged Train session, born sealed. Only the
// envelope ever changes (the next-day answer).
describe('trainingSessions', () => {
  const at = new Date('2026-12-08T18:40:00Z');
  const newSession = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    createdAt: at,
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'trainingSessions/aliceSession'), newSession());
      await setDoc(doc(db, 'trainingSessions/aliceOldSession'), newSession({ createdAt: new Date('2026-06-01T09:00:00Z') }));
      await setDoc(doc(db, 'trainingSessions/bobSession'), newSession({ ownerID: BOB }));
    });
  });

  describe('create', () => {
    it('allows the owner a sealed session', async () => {
      await assertSucceeds(setDoc(doc(asAlice(), 'trainingSessions/new'), newSession()));
      await assertSucceeds(addDoc(collection(asAlice(), 'trainingSessions'), newSession()));
    });

    it('denies a session owned by someone else, or written signed out', async () => {
      await assertFails(setDoc(doc(asAlice(), 'trainingSessions/new'), newSession({ ownerID: BOB })));
      await assertFails(setDoc(doc(asGuest(), 'trainingSessions/new'), newSession()));
    });

    it('denies a session without its envelope, or with content beside it', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), without(newSession(), 'sealed')));
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), newSession({ effort: 14 })));
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), newSession({ feltNextDay: 'worse' })));
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), { ...without(newSession(), 'sealed'), outcome: 'done' }));
    });

    it('denies a habit, a missing, extra or mistyped field', async () => {
      const db = asAlice();
      for (const key of ['ownerID', 'createdAt']) {
        await assertFails(setDoc(doc(db, 'trainingSessions/new'), without(newSession(), key)));
      }
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), newSession({ viceID: 'aliceVice' })));
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), newSession({ updatedAt: serverTimestamp() })));
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), newSession({ createdAt: '2026-12-08' })));
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), newSession({ sealed: 'not bytes' })));
    });

    it('bounds the envelope as the other collections do', async () => {
      const db = asAlice();
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), newSession({ sealed: bytesOf(29) })));
      await assertFails(setDoc(doc(db, 'trainingSessions/new'), newSession({ sealed: bytesOf(4126) })));
      await assertSucceeds(setDoc(doc(db, 'trainingSessions/new'), newSession({ sealed: bytesOf(4125) })));
    });
  });

  describe('read', () => {
    it('lets the owner read a window of their sessions by the query the app makes', async () => {
      const snapshot = await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'trainingSessions'),
            where('ownerID', '==', ALICE),
            where('createdAt', '>=', Timestamp.fromDate(new Date('2026-08-10T00:00:00Z'))),
            orderBy('createdAt', 'desc'),
          ),
        ),
      );
      assert.deepEqual(snapshot.docs.map((d) => d.id), ['aliceSession']);
      await assertSucceeds(getDoc(doc(asAlice(), 'trainingSessions/aliceSession')));
    });

    it('denies reading another user\'s session, a missing one, or listing them all', async () => {
      await assertFails(getDoc(doc(asAlice(), 'trainingSessions/bobSession')));
      await assertFails(getDoc(doc(asGuest(), 'trainingSessions/aliceSession')));
      await assertFails(getDoc(doc(asAlice(), 'trainingSessions/missing')));
      await assertFails(getDocs(collection(asAlice(), 'trainingSessions')));
      await assertFails(getDocs(query(collection(asAlice(), 'trainingSessions'), where('ownerID', '==', BOB))));
    });
  });

  describe('update', () => {
    it('lets the owner replace the envelope', async () => {
      await assertSucceeds(updateDoc(doc(asAlice(), 'trainingSessions/aliceSession'), { sealed: bytesOf(29 + 256, 2) }));
    });

    it('denies changing the owner or time', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, 'trainingSessions/aliceSession'), { ownerID: BOB }));
      await assertFails(updateDoc(doc(db, 'trainingSessions/aliceSession'), { createdAt: new Date() }));
      await assertFails(updateDoc(doc(db, 'trainingSessions/aliceSession'), { updatedAt: serverTimestamp() }));
    });

    it('denies plaintext content, removing the envelope, or an envelope out of bounds', async () => {
      const db = asAlice();
      await assertFails(updateDoc(doc(db, 'trainingSessions/aliceSession'), { feltNextDay: 'worse' }));
      await assertFails(updateDoc(doc(db, 'trainingSessions/aliceSession'), { sealed: deleteField() }));
      await assertFails(updateDoc(doc(db, 'trainingSessions/aliceSession'), { sealed: bytesOf(29) }));
      await assertFails(updateDoc(doc(db, 'trainingSessions/aliceSession'), { sealed: bytesOf(4126) }));
    });

    it('denies changing another user\'s session', async () => {
      await assertFails(updateDoc(doc(asAlice(), 'trainingSessions/bobSession'), { sealed: envelope }));
      await assertFails(updateDoc(doc(asGuest(), 'trainingSessions/aliceSession'), { sealed: envelope }));
    });
  });

  describe('delete', () => {
    it('lets the owner delete their session, and nobody else', async () => {
      await assertFails(deleteDoc(doc(asBob(), 'trainingSessions/aliceSession')));
      await assertFails(deleteDoc(doc(asGuest(), 'trainingSessions/aliceSession')));
      await assertFails(deleteDoc(doc(asAlice(), 'trainingSessions/bobSession')));
      await assertSucceeds(deleteDoc(doc(asAlice(), 'trainingSessions/aliceSession')));
    });

    it('allows the account deletion sweep over the owner\'s sessions', async () => {
      const db = asAlice();
      const owned = query(collection(db, 'trainingSessions'), where('ownerID', '==', ALICE));
      const snapshot = await assertSucceeds(getDocs(query(owned, limit(500))));
      const batch = writeBatch(db);
      snapshot.docs.forEach((d) => batch.delete(d.ref));
      await assertSucceeds(batch.commit());
      assert.equal((await getDocs(owned)).size, 0);
    });
  });
});

// Train's coach: one sealed state per person under their uid, held to rev + 1
// on every write, and append-only sealed messages.
describe('coachState', () => {
  const at = new Date('2026-12-08T18:40:00Z');
  // Sealer.sealFile: 29 bytes around a power of two from 4096.
  const fileEnvelope = (bucket = 4096) => bytesOf(29 + bucket);
  const newState = (overrides = {}) => ({
    sealed: fileEnvelope(),
    ownerID: ALICE,
    createdAt: at,
    rev: 1,
    ...overrides,
  });
  const path = `coachState/${ALICE}`;

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, path), newState());
      await setDoc(doc(db, `coachState/${BOB}`), newState({ ownerID: BOB }));
    });
  });

  const clearAlice = () =>
    testEnv.withSecurityRulesDisabled((context) => deleteDoc(doc(context.firestore(), path)));

  it('lets the owner get it by uid, existing or not, and list it by ownerID', async () => {
    await assertSucceeds(getDoc(doc(asAlice(), path)));
    await clearAlice();
    await assertSucceeds(getDoc(doc(asAlice(), path)));
    await assertSucceeds(getDocs(query(collection(asAlice(), 'coachState'), where('ownerID', '==', ALICE), limit(1))));
  });

  it('denies anyone else reading it', async () => {
    await assertFails(getDoc(doc(asBob(), path)));
    await assertFails(getDoc(doc(asGuest(), path)));
    await assertFails(getDocs(collection(asAlice(), 'coachState')));
  });

  it('allows the owner to create it at rev 1 under their own uid', async () => {
    await clearAlice();
    await assertSucceeds(setDoc(doc(asAlice(), path), newState()));
  });

  it('denies a create at another rev, under another id, or for someone else', async () => {
    await clearAlice();
    const db = asAlice();
    await assertFails(setDoc(doc(db, path), newState({ rev: 0 })));
    await assertFails(setDoc(doc(db, path), newState({ rev: 2 })));
    await assertFails(setDoc(doc(db, 'coachState/other'), newState()));
    await assertFails(setDoc(doc(db, path), newState({ ownerID: BOB })));
    await assertFails(setDoc(doc(asGuest(), path), newState()));
  });

  it('denies plaintext content, a missing or extra field', async () => {
    await clearAlice();
    const db = asAlice();
    await assertFails(setDoc(doc(db, path), newState({ runsPlan: true })));
    await assertFails(setDoc(doc(db, path), { ...without(newState(), 'sealed'), weeks: [] }));
    for (const key of ['sealed', 'ownerID', 'createdAt', 'rev']) {
      await assertFails(setDoc(doc(db, path), without(newState(), key)));
    }
    await assertFails(setDoc(doc(db, path), newState({ createdAt: '2026-12-08' })));
    await assertFails(setDoc(doc(db, path), newState({ sealed: 'not bytes' })));
  });

  it('takes the largest file envelope, and nothing bigger', async () => {
    await clearAlice();
    const db = asAlice();
    await assertSucceeds(setDoc(doc(db, path), newState({ sealed: fileEnvelope(262144) })));
    await clearAlice();
    await assertFails(setDoc(doc(db, path), newState({ sealed: bytesOf(29 + 262144 + 1) })));
    await assertFails(setDoc(doc(db, path), newState({ sealed: bytesOf(29) })));
  });

  it('allows an update of the envelope at rev + 1', async () => {
    await assertSucceeds(updateDoc(doc(asAlice(), path), { sealed: fileEnvelope(8192), rev: 2 }));
  });

  it('refuses a skipped rev, a replayed rev, or the envelope without a rev', async () => {
    const db = asAlice();
    await assertFails(updateDoc(doc(db, path), { sealed: fileEnvelope(), rev: 3 }));
    await assertFails(updateDoc(doc(db, path), { sealed: fileEnvelope(), rev: 1 }));
    await assertFails(updateDoc(doc(db, path), { sealed: fileEnvelope() }));
    await assertSucceeds(updateDoc(doc(db, path), { sealed: fileEnvelope(), rev: 2 }));
    await assertFails(updateDoc(doc(db, path), { sealed: fileEnvelope(), rev: 2 }));
  });

  it('refuses an update of anything else, or an oversize envelope', async () => {
    const db = asAlice();
    await assertFails(updateDoc(doc(db, path), { rev: 2, ownerID: BOB }));
    await assertFails(updateDoc(doc(db, path), { rev: 2, createdAt: new Date() }));
    await assertFails(updateDoc(doc(db, path), { rev: 2, runsPlan: true }));
    await assertFails(updateDoc(doc(db, path), { rev: 2, sealed: bytesOf(29 + 262144 + 1) }));
  });

  it('denies another user updating or deleting it', async () => {
    await assertFails(updateDoc(doc(asBob(), path), { sealed: fileEnvelope(), rev: 2 }));
    await assertFails(deleteDoc(doc(asBob(), path)));
    await assertSucceeds(deleteDoc(doc(asAlice(), path)));
  });
});

describe('coachMessages', () => {
  const at = new Date('2026-12-08T18:40:00Z');
  const newMessage = (overrides = {}) => ({ sealed: envelope, ownerID: ALICE, createdAt: at, ...overrides });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'coachMessages/alice1'), newMessage());
      await setDoc(doc(db, 'coachMessages/bob1'), newMessage({ ownerID: BOB }));
    });
  });

  it('allows the owner to write and read their sealed messages, newest first', async () => {
    const db = asAlice();
    await assertSucceeds(addDoc(collection(db, 'coachMessages'), newMessage()));
    await assertSucceeds(
      getDocs(query(collection(db, 'coachMessages'), where('ownerID', '==', ALICE), orderBy('createdAt', 'desc'), limit(50))),
    );
  });

  it('denies reading another person\'s messages', async () => {
    await assertFails(getDoc(doc(asAlice(), 'coachMessages/bob1')));
    await assertFails(getDocs(collection(asAlice(), 'coachMessages')));
  });

  it('denies plaintext, a missing or extra field, or someone else as owner', async () => {
    const db = asAlice();
    await assertFails(addDoc(collection(db, 'coachMessages'), newMessage({ text: 'hi' })));
    await assertFails(addDoc(collection(db, 'coachMessages'), newMessage({ ownerID: BOB })));
    await assertFails(addDoc(collection(asGuest(), 'coachMessages'), newMessage()));
    for (const key of ['sealed', 'ownerID', 'createdAt']) {
      await assertFails(addDoc(collection(db, 'coachMessages'), without(newMessage(), key)));
    }
    await assertFails(addDoc(collection(db, 'coachMessages'), newMessage({ sealed: bytesOf(4126) })));
  });

  it('never allows an update, even by the owner', async () => {
    await assertFails(updateDoc(doc(asAlice(), 'coachMessages/alice1'), { sealed: envelope }));
  });

  it('lets only the owner delete', async () => {
    await assertFails(deleteDoc(doc(asBob(), 'coachMessages/alice1')));
    await assertSucceeds(deleteDoc(doc(asAlice(), 'coachMessages/alice1')));
  });
});

// The Swift app's conversation: sealed messages read in a createdAt window.
describe('coachThread', () => {
  const at = new Date('2026-12-19T09:10:00Z');
  const threadEnvelope = (bucket = 4096) => bytesOf(29 + bucket);
  const newMessage = (overrides = {}) => ({ sealed: threadEnvelope(), ownerID: ALICE, createdAt: at, ...overrides });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'coachThread/alice1'), newMessage());
      await setDoc(doc(db, 'coachThread/alice2'), newMessage({ createdAt: new Date('2026-12-19T09:20:00Z') }));
      await setDoc(doc(db, 'coachThread/bob1'), newMessage({ ownerID: BOB }));
    });
  });

  it('allows the owner to write and read a window of their messages, newest first', async () => {
    const db = asAlice();
    await assertSucceeds(addDoc(collection(db, 'coachThread'), newMessage()));
    const window = query(collection(db, 'coachThread'), where('ownerID', '==', ALICE), orderBy('createdAt', 'desc'));
    const first = await assertSucceeds(getDocs(query(window, limit(2))));
    assert.equal(first.size, 2);
    await assertSucceeds(getDocs(query(window, startAfter(first.docs[1]), limit(2))));
    await assertSucceeds(getDoc(doc(db, 'coachThread/alice1')));
  });

  it('denies reading another person\'s messages or listing without the owner', async () => {
    await assertFails(getDoc(doc(asAlice(), 'coachThread/bob1')));
    await assertFails(getDocs(collection(asAlice(), 'coachThread')));
    await assertFails(getDocs(query(collection(asAlice(), 'coachThread'), where('ownerID', '==', BOB))));
    await assertFails(getDoc(doc(asGuest(), 'coachThread/alice1')));
  });

  it('denies plaintext, a missing or extra field, or someone else as owner', async () => {
    const db = asAlice();
    const add = (data) => addDoc(collection(db, 'coachThread'), data);
    await assertFails(add(newMessage({ text: 'Logged 2 coffees.' })));
    await assertFails(add(newMessage({ answeredBy: 'phone' })));
    await assertFails(add(newMessage({ ownerID: BOB })));
    await assertFails(addDoc(collection(asGuest(), 'coachThread'), newMessage()));
    for (const key of ['sealed', 'ownerID', 'createdAt']) {
      await assertFails(add(without(newMessage(), key)));
    }
    await assertFails(add(newMessage({ createdAt: '2026-12-19' })));
    await assertFails(add(newMessage({ sealed: 'not bytes' })));
  });

  it('takes the 16 KiB file envelope, and nothing bigger', async () => {
    const db = asAlice();
    await assertSucceeds(addDoc(collection(db, 'coachThread'), newMessage({ sealed: threadEnvelope(16384) })));
    await assertFails(addDoc(collection(db, 'coachThread'), newMessage({ sealed: bytesOf(29 + 16384 + 1) })));
    await assertFails(addDoc(collection(db, 'coachThread'), newMessage({ sealed: bytesOf(29) })));
  });

  it('lets the owner replace only the envelope', async () => {
    const db = asAlice();
    const ref = doc(db, 'coachThread/alice1');
    await assertSucceeds(updateDoc(ref, { sealed: threadEnvelope(8192) }));
    await assertFails(updateDoc(ref, { sealed: bytesOf(29 + 16384 + 1) }));
    await assertFails(updateDoc(ref, { sealed: deleteField() }));
    await assertFails(updateDoc(ref, { ownerID: BOB }));
    await assertFails(updateDoc(ref, { createdAt: new Date() }));
    await assertFails(updateDoc(ref, { text: 'hi' }));
    await assertFails(updateDoc(doc(asBob(), 'coachThread/alice1'), { sealed: threadEnvelope() }));
  });

  it('lets only the owner delete, and sweep by ownerID', async () => {
    await assertFails(deleteDoc(doc(asBob(), 'coachThread/alice1')));
    const db = asAlice();
    const owned = query(collection(db, 'coachThread'), where('ownerID', '==', ALICE));
    const snapshot = await assertSucceeds(getDocs(query(owned, limit(500))));
    const batch = writeBatch(db);
    snapshot.docs.forEach((d) => batch.delete(d.ref));
    await assertSucceeds(batch.commit());
    assert.equal((await getDocs(owned)).size, 0);
  });
});

describe('screenDays', () => {
  const at = new Date('2026-12-19T21:00:00Z');
  const newDay = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    createdAt: at,
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'screenDays/aliceDay'), newDay());
      await setDoc(doc(db, 'screenDays/bobDay'), newDay({ ownerID: BOB }));
    });
  });

  it('allows the owner a sealed day', async () => {
    await assertSucceeds(setDoc(doc(asAlice(), 'screenDays/new'), newDay()));
  });

  it('denies a day owned by someone else, or written signed out', async () => {
    await assertFails(setDoc(doc(asAlice(), 'screenDays/new'), newDay({ ownerID: BOB })));
    await assertFails(setDoc(doc(asGuest(), 'screenDays/new'), newDay()));
  });

  it('denies plaintext steps, a missing, extra or mistyped field', async () => {
    const db = asAlice();
    await assertFails(setDoc(doc(db, 'screenDays/new'), newDay({ steps: [15, 30] })));
    await assertFails(setDoc(doc(db, 'screenDays/new'), newDay({ day: '2026-12-19' })));
    await assertFails(setDoc(doc(db, 'screenDays/new'), { ...without(newDay(), 'sealed'), steps: [15] }));
    for (const key of ['sealed', 'ownerID', 'createdAt']) {
      await assertFails(setDoc(doc(db, 'screenDays/new'), without(newDay(), key)));
    }
    await assertFails(setDoc(doc(db, 'screenDays/new'), newDay({ createdAt: '2026-12-19' })));
    await assertFails(setDoc(doc(db, 'screenDays/new'), newDay({ sealed: 'not bytes' })));
    await assertFails(setDoc(doc(db, 'screenDays/new'), newDay({ sealed: bytesOf(4126) })));
  });

  it('lets the owner read their days and nobody else', async () => {
    await assertSucceeds(getDoc(doc(asAlice(), 'screenDays/aliceDay')));
    await assertSucceeds(
      getDocs(query(collection(asAlice(), 'screenDays'), where('ownerID', '==', ALICE), orderBy('createdAt', 'desc'))),
    );
    await assertFails(getDoc(doc(asAlice(), 'screenDays/bobDay')));
    await assertFails(getDoc(doc(asGuest(), 'screenDays/aliceDay')));
    await assertFails(getDocs(collection(asAlice(), 'screenDays')));
  });

  it('lets the owner replace the envelope as steps are passed, and nothing else', async () => {
    const db = asAlice();
    await assertSucceeds(updateDoc(doc(db, 'screenDays/aliceDay'), { sealed: bytesOf(29 + 256, 2) }));
    await assertFails(updateDoc(doc(db, 'screenDays/aliceDay'), { steps: [15, 30, 60] }));
    await assertFails(updateDoc(doc(db, 'screenDays/aliceDay'), { ownerID: BOB }));
    await assertFails(updateDoc(doc(db, 'screenDays/aliceDay'), { createdAt: new Date() }));
    await assertFails(updateDoc(doc(db, 'screenDays/aliceDay'), { sealed: deleteField() }));
    await assertFails(updateDoc(doc(db, 'screenDays/bobDay'), { sealed: envelope }));
    await assertFails(updateDoc(doc(asGuest(), 'screenDays/aliceDay'), { sealed: envelope }));
  });

  it('lets the owner delete their day, and nobody else', async () => {
    await assertFails(deleteDoc(doc(asBob(), 'screenDays/aliceDay')));
    await assertFails(deleteDoc(doc(asAlice(), 'screenDays/bobDay')));
    await assertSucceeds(deleteDoc(doc(asAlice(), 'screenDays/aliceDay')));
  });
});

describe('dateMarkers', () => {
  const at = new Date('2026-12-20T09:00:00Z');
  const newMarker = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    createdAt: at,
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'dateMarkers/aliceMarker'), newMarker());
      await setDoc(doc(db, 'dateMarkers/bobMarker'), newMarker({ ownerID: BOB }));
    });
  });

  it('allows the owner a sealed marker', async () => {
    await assertSucceeds(setDoc(doc(asAlice(), 'dateMarkers/new'), newMarker()));
    await assertSucceeds(addDoc(collection(asAlice(), 'dateMarkers'), newMarker()));
  });

  it('denies a marker owned by someone else, or written signed out', async () => {
    await assertFails(setDoc(doc(asAlice(), 'dateMarkers/new'), newMarker({ ownerID: BOB })));
    await assertFails(setDoc(doc(asGuest(), 'dateMarkers/new'), newMarker()));
  });

  it('denies a plaintext day or name, a missing, extra or mistyped field', async () => {
    const db = asAlice();
    await assertFails(setDoc(doc(db, 'dateMarkers/new'), newMarker({ day: '2026-12-20' })));
    await assertFails(setDoc(doc(db, 'dateMarkers/new'), newMarker({ name: 'Moved house' })));
    await assertFails(setDoc(doc(db, 'dateMarkers/new'), newMarker({ habit: 'aliceVice' })));
    await assertFails(setDoc(doc(db, 'dateMarkers/new'), { ...without(newMarker(), 'sealed'), name: 'Moved house' }));
    for (const key of ['sealed', 'ownerID', 'createdAt']) {
      await assertFails(setDoc(doc(db, 'dateMarkers/new'), without(newMarker(), key)));
    }
    await assertFails(setDoc(doc(db, 'dateMarkers/new'), newMarker({ updatedAt: serverTimestamp() })));
    await assertFails(setDoc(doc(db, 'dateMarkers/new'), newMarker({ createdAt: '2026-12-20' })));
    await assertFails(setDoc(doc(db, 'dateMarkers/new'), newMarker({ sealed: 'not bytes' })));
    await assertFails(setDoc(doc(db, 'dateMarkers/new'), newMarker({ sealed: bytesOf(29) })));
    await assertFails(setDoc(doc(db, 'dateMarkers/new'), newMarker({ sealed: bytesOf(4126) })));
  });

  it('lets the owner read their markers by ownerID and nobody else', async () => {
    await assertSucceeds(getDoc(doc(asAlice(), 'dateMarkers/aliceMarker')));
    await assertSucceeds(getDocs(query(collection(asAlice(), 'dateMarkers'), where('ownerID', '==', ALICE))));
    await assertFails(getDoc(doc(asAlice(), 'dateMarkers/bobMarker')));
    await assertFails(getDoc(doc(asGuest(), 'dateMarkers/aliceMarker')));
    await assertFails(getDocs(collection(asAlice(), 'dateMarkers')));
    await assertFails(getDocs(query(collection(asAlice(), 'dateMarkers'), where('ownerID', '==', BOB))));
  });

  it('lets the owner replace the envelope, and nothing else', async () => {
    const db = asAlice();
    await assertSucceeds(updateDoc(doc(db, 'dateMarkers/aliceMarker'), { sealed: bytesOf(29 + 128, 2) }));
    await assertFails(updateDoc(doc(db, 'dateMarkers/aliceMarker'), { name: 'Moved house' }));
    await assertFails(updateDoc(doc(db, 'dateMarkers/aliceMarker'), { ownerID: BOB }));
    await assertFails(updateDoc(doc(db, 'dateMarkers/aliceMarker'), { createdAt: new Date() }));
    await assertFails(updateDoc(doc(db, 'dateMarkers/aliceMarker'), { sealed: deleteField() }));
    await assertFails(updateDoc(doc(db, 'dateMarkers/aliceMarker'), { sealed: bytesOf(4126) }));
    await assertFails(updateDoc(doc(db, 'dateMarkers/bobMarker'), { sealed: envelope }));
    await assertFails(updateDoc(doc(asGuest(), 'dateMarkers/aliceMarker'), { sealed: envelope }));
  });

  it('lets the owner delete their marker, and nobody else', async () => {
    await assertFails(deleteDoc(doc(asBob(), 'dateMarkers/aliceMarker')));
    await assertFails(deleteDoc(doc(asAlice(), 'dateMarkers/bobMarker')));
    await assertSucceeds(deleteDoc(doc(asAlice(), 'dateMarkers/aliceMarker')));
  });
});

describe('calls', () => {
  const at = new Date('2026-12-14T08:00:00Z');
  const aliceWeek = `calls/${ALICE}_2026-12-14`;
  const bobWeek = `calls/${BOB}_2026-12-14`;
  const newWeek = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    createdAt: at,
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, aliceWeek), newWeek());
      await setDoc(doc(db, bobWeek), newWeek({ ownerID: BOB }));
    });
  });

  it('allows the owner a sealed week under their uid and a day', async () => {
    await assertSucceeds(setDoc(doc(asAlice(), `calls/${ALICE}_2026-12-21`), newWeek()));
  });

  it('denies a week under another id, for someone else, or signed out', async () => {
    const db = asAlice();
    for (const id of [
      `${BOB}_2026-12-21`,
      `${ALICE}2026-12-21`,
      `${ALICE}_2026-12-2`,
      `${ALICE}_2026-12-21x`,
      `x${ALICE}_2026-12-21`,
      `${ALICE}_20261221`,
      `${ALICE}_2026-12-21_2026-12-21`,
      '2026-12-21',
      ALICE,
    ]) {
      await assertFails(setDoc(doc(db, `calls/${id}`), newWeek()));
    }
    await assertFails(setDoc(doc(db, `calls/${BOB}_2026-12-21`), newWeek({ ownerID: BOB })));
    await assertFails(setDoc(doc(db, `calls/${ALICE}_2026-12-21`), newWeek({ ownerID: BOB })));
    await assertFails(setDoc(doc(asGuest(), `calls/${ALICE}_2026-12-21`), newWeek()));
  });

  it('denies plaintext guesses, a missing, extra or mistyped field', async () => {
    const db = asAlice();
    const path = `calls/${ALICE}_2026-12-21`;
    await assertFails(setDoc(doc(db, path), newWeek({ week: '2026-12-21' })));
    await assertFails(setDoc(doc(db, path), newWeek({ guesses: [] })));
    await assertFails(setDoc(doc(db, path), { ...without(newWeek(), 'sealed'), guesses: [] }));
    for (const key of ['sealed', 'ownerID', 'createdAt']) {
      await assertFails(setDoc(doc(db, path), without(newWeek(), key)));
    }
    await assertFails(setDoc(doc(db, path), newWeek({ createdAt: '2026-12-21' })));
    await assertFails(setDoc(doc(db, path), newWeek({ sealed: 'not bytes' })));
    await assertFails(setDoc(doc(db, path), newWeek({ sealed: bytesOf(4126) })));
  });

  it('lets the owner get a week by id, existing or not, and list theirs by ownerID', async () => {
    await assertSucceeds(getDoc(doc(asAlice(), aliceWeek)));
    await assertSucceeds(getDoc(doc(asAlice(), `calls/${ALICE}_2027-01-04`)));
    await assertSucceeds(getDocs(query(collection(asAlice(), 'calls'), where('ownerID', '==', ALICE))));
  });

  it('denies anyone else reading a week', async () => {
    await assertFails(getDoc(doc(asAlice(), bobWeek)));
    await assertFails(getDoc(doc(asAlice(), `calls/${BOB}_2027-01-04`)));
    await assertFails(getDoc(doc(asGuest(), aliceWeek)));
    await assertFails(getDocs(collection(asAlice(), 'calls')));
    await assertFails(getDocs(query(collection(asAlice(), 'calls'), where('ownerID', '==', BOB))));
  });

  it('lets the owner replace the envelope as guesses are made, and nothing else', async () => {
    const db = asAlice();
    await assertSucceeds(updateDoc(doc(db, aliceWeek), { sealed: bytesOf(29 + 256, 2) }));
    await assertFails(updateDoc(doc(db, aliceWeek), { guesses: [] }));
    await assertFails(updateDoc(doc(db, aliceWeek), { ownerID: BOB }));
    await assertFails(updateDoc(doc(db, aliceWeek), { createdAt: new Date() }));
    await assertFails(updateDoc(doc(db, aliceWeek), { sealed: deleteField() }));
    await assertFails(updateDoc(doc(db, bobWeek), { sealed: envelope }));
    await assertFails(updateDoc(doc(asGuest(), aliceWeek), { sealed: envelope }));
  });

  it('lets the owner delete their week, and nobody else', async () => {
    await assertFails(deleteDoc(doc(asBob(), aliceWeek)));
    await assertFails(deleteDoc(doc(asAlice(), bobWeek)));
    await assertSucceeds(deleteDoc(doc(asAlice(), aliceWeek)));
  });
});

describe('appState', () => {
  const at = new Date('2026-12-19T21:00:00Z');
  const fileEnvelope = (bucket = 4096) => bytesOf(29 + bucket);
  const newState = (overrides = {}) => ({
    sealed: fileEnvelope(),
    ownerID: ALICE,
    createdAt: at,
    rev: 1,
    ...overrides,
  });
  const path = `appState/${ALICE}`;

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, path), newState());
      await setDoc(doc(db, `appState/${BOB}`), newState({ ownerID: BOB }));
    });
  });

  const clearAlice = () =>
    testEnv.withSecurityRulesDisabled((context) => deleteDoc(doc(context.firestore(), path)));

  it('lets the owner get it by uid, existing or not, and list it by ownerID', async () => {
    await assertSucceeds(getDoc(doc(asAlice(), path)));
    await clearAlice();
    await assertSucceeds(getDoc(doc(asAlice(), path)));
    await assertSucceeds(getDocs(query(collection(asAlice(), 'appState'), where('ownerID', '==', ALICE), limit(1))));
  });

  it('denies anyone else reading it', async () => {
    await assertFails(getDoc(doc(asBob(), path)));
    await assertFails(getDoc(doc(asGuest(), path)));
    await assertFails(getDocs(collection(asAlice(), 'appState')));
  });

  it('allows the owner to create it at rev 1 under their own uid', async () => {
    await clearAlice();
    await assertSucceeds(setDoc(doc(asAlice(), path), newState()));
  });

  it('denies a create at another rev, under another id, or for someone else', async () => {
    await clearAlice();
    const db = asAlice();
    await assertFails(setDoc(doc(db, path), newState({ rev: 0 })));
    await assertFails(setDoc(doc(db, path), newState({ rev: 2 })));
    await assertFails(setDoc(doc(db, `appState/${BOB}`), newState({ ownerID: ALICE })));
    await assertFails(setDoc(doc(db, 'appState/other'), newState()));
    await assertFails(setDoc(doc(db, path), newState({ ownerID: BOB })));
    await assertFails(setDoc(doc(asGuest(), path), newState()));
  });

  it('denies plaintext content, a missing or extra field', async () => {
    await clearAlice();
    const db = asAlice();
    await assertFails(setDoc(doc(db, path), newState({ areas: ['food'] })));
    await assertFails(setDoc(doc(db, path), { ...without(newState(), 'sealed'), intake: {} }));
    for (const key of ['sealed', 'ownerID', 'createdAt', 'rev']) {
      await assertFails(setDoc(doc(db, path), without(newState(), key)));
    }
    await assertFails(setDoc(doc(db, path), newState({ createdAt: '2026-12-19' })));
    await assertFails(setDoc(doc(db, path), newState({ sealed: 'not bytes' })));
  });

  it('takes the largest file envelope, and nothing bigger', async () => {
    await clearAlice();
    const db = asAlice();
    await assertSucceeds(setDoc(doc(db, path), newState({ sealed: fileEnvelope(262144) })));
    await clearAlice();
    await assertFails(setDoc(doc(db, path), newState({ sealed: bytesOf(29 + 262144 + 1) })));
    await assertFails(setDoc(doc(db, path), newState({ sealed: bytesOf(29) })));
  });

  it('refuses a skipped rev, a replayed rev, or the envelope without a rev', async () => {
    const db = asAlice();
    await assertFails(updateDoc(doc(db, path), { sealed: fileEnvelope(), rev: 3 }));
    await assertFails(updateDoc(doc(db, path), { sealed: fileEnvelope(), rev: 1 }));
    await assertFails(updateDoc(doc(db, path), { sealed: fileEnvelope() }));
    await assertSucceeds(updateDoc(doc(db, path), { sealed: fileEnvelope(8192), rev: 2 }));
    await assertFails(updateDoc(doc(db, path), { sealed: fileEnvelope(), rev: 2 }));
  });

  it('refuses an update of anything else, or an oversize envelope', async () => {
    const db = asAlice();
    await assertFails(updateDoc(doc(db, path), { rev: 2, ownerID: BOB }));
    await assertFails(updateDoc(doc(db, path), { rev: 2, createdAt: new Date() }));
    await assertFails(updateDoc(doc(db, path), { rev: 2, areas: ['food'] }));
    await assertFails(updateDoc(doc(db, path), { rev: 2, sealed: bytesOf(29 + 262144 + 1) }));
  });

  it('denies another user updating or deleting it', async () => {
    await assertFails(updateDoc(doc(asBob(), path), { sealed: fileEnvelope(), rev: 2 }));
    await assertFails(deleteDoc(doc(asBob(), path)));
    await assertSucceeds(deleteDoc(doc(asAlice(), path)));
  });
});

// One per person: the plaintext consent the server reads, the contract level
// and the sealed rest of the profile.
describe('accountState', () => {
  const at = new Date('2026-12-19T09:10:00Z');
  const path = `accountState/${ALICE}`;
  const consent = (overrides = {}) => ({ version: 1, areas: ['habits', 'notes'], at: 1766135400000, ...overrides });
  const newState = (overrides = {}) => ({
    ownerID: ALICE,
    createdAt: at,
    sealed: bytesOf(29 + 4096),
    level: 1,
    consent: consent(),
    ...overrides,
  });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, path), newState());
      await setDoc(doc(db, `accountState/${BOB}`), newState({ ownerID: BOB }));
    });
  });

  const clearAlice = () =>
    testEnv.withSecurityRulesDisabled((context) => deleteDoc(doc(context.firestore(), path)));

  it('lets the owner get it by uid, existing or not, and list it by ownerID', async () => {
    const snapshot = await assertSucceeds(getDoc(doc(asAlice(), path)));
    assert.deepEqual(snapshot.get('consent.areas'), ['habits', 'notes']);
    await clearAlice();
    await assertSucceeds(getDoc(doc(asAlice(), path)));
    await assertSucceeds(getDocs(query(collection(asAlice(), 'accountState'), where('ownerID', '==', ALICE), limit(1))));
  });

  it('denies anyone else reading it', async () => {
    await assertFails(getDoc(doc(asBob(), path)));
    await assertFails(getDoc(doc(asGuest(), path)));
    await assertFails(getDocs(collection(asAlice(), 'accountState')));
  });

  it('allows a create with the full record, or with only ownerID and createdAt', async () => {
    await clearAlice();
    await assertSucceeds(setDoc(doc(asAlice(), path), newState()));
    await clearAlice();
    await assertSucceeds(setDoc(doc(asAlice(), path), { ownerID: ALICE, createdAt: at }));
    await clearAlice();
    await assertSucceeds(setDoc(doc(asAlice(), path), newState({ consent: consent({ areas: [] }) })));
    await clearAlice();
    const every = ['habits', 'food', 'training', 'mood', 'notes', 'health', 'calendar', 'findings'];
    await assertSucceeds(setDoc(doc(asAlice(), path), newState({ consent: consent({ areas: every, version: 2 }) })));
  });

  it('denies a create under another id, for someone else, or signed out', async () => {
    await clearAlice();
    const db = asAlice();
    await assertFails(setDoc(doc(db, 'accountState/other'), newState()));
    await assertFails(setDoc(doc(db, path), newState({ ownerID: BOB })));
    await assertFails(setDoc(doc(asGuest(), path), newState()));
    await assertFails(setDoc(doc(asBob(), path), newState()));
  });

  it('denies a missing or extra field, plaintext profile or a mistyped field', async () => {
    await clearAlice();
    const db = asAlice();
    for (const key of ['ownerID', 'createdAt']) {
      await assertFails(setDoc(doc(db, path), without(newState(), key)));
    }
    await assertFails(setDoc(doc(db, path), newState({ buyingLevel: 2 })));
    await assertFails(setDoc(doc(db, path), newState({ consentVersion: 1 })));
    await assertFails(setDoc(doc(db, path), newState({ createdAt: '2026-12-19' })));
    await assertFails(setDoc(doc(db, path), newState({ sealed: 'not bytes' })));
    await assertFails(setDoc(doc(db, path), newState({ sealed: bytesOf(29) })));
    await assertFails(setDoc(doc(db, path), newState({ sealed: bytesOf(29 + 262144 + 1) })));
    await assertFails(setDoc(doc(db, path), newState({ level: 0 })));
    await assertFails(setDoc(doc(db, path), newState({ level: 1.5 })));
    await assertFails(setDoc(doc(db, path), newState({ level: '1' })));
  });

  it('holds the consent to {version, areas, at} with known areas, each once', async () => {
    await clearAlice();
    const db = asAlice();
    const bad = [
      'all',
      { version: 1, areas: ['habits'] },
      consent({ extra: true }),
      consent({ version: 0 }),
      consent({ version: '1' }),
      consent({ version: 1.5 }),
      consent({ areas: 'habits' }),
      consent({ areas: ['habits', 'urges'] }),
      consent({ areas: ['habits', 'habits'] }),
      consent({ areas: [1] }),
      consent({ at: 0 }),
      consent({ at: '2026-12-19' }),
      consent({ at: at }),
      consent({ at: 1766135400000.5 }),
    ];
    for (const value of bad) {
      await assertFails(setDoc(doc(db, path), newState({ consent: value })));
    }
  });

  it('lets the owner tick and untick areas, withdraw consent, and replace the envelope', async () => {
    const db = asAlice();
    const ref = doc(db, path);
    await assertSucceeds(updateDoc(ref, { consent: consent({ areas: ['habits', 'notes', 'mood'], at: 1766135500000 }) }));
    await assertSucceeds(updateDoc(ref, { 'consent.areas': ['notes'] }));
    await assertSucceeds(updateDoc(ref, { sealed: bytesOf(29 + 8192) }));
    await assertSucceeds(updateDoc(ref, { consent: deleteField() }));
    await assertSucceeds(updateDoc(ref, { consent: consent() }));
  });

  it('refuses an update into a bad consent, or of anything else', async () => {
    const db = asAlice();
    const ref = doc(db, path);
    await assertFails(updateDoc(ref, { 'consent.areas': ['habits', 'urges'] }));
    await assertFails(updateDoc(ref, { 'consent.version': deleteField() }));
    await assertFails(updateDoc(ref, { 'consent.extra': 1 }));
    await assertFails(updateDoc(ref, { sealed: deleteField() }));
    await assertFails(updateDoc(ref, { sealed: bytesOf(29 + 262144 + 1) }));
    await assertFails(updateDoc(ref, { ownerID: BOB }));
    await assertFails(updateDoc(ref, { createdAt: new Date() }));
    await assertFails(updateDoc(ref, { buyingLevel: 2 }));
  });

  it('lets the level rise, never fall or vanish', async () => {
    const db = asAlice();
    const ref = doc(db, path);
    await assertFails(updateDoc(ref, { level: 0 }));
    await assertFails(updateDoc(ref, { level: deleteField() }));
    await assertSucceeds(updateDoc(ref, { level: 2 }));
    await assertFails(updateDoc(ref, { level: 1 }));
    await assertSucceeds(updateDoc(ref, { level: 2 }));
    await clearAlice();
    await assertSucceeds(setDoc(ref, { ownerID: ALICE, createdAt: at }));
    await assertSucceeds(updateDoc(ref, { level: 1 }));
    await clearAlice();
    await assertSucceeds(setDoc(ref, { ownerID: ALICE, createdAt: at }));
    await assertSucceeds(updateDoc(ref, { level: 2 }));
  });

  it('denies another user updating or deleting it; the owner may delete', async () => {
    await assertFails(updateDoc(doc(asBob(), path), { consent: consent({ areas: [] }) }));
    await assertFails(deleteDoc(doc(asBob(), path)));
    await assertSucceeds(deleteDoc(doc(asAlice(), path)));
  });
});

// The coach's daily allowance: counted only by the server.
describe('allowances', () => {
  const allowance = { day: '2026-12-19', used: 12 };

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, `allowances/${ALICE}`), allowance);
      await setDoc(doc(db, `allowances/${BOB}`), { ...allowance, used: 0 });
    });
  });

  it('lets the owner get their allowance, written or not', async () => {
    const snapshot = await assertSucceeds(getDoc(doc(asAlice(), `allowances/${ALICE}`)));
    assert.equal(snapshot.get('used'), 12);
    await testEnv.withSecurityRulesDisabled((context) => deleteDoc(doc(context.firestore(), `allowances/${ALICE}`)));
    const missing = await assertSucceeds(getDoc(doc(asAlice(), `allowances/${ALICE}`)));
    assert.equal(missing.exists(), false);
  });

  it('denies reading another user\'s allowance, signed in or not, and listing', async () => {
    await assertFails(getDoc(doc(asAlice(), `allowances/${BOB}`)));
    await assertFails(getDoc(doc(asGuest(), `allowances/${ALICE}`)));
    await assertFails(getDocs(collection(asAlice(), 'allowances')));
  });

  it('denies the owner creating, changing or deleting their allowance', async () => {
    const db = asAlice();
    const ref = doc(db, `allowances/${ALICE}`);
    await assertFails(updateDoc(ref, { used: 0 }));
    await assertFails(setDoc(ref, { day: '2026-12-19', used: 0 }));
    await assertFails(deleteDoc(ref));
    await testEnv.withSecurityRulesDisabled((context) => deleteDoc(doc(context.firestore(), `allowances/${ALICE}`)));
    await assertFails(setDoc(ref, { day: '2026-12-19', used: 0 }));
  });
});

// Train's food log, weigh-ins, food shops, kitchen, meal plans, the children
// a household cooks for and the photos sent to its coach: the file envelope at
// five sizes; all may be replaced but a photo.
for (const [name, bucket, updates] of [
  ['meals', 16384, true], ['weighIns', 4096, true], ['foodSpend', 4096, true], ['kitchenItems', 4096, true], ['mealPlans', 262144, true],
  ['dependents', 16384, true], ['coachPhotos', 524288, false],
]) {
  describe(name, () => {
    const at = new Date('2026-12-08T18:40:00Z');
    const newDoc = (overrides = {}) => ({ sealed: bytesOf(29 + 4096), ownerID: ALICE, createdAt: at, ...overrides });

    beforeEach(async () => {
      await testEnv.withSecurityRulesDisabled(async (context) => {
        const db = context.firestore();
        await setDoc(doc(db, `${name}/alice1`), newDoc());
        await setDoc(doc(db, `${name}/bob1`), newDoc({ ownerID: BOB }));
      });
    });

    it('allows the owner to create, get and list theirs by time', async () => {
      const db = asAlice();
      await assertSucceeds(addDoc(collection(db, name), newDoc()));
      await assertSucceeds(getDoc(doc(db, `${name}/alice1`)));
      await assertSucceeds(
        getDocs(
          query(collection(db, name), where('ownerID', '==', ALICE), where('createdAt', '>=', at), orderBy('createdAt', 'desc')),
        ),
      );
    });

    it('denies reading another person\'s', async () => {
      await assertFails(getDoc(doc(asAlice(), `${name}/bob1`)));
      await assertFails(getDoc(doc(asGuest(), `${name}/alice1`)));
      await assertFails(getDocs(collection(asAlice(), name)));
    });

    it('denies plaintext, a missing or extra field, or someone else as owner', async () => {
      const db = asAlice();
      await assertFails(addDoc(collection(db, name), newDoc({ text: 'Skyr' })));
      await assertFails(addDoc(collection(db, name), newDoc({ ownerID: BOB })));
      await assertFails(addDoc(collection(asGuest(), name), newDoc()));
      await assertFails(addDoc(collection(db, name), newDoc({ createdAt: '2026-12-08' })));
      await assertFails(addDoc(collection(db, name), newDoc({ sealed: 'not bytes' })));
      for (const key of ['sealed', 'ownerID', 'createdAt']) {
        await assertFails(addDoc(collection(db, name), without(newDoc(), key)));
      }
    });

    it('takes the largest envelope, and nothing bigger', async () => {
      const db = asAlice();
      await assertSucceeds(addDoc(collection(db, name), newDoc({ sealed: bytesOf(29 + bucket) })));
      await assertFails(addDoc(collection(db, name), newDoc({ sealed: bytesOf(29 + bucket + 1) })));
      await assertFails(addDoc(collection(db, name), newDoc({ sealed: bytesOf(29) })));
    });

    it(updates ? 'lets only the owner replace the envelope, and nothing else' : 'never allows an update', async () => {
      const own = doc(asAlice(), `${name}/alice1`);
      await (updates ? assertSucceeds : assertFails)(updateDoc(own, { sealed: bytesOf(29 + bucket / 2) }));
      await assertFails(updateDoc(own, { sealed: bytesOf(29 + bucket + 1) }));
      await assertFails(updateDoc(own, { createdAt: new Date() }));
      await assertFails(updateDoc(own, { ownerID: BOB }));
      await assertFails(updateDoc(own, { text: 'Skyr' }));
      await assertFails(updateDoc(doc(asBob(), `${name}/alice1`), { sealed: bytesOf(29 + bucket / 2) }));
    });

    it('lets only the owner delete', async () => {
      await assertFails(deleteDoc(doc(asBob(), `${name}/alice1`)));
      await assertSucceeds(deleteDoc(doc(asAlice(), `${name}/alice1`)));
    });
  });
}

// The shopping list's ticks: a second envelope on a plan, written alone by a
// plain update so it queues offline (docs/fitness/coach-kitchen.md, "Ticks").
describe('mealPlans ticks', () => {
  const at = new Date('2026-12-08T18:40:00Z');
  const plan = (overrides = {}) => ({ sealed: bytesOf(29 + 4096), ownerID: ALICE, createdAt: at, ...overrides });

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'mealPlans/alice1'), plan());
    });
  });

  it('lets the owner set and replace the ticks alone, or with the plan', async () => {
    const own = doc(asAlice(), 'mealPlans/alice1');
    await assertSucceeds(updateDoc(own, { ticks: bytesOf(29 + 4096) }));
    await assertSucceeds(updateDoc(own, { ticks: bytesOf(29 + 65536) }));
    await assertSucceeds(updateDoc(own, { sealed: bytesOf(29 + 8192), ticks: bytesOf(29 + 4096) }));
    await assertSucceeds(updateDoc(own, { sealed: bytesOf(29 + 4096) }));
  });

  it('denies ticks that are not bytes, too big or too small, or someone else\'s', async () => {
    const own = doc(asAlice(), 'mealPlans/alice1');
    await assertFails(updateDoc(own, { ticks: 'salt|spoon' }));
    await assertFails(updateDoc(own, { ticks: bytesOf(29 + 65536 + 1) }));
    await assertFails(updateDoc(own, { ticks: bytesOf(29) }));
    await assertFails(updateDoc(own, { ticks: bytesOf(29 + 4096), createdAt: new Date() }));
    await assertFails(updateDoc(doc(asBob(), 'mealPlans/alice1'), { ticks: bytesOf(29 + 4096) }));
  });

  it('never takes ticks on create', async () => {
    await assertFails(addDoc(collection(asAlice(), 'mealPlans'), plan({ ticks: bytesOf(29 + 4096) })));
  });

  it('queues a ticks update offline and lands it when back', async () => {
    const db = asAlice();
    await disableNetwork(db);
    const sent = updateDoc(doc(db, 'mealPlans/alice1'), { ticks: bytesOf(29 + 4096) });
    await enableNetwork(db);
    await assertSucceeds(sent);
  });
});

// One event, logged once (docs/fitness/one-event.md): an entry, the entries
// that came with it and its meal are separate queued writes under ids two
// devices both know. What the app may assume of them, whatever order they land in.
describe('one event written by two devices', () => {
  const at = new Date('2026-12-09T14:10:00.123Z');
  const own = 'activities/tap1';
  const other = 'activities/tap1-junkFood';
  const meal = 'meals/tap1';
  const entry = (fill) => newActivity({ createdAt: at, quantity: 1, sealed: bytesOf(29 + 64, fill), updatedAt: serverTimestamp() });
  const food = (fill, overrides = {}) => ({ sealed: bytesOf(29 + 4096, fill), ownerID: ALICE, createdAt: at, ...overrides });
  const fillOf = async (db, path) => (await getDoc(doc(db, path))).data().sealed.toUint8Array()[0];

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'vices/aliceVice'), vice());
    });
  });

  // [db] offline while [write] queues, then back: resolves to each write's own outcome.
  const queued = async (db, write) => {
    await disableNetwork(db);
    const sent = write().map((w) => w.then(() => 'taken', (e) => e.code));
    return async () => {
      await enableNetwork(db);
      return Promise.all(sent);
    };
  };

  for (const order of [['phone', 'mac'], ['mac', 'phone']]) {
    it(`takes the same three documents from both, ${order[0]} first, and keeps one of each`, async () => {
      const dbs = { phone: asAlice(), mac: asAlice() };
      const fill = { phone: 1, mac: 2 };
      const online = {};
      for (const name of order) {
        online[name] = await queued(dbs[name], () => [own, other, meal].map((path) => setDoc(
          doc(dbs[name], path), path === meal ? food(fill[name]) : entry(fill[name]),
        )));
      }
      for (const name of order) assert.deepEqual(await online[name](), ['taken', 'taken', 'taken'], name);
      const db = asAlice();
      const made = await getDocs(query(collection(db, 'activities'), where('ownerID', '==', ALICE)));
      assert.deepEqual(made.docs.map((d) => d.id).filter((id) => id.startsWith('tap1')).sort(), ['tap1', 'tap1-junkFood']);
      // The last to arrive wins whole.
      for (const path of [own, other, meal]) assert.equal(await fillOf(db, path), fill[order[1]]);
    });

    it(`takes each half alone, the ${order[0] === 'phone' ? 'entry' : 'meal'} first`, async () => {
      const phone = asAlice();
      const mac = asAlice();
      const online = {
        phone: await queued(phone, () => [setDoc(doc(phone, own), entry(1))]),
        mac: await queued(mac, () => [setDoc(doc(mac, meal), food(2))]),
      };
      for (const name of order) assert.deepEqual(await online[name](), ['taken']);
      assert.equal(await fillOf(asAlice(), own), 1);
      assert.equal(await fillOf(asAlice(), meal), 2);
    });
  }

  it('refuses the same meal at another createdAt, so a moved entry never moves it', async () => {
    const db = asAlice();
    await assertSucceeds(setDoc(doc(db, meal), food(1)));
    await assertFails(setDoc(doc(db, meal), food(2, { createdAt: new Date(at.getTime() + 1) })));
    assert.equal(await fillOf(db, meal), 1);
  });

  it('lets a completion that arrives late undo a correction, and bring back a deleted meal', async () => {
    const phone = asAlice();
    const mac = asAlice();
    await setDoc(doc(phone, meal), food(1));
    let online = await queued(mac, () => [setDoc(doc(mac, meal), food(2))]);
    await updateDoc(doc(phone, meal), { sealed: bytesOf(29 + 4096, 3) });
    assert.deepEqual(await online(), ['taken']);
    assert.equal(await fillOf(asAlice(), meal), 2);

    online = await queued(mac, () => [setDoc(doc(mac, meal), food(2))]);
    await deleteDoc(doc(phone, meal));
    assert.deepEqual(await online(), ['taken']);
    assert.equal(await fillOf(asAlice(), meal), 2);
  });

  it('refuses an entry for a habit that is gone, and takes the rest of the event', async () => {
    const db = asAlice();
    const online = await queued(db, () => [
      setDoc(doc(db, own), entry(1)),
      setDoc(doc(db, other), { ...entry(1), viceID: 'goneVice' }),
      setDoc(doc(db, meal), food(1)),
    ]);
    assert.deepEqual(await online(), ['taken', 'permission-denied', 'taken']);
  });
});

// The delta read's cursor: an optional server time on every create and update
// of an entry or a day note, never a client-chosen one.
describe('updatedAt', () => {
  const DAY = '2026-11-15';
  const aliceNote = `dayNotes/${ALICE}_${DAY}`;
  const stampedNote = (overrides = {}) => ({
    sealed: envelope,
    ownerID: ALICE,
    day: DAY,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  });
  const forged = [
    Timestamp.fromDate(new Date('2030-01-01T00:00:00Z')),
    Timestamp.fromDate(new Date('2020-01-01T00:00:00Z')),
    new Date(),
    'now',
    0,
    null,
  ];

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, 'activities/aliceStamped'), newActivity({ createdAt, updatedAt: createdAt }));
      await setDoc(doc(db, aliceNote), stampedNote({ createdAt, updatedAt: createdAt }));
      await setDoc(
        doc(db, `dayNotes/${ALICE}_2026-11-14`),
        without(stampedNote({ day: '2026-11-14', createdAt }), 'updatedAt'),
      );
    });
  });

  describe('activities', () => {
    it('allows a create stamped with the server time', async () => {
      await assertSucceeds(
        setDoc(doc(asAlice(), 'activities/new'), newActivity({ updatedAt: serverTimestamp() })),
      );
    });

    it('still allows a create without it', async () => {
      await assertSucceeds(setDoc(doc(asAlice(), 'activities/new'), newActivity()));
    });

    it('denies a create stamped with any other value or type', async () => {
      for (const value of forged) {
        await assertFails(setDoc(doc(asAlice(), 'activities/new'), newActivity({ updatedAt: value })));
      }
    });

    it("denies a stamped create of someone else's entry", async () => {
      await assertFails(
        setDoc(doc(asBob(), 'activities/new'), newActivity({ updatedAt: serverTimestamp() })),
      );
    });

    it('allows an update stamped with the server time, on a legacy entry too', async () => {
      for (const id of ['aliceStamped', 'aliceActivity', 'aliceLegacyActivity', 'aliceZeroActivity']) {
        await assertSucceeds(
          updateDoc(doc(asAlice(), `activities/${id}`), { quantity: 3, updatedAt: serverTimestamp() }),
        );
      }
    });

    it('allows an update that leaves an existing stamp alone, as an older build makes', async () => {
      await assertSucceeds(updateDoc(doc(asAlice(), 'activities/aliceStamped'), { quantity: 3 }));
    });

    it('denies an update stamped with any other value, or removing the stamp', async () => {
      for (const value of [...forged, deleteField()]) {
        await assertFails(
          updateDoc(doc(asAlice(), 'activities/aliceStamped'), { quantity: 3, updatedAt: value }),
        );
      }
      for (const value of forged) {
        await assertFails(updateDoc(doc(asAlice(), 'activities/aliceActivity'), { updatedAt: value }));
      }
    });

    it("denies a stamped update of someone else's entry", async () => {
      await assertFails(
        updateDoc(doc(asBob(), 'activities/aliceStamped'), { quantity: 3, updatedAt: serverTimestamp() }),
      );
      await assertFails(
        updateDoc(doc(asAlice(), 'activities/bobActivity'), { quantity: 3, updatedAt: serverTimestamp() }),
      );
    });

    it('allows the delta query on the caller\'s own entries only', async () => {
      const since = Timestamp.fromDate(new Date('2000-01-01T00:00:00Z'));
      await assertSucceeds(
        getDocs(
          query(
            collection(asAlice(), 'activities'),
            where('ownerID', '==', ALICE),
            where('updatedAt', '>=', since),
          ),
        ),
      );
      await assertFails(
        getDocs(query(collection(asAlice(), 'activities'), where('updatedAt', '>=', since))),
      );
      await assertFails(
        getDocs(
          query(collection(asAlice(), 'activities'), where('ownerID', '==', BOB), where('updatedAt', '>=', since)),
        ),
      );
    });
  });

  describe('dayNotes', () => {
    it('allows a create stamped with the server time, and one without it', async () => {
      await assertSucceeds(setDoc(doc(asAlice(), `dayNotes/${ALICE}_2026-11-16`), stampedNote({ day: '2026-11-16' })));
      await assertSucceeds(
        setDoc(doc(asAlice(), `dayNotes/${ALICE}_2026-11-17`), without(stampedNote({ day: '2026-11-17' }), 'updatedAt')),
      );
    });

    it('denies a create stamped with any other value or type', async () => {
      for (const value of forged) {
        await assertFails(
          setDoc(doc(asAlice(), `dayNotes/${ALICE}_2026-11-16`), stampedNote({ day: '2026-11-16', updatedAt: value })),
        );
      }
    });

    it('allows an envelope update stamped with the server time, on an unstamped note too', async () => {
      await assertSucceeds(updateDoc(doc(asAlice(), aliceNote), { sealed: envelope, updatedAt: serverTimestamp() }));
      await assertSucceeds(
        updateDoc(doc(asAlice(), `dayNotes/${ALICE}_2026-11-14`), { sealed: envelope, updatedAt: serverTimestamp() }),
      );
      await assertSucceeds(updateDoc(doc(asAlice(), aliceNote), { sealed: envelope }));
    });

    it('denies an update stamped with any other value, removing it, or by another user', async () => {
      for (const value of [...forged, deleteField()]) {
        await assertFails(updateDoc(doc(asAlice(), aliceNote), { sealed: envelope, updatedAt: value }));
      }
      await assertFails(updateDoc(doc(asBob(), aliceNote), { sealed: envelope, updatedAt: serverTimestamp() }));
    });
  });

  it('vices still refuse the field', async () => {
    await assertFails(setDoc(doc(asAlice(), 'vices/new'), newVice({ updatedAt: serverTimestamp() })));
    await assertFails(
      updateDoc(doc(asAlice(), 'vices/aliceVice'), { archived: true, updatedAt: serverTimestamp() }),
    );
  });
});

describe('summaries', () => {
  const summary = {
    computedAt: createdAt,
    windowDays: 90,
    vices: { aliceVice: { typical: 2, count: 14 } },
  };

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, `summaries/${ALICE}`), summary);
      await setDoc(doc(db, `summaries/${BOB}`), { ...summary, vices: {} });
    });
  });

  it('lets the owner read their summary', async () => {
    const snapshot = await assertSucceeds(getDoc(doc(asAlice(), `summaries/${ALICE}`)));
    assert.equal(snapshot.get('vices.aliceVice.typical'), 2);
  });

  it('lets the owner read a summary not yet written', async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await deleteDoc(doc(context.firestore(), `summaries/${ALICE}`));
    });
    const snapshot = await assertSucceeds(getDoc(doc(asAlice(), `summaries/${ALICE}`)));
    assert.equal(snapshot.exists(), false);
  });

  it('denies reading another user\'s summary, signed in or not', async () => {
    await assertFails(getDoc(doc(asAlice(), `summaries/${BOB}`)));
    await assertFails(getDoc(doc(asGuest(), `summaries/${ALICE}`)));
  });

  it('denies listing summaries', async () => {
    await assertFails(getDocs(collection(asAlice(), 'summaries')));
  });

  it('lets the owner delete their summary, there or not, and nobody else', async () => {
    await assertFails(deleteDoc(doc(asAlice(), `summaries/${BOB}`)));
    await assertFails(deleteDoc(doc(asGuest(), `summaries/${ALICE}`)));
    await assertSucceeds(deleteDoc(doc(asAlice(), `summaries/${ALICE}`)));
    await assertSucceeds(deleteDoc(doc(asAlice(), `summaries/${ALICE}`)));
  });

  it('denies the owner creating or changing their summary', async () => {
    const db = asAlice();
    await assertFails(updateDoc(doc(db, `summaries/${ALICE}`), { 'vices.aliceVice.typical': 9 }));
    await assertFails(setDoc(doc(db, `summaries/${ALICE}`), summary));
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await deleteDoc(doc(context.firestore(), `summaries/${ALICE}`));
    });
    await assertFails(setDoc(doc(db, `summaries/${ALICE}`), summary));
  });
});

describe('cleanup', () => {
  const state = { candidates: [ALICE], scannedAt: createdAt };

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'cleanup/state'), state);
    });
  });

  it('denies every client reading or listing it, signed in or not', async () => {
    for (const db of [asAlice(), asGuest()]) {
      await assertFails(getDoc(doc(db, 'cleanup/state')));
      await assertFails(getDocs(collection(db, 'cleanup')));
    }
  });

  it('denies every client creating, changing or deleting it', async () => {
    for (const db of [asAlice(), asGuest()]) {
      await assertFails(setDoc(doc(db, 'cleanup/state'), { candidates: [], scannedAt: createdAt }));
      await assertFails(updateDoc(doc(db, 'cleanup/state'), { candidates: [] }));
      await assertFails(deleteDoc(doc(db, 'cleanup/state')));
      await assertFails(setDoc(doc(db, 'cleanup/other'), state));
    }
  });
});

describe('keys', () => {
  const record = (overrides = {}) => ({
    keyID: 'AAAAAAAAAAAAAAAAAAAAAA==',
    wrapped: Bytes.fromUint8Array(new Uint8Array(61)),
    createdAt,
    saved: false,
    cardDismissed: false,
    ...overrides,
  });

  it('lets the owner create, read, flag, replace and delete their record', async () => {
    const db = asAlice();
    const ref = doc(db, `keys/${ALICE}`);
    await assertSucceeds(setDoc(ref, record()));
    await assertSucceeds(getDoc(ref));
    await assertSucceeds(updateDoc(ref, { saved: true }));
    await assertSucceeds(updateDoc(ref, { cardDismissed: true }));
    await assertSucceeds(setDoc(ref, record({ keyID: 'BBBBBBBBBBBBBBBBBBBBBB==' })));
    await assertSucceeds(deleteDoc(ref));
  });

  it('denies another user, signed in or not, any access', async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), `keys/${ALICE}`), record());
    });
    await assertFails(getDoc(doc(asBob(), `keys/${ALICE}`)));
    await assertFails(getDoc(doc(asGuest(), `keys/${ALICE}`)));
    await assertFails(updateDoc(doc(asBob(), `keys/${ALICE}`), { saved: true }));
    await assertFails(deleteDoc(doc(asBob(), `keys/${ALICE}`)));
    await assertFails(setDoc(doc(asBob(), `keys/${ALICE}`), record()));
    await assertFails(getDocs(collection(asAlice(), 'keys')));
  });

  it('denies a record with a missing, extra or mistyped field', async () => {
    const ref = doc(asAlice(), `keys/${ALICE}`);
    const { saved, ...withoutSaved } = record();
    await assertFails(setDoc(ref, withoutSaved));
    await assertFails(setDoc(ref, record({ key: 'the raw key' })));
    await assertFails(setDoc(ref, record({ keyID: 'short' })));
    await assertFails(setDoc(ref, record({ wrapped: Bytes.fromUint8Array(new Uint8Array(32)) })));
    await assertFails(setDoc(ref, record({ wrapped: 'not bytes' })));
    await assertFails(setDoc(ref, record({ createdAt: 'yesterday' })));
    await assertFails(setDoc(ref, record({ saved: 'yes' })));
  });

  it('denies an update that removes a field or adds one', async () => {
    const ref = doc(asAlice(), `keys/${ALICE}`);
    await assertSucceeds(setDoc(ref, record()));
    await assertFails(updateDoc(ref, { wrapped: deleteField() }));
    await assertFails(updateDoc(ref, { note: 'x' }));
  });
});

// Account.startAsGuest: an anonymous Firebase Auth user has a uid like any
// other, and the ownerID checks apply to it unchanged.
describe('a guest signed in anonymously', () => {
  const GUEST = 'guest';
  const asAnonymous = () =>
    testEnv
      .authenticatedContext(GUEST, { firebase: { sign_in_provider: 'anonymous' } })
      .firestore();

  it('creates, reads, edits and deletes its own vice and activity', async () => {
    const db = asAnonymous();
    await assertSucceeds(setDoc(doc(db, 'vices/guestVice'), newVice({ ownerID: GUEST })));
    await assertSucceeds(
      setDoc(
        doc(db, 'activities/guestActivity'),
        newActivity({ ownerID: GUEST, viceID: 'guestVice' }),
      ),
    );
    const mine = await assertSucceeds(
      getDocs(query(collection(db, 'activities'), where('ownerID', '==', GUEST))),
    );
    assert.deepEqual(mine.docs.map((d) => d.id), ['guestActivity']);
    await assertSucceeds(updateDoc(doc(db, 'activities/guestActivity'), { quantity: 3 }));
    await assertSucceeds(deleteDoc(doc(db, 'activities/guestActivity')));
    await assertSucceeds(deleteDoc(doc(db, 'vices/guestVice')));
  });

  it('cannot write as another owner or read another owner\'s data', async () => {
    const db = asAnonymous();
    await assertFails(addDoc(collection(db, 'vices'), newVice()));
    await assertFails(getDoc(doc(db, 'vices/aliceVice')));
    await assertFails(
      getDocs(query(collection(db, 'activities'), where('ownerID', '==', ALICE))),
    );
  });

  it('keeps its data once linked, since linking keeps the uid', async () => {
    await assertSucceeds(
      setDoc(doc(asAnonymous(), 'vices/guestVice'), newVice({ ownerID: GUEST })),
    );
    const linked = testEnv
      .authenticatedContext(GUEST, {
        email: 'sam@example.com',
        firebase: { sign_in_provider: 'password' },
      })
      .firestore();
    await assertSucceeds(getDoc(doc(linked, 'vices/guestVice')));
  });
});

// The Swift app's hand-added shopping lines, one list per person under their
// uid, in the file envelope; no rev.
describe('shoppingLists', () => {
  const at = new Date('2026-12-20T10:00:00Z');
  const fileEnvelope = (bucket = 4096) => bytesOf(29 + bucket);
  const newList = (overrides = {}) => ({ sealed: fileEnvelope(), ownerID: ALICE, createdAt: at, ...overrides });
  const path = `shoppingLists/${ALICE}`;

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      await setDoc(doc(db, path), newList());
      await setDoc(doc(db, `shoppingLists/${BOB}`), newList({ ownerID: BOB }));
    });
  });

  const clearAlice = () =>
    testEnv.withSecurityRulesDisabled((context) => deleteDoc(doc(context.firestore(), path)));

  it('lets the owner get it by uid, existing or not, and list it by ownerID', async () => {
    await assertSucceeds(getDoc(doc(asAlice(), path)));
    await clearAlice();
    await assertSucceeds(getDoc(doc(asAlice(), path)));
    await assertSucceeds(
      getDocs(query(collection(asAlice(), 'shoppingLists'), where('ownerID', '==', ALICE), limit(1))),
    );
  });

  it('denies anyone else reading it', async () => {
    await assertFails(getDoc(doc(asBob(), path)));
    await assertFails(getDoc(doc(asGuest(), path)));
    await assertFails(getDocs(collection(asAlice(), 'shoppingLists')));
  });

  it('allows the owner to create it under their own uid, and nobody else', async () => {
    await clearAlice();
    const db = asAlice();
    await assertFails(setDoc(doc(db, `shoppingLists/${BOB}`), newList()));
    await assertFails(setDoc(doc(db, 'shoppingLists/other'), newList()));
    await assertFails(setDoc(doc(db, path), newList({ ownerID: BOB })));
    await assertFails(setDoc(doc(asGuest(), path), newList()));
    await assertFails(setDoc(doc(asBob(), path), newList()));
    await assertSucceeds(setDoc(doc(db, path), newList()));
  });

  it('denies plaintext content, a rev, a missing or extra field', async () => {
    await clearAlice();
    const db = asAlice();
    await assertFails(setDoc(doc(db, path), newList({ lines: [] })));
    await assertFails(setDoc(doc(db, path), newList({ rev: 1 })));
    for (const key of ['sealed', 'ownerID', 'createdAt']) {
      await assertFails(setDoc(doc(db, path), without(newList(), key)));
    }
    await assertFails(setDoc(doc(db, path), newList({ createdAt: '2026-12-20' })));
    await assertFails(setDoc(doc(db, path), newList({ sealed: 'milk' })));
  });

  it('takes the largest file envelope, and nothing bigger', async () => {
    await clearAlice();
    const db = asAlice();
    await assertFails(setDoc(doc(db, path), newList({ sealed: bytesOf(29 + 262144 + 1) })));
    await assertFails(setDoc(doc(db, path), newList({ sealed: bytesOf(29) })));
    await assertSucceeds(setDoc(doc(db, path), newList({ sealed: fileEnvelope(262144) })));
  });

  it('lets the owner replace the envelope and nothing else', async () => {
    const db = asAlice();
    await assertSucceeds(updateDoc(doc(db, path), { sealed: fileEnvelope(8192) }));
    await assertSucceeds(setDoc(doc(db, path), newList({ sealed: fileEnvelope(16384) })));
    await assertFails(updateDoc(doc(db, path), { ownerID: BOB }));
    await assertFails(updateDoc(doc(db, path), { createdAt: new Date() }));
    await assertFails(updateDoc(doc(db, path), { lines: [] }));
    await assertFails(updateDoc(doc(db, path), { sealed: bytesOf(29 + 262144 + 1) }));
  });

  it('denies another user updating or deleting it', async () => {
    await assertFails(updateDoc(doc(asBob(), path), { sealed: fileEnvelope() }));
    await assertFails(deleteDoc(doc(asBob(), path)));
    await assertFails(deleteDoc(doc(asGuest(), path)));
    await assertSucceeds(deleteDoc(doc(asAlice(), path)));
  });
});

// The Swift app's extras for one of a person's own meal plans, under the
// plan's id, in the file envelope like the plan.
describe('mealExtras', () => {
  const fileEnvelope = (bucket = 4096) => bytesOf(29 + bucket);
  const newExtras = (overrides = {}) => ({ sealed: fileEnvelope(), ownerID: ALICE, createdAt, ...overrides });
  const path = 'mealExtras/plan1';

  beforeEach(async () => {
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), path), newExtras());
    });
  });

  it('lets the owner read and list it by ownerID, and nobody else', async () => {
    await assertSucceeds(getDoc(doc(asAlice(), path)));
    await assertSucceeds(getDocs(query(collection(asAlice(), 'mealExtras'), where('ownerID', '==', ALICE))));
    await assertFails(getDoc(doc(asBob(), path)));
    await assertFails(getDoc(doc(asGuest(), path)));
    await assertFails(getDocs(collection(asAlice(), 'mealExtras')));
  });

  it('allows the owner to create it sealed, and nobody else', async () => {
    await assertSucceeds(setDoc(doc(asAlice(), 'mealExtras/plan2'), newExtras()));
    await assertFails(setDoc(doc(asAlice(), 'mealExtras/plan3'), newExtras({ ownerID: BOB })));
    await assertFails(setDoc(doc(asBob(), 'mealExtras/plan3'), newExtras()));
    await assertFails(setDoc(doc(asGuest(), 'mealExtras/plan3'), newExtras()));
  });

  it('denies plaintext content, a missing or extra field, or a wrong envelope', async () => {
    const db = asAlice();
    const fresh = doc(db, 'mealExtras/plan2');
    await assertFails(setDoc(fresh, newExtras({ meals: {} })));
    await assertFails(setDoc(fresh, newExtras({ rev: 1 })));
    for (const key of ['sealed', 'ownerID', 'createdAt']) {
      await assertFails(setDoc(fresh, without(newExtras(), key)));
    }
    await assertFails(setDoc(fresh, newExtras({ sealed: bytesOf(29 + 262144 + 1) })));
    await assertFails(setDoc(fresh, newExtras({ sealed: bytesOf(29) })));
    await assertSucceeds(setDoc(fresh, newExtras({ sealed: fileEnvelope(262144) })));
  });

  it('lets the owner replace the envelope and nothing else', async () => {
    const db = asAlice();
    await assertSucceeds(updateDoc(doc(db, path), { sealed: fileEnvelope(8192) }));
    await assertFails(updateDoc(doc(db, path), { ownerID: BOB }));
    await assertFails(updateDoc(doc(db, path), { meals: {} }));
    await assertFails(updateDoc(doc(db, path), { sealed: bytesOf(29 + 262144 + 1) }));
  });

  it('denies another user updating or deleting it', async () => {
    await assertFails(updateDoc(doc(asBob(), path), { sealed: fileEnvelope() }));
    await assertFails(deleteDoc(doc(asBob(), path)));
    await assertSucceeds(deleteDoc(doc(asAlice(), path)));
  });
});
