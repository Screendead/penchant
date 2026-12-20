# Insights and models

The statistics engine on the phone, and everything that reads it: findings, experiments, the weekly card, Call it,
what changed and when, the year, and what the models need from the person. Follows the spine (`README.md`); cites
feature-map rows as "Insights 7", "Mood 18", "Trends 22" and so on. "Inferred" marks Claude's reasoning; everything
else is cited from a doc or the code as it is today.

## 1. What the person sees

- **On Today's strip**, once the new model ships, at most one pattern line a day, and only when something is new: "New: on wine nights you
  sleep about 25 minutes less" with a tap to the card. Never a task, never ticked (feature-map section 3: Needs
  hold only things to do). The last-night line against the usual (Insights 5) is cut (`cut-list.md`, approved 2026-12-18);
  Training's readiness reads the same nights. The weekly card is news, so it is a strip
  line too (spine 3a, decision 18), waiting until it is opened (section 7).
- **As Needs**, only things that ask something: Call it's
  guess on its week (section 8), a check-in still inside its window, and "Connect Health" at the first
  moment a pattern needs it (Insights 2). Each is one page of the walk-through, owned by the Needs engine
  (`today-and-needs.md`); this section supplies the facts that make each page due.
- **The first build waits for the new statistics model** (Jack, 2026-12-18: "wait for the new statistics model").
  Today's pattern cards are not ported. Until the new model passes its tests, no finding is shown anywhere: no
  "New: …" strip line, no finding rows, no pattern lines on the weekly card. What does not rest on a tested
  comparison ships from the first build: figures, plain comparison lines (4b), labelled descriptions (4a), chapters
  and marked dates (6; the tested falls and shifts wait), Call it and the year. No "coming soon" row stands in for the missing findings (rule 5).
