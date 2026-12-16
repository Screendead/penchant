# A household: two accounts that share a kitchen

Status: **decided** (Jack, 2026-12-13): option A, pair in person, capped at two members. His defaults inside A: the
three sharing switches (diet and allergies, nutrition targets, cooking) start on and are shown during pairing so each
person can turn one off; whoever leaves keeps a copy of the kitchen and plan as it was. The single-account kitchen has
landed (`kitchenItems`, `mealPlans`, the coach tools `kitchen_set`, `kitchen_add`, `kitchen_use` and `set_meal_plan`
under capability `train7`, `lib/train/kitchen/`); a household document holds exactly the sealed body its single-account
twin holds, at a household path, under the household key. The options below are kept as the record of the decision.

## The ask

Two people in one household, each on their own iPhone, own Penchant account and own journal key, want their coaches
to plan for both: each person's chosen diet (preferences, avoids and allergies), the nutrition targets their coach
set, how well and how long they are willing to cook, and one kitchen inventory that both coaches keep current
(a photo of the fridge or cupboards adds items; a dish that uses an item up removes it, so nobody re-photographs the
kitchen every day). "Cook once, portion two ways." Each person's journal, habits, weight, body answers, health and
training stay private.

Possible: yes. It needs one new secret, the **household key**, shared by the members and never seen by the server,
and a handful of documents under `households/{hid}` sealed with it, exactly as the journal is sealed today.

## The decision in one screen

| | A. Pair in person (recommended) | B. Public keys | C. Unsealed shared data |
| --- | --- | --- | --- |
| How the second phone gets the key | Scans a QR on the first phone, or types its 32-character code (readable over a call or sent in a message) | The inviter's phone wraps the key to the invitee's published public key | No key: the server stores plaintext |
| Server or database reader sees | Who is in a household with whom, counts, sizes, times | The same, plus each member's public key | Every item, allergy, diet, target and cooking answer |
| Server could read the household | No | Yes, by swapping a public key, unless both people compare a safety code (which is A's ceremony again) | Yes |
| New crypto or dependency | None (AES-GCM `Sealer`, SHA-256, the recovery-key code format, all in `lib/crypto`) | X25519 and HKDF from `cryptography` (already a dependency); an export-compliance check | None |
| Members | 2 (a third needs B for re-keying) | Any number | Any number |
| Build | about 13 engineer-days | about 16 to 17 | about 10 |

Recommendation: **A, capped at two members**, built so B can be added later if a third member ever matters. A is the
only option where the server can never read the household without anyone comparing anything, it adds no new
algorithm or dependency to the crypto, and its recovery story is the journal's: whatever restores your journal key
restores your household.

## Keys (all options share the documents; they differ in how the key travels)

### The household key

`HouseholdKey`: 32 random bytes (AES-256-GCM through the same native `Sealer` as the journal). Its id, `keyID`, is
16 bytes of SHA-256 over `penchant:v1:household-key-id:` and the key, base64url, as `keyIDOf` does for the journal
key; it sits in plaintext on `households/{hid}` so a device can tell that the key it opened is the household's.

Household documents are sealed with it exactly as journal documents are with the journal key: `FieldSealer` /
`Sealer.sealFields` (or `sealFile` for the meal plan) with the document path as associated data, so an envelope moved
to another document, or another household, fails to open.

Each member keeps the household key **wrapped under their own journal key** at `households/{hid}/keys/{uid}`:
`Sealer(journal key).seal(householdKey, aad: "penchant:v1:household-key-wrap:{hid}:{uid}")`, 61 bytes. Every device
that has the member's journal key (iCloud Keychain, or the recovery key typed on a new phone) opens it. Nothing new
to back up, sync or recover.

### Option A: pair in person with a one-time code

1. Phone 1 (already in the household, or creating it) makes a **one-time code**: 16 random bytes, written in the
   recovery key's format (32 Crockford base32 characters in 8 groups, a 4-byte checksum that locates one mistyped
   character; `RecoveryKey.format`/`parse`).
