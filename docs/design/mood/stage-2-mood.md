# Stage 2, mood: where the build departs from the contract

`stage-2.md` is the contract. This file is the mood piece's alone: each place its comparisons differ from
section 5 of the contract, with the reason and the measurement behind it, and the figures its null and power
simulations gave.

The code is `lib/insights/links/mood_links.dart` (the list), `mood_base.dart` (the day's mood, its floor, the fit of
one column over days), `mood_after.dart`, `mood_before_day.dart`, `mood_moments.dart` and `mood_copy.dart` (the
words). The simulations are `test/insights/links/mood_*_test.dart`, on `syntheticPerson`.

## 1. What is built as the contract has it

- `mood.after.use` and `mood.after.amount`: `whatFollows` and `doseFollows` on an `OutcomeSeries` made inside the
  call (metric ids `wheel.valence` and `wheel.energy`, never in `InsightsInput.outcomes`), once a habit, on the
  mood before that habit each day (`moodBeforeHabit`, section 7), with `usualOnWeekday` and that mood on the habit's
  own day (`moodThatDay`) as conditions, both in `mustHold`. Both echo Health's `moodValence` for `valence`.
- `mood.before.day`: rows, response, column and what is held fixed are the contract's. The other habits' columns go
  when they make the model unsolvable (two habits on the same days), as `before_use.dart` does.
- The floor is half the standard deviation of the subject's `moodDays` values. Under 14 such days every comparison
  refuses as `tooFewDays` with no p-value. A subject with the same value every day refuses as `steady`, also
  unfitted: its floor would be 0, which passes anything.
- No comparison reads a `self` or `coach` log, a log about the whole day, or a check-in answered more than an hour
  after it came; only `mood.at.entry` reads an `entry` log (`mood_reads_test.dart`).

## 2. Departure: the two moment comparisons are fitted over days, not as matched differences

The contract has `mood.before.moment` and `mood.at.entry` take each day's log less the mean of its matched logs and
test the mean of those differences against 0 on an intercept. Measured on the made-up person with no link (Wine,
three prompts a day, 60 people, so coarse), the share of p-values under 0.05 was:

| Design | `before.moment` pleasantness | energy | `at.entry` pleasantness | energy |
|---|---|---|---|---|
| As the contract has it | 27% | 8% | 17% | 12% |
| With the mood's usual on its weekday taken off each log, the clock offset to the matches as a column, and no match after a use that day | 15% | 5% | 12% | 12% |
| And each matched day serving one day only | 5% | 2% | 5% | 0% |

Two things fool the design as written:

- **The week.** The match holds the time of day and nothing else. Days with a use lean to Friday and Saturday, when
  mood is higher, and the matched logs come mostly from the other weekdays. Rule 4 of the contract (the week is held
  fixed) has no column here.
- **Shared matches.** One matched log serves every day with a use within 14 days of it, so the day values are not
  separate observations: they lean on the same few logs. That dependence runs flat over four weeks, and `judgeDays`
  looks only at next-door days and week-long blocks.

What is built instead asks the same question and fits it as every other day comparison of the family is fitted
(`judgeMoodColumn`, rules 2 to 5 of the contract):

- **Rows are days, each on one side, each giving one moment.**
  - On the habit's side: for `mood.before.moment`, a day with a log at a drawn moment in the 3 hours before the
    day's first use; for `mood.at.entry`, a day with an `entry` log of the habit. The moment is the day's first such
    log.
  - On the other side: a day of the habit's span with a log at a drawn moment that has none of the habit yet that
    day and none in the 3 hours after it, within 90 minutes on the clock of a log on the habit's side on a day
    within 14 days either way. The moment is the one nearest on the clock to such a log.
- **The column judged** is which side the day is on. The response is the moment's pleasantness or energy.
- **Held fixed:** the moment's clock time, the mood's usual on that weekday, the habit's usual on that weekday,
  whether the habit was used the day before, a trend and a level per period.
- **Least:** 14 days on the habit's side (the contract's 14), 7 on the other, 10 residual days, and the column
  varying within enough periods of a span of several.
- A day whose times were caught up later gives no moment on either side: when its uses came is not known.

Four choices inside that, each with its reason:

- **No moment after a use that day counts as "that hour otherwise".** The contract excludes only a moment with a use
  in the 3 hours after it. A check-in an hour after a glass would then stand for an evening without one, and a
  feeling the habit itself brings would read as the mood before it. Both sides are now moments with no use yet that
  day; they differ in whether one follows within 3 hours. The made-up person cannot show this (nothing there follows
  a use), so it rests on the argument, not a measurement.
