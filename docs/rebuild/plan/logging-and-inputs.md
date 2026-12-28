# Logging and inputs

**Approved by Jack with changes on 2026-12-18.** This section owns the one logging pipeline and every
way something gets into the journal: habit entries, urges, moods, the check-in, notes, weight, hand-logged workouts,
"type or say it", and logging from outside the app. Food entry details belong to `food-and-household.md`; this page
defines only how a meal enters the same pipeline.

Citations: `logging N`, `mood N`, `food N`, `training N`, `claude N` are rows of the area maps in
`../feature-map/`; `README §N` is a section of `../feature-map/README.md`; `rule N` is a rule in
`../feature-map/debt-lessons.md`; `spine §N` is a section of `README.md` in this folder; `contract §N` is
`../keep-data-contract.md`. "Inferred" marks Claude's reasoning, not something read in code, a report or a document.

## 1. What the person sees and does

Every input of more than one step is a **flow** (`themes-and-design.md` 4a; Jack's design direction, spine section
1): the whole window, one question per page, Back, a way out, at most one primary. Leaving part-way writes nothing;
the last required page's primary is the only write, and optional pages after it amend the record with their own
Undo (exceptions in `themes-and-design.md` 4a). The prototype's `#log*`, `#label/*`, `#checkin/*` and `#first-run/*`
routes show them: `#checkin/0` to `/2` is the urge and the mood wheel; `#label/0` and `/1` the shutter
and the confirm page.

**The Log button**, on every screen, opens a full-window chooser, "What are you logging?". It lists the person's
habits (oldest first, as today), then **Read a label** (Jack reads labels several times a day; prototype `#log`), then
at most two more rows, **A meal** and **Mood**, where chosen, and a quiet
**Something else** leading to a second page: Urge, Note, Workout, Weight, Log a shop, Type or say it. At most six rows
on a page. Food, Workout, Weight and a shop appear only when their area is chosen or first used by talk, so a
habits-only person never sees a surface they did not ask for (`today-and-needs.md` section 5; rule 4). There is no
Preview switch and no Train gate on any row (mood 1; food 18, rule 4), and no hide-rows setting.

**Logging a habit** is two pages. Page 1, the amount (logging 11): a large stepper, the time as a quiet line that
opens a time page, and **Log** as the one primary. Page 2, optional: "What was going on?" (logging 13), at most five
one-tap answers from the habit's usual tags, "Nothing to add" among them, with search and the full tree behind
"More". The same picker serves entry tags, day-note tags and a mood's "about" tags, so "Work" is one tag everywhere
(mood 4, README §3 "One Journal and search"); the mood-list to trigger-tree mapping is owned by
`insights-and-models.md` (inferred: needed because the lists differ today). Strength, the urge 1 to 5, a note and
"How did you feel?" are optional pages reached from page 2's "More", never controls stacked on page 1. The flow
**starts on the day being viewed** ([maya]); on today any time up to now, on a past day any time (a future entry is
refused with its own words, rule 6). Editing an entry opens the same pages on the record; Delete offers Undo. A failed
save never makes a duplicate.

**After any log** the place it lands on shows one bar naming what happened in full, including the day when it is
not today: "Logged 2 glasses of Wine yesterday at 21:00" (logging 10; [maya-2]), with **Undo** for 8 seconds. The
row that changed flashes and its number rolls (logging 43).

**Habit rows on Today** show the day's count and a visible **+1** that logs one (logging 19; Jack, 2026-12-17: "Yes,
a +1 on each tile"), through `entry.log` with the same bar and Undo, its hit area kept apart from the row's. A tap
elsewhere opens the habit's page: its entries, history, trends and Urge.

### 1a. First run

Seven pages, no guest path (Jack, 2026-12-17), each a title and its controls with no subtitle (Jack, 2026-12-18):
sign in (Sign in with Apple primary, "Use email instead" the quiet secondary), email (only on that path), **What do you
want to track?** (habits, food, training, mood), **Add your habits**, the consent, choose areas (only from "Choose
what"), and **You're all set!** (prototype `#first-run/0` to `/6`). **The consent** is one calm page whose one line
is exactly this (Jack, 2026-12-18):

> Enabling lets your coach get to know you better. Your data is retained for 30 days by Anthropic before deletion, subject to their terms.

**Enable** is the primary, "Choose what" the secondary, "Not now" the way out. "Choose what" is its own page with
every area ticked and each untickable; Calendar reads "Reads busy times only, never titles. Adds the meal blocks you
choose." (`food-and-household.md` section 6). The consent is asked in first run, not after the first log (the lean,
approved with the plan on 2026-12-18). A model-sent `consent` card still starts with nothing ticked
(`coach-kit-and-actions.md` 5.2). Nothing else is asked in first run: no check-ins, Health or key (logging 3, 45).

**Type or say it** opens the coach with the composer focused and the microphone one tap away (section 6). The person
writes "two coffees and a wine last night" and sees a card with three rows to check, each with a stepper, before
anything is saved.