2. From the code it derives the invite's id: 16 bytes of SHA-256 over `penchant:v1:household-invite-id:` and the
   code, base64url. It writes `householdInvites/{inviteId}` holding the household's id, the household key sealed
   under the code (`Sealer(aes128, code).seal(householdKey, aad: "penchant:v1:household-invite:{hid}:{inviteId}")`,
   61 bytes, as the journal key is wrapped under the recovery key), its creator and an expiry.
3. Phone 1 shows the code as a QR and as text. Phone 2 scans it (or types it), derives the same invite id, reads the
   invite, opens the household key with the code (the code and the household-bound associated data authenticate it),
   and in **one batch** adds itself to the household's members, writes its own wrap under its journal key, and
   deletes the invite. The rules refuse the join unless that invite exists, is unexpired, names this household, and
   is gone after the batch, so each code admits one person once. Only a member can read the household, so phone 2
   compares the key's `keyID` with the household's on its first read after joining, and leaves if they differ.

The code is the capability: an invite cannot be listed, only fetched by an id that only the code yields, and the
household key inside opens only with the code. 128 bits cannot be guessed, online or offline.

**Remote use.** The same code can be read aloud on a call or sent in an end-to-end encrypted message. A sent code
lives 24 hours less ten minutes (the rules cap it at 24 hours by the server's clock, and the expiry is the phone's, so
the margin covers a phone running fast), a shown one 15 minutes; once used, the invite is deleted and the code opens
nothing.

**Database reader sees**: `households/{hid}.members` (which accounts share a household: the one real new piece of
metadata), the household's creation time and `keyID` (a hash), how many kitchen items and plan weeks there are, their
envelope sizes (in buckets), how often each item changes (`rev`) and when (`updatedAt`), and live invites (a
household id and an envelope that only the code opens). No item, quantity, diet, allergy, target or cooking answer.

**The server learns** the same, plus which account wrote which document when (every request is authenticated). As
with every coach turn today, the request a member's phone sends to the coach function carries the household context
it is allowed (below) in plaintext for the length of the call; the function logs counts only, never content.

**Recovery.**
- A lost phone: nothing to do; the member's other devices or the recovery key bring back the journal key, and the
  wrap opens.
- "Start a new journal" (a new journal key) or a restore into a new account: the old wrap no longer opens. The other
  member shows a code again and this phone re-wraps the key (a member re-pairing is already in `members`, so only
  its wrap changes).
- Both members lose every key: the household's data is gone, as a journal would be. A backup still carries it
  (Backup, below).

