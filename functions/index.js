'use strict';

const { initializeApp } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { FieldPath, FieldValue, Timestamp, getFirestore } = require('firebase-admin/firestore');
const { logger } = require('firebase-functions');
const { defineString } = require('firebase-functions/params');
const { HttpsError, onCall } = require('firebase-functions/v2/https');
const { onSchedule } = require('firebase-functions/v2/scheduler');
const Anthropic = require('@anthropic-ai/sdk');
const { oidcFederationProvider } = require('@anthropic-ai/sdk/lib/credentials/oidc-federation');

const { OWNED_COLLECTIONS, runCleanup } = require('./cleanup.js');
const { recentActivities, summarise } = require('./summary.js');
const { DailyCap, readNote, validNote, wantsQuestion } = require('./note_reader.js');
const { validFigures, writeWeekly } = require('./weekly_words.js');
const { askJournal, validInput } = require('./ask_journal.js');
const entryReader = require('./entry_reader.js');
const tagTidy = require('./tag_tidy.js');
const { verifiedCaller } = require('./caller.js');
const letter = require('./letter.js');
const analyst = require('./analyst.js');
const coachTalk = require('./coach_talk.js');
const coachTurn = require('./coach_turn/turn.js');
const coachLong = require('./coach_turn/long.js');
const { eraseAllowance } = require('./coach_turn/erase.js');

initializeApp();

const REGION = 'europe-west2';
const WINDOW_DAYS = 90;
const PAGE = 500;
const BATCH = 400;

// Every user with at least one habit, read as ownerID alone.
async function owners(db) {
  const uids = new Set();
  let last = null;
  for (;;) {
    let q = db.collection('vices').orderBy(FieldPath.documentId()).select('ownerID').limit(PAGE);
    if (last) q = q.startAfter(last);
    const page = await q.get();
    for (const doc of page.docs) {
      const uid = doc.get('ownerID');
      if (typeof uid === 'string' && uid !== '') uids.add(uid);
    }
    if (page.size < PAGE) return uids;
    last = page.docs[page.size - 1];
  }
}

async function refreshSummaries(db, now = new Date()) {
  const since = Timestamp.fromMillis(now.getTime() - WINDOW_DAYS * 24 * 60 * 60 * 1000);
  const computedAt = Timestamp.fromDate(now);
  const uids = await owners(db);

  let batch = db.batch();
  let pending = 0;
  const flush = async () => {
    if (pending > 0) await batch.commit();
    batch = db.batch();
    pending = 0;
  };

  for (const uid of uids) {
    const { rows, truncated } = await recentActivities(db, uid, since);
    if (truncated) logger.warn('Summary covers only the newest entries', { uid, entries: rows.length });
    batch.set(db.collection('summaries').doc(uid), {
      computedAt,
      windowDays: WINDOW_DAYS,
      vices: summarise(rows),
    });
    if (++pending >= BATCH) await flush();
  }

  // A user with no habits left, or a deleted account, keeps no summary.
  let removed = 0;
  for (const ref of await db.collection('summaries').listDocuments()) {
    if (!uids.has(ref.id)) {
      batch.delete(ref);
      removed++;
      if (++pending >= BATCH) await flush();
    }
  }
  await flush();
  logger.info('Summaries refreshed', { users: uids.size, removed });
}

exports.monthlySummaries = onSchedule(
  {
    region: REGION,
    schedule: '0 3 1 * *',
    timeZone: 'Etc/UTC',
    retryCount: 1,
    timeoutSeconds: 540,
    memory: '512MiB',
  },
  async () => {
    await refreshSummaries(getFirestore());
  },
);

// Dry run: the job only counts and logs. Setting this true is the reviewed
// change that lets it delete.
const DELETE_ORPHANED_DATA = false;
// One query an owner per collection, run in sequence, within the 540 s timeout.
const MAX_OWNERS_PER_COLLECTION = 5000;
const MAX_ID_PAGES = 100;
const MAX_DELETES_PER_RUN = 50;
// 40,000 documents a collection an owner; past it the next run carries on.
const MAX_DELETE_PAGES = 100;