**Nothing praises or scolds.** No streaks, no red totals, no "well done" (logging 50). The bar and every card state
facts in neutral words. Resisted urges are shown back as plain counts, and a plain comparison line with its numbers,
such as "1.8 a day. Usually 1.4.", is allowed (Jack, 2026-12-17: "Both"; never without numbers, his copy rules of
2026-12-18): the urge flow's receipt and the habit page show "3 urges this
week, 2 passed", never "well done" or "great". Urges still never count in totals, Ask or the letter. The comparison
line's words and bands come from `insights-and-models.md` section 3c.

## 2. The pipeline

Every input, from every surface, takes the same five steps. Nothing writes the store another way (spine §4 seam 1;
rule 1: one source of truth for "what was logged").

1. **Draft.** The surface produces one or more drafts. A tap produces one; a sentence can produce many; a multi-day
   review up to 40.
2. **Resolve.** Each draft gets a habit (or none, for a mood or note), a day and time, an amount, and strength if the
   habit has one. A draft that cannot resolve (an unknown habit, a word with no feeling id) stays a draft and asks.
3. **Check.** The same checks run whatever the source: bounds from the data contract (`quantity` an integer of at least
   1 with `amount` for finer values, contract §5; note and tag lengths; strength limits); no future time; no write to a
   locked habit; and the **far-above-usual warning** when an amount is far above that habit's usual single entry. The
   "usual" comes from the one function `insights-and-models.md` owns (rule 1), never a second computation here.
