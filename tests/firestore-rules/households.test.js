// Households (docs/design/household.md): membership, one-time invites, the
// member's own documents and the shared, rev-checked kitchen.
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
  arrayRemove,
  arrayUnion,
  collection,
  deleteDoc,
  doc,
  documentId,
  getDoc,
  getDocs,
  query,
  runTransaction,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
  writeBatch,
} from 'firebase/firestore';

const emulatorHost = process.env.FIRESTORE_EMULATOR_HOST;
if (!emulatorHost) {
  throw new Error('FIRESTORE_EMULATOR_HOST is unset; run via `npm test`.');
}
const separator = emulatorHost.lastIndexOf(':');

const HID = 'h1';
const KEY_ID = 'k'.repeat(24);
const INVITE = 'i'.repeat(24);
const OTHER_INVITE = 'j'.repeat(24);
const createdAt = Timestamp.fromDate(new Date('2026-01-01T12:00:00Z'));
const wrap = Bytes.fromUint8Array(new Uint8Array(61).fill(7));
const envelope = Bytes.fromUint8Array(new Uint8Array(29 + 64).fill(1));

let testEnv;
const as = (uid) => testEnv.authenticatedContext(uid).firestore();

const inFuture = (minutes) => Timestamp.fromMillis(Date.now() + minutes * 60_000);

// Alice's household, her wrap, her summary and one item, past the rules.
async function seedHousehold({ members = ['alice'], invite } = {}) {
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'households', HID), {
      members,
      createdBy: 'alice',
      createdAt,
      keyID: KEY_ID,
    });
    for (const uid of members) {
      await setDoc(doc(db, 'households', HID, 'keys', uid), { wrapped: wrap, createdAt });
      await setDoc(doc(db, 'households', HID, 'summaries', uid), {
        sealed: envelope,
        createdAt,
        updatedAt: createdAt,
      });
    }
    await setDoc(doc(db, 'households', HID, 'kitchenItems', 'item1'), {
      sealed: envelope,
      rev: 1,
      createdAt,
      updatedAt: createdAt,
    });
    if (invite) {
      await setDoc(doc(db, 'householdInvites', invite.id ?? INVITE), {
        hid: invite.hid ?? HID,
        sealedKey: wrap,
        createdBy: invite.createdBy ?? 'alice',
        createdAt,
        expiresAt: invite.expiresAt ?? inFuture(15),
      });
    }
  });
}

// What a joining phone writes: itself into members, its own wrap, and the
// invite deleted, in one batch.
function joinBatch(db, uid, { inviteID = INVITE, deleteInvite = true, members } = {}) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'households', HID), {
    members: members ?? arrayUnion(uid),
    joinedWith: inviteID,
  });
  batch.set(doc(db, 'households', HID, 'keys', uid), { wrapped: wrap, createdAt });
  if (deleteInvite) {
    batch.delete(doc(db, 'householdInvites', inviteID));
  }
  return batch.commit();
}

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
});

after(async () => {
  await testEnv.cleanup();
});

describe('households: creating one', () => {
  it('a person creates a household of only themselves with their wrap', async () => {
    const db = as('alice');
    const batch = writeBatch(db);
    batch.set(doc(db, 'households', HID), {
      members: ['alice'],
      createdBy: 'alice',
      createdAt: serverTimestamp(),
      keyID: KEY_ID,
    });
    batch.set(doc(db, 'households', HID, 'keys', 'alice'), { wrapped: wrap, createdAt });
    await assertSucceeds(batch.commit());
  });

  it('nobody creates a household with someone else in it', async () => {
    await assertFails(
      setDoc(doc(as('alice'), 'households', HID), {
        members: ['alice', 'bob'],
        createdBy: 'alice',
        createdAt,
        keyID: KEY_ID,
      }),
    );
  });

  it('a household holds no field beyond its set', async () => {
    await assertFails(
      setDoc(doc(as('alice'), 'households', HID), {
        members: ['alice'],
        createdBy: 'alice',
        createdAt,
        keyID: KEY_ID,
        name: 'Home',
      }),
    );
  });
});

