# Server contract a Swift client must keep

Inventory of the server side the current app calls or depends on, taken from code at the worktree's `master`.
Paths are repo-relative, cited as `path:line`. "Inferred" marks anything not read directly from code or tests.
Where a doc disagrees with the code, the code wins and the gap is noted.

## 1. Shape of the server

- One Cloud Functions codebase, `functions/`, Node 22, firebase-functions v2 (`functions/package.json`,
  `firebase.json`). Pinned: `@anthropic-ai/sdk` 1.8.0, `firebase-admin` 14.5.0, `firebase-functions` 7.4.0.
- Eight callables (`onCall`) and two scheduled jobs (`onSchedule`), all in region `europe-west2`
  (`functions/index.js:27`). The app calls that region (`lib/account/claude_access.dart:30`).
- No HTTP endpoints, no Firestore triggers, no Auth triggers (none in `functions/index.js`).
- The model is reached by Anthropic workload identity federation, no API key in production
  (`functions/index.js:278-328`). Four string params must be set; while any is empty every callable answers
  `failed-precondition` "This is not set up yet." (`functions/index.js:313-314`, `:375-380`).
- A key client under a spend meter exists only under the functions emulator with a key in the environment
  (`functions/index.js:298-302`, `functions/uat_spend.js`). Never loaded in production.

## 2. What every callable does, in order

From `functions/index.js:330-542`.

| Step | Code | Failure the client sees |
| --- | --- | --- |
| App Check token required (outside the emulator) | `enforceAppCheck: process.env.FUNCTIONS_EMULATOR !== 'true'` (`:337`) | Firebase rejects before the handler. `docs/architecture/server.md:21` says `unauthenticated` (not checked in code here). |
| Signed in | `if (!request.auth)` in each handler | `unauthenticated` |
| Verified caller | `requireVerified` → `verifiedCaller` (`:395-400`, `functions/caller.js:8-21`) | `permission-denied` "Verify an email address to use this." |
| Input valid | each module's `validInput` / `validNote` / `validLabels` / `validFigures` | `invalid-argument` |
| Model configured | `configuredClient` (`:375-391`) | `failed-precondition` |
| Daily cap | `takeCap` (`:402-407`) | `resource-exhausted` "Enough for today." |
| Model call and checks | module function; never throws, returns a `reason` code | `reason` other than `ok` in a normal response |

Shared options (`:330-338`): `maxInstances: 2`, `timeoutSeconds: 15`, `memory: 256MiB`, one service account.
Per-callable overrides are in the table in section 3.

### verifiedCaller (`functions/caller.js:8-21`)

- Refuses `firebase.sign_in_provider === 'anonymous'` (guest).
- Accepts `email_verified === true`, or any `apple.com` entry in `token.firebase.identities`.
- The comment explains why Apple counts on its own: an email-and-password account that links Apple keeps its own
  unverified address (`functions/caller.js:4-7`).
- Device mirror: `claudeAllowedProvider` (`lib/account/claude_access.dart:18-27`): `emailVerified` or
  `signsInWithApple(user)`, and not `Account.isGuest`.
- Device retry: on `permission-denied` the client refreshes the ID token once and calls again, since a token minted
  before verification still says `email_verified: false` (`lib/account/claude_access.dart:34-65`).

### Daily caps (`functions/note_reader.js:246-265`)

- `DailyCap` is an in-memory `Map` per function instance, keyed by uid, cleared when the UTC date changes.
- So a cap is approximate: each of up to two instances counts alone and a cold start forgets
  (`docs/architecture/server.md:29-31` says the same). Nothing is stored in Firestore.

## 3. The callables

Request and response field names are what the server reads and returns. "Device" is the Dart file that calls it
and its wait (`callClaude(name, timeout, data)`, `lib/account/claude_access.dart:41`; the client adds 10 s on top,
`:52`).

