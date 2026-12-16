# Mood stage 2: the streams family

Stage 2 of round 32 (`docs/history/handover-to-2026-12-16.md`; design `engine.md`, section 12.2 without its secrecy split). Mood, food, training,
weight, urges and random check-ins enter Insights against each habit, in both directions, judged in a
false-discovery family of their own; and Insights runs on the journal alone on an iPhone with no Health values.
Everything is behind Settings › Preview › Mood. This file is the contract every piece was built to, brought into line
with what was built when the three pieces landed (2026-12-16). Each piece's own file beside this one
(`stage-2-mood.md`, `stage-2-body.md`, `stage-2-urges.md`) holds why it departed from the first draft, the
measurement behind each departure and its null and power figures.

Jack's decisions that bind it (2026-12-15):
- The new comparisons go in their own false-discovery family. The page's family (everything Insights compared before
  this stage) gains no comparison, so no finding it shows today can vanish.
- Urges and random check-ins enter as inputs only: never an outcome, never in a total.
- Insights runs without Health on the phone. The Mac stays as it is.
- The coach citing a finding or proposing an experiment is stage 4. Nothing here reaches the coach.

## 1. The two families

| | The page's family | The streams family |
|---|---|---|
| What | Every comparison `computeInsights` made before stage 2 | Every `LinkTest` in `linkTests` |
| Result type | `HabitFinding`, `BeforeUse`, `CalendarDay`, and the rest | `Link` (`lib/insights/links/link.dart`), `family` always `InsightFamily.streams` |
| On the report | `findings`, `beforeUse`, `checkInUrges`, ... | `InsightsReport.streams` (`StreamsReport`), null when the run had no streams |
| False-discovery step | One Benjamini-Hochberg step at 0.10 over all of it | Its own Benjamini-Hochberg step at 0.10 (`judgeLinks`), over every link with a p-value |
| Who reads it | The page, the coach's findings share, the weekly review and its words, experiments, the trace | The Insights page and the trace, nothing else |

The streams family runs after the page's family is judged and reads none of its p-values; the page's step reads none
of the streams family's. `test/insights/links/streams_off_test.dart` holds the page's family to the byte with and
without the streams family (the report through its codec, and the trace's false-discovery step, comparisons and
families), and on 2026-12-16 the report and trace of five made-up journals were compared byte for byte with `master`
(`f513b2b9`) and were identical.

**The switch.** `InsightsInput.streams` is null while the Mood switch is off: `insightStreamsProvider` answers null
from the switch alone and reads nothing, the engine skips the family, the report's `streams` is null, the trace has no
`streams` key and the page has no section. The existing check-in card (`checkInUrges`) and the Health State of Mind
outcome stay in the page's family whatever the switch says.

**Where a link must not go.** The coach's "Insights findings" share, the weekly review and weekly words, the
experiment card and suggestion, Ask, the Analyst's database and the letter read `InsightsReport.findings` or the
journal, never `InsightsReport.streams`. `test/insights/links/link_leaks_test.dart` plants a link for every habit and
checks each of those is unchanged, and fails if any file of theirs names the streams family. A later stage that
words a link for one of them removes that path from the test's list on purpose. "Copy as text" leaves the family out
too.

## 2. Streams

`InsightStreams` (`lib/insights/links/link_streams.dart`) is what the family reads beside the journal's uses: plain
records with value equality, so a re-read that changed nothing runs no engine. `streams_from.dart` makes them from the
app's records. `insightStreamsProvider` (`lib/providers/insights_streams_provider.dart`) reads each collection once
per open of Insights with a `get` and no listener, over the last `insightStreamDays` (400) days, by a query shape the
app already makes, so no index is new (`moods`, `urges`, `meals`, `trainingSessions`: owner and a `createdAt` floor,
newest first; `weighIns` and `checkIns`: owner alone). A stream whose read fails is empty; the page does not fail.
Nothing new is kept on the device: a report made with Health values is kept in the sealed `last-report` file as
before (format 9), with its links.

| Stream | Record | What it holds, and what it leaves out |
|---|---|---|
| Mood | `MoodMoment` | Time, the day it counts on (the day a "today overall" log describes, else the evening it belongs to, as a use's day), pleasantness and energy from the vocabulary (`moodLogPoint`), `source`, whether it is about the whole day, for an entry's log its habit, the prompt's odds and when the prompt came. No word, family, about tag, strength or touch. "Can't say", a locked log and an unanswered prompt give no record. |
| Food | `FoodItem` | One row per item of a meal: day, the meal's time, kcal, caffeine mg, alcohol g (null when the item does not state it) and `countsAs`, the habits the item was also logged as an entry of. A meal with no items gives one row with no figures. Never a name or what the meal was. Meals an older build kept in the coach state are not read. |
| Training | `SessionMoment` | The day planned for, when it started (else was logged), the outcome, effort (Borg 6 to 20). Movement snacks are left out. |
| Weight | `WeightMoment` | Time and kilograms of each weigh-in made in the app. Apple Health's body mass is not read into Insights (it stays Train's). |
| Urges | `UrgeMoment` | Time, habit, strength 1 to 5, outcome and its time. |
| Check-ins | `CheckInMoment` | When answered, the random moment it was drawn for, strength 0 to 5. |