describe('households: outsiders', () => {
  it('a non-member reads nothing of the household', async () => {
    await seedHousehold();
    const db = as('mallory');
    await assertFails(getDoc(doc(db, 'households', HID)));
    await assertFails(getDoc(doc(db, 'households', HID, 'summaries', 'alice')));
    await assertFails(getDocs(collection(db, 'households', HID, 'kitchenItems')));
    await assertFails(getDoc(doc(db, 'households', HID, 'keys', 'alice')));
    await assertFails(
      getDocs(query(collection(db, 'households'), where('members', 'array-contains', 'alice'))),
    );
  });

  it('a member finds their household by membership', async () => {
    await seedHousehold();
    const found = await assertSucceeds(
      getDocs(
        query(collection(as('alice'), 'households'), where('members', 'array-contains', 'alice')),
      ),
    );
    if (found.size !== 1) throw new Error(`found ${found.size} households`);
  });

  it('nobody adds themselves without an invite', async () => {
    await seedHousehold();
    const db = as('mallory');
    await assertFails(updateDoc(doc(db, 'households', HID), { members: arrayUnion('mallory') }));
    await assertFails(joinBatch(db, 'mallory', { inviteID: OTHER_INVITE }));
  });

  it('a non-member writes no item, summary or invite', async () => {
    await seedHousehold();
    const db = as('mallory');
    await assertFails(
      setDoc(doc(db, 'households', HID, 'kitchenItems', 'x'), {
        sealed: envelope,
        rev: 1,
        createdAt,
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(deleteDoc(doc(db, 'households', HID, 'kitchenItems', 'item1')));
    await assertFails(
      setDoc(doc(db, 'householdInvites', INVITE), {
        hid: HID,
        sealedKey: wrap,
        createdBy: 'mallory',
        createdAt: serverTimestamp(),
        expiresAt: inFuture(15),
      }),
    );
  });
});

describe('households: invites', () => {
  it('a member creates an invite of at most 24 hours', async () => {
    await seedHousehold();
    const db = as('alice');
    const invite = (expiresAt) => ({
      hid: HID,
      sealedKey: wrap,
      createdBy: 'alice',
      createdAt: serverTimestamp(),
      expiresAt,
    });
    await assertSucceeds(setDoc(doc(db, 'householdInvites', INVITE), invite(inFuture(15))));
    await assertFails(setDoc(doc(db, 'householdInvites', OTHER_INVITE), invite(inFuture(25 * 60))));
  });

  it('an invite is fetched by its id but never listed', async () => {
    await seedHousehold({ invite: {} });
    const db = as('bob');
    await assertSucceeds(getDoc(doc(db, 'householdInvites', INVITE)));
    await assertFails(getDocs(collection(db, 'householdInvites')));
  });
});

describe('households: joining', () => {
  it('the invite admits the joiner, who then reads the kitchen', async () => {
    await seedHousehold({ invite: {} });
    const db = as('bob');
    await assertSucceeds(joinBatch(db, 'bob'));
    await assertSucceeds(getDocs(collection(db, 'households', HID, 'kitchenItems')));
    await assertSucceeds(getDoc(doc(db, 'households', HID, 'summaries', 'alice')));
  });

  it('a join that leaves the invite behind is refused, so a code is used once', async () => {
    await seedHousehold({ invite: {} });
    await assertFails(joinBatch(as('bob'), 'bob', { deleteInvite: false }));
  });

  it('an expired invite admits nobody', async () => {
    await seedHousehold({ invite: { expiresAt: Timestamp.fromMillis(Date.now() - 60_000) } });
    await assertFails(joinBatch(as('bob'), 'bob'));
  });

  it("another household's invite does not open this one", async () => {
    await seedHousehold({ invite: { hid: 'h2' } });
    await assertFails(joinBatch(as('bob'), 'bob'));
  });

  it('a joiner adds only themselves', async () => {
    await seedHousehold({ invite: {} });
    await assertFails(joinBatch(as('bob'), 'bob', { members: ['alice', 'carol'] }));
  });

  it('a household holds at most two', async () => {
    await seedHousehold({ members: ['alice', 'bob'], invite: {} });
    await assertFails(joinBatch(as('carol'), 'carol'));
  });

  // Invites cannot be listed, so a leave cannot delete the ones its member
  // made; the rules make them dead instead.
  async function bobMadeAnInviteThenLeft() {
    await seedHousehold({ members: ['alice', 'bob'], invite: { createdBy: 'bob' } });
    const db = as('bob');
    const batch = writeBatch(db);
    batch.delete(doc(db, 'households', HID, 'keys', 'bob'));
    batch.delete(doc(db, 'households', HID, 'summaries', 'bob'));
    batch.update(doc(db, 'households', HID), { members: arrayRemove('bob') });
    await assertSucceeds(batch.commit());
  }

  it('an invite made by someone who has since left admits nobody', async () => {
    await bobMadeAnInviteThenLeft();
    await assertFails(joinBatch(as('carol'), 'carol'));
  });

  it('a leaver cannot come back with an invite they made', async () => {
    await bobMadeAnInviteThenLeft();
    await assertFails(joinBatch(as('bob'), 'bob'));
  });

  it("the one who stays can still invite after the other left", async () => {
    await bobMadeAnInviteThenLeft();
    await testEnv.withSecurityRulesDisabled((context) =>
      setDoc(doc(context.firestore(), 'householdInvites', OTHER_INVITE), {
        hid: HID,
        sealedKey: wrap,
        createdBy: 'alice',
        createdAt,
        expiresAt: inFuture(15),
      }),
    );
    await assertSucceeds(joinBatch(as('carol'), 'carol', { inviteID: OTHER_INVITE }));
  });
});

describe("households: members' own documents", () => {
  it('a member reads and writes only their own wrap', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const db = as('bob');
    await assertSucceeds(getDoc(doc(db, 'households', HID, 'keys', 'bob')));
    await assertFails(getDoc(doc(db, 'households', HID, 'keys', 'alice')));
    await assertFails(
      setDoc(doc(db, 'households', HID, 'keys', 'alice'), { wrapped: wrap, createdAt }),
    );
    await assertSucceeds(
      setDoc(doc(db, 'households', HID, 'keys', 'bob'), { wrapped: wrap, createdAt }),
    );
  });

  it("a member reads the other's summary but writes only their own", async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const db = as('bob');
    await assertSucceeds(getDoc(doc(db, 'households', HID, 'summaries', 'alice')));
    await assertFails(
      updateDoc(doc(db, 'households', HID, 'summaries', 'alice'), {
        sealed: envelope,
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(deleteDoc(doc(db, 'households', HID, 'summaries', 'alice')));
    await assertSucceeds(
      updateDoc(doc(db, 'households', HID, 'summaries', 'bob'), {
        sealed: envelope,
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('a summary is sealed only', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertFails(
      updateDoc(doc(as('bob'), 'households', HID, 'summaries', 'bob'), {
        allergies: ['peanuts'],
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

describe('households: leaving', () => {
  it('a member leaves with their own documents, then reads nothing', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const db = as('bob');
    const batch = writeBatch(db);
    batch.delete(doc(db, 'households', HID, 'keys', 'bob'));
    batch.delete(doc(db, 'households', HID, 'summaries', 'bob'));
    batch.update(doc(db, 'households', HID), { members: arrayRemove('bob') });
    await assertSucceeds(batch.commit());
    await assertFails(getDocs(collection(db, 'households', HID, 'kitchenItems')));
  });

  it('a member cannot remove the other', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertFails(
      updateDoc(doc(as('bob'), 'households', HID), { members: arrayRemove('alice') }),
    );
  });

  it("the one who stays may clear the leaver's documents", async () => {
    await seedHousehold({ members: ['alice'] });
    await testEnv.withSecurityRulesDisabled((context) =>
      setDoc(doc(context.firestore(), 'households', HID, 'summaries', 'bob'), {
        sealed: envelope,
        createdAt,
        updatedAt: createdAt,
      }),
    );
    await assertSucceeds(deleteDoc(doc(as('alice'), 'households', HID, 'summaries', 'bob')));
  });

  it('only the last member deletes the household', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertFails(deleteDoc(doc(as('alice'), 'households', HID)));
    await assertFails(updateDoc(doc(as('alice'), 'households', HID), { members: [] }));
    await testEnv.withSecurityRulesDisabled((context) =>
      updateDoc(doc(context.firestore(), 'households', HID), { members: ['alice'] }),
    );
    await assertSucceeds(deleteDoc(doc(as('alice'), 'households', HID)));
  });
});

describe('households: one kitchen, two coaches', () => {
  it('each write raises rev by exactly one, so a stale copy fails', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const item = (db) => doc(db, 'households', HID, 'kitchenItems', 'item1');
    await assertSucceeds(
      updateDoc(item(as('alice')), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }),
    );
    // Bob's coach acted on rev 1 too.
    await assertFails(
      updateDoc(item(as('bob')), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }),
    );
    await assertFails(updateDoc(item(as('bob')), { sealed: envelope, updatedAt: serverTimestamp() }));
    await assertSucceeds(
      updateDoc(item(as('bob')), { sealed: envelope, rev: 3, updatedAt: serverTimestamp() }),
    );
  });

  it('an item is born sealed at rev 1, with nothing in plaintext', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const db = as('bob');
    const item = (fields) =>
      setDoc(doc(db, 'households', HID, 'kitchenItems', 'item2'), {
        sealed: envelope,
        rev: 1,
        createdAt,
        updatedAt: serverTimestamp(),
        ...fields,
      });
    await assertFails(item({ name: 'Eggs' }));
    await assertFails(item({ rev: 5 }));
    await assertSucceeds(item({}));
    await assertSucceeds(deleteDoc(doc(db, 'households', HID, 'kitchenItems', 'item1')));
  });

  // docs/fitness/coach-kitchen.md, "Children": a child the household cooks
  // for is born sealed (up to 16 KiB) and rev-checked as an item is, and only
  // members read or write one.
  it('a child is born sealed at rev 1, members alone read it, and each write raises rev by one', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const big = (n) => Bytes.fromUint8Array(new Uint8Array(n).fill(3));
    const child = (db, id = 'child1') => doc(db, 'households', HID, 'dependents', id);
    const born = (db, fields = {}, id = 'child1') =>
      setDoc(child(db, id), { sealed: envelope, rev: 1, createdAt, updatedAt: serverTimestamp(), ...fields });
    await assertFails(born(as('carol')));
    await assertFails(born(as('alice'), { name: 'Robin' }));
    await assertFails(born(as('alice'), { rev: 2 }));
    await assertFails(born(as('alice'), { sealed: big(16384 + 30) }));
    await assertFails(born(as('alice'), { sealed: 'allergic to milk' }));
    await assertSucceeds(born(as('alice'), { sealed: big(16384 + 29) }));
    await assertSucceeds(getDocs(collection(as('bob'), 'households', HID, 'dependents')));
    await assertFails(getDoc(child(as('carol'))));
    await assertFails(getDocs(collection(as('carol'), 'households', HID, 'dependents')));
    await assertSucceeds(updateDoc(child(as('bob')), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(child(as('alice')), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(child(as('alice')), { sealed: envelope, rev: 3, updatedAt: serverTimestamp(), ageMonths: 13 }));
    await assertFails(updateDoc(child(as('carol')), { sealed: envelope, rev: 3, updatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(child(as('carol'))));
    await assertSucceeds(deleteDoc(child(as('alice'))));
  });

  // docs/fitness/coach-food-photos.md, "A cooked batch": a batch is the
  // household's, born sealed (up to 16 KiB) and rev-checked as an item is.
  it('a batch is born sealed at rev 1, members alone read it, and each write raises rev by one', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const big = (n) => Bytes.fromUint8Array(new Uint8Array(n).fill(4));
    const batch = (db, id = 'batch1') => doc(db, 'households', HID, 'batches', id);
    const born = (db, fields = {}) =>
      setDoc(batch(db), { sealed: envelope, rev: 1, createdAt, updatedAt: serverTimestamp(), ...fields });
    await assertFails(born(as('carol')));
    await assertFails(born(as('alice'), { name: 'Chilli' }));
    await assertFails(born(as('alice'), { rev: 2 }));
    await assertFails(born(as('alice'), { sealed: big(16384 + 30) }));
    await assertFails(born(as('alice'), { sealed: 'Chilli, 14 Dec' }));
    await assertSucceeds(born(as('alice'), { sealed: big(16384 + 29) }));
    await assertSucceeds(getDocs(collection(as('bob'), 'households', HID, 'batches')));
    await assertFails(getDoc(batch(as('carol'))));
    await assertFails(getDocs(collection(as('carol'), 'households', HID, 'batches')));
    await assertSucceeds(updateDoc(batch(as('bob')), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(batch(as('alice')), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(batch(as('alice')), { sealed: envelope, rev: 3, updatedAt: serverTimestamp(), name: 'Chilli' }));
    await assertFails(updateDoc(batch(as('carol')), { sealed: envelope, rev: 3, updatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(batch(as('carol'))));
    await assertSucceeds(deleteDoc(batch(as('alice'))));
  });

  it("a week's plan lives under its Monday", async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const plan = (week) =>
      setDoc(doc(as('alice'), 'households', HID, 'mealPlans', week), {
        sealed: envelope,
        rev: 1,
        createdAt,
        updatedAt: serverTimestamp(),
      });
    await assertSucceeds(plan('2026-12-14'));
    await assertFails(plan('next-week'));
  });

  // docs/fitness/coach-kitchen.md, "Ticks": a tick is a plain update, so it
  // queues offline as a transaction cannot.
  it("a shopping tick changes the plan's sealed ticks alone, with no rev bump", async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const week = '2026-12-14';
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'households', HID, 'mealPlans', week), {
        sealed: envelope,
        rev: 1,
        createdAt,
        updatedAt: createdAt,
      });
    });
    const plan = (uid) => doc(as(uid), 'households', HID, 'mealPlans', week);
    const ticks = (n) => Bytes.fromUint8Array(new Uint8Array(n).fill(2));
    await assertSucceeds(updateDoc(plan('bob'), { ticks: ticks(29 + 64) }));
    assert.equal((await getDoc(plan('bob'))).data().rev, 1);
    await assertSucceeds(updateDoc(plan('alice'), { ticks: ticks(65536 + 29) }));
    // The plan's next write still raises rev from 1, keeping the ticks.
    await assertSucceeds(
      updateDoc(plan('alice'), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }),
    );
    await assertFails(updateDoc(plan('bob'), { ticks: ticks(65536 + 30) }));
    await assertFails(updateDoc(plan('bob'), { ticks: ticks(29) }));
    await assertFails(updateDoc(plan('bob'), { ticks: 'milk, eggs' }));
    await assertFails(updateDoc(plan('bob'), { ticks: ticks(64), rev: 3 }));
    await assertFails(updateDoc(plan('bob'), { ticks: ticks(64), updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(plan('carol'), { ticks: ticks(64) }));
    await assertFails(
      setDoc(doc(as('bob'), 'households', HID, 'mealPlans', '2026-12-21'), {
        sealed: envelope,
        rev: 1,
        createdAt,
        updatedAt: serverTimestamp(),
        ticks: ticks(64),
      }),
    );
    await assertFails(
      updateDoc(doc(as('bob'), 'households', HID, 'kitchenItems', 'item1'), { ticks: ticks(64) }),
    );
    assert.equal((await getDoc(plan('alice'))).data().rev, 2);
  });
});

// The paths lib/household/household_remote.dart takes beyond pairing.
describe('households: what the store does', () => {
  // lib/household/household_cook.dart: a coach's cooked mark changes the
  // week's plan and up to 15 items in one transaction, each write's rule
  // reading the household once, under the 20 access calls a transaction may
  // make (householdTransactionDocs).
  it('a cooked mark: the plan and 15 items in one transaction', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await testEnv.withSecurityRulesDisabled(async (context) => {
      const db = context.firestore();
      const sealed = { sealed: envelope, rev: 1, createdAt, updatedAt: createdAt };
      await setDoc(doc(db, 'households', HID, 'mealPlans', '2026-12-14'), sealed);
      for (let i = 2; i <= 15; i++) await setDoc(doc(db, 'households', HID, 'kitchenItems', `item${i}`), sealed);
    });
    const db = as('bob');
    const refs = [
      doc(db, 'households', HID, 'mealPlans', '2026-12-14'),
      ...Array.from({ length: 15 }, (_, i) => doc(db, 'households', HID, 'kitchenItems', `item${i + 1}`)),
    ];
    await assertSucceeds(runTransaction(db, async (tx) => {
      const snaps = [];
      for (const ref of refs) snaps.push(await tx.get(ref));
      refs.forEach((ref, i) => {
        if (i === refs.length - 1) tx.delete(ref);
        else tx.update(ref, { sealed: envelope, rev: snaps[i].data().rev + 1, updatedAt: serverTimestamp() });
      });
    }));
    const plan = await getDoc(doc(db, 'households', HID, 'mealPlans', '2026-12-14'));
    assert.equal(plan.data().rev, 2);
  });

  it('a member whose journal key changed re-pairs: its wrap replaced and the invite spent', async () => {
    await seedHousehold({ members: ['alice', 'bob'], invite: {} });
    const db = as('bob');
    const batch = writeBatch(db);
    batch.set(doc(db, 'households', HID, 'keys', 'bob'), { wrapped: wrap, createdAt: serverTimestamp() });
    batch.delete(doc(db, 'householdInvites', INVITE));
    await assertSucceeds(batch.commit());
    // A non-member cannot use the same path to slip a wrap in.
    await seedHousehold({ members: ['alice'], invite: {} });
    const carol = as('carol');
    const sneak = writeBatch(carol);
    sneak.set(doc(carol, 'households', HID, 'keys', 'carol'), { wrapped: wrap, createdAt: serverTimestamp() });
    sneak.delete(doc(carol, 'householdInvites', INVITE));
    await assertFails(sneak.commit());
  });

  it('a member reads the plans from a week on by their ids', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await testEnv.withSecurityRulesDisabled(async (context) => {
      for (const week of ['2026-12-07', '2026-12-14']) {
        await setDoc(doc(context.firestore(), 'households', HID, 'mealPlans', week), {
          sealed: envelope,
          rev: 1,
          createdAt,
          updatedAt: createdAt,
        });
      }
    });
    const plans = (db) =>
      getDocs(
        query(
          collection(db, 'households', HID, 'mealPlans'),
          where(documentId(), '>=', '2026-12-14'),
        ),
      );
    const got = await assertSucceeds(plans(as('bob')));
    assert.deepEqual(
      got.docs.map((d) => d.id),
      ['2026-12-14'],
    );
    await assertFails(plans(as('carol')));
  });

  it('the last member deletes the shelves and summaries, then its wrap and the household', async () => {
    await seedHousehold({ members: ['alice'] });
    const db = as('alice');
    const children = writeBatch(db);
    children.delete(doc(db, 'households', HID, 'kitchenItems', 'item1'));
    children.delete(doc(db, 'households', HID, 'summaries', 'alice'));
    await assertSucceeds(children.commit());
    const last = writeBatch(db);
    last.delete(doc(db, 'households', HID, 'keys', 'alice'));
    last.delete(doc(db, 'households', HID));
    await assertSucceeds(last.commit());
  });

  it('a move creates the fresh household and copies an item in at rev 1', async () => {
    const db = as('alice');
    const fresh = 'm'.repeat(22) + '==';
    const create = writeBatch(db);
    create.set(doc(db, 'households', fresh), {
      members: ['alice'],
      createdBy: 'alice',
      createdAt: serverTimestamp(),
      keyID: KEY_ID,
    });
    create.set(doc(db, 'households', fresh, 'keys', 'alice'), { wrapped: wrap, createdAt: serverTimestamp() });
    await assertSucceeds(create.commit());
    await assertSucceeds(
      setDoc(doc(db, 'households', fresh, 'kitchenItems', 'item1'), {
        sealed: envelope,
        rev: 1,
        createdAt,
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

// The household's shared settings (docs/design/household.md, "Buying and
// the budget"): the buying level and weekly budget both members' coaches
// plan to, and the ledger of shopping ticks already applied to the kitchen.
describe('households: shared settings', () => {
  const settings = (db, id) => doc(db, 'households', HID, 'settings', id);
  const born = (fields = {}) => ({
    sealed: envelope,
    rev: 1,
    createdAt,
    updatedAt: serverTimestamp(),
    ...fields,
  });

  it('either member creates them sealed at rev 1, and both read them', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(settings(as('bob'), 'food'), born()));
    await assertSucceeds(getDoc(settings(as('alice'), 'food')));
    await assertSucceeds(setDoc(settings(as('alice'), 'ticksApplied'), born()));
  });

  it('each write raises rev by exactly one, so a stale copy fails', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(settings(as('alice'), 'food'), born()));
    const bump = (uid, rev) =>
      updateDoc(settings(as(uid), 'food'), { sealed: envelope, rev, updatedAt: serverTimestamp() });
    await assertSucceeds(bump('bob', 2));
    await assertFails(bump('alice', 2));
    await assertFails(updateDoc(settings(as('alice'), 'food'), { sealed: envelope, updatedAt: serverTimestamp() }));
    await assertSucceeds(bump('alice', 3));
  });

  it('nothing in plaintext, nothing too large, no other document', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const db = as('alice');
    await assertFails(setDoc(settings(db, 'food'), born({ budget: 80 })));
    await assertFails(setDoc(settings(db, 'food'), born({ rev: 2 })));
    await assertFails(
      setDoc(settings(db, 'food'), born({ sealed: Bytes.fromUint8Array(new Uint8Array(16384 + 30)) })),
    );
    await assertFails(setDoc(settings(db, 'food'), born({ sealed: Bytes.fromUint8Array(new Uint8Array(29)) })));
    await assertFails(setDoc(settings(db, 'food'), born({ sealed: 'eighty pounds' })));
    await assertFails(setDoc(settings(db, 'notes'), born()));
    await assertSucceeds(
      setDoc(settings(db, 'food'), born({ sealed: Bytes.fromUint8Array(new Uint8Array(16384 + 29)) })),
    );
  });

  // lib/household/household_bring_in.dart: the members whose own children
  // and kitchen are already in, so a retry or another device brings nothing
  // twice and nothing used up comes back.
  it('the bring-in ledger: either member creates it, raises rev by one, reads and deletes it', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(settings(as('alice'), 'broughtIn'), born()));
    await assertSucceeds(getDoc(settings(as('bob'), 'broughtIn')));
    const bump = (uid, rev) =>
      updateDoc(settings(as(uid), 'broughtIn'), { sealed: envelope, rev, updatedAt: serverTimestamp() });
    await assertSucceeds(bump('bob', 2));
    await assertFails(bump('alice', 2));
    await assertFails(
      setDoc(settings(as('alice'), 'broughtIn'), born({ members: ['alice'] })),
    );
    await assertFails(getDoc(settings(as('carol'), 'broughtIn')));
    await assertFails(bump('carol', 3));
    await assertFails(deleteDoc(settings(as('carol'), 'broughtIn')));
    await assertSucceeds(deleteDoc(settings(as('alice'), 'broughtIn')));
    await assertFails(setDoc(settings(as('carol'), 'broughtIn'), born()));
  });

  // Moving to a fresh key, dissolving, backup and the bring-in list every shelf.
  it('a member lists them; an outsider does not', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(settings(as('alice'), 'food'), born()));
    await assertSucceeds(setDoc(settings(as('alice'), 'broughtIn'), born()));
    const listed = await assertSucceeds(getDocs(collection(as('bob'), 'households', HID, 'settings')));
    assert.equal(listed.size, 2);
    await assertFails(getDocs(collection(as('carol'), 'households', HID, 'settings')));
  });

  it('an outsider reads and writes none of them', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(settings(as('alice'), 'food'), born()));
    await assertFails(getDoc(settings(as('carol'), 'food')));
    await assertFails(setDoc(settings(as('carol'), 'ticksApplied'), born()));
    await assertFails(
      updateDoc(settings(as('carol'), 'food'), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }),
    );
    await assertFails(deleteDoc(settings(as('carol'), 'food')));
    await assertSucceeds(deleteDoc(settings(as('bob'), 'food')));
  });

  // lib/household/household_ticks.dart: a tick made offline waits in the
  // plan's ticks; applying it writes the item, the ledger and the ticks
  // without it in one transaction, so it lands once whichever phone runs it.
  it("a pending tick applied: the item, the ledger and the plan's ticks in one transaction", async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    const week = '2026-12-14';
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'households', HID, 'mealPlans', week), {
        sealed: envelope,
        rev: 1,
        createdAt,
        updatedAt: createdAt,
        ticks: envelope,
      });
    });
    const db = as('bob');
    const plan = doc(db, 'households', HID, 'mealPlans', week);
    const item = doc(db, 'households', HID, 'kitchenItems', 'item1');
    const ledger = settings(db, 'ticksApplied');
    await assertSucceeds(runTransaction(db, async (tx) => {
      await tx.get(plan);
      const had = await tx.get(item);
      await tx.get(ledger);
      tx.update(item, { sealed: envelope, rev: had.data().rev + 1, updatedAt: serverTimestamp() });
      tx.set(ledger, born());
      tx.update(plan, { ticks: envelope });
    }));
    assert.equal((await getDoc(plan)).data().rev, 1);
    assert.equal((await getDoc(item)).data().rev, 2);
  });
});

