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
TZ=Europe/London flutter test test/known_answers_readers_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_wire_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_parser_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_figures_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_session_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_search_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_body_load_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_body_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_kitchen_take_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_shopping_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
TZ=Europe/London flutter test test/known_answers_household_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
```

Without the define all four are skipped, so the normal suite writes nothing. The day vectors need the zone above,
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
| `18-reader-tolerance.json` | The nine readers `13` covers on the happy path, on legacy and malformed content: training profile, training session, coach state, coach messages, meals, dependents, meal plans, plan ticks and household summary. |
| `19-device-file-payloads.json` | The `chapter-names`, `call-it` and `letters` payloads as text, as written and malformed, with what each store's own load reads. |
| `20-figures.json` | The figure functions over five synthetic journals: ranges, bucket totals, moving average, total, average and peak, last 7 days, hour profile, weekday grid, trigger shares, measures, late days, the weekly review's usual and the daily series. |
| `21-coach-state-round-trip.json` | The coach state through a frozen build's rewrite: an 8-choice answer and an answer under an id the frozen bank does not know. |
| `22-money-fields.json` | The money-bearing fields, every amount invented: `foodSpend` (a shop), the weekly food budget, a meal plan's prices and currency, and the buying level and budget as the training profile carries them; then the spend figures: weekly totals, shops in another currency and what the coach is told. |
| `23-words-to-entries.json` | The deterministic half of words to entries: which habits may be named and by which number, the days a reading may use, the request sent, the device's check of a reply, and the coach's `log_habit` name check. See "Words to entries" below. |
| `24-app-group-snapshots.json` | The widgets' snapshot (`widgetSnapshot`) and the standing widget's (`standingSnapshot`) as the exact text the app stores in the App Group: no habits, window edges, whole and fractional amounts, twelve habits with one archived and one locked, names outside ASCII; the standing level's progress clamped at both ends and the top level. |
| `25-log-queue.json` | The widgets' and the Watch's log queue as the app reads it (`decodeQueuedLogs`), each refused entry, the `removeLogs` argument the app hands back, and `readyLogs` at a moment. |
| `26-live-to-watch.json` | Today's sessions (`liveTodayWire`), a start (`liveBeginWire`) and cues (`liveCueWire`) as the exact text the app hands the native side for the Watch. |
| `27-live-from-watch.json` | `liveEventFrom` over every kind the live channel forwards from the Watch, at and past each bound. |
| `28-watch-context.json` | Not Dart: `tools/known-answers-watch/generate.sh` compiles the frozen app's `ios/PenchantWatch/WatchModel.swift` beside `Packages/Wire`. What the frozen Watch reads from the context the rebuild's phone sends (new `caps`, `checkin`, `theme` keys beside `context` v1), the frozen Watch's log and undo (`at` in milliseconds), and what the frozen phone makes of the rebuild Watch's log and check-in answer. |
| `29-figure-registry.json` | The figure registry's Dart counterparts over two synthetic journals with prices, strengths and categories: range total, average and peak bucket, total in strength units (and entries without one), spend over the range and the last 7 days, hour profile, weekday grid, trigger shares, category totals, and the comparison line's two numbers (the reviewed week's total and the usual). The usual by now and the comparison band have no Dart counterpart. |
| `30-session-engine.json` | The session engine, each case under its `part`: `stepKind` over each session kind, place and target (band edges a hair under); `defaultBounds` for every step kind with and without cardio, pregnant and on a heart-rate medicine, own heart-rate targets, and rep texts and loads; `liveBounds` at three maximums and none, with the coach's bounds; the stop ceiling (`hrStopPct`, `stopBpmOf`, `bpmOfPct`); `playerSteps` over each distinct session of programme weeks 1, 8 and 16 with each step's live bounds at 190; `BoundsWatch` fed scripted steps, readings and sets; `BreachBook.answer`. See "Session engine and foods" below. |
| `31-foods.json` | Foods, each case under its `part`: `SaveFood.per100`; `checkNutrients(per100, weight: 100)`; `withFood`, `withoutFood` and `usedFood` at the 200-food and 80 KB limits; `Food.amountOf` and `nutrientsFor` in g, ml, servings and packs; `dayTotals` over stored meals; `nutritionFor` over sixteen intakes. |
| `32-note-search.json` | `lib/notes/note_search.dart`, each case under its `part`: `foldText` over case, diacritics, a combining mark, expansions (`ß`, `æ`), `İ`, curly apostrophes and astral text; `queryWords`, stop words dropped unless nothing else is left; `searchNotes` without meaning over two journals recorded once under `journals`, each result's key, tier, share and highlights as UTF-16 spans of the note text. No two notes share a time, so no order rests on the sort's handling of ties. |
| `33-body-load.json` | What's still in you, from `lib/body_load/`: `doseOf` per entry (its own strength else the habit's, and the entries with no amount), `LoadCurve` over one substance's joined doses from the earliest dose (fast, middle and slow, plus `pending` for alcohol; nothing before the first dose), every 15 minutes over the 24 hours around now, at the next bedtime (the generator's own: `nextBed`'s `addDays` drops the time, so after bed it gives midnight), and `clearAfter`; a what-if adds pretend doses; `BodyLoadCopy.amount`'s rounding. Made by `test/known_answers_body_load_test.dart` on macOS; Linux's `exp` can differ in the last bit, so the reverse test allows one part in 10^12 for this file while the Swift tests compare it exactly. |
| `34-eating-clock.json` | When you eat, from `lib/train/food/clock/eating_clock.dart`: `wrapMinutes`, `circularMean`, `circularMedian` and `circularSd` over fixed minutes; `EatingClock.of` over seven synthetic food logs (under ten counted days, today left out, weekends later and the same, meals after midnight, gaps, one-meal days, meals with no time, a settled tap, night shifts across midnight, and nine weeks so the changes are compared), each day's minutes, the usual figures, the changes, the weekend spread and the counts. Made by `test/known_answers_body_test.dart`. The app puts a meal before 04:00 on the day before and the rebuild before 05:00, so no meal falls from 04:00 to 04:59. The spreads come from `Random(34)`, which the rebuild cannot replay: it pins each value and count, and the interval by its properties. The reverse test allows one part in 10^12 (`sin`, `cos`, `atan2`, `log`). |
| `35-weight-trend.json` | The Weight page, from `lib/train/body/body_fat.dart` and `weight_trend.dart`: `navyBodyFat` for men and women, missing sites, a waist under the neck and results outside 2 to 60; `weightSeries` and `weightTrend` over weigh-ins and Health days (a Health day on a weigh-in's day left out, Health values out of bounds, noon across both clock changes, Health alone). Made by `test/known_answers_body_test.dart`; one part in 10^12 in the reverse test (`exp`). |
| `36-shopping.json` | The shopping list, from `lib/train/kitchen/shopping.dart`, `shopping_ticks.dart` and `lib/train/food/spend/receipt_reading.dart`: `shoppingList` over one plan and kitchens on days before, inside and after its week (each line's key, need, have, held words, price, tick amount and words, then covered, the days and both share texts), `amountWords`, `kitchenWithPending` then `kitchenBeforeTicks` under one week's ticks, `tickInto` and `untickedItem`, and `readReceipt`. Numbers in en_GB, the clock fixed. Made by `test/known_answers_shopping_test.dart`. |
| `37-kitchen-take.json` | Taking food out of the kitchen, from `lib/train/kitchen/kitchen_take.dart`: `takeFrom` (part, all by amount, within 1e-9 of all, all of it, an opened item with a use-by); `recipeTakes` over one kitchen, its `uses` in the order Dart made them (same name and unit, soonest use-by with none last, then fridge, cupboard, freezer, then oldest, then id) and its `gaps` (missing, kept, short; spoonfuls skipped; lines of one name and measure added), with a cap of two items, a leftover and an empty kitchen; `putBack` (gone, untouched since, changed or moved since, another unit or no amount now); and `tonightOf`'s use-first (today to two days on, soonest then name, at most three). Made by `test/known_answers_kitchen_take_test.dart`. |
| `39-household-ids.json` | Bringing a kitchen into a household, from `lib/household/household_bring_in.dart`: `kitchenItemKey` (`sameName` with a plural `s` folded unless `ss` or three letters or fewer, then the unit); `HouseholdBroughtIn` (`settings/broughtIn`) read from good and bad JSON, `adding` past its cap of 16, adding a member twice, and `onlyOf`; copied and brought-in ids over real-shaped inputs (05 pins the functions). Made by `test/known_answers_household_test.dart`. |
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

## Session engine and foods (`30`, `31`)

Made by `test/known_answers_session_test.dart` from `lib/train/bounds.dart`, `bounds_watch.dart`,
`player/session_run.dart` (`playerSteps`), `player/breach_flow.dart` (`BreachBook`), `food/food.dart`,
`food/nutrients.dart`, `food/meal.dart`, `coach/actions.dart` (`SaveFood`) and `nutrition.dart`. No key, no
`Random`, no clock. Each file is one `cases` list; a case's `part` says which function it pins.

- A block is given only by the fields the bounds read: `seconds`, `sets`, `reps`, `restSeconds`, `kg`, `variant`,
  `target` (`type`, `low`, `high`) and the coach's `bounds`, which Swift passes as `coach:`.
- A `watch` case is a script: each event has `op` (`enter`, `began`, `pause`, `resume`, `rangeMoved`, `reading`,
  `setDone`, `setDoneAt`, `loosen`, `retract`, `watchStop`) and `atMs`, milliseconds from the start, with the
  breach it made (`outsideMs` is how long the heart rate had stayed outside) and the count after it. `loosen` and
  `retract` name a breach in `of`, by its index among those the script made. `boundsAtEnd` is the step's bounds as judged
  at the end, widened by each carry on.
- `recovery-over-its-high-end` is today's answer, a breach. The rebuild changes it on purpose: over a recovery
  step's high end holds the rest on instead (`watch-and-system.md`, "Live heart-rate bounds").
- `deviceAnswers` lists the device's own answer to each breach of one session in turn: verdict, rest seconds and
  the words.
- `lists` cases give the saved foods as stored (`Food.toJson`) and the names kept, in order. The 80 KB case counts
  each food's bytes as `jsonEncode` writes them.
- A `guide` case records the intake as `IntakeState.toJson`, the profile's weight and birth year, and the whole
  guide. Every answer was given at 09:00 on 2025-11-20 and the guide is made at noon on 2026-01-05, in
  `Europe/London`. The frozen guide takes its weight from the caller (the latest weigh-in, else the profile's), so
  no case gives a `body.weight` answer: the rebuild's `body.currentKg()` reads that answer too
  (`food-and-household.md`).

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
generator writes to a temporary folder; `19` holds its payloads as text and is remade whole. A new file here fails the test until it is given a check. That second part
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

## Readers, figures and the coach state (`18` to `22`)

Made by `test/known_answers_readers_test.dart`. No key, no `Random`: every input is recorded beside its output.

**Inputs are exact text.** A reader case records `inputJson`, the text the reader is handed once the envelope is
opened (`18`), or the device file's payload (`19`: `payloadJson`, `payloadB64` where it is not UTF-8, or `absent`).
Decode that text; never rebuild it. Several branches turn on `is int`, so `1990.0` and `1990` read differently, and
a Swift decoder that reads `1990.0` as an integer fails those cases. `parsed` is the model the Dart reader makes,
written back with its own `toJson` (`trainingProfileContent` and `SessionLogContent.toMap` as in `13`), or `null`
where the reader refuses the whole document.

**How `18` is made.** From one valid document per reader, every value by path (slash-separated; a list's first
element is `/0`) is removed, set to `null`, set to the wrong type (a number as text, text as `7`, a bool as text, a
list as `{}`, a map as `[]`), and an integer written as a float. Text is also empty, blank and padded; a list empty and
with `42` after its elements. String fields with a bound get the bound and one past it in UTF-16 units, each also
ending in an astral character, plus a newline, a tab and a zero-width joiner. Then one case with unknown keys, and
hand-written cases for each reader's own branches: the profile's legacy screen fields (`gate`, `pacingFrom`,
`pacingSeen`), `startWeek` clamping, each range's edges, a negative `screenedAt` (read; `instantIn` refuses one), the
coach state from non-JSON, an array and `null`, `v` past this build, lists of unreadable records, intake ids in and out
of `intakeIdPattern`; a child's version and caps (that reader refuses the whole child on any bad field); a plan's caps;
ticks' 80-character line keys; a summary's uses. Case names say the input; `parsed` is what Dart gives, whatever the
name suggests (a meal plan's `why` with a zero-width joiner reads, for one). Plan prices, the currency, the food
budget and the buying level are in `22`.

**Figures (`20`).** Journals are habits and entries at local wall-clock times in November to February, today
`2026-02-20`. Only the 365-day range reaches back past a daylight-saving change, and no entry does. Each records
`measures` (`measureOf` per entry), `lateDays` (`lateDayOf` of its time) and `countedDays` (`HabitUse.day`, the
calendar day for a caught-up entry). Then, for ranges of 7, 30 and 90 days by day and 30, 90 and 365 days by week:
`usageRange` (a 90-day weekly range is 84 days), `hourProfileStart` (at most 90 days back), `bucketTotals`,
`movingAverage` at `effectiveWindow(defaultWindow(step))`, `usageStats`, `lastSevenDaysTotal`, `hourProfile`,
`weekdayHours` and `triggerShares`. Then `buildWeeklyReview` for `reviewWeek(today)`: each habit's week totals, oldest
first, and `usual`, the mean of the four weeks before over the weeks it existed for or has entries in (`null` for a
habit new that week); the hours, busiest three, triggers, tags and own words. Then `DailyHabitSeries`: first and last
use, and the day and late-day totals of the last 14 days. Doubles are Dart's: sum in the same order (entries as
listed, buckets oldest first) and the values match exactly; compare within 1e-12 if the order differs.

Figures the plan names that have no Dart function, so the plan specifies them and these files do not: `usualByNow`,
`plainComparison` and its bands and words, the labelled descriptions (busiest weekday and hour exist as
`weekdayHours.busiestDay` and `hourProfile.busiestStart`, and trigger shares as `triggerShares`, but not the
description's floors, slices or words), group (category) totals, and urge counts by outcome ("4 urges this week, 3
passed"; `urgeCounts` in `lib/data/urge.dart` counts urges per bucket with no outcome, and is not pinned here). A
search of `lib/` for `byNow`, `by now` and `Usually` finds only the weekly review page's label, which rounds `usual`
to one decimal ("Usually 3.5 items a week") and says "New in the last four weeks" when it is `null`. No function in
`lib/data/`, `lib/trends/` or `lib/insights/` totals habits by category.

**The coach state's round trip (`21`).** As `FirestoreCoachStore.update` rewrites it: `decodeState`; refused
(`read_only`) when not `writable`; else `rev` + 1 and `v` set to this build's 6, then `encodeState`. Then again on
its own output, which changes only `rev`. An 8-choice answer under `kit.more` and a 3-choice answer under `kit.gymKit`
(an id no frozen bank asks) both survive. A 9-choice answer is cut to its first 8; an id outside `intakeIdPattern`
and an unknown top-level key are dropped. A `v` 5 state is written as `v` 6; a `v` 7 state reads but the rewrite is
refused.

**Money (`22`).** Every amount is invented (a shop of 12.34, a budget of 123.45); none is anyone's spending, so they may
sit in a tracked file. The readers go through the same case maker as `18`: `foodSpend` (`FoodSpend.fromJson`; the total
is kept to two places and refused outside 0.01 to 10000, a shop name and note are cut, never refused), `foodBudget`
(`FoodBudget.read`; refused outside 1 to 10000), `mealPlanPrices` (a stored plan with prices and a currency; a price
outside 0 to 500, an unknown key, over 60 prices or a bad currency refuses the whole plan) and `trainingProfileMoney`
(a few cases: the profile with `buying` and `foodBudget`, which the cut list removes from the new app but the Swift
reader must still carry through `rest`; an unknown level or out-of-bounds budget reads as absent). The `spend figures`
cases record the shops (id, instant, total, currency), `today` and the results: `spendWeeks` (five Monday weeks, the
last holding today, across the October clock change), `otherCurrencyShops`, `coachSpendJson` with and without a budget
and `spendNewestFirst`. A shop is in the week of its local Monday: one at 23:59 on a Sunday and one at midnight on the
Monday fall in different weeks. Totals are summed in pence.

## Phone, Watch and widgets (`23` to `26`)

Made by `test/known_answers_wire_test.dart` from the Dart that writes or reads each shape today. No key, no `Random`,
no clock. Inputs are recorded beside the outputs; times are in January (no daylight-saving change), local wall-clock
`yyyy-MM-ddTHH:mm:ss`, instants UTC epoch milliseconds. Each written shape records `text`, the exact string Dart hands
the native side (stored in the App Group as is, or decoded there at once), its `utf8Bytes`, and `value`, the text
decoded. Read `text`, not `value`, where the number's form matters: Dart writes a double that is whole as `2.0` and
an int as `2`, and a snapshot's `week` mixes both (`[0,0,0.5,3,3,2.0,2.0]`). The Swift readers decode either as
`Double`.

Where each shape crosses (all keys in the App Group `group.com.screendead.penchant`, `8N575942RT.com.screendead.penchant`
on the Mac):

| Shape | Written by | Read by | Pinned in |
| --- | --- | --- | --- |
| Widgets' snapshot, key `widgets.snapshot`, `version` 1 | Dart `widgetSnapshot`, stored by `WidgetBridge.swift` `save` | `Snapshot.swift` (widgets, controls, intents); `WatchLink.swift` builds the Watch's context from it | `23` |
| Standing, key `train.standing`, `version` 1 | Dart `standingSnapshot`, stored by `WorkoutChannel.swift` `standing` | `TrainCues.swift` `TrainStanding` | `23` |
| Log queue | Swift `LogQueue` (`JSONEncoder` of `[QueuedLog]`) | Dart `decodeQueuedLogs`; Dart hands back `removeLogs` | `24` |
| Today's sessions, key `watch.train`, context key `train` | Dart `liveTodayWire` | `TrainModel.swift` `TrainToday(data:)` | `25` |
| `LiveMessage` `begin`, `cue` | Dart `liveBeginWire`, `liveCueWire` | `TrainModel.swift` `LiveMessage(data:)` | `25` |
| Events `s`, `v`, `c`, `stop`, `e`, `fail` | `LiveWorkoutChannel.swift`: `v`, `c`, `stop` and `e` as the Watch sent them, `s` and `fail` its own | Dart `liveEventFrom` | `26` |
| `WatchContext`, context key `context` | Swift `WatchContext.build` in `WatchLink.swift` | `WatchModel.swift` on the Watch | not pinned (below) |
| `WatchMessage` (`transferUserInfo`) | Watch, `WatchModel.swift` | `WatchMessage(dictionary:)` in `WatchLink.swift` | not pinned (below) |

**Swift-only shapes.** `WatchContext` and `WatchMessage` never pass through Dart, so these files do not pin them.
As `ios/PenchantWatch/WatchModel.swift` reads today:

- `WatchContext` is `JSONEncoder` output carried as `Data` under the application-context key `context`: `version`
  (1), `uid` (absent or null when signed out), `day` (`yyyy-MM-dd`), `habits` (each `id`, `name`, `unitOne`,
  `unitOther`, `slot` as `Int`, `style` as text, `today` as `Double`) and `received` (up to 60 Watch log ids). The
  Watch drops a context whose `version` is not 1 or that fails to decode. `WatchContext.build` takes the snapshot's
  `top` (else its first 8 habits), today's column, the queue's logs not yet counted and the ledger of written ones,
  and never shows a total under 0.
- `WatchMessage` is a dictionary, not JSON: `op` (`log` or `undo`), `id` (20 ASCII letters or digits), `uid` and
  `viceID` (1 to 128 characters; `viceID` without `/`), `at` (a `Double` of epoch milliseconds, over 0). Anything
  else is refused whole. A log becomes a `QueuedLog` with `via` `watch`.

`tools/watch-model.test.sh` checks those Swift paths on the Mac against `test/train_live_fixture.json` (one of each
Train shape, which the Dart test reads too). No workflow runs it.

**Fixed widths.** Swift's `Int` is 32 bits on an `arm64_32` Watch. What could pass 2^31: a cue's `n` (epoch
milliseconds, `Int64` in `TrainCue`; one case is 2^53 − 1), and every epoch-millisecond time, which the Swift side
holds as `Double` (`QueuedLog.createdAt`, `TrainStanding.next.at`, `WatchMessage.at`). The rest are small `Int`s:
`slot`, `entries30`, `weekEntries`, `minutes`, `at` (0 to 1439), `stop`, `max`, bpm, seconds.

**Half a surrogate pair (a finding).** `liveTodayWire` and `liveBeginWire` cut a title over 80 UTF-16 units to 79 and
an ellipsis with `substring`, which can keep the high half of an astral character. Dart writes it as the escape
`\ud83d`; Foundation's `JSONDecoder` refuses the whole document ("Missing low code point in surrogate pair", checked
with `swiftc` on this case). So today a session whose title has an emoji at units 78 and 79 empties the Watch's list
(`LiveWorkoutChannel.publish` stores nothing) and makes a start from the phone fail. The case `split` in `25` records
it with `loneSurrogate: true` and no `value`, since a decoded value holding it would make the file unreadable to
Swift. The rebuild's cut should fall on a character boundary; the vector stays as the frozen app's behaviour.

`26` records what the app makes of each event: `null` where `liveEventFrom` refuses it, else the event's fields
(`startedAtMs`, a sample's `atMs`, bpm and kcal, a command's kind and bpm, a summary's whole seconds). A bpm counts
from 30 to 240, rounded; an id from 1 to 128 UTF-16 units; a time must be over 0. The Watch's `m` (mark) is sounded by
the channel and never reaches Dart.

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

## Words to entries (`23`)

Made by `test/known_answers_parser_test.dart`. No key, no `Random`, no clock: every input is recorded beside its
output.

**No Dart words parser exists.** Say it sends the sentence to Claude (`functions/entry_reader.js`), and the device
only checks the reply (`lib/say_it/entry_reader.dart`). The coach's `log_habit` is also Claude's reading. So the
plan's deterministic phone-tier parser (`coach-brain.md` 3.1 to 3.3, `logging-and-inputs.md` section 6) is new in
Swift, and no file here gives a sentence's parsed result. What `23` pins is the part every reading must pass,
whichever reader made it:

- `habits`: `entryHabits`. Unarchived, opened, named habits are numbered from 1 by creation time, then by id. There
  are at most 50.
- `days`: `entryDays`. Now mode gives yesterday and today. Days mode gives the picked days as midnights, sorted, with
  duplicates and future days removed. Cases cross both clock changes.
- `requests`: `entryRequest`. Names are cut to 60 UTF-16 units and unit words to 40. A custom unit with no singular
  uses the plural as its singular (`"unit_one": "pieces"`).
- `cases`: `checkEntries` over replies written by hand to stand in for Claude's. Each reply is recorded as the
  exact JSON text, since `2` and `2.0` read differently. The first ten cases are `functions/entry_reader_fixture.json`,
  which the server and device tests already share. Each kept entry gives:
  - its habit number;
  - its amount, with `amountIsInt` (an integral double becomes an int);
  - its local time and UTC instant;
  - its note and its tags.
  `dropped` adds the server's count, when it is a positive int, to the entries refused here.

  A refused entry is dropped whole. A bad tag is dropped alone. A missing `note` or `tags` drops the entry. Notes
  and quotes must be exact substrings, case included, and note length counts UTF-16 units. A time in the current
  minute is kept; the next minute is refused. 01:30 on 29 March 2026 does not exist, and Dart reads it as 02:30
  BST. On 25 October, 01:30 happens twice; `atMs` records which one Dart took.
- `habitRefusals`: `habitRefusal`. It compares names with Dart's `toLowerCase`, with no trimming and no plural
  folding: `Straße` does not match `STRASSE`.

**The reading rules today are a prompt, not code.** Today's reading rules for amounts are in the `COMMON_RULES`
and `MODE_RULES` of `functions/entry_reader.js`:

- A container that is not the habit's unit gives no entry ("a bottle of wine" for a habit in glasses).
- A number, "a" or "one" gives that many.
- "A couple" is 2 and "a few" is 3.
- A range gives its lower number.
- A vague word ("some", "loads of") gives no entry.
- The name alone gives 1.

These are the closest thing to a grammar the app has, but no test pins them: Claude follows them.

**Where the plan differs from the Dart, for the Swift port to apply on purpose.** Each was checked against the code
named.

| Today (Dart or server) | Plan | Where |
| --- | --- | --- |
| No device parser: Claude reads every sentence. | The deterministic parser is the phone tier, and Claude is asked only when it cannot read the words. | `coach-brain.md` 3.1 |
| "A couple" is read as 2 (prompt). | "A couple" asks. | `logging-and-inputs.md` 6 |
| Now mode allows yesterday and today. Catch up allows up to 7 picked days within 14. | Day words reach up to 14 days back in one sentence. | `entryDays`, `EntryLimits`; `logging-and-inputs.md` 6 |
| An unknown habit is dropped and counted. The coach refuses `unknown_habit`. | The card offers "Add a habit: gum?". The router sends unresolved names on as `notRoutine`. | `checkEntries`, `habitRefusal`; `logging-and-inputs.md` 6, `coach-brain.md` 3.3 rule 3 |
| Two habits with one name: Say it numbers them apart. The coach refuses `same_name`. | Two matches are `clarify`, with chips. | `habitRefusal`; `coach-brain.md` 3.3 rule 3 |
| Amounts and times are not checked against the words. Only notes and tag quotes must appear in the text. | Every amount and time in the result must appear in the words. | `_checked`; `coach-brain.md` 3.3 rule 4 |
| A hard cap: 10 entries in now mode and 40 in days mode. The rest are dropped. | More than three entries, an earlier day or an unusual amount takes the confirm card. A multi-day card writes in chunks of 20 access calls. | `EntryLimits.maxEntries`; `coach-brain.md` 3.3, `logging-and-inputs.md` 6 |
| An amount over 1000 is refused, and there is no far-above-usual check on this path. | Far above usual becomes `needsConfirm`, not a refusal. | `EntryLimits.maxAmount`; `coach-kit-and-actions.md` (`entry.log`) |
| Undo, "make that 3", lookups, navigation and plan moves are not read from words on the device. | All of these are phone-tier kinds. | `coach-brain.md` 3.2 |

## Not here yet

- Sentence-to-parse vectors for the phone-tier parser: no Dart produces them (see "Words to entries").

- Spend statistics beyond the weekly totals (the plan's section 12 spend families).
- `batches`, personal and household. Cooked batches are on the approved cut list.
- `coachPhotos`. Meal and fridge photos are cut. A label photo the phone cannot read still goes to the coach, and
  today every photo sent with a message is stored here, so this may still be needed.
- The reverse direction's other half: Swift-written envelopes in `fixtures/swift/` for a Dart test to open.
- Statistics (`insights-and-models.md` section 12): the heavy-day test, Call it scores, chapters and the query
  registry, and the figures over the section's full set of about 40 fixture journals (`20` has five). 
- Nested readers in `18` below the top level beyond one malformed case each: `KitLoads`, `SessionSnapshot`,
  `SetLog`, `SessionHeart`, `SessionFeedback`, `BreachRecord`, `StepMark`, the coach state's record types
  (`AuthoredWeek`, `MemoryNote`, `LedgerEntry`, medals, verdicts and the rest), `ChildAllergyEntry`, `LadderStep`,
  `MainMilk`, `PlanDay` beyond its fields' paths, `ShopTick`, `PendingKitchen`, and the summary's diet, targets and
  cooking.
- The breach panel's flow (`BreachFlow`: the "Wrong number? Fix it" seconds, the coach's wait, why the device
  answered) and `SessionEngine` as a whole. `30` pins the parts they are built from.
- Training: `planHeadline` (no Dart function of that name was found),
  medals and the rewards report, owed sessions as `rewardsReport` lists them, and the two-client close under `rev`
  (that one needs the Swift closer). Readiness at its thresholds: the cases here show each
  signal tripping, not the last value that passes.
