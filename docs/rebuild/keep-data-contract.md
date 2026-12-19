# Data contract a Swift client must keep

What a new client has to honour to read and write the Penchant data that already exists. It covers Firestore, the
sealing envelope, the keys, version fields, conventions, indexes, the backup file and households. Every fact comes from
code or tests and is cited `path:line`. Where a doc and the code disagree, the code wins and the disagreement is noted.
"Inferred" marks anything not read directly from code. No design is proposed, except the short list of open questions
at the end.

Sources read: `firestore.rules`, `firestore.indexes.json`, `lib/data/`, `lib/crypto/`, `lib/writes/tracker_writes.dart`,
`lib/account/account.dart`, `lib/backup/`, `docs/backup-format.md`, `lib/household/`, `lib/train/` stores,
`functions/cleanup.js`, `functions/index.js`, `tests/firestore-rules/`, `test/crypto/`, and the keychain plugin
`flutter_secure_storage` 10.3.4 with `flutter_secure_storage_darwin` 0.3.2 (the versions `pubspec.lock:475-490` pins).

## 1. Shape of the database

- **Flat top-level collections, joined by `viceID`.** Every personal document carries a plaintext `ownerID` equal to
  the writer's Firebase uid (`firestore.rules:9-15`).
- **Households** live under `households/{hid}`. They have no `ownerID`; membership comes from the `members` list
  (`firestore.rules:530-537`).
- **Content is sealed.** It sits in one bytes field, `sealed` (`lib/data/sealed.dart:16`). The structural fields that
  queries and rules need stay plaintext beside it.
- **Two envelope kinds.** A *field envelope* holds JSON padded to a small bucket (`lib/crypto/sealer.dart:123-135`). A
  *file envelope* holds bytes padded to a power of two (`lib/crypto/sealer.dart:158-189`). Which collections use which
  is in `lib/data/sealed.dart:193-203`.
- **Owned collections.** 17 collections carry `ownerID`. The list is in `Account.ownedCollections`
  (`lib/account/account.dart:147-165`). It must match `OWNED_COLLECTIONS` in `functions/cleanup.js:16-34`, and it does.
- **Admin-only collections.** `summaries/{uid}` and `cleanup/{doc}` are written only by Cloud Functions through the
  Admin SDK (`firestore.rules:818-829`).
- **Completeness.** A sweep of `.collection(` and the `*Collection` constants across `lib/` and `functions/` found no
  collection outside the rules' match blocks.

### Rule behaviour every client meets

- **Missing documents.** A `get` of a missing personal document is denied, because `ownsExisting()` reads
  `resource.data` (`firestore.rules:9-11`). Tests confirm it for activities (`tests/firestore-rules/rules.test.js:649`)
  and other collections. The app looks a document up by id with a query on `ownerID == uid`, ordered by document id,
  with `startAt/endAt` set to the id (`lib/writes/tracker_writes.dart:1037`, `tests/firestore-rules/rules.test.js:668`).
  Exceptions: `coachState/{uid}` and `keys/{uid}` allow a get by the owner's uid whether or not the document exists
  (`firestore.rules:329`, `firestore.rules:517`).
- **Habit ownership on create.** `activities` and `urges` creates check ownership of the habit with `get()`
  (`firestore.rules:39-41`). That call does not see writes in the same batch, so a batch that creates a habit and its
  first entry is refused (`tests/firestore-rules/rules.test.js:482`).
- **Access-call limit.** A batch may make at most 20 document access calls. Restore therefore writes activities and
  urges 20 at a time (`lib/backup/restore.dart:46-51`).
- **Updates check changed keys.** Updates use `diff().affectedKeys()` (`firestore.rules:20-22`). Legacy documents with
  out-of-range or missing fields therefore stay editable, as long as the write leaves those fields unchanged.
- **Deleting is an affected key.** Deleting a field counts as changing it. `changedContent` allows deleting a plaintext
  content field only when `sealed` is present after the write (`firestore.rules:69-72`).
- **Never both.** `sealedAlone` forbids content in plaintext beside `sealed` (`firestore.rules:63-65`).

## 2. Collections

Legend: **P** plaintext, **S** inside the envelope. "Device clock" means the client's own time is written as a
Firestore timestamp. "Server time" means `FieldValue.serverTimestamp()`.

### 2.1 `vices/{autoId}`: habits

- **Doc id:** `doc().id`, a client-made Firestore auto-id (`lib/writes/tracker_writes.dart:192`).
- **Field envelope context:** `vices/{id}`.
- **Create:** exactly `sealed`, `ownerID`, `createdAt` (a timestamp) and `archived` (a bool), all required
  (`firestore.rules:134-139`). The app writes `createdAt` as server time and `archived: false`
  (`lib/writes/tracker_writes.dart:206-211`).
- **Update:** may change only `name`, `unit`, `archived`, `category`, `unitLabel`, `unitSingular`, `costPerUnit`,
  `currency`, `lineAmount`, `linePeriod` and `sealed`. Each changed plaintext field must be valid or be deleted in
  favour of `sealed` (`firestore.rules:141-154`). The strength fields may never appear in plaintext
  (`firestore.rules:128-133`).
- **Read and delete:** owner only.

| Field | P/S | Type and bounds | Required | Source |
|---|---|---|---|---|
| `ownerID` | P | string, the uid | yes | `firestore.rules:14` |
| `createdAt` | P | timestamp, server time on create | yes | `lib/writes/tracker_writes.dart:209` |
| `archived` | P | bool; legacy documents may lack it, and it reads as false | yes on create | `lib/data/vice.dart:80` |
| `name` | S (legacy P) | string of 1 to 60 UTF-16 units; legacy names may be longer | yes in content | `firestore.rules:45-47`, `lib/data/limits.dart:6` |
| `unit` | S (legacy P) | `item`, `time`, `puff`, `drink`, `minute` or `hour`; an unknown name reads as `item` | yes in content | `lib/data/unit.dart:3-27` |
| `category` | S (legacy P) | `alcohol`, `caffeine`, `nicotine`, `cannabis`, `food`, `gambling` or `other`; an unknown name reads as `other` | written on every sealed write | `lib/data/category.dart:3-22` |
| `unitLabel`, `unitSingular` | S | trimmed string of 1 to 20 characters | optional | `lib/data/json_fields.dart:40-44` |
| `costPerUnit` | S | number in (0, 100000] | optional | `lib/data/json_fields.dart:46-49` |
| `currency` | S | ISO 4217, `^[A-Z]{3}$` | optional | `lib/data/limits.dart:128` |
| `lineAmount`, `linePeriod` | S | number in (0, 100000]; `day` or `week`. A half that is missing or bad means no line | optional, as a pair | `lib/data/habit_line.dart:27-37` |
| `strengthUnit` | S | `ukUnit`, `grams`, `standardDrink` or `mg` | optional | `lib/data/habit_strength.dart:11-25` |
| `servingMl`, `abv`, `drinkGrams`, `caffeineMg` | S | at most 5000, 100, 100 and 2000 | optional | `lib/data/limits.dart:155-158`, `lib/data/habit_strength.dart:61-83` |
| `aliases` | S | list of up to 10 strings of 1 to 60 UTF-16 units, other names typed and spoken logs match. Absent: never filled; `[]`: emptied, never refilled. The Swift app only; the frozen app drops it when it reseals a habit (inferred) | optional | `Packages/Store/Sources/Store/Models.swift` (`Read.aliases`), Jack 2026-12-19 `aliases-1` |