// The Swift app's two more settings: hand-added shopping lines (up to the
// file envelope's 256 KiB) and the one dinner time; same member checks as
// `food`.
describe('households: shopping and dinner settings', () => {
  const settings = (db, id) => doc(db, 'households', HID, 'settings', id);
  const bytes = (n) => Bytes.fromUint8Array(new Uint8Array(n).fill(1));
  const born = (fields = {}) => ({ sealed: envelope, rev: 1, createdAt, updatedAt: serverTimestamp(), ...fields });

  it('either member creates, reads and rev-updates them; outsiders cannot', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    for (const id of ['shopping', 'dinner']) {
      await assertSucceeds(setDoc(settings(as('alice'), id), born()));
      await assertSucceeds(getDoc(settings(as('bob'), id)));
      await assertSucceeds(updateDoc(settings(as('bob'), id), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }));
      await assertFails(updateDoc(settings(as('alice'), id), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }));
      await assertFails(getDoc(settings(as('carol'), id)));
      await assertFails(updateDoc(settings(as('carol'), id), { sealed: envelope, rev: 3, updatedAt: serverTimestamp() }));
      await assertFails(deleteDoc(settings(as('carol'), id)));
      await assertFails(setDoc(settings(as('carol'), id), born()));
      await assertFails(getDoc(settings(testEnv.unauthenticatedContext().firestore(), id)));
      await assertSucceeds(deleteDoc(settings(as('bob'), id)));
      await assertFails(setDoc(settings(as('carol'), id), born()));
    }
  });

  it('refuses plaintext, extra fields and oversize envelopes', async () => {
    await seedHousehold({ members: ['alice'] });
    const db = as('alice');
    for (const id of ['shopping', 'dinner']) {
      await assertFails(setDoc(settings(db, id), born({ minute: 1140 })));
      await assertFails(setDoc(settings(db, id), born({ rev: 2 })));
      await assertFails(setDoc(settings(db, id), born({ sealed: bytes(29) })));
    }
    await assertFails(setDoc(settings(db, 'dinner'), born({ sealed: bytes(16384 + 30) })));
    await assertSucceeds(setDoc(settings(db, 'dinner'), born({ sealed: bytes(16384 + 29) })));
    await assertFails(setDoc(settings(db, 'shopping'), born({ sealed: bytes(262144 + 30) })));
    await assertSucceeds(setDoc(settings(db, 'shopping'), born({ sealed: bytes(262144 + 29) })));
  });
});

