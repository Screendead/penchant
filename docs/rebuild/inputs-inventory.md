# Inputs inventory: what Penchant takes in, and what reads it

Inventory and evidence for the rebuild plan. It proposes nothing, except the short list of open questions at the end.

## How to read this

- Facts come from code, cited as `path:line`. Where only a doc says it, the cell says "doc only" and cites the doc line. Where I inferred, it says "inferred".
- Paths are repo-relative. Test reports are cited as `[name](../uat/2026-12-17/name.md)`. That folder is on the `uat-catalogue` branch and resolves once it merges.
- "Sealed" means the content is encrypted with the user's journal key before it reaches Firestore. Plaintext fields are named.
- Evidence uses four words only. **Used**: the tester did it. **Looked for**: the tester tried to find it. **Complained**: the tester reported a problem. **Not mentioned**: no report names it. Not mentioned is not proof of disuse: the run was a simulator, with no Watch, no widgets and seeded data.
- Evidence is not ranked.

### What the user test was, and its limits

- 24 AI personas drove the app on an iOS simulator against local emulators with seeded history (`docs/uat/2026-12-17/README.md`, section "What this was"). 36 reports: 24 first runs and 12 re-runs (suffix `-2`).
- In first runs the coach was unreachable ("can't be reached from this build" in [ben](../uat/2026-12-17/ben.md), [bev](../uat/2026-12-17/bev.md), [dan](../uat/2026-12-17/dan.md), [jo](../uat/2026-12-17/jo.md), [marcus](../uat/2026-12-17/marcus.md) and others). In the `-2` re-runs the coach answered, but said it could not see habits (see the Coach row).
- Testers named harness effects in their own "Possibly the test setup" sections: a phone clock after midnight with seeded entries bunched between 00:00 and 03:00 ([maya](../uat/2026-12-17/maya.md), [kemi](../uat/2026-12-17/kemi.md), [jo-2](../uat/2026-12-17/jo-2.md)); no Apple Watch ([alex](../uat/2026-12-17/alex.md), [dan](../uat/2026-12-17/dan.md)); a simulator not signed in to iCloud ([chris](../uat/2026-12-17/chris.md), [nadia](../uat/2026-12-17/nadia.md)); Health data seeded by script; lost first taps put down to simulator timing; a coach cost label that may be debug-only.
- Preview switches were on in the seeded accounts. Mood was visible in [ellie](../uat/2026-12-17/ellie.md), [ines](../uat/2026-12-17/ines.md) and [marcus](../uat/2026-12-17/marcus.md); Chapters was "already on" per [priya](../uat/2026-12-17/priya.md); "When you eat" appeared in [kemi](../uat/2026-12-17/kemi.md) (inferred: its switch is `preview.eatingClock`, `lib/train/food/clock/eating_clock_preview.dart:14`).

## 1. Where data is stored

Everything the user owns is in these Firestore collections (`lib/account/account.dart:147-165`; backup leaves out `coachPhotos`, `:170`). Rules: `firestore.rules` (line of each `match` below).

| Collection | Rules line | Holds | Sealing | Plaintext fields |
| --- | --- | --- | --- | --- |
| `vices` | 125 | A habit: name, unit, category, price, line, strength | Field envelope: `viceContentFields`, `lib/data/sealed.dart:24` | `ownerID`, `createdAt`, `archived` (doc only: `docs/architecture/data-model.md:3-9`) |
| `activities` | 163 | One habit entry | Field envelope: `activityContentFields`, `lib/data/sealed.dart:40` | `viceID`, `quantity`, `amount`, `createdAt`, `ownerID`, `updatedAt` |
| `dayNotes` | 202 | A free-text note for a day, plus tags | Born sealed, field envelope, `sealed.dart:57` | `ownerID`, `day`, `createdAt`, `updatedAt` |
| `urges` | 226 | An urge, with an optional outcome | Born sealed, `sealed.dart:67` | `ownerID`, `viceID`, `createdAt` |
| `checkIns` | 247 | A random check-in answer (0-5) | Born sealed, `sealed.dart:75` | `ownerID`, `createdAt` |
| `moods` | 263 | A mood log or an unanswered prompt | Born sealed, `sealed.dart:83` | `ownerID`, `createdAt` |
| `trainingProfiles` | 281 | Training set-up, kit, days, notice settings | Born sealed (`sealed.dart:103` on) | `ownerID`, `createdAt` |
| `trainingSessions` | 300 | A session log: sets, heart rate summary, feedback | Born sealed | `ownerID`, `createdAt` |
| `coachState` | 328 | Intake answers, coach plan, saved foods, switches | File envelope, `sealed.dart:194-203` | `rev` (doc only: `data-model.md:156-160`) |
| `coachMessages` | 350 | The coach conversation | Born sealed | `ownerID`, `createdAt` |
| `coachPhotos` | 502 | Food, label and kitchen photos sent to the coach | File envelope | `ownerID`, `createdAt` |
| `meals` | 363 | A logged meal with items and nutrients | File envelope | `ownerID`, `createdAt` |
| `weighIns` | 386 | Weight, optional waist, neck, hips | File envelope | `ownerID`, `createdAt` |
| `foodSpend` | 409 | A food shop's total | File envelope | `ownerID`, `createdAt` |
| `kitchenItems` | 431 | One item in the kitchen | File envelope | `ownerID`, `createdAt` |
| `mealPlans` | 477 | A week's meals and shopping ticks | File envelope | `ownerID`, `createdAt` |
| `dependents` | 454 | Children the household cooks for | File envelope (`sealed.dart:202`) | `ownerID`, `createdAt` |
| `keys` | 516 | The wrapped journal key record | n/a | n/a |
| `households/{hid}` and sub-shelves | 561 | Shared kitchen, plan, batches, summaries; no `ownerID`; not in `ownedCollections` | File envelope under a household key (doc only: `data-model.md:179-228`) | `members`, `rev`, dates |
| `householdInvites` | 797 | One-time invite carrying the sealed household key | n/a | id derived from the code |
| `summaries` | 820 | Server-written typical amounts per habit | Plaintext, server-written | n/a |

Other device-side stores:

- Sealed device files (doc only: `docs/architecture/sealing-and-backup.md:63-80`): `health-daily`, `samples-*`, `last-report`, `places`, `experiment`, `call-it`, `chapter-names`, `diag-events`, `older-notes`, `letters`.
- Plaintext device files: `health-sync.json` in Caches holds anchors and changed days, no values (same doc, `:80-81`).
- `shared_preferences`: per-device switches and ledgers. Examples: `nudge.enabled`, `nudge.minutes` (`docs/architecture/urges-and-check-ins.md:3-5`), `preview.mood` (`lib/mood/mood_preview.dart:15`), `healthWrite.<uid>` (`lib/health_write/health_write.dart:120`), `moodPrompts.ledger` (doc only: `mood.md:161`).
- App Group: the widget snapshot and `LogQueue` (doc only: `iphone-extras.md:3-12`).

## 2. Habit entries and what hangs off them

