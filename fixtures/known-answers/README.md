# Known-answer vectors

These files pin the bytes the Flutter app writes and reads. The Swift rebuild must match them exactly. The real
Dart code makes them: `test/known_answers_test.dart` calls `Sealer`, `JournalKey`, `RecoveryKey`, `keyIDOf`, the
household key functions, `BackupFile`, `restoredID`, the day functions, `measureOf`, the limit checks,
`TrackerWrites` and the model parsers, and the chapter-names, call-it and letters stores. Nothing in
`lib/` was changed to make them.

## Regenerate

```bash
TZ=Europe/London flutter test test/known_answers_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_training_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
```

Without the define both are skipped, so the normal suite writes nothing. The day vectors need the zone above,
and the test stops if the zone is wrong.

Every key comes from a seeded `Random`. No real key is in these files. `Sealer` draws its nonce from
`Random.secure`, which cannot be seeded. So the generator hands `Sealer` an AES-GCM that swaps in a nonce from a
seeded generator. The envelope layout is still `Sealer`'s own. As a result every byte is the same on every run: two
runs gave identical files. A diff after regenerating means the Dart code changed, or Dart's seeded `Random` did
with a Flutter pin bump.

AES-GCM here is Dart's (`package:cryptography`), not CryptoKit, because `flutter test` has no CryptoKit. Both
implement the same standard.

## Byte fields

Bytes are standard base64 in fields ending `B64`. An envelope case records:

- `keyB64`
- `context` (the associated data as text) and `aadB64`
- `paddedB64`: the exact plaintext that was encrypted, length prefix and zero padding included
- `nonceB64`: bytes 1 to 12 of the envelope
- `envelopeB64`

Field cases also record `jsonB64`. Do not re-encode the JSON: key order and escaping can differ, so start from the
recorded bytes. Before writing a case, the generator seals `paddedB64` with plain AES-GCM under the recorded key,
nonce and associated data. It checks the result equals `envelopeB64`, so each case holds enough to seal again.

## What each file pins

| File | Pins |
| --- | --- |
| `01-field-envelope.json` | `sealFields`: JSON of 2, 62, 63, 254, 255, 1022, 1023 and 4094 bytes. Stored sizes 93, 285, 1053 and 4125. Non-ASCII and astral text. 4095 bytes refused. |
| `02-file-envelope.json` | `sealFile`: payloads of 0, 1, 4092, 4093, 8188, 8189 and 65,532 bytes (byte `i` is `i mod 256`). |
| `03-refusals.json` | The failure name for each refusal: 28 bytes, version byte 2, one flipped bit in the nonce, ciphertext or tag, the wrong context, the wrong key, a JSON array, and a field or file length prefix past its bucket. |
| `04-contexts.json` | One envelope for each associated-data row: personal field and file, personal ticks, household shelf document, household ticks, household summary, journal key wrap, household key wrap, invite's sealed key, and device files `chapter-names`, `call-it`, `experiment` and `letters`. The backup body row is in `09`. |
| `05-key-ids.json` | Journal key id, household key id, invite id, moved-household id, copied-document id and brought-in id, each from fixed counting bytes. |
| `06-wraps.json` | Journal key under the recovery key (61 bytes), household key under the journal key, and the invite's sealed key. Each also shows the failure for another uid or household. A 31-byte key is refused. |
| `07-recovery-key-text.json` | Ten keys as text. Parsing lower case, no hyphens, spaces, I, L (lower case) and O. A changed checksum character, one wrong character (located), two wrong (not located), a bad character, a short text. The household QR prefix. |
| `08-restore-ids.json` | `restoredID` for each owned collection and each `households/{shelf}`, and a tap's meal taking its entry's id. Day note, training profile and coach state ids are fixed by the rules. |
| `09-backup-files.json` | A whole format 2 file with one household, and a format 1 file. Each has its recovery key, header and opened tree. Then: truncated, one byte longer, bad checksum, body changed with a new checksum, wrong key, version 3, and a header over 4096 bytes. |
| `10-envelope-numbers.json` | `3`, `3.0` and `1e2` inside a field envelope, and the Dart type each opens as. |
| `10-stored-documents.json` | One stored document each for `vices`, `activities`, `dayNotes`, `urges`, `checkIns` and `moods`, written by the real `TrackerWrites` and sealed with a seeded key, with the model the Dart parser makes from it. Then legacy forms: a plaintext habit with no `archived` and an unknown unit, a plaintext entry, and quantity `0`, `2.0` and `"3"`. |
| `11-days-and-measures.json` | Day keys across both daylight-saving changes and a year end, in `Europe/London`. `2026-02-30` rejected. `measureOf` and `storedMeasure`. UTF-16 bounds for names, unit labels, notes and triggers. |
| `12-device-files.json` | The `chapter-names`, `call-it` and `letters` device files, written by their real stores to a temporary folder and read back from disk. Each records the payload and what the store's own load gives back. |
| `14-training-programme.json` | `weekSessions` for every programme week, for no kit and walking and for dumbbells and running, each session with `snapshotOf`; `isLighterWeek`, `isDailyWeek` and `snacksPerDay`. |
| `15-training-replay.json` | `trainState`, the next 7 days of `upcoming`, `checkInVerdict` per log and `awaitingNextDayCheck`, over synthetic profiles and logs: start weeks 1 and 4 and none, other weekdays and time, clean weeks, skips, a missing session, hard and drained check-ins, a restamped `weekSetAt`. |
| `16-training-readiness.json` | `readinessFrom` (level and reasons) for sleep, alcohol with and without a weight, heart rate variability and resting heart rate over a 14-day baseline; `applyReadiness` on weeks 3 and 9 at each level. |
| `17-training-ledger.json` | `closeDays` over the table plan from week 1, with `missCostFor` the intake and `entryStatus` over logs: nothing logged, kept, partial and made up, a let-go intake, a second close that continues the first, and a close on the day it was made. |
| `13-more-stored-documents.json` | One stored document each for `trainingProfiles`, `trainingSessions`, `coachState`, `coachMessages`, `meals`, `weighIns`, `kitchenItems`, `dependents` and `mealPlans`, and a plan's ticks. Then the household shelves `kitchenItems`, `dependents`, `mealPlans` and `settings`, the household ticks and a member's summary. Each written by its real store, with the model the Dart parser makes. |