// Each page jumps past the last owner seen, so a collection costs one read per
// distinct owner rather than one per document. Strings sort together in
// Firestore's value type ordering, so the scan starts at '' and ends at the
// first value that is not one.
function ownerScan(db, name) {
  return async (cursor) => {
    const page = await db
      .collection(name)
      .where('ownerID', cursor == null ? '>=' : '>', cursor ?? '')
      .orderBy('ownerID')
      .select('ownerID')
      .limit(1)
      .get();
    if (page.empty) return { uids: [], cursor, done: true };
    const uid = page.docs[0].get('ownerID');
    if (typeof uid !== 'string') return { uids: [], cursor, done: true };
    return { uids: [uid], cursor: uid, done: false };
  };
}

// Collections keyed by uid, read as ids alone.
function idScan(db, name) {
  return async (cursor) => {
    let q = db.collection(name).orderBy(FieldPath.documentId()).select().limit(PAGE);
    if (cursor) q = q.startAfter(cursor);
    const page = await q.get();
    return {
      uids: page.docs.map((doc) => doc.id),
      cursor: page.empty ? cursor : page.docs[page.size - 1],
      done: page.size < PAGE,
    };
  };
}

// Households by id, each page giving every member it holds.
function memberScan(db) {
  return async (cursor) => {
    let q = db.collection('households').orderBy(FieldPath.documentId()).select('members').limit(PAGE);
    if (cursor) q = q.startAfter(cursor);
    const page = await q.get();
    return {
      uids: page.docs.flatMap((doc) => {
        const members = doc.get('members');
        return Array.isArray(members) ? members : [];
      }),
      cursor: page.empty ? cursor : page.docs[page.size - 1],
      done: page.size < PAGE,
    };
  };
}

// A household and everything under it (its keys, summaries, kitchen items,
// plans, meal extras and evening spans; a document delete does not cascade),
// then its invites.
async function deleteHousehold(db, ref) {
  await db.recursiveDelete(ref);
  for (let pages = 0; pages < MAX_DELETE_PAGES; pages++) {
    const page = await db.collection('householdInvites').where('hid', '==', ref.id).select().limit(BATCH).get();
    if (page.empty) break;
    const batch = db.batch();
    for (const doc of page.docs) batch.delete(doc.ref);
    await batch.commit();
  }
}

