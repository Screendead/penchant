# Food and kitchen

What a person eats and cooks, in Train's code (`lib/train/food/`, `lib/train/kitchen/`, `lib/train/body/`, the food and
kitchen parts of `lib/train/coach/`) with the household's shared parts in `lib/household/`. The Food place is one of the
app's places (`today-and-trends.md`, The shell). The coach's side of food is `docs/fitness/coach-food-photos.md`, of the
kitchen and meal plan `docs/fitness/coach-kitchen.md`, of a household `docs/design/household.md`; training, the coach
and its switches are `training.md`.

## Meals, nutrients and photos

**Photos and food** (`docs/fitness/coach-food-photos.md`; `lib/train/food/`, `lib/train/photos/`,
`lib/train/coach/{album,food_request}.dart`). Photos go into `coachPhotos` (`PhotoStore`) before the message that names
them; meals are `meals` documents (`MealStore`), never state, so an action's meal writes come back from `applyActions` as
`Applied.meals` and are made after the state's transaction. `nutrients.dart` holds the arithmetic and checks the server
repeats, pinned for both by the fixture's `train3` cases. A total always says how much of it is known. Daily reference
intakes are `reference_intakes.dart`, from `evidence.md` §6.4. On the server `functions/coach/food.js` holds the same
arithmetic and checks and the totals each tool result gives, `guides/{food,photos}.md` the rules for reading a label and
talking about a photo. After a change to either guide or to a food tool, draw the labels
(`functions/tools/coach-food-photos.py`) and run `functions/tools/coach-food-trial.js`: it checks every saved figure.
With `train4` (`docs/fitness/one-event.md`) the request marks the meals logged since the coach last spoke, and
`freshWords` in `functions/coach/brief.js` puts them in the turn as background. Its words decide whether the coach brings
food up unasked: after changing them run `functions/tools/coach-fresh-trial.js` and read the replies.

## Logging food: one event's screens

**One event's screens** (`docs/fitness/one-event.md`; `lib/train/food/ui/`, `test/one_event_render_test.dart`,
`test/one_event_ui_test.dart`). `lib/one_event/one_event.dart` logs, changes and deletes; these only show and ask.
`event_flow.dart` is what they share: `tapBar` gives any bar after a tap its line and steps (what went with it and
Change, or "Your coach has one at 14:10" and Same one, or Add food for a habit of something eaten or drunk with no
usual), `changeEntryFood` the sheet that changes an entry's food and `changeMealFood` a meal's one editor (the same sheet, listing
each item's amount for a meal of several), `askCounts` the question asked once
(`CountsSheet`), `sayEdit` one change with one Undo; until it is answered an item counts by what it holds
(`countsByContent`, `lib/one_event/asking.dart`), and `CoachMealRow` asks which habit where two of one kind fit
(`OneEvent.chooseFor`). `showFoodSheet(context)` (`food_sheet.dart`) logs food from
anywhere: Photo and Say or type it go to the coach (`tellCoach`), a food had before is one tap, the last had first; a
meal of several things is offered again whole (`OneEvent.logAgain`, with entries of its own). `CoachMealRow` reads the meal as the log has it now, so a row follows a change made elsewhere, and "It was
another" goes once nothing names the tap. `tickedFor` ticks what a food probably counts as (`fitting`, the same rule an
unasked item counts by): with two habits of one kind it goes by name, else ticks neither, or one drink would count twice; only the habit that led there
starts with it as its usual. The entry's sheet, a saved food, the habit form
(held until Save) and Settings' Coach page ("Each tap your coach sees", `tap_shares.dart`) change the answers later.

## Meal guide