// The Swift app's extras for one week's plan, under its Monday, in the
// household shelf shape.
describe('households: meal extras', () => {
  const week = '2026-12-14';
  const extras = (db, id = week) => doc(db, 'households', HID, 'mealExtras', id);
  const bytes = (n) => Bytes.fromUint8Array(new Uint8Array(n).fill(1));
  const born = (fields = {}) => ({ sealed: envelope, rev: 1, createdAt, updatedAt: serverTimestamp(), ...fields });

  it('either member creates and reads them under a Monday, rev-checked', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(extras(as('alice')), born()));
    await assertSucceeds(getDocs(collection(as('bob'), 'households', HID, 'mealExtras')));
    await assertSucceeds(updateDoc(extras(as('bob')), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(extras(as('alice')), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }));
    await assertFails(updateDoc(extras(as('alice')), { sealed: envelope, updatedAt: serverTimestamp() }));
    await assertSucceeds(deleteDoc(extras(as('alice'))));
  });

  it('refuses another id, plaintext, extra fields and oversize envelopes', async () => {
    await seedHousehold({ members: ['alice'] });
    const db = as('alice');
    await assertFails(setDoc(extras(db, 'plan1'), born()));
    await assertFails(setDoc(extras(db), born({ meals: {} })));
    await assertFails(setDoc(extras(db), born({ ownerID: 'alice' })));
    await assertFails(setDoc(extras(db), born({ rev: 2 })));
    await assertFails(setDoc(extras(db), born({ updatedAt: createdAt })));
    await assertFails(setDoc(extras(db), born({ sealed: bytes(262144 + 30) })));
    await assertSucceeds(setDoc(extras(db), born({ sealed: bytes(262144 + 29) })));
  });

  it('outsiders and the signed-out cannot read or write them', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(extras(as('alice')), born()));
    const guest = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(extras(as('carol'))));
    await assertFails(getDoc(extras(guest)));
    await assertFails(setDoc(extras(as('carol'), '2026-12-21'), born()));
    await assertFails(updateDoc(extras(as('carol')), { sealed: envelope, rev: 2, updatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(extras(as('carol'))));
  });
});

