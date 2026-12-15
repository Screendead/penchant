# What a mood tracker and a unified model would build on (Penchant, master c3c7f1b2, 2026-12-15)

Private notes. Patent-sensitive: never copy into the public repo. Paths are relative to ~/development/tracker.

## 0. Headline (corrects the request's premise)

The reverse direction is already partly tested: `beforeUse` (the measure on the night or day before -> that day's
habit use, amount and first-use time), `hourBefore` (heart rate in the hour before a use), `measureShifts` (habits
that changed when a measure's level shifted), plus calendar->habit, place->habit, tag->amount and habit->habit
(`habitFollows`, `replacement`). What is really missing:
(a) every source that is neither Health nor habits: food and nutrients, weigh-ins, training load, feedback and
    nextDay, spend, urges, intake self-reports, readiness;
(b) any joint model. Today there are about 18 separate pairwise regressions sharing one Benjamini-Hochberg family,
    and no graph or system-level structure;
(c) any lag search. Lags are fixed per comparison;
(d) Health->Health and anything->mood other than moodValence as an outcome of habits;
(e) any run without Health. A hard gate stops the engine with no Health values, and the Mac has no Insights.

## 1. Data sources, grain, storage, sealing

Sealing kinds: FIELD = per-field envelope `lib/crypto/sealer.dart` (padded 64/256/1024/4096, doc path as AD);
FILE = file envelope (`Sealer.sealFile`) in Firestore `sealed` bytes; DEVFILE = sealed device file
`Caches/sealed/<uid>/` (`lib/crypto/sealed_files.dart`); KEPT = sealed kept file in Application Support
(`keptSealedFilesProvider`). Plaintext always: `ownerID`, `createdAt` (device clock).

| Source | Grain | Where | Sealing / plaintext | In Insights today? |
|---|---|---|---|---|
| Habit entries `activities` | one event: viceID, quantity/amount, time; sealed triggers (<=10 tag paths or own words), urge 1-5, note (500), zone, writtenAt, loggedVia | Firestore | FIELD; `quantity`,`amount`,`createdAt`,`viceID` plaintext (server sums) | Yes (core). `HabitUse` = habitId, at, amount, triggers, urge, caughtUp (`lib/insights/daily_series.dart`) |
| Habits `vices` | name, unit, category, price/currency, line, strength (ABV/mg) | Firestore | FIELD; `archived`,`createdAt` plaintext | Only as identity; price/strength not used |
| Urges `urges` | event: viceID, strength 1-5, zone, outcome passed/stillThere/hadOne + outcomeAt | Firestore, born sealed | `ownerID`,`viceID`,`createdAt` plaintext | **Explicitly excluded** ("Never in totals, averages, Insights, Ask or the letter", `docs/architecture/urges-and-check-ins.md`) |
| Random check-ins `checkIns` | event: strength 0-5 "Any urge right now?", promptedAt, zone, answeredVia; 3/day at random (Random.secure, one per third of window) | Firestore, born sealed, names no habit | `ownerID`,`createdAt` | Yes, only in check_in_urges (entry urge vs check-in urge) |
| Day notes `dayNotes/{uid}_{yyyy-MM-dd}` | day: text 2000, tags, follow-up Q/A | Firestore, born sealed | `ownerID`,`day`,`createdAt` | Tags only (day_tags.dart), never text |
| Meals `meals` | event: day, time, text, items[name, amount, unit, est, nutrients{~40 keys incl kcal, protein, carb, sugar, fat, fibre, salt, alcoholG, caffeineMg, vitamins, minerals}, counts->activity ids, guess], via | Firestore, FILE <=16 KiB (`lib/train/food/meal.dart`, `nutrients.dart`) | `ownerID`,`createdAt` | **No** |
| Coach photos `coachPhotos` | image per message | Firestore FILE | | No |
| Kitchen `kitchenItems`, plans `mealPlans`, `dependents`, household shelves | inventory items; weekly plan (meals, cook, portions, made {at,by}, ticks) | Firestore FILE; household ones under household key | | No |
| Food spend `foodSpend` | event: shop total, currency, shop, note, via typed/receipt | Firestore FILE <=4 KiB | | No |
| Habit spend | derived: measure x costPerUnit | computed | | No |
| Training `trainingSessions` (SessionLog) | session: plannedFor, outcome done/partial/skipped, effort, results (<=24 sets kg), hr summary vs target, fb {enjoy 1-5, load easy/right/hard, per-step feel, pain areas, blockers incl "motivation", next more/same/less}, breaches, timeline, feltAfter (old), feltNextDay good/fine/drained/worse | Firestore born sealed, <=4000 B content | `ownerID`,`createdAt` | Only `trainMissed` (share of day's sessions skipped/partial; `lib/insights/training_outcomes.dart`), >=14 days |
| Training profile, `coachState`, `coachMessages` | profile, intake answers (scales 1-10 incl health.energy, health.mood "Your mood over the last month?", sleep.quality, now.feel, now.stress, now.ready; choices; text), plan, ledger, medals, memory | Firestore born sealed; coachState `rev` | | No |
| Weigh-ins `weighIns` | event: time, kg, waist/neck/hips cm | Firestore FILE <=4 KiB | | No |
| Readiness | derived daily go/easy/rest from HRV, RHR, sleep (`lib/train/model.dart` Readiness) | device only | | No |
| Health daily (`HealthMetric`, `lib/insights/health_source.dart`; Swift `quantityMetrics`/`sessionMetrics` in `ios/Runner/HealthChannel.swift:74,90`) | per local day. Engine set (`_engineMetrics`, `lib/providers/insights_provider.dart:193`): sleepInBed/Asleep/Awake/Core/Deep/REM, sleepOnset, sleepEnd, HRV SDNN, resting HR, respiratory rate, SpO2, wrist temp, steps, active energy, workoutMinutes, mindfulMinutes (session minutes, start/end only), **moodValence** (State of Mind iOS 18+, day mean -1..1, daily-mood logs else momentary), menstrualFlow (days only). Read but excluded from engine: sleepingHeartRate, vo2Max, bodyMass, bodyFatPercentage, height | DEVFILE `health-daily` (anchored incremental sync, `lib/insights/health_sync.dart`) | never leaves device except coach switch | Engine set yes, as outcomes (menstrual -> cycle phase condition only) |
| Health samples (`HealthSampleMetric`) | heartRate, HRV, respiratory rate, steps, bed spans; read only around uses | DEVFILE `samples-<random>` | | Yes, hours-after and hour-before |
| Health also read, kept out of Insights | vo2Max, height, bodyFatPercentage, bodyMass, workout distance/type | | | No (Train only) |
| Health writes | numberOfAlcoholicBeverages, dietaryCaffeine (strength habits), watch workouts | | never in readTypes so not read back | n/a |
| Calendar (EventKit) | event start, end, attendee count only; re-read each open, nothing kept | memory | | Yes: after_event (hour after), calendar_days (daily features) |
| Reminders | due/completion times -> daily remindersCompleted, remindersMissed | memory | | Yes, as outcomes |
| Places (CLVisit) | visits -> places (150 m clusters), stays | DEVFILE `places` | coords leave only for map snapshot on tap | Yes: atPlace |
| Photos | creation date + location -> photo stays | into `places` file | | Only to find/name places; atPlace ignores them |
| Daylight | day length from rough location (whole degrees) | memory | | Yes, as held-fixed condition only |
| Cycle phase | menstrual/follicular/luteal from flow days | derived | | Yes, held-fixed condition only |
| Experiments | plan seed, weeks | KEPT `experiment` | | Analysed separately (Welch, ITT) |
| Letters, older-notes progress | | KEPT | | No |
| Ask DB | in-memory SQLite: habits, entries, entry_tags, day_notes, day_note_tags, days | memory, per page | | separate feature |

## 2. What the current analysis tests

Engine: `computeInsights(InsightsInput)` in `lib/insights/insights_report.dart`, run via `Isolate.run`
(`lib/providers/insights_provider.dart:384`). Range: journal from 2000-01-01, Health from 2014-09. Journal fetch is
the range read (`viceActivityRangeProvider`): a delta on `updatedAt` laid over the cache, full `get()` weekly or on
count mismatch (`docs/architecture/app-structure.md` ~l.135). Health: anchored incremental sync into the sealed
store. The engine itself recomputes everything from scratch each open; last view kept as DEVFILE `last-report`
(`report_codec.dart`, `insightsViewFormat`).
HARD GATE (`insightsProvider`, `lib/providers/insights_provider.dart` ~l.523): the journal is read and the engine run
ONLY when `HealthReady` with non-empty values ("read only when there is Health data to compare it with"). So no
journal-only findings without Health; macOS returns `HealthOnIPhone` -> no Insights on Mac at all. A mood model that
must work without Health or on the Mac needs a different gate.
Duration: NOT measured anywhere in the repo; only debugPrint stage timers (`insights_timing.dart`:
"Health daily sync" and others). Engine not run for this map.

Gates (`InsightGates`, `lib/insights/what_follows.dart`): minDays 21, minExposed/Unexposed 7, maxVarianceInflation 5,
minPeriodDays 10, minMixedPeriods 2, maxUseRateRatio 3, level 0.95, BH q 0.1, maxCuts 5, minSerialPairs 14,
maxSerialCorrelation 0.9, block bootstrap 7-day blocks x 2000 reps (seed 20261111). Stats in `stats.dart`: OLS,
Frisch-Waugh partialling, Bartlett lag-1 SE inflation, Künsch moving-block bootstrap (a finding must clear both),
Student t, Benjamini-Hochberg.

Comparisons (each a separate model; all p-values pooled in ONE page-wide BH family, q=0.1, archived habits excluded):

| Comparison | Direction | Lag | Model / statistic | File |
|---|---|---|---|---|
| whatFollows (use) | habit -> next day/night outcome | 1 day (`insightsLagDays`) | OLS: intercept, trend, month levels, step-shift levels, 0/1 use for this AND every other qualifying habit, conditions (cycle phase, day length) | what_follows.dart |
| doseFollows | habit amount -> outcome | 1 | same, day total (late-day: before 05:00 counts to evening before); oneDay leave-one-out refusal; sleep minutes also fit with sleepOnset (sameBedtime) | what_follows.dart |
| lastUseFollows | time of last use -> outcome | 1 | same, minutes, amount held | what_follows.dart |
| doseLine / lastUseLine | threshold in amount/time | 1 | best of <=5 cuts, Bonferroni x cuts | what_follows.dart |
| hoursAfter | use -> HR/HRV/resp in minute windows after | minutes | vs hour before, vs matched control (same time since waking, nearby day) | hours_after.dart |
| beforeUse | **measure before -> habit use/amount/first-use time on day d** (reverse direction) | night ending on d, or d-1 mean | OLS with habit column as regressor; holds d-1 use of all habits, measure's previous value, weekend, trend, periods | before_use.dart |
| hourBefore | HR in hour before use | minutes | vs control | before_use.dart |
| recoveryAfterHeavyDays | heavy day (>= upper quartile) -> nights 1,2,3 | 1-3 | GLS AR(1); first night OLS holding prior night; TOST for "back" | recovery.dart |
| payoff | habit fall (step search on weekly totals, permutation) -> measure level | step, up to sinceDays | GLS AR(1) level+step+trend+weekend | payoff.dart |
| replacement | habit A falls -> habit B rises | step | same, placebo step, same-weeks-last-year | replacement.dart |
| measureShifts | measure level shift <-> habits that changed with it | none (co-occurrence) | step-change search per measure | measure_shifts.dart, step_changes.dart |
| habitFollows | habit A -> habit B within one window (minutes) | minutes | vs four chance baselines (same clock other days, before/after same day, time-since-waking) | habit_follows.dart |
| afterEvent | calendar event end -> habit in following hour | <=1 h | day-unit share vs matched control day | after_event.dart |
| calendarDays | busy-day features -> habit used on more days | same day | above-median vs not; weekend, trend, period, day-before use held; judgeDays | calendar_days.dart |
| atPlace | place -> share of entries vs share of time | same | per day, >=14 days, floor 10 pts | places.dart |
| triggerAmounts | entry tag -> amount per entry | same | vs other tagged entries | trigger_amounts.dart |
| dayTagAmounts | day-note tag -> day total | same | weekday usual, trend, periods, day-before held; floor 20% | day_tags.dart |
| checkInUrges | entry urge vs random check-in urge | same day | intercept-only judgeDays, >=14 days, floor 1 pt | check_in_urges.dart |
| Experiment | randomised "none after 18:00" -> measure | 1 | Welch 95%, ITT | experiment.dart |

Outcomes judged as "after": every Health daily metric with `metricCopy`, plus remindersCompleted/Missed (>=
minSessionDays 14) and trainMissed (>=14). moodValence only from 14 mood days, floor = half SD of own valence
(`FloorRule.ownSpread`), worded without numbers ("slightly/noticeably/much less pleasant").

Practical floors: `metricFloors` (literature, `docs/insights/floors-literature.md`), raised to half the person's
night-to-night typical error (`resolveFloors`, `noiseShare` 0.5). A BH-passing finding under 1 floor is refused
tooSmall. One of slope/line kept per habit+outcome. Refusals ranked (`refusalRank`): tooSmall, entangled, chance,
uneven, oneDay, noise, steady, too few days; one per habit shown.

Wording/UI: one card per habit x `MetricFamily`, largest `practicalSize` first; sentences like "On nights after
Coffee, your deep sleep averages 18 min less." plus range, basis ("From 64 days, 22 of them with Coffee"), evidence
line, bedtime part; "goes with", never causes; Sets-off drill-in (`InsightsSetsOffPage`) gives one refusal reason per
habit. Findings feed weekly review words, Letter's "Worth testing", Experiment offer, LineOffer, coach.

What is NOT in any model: meals/nutrients, kitchen, food spend, habit spend, weigh-ins/body comp, session load/
results/effort/enjoy/feel/feltNextDay/blockers, readiness, intake scales (mood/energy/stress), urges, entry notes,
day-note text, workouts detail, VO2max. No joint multivariate/graph model: each comparison is a separate pairwise
regression (other habits held fixed only in whatFollows family). Lags are fixed per comparison (1 day; 1-3 nights;
minute windows; steps). Health -> habit IS tested (beforeUse, hourBefore, measureShifts co-occurrence), but
Health -> Health, food -> anything, training -> habit/health, mood -> anything (except as an outcome of habits)
are not.

## 3. What the coach receives (allowlist: `docs/fitness/coach-contract.md` "What is sent (allowlist)" l.330; built by `lib/train/coach/turn.dart` coachTurnRequest, `shares.dart`; server `validInput` refuses unknown keys; fixture `functions/coach_talk_fixture.json`)

Contract's "Never sent": uid, email, Firestore ids, readiness reasons, urges, check-ins (random urge ones), day
notes, session timeline, outcomes' was/now.

Always (only once the person sends a message or turns on "run my plan"; contract "Consent"):
`v, caps, triggers, text`; `now`; `profile` (age, body kg, typed RHR, weekdays, time, kit, cardio, loads); `intake`
(every answered question {id, section, q, a, at, stale} — includes 1-10 self-reports health.mood, health.energy,
now.stress, now.feel, now.ready, sleep.quality); `memory`; `plan` (readiness go/easy/rest only, 14 days of sessions);
`logs` 28 days {day, title, kind, outcome, effort, after, nextDay (Felt), note, minutes, spec, results, feedback
(enjoy, load, per-step feel, pain, blockers, next), heart/breach values only under Health words 3/4}; `ledger`;
`stats`; `records` (verdicts, commendations, purchases, and pending coach check-ins = the coach's own scheduled
check-ins, NOT the random urge `checkIns` collection); `meals` 7 days + guide; `chat` 20; `refused`/`applied`;
`commitments`; `menu`; `body` (train6: weigh-ins, weekly means, tape body fat); `kitchen` (train7: targets, items,
plans); `spend` (train7: weekly food-shop totals, budget); `food`/`album`/`photos`; `block`; household summary of the
other member, by their switches (`docs/fitness/coach-kitchen.md`).
Switches (Settings > Coach; each off by default, words-versioned):
- "Let the coach run my plan" (`coachState.runsPlan`): turns go unasked (<=6/day). Changes when, not what.
- "Share Health" (`TrainingProfile.coachSeesHealth`, `coachHealthSeen`): words1 weekly HRV/RHR/sleep means this vs
  last week + VO2max medians; 2: 14 days steps, workoutMinutes; 3: 14 days workouts, logs' heart, 12 weekly body mass;
  4: live HR + breach values; 5: scale body fat.
- "Share habits" (`coachState.seesHabits`, intake `habits.share`): each unarchived readable habit name, unit, 28 days
  daily totals; at `habitsWords` 2 Insights findings (`coachFindingsProvider`, read from kept report, never runs the
  engine) filtered to `coachFindingOutcomes` = sleepAsleep, sleepInBed, sleepAwake, sleepCore, sleepDeep, sleepREM,
  HRV, restingHeartRate, sleepingHeartRate, workoutMinutes, trainMissed. Fields: habit, outcome, kind, lagDays,
  effect, low, high, unit, days, pValue, statement. Never notes, tags, triggers, times, urges, check-ins.
- "Share calendar busy times" (`seesCalendar`, iPhone): 14 days busy spans.
Server refuses fields without matching `caps` (train2..train10; at most 12 caps, contract l.83) as `needs_update`:
function deploys before app.
Mood today: no momentary or daily mood series and no moodValence finding reaches the coach (moodValence is not in
`coachFindingOutcomes`; `sleepingHeartRate` is listed there but excluded from the engine, so it never yields one).
What does go: coarse self-reports (intake 1-10 mood/energy/stress/feel/ready, with dates), session `nextDay`
good/fine/drained/worse, feedback enjoy 1-5 and blocker "motivation", free-text notes/chat.

## 4. Mood-like things already present

- Health State of Mind -> `moodValence` daily outcome (read only; Penchant does not write State of Mind).
- Entry `urge` 1-5 (Barely..Couldn't not); urge sheet strength 1-5; random check-ins 0-5 "Any urge right now?"
  (experience sampling machinery: `lib/reminder/check_ins.dart`, `drawCheckInTimes`, foreground notification actions
  0-5, `pendingCheckInProvider`, `answerCheckIn`, ids 5000-5999, category `check-in`).
- Trigger tree area `feeling` (23 leaves: stressed, bored, low, anxious, lonely, happy, restless, angry, frustrated,
  overwhelmed, sad, grieving, guilty, embarrassed, jealous, numb, irritable, hopeless, excited, relieved, proud,
  content, nostalgic; `lib/data/trigger_tree.dart:141`), on entries and day notes; compared only as tag -> amount.
- Heavy-day prompt "Anything different about today?" -> day note (`lib/reminder/heavy_day.dart`).
- Train: `Felt` good/fine/drained/worse next morning (asked from Coach inbox 12-48 h after); feedback `enjoy` 1-5,
  blocker "Not in the mood" (motivation); intake 1-10 health.mood, health.energy, now.stress, now.feel, now.ready,
  sleep.quality (reask).
- Readiness go/easy/rest (physiological).

Entry points a new log type would use:
- Log fan (`lib/widgets/log_fan.dart`, `lib/data/fan_layout.dart`): max 8 wedges = habits (5, or 4 + More), Workout,
  Weight, Food; hub = Say it. (Inference from the 8-wedge rule: a mood wedge would take a habit slot.) Jack's "one way to log" rule (2026-12-11, round 27 1B);
  he relaxed it on 2026-12-15 for "I had this" on planned meals only.
- `TodayLogTarget` (Today registers; keys Cmd-1..9, Mac Log menu); tile long-press menu (`TileAction`) has Urge,
  Night out.
- Notifications: foreground actions only (background engine has no journal key) — check-in pattern.
- Watch: `PenchantWatch` holds no key; logs go `WatchMessage` -> `WCSession.transferUserInfo` -> iPhone `WatchLink`
  -> `LogQueue` -> sealed flush; complications open app (no buttons in watch accessory widgets). A watch mood log
  would need a new message kind through the same queue.
- Widgets/Control Centre/Siri (`LogOneIntent`), Live Activity (`NightLogIntent`), menu bar: all via `LogQueue`.
- Say it (`readEntries`, Haiku) could parse "felt anxious" but today only proposes habit entries.
- Today hub: day note line under tallies; TrendsStrip.

## 5. Constraints

- Data shape: optional fields fine; a mandatory field needs a first-launch migrator (Jack 2026-11-03). Parsers never
  throw (`lib/data/json_fields.dart`). Older builds must read; coachState has `coachStateVersion` (6) and older builds
  refuse to write higher.
- New collection: born sealed (FILE envelope pattern of meals/weighIns/foodSpend: plaintext `ownerID`,`createdAt`
  only; update changes `sealed` only; size bound in rules; `fileEnvelopeCollections`/`bornSealedCollections`), add to
  `Account.ownedCollections` AND `OWNED_COLLECTIONS` (`functions/cleanup.js`; matched by a test). `planRestore`
  refuses a file with a collection it does not know and `test/restore_test.dart` fails when `ownedCollections` gains
  one, so restore must re-seal it at the new path (and rename any ids it names, `_Renames`); export adds a CSV/JSON;
  "Start a new journal" and account deletion and the guest sweep cover it (`docs/architecture/sealing-and-backup.md`,
  "Train"; contract "Everything a collection needs" l.602). Rules tests; index entry for any composite query
  (`test/firestore_indexes_test.dart`; weigh-ins avoid one by reading whole by ownerID and sorting on sealed time).
  Rules reach production only via CI on merge; Firebase docs cited in the PR.
- Sealing: any content field sealed; rules cannot see inside, Dart guard is the only validator. Device files with
  journal content, findings or Health-derived values must be sealed (DEVFILE). A unified model's state/caches =
  sealed device file; `insightsViewFormat` raised on any report type change.
- Device-only: nothing read from Health, Calendar, Reminders, places, photos leaves the device except via the coach's
  opt-in switches (Jack 2026-12-08). Ask SQL/results never leave. A new coach share needs its own switch/words
  version, `caps` bump, server validation (`validInput`), fixture update, function deployed before the app.
- Health (inference, no source states it for mood): writing State of Mind would put Penchant's own samples into the
  `moodValence` read. The written precedent is weigh-ins (not written because bodyMass is read) and the strength
  writes (types kept out of readTypes). A source-filtered read is possible (`deleteOwn` already filters by
  `HKSource.default()`), so it is a design choice, not a hard block. Any `readTypes` change raises
  `healthReadTypesVersion` (now 9).
- Claude features: off by default, verified-email only, own daily cap, logs reason codes only.
- Statistics conventions to keep: one page-wide BH family; literature floors + own-noise floors; refusals with
  reasons; "goes with" wording; null simulations in tests (`test/insights/*`), calibration in
  `tools/insights-calibration/`.
- Notifications never name a habit or amount; actions foreground.
- Repo is PUBLIC: design must stay out of it until Jack decides on a patent filing.