`InsightStreams.alcoholHabits` and `caffeineHabits` name the habits that are themselves alcohol or caffeine (by
category, or by what their Units view counts; `habitSubstances`).

**Mood's sources.** `MoodSource` keeps apart what may be compared with what:
- `checkIn`: asked after a random check-in, at a moment the app drew. The only source that is a fair sample of the
  person's moments.
- `entry`: made on a habit entry's sheet or asked for right after a log. It exists only because the habit was used
  then, so it is selected on the use.
- `self`: the person opened the wheel, at a moment they chose (and "today overall" logs, on a day they chose).
- `coach`: the coach asked.

**A drawn moment.** A check-in can be answered until the end of its day, and its mood log keeps the time it was
made. A prompt drawn for 10:00 and answered at 21:00, with the phone in hand to log a drink, is a moment the person
chose, the very selection that sets `entry` logs apart. So a `checkIn` log stands for the moment the app drew only
when it was answered within `drawnMomentWindow` (60 minutes) of `promptedAt` (`moodAtDrawnMoment`); a check-in's urge
likewise (`checkInAtDrawnMoment`). Every comparison below that says "a drawn moment", "a `checkIn` log" or "a
check-in" means one that passes. An answer from before `promptedAt` was kept does not.

`moodDays` is the day's mood for every day-level comparison: the mean pleasantness and energy of that day's logs at
drawn moments. An `entry` log would pull the mean of a day with a use towards how the person feels at the
moment of use, and a `self` log comes at a low moment, so neither joins the day's series. They are used only where
this file says so. Stage 2 does not model unanswered prompts.

Each log joins the mean less what the person's logs usually are at its time of day (a curve over the clock fitted to
every log at a drawn moment, from 30 logs on). Which prompts get answered differs between days: the morning after a
late night the early ones go by, energy is lower later in every day, and the plain mean would call that a day of less
energy for the hours its answers came at (section 9, the independent check).

**The wheel and Apple Health's State of Mind.** They are two routes to one thing and stay two series in stage 2:
- Health's `moodValence` stays in the page's family exactly as it is. It holds only logs made outside Penchant: the
  Health read already leaves out the samples Penchant wrote (`HealthDays.ownMood`), so no log counts in both.
- The streams family tests the wheel only. It never tests `moodValence`, never merges the two series, and never
  compares one with the other, so neither family holds two mood nodes.
- Where both show something for the same habit, the card says so in one line instead of the page carrying two
  unconnected claims: a `LinkTest` names the page outcome that measures the same thing (`LinkTest.echoes`), and
  `linkEchoLine` adds "The same shows in your State of Mind logs in Apple Health." or "It runs the other way in ...".
- Stage 3's model takes them as one node with two measurement routes (`engine.md` 1.3).

## 3. A comparison

A piece adds `LinkTest`s to its own list (`moodLinkTests`, `bodyLinkTests`, `urgeLinkTests`), which `linkTests`
already spreads in. Nothing else is registered anywhere.

- `id`: stable, dotted, led by the piece. It is kept with the report and finds the words.
- `run(LinkContext)`: one unjudged `Link` per habit of `context.habitIds` and per subject, a refusal included, so the
  page can say why a habit has nothing. Top-level function: the engine runs in another isolate.
- `words(Link, LinkNames)`: for a finding, `headline` says what goes together and `detail` what it rests on (how
  many days, what was held fixed); for a refusal, `headline` says what was compared and `detail` why
  (`linkRefusalReason` gives the shared clauses). Words say "goes with", never "causes" or "because", and never give a
  Health-derived number.
- A `Link` is data only: `test`, `habitId`, `subject`, `direction`, `units` and `exposed`, `effect`, `shown`,
  `interval`, `pValue`, `floor`, `figures` (named numbers the words read) and `checks` (each gate met, for the
  trace). The codec, trace and cards need no change for a new comparison.
- `LinkNames` is what the words are given beside the link: the habit's name and unit, the locale, and the device's
  24-hour setting (`hour24`), so a time of day in a card reads as the entry sheets write it.

`LinkContext` gives: every use (`uses`, `habits`), the streams, the page's outcomes (`outcomes`: to hold fixed or to
time by, never to test here), `from`, `through` (the last whole day; today is never a row), `hasHealth`, `skip`
(archived habits, held fixed but never reported), `conditions` (cycle phase and day length) and `gates`.

