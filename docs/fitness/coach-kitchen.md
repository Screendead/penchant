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
  holds it), steps, time and figures per serving. "Tell my coach" opens the coach's composer prefilled ("I had ... from my
  plan"); the coach logs the meal and takes what it used out of the kitchen. Today's meals also carry "I had this",
  which logs the meal on the device at the plan's figures, takes its whole recipe out of the kitchen by the same
  arithmetic as `kitchen_use` and marks it cooked; in a household through `cooked`'s transaction, so once for both
  (`training.md`).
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
- **In a household** (`lib/household/household_food.dart`): the two settings are the household's, at
  `households/{hid}/settings/food`, a file envelope under the household key holding `{v: 1, buying?, budget?, seeded:
  [uids], edited: ["buying" | "budget"]}` beside a plaintext `rev` (rises by one each write, so either member's edit is
  a `rev`-checked transaction that re-applies on the fresh copy) and `createdAt`/`updatedAt`. Each member's phone seeds
  it once from its own profile (`householdFoodSeederProvider`): the creator's set values win, a joiner's fill only what
  is unset, and no seed replaces a member's edit, so the household ends with the creator's values unless unset, then
  the joiner's, whichever phone seeds first. Settings > Food reads and writes them (`foodSettingsProvider`), says
  "Shared with" and the other member's chosen name (or "the other member of your household" until their summary
  arrives), and needs a connection to save; while the household loads or its key will not open here it shows none and
  saves none. Until the household has the document, each phone shows its own. The request's `kitchen.buying` and
  `kitchen.budget` in a household turn are the household's, so the plan checks on both sides (`kitchen_only`,
  `prices`, `over_budget`) read them from the request with no new field or capability; the fixture has a household case
  for each. The profile's own values stay and return when the person leaves. Food spend stays per person: no sharing
  switch covers it, so the Spend tab and the request's `spend.budget` carry no budget in a household, rather than
  compare one person's spend with both people's budget.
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
HH:mm; `name` 1-60; `servings` 1-24, what the recipe makes (a week of one breakfast for two makes 14); `per`, the figures for one serving, `kcal` 0-2500,
`proteinG` 0-300, `carbG` 0-500, `fatG` 0-300, `fibreG` 0-100, all five; `minutes` 0-240, active time; `ingredients`
1-15 of `{name 1-60, amount above 0 to 5000, unit g | ml | item | tsp | tbsp}` for the whole recipe; `steps` 3-6, each
1-200 characters, one line. A leftover meal takes its source's `per`.

**Plan checks**, in this order, the first failure being the refusal. The server's hint then lists every failure of
that step across the plan (energy, avoid terms, the children's and milk-free words, each day's targets; `allOf` in
`functions/coach/kitchen.js`), so one more call fixes them all; the code is the first's, as the device's:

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
  transactions, which fail offline (firebase.google.com/docs/firestore/manage-data/transactions), so its rules let an
  update that changes `ticks` alone skip the `rev` bump and ticking stays a plain queued write
  (`HouseholdMealPlanStore.writeTicks`, `HouseholdRemote.putTicks`), sealed with the context
  `households/{hid}/mealPlans/{week}/ticks`. Two phones ticking offline then last-write-wins on the whole field; a move
  to a fresh key re-seals the ticks at the new path.

### Ticks in a household

