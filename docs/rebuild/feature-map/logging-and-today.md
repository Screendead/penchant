# Feature map: Logging and Today

**This is Claude's proposal, never a decision.** Every verdict below waits on Jack. Nothing here assumes the answer to
any of the five open calls; where a verdict depends on one, the "Open call" column says which, in plain words.

**Count: 50 features.** 48 rows come from the 20 headed sections of `docs/product/logging-and-today.md`, one row per
section, split only where the verdict differs inside it. 2 rows come from the rules at its top (offline, neutral words);
its other two rules are data contract (end of the table).

Verdicts: Keep 20, Improve 15, Merge 10, Coach 3, Jack 2. No Drop: nothing in this area failed testers outright, and
the rig could not exercise the Watch, widgets, Siri, the Mac, Live Activities or the camera, so silence there is not
evidence of disuse.

## How to read the citations

- `cat:N` is `docs/product/logging-and-today.md` line N (the catalogue).
- `reach:N` is `docs/rebuild/today-coach-reach.md` line N (what the coach does today).
- `inputs §N` is a section of `docs/rebuild/inputs-inventory.md`; `vision (x)` a section of
  `docs/rebuild/uat-against-the-vision.md`.
- Report names ([kev], [maya-2] and so on) link to `docs/uat/2026-12-17/`. Simulated testers, seeded data, a clock
  between 00:15 and 03:50. Rig artefacts are named as such and not counted as product evidence.
