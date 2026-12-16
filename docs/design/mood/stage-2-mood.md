# Stage 2, mood: where the build departs from the contract

`stage-2.md` is the contract. This file is the mood piece's alone: each place its comparisons differ from
section 5 of the contract, with the reason and the measurement behind it, and the figures its null and power
simulations gave.

The code is `lib/insights/links/mood_links.dart` (the list), `mood_base.dart` (the day's mood, its floor, the fit of
one column over days), `mood_after.dart`, `mood_before_day.dart`, `mood_moments.dart` and `mood_copy.dart` (the
words). The simulations are `test/insights/links/mood_*_test.dart`, on `syntheticPerson`.

## 1. What is built as the contract has it

- `mood.after.use` and `mood.after.amount`: `whatFollows` and `doseFollows` on an `OutcomeSeries` made inside the
  call (metric ids `wheel.valence` and `wheel.energy`, never in `InsightsInput.outcomes`), with `usualOnWeekday` as a
  condition and `mustHold: {weekdayConditionId}`. Both echo Health's `moodValence` for `valence`.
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
    day's first use, and the moment is the last such log; for `mood.at.entry`, a day with an `entry` log of the habit,
    and the moment is the day's first.
  - On the other side: a day of the habit's span with a log at a drawn moment that has none of the habit yet that
    day and none in the 3 hours after it, within 90 minutes on the clock of a log on the habit's side on a day
    within 14 days either way. The moment is the one nearest on the clock to such a log.
- **The column judged** is which side the day is on. The response is the moment's pleasantness or energy.
- **Held fixed:** the moment's clock time, the mood's usual on that weekday, the habit's usual on that weekday,
  whether the habit was used the day before, a trend and a level per period.
- **Least:** 14 days on the habit's side (the contract's 14), 7 on the other, 10 residual days, and the column
  varying within enough periods of a span of several.
- A day whose times were caught up later gives no moment on either side: when its uses came is not known.

Three choices inside that, each with its reason:

- **No moment after a use that day counts as "that hour otherwise".** The contract excludes only a moment with a use
  in the 3 hours after it. A check-in an hour after a glass would then stand for an evening without one, and a
  feeling the habit itself brings would read as the mood before it. Both sides are now moments with no use yet that
  day; they differ in whether one follows within 3 hours. The made-up person cannot show this (nothing there follows
  a use), so it rests on the argument, not a measurement.
- **One moment a day on each side, not the day's mean.** With a prompt an hour, a day's mean over several logs is
  steadier than an entry's single log, and the side with fewer logs a day is the noisier one, which a fit giving
  every day the same weight reads as a difference too often. `mood.at.entry` with day means, a prompt an hour, 1,000
  people: 6.4% (pleasantness) and 6.7% (energy) under 0.05. With one moment a day, the same people: 5.4% and 5.2%.
- **The day before's use is held.** Use comes in runs and mood carries over from day to day; the contract's other
  same-day comparisons hold it for the same reason.

`mood.at.entry` reads the day's first entry log because the later ones come after more of the habit. Its words still
say only how the person feels as they log it.

## 3. Departure: the bounds the simulations assert

- The share of p-values under 0.05 is asserted under 0.07, the bound `link_family_null_test.dart` puts on the same
  share, not 0.06. On 2,000 to 4,000 p-values a share of exactly 0.05 can measure close to 0.06, and a bound on the
  measurement's own edge could fail on another machine over the last digit of a logarithm. Every measured share
  below is at or under 0.06.
- The share of people shown a card is asserted at 0.10 flat for the three day comparisons, which measure under 0.02.
  For the two moment comparisons it is asserted at 0.10 plus twice the sampling error of a share on that many
  people (`cardLine`). Judged alone, a comparison whose p-values are exact and whose findings all clear the floor is
  shown to one person in ten: Benjamini-Hochberg at 0.10 over one person's four links rejects for one in ten, the
  line itself. The moment comparisons are near that, since on their few days a difference clear of its noise is
  mostly over the floor already. Their shares scatter around the line, and one case below reads 10.7% on 600 people.
  Judged with the rest of the piece, as the page judges them, the share of people shown any card is 4% (section 5).