**Meal guide** (`lib/train/nutrition.dart`, `lib/train/home/eating_page.dart`, `lib/train/food/ui/guide_why.dart`;
evidence §6.1 items 26–32 and §6.2; `docs/fitness/diet-evidence-2026-12.md`). `nutritionFor(profile, strengthDay:,
intake:)` returns `GuideItem`s, at most 10, the protein first: each says what to do (`what`), why for this person with
the figures it was worked from (`why`: "1.2–1.6 g per kg for health × your 62 kg, plus 20 g for the milk you make";
"65 kg (a stand-in…)" without a weight), what it does, what it won't do, and how strong the evidence is, each at most
300 characters. The goal (`nutritionGoalOf`) comes from `goals.look`: losing fat is lose, or lose slowly with getting
stronger or building muscle; building muscle alone is gain; anything else keeps. Protein in g/kg: 1.6 floor and
1.85–2.15 for any goal but keep, 1.2–1.6 for keep (Phillips 2016, not the athletes' 1.4–2.0) and over 65, 1.2–1.6 losing
fat with a BMI of 30 or more, menopause tops at 2.2, pregnancy floors 1.2 and 1.5 late. Breastfeeding (`body.feeding`):
floor at least 1.3, aim plus 20 g in the first six months, 15 after, 10 when partly; losing fat alone while
breastfeeding takes 1.2–1.6 plus that (judgement). Energy follows the goal; breastfeeding adds about 500 kcal (400 after
six months, 250 partly), a deficit is at most 500 kcal and waits for 6 weeks, and the weekly loss is at most 0.5 kg.
Breastfeeding brings one item for vitamin D, iodine and DHA (saying creatine is left out and why) and a 200 mg caffeine
cap, as pregnancy does; creatine shows only when neither applies and feeding is not unknown: a baby in the last year
with no feeding answer leaves it out and asks. A vegan diet adds B12 (a vegetarian too while breastfeeding) and sources
by the way of eating. The caveat shows only for one meal a day with a goal of gain or lose slowly. The coach's request
carries the items (`meals.items`, coach-contract.md); Food's "Eating to match" (`EatingPage`) shows each item's
sentence (`NutritionGuide.lines`) under the day's protein. "Why 95–120 g?" under the protein aim, on that page and on
the Day view's energy card (`GuideWhyLink`), opens `GuideWhyPage`: the protein item's reasons in full, then every other
item with its own, and for an unanswered feeding question an Answer it button to the answers page.
`NutritionGuide.taken` ties the creatine and B12 items to their nutrients; under each, `EatingPage` shows what today's
food log holds of it, which only the coach records (`docs/fitness/coach-food-photos.md`, "Supplements").

## Food page

**Food page** (`lib/train/food/ui/`, `/train/food`). The app's Food place (`today-and-trends.md`, The shell), also opened on a day by Today's
line of figures and a rim mark of a meal an older build logged. It has no add button of its own: food is added from the Log button's Food
and the coach. Six tabs (`FoodTab`; the chips scroll sideways): Day, Meals (the week's plan) and Kitchen (Kitchen and
meal plan), Spend (Food spend), Trends and Saved foods; Meals, Kitchen and Spend load on their own, never waiting on the
food log. The open tab and day are `foodViewProvider`'s, reset on a change of user, so a tap elsewhere can open the
place on a day (`FoodPage.open`). *Day*
(`food_day.dart` works it out, pure): energy and protein against the guide, the meals (the latest first, each with the
habits it counted as, each opening its one editor, `changeMealFood`, which holds the meal's only delete; figures nobody has said read "your usual", not "estimate"), then each nutrient with the share
of the day's energy whose food gives it; a nutrient nobody gave is named under "Not known" and never shown as 0, and a
figure with an estimate in it starts with `~`. *Trends* (with a When you eat row at its top): the average is over days with a meal that give the figure, so
an unlogged day is a gap in the chart and not a zero; a part-known day is a paler bar. *Saved foods*: search, figures,
correcting, deleting. It goes back `mealLogDays`, all the log follows. Every write goes through `FoodEdits`: an amount
or a delete through `OneEvent`, which keeps the entries in step, or straight through `MealStore` for a meal that counts as
none, with one Undo, a food through
`intakeStoreProvider` as an edit to the food as it is by then. Each says when the device refused it. A meal the
server refuses, however late, is named in the app's banner: `MealStore.write` returns a `SentWrite` and `settleMeal`
takes it to `rejectedWritesProvider`, for the coach's `log_meal`, `fix_meal` and their undo too. The line gives the
meal's day and time and never its food, since the queued-write journal keeps it in plain text. An edit to a saved food
made offline is held by `CoachIntakeStore` in memory and retried: refused then, it is named in the same banner
(`heldEditRefused`); if the app quits first it is lost, which the page says as it is made (`FoodEdits.offline`). Meals hold their own figures, so correcting a food changes none. A correction passes `checkNutrients`, the
coach's own check, in plain words (`foodTrouble`). Meals from an older build's `coachState.meals` are read-only. Until
the journal key loads the page shows loading, never an empty day.

## When you eat

**When you eat** (`lib/train/food/clock/`). Off by default behind Settings > Preview > When you eat; a row on Food's Trends
tab opens it. `eating_clock.dart` (pure) reads only `foodLogProvider`: a meal before 04:00 belongs to the day before, times use circular
statistics (23:30 and 00:30 are an hour apart), the page draws figures only from 10 counted days or more (`clockMinDays`), the usual first and last meal are medians over the latest 28 days with two meals or more, and
the weekend shift and the change against the 28 days before show only when their 90% bootstrap interval allows it (6 weekend days and 15 weekdays
for the shift). The page lists each day back 100 days as a bar from first to last meal on a 04:00-to-04:00 axis. It is descriptive: no target
window, no fasting language. Nothing is stored or sent, and no rule, index or Health read is involved.

## Kitchen and meal plan

### The kitchen and the week's plan

**Kitchen and meal plan** (`docs/fitness/coach-kitchen.md`, the contract; `lib/train/kitchen/`,
`lib/train/coach/kitchen_apply.dart`, `functions/coach/kitchen.js`, `functions/coach/guides/kitchen.md`). The coach
records the kitchen from photos (`kitchen_set` for a whole fridge, freezer or cupboard, `kitchen_add`) and takes out what
a cooked dish used (`kitchen_use`), so the list stays true without daily photos; `set_meal_plan` writes a Monday-to-Sunday
week of meals built to the meal guide's protein and fat (`MealTargets`, sent as `kitchen.targets`) and an energy figure
the coach states, checked on both sides (`plan_check.dart`, the fixture's train7 cases), never naming a food it was told
they avoid. Each item is a `kitchenItems` document and each week a `mealPlans` document, sealed in the file envelope
and never part of `coachState`, so a household could later share them (the contract's last section). Like weigh-ins,
the writes come back from `applyActions` and are made after the state, settled into the banner; none leaves an undo.

### Meals, kitchen and shopping list in the Food place

The Food place shows the week's meals (today first; a meal's recipe; "Tell my coach" opens the coach's composer
prefilled, so the coach logs it and takes what it used out of the kitchen; today's meals also carry "I had this", which
logs it and takes its recipe out of the kitchen itself), the kitchen (editing only: rename, amount, place, remove) and a shopping list (`shopping.dart`:
the plan's cooked meals to Sunday less the kitchen, matched by name; a spoonful is never to buy) with Share. Its lines
tick off as bought: a tick adds the line to the kitchen and records what it added, unticking takes that back, and the
ticks are a second sealed field `ticks` on the plan document, written by a plain update so they queue offline, reset by
the plan's `at` (`shopping_ticks.dart`; the contract's "Ticks"). With "Your supermarket" set (the profile's sealed `supermarket`),
each line links to that shop's search for it (`supermarket.dart`, `openLinkProvider`, url_launcher).

### Buying and the budget

Seven optional diet questions
(`diet.skill` to `diet.budget`) tell the coach how they cook. Settings > Food's "Buying" and "Weekly food budget" (the
profile's sealed `buying` and `foodBudget`; `food_pages.dart`) reach it as `kitchen.buying` and `kitchen.budget`
(`train8`): from the kitchen alone a plan may use only what the kitchen holds, a budget needs every bought thing priced
and the total within 110 % of it, both checked on both sides; the plan, the meal and the list show the coach's prices as
"est." with the total beside the budget (`cost_line.dart`; `coach-kitchen.md`, "Buying and the budget"). A message asking for a week of meals gets 24000 tokens.
After changing the guide or the tools, run `functions/tools/coach-kitchen-trial.js` (three turns).

### The cookbook

The cookbook (`cookbook.dart`, `ui/cookbook_page.dart`; the first row of the Kitchen and the last of the Meals links card, neither counting
its dishes, since a count would open the year-long watch) folds the plans of the
last 52 weeks (`cookbookPlansProvider`, the same query as `mealPlansProvider` with an earlier `since`; a household store
gets an instance of its own so its write `rev`s are not the book's) into one entry per dish: cooked meals on days up to
today, matched by `sameName`, the latest day's recipe kept. Its "last" says today, yesterday, a weekday within the
week, else the date. A household's cooked marks give "Cooked N times, last by you
or the other member"; without marks (any personal plan) it says "Planned", never "Cooked". A recipe shows no prices
(they were for their week); "Cook it again" opens the coach with a draft asking for it in next week's plan. Nothing is
stored; in a household only the household's plans are read, not ones written before joining.

### Children

Children (`train9`; `coach-kitchen.md`, "Children"; `children_pages.dart`, `dependent.dart`, `child_food.dart`): each
child the household cooks for is a sealed `dependents` document (a household shelf in a household), sent as
`dependents` by `c<n>` with age in months; set_meal_plan's `children` and `childOnly` give their servings, and both sides
refuse their allergens' words, under-5 foods and unchecked products on any meal they eat, and milk words on a milk-free
parent's meals (`body.dairyFree`). `functions/tools/coach-children-trial.js` is the household-and-child trial.

### In a household

In a household (`train8`; `coach-kitchen.md`, "The coach in a household") the request's `household` carries the shared
kitchen (`k<n>`) and plans (`s<n>`, each meal's cook, portions and cooked mark), the partner's summary as their switches
allow and the last 48 hours of uses, under `you` and `partner`, never a uid; `kitchen` keeps only this person's targets.
`set_meal_plan` gains `partnerKcal`, `portions` and `cook`, each person's day checked on their own servings; `cooked`
marks a planned meal and takes its uses in one transaction (`lib/household/household_cook.dart`), the second coach
refused as `already_cooked`. Each member's phone keeps its summary (`lib/household/household_summary.dart`,
`householdSummaryWriterProvider`). `functions/tools/coach-household-trial.js` runs one two-person week.

### I had this

"I had this" (`plan_log.dart`, `ui/had_this.dart`) logs today's planned meal at once through `OneEvent.logAgain`,
offline too, with Undo: one item named after the meal, `serving` unit, the plan's per-serving figures (a leftover's from
its source) times the person's servings (their `portions` entry by uid in a household plan, else 1; none for a meal
they eat none of or only the children eat). Then it takes the meal's whole recipe out of the kitchen
and marks it cooked (`made`), unless it is a leftover or marked already, when it only logs (`had_this_kitchen.dart`).
`recipeTakes` (`kitchen_take.dart`) matches ingredients to items by name and measure as the shopping list does
(`recipeNeeds`): a spoonful is a staple and never taken; of several items of a name the soonest use-by goes first, then
fridge, cupboard, freezer. An item short gives all it has, so nothing goes below nothing; one not held, or held with no
amount or in another unit, is left alone; the bar names each. Each item's arithmetic is `takeFrom`, the same function
the coach's `kitchen_use` and `cooked` use. Alone, the plan and items are plain writes made on the device at once and
settled in the background, so they queue offline. In a household it is the coach's `cooked` transaction
(`cookInHousehold`, `via: person`), so a meal cooked once for both is taken once: the second phone, or a coach after
it, finds the mark and takes nothing; its uses join the member's summary as the coach's do. That transaction needs a
connection: offline in a household (`offlineProvider`, so none is started) the meal is logged and the kitchen and mark
are left, and the bar says so. The kitchen is read before the sheet closes; with no copy loaded nothing is taken or
marked. Undo removes the log and puts back what each item gave (`putBack`: the item as it was when nothing changed it since, else
the amount added, made again when gone), and unmarks the meal while the mark is still this tap's (`uncookInHousehold`
in a household; the summary's uses go too). The row and the meal sheet then read "Had at 13:05", matched by name
against the day's logged meals (the coach's too), and the coach draft says it is logged, and out of the kitchen when
it is marked cooked. The coach's request shows a cooked mark only in a household plan (`cooked: true`); alone, the
draft's words are what tell it. Tests: `test/had_this_render_test.dart`, `test/had_this_kitchen_test.dart`.

## Food spend

**Food spend** (`lib/train/food/spend/`; storage in `data-model.md`, Food spend). "Log a
shop" (`showShopSheet`) records a food shop's total, typed or read from a photo of the receipt, with an optional shop,
note and day; it is opened from the Food place's Spend tab and from the Log button's Food sheet (no wedge of its own:
the fan holds eight). The receipt is read on the iPhone by the label reader (`labelSourceProvider`, Vision's text
recognition; nothing kept or sent), and `readReceipt` proposes a total only when every line naming one agrees, else
offers each figure to tap; the person saves it. The Spend tab shows this week's total and the four weeks before it,
against `weeklyFoodBudgetProvider`, the Settings > Food budget when it is in the spend's currency, and each shop of those weeks to edit or
delete. The coach is sent the weekly totals only (`spend`, `train7`; `docs/fitness/coach-contract.md`), never a shop,
note or day; stills in `test/food_spend_render_test.dart`.

## Household switches

**Household switches** (`TrainingProfile.householdName`, `householdShares`, `householdShareSeen`; sealed profile
fields `householdName`, `householdShareOff`, the switches turned off, and `householdShareSeen`). The three parts a household member's summary
may carry to the other member's phone and from there to their coach: diet and allergies, nutrition targets, cooking
(`HouseholdShare`). All on by default, but a part goes only once `householdShareSeen` reaches `householdShareWords`
(1), the version of the words on "What you share" (`lib/household/ui/share_page.dart`), which the person agrees to at
the end of pairing or by turning a switch in Settings > Household; a wider version is agreed to again before more
goes (`sharesWithHousehold`). The same page sets the name the other member sees. `householdSummaryWriterProvider`
(`lib/household/household_summary_providers.dart`) writes the summary from these alone. With no Train profile the
switches cannot be saved, and nothing is shared.

## Weigh-ins

**Weigh-ins** (`lib/train/body/`, `test/weigh_in_test.dart`, renders in
`test/weight_render_test.dart`). Each weigh-in is a `weighIns` document (`data-model.md`, Train): its time to the
minute, kg and optional waist, neck and hips in cm, sealed in the file envelope; `via` says whether the sheet,
settings or the coach made it. `weighInsProvider` reads them all by owner and sorts by the sealed time.
`bodyKgProvider` is the weight Train reads everywhere (the meal guide, readiness's alcohol bands, the coach's
`profile.bodyKg`, settings): the latest weigh-in, else the profile's undated `bodyKg`, which is kept as it was and never
rewritten. About you shows that weight; a changed one is saved as a weigh-in now (`via` settings), never into the
profile. First run asks no weight, and an intake `body.weight` answer still updates the profile's number, which any
weigh-in outranks.

*The editor* (`WeighInSheet`, `showWeighInSheet`) is one sheet for a new weigh-in and for changing or deleting one
(Undo brings a deleted one back): weight in the person's unit (kg or lb, from Units), when (date and time pickers,
never ahead), and a "Tape measurements" switch with the sites DoD Instruction 1308.3 names (the waist at the navel for
a man, at its narrowest for a woman, hips for a woman only, the neck below the voice box; waist and neck when the
intake has no sex). It opens from the Log button's Weight wedge (only once a training profile exists), the weekly
notification, the weight page and About you's "Every weigh-in".

*The weight page* (`WeightPage`, `/train/weight`, from Progress's Weight card above Photos): 1 month, 3 months, 1 year
or all; weigh-ins as filled points and Health's days of `bodyMass` (`bodyHealthProvider`, five years back, iPhone only)
as hollow ones against real time, and a trend line (`weightTrend`: an exponentially weighted mean whose weight halves
each week, taken over the whole history and then cut to the range; evidence §8.1). A Health day with a weigh-in on it
is left out. Then body fat, "estimated": the latest Navy estimate from a weigh-in's tape (`navyBodyFat`, sex and height
from the intake) and the latest `bodyFatPercentage` a scale wrote to Health, each with its date and method, `~` and
rounded, under one line on accuracy (the tape within about 3 to 4 points, a scale moving with water); no ranges,
colours or advice. Then the 10 latest weigh-ins, Earlier for the rest, each opening the editor. Penchant writes no
weigh-in to Health: `bodyMass` is in `readTypes`, and Health writes stay out of it (`insights.md`), so a weigh-in never
comes back as a Health point either.

*The weekly notification* (`weigh_in_notice.dart`) is the iPhone's alone, since the scale is not beside a Mac. Its
setting (a switch, on by default, a weekday and a quarter hour from 05:00 to 23:00; Monday 08:00 to start) is kept in shared_preferences per
uid on the device, so an older build saving the profile cannot switch it back on; it sits in Schedule under the
sessions' switch. Once a training profile exists it is scheduled at the next 4 such times (ids 6080 to 6083, so a week
without opening the app still leaves some), skipping a day that already has a weigh-in. Title "Weigh-in", body "Step on
the scale and log it.", never a number; "Log weight" and a tap bring the app forward (`pendingWeighInProvider`, which
`TrainHost` answers with the sheet once the journal key can seal it); "Later" does nothing.

*The coach* is sent them as Train data, as it is the food log (coach-contract.md, `body`), and logs one with
`log_weight`; a scale's body fat goes only under the Health switch at words 5.
