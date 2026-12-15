# One model of what affects what: engine design

Written 2026-12-15 for the mood-tracker planning. Private and patent-sensitive: this file lives outside the public
Penchant repo on purpose. Nothing in it may be copied into the repo, a branch, a commit, a PR or an issue.
Companions in this folder: `existing-map.md` (what the app has), `prior-art.md` (survey), `power_sim.py` and
`power_calc.py` (the simulation and the calculation quoted in section 2).

What is known and what is inferred is marked throughout. Nothing here was measured on a phone. Nothing here is legal
advice; the claim language in section 10 is a draft for a patent attorney. Citations by author and year are from
memory and unchecked, except the two paper abstracts read for section 10.

## 0. Summary

- **Recommendation: variant A, "each node on its own clock"**, with the mood measurement layer and the
  uncertainty-driven asking and testing loop built on top of it. It runs in pure Dart in about a second (worked
  estimate) and extends the statistics the app already uses and has calibrated. It is the variant most likely to show
  anything at about 90 days (inferred: only A's skeleton was simulated; B and C were not). At 90 days "anything"
  means a few strong links, about 3 per person in the simulation, not a full map; the map fills in from about 6
  months.
- Variant B (discovery by independence tests) is weaker on short data and gives edges that flicker in and out.
  Variant C (hidden states) is the most ambitious and the least honest at this data size; two pieces of it are kept
  (mood as a hidden state measured through words; fixed carry-over states for sleep debt and training fatigue).
- **What is new** (inferred, for the attorney to test): not any single statistic. The candidate is the closed loop:
  a per-person word-to-feeling measurement model, feeding a two-way graph whose edges live on different clocks, whose
  uncertainty then decides when to prompt, which part of the wheel to show, and which experiment to offer, with the
  prompt probabilities recorded so the answers stay unbiased, and a coach that can only cite edges the device renders.
- **What ships in weeks:** mood entries as a new stream in the existing engine, in both directions, plus food, training
  and weight as day features. That slice is kept to methods already public in the repo by leaving out two things the
  later loop needs (section 12). The capture screen itself becomes public when it merges.
- **Secrecy is harder than "put it in a private package".** A private package hides the engine's maths. It cannot hide
  the coach packet and its server checks, the prompt scheduling, the stored fields or the screens, which live in the
  public repo and outline the mechanism. The last slice therefore waits on a filing decision (section 12).
- **The request's premise is partly wrong** (from the code survey): the app already tests some reverse directions
  (`beforeUse`, `hourBefore`, `measureShifts`). What is missing is every non-Health, non-habit stream, any joint
  structure, any lag search, and anything running without Health.

## 1. What every variant shares

### 1.1 Streams and their clocks

| Clock | Streams |
|---|---|
| Events (a timestamp, often an amount) | habit entries, urges (if Jack allows, section 13), random check-ins, mood entries, meals with nutrients, training sessions with effort and feedback, weigh-ins, food spend, calendar events, place stays |
| Nightly (one value per sleep) | sleep stages and timing, HRV, resting heart rate, respiratory rate, SpO2, wrist temperature |
| Daily | steps, active energy, workout and mindful minutes, reminders done and missed, daylight, weather if added, cycle phase |
| Slow | weight trend, VO2max, training load carried over weeks, intake scales |
| Fixed by the calendar | weekday, season, holidays, travel (a timezone or place shift) |

### 1.2 The wake-day and its phases

A day runs from waking to waking, not midnight to midnight (the app already counts a use before 05:00 to the evening
before). Each wake-day has an order: last night, morning, afternoon, evening, tonight. Without Health sleep data the
phases fall back to clock times, which is also what lets the engine run with no Health at all and on the Mac.

This order settles direction for most "same day" links without any statistics: last night's sleep comes before
today's mood, a 14:00 mood entry comes before a 20:00 drink, and the drink comes before tonight's sleep. Only two
things in the same phase with no timestamps between them stay unordered.

### 1.3 A capture-agnostic mood observation

The capture option is not chosen, so the engine takes one shape from any of them:

```
MoodObs {
  at,                       // when it was felt
  source,                   // prompted | self | attached(event) | health
  promptedAt?, askProb?,    // for prompted: when it was asked and the probability that it was asked then
  valence?, energy?,        // each -1..1, when the option has them
  words: [(wordId, weight 0..1)],   // any number, any ring of the wheel
  intensity?                // 0..1
}
```

- **Prompted and self-started entries are kept apart.** People open a mood log at bad moments, so self-started
  entries sit lower than a fair sample. Baselines and "usual mood" come from prompted entries; self-started ones get a
  per-person offset that the model estimates; entries attached to an event (asked when logging a habit) are used only
  against matched random prompts, as `check_in_urges` already does for urges.
- **Unanswered prompts are recorded too** (time asked, probability, no answer). As far as the map shows, today's
  check-ins keep only answered ones; without the misses, non-response cannot be modelled. The stored probability and
  the misses are held out of the first slice for secrecy (section 12).
- **No double counting with Health.** If Penchant writes State of Mind, the Health read filters out Penchant's own
  samples (`HKSource`, as `deleteOwn` already does). Entries made in Apple's own UI arrive as `source: health` with
  their labels mapped to word ids.

### 1.4 Mood as a measured state (the measurement layer)

In plain words: a mood entry is a noisy reading of a few underlying dimensions. A full entry reads them well, a
single tap reads them roughly, and the model knows the difference.

Precisely:
- Hidden state `z` with 3 dimensions to start: pleasantness, energy, and control (what separates anger from fear).
  This three-way space is decades-old psychology (PAD/VAD) and is prior art.
- Each wheel word `w` has a loading `λ_w` (where it sits in that space) and a width `Ψ_w` (how vague it is: "bad" is
  wide, "resentful" is narrow). The starting values come from published word norms (Warriner, Kuperman and Brysbaert
  2013, about 14,000 English words rated for valence, arousal and dominance: from memory, licence to check).
- **Per-person learning.** Every entry that has both a word and slider values is one reading of where that word sits
  for this person. The update is a conjugate normal one (precision-weighted mean of the norm and the person's own
  readings), so a word used twice barely moves and a word used thirty times is theirs. Closed form, a few numbers per
  word.
- **Scoring an entry.** `z` for an entry is the product of the Gaussian readings it contains (sliders, each word,
  intensity). That gives a mean and a covariance `R`. A sparse entry has a wide `R`.
- **Use in the graph.** When mood is an outcome, each entry is weighted by `1/R`. When mood is a cause, the known `R`
  corrects the flattening that noisy causes suffer (regression calibration, a standard method).
- The wheel in Jack's image has no low-energy or neutral words. The engine needs them (tired, calm, bored, numb,
  restless, flat): without them the energy dimension is measured only by the sliders, and a habits app cares most
  about exactly those states. Recommendation to the capture design: add them. The app's own trigger tree already has
  bored, numb, restless and content.