An entry is one `activities` document. Entry content is `ActivityContent` (`lib/data/activity_content.dart:34`).

| Input | Entered at | Stored | Sealed | Consumed by | UAT evidence |
| --- | --- | --- | --- | --- | --- |
| **Entry by one tap** (count 1, now) | Log button's wedges, `lib/homepage.dart:306-333`; tile tap; `lib/one_event/event_service.dart:219` | `activities.quantity`, `createdAt` | `quantity` is plaintext | Everything: Today dial and tallies, Trends, Insights, weekly review, Call it, Chapters, report PDF, export, letter, Ask `entries` table (`lib/ask/journal_db.dart:28`), widgets, Watch, `summaries` typicals (`lib/providers/habit_summary_provider.dart:10`) | Used: [kev](../uat/2026-12-17/kev.md), [liam](../uat/2026-12-17/liam.md), [ines](../uat/2026-12-17/ines.md), [zoe](../uat/2026-12-17/zoe.md), most others. Complained: tapping a habit tile has no add button ([kev](../uat/2026-12-17/kev.md)); tile tap does nothing ([maya-2](../uat/2026-12-17/maya-2.md)); a first press of the Log button was lost ([kev](../uat/2026-12-17/kev.md)); "+1 puff" unit ([kev](../uat/2026-12-17/kev.md)). Dial time labels overlap ([ines](../uat/2026-12-17/ines.md), [liam](../uat/2026-12-17/liam.md), [raj](../uat/2026-12-17/raj.md)) |
| **Entry with amount, day and time** (hold the wedge) | Amount sheet, `lib/widgets/amount_fields.dart:22`; editor `lib/vice_activity_editor_page.dart` | `quantity` plus `amount` for decimals, `createdAt` as picked | `quantity`, `amount` plaintext | As above | Used: [maya](../uat/2026-12-17/maya.md), [maya-2](../uat/2026-12-17/maya-2.md) (praised hold-to-log, dial hand, calendar picker). Complained: the sheet opened on Today while Yesterday was shown ([maya](../uat/2026-12-17/maya.md)); time cannot pass "now" so a morning coffee could not be logged at a morning time ([maya-2](../uat/2026-12-17/maya-2.md)); confirmation did not name the day ([maya-2](../uat/2026-12-17/maya-2.md)). Hold-to-log hint seen: [ines](../uat/2026-12-17/ines.md), [tom](../uat/2026-12-17/tom.md) |
| **Urge strength on an entry** (1-5) | `UrgeField`, `lib/widgets/urge_note_fields.dart:56` | `urge` in the entry's sealed content | Sealed | Insights check-in comparison (`lib/insights/check_in_urges.dart`), streams family (doc only: `urges-and-check-ins.md:35-44`), Ask `entries.urge` (`journal_db.dart:28-40`) | Used (seen, not logged as a finding): [tom](../uat/2026-12-17/tom.md) liked the 1-5 question |
| **Entry note** (one line, 500 units) | Amount sheet / editor, `urge_note_fields.dart` | `note` | Sealed | Ask `entries.note`, letter payload (`lib/letter/letter_payload.dart`), note reader (opt-in), export | Not mentioned as an entry-level note. Notes seen only as day notes (below) |
| **Triggers / tags** ("What was going on?") | Picker `TriggerChoices`, `lib/widgets/trigger_picker.dart:364`; prompt after a log; 174-tag tree `lib/data/trigger_tree.dart` | `triggers` (max 10) | Sealed | Insights "What sets it off" (entry triggers, `lib/insights/trigger_amounts.dart`), Trends "What set it off" chart, weekly review top triggers (`lib/insights/weekly_review.dart`), Ask `entry_tags` (`journal_db.dart:43`), report PDF, letter, export | Used: [tom](../uat/2026-12-17/tom.md) opened it. Ignored it: [kev](../uat/2026-12-17/kev.md), [liam](../uat/2026-12-17/liam.md). Looked for a "resisted" tag: [tom](../uat/2026-12-17/tom.md). Complained: "What set it off" in Trends shows only the group, not the tag ([sam](../uat/2026-12-17/sam.md), [sam-2](../uat/2026-12-17/sam-2.md)); Insights "What sets it off" says "Nothing to show yet" while Trends and Ask show triggers ([sam-2](../uat/2026-12-17/sam-2.md)). Used via Ask: [rosa](../uat/2026-12-17/rosa.md), [sam-2](../uat/2026-12-17/sam-2.md) |
| **Calendar suggestion in the tag picker** (busy-hour hint) | Same picker, `lib/insights/calendar_suggestion.dart` | Not stored; becomes a tag if tapped | n/a | Picker only | Not mentioned |
| **Habit definition** (name, unit, category, own unit label) | Onboarding presets `lib/onboarding/presets.dart:15-24`; habit form `lib/vice_form.dart:45` | `vices` | Sealed | Everything above; widgets and Watch snapshots | Used: onboarding in [nadia](../uat/2026-12-17/nadia.md) (picked Alcohol and Coffee). Complained: "puffs" unit ([kev](../uat/2026-12-17/kev.md)). Looked for a bedtime or what-if setting in the habit editor: [maya](../uat/2026-12-17/maya.md) |
| **Price per unit** | Habit form | `costPerUnit`, `currency` | Sealed | Trends spend tiles (doc only: `data-model.md:84-94`) | Not mentioned |
| **A habit's line** (amount per day or week) | Habit form; offered from an Insights card (`lib/widgets/line_offer.dart`) | `lineAmount`, `linePeriod` | Sealed | Today tile bar, Trends dashed line | Not mentioned |
| **Strength** (ABV, serving, caffeine mg) | Habit form Strength section; "Read a label" (below); per-entry `StrengthField`, `lib/widgets/strength_field.dart:10` | `vices` strength fields; entry `abv`, `caffeineMg` | Sealed | Trends Units view, Today alcohol and caffeine lines and "Coffee still in you" curve (`lib/body_load/body_load.dart:13-30`), Apple Health write (below) | Used: [maya](../uat/2026-12-17/maya.md), [maya-2](../uat/2026-12-17/maya-2.md) (caffeine curve "excellent"; wanted a set bedtime and a "what if" test); [gareth](../uat/2026-12-17/gareth.md) and [priya](../uat/2026-12-17/priya.md) (units). Complained: unlabelled "95 mg" under the caffeine tile ([raj](../uat/2026-12-17/raj.md), [raj-2](../uat/2026-12-17/raj-2.md), [maya](../uat/2026-12-17/maya.md)); Units view leaves count tiles unchanged ([gareth](../uat/2026-12-17/gareth.md)); "what is a unit" ([sue](../uat/2026-12-17/sue.md)); Wine line barely moved after logging two glasses ([maya](../uat/2026-12-17/maya.md)) |
| **Day note** (free text, 2,000 units, plus tags) | `DayNoteSheet`, `lib/widgets/day_note_sheet.dart:28`; heavy-day notification opens it | `dayNotes/{uid}_{day}` | Sealed | Today (first line), Insights day tags (`lib/insights/day_tags.dart`), Ask `day_notes` and `day_note_tags` (`journal_db.dart:44-45`), letter, report PDF (if ticked), export, note search | Used: notes quoted back in the letter ([ben](../uat/2026-12-17/ben.md), [ben-2](../uat/2026-12-17/ben-2.md)); Ask day-notes table ([rosa](../uat/2026-12-17/rosa.md): every note cut off, could not read one in full); search ([sam](../uat/2026-12-17/sam.md): "work" found nothing, "day" found 27). Complained: "0 notes, 25 day notes" unexplained ([ben-2](../uat/2026-12-17/ben-2.md)); Investigate cannot read note text ([rosa](../uat/2026-12-17/rosa.md)) |
| **Follow-up question answer** | `NotePanels`, `lib/notes/follow_up.dart` (opt-in) | `followUp*` inside the entry or day note | Sealed | Entry editor and day note sheet only; letter payload (`LetterNote.followUp`, `letter_payload.dart:96`) | Not mentioned |
| **Tag older notes / Tidy my tags** (model-suggested tags) | `lib/notes/older_notes_page.dart`, `lib/notes/tag_tidy_page.dart` (opt-in) | Rewrites `triggers` through `setTriggers` | Sealed | Same as triggers | Not mentioned |

