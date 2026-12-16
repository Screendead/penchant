# Stage 2, food, training and weight: where the build departs from the contract

`stage-2.md` is the contract. This file is the food, training and weight piece's alone: each place its ten
comparisons differ from section 5.2 of the contract, with the reason and the measurement behind it, what the contract
left open and how it was settled, and the figures the null and power simulations gave.

The code is `lib/insights/links/body_links.dart` (the ten comparisons), `body_days.dart` (the streams as days),
`body_judge.dart` (the two designs they share) and `body_words.dart` (the cards). The simulations are
`test/insights/links/body_*_test.dart`.

## 1. Departures

### 1.1 The week is held as a level per weekday, on all seven same-day comparisons

The contract holds "the habit's usual on that weekday", one column. Built instead: a level for each weekday.

Measured with the one column, `training.day.session` on the made-up person gave 5 p-values in 2,000 under 0.05
(0.25%), and found a habit planted on 25 points more of the session days 27.5% of the time. The column is the habit's
own mean on each weekday, so what it leaves of the habit's use averages nothing on every weekday. The feature keeps
its differences between weekdays (sessions are Monday, Wednesday and Friday), and those differences still count in
the feature's spread although they can no longer move with the habit. The difference is shrunk towards nothing by the
share of the feature's spread that lies between weekdays (by arithmetic 63% for sessions done three times in four on
three set days), and its standard error is overstated. By the same arithmetic a feature with no week in it is
untouched.

A level per weekday takes the week out of both sides, so the difference comes from days of the same weekday alone.
With this and 1.2 the same two figures are 3.95% and 50%. It costs up to five more columns, so a comparison on few
days refuses a little sooner ("too few days yet to hold the weekday and month fixed").

One refusal is new with it. Days of the same weekday can only be compared on weekdays that hold both sides, so both
sides must number their least (7, or 14 session days) among those weekdays, else `LinkRefusal.entangled` before
fitting, in the trace as `highDaysApartFromWeekday` and `otherDaysApartFromWeekday`: "too tied to the weekday to tell apart from it yet". Someone who trains
every Monday, Wednesday and Friday without fail has no day to compare. On 90 days 11% of the made-up
people's comparisons are refused this way, since a missed session is the only day that says anything, and none on
180.

### 1.2 The standard error is widened by the larger of two rules

Contract rule 2 widens the standard error by `judgeDays`' rule, which reads how alike a day and the day before are
and assumes the likeness dies away geometrically. `weight.day.trend`'s column holds for a week or two at a time
(a trend is higher than a week before, or not), and a habit that comes and goes over months is alike at a
fortnight's distance by more than that rule allows for. Measured as the contract has it (1,000 people each), its
share of p-values under 0.05 was 5.45% on the plain random-walk weight, 5.37% on 90 days, and 6.26% when the habit
and the weight each drift slowly, apart: over the line.

Built: the widening is the larger of `judgeDays`' and `scoreWidening` (`body_judge.dart`), which reads the
coefficient's own scores (each day's column times its residual) at every gap up to 14 days, weighted down linearly
with the gap (Newey and West 1987). It applies to all seven same-day comparisons. With this and 1.1, on the same
people: 4.45%, 4.52% and 5.21%. The block bootstrap is unchanged.

### 1.3 "Above the person's median", where days tie

A day is on the side stated for when its value is above the median of the days compared (`usualCut`). Where so many
days tie at the median that fewer than 7 lie above it (one coffee with breakfast or none; whole-number efforts), the
tied days are the upper side instead: the cut is the largest value under the median. The made-up person's caffeine
is 80 mg or nothing, and without this the comparison ran or refused on which of the two was commoner. The cut reads
the stream's days alone, never which of them held a use. A card says what the cut was ("over 160 mg", "caffeine in
your meals" when it is 0, "effort 14 or above"), so it is true whichever way the cut fell.

### 1.4 What each "least" counts, and the order of refusals

Before fitting, in this order, each with no p-value: the days compared (21); the stream's own least; the side stated
for (7); the other side (7); a habit used on every one of the days or none (`steady`); the weekday rule of 1.1
(`entangled`); the periods rule (`uneven`); 10 days beyond the model's columns. A refusal for too few carries which
count was short, how many there were and how many are needed (`short`, `have`, `need` in `Link.figures`), because
`linkRefusalReason` can only print the days compared.

| Comparison | Days compared | The stream's own least |
|---|---|---|
| `food.day.caffeine`, `food.day.alcohol` | Days with a meal, in the habit's span | 14 of them with any of it |
| `food.day.energy` | Days with a kcal figure | None beyond the 21 |
| `food.day.lastMeal` | Days with a timed meal and a sleep onset the night after | None beyond the 21 |
| `training.day.session` | Days from the first logged session to the last | 14 days with a session done, which is the side stated for |
| `training.day.effort` | Days with a session done and an effort | None beyond the 21 |
| `weight.day.trend` | Days with a trend and one 7 days before | 14 weigh-ins |
| The three day-after comparisons | What `whatFollows` takes: days of the habit's span with a value the next day | 14 days with a value |

