# Train's coach: the kitchen and the week's meals

An extension of `coach-contract.md` (round 28, from Jack's ask of 2026-12-12: "The coach should be able to come up
with a meal plan for the week designed to hit the personal targets, just like it comes up with the training plan"),
with the same rules: the device and the server both check, code does the arithmetic, and everything stored is sealed.
It is the single-account half of that ask; the household link it was built to allow is the last section. Every number
below is **Claude's choice** unless it says otherwise.

The app sends the capability `train7` beside `train4` and `train6`. Without it the server refuses the request's
`kitchen` whole and the four actions below as `needs_update`, and an app's tools gain them only with all three
(`TOOLS7`), so the function deploys before the app.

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

## The intake

Seven optional questions in the diet section, after `diet.cook`, asked and kept like any other (`intake_bank.dart`):
`diet.skill` (choice: how well they cook), `diet.weekday` and `diet.weekend` (choice: time to cook), `diet.kit`
(multi: oven, hob, microwave, air fryer, slow or pressure cooker, blender, food processor, grill), `diet.cookFor`
(choice: who they cook for), `diet.leftovers` (choice: the same dish twice in a week) and `diet.budget` (choice). They
reach the coach as answers do; nothing on the device reads them.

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
medium with 16000 tokens (Jack, 2026-12-13) and a turn budget of 240 s, 220 s with photos (`MEAL_PLAN_TURN_BUDGET_MS`):
a whole week in one call does not fit 8000, and Opus writes it in about 100 s (trial, 2026-12-13: about 12000 tokens
out, 105 s for the turn). The callable allows 260 s; the device matches the same words (`asksMealPlan` in
`lib/train/coach/talk.dart`, held to the server's by the fixture's `mealPlanAsks`) and waits 265 s
(`coachMealPlanTimeout`). Every other turn keeps its own budget.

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
(`lib/train/kitchen/meal_plan.dart`) under `sealFile`, at most 262144 + 29 bytes. Update changes `sealed` alone. Read by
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
stored `rev` differs; the kitchen page passes it, the coach's writes (`kitchen_apply.dart`) do not yet and are checked
against the `rev` the store's listener last delivered, which a turn that outlasts the other member's change slips past.
A change to a stored document made from no copy is refused. `HouseholdService.changeKitchenItem` and `changeMealPlan`
re-apply a change on the fresh copy instead. `personalKitchenStoreProvider` and `personalMealPlanStoreProvider` are the
person's own stores whatever the household (a leaver's copy goes there).

Not built yet (the coach's part of the household): a plan's meals carry `servings`, so a dish already feeds more than
one; the plan checks read one serving per person, so a household plan checks each member's day against their own
`targets` (each member's request sends theirs), and the other person's summary joins the request under `household`.