function cleanupIO(db, auth) {
  const state = db.collection('cleanup').doc('state');
  const owned = (name, uid) => db.collection(name).where('ownerID', '==', uid);
  const homes = (uid) => db.collection('households').where('members', 'array-contains', uid);
  return {
    sources: [
      ...OWNED_COLLECTIONS.map((name) => [name, ownerScan(db, name), MAX_OWNERS_PER_COLLECTION]),
      ['keys', idScan(db, 'keys'), MAX_ID_PAGES],
      ['summaries', idScan(db, 'summaries'), MAX_ID_PAGES],
      ['allowances', idScan(db, 'allowances'), MAX_ID_PAGES],
      ['households', memberScan(db), MAX_ID_PAGES],
    ],
    getUsers: (identifiers) => auth.getUsers(identifiers),
    async readState() {
      const snapshot = await state.get();
      const candidates = snapshot.get('candidates');
      const scannedAt = snapshot.get('scannedAt');
      if (!Array.isArray(candidates) || !(scannedAt instanceof Timestamp)) return null;
      return { candidates, scannedAt: scannedAt.toDate() };
    },
    async writeState({ candidates, scannedAt }) {
      await state.set({ candidates, scannedAt: Timestamp.fromDate(scannedAt) });
    },
    async countOwned(uid) {
      const [counts, key, summary, allowance, households] = await Promise.all([
        Promise.all(OWNED_COLLECTIONS.map((name) => owned(name, uid).count().get())),
        db.collection('keys').doc(uid).get(),
        db.collection('summaries').doc(uid).get(),
        db.collection('allowances').doc(uid).get(),
        homes(uid).count().get(),
      ]);
      return {
        ...Object.fromEntries(OWNED_COLLECTIONS.map((name, i) => [name, counts[i].data().count])),
        keys: key.exists ? 1 : 0,
        summaries: summary.exists ? 1 : 0,
        allowances: allowance.exists ? 1 : 0,
        households: households.data().count,
      };
    },
    async deleteOwned(uid) {
      for (const name of OWNED_COLLECTIONS) {
        for (let pages = 0; pages < MAX_DELETE_PAGES; pages++) {
          const page = await owned(name, uid).select().limit(BATCH).get();
          if (page.empty) break;
          const batch = db.batch();
          for (const doc of page.docs) batch.delete(doc.ref);
          await batch.commit();
        }
      }
      const batch = db.batch();
      batch.delete(db.collection('keys').doc(uid));
      batch.delete(db.collection('summaries').doc(uid));
      batch.delete(db.collection('allowances').doc(uid));
      await batch.commit();
    },
    async householdsOf(uid) {
      const page = await homes(uid).select('members').get();
      return page.docs.map((doc) => ({ hid: doc.id, members: doc.get('members') }));
    },
    async leaveHousehold(hid, uid, { lastMember }) {
      const home = db.collection('households').doc(hid);
      const batch = db.batch();
      batch.delete(home.collection('keys').doc(uid));
      batch.delete(home.collection('summaries').doc(uid));
      batch.delete(home.collection('eveningSpans').doc(uid));
      if (!lastMember) batch.update(home, { members: FieldValue.arrayRemove(uid) });
      await batch.commit();
    },
    async deleteHousehold(hid) {
      await deleteHousehold(db, db.collection('households').doc(hid));
    },
    // listDocuments also names ids with no document but with subcollections.
    async strandedHouseholds() {
      const refs = await db.collection('households').listDocuments();
      const stranded = [];
      for (let i = 0; i < refs.length; i += PAGE) {
        const docs = await db.getAll(...refs.slice(i, i + PAGE), { fieldMask: ['members'] });
        for (const doc of docs) if (!doc.exists) stranded.push(doc.id);
      }
      return stranded;
    },
    async expiredInvites(now) {
      const page = await db
        .collection('householdInvites')
        .where('expiresAt', '<', Timestamp.fromDate(now))
        .select()
        .limit(BATCH)
        .get();
      return page.docs.map((doc) => doc.id);
    },
    async deleteInvites(ids) {
      const batch = db.batch();
      for (const id of ids) batch.delete(db.collection('householdInvites').doc(id));
      await batch.commit();
    },
    log: (level, message, fields) => logger[level](message, fields),
  };
}

// Firebase's anonymous-account clean-up deletes guest Auth users after 30 days
// and leaves their Firestore documents behind.
exports.dailyOrphanCleanup = onSchedule(
  {
    region: REGION,
    schedule: '30 4 * * *',
    timeZone: 'Etc/UTC',
    retryCount: 1,
    timeoutSeconds: 540,
    memory: '512MiB',
  },
  async () => {
    await runCleanup(cleanupIO(getFirestore(), getAuth()), {
      dryRun: !DELETE_ORPHANED_DATA,
      now: new Date(),
      maxDeletes: MAX_DELETES_PER_RUN,
    });
  },
);

// Workload identity federation with Anthropic: identifiers from the Claude
// Console, empty until set so that a deploy never prompts for them.
const federation = {
  federationRuleId: defineString('ANTHROPIC_FEDERATION_RULE_ID', { default: '' }),
  organizationId: defineString('ANTHROPIC_ORGANIZATION_ID', { default: '' }),
  serviceAccountId: defineString('ANTHROPIC_SERVICE_ACCOUNT_ID', { default: '' }),
  workspaceId: defineString('ANTHROPIC_WORKSPACE_ID', { default: '' }),
};

