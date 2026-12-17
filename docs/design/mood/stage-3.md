# Mood stage 3: one model of what affects what, replacing today's cards

Stage 3 of round 32 (`docs/history/handover-to-2026-12-16.md`; design `engine.md`, variant A, "each thing on its own clock"). Jack's decision
(2026-12-15): the new engine **replaces** today's Insights cards, but only after it (1) recovers planted links on
synthetic data and (2) is replayed on Jack's own data through Diagnostics and compared with today's cards. This file
is the build plan and the acceptance gates. What exists now is the groundwork that waits on nothing: this plan, the
truth generator and the validation harness (`test/insights/truth/`). No engine yet. Jack answered this plan's
calls on 2026-12-16 (section 13); his answers are folded into sections 8, 10 and 12.

Binding from earlier stages and decisions:
- Urges and random check-ins are inputs only: never a target, never a total (Jack, round 32).
- Runs without Health on the phone; the Mac later (stage 5).
- The coach's findings share, the weekly review and experiments move to the model in this stage, when the page does
  (Jack, 2026-12-16; section 8). What the coach may do with a finding is unchanged: citing a link and proposing an
  experiment from it stay stage 4.
- Floors stay above zero and refuse small effects (`engine.md` 1.5; the State of Mind floor rule `mood-floor` A, Jack,
  2026-11-12: half the person's own day-to-day spread).
- Data shape stays compatible; the page's family of comparisons gains nothing (stage 2's rule).

## 1. Nodes, by how much data exists

Grouped nodes come first; fine nodes open only under a grouped link already shown (tree-ordered testing, Yekutieli
2008). Each node is read from what the app already holds (section 6).

| Node | Read from | 90 days | 180 days | 365 days |
|---|---|---|---|---|
| Sleep amount | Health `sleepAsleep` (last night, noon to noon) | yes | yes | + stages: `sleepCore`, `sleepDeep`, `sleepREM` |
| Sleep timing | Health `sleepOnset`, `sleepEnd` | | yes | yes |
| Recovery | Health HRV (SDNN), resting heart rate, respiratory rate, as one z-mean | yes | yes | + each measure alone |
| Movement | Health `stepCount`, active energy | yes | yes | yes |
| Training | `SessionMoment`: done, partial or skipped; effort (Borg) | yes | yes | + effort and outcome apart |
| Eating energy | `FoodItem.kcal`, the day's sum over logged meals | yes | yes | + by meal |
| Eating timing | the day's last meal (`FoodItem.minutes`) | | yes | yes |
| Caffeine | `FoodItem.caffeineMg` and the caffeine habits' entries | yes | yes | + after 15:00 apart |
| Alcohol | `FoodItem.alcoholG` and the alcohol habits' entries | yes | yes | yes |
| Each unarchived habit | entries: use, amount, time of last use | 3 most logged | up to 5 | up to 5, + amount and timing apart |
| Mood pleasantness | `MoodMoment` at drawn moments; Health State of Mind as a second route | yes | yes | yes |
| Mood energy | `MoodMoment` at drawn moments | yes | yes | yes |
| Weight trend | `WeightMoment` | yes | yes | yes |
| Load | calendar busy time, reminders missed | | yes | yes |
| Place | stays: home or away | | yes | yes |
| Urge (input only) | check-in strength at drawn moments, noted urges | yes | yes | yes |
| Cause-only | weekday, trend and period, day length, cycle phase, holidays, travel, an illness flag from wrist temperature | held fixed | held fixed | held fixed |

So about 14 grouped nodes at 90 days, about 21 at 180 (16 plus up to 5 habits), and 60 to 80 with the fine ones at
365. Spend has no stream and is left out. The words of a mood log are not in `MoodMoment` (stage 2 left them out on
purpose), so `engine.md`'s measurement layer (1.4) and word-level nodes wait for a later stage; stage 3 reads mood as
pleasantness and energy.

Before 90 days the engine shows nothing as a finding: it says what it is learning and what more days will buy. It
starts fitting at 42 days (two lag windows, about 14 terms held fixed and the residual days the gates need), and
links seen then are graded early (section 5).

