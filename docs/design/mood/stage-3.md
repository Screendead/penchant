# Mood stage 3: one model of what affects what, replacing today's cards

Stage 3 of round 32 (`HANDOVER.md`; design `engine.md`, variant A, "each thing on its own clock"). Jack's decision
(2026-12-15): the new engine **replaces** today's Insights cards, but only after it (1) recovers planted links on
synthetic data and (2) is replayed on Jack's own data through Diagnostics and compared with today's cards. This file
is the build plan and the acceptance gates. What exists now is the groundwork that waits on nothing: this plan, the
truth generator and the validation harness (`test/insights/truth/`). No engine yet.

Binding from earlier stages and decisions:
- Urges and random check-ins are inputs only: never a target, never a total (Jack, round 32).
- Runs without Health on the phone; the Mac later (stage 5).
- Nothing reaches the coach until stage 4 (cite, propose an experiment).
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
   the page, so no kept card's threshold moves (stage 2's rule) and the readers section 8 names keep their source.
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

Replaced comparisons keep running in the page's family, unshown (section 4). The coach's findings share, the weekly
review and its words, and the experiment card and suggestion read `InsightsReport.findings` today and keep doing so
until stage 4 moves them to the model; whether that interim is acceptable is a call for Jack (section 13).

## 9. The switch