## 3. Urges and check-ins

| Input | Entered at | Stored | Sealed | Consumed by | UAT evidence |
| --- | --- | --- | --- | --- | --- |
| **A stand-alone urge** (1-5, then outcome Passed / Still there / Had one) | `UrgeSheet`, `lib/widgets/urge_sheet.dart:55` (long-press a tile, or a screen-reader action; doc only: `urges-and-check-ins.md:14-17`); "Still there?" notification 15 min later (opt-in) | `urges`, `UrgeContent` (`lib/data/urge.dart:33`) | Sealed | Trends rings on the chart foot and day list (doc only: `urges-and-check-ins.md:34-37`); Insights streams family as an input only (`lib/insights/links/urge_links.dart`); export; backup. Never in totals, Ask, letter | Looked for: [tom](../uat/2026-12-17/tom.md) wanted to note a craving he beat. He held the Log button's wedge, whose sheet logs an entry with count at least 1, and found no way to record "didn't smoke". The report does not mention a tile long-press (inferred: he did not try it) |
| **Random check-in answer** (0-5) | `CheckInSheet`, `lib/widgets/check_in_sheet.dart:18`; notification actions; `lib/vice_tracker.dart:455`. Prompts drawn at random, 3 a day (`lib/reminder/check_ins.dart:14`) | `checkIns`, `CheckInContent` (`lib/data/check_in.dart:29`) | Sealed | Insights check-in urge comparison, streams family; export; backup | Used: [tom](../uat/2026-12-17/tom.md) switched on "Random check-ins"; no report shows one arriving. Looked for: [marcus](../uat/2026-12-17/marcus.md) and [marcus-2](../uat/2026-12-17/marcus-2.md) searched the + menu for a "check-in" |
| **Reminder switches** (daily nudge, weekly review, heavy-day prompt) | `lib/reminder_settings.dart:20`; settings row `lib/settings.dart:343-348` | `shared_preferences`; notifications | Device only | Local notifications. The heavy-day prompt reads the entry history (`lib/reminder/heavy_day.dart`) | Used: [pat](../uat/2026-12-17/pat.md) (found all four switches off, so nothing to turn off), [tom](../uat/2026-12-17/tom.md). Complained: Settings row said "21:00" while every switch was off ([pat](../uat/2026-12-17/pat.md)); "Ask about heavy days" unclear ([tom](../uat/2026-12-17/tom.md)) |

## 4. Mood

Mood is behind a Preview switch, off by default (`lib/mood/mood_preview.dart:15`; `lib/homepage.dart:331-333` hides the wedge without it).

| Input | Entered at | Stored | Sealed | Consumed by | UAT evidence |
| --- | --- | --- | --- | --- | --- |
| **Mood log**: up to two feelings (7 families, 118 words, strength 1-5), about tags, "now" or "today overall", optional note (2,000 units) | Wheel `lib/mood/mood_sheet.dart`; `showMoodSheet` from the Log button (`homepage.dart:331`); prompts after a habit log or a check-in (doc only: `mood.md:147-176`) | `moods`, `MoodLog` (`lib/data/mood.dart:308`); `recordMood` at `lib/mood/mood_sheet.dart:309` | Sealed | Today petals on the dial and mood row; mood page and journal search (doc only: `mood.md:104-146`, `:178-202`); Insights streams family (`lib/insights/links/mood_links.dart`); coach mood share; export; backup; Apple Health State of Mind write. Not Ask, letter, weekly words, Watch (doc only: `mood.md:196-199`) | Used: [ellie](../uat/2026-12-17/ellie.md) (feeling, word, tag, note in under a minute; "lovely and quick"), [ines](../uat/2026-12-17/ines.md) (four taps), [marcus](../uat/2026-12-17/marcus.md) (three weeks of logs). Complained: three of four "More views" say "Coming in a later build" ([ellie](../uat/2026-12-17/ellie.md), [marcus](../uat/2026-12-17/marcus.md), [marcus-2](../uat/2026-12-17/marcus-2.md)); 30-day dot chart unlabelled ([ellie](../uat/2026-12-17/ellie.md)); journal search did not find moods without a note ([ellie](../uat/2026-12-17/ellie.md)); mood does not add to the dial's entry count ([ellie](../uat/2026-12-17/ellie.md)); Trends Compare has no mood option ([marcus](../uat/2026-12-17/marcus.md), [marcus-2](../uat/2026-12-17/marcus-2.md)) |
| **Unanswered mood prompt** | Written by `recordUnansweredMoodPrompt`, `lib/mood/mood_prompts.dart:424` | `moods` (kind `unanswered`) | Sealed | Prompt-odds arithmetic in the streams family | Not mentioned |

Consumer fact that explains one report. The day-after-habit mood links count only moods answered to a random check-in prompt, within a window of the prompt (`moodAtDrawnMoment`, `lib/insights/links/link_streams.dart:78-81`; source classes at `lib/insights/links/streams_from.dart:21-35`; 14-day gate at `lib/insights/links/mood_base.dart:28`; refusal wording at `lib/insights/links/mood_copy.dart:42`). A mood the person logs on their own is class `self` and is not counted there. [marcus](../uat/2026-12-17/marcus.md) and [marcus-2](../uat/2026-12-17/marcus-2.md) logged moods for three weeks and saw "0 of 14" days; both reports say nothing explains what a check-in is.

## 5. Food, kitchen and body