// Each member's busy evenings: every member reads them, only their member
// writes or deletes them.
describe('households: evening spans', () => {
  const spans = (db, uid) => doc(db, 'households', HID, 'eveningSpans', uid);
  const bytes = (n) => Bytes.fromUint8Array(new Uint8Array(n).fill(1));
  const born = (fields = {}) => ({ sealed: envelope, createdAt, updatedAt: serverTimestamp(), ...fields });

  it('a member writes their own and the other member reads it', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(spans(as('alice'), 'alice'), born()));
    await assertSucceeds(getDoc(spans(as('bob'), 'alice')));
    await assertSucceeds(getDocs(collection(as('bob'), 'households', HID, 'eveningSpans')));
    await assertSucceeds(updateDoc(spans(as('alice'), 'alice'), { sealed: envelope, updatedAt: serverTimestamp() }));
    await assertSucceeds(setDoc(spans(as('alice'), 'alice'), born()));
  });

  it("no member writes or deletes the other's", async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(spans(as('alice'), 'alice'), born()));
    await assertFails(setDoc(spans(as('bob'), 'alice'), born()));
    await assertFails(updateDoc(spans(as('bob'), 'alice'), { sealed: envelope, updatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(spans(as('bob'), 'alice')));
    await assertSucceeds(deleteDoc(spans(as('alice'), 'alice')));
  });

  it('outsiders and the signed-out cannot read or write them', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(spans(as('alice'), 'alice'), born()));
    const guest = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(spans(as('carol'), 'alice')));
    await assertFails(getDoc(spans(guest, 'alice')));
    await assertFails(setDoc(spans(as('carol'), 'carol'), born()));
    await assertFails(deleteDoc(spans(as('carol'), 'alice')));
  });

  it('refuses plaintext, extra fields, a client clock and oversize envelopes', async () => {
    await seedHousehold({ members: ['alice'] });
    const db = as('alice');
    await assertFails(setDoc(spans(db, 'alice'), born({ spans: [] })));
    await assertFails(setDoc(spans(db, 'alice'), born({ rev: 1 })));
    await assertFails(setDoc(spans(db, 'alice'), born({ updatedAt: createdAt })));
    await assertFails(setDoc(spans(db, 'alice'), born({ sealed: bytes(16384 + 30) })));
    await assertSucceeds(setDoc(spans(db, 'alice'), born({ sealed: bytes(16384 + 29) })));
    await assertFails(updateDoc(spans(db, 'alice'), { createdAt: Timestamp.now(), updatedAt: serverTimestamp() }));
  });

  it('a member who has left may still delete their own', async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(spans(as('bob'), 'bob'), born()));
    await testEnv.withSecurityRulesDisabled((context) =>
      updateDoc(doc(context.firestore(), 'households', HID), { members: ['alice'] }),
    );
    await assertFails(setDoc(spans(as('bob'), 'bob'), born()));
    await assertSucceeds(deleteDoc(spans(as('bob'), 'bob')));
  });

  it("the member left behind clears a departed member's, so a dissolve can", async () => {
    await seedHousehold({ members: ['alice', 'bob'] });
    await assertSucceeds(setDoc(spans(as('bob'), 'bob'), born()));
    await testEnv.withSecurityRulesDisabled((context) =>
      updateDoc(doc(context.firestore(), 'households', HID), { members: ['alice'] }),
    );
    await assertFails(updateDoc(spans(as('alice'), 'bob'), { sealed: envelope, updatedAt: serverTimestamp() }));
    await assertFails(deleteDoc(spans(as('carol'), 'bob')));
    await assertSucceeds(deleteDoc(spans(as('alice'), 'bob')));
  });
});