| Callable | Model | Cap per uid per UTC day | Server timeout / memory | Device caller, wait |
| --- | --- | --- | --- | --- |
| `readNote` | `claude-haiku-5-5` (`functions/note_reader.js:5`) | 60 (`:8`) | 15 s / 256 MiB | `lib/notes/note_reader.dart:65`, 10 s (`:92`) |
| `tidyTags` | `claude-haiku-5-5` (`functions/tag_tidy.js:6`) | 10 (`:10`) | 30 s (`functions/index.js:435`) | `lib/notes/tag_tidy.dart:143`, 35 s (`:155`) |
| `writeWeekly` | `claude-sonnet-5-5` (`functions/weekly_words.js:5`) | 10 (`functions/index.js:342`) | 15 s | `lib/insights/weekly_words.dart:360`, 15 s (`:372`) |
| `coachTalk` | `claude-sonnet-5-5`, or `claude-opus-5-5` for plan turns (`functions/coach_talk.js:24-25`, `:2203-2206`) | 60 (`:30`) | 360 s / 1 GiB (`functions/index.js:354`, `:464`) | `lib/train/coach/talk.dart:226`, wait per turn kind |
| `askJournal` | `claude-sonnet-5-5`, or `claude-haiku-5-5` if chosen (`functions/ask_journal.js:12-13`, `:118`) | 60 (`functions/index.js:341`) | 60 s (`:482`) | `lib/ask/ask_journal.dart:59`, 65 s (`:96`); also Siri (`lib/ask/ask_from_siri.dart`) |
| `writeLetter` | `claude-opus-5-5` (`functions/letter.js:12`) | 3 (`functions/index.js:343`) | 220 s / 512 MiB (`:369`) | `lib/letter/letter_writer.dart:32`, 240 s (`:54`) |
| `investigate` | `claude-opus-5-5` (`functions/analyst.js:17`) | 5 investigations and 40 steps (`functions/index.js:357-358`) | 120 s / 512 MiB (`:372`) | `lib/analyst/analyst_setting.dart:77`, 130 s (`:87`) |
| `readEntries` | `claude-haiku-5-5` (`functions/entry_reader.js:6`) | `now` 60, `days` 10 (`:12`) | 50 s (`functions/index.js:532`) | `lib/say_it/entry_reader.dart:337`, 55 s (`:296`) |

Every callable's response carries a `reason` string: `ok`, or why not (`refusal`, `max_tokens`, `unparsable`,
`api_error`, plus per-module codes below). A non-`ok` reason is a normal response, not an error.

### readNote

- Request: `note` (string, 1 to 2000 UTF-16 units, not blank; `functions/note_reader.js:160-165`), optional
  `question: true` (`:227-229`).
- Response: `{tags, reason}`, plus `question` when asked (`functions/index.js:428`). Each tag is a leaf path of the
  starter tree with a quote copied from the note, at most 4 (`functions/note_reader.js:7`, `:168-191`). `question`
  is `{question, quote}` or null (`:141-155`).
- Logged: `reason`, tag count, dropped count; with a question, whether one came and the drop reason before any colon
  (`functions/index.js:422-427`).

### tidyTags

- Request: `labels`, 2 to 200 distinct strings of 1 to 60 units, no line break (`functions/tag_tidy.js:57-67`).
- Response: `{suggestions, reason}`; each suggestion `{from[], path, label}`, `path ''` for a merge, `label ''` for a
  mapping onto a starter tag (`functions/tag_tidy.js:30-55`).
- Logged: `reason`, label count, suggestion count, dropped (`functions/index.js:443`).

### writeWeekly

- Request (`functions/weekly_words.js:82-135`): `entries`, `ownWords` (digit strings); `habits[]` named only as
  placeholders `Habit A`, `Habit B`, … with `unitOne`, `unitOther`, `total`, `entries`, `days`, `usual` (or null),
  and `change` plus `direction` (`more`/`fewer`/`same`) exactly when `usual` is set; `hours[]` (≤3) of
  `{from, to, entries}` as `HH:00`; `tags[]` (≤5) of `{path, entries}`; optional `newFindings`, `stoppedFindings`
  (≤3 lines of ≤300) and `otherFindings`. Every number is a string of ASCII digits as the device formatted it.
  Tag labels come from `functions/note_tags.js`, never the request.
- Response: `{text, reason}`; `empty` is an extra reason (`:232`).
- Logged: `reason` only (`functions/index.js:457`).

### askJournal

- Request (`functions/ask_journal.js:228-252`): `question` (1–300), `today` (`YYYY-MM-DD`), `weekday` (must match),
  `habits[]` (1–100) of `{id 1–1000 unique, name ≤60, unit ≤20, unit_one ≤20, archived}`, optional `history[]`
  (≤5) of `{question, answer}`.