const IDENTITY_URL =
  'http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/identity' +
  '?audience=https://api.anthropic.com&format=full';

// A fresh Google-signed token per exchange: Anthropic refuses a reused one.
async function googleIdentityToken() {
  const response = await fetch(IDENTITY_URL, { headers: { 'Metadata-Flavor': 'Google' } });
  if (!response.ok) throw new Error(`metadata server answered ${response.status}`);
  return response.text();
}

// Under the functions emulator with ANTHROPIC_API_KEY set, a key client
// behind a spend ceiling (uat_spend.js); never loaded in production.
const UAT_KEY = process.env.FUNCTIONS_EMULATOR === 'true' && Boolean(process.env.ANTHROPIC_API_KEY);
const uat = UAT_KEY ? require('./uat_spend.js') : null;
const uatMeter = UAT_KEY ? uat.meterFromEnv() : null;

const clients = new Map();
// [timeout] in milliseconds; one client per timeout.
function anthropicClient(timeout = 8000) {
  if (clients.has(timeout)) return clients.get(timeout);
  if (UAT_KEY) {
    const keyed = new Anthropic({ apiKey: process.env.ANTHROPIC_API_KEY, timeout, maxRetries: 0 });
    clients.set(timeout, keyed);
    return keyed;
  }
  const ids = Object.fromEntries(Object.entries(federation).map(([key, param]) => [key, param.value()]));
  if (Object.values(ids).some((value) => value === '')) return null;
  const anthropic = new Anthropic({
    credentials: oidcFederationProvider({
      identityTokenProvider: googleIdentityToken,
      ...ids,
      baseURL: 'https://api.anthropic.com',
      fetch,
    }),
    // Inside the app's wait (10 s, or the letter's 240 s), with no retry.
    timeout,
    maxRetries: 0,
  });
  clients.set(timeout, anthropic);
  return anthropic;
}

const CALLABLE = {
  region: REGION,
  serviceAccount: 'note-reader@screendead-vice-tracker.iam.gserviceaccount.com',
  maxInstances: 2,
  timeoutSeconds: 15,
  memory: '256MiB',
  // The app skips App Check against the emulators.
  enforceAppCheck: process.env.FUNCTIONS_EMULATOR !== 'true',
};

const noteCap = new DailyCap();
const askCap = new DailyCap(60);
const weeklyCap = new DailyCap(10);
const letterCap = new DailyCap(3);
const tidyCap = new DailyCap(tagTidy.DAILY_CAP);
// A turn of the coach's conversation: the person's messages and the device's
// proactive turns share it. A turn is several model calls inside its budget
// (coachTalk.budgetFor: 110 s, or 330 s for a week of meals), itself inside
// the callable's 360 s and the app's wait for that kind of turn; each call is
// cut to what is left, so the callable's timeout lengthens no other turn.
const coachTalkCap = new DailyCap(coachTalk.DAILY_CAP);
const COACH_TALK_SDK_TIMEOUT_MS = coachTalk.MEAL_PLAN_TURN_BUDGET_MS;
// One turn with six photos peaks near 250 MiB and each more at once adds about
// 50 (tools/coach-photo-memory.js): room for a dozen.
const COACH_TALK_MEMORY = '1GiB';
// An investigation counts once, at its first step; later steps carry the
// transcript from the device, which proves nothing, so steps are capped too.
const investigationCap = new DailyCap(5);
const investigationStepCap = new DailyCap(40);
const entryCaps = {
  now: new DailyCap(entryReader.DAILY_CAP.now),
  days: new DailyCap(entryReader.DAILY_CAP.days),
};
// Inside the callable's 50 s timeout.
const ENTRY_SDK_TIMEOUT_MS = { now: 12000, days: 40000 };

