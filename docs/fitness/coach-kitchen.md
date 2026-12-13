# Train's coach: the kitchen and the week's meals

An extension of `coach-contract.md` (round 28, from Jack's ask of 2026-12-12: "The coach should be able to come up
with a meal plan for the week designed to hit the personal targets, just like it comes up with the training plan"),
with the same rules: the device and the server both check, code does the arithmetic, and everything stored is sealed.
It is the single-account half of that ask; the household link it was built to allow is the last section. Every number
below is **Claude's choice** unless it says otherwise.

The app sends the capability `train7` beside `train4` and `train6`. Without it the server refuses the request's
`kitchen` whole and the four actions below as `needs_update`, and an app's tools gain them only with all three
(`TOOLS7`), so the function deploys before the app. It also sends `train8` (only beside `train7`): the request's
`kitchen.currency`, `buying` and `budget`, a stored plan's `prices` and `currency`, and set_meal_plan's `prices`, each
refused without it (the request whole; the action as `needs_update`) and offered in the tool only with it (`TOOLS8`);
see "Buying and the budget".

## What the person sees

- **Kitchen** (`/train/kitchen`): what the coach has recorded from photos of the fridge, freezer and cupboards, by
  place, each with its rough amount and, when a photo showed one, opened or a use-by date. Each row opens an editor:
  rename, change the amount or unit, move it, remove it. Editing, not logging: nothing here counts toward any total.
- **This week's meals** (`/train/meals`): today's planned meals first, then the week by day, each day's totals against
  its targets; next week once the coach has planned it. A meal opens its ingredients (each marked when the kitchen
  holds it), steps, time and figures per serving. "Log this" opens the coach's composer prefilled ("I had ... from my
  plan"), so the one way to log stays the one way; the coach logs the meal and takes what it used out of the kitchen.
- **Shopping list** (`/train/shopping`): what the plan's meals from today to the week's end need, less what the
  kitchen holds, with Share (the system share sheet, plain text, leaving out lines ticked as bought). A spoonful (tsp
  or tbsp) is never to buy: it is in when the kitchen holds that name at all, else under "Check there is enough".
  Each line has a tick (Ticks, below). With a supermarket chosen ("Your supermarket" in Settings > Food, or from the
  list's foot, "Supermarket: <name> · Change"), each line also gets a link to that shop's own product search for the name
  (`lib/train/kitchen/supermarket.dart`), opened with url_launcher as an external application, so a universal link
  reaches the shop's app when installed, else the browser. The choice is the training profile's sealed `supermarket`
  (a name from the list, or absent for none). Tesco, Sainsbury's, Asda, Morrisons, Ocado, Waitrose, Aldi, Lidl,
  Iceland and M&S, each URL checked live in a browser on 2026-12-13; Co-op is left out, having no product search to
  link to. Share is unchanged.
- **Estimates.** When the plan carries prices, each line to buy shows the coach's estimate for it ("£1.50 est."), the
  week's meals and the list each show the total ("Estimated shopping", "est.") with the budget beside it when one is set
  in the same currency (the total turns flare red above it), and a meal's ingredient rows show "£1.50 est. for the
  week" (`lib/train/kitchen/ui/cost_line.dart`).

## The intake

Seven optional questions in the diet section, after `diet.cook`, asked and kept like any other (`intake_bank.dart`):
`diet.skill` (choice: how well they cook), `diet.weekday` and `diet.weekend` (choice: time to cook), `diet.kit`
(multi: oven, hob, microwave, air fryer, slow or pressure cooker, blender, food processor, grill), `diet.cookFor`
(choice: who they cook for), `diet.leftovers` (choice: the same dish twice in a week) and `diet.budget` (choice). They
reach the coach as answers do; nothing on the device reads them. `diet.budget` stays: it is what the coach suggests a
budget from, and a budget set in Settings overrides it (the guide says so).

## Buying and the budget (train8)

From Jack's approval of 2026-12-13: a buying setting at three levels, an optional weekly food budget that the person sets
or the coach suggests, both household-wide once linked, and the plan's estimated cost labelled as an estimate.

- **Settings > Food** (`lib/train/settings/food_pages.dart`): "Buying" (Use what's in my kitchen, Buy a few things,
  Buy freely, or not set) and "Weekly food budget" (an amount from 1 to 10,000 in the device region's currency, GBP in
  the UK, with "Ask the coach to suggest one" and "Remove the budget"). Both are sealed fields of the training profile,
  `buying` (a level's name) and `foodBudget` (`{amount, currency}`, the currency kept with the amount so a change of
  region never reads it as another), absent when not set (`lib/train/kitchen/food_budget.dart`). The profile reaches
  every turn already, so the settings join the request's `kitchen` without another read.
- **Ask the coach to suggest one** opens the coach's composer prefilled ("Suggest a weekly food budget for me, and tell
  me why.", which `mealPlanAsk` does not match). The coach answers with an amount and its reason and points to
  Settings; it has no action that sets the budget.
- **The request**: `kitchen.currency` (ISO 4217, the budget's, else the device region's), `kitchen.buying?` and
  `kitchen.budget?` (1 to 10,000). Each stored plan echoes its `prices` and `currency`. The brief's kitchen part says
  "Shopping: they buy ...; weekly food budget ...; prices in ...". The Spend tab's budget
  (`weeklyFoodBudgetProvider`, `lib/train/food/spend/food_spend_store.dart`) and the request's `spend.budget` are the
  same setting, the latter only when the budget is in the spend's currency; `kitchen.budget` is what the plan checks
  read.
- **Prices**: set_meal_plan's `prices?` is 1 to 60 of `{name 1-60, price 0-500}`, the coach's estimate of buying each
  thing for the week from usual supermarket prices it knows (UK supermarkets for GBP; no web lookup): whole packs, each
  thing once however many meals use it, nothing for what the kitchen holds enough of, spoonfuls or water. The device
  stamps the plan with the request's currency. The week's estimated cost is the prices added up, by code; an accepted
  plan's result says it ("Estimated shopping: 38.20 GBP against their budget of 40.00 (an estimate: say so).").
- **The levels in planning** (the kitchen guide): from the kitchen alone, only what the kitchen holds plus spoonfuls and
  water, planning fewer days and saying so when it cannot fill the week; a few things, about 3 to 8 bought; freely, what
  the best week needs.

## The request: `kitchen` (train7)

```
kitchen: {
  targets: {proteinLowG, proteinAimLowG, proteinAimHighG, fatLowG, fatHighG: int 0-1000, meals?: int 1-8},
  items?: [{id: "i<n>", name <=60, place: "fridge" | "freezer" | "cupboard", amount?: >0-100000, unit?: "g" | "ml" | "item",
            opened?: true, useBy?: yyyy-MM-dd, day: yyyy-MM-dd}] <=300,
  plans?: [{weekStart, kcal, avoid?: [..], days: [{day, kcal?, offTarget?, meals: [{slot, time?, name, servings?, leftover?,
            per: {kcal, proteinG, carbG, fatG, fibreG}, ingredients?: [{name, amount, unit}]}]}]}] <=2
}
```

- `targets` is always there: the meal guide's figures (`nutritionFor` with the intake and `bodyKgProvider`'s weight)
  and `meals`, the intake's `diet.meals`. The guide sets no energy figure, so the plan states its own (below).
- `items` is the whole kitchen, by place then name; `id` is the request's handle, given per request, oldest item first,
  and the device keeps the map to document ids for the length of the turn, as it does `e<n>`. `amount` and `unit` come
  together or not at all ("some"). `day` is when the item was last set. Absent when the kitchen could not be read
  within 3 s, as `food` is.
- `plans` is the stored plan for this week and for next, steps left out. Absent when they could not be read.

The brief says how many items there are and which weeks are planned; the kitchen guide brings the items and plans in
full, as does `look_up kitchen`.

## Actions (all need `train7`)

| type | fields | stateless checks (server and device, `coach_talk_fixture.json`) | stateful (device) and effect |
| --- | --- | --- | --- |
| `kitchen_set` | `place`, `items` 0-80 of `{name, amount?, unit?, opened?: true, useBy?}` | names 1-60, unique ignoring case (`same_name`); `amount` above 0 to 100000 with `unit` g, ml or item, together or neither; `useBy` a date | Replaces every item in that place with these, as seen in a photo of the whole place. Kitchen at most 300 items (`kitchen_full`). |
| `kitchen_add` | `items` 1-40 of `{name, place, amount?, unit?, opened?: true, useBy?}` | as `kitchen_set`'s; name and place unique in the call (`same_name`) | An item of that name (ignoring case) in that place takes it: amounts in one unit add up, else the new amount, unit, opened and use-by replace what it had. Otherwise a new item. |
| `kitchen_use` | `items` 1-30 of `{item: "i<n>", amount?, all?: true}`, `why?` <=200 | each item one of the request's (`no_item`), named once; exactly one of `amount` (above 0 to 100000, in the item's own unit) and `all` (`shape`); `amount` on an item with none is `no_amount` | Takes the amount off; at 0 or below, or `all`, the item is removed. An item gone since the request is `no_item`. |
| `set_meal_plan` | `weekStart`, `kcal` 1200-6000, `why` <=400, `avoid?` 1-20 terms of 2-40, `days` 1-7 of `{day, kcal?, offTarget?: <=200, meals: 1-8}` | Plan checks, below | Replaces that week's plan from today on; past days keep what the stored plan had. Kitchen-wide, at most one plan a week. |