- **One moment a day on each side, not the day's mean.** With a prompt an hour, a day's mean over several logs is
  steadier than an entry's single log, and the side with fewer logs a day is the noisier one, which a fit giving
  every day the same weight reads as a difference too often. `mood.at.entry` with day means, a prompt an hour, 1,000
  people: 6.4% (pleasantness) and 6.7% (energy) under 0.05. With one moment a day, the same people: 5.4% and 5.2%.
- **The first log of the day's, not the last.** The later ones sit nearer the use. An entry's later logs come after
  more of the habit. And a prompt drawn within the hour and answered with the phone in hand for the first glass
  passes as a drawn moment (the contract's 60 minutes) and is the last log before that glass: a moment the person
  chose. Taking the first does not favour it; it does not remove it either, when it is the only log in the 3 hours.
  The made-up person's feeling at such a moment is drawn like any other, so no simulation here shows what that
  selection does on a real journal.
- **The day before's use is held.** Use comes in runs and mood carries over from day to day; the contract's other
  same-day comparisons hold it for the same reason.

The words of `mood.at.entry` still say only how the person feels as they log the habit.

## 3. Departure: one bound the simulations assert

The share of p-values under 0.05 is asserted under 0.07, the bound `link_family_null_test.dart` puts on the same
share, not the brief's "about 0.06". On 2,000 to 6,000 p-values a share of exactly 0.05 can measure close to 0.06,
and a bound on the measurement's own edge could fail on another machine over the last digit of a logarithm. Every
share the committed tests measure is under 0.06. The share of people shown a card is asserted at the contract's
0.10.

## 4. Figures: no link

Every card is false. "Under 0.05" is the share of the comparison's p-values; "a card" is the share of people the
comparison shows one when its links are judged alone. These are what the committed tests print, as the code stands
after the independent check (section 7).

| Comparison | Case | People | P-values | Under 0.05 | A card |
|---|---|---|---|---|---|
| `mood.after.use` | The made-up person | 500 | 2,000 | 4.6% | 2.0% |
| | A stronger week (Friday and Saturday another 0.3 up, both subjects) | 500 | 2,000 | 4.9% | 0.4% |
| `mood.after.amount` | The made-up person (Wine alone: Coffee has no check-in before it) | 500 | 1,000 | 4.2% | 0.6% |
| | A stronger week | 500 | 1,000 | 3.6% | 0.4% |
| `mood.before.day` | The made-up person | 600 | 2,400 | 4.5% | 1.3% |
| | A stronger week | 600 | 2,400 | 4.3% | 0.2% |
| `mood.before.moment` | The made-up person, three prompts a day | 1,500 | 6,000 | 4.2% | 7.4% |
| | A prompt an hour | 1,000 | 4,000 | 4.9% | 5.6% |
| | A prompt an hour and a steeper day (another 0.6 down from 09:00 to 21:00, both subjects) | 600 | 2,400 | 4.7% | 6.7% |
| `mood.at.entry` | The made-up person, three prompts a day | 1,000 | 2,000 | 4.4% | 6.9% |
| | A prompt an hour | 1,000 | 2,000 | 4.5% | 7.6% |
| | A prompt an hour and a steeper day | 1,000 | 2,000 | 4.4% | 7.3% |

The week is the confound of the day comparisons, the time of day (with Wine in the evening and energy falling
through the day) that of the moment comparisons, and the made-up person carries both.

**How the moment comparisons' figures were reached**, as measured before the independent check (the two tables
below are that history, not the code as it stands). The seeds were fixed before the first run and never changed.
The people counts of `mood.before.moment` were raised after it, and its design changed twice on what was measured:

| `mood.before.moment` as it stood | Three prompts a day | A prompt an hour | And a steeper day |
|---|---|---|---|
| The last log before the use; 500 people each | 5.3% under 0.05, 9.6% a card | 6.3%, 8.6% | 6.0%, 7.8% |
| With the day before's use held; 600, 1,000 and 600 people | 5.1%, 10.7% | 6.0%, 7.3% | 6.0%, 7.5% |
| With the first log (as built); the same people | 5.2%, 9.0% | 5.8%, 6.4% | 5.9%, 5.7% |

The 10.7% is over the contract's line. Judged alone, a comparison whose p-values are exact and whose findings all
clear the floor is shown to one person in ten, the line itself (Benjamini-Hochberg at 0.10 over one person's four
links rejects for one in ten), and the moment comparisons are close to that case: on their few days a difference
clear of its noise is mostly over the floor already. So the reading was checked on more people before anything was
concluded, with a seed and a count fixed beforehand, on the comparison as built:

| Case | People | P-values | Under 0.05 | Under 0.025 | Under 0.01 | A card |
|---|---|---|---|---|---|---|
| `mood.before.moment`, three prompts a day | 3,000 | 12,000 | 4.9% | 2.5% | 1.1% | 8.6% |
| `mood.before.moment`, a prompt an hour | 2,000 | 8,000 | 5.1% | 2.6% | 1.1% | 6.4% |
| `mood.at.entry`, three prompts a day | 3,000 | 6,000 | 5.3% | 2.8% | 1.2% | 7.4% |