## 2. Lag windows

Each window ends strictly before the target's moment, on the target's own clock (a night for sleep, each check-in for
mood, the evening for "did the habit happen"). A day runs from waking to waking: `sleepEnd` when Health has it, else
05:00 as today's `lateDayOf`.

| Data | Windows per pair | Which |
|---|---|---|
| Under 180 days | 2 | the nearest on the target's clock (earlier phases of the same wake-day; for sleep, the evening before) and the previous wake-day |
| From 180 days | 4 | + the mean of the three wake-days before, + a 7-day carry-over |
| From 365 days | 6 | + the last 2 hours and the last 8 hours, for event targets (a mood log, a use) |

A pair gets one group test across its windows (`engine.md` 3.2, "Lags"); the lag shown is where the weight sits, and
when it is split the card says the timing is unclear. Sleep debt (shortfall against the person's 7-day median) and
training fatigue (a two-time-constant response to session load) are fixed kernels, not learned.

## 3. What is held fixed

| Data | Held fixed (about) |
|---|---|
| Under 180 days | the cause-only terms (the weekday as stage 2 holds it, a trend and a level per period as `periodsOf`, day length, cycle phase); the target's own previous value; the source's previous value; the day-before use of each habit; a step at each coach plan change and each experiment period. About 14 terms, the adjustment today's engine uses. Links found here are labelled as adjusted for the basics only. |
| From 180 days | + yesterday's value of every grouped node, shrunk (ridge, its weight estimated by empirical Bayes per domain pair). Links from the first stage are re-judged; one that does not survive is withdrawn with a reason. |
| From 365 days | + the fine nodes' own pasts under their parent. |

Standard errors are widened for neighbouring days that resemble each other, as `judgeDays` and `scoreWidening` do
today. A missing source value is left out of its window's mean; a window with nothing in it drops the row for that
pair, never imputed (the imputation in `engine.md`'s simulation is one of the things that raised its false share).

## 4. Families

Three, each with its own false-discovery step, none reading another's p-values:

1. **The page's family**, unchanged to the byte. The comparisons the engine replaces keep running in it, unshown on
   the page, so no kept card's threshold moves (stage 2's rule). With the switch on, nothing outside the page reads
   them: the readers section 8 names move to the model at the same time.
2. **Grouped links**: every ordered pair of grouped nodes (urges never a target), one group test per pair, adaptive
   shrinkage over the pair-level z-scores (Stephens 2017) giving each a local false sign rate.
3. **Fine links**, tested only under a grouped link shown in 2.

The streams family (`linkTests`) retires from the page when the switch (section 9) is on; with it off, stage 2's page
stands as it is.

## 5. Grades

| Grade | Means | What it needs |
|---|---|---|
| tested | the person's own experiment confirmed it | a finished self-experiment's verdict on the same pair and sign (today's experiments: `lib/insights/experiment.dart`) |
| consistent | shown as a finding | local false sign rate at most the calibrated line (`engine.md` starts at 0.05; null calibration sets it); effect at or above its floor; the 7-day block bootstrap interval excludes zero; the sign survives leaving out each week in turn |
| early | leaning, not a finding | a pair in the top of the shrinkage posterior that fails one of the checks; shown as "still learning", with no size, never to the coach |

Only tested and consistent count as found for the gates below, and only they are drawn as cards or edges with a
size. Floors are per node: the person's own half spread for mood and Health measures (as today), the literature floor
where it is higher.

## 6. What it reads

The engine is a top-level function of `InsightsInput`, the value `EngineInputs.toInput()` gives the page's engine
(`lib/providers/insights_session.dart`), so the Diagnostics replay feeds it exactly what the phone did:
- **Stage 2's streams** (`InsightStreams`): `drawnMoods` and `moodDays` for the mood nodes (drawn moments only, the
  time of day taken out, as stage 2 does; `entry` and `self` logs never join a node's day value); `FoodItem` for
  eating, caffeine and alcohol (an item that `countsAs` a habit is that habit's entry, never counted twice);
  `SessionMoment`, `WeightMoment`; `CheckInMoment` and `UrgeMoment` for the urge (input only).
- **Today's Health inputs** (`InsightsInput.outcomes`, the `HealthMetric` ids): sleep, recovery, movement; the
  hours-after samples are not read (sub-hour heart rate stays with the kept cards). Health's State of Mind is the
  pleasantness node's second route: samples Penchant wrote are already filtered out (`HealthDays.ownMood`), and the
  two routes are one node with a per-route offset, never two nodes.
- **The journal's uses** for each habit node, with archived habits held fixed and never reported.
- **Calendar, reminders and stays** for load and place, from 180 days.
- With no Health values, the Health nodes are absent and the rest runs (stage 2's run without Health).

## 7. Where it runs

In the same `Isolate.run` as `computeInsights` (`lib/providers/insights_provider.dart`), after the page's family, on
the same input copy; timed with `insightsStage` stage timers. `engine.md` 3.3 estimates 1 to 2 seconds per recompute
on an iPhone (worked, not measured). Budget: under 3 seconds at 365 days on Jack's iPhone, measured with the stage
timers before the switch goes on; a run past 10 seconds is abandoned and the page shows today's cards with a line
saying so. The report gains a `model` part (`insightsViewFormat` 10), kept in the sealed `last-report` file like
stage 2's links; nothing new leaves the device. The feature table is rebuilt from the input each run (no
incremental state in stage 3), so nothing needs keeping beyond the report.

## 8. What replaces which card, and what stays

| Today | Fate | Why |
|---|---|---|
| Habit findings: day after, by use and by amount (`findings`, kinds `use`, `dose`, `lastUse`) | replaced | the same question as habit to sleep, recovery and movement links |
| Cut-points (`doseLine`, `timeLine`) | kept under a shown link | `engine.md` 3.4: thresholds only on shown links |
| Before a use (`beforeUse`) | replaced | sleep, recovery and mood to habit links |
| Nights after heavy days (`recovery`) | replaced | the 3-day and 7-day windows |
| The streams family, all eighteen | replaced | each is a habit-to-stream pair the grouped family tests both ways |
| Calendar days (`calendarDays`) | replaced from 180 days | the load node |
| Habit after habit within minutes (`follows`) | kept | event-level, under the engine's shortest window |
| Hours after a use, the hour before (`hoursAfter`, `hourBefore`) | kept | sub-hour heart rate, not a day-level node |
| After calendar events, at places (`afterEvent`, `atPlace`) | kept | event-level |
| Triggers, day tags (`triggers`, `dayTags`) | kept | tags on entries and notes, not nodes |
| Urge at entries against check-ins (`checkInUrges`) | kept | a comparison of two ways of answering, not a link |
| Level shifts, payoffs, replacements (`shifts`, `payoffs`, `replacements`) | kept | changes of level over months; the engine's 90-day against 365-day comparison covers links that weaken or grow, not levels |

Replaced comparisons keep running in the page's family, unshown (section 4). The other readers of
`InsightsReport.findings` move to the model in this stage, under the same switch, so the page and everything that
quotes it never disagree (Jack, 2026-12-16: "Move them in the same stage"; the replacement waits on this work):

| Reader today | With the switch on |
|---|---|
| The coach's findings share (`training.md`, behind its own opt-in) | the model's tested and consistent links, in the share's existing shape; early links never |
| The weekly review and its words (`lib/insights/weekly_words.dart`) | the week's model links in place of its findings; the words sent unchanged in kind (counts, ids, no note text) |
| The experiment card and its suggestion (`lib/insights/experiment.dart`) | suggested from a consistent link; a finished experiment's verdict is what grades a link tested (section 5) |

With the switch off each reads `findings` as today. The coach gains no new act: citing a link to the person and
proposing an experiment from one stay stage 4.

## 9. The switch

A new Preview switch, "New Insights model", off by default, on only on the two household phones until Jack says
otherwise (round 32's build rule). With it off nothing changes. With the Mood switch on and it off, the engine runs
in shadow: its result goes to the trace and a Full debug bundle, never to the page, so every bundle from then on
carries both for the comparison. With it on, the page shows the model (map, after X, before Y, cards by grade) in
place of the replaced cards. The switch goes on only after both gates in section 10 and 12 are met and Jack has seen
the comparison.

## 10. Acceptance gates on synthetic data

From `engine.md` section 9 (1 and 2) and section 2, with recovery restated relative to what is findable (Jack,
2026-12-16). Each is measured by the harness (section 11) over seeded made-up people; the engine passes only with every
one met on the full run (at least 200 people per scenario and span).

| Gate | Target | Source |
|---|---|---|
| Recovery, strong links (planted 0.40) | at 90, 180 and 365 days, at least half the share the every-correlation engine finds | Jack, 2026-12-16 |
| Recovery, medium links (planted 0.25) | at 180 and 365 days, at least half the share the every-correlation engine finds | Jack, 2026-12-16 |
| False share of what is shown, with links planted | at most 0.10 | `engine.md` 9.1 (skeleton before calibration: 0.11 to 0.15) |
| No link anywhere: people shown any finding | at most 0.10 | the streams family's line (stage-2.md section 4); `engine.md` 9.2 names no number |
| Direction right among directed findings on planted pairs | at least 95% | `engine.md` 9.1 |
| Sign right when found | at least 95% | this file (the skeleton's was 100%) |
| Lag right or the next window | at least 80% | `engine.md` 9.1 |
| Hidden driver | reported, not gated: false share and false links per person on driven pairs | `engine.md` 2.4: only randomisation removes them |

**How recovery is judged** (Jack, 2026-12-16, "Relative to what is findable"). The generator renders each node
through what the app records (a habit as entries, mood at a few random moments, a scale's noise), so a link planted at
0.40 reads as a partial correlation of about 0.21 in the rendered streams, and `engine.md`'s absolute targets were set
on nodes seen as they are. The bar is therefore the engine that shows every plain correlation at p under 0.05 (no
false-discovery control): at each gated planted strength and span, the engine must find at least half the share that
engine finds, counted over the same planted links (those the engine under test can express), on the same people.
The false share of 0.10, sign, direction, lag and no-link gates are unchanged. A gated strength the reference finds
none of, or with nothing planted within the engine's reach, counts as missed. Planted 0.15 and 0.80 are reported, not
gated (`engine.md` named targets only for 0.25 and 0.40). Recovery by the strength the streams read is still printed
beside it, ungated.

Not yet measured by the harness, and owed before the switch goes on (`engine.md` 9.1 to 9.3): 95% ranges covering the
truth 93% to 97% of the time (needs the finding's interval); week-to-week flicker under 5% (needs a rerun a week
later on the same person); negative controls (future-to-past pairs at the null rate, which the harness can plant as
links whose lag runs backwards); null data from real-shaped streams shuffled in 7-day blocks (run privately on
Jack's export, section 12).

## 11. The truth generator and the harness

`test/insights/truth/`:
- `truth_person.dart`: `truthPerson(seed, TruthSpec)`, a made-up person over N days drawn from hidden day-level
  nodes (the fourteen of section 1's 90-day column, with three habits): each carries over from the day before, has a
  weekend shift, and Wine and Snack come in spells of about two weeks. Planted links (`PlantedLink`: source, target,
  lag, strength, sign) push the target's day-to-day change by `strength` times the source's standardised window, so
  with the target's yesterday held fixed the two correlate at about `strength` on the hidden scale. Options: a hidden
  driver (moves pleasantness, sleep, Wine, eating and the urge together), missing Health days, unlogged meals and
  weigh-ins, quiet days, prompts answered less when low, no Health at all. It renders every stream the engine reads:
  entries with times and amounts, check-ins and mood logs at random prompts with the drawn moment kept (entry and
  self-started logs too), meals with kcal, caffeine and alcohol, sessions with effort, weigh-ins, noted urges, and
  Health's sleep, HRV, resting heart rate and steps. Noted urges come for Wine and Snack. `truthOfStage2` wraps
  stage 2's `syntheticPerson` as a person with no link; the full run draws 400 of them as stage 2's own null test
  does, so stage 2's row there must match that test's 8.8%.
- `truth_harness.dart`: an engine is `List<Finding> Function(InsightsInput)` with what it can express (`reaches`). A
  finding is a source, a target, a lag, a sign and whether it is directed. Each is scored as a hit (the planted pair,
  the right way round or undirected), reversed, mediated (two planted links end to end) or false. Per span of days
  and per engine it reports recovery by planted strength and by read strength, false share, sign, direction and lag
  accuracy, people shown anything with no link and findings per person-year, and with a hidden driver the false
  share and false links on driven pairs; then each gate missed, the pairs most often false, and, for an engine that
  can say (`whyMissed`; stage 2 gives each comparison's refusal), why each planted link within reach was missed.
- `truth_days.dart`: the streams as one value per node per day, and `observedStrength`, a planted link's strength as
  the rendered streams read it.
- `truth_engines.dart`: stage 2's family as a stand-in engine (each test id mapped to a node pair: `afterHabit` runs
  from the habit, `beforeHabit` to it, `sameDay` and `mood.at.entry` undirected), an engine that shows every plain
  correlation at p under 0.05 the same day or a day apart, and one that shows nothing.
- `truth_harness_test.dart`: the three checks, 30 people per scenario at 180 days, about 18 seconds on the Mac; every
  engine's recovery is gated against the every-correlation engine from the same run (`TruthRun.failures`). The
  full table:

```
flutter test test/insights/truth/truth_harness_test.dart --dart-define=TRUTH_PEOPLE=200 \
  --dart-define=TRUTH_DAYS=90,180,365 --dart-define=TRUTH_LINKS=wide --dart-define=TRUTH_STAGE2_PEOPLE=400
```

### What it measured (2026-12-16, after merging master, under the relative recovery gate)

The CI run (30 people per scenario, 180 days; links planted: Wine to the next day's pleasantness at 0.80, the urge to
the next day's Snack at 0.40, Wine to the next day's kcal at 0.25, coffee to the same day's pleasantness at 0.15, and
sleep to the same day's energy at 0.40, which stage 2 cannot express):

| Engine | Found at 0.15 | 0.25 | 0.40 | 0.80 | Read as 0.15 | 0.25 | 0.40 | False share | Sign right | Direction right | Lag right or next | No link: people shown any | Per person-year | Driver: false share | Driver: false on driven pairs per person |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Stage 2 family | 0% | 3% | 7% | 30% | 5% | 30% | - | 25% | 100% | 100% | 100% | 7% | 0.20 | 12% | 0.00 |
| Every correlation | 17% | 43% | 80% | 100% | 55% | 97% | - | 81% | 100% | 84% | 100% | 100% | 44.2 | 82% | 6.67 |
| Shows nothing | 0% | 0% | 0% | 0% | 0% | 0% | - | none shown | | | | 0% | 0 | none shown | 0 |

Planted strengths as the rendered streams read them: 0.15 reads 0.06, 0.25 reads 0.13, 0.40 reads 0.21, 0.80 reads
0.32. Stage 2 shows 16 findings over 30 people here, so its shares rest on a handful each.

Against the gates (section 10):
- Every correlation meets recovery by construction (it is the reference) and fails on false share (81%), on people
  shown anything with no link (100%, about 44 findings a person-year) and on direction (84%).
- Shows nothing fails only on recovery: 0% against lines of 40% (strong; half of the reference's 80%) and 22%
  (medium; half of 43%).
- Stage 2's family fails the relative gate as well: strong 7% against 33% (half of the 67% the reference finds over
  the strong links stage 2 can express; the sleep-to-energy link is out of its reach) and medium 3% against 22%; its
  false share here is 25% (4 of 16). It passes the no-link line (7% of 30 people; its own 400-person run measured
  8.8%), sign, direction and lag. Its misses are refusals within the noise and, for the urge before Snack and coffee,
  too few days for one comparison: its floors are half the person's own spread of the daily value, and a link planted
  at 0.40 reaches a third to a half of that once rendered. So stage 2 does not meet Jack's bar; the stage 3 engine
  must.

The full table, rerun after merging master (`TRUTH_LINKS=wide`: twelve links, four of each strength, as `engine.md`
section 2 planted, over the fourteen nodes; 100 people per scenario and span; about four and a half minutes on the
Mac). The read-as columns count only links within the engine's reach, so stage 2's are mostly empty:

| Engine | Days | Found at 0.15 | 0.25 | 0.40 | Read as 0.15 | 0.25 | 0.40 | False share | Sign right | Direction right | Lag right or next | No link: people shown any | Per person-year | Driver: false share | Driver: false on driven pairs per person |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Stage 2 family | 90 | 0% | 1% | 1% | 1% | - | - | 71% | 100% | 100% | 100% | 6% | 0.28 | 56% | 0.02 |
| Stage 2 family | 180 | 1% | 2% | 3% | 3% | - | - | 38% | 100% | 91% | 100% | 10% | 0.22 | 31% | 0.01 |
| Stage 2 family | 365 | 1% | 3% | 1% | 2% | - | - | 55% | 100% | 100% | 100% | 8% | 0.08 | 42% | 0.02 |
| Every correlation | 90 | 15% | 33% | 56% | 30% | 69% | 56% | 75% | 95% | 78% | 100% | 100% | 80.2 | 77% | 3.86 |
| Every correlation | 180 | 24% | 54% | 78% | 56% | 77% | 80% | 69% | 96% | 86% | 100% | 100% | 42.9 | 72% | 5.41 |
| Every correlation | 365 | 30% | 73% | 95% | 79% | 94% | 98% | 63% | 99% | 84% | 100% | 100% | 22.6 | 68% | 7.74 |
| Shows nothing | each | 0% | 0% | 0% | 0% | 0% | 0% | none shown | | | | 0% | 0 | none shown | 0 |

Planted 0.15, 0.25 and 0.40 read as about 0.07, 0.15 and 0.25 at every span. Stage 2 can express seven of the twelve
links (five are between two streams, which it never compares). The relative recovery lines this sets, over all
twelve links (half the every-correlation row): strong 28% at 90 days, 39% at 180, 48% at 365; medium 27% at 180 and
37% at 365. Over the seven stage 2 can express the lines are 20%, 34% and 45% (strong) and 20% and 29% (medium).
Read with care:
- Stage 2 misses every recovery line (1% to 3% found) and the false share at every span (71%, 38%, 55%), and
  direction at 180 days (91%); it shows 14 to 21 findings over 100 people a span, so those shares rest on a handful
  each. Its no-link line holds: 6%, 10% and 8%.
- Stage 2's false findings are each a habit against a stream with no planted link between them (coffee and the day's
  kcal, Snack and weight, Wine and training). Why each arises is inferred, not checked: every node carries over and
  several share the week, and stage 2 holds the week and the trend but not the other nodes. Holding yesterday's value
  of every grouped node (section 3) is what variant A adds against that.
- The every-correlation engine meets recovery by construction and fails false share, the no-link line and direction
  at every span. The stage 3 engine must keep half its recovery while cutting the false share from 63% to 75% down to
  10%.

## 12. The replay on Jack's data

Needs a Full debug bundle made with the Mood switch on, so it carries the streams (`engineInputsFormat` 2; a format 1
bundle has none). One arrived on 2026-12-16, but the Mood switch had been on for only days, so the replay waits until
a bundle carries a few weeks of data.

How it is run: the replay (`tools/debug-bundle/`, `flutter test tools/debug-bundle/replay_test.dart
--dart-define=BUNDLE=<path>`) already rebuilds `InsightsInput` from the bundle and reruns `computeInsights`. Stage 3
adds a comparison step that runs the model on the same input, maps today's shown cards and the model's links into the
harness's vocabulary (node, node, lag, sign, the adapter style of `truth_engines.dart`) and prints one row per pair
either shows: today's verdict, size and interval; the model's grade, size, interval and lag; and for every pair where
they differ, the reason (under the floor, interval across zero, refused for days, a held-fixed term today's card does
not hold, a window today's card does not test). The bundle and the output stay outside the repo, as the private
engine comparison already does; only counts and plain reasons reach a pitch.

How it is read (proposed targets, not from `engine.md`, whose item 9.7 asks only for agreement with differences
explained):
- Every pair both show: the same sign. Any opposite sign blocks the switch until explained.
- At least 80% of today's shown cards on a question the model replaces are shown by the model (consistent or tested)
  or are early with the reason stated; the rest each have a reason from the list above.
- Where both give an interval, they overlap for at least 90% of pairs.
- Every model link today's engine could not have asked (a new pair, a window, a direction) is listed for Jack to
  look at by eye: on his own life he is the judge of whether it reads true.
- Semi-synthetic (`engine.md` 9.6), run privately: plant a link of each strength into Jack's real streams and
  recover it, so the recovery gates are checked on his gaps and rhythms, not only the generator's.

The result goes to Jack as a pitch: what the page would lose, what it would gain, the disagreements with reasons,
and a recommendation on turning the switch on.

## 13. Jack's answers and what is still open

Answered 2026-12-16:
1. **Which scale the recovery gates use**: "Relative to what is findable". Pass if the engine finds at least half of
   what the every-correlation engine finds, at a false share of at most 0.10; the false, direction and no-link checks
   stay as designed (section 10; the harness gates this way now).
2. **What the coach, the weekly review and experiments read before the model**: "Move them in the same stage". They
   switch with the page, and the replacement waits on that work (section 8).
3. **Recording unanswered prompts**: "Record them". What exists in the code today: every mood prompt the app puts in
   its ledger (a random check-in's mood prompt and the prompt after an entry; the record's `coach` prompt kind is
   reserved, and nothing raises a coach mood prompt yet) gets a sealed `moods` record
   of kind `unanswered` once it can no longer be answered (`MoodPromptLedger.sweep`, `MoodMiss`: prompt kind, the
   moment it came and the odds it was drawn at), unless a log was written at its id. The ledger takes check-in prompts
   only while mood prompts are on (`moodPromptsActiveProvider`), so with the Mood switch off nothing is recorded.
   Check-ins themselves store only answered ones (`check_in.dart`), so a check-in's own silence is known only through
   its mood prompt's record. The records are exported (`export.dart`) but not read by Insights: `MoodMoment` and
   `InsightStreams` leave them out. The model will read them as a new stream, the prompts shown with their odds and
   whether answered, to hold non-response fixed (section 3); that needs the stream added to `InsightStreams` and to
   the bundle's engine inputs (a new `engineInputsFormat`).
4. **The mood-at-entry card**: hidden for now, in a separate change.
5. **A Full debug bundle**: arrived; too few days with the Mood switch on for the replay (section 12).

Still open, for later:
1. **The floors.** The floors that make a card worth acting on (half the person's own spread, Jack's rule for State of
   Mind) also apply to the model. Measured on stage 2: the links it missed were refused as within the noise (and, for
   the urge before Snack, too few days for one comparison), not as too small. Whether the floors cost the model links
   it could otherwise show is not measured yet (inferred likely for medium links). No call now; it comes back with
   numbers once the engine exists.
2. **The replay's agreement targets** (section 12: same sign on every shared pair, 80% of replaced cards carried, 90%
   of intervals overlapping). Proposed here, not in `engine.md`; they come to Jack with the replay.
3. **Which cards go** (section 8): shown to Jack with the replay comparison, since it changes his page.

Not for Jack (decided here, reversible): the node list, lag windows and terms held fixed (from `engine.md`); the sign
target; mood read as pleasantness and energy only until the words are in the streams; running in the page's isolate
under a 3-second budget.