- Response: `{answer, reason}`. `answer` is `{kind, reason, cards}` checked by `validAnswer` (`:200-213`) against
  `functions/ask_query_schema.json`: kind `answer` / `needs_insights` / `cannot_answer`; reason `none` /
  `not_about_journal` / `unknown_habit` / `not_supported` / `unclear`; 1–3 cards of `{title, explain, sql, chart}`.
- The SQL runs on the device, never on the server (`functions/ask_journal.js:257-258` comment; `lib/ask/`).
- Logged: `reason` only (`functions/index.js:490`).

### investigate (Analyst)

- Request (`functions/analyst.js:86-102`): Ask's `question`, `today`, `weekday`, `habits` (no history) and
  `rounds[]` (≤5) of `{queries, results}`; each result `{refused: <name>}` or `{columns ≤20, rows ≤50, truncated}`,
  cells null or text ≤200, each result ≤8192 chars as JSON; whole request ≤150,000 chars (`:23-24`).
- Response: `{step, reason}`; `step` is `{kind, queries, finding}`; extra reasons `no_finding`, `checks`
  (`:311-344`).
- Caps: every call takes a step (40); a call with no rounds also takes an investigation (5)
  (`functions/index.js:519-520`).
- Logged: `reason`, step number, query count, the check's `why` before any colon (`functions/index.js:522-525`).
- Limits are shared through `functions/analyst_fixture.json` `limits` (`functions/analyst.js:14-18`;
  `lib/analyst/investigation.dart:10-19`). Not a discrepancy: the device cuts results to 8000 chars and the server
  allows 8192 for escaping differences (`functions/analyst.js:21-23`).

### writeLetter

- Request (`functions/letter.js:138-…`): `period {from, to, months, shortened}`, `entries[]` (≤5000) of
  `{date, time, habit, amount, unit, tags, urge?}`, `dayNotes[]` (≤200), `figures {habits, months, notes, tags}`;
  whole ≤200,000 chars (`:16-26`). Habit names and note text are sent in plain text.
- Response: `{letter, reason}`; extra reasons `sections`, `too_few_sections` (`:338-378`).
- Logged: `reason` and the withheld passages' reasons before any colon (`functions/index.js:505`).

### readEntries (Say it)

- Request (`functions/entry_reader.js:63-90`): `mode` `now`/`days`; `text` (≤500 / ≤2000); `now` as
  `YYYY-MM-DDTHH:MM`; `dates[]` (≤2 / ≤7) of `{date, weekday}`, rising, none after today; `habits[]` (1–50) of
  `{id 1–50, name ≤60, unit ≤40, unit_one ≤40}`.
- Response: `{entries, dropped, reason}`; each entry `{habit, amount, date, time, note, tags}` (`:22`). Nothing is
  written on the server.
- Logged: mode, `reason`, entry count, dropped (`functions/index.js:540`).

### coachTalk

- Request schema: `REQUEST` (`functions/coach_talk.js:980-…`), a closed schema where any unknown key refuses the
  whole request (`:614-615`). Top-level keys: `v` (must be 1), `caps`, `triggers`, `retryOf`, `text`,
  `checkInTopic`, `now`, `profile`, `intake`, `memory`, `plan`, `logs`, `ledger`, `stats`, `records`, `meals`,
  `chat`, `refused`, `applied`, `commitments`, `workouts`, `menu`, `health`, `findings`, `mood`, `calendar`,
  `block`, `habits`, `live`, `food`, `album`, `photos`, `again`, `body`, `kitchen`, `household`, `dependents`,
  `spend`.
- Triggers: `message`, `afterSession`, `weekStart`, `verdictDue`, `quiet`, `checkIn`, `intakeDone`, `retry`,
  `breach` (`:602-604`).
- Size: ≤200,000 chars excluding photo bytes (`:60`, `:1456`). Photos: ≤6, base64 JPEG checked by `isJpeg`
  (`:61`, `:1346`, `:1389-1393`).
- Response (`functions/index.js:474-476`): `{reason: 'ok', reply: {message, actions}, cost}`, or
  `{reason: 'photos', want, cost}` (the server asks the device for photo bytes it lacks; `coach_talk.js:2564`),
  or `{reason}` alone. Failure reasons: `api_error`, `timeout`, `empty`, `max_tokens`, `no_decide`, `refusal`,
  `shape`. `cost` is a number in US dollars computed from token usage (`:2445-2456`).