- **Locked habits.** A habit whose envelope will not open reads as "Locked habit". Nothing may write its content back
  (`lib/data/vice.dart:34-36`, `lib/data/sealed.dart:233`).
- **Sealed update.** The update writes the new envelope and deletes every name in `viceContentFields`
  (`lib/writes/tracker_writes.dart:1015-1019`, `lib/data/sealed.dart:24-39`). Deleting a field that is absent changes
  nothing, so the rules accept it.

### 2.2 `activities/{id}`: entries

- **Doc id:** a client-made auto-id, held across retries (`lib/writes/tracker_writes.dart:289`). Two other shapes exist:
  - When one tap makes an entry for a second habit, that entry's id is `{entryId}-{first 8 characters of the habit id}`
    (`lib/one_event/event_desk.dart:14-23`).
  - A tap's meal shares its entry's id (`lib/backup/restore.dart:257`, `tests/firestore-rules/rules.test.js:2486-2495`).
- **Field envelope context:** `activities/{id}`.
- **Create:**
  - Required: `viceID`, `quantity`, `ownerID`, `createdAt` and `sealed`.
  - Also allowed: `amount` and `updatedAt`.
  - `quantity` must be an *int* > 0.
  - `amount` must be a number > 0 when present.
  - `updatedAt` must equal `request.time` when present.
  - The writer must own the habit (`firestore.rules:171-181`).
  - The envelope is written even when there are no triggers, so its shape reveals nothing
    (`lib/writes/tracker_writes.dart:325-341`).
- **Update:** may change `quantity`, `createdAt`, `amount`, `triggers`, `sealed` and `updatedAt`
  (`firestore.rules:183-194`). It may not change `viceID` or `ownerID`. A sealed update also deletes plaintext
  `triggers` and stamps `updatedAt` (`lib/writes/tracker_writes.dart:400-406`).

| Field | P/S | Type | Notes |
|---|---|---|---|
| `viceID` | P | string | Points at a `vices` doc the writer owns at create time |
| `quantity` | P | int ≥ 1 on create. Legacy documents may hold 0, a double or a string, which `readInt` rounds | `lib/data/json_fields.dart:12-20` |
| `amount` | P | double > 0, optional | Finer than `quantity`, see §5 |
| `createdAt` | P | timestamp, device clock: the entry's own time, which the user can edit | `lib/writes/tracker_writes.dart:335` |
| `updatedAt` | P | timestamp equal to server time, optional | Only for the delta read, see §6 |
| `triggers` | S (legacy P) | list of ≤ 10 strings, each 1 to 60 UTF-16 units. Each is a trigger-tree path or free text. Always present in the envelope | `firestore.rules:103-123`, `lib/data/activity_content.dart:89-90` |
| `urge` | S | int 1 to 5 | `lib/data/activity_content.dart:174-175` |
| `note` | S | one line of ≤ 500 characters | `lib/data/limits.dart:109-125` |
| `zone` | S | IANA time zone name | `lib/data/activity_content.dart:68` |
| `writtenAt` | S | int, UTC milliseconds since the epoch, device clock at first write | `lib/data/activity_content.dart:94` |
| `loggedVia` | S | `oneTap`, `sheet`, `widget`, `spoken`, `caughtUp`, `watch`, `coach` or `food`. An unknown name reads as absent | `lib/data/activity_content.dart:27` |
| `followUpQuestion`, `followUpQuote`, `followUpAnswer` | S | strings of ≤ 140, ≤ 120 and ≤ 500 characters. Valid only when both question and answer are non-blank | `lib/notes/follow_up.dart:37-65`, `lib/data/limits.dart:205-207` |
| `abv`, `caffeineMg` | S | numbers; the entry's own strength, which wins over the habit's | `lib/data/activity_content.dart:81-84` |

### 2.3 `dayNotes/{uid}_{yyyy-MM-dd}`

- **Doc id:** must equal `{uid}_{day}` (`firestore.rules:211`, `lib/data/day_note.dart:39`).
- **Born sealed:** no legacy plaintext exists.
- **Create:** exactly `sealed`, `ownerID`, `day` and `createdAt`, plus optional `updatedAt`. `day` matches
  `[0-9]{4}-[0-9]{2}-[0-9]{2}` (`firestore.rules:205-213`). The app writes `createdAt` as server time
  (`lib/writes/tracker_writes.dart:490-496`).
- **Update:** `sealed` and `updatedAt` only (`firestore.rules:215-218`).
- **Content:** `text` (trimmed, 1 to 2000 characters), `triggers` (always present) and the follow-up trio
  (`lib/data/day_note.dart:44-52`, `lib/data/limits.dart:197`).

### 2.4 `urges/{autoId}`

- **Create:** exactly `sealed`, `ownerID`, `viceID` and `createdAt` (device clock), and the writer must own the habit
  (`firestore.rules:229-235`, `lib/writes/tracker_writes.dart:543-548`).
- **Update:** `sealed` only.
- **Content:**
  - `strength`: int 1 to 5.
  - `zone`.
  - `outcome` (`passed`, `stillThere` or `hadOne`) with `outcomeAt` (UTC milliseconds). The two are present together or
    not at all (`lib/data/urge.dart:14-84`).

### 2.5 `checkIns/{id}`

- **Doc id:** drawn when the prompt is scheduled (`lib/writes/tracker_writes.dart:617-620`).
- **Create:** exactly `sealed`, `ownerID` and `createdAt` (device clock at answering). There is **no update rule**: an
  answer is deleted, never edited (`firestore.rules:247-255`).
- **Content:**
  - `strength`: int 0 to 5.
  - `promptedAt`: UTC milliseconds.
  - `zone`.
  - `answeredVia`: `notification` or `sheet` (`lib/data/check_in.dart:10-61`).

### 2.6 `moods/{id}`

- **Doc id:** an auto-id. An unanswered prompt is written under the prompt's own id
  (`lib/writes/tracker_writes.dart:741-767`).