A habit's days are clipped to `LinkContext.from` as well as `through`, as `whatFollows` clips them.

### 1.5 What the contract left open

- **A counted item is left out before the day is counted.** A day whose only food log is the glass that is also an
  entry of the habit is no row for that habit: it would be a row only on days with a use. `food.after.energy` leaves
  out every item counted as any habit.
- **Sessions are dated by the day they were planned for**, as the page's `trainMissed` dates them.
  `SessionMoment.at` is when a session was started or, failing that, when it was logged, and the stream cannot tell
  which.
- **Effort.** `training.day.effort` reads sessions done, as the contract says. `training.after.effort` reads every
  session begun and given an effort, done or cut short: a session cut short because it felt hard is the outcome,
  not a missing value.
- **A day's weight trend** is the trend after its last weigh-in, carried over at most the next 6 days without one.
  With a week or more since a weigh-in the day has no trend.
- **The next morning's weigh-in** is the day's first weigh-in from 05:00 to before 12:00, set against the trend at
  the weigh-in before it (so the weigh-in is no part of what it is set against), when that one is at most 7 days
  older. An evening weigh-in is not read as a morning: it follows that day's food and drink, and with the habit in
  runs that would not be the day after alone. The trend itself reads every weigh-in.
- **`weight.after.scale` holds the weekday** (the scale's usual on its weekday), which the contract left optional,
  and must hold it: a weekend's meals show on Monday's scale whatever the habit.
- **The last meal.** The gap is 720 + onset - the last timed meal's minutes; nights whose onset is outside 0 to
  1,440, or that began before the meal, are left out. "Closer to bed" is a gap under the person's median, by the
  rule of 1.3. Refused as `needsHealth` when the run has no Health values or no night among them. The median gap is
  a Health-derived number, so it is not kept with the link, shown, or written to the trace; the card gives shares
  and counts of days.
- **What a card states.** A same-day card states the two plain shares, so `shown` is their difference and the
  floor reads it too. A day-after card states the difference with the week, the month and the other habits held
  fixed, and no plain means, so `shown` is null and the floor reads `effect` alone.
- **A stream on one weekday.** A day-after finding must hold the weekday (`mustHold`), except when every value of
  the series falls on one weekday (weigh-ins on Mondays only): the column is then constant and cannot join, and the
  week is the same for every day compared, so nothing is left to hold. Without this such a person's findings would
  read "the weekday could not be held fixed on these days yet" for ever.
- **A stream that never varies** (every value the same) refuses as `steady` before fitting: its floor, half its
  standard deviation, would be 0.

## 2. For the contract's owner

Neither of these is changed here, since both sit in shared files.

- **The day-after comparisons shrink a weekly habit's difference a little.** Rule 4 holds the outcome's usual on
  its weekday as one column (`usualOnWeekday`), which is 1.1's arithmetic with the roles swapped: the part of a
  habit's days that the weekday explains is not compared but still counts. Measured: 300 kcal planted the day after
  Wine (four days in five on Fridays and Saturdays, about two in five otherwise) comes out at 273 on average, and is
  found 83% of the time against 85.5% for Snack, which has no week. It errs towards nothing, so no false card comes
  of it. A second condition, the habit's own usual on the weekday before, is the likely remedy (not tried here); the
  same arithmetic applies to the mood piece's day-after comparisons, and to any same-day comparison that holds the
  week as rule 4's one column.
- **The family's line is Benjamini-Hochberg's own rate.** With every comparison at its nominal rate and no link
  anywhere, one step at q = 0.10 shows some card to about one person in ten, less whatever the floors remove. The
  ten comparisons here, judged together, gave 9% on 400 people (`body_family_test.dart`). `link_family_null_test`'s
  bound of 0.10 on 200 people has a standard error of 0.02, so a merged run can fall either side of it by chance
  alone; a comparison is at fault only if its own share under 0.05 is over its line.

## 3. Figures

Measured on `syntheticPerson` (180 days unless said), each comparison run alone. Wine and Snack give a p-value each
per person; Coffee is daily, so every comparison refuses it before fitting. "Under 0.05" and "under 0.005" are
shares of the comparison's p-values (the second is where a family of about twenty comparisons draws its line).
"Card" is the share of people shown a card when the comparison is judged as a family alone; with two p-values a
person that is near twice the share under 0.05 by construction, less what the floor removes.

**No link, as the person is made** (1,000 people, 2,000 p-values each; `food.day.alcohol` 1,000, since Wine is
alcohol and gets no link). The person already carries the week for `training.day.session` (sessions on three set
days, Wine heavier on Fridays) and a random-walk weight.

| Comparison | Under 0.05 | Under 0.005 | Card |
|---|---|---|---|
| `food.day.caffeine` | 4.70% | 0.50% | 8.4% |
| `food.day.alcohol` | 3.80% | 0.30% | 3.6% |
| `food.day.energy` | 4.80% | 0.40% | 8.5% |
| `food.day.lastMeal` | 4.75% | 0.30% | 8.9% |
| `food.after.energy` | 4.30% | 0.65% | 0.8% |
| `training.day.session` | 3.95% | 0.45% | 4.2% |
| `training.day.effort` | 4.50% | 0.50% | 7.6% |
| `training.after.effort` | 4.60% | 0.70% | 4.6% |
| `weight.day.trend` | 4.45% | 0.45% | 8.0% |
| `weight.after.scale` | 3.80% | 0.50% | 1.0% |

**No link, 90 days** (600 people, about 1,200 p-values each; `training.day.session` 1,071, `food.day.alcohol`
599).

| Comparison | Under 0.05 | Under 0.005 | Card |
|---|---|---|---|
| `food.day.caffeine` | 4.83% | 0.25% | 8.8% |
| `food.day.alcohol` | 3.34% | 0.33% | 3.2% |
| `food.day.energy` | 4.25% | 0.50% | 8.2% |
| `food.day.lastMeal` | 4.83% | 0.42% | 8.7% |
| `food.after.energy` | 4.08% | 0.58% | 5.7% |
| `training.day.session` | 3.55% | 0.09% | 5.0% |
| `training.day.effort` | 4.87% | 0.42% | 9.3% |
| `training.after.effort` | 3.84% | 0.17% | 7.0% |
| `weight.day.trend` | 4.45% | 0.84% | 8.0% |
| `weight.after.scale` | 3.58% | 0.50% | 4.7% |

**No link, with the confound most likely to fool it** (1,000 people, 2,000 p-values each).

- Food, the week: breakfast carries two coffees' caffeine on three in five Fridays and Saturdays and one other day in
  seven, dinner on those two days is 400 kcal larger, sleep begins 75 minutes later on those nights, alcohol with
  dinner is commoner then as the person is made, no habit is named as alcohol or caffeine, and Snack is given Wine's
  heavy days. With nothing held fixed, Wine against a day's kcal is under 0.05 for 27% of people.
- Training, the week: Friday's session is done on Saturday instead and Saturday's sessions feel three points
  harder; Snack is given Wine's heavy days. With nothing held fixed, Wine against a harder session is under 0.05 for
  29% of people.
- Weight, slow drifts: Wine and Snack are each logged less at the start than at the end and come and go on a wave
  two to five months long, and the weight climbs, speeding and slowing on a wave of its own.

| Comparison | Under 0.05 | Under 0.005 | Card |
|---|---|---|---|
| `food.day.caffeine` | 3.75% | 0.20% | 3.9% |
| `food.day.alcohol` | 3.55% | 0.30% | 4.4% |
| `food.day.energy` | 4.25% | 0.40% | 4.7% |
| `food.day.lastMeal` | 4.65% | 0.65% | 5.1% |
| `food.after.energy` | 4.40% | 0.25% | 0.3% |
| `training.day.session` | 3.60% | 0.40% | 4.1% |
| `training.day.effort` | 4.92% | 0.50% | 6.5% |
| `training.after.effort` | 4.15% | 0.50% | 3.6% |
| `weight.day.trend` | 5.21% | 0.35% | 7.6% |
| `weight.after.scale` | 4.25% | 0.65% | 1.2% |

Every share under 0.005 is within sampling error of 0.5% (two standard errors are 0.3 points at 2,000 p-values, 0.4 at
1,200); the largest is `weight.day.trend` on 90 days, 10 of 1,192.

**The ten together**, judged as one family, with nights from Apple Health so that all ten run (400 people, 7,600
p-values): 4.75% of them under 0.05, 41 cards, and 9.0% of people shown one.

**Power** (200 people each, planted through Snack, a coin's days, unless said).

| Comparison | Planted | Found |
|---|---|---|
| `food.day.caffeine` | Snack on 75% of the days with caffeine above usual, 50% of the others | 82.5% |
| `food.day.alcohol` | The same, days with alcohol with a meal | 78% |
| `food.day.energy` | The same, days above the usual kcal | 87% |
| `food.day.lastMeal` | The same, days with the last meal closer to bed | 85% |
| `food.after.energy` | 300 kcal more the day after (the floor is about 200) | 85.5%; through Wine 83% |
| `training.day.session` | Snack on 75% of the days with a session done, 50% of the others | 50% |
| `training.day.effort` | Snack on 75% of the days trained harder than usual | 38.5% on 180 days (about 58 sessions), 71.5% on 360 |
| `training.after.effort` | A session two points harder the day after (the floor is 1) | 98.5% |
| `weight.day.trend` | Snack on 75% of the days the trend is higher than a week before | 85.5% |
| `weight.after.scale` | 0.4 kg more on the scale the morning after (the floor is a little over 0.2) | 97% |

`training.day.session` is found half the time because, with sessions on set weekdays, the days that can be compared
are those sessions kept against those missed: about 58 against 19 in six months. `training.day.effort` rests on
session days alone, so it needs the better part of a year.