`BackupFile.write` writes only format 2. The generator builds the format 1 file from the same public pieces: version
byte 1, no `households` key. The vector says so. `BackupFile.open` accepts it.

The opened tree uses `BackupFile.encodeFields`' tags: `$timestamp` `[seconds, nanoseconds]`, `$bytes` base64, and
`$map`.

## Training (`14` to `17`)

Made by `test/known_answers_training_test.dart` from `lib/train/programme.dart`, `plan.dart`, `readiness.dart`
and `rewards/ledger_engine.dart`. No key, no `Random` and no clock: every time is passed in. Inputs are recorded
beside the outputs as plain JSON: days as `yyyy-MM-dd`, times as local `yyyy-MM-ddTHH:mm`, in January 2026, so no
case crosses a daylight-saving change. Instants a model's own `toJson` writes (a ledger entry's `closedAt`) are
epoch milliseconds; in `Europe/London` in January those equal UTC. A log the cases make is every session `upcoming` served that week, logged on
its day at 18:00. Case names say what the input is; the outputs are what the Dart engine gives, whatever the name
expects. Plans and ledger entries are written with their own `toJson` (`snapshotOf(plan).toJson()`,
`LedgerEntry.toJson`).

## Coach reply checks

The four `functions/*_fixture.json` files already pin the reply checks, and both sides run them today: the server in
`functions/*.test.js` and the phone in `test/` (`coach_talk_fixture.json`: `train_coach_apply_test`,
`train_coach_turn_test`, the food, child-food and household coach tests; `analyst_fixture.json`:
`investigation_test`; `entry_reader_fixture.json`: `entry_reader_test`; `letter_fixture.json`:
`letter_checks_test`). The Swift tests read those four files where they are; nothing is copied here. The new
`coachTurn` checks (`coach-brain.md` section 7: the reply length rule, no link in prose, numerals and quotes only
from what was sent, the consent area, `needs_update` for an action outside `caps`) have no fixture yet. They arrive
with `actions.fixture.json` and the new callable.

## Checked both ways

`test/known_answers_reverse_test.dart` runs in the normal suite and writes nothing. It opens every envelope in these
files with the real `Sealer`, compares the plaintext and padding, and seals it again under the recorded nonce to the
same bytes; checks every refusal's failure; and opens every backup file with `BackupFile.open`. Then it makes each
set again in memory with the generators and compares it whole with its file, which covers the ids, the recovery key
text, the days, the training sets and every parsed model. `12-device-files.json` is only opened, since its
generator writes to a temporary folder. A new file here fails the test until it is given a check. That second part
also fails when Dart's seeded `Random` changes with a Flutter pin bump: then regenerate and say why in the commit.