## 4. Figures: no link

Every card is false. "Under 0.05" is the share of the comparison's p-values; "a card" is the share of people the
comparison shows one when its links are judged alone. Seeds were fixed before the first run.

| Comparison | Case | People | P-values | Under 0.05 | A card |
|---|---|---|---|---|---|
| `mood.after.use` | The made-up person | 500 | 2,000 | 4.4% | 0.8% |
| | A stronger week (Friday and Saturday another 0.3 up, both subjects) | 500 | 2,000 | 4.3% | 0.4% |
| `mood.after.amount` | The made-up person | 500 | 2,000 | 4.1% | 1.2% |
| | A stronger week | 500 | 2,000 | 3.9% | 0.4% |
| `mood.before.day` | The made-up person | 600 | 2,400 | 5.0% | 0.8% |
| | A stronger week | 600 | 2,400 | 4.9% | 0.2% |
| `mood.before.moment` | The made-up person, three prompts a day | 600 | 2,400 | 5.1% | 10.7% |
| | A prompt an hour | 1,000 | 4,000 | 6.0% | 7.3% |
| | A prompt an hour and a steeper day (another 0.6 down from 09:00 to 21:00, both subjects) | 600 | 2,400 | 6.0% | 7.5% |
| `mood.at.entry` | The made-up person, three prompts a day | 1,000 | 2,000 | 5.1% | 7.2% |
| | A prompt an hour | 1,000 | 2,000 | 5.1% | 8.0% |
| | A prompt an hour and a steeper day | 1,000 | 2,000 | 5.3% | 7.5% |

The week is the confound of the day comparisons, the time of day (with Wine in the evening and energy falling
through the day) that of the moment comparisons, and the made-up person carries both.

`mood.before.moment` with a prompt an hour is the highest. A separate run of that case on 2,000 other people (8,000
p-values) gave 5.5%: pleasantness 5.0%, energy 5.8%. No cause was found for the excess in energy; it is recorded
here as measured.

## 5. Figures: a planted link

Each on Wine and pleasantness, judged among all five mood comparisons as the page judges them. The floor is 0.14 to
0.18 on the made-up person, so 0.3 is about two floors.

| Comparison | Planted | People | Found |
|---|---|---|---|
| `mood.after.use` | 0.3 less pleasant the day after Wine | 200 | 98.5% |
| `mood.after.amount` | 0.1 less pleasant for each glass the day before | 150 | 23% |
| | 0.2 less pleasant for each glass | 150 | 77% |
| `mood.before.day` | 0.3 less pleasant the day before a day with Wine | 200 | 100% |
| `mood.before.moment` | 0.3 less pleasant in the 3 hours before the first glass, three prompts a day | 150 | 81% |
| | The same, a prompt an hour | 150 | 100% |
| `mood.at.entry` | 0.3 more pleasant on Wine's entries, three prompts a day | 200 | 77.5% |

Wine's days differ by a glass or two between a lighter and a heavier one, so 0.1 a glass sits at the floor and is
mostly refused as too small.

On the made-up person `mood.before.moment` has its days at three prompts a day, six in ten answered, over 180 days.
With fewer prompts or fewer days it refuses with its count, as the contract expects.

**The piece whole.** The loop of `link_family_null_test.dart` with only this piece registered (200 people, 3,600
p-values; run by hand to read the figures, which the test prints only when it fails): 5.0% under 0.05, and 8 people
(4%) shown any card, 10 cards in all (`mood.before.moment` 5, `mood.at.entry` 2, `mood.after.use` 2,
`mood.before.day` 1).

## 6. What the contract still says

`stage-2.md` section 5.1 describes the two moment comparisons as matched differences on an intercept. Section 2
above is what is built; that file belongs to the contract and was not edited here.
