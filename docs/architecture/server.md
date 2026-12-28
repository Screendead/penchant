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
(`verifiedCaller`), a valid request carrying `coach1`, a configured client, every area the request carries among those
it says are ticked (`card.areas`), then the daily allowance (`allowance.js`: 200 points a UTC day in memory, so it is as
approximate as a `DailyCap`, charged once per `turnId` when a turn ends `ok`; `coachTurn` never charges `retry` or
`notWhatIMeant`, `coachLong` charges every trigger). **Neither opens Firestore, and neither can**: `note-reader@` holds no
role on the database, which the emulators never show. The journal is sealed with a key only the phone has, so everything
the coach knows comes in the request; the phone holds the consent and sends nothing outside it (`CoachClient`). A request
carries at most 120 caps. Refusals end in a `done` event with a reason from `wire.REASONS`, never an error, so the phone has
words for each; `busy` is Claude's own rate limit or overload and nothing else. One log line per invocation, only codes, counts and booleans (`log.js`'s `logFields` drops anything
else).

- `coachTurn` (270 s, 1 GiB; one turn with six of the largest photos peaks at 200 MiB, six at once at 388 and twelve at 585,
  measured with `node functions/tools/coach-photo-memory.js <turns> coachTurn`): `talk`, `ask` and `label` (Sonnet), `notes`, `tags`, `names` (Haiku).
  - **The contract** is `fixtures/coach/`, written by the Swift build: every action's schema, the phone's capability list, the
    app guide, the exercise menu, the intake questions and the mood words. `functions/coach_turn/contract/` holds the copies
    a deploy uploads, and `contract.test.js` fails when they differ, when an action is on no desk, or when the coach's words
    name a tool or a part that does not exist. A change goes to `master` first; `swift.yml` on `rebuild` compares its files
    with `master`'s.
  - **One coach answers every message**, whatever its words: no model chooses who does, and none that has not been sent the
    journal logs anything. The phone sends the same parts every time (`TalkCoach.always`: what the older app's coach was
    given). A small logging model used to take plain sentences
    from the words alone; it guessed the size and strength of foods they had saved, and is gone. The tools a message needs most days (`DAILY` in `desks.js`) are in the prompt,
    from every area; the rest are `defer_loading` and join when `more_tools` names their area, so the cached prefix holds.
    `talk` may `hand_off` a question that needs the whole journal counted to `ask`. The other variants are turns with no
    words: `food` (a day of the meal plan), `plan`, `review` and `breach`; `session.decide` belongs to the last alone.
  - **A saved food is never judged.** `meals.js` refuses a size nobody said, and gives each logged meal back with what it
    comes to, where the day stands and what the protein aim still wants, for the one line the coach then writes; a sentence
    with a figure that was not in there is left out (`withFigures`). The phone settles every meal against the saved foods
    again (`SavedFoods.swift`), whatever the reply said, and drops the reply's figures if that moved one.
  - **The brief is cached in two parts.** `STEADY` names the parts that stay the same between two messages; they stand first
    under a cache mark of their own, so a second message within five minutes writes only what moved.
  - **The conversation** is `card.recent`: the last twenty messages with when each was said and, in `did`, what became of its
    changes (made, refused, undone, waiting for a tap).
  - **What it knows** is read when needed (`guides.js`, `know/`): `open_guide` gives an area's rules with their evidence. The
    rules are the frozen coach's, in these tools' names; `functions/coach/` itself is `coachTalk`'s and is not edited.
  - **Checks.** A proposal passes the phone's schema, then `desks.js`: an id must be one the phone sent this turn (a
    `look_up`'s included), a week or a session change passes the frozen `checkTurnAction` against the menu for their kit and
    their loads, and a kit set earlier in the same reply counts. A refusal goes back to the model with how to mend it. Times
    come from the model on the person's clock and get their zone here. The phone checks everything again.
  - **A turn ends on its last accepted call**: the app shows the change, so no second model call says so. A meal is the
    exception, whose result the coach has a line to write from. Training explains
    itself. A view is streamed as `{type: "block"}` as soon as it is made, and `ask` sends its chart beside its queries.
    `ask` gives no verdict before something was counted, and a sentence holding an id or a wire date is dropped.
  - **Reads.** `look_up` names one part a call (`LOOK_UP_PARTS`), at most three rounds; what a turn had already shown or
    proposed travels in `carry`. `ask` for a phone with `tables2` may also query meals, sessions, sets and weigh-ins, and
    with `tables3` what each habit costs. A figure (`stat`) is one cell; a yes or no is counted before it is answered, and is
    answered in words. A habit's daily totals arrive as a row of numbers and go to the model by the name of the day
    (`daysNamed`): counting along the row, it named the wrong day more often than not.
  - **A drink is one event** (`docs/fitness/one-event.md`; Jack, 2026-12-24: "it's also a food, so it has nutrients and
    amounts and stuff. the previous app's coach did that"). What a habit counts that is eaten or drunk is one `meal.log` of
    that thing, with its size and figures (alcohol and caffeine among them), whose item carries `counts`; the phone makes
    the habit's entry with it. It writes `counts` by `habitId`; one it logs without them, and whose food says nothing, counts by
    what it holds, 20 mg of caffeine or 1 g of alcohol in one of it, for the one habit of that kind (`withCounts` in `meals.js`, the
    older app's rule in `docs/fitness/one-event.md`; the phone does the same). An entry
    alone is for what is neither food nor drink, or a person who has not ticked Food. A turn changes one of the two: how
    many or when by the entry, whose food follows on the phone, and what it was by the meal (`twins` in `desks.js` refuses
    the food's change beside its entry's).
  - **A habit's own facts** (what one holds, its size, price, limit, name) are set on the habit with `habit_edit` or
    `habit_set_line`, never noted, and change nothing already logged. A drink's strength needs the size of one unless
    `parts.habits` shows the habit has it; the phone keeps what was not said, and what its drinks are counted in.
  - **The coach's book.** `parts.remembered` (its notes) and `parts.coachBook` (commitments, check-ins, suggestions to buy,
    the last grades and praise) come with every talk turn, under the Training tick, and every area's tools can add to them
    (`BOOK` in `desks.js`). Workouts done outside the plan come from Apple Health, so they are a part of their own,
    `parts.outsideTraining`, under the Health tick; `credit_workout` counts one of them. A commitment's `have` is the app's
    own count and counts them either way, as the older app's does. The limits are the older coach's and the phone holds the same ones: eighty
    notes, five commitments within four weeks, three check-ins (one a day, 07:00 to 21:59, words with no figure, link or
    habit's name), one grade and one commendation a week, two suggestions a week. `desks.js` refuses with a way to mend it.
  - **Speaking first.** `afterSession`, `weekReview` (Opus, ends with `weekly_verdict`) and `checkInDue` carry no text; what
    each is for goes with its first message (`OPENINGS` in `guides.js`). Such a turn always has words, except the review,
    whose verdict is the message.
  - **The web** opens only with the `buying` guide, at most three searches a turn, and `suggest_purchase` takes only a page
    those searches returned. A search names the product and the country or currency, nothing about the person.
  - `label` reads one photo (`parts.labelPhoto`, Food) into figures and nothing else, each as printed: "30 mg/100 ml" is
    `per100.caffeineMg`, and the server, not the model, works out the whole can's when its size shows (`labelFigures`). The model
    sees a photo once and `carry` never holds one.
  - **Photos that are kept** (`photos1`, `docs/fitness/coach-food-photos.md`, "In the Swift app"). `parts.foodPhotos` or
    `parts.trainPhotos` is the message's new photos, 1 to 6 of `{id: "f<n>", day, data}`, each at most 693,336 characters of
    base64 (520,000 bytes, as the older app sends) and outside `MAX_PAYLOAD_CHARS`. A label kept from one is logged too: a turn
    ends on its first change, so one that saved a food from this message's photo and logged nothing goes on once more, told so
    (`NOT_LOGGED`). The model gets each after a line with its id and
    day. The phone sends them again with every later round of the turn, and `photosBack` puts them where they stood, so the
    coach can set one beside an old one and the cached prefix still matches. `parts.album` is the newest 60 as words, sent
    when the message has a photo or speaks of one, else read with `look_up`. `see_photos` (1 to 4 ids, once a turn unless every one was gone, beside
    any `look_up`) is a phone tool answered `{photos, gone}`; after another round those are words again. `note_photo` is no
    change to tell of: a turn that only noted still has to say something (`changesOf`). A phone without `photos1` is asked,
    offered and told exactly what it was before (`WITHOUT_PHOTOS`). The log counts photos and nothing else about them.
  - `breach` (one `decide`, 25 s, needs Health and Training), `weekStart` and `intakeDone` (Opus, ends with `set_week`) are
    training's turns with no words; `planDay` is food's.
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

A step of the Swift app's account erase that has nothing left to erase, since the allowance is never stored. It stays
because a deploy without `--force` refuses to drop a live function.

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