- **In History › Patterns**, a labelled place (Insights 1): findings first (once the new model ships), then "what changed and when", then (also with the new model) one plain refusal per habit that names the pair that came closest
  and, in a fixed phrase, the check it failed; the days still needed appear only when too few days is why ("Wine and
  sleep came closest. Not enough days yet: 29 more.", Jack, 2026-12-20). Every refusal row can be
  tapped. No "Coming in a later build" anywhere (rule 5).
- **The coach's answers are as long as the question.** "Am I drinking more than last month?" gets "Yes, a bit." and
  a small chart of the two months, with the numbers one tap away; nothing more unless asked. A plain question gets
  two or three words plus an optional chart or link; a "why" gets a paragraph. The short answer is the plain
  comparison line's band in words (section 4b), so it needs no Claude call.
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
  func usualByNow(_ habit: HabitID, at: Date) -> Double?      // median count by this time of day, same weekday, last 8 weeks; nil under 4 such days
}
// The one report every reader takes. Readers see Pattern values, never the families or fits behind them.
struct InsightsReport: Sendable {
  let asOf: JournalDay, format: Int                   // format bumps on any change to these types
  let patterns: [Pattern]                             // shown, ranked; each with its card kind, words and numbers
  let notClear: [HabitID: Refusal]                    // one per habit with nothing shown, with the measure and next step
  let changes: [Chapter]                              // what changed and when (section 6)
  let unavailable: [Unavailable]                      // comparisons left out and why ("needs Apple Health")
}
```

**Where it runs.** In a background task off the main actor, never on a page opening (Insights 4). It recomputes:
on launch after a store sync, after a Health change delivered by the observer queries, and at most once an hour while
in use. The last report is kept as a sealed device file so every reader has a current answer at once; a report from
an engine of another `format` reads as absent. This is today's `last-report` behaviour widened to all readers
(`docs/architecture/insights.md`, Saved report). Stage 3's measured budget, 3 seconds at 365 days, with a run past 10
seconds abandoned (`docs/design/mood/stage-3.md` section 7), applies to the Swift engine as a whole, measured on
an iPhone before the engine is called done (rule 10): Jack's once it has switched, else the probe device he chooses
(`build-order.md` section 4).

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
totals, the hour profile, the weekday grid, trigger shares, the comparison line's two numbers, the usual by now. A
block names a `FigureID` and its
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
journal measured on an iPhone, as above (rule 10).

**Debt that vanishes.** "Sealed on the UI isolate" (`unverified-on-device/insights-and-ask-performance`) goes with
Dart isolates; real-journal speed still needs the device measurement above (debt-lessons, "Items that vanish").

## 3. The sources it reads

| Source | What is read | Verdict here |
| --- | --- | --- |
| The journal | Entries (amount, time, guessed-time flag, triggers, urge), day notes' tags, moods, urges, check-ins, unanswered-prompt records, meals, sessions, weigh-ins | Keep. Read through the store seam; sealed content opened on the device only. A locked entry reads as untagged, as today. |
| Apple Health | The read set in `../inputs-inventory.md` (sleep stages and timing, heart rate, HRV, resting rate, respiratory rate, oxygen, wrist temperature, steps, active energy, workouts, mindful minutes, State of Mind, menstrual flow as days only) | Keep (Insights 3). Own writes never read back as outcomes: Penchant's alcohol and caffeine samples stay out of the read set; State of Mind skips Penchant's own samples. With iOS 26 as the floor, State of Mind (iOS 18+) needs no availability gate (Mood 19). Anchored incremental sync kept. |
| Calendar | Event start, end and number of people, never titles or names | Keep (Jack, 2026-12-17: "Calendar only, for now"). An optional input: absent until connected, its comparisons refuse with "not connected". |
| Screen Time | Which step of a ladder (15, 30, 60, 90, 120, 180 minutes a day) the person's chosen apps and categories passed each day; never which apps, never the minutes themselves | Keep (Jack, 2026-12-19, `screentime-1`: logging ships in the switch build, no report page; insights read it once the new statistics arrive; it joins the things compared once 90 days hold a ladder step, Jack, 2026-12-20, while calendar busy time waits for 180). Apple gives apps no way to read Screen Time figures: a DeviceActivityMonitor extension is woken silently as each step is passed and records it, sealed (probe on Jack's iPhone, `build-order.md` M0 item 7). The person sees no alert. Optional: absent until allowed, its comparisons refuse with "not connected". Ad Hoc builds for the second phone need Apple's Family Controls distribution approval, which Jack requests. |
| Daylight | Day length from the time zone's city, no permission | Cut (Insights 11; `cut-list.md`, approved 2026-12-18). The design is kept here for a later build. |

Reminders, Places and photo history are not read (Jack, 2026-12-17: "Calendar only, for now"; Insights 2 and 10
sub-rows, 18). Their comparisons leave the page family, which makes the family smaller and so loosens every other
comparison's line slightly (inferred); the Dart goldens for parity are generated with those sources absent, so the
Swift family is compared like for like. The `place-visit-lost-without-a-key` item vanishes with Places. Calendar comes
in through one optional input interface, so a later source can be added the same way without touching the others;
"for now" means none is planned in the first build.

Asking for a source happens at the moment a card needs it (Insights 2): the refusal card that lacks sleep says "this
needs sleep from Apple Health" with Connect beside it, and after permission the card says "Connected" and the engine
reruns without a second tap. HealthKit never says what was allowed to be read (`docs/architecture/insights.md`,
Health), so "Connected" means "asked and answered"; a card that still lacks data says which measure is missing.

## 4. Findings and their false-discovery families

**Decided (Jack, 2026-12-18): the Swift build does not port these families.** Findings wait for the new model
(stage 3, below). What follows is today's bar, kept here as the standard the new model must meet: its false-alarm
line, its families kept apart, hidden-but-judged comparisons and the calibration gate all carry over. The two
comparisons that fail today (below) are therefore never shown by a Swift build.

**Insights 6 (Keep): the statistical bar stays as it is.** Today's Dart engine works as follows (from the
architecture doc and the stage-2 contract, `docs/design/mood/stage-2.md`):

- **The page family.** Every comparison with a p-value (day-after use, amount, time of last use and their lines;
  hours after and the hour before; before a use; recovery; pairs; after events; calendar days; entry
  triggers; day tags; check-in urges; level shifts; falls and rises) forms one Benjamini-Hochberg family at q = 0.1.
  A refused fit still counts as a comparison made. Gates, serial-correlation widening and the 7-day block bootstrap
  as documented; floors applied after the family, so they only hide.
- **The streams family.** The eighteen links of mood, food, training, weight, urges and check-ins against each habit,
  with their own Benjamini-Hochberg step that never reads the page family's p-values (stage-2 section 9). Mood 22
  merges this into one engine; the separation of families stays, out of sight (Insights 14).
- **No preview gate, as a bar.** Today the streams family runs only while Settings › Preview › Mood is on. The new
  model has no such gate (Mood 1, rule 5): its mood comparisons must run for everyone and refuse quietly when there
  is no mood data, and adding them must add no comparison to the habit family and move no other finding's line (the
  property `test/insights/links/streams_off_test.dart` holds today; the new model's suite needs an equivalent test).
- **Hidden but judged.** A comparison can be registered and judged but not shown, so removing it from view moves no
  other line. `mood.at.entry` stays hidden this way (Jack, 2026-12-16, stage-2 section 9).

**The calibration gate (debt-lessons rule 11).** A comparison ships only if its null simulation, run in CI, holds its
false-alarm line: the share of p-values under 0.05 with no link planted stays at or near 5%, and the whole family
shows any card to at most one person in ten made-up people with no link. The simulations run in a scheduled CI job
and on any change under the engine package, never in the per-PR unit suite (`build-order.md` owns the job;
`ci-and-quality-gates/mood-family-simulations-slow-the-suite` is why). A comparison that fails its gate is hidden but
judged, as above, until its design is fixed; the bound and the line are never tuned (stage-2 section 9's rule).
Two comparisons fail today. With no port they never reach a Swift build, and the new model must not bring them back
above its line (rule 11):

- `weight.day.trend` against habits in spells: 8.3% under 0.05 and a card to 12% of people
  (`tech-debt/insights-calibration/weight-trend-false-share-with-spells.md`).
- `mood.before.moment` at hourly prompts: 8.3% to 9.0% (`mood-before-moment-hourly-prompts.md`). The rebuild offers
  no hourly pace (spine 3a, decision 1). Today's version holds 5% at three a day. The bar for the new model: any
  mood-before-a-moment comparison stays out of view over days answered at the old hourly pace, and holds 5% at the
  new paces.

The other three calibration items are carried, not fixed: `day-after-comparisons-reach-and-shrink` (a habit that
starts the day refuses; the refusal says so), `food-and-habit-share-logging-care` (the food cards say "both are what
you logged"), and `withdrawn-prompts-recorded-as-unanswered`, which section 10 fixes at the source.

### 4a. Plain descriptions, a tier below findings

Jack, 2026-12-17: "Add the labelled descriptions" (Insights 6 sub-row). Testers asked plain questions the bar refuses
("which day do I drink most?"). A **description** answers them with what the journal shows, and is labelled so it is
never read as a finding.

- **What one is.** A fixed catalogue of description kinds, each one named function over the day model (rule 1):
  busiest weekday and hour for a habit; the share of a habit's entries carrying each trigger or tag ("Stressed comes
  with 40% of your late wine"); the share of days a habit came with another habit or a meal kind; a habit's average
  on days with and without a calendar-busy evening, a session, or a mood word logged. No free-form description; a new
  kind is a catalogue row with its own threshold.
- **Label.** Every description carries the words "Description, not a finding" in its card and in any coach reply that
  quotes it, and the card's "Why?" says: "This is what your journal shows. It has not been tested, so it may be
  chance."
- **Where it shows.** In Patterns, under the findings, in its own "What your journal shows" list; on a habit's page
  under its findings; and in a coach reply when asked. On the strip it may take rank 4 only when no tested comparison
  for that habit exists that day (`today-and-needs.md` section 3), and never with the word "New".
- **What it never does.** It carries no p-value and sits outside both families, so it cannot move a finding's line or
  count as a comparison made. It never feeds an experiment idea, never becomes a Need, and is never phrased as a cause
  ("comes with", "on days with", never "makes", "leads to", "because"). The words are a fixed template per kind;
  the coach may quote it but the Claude tier is checked against the same banned-word list as refusals.
- **Floors.** A description shows only with at least 14 days of the habit in the last 90 and at least 10 entries in
  the slice it names (inferred floors, tuned in the fixture set, never per person), so "100% of 2 entries" never shows.
  A description that duplicates a shown finding (same habit, measure and slice) is hidden.
- **Fixtures.** Each kind has goldens over the fixture journals, and a test asserts that adding or removing every
  description leaves the report's findings and both families byte-identical.

### 4b. Counts and comparison lines in words

Jack, 2026-12-17: "Both". Resisted urges are shown back as counts, and plain comparison lines are allowed, with no
praise or scolding words anywhere.

- **Urge counts.** "4 urges this week, 3 passed" (an urge's outcome is passed, had one, or unknown). Shown on the
  weekly card, the habit's page and the urge sheet's receipt. Urges still never count in totals, Ask or the letter.
- **The comparison line.** One function, `plainComparison(habit, span)`, over the day model's `usual` (the mean of the
  4 weeks before), returns a band and the two numbers. The line is the two numbers, never a vague word (Jack's copy
  rules, 2026-12-18, `themes-and-design.md` 4a: "what does 'on your usual' mean?"). The band picks only the short
  answer below:

  | Band | Rule (this span against usual) | Words |
  | --- | --- | --- |
  | about usual | within 15% or within 0.5 of a unit a day | "1.4 a day. Usually 1.5." |
  | a bit above / below | 15% to 50% away | "1.8 a day. Usually 1.4." |
  | well above / below | more than 50% away | "2.4 a day. Usually 1.4." |

  Within a day, the status line uses `usualByNow` instead: "3 vapes. Usually 4 by now." (`today-and-needs.md`).

  The short answer, for a yes-or-no question ("am I drinking more than last month?"), is fixed per band too: about
  usual "About the same.", a bit above or below "Yes, a bit." or "No, a bit less.", well above or below "Yes, quite
  a lot more." or "No, a lot less.", each followed by the two numbers and the two-span chart (section 1).
  The bands are inferred and are set in the fixture set, not per person. With fewer than 14 days of history before
  the span the line is the span's number alone ("1.8 a day."). The line is a description, not a finding: it claims no
  change in the person and carries no arrow colour (no red or green), and no word such as "good", "well done",
  "only", "too much" or "careful" may appear (a test greps the templates).
- **Where.** The strip's rank 4, the weekly card's habit rows, Trends' sentence ("up from 1.4") and the habit page's
  top line all call the same function, so the words agree everywhere (rule 1).

**Stage 3.** Jack decided (2026-12-15 and 16, `docs/design/mood/stage-3.md` section 13) that a single model of what
affects what replaces the day-after cards once it recovers planted links and is replayed on his data, and that the
coach's findings, the weekly review and experiments move with it in the same stage. No stage 3 engine exists, and the
frozen app takes fixes only, so stage 3 is built once, in Swift. Jack chose (2026-12-18) to build it first, with no
port of today's cards before it: findings appear in the Swift app only when stage 3 passes its harness and the replay
on his data. Every reader takes
`Pattern` values through the one report, so when stage 3 replaces cards, Patterns, the strip, Needs, the weekly card,
experiments and the coach switch together, as Jack required. The truth harness (`test/insights/truth/`) is
engine-agnostic; its made-up people are exported as fixture files so the Swift stage 3 is gated by the same harness
and the same relative-recovery rule (stage-3 section 13, answer 1). See "New questions for Jack".

## 5. Experiments

**Cut from the first build** (Insights 12 and its notification sub-row; `cut-list.md`, approved 2026-12-18). The design below is kept for a
later build; no Need, action, notification or handover of experiments ships. Old plans stay in the frozen app.

**Insights 12 (Improve), sub-row "Experiment notification" (Keep).** The method stays whole: the three kinds (none
after 18:00, a cut-off, less), the idea worked out from 90 days, the selection shrink, the lengths and their chances,
seeded test days, intention to treat, run-ons judged by alpha spending, and the notification that never names the
habit. What changes is reach:

- **Proposed where the person is.** The suggestion appears on Patterns and on the finding's card, and the coach can
  propose it ("want to test this for 6 weeks?") with the same card. The coach starts, stops or runs one on only
  through the experiment actions (`coach-kit-and-actions.md`), the same ones the planner calls (rule 3).
- **Rule days are Needs.** On a rule day, "Today: none from 18:00 (day 9 of 42)" is a Need that can be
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

- The comparisons in this view (falls, rises, shifts) are page-family findings, so they wait for the new model
  (section 1); the first build's view is chapters and marked dates. Merging the views changes no line. Chapters claims no cause and has no p-value; it stays outside the family.
- **Markers** replace device-only chapter names (Feature map, Drop list): a new optional synced collection of sealed
  life-event markers (a day and a name). It needs a rules change the frozen app survives, a rules test, and entries in
  owned collections, backup, export and erase; `data-sync-and-sealing.md` owns that checklist. The frozen app ignores
  the collection. Chapter names (Trends 23) are cut (`cut-list.md`, approved 2026-12-18): a marker keeps its date, and the one-time copy
  of old device-only chapter names is not built.

**Clean days** (Jack, 2026-12-17: "Save it"). The day model reads `dayStates` (`data-sync-and-sealing.md`
section 8): a day marked clean for a habit counts as zero for it; a day with an entry counts as logged; an empty,
unmarked day counts as zero only while the person was logging that week (an entry or a clean mark within 3 days either
side, inferred), and otherwise as unknown, which leaves the fit. This is a named parity change from Dart, which reads
every empty day as zero; the goldens carry it as one regenerated set, and a fixture journal with a fortnight's gap
shows the gap leaving the fit instead of reading as two clean weeks. A journal with no `dayStates` at all reads as
today (empty days are zero), so the change only acts once the person has used "Nothing".

## 7. The weekly card

**Insights 15 (Improve), its sub-row "In words" (Merge); Claude features 7 (Merge); Mood 17 (Merge); the merge "one
weekly card".** One card per finished Monday-to-Sunday week replaces the weekly review page, its words, the coach's
training `coach.weeklyVerdict` and mood's planned month review.

What the person sees: a five-page flow (`themes-and-design.md` 4a; prototype `#week/0` to `/4`, with Call it's
draggable range handles at `#week/3`), opened from the strip or a
Need. 1, **the week**: one headline habit with its plain comparison line (section 4b) and urge count, the others as one
quiet line; triggers split by habit ([sam-2](../../uat/2026-12-17/sam-2.md) step 13), patterns new or no longer clear
(once the new model ships),
mood in a line and the coach's paragraph (when consented) are rows one step in. 2, **training**, if chosen: "2 of 3
sessions. 1 owed. 4 weeks in a row.", no number score, the grade one step in. 3, **last week's guess** and how ranges
have held (Call it's score). 4, **this week's guess**, one habit per page, "Change it any day this week". 5, done.
Call it's pages can be skipped from the top right.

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
- The Monday "review is ready" notification goes (what-the-app-needs group C). The card is a strip line, not a
  notification or a Need (spine 3a, decision 18).

**The weekly windows wait for the next open** (Jack, 2026-12-17: "Wait for the next open"). No week is lost because
the app was not opened in a window:
- The card for a week is built on the first open after Sunday 17:00 that week, however late, and waits on the strip
  until opened or until the next week's card replaces it; a replaced card stays in History.
- The grade, while the coach runs the plan, is written once per week, on that first open, for the week just ended.
  An open more than one full week late writes the grade for the most recent finished week only, and the skipped
  week's card says "no grade: the app was not opened that week". Each grade records the week it is for, so a late
  write can never land on the wrong week, and a second phone that opens the same week finds the grade written and
  writes nothing (the `coachState` `rev` check).
- Call it's week (section 8) follows the same rule: the week is scored on the first open after it ends.
- A test runs each window with opens on Sunday 18:00, the next Thursday, and 10 days later, and with the phone's
  clock moved across a time zone.

**What leaves the device:** with the coach consent, the week's figures card (totals, usuals, entry counts, busiest
hours, top tags by name, pattern lines, mood counts by word, training counts) goes to the weekly-words endpoint.
Without consent, nothing; the figures card stands alone.