- **Create:** exactly `sealed`, `ownerID` and `createdAt` (device clock when logged, or when the prompt came).
- **Update:** `sealed` only (`firestore.rules:263-275`).
- **Content keys:** `kind`, `feelings`, `cantSay`, `span`, `day`, `about`, `via`, `prompted`, `promptKind`, `promptedAt`,
  `odds`, `activity`, `vocab`, `note` and `zone` (`lib/data/sealed.dart:83-99`).
- **Enums:**
  - `kind`: `log` or `unanswered`.
  - `span`: `now` or `today`.
  - `via`: `wheel`, `entrySheet`, `checkIn`, `coachAsked` or `sayItLater`.
  - `promptKind`: `entry`, `checkIn` or `coach` (`lib/data/mood.dart:101-111`).
- **Tag forms:** an `about` tag naming a habit is `habit:{viceID}` (`lib/data/mood.dart:91`). `activity` names an
  entry's id.
- **Unknown keys are kept.** Keys this build does not know, and enum values it cannot name, are carried in `rest` and
  written back (`lib/data/mood.dart:240-253`). A `kind` it does not know is never resealed.

### 2.7 Train: `trainingProfiles/{uid}` and `trainingSessions/{autoId}`

- **`trainingProfiles`:**
  - The doc id must equal the uid (`firestore.rules:284-289`).
  - Create: exactly `sealed`, `ownerID` and `createdAt`. Update: `sealed` only.
  - The app finds the profile by an `ownerID` query, because a get of a missing document is denied
    (`lib/writes/tracker_writes.dart:815-856`).
  - Content keys are the `*Field` constants in `lib/data/training.dart:15-45`.
  - Instants are UTC milliseconds and local days are `yyyy-MM-dd` keys (`lib/data/training.dart:1-6`).
  - `gate` is still written for older builds (`lib/data/training.dart:11-14`).
- **`trainingSessions`:**
  - Create: exactly `sealed`, `ownerID` and `createdAt` (`log.loggedAt` or now) (`firestore.rules:300-312`,
    `lib/writes/tracker_writes.dart:887-890`).
  - Update: `sealed` only.
  - The content is trimmed in a fixed order to fit 4000 bytes of JSON (`lib/data/training.dart:67`,
    `lib/data/training.dart:218-249`).
- **Known inconsistency:** `trainingProfileContentFields` in `lib/data/sealed.dart:102-121` omits the household keys
  that `lib/data/training.dart:31-37` writes (`householdName`, `buying`, `foodBudget`, `supermarket`,
  `householdShareOff`, `householdShareSeen`). The list is used only by the plaintext migrator and restore's trimming
  count. Profiles are born sealed, so this is harmless (inferred).

### 2.8 Coach: `coachState/{uid}`, `coachMessages/{autoId}` and `coachPhotos/{autoId}`

- **`coachState`:**
  - The doc id must equal the uid.
  - It holds a *file envelope* of up to 256 KiB plus the plaintext `rev`.
  - Create: exactly `sealed`, `ownerID`, `createdAt` and `rev`, with `rev == 1`.
  - Update: `sealed` and `rev` only, with `rev == old rev + 1` (`firestore.rules:320-345`).
  - The app writes it only inside a transaction (`lib/train/coach/store.dart:180-225`).
  - The sealed JSON is capped at 240 KiB (`lib/train/coach/store.dart:28`, `lib/train/coach/store.dart:86-94`).
  - The JSON also carries `v` and `rev` (`lib/train/coach/coach_state.dart:929-932`).
- **`coachMessages`:**
  - A *field envelope*, born sealed and never changed. Create: exactly `sealed`, `ownerID` and `createdAt`
    (`firestore.rules:350-358`, `lib/train/coach/store.dart:306-312`).
  - Content keys seen near `lib/train/coach/messages.dart:242`: `v`, `role`, `text`, `at`, `verdictGrade`,
    `verdictWeek`, `commendation`, `medal`, `outcomes`, `photos`, `cost`, `trigger` and `undid`. That file is the
    schema.
- **`coachPhotos`:**
  - A file envelope of one JPEG, at most 512 KiB, never changed (`firestore.rules:500-512`).
  - Opened, it reads as `{jpeg: bytes}` (`lib/data/sealed.dart:189-191`).
  - It is left out of backups (`lib/account/account.dart:170`).

### 2.9 Food and kitchen: `meals`, `weighIns`, `foodSpend`, `kitchenItems`, `dependents` and `mealPlans`

- **Common shape:**
  - Every one holds a file envelope, with plaintext `ownerID` and `createdAt` only.
  - Create: exactly `sealed`, `ownerID` and `createdAt`.
  - Update: `sealed` only, except that `mealPlans` may also change `ticks` (`firestore.rules:360-498`).
- **Size caps on the padded plaintext:**
  - `meals` and `dependents`: 16 KiB.
  - `weighIns`, `foodSpend` and `kitchenItems`: 4 KiB.
  - `mealPlans`: 256 KiB, with `ticks` up to 64 KiB.
- **`createdAt`:**
  - For `meals`, `weighIns` and `foodSpend`, it stays as first written. The item's own time is inside the envelope
    (`lib/train/body/weigh_in_store.dart:3-4`, `lib/train/food/spend/food_spend_store.dart:3-4`).
  - For `mealPlans`, it is the plan's Monday at local midnight (`lib/train/kitchen/meal_plan_store.dart:3`,
    `lib/train/kitchen/meal_plan_store.dart:207`).
- **`ticks`:**
  - A second file envelope, beside `sealed`.
  - Its context is `mealPlans/{id}/ticks` (`lib/train/kitchen/meal_plan_store.dart:95-100`).
  - It is never set on create (`tests/firestore-rules/rules.test.js:2470`).
- **Content keys** (from each `toJson`, which is the schema; each writes `v: 1`):

| Collection | Keys seen in the writer | File |
|---|---|---|
| `meals` | `v`, `at`, `day`, `time`, `items`, `text`, `via` | `lib/train/food/meal.dart:181` |
| `weighIns` | `v`, `at`, `kg`, `via` | `lib/train/body/weigh_in.dart:93` |
| `foodSpend` | `v`, `at`, `total`, `currency`, `shop`, `note`, `via` | `lib/train/food/spend/food_spend.dart:62` |
| `kitchenItems` | `v`, `at`, `name`, `place`, `amount`, `unit`, `opened`, `useBy`, `via` | `lib/train/kitchen/kitchen_item.dart:120` |
| `dependents` | `v`, `name`, `born`, `allergies` and more | `lib/train/kitchen/dependent.dart:306` |
| `mealPlans` | many nested types | `lib/train/kitchen/meal_plan.dart:150-620` |
| `mealPlans.ticks` | `v`, `lines`, `pending`, `planAt` | `lib/train/kitchen/shopping_ticks.dart:248` |

### 2.10 `keys/{uid}`: the journal key record

