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
  figures are only the habit's usual food and nobody has said so.
- **A meal** gains `via?: "tap"` when a tap in the tracker made it. Its id is then the entry's id, its `createdAt` the
  entry's, so two devices finishing one tap write the same document. With no items it means "settled: no food".
- **`coachState`** (`coachStateVersion` 4) gains `usuals: {<habit>: {food, amount, unit, at}}` and `unshared: [<habit>]`,
  the habits whose taps the coach may not see. A habit not in it is shared: Jack chose on from the start.

Reading an entry's food is the other way round: the item naming it, found among the meals the app already follows. A
named entry that is gone is ignored, as is a habit that is gone. A restore re-points `entry`, `habit` and a tap meal's id.

## Amounts

- Eating `x` of a food's unit counts `amount * x / size` of each habit, to 2 decimals, at least 0.01.
- Changing an item by serving or pack scales its counts. Changing it by g or ml does not: a 330 ml can is still one can.
- Changing the entry's amount scales the item. Changing its time moves a tap's meal with it, and leaves any other alone.
- Where the habit has a strength, the entry's own `caffeineMg` or `abv` is set from the item: mg for one of the habit;
  `abv` as pure alcohol (g / 0.789) over the habit's serving, in percent. Outside what those fields take, it is left as it was.
  Trends, units, Health and readiness then agree with the food log and need no change.
- A day is the local calendar day on both sides. Insights keeps its 5 am.

## Logging

| From | What happens |
|---|---|
| A tap in the app (tile, fan, sheet, menu, Say it, Catch up) on a habit with a usual | The entry, its meal (`guess`), and an entry for each other habit the food counts as |
| A widget, control, Siri, the Watch, the menu bar | The entry. The rest is completed when the app is next open |
| The coach's `log_meal` with a saved food that has `counts` | The meal, and an entry for each habit |
| Food picked from the Log button | The meal and its entries, offline too |

- **No cost.** Nothing above calls Claude except what the person tells the coach. A tap never does.
- **Completing** runs on open and on resume, for entries of a habit with a usual, made after the usual was set and in the
  last 7 days, that no item names and that have no meal of their id. Another habit's entry made this way has the id
  `<entry id>-<first 8 of the habit's id>`, so it too is written once.
- **Offline** everything is written as separate queued writes, entry first. Each is valid alone; a missing one is
  completed later. None needs a transaction except the usual and what a food counts as, which are coach state.
- **Undo**, for the tap's 8 seconds and the coach's 7 days, takes back every document of the event and puts back any it
  replaced. Deleting the entry or the meal's last item does the same, with one Undo.

## The same thing told twice

Matched on the device, never by Claude. A candidate is an entry of the same habit within 2 hours whose food is missing or
a `guess`; the nearest wins.

- **Tapped, then told to the coach:** the coach's item takes the entry, and the tap's own meal goes. No new entry. The
  chat row reads "Matched to your 14:10 Energy drink" and offers "It was another", which makes the entry and puts the
  tap's meal back. Words that say it is a further one ("another", "a second") arrive as `another: true` on the item, and
  skip the match.
- **Told, then tapped:** a tap always counts. If the coach logged one within 2 hours that no tap has answered, the bar
  says "Your coach has one at 14:10" and offers "Same one", which takes the tap back.

## Asked once

A food with no `counts` is asked about the first time it is logged, on the device: what it counts as (the person's
unarchived habits, preselected by category when one serving has 20 mg of caffeine or more, or 1 g of alcohol or more),
how much of it is one, whether it is the usual for each habit (on when that habit has none), and whether the coach may
see each tap (on). "None of these" is an answer. Never a blocking step: the log is already made, and the sheet opens from
the bar or the chat row. The tracker's entry sheet and Saved foods change all of it later.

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
- `another` is an item's of `log_meal` alone: on `fix_meal`, or as anything but `true`, it is `shape`.
- The server shows the new ones in the brief of every turn but a breach or a live one: the newest 12, a line each (when,
  what, kcal, protein, caffeine and alcohol), and any before them as a count with their totals. They are background: the
  coach speaks of them only where they bear on what it is saying. Nothing new, no line, and the rule is in the lines' own
  title, so no other turn holds a word of it. `partial` is said as "leaves something out" wherever the day is shown or
  totalled, with the rule beside it: never guessed at, never asked about.
- A meal the coach was shown is never logged again: told about one, or sent its photo, it corrects that meal (`fix_meal`,
  by its `e<n>`) or says it is in already. The match above is for what it could not see: a tap kept from it, or one that
  landed while it was answering.