The shared kitchen changes only in a `rev`-checked transaction, so a household tick cannot write its item beside the
queued ticks. Instead the tick's kitchen change waits in the ticks: `pending: [{id, item, take, name, place, added?,
unit?}]` (`PendingKitchen`, a random 12-character id; at most 200), a delta (a tick adds `added`, or makes the item when
there is none; an untick takes it off, or removes an item that held "some"), so it lands on the item as it is then.
Unticking appends its own take rather than cancelling a waiting add, so the two land in order. The shopping page works
from the kitchen with the waiting changes applied (`kitchenWithPending`) and applies them once the ticks reach the
server (`lib/household/household_ticks.dart`): it waits for this app's queued writes (`waitForPendingWrites`), then one
transaction reads the plan's ticks, up to 12 items and `households/{hid}/settings/ticksApplied` (`{v: 1, ids}`, the
last 300 applied ids, sealed and `rev`-checked as the food settings are), puts each waiting change on its item, adds its
id to the ledger and writes the ticks without it (a ticks-alone update, inside the same transaction). Whichever member's
phone has a connection may apply it; a phone that writes the ticks back from an older copy can return an applied change
to `pending`, and the ledger drops it instead of applying it again. The app applies what waits whenever a plan arrives
with changes pending and on resume (`householdTicksKeeperProvider`), so a tick made before the app closed lands on the
next open. Plans set in a week's place keep the changes still waiting (`ShoppingTicks.of`). An older build reading the
ticks drops `pending` when it next writes them.

Quantities are sealed too: what is in someone's fridge and what they plan to eat say as much as what they ate. Both
are in `Account.ownedCollections` and `OWNED_COLLECTIONS`, so backup, restore, export, deletion and the orphan sweep
cover them.

## In a household

Jack chose (2026-12-13) two accounts paired in person that share one kitchen and one plan
(`docs/design/household.md`, option A). The shared copies are not these documents with a new field: they live at
`households/{hid}/kitchenItems/{id}` and `households/{hid}/mealPlans/{yyyy-MM-dd}`, holding the same sealed bodies
(`KitchenItem`, `MealPlan`) under the household key, with the document's full path as the seal context, beside a
plaintext `rev` (rises by one each write), `createdAt` (a plan's is its Monday) and `updatedAt`; no `ownerID`.
`kitchenStoreProvider` and `mealPlanStoreProvider` give the household's stores (`lib/household/household_kitchen.dart`)
while the account is in a household whose key opens here, the personal ones when it is in none, and a store that reads
nothing and refuses every write while the household loads or its key will not open, so nothing meant for the household
lands in a personal kitchen. A household write is a transaction (it needs a connection). It carries the `rev` of the
copy it was made from (`KitchenWrite.baseRev` from `LoggedKitchenItem.rev`, likewise for plans) and is refused when the
stored `rev` differs; the kitchen page and the coach's writes (`kitchen_apply.dart`) pass it.
A change to a stored document made from no copy is refused. `HouseholdService.changeKitchenItem` and `changeMealPlan`
re-apply a change on the fresh copy instead. `personalKitchenStoreProvider` and `personalMealPlanStoreProvider` are the
person's own stores whatever the household (a leaver's copy goes there).

### The coach in a household (`train8`)

`train8` is the cap that also brings buying, the budget and prices (above): one cap carries both. The server refuses a
request's `household` without it, and `cooked` or a plan's household fields (`partnerKcal`, `portions`, `cook`) as
`needs_update`, so the function deploys before the app. An app with `train8` in no household is offered nothing of the
household's: its tools (`TOOLS8H`, `TOOLS8` with the household's `set_meal_plan` and `cooked`), the kitchen guide's
household part come only with a request that carries `household`. Buying and the budget stay
each person's own: a household turn's `kitchen` carries the sender's `currency`, `buying` and `budget` beside their
`targets`, and the kitchen-only, prices and budget checks run on the shared plan against the shared kitchen after each
person's day is checked. One budget for the household is not built. A household of one (waiting for the
second member, or after the other left) is a kitchen of one to the coach: its documents, sent as `kitchen.items` and
`kitchen.plans`, no `household`.

```
household: {
  partner?: summary, you?: summary,              // `you` is what the partner's coach sees of this person
  kitchen?: [{ref: "k<n>", name, place, amount?, unit?, opened?, useBy?, day}] <=300,
  plans?: [{weekStart, kcal, partnerKcal?, avoid?, days: [{day, kcal?, offTarget?, meals: [{ref: "s<n>", slot, time?, name,
            servings?, leftover?, per, ingredients?, cook?: "you" | "partner" | "both",
            portions?: {you?: {servings, kcal, proteinG}, partner?: {...}}, cooked?: true}]}]}] <=2,
  recentUses: [{item?: "k<n>", name, amount?, unit?, all?: true, dish?, by: "you" | "partner", at: "yyyy-MM-dd HH:mm"}] <=40
}
summary: {name? <=40, diet?: {way?, pattern?, meals?, avoid? <=300}, targets?: {proteinLowG, proteinAimLowG, proteinAimHighG,
          fatLowG, fatHighG, meals?, kcal?}, cooking?: {share? 1-5, skill?, weekday?, weekend?, kit? <=8, leftovers?}, at}
