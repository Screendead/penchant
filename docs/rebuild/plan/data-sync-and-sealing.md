# The store: data, sync, sealing, backup and cutover

Seam 2 of the spine (`README.md` section 4): one Swift data layer over the Firestore database that exists, written
fresh against `../keep-data-contract.md` ("the contract"). A design, not a port. "Inferred" marks what was not read
from code or current documentation. Rows are cited by area and number from `../feature-map/`; rules are the twelve
in `../feature-map/debt-lessons.md`. Checked against current documentation on 2026-12-17: Firestore's offline cache
and its settings on Apple platforms, transactions and batches offline (Firebase, "Access data offline",
"Transactions and batched writes"); CryptoKit `AES.GCM.SealedBox.combined`; keychain access groups (Apple, "Sharing
access to keychain items among a collection of apps"). The store calls no model.

## 1. What the person sees

- **Their journal, at once and offline.** Signing in shows the same habits, entries, food, training and moods the
  Flutter app shows. Anything logged appears immediately and survives a force quit in a tunnel.
- **Sync is silent when it works.** The strip under Needs shows a line only while something waits or failed. A
  change the server refused becomes a Need, "2 changes were refused: fix or dismiss", each row naming the change in
  words (account 13, trends 3).
- **A new phone.** One page, "Moving to a new phone": sign in; the key arrives by iCloud Keychain while the page
  waits; if it does not, type the recovery key; a backup file is the last resort (account 8; Chris and Nadia).
- **The recovery key** is a Need until saved. Saving ends with a type-back check and an unmissable success state;
  Settings then reads "Recovery key: saved"; a first backup asks for it first (account 9).
- **Backup, restore, export, delete account** are section 10. The coach explains and links to each. It performs none
  except export, which it can offer as a confirm card whose Start is the person's own tap (`export.start`, tap-only,
  `coach-kit-and-actions.md` 3.6); making a backup, restore and delete account are UI-only (its section 4).
- **Mixed apps.** With the Swift app on the phone and the Flutter app on the Mac, or one of each in a household, both
  show the same data. What only the Swift app has (a date marker, a saved clean day) is absent in the Flutter app;
  nothing of the person's is dropped.

## 2. The shape of the store

One Swift package, `Store`, with no SwiftUI in it. Everything else reaches Firestore, the keychain and sealed files
only through it (rule 1). Actions (seam 1) are its only writers (rule 3).

```swift
actor Store {                                        // one per signed-in uid
  func watch<Q: StoreQuery>(_ q: Q) -> AsyncStream<Snapshot<Q.Row>>   // listener, opened and memoised
  func read<Q: StoreQuery>(_ q: Q, from: ReadSource) async throws -> [Q.Row]
  func apply(_ change: Change) async throws -> Receipt   // returns once the change is durable on disk
  var sync: AsyncStream<SyncState> { get }                // idle, waiting(n), refused([Refusal]), offline
  var key: AsyncStream<KeyState> { get }                  // ready, needsRecovery(otherKeyHere), unknown
}
struct Row<C: Content> { let id: DocID; let plain: C.Plain; let content: Opened<C>; let pending: Bool }
enum Opened<C> { case open(C), legacyPlain(C), locked(LockReason) }   // locked is never data, never written back
protocol Content { var rest: JSONObject { get } }   // keys and enum values this build does not know, kept on reseal
```

- **One collection table** is the single source for every list that must agree: the rules' create and update field
  sets, envelope kind (field or file), size cap, the context string, born-sealed or legacy, owned or household,
  in backup, in export, swept on erase, restore's id rule and renames, and what a delete takes with it. The Swift
  lists, the rules tests' expectations and a check against `OWNED_COLLECTIONS` in `functions/cleanup.js` are all
  generated from it (rule 1). This removes the two drifts the contract found: `dependents` missing from the
  born-sealed list, and six profile keys missing from the content list (contract section 2.7, 2.12).
- **Typed models, hand-mapped.** No automatic `Codable` mapping of documents: a create must carry exactly the rules'
  field set, with `sealed` as bytes, `quantity` and `rev` as integers and timestamps as timestamps (contract section
  10). Each model has one encoder to the stored shape and one tolerant decoder that never throws: a bad field reads
  as absent, a legacy shape (plaintext habit, no `archived`, a zero or non-integer quantity, a unit outside the
  enum) reads as the contract says.
- **Unknown keys survive** (rule 9; contract open question 2). Every sealed model carries `rest`. A reseal writes
  the known keys plus `rest`, and an enum value this build cannot name is kept as its raw string. A test per
  collection round-trips a document with an unknown key and an unknown enum value.
- **JSON inside envelopes** goes through one small reader and writer owned by the store that keeps whole numbers and
  fractional numbers distinct, because the Flutter app reads `3.0` as "not an integer" and treats the value as
  absent (contract section 3.3). Foundation's JSON types do not promise that distinction (inferred), so they are not
  used here. String bounds count UTF-16 units (`String.utf16.count`), as the rules and Dart do.
- **Days** use a Gregorian calendar in the device's time zone and a fixed-format `yyyy-MM-dd`, never the user's
  calendar setting: a phone set to the Buddhist or Japanese calendar would otherwise write a different year than
  Dart does (inferred; a vector covers it). Day arithmetic moves by calendar day.
- **Links are ids, deletes are declared** (rule 2). The table says what each delete removes or keeps: an entry takes
  its tap meal (same id); a habit takes its entries and urges and is removed from moods' `habit:` tags, saved foods
  and markers that name it; a meal plan takes its ticks. A test per row deletes the parent and checks the declared
  result. Nothing links by name.