- Actions the reply may carry (tool calls checked on the server, then applied on the device): `set_week`,
  `adjust_dose`, `ask_intake`, `commit`, `decide`, `log_habit`, `save_food`, `schedule_check_in`, `set_block`,
  `suggest_purchase`, `weekly_verdict`, `commend`, `cooked`, `credit_workout`, `end_session`, `fix_meal`, `forget`,
  `kitchen_add`, `kitchen_set`, `kitchen_use`, `log_meal`, `log_weight`, `mark_stale`, `move_session`,
  `note_photo`, `notify`, `record_retest`, `remember`, `save_batch`, `set_meal_plan`, `skip_session`,
  `swap_exercise`, `write_off_owed` (from `action(...)` calls in `functions/coach_talk.js`). The reply message may
  not hold a link (`LINK`, `:621`, `:2161`).
- Budgets: 110 s a turn, 90 s with photos, 330 s / 310 s for a week of meals, 25 s and 2 calls for a breach turn;
  at most 5 model calls and 3 web searches (`:43-61`, `:165-166`). Web search is a server tool (`:544`).
- Logged (`logFields`, `:2419-2441`): triggers, reason, model, call and search counts, guides opened, action types,
  refused count, booleans for which data was present, child and photo counts, and on `api_error` its status and
  error code. Never the uid, request, reply or search queries (`functions/index.js:461-463`).

#### The caps array

- Device sends `caps` from `requestCaps`: `train2` to `train11` (`lib/train/coach/turn.dart:41-53`) and `v` from
  `requestVersion = 1` (`:38`).
- Server gates (`functions/coach/brief.js:30-54`, `functions/coach_talk.js:157`, `:1574-1576`):

| Cap | Lets the server accept or send | Dependency in code |
| --- | --- | --- |
| `train2` | loads (`kg`), bounds, moves, `hrStop`, `decide`, sessions over 150 min, steps over 7200 s | none |
| `train3` | photos and food (`food`, `album`, `photos`, `again`) | none |
| `train4` | meals logged since the coach last spoke | needs `train3` |
| `train5` | creatine (`creatineG`) | needs `train4` |
| `train6` | weigh-ins (`body`), dated answers | none |
| `train7` | kitchen, week's meals, food spend | none |
| `train8` | buying level, budget, prices, household turns | needs `train7` |
| `train9` | children (`dependents`) | needs `train8` |
| `train10` | cooked batch (`save_batch`) | needs `train9` and `train4` |
| `train11` | daily mood (`mood`) | none |

  The meanings come from `docs/architecture/training.md:626-630`, which matches the gates in code.
- Without a cap, a request carrying that cap's data is refused as `invalid-argument` (`functions/coach_talk.js:1469-1476`),
  and a model action needing it is refused to the model as `needs_update` (`:1582`, `:1712`, `:1979`), with a hint
  telling it to leave the field out or tell the person to update (`:2280-2338`).

## 4. Fixtures and the device checks that mirror them

Each fixture is read by both a `functions/*.test.js` and a Dart test, so the server's checks and the device's run
the same cases.

| Fixture | Server side | Device side | Dart test |
| --- | --- | --- | --- |
| `functions/coach_talk_fixture.json` (57 `cases` of `{name, reply, expect, actions}`, plus per-cap requests `train3`…`train11`, `childFood`, `noPlan`, `mealItems`, `mealPlanAsks`) | `functions/coach_talk.test.js` | `lib/train/coach/apply.dart`, `actions.dart`, `session_spec.dart`, `lib/train/bounds.dart`, `lib/train/food/nutrients.dart`, `lib/train/kitchen/plan_check.dart`, `child_food.dart` | `test/train_coach_apply_test.dart:23`, `test/train_coach_turn_test.dart:40`, `test/train_food_test.dart:48`, `test/one_event_test.dart:43`, `test/train_child_food_test.dart:14`, `test/household/household_coach_test.dart:239` |
| `functions/analyst_fixture.json` (`limits`, `causalTerms`, `input`, 28 cases) | `functions/analyst.js:14-18`, `analyst.test.js` | `lib/analyst/investigation.dart` | `test/investigation_test.dart:20` |
| `functions/entry_reader_fixture.json` (10 cases, `invalidInputs`) | `entry_reader.test.js` | `lib/say_it/entry_reader.dart` | `test/entry_reader_test.dart:22` |
| `functions/letter_fixture.json` (`terms`, `numberWords`, `payload`, 19 cases) | `letter.test.js` | `lib/letter/letter_checks.dart`, `letter_payload.dart` | `test/letter_checks_test.dart:10` |