- **Doc id:** the uid. Only that user may read, write or delete it.
- **Create or update:** the result must hold exactly `keyID`, `wrapped`, `createdAt`, `saved` and `cardDismissed`
  (`firestore.rules:514-528`).
  - `keyID` is a string of exactly 24 characters.
  - `wrapped` is bytes, exactly 61 long.
  - `createdAt` is a timestamp from the device clock (`lib/crypto/key_service.dart:100-106`).
  - `saved` and `cardDismissed` are bools.
- **Never the key itself.** See §3.4.

### 2.11 Server-only collections

- **`summaries/{uid}`:**
  - Written by `monthlySummaries` as `{computedAt, windowDays: 90, vices: {viceID: {typical, count}}}`
    (`functions/index.js:65-69`, `functions/summary.js:16-33`).
  - Clients may only read it (`firestore.rules:820-823`).
  - It reads only `viceID` and `quantity` from activities.
- **`cleanup/state`:** the orphan job's state. No client access (`firestore.rules:827-829`,
  `functions/index.js:175`).

### 2.12 Collections `bornSealedCollections` misses

`bornSealedCollections` omits `dependents`, though `dependents` is a file-envelope collection
(`lib/data/sealed.dart:194-230`). The migrator reads only collections in `contentFields`, which `dependents` is not in,
so nothing goes wrong today (inferred).

## 3. The sealing envelope

### 3.1 Bytes

- **Layout:** `version(1) | nonce(12) | ciphertext | tag(16)`. The version byte is `0x01`. The overhead is 29 bytes
  (`lib/crypto/sealer.dart:32-55`, `lib/crypto/sealer.dart:77-82`).
- **Cipher:**
  - AES-GCM with a 128-bit tag and a fresh random 96-bit nonce for every seal, from `Random.secure()`
    (`lib/crypto/sealer.dart:62-76`).
  - 256-bit keys for the journal and household keys. 128-bit keys for the recovery key and invite codes.
  - It runs through CryptoKit with no Dart fallback (`lib/crypto/native_aes.dart:7-18`). A NIST GCM case-14 check
    exists (`lib/crypto/native_aes.dart:51-59`).
- **Opening:**
  - An envelope shorter than 29 bytes is `malformed`.
  - Any first byte other than 1 is `unknownVersion`, refused before decrypting.
  - A tag failure is `notAuthentic` (`lib/crypto/sealer.dart:86-121`).
  - A reader must treat all three as "locked", never as data.
- **CryptoKit layout (inferred, not tested):** `AES.GCM.SealedBox.combined` is `nonce | ciphertext | tag`. That equals
  bytes 1 onward of this envelope.

### 3.2 Associated data (AAD)

Every seal binds its envelope to a context string, encoded as UTF-8 AAD. An envelope copied to any other path fails to
open.

| What | AAD string | Key | Source |
|---|---|---|---|
| Personal document field or file | `{collection}/{docId}` | journal key | `lib/data/sealed.dart:255`, `lib/crypto/journal_field_sealer.dart:16-34` |
| Personal plan's ticks | `mealPlans/{planId}/ticks` | journal key | `lib/train/kitchen/meal_plan_store.dart:97-100` |
| Household shelf doc | `households/{hid}/{shelf}/{docId}` | household key | `lib/household/household_remote.dart:31-33` |
| Household plan's ticks | `households/{hid}/mealPlans/{weekStart}/ticks` | household key | `lib/household/household_kitchen.dart:53` |
| Household summary | `households/{hid}/summaries/{uid}` | household key | `lib/household/household_remote.dart:285-291` |
| Journal key wrap | `penchant:v1:journal-key-wrap:{uid}` | recovery key (AES-128) | `lib/crypto/journal_key.dart:67-68` |
| Household key wrap | `penchant:v1:household-key-wrap:{hid}:{uid}` | journal key | `lib/household/household_key.dart:70-71` |
| Invite's sealed key | `penchant:v1:household-invite:{hid}:{inviteId}` | invite code (AES-128) | `lib/household/household_key.dart:128-129` |
| Device file | `device-file/v1/{uid.length}:{uid}/{name}` | journal key | `lib/crypto/sealed_files.dart:19-20` |
| Backup body | bytes 0 to the end of the header | journal key | `lib/backup/backup_file.dart:163-166` |

### 3.3 Padding

- **Field envelope** (`sealFields`):
  - The JSON is UTF-8 encoded.
  - It is prefixed with a 2-byte big-endian length and zero-padded to the smallest bucket of 64, 256, 1024 or 4096 that
    holds `len + 2` (`lib/crypto/sealer.dart:60`, `lib/crypto/sealer.dart:206-229`).
  - At most 4094 bytes of JSON fit (`lib/data/limits.dart:186`).
  - Stored sizes are therefore exactly 93, 285, 1053 or 4125 bytes. The rules accept anything over 29 and up to 4125
    (`firestore.rules:58-60`).
  - The decoded JSON must be an object (`lib/crypto/sealer.dart:137-156`).
  - No caller passes another minimum bucket (grep of `minimumBucket`).
- **File envelope** (`sealFile`):
  - The bytes are prefixed with a 4-byte big-endian length and zero-padded to the smallest power of two of at least
    4096 that holds `len + 4` (`lib/crypto/sealer.dart:171-204`).
  - Each collection's own rule caps the size (§2).