4. **Confirm, only where a person did not just tap.** Taps, widgets, controls, Siri "log one" and the Watch save at
   once with Undo. Anything parsed from words, anything Claude proposed, anything far above usual and any multi-day
   batch shows a **review card** first (logging 33-34; Zoe's two coffees saved as one, [zoe-2]). The card is a message
   kit component owned by `coach-kit-and-actions.md`; the same card appears in the coach, in the Log chooser's "type or
   say it" and on a backfill row.
5. **Act.** Each confirmed draft becomes one typed action (`entry.log`, `urge.log`, `mood.log`, `checkIn.answer`,
   `day.note`, `weight.log`, `session.logWithoutPlayer`, `meal.log`) from the catalogue in `coach-kit-and-actions.md`. The action
   writes through the store, returns a **receipt** (what was written, the bar's words, an undo token) and fires the
   side effects below.

```swift
struct LogDraft {
    var what: What            // habit entry, urge, mood, check-in answer, note, weight, workout, meal
    var day: DayKey           // local calendar day, contract §6
    var at: Date?             // nil: now, or the day's default time
    var source: Source        // which surface made it
    var needsReview: Bool     // set by step 4's rule, never by the surface
}
enum Source { case chooser, flow, row, widget, control, siri, watch, liveActivity, notification,
              need, words(spoken: Bool), backfill, coach, food }
```

**`loggedVia` stays the stored eight values** (`oneTap`, `sheet`, `widget`, `spoken`, `caughtUp`, `watch`, `coach`,
`food`; contract §2.2), because the frozen app reads an unknown name as absent (`lib/data/activity_content.dart:24-26`)
and would drop it on any edit it makes (inferred from that comment; rule 9). So: a habit row's +1 on Today is `oneTap`;
the amount flow, opened from the chooser, is `sheet`; widget, control, Siri and the Lock Screen are `widget` (as today's queue writes them);
the Watch is `watch`; a sentence for today is `spoken`; a sentence or backfill about an earlier day is `caughtUp`; a
Claude-tier action is `coach`; `food` is only read, on old usual-food entries, and never written. A new value would need the frozen app retired first
(`data-sync-and-sealing.md` owns the cutover).

**Side effects after an action**, each in one place: the Needs list recomputes (`today-and-needs.md`); the widget and
Watch snapshot refreshes; the mood prompt at a
habit log rolls its odds (mood 8; in-app logs only, never from outside the app); the "Still there?" check is scheduled
for an urge that asked for it; the follow-up bar shows.

**One undo model** (food "Undo everywhere the coach writes"; rule 3). Every receipt carries an undo token. Undo is the
action's own inverse: delete a created record, restore an edited one's previous envelope. The bar's Undo lasts 8
seconds; after that the person edits or deletes the record itself. The coach undoes **any** of its own receipts by
token, not only the last (fixes `coach-undo-refused-after-it-was-another`). A review card's Save is one receipt for the
whole batch, so one Undo removes all of it.

**Records that belong together are one event** (rule 2). A habit's usual food (logging 7) is cut, so no new linked
meal is ever written; an old one shares its entry's id (contract §2.2), and deleting either deletes both, at any age,
with a test. Moving an entry to another habit is a
delete and a create (the rules never change `viceID`), done as one action with one undo.

## 3. Habits and entries

**Defining a habit** (logging 4). Name, unit or own unit word with its singular, category, price per unit with
currency, a line per day or week, strength (ABV with serving size, grams per standard drink, or caffeine mg), and a
Health write switch for alcohol and caffeine (logging 5: cut on 2026-12-18, back on 2026-12-25; kept per phone). Same fields and stored shape as today (contract §2.1). Colour is
creation order; lists are oldest first. Presets at first run add session-style units ("a vape" beside puffs; [kev]).

The coach creates and edits habits by talk ("add a habit for gum", "wine is 13%") through a confirm card, through the
same `habit.create` and `habit.edit` actions as the form (rule 3; logging 4). Rules refuse a batch that creates a habit
and its first entry (contract §1), so "add gum and log one" is two actions in sequence: the entry waits for the habit's
write to be acknowledged locally, then its own (inferred: the local cache serves the ownership read only after the
habit write lands; `data-sync-and-sealing.md` confirms).

**Other names** (Jack, 2026-12-19, `aliases-1`: "Add other names"; his note: Claude could fill them in, rather
than relying on the person). Each habit carries a short list of other names ("cigs", "smokes" for Cigarettes; "flat
white", "espresso" for Coffee) that typed and spoken logs match, on the phone. They are filled three ways, none of
which asks the person to type a list: a built-in list for every preset and common habit name, on the phone, from the
first build; Claude suggesting names for any other habit when it is made or renamed, in the background, while the
coach is allowed (one small call per habit, the habit's name and unit only; M3); and a correction the person makes on a
review card, which adds the word they used. The habit's page shows them and lets them be removed. Stored as a new
field inside the habit's sealed content, so the rules see nothing new; the frozen app drops it if a habit is edited
there (inferred from its reseal; the Mac keeps the frozen app until it switches), and the next Claude or built-in pass
fills it again.

**Strength and the label reader** (logging 32, Merge; kept by Jack, 2026-12-18). One
reader for drink labels and food labels. At M2 it opens from the Log chooser's "Read a label" row,
the strength page of a habit and of an entry; the meal flow and Food › Foods join with meal logging
(`build-order.md` section 7). The coach can open it too. It is one full-window flow, streamlined to three steps: the camera (a shutter, or a photo chosen), the read result as one confirm page (strength or nutrients, Save as the one primary), and
done, back on the page it came from with the figure filled in and an Undo. No sheet, no extra buttons on the pages it
opens from: one "Read a label" line on each (`food-and-household.md` section 2 has the food side). **The coach's model reads the photo** (Jack, 2026-12-28; `cut-list.md`, "Read a label stays"), sent on the tap that takes or
chooses it, with "The photo is sent to Claude to read" under the viewfinder; it is not kept. Where the coach can't be asked (no
connection, no consent, Food not ticked) the page says so, keeps the photo and offers to try again: the phone's own reading, which
was the first build's, is gone. It never guesses a figure the label does not print: caffeine printed for 100 ml with the size out
of sight asks "How big is it?", and a name out of sight asks for one. A photo of something
else can be sent on to the coach's conversation. What is logged is the drink by its name, with its figures, counted as the habit's,
and the drink is kept as a saved food. A
meal photo goes only when the person attaches it (`coach-brain.md` section 9). An entry's own strength wins over the habit's (contract §5).
The strength page sets it by hand: a drink's percent and size, or milligrams of caffeine. A habit keeps the unit it is counted
in (UK units, grams or a standard drink of so many grams), and a new drink takes the unit the person's others use.

**Price** is stored per unit of measure; spend is measure times price (contract §5). Nothing in the pipeline changes it.

**Archive** hides, never deletes (logging 8); archive by talk is an action with a confirm card. A habit whose key will
not open is "Locked habit" and nothing writes to it.

## 4. Urges

A beaten craving is the single blocker Tom hit ([tom]). The rebuild gives it its own row (logging 25):

- **Urge** under Log's "Something else", on each habit's page, and by talk ("had a craving, didn't smoke"). A flow
  of one-tap pages: which habit (skipped when opened from a habit), strength 1 to 5 in plain words, then an optional
  outcome: Passed, Still there, Had one. "Had one" opens the amount flow on that habit, pre-filled, as today.
- **"Ask me again in 15 minutes"** is the last page's quiet secondary. The notification says "Still there?" and never names
  the habit or strength; its actions are Passed, Still there, Had one (the payload carries only the urge's id).
- It writes `urges`, never an entry with a count of zero: the amount floor of 1 stays (contract §2.2, §2.4). Urges are
  never in totals, Ask or the weekly figures; Insights reads them as inputs only (unchanged rule, `urges-and-check-ins`
  architecture doc).
- Answering, Undo and Delete cancel that urge's pending check; turning the switch off cancels them all.

## 5. Mood

Mood is a normal part of the app; the Preview switch goes (mood 1). Being asked is what stays optional.

- **The wheel** (Jack, 2026-12-18, `mood-1`: "The options on the wheel are better than the current app's"). The live
  field is dropped. The prototype's `#mood-wheel` is the design (mood 2, 3; Jack had often been unable to find the
  family or the word he wanted in today's rings):
  1. **Pick a family.** Seven major feelings on one ring, each a plain word. "Can't say" sits under it.
  2. **Pick the feeling.** The family opens its minor feelings; one tap opens their words.
  3. **Pick the word.** One tap saves. Above every step, a **type to find** field searches every word and its
     synonyms ("knackered" finds Exhausted, "meh" finds Flat), so a word is never lost behind a wrong first tap.
  Then, as today: strength (one touch, lift to save), Undo, "+ Mixed" for a second word, "Right now" or "Today
  overall". Only the word is stored, as today.
- **Vocabulary** (mood 3, Keep, grown). The 118 words keep their ids, pleasantness and energy. **Ids are permanent
  once sealed** (contract §2.6): an old id keeps its meaning forever, a word is only ever added, never renumbered, and
  a new word gets a new id. Each of the 118 already carries pleasantness and energy, so each has its place in the
  field with no mapping table; their old family stays stored for the frozen app and old findings. New words fill the
  wheel's thin minor feelings and grow the total to 172 words (`tracker-tools/mood-vocab/`, moved into the repo with
  M2's mood page); each word, old or new, names its major feeling and minor feeling (new fields; the old family stays
  stored as it is). Each word, old or new, carries a synonym list for
  the search; synonyms are never stored, only the word's id. A mood logged in Swift with a new id is safe in the frozen
  app, on a phone or the Mac (checked on `master`): its reader keeps any word id and any extra keys on a feeling and
  writes them back unchanged (`lib/data/mood.dart:172-192`, `:214-220`); an unknown word shows as its family's name,
  an unknown family as "A feeling" (`lib/mood/mood_display.dart:26`, `:56`, `:65`), and an unknown family takes the
  fallback colour (`lib/design/mood_palette.dart:93`). So the new words are offered from the start, with no gate. A number for mood typed or said to Coach ("a 7 for mood") saves nothing by itself: Coach's reply shows the wheel, opened on its pleasant side for 6 to 10, its middle for 5 and its unpleasant side for 1 to 4, and one more tap picks the word; the rest of the phrase saves at once (Jack, 2026-12-19, `mood-number-2`). The coach maps a spoken word to an id on the phone
  through the same synonym list; an unclear word ("off") gets a `question` card with its three nearest words as
  one-tap answers.
- **One flow for logging and editing** (mood 11): today there are two with different word pickers. Editing opens
  the same pages on the record.
- **About tags** use the shared tag picker (section 1). **Notes** on a mood are notes (section 8).
- **With a habit entry** (mood 7): the amount flow's optional "How did you feel?" page links the mood to the entry by id
  (`activity`). The Feeling area of the trigger tree retires for everyone; old Feeling tags still read, as feeling
  words (README §5).
- **At a habit log** (mood 8, Keep): the mood page opens after an in-app log every time, 1 in 3 (default) or never; never
  for logs from outside the app.
- **Stored** in `moods` with `via` `wheel` (kept as the stored value for the new page), `entrySheet`, `checkIn` or `coachAsked`, and `promptKind` where a prompt
  asked. Unknown keys are carried and written back, as today (contract §2.6); the Swift reader must do the same (rule
  9).
- **State of Mind** (mood 19) is cut (`cut-list.md`): no mood is written to Health. Reading State of Mind skips
  Penchant's own old writes.
- **Today**: the petal appears and the line under the dial says the mood counted ([ellie]).

## 6. Type or say it

One way in, two tiers, one card (logging 33-34, Coach; claude 12, Merge; decisions 3 and 4).

**What the person does.** "Type or say it" in Log's "Something else", the coach's composer, and a backfill page all open the same
composer. Return sends ([maya-2], [zoe]). The microphone transcribes on the device; **the
words show in the box before anything is sent** (logging 33). The reply is a review card: one row per thing said, each
with its habit, amount and unit ("2 coffees"), time and day, and a stepper. Save writes them all as one receipt.

**Speech.** iOS 26's `SpeechAnalyzer` with `SpeechTranscriber` on the device; where `SpeechTranscriber.isAvailable` is
false (older phones), `DictationTranscriber` (Apple, Speech framework documentation; WWDC25 session 277). Nothing
leaves the phone to transcribe. `SpeechTranscriber` does not run in the Simulator (it needs the Neural Engine; Apple
developer forums), so its proof is a device run (rule 10; `build-order.md`).

**The phone tier parses first** (decision 4; owned by `coach-brain.md`, which this section feeds). The floor is a
deterministic parser over the person's own vocabulary: habit names and their unit words, number words, "a", "another",
"a couple" (asks), units and sizes ("a pint", "500 ml"), times ("at 3", "this morning", "last night"), days
("yesterday", "on Saturday", up to 14 days back), and "had a craving", "feeling anxious", "weighed 82". It runs
offline, free, instantly. On phones with Apple Intelligence, the on-device Foundation Models framework may also fill
the same `LogDraft` type through guided generation (Apple, Foundation Models documentation; WWDC25 session 286); it is
optional, since not every iOS 26 phone has it, and its output passes the same checks. It is not in the first build:
it arrives in the build after (spine 3a, decision 14; `coach-brain.md`, Questions for Jack).

**Claude when the phone cannot.** A sentence the phone tier cannot fully resolve ("the usual Friday, minus the second
bottle") goes to the coach pipeline, under the one consent (decision 2). **What leaves the device:** the sentence and
what `coach-brain.md`'s endpoint needs to resolve it (at least the habit list with units). Claude returns proposed
actions; the server and the phone check them against the same schemas (spine §4 seam 1); the person sees the same card.
Nothing is written until Save. There are no guest accounts (Jack, 2026-12-17); an unverified email gets the phone
tier only, and says so in one line when a sentence needs Claude.

**Rules the card keeps** (claude 12 and Say it's checks joining the coach): one row per amount said ("two coffees" is
one entry of quantity 2, never one of 1); the far-above-usual warning on its row; a habit the person does not have is
offered as "Add a habit: gum?" rather than refused, never "not shared" ([zoe-2]; decision 2 removes the per-area share
for logging); entries about earlier days are `caughtUp`; a multi-day card writes in chunks that respect the rules'
20-access-call limit per batch (contract §1), still as one receipt.

## 7. The check-in

The one prompt the models need on time (README §3 "One check-in"; logging 26, Improve; mood 9, Improve; mood 10, Keep).
It replaces the separate "random check-ins" and "mood at a check-in" settings with one thing called **check-in**
everywhere: in Settings, on the notification, on Today and in the coach.

**Why it exists, in the words the person sees:** "A few quick questions at random times. They let Penchant compare how
you feel when you use a habit with how you feel the rest of the day." One line, shown wherever it is offered.

**Where it is offered.** Never switched on silently. One offer, held by the Needs engine (`today-and-needs.md`
section 2, "One owner per offer"): the "Start check-ins" Set-up row on day 3, or sooner when a model starts waiting
for them. Insights results that wait for check-ins say so ("needs 14 days of check-ins; you have 3", instead of
Marcus's bare "0 of 14", [marcus], [marcus-2]) and the coach, asked a question that needs them, shows the same
offer: both read its state. After "No thanks" the app never raises it again; it shows only when the person asks for
something that needs check-ins, and Settings always has the switch. No first-run offer: first run asks only the coach consent, and day 1 nothing beyond the
first log (`today-and-needs.md` day-1 fixture).

**What it asks.**
1. "Any urge right now?" 0 to 5, one tap (any habit; the answer names none). Stored in `checkIns` as today: `strength`
   0 to 5, `promptedAt`, `zone`, `answeredVia` (contract §2.5).
2. Then, if the person logs moods at all (has logged one in the last 30 days, or said so at first run), the mood page, on
   a second page under the same progress step. Stored in `moods` with `via: checkIn`, `promptKind: checkIn`, `promptedAt`.
Either step can be answered "Not now"; both together take two taps. The urge answer is written on the first page,
so leaving on the mood page keeps it (`themes-and-design.md` 4a).

**When and how often.** The person sets a waking window (default 09:00 to 21:00, at least 3 hours) and a pace: **off,
once, or up to three times a day**, starting at once a day and rising only when a pattern needs it (Jack,
2026-12-18; spine 3a, decision 1). Moments are drawn with a secure random source, one uniform moment in each
equal block of the window, several days ahead, and **never redrawn on app open**, because a moment tied to app use is
not a fair sample (`lib/reminder/check_ins.dart`; `lib/insights/links/link_streams.dart:78-81`). A new window or pace
redraws all. Today's hourly pace goes: it over-reports (`mood-before-moment-hourly-prompts` debt item), and rule 11
says a pace ships only with its null simulation passing; `insights-and-models.md` runs it for both paces.

**The daily budget.** Check-ins and the coach's own check-ins share one off switch (README §3), and stay separate
records. The coach's own check-ins sit outside the random budget: at most 1 a day on top of the pace, never taking or
removing a random moment, and never within 30 minutes of a drawn moment, so they do not bias the sample (spine 3a,
decision 2). iOS holds at most 64 pending notifications per app (`lib/reminder/check_ins.dart:16-18`), so check-ins keep at
most 21 pending (7 days at three a day; `today-and-needs.md` section 6 holds the whole budget). `today-and-needs.md` owns the whole notification budget and the
"Turn off all reminders" switch, which withdraws these.

**How it notifies.** A quiet notification (no sound; standard interruption level, so it shows on the Lock Screen and
the paired Watch): title "Check-in", body "Any urge right now?". It names no habit, amount or feeling. Long-press
actions 0 to 5 answer step 1; a tap opens the check-in flow at its first page. Today these actions open the app, because the
journal key is not available to a background handler (`urges-and-check-ins` architecture doc). The design keeps that:
check-in answers are foreground (`data-sync-and-sealing.md` section 4, the key outside the foreground) until the M0
probe shows the key readable there; Jack allowed Lock Screen and Watch answers (2026-12-18).

**In the walk-through.** While a drawn moment is unanswered and **still counts** (60 minutes after it), it is a
walk-through step of two pages, the urge and the mood, headed "Check-in, 14:20, still counts for 38 minutes", or its
notification. Today never lists it. After that the step goes (README §3 chose "only while it still counts"). An answer
after 60 minutes the same day is still saved and shown; it then counts as a self-logged mood, not a check-in.
Self-logged moods also count toward "mood the day after a habit", with an adjustment (Jack, 2026-12-17: "Also count
self-logged moods, adjusted"; `insights-and-models.md` section 5 designs it). So the step reads "Check-in, 14:20,
counts best for 38 more minutes", and every result says what counted ("from 9 check-ins and 23 moods you logged").

**Unanswered and withdrawn.** A moment that passes its 60 minutes unanswered is recorded as an unanswered prompt
(`moods`, `kind: unanswered`), as today. A prompt withdrawn by turning check-ins off, by "Turn off all reminders" or by
changing the window is **not** recorded as unanswered and writes nothing to the server; the phone's sealed prompt file
keeps each prompt's drawn moment, odds and state (withdrawn among them) for the engine (fixes
`withdrawn-prompts-recorded-as-unanswered`; rule 6; spine 3a, decision 3).

**Per device, not synced.** The drawn moments stay on the phone that draws them; the Watch shows the phone's
notifications. No new collection is needed (coexistence, spine §5). The frozen Flutter app on the Mac keeps its own
off-by-default switch; the Settings line says "Check-ins on this iPhone" so the two cannot be mistaken for one
(inferred: someone with both on would get both).

**The next-morning training check** (training 15) stays a separate record and its own 09:00 notification, inside the
same budget and off switch; it is designed by the training owner. The heavy-day question (logging 29) is cut
(`cut-list.md`, approved 2026-12-18); the heavy-day test stays in the engine.

## 8. Notes

One word, "note", and one Journal (README §3 "One Journal and search"; logging 30; mood 5, 13). Storage is unchanged:
an entry's note (one line, 500 characters) lives on the entry; a **day note** (2,000 characters plus tags) is
`dayNotes/{uid}_{day}`, one per day (contract §2.3); a mood's note lives on the mood.

- **Write a note** is a row in Log's "Something else" and on The day, for any day, not only after a heavy day
  (logging 30). A second note on the same day appends to that day's note with a blank line (inferred: the document id
  allows one per day). By talk: "note for Saturday: the wedding".
- Notes are sealed; whether the coach reads them is the consent's list (decision 2). Tag suggestions from a note are a
  coach ability shown in the same card (logging 15, Coach); **what leaves the device** is the note text, under the
  consent, and only when the person taps "Suggest tags" or has that ability on.

## 9. Weight and workouts by hand

**Weight** (food 18, Improve; rule 4). A Weight row for everyone, no training profile needed. One page, a large stepper in kg or
lb by the units setting; waist, neck and hips are an optional second page; and writes `weighIns` (file envelope, contract §2.9).
Health body mass is read for the Weight page (unchanged read set). The weekly reminder becomes a Need on the
person's chosen day; it notifies only if they ask. By talk: "weighed 82 this morning" is a phone-tier parse with Undo.

**A workout by hand.** The Workout row opens today's planned session if there is one (Start, or "Log it without the
player", training 4). Otherwise "Log a workout", a flow: type, then start and minutes, then optional distance and effort. It writes a
session log of the kind "outside the plan" (training 26), so it counts in Progress and Insights like a Health workout
no session covers. The session log's shape and the player belong to the training owner (`watch-and-system.md` holds
the player); this section only routes the draft. A workout Health already holds is offered as a Need ("Count
Tuesday's run as Wednesday's session?") rather than typed twice.

## 10. Food enters the same pipeline

Log's "A meal" opens `food-and-household.md`'s meal flow. Whatever it produces (a typed meal, "as yesterday", a saved
food, a photo the coach read) reaches this pipeline as a `meal.log` draft with a day and time, and gets the same
review rule, the same bar naming the day, the same undo token and the same offline behaviour. A meal logged after
midnight shows the bar's day and a one-tap "Move to yesterday" ([jo-2], [kemi]; inferred remedy). The stored day stays
the local-midnight day; the late-night window to 05:00 is the engine DayModel's rule (spine 3a, decision 4). A habit's usual food
(logging 7) is cut (section 2).

## 11. Logging from outside the app

Every outside surface is a thin caller of the same actions (spine §4 seam 1); `watch-and-system.md` owns the surfaces
themselves.

**The queue.** Extensions and the Watch hold no journal key. A widget, control, Siri log or Watch tap
makes a request (habit id, time, source; no content) that the app's own process carries out through the store's
outbox, at once where the intent runs in the app process (`watch-and-system.md` section 2). Only a request made
outside the app process waits, in the store's App Group handoff file, for the app's next run, as today's queue does
(`keep-watch-and-widgets.md` §5). The key stays out of every extension, and each request becomes a `LogDraft` with source `widget` or `watch` and runs the
pipeline's checks before the write. A queued log that fails a check (archived habit) shows as a Need page, never a
silent drop (rule 6).

- **Widgets** (logging 35-36, Keep): the Log widget logs one with Undo for 5 seconds and "What was going on?" for 5
  minutes; a "next on your list" widget beside it. The Last week widget (logging 36) is cut (`cut-list.md`, approved 2026-12-18) (README §3 "Widgets").
- **Controls** (logging 37, Keep): "Log one" for a chosen habit in Control Centre, the Lock Screen and the Action
  button. On watchOS 26 controls from the iPhone appear in the Watch's Control Centre too, and a Watch app can offer its
  own through the Control Widget API (Apple, "What's new in watchOS 26"; WWDC25 session 334).
- **Siri, Shortcuts and Spotlight** (logging 38, Keep): "Log wine in Penchant" logs one with no coach, free and offline.
  App Intents gain amount and day parameters ("Log two wines yesterday in Penchant") and show the result as an iOS 26
  interactive snippet with an Undo button (App Intents interactive snippets, WWDC25 session 275). Intents for an urge, a
  mood and a weight join it, each calling its action. "Tell my coach" from Siri is cut (claude 10, `cut-list.md`, approved 2026-12-18); no
  intent may close or replace a running session (rule 8; `siri-tell-my-coach-ends-a-running-session`).
- **Lock Screen**: the control above, and the check-in and "Still there?" notification actions. Night out (logging
  31) is cut (`cut-list.md`, approved 2026-12-18).
- **The Watch** (logging 39-40, Keep): top habits with today's totals, tap to log with Undo, complications that open
  the habit. The Watch gains an Urge action on each habit row (inferred value from [tom]; `watch-and-system.md`
  decides). Mood and notes stay on the phone in the first build.

**No evening "Anything to add to today?" notification** (Jack, 2026-12-17: "Drop it"). The morning Need page for
yesterday's gaps replaces it (section 12). Nothing of today's 21:00 reminder is built; its old local schedule is
cancelled on first launch of the Swift app, as part of moving notifications to the new budget.

## 12. Backfilling, editing, undo and offline

**Backfilling yesterday** (what-the-app-needs §1; logging 34). Three ways, one pipeline:
- From any past day on The day, Log and its flows start on that day; the bar names it.
- A Need in the morning when a habit the person logs on most days has nothing yesterday: "Nothing logged for
  Coffee yesterday. Add it?" opens a page per missing habit with a stepper and a "type or say it" line scoped to
  that day. Proposed gap rule: a habit with use on at least 4 of the last 7 such weekdays, looking back up to 2 days,
  owned and tuned by `today-and-needs.md` (inferred).
- By talk, "last weekend I had…", up to 14 days back, as one multi-day review card (`caughtUp`).
A Need is cleared by adding, or by "Nothing", which answers it (rule 6: every answer can be "nothing").
"Clean day" is saved (Jack, 2026-12-17: "Save it"): "Nothing" runs `day.markClean`, which writes a
`dayStates/{uid}_{day}` document (`data-sync-and-sealing.md` section 8; never a field on `dayNotes`), so the models can
tell a day with none from a day not logged. It names the habits it covers (the row's habits, or all on a day-level
"Nothing"); logging one of them later that day removes that habit from the record, and Undo deletes it.

**Editing.** Every record opens its own flow on the record (entry, urge, mood, note, weight); the coach edits by words ("make
that tired, not anxious", "that was two, not one") with a card showing the change and Undo. Check-ins have no update
rule (contract §2.5), so editing an answer deletes and re-creates it as one action with one undo. Edits keep every
stored field the app does not know, so a frozen-app reader loses nothing (rule 9).

**Undo** is section 2's model: 8 seconds on the bar, 5 on a widget, then the record's own Delete with Undo.

**Offline.** Every tap, flow, phone-tier sentence, urge, mood, check-in answer, note and weight works with no network
and shows at once (logging 49, Keep). Writes go to the store's durable queue before the action returns, and survive a
quit (rule 7; `data-sync-and-sealing.md` owns it. Whether the Firestore SDK's own cache is that durable queue or a
journal of drafts sits in front of it is that owner's call; Claude did not confirm in Firestore's documentation that
pending writes survive a kill, so it is not assumed here). A sentence that needs Claude waits with "Sends when you're
online", or the person edits it into something the phone can parse. The sync pill shows Synced or Syncing; a refused
write shows a banner naming the reason in its own words (rule 6).

## 13. What leaves the device

| Input | What leaves | Where to |
| --- | --- | --- |
| Entries, urges, moods, check-ins, notes, weights, workouts, meals | Sealed content, plus the plaintext fields the data contract names (`viceID`, `quantity`, `amount`, `createdAt`, `ownerID`; day key on day notes) | Firestore |
| Speech | Nothing; transcribed on the device | — |
| A sentence the phone tier parses | Nothing until saved; then the entries above | Firestore |
| A sentence that needs Claude | The sentence and what the endpoint needs (at least habit names and units), under the one consent | The coach callables (`coach-brain.md`) |
| Photos | A label's, on the tap that takes or chooses it, not kept; or one they attach for the coach, which is then kept sealed and sent again when the coach asks to look back | The coach; Firestore, sealed |
| Health writes (workouts, and the drinks or caffeine of a habit whose switch is on; State of Mind is cut) | Written to HealthKit on the phone; the coach is told how a habit's switch stands, nothing else | Apple Health, per its own sync |
| Notifications | No habit, amount or feeling in any title, body or payload | Apple's notification service carries nothing of the journal: all are scheduled locally |

## 14. Verdicts in scope

Honoured as mapped: logging 3, 4, 6, 8, 10, 13, 19 (Jack: +1 on each tile), 25, 26, 28, 30,
32, 33, 34, 35, 37-40, 43, 49, 50 (Jack: plain counts, no praise); mood 1, 4, 5, 7-11, 21; food 18; training 4, 15, 26; claude 12. Out of this section:
logging 1-2, 17-18, 20-24, 44-48 (`today-and-needs.md`), 12, 21, 41-42 (Mac, later), 14 (Calendar tag; below), 15
(coach ability, `coach-brain.md`), 27 (dropped by Jack, section 11). Cut by `cut-list.md` (2026-12-18): logging 5, 7,
22, 29, 31, 36 and mood 19.

Logging 14 follows README §3 (insights' form, an on-device suggestion in the tag step). Calendar stays an input (Jack,
2026-12-17: "Calendar only, for now"), so the tag step may suggest from the calendar; Reminders, Places and photo
history are not read and suggest nothing.

**One adjustment, not an overrule:** mood 9's "due check-in stays until the end of its day" yields to README §3's
"only while it still counts", as the feature map already reconciled. **Overruled by Jack's design direction** (spine
section 1): logging 9, the Log fan (seven testers praised it, `cut-list.md`), becomes the full-window chooser, keeping
its one-tap habit log as each row's +1 on Today; mood 2 and 3, today's wheel and its rings, become the three-step
wheel of section 5 with the vocabulary grown (Jack, 2026-12-18), old ids unchanged; logging 11, the single amount sheet, becomes the amount flow with
the same fields on optional pages.

## Seams I assumed

- `coach-kit-and-actions.md`: actions `entry.log`, `urge.log`, `mood.log`, `checkIn.answer`, `day.note`,
  `weight.log`, `session.logWithoutPlayer`, `meal.log`, `habit.create`, `habit.edit`, `habit.archive`, each with an inverse for undo
  and receipts that carry an undo token; the review card and the confirm card as message-kit components; undo of any
  coach receipt by token.
- `coach-brain.md`: the phone tier takes this section's parser vocabulary and returns `LogDraft`s; the router sends
  unparsed sentences to an endpoint that returns proposed actions checked on both server and phone; unverified
  emails get the phone tier only (there are no guests).
- `data-sync-and-sealing.md`: a durable write queue that survives a quit; local acknowledgement of a habit write before
  its first entry; unknown fields kept on rewrite in every collection this section writes; the App Group handoff file keeps no
  content and no key in extensions; a decision on whether the notification handler may seal (the check-in answer); the
  Clean-day record (`dayStates`).
- `today-and-needs.md`: Need pages for a due check-in, yesterday's gaps, the weigh-in day and
  failed queued logs; the whole notification budget and "Turn off all reminders"; which Needs may notify.
- `insights-and-models.md`: the one "usual amount" function behind the far-above-usual warning; the null simulation for
  both check-in paces; the tag mapping between mood "about" tags and the trigger tree; how check-in
  answers and unanswered prompts are read.
- `watch-and-system.md`: widgets, controls (iOS and watchOS 26), App Intents and snippets, the Watch list and its Urge
  action, the training player and the session log's shape.
- `food-and-household.md`: the meal flow produces a `meal.log` draft with a day and time. (Usual foods, logging 7,
  are cut.)

## New questions for Jack

1. *(Decided, Jack, 2026-12-18: allow both, Lock Screen and Watch.)* **May a check-in be answered from the Lock Screen or the Watch without opening the app?** Today every answer opens
   the app, because the key that seals the journal is not available to the part of iOS that handles a notification
   button. Allowing it means that key can be read by that handler whenever the phone has been unlocked once since it
   started. Gain: a check-in takes one tap on the Watch, so more of them are answered inside the hour that counts.
   Cost: the journal key is reachable by one more piece of the app while the phone is locked. If nothing is decided,
   answers keep opening the app. **Lean: allow it**, since the phone's own first-unlock protection still guards it.
2. *(Decided, Jack, 2026-12-18: offered once, on day 3 or when a pattern first needs them, never at first run and never again after a no.)* **Should check-ins be offered at first run, with a clear yes or no?** Today they are off and found only in Settings,
   and no tester learned what one was. Offering them on the first screen gives the models data from day one; it adds one
   question to set-up. If nothing is decided, they are offered only when an answer is waiting for them. **Lean: offer
   at first run, off unless the person says yes.**

[ellie]: ../../uat/2026-12-17/ellie.md
[ines]: ../../uat/2026-12-17/ines.md
[jo-2]: ../../uat/2026-12-17/jo-2.md
[kemi]: ../../uat/2026-12-17/kemi.md
[kev]: ../../uat/2026-12-17/kev.md
[marcus]: ../../uat/2026-12-17/marcus.md
[marcus-2]: ../../uat/2026-12-17/marcus-2.md
[maya]: ../../uat/2026-12-17/maya.md
[maya-2]: ../../uat/2026-12-17/maya-2.md
[tom]: ../../uat/2026-12-17/tom.md
[zoe]: ../../uat/2026-12-17/zoe.md
[zoe-2]: ../../uat/2026-12-17/zoe-2.md