// The letter's reply takes one to two minutes: the SDK gives up inside the
// function's timeout, which ends inside the app's 240 s wait.
const LETTER_SDK_TIMEOUT_MS = 200000;
const LETTER_CALLABLE = { ...CALLABLE, timeoutSeconds: 220, memory: '512MiB' };
// One step of an investigation, inside the app's 130 s wait.
const STEP_SDK_TIMEOUT_MS = 100000;
const STEP_CALLABLE = { ...CALLABLE, timeoutSeconds: 120, memory: '512MiB' };

// The client, or failed-precondition while the federation is not set up.
function configuredClient(name, timeout) {
  const client = anthropicClient(timeout);
  if (client == null) {
    logger.warn(name, { reason: 'not_configured' });
    throw new HttpsError('failed-precondition', 'This is not set up yet.');
  }
  if (UAT_KEY) {
    try {
      uatMeter.check(name);
    } catch {
      logger.warn(name, { reason: 'uat_spend_ceiling' });
      throw new HttpsError('failed-precondition', 'This is not set up yet.');
    }
    return uat.metered(client, name, uatMeter);
  }
  return client;
}

// Guests and unverified emails may not use Claude; checked before the cap and
// any model call.
function requireVerified(name, auth) {
  if (!verifiedCaller(auth)) {
    logger.warn(name, { reason: 'unverified' });
    throw new HttpsError('permission-denied', 'Verify an email address to use this.');
  }
}

function takeCap(name, cap, uid) {
  if (!cap.take(uid)) {
    logger.warn(name, { reason: 'daily_cap' });
    throw new HttpsError('resource-exhausted', 'Enough for today.');
  }
}

// Suggests starter-tree tags for one journal note, and with `question: true` a
// follow-up question. Logs counts and reason codes only: never the uid, the
// note, a quote or the model's output. A question's drop reason can carry a
// matched term after a colon, so only the part before it is logged.
exports.readNote = onCall(CALLABLE, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to read a note.');
  requireVerified('readNote', request.auth);
  const note = validNote(request.data);
  if (note == null) throw new HttpsError('invalid-argument', 'A note is 1 to 2000 characters.');
  const client = configuredClient('readNote');
  takeCap('readNote', noteCap, request.auth.uid);
  const asked = wantsQuestion(request.data);
  const { tags, dropped, reason, question, questionDrop } = await readNote(client, note, { question: asked });
  const fields = { reason, tags: tags.length, dropped };
  if (asked) {
    fields.question = question != null;
    if (typeof questionDrop === 'string') fields.questionDrop = questionDrop.split(':')[0];
  }
  logger.info('readNote', fields);
  return asked ? { tags, reason, question } : { tags, reason };
});

// Merges of own-words tag labels and mappings onto starter tags, for the
// person to approve on the device. Logs counts and the reason code only: never
// the uid, the labels or the model's output. Its own timeout, above the SDK's
// 25 s.
exports.tidyTags = onCall({ ...CALLABLE, timeoutSeconds: 30 }, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to tidy your tags.');
  requireVerified('tidyTags', request.auth);
  const labels = tagTidy.validLabels(request.data);
  if (labels == null) throw new HttpsError('invalid-argument', 'The tags are not in the expected form.');
  const client = configuredClient('tidyTags', 25000);
  takeCap('tidyTags', tidyCap, request.auth.uid);
  const { suggestions, dropped, reason } = await tagTidy.tidyTags(client, labels);
  logger.info('tidyTags', { reason, labels: labels.length, suggestions: suggestions.length, dropped });
  return { suggestions, reason };
});