- **JSON form:**
  - The writers use Dart's `jsonEncode`. The bytes need not match on read, because the AEAD covers whatever was sealed.
  - Readers check integers with `is int` (`lib/data/activity_content.dart:174-185`, `lib/data/check_in.dart:19-20`,
    `lib/data/mood.dart:121-123`). Dart's `jsonDecode` reads `3.0` as a double, so a client that writes a whole number
    as `3.0` makes it absent to the current app (inferred from Dart's behaviour; not tested).

### 3.4 Keys

| Key | Size | Where it lives | Source |
|---|---|---|---|
| Journal key | 32 random bytes | keychain only; never on the server in the clear | `lib/crypto/journal_key.dart:8-21` |
| Recovery key | 16 random bytes | keychain, beside the journal key; shown to the user | `lib/crypto/recovery_key.dart:10-25` |
| Household key | 32 random bytes | wrapped per member in `households/{hid}/keys/{uid}` | `lib/household/household_key.dart:11-34` |
| Invite code | 16 random bytes | shown as QR or text; never stored | `lib/household/household_key.dart:74-106` |

- **Key ids:** `base64url(SHA-256(label || key)[0..16])`, with `=` padding, so 24 characters. The rules check the
  length.
  - Journal key label: `penchant:v1:journal-key-id:` (`lib/crypto/key_service.dart:37-44`).
  - Household key label: `penchant:v1:household-key-id:` (`lib/household/household_key.dart:38`,
    `lib/household/household_key.dart:167-173`).
  - The same construction derives the invite id (`penchant:v1:household-invite-id:` over the code), a moved household's
    id (`penchant:v1:household-move-id:` over journal key bytes plus UTF-8 old hid), and two copy ids
    (`lib/household/household_key.dart:106`, `lib/household/household_key.dart:136-155`).
- **Wrap:** `wrapped` in `keys/{uid}` is the envelope sealing the 32-byte journal key under the recovery key with
  AES-128-GCM and the wrap AAD: 29 + 32 = 61 bytes (`lib/crypto/journal_key.dart:35-65`). Unwrapping checks that the
  plaintext is 32 bytes.
- **Recovery key text:**
  - The 16 key bytes plus the first 4 bytes of SHA-256(key), 20 bytes in all, written in Crockford base32
    (`0123456789ABCDEFGHJKMNPQRSTVWXYZ`).
  - That makes 32 characters, shown as 8 hyphen-joined groups of 4 (`lib/crypto/recovery_key.dart:6-37`,
    `lib/crypto/recovery_key.dart:114-151`).
  - Parsing upper-cases the input, maps I and L to 1 and O to 0, drops spaces and hyphens, and locates one mistyped
    character (`lib/crypto/recovery_key.dart:41-98`).
  - Invite codes use the same text form. The QR form adds the prefix `penchant-household:v1:`
    (`lib/household/household_key.dart:84-103`).
- **Keychain item** (`lib/crypto/key_store.dart:61-201`):
  - One generic-password item per uid.
  - Account (`kSecAttrAccount`): `penchant.journal-key.{uid}`.
  - Service (`kSecAttrService`): `flutter_secure_storage_service`. This is the plugin's default `accountName`, which it
    maps to the service (`flutter_secure_storage` 10.3.4 `apple_options.dart:89`; `flutter_secure_storage_darwin`
    0.3.2 `FlutterSecureStorageDarwinPlugin.swift:177`).
  - Value: UTF-8 JSON `{"v":1,"key":"<base64 32 bytes>","recovery":"<base64 16 bytes>"|null}`. A different `v` is
    refused.
  - First try: synchronizable (iCloud Keychain) with accessibility "after first unlock".
  - Fallback when the keychain refuses: this-device-only, accessibility "after first unlock this device only".
  - A read tries the synced item first, then the local one.
  - Saving a different key over an existing one throws (`KeyConflictException`).
  - On macOS the plugin defaults to the data-protection keychain (`macos_options.dart:24`). macOS declares one keychain
    access group for the app id (`macos/Runner/Release.entitlements:23-26`). iOS declares none
    (`ios/Runner/Runner.entitlements`), so the default access group applies (inferred).
  - A Swift app reads this item only if it keeps the same bundle id and team (inferred).

### 3.5 Key resolution

`KeyService.resolve` (`lib/crypto/key_service.dart:189-277`) works in this order:

1. **Keychain first.** A key there yields `KeyReady` at once, before the server is checked.
2. **Fetch from the server.** It reads `keys/{uid}` from the server, never the cache, with a 10-second wait.
   - A record matching the local `keyIDOf` means ready.
   - A different record, or a record with no local key, means `KeyNeedsRecovery`. The app keeps rechecking the keychain
     every 5 seconds and on resume, since iCloud Keychain may deliver the key late
     (`lib/crypto/key_wiring.dart:33-55`).
   - No record means publish: generate keys if none exist, **save to the keychain before the server**, then create the
     record in a transaction (`createIfAbsent`), so two devices keep one key (`lib/crypto/key_service.dart:76-89`,
     `lib/crypto/key_service.dart:284-305`).
   - No answer and no local key means `KeyUnknown`. Nothing can be created meanwhile.
3. **Unlock.** `unlock` unwraps with the typed recovery key and replaces any other local key
   (`lib/crypto/key_service.dart:319-344`).
4. **Start a new journal.** This deletes the keychain item and writes a new key and record. Documents sealed under the
   old key stay sealed and unreadable (`lib/crypto/key_service.dart:346-356`).

### 3.6 The `sealerProvider` null case

- **When it is null.** `sealerProvider` is null unless the key is `KeyReady` (`lib/data/sealed.dart:250-253`,
  `lib/crypto/key_wiring.dart:132-137`). E2EE is permanently on (`lib/crypto/e2ee_enabled.dart:3-6`).
- **Creates.** With no sealer, `canCreate` is false. Every create path checks it, because the rules refuse a create
  without `sealed` (`lib/writes/tracker_writes.dart:150-167`).
- **Updates.** Without a key, an update may change only plaintext:
  - a habit's `name`, `unit` and `category`, which is legal only on a legacy plaintext habit;
  - an entry's `quantity`, `amount`, `createdAt`, and legacy plaintext `triggers` (`lib/writes/tracker_writes.dart:225-243`,
    `lib/writes/tracker_writes.dart:356-390`).
- **Reads.** Sealed documents read as locked (`lib/data/sealed.dart:358-398`).

## 4. Versions and migrators

### 4.1 Stored version fields

| Field | Current | A reader of a higher value must | Source |
|---|---|---|---|
| Envelope byte 0 | 1 | refuse to open and treat the document as locked | `lib/crypto/sealer.dart:52`, `lib/crypto/sealer.dart:98-103` |
| `coachState` JSON `v` | 6 | show the state but never write it (`read_only`) | `lib/train/coach/coach_state.dart:22-29`, `lib/train/coach/coach_state.dart:927`, `lib/train/coach/store.dart:199` |
| Mood `vocab` | 1 | keep the value; vocabulary ids are permanent once sealed | `lib/mood/vocabulary.dart:3-7`, `lib/data/mood.dart:353` |
| File JSON `v` (meals, weigh-ins, kitchen items, food spend, dependents, coach messages, ticks, household food, bring-in, ticks ledger) | 1 | most readers ignore it; `Dependent.fromJson` returns null unless `v == 1` | `lib/train/kitchen/dependent.dart:369-370` |
| Backup format byte 8 | 2 | refuse as "newer format"; 1 still opens | `lib/backup/backup_file.dart:106-110`, `lib/backup/backup_file.dart:228-234` |
| `coachState.rev`, shelf `rev` | rises by 1 on each write | write `rev + 1` in a transaction; the rules refuse anything else | `firestore.rules:340-344`, `firestore.rules:662-666` |

### 4.2 Device-only versions

These never reach Firestore. A Swift client can start its own, but it inherits the meaning (inferred).