| Input | Entered at | Stored | Sealed | Consumed by | UAT evidence |
| --- | --- | --- | --- | --- | --- |
| **Meal by words** ("Say or type it") | `showFoodSheet`, `lib/homepage.dart:316`; opens the coach chat; coach calls tools that write `meals` | `meals`, `LoggedMeal` (`lib/train/food/meal.dart:212`) | File envelope | Food Day page; Today dial rim; meal guide; Food Trends and "When you eat"; coach request; Insights streams family (food days, `lib/insights/links/body_links.dart`); export | Used: [jo-2](../uat/2026-12-17/jo-2.md) ("a dream"; three meals saved as one lump). Looked for: [jo](../uat/2026-12-17/jo.md) could not type (coach off). Complained: "Say or type it" lands in the training-worded coach chat ([jo-2](../uat/2026-12-17/jo-2.md)); text doubled and pre-filled text hard to clear ([jo-2](../uat/2026-12-17/jo-2.md)); meals after midnight counted as today ([jo-2](../uat/2026-12-17/jo-2.md), [kemi](../uat/2026-12-17/kemi.md)) |
| **Meal repeat** ("as yesterday", saved foods) | Food sheet, one tap (`OneEvent.logAgain`, doc only: `food-and-kitchen.md:26-41`) | `meals` | File envelope | As above | Used: [jo](../uat/2026-12-17/jo.md) ("brilliant"). Complained: tapping a meal too soon closes the sheet ([jo](../uat/2026-12-17/jo.md)) |
| **Photo of a meal or label** | `lib/train/photos/`, `ios/Runner/CoachPhotosChannel.swift:46-64` (camera or picker) | `coachPhotos` (JPEG, about half a megabyte) | File envelope | Coach only (sent on the tap) | Looked at, not used: [jo](../uat/2026-12-17/jo.md), [jo-2](../uat/2026-12-17/jo-2.md) saw "Photo" in the Food sheet and "send fridge photos" in Kitchen |
| **Kitchen contents** | Coach records from photos (`kitchen_set`, `kitchen_add`, `kitchen_use`); editing in the Food place (doc only: `food-and-kitchen.md:105-123`) | `kitchenItems` | File envelope | Shopping list, meal plan checks, "I had this" | Looked for: [jo](../uat/2026-12-17/jo.md), [jo-2](../uat/2026-12-17/jo-2.md) (empty; only route is the coach) |
| **Meal plan and shopping ticks** | Coach `set_meal_plan` (`lib/train/coach/actions.dart:1758`); ticks in the Food place | `mealPlans` | File envelope | Food Meals tab, shopping list, "I had this" | Looked for: [jo](../uat/2026-12-17/jo.md) (no way to plan without the coach), [jo-2](../uat/2026-12-17/jo-2.md) (coach wrote a plan; the Meals tab still said "No meal plan yet"; the coach said plans save once Train is set up; no tick-off list). Code for the refusal: not located (`lib/train/settings/train_settings_page.dart:43` holds the "Train is not set up yet." string only) |
| **Food shop total** (typed or read from a receipt) | `ShopSheet`, `lib/train/food/spend/shop_sheet.dart:74` | `foodSpend` | File envelope | Food Spend tab; coach gets weekly totals only | Looked at: [jo](../uat/2026-12-17/jo.md) found Spend and read it as "only for shops you've already done" |
| **Weigh-in** (kg, optional tape sites) | `WeighInSheet`, `lib/train/body/weigh_in_sheet.dart:83`; Log button wedge once a training profile exists (`homepage.dart:328-330`); weekly notification | `weighIns` | File envelope | Weight page with Health body mass; Chapters; streams family weight trend; coach | Not mentioned |
| **Children for the household** and **household** shelves | Kitchen pages and `lib/household/` | `dependents`; `households/...` | File envelope | Meal guide, shared plan, coach | Not mentioned |
| **Food intake answers** (diet, buying, budget) | Intake sections and Settings > Food | `coachState`, `TrainingProfile` | Sealed | Meal guide `lib/train/nutrition.dart`; coach | Not mentioned |

## 6. Training, Watch and the coach