// One paragraph in words over a week's figures. Logs the reason code only:
// never the uid, the figures or the paragraph.
exports.writeWeekly = onCall(CALLABLE, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to write a weekly review.');
  requireVerified('writeWeekly', request.auth);
  const figures = validFigures(request.data);
  if (figures == null) throw new HttpsError('invalid-argument', 'The figures are not in the expected form.');
  const client = configuredClient('writeWeekly');
  takeCap('writeWeekly', weeklyCap, request.auth.uid);
  const { text, reason } = await writeWeekly(client, figures);
  logger.info('writeWeekly', { reason });
  return { text, reason };
});

// Train's coach in conversation: one turn over what the device sends
// (coach_talk.js says what that may hold, and logFields what is logged: never
// the uid, the request, the reply or the search queries).
exports.coachTalk = onCall({ ...CALLABLE, timeoutSeconds: 360, memory: COACH_TALK_MEMORY }, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to talk to your coach.');
  requireVerified('coachTalk', request.auth);
  const input = coachTalk.validInput(request.data);
  if (input == null) throw new HttpsError('invalid-argument', 'The request is not in the expected form.');
  const client = configuredClient('coachTalk', COACH_TALK_SDK_TIMEOUT_MS);
  takeCap('coachTalk', coachTalkCap, request.auth.uid);
  const turn = await coachTalk.coachTalk(client, input);
  logger.info('coachTalk', coachTalk.logFields(input, turn));
  const cost = coachTalk.turnCost(turn.usage, turn.model);
  return turn.reason === 'ok'
    ? { reason: 'ok', reply: turn.reply, cost }
    : turn.reason === 'photos' ? { reason: 'photos', want: turn.want, cost } : { reason: turn.reason };
});

// A question about the journal turned into SQL the device runs. Logs the
// reason code only: never the uid, the question, the habits or the answer.
// Its own timeout, above askJournal's 40 s request timeout.
exports.askJournal = onCall({ ...CALLABLE, timeoutSeconds: 60 }, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to ask your journal.');
  requireVerified('askJournal', request.auth);
  const input = validInput(request.data);
  if (input == null) throw new HttpsError('invalid-argument', 'The question is not in the expected form.');
  const client = configuredClient('askJournal');
  takeCap('askJournal', askCap, request.auth.uid);
  const { answer, reason } = await askJournal(client, input);
  logger.info('askJournal', { reason });
  return { answer, reason };
});

// A review of a chosen period of the journal, as the device built and showed
// it. Logs the reason code and how many passages were withheld, each reason
// only up to any colon: never the uid, the journal or the letter.
exports.writeLetter = onCall(LETTER_CALLABLE, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to ask for a letter.');
  requireVerified('writeLetter', request.auth);
  const input = letter.validInput(request.data);
  if (input == null) throw new HttpsError('invalid-argument', 'The journal is not in the expected form.');
  const client = configuredClient('writeLetter', LETTER_SDK_TIMEOUT_MS);
  takeCap('writeLetter', letterCap, request.auth.uid);
  const { letter: written, reason, withheld } = await letter.writeLetter(client, input);
  logger.info('writeLetter', { reason, withheld: withheld.map((w) => w.reason.split(':')[0]) });
  return { letter: written, reason };
});

// One step of an investigation: more queries for the device to run, or the
// finding. Logs the reason code, any check's reason up to a colon, and the
// step number and how many queries came: never the uid, the question, the
// SQL, the results or the finding.
exports.investigate = onCall(STEP_CALLABLE, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to investigate.');
  requireVerified('investigate', request.auth);
  const input = analyst.validInput(request.data);
  if (input == null) throw new HttpsError('invalid-argument', 'The investigation is not in the expected form.');
  const client = configuredClient('investigate', STEP_SDK_TIMEOUT_MS);
  takeCap('investigate', investigationStepCap, request.auth.uid);
  if (input.rounds.length === 0) takeCap('investigate', investigationCap, request.auth.uid);
  const { step, reason, why } = await analyst.investigate(client, input);
  const fields = { reason, step: input.rounds.length + 1 };
  if (step != null) fields.queries = step.queries.length;
  if (typeof why === 'string') fields.why = why.split(':')[0];
  logger.info('investigate', fields);
  return { step, reason };
});