| Name | Value | What it is | Source |
|---|---|---|---|
| Keychain item `v` | 1 | format of the keychain JSON; any other value is refused | `lib/crypto/key_store.dart:89`, `lib/crypto/key_store.dart:208-213` |
| `insightsViewFormat` | 9 | sealed Insights report on the device; another value reads as absent | `lib/insights/report_codec.dart:28-30`, `lib/insights/report_codec.dart:61` |
| `healthReadTypesVersion` | 9 | the HealthKit read set last asked for, kept as `healthAskedVersion` in SharedPreferences | `lib/providers/insights_provider.dart:70-75` |
| Plaintext migration markers | `{uid} {appVersion}` | migration runs once per uid per app version | `lib/crypto/plaintext_migration.dart:38-60` |

### 4.3 Migrators

- **Plaintext to sealed** (`lib/crypto/plaintext_migrator.dart`):
  - It covers only `vices` and `activities`. The other collections are born sealed.
  - It waits for queued writes, then pages each owned collection from the server in document-id order, 500 at a time.
  - Each update seals the present content fields and deletes them in the same write. It stamps `updatedAt` on
    `activities`. It adds a guessed `category` to habits that lack one.
  - It skips documents that already have `sealed`. It leaves plaintext whose JSON would exceed 4094 bytes.
  - It reruns for each new app version, to catch plaintext an older build wrote on another device
    (`lib/crypto/plaintext_migration.dart:59-87`).
- **Category fill** (`lib/writes/category_migration.dart:41`, `lib/writes/tracker_writes.dart:269-281`):
  - It applies to plaintext habits with no `category`.
  - A transaction sets a guessed category only when the server copy still has none and is not sealed.
- **Policy.** A mandatory new field ships only with a migrator that fills existing records (CLAUDE.md, Hard rules,
  "Data shape stays compatible"). Optional fields need none.

### 4.4 Reseal behaviour per collection

A reseal can lose data.

| Collection | Keys the build does not know | Unknown enum values |
|---|---|---|
| `vices` | dropped: the reseal writes only known fields (`lib/writes/tracker_writes.dart:250-263`) | an unknown `category` is rewritten as `other`, and an unknown `unit` as `item` (`lib/data/category.dart:22`, `lib/data/unit.dart:22-27`) |
| `activities` | dropped: `ActivityContent.toMap` writes only known keys (`lib/data/activity_content.dart:89-99`) | an unknown `loggedVia` is dropped |
| `moods` | kept in `rest` (`lib/data/mood.dart:240-253`) | kept |
| `coachState` | not applicable: the build refuses to write a higher `v` | not applicable |
| `trainingProfiles` | dropped: the reseal writes from the model (`lib/data/training.dart:105`, inferred) | not checked |
| Restore | kept: the content passes through whole (`lib/backup/restore.dart:622-646`) | kept |

## 5. Units, amounts, prices and strength

- **Measure.**
  - A whole number is written as `quantity` alone.
  - A finer value is written as `amount`, with `quantity = max(1, ceil(amount))` (`lib/data/vice_activity.dart:11-18`).
  - Readers count `amount` only while `quantity` still equals that rounding. Otherwise `quantity` wins, because a build
    that knew nothing of `amount` edited it (`lib/data/vice_activity.dart:20-24`).
  - A missing `amount` reads as 1 in the rules (`firestore.rules:157-161`) and as null in the parser
    (`lib/data/json_fields.dart:24-25`).
- **Units.**
  - Preset units are stored by enum name (`lib/data/unit.dart:3-9`). The rules list the same names
    (`firestore.rules:50-52`).
  - A habit's own label replaces the preset words. Its singular form is used for a count of 1
    (`lib/data/unit.dart:30-49`).
- **Price.**
  - `costPerUnit` is per unit of measure in `currency`.
  - Spend is `measure × costPerUnit` (`lib/data/vice.dart:60-64`).
  - A cost with no currency shows as a plain number (`lib/data/vice.dart:49-50`).
  - Food shops keep `total` and `currency` inside their envelope (`lib/train/food/spend/food_spend.dart:62`).
- **Line.** `lineAmount` per `linePeriod`: a day, or the 7 days ending on the day (`lib/data/habit_line.dart:19-43`).
- **Strength.**
  - UK unit = 8 g of alcohol (`lib/data/habit_strength.dart:27-28`).
  - An alcohol strength needs `servingMl`. `standardDrink` also needs `drinkGrams`. `mg` carries `caffeineMg`
    (`lib/data/habit_strength.dart:58-83`).
  - An entry's own `abv` or `caffeineMg` wins over the habit's.
- **Lengths.** Every string bound counts UTF-16 code units, as Dart's `String.length` and the rules' `size()` do
  (`firestore.rules:43-47`, `lib/data/limits.dart:5`).

## 6. Days, times and stamps

- **Days.**
  - A local calendar day is stored as `yyyy-MM-dd` from the device's local date (`lib/data/day_note.dart:17-35`).
  - `parseDayKey` rejects dates that roll over, such as `2026-02-30`.
  - Day arithmetic uses the calendar constructor, never `Duration(days:)`, so days stay on local midnight across
    daylight saving changes (`lib/data/day.dart:1-14`).
- **Instants inside envelopes** are ints: UTC milliseconds since the epoch. Examples are `writtenAt`, `promptedAt`,
  `outcomeAt` and Train's instants (`lib/data/activity_content.dart:94`, `lib/data/training.dart:3-5`).
- **Time zones** are stored per record as IANA names (`zone`).
- **`createdAt` sources:**
  - Server time on create: `vices` and `dayNotes`.
  - Device clock: everything personal else.
  - Must equal `request.time`: `activities.updatedAt` and `dayNotes.updatedAt` when present (`firestore.rules:27-35`);
    household shelf, summary and settings `updatedAt`; invite `createdAt` (`firestore.rules:636`,
    `firestore.rules:659`, `firestore.rules:806`).
  - Any timestamp: `keys.createdAt` and household `createdAt`. The app sends server time for household `createdAt`
    (`lib/household/household_remote.dart:759-765`).
- **`updatedAt`.**
  - It is stamped only on `activities` and `dayNotes` (`lib/data/updated_at.dart:11`).
  - It is optional, so older documents lack it.
  - It serves the delta read `activities where ownerID == uid and updatedAt >= since`
    (`lib/providers/vice_activity_day_provider.dart:218-227`).
- **Pending writes.** A pending server timestamp reads as now. A missing timestamp reads as the epoch
  (`lib/data/json_fields.dart:29-36`).

## 7. Indexes and the queries they serve

Composite indexes in `firestore.indexes.json`. The emulators never enforce them (CLAUDE.md).