Rules every comparison keeps:
1. **A p-value means a comparison was made.** Set `pValue` once a model was fitted, whether or not the interval clears
   zero: the link then counts in the family. A refusal before fitting (too few days, a steady column) carries none.
2. **Days are the unit** unless the comparison says otherwise, each day one row. Fit by least squares
   (`fitLeastSquares`), then `judgeDays`: the standard error widened for neighbouring days that resemble each other,
   and a 7-day block bootstrap. A finding needs both the widened interval and the bootstrap's to exclude zero at
   `gates.level`; otherwise `LinkRefusal.withinNoise`, with its p-value. The same-day comparisons of 5.2 widen by
   the larger of `judgeDays`' rule and `scoreWidening` (`body_judge.dart`; Newey and West over gaps up to 14 days):
   a column that holds for a week or two at a time is alike at a fortnight's distance by more than `judgeDays`
   allows for. The mood comparisons fitted by `judgeMoodColumn` widen the same way: a mood's slow part and a habit's
   spells both last weeks.
3. **Time is held fixed**: a trend and a level per period (`periodsOf`; a one-period span gets a level for its second
   half), and when the span holds several periods the column judged must vary within `gates.minMixedPeriods` of them
   (`varyingPeriods`), else `LinkRefusal.uneven`.
4. **The week is held fixed.** Habits and every stream have a week in them. Each comparison below names the column:
   the habit's or the stream's usual on that weekday, taken over its whole span (as `day_tags.dart` does;
   `usualByWeekday`), or for a comparison run through `whatFollows` the outcome's usual on that weekday as a
   condition (`usualOnWeekday`, `lib/insights/links/link_week.dart`). `whatFollows` leaves a condition out, without
   saying so, when it cannot join the model, so such a comparison passes `mustHold: {weekdayConditionId}` to
   `linkOfInsight`: a finding that did not hold the week is refused as `LinkRefusal.notHeld`. The same-day
   comparisons of 5.2 hold a level for each weekday instead of the one column: where the feature itself has a week
   in it (sessions on set days) the one column shrinks the difference and overstates its error
   (`stage-2-body.md` 1.1). Both sides must then be found within the same weekdays, else `LinkRefusal.entangled`
   before fitting. Where the one column remains (`urge.before.day`, `checkIn.before.use`, the day-after
   comparisons) the same arithmetic says it errs towards nothing; that is measured for `food.after.energy` and
   inferred for the rest (section 9).
5. **Gates**: `gates.minDays` (21) rows, `gates.minExposedDays` and `gates.minUnexposedDays` (7) each side, 10
   residual days beyond the model's columns, else `LinkRefusal.tooFewDays`. A stream is judged at all only with 14
   days holding a value (above 0 for an amount).