## Stored documents

`TrackerWrites` runs against a stand-in Firestore that only records what each `set` was handed. The server's
timestamp is a fixed time in these files, and a `DateTime` is stored as a timestamp, as Firestore does. A generated
id is `generated-1`. `stored` uses the backup tags above. `parsed` lists the model's own fields; a timestamp is
`[seconds, nanoseconds]`. Each sealed case is an envelope case too, so it can be opened and sealed again. The legacy
cases have no envelope: no build writes them now, so they are written by hand in the old shape.

What the Dart parser does with the legacy forms: no `archived` reads as `false`. The unknown unit `spoonful` reads as
`item`. Quantity `2.0` reads as `2` and `"3"` as `3`. Quantity `0` stays `0`.

### More stored documents (`13`)

The same stand-in runs these stores: `TrackerWrites`, `FirestoreCoachStore`, the meal, weigh-in, kitchen, child and
meal plan stores, the household kitchen, child and meal plan stores over the real `FirestoreHouseholdRemote`, and
`HouseholdSummaryWrites`. The stand-in runs a transaction once, at once. A household is opened from a seeded key; it
is not created or joined. `parsed` is the model the reader makes, written back with its own `toJson`
(`trainingProfileContent` for a profile, `SessionLogContent.toMap` for a session).

Which envelope each uses:

- Field envelope, under the journal key: `trainingProfiles`, `trainingSessions`, `coachMessages`.
- File envelope, under the journal key: `coachState`, `meals`, `weighIns`, `kitchenItems`, `dependents`,
  `mealPlans`, and a plan's `ticks` field.
- File envelope, under the household key: every household shelf, the household `ticks` field and the summary.

Each case records `envelope` (`field` or `file`) and `field` (`sealed` or `ticks`). A file case records
`payloadB64`, a field case `jsonB64`. The context is the document's path, except a plan's ticks
(`mealPlans/{id}/ticks`, or the household path plus `/ticks`) and a summary (`households/{hid}/summaries/{uid}`).

The `settings/broughtIn` case is written through the real `HouseholdRemote.change` and household sealing, with the
same body the end of `bringInOwnShelves` seals. That function stamps a new document's `createdAt` with
`DateTime.now()`, not the clock, so running it whole would change the file on every run.

## Device files

Chapter names are kept. The approved cut list removes naming a chapter, but the cutover moves saved names into
`dateMarkers`, so the handover still reads the file. The experiment file is not here: experiments are cut, and the
handover no longer carries them. `04-contexts.json` keeps its stand-in payloads, because it pins the context strings.

## What the Swift tests must do

For each envelope case:

1. Open `envelopeB64` with the key and associated data. Compare the plaintext bytes.
2. Seal `paddedB64` again with the recorded nonce. Compare every byte with `envelopeB64`.

For each refusal, check the Swift failure matches the recorded one. Dart has a fourth failure, `badPlaintext`: the
envelope opens, but the padded plaintext inside is not well formed. Swift must refuse those cases too and treat them
as locked.

Open each backup file with its recovery key and compare the opened tree. Each also records the body's plaintext
(`bodyPayloadB64`, padded in `bodyPaddedB64`) and the length of the prefix that is its associated data
(`bodyAadLength`), so the body can be compared and sealed again like any envelope. Then check each id, text and day case
against the recorded output.

## Not here yet

- `foodSpend`. It is kept ("Log a shop" and the weekly total); only the buying level and the budget are cut. A shop
  holds an amount of money, so it is left for a call on what goes in a tracked file.
- `batches`, personal and household. Cooked batches are on the approved cut list.
- `coachPhotos`. Meal and fridge photos are cut. A label photo the phone cannot read still goes to the coach, and
  today every photo sent with a message is stored here, so this may still be needed.
- The reverse direction's other half: Swift-written envelopes in `fixtures/swift/` for a Dart test to open.
- Statistics (`insights-and-models.md` section 12): the figure functions, usual and usual by now, plain comparison
  lines, labelled descriptions, the heavy-day test and Call it scores, over the fixture journals of that section.
- Training: `planHeadline` (no Dart function of that name was found),
  medals and the rewards report, owed sessions as `rewardsReport` lists them, and the two-client close under `rev`
  (that one needs the Swift closer). The `CoachState` round trip of `training.md` section 2 (an 8-choice answer
  and an unknown question id surviving a frozen rewrite). Readiness at its thresholds: the cases here show each
  signal tripping, not the last value that passes.