| Input | Entered at | Stored | Sealed | Consumed by | UAT evidence |
| --- | --- | --- | --- | --- | --- |
| **Training set-up** (birth year, place, kit, cardio, days, time, length, level) | Set-up flow, `lib/train/home/home_actions.dart:382-402`; Settings; `saveTrainingProfile` | `trainingProfiles` | Sealed | The plan (`lib/train/programme.dart`), notifications, the player, coach | Used: [alex](../uat/2026-12-17/alex.md), [bev](../uat/2026-12-17/bev.md), [dan](../uat/2026-12-17/dan.md), [dan-2](../uat/2026-12-17/dan-2.md). Complained: gym kit list has no barbell, rack or machines and the plan used a sofa and a towel ([alex](../uat/2026-12-17/alex.md)); no goal asked ([dan](../uat/2026-12-17/dan.md), [dan-2](../uat/2026-12-17/dan-2.md)); no outdoor place ([dan](../uat/2026-12-17/dan.md)); length defaulted to 45 minutes ([bev](../uat/2026-12-17/bev.md), [alex](../uat/2026-12-17/alex.md)); new plans start at "Week 3 of 16" or "Week 7 of 16" with earlier days "Not logged" ([alex](../uat/2026-12-17/alex.md), [bev](../uat/2026-12-17/bev.md), [dan](../uat/2026-12-17/dan.md), [dan-2](../uat/2026-12-17/dan-2.md)); step 7 text is a wall ([alex](../uat/2026-12-17/alex.md), [bev](../uat/2026-12-17/bev.md), [dan](../uat/2026-12-17/dan.md)); grey button for about 10 s after "Start training" ([dan](../uat/2026-12-17/dan.md), [dan-2](../uat/2026-12-17/dan-2.md)); "Tell your coach about you" questions arrive after set-up ([dan-2](../uat/2026-12-17/dan-2.md)) |
| **Intake answers** (120 questions, 15 sections, all skippable) | `lib/train/intake/intake_page.dart:30`; bank `lib/train/coach/intake_bank.dart:11` (120 entries counted) | `coachState` | File envelope | Plan, meal guide, bounds, coach. On-device suggestions read Health and the last 4 weeks of habits (`lib/train/intake/intake_prefill.dart`) | Seen as a waiting item, not done: [dan-2](../uat/2026-12-17/dan-2.md), [marcus-2](../uat/2026-12-17/marcus-2.md) (coach mentions "the intake") |
| **A session** (sets, reps, load, rest, "End and save") | `SessionPlayerPage`, `lib/train/player/session_player.dart:51` (save at `:861`); log without the player, `home_actions.dart:264`; Watch workouts | `trainingSessions`, `SessionLog` (`lib/train/model.dart:568`) | Sealed | Progress (lifts, medals, standing), Today session card and dial, coach, Insights (`trainMissed`, `insights_report.dart:1509`), streams family, Chapters, export | Used: [alex](../uat/2026-12-17/alex.md) (3 sets), [bev](../uat/2026-12-17/bev.md) and [dan](../uat/2026-12-17/dan.md) (started a timer). Complained: weight starts at 0 and cannot be typed ([alex](../uat/2026-12-17/alex.md)); total "853 Kg" for 3 x 15 x 20 ([alex](../uat/2026-12-17/alex.md)); a session started early is filed under its planned day ([alex](../uat/2026-12-17/alex.md)); no "last time" ([alex](../uat/2026-12-17/alex.md)); empty "How to do it" heading ([dan](../uat/2026-12-17/dan.md), [dan-2](../uat/2026-12-17/dan-2.md)); two Start taps ([bev](../uat/2026-12-17/bev.md)). Praised: player, rest screen, leave dialog |
| **Heart rate during a session** | iPhone and Apple Watch live workout (`ios/PenchantWatch/TrainWorkout.swift:119-123`, `ios/Runner/LiveWorkoutChannel.swift`) | Summary on the session log | Sealed | Heart-rate-against-target; coach (words 4) | Seen as a note only ("No Apple Watch paired"): [alex](../uat/2026-12-17/alex.md), [bev](../uat/2026-12-17/bev.md), [dan](../uat/2026-12-17/dan.md). A Watch prompt on the Coach badge could not be cleared without a Watch ([dan](../uat/2026-12-17/dan.md)) |
| **Coach chat** (typed or spoken) | `CoachChatPage`, `lib/train/coach/chat_page.dart:185`; Coach place `lib/train/coach/coach_place.dart:16`; voice `lib/train/coach/voice/`; "Tell my coach" Siri intent (doc only: `training.md:746`) | `coachMessages`; actions write `coachState`, `meals`, `weighIns`, kitchen | Sealed | Plan changes, food logging, reminders, notes; the server callable `coachTalk` (doc only: `claude-features.md:147`) | Used (re-runs, coach answering): [dan-2](../uat/2026-12-17/dan-2.md) (rewrote a plan with run-walk and dated check-ins; Undo), [bev-2](../uat/2026-12-17/bev-2.md) (gentle walk, a reminder, a saved preference), [jo-2](../uat/2026-12-17/jo-2.md) (food from one sentence, dinner ideas), [zoe-2](../uat/2026-12-17/zoe-2.md) (logged one coffee as 500 ml; refused cigarettes and screen time). Looked for as a general question box: [raj-2](../uat/2026-12-17/raj-2.md), [sam-2](../uat/2026-12-17/sam-2.md), [maya-2](../uat/2026-12-17/maya-2.md), [rosa-2](../uat/2026-12-17/rosa-2.md), [marcus-2](../uat/2026-12-17/marcus-2.md), [ben-2](../uat/2026-12-17/ben-2.md): each got an answer that it could not see habits, sleep or mood, and "nothing is logged". Complained: a cost label on each reply ([bev-2](../uat/2026-12-17/bev-2.md), [dan-2](../uat/2026-12-17/dan-2.md), [jo-2](../uat/2026-12-17/jo-2.md), [marcus-2](../uat/2026-12-17/marcus-2.md), [raj-2](../uat/2026-12-17/raj-2.md), [rosa-2](../uat/2026-12-17/rosa-2.md), [sam-2](../uat/2026-12-17/sam-2.md), [zoe-2](../uat/2026-12-17/zoe-2.md)); Return adds a line instead of sending ([maya-2](../uat/2026-12-17/maya-2.md), [zoe](../uat/2026-12-17/zoe.md), [zoe-2](../uat/2026-12-17/zoe-2.md)); keyboard covers replies ([bev-2](../uat/2026-12-17/bev-2.md), [rosa](../uat/2026-12-17/rosa.md)); the Coach tab is worded for training ([bev](../uat/2026-12-17/bev.md), [raj](../uat/2026-12-17/raj.md), [zoe](../uat/2026-12-17/zoe.md)). A Talk (voice) button was seen, not used ([zoe](../uat/2026-12-17/zoe.md)). In first runs: unreachable, or "Your coach didn't answer" ([bev](../uat/2026-12-17/bev.md), [raj](../uat/2026-12-17/raj.md), [zoe](../uat/2026-12-17/zoe.md)) |
| **Coach sharing switches** (Health, habits, calendar busy times, mood) | Settings > Coach; `lib/train/coach/shares.dart:41,127,187,210,238` | `TrainingProfile`, `coachState` | Sealed | What the coach is sent (doc only: `training.md:677-703`) | Not mentioned by name. The re-run coach said habits "aren't shared" ([maya-2](../uat/2026-12-17/maya-2.md), [rosa-2](../uat/2026-12-17/rosa-2.md), [zoe-2](../uat/2026-12-17/zoe-2.md)) and sent testers to "Train settings" ([zoe-2](../uat/2026-12-17/zoe-2.md)); Settings > Coach showed only "Train is not set up yet." ([nadia](../uat/2026-12-17/nadia.md), [sam-2](../uat/2026-12-17/sam-2.md)) |

## 7. Apple Health (HealthKit)

Read set is `readTypes` (`ios/Runner/HealthChannel.swift:124-136`); version counter `healthReadTypesVersion = 9` (`lib/providers/insights_provider.dart:73`). Metric ids are `HealthMetric` (`lib/insights/health_source.dart:43`). Which metrics are Insights outcomes is `metricCopy` (`lib/insights/insights_report.dart:1423`-`:1515`, a metric missing there is not an outcome). Values are held in the sealed device file `health-daily` (doc only: `insights.md:144`). "Leaves device" means sent to the server; Health values reach the coach only while a sharing switch is on (doc only: `training.md:13-27`, `:677-691`).

| HealthKit type | Metric id | Read at | Consumers | Leaves device |
| --- | --- | --- | --- | --- |
| Sleep analysis | `sleepInBed`, `sleepAsleep`, `sleepAwake`, `sleepCore`, `sleepDeep`, `sleepREM`, `sleepOnset`, `sleepEnd`, `bed` spans | `HealthChannel.swift:125` | Insights outcomes and held-fixed bedtime (`insights_report.dart:1424-1429`); Last night (`lib/insights/last_night.dart`); Trends Health chip (`lib/trends/trends_sheet.dart:316`); readiness (`lib/providers/train_provider.dart`); food link `food.day.lastMeal` (doc only: `insights.md:286`) | Weekly mean only, with the Health switch |
| Heart rate (samples) | `heartRate`, `sleepingHeartRate` | `HealthChannel.swift:125`, samples `:109-112` | Hours after a use, hour before (`lib/insights/hours_after.dart`, `before_use.dart`); sleeping heart rate outcome; session heart-rate summary | Live heart rate and a breach value at words 4 |
| Heart rate variability | `heartRateVariabilitySDNN` | `HealthChannel.swift:33` | Insights outcome; Last night; hours after; readiness | Weekly mean with the switch |
| Resting heart rate | `restingHeartRate` | `:36` | Insights outcome; readiness; intake suggestion | Weekly mean with the switch |
| Respiratory rate | `respiratoryRate` | `:38` | Insights outcome (night window) | No |
| Blood oxygen | `oxygenSaturation` | `:40` | Insights outcome | No |
| Sleeping wrist temperature | `appleSleepingWristTemperature` | `:42` | Insights outcome (night window) | No |
| Steps | `stepCount` | `:47` | Insights outcome; waking estimate when no sleep (doc only: `insights.md:149`); intake suggestion | 14 daily values at words 2 |
| Active energy | `activeEnergyBurned` | `:49` | Insights outcome | No |
| Workouts (start and end) | `workoutMinutes` | `:84`; reads at `:560`, `:618`, `:720` | Insights outcome; intake suggestion (two years); coach | At words 3: type, start, minutes, distance, average heart rate |
| Walking and cycling distance | none (row field `metres`) | `:709-711` | Medals; workout rows | At words 3 (not medal distance) |
| Mindful sessions | `mindfulMinutes` | `:85` | Insights outcome | No |
| State of Mind (iOS 18) | `moodValence` | `:97` | Insights outcome, worded without numbers; own writes skipped (`HealthDays.ownMood`, doc only: `insights.md:161-165`) | No |
| Menstrual flow | `menstrualFlow` | `:132` | Cycle phase held fixed in five comparisons; never an outcome or shown (`insights_report.dart:148,168`) | No |
| VO2 max | `vo2Max` | `:51` | Coach only | Medians with the switch |
| Body mass | `bodyMass` | `:57` | Weight page (`lib/train/body/body_health.dart`); coach | 12 weekly means at words 3 |
| Body fat | `bodyFatPercentage` | `:61` | Weight page; coach | Latest value at words 5 |
| Height | `height` | `:66` | Intake suggestion only | No |