Other shared sources, not fixtures:

- `functions/ask_query_schema.json`: read by `ask_journal.js:9` and `analyst.js:11`; device side
  `lib/ask/ask_answer.dart`, tested in `test/ask_answer_test.dart`.
- `functions/note_tags.js`: a copy of `lib/data/trigger_tree.dart`; `functions/note_reader.test.js:27` reads the Dart
  file and fails when they differ.
- `functions/cleanup.js:16-34` `OWNED_COLLECTIONS` must equal `Account.ownedCollections`
  (`lib/account/account.dart:147`); `test/restore_test.dart` checks it (per `CLAUDE.md`; not opened here).
- `test/train_live_fixture.json` is device-only (live workout between phone and Watch), not a server contract
  (`test/train_live_workout_test.dart:13-17`).
- `readNote`, `tidyTags` and `writeWeekly` have no fixture; their device limits sit in `lib/data/limits.dart`,
  `lib/notes/tag_tidy.dart` and `lib/insights/weekly_words.dart`, which name the server file they follow.

## 5. Scheduled functions

### monthlySummaries (`functions/index.js:86-98`)

- `0 3 1 * *` UTC, retry once, 540 s, 512 MiB.
- Reads `vices` as `ownerID` only (`:33-47`), then each owner's `activities` in the last 90 days, selecting
  `viceID`, `quantity`, `createdAt`, on the (`ownerID`, `createdAt` desc) index, at most 40 pages
  (`functions/summary.js:37-52`).
- Writes `summaries/{uid}` = `{computedAt, windowDays: 90, vices: summarise(rows)}` (`functions/index.js:65-69`);
  deletes summaries of uids owning no vice (`:73-81`). Logs user and removed counts; warns with the uid when truncated
  (`:64`, `:83`). Note: this is the one log line in `functions/` that carries a uid.
- Rules: owner reads, nobody writes (`firestore.rules:818-823`). Device reads it for typical amounts
  (`docs/architecture/server.md:55-63`).
- Depends on `quantity`, `viceID`, `createdAt`, `ownerID` staying plaintext on `activities` (sealing keeps them
  plaintext, per `CLAUDE.md`).

### dailyOrphanCleanup (`functions/index.js:258-276`)