**Models.** A message from an app with `train7` asking for a week of meals ("meal plan", "plan my meals", "meals for
next week", "plan next week's food"; `MEAL_PLAN_ASK` in `coach_talk.js`), or a retry of one, runs on Opus at effort
medium with 24000 tokens (`MEAL_PLAN_MAX_TOKENS`) and a turn budget of 330 s, 310 s with photos
(`MEAL_PLAN_TURN_BUDGET_MS`), both Claude's choice: a whole week in one call does not fit 8000, and a priced week took
15834 tokens and 138 s in one call (trial, 2026-12-13), so the earlier 16000 and 240 s left no room for a retry. The
callable allows 360 s; the device matches the same words (`asksMealPlan` in `lib/train/coach/talk.dart`, held to the
server's by the fixture's `mealPlanAsks`) and waits 365 s (`coachMealPlanTimeout`). Other Opus turns keep 16000
(`PLAN_MAX_TOKENS`). Every other turn keeps its own budget.

A **meal** is cooked, `{slot, time?, name, servings, per, minutes, ingredients, steps}`, or eaten from one cooked
earlier in the same plan, `{slot, time?, name, leftover: day}`. `slot` is breakfast, lunch, dinner or snack; `time`
HH:mm; `name` 1-60; `servings` 1-12, what the recipe makes; `per`, the figures for one serving, `kcal` 0-2500,
`proteinG` 0-300, `carbG` 0-500, `fatG` 0-300, `fibreG` 0-100, all five; `minutes` 0-240, active time; `ingredients`
1-15 of `{name 1-60, amount above 0 to 5000, unit g | ml | item | tsp | tbsp}` for the whole recipe; `steps` 3-6, each
1-200 characters, one line. A leftover meal takes its source's `per`.

**Plan checks**, in this order, the first failure being the refusal:

1. Shape: every field above in its bounds (`shape`).
2. `weekStart` is the Monday of the request's week or the next (`week_start`); every day inside that week (`day`), none
   before today (`past`), none twice (`same_day`).
3. Each leftover names a day of this plan, on or before its own, holding a cooked meal of the same name ignoring case,
   and no cooked meal is eaten more often than its servings (itself included) (`leftover`).
4. Each cooked meal's `per` holds together: kcal within 25 % of what 4 x protein + 4 x carbohydrate + 9 x fat + 2 x
   fibre make, or within 30 kcal (`energy`, the food check's rule).
5. When the intake's `diet.avoid` says anything (not empty, "no", "none", "nothing" or "n/a"), `avoid` is required
   (`avoid_list`); no meal's or ingredient's name holds a term (`avoid`). A term matches as a whole word, its plural
   too: for each of the term, the term less a final "s" and the term less a final "es" that is 3 characters or more,
   `\b<it>(e?s)?\b`, ignoring case.
6. Each day without `offTarget`, its meals one serving each: as many meals as `targets.meals`, when given (`meals`);
   kcal within 10 % of the day's `kcal`, else the plan's (`kcal`); protein from the larger of `proteinLowG` and 90 % of
   `proteinAimLowG` (rounded) to 115 % of `proteinAimHighG` (rounded) (`protein`); fat from 90 % of `fatLowG` to
   120 % of `fatHighG`, rounded (`fat`). A day with `offTarget` (a meal out, a fast day) is not checked against them.
7. With buying "kitchen" and the kitchen known, every ingredient bought (not tsp or tbsp, not named "water" or "tap
   water") has a name the kitchen holds, as `sameName` reads it, the shopping list's matching (`kitchen_only`; the hint
   names up to six it lacks). The kitchen is the request's items as the reply's earlier accepted `kitchen_set` and
   `kitchen_add` calls leave them, so "here is my fridge, plan from it" works in one turn; with no items sent and none
   set this turn it is unknown and not checked.
8. Each price names an ingredient of the plan, once (`prices`); with a budget set, every ingredient bought whose name the
   kitchen does not hold has a price (`prices`).
9. With a budget set, the prices added up are at most 110 % of it (`over_budget`, the hint giving the total, the budget
   and the ceiling to two places).

The server answers an accepted plan with each day's totals against its targets, so the coach quotes figures and never
adds them up, and an accepted `kitchen_use` with what is left of each item.

**Outcomes and undo.** Each applied action's summary says what changed ("Kitchen: fridge set, 14 items", "Used 400 g
of Chicken thighs; Onion used up", "Meals planned for the week of 14 Dec: 21"). None leaves an undo: the kitchen is
edited on its page, and a plan is changed by asking for another.

## Storage

`kitchenItems/{id}`: plaintext `ownerID` and `createdAt` (when it was first recorded); `sealed` is `KitchenItem {v: 1,
name, place, amount?, unit?, opened?, useBy?, at, via: coach | person}` (`lib/train/kitchen/kitchen_item.dart`) under
`sealFile`, at most 4096 + 29 bytes. Update changes `sealed` alone. Read whole by `ownerID` (no index).

`mealPlans/{id}`: plaintext `ownerID` and `createdAt`, the local midnight of the plan's Monday, so the document says no
more than which week it is for; `sealed` is `MealPlan {v: 1, weekStart, kcal, why?, avoid?, days, at}`
(`lib/train/kitchen/meal_plan.dart`) under `sealFile`, at most 262144 + 29 bytes. A priced plan also holds `prices` and `currency` (train8); a build from before
them reads the plan and ignores both, since the plan's reader checks only the fields it knows. Update changes `sealed` alone. Read by
`ownerID` with `createdAt` from last week's Monday, newest first (index `ownerID` ascending, `createdAt`
descending). Where two documents hold one week, the one with the later `at` is the plan.

### Ticks

A plan document may also hold `ticks`, the shopping list's ticks: `ShoppingTicks {v: 1, planAt, lines: {"<name as
sameName reads it>|<g | ml | item | spoon>": {item, added?, unit?}}}` (`lib/train/kitchen/shopping_ticks.dart`, the
only guard) under `sealFile` with the context `mealPlans/{id}/ticks`, so it never opens as the plan or the plan as it;
at most 65536 + 29 bytes and 400 lines. Only an update writes it, a plain `update` of `ticks` alone
(`MealPlanStore.writeTicks`), so it queues offline like the kitchen writes and survives the app closing in Firestore's
cache (firebase.google.com/docs/firestore/manage-data/enable-offline). The rules allow an update to change `sealed`,
`ticks` or both (firebase.google.com/docs/firestore/security/rules-fields); create never takes it, so restore drops it.

