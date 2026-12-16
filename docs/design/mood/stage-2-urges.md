# Stage 2, urges and check-ins: where the build departs from the contract

`stage-2.md` is the contract. This file is the urges and check-ins piece's alone: each place its comparisons differ from
section 5 of the contract, with the reason and the measurement behind it, and the figures its null and power
simulations gave.

The three comparisons of section 5.3 are built (`lib/insights/links/urge_before_day.dart`, `urge_entry_amount.dart`,
`urge_check_in.dart`; the judgement they share is `urge_rows.dart`). In each the urge or check-in is the column judged
and the habit's use or amount the response; nothing predicts an urge, counts urges or adds one to a total.

## 1. Departures

### `urge.entry.amount` reads the day's first urge, not the mean of its entries

The contract compares days whose mean urge at the habit's entries is above the person's median. Built that way, it
found links that were not there. A mean of more entries sits closer to the person's average, so which side of the
median a day falls depends on how many entries it has, and the number of entries is the day's total, the response.
Two forms of the same tie:

- **Ties.** With whole-number urges a mean of two or four entries can land exactly on a median that a mean of one or
  three cannot, and a tie is "not above". By the arithmetic, not a measurement: the made-up person's entry urges are
  uniform on 2 to 5, so where the median is 3.5 a one-glass day is above it with chance 1/2 and a two-glass day with
  chance 3/8.
- **A lopsided urge.** For someone whose urge is usually low and now and then high, a day of several entries is far
  likelier to hold one high urge, and so a mean above the median.

Measured on 1000 made-up people with no link. The design as the contract has it is commit `5ec64372`, measured by
that commit's tests; the first row is the same 1000 people in both columns, the other two the same change on
different draws.

| Null | As the contract has it: under 5%, people with a card | First urge of the day: under 5%, people with a card |
|---|---|---|
| The made-up person as it is | 7.8%, 4.8% | 5.3%, 3.1% |
| A point more urge on Fridays and Saturdays, Wine's heavy days | 6.8%, 4.7% | 5.8%, 3.1% |
| An urge of 1 at 55% of entries, up to 5 at 5%, the same whatever the day holds | 16.5%, 13.7% | 3.7%, 2.3% |

So the day is read by one entry's urge, the earliest entry that carries one: one draw, whatever the day goes on to
hold. The rows, the response, what is held fixed and the floor are the contract's. The card says which urge it read
("the urge at the first Wine entry"). A day holding a caught-up entry has no known first entry and is left out.
`direction` stays `sameDay`.

The table in section 5.3 of the contract still says "mean urge at its entries"; it is not this piece's file to change.

### Smaller readings of the contract

- **`urge.before.day`, the first row.** The contract's rows run "from its first noted urge on". The column judged is
  an urge on d - 1, so the first row is the day after the first noted urge: the day of it has a d - 1 from before the
  person noted any.
- **`urge.before.day`, "14 days with an urge".** Read as 14 rows that follow a day with a noted urge, the count the
  comparison rests on, not 14 days with one anywhere in the stream.
- **A noted urge and caught-up entries.** An entry made in Say it for an earlier day has a guessed time, so it never
  turns an urge into a use by the 30-minute rule.
- **`checkIn.before.use`, T.** The median first-use time is rounded to five minutes, because the card states it and
  the window read must be the one stated. A check-in after midnight counts on the evening before, on a clock that
  runs on past 24:00 as a day's first use does, so it is never "before T" of the day it was answered on.
- **`checkIn.before.use`, the median that splits the days** is taken over every day of the habit's span with a
  drawn check-in before T, whatever the habit did that day, not over the rows alone: which days count as "higher" then
  never depends on which days held an early use.
- **`checkIn.before.use`, "the habit's usual on that weekday"** is the usual of the response itself: how often the
  habit is used at or after T on that weekday, among the days of its span with no earlier use.
- **`checkIn.before.use`, days with a caught-up entry** are left out: whether the use came before T is not known.
- **Refusals.** A response with no spread (used on every row or none, or one total every day) is `steady`, without a
  p-value. A model that cannot be solved is `entangled`.

## 2. What the contract lacks

