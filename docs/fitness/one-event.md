# One event, logged once

Something eaten or drunk is told to Penchant once, from the tracker or the coach, and counts everywhere (Jack,
2026-12-10; the drawn screens: `docs/pitch/round-26/index.html`). An extension of `coach-food-photos.md`; what it does
not change stands.

**The rule.** A count lives on the tracker's entry (`activities`). Figures live in the food log (`meals`). A meal's item
names the entries it counts as. Neither holds the other's number, so nothing can be counted twice. The entry gains no
field and its shape does not change.

## What is stored (all sealed)

- **A saved food** gains `counts?: {size, habits: [{habit, amount}]}`: `size` of the food, in its unit, is `amount` of
  each habit (a habit's document id; 1 to 4 of them). `{size: 500, habits: [{energy, 1}, {junk, 1}]}`. An empty `habits`
  means asked, and it counts as none.
- **A meal's item** gains `counts?: [{habit, amount, entry}]`, `entry` the activity's id, and `guess?: true` while its
  figures are only the habit's usual food and nobody has said so. An empty `counts` means asked on the chat row, and it
  counts as none.
- **A meal** gains `via?`: `"tap"` when a tap in the tracker made it, `"food"` when it was picked from the Log button;
  absent, the person told the coach. A tap's meal has the entry's id and the `createdAt` the entry had when the meal was
  made, so two devices finishing one tap write the same document; the rules let `createdAt` never change after that, so a
  moved entry moves only the sealed `day` and `time`. Its `at` is when the entry was written (`writtenAt`), not the time it
  is for. With no items it means "settled: no food".
- **An entry** made from food says so in `loggedVia`: `coach` or `food`, two new names an older build reads as absent.
- **`coachState`** (`coachStateVersion` 4) gains `usuals: {<habit>: {food, amount, unit, at}}` and `unshared: [<habit>]`,
  the habits whose taps the coach may not see. A habit not in it is shared: Jack chose on from the start.

Reading an entry's food is the other way round: the item naming it, found among the meals the app already follows (the
last 100 days). A named entry that is gone is ignored, as is a habit that is gone or archived: it is given no new entry. A
usual whose food is gone is no usual, until the food is back. A restore re-points `entry`, `habit` and a tap meal's id.

## Amounts

- Eating `x` of a food's unit counts `amount * x / size` of each habit, to 2 decimals, at least 0.01.
- Changing an item by serving or pack scales its counts. Changing it by g or ml does not: a 330 ml can is still one can.
- Changing the entry's amount scales the item, and with it the other entries the item counts as. Changing its time moves a
  tap's meal and its other entries with it, and leaves any other meal alone. Moving a meal moves its entries.
- A tapped entry's own count is what was tapped, whatever the usual's amount comes to; `usuals`' `amount` is for one of it.
- Where the habit has a strength, the entry's own `caffeineMg` or `abv` is set from the item: mg for one of the habit;
  `abv` as pure alcohol (g / 0.789) over the habit's serving, in percent. Outside what those fields take, it is left as it was,
  and a `guess` never replaces a strength the person typed.
  Trends, units, Health and readiness then agree with the food log and need no change.
- A day is the local calendar day on both sides. Insights keeps its 5 am.

## Logging

| From | What happens |
|---|---|
| A tap in the app (tile, fan, sheet, menu, Say it, Catch up) on a habit with a usual | The entry, its meal (`guess`), and an entry for each other habit the food counts as |
| A widget, control, Siri, the Watch, the menu bar | The entry. The rest is completed when the app is next open |
| The coach's `log_meal`, saved food or estimate | The meal, and an entry for each habit an item counts as: by its food's `counts`, else by what it holds (Counting before anyone is asked) |
| Food picked from the Log button, or a meal had again | The meal and its entries, offline too; a meal's items count as their foods do, or as they did then, else by what they hold |
| The coach's `log_habit` | The entry, or the taps it matches; no meal (A habit entry from the coach) |

- **No cost.** Nothing above calls Claude except what the person tells the coach. A tap never does.
- **Completing** runs on open and on resume, for entries of a habit with a usual, made after the usual was set and in the
  last 7 days, that no item names, that have no meal of their id, and that the coach did not log: a `log_habit` entry
  is whole as it is, and never given the usual's food. Another habit's entry made this way has the id
  `<entry id>-<first 8 of the habit's id>`, so it too is written once. An entry with such an id is never completed on its
  own. Entries a coach's or picked meal makes have fresh ids: two items of one meal may count as the same habit.