### Firebase

The Firebase Apple SDK through Swift Package Manager (`firebase-ios-sdk` at the frozen app's pin or later, never
lower: an in-place upgrade inherits a disk cache an older SDK may not read; inferred). Auth, Firestore, Functions,
App Check, Crashlytics. One setup function configures all of it; the emulator build points at `demo-tracker`, turns
persistence off and stops at launch on any project not starting `demo-`, as `lib/firebase_init.dart` does. Crash
reports carry a type, a stack and a store code, never an exception message, which can quote opened text (account 19).

## 3. Reads: listeners, bounds and the offline cache

- **Cache.** Firestore's disk cache is on by default on Apple platforms; the store sets it explicitly with
  `PersistentCacheSettings` at 100 MB, today's value. The cache holds documents as stored, so content at rest on the
  phone is still sealed; opened content lives in memory only.
- **Listeners** use `includeMetadataChanges` so `pending` clears when the server acknowledges. Each listener keeps
  an envelope memo: a document whose bytes did not change is not opened again (today's `EnvelopeMemo`).
- **Bounds.** Every query is one of the shapes below. All are served by the ten composite indexes in
  `firestore.indexes.json` or by automatic single-field indexes. A test maps each `StoreQuery` type to its index
  entry; the emulators never enforce indexes, so this test is the only guard.

| Read | Bound | Index |
| --- | --- | --- |
| Habits | `ownerID`, by `createdAt` | vices composite |
| A day, a week, a chart range of entries, urges, moods, meals, sessions, coach messages, meal plans | `ownerID` and a `createdAt` window | each collection's composite |
| One habit's history | `viceID`, `ownerID`, `createdAt` window | activities composite |
| The whole journal for the models, once per open | full read on first use and every 7 days; otherwise the `updatedAt` delta laid over the cache, with a `count()` check, as `readJournal` does today | activities `updatedAt` composite |
| Sets listened whole, as today: day notes, check-ins, weigh-ins, kitchen, children, food spend, the profile, the new collections of section 8 | `ownerID` only. After the first sync a listener transfers only changes. Check-ins grow fastest (a few thousand small documents a year at the old hourly setting; at most three a day in the rebuild), day states by at most one a day | single-field |
| One document that may be missing | `ownerID` query bounded to the id, never a `get` (a missing `get` is denied); `keys/{uid}`, `coachState/{uid}` and the new `accountState/{uid}`, `shoppingLists/{uid}` and `allowances/{uid}` by id, whose rules allow the owner's `get` either way | single-field |
| Household shelves | `households where members array-contains uid`, then each shelf | single-field |

- **Range completeness.** Every range read reports `complete`, `loading` or `partial(syncedThrough:)`. The store
  persists a "synced through" mark per query shape (the earliest `createdAt` the cache holds whole for it), so a
  chart over a range the cache only half holds says "Still loading older entries" instead of drawing a half-empty
  line (`history-and-settings.md` 2.2, the half-filled chart a tester met).
- **One habit's history, paged.** The `viceID`, `ownerID`, `createdAt` shape above, read newest first in pages of 200
  with a cursor, for each habit's page and its edit list.
- **Never gate on a one-shot read.** Screens render loading, offline and error from the watched stream. A locked
  document shows as locked and is never treated as empty (contract section 3.1).
- **Per-user isolation.** A `Store` exists per uid and is torn down on sign-out before the next is made, so one
  user's stream cannot feed another's screen.

## 4. Writes that survive a quit

Rule 7: every write is durable on disk before `apply` returns, and a test kills the process after each kind of write
and checks it lands.

Two facts shape this. Firestore queues plain writes and batches offline and sends them later; **transactions fail
offline** (Firebase documentation). And `coachState`, every household shelf and the key record can only be written
in a transaction, because the rules demand `rev + 1` or create-if-absent. Today those edits wait in memory, which is
the saved-food debt item.

- **The outbox.** A folder per uid under Application Support holding one small file per line, each its own file
  envelope under the journal key, bound to `device-file/v1/{uid length}:{uid}/outbox/{sequence}` (the existing
  device-file construction). A line is written to a temporary name, synced and renamed before `apply` returns, and
  deleted when done, so a kill leaves whole lines or none. Two kinds of line:
  - *Ledger lines* for plain creates, updates, deletes and batches: the document path, the action id and its words.
    The write itself goes to Firestore's own queue in the same call. That queue surviving a restart is what the
    frozen app relies on at launch (`docs/architecture/app-structure.md`, Offline) but the Firebase page does not
    state it, so it is **inferred** until the kill test passes on a device in the first milestone. If it fails,
    ledger lines carry the sealed payload and the outbox replays them.
  - *Intents* for anything needing a transaction or several steps: the action id, its input, the `rev` it was based
    on and any ids minted. The drain runs when the phone is online and the key is ready, one document at a time, in
    order. On a `rev` conflict it re-reads and re-applies the action if the action declared itself rebasable (tick a
    line, add a kitchen item, save a food); otherwise the intent becomes a refusal.
- **Ids are minted once**, at the tap, and held across retries, so a replay can never make a second entry.
- **Order.** A habit is written before any entry or urge that names it and never in the same batch (the rules'
  `get()` cannot see a batch's other writes); batches stay under 20 rule access calls (contract section 1).
- **Refusals.** At launch and on reconnect the store waits for the queue, then checks each ledger line's document
  with the id-bounded owner query. A write the server refused becomes a `Refusal` with its own code and words (rule
  6: no generic fallback) and surfaces as the Need above. Dismissing or fixing clears the line.
- **No key, no content write.** While the key state is not `ready`, the gate holds every route, as today, so no
  screen can produce content with nothing to seal it.
- **The key outside the app's foreground.** The keychain item is first-unlock (`lib/crypto/key_store.dart`), so a
  background handler can read it only after the phone has been unlocked once since starting; whether an App Intent or
  widget process can read it then is M0's device probe. The rule until that probe says yes, and for any action
  before first unlock: only actions on an explicit allow-list (`entry.log` with a habit id and amount, Undo of a queued log,
  `session.pause`, `.resume`, `.next`, `.setDone`), whose input is ids, an amount (plaintext in the store anyway) and
  a time, may wait in the plaintext App Group handoff file. `CoachIntent`'s words never wait there: with the key
  unreadable it continues in the foreground. The
  file's type has those fields and no free input, so nothing else can be written to it. Check-in answers, mood, urge
  strength and any text are never in it: their intents are foreground (they open the app), as the frozen app's
  notification actions are. The outbox itself is file protection `completeUntilFirstUserAuthentication`, matching the
  key, and a handoff line is moved into it only once the key is ready.
  **Decided (Jack, 2026-12-18):** a check-in may be answered from the Lock Screen or the Watch without opening the
  app. Check-in answers join the background path once the M0 probe passes, sealed at once with the key, never via
  the handoff file.
- **Sign-out** confirms first, waits up to 5 seconds for the queue, warns by count if changes would be lost, then
  ends Firestore, clears its cache and deletes the outbox and every sealed device file (account 5).

## 5. Sealing and keys

### The envelope in CryptoKit

`0x01 | nonce(12) | ciphertext | tag(16)`, AES-GCM, exactly as the contract's section 3. CryptoKit documents
`AES.GCM.SealedBox.combined` as nonce, ciphertext, then tag, available when the nonce is the default 12 bytes, so
the envelope is the version byte followed by `combined`, and opening builds a sealed box from bytes 1 onward. Each
seal draws a fresh random nonce. 256-bit `SymmetricKey`s for the journal and household keys, 128-bit for the
recovery key and invite codes; SHA-256 for key ids and the recovery checksum. No other primitive is needed.

```swift
struct Sealer {                       // one per key
  func sealFields(_ json: JSONObject, context: String) throws -> Data   // 2-byte length, buckets 64/256/1024/4096
  func sealFile(_ bytes: Data, context: String) throws -> Data          // 4-byte length, power of two from 4096
  func open(_ envelope: Data, context: String) throws(SealFailure) -> Data   // malformed, unknownVersion, notAuthentic
}
```

The three failures all read as locked. A field envelope's JSON must be an object. Contexts come only from the
collection table, never built at a call site.

### Keys, the keychain item and the recovery key

- **Same item, same bytes.** Generic password, service `flutter_secure_storage_service`, account
  `penchant.journal-key.{uid}`, value `{"v":1,"key":…,"recovery":…}`. Read: the synchronizable item first, then the
  this-device one. Write: synchronizable with "after first unlock"; if the keychain refuses, this-device-only.
  Saving a different key over an existing one is refused. The Swift app never changes this layout while the Flutter
  app lives, since both read the same item through iCloud Keychain.
- **What M0 found (2026-12-18, Simulator).** The Swift app, with the same bundle id and entitlements (app group
  `group.com.screendead.penchant`, no `keychain-access-groups`), installed over the Flutter app read the item with
  nothing typed. As `flutter_secure_storage_darwin` 0.3.2 writes it: generic password, access group
  `<team>.com.screendead.penchant` (the app identifier), synchronizable, accessible after first unlock; where sync is
  refused, a this-device-only fallback item. The reader queries with `kSecAttrSynchronizableAny`, so one query finds
  either item. A widget or other extension cannot read it, since it is not in the extension's group. If an extension
  needs the key, the app copies it into a shared access group on first launch. The Simulator does not enforce access
  groups or iCloud Keychain as a device does, so the switch still gets one device check. Reading in the background
  after first unlock is allowed by the item's class; the device probe is still to run.
- **Resolution order** is the contract's section 3.5 unchanged: keychain first; then `keys/{uid}` from the server,
  never the cache; a matching id is ready; a different one, or none here, is `needsRecovery` with rechecks every 5
  seconds and on resume; no record means make keys, **save to the keychain before the server**, then create the
  record in a transaction so two racing devices keep one key. No answer and no local key is `unknown`: nothing can
  be created.
- **Recovery key text** is the 32-character Crockford form with its 4-byte checksum, parsed with the same
  forgiveness (case, spaces, hyphens, I and L as 1, O as 0, one mistyped character located). Copying uses a
  local-only pasteboard item that expires after 2 minutes, as today.
- **Start a new journal** stays as it is, reached only from the unlock page (account 10).
- **A second, empty account** (rule 12). Before the store publishes a key for a uid that has no `keys` record, it
  looks for journal-key items of other uids in the keychain. If one exists, the sign-in page says "This sign-in opens
  a new, empty journal. Your journal on this phone belongs to another sign-in." and offers to go back, before
  anything is created (account 1).
- **No recovery key is ever revoked** (Jack, 2026-12-18: "I am EXTREMELY WARY about the idea of locking out old
  recovery keys!"). This departs from rule 12's revocation idea, here and after retirement. "New recovery key" does
  exactly what it does today: it re-wraps the same journal key under the new recovery key and replaces the server's
  key record, so the old recovery key no longer opens the account from the server, but still opens any backup file
  saved with it, and nothing on the server is resealed. The app says so plainly.

## 6. Known-answer vectors

Contract open question 1: yes, and before any store code. No Dart is copied; the Dart code is run.

**How they are made.** One Dart test file in the Flutter tree on `master` (a test, so the frozen app's shipped code does not
change) calls the real `Sealer`, `JournalKey`, `RecoveryKey`, `keyIDOf`, the household key functions, `BackupFile`
and restore's id function with keys from seeded generators, and writes JSON files to a directory named by a
`--dart-define`, as the render test does. The files are committed under `fixtures/` on `master`, and the `rebuild` branch gets them by merging `master`. The Dart sealer
draws its nonce from a secure generator that cannot be seeded, so each vector records the envelope it produced; the
nonce is bytes 1 to 12.

**How Swift proves equality.** For each vector the Swift test (a) opens the envelope and compares the plaintext
bytes, and (b) seals the same plaintext with the recorded nonce and compares every byte. (b) pins layout, padding
and associated data exactly. In the other direction the Swift tests write envelopes that a small PR commits to `master`'s `fixtures/swift/`,
and a Dart test in `checks.yml` opens them with the Flutter code. A second Dart test opens the committed vectors, so
a drift in either tree fails CI.

**The list.**

| # | Vector set | Cases |
| --- | --- | --- |
| 1 | Field envelope | JSON of 2, 62, 63, 254, 255, 1022, 1023 and 4094 bytes (each bucket's last fit and first overflow); stored sizes 93, 285, 1053, 4125; text with surrogate pairs; 4095 bytes refused |
| 2 | File envelope | payloads of 0, 1, 4092, 4093, 8188, 8189 and 65,532 bytes |
| 3 | Refusals | 28 bytes (malformed); version byte 2 (unknown version, before decrypting); one flipped byte in nonce, ciphertext and tag; right bytes with a wrong context; wrong key; a non-object plaintext; a length prefix past the bucket |
| 4 | Contexts | one envelope for each of the ten rows of the contract's associated-data table, household and device-file rows included |
| 5 | Key ids | the journal key id, household key id, invite id, moved-household id and the two copy ids, each from fixed bytes |
| 6 | Wraps | journal key under recovery key (61 bytes); household key under journal key; invite's sealed key; a wrong uid fails; a 31-byte plaintext is refused |
| 7 | Recovery key text | ten keys to text; parsing lower case, no hyphens, spaces, I, L and O; a bad checksum; one wrong character located and corrected; two wrong refused; the household QR prefix |
| 8 | Restore ids | the digest id for each owned collection and each `households/{shelf}`; a tap's meal taking its entry's id; day note, profile and coach state ids |
| 9 | Backup files | a whole format 2 file with a household; a format 1 file; each with its recovery key and the opened tree; then truncated, one byte longer, bad checksum, wrong key, version 3, and a header over 4096 bytes |
| 10 | Stored documents | one document per collection and household shelf as stored, with the parsed model as normalised JSON; legacy forms (plaintext habit and entry, missing `archived`, quantity `0`, `2.0` and `"3"`, an unknown unit); numbers `3`, `3.0`, `1e2` inside an envelope |
| 11 | Days and measures | day keys across both daylight-saving changes and a year end; `2026-02-30` rejected; `measureOf` for whole, fine and edited amounts; UTF-16 lengths at each bound |
| 12 | Device files read once at cutover | a sealed `call-it` and `letters` file (section 9; `lib/letter/letter_store.dart`); `chapter-names` and `experiment` only if those features return |

If the Dart writer cannot be asked for format 1, the generator composes that file from the same public pieces and
the vector says so. Units, statistics and the coach fixtures have their own vectors in their owners' sections; this
generator is where they are added.

## 7. Schema gates and mixed clients

Rule 9. The hard fact: **the frozen app cannot learn a new gate**, and its rewrites drop keys it does not know in
`vices`, `activities` and `trainingProfiles`, rewrite unknown units and categories, and cannot read a meal plan with
an unknown key (contract section 4.4; the mixed-builds debt item). So for as long as it runs, the gate is one-sided
and is kept by the Swift app.

- **Contract level.** An integer. Level 1 is the contract as the frozen app reads and rewrites it. A Swift build
  compiles in the level it writes at and the highest it understands.
- **Level 1 rules, enforced by the collection table and a test:**
  - no new key and no new enum value inside any envelope the frozen app rewrites or parses strictly: habits,
    entries, day notes, profiles, sessions, meals, meal plans and ticks, kitchen items, children, food spend,
    weigh-ins, every household shelf and setting;
  - `coachState` stays at `v` 6 and every file JSON at `v` 1;
  - new keys are allowed only where the frozen app keeps or never rewrites them: `moods` (unknown keys are carried in
    `rest`). Not `coachMessages`: the frozen app sends every text turn there to Claude (`lib/train/coach/talk.dart`),
    so the Swift conversation lives in `coachThread` (spine 3a, decision 5);
  - **everything else new goes in a new collection** (section 8), which the frozen app never reads.
- **One account, two apps** (Jack's phone and Mac). The level sits in plaintext on the new `accountState/{uid}`
  document; the rules let it only rise. A Swift build that meets a level above what it understands opens the journal
  read-only and shows the Need "Update Penchant". That is the forward gate between future Swift versions.
- **Households with one old and one new client.** No rules change is needed to know who is on what: the Swift app
  adds a `level` key inside its own household summary envelope. The frozen app writes only its own summary and reads
  named keys from the other's, ignoring the rest (`lib/household/household_summary.dart`, `fromJson`). A
  summary with no `level`, or no summary, means the other member is on the frozen app, and the Swift app writes
  every shared shelf at level 1. The Swift app follows the household protocol byte for byte (contract section 9):
  wraps, invites, joins, the move after a leave, `rev + 1` in transactions, ticks as last write wins. What the frozen
  app already loses between two of its own builds (ticks rewritten over pending kitchen changes) is not made worse.
- **Leaving needs no key** (rule 12). The rules' leave checks only membership, so a member locked out of the
  household key can leave from the Household page: the app removes them, deletes their wrap and summary, and says
  that their own copy of the kitchen could not be made.
- **Raising the level** happens once, on retirement day (section 9).

**No last release of the frozen app** (Jack, 2026-12-18: the freeze holds). Nothing can stop an old install writing
level 1 shapes, on the Mac or on a phone not yet switched, until it is replaced; the Swift app tolerates them (unknown
keys kept, the two-client test). Its "Delete account" leaves the Swift app's new sealed records behind, and the
orphan job stays dry, so deleting an account is done from the Swift app.

## 8. New fields and collections: the checklist

Every addition the feature map proposes, plus those this section found. Each new collection is owned and sealed
with one shape: create exactly `sealed`, `ownerID`, `createdAt` and any plaintext field its row names; update
`sealed` only; owner-only read and delete; a rules block and rules tests in the PR that adds it, citing the
Firebase rules documentation. Each is read by `ownerID` alone, except `coachThread`, read in a `createdAt` window like `coachMessages` today, which
needs one `ownerID, createdAt` composite index added through CI with its rules; otherwise the first build adds **no
composite index**; if
check-ins or day states ever need a time window, an `ownerID, createdAt` index is added through CI. Each ships only
with its reader (rule 5). One named exception to that shape: `allowances/{uid}` is plaintext, written only by the
server and read by id, because the server must count before it can open anything.

| Addition | Source | Stored as | Rules field set | Owned lists | Backup | Export | Erase | The frozen app |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Date markers ("mark a date"; chapter names, trends 23, are cut: `cut-list.md`) | trends 22 | `dateMarkers/{autoId}`, field envelope: `v`, `day`, `name`, optional `habit` | new block | added (see below) | under `more` (section 10) | a markers CSV | swept | never sees them; its backup, delete and export miss them |
| A saved clean day, and "nothing to add" for yesterday | question 17 (Jack: "Save it"); needs group A | `dayStates/{uid}_{day}`, field envelope: `v`, `clean` (habit ids or all), `via` | new block: the common set plus plaintext `day`; id must equal `{uid}_{day}`, as day notes | added (see below) | under `more` | a clean-days CSV | swept | same. A key in the day-note envelope was ruled out: the frozen app requires note text and drops unknown keys on reseal (`lib/data/day_note.dart`) |
| Call it guesses in backup | insights 16; question 12 (Jack: keep, with fixes) | `calls/{uid}_{week's Monday}`, field envelope | new block: the common set; id must start with the uid | added (see below) | under `more` | in the JSON | swept | keeps its own device-only file; the two do not meet |
| The contract level, the one consent and its unticked areas, and profile answers that are not training's, food settings among them (buying level, weekly budget, supermarket; no `foodSettings` collection) | spine decision 2 and 3a decisions 6 and 8; merge "one profile, no Train gate" (rule 4) | `accountState/{uid}`: plaintext `level` (integer, may only rise), plaintext `consentVersion` and `consentAreas` (switches, not journal content, read by the server, which refuses a request needing an unticked area), file envelope for the rest | new block: the common set plus `level`, `consentVersion`, `consentAreas`; id must equal the uid; only the owner writes; update may change `sealed` and the consent fields and raise `level` | added (see below) | under `more`, **without** the consent: a restored account consents again | profile answers in the JSON | swept | ignores it; its coach switches stay in `coachState` |
| New ways of logging (`loggedVia`) | logging pipeline | no new value at level 1: the frozen app drops an unknown value on reseal. The eight existing names are used | none | none | none | none | none | unaffected |
| The one check-in's prompt kinds | merge "one check-in"; mood 10 | new `via` and `promptKind` values inside `moods`, which keeps unknown values. A withdrawn prompt writes nothing to the server; the phone's sealed prompt file keeps each prompt's drawn moment, odds and state (spine 3a, decision 3) | none | none | carried | moods CSV | swept | keeps them on reseal |
| The whole-app conversation: text, cards, undo tokens, "what I read" and which tier answered | decisions 3 and 4; 3a decision 5 | `coachThread/{autoId}`, file envelope up to 16 KiB (budget worked in `coach-kit-and-actions.md` 5.1). Not `coachMessages`: the frozen app sends every text turn there to Claude. Only the weekly verdict's paragraph is still written to `coachMessages`, as today | new block, the common set; no change to the `coachMessages` block | added (see below) | under `more` | in the JSON | swept | never reads it; its inbox shows only its own turns |
| The coach's daily allowance | `coach-brain.md`; 3a decision 8 | `allowances/{uid}`: plaintext `{day, used}`, written only by the server in a transaction | new block: owner `get` only; every client write refused, delete included (a client delete would reset its own allowance) | added to the server's constant only (see below) | not carried (it resets daily; inferred harmless) | none | a new `eraseAllowance` callable, run by the Swift erase after `keys/{uid}` and before the account is deleted, removes it with the Admin SDK; the server's sweep also id-scans `allowances` beside `summaries` (`functions/index.js` `cleanupIO` today scans `summaries` and `keys` by id), which only counts, since the orphan job stays dry (Jack, 2026-12-17) | never touches the path |
| Shopping lines added by hand, one person | food 11; 3a decision 8 | `shoppingLists/{uid}`, file envelope | new block: the common set; id must equal the uid | added (see below) | under `more` | in the JSON | swept | never reads it (inferred from `food-and-household.md`) |
| Shopping lines added by hand, a household | food 11; 3a decision 8 | household shelf `settings/shopping`, sealed under the household key like the other shelves | a fourth allowed `settings` id in the household block, same member checks as `settings/food` | household shelves | carried as household shelves | member's copy in the JSON | removed with the household | never reads it; the frozen app keeps the three ids it knows (inferred from `food-and-household.md`) |
| The household dinner time | `food-and-household.md` section 6, dinner scheduling | household shelf `settings/dinner`, sealed under the household key; a person alone keeps it in `accountState`'s profile | a fifth allowed `settings` id in the household block, same member checks as `settings/food` | household shelves | carried as household shelves | member's copy in the JSON | removed with the household | never reads it (inferred: it reads only the ids it knows) |
| Each member's shared evening busy spans (start and end only, 14:00 to midnight, the next 14 days), behind the household calendar switch | `food-and-household.md` section 6, dinner scheduling | household `eveningSpans/{uid}`, one document per member, sealed under the household key, rewritten whole | new household block: members read; only the member whose uid is the id writes or deletes | household shelves | not carried (rebuilt from the calendar) | none | removed on leave and with the household; deleted when the switch goes off | never reads it |
| The household calendar switch | `food-and-household.md` section 10 | a key in the member's own summary envelope, beside the level | none | none | carried as stored | member's own summary | removed on leave | ignores it |
| The level in a household summary | section 7 | a key inside the member's own summary envelope | none | none | carried as stored | member's own summary | removed on leave | ignores it |

Consequences that hold for every new collection, stated once:

- **Owned lists.** `test/restore_test.dart` requires the frozen app's `Account.ownedCollections` to equal
  `OWNED_COLLECTIONS` in `functions/cleanup.js`, so that constant is left alone. The new collections go in a second
  server constant beside it and the sweep takes the union; the Swift table is checked against the union. The rule in
  `CLAUDE.md` becomes "the server's sweep is a superset of every client's list".
- **The frozen app's delete account does not sweep them.** The Swift app's does. The server's daily orphan job stays
  dry (Jack, 2026-12-17: "Keep it dry"; `DELETE_ORPHANED_DATA` stays false; the job only counts), so an
  account deleted from the old app leaves these sealed documents behind, unreadable without a key that was deleted
  with it. The job's union of owned lists exists so its counts cover them; it removes nothing. The way to delete an
  account fully is the Swift app's Delete account, and the account page says nothing more than that.
- **The frozen app's "Start a new journal"** leaves them sealed under the abandoned key. The Swift app counts them as
  locked and offers to remove what can never open.
- **Profile answers during coexistence.** Fields the frozen app reads from `trainingProfiles` (food answers, buying
  level, household name) stay there for any account that has that document, and the Swift store exposes them through
  one `Profile` type whatever their home, so no feature outside training reads the training profile (rule 4) and no
  fact has two homes (rule 1). A person with no training profile has them in `accountState`. Food settings (buying
  level, weekly budget, supermarket) are among these answers; there is no `foodSettings` collection (spine 3a,
  decision 8). In a household, the `settings/food` shelf stays their one source, as today. On retirement they fold
  into `accountState` for everyone.

Calendar is the only extra source read (Jack, 2026-12-17: "Calendar only, for now"). It is read on the phone each
time the engine runs and stores nothing. Reminders, Places and photo history are not read, so the store adds no visits
file and the lost-visit debt item vanishes; the frozen app's own visits file is never opened by the Swift app.

## 9. Coexistence and cutover

**During the build: one app per phone.** There is no second app id (Jack, 2026-12-18). The Swift app is the same
app, `com.screendead.penchant` on the same team, and installing it on a phone replaces the frozen app in place. So
until a phone switches, the Swift app runs only on the Simulator and on test installs, against the emulators or a
test account. The first M0 probe is the in-place upgrade rehearsal on a copy of the old build: the Swift app reads
the old app's keychain item for the journal key with nothing typed. The frozen iOS app declares no keychain groups
(`ios/Runner/Runner.entitlements`), so by Apple's rules its key item sits in its app-id group, which the Swift app
shares by having the same app id. Until a phone switches, the old app on it and on the Mac still talk to the same
account as any test install signed into it: the mixed-client case of section 7, safe at level 1.

**Cutover on a phone.** The Swift app ships under `com.screendead.penchant`, same team, with a higher build number,
and installs over the Flutter app as an update. It inherits, with nothing typed:

- the keychain item, in the same app-id group. If Keychain Sharing is ever added, that group is listed first so it
  stays the default (Apple's rule on the default group);
- the Firebase sign-in and Firestore's disk cache with any unsent writes, because the Flutter plugins sit on the
  same native SDK (inferred; a device rehearsal on a copy of the old build proves it before the real one);
- the App Group container, notification permission and Health permissions.

A one-time **handover** runs at first launch as an outbox intent, so a quit cannot leave it half done: wait for the
old cache's unsent writes; open the old sealed device files and move calls into `calls` and saved letters into the
Swift app's sealed `letters` file (vector set 12 is their format; chapter names and experiments are cut from the first
build, `cut-list.md`, so the handover leaves those files in place, unread; letters stay a device file, `insights-and-models.md` section 5 and
`coach-kit-and-actions.md` `letter.save`); carry reminder settings and
backup dates from the old preferences (their key names are read from the Dart code when this is built); cancel the
old app's pending notifications so Needs can reschedule. It is the only
code that reads a Dart-defined device format.

**The way back.** The handover copies and never deletes for its first 30 days: the old sealed device files and
preferences stay, and the keychain item is never changed. Going back is reinstalling the last Flutter build, which
finds its key, its files and the same server data; only what lives in the new collections is out of its sight.

**Who moves when.** Jack's phone first, in place, as soon as the Swift app covers what he uses, and never before
logging works (Jack, 2026-12-18; `build-order.md` section 8).
The second person's phone and Watch stay on the Flutter app until the Swift app covers what they use, then update in
place the same way. The Mac keeps the Flutter app until a Swift Mac build exists (decision 5), so **the frozen app
outlives the phone cutover**, and any account still opened on the Mac stays at level 1.

**Retirement day** is per account: the day no device opens the Flutter app on it. On that day the Swift app raises
`accountState.level` to 2 and runs the end-of-coexistence steps: seal what legacy plaintext remains, fold profile
answers into `accountState`, and from then on allow new keys in old envelopes, new `loggedVia` values and a
`coachState` above `v` 6. In a household both members must be there before shared shelves change shape.

**Decided (on the lean, Jack, 2026-12-18):** the Mac keeps the Flutter app until a Swift Mac build exists. The design
costs little at level 1 because new data lives in new collections; the wait delays only sealing the last legacy
plaintext and any change to the coach's stored plan format.

## 10. Backup, restore, export and erase

**Backup file.** The Swift app writes **format 2** and reads formats 1 and 2, byte for byte as
`docs/backup-format.md` and the contract's section 8 (where they differ, the code wins, and the vectors pin it).
Version 3 or higher is refused as "saved by a newer version".

- `collections` holds exactly the collections the frozen app knows, less coach photos. The frozen restore refuses a
  file with any collection name it does not know (`lib/backup/restore.dart`, `UnknownCollection`), but its decoder
  reads only the `collections` and `households` keys of the body (`lib/backup/backup_file.dart`). So the new
  collections travel under a third top-level key, `more`, in the same tagged form. A Swift backup therefore still
  restores in the Flutter app, without the new collections, and the backup page says so in one line. This is why
  the format stays 2.
- Made from the server's copy after the queue drains, sealed, then opened again with the device's recovery key
  before the save panel appears. One envelope in memory, as today; photos stay out.
- The page always says "Keep this file somewhere other than this phone". Detecting where a saved file landed is not
  reliable (inferred), so the warning is unconditional (account 11).

**Restore.** Order for the person: account empty check, pick the file, see when it was made, type the recovery key,
see what it holds, confirm, progress. Underneath it is the contract's restore unchanged: never adopt the backup's
key; reseal each document under this account's key at its new path; habits first; entries and urges 20 a batch; the
digest ids; the renames inside moods, meals and the coach state; household shelves landing in the account's own
collections; skip reasons counted and shown in words. It runs as an outbox intent and resumes after a quit. New
collections restore with the same id rule; `dayStates`, `calls` and `shoppingLists` take the new uid in their ids,
and habit ids inside the three journal collections (markers, day states, calls) are renamed.

**Export.** The same files. Each file and each photo is written to disk as it is produced and the share sheet is
handed file URLs, so nothing large is held in memory (rule 7; the export-photos debt item). It reads from the server
and fails offline rather than give a partial copy. It reports progress as events (collection, documents done,
photos done) that the export page shows as one bar.

**Column names.** The Swift export names its columns "habit" where the frozen app's say "vice" (Jack, 2026-12-17:
"Rename in the new app"), from one column table, with a note file and a JSON `note` key giving the old-to-new names
(`history-and-settings.md` section 6.3). Only the export changes: stored field names, Firestore shapes, backup files
and the frozen app's export keep "vice".

**Erase.** Delete account keeps today's order and proofs: confirm with export offered, prove identity, leave every
household (no key needed), delete every owned collection in pages, then `keys/{uid}`, then everything again until a
whole pass finds nothing (another phone may write to a collection already swept), then the account, then this phone:
cache, outbox, sealed files, settings, App Group, notifications, Screen Time's counting, loose files (exports, reports,
the older app's), the Watch's context and the keychain item. Before anything goes it revokes the Sign in with Apple
token (Apple requires it for an account made with Apple). Offline it stops before removing anything. A mark on the
phone names the step it is at, so a quit resumes rather than strands half an account; an account the server would not
delete is never reported as deleted: signing in again goes on with it. A phone still signed in to an account another one deleted asks
the server at each launch and return, clears itself and says so.

One thing outlives it: `summaries/{uid}` (each habit id's typical day, no names) is refused to clients and goes with the
monthly job on the 1st. Invites cannot be listed, so an unused one made on another phone, dead after 24 hours, stays too. A
household someone else is still in keeps the uid of whoever started it (`createdBy`). `tools/erase-proof.js` checks all of it on the emulators from outside the app.

**No guest accounts** (Jack, 2026-12-17). The Swift app builds no anonymous sign-in, no guest-expiry Need and no
guest sweep. An anonymous Firebase session inherited from the frozen app at cutover is never used as a journal on its
own: the first screen links Sign in with Apple or an email to it (same uid, nothing moves;
`history-and-settings.md` section 9.1), and only then does the store open. "Start fresh instead" signs out; the
guest's sealed documents stay on the server, which the dry orphan job counts and never deletes. The server's
existing refusals of anonymous callers stay unchanged, since the frozen app still makes guests.

## 11. What leaves the device through the store

- **To Firestore, readable by the server:** the owner id, document ids (a day note's and a day state's id name the
  day, so the server can tell a day has a state document, not what it says), timestamps, each entry's habit id,
  `quantity` and `amount`, a habit's `archived`, `rev` counters, the contract level, household membership and each
  envelope's size bucket; on `accountState`, the consent's version and ticked areas (switches, not content; spine 3a,
  decision 6); on `allowances/{uid}`, the day and the count used. No new plaintext field joins any existing
  collection.
- **To Firestore, sealed:** everything else, including the new collections' content.
- **Never in the clear:** the journal key, the recovery key, a household key or an invite code.
- **By the person's own tap:** a backup file (sealed) through the save panel; an export (plain) through the share
  sheet. The store sends nothing to Claude; what the coach sends is `coach-brain.md`'s.

## 12. Verdicts in scope

- **Honoured:** account 2, 5 (plus a confirm), 6, 8, 9, 10, 11, 12, 13, 15 and food 15 (one household, protocol
  unchanged), 19; trends 3 and 23; insights 16; mood 10 and 21. Logging 42 and account 20 wait for a Mac build
  (decision 5), where the outbox replaces the quit-time wait. Claude 14: the orphan job stays dry (Jack, 2026-12-17).
- **Overruled in part, account 7** ("the seal-in-place migration can be cut if no unsealed record remains").
  Production documents may not be read to check, so the step stays, silent, at first launch; only its Settings row
  goes.
- **Overruled, logging 49** (keep the sync pill and the refused-write banner as is), in favour of account 13 and
  trends 3: silent when synced, a strip line when waiting, a Need when refused. One list of things to do is the
  spine's shape.
- **Rules satisfied:** 1 (collection table, one store), 2 (ids, declared deletes), 3 (actions are the only writers),
  4 (profile outside training), 5 (no collection without its reader), 6 (a code and words per refusal), 7 (outbox,
  kill test, streamed export), 9 (unknown keys kept, contract level), 10 (device checks in sections 4 and 9), 12
  (second-account warning, leave without a key; revocation departed from for good, section 5).

## 13. Answers to the contract's open questions

1. **Vectors first?** Yes: section 6, before any store code, kept in CI in both directions.
2. **Keep unknown keys on every reseal?** Yes, in every collection, enum values included (section 2).
3. **Same bundle id, team and keychain item?** Yes, in every build, so a phone finds its key with nothing typed.
   There is no second id (section 9; inferred until the in-place rehearsal, M0's first probe).
4. **Legacy plaintext.** Readable for as long as the frozen app runs. The Swift app runs the same paged seal-in-place
   step and seals any legacy document it edits, in that write. Content too long to seal stays plaintext until edited
   to fit. What remains is sealed on retirement day.
5. **Small disagreements.** Recorded as the contract, not fixed in the frozen app. The Swift lists come from one
   table; `docs/backup-format.md` is corrected to match the code in the vectors PR.
6. **The four unlisted production indexes.** No source names them, so what they serve is unknown. The Swift client
   makes only the queries of section 3, each tied by a test to a listed or single-field index, so it needs none of
   them. They stay; nothing here deploys with `--force`.

## Seams I assumed

- `coach-kit-and-actions.md`: every write arrives as an action declaring its undo, its refusal words and whether it
  can be re-applied after a `rev` conflict. Keys, sign-out, erase and restore are on the UI-only list.
- `today-and-needs.md`: the recovery-key, backup, refused-changes, "Update Penchant" and verify-email Needs read
  `KeyState`, `SyncState` and `accountState`. It reschedules after the handover.
- `coach-brain.md`: the consent is one synced record per account on `accountState`, its version and areas in
  plaintext so the server can refuse an unticked area, written only by the owner, never restored from a backup. Coach memory beyond training fits `coachState` `v` 6 or takes a new collection by section 8's pattern.
- `logging-and-inputs.md`: only the eight existing `loggedVia` names at level 1; day keys and `measureOf` come from
  the store.
- `watch-and-system.md`: owns the snapshot and the request shape; this section owns the App Group handoff file. A
  queued tap carries a minted id, a habit id and a
  time only, so it can wait for the key.
- `insights-and-models.md`: owns the content of `calls` and of the device-only experiment file; the on-device query
  database (its section 2a) is a sealed device file built from the store's rows.
- Sealed device files: the outbox, the check-in prompt file, `NeedState` (`today-and-needs.md` section 2), the
  experiment file, `letters`, the Insights report cache and the query database, `plan-undo` (today's plan Undo
  tokens for "Changed today", `training.md` section 4; dropped at midnight), and any
  later one added here. Sign-out and erase
  delete all of them; a test lists the folder.
- `food-and-household.md`: owns shelf content and the pairing pages; this section owns keys, wraps, invites, `rev`
  writes and the level in the summary.
- `build-order.md`: the vectors PR merges first, to `master`; the in-place upgrade rehearsal (the keychain read) and
  the kill test are M0 probes; section 8's rules reach production only through CI on merge.

## Questions for Jack

None open. Decided on 2026-12-18 (Jack): no last release of the frozen app; no second bundle id, the new app
replaces the old in place; the Mac keeps the Flutter app until a Swift Mac build exists; no recovery key is ever
revoked; check-ins may be answered from the Lock Screen and the Watch.