- **Granularity** (how finely the person tells feelings apart) falls out as a by-product: the spread of the person's
  own word loadings and the variety of words used inside one region, per 28 days. It can be a slow node later.

### 1.5 Conventions kept from today's engine

One set of rules, already public in the repo: findings are worded "goes with", never "causes"; every finding needs an
effect above a floor (literature floors raised to half the person's own noise); a finding must clear both an analytic
interval and a 7-day block bootstrap; refusals are shown with a reason; null simulations gate every new comparison.

### 1.6 Sealing and where it runs

- All computation is on the device, in an isolate, as today.
- The model's state holds Health-derived values and findings, so it is a sealed device file. Parts that cannot be
  regenerated (the log of prompts with their probabilities, experiment plans and seeds, the per-person word loadings)
  go in the kept sealed store in Application Support, as the `experiment` file does, not in Caches.
- Nothing leaves the phone except what the coach's switches allow (section 8).
- The Mac has no Health. The engine can run there on journal streams only. Showing the phone's full findings on the
  Mac would mean syncing a sealed findings document, which changes the rule that Health-derived values stay on the
  device. That is Jack's call (section 13).

## 2. How much the data can support (read before choosing)

Detection is limited by days of data, not by cleverness. For a link to be found with 80% power under a 10% false
discovery rate, with about 20 real links among `m` tested, its partial correlation `r` must reach roughly
`z / sqrt(n - k - 3)`, where `z` is the required z-score, `n` the days and `k` the other things held fixed.
Calculated (normal approximation):

| What is tested | Tests `m` | 90 days | 180 days | 365 days |
|---|---|---|---|---|
| Every fine measure against every other, 4 lags (60 nodes) | 14,160 | r ≥ 0.68 | 0.40 | 0.26 |
| 40 nodes, 4 lags, flat | 6,240 | 0.59 | 0.37 | 0.24 |
| About 14 to 20 grouped nodes, both directions, one test per pair, 18 held fixed | about 350 to 550 | 0.43 to 0.45 | 0.29 to 0.30 | 0.19 to 0.20 |
| Today's page (about 225 tests, my estimate) | 225 | 0.40 | 0.27 | 0.18 |

That table assumes one coefficient per pair. Variant A tests a pair across several lag windows at once and holds
more fixed, which costs power. For 21 grouped nodes (about 400 pairs) with the true effect in one window
(`power_calc.py`, Monte Carlo, large-sample form of the group test):

| How a pair is fitted | 90 days | 180 days | 365 days |
|---|---|---|---|
| 6 lag windows, yesterday's value of every node plus 9 other terms held fixed (30) | r ≥ 0.53 | 0.36 | 0.25 |
| 3 lag windows, the same 30 held fixed | 0.49 | 0.33 | 0.22 |
| 2 lag windows, 14 held fixed (the adjustment today's engine uses) | 0.42 | 0.30 | 0.21 |
| 1 lag window, 14 held fixed | 0.39 | 0.27 | 0.19 |

So the full design cannot be fitted at 90 days; section 3.2 stages it by how much data exists.

A simulation agrees (`power_sim.py`, 300 simulated people per row, 12 planted next-day links among the first 14
nodes, weekend shifts, one hidden driver, 15% missing days on four nodes, every node's yesterday held fixed, plain
least squares plus Benjamini-Hochberg at 0.1). It is a check of the skeleton only: one lag, no kernels, no mood layer,
Gaussian noise. B and C were not simulated.

| Nodes | Days | Found, weak link (0.15) | Medium (0.25) | Strong (0.40) | False share of what is shown | Sign right when found |
|---|---|---|---|---|---|---|
| 14 | 90 | 6% | 22% | 65% | 0.12 | 100% |
| 14 | 180 | 25% | 69% | 98% | 0.12 | 100% |
| 14 | 365 | 63% | 98% | 100% | 0.11 | 100% |
| 21 | 90 | 2% | 11% | 44% | 0.12 | 100% |
| 21 | 180 | 14% | 52% | 95% | 0.11 | 100% |
| 21 | 365 | 52% | 96% | 100% | 0.11 | 100% |
| 40 | 90 | 0% | 2% | 11% | 0.15 | 100% |
| 40 | 180 | 6% | 27% | 85% | 0.12 | 100% |
| 40 | 365 | 33% | 86% | 100% | 0.13 | 100% |

With 21 nodes the simulation shows about 3 links per person at 90 days, 7 at 180 and 11 at 365, of 12 real ones.

What this forces on any design:
1. **Start coarse and start small.** At 90 days only grouped nodes can be tested, with few lag windows and a short
   list of things held fixed, and even then only strong links appear. Fine measures (deep sleep, protein, one wheel
   word) open only underneath a grouped link that already holds.
2. **Do not put the new tests in today's family.** Adding hundreds of tests to the page's single
   Benjamini-Hochberg family would raise the bar for today's findings and some would vanish. The new engine gets its
   own families (section 3.2, "Families and today's cards").
3. **The false share ran slightly over the 0.10 target** even in this clean simulation (0.11 to 0.15). My inference
   is that imputed gaps and the hidden driver cause it; the simulation did not isolate either. Real data will be
   worse. Calibration on null data has to set the thresholds, as it does today.
4. **Hidden drivers make false links, more with more data** (with 14 nodes: 0.02 false links per person at 90 days,
   0.16 at 365). Only randomisation removes them. That is the practical reason for the experiment loop.
5. Mood entries add rows: 3 a day for 90 days is 270 readings, though readings within a day are related, so the
   effective count is lower (my estimate: about half).

## 3. Variant A: each node on its own clock (recommended)

### 3.1 In plain words

Every stream keeps its own timing. For each thing we want to explain (tonight's sleep, a mood entry at 14:05, whether
a habit happened this evening), the engine asks what came before it: in the last couple of hours, earlier that day,
last night, yesterday, over the last three days and over the last week. It does this for every pair of things in
both directions, holding the usual suspects fixed (weekday, season, daylight, cycle, yesterday's value of the thing
itself). Every link keeps a size, a lag and an honest range. Weak or unstable links are shrunk toward nothing.
The result is one map: arrows between the parts of a person's life, each with how sure the model is.

### 3.2 Precisely

**Nodes.** Two levels.
- Grouped (tested first: 16 below plus one per habit, so up to about 21): sleep amount; sleep timing; sleep quality; recovery (HRV, resting heart
  rate, respiratory rate together); movement; training (done, load); eating energy; eating timing; caffeine;
  alcohol; each unarchived habit (up to 5: use, amount, time of last use); mood pleasantness; mood energy; load
  (calendar busy time, reminders missed); place (home, away); spend; weight trend.
- Fine (60 to 80, opened under a grouped link): each sleep stage, each nutrient group, each mood dimension and common
  words, session effort and enjoyment, each named place.
- Cause-only (never an effect): weekday, season and trend, daylight, weather, cycle phase, holidays, travel, an
  illness flag from wrist temperature.

**The equation for a target node `j`, on `j`'s own clock:**

```
y_j(t) = a_j + Σ_i Σ_κ β_ijκ · x_iκ(t) + φ_j · y_j(previous) + γ_j · c(t) + noise
```

- `t` runs over the times `j` is actually observed: each night for sleep, each entry for mood, each evening phase
  for "did the habit happen".
- `x_iκ(t)` is source `i` rendered onto that moment through kernel `κ`: the sum (or mean) of `i` over a window that
  ends strictly before `t`. The dictionary: last 2 hours, last 8 hours, earlier phases of the same wake-day, last
  night or the previous wake-day, the previous 3 days, a 7-day carry-over. Event sources are sums of amounts; state
  sources are means.
- `c(t)` are the cause-only terms and regime terms (below).
- Outcomes are standardised to the person's own scale and winsorised; yes/no outcomes use a logistic fit (a few
  Newton steps); amounts use log(1 + amount).
- Two carry-over states are fixed kernels, not learned: sleep debt (shortfall against the person's own median over 7
  days) and training fatigue (a two-time-constant impulse response to session load, the long-standing fitness-fatigue
  model). They are the two places where a hidden state is well established.

**Lags** are not searched one by one. Each pair gets one test across its lag windows (a group test), and the lag
shown is where the posterior weight sits. When the weight is split, the card says the timing is unclear.

**Staged by how much data exists** (forced by section 2):
- Under 180 days: 2 lag windows per pair (the nearest window on the target's clock, and the previous wake-day), and
  a short adjustment list of about 14 terms: the cause-only terms, the target's own previous value, the source's
  previous value, and the day-before use of each habit. This is the adjustment today's engine uses. Fewer things held
  fixed means more risk that a link is really a shared cause, so links found at this stage are labelled as adjusted
  for the basics only.
- From 180 days: yesterday's value of every grouped node is held fixed as well (shrunk, not free), with 3 to 4
  windows. Links from the first stage are re-judged; those that do not survive are withdrawn with a reason.
- From 365 days: the full dictionary and the fine nodes.

**Irregular and missing data.** Nothing is forced onto a grid. A target with no observation that day contributes no
row. A missing source value is left out of the window's mean; if the whole window is empty, the row for that pair is
dropped for that equation rather than imputed (the simulation's imputation is one of the things that pushed its false
share up). Health gaps therefore cost power on Health links only.

**Direction.** In order of strength:
1. Randomisation (an experiment arm). The only route to the "tested" grade.
2. The wake-day's phase order and event timestamps: a window ends before the target's moment, so the effect cannot
   precede its cause.
3. Precedence with the target's own past held fixed (both `X before Y` and `Y before X` are fitted for every pair,
   each holding the other's past). When both hold, the map shows a loop.
4. Cause-only nodes can only point outward.
Precedence is not causation, and same-phase links with no timestamps between them are shown undirected.

**Confounders.** Weekday and weekend, trend and month levels, daylight, cycle phase, holidays and travel, the illness
flag, the target's own previous value, and (from 180 days) yesterday's value of every grouped node. Regime terms:
each coach plan change and each experiment period is a recorded step, because a coach's change is an intervention
that was not random and must not be read as natural variation. Hidden drivers remain; the product says so and offers a test.

**Uncertainty and multiplicity.**
- Each coefficient has a normal prior whose width is shared within a group (source domain by target domain) and
  estimated from the data (empirical Bayes). Standard errors are widened for serial correlation as today.
- Pair-level z-scores go through adaptive shrinkage (a mixture-of-normals prior fitted by EM; Stephens 2017, prior
  art) to give each link a local false sign rate: the chance the model has the direction of effect wrong.
- A link is shown only if all hold: false sign rate at most 0.05 (set by calibration, not by this number); effect
  above the floor; the 7-day block bootstrap interval excludes zero; the sign survives leaving out each week in turn.
- Fine links are tested only under a shown grouped link (tree-ordered testing; Yekutieli 2008, prior art).

**Families and today's cards.** Three separate families: today's page, unchanged; grouped
links; fine links under shown parents. Where a new link is the same question as a card on today's page (a habit
against a sleep measure), today's card stays the authority and the map draws that link from it. The new engine runs
in shadow against today's comparisons first; replacing any of them is a later call for Jack.

**Change over time.** Estimates use the latest 365 days with older days down-weighted. Each shown link also keeps a
90-day estimate; when the two disagree beyond their ranges, the card says the link has weakened or grown since a
date. People change, and a model that averages over two years would hide that.

**Updating.** Not incremental in the algebra, because it does not need to be:
- A feature table holds one row per target observation with its rendered sources. Each source record maps to the
  days it touches (its own, plus up to 7 after for the longest kernel).
- When a sync brings changes (a caught-up entry, Health backfill, an edited meal), those days are marked dirty, only
  their rows are rebuilt, and all equations are re-solved from the table. Re-solving is cheap (3.3).
- Word loadings and the prompt log are updated in place and are kept, not cached.

### 3.3 Compute and memory on an iPhone (worked estimates, not measured)

- Feature table: 730 days by about 4 rows a day by about 150 columns of 8 bytes is about 3.5 MB.
- Solving: about 75 targets, at most 40 regressors each, 730 to 2,200 rows. Building each cross-product is under a
  million multiply-adds and each solve about 20,000, so everything is about 50 million operations. In a Dart isolate
  that is well under a second.
- Bootstrap only for links about to be shown: about 30 links by 2,000 replicates by a one-dimensional fit after
  partialling is about 45 million operations.
- Shrinkage, the word model and the scoring of prompts and experiments are negligible.
- Total: about 1 to 2 seconds per recompute, to be measured with the existing stage timers. No linear-algebra
  package is needed; the app's own `invert`, `partialOut` and `blockBootstrapInterval` cover it, with a Cholesky
  solve added.

### 3.4 Weaknesses

- Linear, additive effects. Thresholds ("more than 3 drinks") need the cut-point search the app already has, applied
  only to shown links.
- Hidden drivers produce false links (section 2). A link never becomes "tested" without an experiment.
- Equation-by-equation fitting does not model simultaneous same-phase feedback.

## 4. Variant B: discovery by independence tests, experiments settle direction

### 4.1 In plain words

First find which things are linked at all once everything else is accounted for, then work out the arrows from
timing where possible, and where timing cannot say, ask the person to run a small experiment.

### 4.2 Precisely

- **Variables and grain:** the grouped nodes on a wake-day grid; mood entries averaged per phase with a missing mask.
- **Method:** the PCMCI+ family (Runge 2019, 2020; prior art). Stage one prunes each node's candidate parents over
  lags 0 to 3 days by conditional-independence tests (partial correlation) with growing conditioning sets. Stage two
  re-tests each surviving link conditioning on both ends' parents, which controls false positives under
  autocorrelation. P-values go through Benjamini-Hochberg.
- **Direction:** lagged links by time; same-day links by phase order given as background knowledge; the rest stay
  undirected. Cause-only nodes are fixed as such.
- **Irregular and missing:** masked samples are skipped per test; streams must be aggregated to the grid first, which
  throws away the timing inside a day.
- **Confounders:** included as cause-only nodes.
- **Sizes:** discovery gives links, not sizes. A second fit on the discovered parents gives sizes, but ranges from
  the same data that chose the links are too narrow unless the data is split, which halves an already short series.
- **Updating:** none; the whole search reruns.
- **Experiments:** each undirected or borderline link is a candidate; the same chooser as section 6.

### 4.3 Compute (worked estimate)

Grouped level: about 600 final tests plus a few thousand pruning tests, well under a second. Fine level (70 nodes, 3
lags): about 15,000 final tests of a 15-regressor fit on 730 rows, about 2.4 billion operations, 5 to 10 seconds.

### 4.4 Weaknesses

- **Lowest power at 90 days.** Each link must survive many tests, and the method is built for long series.
- **Edges flicker.** A link is in or out; a small change in data flips it. A map that redraws itself each week
  teaches the person to distrust it.
- It still assumes no hidden drivers unless the latent variant is used, which is weaker again.
- Nothing in it handles mood as a noisy multi-word reading or streams on their own clocks.

## 5. Variant C: hidden states

### 5.1 In plain words

Assume a handful of things nobody logs directly (how good the person feels, how energised, how much sleep they owe,
how strained their body is, how tired from training, how strong the pull of a habit) drift through the day. Events
push them; readings are glimpses of them; and their level makes events more or less likely. Learn the pushes, the
drifts and the glimpses for this person.

### 5.2 Precisely

- **State:** `s(t)`, about 6 dimensions, continuous in time:
  `ds = A·s·dt + Σ_events B_i·u_i·δ(t - t_i) + G·c(t)·dt + noise`. Between timestamps the step is exact
  (`s(t+Δ) = exp(AΔ)·s(t) + noise`), so irregular timing is native and a gap is simply a longer step.
- **Readings:** nightly physiology at waking, `y = H·s + noise`; a mood entry through the measurement layer of 1.4;
  missing readings are no update.
- **Events both ways:** an event pushes the state (`B_i`), and the state sets the event's rate,
  `rate_i(t) = exp(a_i + h_i·s(t) + time-of-day terms)`. Both directions are in the model by construction.
- **Inference:** Kalman filter and smoother for the Gaussian parts; a point-process filter for event rates (Smith and
  Brown 2003, prior art). Learning by EM with sparsity priors on the off-diagonal of `A` and on `B`, `H`, `h`.
- **Identifiability:** hidden dimensions can rotate into each other. Each is pinned to a marker (the pleasantness
  slider, HRV, session load), which makes the structure partly hand-written.
- **Uncertainty:** a Laplace approximation at the optimum; multiplicity through the sparsity prior.
- **Updating:** the filter resumes from the first dirty day (the filtered state is stored per day); parameters are
  re-learned weekly from a warm start.

### 5.3 Compute (worked estimate)

About 30 timestamps a day for 730 days is 22,000 filter steps; 50 to 100 EM passes with several restarts is 5 to 20
seconds, with no guarantee of reaching the same answer twice.

### 5.4 Weaknesses

- With 90 to 180 days the parameters are not pinned down; different restarts give different stories.
- A finding reads as "your strain state rises after X", which is one step removed from anything the person logged.
- Validation is hard: a wrong hidden structure still fits.
- It is the strongest long-run direction for specific sub-systems, and the worst first build.

### 5.5 Sections 6 to 10 under B and C

Sections 6 to 10 are written for A. The measurement layer (1.4), the asking and testing loop (6), the coach contract
(8) and the test plan (9) apply to all three; the differences:
- **What the person sees.** B shows the same cards and map, but links appear and vanish between weeks and sizes come
  from a second fit. C shows the hidden states as lines over time ("sleep owed", "strain") as well as the map, and its
  findings are worded through those states.
- **The loop.** Under B the information from a prompt or experiment has no closed form and would be scored by
  re-running the search on simulated answers, which is slow. Under C it comes from the filter's covariance, which is
  natural, but only as trustworthy as the fitted parameters.
- **The coach.** The packet and the `cite` rule are the same. C could also send the current hidden states, which is
  more for the coach to over-read.
- **Testing.** The same synthetic people. B adds a check of edge flicker; C adds a check that different restarts
  reach the same answer.
- **Novelty.** B alone is published method plus known self-experiments. C alone is published state-space and
  point-process filtering. Under either, the candidate would still be the loop and the measurement layer.

## 6. The loop that asks and tests (on top of A)

This is the part with the best case for novelty, and the part that makes the model better per unit of the person's
effort.

**Choosing when to ask.**
- For a candidate prompt time `t`, the engine knows (or forecasts from the calendar, the plan and the person's usual
  times) the row of rendered sources `x(t)`. The expected information a mood reading at `t` gives about the mood
  equations' coefficients is `½·log(1 + x(t)ᵀ·Σ·x(t) / σ²)`, where `Σ` is the coefficients' current covariance and
  `σ²` the reading noise. In words: ask when the model is least sure what the answer will be because of what it has
  not learned, not because moods are noisy.
- Prompts stay random. Within each third of the waking window (today's check-in scheme), the time is drawn with
  probability proportional to `exp(η·information)`, clipped to a floor and a ceiling so every moment keeps a real
  chance. The probability used is stored on the prompt, and answers are weighted by its inverse, so tilting the
  timing does not bias the estimates. (Recording randomisation probabilities this way is the micro-randomised-trial
  method and is prior art; tilting them by information on a personal graph is the candidate.)
- After a logged event (a habit, a meal, a session), a follow-up prompt 30 to 120 minutes later is scheduled with a
  recorded probability, to read mood after as well as before. This works only for a log made in the app, which is in
  the foreground and can schedule the notification. A log from the Watch, a widget or Siri reaches the app later
  through the queue; its follow-up is scheduled then if the window is still open, and skipped if not.
- A burden budget caps prompts per day and per week, and backs off when prompts go unanswered.

**Choosing what to show on the wheel.** A prompt can open on the sliders, a core family, or straight on a fine ring.
The engine picks the part whose answer most reduces uncertainty in the measurement layer: for example it asks for
the sliders with a word the person uses often but whose position is still wide, and skips them for words it has
pinned down. Options that have no sliders need occasional calibration entries of this kind, or word positions stay
at the population norm.

**Choosing which experiment to offer.**
- Only actionable causes qualify: a habit cut-off time (exists today), caffeine cut-off, last meal at least 3 hours
  before bed, a morning walk, training time of day, a bedtime window. Mood cannot be assigned, so links out of mood
  can never be "tested"; the app says so.
- For a link with posterior variance `τ²` and residual variance `σ²`, `n` days split evenly at random give about
  `½·log(1 + n·0.25·τ²/σ²)` of information, free of hidden drivers. The chooser ranks candidates by the chance the
  experiment ends in a verdict (effect above the floor, or shown equivalent to nothing within the floor) per day of
  burden, weighted by whether the person follows the outcome.
- Design and analysis reuse today's experiment: days from a stored seed, balanced across weekdays, intention to
  treat, an end date fixed up front, one experiment at a time.
- The result enters the model as interventional evidence. The link's grade becomes "tested"; if the test and the
  observed link disagree, the test wins and the observed estimate is discounted.

## 7. What the person sees

- **Findings with direction, size, lag and confidence.** "On days after under 6 hours' sleep, your afternoon mood is
  noticeably lower. Seen on 31 of 112 days. Timing: the same day." Each carries a grade: **tested** (your own
  experiment), **consistent** (seen, stable, passes every check), **early** (leaning, not yet shown as a finding).
- **What usually happens after X.** Pick any node; see the links leaving it, soonest first: tonight, tomorrow, over
  three days.
- **What tends to come before a heavy day.** Pick an outcome (a heavy day, a skipped session, a low afternoon); see
  what preceded it more often than chance, including mood and sleep, with the same grades.
- **Loops.** Where both directions hold: "Short sleep goes with more coffee the next day, and coffee after 15:00
  goes with shorter sleep."
- **A live map of your own drivers.** Grouped nodes as a small graph; line weight is size, line style is grade; tap
  a link to open the fine measures under it; a link that has weakened or grown says since when.
- **Your words.** Where the person's use of a word differs from most people's: "Your 'tired' sits closer to sad than
  most people's."
- **Suggested experiments** with what to do, an end date, and afterwards a verdict in one line: confirmed, not
  confirmed, or too close to call (with the option to run 4 more weeks, as today).
- **Refusals with reasons,** as today: too few days, too small to matter, timing unclear.
- At 90 days the honest expectation is a handful of strong links and many "early" ones. The page should say what it
  is still learning and what one more month of prompts will buy.

## 8. How the coach uses it

From the contract (read in the repo): the coach's reads (`open_guide`, `read_evidence`, `look_up`) are served on the
server inside the turn from what the app sent; nothing calls back to the phone mid-turn. So "tools the coach can
call" means a precomputed evidence packet plus read tools over it, not live queries of the model.

- **A new switch, off by default,** with its own versioned words: share mood and what drives it. It needs the next
  capability flag, `validInput` changes, a fixture update, and the function deployed before the app.
- **The packet** (a few KB): 14 days of daily mood (pleasantness, energy, top words); up to about 40 graded links as
  `{id, from, to, lag, size, range, grade, days}`; for the person's main outcomes, what comes before them; the
  ranked experiment candidates; any running experiment and past verdicts.
- **A link is sent only when the coach may already see both of its ends.** Mood ends need the new switch; Health
  ends the Health switch at the matching words level; habit ends the habits switch; calendar-derived ends the
  calendar switch. Urges, random check-ins and day-note tags are never sent under the current contract, and places,
  reminders and photos have no switch at all, so links touching any of those stay on the phone unless Jack changes
  those rules. Meals, training and weight are already sent. What was held fixed for a link is not sent.
- **Read tools** served from the packet: drivers of a node, what follows a node, what precedes an outcome,
  experiments available.
- **Actions** (checked on server and device like every other action):
  - `cite {link id}`: the device renders that link's own card under the coach's message. The numbers the person
    reads come from the phone, not from the model's prose. The server refuses an id not in the packet.
  - `propose_experiment {link id, weeks}`: allowed only for a listed candidate; the person must accept; the coach
    cannot start one.
  - A plan change may carry `basis: link id`. The device records it as a non-random intervention (a regime term), so
    the model neither double-counts it as evidence nor mistakes its effect for natural variation.
- **Wording by grade,** in the brief: "in your test" for tested, "tends to go with" for consistent, nothing asserted
  for early. Free text cannot be checked mechanically; the existing trial harness can score replies for effect
  claims with no citation.
- The coach's own check-ins can ask for a mood entry; those count as prompted with probability 1 and are flagged.

## 9. Testing and validation

Targets below are acceptance targets, not results, except where section 2 is cited.

1. **Synthetic people with known structure:** planted links of three sizes, kernels at each lag, two-way loops,
   weekday and season effects, a hidden driver, Health gaps, caught-up entries, self-started entries biased low,
   unanswered prompts.
   - Recovery of strong links (0.40) with about 21 grouped nodes: at least 40% at 90 days and 90% at 180 (the
     skeleton reached 44% and 95%).
   - Medium links (0.25): at least 50% at 180 days, 95% at 365 (skeleton: 52% and 96%).
   - False share of shown links at most 0.10 after calibration (skeleton before calibration: 0.11 to 0.15).
   - Direction right for at least 95% of shown directed links; lag kernel right or adjacent for at least 80%.
   - 95% ranges cover the truth 93% to 97% of the time.
   - Week-to-week flicker: under 5% of shown links change state without new evidence.
2. **Null data:** real-shaped streams shuffled in 7-day blocks; shown links per person-year at or under the target.
3. **Negative controls:** tomorrow's weather against today's mood, and other future-to-past pairs, at the null rate.
4. **Measurement layer:** simulated people whose words sit away from the norms; loadings recovered within their
   stated ranges; a sparse entry's range covers the truth.
5. **The loop:** links settled per prompt and per experiment day, against uniform random prompting and against
   picking experiments at random. Target: the same certainty with at least a quarter fewer prompts. This number is
   also the technical-effect evidence a patent application would want.
6. **Semi-synthetic on Jack's own export,** run privately as the engine comparison already is: plant an effect in
   real data and recover it.
7. **Shadow against today's engine** on overlapping questions: same sign and overlapping ranges, differences
   explained.
8. **Measured time and memory** on an iPhone with the existing stage timers.

## 10. What is new against the prior art, and draft claim language

**Read for this section:** the arXiv abstract pages only for two of the nearest papers. PerCaM-Health (2605.07267)
adapts a population causal graph to each patient in rolling windows and answers what-if questions; its abstract
mentions no uncertainty per edge and no choosing of experiments or questions; its second version is marked withdrawn
by the authors, though the first remains public. The AAAI 2026 workshop paper (2601.03482) is a position paper: a
foundation model ranks interventions with uncertainty and those trigger single-person trials. The Scientific Reports
paper could not be fetched (sign-in redirect), so everything below is **untested against it**. None was read in full.

**Not new (do not claim alone):** the three-dimension feeling space; word norms; kernel or distributed-lag
renderings of fast streams onto slow ones (standard in econometrics and epidemiology, which weakens the survey's
"different clocks" gap on its own); shrinkage and false sign rates; tree-ordered testing; recorded randomisation
probabilities; Bayesian experimental design; self-experiments; an LLM coach over personal data; everything already
in the public repo.

**The candidate (inferred):** the combination, as one concrete mechanism on a personal device:
1. a per-person measurement model that turns wheel entries of any completeness into a state estimate with its own
   uncertainty;
2. a two-way graph where each target is modelled at its own observation times and each link is a set of
   time-ordered renderings of the source;
3. the graph's and the measurement model's uncertainty deciding when to prompt, which part of the wheel to present,
   and which randomised experiment to offer, under a burden budget, with the prompt probabilities recorded and used
   in the update;
4. grades that separate randomised from observed support, and a language model restricted to citing links that the
   device itself renders.

**Draft independent claim. For a patent attorney; not legal advice; not reviewed by anyone qualified.**

> 1. A method performed by one or more processors of a personal electronic device, comprising:
> (a) storing a plurality of time-stamped data streams relating to one user, the streams having different sampling
> schedules and including at least an event stream of logged behaviours, a physiological stream obtained from a
> sensor, and a stream of affect entries, each affect entry comprising a selection of one or more descriptors from a
> hierarchically arranged set of affect descriptors;
> (b) maintaining a user-specific measurement model associating each descriptor with a position and a dispersion in
> a latent affect space, the positions being initialised from population values and updated from the user's own
> affect entries, and computing for each affect entry a latent affect estimate and a measurement uncertainty that
> depends on which descriptors and scales the entry contains;
> (c) maintaining a directed temporal graph over nodes derived from the streams, in which each target node is
> modelled at the times that node is observed, and each candidate edge from a source node to a target node comprises
> a plurality of temporal renderings of the source stream onto the target's observation times, each rendering
> restricted to source values preceding the respective observation time, the graph storing for each edge, in each
> direction between a pair of nodes, a probability distribution over an effect size, the latent affect estimates
> entering the graph weighted by their measurement uncertainties;
> (d) computing, for each of a plurality of candidate prompt times, an expected reduction in uncertainty of the
> stored distributions from obtaining an affect entry at that time, selecting a prompt time at random according to
> selection probabilities that are a bounded function of the expected reductions, storing the selection probability
> used, and presenting at the selected time a prompt whose initially presented portion of the hierarchically arranged
> set is chosen according to an expected reduction in uncertainty of the measurement model;
> (e) selecting, from edges whose source node is a behaviour the user can vary, an edge according to an expected
> reduction in uncertainty per unit of user burden within a burden limit, and presenting a proposal of a randomised
> schedule of that behaviour over a fixed period, the schedule being derived from a stored seed;
> (f) updating the stored distributions using affect entries weighted according to their stored selection
> probabilities, and using outcomes observed under the randomised schedule as interventional evidence; and
> (g) displaying, for an edge, a direction, an effect size, a lag and an indication distinguishing edges supported
> by a randomised schedule from edges supported by observation alone.

Dependent claim ideas, for the attorney to shape:
- the graph is first estimated over grouped nodes, and finer nodes are tested only under a supported grouped edge;
- a follow-up prompt is scheduled with a stored probability within a set interval after a logged event;
- unanswered prompts are stored with their probabilities and used in the update;
- entries are distinguished as prompted or self-started and a per-user offset between them is estimated;
- a change made by an automated coach is stored as a non-random intervention and modelled as a regime term;
- a set of edges with identifiers is provided to a language model, and for an identifier returned by the language
  model the device renders its own stored statement of that edge, refusing identifiers not provided;
- a per-user measure of how finely the user distinguishes descriptors is derived from the measurement model and
  included as a node;
- the stored state is encrypted with a key held only on the user's devices and the method runs without sending the
  streams off the device.

Points for the attorney:
- The US abstract-idea test: the strongest framing is the technical effect in (d) and (e), fewer prompts and
  shorter experiments for the same certainty, measured in test 5 of section 9, and the concrete device behaviour
  (scheduled notifications, the adaptive first screen of the wheel).
- Claim 1 is long; elements (d) alone with (b) and (c), or (e) alone, may be the better independent claims.
- Apple's valence-logging family (WO2024253918A1, US20240402889A1) should be read against any wheel screen.
- The public repo already discloses seeded randomised self-experiments, floors, false-discovery control, random
  check-in prompts and reading State of Mind, so element (e) is novel only in how the experiment is chosen, and
  element (d) only in how the time and the opening screen are chosen and the probability stored.
- A fuller search is needed for uncertainty-driven prompting in experience sampling research; my search was thin.

## 11. Honest risks

- **Spurious findings.** Hundreds of tests on one person's short record. Mitigation: coarse-first testing, shrinkage,
  floors, bootstrap, week-out stability, null calibration, grades. Residual risk: real, and highest in months 1 to 3.
- **Hidden drivers.** A stressful week moves sleep, mood, drinking and eating together and the model draws arrows
  among them. Only experiments fix this, and many links cannot be experimented on.
- **Sparse data.** Few mood entries, Health gaps and rare events leave most links "early" for months. A page that
  mostly says "still learning" may disappoint; it is still the honest page.
- **Acting on noise.** Someone cuts out a food or blames a relationship because of a card. Mitigation: wording,
  floors that refuse small effects, and steering action toward a time-limited experiment with a verdict.
- **Self-fulfilling tracking.** Being asked about mood changes mood, and a known finding changes behaviour, so links
  drift once shown. The 90-day comparison shows drift but cannot say why.
- **Prompt bias.** People answer prompts less when low or busy. Recording misses helps; it does not cure it.
- **The measurement layer** assumes feelings sit in three dimensions and that words mean something stable. Mixed
  feelings fit poorly.
- **A linear, additive model** misses interactions (alcohol matters only after short sleep). Add interactions only
  under shown links, and only later.
- **Complexity.** Three linked parts are harder to calibrate than eighteen separate comparisons, and a subtle bug
  yields confident wrong findings. The shadow run against today's engine is the main guard.
- **Coach overclaiming.** A citation rule limits numbers, not tone.
- **Patent.** The nearest research is very recent, the field is crowded, and US software claims are hard. A filing
  may fail or be narrow. The feature is worth building regardless.

## 12. What to build first

### 12.1 Secrecy comes first

The repo is public, so anything merged there is a disclosure, and a shipped build may count as public use (for the
attorney). A private package is not enough on its own. What each part can and cannot hide:

| Part | Can live in a private package | Must be in the public repo, and what it reveals |
|---|---|---|
| Feature table, lag windows, fitting, shrinkage, grading, synthetic tests, calibration | Yes | Nothing, beyond that a private package exists |
| Map, cards, "after X" and "before Y" views | No | That links run both ways with a lag, a size and a grade. The what, not the how |
| Report types and the view format version | No | The shape of a link |
| Mood entry fields (`askProb`, unanswered prompts, source) | Codec could, schema use cannot | That prompt probabilities and misses are recorded |
| Prompt scheduling in `lib/reminder/` | The scoring, yes; the call site, no | That prompt times are tilted by something the engine computes |
| Wheel opening on a chosen part | The choice, yes; the screen, no | That the first screen adapts |
| Coach packet, read tools, `cite`, `propose_experiment`, `validInput`, fixture in `functions/` | No | The whole coach-side mechanism |
| `docs/architecture/` (project rule: feature detail goes there) | n/a | Everything, unless Jack exempts this feature from the rule |

Ways to handle it:
- **Private package for the maths, and see an attorney during slice 1** (recommended). Slice 2's public side shows
  only a two-way graded map, which is close to what research already publishes; the attorney says whether even that
  should wait. Slice 3's public side outlines the loop and the coach mechanism, so it merges only after a filing
  (for example a US provisional) or a decision not to file. CI for the private package needs a read-only deploy key.
- Make the whole repository private for slices 2 and 3. Hides everything; ends free CI minutes on the Mac runners;
  still leaves shipping as possible public use.
- Decide now not to patent, and build in public. Fastest.

### 12.2 Slices

**Slice 1, weeks 1 to 3, public repo.** Kept to methods already published in the repo.
- The mood entry collection and capture (whichever option Jack picks), with prompts on today's random check-in
  scheme. The scheme is uniform, so each prompt's probability is known from the design and nothing needs storing.
- **Two things are held out of slice 1 on purpose,** because they are elements of the draft claim: a stored
  per-prompt probability, and records of unanswered prompts. The cost is small: the first weeks' non-response is not
  modelled.
- **Two things slice 1 does disclose,** for Jack to accept or hold: the capture screen itself (if the attorney thinks
  a gesture is worth a narrow claim, the screen waits too), and the split between prompted and self-started entries
  (ordinary practice in experience-sampling research, so little is lost; it would drop out of the dependent-claim
  list).
- Mood in today's engine in both directions: as an outcome of habits (as State of Mind valence already is) and as a
  measure in the existing before-use comparison.
- Food, training and weight as day features in the existing comparisons: caffeine and alcohol grams, last meal to
  bed, energy intake, session done and effort, weight trend. These join today's family, so the null calibration is
  re-run and today's findings checked for losses before merging.
- A journal-only run when Health is absent (Jack's call, section 13).
- A coach switch that shares 14 days of daily mood.
- Result: within three weeks the person logs mood on the wheel and, once 21 days exist, sees mood findings in both
  directions and the first food and training findings.

**Slice 2, weeks 3 to 7.** Private package: the feature table, wake-day phases, lag windows, grouped nodes, both
directions, the staged fitting, shrinkage and grades; the synthetic and null test suites; the shadow run against
today's cards. Public side: the map and the "after X" and "before Y" views, the link type, a view format bump, and
an exemption from the architecture-doc rule.

**Slice 3, weeks 7 to 11, after the filing decision.** Private package: the measurement layer with per-person word
positions, the scoring of prompt times and wheel entry points, the experiment chooser. Public side: stored prompt
probabilities and misses, tilted prompt scheduling, new experiment types, the coach packet, read tools, `cite` and
`propose_experiment` with their server checks.

**Later.** Fine nodes under shown links; interactions; granularity as a node; hidden-state sub-models where A's
fixed kernels prove too crude; retiring today's comparisons that the new engine reproduces.

## 13. Calls this design leaves for Jack

1. **Which engine.** Recommendation: A with the measurement layer and the loop.
2. **Whether to pursue a patent at all, where novel code lives, and when to see an attorney** (section 12.1).
   Slice 2's public side and all of slice 3 wait on this. Recommendation: private package for the maths, attorney
   during slice 1.
3. **Urges in the model.** A standing documented rule keeps urges out of Insights, Ask and the letter. The request
   lists them as a stream. They are among the most informative signals for a habits app. Recommendation: allow urges
   and random check-ins into the model as nodes, still never into totals.
4. **Run without Health, and on the Mac.** Today a hard gate stops Insights with no Health values and the Mac has
   none. Recommendation: lift the gate for journal-only streams. Syncing the phone's findings to the Mac is a
   separate, larger call because it moves Health-derived values off the phone, even sealed.
5. **A new coach switch** for mood and drivers, off by default, with its own words.
6. **Today's cards.** Keep them as the authority while the new engine runs in shadow (recommended), or replace now.
7. **Writing mood to Apple Health** as State of Mind: possible with a source-filtered read, lossy, and it raises the
   Health read version. No recommendation needed for the engine either way.
