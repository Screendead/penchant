# What the coach can do today

Inventory for the Swift rebuild: what the coach sees and does in the app now. This is the baseline for a coach that
runs the whole app. It describes; it proposes nothing, except the short list of open questions at the end.

The facts come from code, with `path:line` citations. Where a doc and the code disagree, the code wins, and the
disagreement is listed under [Doc and code disagreements](#doc-and-code-disagreements). Anything marked **(inferred)**
is a reading of the code that no test or run confirms.

## In one paragraph

The coach is one Claude conversation. It lives under Train and its brief is built around training. Food, the kitchen,
weigh-ins and habit entries were added to it one capability at a time. It acts only through 33 typed actions
(`lib/train/coach/actions.dart:72-106`). Each action is checked on the server and again on the device, and the device
applies the accepted ones in one transaction. A coach message today can carry plain text and a list of change rows
under it. Those rows can offer Undo, Copy link, an inline answer to a question, and a few buttons for a meal or habit
entry. Navigation is fixed by the row type, never chosen by the coach:
- "See the session" on a debrief opens the session page.
- The "Answer" button on a text or number question opens the intake page.
- The meal row's "Change" and "What does it count as?" open bottom sheets.

There is no action that opens a page, deep-links, or shows a card of the coach's own design. Outside training, food, weight
and habit entries, almost every feature in the product catalogue is out of the coach's reach.

## Architecture in brief

| Step | Where |
| --- | --- |
| The device builds the request: the only data that leaves the device | `lib/train/coach/turn.dart:493` (`coachTurnRequest`) |
| Capabilities sent: `train2` … `train11` | `lib/train/coach/turn.dart:42-53` |
| Callable: signed in, verified email, request shape checked, then the daily cap | `functions/index.js:464-476` |
| Daily cap of 60 turns per uid, shared by the person's messages and proactive turns | `functions/coach_talk.js:30`, `functions/index.js:350` |
| Models: Sonnet for chat; Opus for `weekStart`, `verdictDue` and `intakeDone` | `functions/coach_talk.js:24-29` |
| Turn limits: 5 model calls, 3 extra read calls, 3 web searches, 110 s budget (90 s with photos, 330 s for a week of meals) | `functions/coach_talk.js:41-55` |
| What the model reads is a brief in three blocks (who they are, where things stand, this turn) | `functions/coach/brief.js:429` (`person`), `:602` (`state`), `:726` (`turn`) |
| Tool lists, chosen by the app's caps | `functions/coach_talk.js:538-583` |
| Server reply check | `functions/coach_talk.js:2158-2167` |
| The device reads every action again | `lib/train/coach/actions.dart:111-152` |
| The device applies actions in one `coachState` transaction | `lib/train/coach/apply.dart` |
| How long the device waits: 125 s; 365 s for a week of meals; 30 s for a breach | `lib/train/coach/talk.dart:90,94,117` |

The server keeps no state and holds no key. It refuses any request key it does not list (`validInput`). It logs only
counts, codes and flags, never text (`functions/coach_talk.js` `logFields`, about line 2420).

**`DailyCap` is held in memory.** It is a `Map` per server instance, reset at the UTC day
(`functions/note_reader.js:246-261`). **(inferred)** With more than one function instance running, the real limit is
higher than 60 and is not exact.

## What the coach sees

### Always sent (with Train set up)

The allowlist is in `turn.dart` and pinned by a Dart test. The contract's table is at
`docs/fitness/coach-contract.md:331-371`. In summary:

- **The turn:** its triggers, the person's text (up to 1000 characters), a check-in topic, and the date and time.
- **The profile:** age from birth year, body weight, typed resting heart rate, weekdays, training time, kit, cardio
  activity and loads. With no Train profile, the request has no `profile`, `plan` or `block`, and the menu is empty.
  The server then refuses plan actions as `no_plan` and kitchen actions as `no_kitchen`
  (`functions/coach_talk.js:1938-1953`; the device does the same at `lib/train/coach/actions.dart:2177-2179`).
- **The intake:** every answer that still applies, with its date and a stale flag, plus the coach's own questions.
- **Memory:** up to 80 notes.
- **The plan:** today to 13 days ahead, readiness, which weeks are authored, and the `weekStarts` it may write.
- **Training history:** logs for 28 days (`turn.dart:54`, `logDays`), the ledger for 28 days plus every open owed
  entry, and the stats (standing, streak, sessions and minutes, owed count, medals). Also records (verdicts,
  commendations, open purchases, pending check-ins) and commitments.
- **Chat:** the last 20 messages, each cut to 1000 characters (`turn.dart:55`), plus the last turn's applied and
  refused actions.
- **Food and weight:** meals for 7 days with the meal guide, and the food log, saved foods, album and up to 6 photos.
  Also weigh-ins (`body`, `train6`), the kitchen and this week's and next week's meal plans (`train7`), and food spend
  by week (`train7`/`train8`, numbers only).
- **Household and children:** `household` and `dependents` (children), when the person is in a household or has
  children (`turn.dart:526-527,822-823`). What they hold is in `docs/fitness/coach-kitchen.md`; not checked here.
- **The menu:** exercise variants the kit allows.
- **Conditional keys** (top level, `turn.dart:760-830`): `habits`, `health`, `workouts`, `kitchen`, `spend`,
  `household`, `dependents` and `body` appear only when shared or loaded.

Never sent, per the contract (`coach-contract.md:335-337`): the uid, the email, Firestore ids, readiness reasons,
urges, journal check-ins, day notes, the session timeline, and the was/now values of outcomes.

### Shares: switches, defaults, and where they live

Every share is **off by default**:

- `runsPlan`, `seesHabits`, `seesCalendar`, `seesMood` default to false (`lib/train/coach/coach_state.dart:674-678`).
- `coachSeesHealth` defaults to false (`lib/train/model.dart:273`).

All the switches are on one page: **Training › Coach settings** (`lib/train/settings/coach_settings_page.dart:295-411`).
They are **not** on Settings › Claude in your journal, which has no coach entry (`lib/claude/claude_settings_page.dart`,
no match for "coach"). Without a verified email, each switch row is replaced by an "add an email" row
(`coach_settings_page.dart:300,342-347`).

| Share | Label (`lib/train/settings/train_settings_page.dart`) | Stored on | What it adds to the request |
| --- | --- | --- | --- |
| Run my plan | "Let the coach run my plan" (`:52`) | `coachState.runsPlan` | Proactive turns. It also lets the coach author weeks on its own. This switch is the consent for proactive turns. |
| Health | "Share Health with your coach" (`:79`) | `TrainingProfile.coachSeesHealth`, plus the version of the words agreed (`coachHealthSeen`) | Words 1: weekly HRV, resting HR, sleep and VO2max. Words 2: 14 days of steps and workout minutes. Words 3: workouts, each log's heart rate, weekly body mass. Words 4: live heart rate in a session and breach values. Words 5: scale body fat. Code: `lib/train/coach/shares.dart:36-80`; levels at `coach-contract.md:363-379`. On macOS the series are not read (`shares.dart:52,75`). |
| Habits | "Share habits with your coach" (`:114`) | `coachState.seesHabits` (also set by the intake's `habits.share`) | Daily totals of each unarchived habit for 28 days (`turn.dart:385`). Under words 2, up to 12 Insights findings, read from the kept report. Individual one-tap habits can be left out (`TapShares`, `coach_settings_page.dart:396-409`; `coachState.unshared`). |
| Calendar | "Share calendar busy times with your coach" (`:136`) | `coachState.seesCalendar` | Up to 150 busy spans over 14 days (`turn.dart:215-216`). No titles. iPhone only: on the Mac the switch can turn off but not on (`coach_settings_page.dart:372-381`). |
| Mood | "Share my mood and what drives it" (`:154`) | `coachState.seesMood`, plus `moodWords` | 14 days of daily mood means and up to 3 word ids (`train11`). Shown only while Settings › Preview › Mood is on (`coach_settings_page.dart:385`). |

Two more rows on the same page, tone and push, open the intake's answers page (`coach_settings_page.dart:316-333`).

### What the model can read on demand

These are reads, not actions. They are served inside the turn and never reach the device:

- `open_guide`, `read_evidence`, `look_up` (`functions/coach/guides.js:302-319`).
- Guides: `plan`, `blocks`, `live`, `breach`, `debrief`, `week-review`, `food`, `buying`, `body`, `pain`, `workouts`,
  `photos`, `kitchen` (`functions/coach/guides/`; registry `guides.js:61-199`).
- `look_up` parts: sessions, logs, intake, meals, health, habits, kitchen, workouts (`functions/coach/brief.js:321-375`).
- `see_photos`, for apps with `train3` (`coach_talk.js:546-550`).
- `web_search`, only while the buying guide is open (`coach_talk.js:544`).

## Every action

The device knows 33 types (`lib/train/coach/actions.dart:72-106`). Each reply holds at most 12
(`actions.dart:30,2508-2525`); any past that are refused as `too_many`. The server offers each type as a tool only to
apps whose caps include it (`coach_talk.js:551-583`). `schedule_check_in` has no tool words, so it is never offered;
the device still reads it (`coach_talk.js:440-461`, `actionTools` filters on the words map). Undo is "yes" unless
noted; see [Undo](#undo).

| Action | Cap | What it does | Notable refusals |
| --- | --- | --- | --- |
| `set_week` | — | Replaces sessions from today on in this week or next | `week_start`, `day`, `past`, `per_day`, `minutes`, `steps`, `off_menu`, `load`, `bounds`, `moves` |
| `move_session` | — | Moves a session to another day, within 13 days | `past`, `too_far`, `same_day`, `per_day`, `no_session` |
| `skip_session` | — | Removes a session; it becomes owed or excused in the ledger | `past`, `too_far` |
| `swap_exercise` | — | Swaps a variant for another of the same class | `off_menu`, `kind`, `not_in_session` |
| `adjust_dose` | — | Changes one step's sets, reps, rest, seconds, zone, rounds, kg or bounds | `dose`, `zone`, `load`, `bounds`, `no_step`, `rounds` |
| `log_meal` | — / `train3` items | Writes a `meals` document, up to 6 days back | `too_old`, `future`, `no_food`, `unit`, `nutrients`, `energy` |
| `fix_meal` | `train3` | Corrects or removes a logged meal | `no_meal` |
| `save_food` | `train3` | Saves a food from a label or an estimate | `nutrients`, `energy` |
| `save_batch` | `train10` | Saves a cooked batch as a food | `nutrients`, `needs_update` |
| `note_photo` | `train3` | Captions an album photo | `no_photo` |
| `remember` / `forget` | — | Memory notes (up to 80) | `memory_full`, `no_memory` |
| `ask_intake` | — | Adds a question; it is asked in the chat and in the intake (up to 3 a reply, 10 open) | `too_many_questions` (`apply.dart:1198`) |
| `mark_stale` | `train6` | Marks intake answers out of date, so they come back on the re-ask card | `no_answer`, `same` |
| `log_habit` | `train6` | Logs an entry on a shared habit, up to 6 days back | `no_habits`, `unknown_habit`, `same_name`, `counted` |
| `log_weight` | `train6` | Writes a `weighIns` document. **No undo.** | `too_old`, `future`, `shape` |
| `commend` | — | A commendation, at most once per ISO week. **No undo.** | `one_a_week` |
| `weekly_verdict` | — | Grades a week A–F with a paragraph. **No undo.** | `early`, `late`, `already_given` |
| `write_off_owed` | — | Writes off an owed session | `no_entry`, `not_owed` |
| `suggest_purchase` | — | A purchase record with a link from this turn's search (up to 2 a week) | `no_link`, `link_unseen`, `two_a_week`, `already_open` |
| `notify` | — | Sets a check-in notification at a time, or sets the words of the quiet notice | `notice_words`, `notice_habit`, `hour`, `three_pending` (`coach_talk.js:1742`) |
| `schedule_check_in` | — | Superseded by `notify`; still read | as `notify` |
| `credit_workout` | — | Counts a Health workout against a session, or as a bonus | `no_workout`, `already_credited`, `logged_session`, `too_far`, `kept`, `not_owed` |
| `commit` | — | A countable promise due within 28 days (up to 5 open) | `too_many_open` |
| `set_block` | — | An 8–12 week block with phases and re-tests | `phases`, `week_start` |
| `record_retest` | — | Records a re-test result | `no_retest`, `already_given` |
| `end_session` | — | Ends the live session | `no_live` |
| `decide` | — | Answers a bound breach (breach turn only, exactly once). **No undo.** | `no_breach`, `rest_sec`, `stop_verdict`, `one_decide`, `breach_turn` |
| `kitchen_set` / `kitchen_add` / `kitchen_use` | `train7` | Kitchen items. **No undo.** | `no_item`, `kitchen_full`, `no_kitchen` |
| `set_meal_plan` | `train7` (prices `train8`, children `train9`) | A week of meals. **No undo.** | `prices`, `over_budget`, `leftover`, `kitchen_only`, `child_meals`, `child_allergen`, `avoid`, `portions`, … |
| `cooked` | `train8`, household turns only | Marks a household meal cooked and uses up kitchen items | `already_cooked` (`kitchen_apply.dart:375`) |

**Refusals that apply to every action:**

- `needs_update`: the app is too old for the action.
- `shape`: the action did not read.
- `unknown_type`: the device does not know the type.
- `no_plan` / `no_kitchen`: Train is not set up.

Refusal hints are written to the model so it can fix a call in the same turn (`coach_talk.js:2264-2306`, `hintFor`
`:2310-2370`).

**Shared checks.** The server and the device run the same fixture (`functions/coach_talk_fixture.json`): 57 general
cases, 58 under `train3`, 10 under `train4`, plus request samples for `train6`–`train11` and `noPlan`.

**No action** opens a page, navigates, changes a setting, creates or edits a habit, edits or deletes the person's own
entries, writes a note, tag, urge or day note, starts a session, changes Train settings or loads, turns a share on or
off, or reads anything outside the request.

## Proactive messages

- **Only while "Let the coach run my plan" is on.** `dueTurn` returns null otherwise (`lib/train/coach/proactive.dart:118`).
- **Triggers** (`proactive.dart:45-52`; enum `lib/train/coach/messages.dart:29-44`): `afterSession`, `weekStart`,
  `verdictDue`, `quiet`, `checkIn`, `intakeDone`. `breach` is separate and comes from the player.
- **Limits:** at most 6 proactive turns a day, failures counted (`proactive.dart:40,128`). Up to 4 triggers join in
  one turn (`:43`). Only a tapped notice is due while a session waits for feedback (`proactive.dart:102-107`).
- **They start only on an open or a tap.** Proactive turns run when Train or Coach opens, or when a coach notification
  is tapped (`lib/train/home/home_actions.dart:139-143`). There is no background turn.
- **The coach's notifications** (`lib/train/train_notices.dart`):
  - the quiet notice, 48 hours after the last contact, at the training time (`:23,145-162`), using the words from
    `notify` or fixed words;
  - up to 3 check-ins set by `notify` (`:168-178`).
  - The server refuses notification text that holds a digit, a link or a habit name (`coach_talk.js:1742`).
- **The re-ask notice** (`train_notices.dart:28,91`) belongs to the intake, not the coach. It fires whatever
  `runsPlan` says.
- **Today's inbox** (`lib/train/home/home_model.dart:337-348`) is the existing "what the app needs from you" list.
  Rows: placement, Health words again, next-day check, Watch workout finished, debrief, owed, commitment, intake, week
  to start, Watch permission. The coach does not write these rows; they are derived on the device.

## Every UI element a coach message can carry today

From `lib/train/coach/chat_page.dart` and `lib/train/food/ui/coach_meal_row.dart`:

| Element | Where | When |
| --- | --- | --- |
| Header line ("eyebrow") naming the trigger ("Your coach on the week ahead" and others) | `chat_page.dart:1050-1062` | Every coach message that starts a group |
| Time and **cost**, shown in the header | `chat_page.dart:1014-1042`; format `chat_words.dart:31-33` (three decimals, or "under" a floor) | Any message whose turn reported a cost. The cost is computed on the server (`turnCost`, `functions/index.js:473`). It is summed with a photo re-ask (`talk.dart:735-746`) and never sent back to the coach. |
| Plain paragraphs. No markdown: the server strips bold and bullets (`coach_talk.js` `plainWords`), and a link fails the shape check (`:2161,2624`) | `chat_page.dart:1067` | All messages |
| Typewriter reveal for a fresh message (`typed`) in the Terminal theme | `chat_page.dart:1207` | New messages |
| Change rows (`TrainChangeRow`): glyph, a line, was → now struck through, quiet styling for a refusal | `chat_page.dart:1609-1893`; lines from `chat_words.dart:158-187` | One per action outcome |
| **Undo** | `chat_page.dart:1823-1829`; `talk.dart:1029` | While the undo record lives and nothing has changed since. Refusals: gone, changed, offline (`chat_page.dart:1684-1688`). |
| **Copy link** / "Link copied" | `chat_page.dart:1884-1889` | An applied `suggest_purchase` |
| **Inline answer** to a coach question (`_Answer`), then "You answered: …". Yes/no and choice questions take chips in place; any other kind shows "Answer", which opens the intake page | `chat_page.dart:1798-1815,1993-2025` | An applied `ask_intake` |
| "Update Penchant to let your coach do this." | `chat_words.dart:183-187` | A refusal for `needs_update` or `unknown_type` |
| Meal row: items and figures with estimate marks. Buttons: "It was another", "Change", "What does it count as?", one button per habit plus "Neither" to choose what a meal counts as, and Undo. "Change" and "What does it count as?" open bottom sheets | `coach_meal_row.dart:46,129-155`; labels `lib/train/food/ui/event_flow.dart:35,38`; sheets `event_flow.dart:253-277,396` | An applied meal action |
| Habit row: "Matched to your HH:MM <habit>", "Counted once.", "It was another", Undo | `chat_page.dart:1786-1866` | An applied `log_habit` that matched a tap |
| Verdict and commendation card: grade, "Weekly verdict" / "Commended" | `chat_page.dart:1442-1560` | `weekly_verdict`, `commend` |
| **"See the session"** / "See <title>": pushes the session detail page | `chat_page.dart:1180-1195` | An `afterSession` message with a matching log. The only button that opens a full page from a message, besides the intake page through "Answer". |
| Event lines: medals, "Undid: …", breaches the app decided by itself | `chat_page.dart:1381,683-690` | Event messages |
| The person's session feedback, shown as their own bubble | `chat_page.dart:674-681,875-879` | After a session |

Around the thread:

- Quick replies (`chat_page.dart:205-210`).
- Starter prompts when the thread is empty (`:2483-2488`).
- The intake card ("Brief your coach" / "Carry on" / "Update", `:2573-2595`).
- A "coach is off" box with "Add an email" and "Coach settings" (`:2617-2682`).
- A read-only side column with "How your coach works", "Your promises" and "What your coach remembers"
  (`:2705-2830`). Notes cannot be deleted there.
- Photo attach (`:192`), dictation and hands-free Talk with replies read aloud
  (`lib/train/coach/voice/coach_voice.dart:1-5`).
- The player's coach sheet shows the current session's part of the same thread (`chat_page.dart:2885-2888`;
  `lib/train/player/player_coach_sheet.dart:168`).

Searched for and **not found**:

- A "What's this" element. A case-insensitive grep of `lib/` for `what.s this|what is this` finds nothing, and "Why
  this" appears only in code comments.
- Purchase buttons "Bought it" and "No". There is no string "Bought" outside the kitchen code, and
  `PurchaseStatus.bought` and `.declined` are never set (`lib/train/coach/coach_state.dart:389`; only `.open` is used,
  at `apply.dart:1360`).
- Any card, chart, form or button whose content the coach chooses.

### Undo

- Every applied action except a verdict, a commendation or a `decide` leaves an undo record (`apply.dart:261`).
  Kitchen, meal-plan and weigh-in actions have none (per the contract and the action table).
- At most 24 records are kept (`coach_state.dart:223`).
- A plan change can be undone until midnight; anything else for 7 days (`apply.dart:446,526-528`).
- The ordinary UI reuses the same path: moving a session from Plan writes a `MoveSession` through the coach's
  applier, logs an event message, and is undoable (`lib/train/home/home_actions.dart:417-501`).

## How it fails

- **Failure kinds and their words** (`lib/train/coach/talk.dart:120-133`; titles and bodies
  `lib/train/coach/chat_words.dart` `failureWords`):

  | Failure | Meaning | Try again? |
  | --- | --- | --- |
  | `enough` | daily cap reached | no |
  | `offline` | no connection | yes |
  | `timeout` | no answer within the wait | yes |
  | `noKey` | no journal key on this device | yes |
  | `busy` | a write lost the race with another device | yes |
  | `full` | state too large (`state_full`) | yes |
  | `other` | anything else | yes |

- **Mapping.** `resource-exhausted` → enough, `unavailable` → offline, `deadline-exceeded` → timeout, everything else
  → other (`talk.dart:749-758`). Any reply whose reason is not `ok` is logged to diagnostics and shown as `other`
  (`talk.dart:760-772`).
- **Server turn reasons that end as `other`:**
  - `timeout`: the turn's budget ran out (`coach_talk.js:2522,2532`);
  - `api_error` (`:2534`);
  - `refusal`, `max_tokens` (`:2539-2540`);
  - `no_decide`, `empty`, `shape` (`:2618-2624`).

  In a breach turn, a `decide` already accepted is kept as `ok` and its `why` becomes the message (`:2514-2517`).
  `photos` asks the device to send album photos again, once (`:2564`; `talk.dart:736-746`). The callable throws for an unverified caller (`index.js:395-400`), a bad request
  (`:467-468`) or the cap (`:402-407`).
- **The person's message stays,** marked "Not sent", with Try again (except at the daily limit). Retry re-sends with
  trigger `retry` (`chat_page.dart:807`).
- **Partial success is normal.** Refused actions show as rows with a reason, and the rest of the reply applies.
- **Refusal codes with no words.** At least these kitchen and meal-plan codes have no entry in `refusalWords`
  (`chat_words.dart:73-150`): `already_cooked`, `no_plan`, `no_kitchen`, `no_item`, `kitchen_full`, `over_budget`,
  `prices`, `leftover`, `kitchen_only`, `child_meals`, `child_allergen`, `avoid`, `portions`. The codes come from
  `apply.dart`, `kitchen_apply.dart`, `actions.dart`, `functions/coach/kitchen.js` and the fixture. A grep of `lib/`
  for those strings finds no second words map; they appear only as check returns, each paired with a hint
  (e.g. `lib/train/kitchen/plan_check.dart:434-455`). Such a row reads
  "<action>: not done" with the summary as its hint. `cooked` has no entry in `actionWords`, so it reads "A change".
  **(inferred** from `outcomeLine`, `chat_words.dart:158-169`.)
- **Breach.** The device waits 30 s, then answers with its own default and says why the coach was not asked
  (`talk.dart:117`; `coach-contract.md:426-461`).
- **A reply can claim a change it never made.** Nothing checks this. The contract says so at `coach-contract.md:498-505`.

## Siri and other ways in

- **"Tell my coach in Penchant" / "Tell my Penchant coach".** `TellCoachIntent` takes up to 1000 characters, opens the
  app and sends the words as if typed (`ios/Runner/AppShortcuts.swift:33-40,127-158,173`; `lib/train/coach/siri.dart`).
  - Without Claude access the words go to Account Settings; without a Train profile they go to set-up. Either way
    nothing is sent (`siri.dart:131-141`).
  - iPhone only, iOS 17 or later (`AppShortcuts.swift:21,126`).
- **"Ask Penchant"** goes to Ask, not the coach (`AppShortcuts.swift:24-32,50`).
- **Other ways in:**
  - the food sheet's tell-the-coach (`lib/train/food/ui/tell_coach.dart:14-35`);
  - the debrief's "Ask for your debrief" (`lib/train/debrief/debrief_ask.dart`);
  - the player's coach sheet;
  - the coach's notifications;
  - Today's inbox.

## The other Claude features, and where they overlap the coach

Every one of them refuses a guest or an unverified email (`functions/index.js:395-400`). Each has its own in-memory
daily cap (`index.js:340-361`). Their switches are on Settings › Claude in your journal (`lib/claude/`), separate from
the coach's.

| Feature | Callable, model | Daily cap | What it does | Overlap with the coach |
| --- | --- | --- | --- | --- |
| Suggest tags and one question about a note (`lib/notes/note_reader.dart`, `follow_up.dart`) | `readNote`, Haiku (`functions/note_reader.js:5`) | 60 (`note_reader.js:8`) | Tags a note and may ask one follow-up question | None. The coach never sees notes. |
| Tag older notes (`lib/notes/older_notes.dart`) | `readNote` | shared with the above | Back-fills tags on older notes | None |
| Tidy my tags (`lib/notes/tag_tidy.dart`) | `tidyTags`, Haiku (`functions/tag_tidy.js:6`) | 10 | Merges own-words tags | None |
| Last week in words (`lib/insights/weekly_words.dart`) | `writeWeekly`, Sonnet (`functions/weekly_words.js:5`) | 10 | Prose over the week's figures, with habit names hidden | Partly. `weekly_verdict` also writes a weekly paragraph, but over training, and with real habit names when habits are shared. |
| Ask your journal (`lib/ask/`) | `askJournal`, Sonnet/Haiku (`functions/ask_journal.js:12-13`) | 60 | Claude writes SQL; the device runs it over the journal; answers are shown as charts and tables with "Open … in Today" | Partly. The coach answers questions about training and its 28-day habit totals in prose, but cannot query the journal or draw a chart. Ask is today's only Claude feature with in-app links and charts. |
| Investigate, the Analyst (`lib/analyst/`) | `investigate`, Opus (`functions/analyst.js:17`) | 5 investigations, 40 steps | A multi-step query loop ending in a checked account | Partly. Same question space as above. The coach sees up to 12 kept Insights findings, but runs no queries. |
| Letter (`lib/letter/`) | `writeLetter`, Opus (`functions/letter.js:12`) | 3 | A few hundred words over 1–6 months of notes and entries | Little. The coach sees no notes. |
| Say it to log, and earlier days (`lib/say_it/`) | `readEntries`, Haiku (`functions/entry_reader.js:6`) | 60 now, 10 earlier days (`entry_reader.js:12`) | Words → suggested habit entries the person checks | **Strong.** `log_habit` and `log_meal` already turn chat words into habit entries, through the one-event service (`coach-contract.md` `log_habit` row). Whether Say it uses the same service was not checked. Speech is shared: the coach's voice imports `lib/say_it/speech.dart` (`coach_voice.dart:11`). |
| Ask from Siri | `askJournal` | as Ask | Opens Ask with the question | Parallel to "Tell my coach" |

**Differences between the coach and the rest:**

- **Consent.** The journal features each consent per device behind their own disclosure (`docs/product/claude-features.md:13-35`;
  checked for Ask: "kept on this device only", `lib/ask/ask_journal_setting.dart:10-11`). The coach's shares are stored
  with the account: four in the sealed `coachState`, and Health on the sealed Training profile
  (`lib/data/training.dart:40,120`). They are not per device.
- **Checks.** The journal features check reply prose for numbers and quotes. The coach does not check its prose
  (`coach-contract.md:498-505`).

## Feature catalogue against the coach

Rows are every feature listed in `docs/product/README.md`.

- **yes:** an action performs the feature's core write.
- **partly:** an action covers part of it.
- **no:** no action touches it. "sees" in the notes means the data reaches the coach but it cannot act on it.

"Turn" means the coach's message only, with no action.

### Logging and Today

| Feature | Coach | Via |
| --- | --- | --- |
| First run | no | — |
| Habits: create, edit, archive, units, cost, strength, line | no | sees names, units and daily totals when shared |
| Log button, one-tap log, amount sheet, editor, undo | partly | `log_habit` creates an entry (up to 6 days back) and undoes its own; it cannot edit or delete the person's entries |
| What was going on? (note, tags, urge) | no | never sent |
| Today: layout, day picker, tally tiles | no | — |
| The Day Dial | no | — |
| Day line, session card, Trends strip, Tonight | partly | plan actions change the session card's session; `set_meal_plan` feeds Tonight **(inferred)** |
| What's still in you | no | — |
| Urges and "Still there?" | no | never sent |
| Random check-ins | no | never sent; the coach's own check-ins are separate notifications |
| Daily reminder and other notifications | partly | `notify` sets the coach's own check-ins and quiet notice only |
| Heavy-day prompt | no | — |
| Day notes | no | never sent |
| Night out | no | — |
| Read a label | no | separate feature; the coach reads nutrition labels from photos via `save_food` |
| Say it to log, and earlier days | partly | `log_habit` / `log_meal` from chat words; no multi-day batch review |
| Widgets and Control | no | — |
| Siri: Log one | no | "Tell my coach" is the coach's own intent |
| Apple Watch logging | no | — |
| Mac menu bar logging | no | — |

### Trends, history and reports

| Feature | Coach | Via |
| --- | --- | --- |
| Places, bar, rail, Penchant menu | no | no navigation action |
| Mac window and menus | no | — |
| Trends | no | — |
| Split view | no | — |
| Your year | no | — |
| Chapters | no | — |
| Search notes | no | — |
| One-page PDF report | no | — |
| Export my data | no | — |
| Themes, light and dark | no | — |
| Reduce motion | no | — |
| App lock | no | — |

### Insights

| Feature | Coach | Via |
| --- | --- | --- |
| Where Insights runs | no | — |
| Connecting sources | no | — |
| What it reads, when a day starts | no | — |
| Saved report while updating | no | sees up to 12 findings from the kept report (habits words 2) |
| Last night against your usual | no | sees weekly Health means when shared |
| How a finding is judged | no | — |
| What it costs | no | — |
| How cutting down is going | no | — |
| What sets it off | no | — |
| Places | no | — |
| Daylight | no | — |
| Self-experiments | no | — |
| Copy as text | no | — |
| Mood, food, training and urges section | no | — |
| Last week (weekly review) | no | `weekly_verdict` is a separate, training-only weekly grade |
| Call it | no | — |
| Your year (entry row) | no | — |
| Calendar suggestion when tagging | no | — |
| What leaves the device | no | — |

### Claude in your journal

| Feature | Coach | Via |
| --- | --- | --- |
| Who may use Claude | no | the coach uses the same server gate |
| "Claude is working" screen | no | the coach has its own "Your coach is writing…" line (`chat_words.dart:326-336`) |
| Suggest tags from notes | no | — |
| Ask one question about a note | no | — |
| Tag older notes | no | — |
| Tidy my tags | no | — |
| Last week in words | no | see the overlap table |
| Ask your journal | no | prose answers only from its brief |
| Investigate (Analyst) | no | — |
| Ask from Siri | no | — |
| Letter | no | — |
| Say it to log | partly | see Logging |
| Monthly summaries (server) | no | — |
| Guest data clean-up (server) | no | — |

### Training and the coach

| Feature | Coach | Via |
| --- | --- | --- |
| Setting up and start week | no | no profile action; with no profile, plan actions are refused as `no_plan` |
| The programme | partly | `set_week` replaces the table's weeks; it cannot set `startWeek` |
| Readiness | no | sees go/easy/rest |
| Today's session | yes | `set_week`, `move_session`, `skip_session`, `swap_exercise`, `adjust_dose` |
| Plan | yes | same actions |
| Sessions and the player | partly | live `swap_exercise` / `adjust_dose` / `end_session`; it cannot start a session |
| The coach in a session | yes | live actions, mid-session messages read aloud |
| Bounds and breaches | yes | `adjust_dose` bounds, `decide` |
| Exercises, figures, how-tos | partly | `swap_exercise`; figures and how-tos come from the programme |
| Step cues | no | the cues are taps, sounds and speech set under device settings (`docs/product/training-and-coach.md:260-280`); the coach's per-step `cue` text in `set_week` is a different thing |
| Player outside the app | no | — |
| Watch: scheduled workouts | no | no action; whether coach-authored weeks reach the Watch schedule was not checked |
| Watch: live workout and heart rate | no | sees `live.hr` at Health words 4 |
| Race last time | no | — |
| After a session: celebration, feedback, debrief | partly | the debrief is an `afterSession` turn; feedback is entered in the UI |
| Heart rate against target | no | sees log heart rate at Health words 3 |
| Progress and the record | no | sees stats |
| Standing, streaks, owed, medals | partly | `write_off_owed`, `credit_workout`, `commit`, `commend`, `weekly_verdict`; medals are device-awarded |
| The standing widget | no | — |
| The coach: who it is, what it may see | no | shares are the person's switches only |
| The coach chat and inbox | no | the inbox is device-derived |
| Talking to the coach, Siri | — | an entry point, not a feature to act on |
| The intake | partly | `ask_intake`, `mark_stale`; no action sets a bank answer |
| Coach running the plan | yes | `set_week`, `set_block`, `weekly_verdict`, `notify`, proactive turns; only the `runsPlan` switch is the person's |
| What the coach can do | yes | the whole action set |
| Workouts outside the plan | yes | `credit_workout` |
| Notifications | partly | `notify` |
| Training settings and loads | no | loads are read-only to the coach |
| Private by design | no | — |

### Food and the kitchen

| Feature | Coach | Via |
| --- | --- | --- |
| Logging what you ate | yes | `log_meal`, `fix_meal` |
| Photos to the coach | yes | photos in the turn, `see_photos`, `note_photo` |
| Saved foods | yes | `save_food` |
| A cooked batch | yes | `save_batch` |
| The Day view | no | — |
| Food Trends | no | — |
| When you eat | no | — |
| The kitchen | yes | `kitchen_set`, `kitchen_add`, `kitchen_use` |
| The week's meals | yes | `set_meal_plan` |
| "I had this" | partly | `cooked` marks a household meal cooked and takes from the kitchen; a meal counts as had when a logged meal that day has its name (`docs/product/food-and-kitchen.md:220-238`), so a `log_meal` with that name counts. No single action does the whole tap. |
| Shopping list | no | derived from the plan **(inferred)**; no tick action |
| Buying level and weekly budget | no | sees `buying` and `budget`; `set_meal_plan` prices are checked against the budget (`over_budget`) |
| Cookbook | no | — |
| Food spend | no | sees weekly totals |
| Households | partly | household meal plans, `cooked`; cannot create or join a household |
| Tonight on Today | partly | households only; the dinner comes from the plan (`set_meal_plan`), and the coach can set who cooks (`cook` on a planned meal; `docs/product/food-and-kitchen.md:365-380`) |
| Children | partly | children's servings in `set_meal_plan`; cannot add a child |
| Weigh-ins and weight | yes | `log_weight` (no undo) |
| Eating to match (meal guide) | no | guide derived from intake answers; sees it |
| What the coach sees of food | — | descriptive |

### Mood

| Feature | Coach | Via |
| --- | --- | --- |
| The Mood switch | no | — |
| Logging a feeling | no | the catalogue marks "coach asking for a log" a placeholder |
| Mood on the Day Dial | no | — |
| Mood with a habit entry | no | — |
| Prompts | no | — |
| Unanswered prompts | no | — |
| Editing a log | no | — |
| Mood history | no | — |
| The Journal | no | — |
| Placeholder views | no | — |
| Mood on Insights | no | — |
| State of Mind | no | — |
| The coach (mood share) | no | sees 14 days of daily means |
| Privacy | no | — |
| Next Insights model | no | — |

### Account, privacy and platform

| Feature | Coach | Via |
| --- | --- | --- |
| Sign-in screen | no | — |
| Forgotten password | no | — |
| Guests | no | — |
| Account Settings | no | — |
| Signing out | no | — |
| Deleting the account | no | — |
| End-to-end encryption | no | — |
| The journal key on a new device | no | — |
| The recovery key | no | — |
| Start a new journal | no | — |
| Backup and restore | no | — |
| Export | no | — |
| Offline and refused changes | no | — |
| App lock | no | — |
| Households as an account matter | no | — |
| Settings | no | — |
| Settings > Preview | no | — |
| About and Diagnostics | no | — |
| Crash reporting | no | — |
| The Mac app | no | — |
| The Apple Watch app | no | — |
| What leaves the device | no | — |

The coach's state and messages are covered by backup, restore, export and deletion (`coach-contract.md:617-625`); it
has no action in any of them.

**Count:** about 150 catalogue rows. The coach does 14 of them in full and 16 in part (by the tables above). The rest it cannot
act on.

## Doc and code disagreements

1. **"Purchase suggestions show Bought it and No. Bought it asks which kit it adds."**
   Docs: `docs/product/training-and-coach.md`, "What the coach can do"; `coach-contract.md` actions table,
   `suggest_purchase` row. Code: no such buttons exist. `PurchaseStatus.bought` and `.declined` are never set, and the
   thread offers only Copy link (`chat_page.dart:1884`). So no path adds kit after a purchase.
2. **"Every Claude switch lives on one page, Settings > Claude in your journal"** (`docs/product/claude-features.md:22`).
   Code: the coach's five switches are on Training › Coach settings, and the Claude page does not mention the coach.

Two notes on the contract's layout, not disagreements:

- Its actions table has no row of its own for `fix_meal`, `save_food`, `note_photo` or `cooked`; it refers to other
  docs. The code knows 33 types (`actions.dart:72-106`).
- `schedule_check_in` is still read on the device but never offered as a tool. The contract says "superseded; still
  read", which matches.

## Open questions for the plan

- Should the brief and the sharing model stay Train-shaped, or become app-wide? Today, mood, habits, Health and calendar
  are opt-ins under Training settings, and notes, urges and day notes never go.
- What should a coach message be able to carry? Today it is text plus change rows, whose buttons are fixed by the row
  type.
- Should Ask's on-device query engine and charts, the Analyst, Say it and Last week in words fold into the coach?
  Or stay separate, cheaper paths? They overlap the coach most.
- Should the daily cap stay in memory per server instance, or become exact?
- Should the inbox (`InboxKind`), which already lists what the app needs today, be the base for "the app comes to the
  user"? And should proactive turns keep needing an app open, or run in the background?
- Should the refusal codes with no words, and the missing Bought it flow, be fixed in the current app or only
  specified for the rebuild?
- How is consent shown to the person? Today the coach's shares are account-wide while the journal features' switches
  are per device. Should the rebuild unify them?
