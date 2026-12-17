# Insights and models

The statistics engine on the phone, and everything that reads it: findings, experiments, the weekly card, Call it,
what changed and when, the year, and what the models need from the person. Follows the spine (`README.md`); cites
feature-map rows as "Insights 7", "Mood 18", "Trends 22" and so on. "Inferred" marks Claude's reasoning; everything
else is cited from a doc or the code as it is today.

## 1. What the person sees

- **On Today's strip**, at most one pattern line a day, and only when something is new: "New: on wine nights you
  sleep about 25 minutes less" with a tap to the card. Never a task, never ticked (feature-map section 3: the
  checklist holds only things to do). Last night's sleep, heart rate and HRV against the usual is a morning strip line,
  merged with Training's readiness read of the same nights (Insights 5).
- **On the checklist (Needs)**, only things that ask something: today's experiment rule on a rule day, the weekly
  card on its week, Call it on its week if kept, a check-in still inside its window, and "Connect Health" at the first
  moment a pattern needs it (Insights 2). Each is one row the Needs engine owns (`today-and-needs.md`); this section
  supplies the facts that make each row due.
- **In History › Patterns**, a labelled place (Insights 1): findings first, then "what changed and when", then the
  experiment (running, or the suggestion), then one plain refusal per habit that names the measure and the numbers
  ("sleep after wine nights: 6 min less, inside your normal swing", Insights 7) and says what would help ("9 more
  tagged nights", from the "Wanted by testers" list). Sleep reads in hours and minutes. Every refusal row can be
  tapped. No "Coming in a later build" anywhere (rule 5).
- **In the coach**, any finding, refusal, the weekly card, a chapter or the year shows as the same card as on the
  screen (spine seam 5), and the coach can say why in words. "What leads to my late wine?", "did anything change
  since July?", "do I feel worse after drinking?" are answered from the engine's report, never from a second
  computation (Insights 9, 8; Mood 15, 18).
- **On a habit's page**, that habit's findings and its "what changed" chapters, linked into Patterns.
- **The year** in season (1 December to 15 January) as a strip line "Your 2026 is ready", opening the year cards; the
  coach offers the Letter beside it (Insights 17, Trends 21).

The words: "pattern" for a finding, "not clear yet" for a refusal, "check-in" for the random question. "Findings" and
"within the noise" tested badly (Insights 6; `../uat-against-the-vision.md` :283). Card copy is generated from each
kind's definition and its gate values (rule 1, second sentence), so a refusal can never name a rule the engine does
not apply.

## 2. One engine, one report

**Insights 3 (Keep), 4 (Improve); the merge "one insights engine and day model".** There is one engine and one
report. Today, Trends, Patterns, the weekly card, Call it, experiments, Needs and both coach tiers read the report or
the engine's shared day model, and nothing else computes a pattern, a trigger share or "your usual" (rule 1). Sam got
three trigger answers from three screens ([sam-2](../../uat/2026-12-17/sam-2.md) step 11); a test greps the Swift
sources for a second computation of a usual, a trigger share or a weekly total outside the engine package (rule 1's
test).

```swift
// The one shared day model. Every surface builds days through this; nothing calls Calendar arithmetic itself.
struct JournalDay: Hashable, Comparable { let year: Int, month: Int, day: Int }      // local midnight, from the store's day rules
protocol DayModel {
  func day(of entry: Entry) -> JournalDay            // lateDayOf: before 05:00 belongs to the evening before
  func span(of habit: HabitID) -> ClosedRange<JournalDay>?   // first use to last; days outside never count as "without"
  func total(_ habit: HabitID, on: JournalDay) -> Double
  func usual(_ habit: HabitID, weekOf: JournalDay) -> Usual   // mean of the 4 weeks before it existed for
}
// The one report every reader takes. Readers see Pattern values, never the families or fits behind them.
struct InsightsReport: Sendable {
  let asOf: JournalDay, format: Int                   // format bumps on any change to these types
  let patterns: [Pattern]                             // shown, ranked; each with its card kind, words and numbers
  let notClear: [HabitID: Refusal]                    // one per habit with nothing shown, with the measure and next step
  let changes: [Chapter]                              // what changed and when (section 6)
  let experimentOffer: ExperimentOffer                // suggestion or the reason there is none
  let lastNight: LastNight?
  let unavailable: [Unavailable]                      // comparisons left out and why ("needs Apple Health")
}
```

**Where it runs.** In a background task off the main actor, never on a page opening (Insights 4). It recomputes:
on launch after a store sync, after a Health change delivered by the observer queries, and at most once an hour while
in use. The last report is kept as a sealed device file so every reader has a current answer at once; a report from
an engine of another `format` reads as absent. This is today's `last-report` behaviour widened to all readers
(`docs/architecture/insights.md`, Saved report). Stage 3's measured budget, 3 seconds at 365 days, with a run past 10
seconds abandoned (`docs/design/mood/stage-3.md` section 7), applies to the Swift engine as a whole, measured on
Jack's iPhone before the engine is called done (rule 10).

Background mechanics, checked against Apple's documentation: HealthKit observer queries with background delivery
(the `healthkit.background-delivery` entitlement, as the app uses today) wake the app on new Health data; a
`BGProcessingTask` request may run the recompute later, but the system decides when (Apple developer forums, DTS:
clearing `requiresExternalPower` only permits running without power). iOS 26's `BGContinuedProcessingTask` starts in
the foreground and shows a Live Activity the person can cancel, so it does not fit a silent recompute and is not used.
A report is therefore guaranteed fresh only after an open (inferred from the above); Needs and the strip read the
kept report and say its date if it is over a day old.

### 2a. Figures, queries and the on-device database

Three things other sections read from this package, besides the report.

**Figure functions** (Trends, each habit's page, the strip, the coach's `stat` and `chart` blocks; `history-and-settings.md`
section 2.2). One registry, `FigureID`, each a pure function of the day model and a range: range total, daily
average, peak day, total in the person's units (one conversion, the store's `measureOf`), spend, group (category)
totals, the hour profile, the weekday grid, trigger shares, "above your usual". A block names a `FigureID` and its
arguments; the model never writes a number. **Proof:** Dart-made goldens for each function over the fixture journals
of section 12 (exact strength), since the frozen Mac app shows the same figures (`lib/trends/`, `lib/insights/`).