// Proposed journal entries from what the person said, for them to review on
// the device; nothing is written here. Logs the mode, reason code and counts
// only: never the uid, the text, the habits or the entries.
exports.readEntries = onCall({ ...CALLABLE, timeoutSeconds: 50 }, async (request) => {
  if (!request.auth) throw new HttpsError('unauthenticated', 'Sign in to log by saying it.');
  requireVerified('readEntries', request.auth);
  const input = entryReader.validInput(request.data);
  if (input == null) throw new HttpsError('invalid-argument', 'The request is not in the expected form.');
  const client = configuredClient('readEntries', ENTRY_SDK_TIMEOUT_MS[input.mode]);
  takeCap('readEntries', entryCaps[input.mode], request.auth.uid);
  const { entries, dropped, reason } = await entryReader.readEntries(client, input);
  logger.info('readEntries', { mode: input.mode, reason, entries: entries.length, dropped });
  return { entries, dropped, reason };
});

// The Swift app's coach: one streaming turn, routed then answered, gated by
// consent and the daily allowance (coach_turn/). The frozen app never calls it.
// Logs only codes, counts and booleans (coach_turn/log.js).
// Firebase's iOS library takes the callable's heartbeat, a line without data, for a corrupt answer and drops the turn,
// so both streams keep themselves alive (coach_turn/turn.js, QUIET_MS).
const STREAMED = { ...CALLABLE, heartbeatSeconds: null };
const COACH_TURN_SDK_TIMEOUT_MS = 240000;
exports.coachTurn = onCall({ ...STREAMED, timeoutSeconds: 270, memory: '512MiB' }, async (request, response) => {
  const client = anthropicClient(COACH_TURN_SDK_TIMEOUT_MS);
  return coachTurn.coachTurn(request, response, {
    db: getFirestore(),
    client: client && UAT_KEY ? uat.metered(client, 'coachTurn', uatMeter) : client,
    requireAppCheck: process.env.FUNCTIONS_EMULATOR !== 'true',
    unauthenticated: () => new HttpsError('unauthenticated', 'Sign in to talk to your coach.'),
    log: (fields) => logger.info('coachTurn', fields),
  });
});

// The Swift app's long abilities, the deeper look, the letter and the week's read: coachTurn's gates, allowance and
// log (coach_turn/long.js). The turn ends itself at 330 s, inside the SDK's 340 s and the callable's 360 s.
const COACH_LONG_SDK_TIMEOUT_MS = 340000;
exports.coachLong = onCall({ ...STREAMED, timeoutSeconds: 360, memory: '1GiB' }, async (request, response) => {
  const client = anthropicClient(COACH_LONG_SDK_TIMEOUT_MS);
  return coachLong.coachLong(request, response, {
    db: getFirestore(),
    client: client && UAT_KEY ? uat.metered(client, 'coachLong', uatMeter) : client,
    requireAppCheck: process.env.FUNCTIONS_EMULATOR !== 'true',
    unauthenticated: () => new HttpsError('unauthenticated', 'Sign in to talk to your coach.'),
    log: (fields) => logger.info('coachLong', fields),
  });
});

// Part of the Swift app's account erase, run after it deletes keys/{uid}
// (coach_turn/erase.js). Logs only the outcome code.
exports.eraseAllowance = onCall(CALLABLE, async (request) => {
  const outcome = await eraseAllowance(request.auth?.uid, getFirestore());
  logger.info('eraseAllowance', { outcome: outcome ?? 'ok' });
  if (outcome === 'unauthenticated') throw new HttpsError('unauthenticated', 'Sign in first.');
  if (outcome === 'keyPresent') throw new HttpsError('failed-precondition', 'Delete the journal key first.');
  return { ok: true };
});