A new Preview switch, "New Insights model", off by default, on only on the two household phones until Jack says
otherwise (round 32's build rule). With it off nothing changes. With the Mood switch on and it off, the engine runs
in shadow: its result goes to the trace and a Full debug bundle, never to the page, so every bundle from then on
carries both for the comparison. With it on, the page shows the model (map, after X, before Y, cards by grade) in
place of the replaced cards. The switch goes on only after both gates in section 10 and 12 are met and Jack has seen
the comparison.

## 10. Acceptance gates on synthetic data

From `engine.md` section 9 (1 and 2) and section 2. Each is measured by the harness (section 11) over seeded made-up
people; the engine passes only with every one met on the full run (at least 200 people per scenario and span).

| Gate | Target | Source |
|---|---|---|
| Recovery, strong links (0.40) | at least 40% at 90 days, 90% at 180 | `engine.md` 9.1 (skeleton reached 44% and 95% at 21 nodes) |
| Recovery, medium links (0.25) | at least 50% at 180 days, 95% at 365 | `engine.md` 9.1 (skeleton: 52% and 96%) |
| Recovery, strong at 365 | at least 90% | inferred: never below its 180-day target |
| False share of what is shown, with links planted | at most 0.10 | `engine.md` 9.1 (skeleton before calibration: 0.11 to 0.15) |
| No link anywhere: people shown any finding | at most 0.10 | the streams family's line (stage-2.md section 4); `engine.md` 9.2 names no number |
| Direction right among directed findings on planted pairs | at least 95% | `engine.md` 9.1 |
| Sign right when found | at least 95% | this file (the skeleton's was 100%) |
| Lag right or the next window | at least 80% | `engine.md` 9.1 |
| Hidden driver | reported, not gated: false share and false links per person on driven pairs | `engine.md` 2.4: only randomisation removes them |

**The scale strength is judged on is open.** `engine.md` measured its skeleton on nodes seen as they are. The
generator renders each node through what the app records (a habit as entries, mood at a few random moments, a
scale's noise), and a link planted at 0.40 reads as a partial correlation of about 0.21 to 0.25 in the rendered
streams; even one planted at 0.80 reads about 0.32 (section 11). The harness gates on the planted strength, as
`engine.md` wrote the targets, and reports beside it recovery by the strength the streams read (each link binned by
its mean reading over the people, to the nearest of 0.15, 0.25 and 0.40, from 0.10, 0.20 and 0.325; binning each
person's own reading would sort links by the same noise an engine tests). On the planted scale, the engine that
shows every plain correlation already falls under the strong and medium targets at 180 days; on the read scale,
nothing the generator plants reads as strong. Which scale the gates use changes how hard Jack's bar is, so it is
his call (section 13). A gated strength with nothing planted within an engine's reach counts as missed, never as
met.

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
- `truth_harness_test.dart`: the three checks, 30 people per scenario at 180 days, about 17 seconds on the Mac. The
  full table:

```
flutter test test/insights/truth/truth_harness_test.dart --dart-define=TRUTH_PEOPLE=200 \
  --dart-define=TRUTH_DAYS=90,180,365 --dart-define=TRUTH_LINKS=wide --dart-define=TRUTH_STAGE2_PEOPLE=400
```

### What it measured (2026-12-16)

The CI run (30 people per scenario, 180 days; links planted: Wine to the next day's pleasantness at 0.80, the urge to
the next day's Snack at 0.40, Wine to the next day's kcal at 0.25, coffee to the same day's pleasantness at 0.15, and
sleep to the same day's energy at 0.40, which stage 2 cannot express):

| Engine | Found at 0.15 | 0.25 | 0.40 | 0.80 | Read as 0.15 | 0.25 | 0.40 | False share | Sign right | Direction right | Lag right or next | No link: people shown any | Per person-year | Driver: false share | Driver: false on driven pairs per person |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Stage 2 family | 0% | 10% | 0% | 40% | 3% | 6% | 52% | 6% | 93% | 100% | 100% | 13% | 0.41 | 35% | 0.03 |
| Every correlation | 20% | 60% | 92% | 100% | 69% | 96% | 100% | 79% | 100% | 81% | 100% | 100% | 44.5 | 82% | 6.17 |
| Shows nothing | 0% | 0% | 0% | 0% | 0% | 0% | 0% | none shown | | | | 0% | 0 | none shown | 0 |

Planted strengths as the rendered streams read them: 0.15 reads 0.05, 0.25 reads 0.14, 0.40 reads 0.25, 0.80 reads
0.35.

What this shows about the harness:
- The engine that shows every correlation finds nearly everything and fails on false share (79% of what it shows is
  on no planted pair) and with no link shows every person something (about 45 findings a person-year). The checks
  hold that it fails both.
- The engine that shows nothing fails only on recovery.
- Stage 2's family, which was calibrated to its own line, is told from both: it finds the link planted past its
  floors (40%), shows little that is false (6%), and with no link shows 13% of 30 people anything (stage 2's own
  400-person run measured 8.8%; 30 people carry a standard error of about 6 points). It misses the recovery gates by
  design: its floors are half the person's own spread of the daily value, and a link planted at 0.40 reaches about a
  third to a half of that floor once rendered (mood after Wine averaged 0.42 floors). That is the floors doing their
  job, and it is the main thing stage 3 must settle (section 13).

The full table (`TRUTH_LINKS=wide`: twelve links, four of each strength, as `engine.md` section 2 planted, over the
fourteen nodes; 100 people per scenario and span; about four and a half minutes on the Mac):

| Engine | Days | Found at 0.15 | 0.25 | 0.40 | Read as 0.15 | 0.25 | 0.40 | False share | Sign right | Direction right | Lag right or next | No link: people shown any | Per person-year | Driver: false share | Driver: false on driven pairs per person |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Stage 2 family | 90 | 0% | 1% | 1% | 0% | 2% | 0% | 60% | 50% | 50% | 100% | 10% | 0.41 | 56% | 0.05 |
| Stage 2 family | 180 | 0% | 1% | 3% | 1% | 1% | 43% | 47% | 88% | 100% | 100% | 6% | 0.16 | 50% | 0.01 |
| Stage 2 family | 365 | 0% | 2% | 2% | 2% | 2% | 0% | 38% | 100% | 83% | 100% | 3% | 0.03 | 57% | 0.01 |
| Every correlation | 90 | 18% | 33% | 51% | 18% | 55% | 92% | 76% | 95% | 78% | 100% | 100% | 83.3 | 76% | 3.67 |
| Every correlation | 180 | 19% | 50% | 78% | 45% | 89% | 95% | 69% | 97% | 83% | 100% | 100% | 42.2 | 73% | 5.33 |
| Every correlation | 365 | 31% | 75% | 96% | 83% | 99% | 100% | 63% | 99% | 85% | 100% | 100% | 23.2 | 68% | 7.76 |
| Shows nothing | each | 0% | 0% | 0% | 0% | 0% | 0% | none shown | | | | 0% | 0 | none shown | 0 |

Planted 0.15, 0.25 and 0.40 read as 0.07, 0.15 and 0.25 at every span. Stage 2 can express seven of the twelve links
(five are between two streams, which it never compares). Read with care:
- Stage 2 shows 10 to 15 findings over 100 people a span, so its false share, sign and direction rest on a handful
  each (the 43% "read as 0.40" at 180 days is 3 of 7). Its no-link line holds: 10%, 6% and 3%.
- Stage 2's false findings are each a habit against a stream with no planted link between them (coffee and the
  next day's kcal, the urge before Wine, Snack and training). Why each arises is inferred, not checked: every node
  carries over and several share the week, and stage 2 holds the week and the trend but not the other nodes. Holding
  yesterday's value of every grouped node (section 3) is what variant A adds against that.
- The every-correlation engine's recovery shows what the rendered streams carry at all: by 365 days nearly every
  link read as 0.25 or more, at a false share of 63%. A calibrated engine trades part of that recovery for a false
  share of 0.10; the gap between this row and the gates is the room the stage 3 engine has.

## 12. The replay on Jack's data

Waits on a Full debug bundle from Jack, made with the Mood switch on so it carries the streams (`engineInputsFormat`
2; a format 1 bundle has none).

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

## 13. What needs Jack

1. **A Full debug bundle with the Mood switch on.** The replay comparison (section 12) and so the replacement wait on
   it.
2. **How hard the synthetic bar is: which scale the recovery gates use.** `engine.md`'s targets (strong links 90%
   found at 180 days, medium 95% at 365) were measured on nodes seen as they are. Through what the app records, a
   link planted at 0.40 reads at about 0.23, and an engine that shows every plain correlation, with no false-discovery
   control at all, finds 78% of strong and 50% of medium links at 180 days (section 11). So on the planted scale no
   calibrated engine is likely to meet the targets (inferred from that ceiling, not proven); on the read scale the
   generator plants nothing strong enough to test the strong target. Options:
   - keep `engine.md`'s numbers on the planted scale: the bar stays as written and stage 3 likely never passes it,
     so the replacement waits indefinitely;
   - restate the targets as a share of what the every-correlation ceiling finds (for example a calibrated engine finds
     at least half of what that ceiling finds, at a false share of 0.10): a bar set by what the data carry;
   - plant stronger links so some read as 0.40 and gate on the read scale: keeps `engine.md`'s numbers, but on links
     larger than `engine.md` called strong.
   Recommendation: the second. It measures the engine against what is findable at all and keeps the false-share,
   direction and null gates exactly as written.
3. **The floors.** The floors that make a card worth acting on (half the person's own spread, Jack's rule for State of
   Mind) also apply to the model. Measured on stage 2: the links it missed were refused as within the noise (and, for
   the urge before Snack, too few days for one comparison), not as too small; the 0.40 mood link's mean effect also sat
   under the floor (0.42 floors), so either check would have refused it. Whether the floors cost the model links it
   could otherwise show is not measured yet (inferred likely for medium links). No call now; it comes back with
   numbers once the engine exists.
4. **What the coach, the weekly review and experiments read between stage 3 and stage 4.** Proposed: today's
   comparisons, still computed unshown, until stage 4 moves each to the model. Cost: for a few weeks the coach or the
   weekly review may name a finding the page now shows differently, or not at all. The other option pulls those
   three into stage 3 and delays the replacement.
5. **The replay's agreement targets** (section 12: same sign on every shared pair, 80% of replaced cards carried, 90%
   of intervals overlapping). Proposed here, not in `engine.md`; they set how close the model must stay to today's
   page before the switch.
6. **Recording unanswered prompts.** The model cannot hold non-response fixed without them (and round 34's call on
   the mood-at-entry card turns on the same records). It is new stored data: an optional record per prompt shown
   (time, odds, answered or not), sealed, shape-compatible. Recommendation: record them from the next build.
7. **Which cards go** (section 8): shown to Jack with the replay comparison, since it changes his page.

Not for Jack (decided here, reversible): the node list, lag windows and terms held fixed (from `engine.md`); the sign
target; mood read as pleasantness and energy only until the words are in the streams; running in the page's isolate
under a 3-second budget.