| Collection | Fields | Query served | Line |
|---|---|---|---|
| `vices` | `ownerID` ↑, `createdAt` ↓ | habit list (`lib/providers/vice_list_provider.dart:14`) | 4 |
| `activities` | `viceID` ↑, `ownerID` ↑, `createdAt` ↓ | one habit's history (`lib/providers/vice_activity_history_provider.dart:21-26`) | 18 |
| `activities` | `ownerID` ↑, `createdAt` ↓ | day and range windows (`lib/one_event/event_reads.dart:107-111`); also `monthlySummaries` (`functions/summary.js:39-41`) | 36 |
| `activities` | `ownerID` ↑, `updatedAt` ↑ | delta read (`lib/providers/vice_activity_day_provider.dart:222-225`) | 50 |
| `urges` | `ownerID` ↑, `createdAt` ↓ | windows (`lib/providers/urge_provider.dart:24-27`) | 64 |
| `moods` | `ownerID` ↑, `createdAt` ↓ | windows (`lib/providers/mood_provider.dart:34-37`) | 78 |
| `coachMessages` | `ownerID` ↑, `createdAt` ↓ | inbox (`lib/train/coach/store.dart:264`) | 92 |
| `mealPlans` | `ownerID` ↑, `createdAt` ↓ | plans since a week (`lib/train/kitchen/meal_plan_store.dart:116-117`) | 106 |
| `meals` | `ownerID` ↑, `createdAt` ↓ | food log (`lib/train/food/meal_store.dart:93-94`) | 120 |
| `trainingSessions` | `ownerID` ↑, `createdAt` ↓ | sessions since (`lib/providers/insights_streams_provider.dart:100-109`) | 134 |

- **Single-field indexes.** Every other query uses automatic single-field indexes:
  - equality on `ownerID`, optionally ordered by document id, for `dayNotes`, `checkIns`, `weighIns`, `foodSpend`,
    `kitchenItems`, `dependents`, `trainingProfiles`, export, deletion and migration (`lib/account/account.dart:493-499`);
  - `households where members array-contains uid` (`lib/household/household_remote.dart:322`);
  - `householdInvites where expiresAt < now` on the server.
- **Production drift.** Production holds 4 indexes that this file does not list (CLAUDE.md, Hard rules).

## 8. Backup file and restore

`docs/backup-format.md` describes the file. The code matches it on every point checked:
- magic and version (`lib/backup/backup_file.dart:106-110`);
- a 4-byte big-endian header length, with headers capped at 4096 (`lib/backup/backup_file.dart:115`,
  `lib/backup/backup_file.dart:204-212`);
- header keys `createdAt`, `uid`, `keyID`, `wrapped` and `bodyLength` (`lib/backup/backup_file.dart:153-161`);
- the body, a file envelope with the prefix as AAD (`lib/backup/backup_file.dart:162-166`);
- a trailing SHA-256 (`lib/backup/backup_file.dart:174-178`);
- the tagged values `$map`, `$timestamp` and `$bytes` (`lib/backup/backup_file.dart:405-448`).

In summary:

- **Layout.** `PNCHNTBK | 0x02 | u32 H | header JSON | body | SHA-256(all before)`.
- **Header.** It carries `createdAt` (ms), `uid`, `keyID` and `wrapped`, which are the exact values from `keys/{uid}`,
  plus `bodyLength`.
- **Body.** The journal key seals `{"collections": {...}, "households": [...]}`.
- **Documents.** Each document is stored exactly as the server held it, with its envelope still bound to the original
  path.
- **Exclusions.** `coachPhotos` is left out (`lib/account/account.dart:167-170`).
- **Opening order.** Opening checks magic, version, lengths, checksum, unwrap with the recovery key and `uid`,
  `keyIDOf == keyID`, then opens the body (`docs/backup-format.md:69-79`).

Restore rules (`lib/backup/restore.dart`):

- **Target account.** The account must be empty, or hold only an earlier run of the same plan; otherwise
  `AccountNotEmpty` (`lib/backup/restore.dart:899-914`). Restore never adopts the backup's key. It reseals each
  document under the signed-in account's key at its new path (`lib/backup/restore.dart:217-310`).
- **Write order.** Habits are written first, because `ownsVice` cannot see writes in the same batch
  (`lib/backup/restore.dart:1-21`).
- **Ids:**
  - a day note: `{newUid}_{day}`;
  - a training profile and the coach state: the new uid (`lib/backup/restore.dart:185-191`);
  - any other document: 20 characters, each `alphabet[digest[i] % 62]` with the alphabet `A-Z a-z 0-9`, over
    `SHA-256("penchant:v1:restore-id:{sourceUid}\n{collection}\n{oldId}\n{newUid}")` (`lib/backup/restore.dart:192-204`).
  - A tap's meal takes its id from collection `activities`, so it keeps matching its entry
    (`lib/backup/restore.dart:257-260`).
- **Rewritten fields:**
  - `viceID` is remapped. An entry or urge whose habit is missing is skipped.
  - `coachState` is restored at `rev 1`.
  - Inside content, the ids a mood, a meal and the coach state name are renamed the same way
    (`lib/backup/restore.dart:559-616`, `lib/backup/restore.dart:723-763`, `lib/backup/restore.dart:838-860`).
- **Skip reasons:** `earlierKey`, `habitMissing`, `noTime`, `badAmount`, `badDay` and `tooLong`
  (`lib/backup/restore.dart:91-111`).
- **Households:**
  - Restore unwraps the household key with the backup's journal key.
  - Kitchen items, plans and children land in the account's **own** collections.
  - Batches join the coach state's `foods`.
  - `settings` is left behind. Restore never rejoins a household (`lib/backup/restore.dart:338-430`,
    `lib/backup/restore.dart:452-470`).
- **Where the doc disagrees with the code:**
  - The doc gives the digest id for every document except day notes. The code also fixes training profiles and the
    coach state to the new uid, and derives tap meals' ids from `activities`.
  - The doc names only `households/kitchenItems` and `households/mealPlans` as the digest's household collections. The
    code uses `households/{shelf}` for children too (`lib/backup/restore.dart:394`).

## 9. Households

- **`households/{hid}`.**
  - The hid is a client auto-id (`lib/household/household_remote.dart:372`). After a move it is the moved-household id
    from §3.4.
  - Create: exactly `members` (equal to `[uid]`), `createdBy` (equal to the uid), `createdAt` and `keyID` (24
    characters) (`firestore.rules:596-603`). The same batch writes the creator's wrap
    (`lib/household/household_remote.dart:375-382`).
- **Join.** One batch does three things (`lib/household/household_remote.dart:453-466`, `firestore.rules:567-584`):
  - adds only the joiner (`arrayUnion`) and sets `joinedWith`, the invite id;
  - writes the joiner's wrap;
  - deletes the invite.

  The invite must belong to this household, be unexpired, and have been made by a current member. A household holds at
  most 2 members.
- **Leave.** A member deletes their own wrap and summary and removes only themselves (`firestore.rules:587-592`). The
  last member deletes the household instead (`firestore.rules:607`). Once one member remains, the app moves the
  household: it creates the moved household, reseals every document under a new key at the same ids, then deletes the
  old one (`lib/household/household_service.dart:528-560`).
- **Subcollections:**