```

- In a household turn `kitchen` carries only this person's `targets`; the shared items and plans travel under
  `household` instead, by their own handles (`k<n>`, oldest first; `s<n>`, every meal of both weeks in order), so the
  inventory is never sent twice. The kitchen tools take `k<n>` there; `i<n>` is refused as `no_item`.
- The stored plan names its members by uid (`MealPlan.kcals`, `PlannedMeal.cooks`, `portions`, `made`); the request
  renames them `you` and `partner` for the phone sending it (`MealPlan.rekeyed`, `HouseholdTurn`), so the same document
  reads from either side and no uid, email or other account detail is sent. A portion's `kcal` and `proteinG` are its
  servings times the dish's `per`, worked out by the app. `kcal` is this person's target from the plan
  (`kcals[uid]`, else the plan's `kcal`), `partnerKcal` the partner's.
- `partner` and `you` are each member's own summary (below), only the parts their switches allow; the partner's is
  parsed on this phone into bounded types (`HouseholdSummary.fromJson`) and sent from those, never as read. Never the
  partner's weight, weigh-ins, body or health answers, habits, journal, logged meals, chat, training or photos.
- `recentUses` is what either took from the kitchen in the last 48 hours, newest first, from both summaries; `item` is
  given while that item is still in the kitchen.

**Actions** (household turns):

| type | fields | stateless checks (server and device) | stateful (device) and effect |
| --- | --- | --- | --- |
| `set_meal_plan` | as above, plus `partnerKcal?` 1200-6000; each meal `portions` `{you?, partner?}` of `{servings 0-12 in quarters, kcal?, proteinG?}` (the figures the request shows may come back; they are ignored), and on a cooked meal `cook` | without a household any of these is `no_household`; in one, a day's own `kcal` is `day_kcal` and a meal without `portions` is `portions`; servings eaten of a dish, its leftovers included, never pass what it makes (`leftover`); `avoid` is required when either person's diet names foods they avoid (this person's intake, the partner's summary); each person's day, without `offTarget`, is checked on their own servings: as many meals as their targets' `meals` (`meals`, `partner_meals`), kcal within 10 % of `kcal` or `partnerKcal` (`kcal`, `partner_kcal`), protein and fat in their own range (`protein`, `fat`, `partner_protein`, `partner_fat`); the partner's protein and fat only while they share targets | Stored by uid, each member's kcal kept; a meal kept from today on keeps its cooked mark. |
| `cooked` | `slot: "s<n>"`, `uses?` 0-15 of kitchen_use's items by `k<n>`, `why?` <=200 | not in a household (`no_household`); a slot the request has not (`no_slot`); a leftover (`leftover`); marked cooked in the request or earlier in the turn (`already_cooked`); each use as kitchen_use's (`no_item`, `no_amount`) | Once the rest of the reply is written, one transaction (`cookInHousehold`, `lib/household/household_cook.dart`; "I had this" makes the same one) reads the week's plan and the items, finds the meal by day, slot and name, marks it cooked (`made: {at, by}`) and takes each use off the item as stored then (an item gone since is skipped, one used up deleted). A mark another member made first refuses it as `already_cooked`, and the outcome says so; nothing is taken. At most 16 documents a transaction (`householdTransactionDocs`): each write's rule reads the household once, under the 20 access calls (rules test: the plan and 15 items). |

The server answers an accepted household plan with each person's day totals, and a refused one's shape with the first
part out of bounds (`planShapeHint`), so the turn fixes it in one more call. A household plan's ask has the same 24000
tokens and 330 s as any week of meals (Models, above): in three trials (2026-12-13, under the earlier 20000 tokens and
240 s) the first call of a two-person week ran out at 16000, then took 141 s and 15600 tokens, then 175 s and 18400,
under 10000 characters of it the plan, so 240 s survived one refusal at most. In the last, the coach planned from both summaries (the partner's kcal, their
allergy as an avoid term, the mushrooms they dislike stirred into the other's portions only), but its fixed plan was
refused by 1 g of the partner's fat and the turn ran out of time before a third call.

The coach's writes in a household carry the `rev` each item and plan was read at (`KitchenWrite.baseRev`,
`MealPlanWrite.baseRev`), and one reply writes each document once (`KitchenLog._write` folds an add and a use of one
item), so its own second write never conflicts with its first. What a reply took (kitchen_use, and cooked once its
transaction lands) joins the member's summary's recent uses.

### Each member's summary

`households/{hid}/summaries/{uid}` holds plaintext `createdAt` and `updatedAt` and a file envelope (at most 4096 bytes,
the oldest uses dropped to fit) under the household key, bound to its path: `HouseholdSummary {v: 1, name?, diet?,
targets?, cooking?, uses?, words, at}` (`lib/household/household_summary.dart`). Only that member's phone writes it
(`householdSummaryWriterProvider`, listened to by the app while someone is signed in), whenever what it would say
changes (compared without `at`):

- `name`: `TrainingProfile.householdName`, the first name or nickname they chose.
- `diet` (switch "My diet and allergies"): the intake's `diet.way`, `diet.pattern`, `diet.meals` and `diet.avoid` (their
  own words, up to 300 characters).
- `targets` (switch "My nutrition targets"): the meal guide's figures (`nutritionFor` with the latest weigh-in, as
  `MealTargets`) and `kcal`, this member's energy target in the newest household plan that holds one.
- `cooking` (switch "My cooking"): `diet.cook`, `diet.skill`, `diet.weekday`, `diet.weekend`, `diet.kit` and
  `diet.leftovers`. The two cooking-time questions the design asked for were already in the intake (`diet.weekday`,
  `diet.weekend`, from the single-account kitchen).
- `uses`: what they took from the shared kitchen in the last 48 hours, at most 16 (always sent: the kitchen is the
  household's).
- `words`: the switches' words they agreed to. The name and the switches are the ones "What you share" saves on
  `TrainingProfile` (`householdName`, at most 40 characters; `householdShares`, each part on unless turned off, Jack's
  default, stored as the parts turned off; `householdShareSeen`); nothing of a part goes until the person has agreed
  to `householdShareWords` (1) or later (`TrainingProfile.sharesWithHousehold`).
- The summary is one file envelope of its JSON under the household key, bound to its path
  (`householdSummaryContext`); the export opens the member's own as JSON.

Not built: the meals page showing each person's portion (it totals one serving against the plan's `kcal`, which for
the member who did not plan it is the other's target).

## Children (train9)

From Jack's approval of 2026-12-13 ("go ahead and do the remaining things you outlined, as well as your
recommendations"): a profile for each child the household cooks for, shared by both members, holding what their
clinician decided; the plan feeds them by hard filters on both sides, and a breastfeeding parent who cut out dairy eats
milk-free. The coach never sets or advances a milk-ladder step, nor suggests whether a parent should cut out dairy:
there is no tool for either. The evidence is `evidence.md` §6.6.

**Settings > Food > Children** (`lib/train/settings/children_pages.dart`): add or edit a child; one line under the list,
"The app plans from what you tell it; your child's dietitian decides reintroduction." Each child is a `Dependent`
(`lib/train/kitchen/dependent.dart`, the only guard): a name or label, the date of birth, whether the plan feeds them
(`eats`, on by default), their snacks a day while it does (`snacks`, 0, 1 or 2; unset, 2 from 12 months and none
before, by NHS weaning advice: from 12 months three meals and maybe two healthy snacks; Jack, 2026-12-13: "Child meal
plans should be configurable either way") and whether the coach is told their name (`nameToCoach`, off by default); allergies (cow's milk
protein first, with how it shows as told, IgE, non-IgE or not sure, and other words for milk to watch for; others by
name), "may contain" (avoid, fine, ask me), soya and baked milk (allowed, not allowed, not said), the milk-ladder step
the parent reports with its date and who set it, notes from their clinician, the main milk (breast milk, formula with its
name and ml, a plant drink with which and ml, cow's milk only without a milk allergy, none; rice drink is not offered),
supplements, texture, dislikes, and labels the parent has checked.

**Storage.** Personal: `dependents/{id}`, plaintext `ownerID` and `createdAt`, `sealed` the `Dependent` under
`sealFile`, at most 16384 + 29 bytes, owner-only rules; in `Account.ownedCollections` and `OWNED_COLLECTIONS`, so
backup, restore, export, deletion and the orphan sweep cover it. In a household: `households/{hid}/dependents/{id}`
(`HouseholdShelf.dependents`), the same body under the household key, `rev`-checked like a kitchen item, member-only;
moved to a fresh key with the other shelves, copied into the leaver's own account with the kitchen, carried by the
backup and landed in the restored account's own `dependents`. `dependentStoreProvider` follows the household as the
kitchen's store does. Joining does not bring a personal child in, as it brings no kitchen in yet.

**The request** (`train9`, sent beside `train8`; the server refuses `dependents`, a stored plan's child fields and a
summary's `diet.dairyFree` without it, and `children`/`childOnly` in set_meal_plan as `needs_update`):

```
dependents: [{ref: "c1".."c4", name? (only with nameToCoach), ageMonths 0-215, eats: bool,
  allergies?: [{name <=40, kind?: ige | non_ige | unknown, aliases?: [<=40] <=20}] <=12,
  mayContain?: avoid | allow | ask, soya?: bool, bakedMilk?: bool, ladder?: {step 0-6, at?, by?: dietitian | doctor | parent},
  mainMilk?: {kind: breast | formula | plant | cows | none, formula? <=40, ml? 0-1500, plant?: oat | soya | pea | coconut | almond | hemp | other},
  supplements? [<=40] <=6, texture?: smooth | mashed | soft | family, dislikes? <=200, notes? <=300, checked? [<=60] <=30,
  snacks?: 0-2}] <=4