The p-values are near exact down the tail the family's step reads, and the share shown a card is under the line. The
test of the three-prompt case now runs on 1,500 people so that its reading can be told from one in ten.

## 5. Figures: a planted link

Each on Wine and pleasantness, judged among all five mood comparisons as the page judges them. The floor is 0.14 to
0.18 on the made-up person, so 0.3 is about two floors.

| Comparison | Planted | People | Found |
|---|---|---|---|
| `mood.after.use` | 0.3 less pleasant the day after Wine | 200 | 93% |
| `mood.after.amount` | 0.1 less pleasant for each glass the day before | 150 | 24% |
| | 0.2 less pleasant for each glass | 150 | 74% |
| `mood.before.day` | 0.3 less pleasant the day before a day with Wine | 200 | 99.5% |
| `mood.before.moment` | 0.3 less pleasant in the 3 hours before the first glass, three prompts a day | 150 | 78% |
| | The same, a prompt an hour | 150 | 99% |
| `mood.at.entry` | 0.3 more pleasant on Wine's entries, three prompts a day | 200 | 76% |

Wine's days differ by a glass or two between a lighter and a heavier one, so 0.1 a glass sits at the floor and is
mostly refused as too small.

On the made-up person `mood.before.moment` has its days at three prompts a day, six in ten answered, over 180 days.
With fewer prompts or fewer days it refuses with its count, as the contract expects.

**The piece whole**, before the independent check. The loop of `link_family_null_test.dart` with only this piece
registered (200 people, 3,600
p-values; run by hand to read the figures, which the test prints only when it fails): 4.9% under 0.05, and 11 people
(5.5%) shown any card, 13 cards in all (`mood.before.moment` 8, `mood.at.entry` 2, `mood.after.use` 2,
`mood.before.day` 1). When the three pieces land together and that test is over its line, `mood.before.moment` is
the first of this piece's comparisons to look at.

## 6. The contract

`stage-2.md` section 5.1 was brought into line with section 2 above when the pieces landed.

## 7. After the independent check (2026-12-16)

Someone who built none of this ran the comparisons on a harsher made-up person (`stage-2.md` section 9 has the
whole of it). Four things changed here, each measured before and after:

- **The day-after comparisons hold the mood on the habit's own day** (`moodThatDay`, `mood_after.dart`): the
  earlier day's value less its weekday's usual, and a finding that could not hold it is refused as `notHeld`.
  Without it, a person whose low days bring Wine on (and whose mood carries over, with nothing following Wine) was
  shown "the day after Wine, your mood was less pleasant": 9.7% of 300 such people on
  `syntheticPerson(lowDaysBringWine: 0.2)`, 1.3% with it. The mean difference fitted fell from -0.10 to -0.05; what
  is left is the part a day's few logs cannot say about its mood. Less the weekday's usual, because the first
  attempt held the plain value and gave a weekend habit a difference of -0.02 with no link: Saturday's lift is not
  carried into Sunday.
- **Both days are read from before the habit** (`moodBeforeHabit`): the logs at drawn moments before the day's
  first use, or on a day without it before the time its first use usually comes. The first version of the fix above
  held the whole of the habit's day, and a feeling the habit brings that day and that is gone by the next (0.3 more
  pleasant from the first Snack on) then read as 0.045 less pleasant the day after; read this way, 0.005. A habit
  with no check-in before it (a morning coffee) refuses. The part of a day before the habit rests on fewer logs
  than the whole day, so the floor is that series' own half standard deviation when it is the larger, and the
  comparison shows more cards with no link than it did on whole days (2.0% of people judged alone, from 0.6%): on
  fewer logs, a difference clear of its noise is more often over the floor too.
- **The time of day is taken out of every log at a drawn moment** (`drawnMoods`, `link_streams.dart`): each less a
  curve over the clock fitted to all of them. With 8 in 10 prompts before 13:00 unanswered the day after Wine,
  energy the day after read 0.056 lower over 300 people with no link (a third of the floor); with it, 0.003.
- **`judgeMoodColumn` widens by the larger of the neighbours' rule and `scoreWidening`**, as the body's same-day
  comparisons do. On slow moods (0.9 a day) and a habit in spells of weeks, a prompt an hour, `mood.before.moment`
  had 10.0% and 10.6% of p-values under 0.05; with it 8.3% and 9.0%, and at three prompts a day 5.1% and 5.2%.

Three guards in `mood_after_test.dart` fail without the first three. What the check measured and left as it is:
the phone in hand for the first glass (small), `mood.at.entry` against check-ins a person answers less when low
(not small, and not fixable without the unanswered prompts), and `mood.before.moment` at a prompt an hour.