| Path | Fields (create) | Update | Readers | Source |
|---|---|---|---|---|
| `keys/{uid}` | `wrapped` (61 bytes: the household key under the member's journal key), `createdAt` | same set | that member only | `firestore.rules:611-622` |
| `summaries/{uid}` | `sealed` (file envelope ≤ 4125 bytes), `createdAt`, `updatedAt == request.time` | `sealed`, `updatedAt` | every member; only its owner writes | `firestore.rules:626-645` |
| `kitchenItems/{id}` | `sealed` (≤ 4 KiB file), `rev == 1`, `createdAt`, `updatedAt == request.time` | `sealed`, `rev + 1`, `updatedAt` | members | `firestore.rules:651-667` |
| `dependents/{id}`, `batches/{id}` | the same, ≤ 16 KiB | the same | members | `firestore.rules:672-718` |
| `mealPlans/{yyyy-MM-dd}` | the same, ≤ 256 KiB; id is the Monday | the plan with `rev + 1`, **or** `ticks` alone with no `rev` change (last write wins) | members | `firestore.rules:726-753` |
| `settings/{food \| ticksApplied \| broughtIn}` | the same, ≤ 16 KiB; only these three ids | `rev + 1` | members | `firestore.rules:763-791` |

- **`householdInvites/{inviteId}`:**
  - The id is the invite id from §3.4.
  - Create: exactly `hid`, `sealedKey` (61 bytes), `createdBy`, `createdAt == request.time` and `expiresAt`, which is at
    most 24 hours ahead. The creator must be a member after the write (`firestore.rules:797-816`).
  - The app sets `expiresAt` to now + 23 h 50 min (`lib/household/household_service.dart:48`).
  - Any signed-in user may get an invite; nobody may list them.
- **Contents of the shelves** are file JSON: the household key seals personal kitchen-item, child, plan and saved-food
  JSON. `settings/food` holds `v`, `buying`, `budget`, `seeded` and `edited` (`lib/household/household_food.dart:42`).
  `broughtIn` holds `v` and `members` (`lib/household/household_bring_in.dart:127`). `ticksApplied` holds `v` and
  `ids` (`lib/household/household_ticks.dart:140`). The summary types are in `lib/household/household_summary.dart:70-178`.
- **Account deletion.** It first leaves every household, then deletes each owned collection and `keys/{uid}`
  (`lib/account/account.dart:449-466`). The server's orphan job does the same for vanished accounts
  (`functions/index.js:210-235`, `functions/cleanup.js:36-42`).

## 10. A Swift client is compatible when...

- [ ] It writes `sealed` as Firestore **bytes**, `quantity` and every `rev` as **integers**, and timestamps as
      **timestamps**.
- [ ] Every create carries exactly the rules' field set for its collection (§2), and `ownerID` equals the signed-in uid.
- [ ] Every update changes only the rules' updatable keys. It never touches `ownerID`, `viceID`, `day` or a fixed
      `createdAt`.
- [ ] It writes server time wherever the rules demand `request.time`: `updatedAt` on activities, day notes and every
      household document; invite `createdAt`.
- [ ] It seals with AES-GCM, a random 12-byte nonce and a 16-byte tag, as `0x01 | nonce | ciphertext | tag`. The AAD is
      exactly the context string from §3.2.
- [ ] Field envelopes hold a 2-byte length plus UTF-8 JSON padded to 64, 256, 1024 or 4096. File envelopes hold a
      4-byte length padded to a power of two of at least 4096, in exactly the collections of
      `lib/data/sealed.dart:194-203`.
- [ ] Sealed JSON writes whole numbers as JSON integers and instants as UTC-millisecond integers.
- [ ] It opens both shapes of every legacy document: plaintext habits and entries, no `archived`, a unit outside the
      enum, a long name, a zero or non-int quantity, no `amount`, no `updatedAt`.
- [ ] It treats any unopenable envelope as locked, never writes a locked document's content back, and never treats a
      failure as empty data.
- [ ] Where it reseals, it keeps keys and enum values it does not know, at least as well as moods do. Today's habit and
      entry writers drop them (§4.4).
- [ ] It never writes a `coachState` whose `v` is higher than it understands. It always writes `rev + 1` inside a
      transaction, as the household shelves also require.
- [ ] It reads the same keychain item: service `flutter_secure_storage_service`, account `penchant.journal-key.{uid}`,
      JSON `{v:1,key,recovery}`, synchronizable first, then this-device-only. This needs the same bundle id and team
      (inferred).
- [ ] It saves a new key to the keychain before `keys/{uid}`, creates the record in a transaction, and compares keys by
      `keyIDOf`.
- [ ] It parses and prints the recovery key exactly as `lib/crypto/recovery_key.dart` does, and unwraps with AAD
      `penchant:v1:journal-key-wrap:{uid}`.
- [ ] It looks documents up by an `ownerID` query, not a `get`, wherever the document may be missing.
- [ ] It writes a habit before any entry or urge that names it, never in the same batch, and keeps a batch under 20
      rule access calls.
- [ ] It builds day keys from the local date, does day arithmetic on calendar days, and uses `{uid}_{day}` for day notes.
- [ ] It writes `amount` only alongside `quantity = max(1, ceil(amount))`, and reads by the `measureOf` rule.
- [ ] Every query it adds is served by an entry in `firestore.indexes.json`.
- [ ] It reads and writes backup format 2 (and reads format 1) byte for byte, including the tagged values and the
      restore id derivation in the code, which differs from the doc in two places (§8).
- [ ] It follows the household protocol: wraps, invites, joins, leaves and moves exactly as the rules and §9 describe.
- [ ] It keeps `OWNED_COLLECTIONS` and the client's owned list identical whenever a collection is added.

## Open questions for the plan

1. No cross-language test vectors exist. The crypto tests round-trip but fix no bytes (`test/crypto/sealer_test.dart`,
   `test/crypto/recovery_key_test.dart`). Should known-answer vectors (envelope, wrap, `keyIDOf`, recovery-key text,
   restore id) be generated from the Dart code before Swift work starts?
2. Should the rebuild keep unknown keys on every reseal, given that today's habit and entry writers drop keys and
   rewrite unknown categories as `other`?
3. Will the Swift app keep the bundle id, team and keychain item layout, so existing devices find their journal key
   without the recovery key?
4. Some documents are plaintext legacy: vices, activities with plaintext triggers, and content too long to seal. Should
   they stay readable forever, or be sealed by a final migrator before the switch?
5. The rules and the clients disagree in small ways. `bornSealedCollections` misses `dependents`.
   `trainingProfileContentFields` misses six household keys. The backup doc's id rules differ from the code. Fix these
   first, or record them as the contract?
6. Do the 4 production indexes that `firestore.indexes.json` does not list serve any query a Swift client would make?
