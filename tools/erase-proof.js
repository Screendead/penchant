#!/usr/bin/env node
// Delete account, checked from outside the app on the local emulators: everything either server holds, not the list the
// app sweeps.
//
//   node tools/erase-proof.js seed <email>       a document in every collection firestore.rules names, for that account
//   node tools/erase-proof.js left <email|uid>   everything that names the account: ids, values, sign-ins
//   node tools/erase-proof.js save <file>        a hash of every document, for `others`
//   node tools/erase-proof.js others <file> <uid> what changed since `save` in documents that never named that account
//
// NODE_PATH=<checkout>/admin/node_modules finds firebase-admin.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
process.env.FIRESTORE_EMULATOR_HOST ??= '127.0.0.1:8080';
process.env.FIREBASE_AUTH_EMULATOR_HOST ??= '127.0.0.1:9099';
process.env.METADATA_SERVER_DETECTION = 'none';
const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, Timestamp } = require('firebase-admin/firestore');

initializeApp({ projectId: 'demo-tracker' });
const db = getFirestore();
const auth = getAuth();
// `allowances` is closed to clients and nothing writes it any more.
const SERVER_ONLY = ['allowances', 'cleanup', 'households', 'householdInvites', 'keys'];

async function everyDocument(visit, from = db) {
  for (const collection of await from.listCollections()) {
    const held = new Map((await collection.get()).docs.map((doc) => [doc.ref.path, doc.data()]));
    const refs = await collection.listDocuments();
    for (let i = 0; i < refs.length; i += 200) {
      await Promise.all(refs.slice(i, i + 200).map((ref) => {
        visit(ref.path, held.get(ref.path) ?? null);
        return everyDocument(visit, ref);
      }));
    }
  }
}

const text = (data) =>
  JSON.stringify(data, (_, v) => (v?.type === 'Buffer' ? Buffer.from(v.data).toString('latin1') : v));
const hash = (data) => crypto.createHash('sha1').update(text(data) ?? 'missing').digest('hex');

function topCollections() {
  const rules = fs.readFileSync(path.join(__dirname, '..', 'firestore.rules'), 'utf8');
  return [...rules.matchAll(/^ {4}match \/(\w+)\/\{(\w+)\}/gm)].map((m) => ({ name: m[1], byUid: m[2] === 'uid' }));
}

async function seed(email) {
  const { uid } = await auth.getUserByEmail(email);
  const writer = db.bulkWriter();
  const at = (i) => Timestamp.fromMillis(Date.now() - i * 3600e3);
  const sealed = (size) => crypto.randomBytes(size);
  const vices = await db.collection('vices').where('ownerID', '==', uid).get();
  const viceID = vices.docs[0]?.id ?? 'none';
  const made = {};
  for (const { name, byUid } of topCollections()) {
    // A habit the app made stands for its collection: one it cannot open would only clutter the screens.
    if (SERVER_ONLY.includes(name) || (name === 'vices' && !vices.empty)) continue;
    const count = { activities: 620, coachPhotos: 23, meals: 40 }[name] ?? 3;
    for (let i = 0; i < (byUid ? 1 : count); i++) {
      const ref = byUid ? db.doc(`${name}/${uid}`) : db.collection(name).doc();
      if (byUid && (await ref.get()).exists) continue;
      const extra = name === 'activities' ? { viceID, quantity: 1 } : { sealed: sealed(name === 'coachPhotos' ? 400000 : 93) };
      const own = name === 'summaries' ? {} : { ownerID: uid };
      writer.set(ref, name === 'summaries' ? { computedAt: at(0), windowDays: 28, vices: { [viceID]: 3 } } : { ...own, createdAt: at(i + 1), ...extra });
      made[name] = (made[name] ?? 0) + 1;
    }
  }
  const homes = await db.collection('households').where('members', 'array-contains', uid).get();
  for (const home of homes.docs) {
    for (const own of ['summaries', 'eveningSpans']) {
      writer.set(home.ref.collection(own).doc(uid), { sealed: sealed(93), createdAt: at(1), updatedAt: at(1) });
      made[`household ${own}`] = 1;
    }
  }
  await writer.close();
  console.log(uid, made);
}

async function left(who) {
  const user = who.includes('@') ? await auth.getUserByEmail(who).catch(() => null) : await auth.getUser(who).catch(() => null);
  const uid = user?.uid ?? who;
  const found = {};
  let read = 0;
  await everyDocument((where, data) => {
    read++;
    if (!where.includes(uid) && !(text(data) ?? '').includes(uid)) return;
    const shape = where.split('/').map((part, i) => (i % 2 ? (part === uid ? '<uid>' : '*') : part)).join('/');
    const how = data === null ? 'missing parent' : (data.ownerID === uid ? 'ownerID' : where.includes(uid) ? 'id' : `value of ${Object.keys(data).filter((k) => (text(data[k]) ?? '').includes(uid))}`);
    const key = `${shape} (${how})`;
    found[key] = (found[key] ?? 0) + 1;
  });
  console.log(`read ${read} documents; signed up: ${user ? `yes, ${user.uid}` : 'no'}`);
  console.log(Object.keys(found).length ? found : 'nothing left');
}

async function hashes() {
  const all = {};
  await everyDocument((where, data) => {
    all[where] = { hash: hash(data), names: `${where} ${text(data)}` };
  });
  return all;
}

async function main([command, a, b]) {
  if (command === 'seed') return seed(a);
  if (command === 'left') return left(a);
  if (command === 'save') return fs.writeFileSync(a, JSON.stringify(await hashes()));
  if (command === 'others') {
    const before = JSON.parse(fs.readFileSync(a, 'utf8'));
    const after = await hashes();
    const changed = Object.keys(before).filter((k) => !before[k].names.includes(b) && before[k].hash !== after[k]?.hash);
    return console.log(`${Object.keys(before).length} before, ${Object.keys(after).length} after; not theirs and changed:`, changed.slice(0, 20));
  }
  console.error('seed | left | save | others');
  process.exitCode = 1;
}
main(process.argv.slice(2)).then(() => process.exit());