6. **The floor** is set on the link (`floor`, in `effect`'s units). `judgeLinks` refuses a link under it as
   `tooSmall`, reading both `effect` (held fixed) and `shown` (the plain difference the card states, when it states
   one), the same way round.
7. **Health.** A comparison that needs a Health value refuses as `LinkRefusal.needsHealth` when
   `context.hasHealth` is false or the value is absent, before fitting.
8. A comparison through the page's machinery (`whatFollows`, `doseFollows`) builds its own private `OutcomeSeries`
   and turns each result into a link with `linkOfInsight`. The stream never becomes a `DailyOutcome` in
   `InsightsInput.outcomes`: that would put it in the page's family.

## 4. The family's threshold, and how it is calibrated

The line is Benjamini-Hochberg at q = 0.10 (`InsightGates.falseDiscoveryRate`) over every link with a p-value in
this family alone, after each link has cleared its own 95% interval and the block bootstrap, and before its floor.
Nothing is tuned to it. Calibration is by measurement on data with no link:

- **Each comparison** has null simulations in its piece's tests, in the style of
  `test/insights/day_tags_test.dart`: the plain case, and the confound most likely to fool it (the week, a slow
  drift, the time of day, selection on the use). They measure the share of its p-values under 0.05 (every one
  measured under 0.06; asserted under 0.07, the bound the family's test puts on the same share, so a share of
  exactly 0.05 cannot fail on sampling scatter) and the share of made-up people shown a card (at most 0.10), and a
  power case measures how often a planted
  effect of a stated size is found. A comparison over the line is fixed in its design (hold more fixed, tighten the
  unit, refuse sooner), never by moving the line or the test's bound.
- **The family whole** is measured by `test/insights/links/link_family_null_test.dart`: every registered comparison
  on `syntheticPerson` (`test/insights/links/synthetic_person.dart`: a journal and all six streams with the week, runs
  of days, slow drifts, a time-of-day drift and entry-selected moods, and no link), 400 people of 180 days. At most
  one person in ten may be shown any card. Section 9 has what it measured with all eighteen registered.
- Power is limited by days, as `engine.md` section 2 works out: at 90 days only a strong link shows. A comparison
  that cannot reach its floor on a person's data refuses rather than adding a p-value.

## 5. The comparisons

One link per habit and subject for each. "Usual on that weekday" is a mean over the whole span. Direction says where
the stream's measure sits against the use.

### 5.1 Mood (`mood_links.dart`)

Subjects `valence` and `energy` for every comparison. The floor is half the standard deviation of the person's daily
values from `moodDays` (as State of Mind's, `FloorRule.ownSpread`); a stream with under 14 such days refuses.

| Id | What is compared | Unit | Held fixed | Least | Direction |
|---|---|---|---|---|---|
| `mood.after.use` | The mood before the habit (`moodBeforeHabit`: the day's logs at drawn moments before its first use, or on a day without it before the time its first use usually comes) the day after a day with the habit, against after a day without | Day with such a value that day and the next | What `whatFollows` holds (every other habit's use, trend, periods, the outcome's level shifts, cycle phase and day length where they qualify), that value's usual on its weekday, and the same value on the habit's own day as its distance from that weekday's usual (`moodThatDay`) | 21 days, 7 each side | `afterHabit` |
| `mood.after.amount` | The same, per more of the habit among days with it (`doseFollows`), sized across the habit's interquartile range | Day with the habit and such a value that day and the next | As above | 21 days with the habit | `afterHabit` |
| `mood.before.day` | The day's mood on the day before, against whether the habit is used the next day | Day d with a mood value on d - 1 | The habit's own use and amount on d - 1, every other habit's use on d - 1, the mood on d - 2, the habit's usual on d's weekday, the mood's usual on d - 1's weekday, trend, periods | 21 days, 7 each side | `beforeHabit` |
| `mood.before.moment` | The day's first `checkIn` log in the 3 hours before the day's first use, against a `checkIn` log on a day of the habit's span with none of the habit yet that day and none in the 3 hours after it, within 90 minutes on the clock of a log on the habit's side on a day within 14 days either way | Day, on one side only, giving one moment | The moment's clock time, the mood's and the habit's usual on that weekday, whether the habit was used the day before, trend, periods | 14 days on the habit's side, 7 on the other, 10 residual days | `beforeHabit` |
| `mood.at.entry` | The day's first `entry` log of the habit, against `checkIn` logs chosen as above for the entry's time | As `mood.before.moment` | As `mood.before.moment` | As `mood.before.moment` | `beforeHabit` |

- The two day-after comparisons hold the mood of the habit's own day, and refuse as `notHeld` when it cannot join
  the model. A mood carries over, and a low day can be why the habit was used: without it the day after a use is
  less pleasant for that alone, which is `mood.before.day`'s correlation said the wrong way round. What is left is
  what the next day shows beyond what the day itself already did.
- Both of their days are read from before the habit: on a day with it, the check-ins before its first use; on a day
  without, those before the time its first use usually comes (the median over its span). A feeling the habit brings
  on its own day and that is gone by the next would otherwise sit in the day held, and the day after would read as
  a fall; and the next day's own use would sit in the day after. The machinery runs once a habit, on that habit's
  series. A habit whose first use comes before the day's first check-in (a morning coffee) has no such days and
  refuses as too few; so does a day whose uses were caught up later.
- The two moment comparisons are fitted over days like every other (`judgeMoodColumn`), not as matched differences
  on an intercept: a match held the time of day but not the week, and one matched log served every nearby day, so
  the day values were not separate observations (27% and 17% of p-values under 0.05 with no link;
  `stage-2-mood.md` section 2). A day whose times were caught up later gives no moment.
- `mood.after.use` and `mood.after.amount` echo Health's `moodValence` for subject `valence` (`InsightKind.use` and
  `InsightKind.dose`), source "your State of Mind logs in Apple Health".
- `mood.at.entry` says how the person feels when they log the habit against how they feel at that hour otherwise. It
  is the only comparison that reads `entry` logs, and its words never say the feeling came first: a log on the entry
  sheet may be made after the first sip.
- `mood.before.moment` is the unbiased "before" and seldom has the days: random prompts rarely land in the three
  hours before a use (`power_before_use.py`: found 2% of the time at 4 weeks of daily use, about half at 13 weeks of
  twice-daily use). It refuses with its count until then.
- No comparison reads `self` or `coach` logs in stage 2.

### 5.2 Food, training and weight (`body_links.dart`)

A day with no meal logged is missing, never zero. An item that is also an entry of the habit judged
(`foodCountsAs`) is the same event as that entry and is left out of every figure set against that habit. A habit
that is itself alcohol gets no `food.day.alcohol` link, and one that is itself caffeine no `food.day.caffeine` link
(`InsightStreams.alcoholHabits`, `caffeineHabits`): a glass logged with dinner and not tied to its entry would make
the strongest and emptiest card on the page. Such a pair returns nothing, not a refusal.

| Id | Subject | What is compared | Unit | Held fixed | Least, floor | Direction |
|---|---|---|---|---|---|---|
| `food.day.caffeine` | `caffeine` | Whether the habit is used on more of the days with more caffeine logged with meals than the person's median | Day with a meal logged, in the habit's span | The habit's usual on that weekday, trend, periods, whether it was used the day before | 21 days, 7 each side, 14 days with any; 10 points | `sameDay` |
| `food.day.alcohol` | `alcohol` | The same for alcohol grams logged with meals | As above | As above | As above | `sameDay` |
| `food.day.energy` | `energy` | The same for the day's kcal | Day with a meal holding a kcal figure | As above | As above | `sameDay` |
| `food.day.lastMeal` | `lastMeal` | The same for a last meal closer to bed than the person's median: minutes from day d's last timed meal to the sleep onset that follows, which is Health's `sleepOnset` on day d + 1, in minutes after noon of d | Day with a timed meal and a sleep onset | As above | As above; `needsHealth` without Health | `sameDay` |
| `food.after.energy` | `energy` | The next day's kcal (items counted as no habit) after a day with the habit, against after a day without (`whatFollows`) | Day with a kcal total the next day | What `whatFollows` holds, and the kcal's usual on its weekday | 21 days, 7 each side, 14 days with a total; half the SD of the person's daily kcal | `afterHabit` |
| `training.day.session` | `session` | Whether the habit is used on more of the days with a session done than of the other days | Day between the first and last logged session, in the habit's span | The habit's usual on that weekday, trend, periods, used the day before | 21 days, 7 each side, 14 session days; 10 points | `sameDay` |
| `training.day.effort` | `effort` | Among days with a session done, whether the habit is used on more of the days whose effort is above the person's median | Day with a session done and an effort | As above | 21 such days, 7 each side; 10 points | `sameDay` |
| `training.after.effort` | `effort` | The effort of the next day's session after a day with the habit, against after a day without (`whatFollows`) | Day with a session and an effort the next day | What `whatFollows` holds, and effort's usual on its weekday | 14 days with a value, 7 each side; 1 point of Borg, raised to half the SD of the person's efforts | `afterHabit` |
| `weight.day.trend` | `trend` | Whether the habit is used on more of the days when the weight trend (`weightTrend`, weigh-ins only) is higher than 7 days before | Day with a trend and one 7 days before | The habit's usual on that weekday, trend, periods, used the day before | 21 days, 7 each side, 14 weigh-ins; 10 points | `sameDay` |
| `weight.after.scale` | `scale` | The next morning's weigh-in less the trend before it, after a day with the habit, against after a day without (`whatFollows`) | Day with a weigh-in the next day | What `whatFollows` holds | 14 days with a value, 7 each side; 0.2 kg, raised to half the SD of the person's weigh-ins about their trend | `afterHabit` |

- The page's family already judges `trainMissed` (the share of a day's sessions skipped or cut short) after each
  habit. Nothing here repeats it: there is no "session done" outcome.
- `food.day.lastMeal` is the only streams comparison that needs Health. None needs a waking time.
- Weight moves slowly, so `weight.day.trend` lives or dies by rule 3 and the block bootstrap; its null simulation
  uses a random-walk weight.

### 5.3 Urges and check-ins (`urge_links.dart`)

Inputs only. Nothing here predicts an urge, counts urges, or adds an urge to a total. The page's own check-in card
(`check_in_urges.dart`) is unchanged.

| Id | Subject | What is compared | Unit | Held fixed | Least, floor | Direction |
|---|---|---|---|---|---|---|
| `urge.before.day` | `noted` | Whether the habit is used on more of the days after a day with an urge for it noted | Day d of the habit's span from its first noted urge on | The habit's usual on d's weekday, trend, periods, whether it was used on d - 1 | 21 days, 7 each side, 14 days with an urge; 10 points | `beforeHabit` |
| `urge.entry.amount` | `entry` | The habit's day total on days whose first entry with an urge was above the person's median, against the other days with an urge on an entry | Day with an entry of the habit carrying an urge | The habit's usual total on that weekday, trend, periods, the day before's total | 21 days, 7 each side; 20% of the other days' mean total, on both `effect` and `shown` | `sameDay` |
| `checkIn.before.use` | `checkIn` | Whether the habit is used later on more of the days whose check-ins before its usual first use ran above the person's median | Day with a check-in answered before T, the habit's median first-use time over its span, and no use of the habit before T | The habit's usual on that weekday, trend, periods, used the day before | 21 days, 7 each side; 10 points | `beforeHabit` |

- An urge whose outcome is `hadOne`, or one followed by an entry of its habit within 30 minutes, is the use itself
  and is not a noted urge for `urge.before.day`.
- `checkIn.before.use` takes the same clock window every day (up to T), so a day with a use and a day without are
  read over the same hours: check-in urges rise through the day, and a window that ended at the use would differ for
  that alone. The response is a use at or after T. T is rounded to five minutes, since the card states it.
- `urge.entry.amount` reads the day's first entry with an urge, not the mean of its entries: a mean of more entries
  sits nearer the person's average, so which side of the median a day fell on depended on its entry count, which is
  the total being compared (7.8% of p-values under 0.05 with no link, 16.5% with a lopsided urge;
  `stage-2-urges.md` section 1).
- `urge.before.day`'s rows start the day after the first noted urge, and it needs 14 rows that follow a noted urge.

## 6. The run without Health values

`insightsRunsOnJournalAlone`: with the Mood switch on, an iPhone where Health is not connected, not available, or
connected with nothing to read still runs the engine, on no Health values. A locked phone and a failed read keep
their messages (they pass), and macOS is unchanged. With the switch off none of this happens and the journal is not
read without Health values, as before.

In such a run the page's family makes only the comparisons that rest on the journal and its other sources: habits
following habits, a habit rising as another falls, calendar events and calendar days, places, entry triggers, day
tags, the check-in card, and the reminder and training outcomes. Each comparison that rests on Health is left out,
never run on nothing, and `StreamsReport.unavailable` (`needsHealth`) lists it with what it needs; the page shows
the list under "Needs Apple Health" and the trace carries it.

| Comparison (trace stage) | Needs | Without Health |
|---|---|---|
| `dayAfter`: sleep, heart, activity, mindful minutes, State of Mind after each habit | Health's daily values | No Health outcome exists, so none is compared; the reminder and training outcomes still are |
| `hoursAfter` | Heart rate through the day, and a waking time (the night in Health, else steps) | Not planned: no sample is read |
| `beforeUse` | Sleep, HRV and resting heart rate | None of its measures exists |
| `hourBefore` | Heart rate, and a waking time | Not planned |
| `recovery` | Health's daily values | No measure to follow |
| `payoff` | Health's daily values | Runs only on the reminder and training outcomes |
| `shifts` | Health's daily values | Likewise |
| `follows` (habit after habit) | Nothing; with time in bed it also compares "as long after waking" | Runs without that fourth measure, as it does for anyone whose Health holds no nights |
| Cycle phase held fixed | Menstrual flow days | Not held |
| `food.day.lastMeal` (streams) | Sleep onset | Refuses as `needsHealth` |

A report made without Health values is not kept in `last-report` (the file is the last view with them), experiments
stay unavailable (they need a Health measure), and the page says "Running on your journal alone."

## 7. Where it shows

- **The page** (`lib/widgets/link_cards.dart`): a section "Mood, food, training and urges" after "What sets it off",
  only while the switch is on. One card per finding, largest first by `Link.size` (floors), in the style of the
  check-in card: the habit, the headline, the detail, and the echo line. "What isn’t shown, and why" opens
  `InsightsStreamsPage`: one line per refused link, and what a run without Health left out. Colours come from the
  theme; a habit's pip is its own colour.
- **The trace** (`insightsTraceJson`, key `streams`, present only when the run had streams): the family's own
  false-discovery step (q, how many it judged, per test, the line, how many it kept), every link with its gates
  (`Link.checks`), estimate, interval, p-value, floor, size and verdict, and `unavailable`. Coverage gains each
  stream's count and days, the stages each test's time (`streams.<id>`). The console's `insights_families` table
  lists the links as family `streams`. A Full bundle's `full.insights` carries the streams the engine read
  (`engineInputsFormat` 2: times and figures only), so the Mac replays the family too.

## 8. Who owns what

| Piece | Owns | Never edits |
|---|---|---|
| The contract (done) | `lib/insights/links/link.dart`, `link_streams.dart`, `streams_from.dart`, `link_family.dart`, `link_copy.dart`, `link_week.dart`, `lib/providers/insights_streams_provider.dart`, `lib/widgets/link_cards.dart`, the changes to `insights_report.dart`, `report_codec.dart`, `insights_trace.dart`, `insights_provider.dart`, `insights_session.dart`, `insights_capture.dart`, `insights_page.dart`; `test/insights/links/synthetic_person.dart`, `planted.dart`, `link_family_test.dart`, `link_family_null_test.dart`, `streams_off_test.dart`, `link_leaks_test.dart`, `link_cards_render_test.dart`; this file | |
| Mood | `lib/insights/links/mood_links.dart` and new `lib/insights/links/mood_*.dart`; `test/insights/links/mood_*`; `docs/design/mood/stage-2-mood.md` | Everything above |
| Food, training and weight | `lib/insights/links/body_links.dart` and new `lib/insights/links/body_*.dart`; `test/insights/links/body_*`; `docs/design/mood/stage-2-body.md` | Everything above |
| Urges and check-ins | `lib/insights/links/urge_links.dart` and new `lib/insights/links/urge_*.dart`; `test/insights/links/urge_*`; `docs/design/mood/stage-2-urges.md` | Everything above |

A piece that needs something the contract lacks says what in its own departures file, and does without it in its
own files; it does not change a shared file.

## 9. The pieces together

Measured on 2026-12-16 with all eighteen comparisons registered, by the loop of
`test/insights/links/link_family_null_test.dart` (seed 42, made-up people with no link and no Health values, so
`food.day.lastMeal` refuses), as the family stands after the independent check below:

| People | P-values | Under 0.05 | Cards | People shown any card |
|---|---|---|---|---|
| 200 | 7,400 | 4.3% | 22 | 10.0% |
| 400 (the test as committed) | 14,800 | 4.3% | 40 | 8.8% |
| 1,000 (`--dart-define=FAMILY_NULL_PEOPLE=1000`) | 36,999 | 4.2% | 82 | 7.2% |

On the 1,000 the cards came from seventeen comparisons, none with more than twelve (`mood.before.moment` 12,
`mood.after.use` 10, `food.day.caffeine` and `checkIn.before.use` 7). The line is Benjamini-Hochberg's own rate, so
with every comparison at its nominal rate about one person in ten less what the floors remove is the expected
reading, and at 200 people the share has a standard error of 0.02: a run on changed code can land either side of
0.10 by chance. It did: the first 200 of these people read 10.0% once the day-after mood comparisons were read from
before the habit (8.0% before that, and 9.0% as the pieces first landed), so the committed test now runs 400, where
one person either way no longer decides it; the bound is the same. Read the 1,000-person figure before concluding
a comparison is at fault, and then fix the comparison (its design, never the bound or the line). The same file
checks no two tests share an id.

`mood.at.entry` is hidden from the page for now (Jack, 2026-12-16), until its model corrects for prompts left
unanswered: it stays registered and judged, so the figures above and every other comparison's false-discovery line
are as they were, and it is listed in `hiddenLinkTests` (`link_family.dart`), which `StreamsView` skips for cards and
for what is not shown. Taking it out of the family instead would have moved every other comparison's line.

`test/insights/links/link_cards_render_test.dart` draws the page from a made-up person with a link planted for each
piece, through these comparisons, to PNGs.

### The independent check (2026-12-16)

Someone who built none of it ran every comparison on a harsher made-up person than `syntheticPerson`: slow parts of
mood, urge, appetite and weight that carry over at 0.9 a day, Wine and Snack in spells of two to three weeks, a
weekend twice as strong, and days that go missing for a reason (check-ins answered less when low and on weekdays,
meals logged less on Wine's days, the scale skipped the morning after). 400 people of 180 days a case, no link
anywhere unless one is named. That person and the runner that prints these figures are on the branch
`archive/mood-stage-2-audit` (`test/insights/links/harsh_person.dart`), kept out of `master` because nothing there
asserts.

Fixed. The first, third and fourth each have a guard in `mood_after_test.dart` that fails without the fix; the
others are held by the null simulations beside each comparison:

| What | Before | After |
|---|---|---|
| **The other direction read as "the day after".** A low day makes Wine likelier that day and nothing follows Wine. `mood.after.use` showed Wine a pleasantness card. | 5.0% of people (on `syntheticPerson` with `lowDaysBringWine`: 9.7%), more often than `mood.before.day`, the true direction, showed one (1.3%) | 0.5% (1.3%). Planted 0.3 less pleasant the day after Wine is still found for 83% (88% before) |
| **`mood.after.use` on slow moods and spells**, no link | 9.9% (energy) and 9.1% (pleasantness) of p-values under 0.05 | 6.4% and 4.9% |
| **Mornings unanswered after Wine** (8 in 10 prompts before 13:00), no link. The day's plain mean read as less energy | Mean difference -0.05, a third of the floor; 11% to 15% under 0.05; a card to 1.3% to 2.3% | +0.005; 5.6%; 1.0%, where no link and every prompt answered alike gives 0.7% |
| **A lift on the habit's own day, gone by the next** (0.3 from the first use on). The check's own first fix held the whole of the habit's day, and a habit used at 10:00 then read as a fall the day after | Mean difference -0.05, 10.2% under 0.05, a card to 1.3% | Both days read from before the habit: an evening habit +0.002 and no card in 400; the 10:00 habit mostly has no check-in before it and refuses |
| **`mood.before.moment` with a prompt an hour** on slow moods and spells, no link | 10.0% and 10.6% under 0.05 | 8.3% and 9.0% (left open below) |

The fixes: `moodThatDay` held in the two day-after comparisons, both of their days read from before the habit
(`moodBeforeHabit`, with the floor that series' own spread when it is the larger), the time of day taken out of
every log at a drawn moment (`drawnMoods`), and `scoreWidening` in `judgeMoodColumn`. The whole family on the harsher person showed any card to 12.3% of 400 before, and 9.8% with
the day held and the wider error in (the body and urge comparisons as they were); the mood comparisons alone, as
they now stand, show one to 7.3%.

Checked and found sound:
- **The switch off is `master`.** The report through its codec and the trace of six made-up journals (five findings
  between them, with check-ins and day tags) were byte for byte the same on `master` (`d0120e2d`) and here with no
  streams. With the switch on and all eighteen comparisons run for real (41 p-values, cards among them), the page's
  report and the trace's false-discovery step, comparisons, families and experiments were the same to the byte;
  `streams_off_test.dart` now holds that against the registered comparisons, not only the planted one.
- **The other directions.** Planted 0.3 less pleasant the day after Wine: `mood.before.day` showed Wine a card to
  0.5% and `mood.before.moment` to 0.7%. A lift after the day's first glass only: `mood.before.day` none in 400,
  while `mood.at.entry` finds it (49%).
- **The phone in hand for the first glass** (the item this section left open as unmeasured). With such answers 0.3
  more pleasant than any other moment and six in ten unanswered prompts answered that way, `mood.before.moment`'s
  mean difference for Wine moved by 0.02 at three prompts a day and 0.02 at one an hour (about a seventh of the
  floor), and its cards from 1.3% to 1.5% of people. Small: a prompt has to land in the hour before the glass.
- Nothing throws on 400 thin, lopsided or caught-up journals of 1 to 120 days, and no figure is NaN.
- By reading the code, not by running it (the test harness stands in for the reads): each stream is one `get` a
  collection per open by a query shape with an index already (`firestore.indexes.json`: owner and `createdAt`
  descending for `moods`, `urges`, `meals`, `trainingSessions`), nothing new is kept on the device, and nothing
  outside the page, the trace, the codec and the Full bundle's engine inputs reads a link or a stream.
- One difference from `master` with the switch off: `last-report` went from format 8 to 9 (it can now hold links),
  so the first cold open after the update shows the loading state once where it would have shown the kept view.

Left open:
- **`mood.at.entry` compares two ways of answering.** Its other side is check-ins, which a person may answer less
  when low; a feeling on an entry is logged with the entry whatever the mood. With check-ins answered half as often
  one standard deviation low, and no link, Wine's entries read 0.05 less pleasant than check-ins (a third of the
  floor), 11% to 12% of its p-values fell under 0.05 and it showed a card to 12% of people judged alone, the line
  being 10%. A feeling added to an entry only when it is a good one moves it the other way by 0.12. Neither can be
  held fixed without the prompts that went unanswered, which stage 2 does not keep. Its words say only how the
  person feels as they log; whether it stays on the page before then is Jack's call.
- **`weight.day.trend` against a habit that comes in spells of weeks**: 8.3% of p-values under 0.05 (1,200) and a
  card to 12% of people judged alone, where no spell gives 5.1%. A wider reach for `scoreWidening` (28 days), blocks
  of 28 days in the bootstrap and the week before's use held fixed each left it at 8.3% to 8.7%, so none was kept.
  The share falls with the number of times the trend turns (17% under 12 turns, 7% from 16), which points at weeks
  as the unit, not days. Untried.
- **A habit that starts the day has no day-after mood comparison.** With every check-in after the first coffee
  there is no mood before it to hold or to read, and both comparisons refuse with their count. What would give it
  one (the evening before as the day held, with what that lets in) is untried.
- **The day-after comparisons need a check-in before the habit on two days running.** At three prompts a day that
  is most days; at one a day, six in ten answered, about a third of them, and their power there is unmeasured.
- **`mood.before.moment` with a prompt an hour** stays at 8% to 9% under 0.05 on slow moods and spells (5% at three
  prompts a day). Holding the day before's mood would bring it down and would also take away a low spell that runs
  into a use, which is what the comparison is for.
- That no moment after a use that day stands for "that hour otherwise" rests on argument, not measurement.
- The comparisons that hold the week as one column shrink a weekly habit's difference a little. Measured for
  `food.after.energy` only (273 of a planted 300 kcal for Wine); for the other day-after comparisons,
  `urge.before.day` and `checkIn.before.use` it is inferred from the same arithmetic, not measured. It errs towards
  nothing. A second condition, the habit's usual on the weekday before, is the likely remedy and is untried.
- Food and a habit are both what the person wrote down. A day logged with more care has more of each, and no
  comparison of `food.day.*` can tell that from the two going together.
- The simulations are the larger part of the family's test time (section 4 says why each exists).