- **Ticking** a line puts it in the kitchen: what is left to buy (a count whole), or what the meals need when the
  kitchen holds the name unmeasured, added to the item holding that name in that unit, else a new item (`via: person`,
  in the place the name is kept, or the cupboard); a spoonful adds a new item holding "some". The tick records the item
  and the amount. **Unticking** takes that amount back off the item, removing it when nothing is left; an item since
  removed, or changed to another unit, is left as it is.
- The list is worked out from the kitchen as it was before the ticks (`kitchenBeforeTicks`), so a ticked line keeps
  its place and amount rather than turning into "in your kitchen".
- **Reset.** `planAt` is the `at` of the plan the ticks were made on. A plan set in its place (a new `at`, same
  document) reads as having none, as do ticks a queued write lands on a newer plan.
- Ticks live with the plan, not in a document of their own, so they need nothing more in `ownedCollections`, deletion
  or the orphan sweep, and a household sharing the plan shares its ticks. A household's plan writes are rev-checked
  transactions, which fail offline (firebase.google.com/docs/firestore/manage-data/transactions); its rules must let an
  update that changes `ticks` alone skip the `rev` bump, so ticking stays a plain queued write. Two phones ticking
  offline then last-write-wins on the whole field.

Quantities are sealed too: what is in someone's fridge and what they plan to eat say as much as what they ate. Both
are in `Account.ownedCollections` and `OWNED_COLLECTIONS`, so backup, restore, export, deletion and the orphan sweep
cover them.

## Toward a household

Jack's whole ask links two accounts so both coaches see both people's preferences, targets, cooking and one kitchen.
Nothing here reaches across accounts, and the pieces a household would share were kept out of `coachState`:

- The kitchen and the plan are documents of their own, one per item and one per week, never fields of a person's
  state. A household would give each a plaintext `householdID` beside `ownerID`, rules letting any member read and
  write a household's documents, and a query by `householdID` in place of `ownerID`.
- Their content is sealed with the file envelope under the document path. A household key (made by the first member,
  wrapped under each member's journal key in a `households/{id}` record, as `keys/{uid}` wraps the journal key under
  the recovery key) would reseal each document in place: open with the journal key, seal with the household key, same
  path, so nothing else changes. The store's `sealer` is the one seam: it would take the household's for these two
  collections.
- Buying and the budget become household settings once linked (one kitchen, one shop, one budget): the request would
  send the household's in `kitchen` in place of the person's. The household coach work moves them; until then they are
  the person's own, on their training profile.
- A plan's meals carry `servings`, so a dish already feeds more than one; the plan checks read one serving per person,
  so a household plan checks each member's day against their own `targets` (each member's request sends theirs), and
  the other person's targets and answers would join the request as a second `targets` and their intake's diet answers.