## 8. Call it

Insights 16. Kept, with the fixes the calls page named (Jack, 2026-12-17: "Keep it, with those fixes"). It keeps the
name "Call it". Its Need page in the walk-through is the one exception to decision 18's "news goes to the strip", because Jack
chose a Monday item and a guess asks something of the person.

- **A Monday Need**, "Guess this week", in the catch-up tier, from the first open
  on or after Monday until the guess is made or the week ends; `Not this week` puts it away. A guess can be made or
  changed any day of that week, from the row, from History, or by telling the coach ("I'll have about 10 coffees this
  week"). Each call records the day it was made, and the score counts every guess but shows how many were made after
  Wednesday (inferred: a late guess is partly a reading, so the person sees it rather than having it dropped). Lena
  was blocked by the Monday-only window, not by the idea ([lena](../../uat/2026-12-17/lena.md),
  [lena-2](../../uat/2026-12-17/lena-2.md)).
- **The guess is a range dragged on a line** (Jack, 2026-12-18: "draggable handles on a line, not plus/minus
  buttons"). "How many glasses of wine?" shows one number line for the habit, its scale from zero to well past the
  person's busiest week, with last week's total marked as a quiet tick. Two handles set the low and high ends of the
  range; dragging the band between them moves both. The numbers sit above the handles as they move, whole units
  only, with a light tick at each unit. No plus or minus buttons, no stepper. VoiceOver adjusts each handle as an
  adjustable element, one unit per swipe.
- A first score at once, from a practice round over the last 8 finished weeks with those weeks' totals hidden
  (Lena's wish). Scoring keeps today's rule: from 4 scored weeks, a lean when the 95% t interval of the mean error
  excludes zero, and the share of ranges that held.
- Totals come from the day model, so a guess is scored on the same totals the weekly card shows (rule 1).
- **Calls are in backup**: a sealed optional synced collection, `calls` (`data-sync-and-sealing.md` section 8, same
  checklist as markers), so a new phone keeps them. On first launch the old `call-it` device file is copied once into
  `calls` and then left untouched.
- **The week waits for the next open** (section 7): a week is scored on the first open after it ends, and a week with
  no guess is skipped, never scored as a miss.

## 9. The year

**Insights 17 (Merge), Trends 21 (Merge), Claude features 11 (Improve).** One seasonal look-back: from 1 December to
15 January a strip line "Your 2026 is ready" opens the year cards (computed on the phone, free, no coach). The coach
offers to tell the year in words and offers the Letter beside it; the Letter keeps its own preview and saved list
(`coach-brain.md` and `coach-kit-and-actions.md` own the Letter). The Letter
offers 12 months or "this year" beside today's spans (Jack, 2026-12-17: "Yes, add a year"); that changes only the
Letter's span, not the cards.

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

**How often, and what the person is told.** One setting: off, once, or up to three a day, starting at once and rising
only when a pattern needs it (Jack, 2026-12-18; spine 3a, decision 1); no hourly. Beside
it, and wherever a pattern is refused for want of check-ins, the engine supplies an estimate: "at three a day, mood
patterns can start in about N weeks", from the stage-2 least-days rules and the person's answer rate so far. Check-ins are **offered where a
model waits for them** (what-the-app-needs open question 3; Mood 9): Marcus's "0 of 14 days" becomes "mood the day
after needs check-ins: 14 days with one. Start three a day?" with the switch on the card
([marcus](../../uat/2026-12-17/marcus.md)). Off by default; never turned on without that tap.

**Self-logged moods count, adjusted** (Jack, 2026-12-17: "Also count self-logged moods, adjusted"). With findings
waiting for the new model (section 1), this is a requirement on that model's mood inputs; until it ships,
self-logged moods show only as descriptions. Marcus logged
moods for three weeks and saw "0 of 14"; now those moods count, with the bias of chosen moments corrected:
- **Inputs.** The streams family's mood rows take two sources: drawn check-in answers within 60 minutes, and
  self-logged moods (any mood with `via` other than `checkIn`, plus check-in answers after 60 minutes).
- **Adjustment.** The source is a held-fixed term in each fit, the hour of day is taken out (as `drawnMoods` does for
  drawn moments today), and each day's self-logged moods are averaged to one value per day, so a person who logs five
  times on a bad day does not weigh that day five times. Where both sources exist on a day, both enter with the source
  term. A self-logged mood logged within 30 minutes after an entry of the habit being tested is left out of that
  habit's comparison, because it was likely logged because of the entry (inferred).
- **Gate.** This is a new comparison design, so it ships only once its null simulation holds the false-alarm line,
  including made-up people who log moods more on bad days and more after a heavy evening (rule 11). Until it passes,
  self-logged moods are shown as a description (section 4a), never as a finding.
- **What counts is said.** Every mood result names its inputs: "From 9 check-ins and 23 moods you logged. Moods you
  log yourself are adjusted for when you chose to log." A result built only on self-logged moods says so and offers
  check-ins as above.
- The family's size is unchanged (the same eighteen comparisons; only their input rows change), so no other line
  moves.

**Other inputs the models need**, each owned elsewhere as a Need: Health access at first use (section 3); the next-morning training check, which the plan's model needs (feature map,
"notifications that stay"); a "Clean day" answer (section 6).

## 11. How findings reach Today, Needs and the coach

- **Strip.** The report marks each pattern `new` when it was not shown in the previous kept report. The strip takes
  the top new one, once; `today-and-needs.md` ranks it against the other strip lines.
- **Needs.** The engine exposes due facts, not rows, as one value, `ModelOutputs`, the Needs engine's input
  (`today-and-needs.md` section 2):

  ```swift
  struct ModelOutputs: Sendable {
    let report: InsightsReport                  // new findings (`new` flags)
    let heavyDays: [HabitID: JournalDay]        // the heavy-day test, below
    let plainComparison: [HabitID: Comparison]  // "1.8 a day. Usually 1.4." (section 4b)
    let bodyLoadAtBedtime: BodyLoad?            // from the body-load maths (`history-and-settings.md`, What's still in you)
    let waitingFor: [ModelID: Progress]         // each model's threshold and progress (section 10)
    let due: [DueFact]                          // weeklyCardReady(week), callItOpen(week),
                                                // checkInDue(prompt), sourceWanted(source, because: Pattern)
  }
  ```

  The Needs engine turns them into rows (spine seam 3), except `weeklyCardReady`, which becomes the strip's weekly
  line (`today-and-needs.md` section 3); `callItOpen` is Call it's Need (section 8). Nothing here writes a row itself.
- **The heavy-day test** is owned here, unchanged: a habit's day is heavy when its total is strictly above the
  nearest-rank 90th percentile of its own daily totals, with the minimum history and use days of today's rule
  (`lib/insights/recovery.dart` `heavyCut`, `lib/reminder/heavy_day.dart`; `docs/architecture/urges-and-check-ins.md`).
  It runs in the engine package with a Dart-made golden over the fixture journals.
- **The coach, phone tier.** "What leads to my late wine?", "how did I sleep?", "did anything change?" are answered on
  the phone from the kept report as cards, with no call and nothing sent (decision 4). The reply says the phone
  answered. Until the new model ships, the report holds no findings: the phone tier answers from figures,
  descriptions (labelled) and chapters; a "what leads to" question gets the trigger shares as a description, with
  its label.
- **The coach, Claude tier.** When a question needs words beyond a card, the coach pipeline sends the relevant
  patterns, refusals and chapters as structured values (kind, habit, measure, effect, interval, basis, held-fixed),
  never the fits. **What leaves the device:** under the one consent, findings, which today go only behind the habits
  switch at words 2, up to 12 (`../today-coach-reach.md` :97). The "findings" consent area can be unticked; then the
  coach answers pattern questions from the phone tier only and says so. Descriptions (section 4a) go under the same
  area, with their label. Places, photos and Reminders are not read, so no finding rests on them. Calendar-based findings go only while the calendar
  area of the consent is ticked. Insights 19 (Keep) is honoured with the wording rewritten to this rule; Insights 7
  and 9's "the coach explains" rests on it.
- The deep look (Analyst) and Ask read the same day model and report, so a total or a trigger share in a Claude
  answer is the number on the screen (merge "the coach answers pattern questions from the engine"; rule 1).

## 12. Proving the Swift engine equal to the Dart one

Spine section 6: known-answer fixtures generated from the current Dart code, checked by Swift tests; no code copied.

**What parity covers.** Only what is ported: the day model, the figure functions and query registry, plain
comparison lines, descriptions, chapters (PELT and its boundary bootstrap), the heavy-day test and Call it scores. The page
and streams families are not ported (section 4), so they have no goldens; the new model is gated by the truth harness
and its null simulations instead. Items below that name the families stand as the standard the new model is judged
against, not as parity targets.

**Parity first, then change.** The ported parts are first made equal to Dart at one pinned commit of `master`. Every
deliberate difference after that (the two hidden comparisons, withdrawn prompts, the Preview gate gone, self-logged
moods, clean days, the dropped sources) is a named change that regenerates the affected goldens in the same commit, with its reason.

**Fixture journals.** Synthetic only; never a real export in the repo (the private engine comparison stays local).
Built from the existing generators (`test/insights/*_synthetic.dart`, `syntheticPerson`, the truth people in
`test/insights/truth/`): about 40 journals covering every comparison kind, each refusal reason, a guessed-time entry,
entries before 05:00, archived habits, a locked entry, cycle phases, calendar days, clean days and a logging gap, Call it weeks,
chapters, and the run without Health. Later build only, not in the first build's gating set: 'daylight' and 'a running
experiment and a run-on' (both cut, insights 12). Each is written as a plain JSON journal
plus Health days, so Swift reads it without Dart.

**Goldens.** A Dart tool on `master`, in `tools/rebuild/` (no app change, so the freeze is kept), commits its output
under `fixtures/`, and `rebuild` gets it by merging `master` (`build-order.md` section 3). It runs each fixture through
`scoreCalls`, the chapters maths, the heavy-day test, the plain comparison function, the figure
functions and the query registry (section 2a), and writes their outputs plus the user-visible view. Swift tests
compare at three strengths:

1. **Exact:** day assignment, spans, totals and usuals; comparison bands; heavy days;
   Call it scores.
2. **Within Monte Carlo error:** anything resting on random draws. Dart's block bootstrap, the fall search's shuffles
   and Chapters' boundary bootstrap (the one ported) use `dart:math`'s `Random` (`lib/insights/stats.dart:435`,
   `lib/insights/payoff.dart:290`, `lib/chapters/chapters_math.dart:264`), whose sequence Swift cannot reproduce. A
   bootstrap p-value must match within 4 standard errors of its 2,000 replicates (at p = 0.05 that is about ±0.02).
   Swift uses one named portable generator (mulberry32 or SplitMix64) for every draw, so its own results repeat
   across builds.
3. **Decisions:** shown or not shown must match exactly, except where Dart's p-value sits within that tolerance of
   its line; those fixtures are listed, and the fixture set is built so most effects sit far from any line.

**Null simulations** are separate from parity: a Swift generator (written from the stage-2 contract and the harsh
person's description, `docs/design/mood/stage-2.md` section 9) holds the false-alarm rates of section 4, not Dart's
draws. They run in the scheduled job, not per PR (rule 11).

**Device proof.** The engine is done only after a recorded run on an iPhone (as above) at 365 days within the time budget
(rule 10), and a replay of Jack's real journal through both engines on the Mac, compared locally, never committed.

## 13. What this section does not cover

The check-in flow, the mood field and its words, and all logging (`logging-and-inputs.md`); Need ranking, notification wording and
timing (`today-and-needs.md`); the weekly-words and Letter endpoints, models and allowance (`coach-brain.md`); the
cards' views and the experiment and marker actions (`coach-kit-and-actions.md`); Trends' charts, which read the day
model here (`today-and-needs.md` for the strip; History's charts per the design system).

## Seams I assumed

- **Store** (`data-sync-and-sealing.md`): a typed, sealed read of the whole journal and of moods, urges, check-ins,
  unanswered-prompt records, meals, sessions and weigh-ins, queryable by day range; sealed device files for the kept
  report and the check-in prompt file (withdrawn prompts stay there, never synced); two new
  optional synced collections (life-event markers, Call it calls), each run through the compatibility checklist so the frozen app
  survives them; `dayStates` (clean days) read by the day model.
- **Day rules** (`data-sync-and-sealing.md`): local-midnight days; this section's `DayModel` adds the 05:00 late-day
  rule on top and is the only place that does.
- **Needs** (`today-and-needs.md`): reads the due facts in section 11 and the strip's one "new pattern" line; owns
  ranking, the check-in notification and its wording.
- **Actions** (`coach-kit-and-actions.md`): dismiss an idea; mark a date; make or
  change a guess (`callIt.guess`); mark a day clean (`day.markClean`); connect a source; turn check-ins on at a pace. Screens and the coach call these; parity is tested there.
- **Message kit** (`coach-kit-and-actions.md`, `themes-and-design.md`): pattern, refusal, chapter, weekly
  and year cards are the same views on Patterns and in replies.
- **Coach pipeline** (`coach-brain.md`): the phone tier answers pattern questions from the kept report; a weekly-words
  endpoint takes the figures card and returns words and, while the coach runs the plan, the grade, with the
  digits-only check; the consent has a "findings" area (descriptions go under it, labelled) and a Calendar area.
- **Inputs** (`logging-and-inputs.md`): the check-in records each prompt's moment and odds as section 10 requires; a
  mood log records its source (`checkIn`, `entrySheet`, `wheel`, `coachAsked`).
- **Health** (`watch-and-system.md`): HealthKit read set, anchored sync, observer queries with background delivery,
  and own-write exclusion, delivered as daily values and samples to the engine.
- **Build order** (`build-order.md`): the scheduled null-simulation job, the Dart golden tool in `master`'s `tools/rebuild/`, the
  device timing run, and the local replay on Jack's journal.

## New questions for Jack

1. *(Decided, Jack, 2026-12-18: wait for the new statistics model. Applied in sections 1, 4 and 12.)* **Does the first Swift build show today's patterns, or wait for the new model?** Today Patterns shows the cards
   the current app shows. You decided on 16 December that a single new model of "what affects what" replaces the
   day-after cards once it passes its tests and a replay on your data. That model is not built, and the current app
   is frozen, so it can only be built in Swift. **Port first:** the Swift app ships today's cards, proven equal to the
   current app's on test journals; the new model follows in a later build and swaps in everywhere at once. Patterns
   works from the first build, and the two apps agree while both are in use. **New model first:** the statistics are
   built once, but Patterns, the weekly card and the coach's pattern answers wait for it, by weeks at least
   (inferred). Lean: port first. If you do nothing: port first.
2. *(Closed by question 1's answer: no Swift build ports today's comparisons, so neither is shown; the new model must
   hold its own line.)* **May the two comparisons that over-report start hidden?** "Weight trend against a habit" shows a pattern to about
   12 in 100 people who have no such link, where the limit is 10; "mood before a use" over-reports when check-ins come
   hourly, a pace the new app no longer offers, so that one touches only old hourly days. Your current app shows
   both. **Hide until fixed:** no false weight or hourly mood cards; someone with a real
   weight link sees nothing until the fix. **Show as today:** matches the current app; a few people see a pattern that
   isn't there. Lean: hide, as was done for the mood-at-entry card. If you do nothing: hidden.