- `30 4 * * *` UTC, retry once, 540 s, 512 MiB.
- Dry run while `DELETE_ORPHANED_DATA = false` (`:102`). Finds data of uids missing from Auth (guests that
  Firebase's anonymous clean-up removed after 30 days, `:258-259`), across `OWNED_COLLECTIONS`, `keys`,
  `summaries` and household `members` (`:179-184`).
- A uid is deleted only after two runs at least 20 h apart both miss it (`functions/cleanup.js:9`). State lives in
  `cleanup/state` (`functions/index.js:175`), which the rules close to clients (`firestore.rules:827-829`).
- Also deletes expired `householdInvites` (`functions/index.js:240-253`).

## 6. App Check

- Server: enforced on every callable outside the emulator (`functions/index.js:337`). Not applied to Firestore by
  anything in this repo (inferred: no Firestore enforcement setting is in code; it would be a console setting).
- Device (`lib/firebase_init.dart:109-117`, `:195`): App Attest with DeviceCheck fallback on iPhone, DeviceCheck
  only on the Mac (a Mac build has no App Attest entitlement). Emulator builds skip App Check (`:219`).
- A Swift client must ship an App Check provider registered for the same Firebase app, or every callable fails.

## 7. Auth providers

From `lib/account/account.dart`:

| Provider | Use | Code |
| --- | --- | --- |
| Email and password | sign in, create (sends verification), password reset, reauthenticate | `:181`, `:211-213`, `:247-248`, `:255-261` |
| Sign in with Apple | sign in, or link to the current account; scopes `email`, `name` | `:186-198` |
| Anonymous (guest) | start without an account; can be upgraded by linking email (`linkWithCredential`) or Apple | `:222`, `:234-238`, `:198` |

- Guest = `isAnonymous` (`:226`). Guests cannot use any callable (section 2).
- Account deletion is client-side: owned documents, then `keys/{uid}`, then `user.delete()` (`:420-479`, `:530`).
  No callable deletes data. Guest data left behind is the cleanup job's concern.
- Both platforms use bundle `com.screendead.penchant` on one Firebase iOS app registration (`CLAUDE.md`). A Mac build
  needs the Keychain Sharing entitlement for Firebase Auth to keep the user (`CLAUDE.md`, Commands).

## 8. Deploy order and constraints

- Functions deploy from CI on push to `master` only while `DEPLOY_FUNCTIONS` is `true`
  (`.github/workflows/functions.yml:44`, `:88`). Rules and indexes deploy from CI only (`CLAUDE.md`, Hard rules).
- **Server before client for any new request field.** The coach's schema refuses unknown keys
  (`functions/coach_talk.js:614-615`), and the other modules rebuild input from known keys only (each
  `validInput` comment). Inferred: a client that sends a new key before the server knows it gets `invalid-argument`
  from `coachTalk`; the other callables drop the key silently. `CLAUDE.md` states the rule as "the function deploys
  before the app".
- **Old clients keep working** because new server behaviour is gated on `caps`; removing a cap's gate or changing a
  response shape would break installed builds (inferred from section 3).
- Removing a function or region needs the production copy deleted by hand first; CI's deploy will not delete one
  (`docs/architecture/server.md:84-85`).
- Region is fixed in two places: `functions/index.js:27` and `lib/account/claude_access.dart:30`. Builds calling
  another region get no answer (`docs/architecture/server.md:83-84`).
- Client timeouts must exceed the callable's: each server timeout above sits inside the device's wait.
- The rules and indexes the scheduled jobs rely on (the `activities` (`ownerID`, `createdAt` desc) index; `summaries`
  and `cleanup` rules) must stay.

## 9. Doc versus code

- `docs/architecture/server.md` matches the code on every count checked here (callables, caps, timeouts, memory,
  schedules, region).
- `docs/architecture/training.md:626-630` lists the ten caps in the same order and meaning as code.
- The App Check failure code (`unauthenticated`) comes from `server.md:21`; nothing in this repo's code shows it.

## 10. What stays fixed for any client, and what is free to change

Fixed while the current server and installed builds remain:

- Callable names, region `europe-west2`, and each request's field names, types and bounds (section 3).
- Response shapes and `reason` codes, since old builds parse them.
- `coachTalk`'s `v: 1`, the `caps` names `train2`–`train11` and their meanings; a client must send the caps for
  the data it sends.
- Action names and argument shapes in the coach's reply, which the device must check and apply as the fixtures say.
- The fixtures' cases: a new client's checks must pass `functions/*_fixture.json` as the Dart tests do now.
- Auth: Firebase Auth with email, Apple and anonymous; the verified-caller rule; App Check on callables.
- `summaries/{uid}` shape `{computedAt, windowDays, vices}` and the plaintext fields the monthly job reads.
- `OWNED_COLLECTIONS` must match the client's list of owned collections.
- The starter tag tree in `functions/note_tags.js` must match the client's tree.

Free to change (server-side only, or client-only):

- Models, prompts, budgets, caps' numbers and timeouts (server-only; installed clients only see `resource-exhausted`
  or a timeout).
- How the client builds a request (Dart today) as long as the result fits the schema.
- Client-side UI around each feature; the server holds no UI state.
- Adding a new callable or a new cap (`train12` and up), deployed before the client that uses it.
- Moving `DailyCap` to durable storage, or enabling cleanup deletes; neither changes the wire contract.

## Open questions for the plan

1. Will the Swift client keep calling these eight callables as they are, or will the broadened coach need one new
   callable (or new caps on `coachTalk`) for app-wide conversation?
2. Should the Swift client send all of `train2`–`train11` from day one, or start with a smaller set and let the
   server's `needs_update` path cover the rest?
3. Rich UI in coach replies (links, buttons) conflicts with today's rule that a reply message holds no link
   (`functions/coach_talk.js:2161`). Is that rule kept, with links expressed as actions instead?
4. Do the Dart-side mirrors of the fixtures get rewritten in Swift, with the same JSON fixtures as the shared test
   source?
5. Does the in-memory daily cap stay approximate, or should a rebuild make it durable?
6. How long must the Flutter builds keep working alongside a Swift build, which fixes how long every response shape
   above stays frozen?