What Penchant writes to Health:

| What | Written at | Switch |
| --- | --- | --- |
| `numberOfAlcoholicBeverages`, `dietaryCaffeine` per entry | `HealthChannel.swift:142-147`; sync `lib/health_write/health_write_sync.dart` | Per habit, off by default, `healthWrite.<uid>` (`lib/health_write/health_write.dart:120`) |
| State of Mind per mood log | `lib/mood/state_of_mind.dart` (doc only: `mood.md:259-273`) | Per device, off by default |
| Workouts run on the Watch | `ios/PenchantWatch/TrainWorkout.swift:121-123` (share access for workouts) | Asked on first workout |

Evidence for HealthKit:

- Used: [sam](../uat/2026-12-17/sam.md) and [sam-2](../uat/2026-12-17/sam-2.md) connected Health through Insights and saw sleep chips in Trends. Health data in every run was script-seeded, and several testers noted thin or made-up sleep data ([sam](../uat/2026-12-17/sam.md), [sam-2](../uat/2026-12-17/sam-2.md), [alex](../uat/2026-12-17/alex.md)).
- Looked for: "+ Health" on Trends sent testers to find Insights ([marcus](../uat/2026-12-17/marcus.md), [sam](../uat/2026-12-17/sam.md), [maya-2](../uat/2026-12-17/maya-2.md)); [sam-2](../uat/2026-12-17/sam-2.md) asked whether late wine affects sleep.
- Complained: the "Connect Apple Health" card still showed after the permission sheet ([sam](../uat/2026-12-17/sam.md), [sam-2](../uat/2026-12-17/sam-2.md)); sleep line has no scale and the readout omits it ([sam](../uat/2026-12-17/sam.md)); wine versus sleep is "Within the noise" with no detail ([sam](../uat/2026-12-17/sam.md), [sam-2](../uat/2026-12-17/sam-2.md)); Ask and Investigate said the journal holds no sleep records after Health was connected ([sam-2](../uat/2026-12-17/sam-2.md); consistent with the Ask tables, which hold no Health column, `lib/ask/journal_db.dart:18-46`).
- Not mentioned: Health writes (alcohol, caffeine, State of Mind), body mass, VO2 max, height, mindful minutes, menstrual flow.

## 8. Other device sources

| Source | Entered at | Stored | Sealed | Consumed by | UAT evidence |
| --- | --- | --- | --- | --- | --- |
| **Calendar** (event times and attendee counts, never titles) | EventKit full access from an Insights card; `ios/Runner/CalendarChannel.swift:63-70`; Mac tag picker switch | Not kept; read each open (doc only: `insights.md:170-175`) | n/a | Insights after-event and busy-day comparisons; tag picker hint; coach busy spans with a switch (14 days) | Looked at, declined: Insights opens with four "Connect" cards and testers skipped them ([marcus](../uat/2026-12-17/marcus.md): felt like being upsold; [priya](../uat/2026-12-17/priya.md): not needed). "Calendar" elsewhere in reports is the day picker. No tester connected it |
| **Reminders** (due and completion times) | `ios/Runner/RemindersChannel.swift:49-56` | Not kept | n/a | Two Insights outcomes: `remindersCompleted`, `remindersMissed` (`insights_report.dart:1492-1503`) | Same as Calendar. No tester connected it |
| **Places** (Core Location visits) | `ios/Runner/PlacesChannel.swift:28-46`; opt-in card on Insights | Sealed device file `places` (doc only: `insights.md:220-250`) | Sealed | Insights place comparison; day length (Daylight); place sheet | Same as Calendar. No tester connected it |
| **Photo library history** (date and location of assets) | `ios/Runner/PhotosChannel.swift:28-30`; "Add history from your photos" on the Places card | Stays inside `places` | Sealed | Naming places; never used as a trigger comparison | Not mentioned |
| **Camera or photo pick for a drink label** | `ios/Runner/LabelChannel.swift:52-66`; `lib/label/label_sheet.dart`; `lib/vice_form.dart:652` | Nothing kept | n/a | Fills the habit form's strength fields (`lib/label/label_reading.dart`) | Not mentioned |
| **Speech** (on-device recognition) | `ios/Runner/SpeechChannel.swift:56-77`; Say it page | Text only, in the composer | n/a | Say it; the coach composer | Seen, not used: [zoe](../uat/2026-12-17/zoe.md) saw a Talk button in the coach box |
| **QR scan** (household invite) | `ios/Runner/HouseholdScanChannel.swift:40-78` | Invite doc | Key under one-time code | Household join | Not mentioned |
| **Power and thermal state** | `ios/Runner/PowerChannel.swift` | Not stored | n/a | Throttles on-device work (inferred from file name and imports) | Not mentioned |
| **Sentence embedding** (on-device language model) | `ios/Runner/SentenceEmbeddingChannel.swift:17-52` | Not stored | n/a | Note search by meaning (`lib/notes/note_meaning.dart`; inferred) | Search used: [sam](../uat/2026-12-17/sam.md), [ellie](../uat/2026-12-17/ellie.md); neither mentions meaning-based matching |

## 9. Logging from outside the app

All doc only unless a line is given: `docs/architecture/iphone-extras.md:3-90`. One mechanism: the app holds a snapshot in the App Group; a log made outside it joins `LogQueue` and the app writes it sealed with `loggedVia` `widget` or `watch` (`lib/widget_bridge/log_queue.dart:117`; `LoggedVia` enum `lib/data/activity_content.dart:27`).