- **Two devices.** The rules make a second `set` of one id an update, so the last to arrive wins whole. A completion
  arriving late could therefore undo a correction, or bring back a meal whose tap was undone. So a tap that reached this
  device from elsewhere is completed only while the server answers and says it still stands alone; offline, only those
  still waiting to be sent from here. A `guess` left with no entry is taken back on the next open.
- **Offline** everything is written as separate queued writes, entry first. Each is valid alone; a missing one is
  completed later. None needs a transaction except the usual and what a food counts as, which are coach state.
- **Undo**, for the tap's 8 seconds and the coach's 7 days, takes back every document of the event and puts back any it
  replaced. Deleting the entry, its item or the meal does the same, with one Undo. The event is the item: a meal's other
  items stay. The coach's undo record holds the entries beside the meal, and is refused `changed` when one has changed.

## The same thing told twice

Matched on the device, never by Claude. A candidate is an entry of the same habit within 2 hours whose food is missing or
a `guess`; the nearest wins, and it takes the item's count. An item counting two takes two taps of one each. A meal with no
time is now when it is for today, and any tap of its day when it is for an earlier one. An entry that came with a tap's food
goes with that tap: it is never a candidate alone. Picking a food from the Log button matches nothing, as a tap doesn't.

- **Tapped, then told to the coach:** the coach's item takes the entry, and the tap's own meal goes. No new entry. The
  chat row reads "Matched to your 14:10 Energy drink" and offers "It was another", which makes the entry and puts the
  tap's meal back. Words that say it is a further one ("another", "a second") arrive as `another: true` on the item, and
  skip the match. What was matched is
  kept beside the chat row and never sent: it would tell the coach of a tap kept from it.
- **Told, then tapped:** a tap always counts. If the coach logged one within 2 hours that no tap has answered, the bar
  says "Your coach has one at 14:10" and offers "Same one", which takes the tap back.

## A habit entry from the coach

`log_habit` (`train6`; Jack, 2026-12-11, call 1B) logs an entry on one of the person's habits, named as the request's
`habits` names it, with an amount and a day and optional time. Only while "Share habits with your coach" is on: without
it the coach was never told the habits. Food and drink go through `log_meal`, which counts them already; the guide
says so, and a `log_habit` is refused (`counted`) when a meal earlier in the same reply made an entry of that habit that
day.

- **Matched as an item is** (Jack, 2026-12-11, call 3A: keep merging). Unless it is `another`, it takes the taps of
  that habit within 2 hours (or, with no time on an earlier day, of that day) whose food is missing or a guess,
  nearest first, as many as make up its amount, or the nearest alone, which takes its amount. Only taps: an entry the
  coach logged, or a food picked from the Log button made, is never taken. A tap's guessed meal scales with it. No
  tap near, it is an entry of its own, `loggedVia: coach`, at the time told.
- **Taken once.** The taps it took are on its undo record (`took`, even when the count did not change them; `logged`
  holds the entries before and after), and no later `log_habit` takes them again while the record lives (7 days).
- **"It was another"** on its chat row ("Matched to your 23:10 Late nights", "Counted once.") puts each tap back to
  what it was (and with it what came with the tap, its other habit's entry and guessed meal) and gives the coach's
  count an entry of its own at the first tap's time; its record then holds that entry alone and no taps, so Undo
  takes back only it.
- **Undo** puts the taps back, or deletes its own entry; refused `changed` once either has changed since.
- **Told, then tapped**: its entry is the coach's as any is, so a tap within 2 hours gets "Your coach has one".
- A restore re-points `took` and `logged` as it does a meal's undo.
- Its summary ("Logged 2 times of Late nights") names the habit: it is sent back as `applied` only while habits are
  shared.

## Counting before anyone is asked

Logging counts wherever it is done (Jack, 2026-12-11: "logging should count anywhere"). An item whose food has no
`counts`, and an estimate, which has no food, counts at once by what one of it holds, from the coach or the Log button:

- **What fits.** One of a category when one of the item holds 20 mg of caffeine or more, or 1 g of alcohol or more, among
  the person's unarchived, unlocked habits. Where the category has several, the one its name names (a word of both, a
  plural's s aside: "Red wine" is Wine's); where the name names none or several, that category is asked (below), and
  nothing of the item counts until it is answered. Never two of one category. Nothing fits, nothing counts, and a saved
  food is still asked about.
- **How much.** Nobody said how much of it is one, so it counts as drinks are counted: an item given in servings or packs is
  that many, one in g or ml is one, for a 330 ml can, a 500 ml can and a pint are each one drink. A habit's own unit label
  ("units", "mg") is not read: where the habit has a strength, the entry's `abv` or `caffeineMg` comes from the item as
  under Amounts, so its units, grams and milligrams come out right whatever the count, and a strength outside what an entry
  takes leaves it as it was. Habits with no strength count drinks. Thresholds per one are the item's figures over that
  count.