- Code is `path:line`. "Inferred" marks what was not checked in code or a report.
- "Checklist" means the opening list of what the app needs from the person today (the vision's "the app comes to the
  user"). Its base today is Train's inbox, `lib/train/home/home_model.dart:337-348`.

## The five open calls, as used below

| Call | Named in the Open call column as |
| --- | --- |
| 1. Is the current app frozen meanwhile? | Nothing in this area depends on it. |
| 2. How much of the journal the coach sees | how much the coach sees |
| 3. Do the eight Claude features become abilities of one coach? | one coach for all Claude features |
| 4. Are routine chat requests handled on the phone, Claude only for open-ended ones? | routine chat handled on the phone |
| 5. What the first build runs on | what the first build runs on |

## Verdicts

| # | Feature | What it does today | Verdict | Best form in the rebuild | Checklist | Evidence | Open call |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Introduction and habit presets | First run: "A journal for your habits", then pick presets (Alcohol, Coffee, Vape and so on) or name one | Improve | Ask first what the person wants to keep (habits, food, training, mood) so Today and the checklist fit from day one; presets offer session-style units ("a vape") beside puffs. The coach can run the same set-up by talk ("I want to cut down on vaping"). | No (first run only) | `cat:23-34`; Nadia used it ([nadia]); habit-only users saw an unwanted training prompt, Zoe confused ([zoe], vision (a)); "I don't count puffs" ([kev]); reach:343 (coach has no part) | how much the coach sees (if the coach runs set-up, it needs the consent in row 2) |
| 2 | "Before you start" note | A personal journal, not medical advice; private; exportable; to acknowledge | Merge | Fold into one first-run consent screen that also says what leaves the phone and, if chosen, what the coach sees. | No | `cat:25`; making an account said nothing on what is uploaded ([nadia-2]); "what leaves the phone" spread over many pages ([nadia], vision (b)) | how much the coach sees |
| 3 | First-log offer | Log something now with a stepper per habit; skippable | Merge | Becomes the first checklist item ("Log your first coffee"), then disappears. | Yes, once | `cat:33` | none |
| 4 | Habit definition | Name, unit or own unit word, category guess, cost and currency, strength (ABV, serving, mg), colour by creation order, oldest first | Improve | Same fields and the same stored shape. The coach gains create and edit ("add a habit for gum", "wine is 13%"), shown as a confirm card; today no action creates or edits a habit. Colour and order rules unchanged. | No | `cat:38-68`; reach:169, reach:344; "puffs" ([kev]); "items" for cigarettes ([tom]); data shape fixed: `docs/rebuild/keep-data-contract.md` | how much the coach sees |
| 5 | Write to Apple Health | Alcohol and caffeine entries written to Health; never read back; Keep or Remove on switching off | Keep | As is. Confirm on a device first. | No | `cat:57-60`; `tech-debt/unverified-on-device/health-reads-and-writes.md`; not testable on the rig | none |
| 6 | Your line | An amount a day or a week; a mark on the tile and a dashed line in Trends; no alerts | Keep | As is. The coach can set or clear it by talk, and offer it from a finding. | No | `cat:61-63`; offered from Insights `lib/widgets/line_offer.dart` (inputs §2); not mentioned by testers | how much the coach sees |
| 7 | Usual food or drink | A food that goes into the food log with each one-tap log of the habit | Improve | Keep, but make the entry and its meal one event: deleting either deletes both, at any age. | No | `cat:64-65`; `tech-debt/offline-and-write-reliability/deleted-entry-or-habit-leaves-its-food.md` | none |
| 8 | Archive, the habits list, missing-key notice | Archive hides a habit, never deletes; Settings > Habits with counts, a "Deleted habit" row for orphans; a habit without its key cannot be edited | Keep | As is, plus archive by talk. The "Deleted habit" orphan row is legacy cleanup (inferred: a fresh client may meet no orphans, but older accounts still can). | No | `cat:69-74`; inferred, not read: the server's orphan cleanup (`functions/cleanup.js`) is the related path | how much the coach sees (archive by talk) |
| 9 | Log button fan and one-tap log | One Log button everywhere; wedges per habit, More, Workout, Weight, Mood, Food; tap logs one now, hold opens the sheet; each entry records how it was logged | Keep | The fast, free path, rebuilt as is. The most praised thing in the test. Keep `loggedVia` (Insights read it). Add an Urge wedge or hold action (row 25). | No | `cat:83-88`, `cat:106`; praised by [liam], [ines], [kev], [maya-2], [tom], [jo], [zoe] (vision (d)); first press lost after a page closed ([kev]): likely rig timing | none |
| 10 | Logged bar with Undo | "Logged 1 drink of Wine at 21:04", Undo 8 s, "What was going on?", queued note after 10 s | Improve | Name the day when it is not today ("Logged 2 glasses yesterday at 21:00"). Offer only actions that fit the item: no "Add food" after a drink. A one-tap log showed the catalogue's wording ([kev]); Maya's save from the sheet said "Activity recorded" ([maya-2]). | No | `cat:89-90`; day not named, "Activity recorded" ([maya-2]); "Add food" after a coffee ([maya]); Undo praised ([ines], [maya]) | none |
| 11 | Amount sheet, editor, delete with Undo | Quantity with Less and More, time dial that follows the clock, date control, strength, tags, urge, note; same sheet edits; delete offers Undo; a failed save never duplicates | Improve | Keep the sheet (praised). Start on the day being viewed, not today. Keep the no-duplicate save. The coach gains edit and delete of the person's entries with a confirm card; today it can only undo its own. | No | `cat:91-103`; opened on Today while Yesterday was shown ([maya]; cause in code not located, inferred from `cat:103` "Logging always returns Today to today"); hold-to-log "a joy" ([maya-2]); reach:345 | how much the coach sees; routine chat handled on the phone (simple edits) |
| 12 | Mac keyboard logging | Cmd-1 to Cmd-9 log a habit; Log menu in the menu bar | Keep | As is in a Mac build. | No | `cat:104-105`; not testable on the rig | what the first build runs on (deferred if iPhone and Watch come first) |
| 13 | "What was going on?" | Note, tags, urge in three steps after a one-tap log, or inside the sheet; fixed tag tree, search, own words, up to 10; six "usual" tags per habit | Improve | Keep the data and the usual tags. Make it one short optional step with search and usual tags first, the tree behind. The coach can attach context by talk ("I was stressed at work") to the entry it just logged. | No | `cat:111-121`; tag list "too much to read" ([tom]); ignored ([kev], [liam]); Insights and Ask read triggers (inputs §2); reach:346 (never sent to the coach) | how much the coach sees (the coach reading or writing tags) |
| 14 | Calendar event offered as a tag | On a Mac, an event that ended in the past hour is offered as a tag | Merge | Into the coach, which already can see calendar busy spans while that switch is on; it can suggest the tag in its log card. If the coach is not allowed calendar: Keep as an on-device suggestion in the tag step. | No | `cat:122`; not mentioned (inputs §2) | how much the coach sees; what the first build runs on (Mac only today) |
| 15 | Note reader pre-selects tags | A Claude feature, off by default: reads the note and pre-selects quoted tags | Coach | An ability of the one coach: when the person writes a note, the coach proposes tags in the same card. If the Claude features stay separate: Improve, offered at the point of use rather than behind a Settings switch. | No | `cat:123-124`; reach:310 (no overlap with the coach today; never sees notes) | one coach for all Claude features; how much the coach sees |
| 16 | Feelings from the mood wheel | With Mood on, feelings replace the Feeling tags, linked to the entry | Merge | Decided with the Mood area's map; logging keeps one link from an entry to a feeling. | No | `cat:125`; mood logger praised ([ellie], [ines]) | none here |
| 17 | Today as home screen | Day picker and menu, Day Dial, food line, feelings, tiles, day note, Tonight, session card, Trends strip; empty and offline states | Improve | Opening shows the checklist first (what the app needs today: due check-ins, today's session, meals, a heavy-day question, anything the coach set), then the day. No test persona's goal was met or pointed to by today's Today. Keep the clear empty states ("A clear day so far", "Nothing on this device"). | Is the checklist | `cat:129-146`; vision (a) every row; asks for one useful thing on top ([raj]), "if it said so the minute I opened it" ([bev]); coach-set walk missing from Today ([bev-2]); food users left Today at once ([jo], [kemi]) | how much the coach sees (what the checklist may draw from) |
| 18 | Day navigation | Arrows, sideways swipe, date opens a calendar; no future days; follows the clock past midnight | Keep | As is, with the date visibly tappable. | No | `cat:134-135`; calendar dots praised ([maya-2]); "Today" not obviously tappable ([maya] confusing words) | none |
| 19 | Habit tiles | Total per habit; tap opens the habit's entries; long press offers Urge and Start a night; line bar; flash on log | Improve | A tile shows its total and a visible +1; this reverses the catalogue rule "A tile logs nothing" (`cat:137`), so it trades a little accidental-log risk ([tom] feared one) for reach. A tap opens a habit page that holds the day's entries, history beyond 30 days and its Trends. Long-press actions become visible buttons on that page. | No | `cat:137-139`; tap wired to `/vices/<id>/activities` (`lib/vice_tracker.dart:882-884`), which logs nothing; dead end ([kev]); "did nothing" ([maya-2], possibly a lost tap); 30 days only and summary card inert ([priya], [sam-2]); theme 8 in `docs/uat/2026-12-17/README.md` | none |
| 20 | Guest expiry warning | A guest account sees a warning before its 30-day expiry | Keep | A checklist item when expiry is near. | Yes, near expiry | `cat:143`; a guest can save a backup but restore needs an account ([chris], [nadia]; theme 15 in `docs/uat/2026-12-17/README.md`; account area) | none |
| 21 | Wide window: Trends beside Today | On iPad or Mac, Trends sits beside Today; arrow keys step the day | Keep | As is in a Mac or iPad build. | No | `cat:144-145`; not testable on the rig | what the first build runs on (deferred if iPhone and Watch come first) |
| 22 | "Last night" heart-rate line | Morning line comparing last night's sleeping heart rate with the usual; opens Insights | Merge | Into the checklist as a morning card the coach can explain. | Yes, mornings | `cat:146-147`; not mentioned; Health untested on the rig | how much the coach sees (Health) |
| 23 | The Day Dial | 24-hour face, beads by time, size and colour; rings for close entries; meals and sessions on the rim in ink; hour arcs past 48 entries; screen-reader summary; motion with a reduce-motion setting | Improve | Keep it: it is Penchant's face. Fix overlapping time labels: hide or group them when beads are close. Keep "colour means habits only", the summary for screen readers and the reduce-motion fade. | No | `cat:151-168`; labels overlap ([liam], [ines], [raj]; the rig's midnight clusters made it worse); `docs/rebuild/keep-themes.md` for Terminal and Neon | none |
| 24 | Mood petals on the dial | Feelings shown as petals outside the rim, Mood on | Merge | Decided with the Mood area's map. | No | `cat:170`; mood does not add to the dial's entry count ([ellie], inputs §4) | none here |
| 25 | Urges and "Still there?" | A stand-alone urge (1 to 5, words); optional "Still there?" 15 minutes later with Passed, Still there, Had one; never in totals | Improve | Same data (`urges`). Reach it from the Log fan ("Urge, didn't have one") and by talk ("had a craving, didn't smoke"). Today it hides behind a tile long press, and the amount sheet cannot go below 1 (`lib/widgets/amount_fields.dart:91`). Keep "Still there?" and its never-naming text. | No | `cat:203-219`; Tom's blocker, half his reason to open the app ([tom]); urge sheet from long press only (`lib/vice_tracker.dart:356`); reach:351 (never sent); notification taps unproven (`tech-debt/unverified-on-device/notification-taps-and-actions.md`) | how much the coach sees (urges are never sent today, and never counted in Ask or the letter) |
| 26 | Random check-ins | Off by default; three quiet "Any urge right now?" prompts a day in a window; answer 0 to 5; baseline for Insights | Improve | These are the check-ins the models need. Offer the switch when an analysis needs it, with the reason in one line, from the checklist or after a log, not only in Settings. The prompts stay at randomly drawn moments: an answer counts only near its drawn moment (`lib/insights/links/link_streams.dart:78-81`) and moments are never tied to app use (`cat:232`), so a checklist row may only offer the switch or a prompt still inside its window. Join with Mood's prompts into one check-in (urge 0 to 5, then a feeling if Mood is on), within one daily budget. | Offer only | `cat:223-239`; found and liked, wanted it offered after logging ([tom]); "0 of 14 days with a mood at a check-in", unexplained ([marcus], [marcus-2]; `lib/insights/links/mood_copy.dart:42`, `lib/insights/links/link_streams.dart:78-81`); hourly prompts over-report (`tech-debt/insights-calibration/mood-before-moment-hourly-prompts.md`); withdrawn prompts recorded as unanswered (`tech-debt/insights-calibration/withdrawn-prompts-recorded-as-unanswered.md`) | none |
| 27 | Daily reminder | Opt-in, "Anything to add to today?" at 21:00, Log something or Clean day | Jack | Question for Jack: with an opening checklist, does a daily reminder still earn a notification, or does it go, leaving notifications for check-ins the models need? Claude leans to keeping it opt-in, since people choose it themselves (inferred). | Would be replaced by it | `cat:247-249`; Pat wanted the buzzing stopped ([pat]); vision (f) | none |
| 28 | Notification rules and settings | Every notification quiet, off until turned on, per device, never names a habit or amount; saving opens the app; system-off notice | Improve | Keep every rule. Add one "Turn off all reminders" switch. Show "Off" when off, not the time. Cut each switch's paragraph to a line. | No | `cat:243-255`; "Reminder 21:00" while all off; asked for one switch ([pat]); wordy switches ([tom]) | none |
| 29 | Heavy-day prompt | Off by default; on a heavy day, one notification "Anything different about today?" opens a day note | Merge | Into the checklist: on the next open after a heavy day, one row asks about that day. No notification unless the person keeps one. Same heavy-day test. | Yes, after a heavy day | `cat:259-269`; "Ask about heavy days" confused people ([tom], [pat]); day notes feed Insights and Ask (inputs §2) | none |
| 30 | Day notes | Up to 2,000 characters about a day; started only from the heavy-day prompt; shown under the tiles | Improve | Can be started on any day from Today and by talk ("note for Saturday: the wedding"). One word for notes: today testers met "notes" and "day notes" as two things. | No | `cat:271-280` ("no other way to start a note on an arbitrary day"); "0 notes, 25 day notes" unexplained ([ben-2]); notes cut off in Ask ([rosa]); reach:355 (never sent) | how much the coach sees |
| 31 | Night out | iPhone Lock Screen counts one habit from now, with a +1 that logs without unlocking; private by default | Keep | As is. It needs iOS 17, so any iOS 26 first build covers it. Confirm on a device. | No | `cat:284-296`; `tech-debt/unverified-on-device/live-activity-app-lock-and-sharing.md`; `docs/rebuild/keep-watch-and-widgets.md:241`; not testable on the rig | none |
| 32 | Read a label | Photo of a can or bottle fills strength, size or caffeine on the phone; nothing kept or sent; never guesses | Merge | One label reader for drinks and food, on the phone, used by the habit form and the coach. Today the coach reads food labels separately through `save_food`. If the coach's label reading stays separate: Keep this reader as is. | No | `cat:300-312`; reach:357; `tech-debt/unverified-on-device/camera-pickers-and-scanner.md` | one coach for all Claude features (if the coach's label reading folds in) |
| 33 | Say it to log (now) | Off by default; say or type what you had; Claude suggests entries to check and save | Coach | Logging by talk is the coach's core ability. Keep Say it's check-before-save card, on-device speech and "the words show before anything is sent". Routine phrases ("two coffees") parse on the phone if that call goes that way. If the Claude features stay separate: Improve, Say it on by default after one consent and reachable from the Log fan and Today. | No | `cat:316-336`; reach:317 ("Strong" overlap via `log_habit`); wanted a box to type her day ([zoe]); coach logged one coffee of two and refused unshared habits ([zoe-2]); inferred: Say it was off by default, so she never found it (hidden, not missing); neither report names it | one coach for all Claude features; routine chat handled on the phone; how much the coach sees (which habits it may log) |
| 34 | Say it for earlier days | Pick 1 to 7 of the last 14 days, describe each, review up to 40 entries marked caught up | Coach | The coach takes "last weekend I had..." and shows one multi-day review card before saving; entries stay marked caught up. If the Claude features stay separate: Keep Say it's Catch up as is. | No | `cat:329-330`; reach:358 (no multi-day review in the coach) | one coach for all Claude features; routine chat handled on the phone |
| 35 | Log widget | Home Screen widget: top 1, 3 or 8 habits; tap logs one; Undo 5 s; "What was going on?" for 5 minutes | Keep | As is: a free, fast path. A neutral-name option stays in the backlog. | No | `cat:344-346`; `docs/rebuild/keep-watch-and-widgets.md:239`; `ideas/later/discreet-mode.md`; not testable on the rig | none |
| 36 | Last week widget | Every habit over the last 7 days | Keep | As is. | No | `cat:347`; not testable on the rig | none |
| 37 | Control | Control Centre, Lock Screen, Action button: logs one of a chosen habit | Keep | As is. | No | `cat:348`; `docs/rebuild/keep-watch-and-widgets.md:240` | none |
| 38 | Siri and Shortcuts: log one | "Log wine in Penchant" logs one; Shortcuts, Spotlight, Action button | Keep | As is: free, works without the coach. "Tell my coach" stays the way into the coach. | No | `cat:355-360`; `docs/rebuild/keep-watch-and-widgets.md:266`; reach:360 | routine chat handled on the phone (whether one intent handles both) |
| 39 | Apple Watch logging | Top habits with today's totals; tap logs one with Undo; holds no key; the iPhone writes | Keep | As is: the Watch connection is a stated keep. Confirm on a real watch; run the Watch model tests in CI. | No | `cat:364-372`; `docs/rebuild/keep-watch-and-widgets.md:106-108`; `tech-debt/ci-and-quality-gates/watch-model-tests-not-in-ci.md`; no Watch on the rig | what the first build runs on (Watch is in the recommended first build) |
| 40 | Watch complications | One habit's total on the face; opens the app on that habit | Keep | As is. | No | `cat:373-374`; not testable on the rig | none |
| 41 | Mac menu bar | Today's habits with totals and +1 each; stays after quit; background sync | Keep | As is in a Mac build. | No | `cat:379-385`; `tech-debt/unverified-on-device/mac-quit-waits-for-sync.md` | what the first build runs on (deferred if iPhone and Watch come first) |
| 42 | Mac quit waits for sync | On quit, waits up to 3 s for pending writes | Keep | As is in a Mac build; prove on a device. | No | `cat:386`; `lib/writes/quit_when_synced.dart:11` | what the first build runs on |
| 43 | Day tally tile flash | A just-logged tile flashes in its colour, its number rolls | Keep | As is, under reduce motion a fade. | No | `cat:140`; card changed at once, "made it clear it worked" ([kev]) | none |
| 44 | Day line | Energy, protein, caffeine from the day's meals; opens Food on that day | Keep | As is; absent when nothing logged. | No | `cat:177` | none |
| 45 | Session card | The day's training; one quiet line into Training if never set up | Merge | Into the checklist: today's session (from the plan or the coach) is a row to start or tick off. No training prompt for people who did not choose training. | Yes, on training days | `cat:179`; coach's walk not on Today ([bev-2]); asked for a "Try a 10-minute stretch today" button ([bev]); unwanted prompt ([zoe], vision (a)) | none |
| 46 | Trends strip | Sparkline of a chosen habit at the foot of Today; raises the Trends sheet | Improve | Keep the way in, with a visible label. Tabs close the sheet when tapped. Verdict wording depends on row 50. | No | `cat:181`; Trends found "by chance" ([priya]); tab bar dead while open ([maya-2], [ben-2], [lena-2], [raj-2]); arrow asked for ([sue]); `tech-debt/accessibility-and-localization/trends-strip-overflow-at-largest-text.md` | none |
| 47 | Tonight | Two-person households: planned dinner, who cooks, use-by items | Merge | Into the checklist for households: "who cooks tonight" as a row. | Yes, households | `cat:183`; reach:477 | none |
| 48 | What's still in you | Preview: estimated caffeine and alcohol remaining as an honest range; a 24-hour view with a bedtime | Improve | Out of Preview. Show bedtime on the chart and in words ("at bedtime, 23:00"); the bedtime setting exists but was not found. Add a "what if" (a coffee at 15:00) in the view and by talk. Nothing stored or sent, as now. | No | `cat:188-199` (`cat:198`: "A bedtime can be set"; `lib/body_load/body_load_settings.dart:17`); "excellent: an honest range" ([maya]); 23:00 not called bedtime, no what-if ([maya]); chart stops before 23:00 ([maya-2]) and wine line barely moved ([maya]), both with the rig's after-midnight clock | how much the coach sees (the coach answering needs strengths and today's entries) |
| 49 | Offline logging, sync pill, refused-write banner | Entries show at once, sync later; Synced or Syncing pill; a refused change shows a banner until dismissed | Keep | As is. | No | `cat:16-18`; "Nothing got logged by accident" ([tom]) | none |
| 50 | Neutral words; no streaks or praise | Never praises, scolds, counts abstinence streaks or colours a total red | Jack | Keep the rule. Question for Jack: may Penchant show (a) resisted urges back to the person and (b) a plain line such as "a bit above your usual" on Today and Trends? Both were asked for; both press on the rule. Claude's view: both can stay neutral (counts and comparisons, no praise). | No | `cat:19`, `cat:218` ("No praise, streaks or counts of urges passed"); "it only shows my failures" ([tom]); "just tell me straight" ([sue]); verdict asks ([raj], [maya], [maya-2]) | none |

Two rules at the catalogue's top carry over as data contract, not features, so they have no row: a day is the local
calendar day and keeps wall-clock times across daylight saving (`cat:11-12`), and what the person writes is sealed with
their key (`cat:13-15`; `docs/rebuild/keep-data-contract.md`).

## Strongest cross-area merges

| Merge | Features (this area and others) | Why | Evidence |
| --- | --- | --- | --- |
| One opening checklist | Today (17), first log (3), guest warning (20), "Last night" (22), the check-in offer (26), heavy-day question (29), session card (45), Tonight (47); Train's inbox (Training); weekly review and Call it (Insights); meals to log (Food) | The vision's "the app comes to the user". Train's inbox already lists what the app needs today, derived on the device. No tester's goal was met by Today. | `lib/train/home/home_model.dart:337-348`; reach:188-190; vision (a); [bev-2], [lena], [ben] asked for cards on Today |
| One logging pipeline | Log fan (9), sheet (11), Say it (33, 34), widgets (35, 37), Siri (38), Watch (39), menu bar (41); the coach's `log_habit` and `log_meal` (Coach); meal logging (Food) | One writer, one Undo, one "how it was logged". The log queue already serves widgets, Siri, Night out, Watch and the menu bar. | `lib/one_event/event_service.dart:219`; `docs/rebuild/keep-watch-and-widgets.md:38`; reach:317 |
| One label reader | Read a label (32); the coach's `save_food` label photos (Food, Coach) | Two readers of the same kind of photo. | reach:357; `cat:300-312` |
| One check-in system | Random check-ins (26), "Still there?" (25); Mood prompts (Mood); the coach's `notify` check-ins (Coach) | Three prompt sources the models read, each with its own settings. One budget answers Pat's buzzing and Marcus's unexplained "check-in". | reach:143, reach:352; [pat], [marcus]; the two `tech-debt/insights-calibration/` prompt items |
| One notes concept | Entry notes and tags (13), day notes (30), note reader (15); follow-up question, tag older notes, tidy my tags (Claude features) | Testers met "notes" and "day notes" as two things; four separate Claude features act on notes. | [ben-2]; reach:310-312 |
| One habit page | Tile tap (19); per-habit Trends and its 30-day limit (Trends) | The tile, its entries and its chart are one subject to the person. | [priya], [sam-2], [kev] |
| Body load answers | What's still in you (48); Trends Units view (Trends); the coach (Coach) | One model of caffeine and alcohol behind the chart, the Units view and the coach's answers. | [maya], [gareth] (Units view leaves counts unchanged, inputs §2) |

## What testers wanted that does not exist

Tagged **missing** (not built) or **hidden** (built, not found).

| Want | Status | Evidence |
| --- | --- | --- |
| Log from the habit tile, or a log control on its page | missing | [kev] (dead end), [maya-2]; `lib/vice_tracker.dart:882-884` |
| Note a beaten craving from the main log path | hidden (tile long press only; sheet floors at 1) | [tom]; `lib/vice_tracker.dart:356`; `lib/widgets/amount_fields.dart:91` |
| See resisted urges counted back | missing; needs Jack (row 50) | [tom] |
| A plain verdict on Today or Trends ("a bit above your usual") | missing; needs Jack (row 50) | [maya], [maya-2], [sue], [raj] |
| The log sheet starts on the day being viewed; the day named in the button and the confirmation | missing | [maya], [maya-2] |
| A "what if" coffee and its effect at bedtime | missing | [maya] |
| A bedtime on the caffeine view | hidden (exists in the 24-hour view, `cat:198`; `lib/body_load/body_load_settings.dart:17`) | [maya], [maya-2] |
| Type or say the day in words from Today or the Log fan | hidden (Say it, off by default; inferred, the reports do not name it) | [zoe], [zoe-2] |
| Count a vape as "a vape", not puffs | missing as a preset; possible today with an own unit word | [kev]; `cat:44` |
| Check-ins offered after logging, not only in Settings | missing | [tom] |
| An explanation of what a check-in is, and how to start one | missing | [marcus], [marcus-2] (searched the + menu) |
| One "Turn off all reminders" switch | missing | [pat] |
| Things the coach set for today shown on Today to tick off | missing | [bev-2] |
| One useful sentence on top of Today | missing | [raj], [bev] |

[alex]: ../../uat/2026-12-17/alex.md
[ben]: ../../uat/2026-12-17/ben.md
[ben-2]: ../../uat/2026-12-17/ben-2.md
[chris]: ../../uat/2026-12-17/chris.md
[bev]: ../../uat/2026-12-17/bev.md
[bev-2]: ../../uat/2026-12-17/bev-2.md
[ellie]: ../../uat/2026-12-17/ellie.md
[gareth]: ../../uat/2026-12-17/gareth.md
[ines]: ../../uat/2026-12-17/ines.md
[jo]: ../../uat/2026-12-17/jo.md
[kemi]: ../../uat/2026-12-17/kemi.md
[kev]: ../../uat/2026-12-17/kev.md
[lena]: ../../uat/2026-12-17/lena.md
[lena-2]: ../../uat/2026-12-17/lena-2.md
[liam]: ../../uat/2026-12-17/liam.md
[marcus]: ../../uat/2026-12-17/marcus.md
[marcus-2]: ../../uat/2026-12-17/marcus-2.md
[maya]: ../../uat/2026-12-17/maya.md
[maya-2]: ../../uat/2026-12-17/maya-2.md
[nadia]: ../../uat/2026-12-17/nadia.md
[nadia-2]: ../../uat/2026-12-17/nadia-2.md
[pat]: ../../uat/2026-12-17/pat.md
[priya]: ../../uat/2026-12-17/priya.md
[raj]: ../../uat/2026-12-17/raj.md
[raj-2]: ../../uat/2026-12-17/raj-2.md
[rosa]: ../../uat/2026-12-17/rosa.md
[sam-2]: ../../uat/2026-12-17/sam-2.md
[sue]: ../../uat/2026-12-17/sue.md
[tom]: ../../uat/2026-12-17/tom.md
[zoe]: ../../uat/2026-12-17/zoe.md
[zoe-2]: ../../uat/2026-12-17/zoe-2.md