**Leaving and removing.** Each person controls only their own membership: "Leave household" removes them, deletes
their wrap and summary, and offers to copy the kitchen and plan into their own account first. When the household
shrinks to one (one member and a `joinedWith`, so a new household still waiting for its second is not moved), that
member's phone **moves it to a fresh key**: a new household id and key, every item and plan re-sealed at the new paths
under the same ids (so a move cut short finishes on the next open, skipping what it already copied), then the old
household is deleted. The new id is derived from the remaining member's journal key and the old id, so a cut-short
move finds it again (the member is then in both, and the newer is recognised as the old one's successor) and nobody
else, the leaver included, can create it first. The person who left keeps what they had already seen and the old key, which now opens nothing
current. There is no "remove the other person" for two; the one who wants out leaves, and leaving is the removal.

**What can go wrong.**
- Someone photographs the QR and joins before the partner scans: the partner's phone says the code was used. Phone 1
  then "Start again", which is leaving into a fresh household (the move above), leaving the intruder alone in a dead
  one. Short expiry and single use make this a deliberate act by someone in the room.
- A third member: the key cannot be re-keyed for two remaining members without either re-pairing both in person or
  B's public keys, so the rules cap a household at two.
- Device clocks: invite expiry is the server's `request.time`, never the device's.

**Cost**: about 13 engineer-days for the whole feature (Build, below). New dependencies: none for the crypto. The QR
needs a renderer and a scanner: the `barcode` package (pure Dart, already in the lock file through `pdf`) made a
direct dependency to draw it, and a small native AVFoundation scanner channel on iOS, as `CoachPhotosChannel` already
drives the camera; no plugin, so no Podfile and `test/apple_dependencies_test.dart` stays green. The Mac types the code.

### Option B: public-key invites

Each member's devices derive an X25519 key pair from the journal key (HKDF-SHA256 with a fixed label), so it needs no
new storage or recovery, and publish the public half at `publicKeys/{uid}`. To invite, the inviter sends a link; the
invitee's phone writes its public key into the invite; the inviter's phone wraps the household key to it (ephemeral
X25519, HKDF, AES-GCM: the HPKE pattern); the invitee unwraps and re-wraps under its journal key.

- **Database reader sees**: what A shows, plus every member's public key.
- **The server learns** the same. The difference: whoever can write `publicKeys/{uid}` or the invite (the server, a
  Firebase administrator, anyone with the service account) can put their own public key in place of the invitee's,
  receive the household key and pass it on unnoticed. B is end to end only if both people compare a short safety code
  derived from both public keys, in person or on a call: the same ceremony as A, with more machinery.
- **Recovery**: as A, since the key pair comes from the journal key.
- **Removing a member and re-keying**: works for any number. The remaining phone wraps a new key to each remaining
  member's public key; no one has to be in the room. This is B's real advantage, and it only matters from three
  members.
- **Cost**: A plus 3 to 4 days (key derivation and publication, its rules and tests, the HPKE-style wrap and its
  tests, the safety-code screen). `cryptography` already has X25519 (the `cryptography_flutter` plugin runs it in
  CryptoKit, but needs a refusing fallback like `native_aes.dart`'s so it never silently runs in Dart) and HKDF
  (Dart only). `native_aes.dart` records that a Dart cipher would move the app into another export-compliance row,
  so whether a Dart key derivation does the same needs checking before B ships.
- **What can go wrong**: the key swap above; remote invites by email would need a server lookup of accounts by
  email, which leaks who uses Penchant, so B would still invite by link.

### Option C: unsealed shared data (rejected)

The household's documents in plaintext, guarded only by the rules' membership check. Saves about 3 days and allows
server-side jobs over the kitchen. Rejected because:
- every item in the kitchen, each person's allergies, diet, calorie and protein targets and cooking answers become
  readable by the server, any Firebase administrator and anyone who obtains the database or its exports;
- it breaks the rule that every content field is born sealed (Jack, 2026-11-09, plaintext creates refused) and the
  app's promise that the server never sees what you write;
- nothing in the feature needs the server to read it: inventory arithmetic and plan edits run on the phones.

## Data

### Documents

All new; no existing document changes shape, so existing data stays compatible.

| Path | Plaintext fields | Sealed (household key) | Written by |
| --- | --- | --- | --- |
| `households/{hid}` | `members` (uids, at most 2), `createdBy`, `createdAt`, `keyID`, `joinedWith` (the last invite used) | nothing | creator; a joiner adds only itself; a member removes only itself |
| `households/{hid}/keys/{uid}` | `wrapped` (61 bytes, under that member's journal key), `createdAt` | the wrap is itself sealed | that member only; read by that member only |
| `householdInvites/{inviteId}` | `hid`, `sealedKey` (61 bytes, under the code), `createdBy`, `createdAt`, `expiresAt` | the key inside | a member; fetched (never listed) by anyone signed in; deleted by its creator or by the joiner's batch |
| `households/{hid}/summaries/{uid}` | `createdAt`, `updatedAt` | the member's shared summary (below), a file envelope of its JSON bound to its path | that member only; read by members |
| `households/{hid}/kitchenItems/{id}` | `rev`, `createdAt` (first recorded), `updatedAt` | the single-account item's body, `KitchenItem {v: 1, name, place, amount?, unit?, opened?, useBy?, at, via}`, as a file envelope of at most 4096 + 29 bytes | any member; `rev` rises by one each write |
| `households/{hid}/dependents/{id}` | `rev`, `createdAt`, `updatedAt` | a child the household cooks for, `Dependent` (`lib/train/kitchen/dependent.dart`), a file envelope of at most 16384 + 29 bytes (`docs/fitness/coach-kitchen.md`, "Children") | any member; `rev` rises by one each write |
| `households/{hid}/settings/{food \| ticksApplied}` | `rev`, `createdAt`, `updatedAt` | `food`: the household's buying level and weekly budget, who has seeded them and which a member set; `ticksApplied`: the ids of offline shopping ticks already applied to the kitchen | any member; `rev` rises by one each write |
| `households/{hid}/mealPlans/{yyyy-MM-dd}` | `rev`, `createdAt` (the Monday's local midnight), `updatedAt` | the single-account plan's body, `MealPlan {v: 1, weekStart, kcal, why?, avoid?, days, at}`, as a file envelope of at most 262144 + 29 bytes; who cooks, per-person portions and the cooked mark join it with the coach's household tools; `ticks`, the shopping list's ticks, a second file envelope of at most 65536 + 29 bytes | any member; `rev` rises by one each write, except a write of `ticks` alone |

A summary's sealed body (each part present only while its switch is on):

```json
{
  "v": 1,
  "name": "first name or nickname the member chose",
  "diet": {"way": "intake words", "pattern": "intake words", "meals": 3, "avoid": "their own words, up to 300"},
  "targets": {"proteinLowG": 0, "proteinAimLowG": 0, "proteinAimHighG": 0, "fatLowG": 0, "fatHighG": 0, "meals": 3, "kcal": 0},
  "cooking": {"share": 4, "skill": "intake words", "weekday": "15 to 30 minutes", "weekend": "Up to an hour", "kit": [], "leftovers": "intake words"},
  "uses": [{"item": "document id", "name": "...", "amount": 400, "unit": "g", "dish": "...", "at": 0}],
  "words": 1,
  "at": "yyyy-MM-dd"
}
```

`diet` comes from the intake's `diet.*` answers (the intake has one question for what they won't eat, can't eat or are
allergic to, so `avoid` is their own words rather than separate lists), `targets` from the meal guide's figures
(`nutritionFor` as `MealTargets`, which has no energy figure) with `kcal` the member's target in the newest household
plan, `cooking` from `diet.cook`, `diet.skill` and the time questions, which the single-account kitchen had already
added (`diet.weekday`, `diet.weekend`), plus `diet.kit` and `diet.leftovers`; `uses` is what they took from the shared
kitchen in the last 48 hours. Each member's own phone rewrites the summary when any of those change.

### Rules sketch (firestore.rules implements and tests this)

```
function isMember(hid) {
  return signedIn() && request.auth.uid in get(/databases/$(database)/documents/households/$(hid)).data.members;
}
function isMemberAfter(hid) {
  return signedIn() && request.auth.uid in getAfter(/databases/$(database)/documents/households/$(hid)).data.members;
}

match /households/{hid} {
  allow get, list: if signedIn() && request.auth.uid in resource.data.members;   // list: members array-contains uid
  allow create: if members == [me] && createdBy == me && keyID is a 24-char id && field set fixed;
  allow update: if joining() || leaving();
  allow delete: if resource.data.members == [me];                                 // the last one out
  // joining(): I am not a member; members == old.concat([me]); size <= 2;
  //   changed keys only members and joinedWith; the invite named by joinedWith exists, names this hid,
  //   has not expired (request.time), and does not exist after this batch (single use).
  // leaving(): I am a member; members == old.removeAll([me]); changed keys only members.

  match /keys/{uid}      { read: uid == me && isMember(hid); create, update: uid == me && isMemberAfter(hid), wrapped 61 bytes; delete: uid == me, or uid no longer a member }
  match /summaries/{uid} { read: isMember(hid); create, update: uid == me && isMemberAfter(hid), sealed only; delete: as keys }
  match /kitchenItems/{id} { read, delete: isMember(hid); create: rev == 1, sealed only (file envelope up to 4 KiB, as the personal item); update: rev + 1, only sealed, rev, updatedAt }
  match /mealPlans/{week}  { as kitchenItems, week a yyyy-MM-dd id, the file envelope up to 256 KiB;
                             or an update of the sealed `ticks` alone, up to 64 KiB, rev unchanged }
}

match /householdInvites/{inviteId} {
  allow get: if signedIn();          // the id is the secret; list stays refused
  allow create: if isMember(hid) && createdBy == me && expiresAt <= request.time + 24h && sealedKey 61 bytes;
  allow delete: if createdBy == me || isMemberAfter(resource.data.hid);   // the joiner's own batch
}
```

`get`/`getAfter`/`existsAfter` are the documented way to validate one document of a batch against another
(firebase.google.com/docs/reference/rules/rules.firestore); `concat` and `removeAll` are `rules.List` methods
(firebase.google.com/docs/reference/rules/rules.List). Every rule that checks membership costs one document read,
billed even when denied; the client keeps batches under the 20 access calls a batch may make, as restore does.

### Queries and indexes

"Which household am I in" is `households where members array-contains uid`, served by the automatic single-field
index. The kitchen is read whole (a few hundred items); plans are read from last week's Monday on by document id
(`documentId() >= yyyy-MM-dd`), which needs no composite index. No entry in `firestore.indexes.json`.

### Concurrency: one inventory, two coaches

Amounts are sealed, so the server cannot increment them; each item carries a plaintext `rev` that the rules force up
by exactly one per write (as `coachState` does), and every change is a transaction that reads, applies, and writes
`rev + 1`, so a write from a stale copy fails and is re-applied on the fresh one.

The double count (both people log the same dinner and both coaches use up the chicken) is closed by the plan: cooking
a planned slot is one transaction that marks the slot cooked and takes its `uses` off the items. The second coach
finds the slot cooked and refuses (`already_cooked`). For unplanned meals the request carries the last 48 hours of
uses (what, how much, which dish, who), so a coach sees that the other already took it.

### Backup, restore, export

- **Backup** carries the household: the member's wrap and the household's documents as stored (format version bump
  in `docs/backup-format.md`). The file stays sealed under the journal key as today.
- **Restore** opens the wrap with the backup's journal key, opens the household documents at their original paths,
  and lands the kitchen and plans in the restored account's **own** kitchen, re-sealed under its key, as restore
  re-seals everything today. It never re-joins the household (the uid changed, and the partner's copy is newer); the
  app then offers to pair again.
- **Export** writes the household kitchen and plans as CSVs beside the journal's, and the member's own summary; never
  the other member's summary.

### Account deletion

Household documents carry no `ownerID`, so `Account.ownedCollections` and `OWNED_COLLECTIONS` do not cover them.
`deleteAccount` first leaves every household (deletes its wrap and summary, removes itself from `members`); if it was
the last member it deletes the items, plans and the household itself; invites cannot be listed, so live ones expire and
the cleanup pass deletes expired ones. The other member's data stays and
their phone moves the household to a fresh key, as after any leave. `dailyOrphanCleanup` (`functions/cleanup.js`)
gains a pass that removes deleted accounts from `members` and deletes households left empty, for a deletion cut
short, and deletes expired invites; it stays dry while `DELETE_ORPHANED_DATA` is false.

### Bringing an existing single-account kitchen in

On creating or joining, once the household opens on the phone, each of the person's own `kitchenItems` and
`dependents` is re-sealed under the household key at an id derived from the person's uid and the document's own id
(`broughtInDocId`; free of the household id, so a move to a fresh key keeps it), created only where nothing is there,
and the person is added to `settings/broughtIn`; once listed, nothing is brought again, so a retry or a second device
doubles nothing and what the household used up never returns. Leaving takes the person off it (and a move keeps only
members), so coming back brings in what they added in between; a child the household already holds word for word (the
partner's, copied out on leaving) is not brought as a second profile. It runs by itself (`householdBringInProvider`, on open
and resume, never while a move is due), so the "Bring your kitchen in?" page stays skipped. Kitchen items whose names
match one already in the household (case and plural folded, same unit) are kept once with the household's amount,
since both people photographed the same fridge. Their own saved batches (a coach-state food with `batch`, never a
label) go to the `batches` shelf at an id derived from when each was saved; one whose name the household already holds
keeps the household's. The person's own documents are never changed by it: leaving without
a copy finds them as they were; leaving with one writes each brought-in document back over the own document it came
from, and deletes an own kitchen item the household no longer holds; own children are never deleted. A restore lands
them the same way. The joiner's own meal plan stays personal; the household's plan starts from the creator's current
week. No sharing switch governs the kitchen or children: the switches cover only the summary.

## The coach

### What each coach is sent of the other member

A new request key, `household`, sent only to an app that declares a new capability in `caps` (the single-account kitchen takes `train7`; the household takes the next, `train8`); the server's
`validInput` refuses it otherwise, so the function deploys before the app, as with every coach capability.

```json
"household": {
  "partner": { "name": "...", "diet": {...}, "targets": {...}, "cooking": {...}, "at": "yyyy-MM-dd" },
  "you":     { the same, as your partner's coach sees it },
  "kitchen": [ {"ref": "k1", "name": "...", "amount": 2, "unit": "item", "where": "fridge", "useBy": "yyyy-MM-dd"} ],
  "plan":    { "weekStart": "...", "days": [ {"day": "...", "meals": [ {"ref": "s1", "slot": "dinner", "dish": "...",
               "cook": "you|partner|both", "portions": {"you": {"servings": 1.5, "kcal": 750, "proteinG": 55},
               "partner": {"servings": 1, "kcal": 520, "proteinG": 35}}, "uses": [{"item": "k3", "amount": 400, "unit": "g"}],
               "cooked": false} ] } ] },
  "recentUses": [ {"item": "k3", "amount": 400, "unit": "g", "dish": "...", "by": "partner", "at": "yyyy-MM-dd HH:mm"} ]
}
```

Exactly the partner's summary parts their switches allow, under the name they chose. Never the partner's uid,
email, weight, weigh-ins, body or health answers, habits, journal, logged meals, chat, training or photos. The only
ids are the request's own handles (`k<n>`, `s<n>`). `you` is included so the coach knows what the partner's coach
sees and does not contradict it.

### Each person's switches

On their own phone, on the pairing's last page and in Settings > Household, three switches, each saying in full what
goes and where:

1. **My diet and allergies**: pattern, what I avoid, allergies, dislikes, meals a day.
2. **My nutrition targets**: my daily calories and protein (and other targets my coach set). The words say these
   hint at weight and goals.
3. **My cooking**: how well I cook, how long I'll spend on a weeknight and at the weekend, what I'm willing to make.

Each says that it goes to the other member's phone, sealed, and from there to their coach (Claude) whenever they talk
to it. The words are versioned (`householdShareWords`, like `coachHealthWords`), and a wider version is agreed to
again before more goes. Turned off, that part leaves the summary on the next rewrite. The kitchen and the plan are
the household's and always shared between its members (that is what joining means), but are sent to a coach only on
that person's turn.

### Tools

The single-account kitchen's tools (adding items from a photo, setting an amount, marking gone, using an amount)
work unchanged on the household's inventory when the person is in a household; their item refs point at household
items. The plan's tools gain `cook` and per-person `portions` (servings, kcal, protein), and a `cooked` action on a
slot that applies its `uses` in the one transaction above. Both server and device check every action (the
`functions/coach_talk_fixture.json` cases), as today. The coach's guide gains "cook once, portion two ways": plan one
dish, split servings to each person's targets, respect both people's allergies always and preferences where they
conflict by offering a swap for one portion.

## What Jack would see

**Pairing (on Jack's phone, which starts it)**

1. Settings > Household: "Share a kitchen with someone you live with. Your coaches plan meals for you both. Your
   journal, habits, weight and training stay yours." Button: Start a household.
2. A large QR with the 32-character code under it, a 15-minute countdown, "Send code instead" (makes a 24-hour code
   for the share sheet) and "Waiting for them to scan."
3. When the other phone joins: "Joined." The other person's chosen name appears once their summary arrives.
4. "What you share" with the three switches, each with its plain words, then Done.

**On the other phone**

1. Settings > Household: Join a household. The camera opens with a frame; "Type the code instead" under it.
2. After the scan: "Join this household?" with what joining means in one line, Join / Cancel.
3. "What you share" with the same three switches. Done.

**After**: Settings > Household lists the members, the three switches, "Pair a device again" (for a new journal key),
and Leave household (with "Keep a copy of the kitchen and plan" checked). Each person's own kitchen comes into the
household by itself (Bringing an existing single-account kitchen in). Each person's coach plans for both; the plan
shows the children's portions, not each adult's.

## Build (A, engineer-days)

| Piece | Days |
| --- | --- |
| Household key, one-time code, wraps (pure Dart, unit tests) | 1 |
| Rules and rules tests | 1 |
| Household store: create, join, leave, move to a fresh key, `rev` transactions, providers | 2 |
| Pairing screens, QR render, native QR scanner channel, switches | 2 |
| Bringing a kitchen in and out (merge) | 1 |
| Summaries from the intake and targets, versioned share words, two cooking questions | 1 |
| Coach: `household` request key and its capability, server validation and fixtures, portions, `cooked`, the guide | 2.5 |
| Deletion, backup format and restore, export, orphan cleanup | 1.5 |
| Architecture doc, two-phone device pass | 1 |
| **Total** | **about 13** |

B adds 3 to 4 days; C saves about 3.

## What is built

- `lib/household/household_key.dart` (`test/household/household_key_test.dart`): the household key, its id, the
  wrap under a member's journal key (opens only with that journal key, household and member), the one-time invite
  (code, QR payload, typed text with the recovery key's typo checks, invite id, the key sealed under the code and bound
  to the household), and the derived ids of a move and of a copy out. Pure Dart over the existing `Sealer`.
- `firestore.rules` (`tests/firestore-rules/households.test.js`, on the emulators): creating a household of only
  yourself; outsiders read and write nothing; nobody joins without an unexpired invite to this household that the same
  batch deletes; a joiner adds only themselves; two at most; each member reads and writes only their own wrap and
  summary; a member re-pairs by replacing its wrap with a live invite; leaving removes only yourself; only the last
  member deletes the household, after its shelves; kitchen items and plans are sealed only and `rev`-checked; plans are
  read by week id. `tests/firestore-rules/package.json` runs the files one at a time, since each clears the emulator.
- The store (`lib/household/household_remote.dart`, `household_service.dart`): create, invite (15 minutes shown,
  24 hours less ten minutes sent), join in one batch then the `keyID` check, re-pair, leave, the last member's delete,
  the move to a fresh key and its resumption, the copy of the kitchen and plans into the leaver's own account (at ids
  derived from the household's, so it can run again), and `rev`-checked transactions that re-apply a change on the
  fresh copy (`changeKitchenItem`, `changeMealPlan`).
- The seam (`lib/household/household_kitchen.dart`, `household_providers.dart`): `householdProvider` says whether the
  account is in a household and whether its key opens here; `kitchenStoreProvider` and `mealPlanStoreProvider` follow
  it, so the kitchen and plan screens and the coach's kitchen tools read and write the household's documents while the
  account is in one. A write carries the `rev` of the copy it was made from and is refused when the stored one
  differs, not written over the other member's change; the kitchen page and the coach's kitchen writes
  (`lib/train/coach/kitchen_apply.dart`, `baseRev` on each item and plan write) pass it.
- Tests (`test/household/`): the service and the seam over an in-memory store that refuses what the rules refuse, and
  each write's key set against the rules' lists.
- The pages (`lib/household/ui/`, `test/household/household_pairing_test.dart`, stills in
  `docs/pitch/round-29/household/`): Settings > Household in each state, Start, the QR and code with its countdown and
  "Send code instead", the iPhone's camera scan (`ios/Runner/HouseholdScanChannel.swift`) or the typed code, "Join this
  household?", the three switches with their words
  (`householdShareWords`, kept in the sealed training profile), pairing a device again, and leaving with a copy.

- The coach's side (`docs/fitness/coach-kitchen.md`, "The coach in a household"): each member's summary under their
  switches (`lib/household/household_summary.dart`, kept by `householdSummaryWriterProvider`; the name, switches and
  agreed words are the ones "What you share" saves on `TrainingProfile`), the `household` request under `train8`,
  `set_meal_plan`'s `partnerKcal`, `portions` and `cook` with each person's day checked on both sides, and `cooked`,
  one transaction over the plan and the items (`lib/household/household_cook.dart`, `HouseholdRemote.changeAll`); the
  guide's "cook once, portion two ways". Shopping ticks on a household plan are a plain update of its sealed `ticks`
  alone, with no `rev` bump, so they queue offline as a single-account plan's do.
- The lifecycle (`lib/household/household_lifecycle.dart`, `functions/cleanup.js`): deletion leaves every household
  first, a backup (format 2) carries the member's wrap, own summary and the shelves as stored, restore lands the
  kitchen and plans in the restored account's own, the export opens them, and the daily cleanup leaves a deleted
  member's households and deletes expired invites. The app starts or finishes the move to a fresh key as soon as it
  opens on a household that needs one, and again on resume after a failure (`lib/household/household_move.dart`,
  listened to by MyApp), once per household id; Settings > Household shows it moving or failed and asks it to try again.
  Two devices of the remaining member moving at once aim at the same derived id, the rules let one create it, and the
  other's failure counts as done once the household no longer needs moving.
- Buying and the budget (`lib/household/household_food.dart`, `docs/fitness/coach-kitchen.md`): the buying level and
  weekly food budget become the household's at `households/{hid}/settings/food`, sealed and `rev`-checked, seeded from
  the creator's settings unless unset, then the joiner's, edited by either member from Settings > Food ("Shared with"
  the other member's name), and sent in both members' coach requests. Food spend stays per person.
- Offline shopping ticks (`lib/household/household_ticks.dart`): a tick's kitchen change waits in the plan's ticks and
  lands once on the shared kitchen when there is a connection, through a ledger at `households/{hid}/settings/
  ticksApplied`.
- Tonight on Today (`docs/architecture/today-and-trends.md`): both phones show the household's dinner, who said
  they'll cook it and who made it, and what to use first; either member sets who cooks, the stored `cook` the coach
  also writes and sees.

- Bringing a kitchen in (`lib/household/household_bring_in.dart`, run by `householdBringInProvider` on open and
  resume): each member's own kitchen items, children and saved batches, merged as "Bringing an existing single-account
  kitchen in" says. It runs by itself, so the "Bring your kitchen in?" page (`KitchenBringIn`) has no provider and the
  pairing pages skip it.

Not built: "Start again" after an unwanted join (`moveToFreshKey` supports it; no page calls it), and a display of
both people's portions in the kitchen or the week's plan (the plan shows children's portions only, `ChildPortions`).
Not proven: no pairing has
run from Dart against the emulators (the store's Firestore calls and the rules suite meet only through the shared key
lists); offline, a household change other than a shopping tick waits for the connection (Firestore never queues a
transaction).

## Risks

- **Metadata.** The server learns which two accounts share a household. Accepted by A and B alike; only hiding
  membership behind a server-side function would avoid it, at the cost of rules that can no longer check membership.
- **Leaver keeps what they saw.** Unavoidable in any design; the move to a fresh key keeps them out of what comes after.
- **Offline.** Firestore transactions need the server, so every inventory and plan change waits for a connection
  (the coach itself already does); the kitchen shows what it last read and says the change is waiting.
- **Two coaches writing at once.** `rev` transactions and the cooked mark close lost updates and double counts; the
  rare collision is retried, not merged by hand.
- **The partner's summary leaves via my coach.** Each member's switch words say so; nothing is sent until that person
  agrees.
- **Depends on the single-account kitchen.** Field sets and tool names follow it once it lands; this design changes
  only paths and keys.
- **The rules deploy to production on merge.** Decided and the kitchen has landed, so the household rules go out with
  the store's pull request; nothing reads or writes them until the pairing screens ship.