| Input | Entered at | Consumed by | UAT evidence |
| --- | --- | --- | --- |
| Log widget, Last week widget, Log one control, Siri phrases, Night out Live Activity | `ios/PenchantWidgets/`, `ios/Runner/AppShortcuts.swift` | Same `activities` | Not mentioned |
| Apple Watch tap (top 8 habits, 8-second undo) | `ios/PenchantWatch/HabitList.swift`; `ios/Runner/WatchLink.swift:245` | Same `activities`, `loggedVia` `watch`; complications | Not exercised: no Watch in any run. Complained: a Watch prompt on the Coach badge and Watch wording shown to people with none ([dan](../uat/2026-12-17/dan.md), [dan-2](../uat/2026-12-17/dan-2.md)) |
| Watch training workout and live heart rate | `ios/PenchantWatch/Train*.swift` | Session log, Health | Not exercised (no Watch). "Heart rate isn't live" note seen ([alex](../uat/2026-12-17/alex.md), [bev](../uat/2026-12-17/bev.md), [dan](../uat/2026-12-17/dan.md)) |
| Mac menu bar item and `PenchantSync` helper | `macos/PenchantMenuBar/`, `macos/PenchantSync/` | Same queue | Not mentioned (iOS simulator only) |
| Daily and other reminder notifications that open the Log | `lib/reminder/daily_nudge.dart` | n/a | See Reminder switches above |

## 10. Words in, model out

| Input | Entered at | What is sent | Consumed by | UAT evidence |
| --- | --- | --- | --- | --- |
| **Say it** (type or speak a sentence, now or earlier days; opt-in) | `EntryWordsPage`, `lib/say_it/entry_words_page.dart:39`; Log button hub only while a switch is on (`lib/homepage.dart:322-326`; route `lib/main.dart:490`) | The sentence and habit names (doc only: `claude-features.md:114-146`) | Writes entries with `loggedVia` `spoken` or `caughtUp` | Looked for: [zoe](../uat/2026-12-17/zoe.md) and [zoe-2](../uat/2026-12-17/zoe-2.md) wanted to type or say what they did and found only the coach box; neither report mentions Say it (inferred: the switch was off) |
| **Ask your journal** (a question, opt-in) | `AskPage`, `lib/ask/ask_page.dart:101`; menu behind the top-left logo | Question and habit names; the SQL runs on the device over `habits`, `entries`, `entry_tags`, `day_notes`, `day_note_tags`, `days` (`lib/ask/journal_db.dart:18-46`). No mood, urge, check-in, food, training or Health table | n/a | Used: [rosa](../uat/2026-12-17/rosa.md) and [rosa-2](../uat/2026-12-17/rosa-2.md) ("real answer"; heaviest weeks, tags, day notes), [sam-2](../uat/2026-12-17/sam-2.md) (triggers on the second try). Complained: buried in Settings and behind an unlabelled logo ([rosa](../uat/2026-12-17/rosa.md), [rosa-2](../uat/2026-12-17/rosa-2.md), [sam-2](../uat/2026-12-17/sam-2.md)); a question was sent cut short when Ask was pressed straight after typing ([rosa](../uat/2026-12-17/rosa.md), [sam-2](../uat/2026-12-17/sam-2.md)); day notes truncated and unreadable ([rosa](../uat/2026-12-17/rosa.md), [rosa-2](../uat/2026-12-17/rosa-2.md)); unlabelled bars ([rosa-2](../uat/2026-12-17/rosa-2.md), [sam-2](../uat/2026-12-17/sam-2.md)) |
| **Investigate** (the Analyst; opt-in) | Link on the Ask page | Cut results from a figures-only database (doc only: `ask-and-analyst.md`) | n/a | Used: [rosa](../uat/2026-12-17/rosa.md), [rosa-2](../uat/2026-12-17/rosa-2.md) (stress and bad sleep tags in heavy weeks), [sam-2](../uat/2026-12-17/sam-2.md) (said the journal holds no sleep records). Complained: two groupings of "heavy weeks" in one answer ([rosa](../uat/2026-12-17/rosa.md)); an empty question box did nothing ([rosa-2](../uat/2026-12-17/rosa-2.md)) |
| **Letter** (period 1, 3 or 6 months; opt-in) | `LetterPage`, `lib/letter/letter_page.dart:26`; menu behind the top-left logo | Every entry's local time, amounts, notes and day notes, shown in a preview first (`lib/letter/letter_payload.dart`) | Saved sealed file `letters` | Used: [ben](../uat/2026-12-17/ben.md), [ben-2](../uat/2026-12-17/ben-2.md) (liked it). Complained: no 12-month option, found only by hunting, "One passage was left out" unexplained, no share or print |
| **Weekly words** ("Last week in words"; opt-in) | `lib/insights/weekly_words.dart` | Figures only, habits as placeholders | Weekly review | Not mentioned |
| **Note reader** (tag suggestions from note text; opt-in) | `lib/notes/note_reader.dart` | The note text alone | Tag suggestions | Not mentioned |

## 11. Imports and other ways data comes in

I searched `lib/` for file-open entry points (`FilePicker`, `file_picker`, `openBackup`, `pickBackup`), `lib/backup/`, `lib/account/`, and the doc `docs/backup-format.md`. Only the backup flow opens a user file (`lib/backup/backup_page.dart`). I found no importer for another app's data, no CSV importer and no HealthKit-to-entries importer.

| What comes in | Where | Evidence |
| --- | --- | --- |
| Restore from a Penchant backup into an empty email or Apple account (`lib/backup/restore.dart`; refuses a non-empty account; guests refused) | Settings > Privacy and data > Backup | Used: [chris](../uat/2026-12-17/chris.md) and [nadia](../uat/2026-12-17/nadia.md) saved a backup; neither restored. Complained: no "new phone" guidance ([chris](../uat/2026-12-17/chris.md)); a guest can save but not restore ([nadia](../uat/2026-12-17/nadia.md)); the backup saved before a recovery key had been seen ([nadia](../uat/2026-12-17/nadia.md)) |
| Health prefill of intake answers (read on the device, not saved unless accepted) | `lib/train/intake/intake_prefill.dart` | Not mentioned |
| Photo-library history for places | `lib/providers/photos_provider.dart` | Not mentioned |
| Household bring-in of a member's kitchen and children | `lib/household/household_bring_in.dart` | Not mentioned |
| First-launch migrator that seals old plaintext | `lib/crypto/plaintext_migrator.dart` | Not mentioned |
| Presets at onboarding | `lib/onboarding/presets.dart:15-24` (Alcohol, Coffee, Cigarettes, Vape, Cannabis, Energy drinks, Sweets, Gambling) | Used: [nadia](../uat/2026-12-17/nadia.md) |