**The query registry** (the coach's `table` and `chart` blocks with a `query` id; Ask). A closed set of named,
parameterised read-only queries, each a SQL string checked into the package with its parameter types:
`journal.search` (notes and entries by words and range), `habit.days`, `mood.days`, `meals.day`, `sessions.range`,
and the rest as each block needs them. A query id not in the registry fails the server check and the phone check
alike. Ask's own model-written SQL is not in the registry; it runs under the layers below.

**The on-device query database** (Ask's `run_queries`, the registry above). An in-memory SQLite database built from
the store's opened rows on first use after each open, kept as a sealed device file between opens
(`data-sync-and-sealing.md`, sealed device files). Tables as today's `JournalDb` (`lib/ask/journal_db.dart`; the list
here, habits, entries, urges, moods, meals, sessions, day notes, weigh-ins and Health days, is inferred and is read
from that file when built) with the same layers: read-only
connection, one statement, the authorizer's column list, 250 ms, 500 rows, 256 KB. The authorizer's column list is
derived from the consent areas ticked, for every table: an unticked area's columns cannot be read by a Claude-written
query (`coach-brain.md` section 10). The registry's own queries run on the full database, since their results stay
on the phone unless a Claude turn attaches them as a part under the same consent. **Proof:** one test per consent area
that its columns are refused; for each registry query, Dart-made results where today's Ask or
Trends computes the same figure, else hand-worked expected rows on a small fixture; speed on a full
journal measured on Jack's iPhone (rule 10).

**Debt that vanishes.** "Sealed on the UI isolate" (`unverified-on-device/insights-and-ask-performance`) goes with
Dart isolates; real-journal speed still needs the device measurement above (debt-lessons, "Items that vanish").

## 3. The sources it reads

| Source | What is read | Verdict here |
| --- | --- | --- |
| The journal | Entries (amount, time, guessed-time flag, triggers, urge), day notes' tags, moods, urges, check-ins, unanswered-prompt records, meals, sessions, weigh-ins | Keep. Read through the store seam; sealed content opened on the device only. A locked entry reads as untagged, as today. |
| Apple Health | The read set in `../inputs-inventory.md` (sleep stages and timing, heart rate, HRV, resting rate, respiratory rate, oxygen, wrist temperature, steps, active energy, workouts, mindful minutes, State of Mind, menstrual flow as days only) | Keep (Insights 3). Own writes never read back as outcomes: Penchant's alcohol and caffeine samples stay out of the read set; State of Mind skips Penchant's own samples. With iOS 26 as the floor, State of Mind (iOS 18+) needs no availability gate (Mood 19). Anchored incremental sync kept. |
| Calendar | Event start, end and number of people, never titles or names | Waits on the inputs question below. |
| Reminders | Due and completion times | Waits on the inputs question below. |
| Places, photo history | Visits, sealed; photo time and place on request | Waits on the inputs question below. If kept, fix `place-visit-lost-without-a-key` by writing each visit to a durable sealed queue before acknowledging it (rule 7). |
| Daylight | Day length from a rough location, no permission | Keep (Insights 11). Falls back to the time zone's city if Places goes. |

**Waits on Jack:** whether Calendar, Reminders, Places and photo history are rebuilt as inputs (Insights 2 and 10
sub-rows, 18). Lean: the engine takes each through one optional input interface, so any can be absent and its
comparisons refuse with "not connected"; build the ones Jack uses. Dropping one removes its comparisons from the page
family, which loosens every other comparison's line slightly (the family is smaller; inferred).

Asking for a source happens at the moment a card needs it (Insights 2): the refusal card that lacks sleep says "this
needs sleep from Apple Health" with Connect beside it, and after permission the card says "Connected" and the engine
reruns without a second tap. HealthKit never says what was allowed to be read (`docs/architecture/insights.md`,
Health), so "Connected" means "asked and answered"; a card that still lacks data says which measure is missing.

## 4. Findings and their false-discovery families

**Insights 6 (Keep): the statistical bar stays as it is.** The Swift engine re-implements, from the architecture doc
and the stage-2 contract (`docs/design/mood/stage-2.md`), not from the Dart source:

- **The page family.** Every comparison with a p-value (day-after use, amount, time of last use and their lines;
  hours after and the hour before; before a use; recovery; pairs; after events; calendar days; places; entry
  triggers; day tags; check-in urges; level shifts; falls and rises) forms one Benjamini-Hochberg family at q = 0.1.
  A refused fit still counts as a comparison made. Gates, serial-correlation widening and the 7-day block bootstrap
  as documented; floors applied after the family, so they only hide.
- **The streams family.** The eighteen links of mood, food, training, weight, urges and check-ins against each habit,
  with their own Benjamini-Hochberg step that never reads the page family's p-values (stage-2 section 9). Mood 22
  merges this into one engine; the separation of families stays, out of sight (Insights 14).
- **No preview gate.** Today the streams family runs only while Settings › Preview › Mood is on. The gate goes
  (Mood 1, rule 5): the family runs for everyone, and its comparisons refuse quietly when there is no mood data.
  Because the families never meet, this adds no comparison to the page family and moves no existing finding's line
  (the property `test/insights/links/streams_off_test.dart` holds today; the Swift suite keeps an equivalent test).
- **Hidden but judged.** A comparison can be registered and judged but not shown, so removing it from view moves no
  other line. `mood.at.entry` stays hidden this way (Jack, 2026-12-16, stage-2 section 9).

**The calibration gate (debt-lessons rule 11).** A comparison ships only if its null simulation, run in CI, holds its
false-alarm line: the share of p-values under 0.05 with no link planted stays at or near 5%, and the whole family
shows any card to at most one person in ten made-up people with no link. The simulations run in a scheduled CI job
and on any change under the engine package, never in the per-PR unit suite (`build-order.md` owns the job;
`ci-and-quality-gates/mood-family-simulations-slow-the-suite` is why). A comparison that fails its gate is hidden but
judged, as above, until its design is fixed; the bound and the line are never tuned (stage-2 section 9's rule).
Two comparisons fail today and so start hidden in the Swift build, which overrules Insights 6's "keep as it is" for
these two only, because rule 11 says nothing ships above its line:

- `weight.day.trend` against habits in spells: 8.3% under 0.05 and a card to 12% of people
  (`tech-debt/insights-calibration/weight-trend-false-share-with-spells.md`).
- `mood.before.moment` at hourly prompts: 8.3% to 9.0% (`mood-before-moment-hourly-prompts.md`). The rebuild offers
  no hourly pace (spine 3a, decision 1), so it is hidden only over days answered at the old hourly pace; at three a
  day it holds 5%.

The other three calibration items are carried, not fixed: `day-after-comparisons-reach-and-shrink` (a habit that
starts the day refuses; the refusal says so), `food-and-habit-share-logging-care` (the food cards say "both are what
you logged"), and `withdrawn-prompts-recorded-as-unanswered`, which section 10 fixes at the source.

**Plain descriptions (Insights 6 sub-row).**
**Waits on Jack:** whether Patterns and Today may show plain
descriptions with no test behind them ("you drink most on Thursdays"; "Stressed comes with 40% of your late wine").
Lean: yes, labelled "description, not a pattern". If yes, descriptions are computed from the same day model, carry no
p-value and sit outside both families, so they cannot move a finding's line; they never appear on the strip as "New",
never feed an experiment and are never called a cause. If no, the descriptions section of the report stays empty and
the refusals carry the numbers alone.

**Counts and comparisons in words.**
**Waits on Jack:** whether Penchant may show resisted urges back and say plain
comparisons such as "a bit above your usual". Lean: both, as counts and comparisons with no praise words. If yes, the
day model's `usual` supplies the comparison for the strip, the weekly card and Trends' sentence ("up from 1.4"), and
urge counts ("4 urges passed this week") appear on the weekly card; if no, the weekly card shows totals and the usual
side by side with no sentence and no urge count.

**Stage 3.** Jack decided (2026-12-15 and 16, `docs/design/mood/stage-3.md` section 13) that a single model of what
affects what replaces the day-after cards once it recovers planted links and is replayed on his data, and that the
coach's findings, the weekly review and experiments move with it in the same stage. No stage 3 engine exists, and the
frozen app takes fixes only, so stage 3 is built once, in Swift, after the port (section 11). Every reader takes
`Pattern` values through the one report, so when stage 3 replaces cards, Patterns, the strip, Needs, the weekly card,
experiments and the coach switch together, as Jack required. The truth harness (`test/insights/truth/`) is
engine-agnostic; its made-up people are exported as fixture files so the Swift stage 3 is gated by the same harness
and the same relative-recovery rule (stage-3 section 13, answer 1). See "New questions for Jack".

## 5. Experiments

**Insights 12 (Improve), sub-row "Experiment notification" (Keep).** The method stays whole: the three kinds (none
after 18:00, a cut-off, less), the idea worked out from 90 days, the selection shrink, the lengths and their chances,
seeded test days, intention to treat, run-ons judged by alpha spending, and the notification that never names the
habit. What changes is reach:

- **Proposed where the person is.** The suggestion appears on Patterns and on the finding's card, and the coach can
  propose it ("want to test this for 6 weeks?") with the same card. The coach starts, stops or runs one on only
  through the experiment actions (`coach-kit-and-actions.md`), the same ones the planner calls (rule 3).
- **Rule days are Needs.** On a rule day, "Today: none from 18:00 (day 9 of 42)" is a checklist row that can be
  answered "kept it" or left; the dial shades from the rule's time, as today. The journal, not the tick, decides
  whether the day was broken (`brokeOn`); the tick only clears the row. "Nothing" is a valid answer (rule 6).
- **The result arrives** as a strip line and a card, and is read by the coach.
- **Storage.** The plan stays a sealed device file today; it is lost with the phone. Decided (spine 3a, decision 19):
  device-only for the first build (inferred: a plan is weeks long and rebuilding one costs little), said on the
  planner; the cutover handover carries a running plan into the Swift app's file. Random days
  stay on mulberry32 from a stored seed, so a plan made in either app gives the same days (`lib/insights/experiment.dart:725`
  explains why `dart:math` was not used); a Swift test checks the first 1,000 values of known seeds against Dart's.
- **The frozen app.** A plan made in the Swift app is not visible to the Flutter app on the Mac, which has no
  experiments (iOS only today), so no conflict arises.

## 6. What changed and when

**Insights 8 (Merge), Trends 22 (Improve), Trends 23 (Improve).** One view joins "how cutting down is going" (falls
and the habits that rose), "what else changed" (level shifts in each measure) and Chapters (steady stretches across
habits, sessions and weigh-ins, from PELT with a bootstrap of the boundaries). The person sees a timeline of chapters
with the falls and shifts placed on it, and can **mark a date** ("new job, 20 July") to compare before with after.
Priya: "Chapters nailed it" ([priya](../../uat/2026-12-17/priya.md)). No Preview switch (rule 5).

- The comparisons in this view keep their places in the page family (falls, rises, shifts), so merging the views
  changes no line. Chapters claims no cause and has no p-value; it stays outside the family.
- **Markers** replace device-only chapter names (Feature map, Drop list): a new optional synced collection of sealed
  life-event markers (a day and a name). It needs a rules change the frozen app survives, a rules test, and entries in
  owned collections, backup, export and erase; `data-sync-and-sealing.md` owns that checklist. The frozen app ignores
  the collection; existing device-only chapter names are offered once as markers on first launch (inferred: a
  one-time copy, since they are not in backup).

**Waits on Jack:** whether "Clean day" is saved. If saved, every comparison here and in section 4 can tell a day
with none from a day not logged: a day marked clean counts as zero, a day unmarked and empty after the person's last
log counts as unknown and leaves the fit. If not, empty days read as zero, as today. Lean: save it.

## 7. The weekly card

**Insights 15 (Improve), its sub-row "In words" (Merge); Claude features 7 (Merge); Mood 17 (Merge); the merge "one
weekly card".** One card per finished Monday-to-Sunday week replaces the weekly review page, its words, the coach's
training `coach.weeklyVerdict` and mood's planned month review.

What the person sees, top to bottom: each habit's total against its usual, first, with an arrow (subject to the
comparisons question above); triggers split by habit ([sam-2](../../uat/2026-12-17/sam-2.md) step 13); patterns new
this week and no longer clear; mood in a line (top feelings, from the moods kept); training, if chosen: sessions done
against planned, and the grade with its paragraph while the coach runs the plan; Call it's score, if kept. Under it,
a paragraph in words from the coach, when consented.

How it works:
- **The figures card is computed on the phone** from the report as of the end of the week and the week before
  (today's `insightChanges`), always, free and offline. It is whole without the coach.
- **The words** are one specialist call in the coach pipeline (`coach-brain.md` picks the model and effort). It takes
  only the figures card's numbers and ids, and the digits-only check stays: every number in the paragraph must appear
  in what was sent, else the paragraph is not shown (Claude features 7). Habits are named, not renamed, because the
  coach sees everything after consent (decision 2; Drop list "Renaming habits Habit A").
- **The grade.** While the coach runs the plan, the same call returns the grade, so one week gets one text. The grade
  is stored where today's `weekly_verdict` (the catalogue's `coach.weeklyVerdict`) stores it (`keep-data-contract.md`,
  coach messages), so the frozen app's Progress page still shows it (inferred from that contract).
- The Monday "review is ready" notification goes (what-the-app-needs group C). The card is a Need, not a notification.

**Waits on Jack:** whether the weekly grade and Call it wait for the next open instead of closing after one day.
Lean: wait. If yes, the card is a Need from Monday until it is read or the next week's replaces it, and the grade is
written on the first open after Sunday 17:00, for the week just ended. If no, today's window (Sunday 17:00 to
Monday's end) holds and an unopened week gets figures only.

**What leaves the device:** with the coach consent, the week's figures card (totals, usuals, entry counts, busiest
hours, top tags by name, pattern lines, mood counts by word, training counts) goes to the weekly-words endpoint.
Without consent, nothing; the figures card stands alone.

## 8. Call it

Insights 16.
**Waits on Jack:** keep "Call it", the weekly guess of each habit's total? Lean: keep, renamed "Guess
your week". If kept:

- A Need from Monday: "Guess your week". A guess can be made or changed any day until the week ends, and the score
  only counts guesses made before Wednesday (inferred: a guess late in the week is mostly a reading; this keeps the
  score meaning calibration). Lena was blocked by the Monday-only window, not by the idea
  ([lena](../../uat/2026-12-17/lena.md), [lena-2](../../uat/2026-12-17/lena-2.md)).
- A first score at once, from a practice round over the last 8 finished weeks with those weeks' totals hidden
  (Lena's wish). Scoring keeps today's rule: from 4 scored weeks, a lean when the 95% t interval of the mean error
  excludes zero, and the share of ranges that held.
- Totals come from the day model, so a guess is scored on the same totals the weekly card shows (rule 1).
- Calls are in backup: they become a sealed optional synced collection (a seam to `data-sync-and-sealing.md`, same
  checklist as markers). Lean on the first build: synced, since device-only calls were lost to a new phone.

If cut: the code and the `call-it` file go; the weekly card has no score row.

## 9. The year

**Insights 17 (Merge), Trends 21 (Merge), Claude features 11 (Improve).** One seasonal look-back: from 1 December to
15 January a strip line "Your 2026 is ready" opens the year cards (computed on the phone, free, no coach). The coach
offers to tell the year in words and offers the Letter beside it; the Letter keeps its own preview and saved list
(`coach-brain.md` and `coach-kit-and-actions.md` own the Letter).
**Waits on Jack:** whether a 12-month or "this year"
letter is wanted; it changes only the Letter's span, not the cards.

## 10. What the models need from the person

**Mood 9 (Improve), Mood 10 (Keep), Insights 9 sub-row "urge at entries against check-ins" (Improve), the merge "one
check-in".** The models need random moments, not chosen ones: a check-in counts because its time was drawn without
regard to what the person was doing (`lib/insights/links/link_streams.dart:78-81`). This section sets the requirement;
`logging-and-inputs.md` owns the sheet and `today-and-needs.md` the notification and the Need.

**The requirement.**
1. Moments drawn at random within the person's window (default 09:00 to 21:00), never tied to app use.
2. Each prompt's drawn moment, the odds it was drawn at and its state are kept in the phone's sealed prompt file,
   written durably when drawn, so sign-out or a quit cannot drop them (rule 7). A prompt ends as answered (with a mood,
   and an urge 0 to 5) or unanswered; the unanswered record's shape stays (`moods` of kind `unanswered`,
   `docs/architecture/mood.md`). A prompt withdrawn by a switch, by sign-out or by the person turning check-ins off is
   marked **withdrawn** in the prompt file only and writes nothing to the server, so it is never read as unanswered
   (fixes `withdrawn-prompts-recorded-as-unanswered`; spine 3a, decision 3). No new value reaches the frozen app.
3. An answer counts for the models only within 60 minutes of its moment. The Need shows only while it still counts
   (feature map, "one check-in": chosen "only while it still counts").
4. The coach's own check-ins share the off switch but sit outside the random budget and stay separate records,
   because a moment the coach picks is not random (feature map, "one check-in"). At most one a day, never within 30
   minutes of a random moment, and they never take or remove one, so the drawn sample stays fair (spine 3a,
   decision 2).

**How often, and what the person is told.** One setting: off, once, or three a day (default when on); no hourly
(spine 3a, decision 1). Beside
it, and wherever a pattern is refused for want of check-ins, the engine supplies an estimate: "at three a day, mood
patterns can start in about N weeks", from the stage-2 least-days rules and the person's answer rate so far. Check-ins are **offered where a
model waits for them** (what-the-app-needs open question 3; Mood 9): Marcus's "0 of 14 days" becomes "mood the day
after needs check-ins: 14 days with one. Start three a day?" with the switch on the card
([marcus](../../uat/2026-12-17/marcus.md)). Off by default; never turned on without that tap.

**Self-logged moods.**
**Waits on Jack:** whether moods a person logs themselves count toward "mood the day after a
habit". Lean: also count them, adjusted. If yes: the streams family's mood rows take self-logged moods as a second
source, with the source as a held-fixed term and the time of day taken out (as `drawnMoods` does for drawn moments
today); the change is a new comparison design, so it must pass its null simulation, including the case where people
log moods more on bad days, before it ships, and the result card says what counted ("from 31 check-ins and 40 moods
you logged"). If no: only check-ins count, the card says so and offers check-ins as above. Either way the family's
size is unchanged (the same eighteen comparisons; only their input rows change).

**Other inputs the models need**, each owned elsewhere as a Need: Health access at first use (section 3); an
experiment's rule day (section 5); the next-morning training check, which the plan's model needs (feature map,
"notifications that stay"); a "Clean day" answer if saved (section 6).

## 11. How findings reach Today, Needs and the coach

- **Strip.** The report marks each pattern `new` when it was not shown in the previous kept report. The strip takes
  the top new one, once; `today-and-needs.md` ranks it against the other strip lines.
- **Needs.** The engine exposes due facts, not rows, as one value, `ModelOutputs`, the Needs engine's input
  (`today-and-needs.md` section 2):

  ```swift
  struct ModelOutputs: Sendable {
    let report: InsightsReport                  // new findings (`new` flags), lastNight, experiments
    let heavyDays: [HabitID: JournalDay]        // the heavy-day test, below
    let plainComparison: [HabitID: Comparison]  // "a bit above your usual", if Jack allows it
    let bodyLoadAtBedtime: BodyLoad?            // from the body-load maths (`history-and-settings.md`, What's still in you)
    let waitingFor: [ModelID: Progress]         // each model's threshold and progress (section 10)
    let due: [DueFact]                          // experimentRuleToday, weeklyCardReady(week), callItOpen(week),
                                                // checkInDue(prompt), sourceWanted(source, because: Pattern)
  }
  ```

  The Needs engine turns them into rows (spine seam 3), except `weeklyCardReady` and `callItOpen`, which become
  Monday's strip line (`today-and-needs.md` section 3). Nothing here writes a row itself.
- **The heavy-day test** is owned here, unchanged: a habit's day is heavy when its total is strictly above the
  nearest-rank 90th percentile of its own daily totals, with the minimum history and use days of today's rule
  (`lib/insights/recovery.dart` `heavyCut`, `lib/reminder/heavy_day.dart`; `docs/architecture/urges-and-check-ins.md`).
  It runs in the engine package with a Dart-made golden over the fixture journals.
- **The coach, phone tier.** "What leads to my late wine?", "how did I sleep?", "did anything change?" are answered on
  the phone from the kept report as cards, with no call and nothing sent (decision 4). The reply says the phone
  answered.
- **The coach, Claude tier.** When a question needs words beyond a card, the coach pipeline sends the relevant
  patterns, refusals and chapters as structured values (kind, habit, measure, effect, interval, basis, held-fixed),
  never the fits. **What leaves the device:** under the one consent, findings, which today go only behind the habits
  switch at words 2, up to 12 (`../today-coach-reach.md` :97). The "findings" consent area can be unticked; then the
  coach answers pattern questions from the phone tier only and says so. A finding built on Places, photos or Reminders
  stays on the phone even with consent, because those sources were not on the consent list (decision 2); the coach
  sees that such a pattern exists, by kind only, and links to it. Calendar-based findings go only while the calendar
  area of the consent is ticked. Insights 19 (Keep) is honoured with the wording rewritten to this rule; Insights 7
  and 9's "the coach explains" rests on it.
- The deep look (Analyst) and Ask read the same day model and report, so a total or a trigger share in a Claude
  answer is the number on the screen (merge "the coach answers pattern questions from the engine"; rule 1).

## 12. Proving the Swift engine equal to the Dart one

Spine section 6: known-answer fixtures generated from the current Dart code, checked by Swift tests; no code copied.

**Parity first, then change.** The Swift engine is first made equal to Dart at one pinned commit of `master`. Every
deliberate difference after that (the two hidden comparisons, withdrawn prompts, the Preview gate gone, self-logged
moods if Jack says yes) is a named change that regenerates the affected goldens in the same commit, with its reason.

**Fixture journals.** Synthetic only; never a real export in the repo (the private engine comparison stays local).
Built from the existing generators (`test/insights/*_synthetic.dart`, `syntheticPerson`, the truth people in
`test/insights/truth/`): about 40 journals covering every comparison kind, each refusal reason, a guessed-time entry,
entries before 05:00, archived habits, a locked entry, cycle phases, daylight, places and photo stays, a running
experiment and a run-on, Call it weeks, chapters, and the run without Health. Each is written as a plain JSON journal
plus Health days, so Swift reads it without Dart.

**Goldens.** A Dart tool on a tools branch (no app change, so the freeze is kept) runs each fixture through
`computeInsights`, the streams family, the experiment functions, `reviewWeek`, `scoreCalls`, the chapters maths, the
heavy-day test, the figure functions and the query registry (section 2a), and
writes: the report through the trace (every gate decision and comparison, as `InsightsRecorder` records it), plus the
user-visible view. Swift tests compare at three strengths:

1. **Exact:** day assignment, spans, totals and usuals; which comparisons were made and in which family; every gate
   decision, refusal reason and its rank; regression coefficients and standard errors to 1e-9 relative; the
   Benjamini-Hochberg order; floors; experiment days from stored seeds; Call it scores.
2. **Within Monte Carlo error:** anything resting on random draws. Dart's block bootstrap, the fall search's shuffles
   and Chapters' boundary bootstrap use `dart:math`'s `Random` (`lib/insights/stats.dart:435`,
   `lib/insights/payoff.dart:290`, `lib/chapters/chapters_math.dart:264`), whose sequence Swift cannot reproduce. A
   bootstrap p-value must match within 4 standard errors of its 2,000 replicates (at p = 0.05 that is about ±0.02).
   Swift uses one named portable generator (mulberry32 or SplitMix64) for every draw, so its own results repeat
   across builds.
3. **Decisions:** shown or not shown must match exactly, except where Dart's p-value sits within that tolerance of
   its line; those fixtures are listed, and the fixture set is built so most effects sit far from any line.

**Null simulations** are separate from parity: a Swift generator (written from the stage-2 contract and the harsh
person's description, `docs/design/mood/stage-2.md` section 9) holds the false-alarm rates of section 4, not Dart's
draws. They run in the scheduled job, not per PR (rule 11).

**Device proof.** The engine is done only after a recorded run on Jack's iPhone at 365 days within the time budget
(rule 10), and a replay of Jack's real journal through both engines on the Mac, compared locally, never committed.

## 13. What this section does not cover

The check-in sheet, the mood wheel and all logging (`logging-and-inputs.md`); Need ranking, notification wording and
timing (`today-and-needs.md`); the weekly-words and Letter endpoints, models and allowance (`coach-brain.md`); the
cards' views and the experiment and marker actions (`coach-kit-and-actions.md`); Trends' charts, which read the day
model here (`today-and-needs.md` for the strip; History's charts per the design system).

## Seams I assumed

- **Store** (`data-sync-and-sealing.md`): a typed, sealed read of the whole journal and of moods, urges, check-ins,
  unanswered-prompt records, meals, sessions and weigh-ins, queryable by day range; sealed device files for the kept
  report, the experiment plan and the check-in prompt file (withdrawn prompts stay there, never synced); two new
  optional synced collections (life-event markers, Call it calls), each run through the compatibility checklist so the frozen app
  survives them; the durable local write queue for place visits (rule 7).
- **Day rules** (`data-sync-and-sealing.md`): local-midnight days; this section's `DayModel` adds the 05:00 late-day
  rule on top and is the only place that does.
- **Needs** (`today-and-needs.md`): reads the due facts in section 11 and the strip's one "new pattern" line; owns
  ranking, the check-in notification and its wording.
- **Actions** (`coach-kit-and-actions.md`): experiment start, stop, run on; dismiss an idea; mark a date; make a
  guess; connect a source; turn check-ins on at a pace. Screens and the coach call these; parity is tested there.
- **Message kit** (`coach-kit-and-actions.md`, `themes-and-design.md`): pattern, refusal, chapter, experiment, weekly
  and year cards are the same views on Patterns and in replies.
- **Coach pipeline** (`coach-brain.md`): the phone tier answers pattern questions from the kept report; a weekly-words
  endpoint takes the figures card and returns words and, while the coach runs the plan, the grade, with the
  digits-only check; the consent has a "findings" area, and the rule that Places, photos and Reminders findings never
  leave.
- **Inputs** (`logging-and-inputs.md`): the check-in records each prompt's moment and odds as section 10 requires; a
  mood log records its source (`checkIn`, `entrySheet`, `wheel`, `coachAsked`).
- **Health** (`watch-and-system.md`): HealthKit read set, anchored sync, observer queries with background delivery,
  and own-write exclusion, delivered as daily values and samples to the engine.
- **Build order** (`build-order.md`): the scheduled null-simulation job, the Dart golden tool on a tools branch, the
  device timing run, and the local replay on Jack's journal.

## New questions for Jack

1. **Does the first Swift build show today's patterns, or wait for the new model?** Today Patterns shows the cards
   the current app shows. You decided on 16 December that a single new model of "what affects what" replaces the
   day-after cards once it passes its tests and a replay on your data. That model is not built, and the current app
   is frozen, so it can only be built in Swift. **Port first:** the Swift app ships today's cards, proven equal to the
   current app's on test journals; the new model follows in a later build and swaps in everywhere at once. Patterns
   works from the first build, and the two apps agree while both are in use. **New model first:** the statistics are
   built once, but Patterns, the weekly card and the coach's pattern answers wait for it, by weeks at least
   (inferred). Lean: port first. If you do nothing: port first.
2. **May the two comparisons that over-report start hidden?** "Weight trend against a habit" shows a pattern to about
   12 in 100 people who have no such link, where the limit is 10; "mood before a use" over-reports when check-ins come
   hourly, a pace the new app no longer offers, so that one touches only old hourly days. Your current app shows
   both. **Hide until fixed:** no false weight or hourly mood cards; someone with a real
   weight link sees nothing until the fix. **Show as today:** matches the current app; a few people see a pattern that
   isn't there. Lean: hide, as was done for the mood-at-entry card. If you do nothing: hidden.