```

The app always sends `snacks`, the parent's number or the default by age; a request without it (an app from before the
setting) leaves snacks unchecked on both sides. The request is checked strictly, so the function deploys before an app
that sends it. Handles are given oldest child first; a fifth is not sent. Never the date of birth. A stored plan keeps children by
document id, and the request renames them `c<n>` (`MealPlan.rekeyedChildren`). The kitchen guide brings the children's
rules (`functions/coach/guides/kitchen.md`, third part) and §6.6 only when a request names a child, under the same
guide `when`, so the system prompt is unchanged; the brief has one line for them and one for a milk-free parent.

**set_meal_plan** gains, on any meal: `children` `{c1: servings}`, a quarter to 4 of the recipe's serving in quarters;
`childOnly: true` on a meal or snack only the children eat (it needs `children` and takes no `portions`). A child's
servings count toward what a dish makes; a child-only meal is in no adult's day (`totalOf`, the meal count, each
person's totals) and needs no portions in a household. The meals page and a meal's sheet say "Robin: ¼ serving", and
"Only the children" on a child-only meal.

**Checks** (server `functions/coach/children.js` and `kitchen.js`, device `lib/train/kitchen/child_food.dart` and
`plan_check.dart`; the word lists pinned by `coach_talk_fixture.json`'s `childFood`, the cases by its train9 cases),
after the avoid terms, the first failure the refusal:

1. A child handle the request does not name: `no_child`. Servings for a child who does not eat from the plan:
   `child_meals`.
2. On every meal a child eats, the meal's name and its ingredients' (a leftover's from its source): any word of their
   allergens, `child_allergen`, the hint naming the word and a way out. Milk's words are the label list of §6.6 plus
   named cheeses and dishes; one is excused only straight after a plant word (oat milk, coconut cream, peanut butter,
   dairy-free cheese, bean curd) or straight before "-free", "bean(s)" or "of tartar", so "lactose-free milk", goat's and
   sheep's milk are refused. Soya's words when soya is not allowed; egg's built in; any other allergy by its name and
   aliases. Words match whole, a plural too.
3. Under 5 years: rice drink, whole nuts (ground, crushed or a butter, flour, drink or oil excused), honey, syrup,
   sugar, icing, juice, jam (lemon or lime juice and sugar snap excused), salt, stock, gravy, soy or fish sauce,
   processed meats, crisps, raw jelly cubes; under 16, shark, swordfish, marlin: `child_food`.
4. For a child with a milk allergy, products whose recipe varies (bread, rolls, wraps, crackers, biscuits, cake, pastry,
   pesto, chocolate, spreads and the like) only by a free-from name or a name the parent recorded as checked:
   `child_unverified`.
5. A parent whose intake says they cut out dairy (`body.dairyFree`, "Yes"): no milk word on any meal they eat
   (`milk_free`); the partner whose summary says so (`diet.dairyFree`, sent under "My diet and allergies"):
   `partner_milk_free`.
6. A child who eats from the plan, on each day held to targets: at least 3 meals outside the snack slot
   (`child_meals`), and exactly their `snacks` in it (`child_snacks`), when the request gives the number. A snack is
   any snack-slot meal they have servings of, so checks 1 to 5 hold for it as for a meal. A snack is a plain food
   (banana, oatcakes) written as a childOnly meal with three one-line steps and eaten as leftovers on the later days:
   set_meal_plan has no plain item, and a meal of fewer steps would be refused by an app from before it.

Baked-milk and ladder foods stay out of the plan at any step: the checks refuse every milk word whatever the step.

**The parent.** "Are you cutting out dairy because of your baby?" (`body.dairyFree`, asked only while
`body.feeding` says breastfeeding) puts a meal-guide item in (`GuideTopic.dairyFree`: about 1,250 mg calcium and 200 µg
iodine a day from fortified foods with the breastfeeding vitamin; the protein sources lose dairy), and the food page's
calcium and iodine references become 1,250 mg and 200 µg (`referenceIntake(dairyFree: true)`).

**Models.** A week of meals for a turn that names a child runs on Opus at effort low (`childWeek` in `coach_talk.js`),
with up to 32000 tokens (`CHILD_MEAL_PLAN_MAX_TOKENS`) and the same 330 s. At medium, in three trials (2026-12-13) the
first call alone took 206 to 257 s and 23k to 29k tokens, nearly all thinking, and no week was accepted within the turn,
though every plan passed the safety checks. The kitchen guide's children part now asks for one milk-free, unsalted menu
for the whole family with the child's servings on its dishes, lists the refused words
once, and tells the coach to correct from the refusal rather than add every day up first; the refusal lists every
failure at once. At low, trials of the same household (`functions/tools/coach-children-trial.js`; a breastfeeding parent
cutting out dairy, a partner, a 13-month-old with a non-IgE milk allergy) were accepted within the turn:
four runs (2026-12-13) took 135, 248, 183 and 159 s in all, with first calls of 93 to 132 s and 10800 to 15000
tokens and each fix 34 to 41 s. Their refusals were an ingredient over 5000 ml, a stray key in an ingredient, a "milk"
avoid term on coconut milk, and missed kcal on up to four days at once, each fixed by the next call; the guide and the
shape and avoid hints now name the first three. Every accepted week held no allergen, child-food or milk word on the
child's or the milk-free parent's meals, and none gave the child a snack: three family meals a day. Snacks are now the
parent's number (above); with the 13-month-old set to 2, two trials (2026-12-13) were
accepted within the turn at effort low: 227 s in 4 calls (27800 tokens out) and 146 s in 3 (17600), first calls 110
and 101 s. Every day gave the child 3 family meals and 2 childOnly snacks (banana fingers, soft pear), written once and
eaten as leftovers; no refusal was about the child (missed protein and kcal, `tbsp` as a stray ingredient key, an
ingredient over 5000 ml).
