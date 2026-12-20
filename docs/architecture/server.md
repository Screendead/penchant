# Server side (Cloud Functions)

`functions/index.js` holds two scheduled functions and the frozen app's eight callables, plus the Swift app's
`coachTurn`, `coachLong` and `eraseAllowance`, plain CommonJS on Node 22,
firebase-functions v2.

## Callables

| Callable | Feature | Doc |
| --- | --- | --- |
| `readNote` | Note reader, Follow-up question | `claude-features.md` |
| `tidyTags` | Tidy my tags | `claude-features.md` |
| `writeWeekly` | Weekly review in words | `claude-features.md` |
| `writeLetter` | Letter | `claude-features.md` |
| `readEntries` | Say it to log, now and earlier days | `claude-features.md` |
| `askJournal` | Ask your journal | `ask-and-analyst.md` |
| `investigate` | Analyst | `ask-and-analyst.md` |
| `coachTalk` | Train's coach | `training.md` |

The Swift app's `coachTurn` and `coachLong` are below (coachTurn and coachLong); the frozen app calls neither.

Every frozen callable:

- requires sign-in and a valid App Check token: `unauthenticated` without (`enforceAppCheck`,
  https://firebase.google.com/docs/app-check/cloud-functions);
- refuses a guest or unverified account with `permission-denied` before its cap and any model call
  (`requireVerified` over `verifiedCaller` in `functions/caller.js`): it needs a true `email_verified` claim, or an
  `apple.com` entry in the token's `firebase.identities`, since an email account that links Apple keeps its own
  unverified address while Firebase counts every Apple ID's email as verified (firebase.google.com/docs/auth/users);
- answers `failed-precondition` until the Anthropic workload identity federation is configured (`configuredClient`;
  repository variables that `functions.yml` writes to `functions/.env.screendead-vice-tracker` at deploy);
- takes one from its own `DailyCap` (`functions/note_reader.js`): a count per uid held in memory per instance,
  cleared when the UTC date changes. A cap is therefore approximate (each of up to two instances counts alone, and a
  cold start forgets) and resets at midnight UTC. Over the cap it logs `daily_cap` and refuses.

They share `maxInstances: 2`, 15 s, 256 MiB and the `note-reader@` service account, except: `tidyTags` 30 s;
`readEntries` 50 s; `askJournal` 60 s; `investigate` 120 s and 512 MiB (one step, inside the app's 130 s wait);
`writeLetter` 220 s and 512 MiB (its Anthropic client times out at 200 s, inside the app's 240 s); `coachTalk` 360 s
and 1 GiB. `coachTalk`'s 360 s is the length a week of meals needs (other turns end at their own budgets inside it);
its memory is for photos: one turn with six of the largest peaks at 244 MiB and twelve at once at 642 MiB, measured
with `node functions/tools/coach-photo-memory.js <turns>`.

## coachTurn and coachLong

The Swift app's coach (`docs/rebuild/plan/coach-brain.md` sections 5 to 8 and 14), in `functions/coach_turn/`. Both
are streaming callables over one shell, `invoke` in `turn.js`: App Check, signed in, not a guest, a verified caller
(`verifiedCaller`), a valid request carrying `coach1`, a configured client, the consent record on
`accountState/{uid}`, every area the request carries ticked, then the daily allowance (`allowance.js`: 200 points a
UTC day, exact, in `allowances/{uid}`, charged once per `turnId` when a turn ends `ok`; `coachTurn` never charges `retry` or
`notWhatIMeant`, `coachLong` charges every trigger). A request carries at most 120 caps. Refusals end in a `done` event with a reason from `wire.REASONS`, never an error, so the phone has
words for each. One log line per invocation, only codes, counts and booleans (`log.js`'s `logFields` drops anything
else).

- `coachTurn` (120 s, 512 MiB): the router (Haiku) and `talk`, `log`, `ask`, `notes`, `tags`, `names`.
  - General `talk`'s M6 tools (`variants.js`, `abilities.js` `generalTalk`). A request without them gets
    `SPECIALISTS.talk` unchanged. With cap `patterns1` (no phone sends it yet; the build that applies these from a
    talk reply adds it) the model may propose `marker.add` (`mark_date`), `marker.remove` (`unmark_date`) and
    `callIt.guess` (`call_it`), schemas from the catalogue, needing `block.confirm` as every action does. Beyond
    the schema the server makes the phone's own checks against what round 0 sent: a real day and a non-blank
    name; `markerId` listed in `parts.markers` (else `gone`); the week is the person's current Monday (`week_start`,
    `closed`), `low <= high` (`range`); every `habitId` listed in `parts.habits.habits[].id` (`unknown_habit`), so a
    `patterns1` build attaches `parts.habits` with each habit's `id` beside its `n` (ids in a `look_up` result
    are not taken).
    A `show_block` tool is offered for each of `finding`, `description` and `letter` whose `block.` cap the request
    carries and whose part lists one: `parts.findings` `[{id, text}]` (area Findings), `parts.descriptions`
    `[{id, text}]` and `parts.letters` `[{id, from, to}]` (both Habits; `parts.markers` `[{id, day, name}]` too).
    The model names only a kind and an id; the server writes the block from the part: `finding {findingId}`,
    `letter {letterId}`, `description {text}` with the phone's text verbatim, and the alts the phone uses ("A
    pattern.", "A letter.", "Description, not a finding: ..."). No model-written figure reaches a block.
    `moment` is offered when the request carries `block.moment` and `parts.moments` `[{id, kind, ref}]` (Habits) lists
    a row: `kind` `week card` with `ref` a week's Monday (`yyyy-MM-dd`; weeks with a built weekly card) or `year
    card` with `ref` the year (`yyyy`; only the year in season, 1 December to 15 January). The model names the row's
    `id`; the block is `{type: "moment", kind, ref}` written from the row, alt "A week card." or "A year card."
    (the phone reads `ref`; the flat wire's `id` is the block's own). A row with another kind, a `ref` that is not a
    Monday or four digits, or no `id` is ignored. The rebuild phone sends `block.moment` already but no `parts.moments`
    yet, so nothing is offered until its build attaches that part.
    Later rounds carry no parts, so ids are checked against the parts in the carried first message.
- `coachLong` (360 s, 1 GiB; the turn ends itself at 330 s with reason `timeout`, inside the SDK's 340 s): `look`
  (weight 10), `letter` (20) and `week` (4), all on `claude-opus-5-5` (`week` at effort `low`, the others `medium`)
  (`long.js`). The phone always names the ability; nothing is routed. Triggers `message`, `escalate` (ask handed the
  question on), `retry`, `notWhatIMeant`, `weekReady` (the first open after a week ends; refused as `enough` when
  it would leave under a quarter of the day). Only status events stream; the reply comes whole, after its checks.
  - `letter`: `parts.letter` is the frozen `writeLetter` input with `period.months` 1, 3, 6, 12 or `"thisYear"` and
    up to 13 month rows; the rest goes through the frozen `letter.validInput` unchanged, and the frozen prompt,
    schema and `checkLetter` judge the reply. Needs Habits, and Notes when it carries a note, day note, follow-up or
    tag. The reply holds `letter: {sections, toTest, quotes, withheld, left}`, `left` the withheld passages' kinds
    and check codes (before any colon); a letter with under 2 sections left ends `other` with `done.withheld`.
  - `week`: `parts.week` is the phone's figures for one finished week, every number a string of digits as the phone
    wrote it: `{week (a Monday), habits: [{n, total, usual or null, entries, days, urges?: {total, passed}}],
    training: null or {done, planned, weeksInARow}, calls: [{n, guess, actual, score}], patterns: [line],
    skipped: [earlier Mondays]}`, habits by their number in the card (so the card's habit list must be sent). The
    reply's `week: {verdict, text}` passes the analyst's passage checks (numerals only from the figures, each
    week's Monday and Sunday and their unpadded day and month, no number words, no denied or causal terms); a reply
    that fails is sent back once with the rule's code, then ends `other`. Needs Habits, Training with `training`,
    Findings with `patterns`. No actions yet: `coach.weeklyVerdict` is not in the catalogue, and `coach.commend` and
    `plan.setWeek` belong to the training step.
  - `look`: the question in `text`, then rounds as `ask`'s: the model's `run_queries` ends the invocation with a
    `need` event and a `carry`, and the phone calls again with the results, at most 6 rounds. For `look` the phone
    returns cells: `{results: [{id, columns, rows, more} | {id, refused}]}`, cut on the phone to 50 rows and 20
    columns (three uncut results can pass the request's 400,000-character cap and end `invalid`); the server cuts
    each again to the analyst's limits (50 rows, 20 columns, cells of 200 characters as text, 8,000 characters)
    before the model sees it. The
    model ends with `finding {headline, body, rests_on: [query id]}`, checked by the analyst's `checkPassage` over
    every cell in the turn's transcript; a failed finding is sent back once with its code, then ends `other`. The
    reply holds `finding: {headline, body, restsOn}` and, with `block.table`, a table block per query it rests on.

## monthlySummaries

03:00 UTC on the 1st. Writes `summaries/{uid}` for every user owning a vice:
`{computedAt, windowDays: 90, vices: {viceID: {typical, count}}}`, the median positive quantity of their last 90 days
of activities and how many entries it covers (`functions/summary.js`, the same median as `typicalQuantity` in
`lib/data/dial_layout.dart`).

- It reads only `viceID`, `quantity` and `createdAt` (the paging cursor), never a name or unit, which are sealed;
  amounts and times stay plaintext for it (Sealed fields, `sealing-and-backup.md`).
- Per user, one paged query on the existing (`ownerID`, `createdAt` desc) index, capped at 20,000 entries; writes go
  in batches of 400. It deletes the summary of any uid owning no vice (a deleted account keeps its summary until the
  next run).
- Rules let the owner read `summaries/{uid}` and nobody write it; the Admin SDK bypasses them.

On the device `habitSummaryProvider` (`lib/providers/habit_summary_provider.dart`) follows the provider chain, and
`storedTypicalsProvider` gives each habit's typical (absent while loading, failed or never written) to:

- Today's and Trends' `DayDial` (`lib/vice_tracker.dart`, `lib/trends/trends_day.dart`);
- the amount step of the amount fields and the habit form (`AmountFields.stepFor`, `lib/widgets/amount_fields.dart`,
  `lib/vice_form.dart`);
- the time dial (`lib/widgets/time_dial.dart`);
- Say it's "Far above your usual", shown when an amount is over three times the typical
  (`lib/say_it/entry_words_page.dart`).

## eraseAllowance

The Swift app's account erase calls it after deleting `keys/{uid}`; it deletes `allowances/{uid}`, which no client may
delete, and refuses (`failed-precondition`) while the key still exists, so it cannot reset a day's allowance
(`functions/coach_turn/erase.js`).

## dailyOrphanCleanup

04:30 UTC (`functions/cleanup.js`). Finds the Firestore documents of guest Auth users that Firebase's
anonymous-account clean-up deleted after 30 days, across `OWNED_COLLECTIONS` (which must match
`Account.deletedCollections`), plus `keys`, `summaries` and the coach's `allowances` by uid. It runs dry while `DELETE_ORPHANED_DATA` is false.

- A uid is deleted only when two runs at least 20 hours apart (`MIN_RUN_GAP_MS`) both found it missing from Auth. A
  run sooner than that after the last (the scheduler can fire a job twice) confirms nothing and keeps the stored
  state (`{candidates, scannedAt}`, at most 5,000 candidates; any past that are picked up once those before are gone).
- Household members count as owners (households carry no `ownerID`): a confirmed uid is removed from each household's
  `members` with its `keys/{uid}` and `summaries/{uid}`, and a household it leaves empty is deleted whole
  (`recursiveDelete`) with its invites (`leaveHouseholds`). A cut-short pass leaves the uid in `members`, so the next
  run's member scan finds it again. The rules never let a client leave a household empty.
- Each run also deletes invites past their expiry, which no client can list (the last member out leaves its live
  ones), and households whose document is gone but whose subcollections stay (the frozen app's dissolve leaves the
  Swift app's `eveningSpans` and `mealExtras`), found by `listDocuments`; both counts go in the log under `counts`.
  Removing a confirmed uid from a household also deletes its `eveningSpans/{uid}`.

## Regions

Every function, callable and scheduled, runs in London alone (`REGION` in `functions/index.js`, `europe-west2`),
which is where the app calls (`functionsRegion`, `lib/account/claude_access.dart`); older builds that call
`us-central1` get no answer. CI's deploy refuses to delete a function, so taking a region or a function away needs its
production copy deleted by hand first. A region's first deploy can fail some builds, which start before Google has
made its image store: run it again. It also needs its own image clean-up rule (`functions.yml` sets London's).
Firestore is in `eur3` (Belgium and the Netherlands) and its location can never be changed. Anthropic offers no
European or UK processing on its own API (`inference_geo` is `us` or `global`).