Ways data goes out, as evidence: export CSV and JSON (`lib/account/export.dart:52-110`: entries, day notes, urges, check-ins, moods, training, food, weigh-ins, kitchen, food spend, photos). Used: [priya](../uat/2026-12-17/priya.md), [priya-2](../uat/2026-12-17/priya-2.md) (clean entries CSV; no "saved" message; 10-15 s spinner). PDF report for a doctor, `lib/report/report_data.dart:15-17` (months are calendar months back from today's): used by [gareth](../uat/2026-12-17/gareth.md), who got "1 month" = 1-17 December with one logged dram instead of nine.

## 12. Who consumes what

Rows are inputs; columns are the main consumers. "x" means the code reads it (checked by file, listed in the sections above); "doc" means only a doc says so.

| Input | Today | Trends | Insights findings | Streams family | Weekly review | Chapters | Ask | Letter | Coach | Report PDF | Export |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Habit entries (count, time) | x | x | x | x | x | x | x | x | x (switch) | x | x |
| Amount | x | x | x (amount findings) | | | | x (`amount`) | x (`amount`, `letter_payload.dart:327`) | x (daily totals) | x | x |
| Strength (ABV, mg) | x (load lines) | x (Units) | no | | | | no | | no | x (`report_data.dart:7`) | x |
| Triggers and tags | | x | x | | x | | x | x | no | x | x |
| Entry note and urge | | | x (urge) | x (urge) | | | x | x | no | | x |
| Day note | x | | x (tags) | | | | x | x | no | x (if ticked) | x |
| Urges (stand-alone) | | x (rings) | | x (input only) | | | no | no | no | | x |
| Check-ins | | | x | x | | | no | no | no | | x |
| Mood | x | | | x | | | no | no | x (switch) | | x |
| Meals, weigh-ins, sessions | x | | x (`trainMissed`) | x | | x | no | no | x | | x |
| Health daily values | | x (chip) | x | x (one link) | | | no | no | x (switches) | | no |
| Calendar, reminders, places | | | x | | | | no | no | calendar busy spans (switch) | | no |

Sources: `lib/ask/journal_db.dart:18-46`; `lib/letter/letter_payload.dart`; `lib/train/coach/shares.dart`; `lib/insights/links/streams_from.dart`; `lib/account/export.dart`; `lib/report/report_data.dart`; `lib/chapters/chapters_provider.dart:26-35` (reads habit range, session logs, weigh-ins); `lib/trends/trends_sheet.dart:316`. Cells for Today, Trends and weekly review beyond the files named come from the architecture docs (`today-and-trends.md`, `insights.md:375-386`).

Other consumers worth naming:

- Call it (`lib/call_it/`, Preview): reads habit totals and planned sessions; its calls live in the sealed file `call-it` and are not backed up (doc only: `insights.md:387-401`). Evidence: [lena](../uat/2026-12-17/lena.md), [lena-2](../uat/2026-12-17/lena-2.md) looked for it ("the game"), found it three menus deep, and could not play on a Thursday.
- Chapters (Preview): evidence [priya](../uat/2026-12-17/priya.md) found the change point in one screen and called it the best answer; found behind the logo menu.
- Experiments (iOS): not mentioned in any report.
- Trends: evidence [sue](../uat/2026-12-17/sue.md), [raj](../uat/2026-12-17/raj.md), [raj-2](../uat/2026-12-17/raj-2.md), [maya](../uat/2026-12-17/maya.md) complain there is no plain "more or less than usual" line; [priya](../uat/2026-12-17/priya.md) and [priya-2](../uat/2026-12-17/priya-2.md) saw a first wine chart at 1Y that showed 51 glasses against about 450, which corrected after switching view (cause not found; testers suggested loading timing).
- Insights page: evidence of reachability only. Many reports reach it through the unlabelled top-left logo menu (for example [marcus](../uat/2026-12-17/marcus.md), [sam](../uat/2026-12-17/sam.md), [lena](../uat/2026-12-17/lena.md), [ben](../uat/2026-12-17/ben.md), [rosa](../uat/2026-12-17/rosa.md), [priya](../uat/2026-12-17/priya.md)); no report shows an Insights finding card with content.
- Year page and body-load: "Your 2026" was seen in a list ([lena-2](../uat/2026-12-17/lena-2.md)); the caffeine and alcohol curve is evidenced in section 2.

## 13. Doc versus code

| Item | Doc says | Code says | Note |
| --- | --- | --- | --- |
| `dependents` born sealed | `docs/architecture/data-model.md:177` ("born sealed the same way") | `dependentsCollection` is in the file-envelope set (`lib/data/sealed.dart:202`) but not in `bornSealedCollections` (`:215-230`) | The effect on the first-launch migrator is inferred, not tested |
| Settings row for the daily reminder | Off by default (`urges-and-check-ins.md:3-5`) | The row shows "Off" when `nudge.enabled` is false (`lib/settings.dart:345-347`) | [pat](../uat/2026-12-17/pat.md) saw "21:00" with all four switches off; [tom](../uat/2026-12-17/tom.md) saw "Off". Unresolved; the UAT build may differ |
| Where the recovery key is | n/a | Backup text says "Settings > Privacy and data > Recovery key" (`lib/backup/backup_page.dart:40-41`) | [chris](../uat/2026-12-17/chris.md) reports text naming "Settings > Account > Recovery key". Not in the code at this commit, so the UAT build or a past text differs |
| Reserved mood `via` values `coachAsked`, `sayItLater` | Reserved, nothing writes them (`mood.md:26`) | Enum only (`lib/data/mood.dart:108`); no other reference in `lib/` | Doc and code agree |
| Meal plan needs Train | Plans are `mealPlans` documents with their own writes (`food-and-kitchen.md:105-113`) | The refusal the coach gave in [jo-2](../uat/2026-12-17/jo-2.md) was not found in the Dart. `train_settings_page.dart:43` holds only the "Train is not set up yet." string | Likely server-side or in the coach's guide; not searched in `functions/` |
| Letter periods | 1, 3 or 6 months (`claude-features.md:86-90`) | Not re-read in code | [ben](../uat/2026-12-17/ben.md) and [ben-2](../uat/2026-12-17/ben-2.md) match the doc |

## 14. Open questions for the plan

1. The coach in the re-runs could not see habits (sharing switch), yet Today holds them. Does the conversational coach read the whole journal by default, and under what consent?
2. Ask reads six tables and no mood, urge, check-in, food, training or Health data. Which of those should a conversational answer reach, and does the privacy line (no rows leave the device) hold for each?
3. Mood-after-habit is judged only on moods answered to random check-ins. Is that the rule the rebuild keeps, and how does a person who logs moods on their own learn what counts?
4. Eight Health types are read for the coach or the intake alone, and Calendar, Reminders and Places were never connected by any tester. Which of these are inputs worth rebuilding?
5. Weigh-ins, kitchen, dependents, households, food spend, the meal guide and the label reader have no tester evidence at all. Is that absence of use or of reach?
6. The existing Firestore documents stay readable and writable: which of the 20 collections must keep their exact shape, and which only need to be readable?
7. Sealed device files (`health-daily`, `places`, `call-it`, `chapter-names`, `letters`, `older-notes`) are not in backup. Do they need to survive a rebuild, or can they be rebuilt from the journal?
8. Which Preview switches (Mood, Chapters, Call it, Eating clock, In your system, Race last time) are inputs or views the rebuild keeps as products?