- `LinkNames` carries the locale but not the device's 24-hour switch, so `checkIn.before.use` writes T as the locale
  writes a time (`DateFormat.jm`), where the entry sheets follow the device's setting. The two can differ on a phone
  set to 24 hours in a 12-hour region.

## 3. Figures

Measured on 2026-12-16 with `flutter test test/insights/links/urge_*_test.dart` (each file under half a minute).
Every null is 1000 made-up people of 180 days from `synthetic_person.dart`, which holds no link between a habit and a
stream. A null's variant changes the same 1000 people (one seed, the change drawn from its own generator), so its
difference from the plain run is what was changed. "Under 5%" is the share of the comparison's p-values under 0.05;
"with a card" is the share of people shown a card once the comparison's links are judged as a family of their own.
Nothing was tuned to these; the one design that went over the line was changed (section 1).

### Null

| Comparison | What the people carry | Comparisons made | Under 5% | With a card |
|---|---|---|---|---|
| `urge.before.day` | As made: urges commoner at weekends, Wine heavier then and in runs, a fifth of a Wine day's urges marked Had one | 1000 | 5.0% | 4.5% |
| | Urges kept mostly for Fridays and Saturdays (60% of the others dropped) | 996 | 4.4% | 3.8% |
| | Urges noted mostly on days with Wine (70% of the others dropped) | 995 | 5.0% | 3.6% |
| `urge.entry.amount` | As made | 1000 | 5.3% | 3.1% |
| | A point more urge on Fridays and Saturdays | 997 | 5.8% | 3.1% |
| | A lopsided urge, the same whatever the day holds | 1000 | 3.7% | 2.3% |
| `checkIn.before.use` | As made: check-in urges rise through the day and at weekends and carry over from the day before; some prompts answered hours late at the evening's first glass | 1998 (Wine and Snack) | 4.6% | 6.8% |
| | A prompt from the hour before the first glass answered at the glass, on 60% of Wine days, at 3 to 5 | 1994 | 4.4% | 6.3% |

- The second `urge.entry.amount` row is the highest here. Run once more on 4000 other people it gave 5.7% under 5%
  against 5.3% without the change, and cards for 2.7% against 3.1%. The likely reason, not measured: Wine's totals
  spread more on the heavy weekdays, where this variant also puts the stronger urges, and least squares assumes one
  spread.
- `checkIn.before.use` makes two comparisons a person here (Coffee's usual first cup comes before any prompt, so it is
  refused with its count), so its people-with-a-card share is the family step's at two tests.
- An answer made at the first glass cannot be read by `checkIn.before.use` on a day it compares: such a day has no use
  before T, so that answer comes at or after T.
- The three together, as `link_family_null_test.dart` runs them with only this piece registered: 6.0% of its 200
  people shown a card; on 1000 other people, 8.0%, with 4.9% of 3999 p-values under 0.05.

### Power

300 made-up people each; found means a card for Wine in the planted direction after the comparison's own family
step. "Stated difference" is the mean plain difference the cards would state.

| Comparison | What was planted | Stated difference | Found |
|---|---|---|---|
| `urge.before.day` | The day after a noted urge, a day without Wine gains a glass with chance 0.5 | 24 points | 75% |
| | The same with chance 0.8 | 39 points | 100% (299 of 300) |
| `urge.entry.amount` | One more glass on days whose first urge is 4 or 5 | 0.85 drinks | 75% |
| | Two more | 1.7 drinks | 98% |
| `checkIn.before.use` | On 35% of days with Wine, every check-in before 18:00 a point higher | 27 points | 39% |
| | On 80% of them | 50 points | 94% |

`checkIn.before.use` has the fewest days to work with: it reads only days with a prompt answered within the hour and
before T, and drops the days of the habit that start before T, about half of them.

### What counts

`urge_before_day_test.dart` and `urge_check_in_test.dart` hold the rules on hand-made days: an urge marked Had one or
followed by an entry within 30 minutes is not a noted urge, one followed 31 minutes later or preceded by an entry is,
and an urge at 01:00 counts on the evening before; a check-in answered 61 minutes after it was drawn, at or after T,
or after midnight is not read, and a day with a use before T is not compared.