- **Matching** is as for any coach's item (The same thing told twice): such an item takes a tap of its habit within 2
  hours.
- **Changing it.** The entry and its item change as any do (the entry's sheet, Change, delete). A saved food's chat row and
  Change still offer "What does it count as?", whose answer is kept for next time.
- **Habits not loaded** when the item is logged (the list loads with the app, so rarely): nothing counts, and a saved
  food's "What does it count as?" is the way to count it.

## Asked once

A saved food with no `counts` is asked about from the bar, the chat row or Change: what it counts as (the person's
unarchived habits, ticked as above, and the habit tapped), how much of it is one, whether it is the usual for each habit
(on only for the habit that was tapped or, from the coach, the one its name settled, and only when that habit has none;
every other starts off), and whether the coach may see each tap (on). "None of these" is an answer. Never a blocking step:
the log is already made, and counted as above. The tracker's entry sheet and Saved foods change all of it later.

- **The answer counts what was logged.** The meal it was asked from takes it, whenever it is given. The first answer for a
  food also recounts every meal logged in the last 7 days with an item of it, from the coach or the Log button; an older
  one keeps what it counted. A later change of answer changes only the meal it was asked from. An item keeps its entries
  for the habits it still counts as, at the new amount; one it no longer counts as goes, unless it was a tap the item had
  taken, which stays as the person's own.
- **Two of a kind** an item could be (two alcohol habits and a "Cider") are asked on the coach's chat row for that meal:
  "Cider: which does it count as?", a step for each habit and Neither. The answer counts that item alone, beside what else
  it fits; Neither leaves it counting only that, or nothing (`counts: []`). Nothing is kept for next time: a saved food's
  sheet does that.

## What the coach gets

- Nothing at the tap. Its next turn, whatever causes it, carries the meals as before plus `new: ["e<n>"]`: those logged
  since its last message (capability `train4`; without it the request is as it was).
- A tap's item is left out, and out of the totals, when any habit it counts as is in `unshared`; that day then has
  `partial: true`. What the person told the coach is always there.
- An item sent has `tap?: true`, and `caffeineMg?` and `alcoholG?` where it has any: `food.meals` gave kcal and protein
  alone, so the coach could not have known. No habit's name, id or count goes with it: "Share habits with your coach"
  still decides that alone.
- `new` sits in `food`, at most 60, and each is the `e<n>` of a meal in `food.meals`; `partial` sits on `food.today` or
  an entry of `food.days`, whose `totals` may then be `{}`. All of these are refused as a request without both `train3`
  and `train4`, and any other value of a flag than `true` is too.
- A tap's meal holding anything kept back is left out whole. A food picked from the Log button is kept back as a tap is:
  the person did not tell the coach.
- A `fix_meal` that replaces a tap's items keeps its counts and entries, on the item that stands for the tapped food (the
  same name, else the first), scaled as under Amounts. In any other meal an item of the same name keeps its own, and a new
  one counts as its food does, or by what it holds (Counting before anyone is asked).
- `another` is an item's of `log_meal` alone: on `fix_meal`, or as anything but `true`, it is `shape`.
- The server shows the new ones in the brief of every turn but a breach or a live one: the newest 12, a line each (when,
  what, kcal, protein, caffeine and alcohol), and any before them as a count with their totals. They are background: the
  coach speaks of them only where they bear on what it is saying. Nothing new, no line, and the rule is in the lines' own
  title, so no other turn holds a word of it. `partial` is said as "leaves something out" wherever the day is shown or
  totalled, its figures "at least", with the rule beside it: never guessed at, never asked about. Today's total is with
  the lines only where they ask how they are doing: on every turn it had the coach talk of protein when they moved a run
  (`functions/tools/coach-fresh-trial.js`, which to run again after a change to those words).
- A meal the coach was shown is never logged again: told about one, or sent its photo, it corrects that meal (`fix_meal`,
  by its `e<n>`) or says it is in already. The match above is for what it could not see: a tap kept from it, or one that
  landed while it was answering.

## The shared cases

`functions/coach_talk_fixture.json`, `train4`. `foods` and `meals` are the state each of `cases` starts from, at the
fixture's `now`, as in `train3` (there is no photo). Each case is `{name, actions, expect, meals?}` as there; its `counts`
(per meal, per item, `{habit, amount}`) and a stored item's `counts` and `guess` are the device's own. `request` (`caps` and
`food`) laid over the top-level `request` is a whole one the server must take: one day of each kind (`partial` beside
totals, `partial` alone, neither), taps and a told meal, and `new`. The device makes it from `log`, `unshared` and `spoke`,
when the coach last did.
