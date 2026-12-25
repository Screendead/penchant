# Food and household

The rebuild's design for what a person eats, cooks, buys and weighs, alone or with one other person. It follows the
spine (`README.md`): decisions 1 to 5, the five seams, coexistence with the frozen app. Feature-map rows are cited as
"Food n" (`../feature-map/food-and-kitchen.md`). Debt rules are cited as "rule n" (`../feature-map/debt-lessons.md`).

## 0. The one change that shapes the rest: food stands on its own

Today food, the kitchen, the plan, the meal guide and weigh-ins hang off Train's profile. The server refuses kitchen
and plan actions as `no_kitchen` without one (`functions/coach_talk.js:1950-1953`), the app refuses the same
(`lib/train/coach/actions.dart:2163-2179`), and the Log button shows Weight only once Train exists
(`lib/homepage.dart:327`). Jo-2 got a good plan in chat, was told it saves only after Train is set up, and stopped
(`../../uat/2026-12-17/jo-2.md`, step 10).

In the rebuild **no food feature reads the training profile** (rule 4). The few answers the nutrition goals need are asked
in Food or by the coach (section 9). The acceptance test is rule 4's test: with no training profile, a new account logs
a meal, saves a food, adds a kitchen item, saves a plan, ticks a shopping line, logs a weigh-in and opens the nutrition goals,
both from the screens and through the coach. Each must work.

## 1. What the person sees

- **Log › A meal** is a three-page flow (`themes-and-design.md` 4a; prototype `#log-meal/*`). Page 1, **what**: a
  "type or say it" field, "Read a label" as a quiet line, and up to five **recent foods** and whole meals, one tap each,
  offline (Food 1). Page 2, **how much**: one large stepper in servings, the time as a quiet line. Page 3, **check and
  save**: the items with energy and protein, **Save** the only write. Nothing is saved on an early tap, which fixes
  Jo's sheet that closed under her finger (`../../uat/2026-12-17/jo.md`).
- **Today.** Meals and sessions sit on the dial's rim in ink. The day's meals, energy and protein against the aim
  (Food 5) are on The day, one tap on the dial (`today-and-needs.md` section 4). "Tonight: salmon traybake" is the
  "next" line, and a Need card from 16:00 with its use-first items; "Weigh-in" is a Need (section 12).
- **Food** (the place, for people who chose food) follows the focused-page rule (prototype `#food`): one headline
  (tonight's dinner), one primary, then rows: **Day** (any of the last 100 days), **Foods** (saved foods and the
  cookbook's dishes), **Kitchen**, **Week** (the meal plan, shopping list under it), **Log a shop**, the week's shops
  as one quiet line, and **Food settings** (setup answers, supermarket, household, children; the buying and budget rows are cut, Food
  12). Spend,
  Trends and the cookbook are no longer tabs (Food 6, 13, 14).
- **Coach.** Every food action works through the coach, with cards: "Logged: porridge, 2 coffees. 31 g protein. Edit",
  "Saved: Oat milk. Edit", "This week: 7 dinners. Open plan", "Shopping list: 14 items. Open", "Your protein aim:
  110 to 140 g. Why?". When the coach is opened from Food's "type or say it", the composer's suggestions are food
  ones, not training ones (Jo-2's request; Food 1).

## 2. Logging a meal

One record, four doors (a fifth, the meal photo, is cut: Food 2, `cut-list.md`, approved 2026-12-18). Every door ends in the **logging pipeline** (owner `logging-and-inputs.md`) through one action,
`meal.log`. A meal is a `meals` document (sealed file envelope), as today. A coffee that is also a habit entry stays
one event that counts as both, as today (`docs/fitness/one-event.md`).

| Door | What the person does | Who answers | What leaves the device |
| --- | --- | --- | --- |
| **Recent and saved foods** | One tap on the meal flow's first page, or "same as yesterday's breakfast" | The phone | Nothing |
| **Typed or said** | "Two coffees and a cheese sandwich", "porridge at 8, soup at 1, curry at 7" | The phone tier first; Claude when the phone cannot match every item | Only on the Claude path: the words, plus the food context in section 11 |
| **Label read** | Photo of a nutrition panel | The phone (Vision) | Nothing, unless the phone cannot read it and the person sends it to the coach |
| **Meal photo** (cut, Food 2) | Photo of a plate, up to 6 per message | Claude | The photos (re-encoded, metadata stripped) and the turn's context |
| **Telling the coach** | Anything in the conversation | The coach pipeline | As the coach pipeline says |

**Typed meals split.** Jo-2's three meals were saved as one lump. The rebuild proposes one meal per time named, at
the time said. Where no time is said, the default is the person's usual time for that meal from "When you eat", else
08:00, 13:00 and 19:00. The proposal shows as the meal flow's check page, one row per meal. The person can change the times before
saving (Food 1, "What users wanted").

**The phone tier for food** (decision 4). A typed line is matched on the phone against saved foods and recent meals,
by id once matched. "Two coffees and a sandwich" logs at once and offline when "coffee" and "sandwich" match saved
foods without doubt. Any unmatched item sends the whole line to Claude; the phone never guesses figures. Whether
Apple's on-device model (Foundation Models, iOS 26, Apple Intelligence devices only) parses the line or a plain
grammar does is `coach-brain.md`'s call. Food supplies the matcher and the saved-food index. With the coach off, a
typed meal that matches nothing is saved as a meal with its words and no figures ("figures not known"), which Jo asked
for. The Day view lists it under "Not known", never as zeros.

**Label read on the phone** (Food 1's label door; logging 32, kept by Jack, 2026-12-18). It is one full-window flow of three steps, with no sheet and no stacked buttons:

1. **Camera.** The whole window is the viewfinder. It reads as soon as a panel is steady; a shutter is there for a
   panel it does not catch. A quiet "Type it instead" is the only other control.
2. **Confirm.** One page: the name, the figures per 100 g and per serving, each marked read, and **Save** as the one
   primary. A figure the reader did not get shows as an empty field, never a guess.
3. **Done.** Back where the flow started, with the bar and Undo, and the food filled in there.

It opens from the Log chooser's "Read a label" row, the habit form's strength line and the amount flow's "More" at
M2, and from the meal flow's first page and Food › Foods ("Add from a label") once meal logging ships. The same flow serves drink strength (`logging-and-inputs.md` section 3).
Vision's `RecognizeDocumentsRequest` (iOS 26) reads a still frame as a document with
tables. The phone looks for the nutrition table's per-100 g and per-serving columns, then shows a proposed saved food
for the person to confirm. It runs the same nutrient checks as the server (`checkNutrients` today), so the figures
are checked the same way whichever side read them (rule 1, rule 3). If no table parses, the person gets one
button on the confirm page, "Ask the coach to read it", which sends the photo. This merges the label reader and the coach's label reading
into one door (Food "One logging door" merge). It is checked against Apple's documentation for the request. How well
it reads real UK and EU panels is **inferred**, so the build-order milestone includes a device run over a photo set
(rule 10).

**Photos to the coach** (Food 2) were cut (`cut-list.md`, approved 2026-12-18) and are back: "I want to keep … photos the coach
can look back at" (Jack, 2026-12-25). Up to six a message, kept sealed in `coachPhotos` as the older app keeps them, with a page of
all of them (`App/Photos/`, `docs/architecture/server.md`). The design kept for a later build: meal, label,
shelf and receipt photos use one attach control. Mac paste and drop waits for the Mac build (settled:
later).

**Meals and habits.** A food item counts toward a habit by the one-event rules as today: the question asked once, and
`chooseFor` where two habits of one kind fit. The debt `meals-logged-before-log-once-stay-uncounted` is closed by rule
2: a meal links to its entries by id, and a one-time pass counts old meals by the same rule when the person first
answers the question.

**Undo.** Every meal write has an Undo (`meal.log`, `meal.fix`, `meal.delete`), from the screen and from the
coach. The coach's undo works by action id, not by "the last thing", which fixes `coach-undo-refused-after-it-was-another`
(rule 3; owner `coach-kit-and-actions.md`).

## 3. Saved foods

Food 3, Improve. A saved food is a name, a basis (per serving, per 100 g or per 100 ml), the nutrients known and
whether each was read, estimated or said. Code does every sum, and the model never adds up (as today,
`lib/train/food/nutrients.dart`).

- **Where they live today**: inside `coachState` (`../inputs-inventory.md:34`), so they are tied to the coach's document
  and its `rev`. The rebuild keeps reading them there, because the frozen app writes them there (decision 1). Edits go
  through the store's durable queue like every other write. That closes `offline-saved-food-edit-lost-on-quit`
  (rule 7: the edit survives a kill).
- **Add by hand**: name, serving and any figures the person knows. No coach needed.
- **A cooked batch** (Food 4) is cut (`cut-list.md`, approved 2026-12-18); a saved food with a portion count does the job. The design,
  kept for a later build: coach-led. "I made chilli: 500 g mince, 2 tins of tomatoes…" becomes a saved food
  per portion or per gram, and the ingredients come out of the kitchen. It shows as one card with an Edit link. In a
  household the batch goes on the household's `batches` shelf, as today.
- **Correcting a food changes no past meal.** Meals hold their own figures, as today.
- Deleting a food leaves the meals that used it intact. A test checks the rule (rule 2).

**Seam:** the store must queue a `coachState` edit durably and settle it against `rev` (owner
`data-sync-and-sealing.md`).

## 4. The day's nutrients, protein and when you eat

**The Day** (Food 5, Improve). It keeps today's honest maths: energy and protein against the aim, then each nutrient
with the share of the day's energy whose food gives it. A nutrient nobody gave is named under "Not known", never shown
as 0, and a figure with an estimate in it starts with "~". The figures come from one function, `FoodDay.of(meals, day)`.
Today's protein line, the Day view, the coach's totals and Trends all call it (rule 1, with a test that greps for a
second sum). The 320 pt overflow vanishes with native Dynamic Type; screens are tested at the largest text size
(debt-lessons, "items that vanish").

**One day rule.** Today the Day view uses calendar days and "When you eat" puts a meal before 04:00 on the day before,
so Kemi saw two answers for one night (Food 5, 7). The rebuild uses **one** day rule for all food (spine 3a, decision
4): stored day keys stay local midnight, as the data contract requires, and the late-night window to 05:00 is the one
engine rule, owned by the engine's `DayModel` (`insights-and-models.md`), so a 00:30 snack belongs to the evening it
ends in "When you eat". The Day view and the Day's totals stay on the stored local-midnight day; "When you eat" and
"last night" read the 05:00 window. The Flutter app's 04:00 for "When you eat" becomes a named parity difference.

**Trends** (Food 6, Merge). Nutrient series join the app-wide Trends beside habit series, with one meaning of
"average": over days that have a meal giving the figure. An unlogged day is a gap, never a zero. Owner
`today-and-needs.md` (History); Food supplies the series.

**When you eat** (Food 7, Improve). It comes out of Preview (rule 5: no Preview switch ships). It keeps the method:
circular statistics, medians over 28 days with two meals or more, a 10-day minimum, the weekend shift only when its 90%
bootstrap interval allows. It also keeps the stance: no target window, no fasting words. It adds Kemi's line: "You ate
after 22:00 on 4 of the last 28 nights". Rows are labelled by real date. It is reached from the Day, from food Trends,
and as a coach card ("When do I eat?"). Nothing is stored or sent. The statistics' calibration is owned by
`insights-and-models.md` (rule 11).

## 5. The kitchen

Food 8, Improve. Each item is a `kitchenItems` document (personal) or `households/{hid}/kitchenItems` (shared): a name,
a rough amount and unit, where it is (fridge, freezer, cupboard) and an optional use-by. That shape is unchanged.

- **The coach keeps it true** (shelf photos are cut with Food 2): from talk (`kitchen.set` replaces one place, `kitchen.add` adds, `kitchen.edit`
  corrects an item), and from
  cooking (`kitchen.use`, the same `takeFrom` arithmetic that "I had this" uses).
- **The person adds by hand.** An empty kitchen is no longer a dead end (Jo, Jo-2 step 12).
- **Every kitchen action has an Undo**: the item as it was before, by id. Today none has one
  (`../today-coach-reach.md:151,239`).
- **Refusals have words** (rule 6): `no_item` reads "There's no oat milk in the kitchen", and `kitchen_full` reads
  "The kitchen holds 200 items; remove some first". A test fails on a generic fallback for any known reason.
- **No more name matching** (rule 2). A recipe ingredient, shopping line and kitchen item link by item id once matched.
  Name matching is only the first proposal, and a match the person corrects is remembered. This closes
  `shopping-list-matches-by-name-only`. A two-day breakfast takes its share per day, not all on day one
  (`multi-day-breakfast-takes-everything-on-day-one`): `takeFrom` is given the servings for that day.

## 6. The meal plan, the cookbook as a picker, "I had this"

**The week** (Food 9, Improve). A `mealPlans` document per Monday, personal or on the household shelf, as today. It is
planned two ways:

1. **By the coach** (the main route). "Plan dinners Friday to Sunday" gives a plan of only those meals. The checks that
   hold today stay on both sides: the guide's protein and fat, the stated energy, avoided foods and allergens (the fixture's
   train7 to train9 cases; the buying level and budget are cut with Food 12). The plan arrives as a card. A long plan streams progress ("Planning
   Friday…") instead of a silent wait of minutes. Jo-2 asked for this, and `meal-plan-turns-near-their-time-budget` needs
   it: the new food endpoint plans **one day per step** within the turn and checks each day, so one bad day is retried
   alone (inferred to fit the budget; the build-order trial measures it). The prefilled "Make me a meal plan for next
   week." is gone. The composer starts empty with suggestions.
   The plan opens as the **dinners flow** (prototype `#dinners/*`; `coach-kit-and-actions.md` 6.3): "Three of you
   are eating" with each child's ladder step shown as set by a parent on a dietitian's advice (the flow never offers
   to change it), then one dinner per page with its tags as chips under the name ("Milk-free" or the allowed form,
   "Vegetarian", "30 min"), never as a sentence, with `Keep` or "Another idea" (which replans that day alone), then
   "The week": one page with the week already scheduled (who cooks, when, who eats when), only the days with a
   conflict highlighted, and **Add to calendar** (dinner scheduling, below). The first plan asks the dinner time
   once, on its own page before "The week". The phone runs the checks again before saving and says nothing about it
   unless one fails. The old "Who preps?" and "Who is eating?" pages are gone (prototype `#dinners/*`).
2. **By hand.** Tap a day's slot and get a picker with three lists: **Dishes you've had** (the cookbook), **Saved
   foods**, and **Type a name**. This is what Jo asked for. The Cookbook page is cut (Food 13, `cut-list.md`, approved 2026-12-18); whether "Dishes you've had" stays in this
   picker as its one remnant is not settled by the cut list. It stays
   derived from the last 52 weeks' plans, so nothing is lost. "What did we have that the kids liked?" is answered from
   the same list. A dish picked for a child allergic to milk carries the confirmed milk form of its recipe from the
   plan it first came from (Jack, 2026-12-20: "Carry the form over"); `mealPlan.editMeal` copies it from the named
   source meal when the name and ingredients match, and the coach cannot name a source. With no confirmed form the dish
   is not offered to that child.
   **Type a name** (Jack, 2026-12-20): the coach writes the recipe for the typed name in the background (a `planDay`
   turn naming the day and the dish) and it joins the plan under the name as typed, through the same plan checks as a
   coach-planned day, with an Undo. Offline the name is kept in a sealed device file (`typed-dinners`) and the Week
   row shows it as "Offline"; it is filled at the next connection. A refused recipe leaves the row "Not added", and
   the picker says why when opened. No server change: master's `planDay` trigger and `plan_meal` tool serve it.

**What each dinner shows** (Jack, 2026-12-18). On its page in the flow and on the plan:

- **Tags as chips**: diet and allergen words ("Milk-free", "Nut-free"), time to cook, "Uses spinach". A chip comes from
  the same checks that pass the meal, so a chip can never claim what the checks did not test.
- **Macros per 100 g**: energy, protein, carbohydrate and fat, marked **calculated** when every ingredient has known
  figures (saved foods, labels, the curated table), else **est.** with the estimated ingredients listed one step in.
  Code does the sums from the ingredients; the coach only supplies figures for an ingredient with none, marked est.
- **Each person's portion**: one row per eater, in grams ("You 450 g · Partner 380 g · Child 200 g", with the names the household uses), from each adult's own
  aim and each child's age.
- **Your macros for your portion**: the reader's own portion times the per-100 g figures, shown beside their day's
  aim. Each phone works this out for its own reader (rule 1, per-person figures below).
- **The workout it goes with**, where that day has a planned session: a small card (session name, time, length; tap
  opens it). Nothing else. No sentence about training on the meal page ("Run-walk day: ready when you are back" is
  the kind of line that goes).

Storage: the frozen app refuses unknown keys inside a plan's meals, so per-100 g figures, their basis, the tags and
each eater's portion go in a sibling document keyed by the meal id (section 7's rule), sealed like the plan, on the
household shelf in a household. The per-100 g figures and the dish's total weight are the source; the meal's stored
per-serving figures are derived from them on save, for the frozen app, and never edited apart (rule 1). Each eater's
grams are worked out by the phone that plans, from the targets each member shares on the household's `settings/food` shelf (the nutrition-targets
switch; with it off, that person gets one plain serving), and stored as the portions; another phone reads them, it does not recompute another person's aim.

**Dinner scheduling** (Claude's design, 2026-12-18, answering Jack's questions on the old "Who preps?" and "Who is
eating?" pages: how prep times are chosen, whether they bend around calendar events, and when the other person eats
when only one is picked). The flow schedules the week itself and asks only about conflicts.

- **One dinner time.** The household has one dinner time, for example 19:00. It is asked once, on its own page the
  first time a plan is made, and changed in Settings › Household › Dinner time (a person alone: Food settings). No
  block's time is picked by hand.
- **Prep from the recipe.** Each recipe has its own active prep minutes (its "30 min" chip). The cook's prep block
  ends at dinner time and starts that many minutes before.
- **Busy spans.** Each phone reads its own calendar's busy spans (start and end, never titles). With the household
  calendar switch on, each phone also shares its evening busy spans (14:00 to midnight, the next 14 days; inferred
  window) with the household, so the planning phone sees both people's evenings. Storage and rules: below and
  `data-sync-and-sealing.md`'s additions table.
- **Each day.** Everyone home at dinner time eats together at dinner time, children included, and one person cooks:
  alternating by default, or whoever is free. If the cook is busy over the prep block, the other free person cooks.
  If both are busy, prep moves earlier that day into a free gap of the right length; if there is none, the day is
  highlighted.
- **Someone out.** A person busy over dinner time is not an eater that day. Their portion is cooked only if they
  choose **Save me a portion** (on the day's row, either phone). Their eating block is then the first free time after
  their busy span, to reheat. A day with someone out is highlighted until it is answered or left.
- **One page.** "The week" shows each day as one row: the dish, who cooks and when, who eats and when. Only
  highlighted days stand out, each with one tap to change (another cook, another prep time, save a portion). Then
  **Add to calendar**. No other page asks who cooks or who eats.
- **A partner on the frozen app** shares no spans. Their evenings are unknown, treated as free, and never
  highlighted. Same with the household calendar switch off on either phone.
- **Stored.** The cook goes in the plan meal's existing who-cooks field, so the frozen app's Tonight shows it. Prep
  start, prep minutes, eaters, saved portions and each block go in the meal's sibling document. The dinner time is a
  new household shelf document, `settings/dinner`; each member's shared spans are one document per member,
  `eveningSpans/{uid}`, written only by that member. Both are sealed under the household key and the frozen app never
  reads either. A person alone keeps the dinner time in `accountState`'s profile and shares no spans.

**Add to calendar** writes two kinds of block per dinner: **prep** for the cook and **eating** for each eater, at the
times above. On a phone each person adds only their own blocks.

- **Where they are written.** Each phone writes only to its own calendar. The blocks live in the plan's sibling
  document with `for` (a household member, never a uid in the event), so the other member's phone offers their own
  blocks when they tap Add to calendar.
- **The link back.** Each event's URL field holds a `penchant://` link carrying only ids, never content:
  `penchant://recipe/<householdId>/<planId>/<mealId>/<kind>` for a household plan and
  `penchant://recipe/me/<planId>/<mealId>/<kind>` for a personal one, where `<kind>` is `prep` or `eat`. It opens the
  recipe page in Penchant. There is no universal link and no hosted domain: an association file would need a
  production Firebase Hosting deploy. Whether Calendar opens a custom-scheme URL from an event's URL field is
  inferred, to be checked on the Simulator. The pages show no copy about the link. It works
  on either member's phone because the plan and its sibling document live under the household key, which both
  members hold: each phone opens the same shelf with its own wrapped copy of the key. A phone without that key (not
  a member, or locked out) opens a plain "This recipe is not shared with you" page. The URL holds no dish name, so
  nothing of the plan is in the link itself. The scheme is registered by the app (owner `watch-and-system.md`).
- **Re-planning never duplicates.** Each event carries the meal id and block kind in its URL. On re-plan, Undo or a
  changed time the phone finds its own events by that URL in the plan's week, then moves, updates or deletes them;
  it never adds a second copy. A block whose meal was removed is deleted.
- **Access** (EventKit names from Apple's documentation as recalled; to check against it when built). Finding its own
  events again needs reading, so this is **full access** to events
  (`requestFullAccessToEvents`, with an `NSCalendarsFullAccessUsageDescription` that names both uses), not write-only
  access: write-only access cannot read events back, so a re-plan could not find what it added. The same access
  serves the busy-time reads Insights and the coach already use. It is asked the first time the person taps Add to
  calendar, or connects the calendar for busy times, whichever comes first.
- **What the consent says.** The coach consent's calendar row changes from "busy times only" to "Reads busy times
  only, never titles. Adds the meal blocks you choose." The household's "What you share" gains a fourth switch,
  **Calendar: evening busy times** (off by default), asked when the household first plans with a calendar connected.
  The Add to calendar page carries no line about any of this.
- **What leaves the device.** Busy spans to Claude under the coach consent's Calendar tick, as today. With the
  household calendar switch on, this phone's evening busy spans (start and end only) go to the household, sealed
  under the household key, readable by the other member's phone and not by the server. The event titles Penchant
  writes (dish names) sit in the person's calendar outside Penchant's sealing, carried by whatever syncs that
  calendar. Both lines are on "What leaves the device" (`history-and-settings.md` 7.2), not on the flow's pages.

**Plan undo**: saving a plan keeps the week as it was, and Undo restores it. Any plan write, coach or hand, has one.

**"I had this"** (Food 10, Improve). One tap on tonight's row on Today or on the plan logs the meal, takes the recipe
out of the kitchen and marks it cooked. It is offline-safe when alone. In a household it needs a connection because it
is a transaction; offline, the meal is logged and the kitchen is left, and the line says so, as today. Through the coach
it is one action, `mealPlan.had(plannedMealId)`, not a name-matching side effect ("I had the fajitas" resolves
to the meal id on the phone tier). The cooked mark works for a person alone as well, so the cookbook's "Cooked N times"
counts for everyone (`cooked-mark-household-only`).

**Per-person figures** (rule 1). The plan stores each meal's per-serving figures. Each reader's screen multiplies by
**their own** servings and compares with **their own** aim, worked out on their phone from their own guide. The plan's
stored `kcal` is never shown as the reader's target (`household-meals-page-shows-the-planners-target`). The portion
rows above follow the same rule: each eater's grams come from their own aim, and only the reader's own macros are
shown as theirs.

## 7. The shopping list

Food 11, Improve. It is derived as today: what the plan's cooked meals to Sunday need, less what the kitchen holds. A
spoonful is never to buy. Ticks are the plan's sealed `ticks` field, last write wins, and a tick puts the line in the
kitchen. New in the rebuild:

- **Lines added by hand** ("bin bags", "more milk"). They need storage the frozen app never reads: a personal
  `shoppingLists/{uid}` document and a household `settings/shopping` shelf document. Both are sealed, and both are new
  rules (a new collection, and a fourth allowed `settings` id). The frozen app is unaffected because it reads neither.
  Both are rows in the store's collection table and new-field checklist (`data-sync-and-sealing.md` section 8; spine
  3a, decision 8).
- **Findable**: its own row under the Week in Food, a coach card, and a Need on the day of a big shop (inferred useful;
  off unless the person sets a shop day).
- **Coach actions**: `shopping.add`, `shopping.tick`, `shopping.untick`, `shopping.remove`, each with Undo.
- **Share as text** and **supermarket links** stay (the profile's `supermarket`).

**Mixed household caution** (rule 9). Today, an older build that rewrites ticks drops kitchen changes still pending in
them (`older-builds-mishandle-newer-household-data`). The Swift app writes `ticks` with a plain update of that field
alone, never a rewrite of the plan. It never adds keys inside a plan's meals while a member may run the frozen app,
because meals refuse unknown keys today. Anything new about a meal goes in a sibling document keyed by the meal's id.

## 8. Food spend, buying level and budget

**Buying and budget** (Food 12) are cut (`cut-list.md`, approved 2026-12-18); saying "cheap this week" while planning does the job. The
design, kept for a later build (Food 12, Coach): The coach asks once when it first plans: "Use what you have, buy a few things,
or buy freely? Any weekly budget?", with buttons. It may set either when the person says a figure (`food.setBuying`,
`food.setBudget`; today it cannot). One row in Food Settings stays as the free path. `over_budget` and `prices` get
words (rule 6). Prices remain the coach's estimates, shown as "est.".

**Food spend, kept small** (Jack, 2026-12-17: "Keep it small"). One "Log a shop" row on Food and in Log's "Something
else": a one-page flow for a total, typed or read from a receipt photo **on the phone** (`RecognizeDocumentsRequest`; it proposes
a total only when the lines agree, as today), saved by `spend.log {total, at, from: typed|receipt}` with an Undo. The
week's total sits on the meal plan's Week, as one line ("Shops this week: N, total so far"), with no budget comparison. There is no Spend tab, no spend chart and no per-shop history page: a shop is edited or
deleted from the week line's list of that week's shops. `foodSpend` keeps its shape. The coach gets weekly totals
only, never a shop, note or day, as today. There is no budget check (buying level and budget are cut). Food spend stays apart from habit spend (Food "merges" is not built).

## 9. Weight, the weigh-in and nutrition goals

**Weigh-ins** (Food 18, Improve). They are offered to everyone: a Weight row in Log with no Train gate. The
editor, the Weight page (weigh-ins plus Health's `bodyMass` as hollow points, the weekly-halving trend), body fat as
"estimated" and the Navy tape sites all stay. `weighIns` keeps its shape. The weekly notification stops being on by
default. It becomes a **"Weigh-in due" Need** on the day the person picks, and notifies only if they ask (owner
`today-and-needs.md`). `weight.log` has an Undo. Penchant still writes no weigh-in to Health. Health reading is
`watch-and-system.md`'s. The trend's false share with spells (`weight-trend-false-share-with-spells`) is
`insights-and-models.md`'s.

**The weight everyone reads** is one function, `body.currentKg()`: the latest weigh-in, else an older answer, else
"not known" (rule 1). It is not a silent 65 kg stand-in: the guide says "using 65 kg until you weigh in", as it does
today in its `why`.

**Nutrition goals: the meal guide** (Food 19, Improve; kept by Jack, 2026-12-18: protein and other nutrition goals
stay). The protein aim and the guide's other items for the person's goal show on the Day, on Today's protein line and
in the planner's checks. Its content and evidence grading stay as written in `docs/architecture/food-and-kitchen.md`
(meal guide), from `evidence.md` §6. The rebuild changes where its answers come from. It needs goal, weight, age, sex,
height, pregnancy and breastfeeding, and diet (vegan or vegetarian, dairy-free). Today these come from Train's intake in
`coachState`. The rebuild reads them through one `FoodAnswers` view:

```swift
struct FoodAnswers {            // one reader; never the training profile document itself
    var goal: NutritionGoal?    // lose, loseSlowly, keep, gain
    var bodyKg: Double?         // body.currentKg()
    var ageYears: Int?, sex: Sex?, heightCm: Double?
    var lifeStage: LifeStage?   // pregnant(trimester) | feeding(.full/.partly, babyMonths) | none
    var diet: Diet              // omnivore, vegetarian, vegan; dairyFree
    var allergies: [Allergen], avoided: [String]
}
```

The answers are stored where the frozen app already reads them: the intake answers in `coachState` (Train's intake ids
such as `body.feeding`, `diet.*`). A person with no training profile answers six short questions in Food setup or
when the coach asks, and the same intake ids are written. Training reads the same answers; nothing is asked twice.
Writing intake answers into `coachState` does not create a training profile (**inferred** from the data contract,
which keeps the two in separate documents; `data-sync-and-sealing.md` to confirm). `buying`, `foodBudget` and
`supermarket` stay on `TrainingProfile` today. For a person without one, the Swift app keeps them in `accountState`'s
profile, with the other answers that are not training's; there is no `foodSettings` collection (spine 3a, decision 8;
`data-sync-and-sealing.md` section 8). Where a training profile exists they stay there, read through the one
`Profile` type, so the frozen Mac app agrees and no fact has two homes (rule 1). In a household, the household's `settings/food` shelf is the one source, as today.

The goals show as a card ("Your protein aim: 110 to 140 g. Why?") and under the Day's protein line. The Why page lists
every item with its own reasons, as today.

## 10. Households

Food 15, 16, Improve. Two accounts share one kitchen, plan, children and food settings under a household key.
The cryptography, the rules and the invite scheme stay exactly as built (`docs/design/household.md`;
`../keep-data-contract.md` §9). The database stays, and both apps must open the same shelves. Households are catalogued
twice today; the rebuild gives the data and keys to `data-sync-and-sealing.md`, and this section owns what the person
sees and the food on the shelves.

**Start and invite.** Food Settings → Household → Start, or the coach's card "Start a household", opens the pairing
page. The pairing page shows a QR and the same code as text: 15 minutes when shown, 23 h 50 min when sent, single use.
Before the code is shown, the person reads and agrees to "What you share" (the three switches: diet and allergies,
nutrition targets, cooking; `householdShareWords` versioned as today). The Swift app adds a fourth, calendar evening
busy times, off by default (section 6, dinner scheduling). Its state is a key in the member's own summary envelope,
beside the level, which the frozen app ignores (`data-sync-and-sealing.md` section 7); the frozen app never shows it
(inferred from the summary's `fromJson`).

**Join.** The second person scans with VisionKit's `DataScannerViewController` (QR symbology, iOS 16 and later) or types
the code. One batch adds them, writes their wrap and deletes the invite, as the rules demand. Their phone compares
`keyID` and leaves if it differs. Joining hands over a key, so join, leave, and "Start again" are **UI-only actions**.
The coach can open the page but cannot perform them (the security list in `coach-kit-and-actions.md`).

**Bringing in.** On joining, a person's own kitchen, children and food settings are brought in once, by the existing
`broughtIn` rule (no doubles, used-up items never return).

**Leave.** "Leave household" offers to copy the kitchen and plan to their own account first, then removes them. It
needs **no household key** (rule 12): deleting your own wrap and summary and removing yourself from `members` is allowed
by the rules without opening anything. That fixes `locked-member-cannot-leave`. The remaining phone moves the household
to a fresh key, as today.

**Tonight, for everyone** (Food 16, Merge). The household-only Tonight card becomes a Need for anyone with a plan:
tonight's dinner, three use-first items, and in a household who cooks and when (from dinner scheduling, one tap to
swap) and children's portions.

**Each person's figures** come from their own phone (section 6). The partner's summary goes only by the share switches.
The coach sees the household context under `you` and `partner`, never a uid, as today.

**A mixed old and new household** (rule 9; decision 1 makes this certain, since the second person's phone stays on the
frozen app for a while). Rules for the Swift client on household shelves:

1. Write every shelf document in the frozen app's current JSON shape, `v` included. Add no keys inside plan meals,
   kitchen items or children until the Flutter app is retired. New data goes in sibling documents the frozen app never
   reads.
2. Keep unknown keys on every rewrite (a round-trip test with an unknown field, rule 9).
3. `ticks` are a field-only update, never a plan rewrite.
4. `cooked` stays the one transaction both apps use, with the same `rev` checks, so a meal cooked once is taken once,
   whichever phone tapped.
5. Summaries are written in the current summary type so the frozen phone's coach still reads its partner.

A test suite plays the frozen app's recorded documents (fixtures generated from the Dart, spine section 6) against the
Swift reader and writer, and the reverse. Seam: `data-sync-and-sealing.md`'s schema gate decides when the Swift app may
write a newer shape (only after both members run it).

## 11. Children and the milk ladder

Food 17, Improve. Each child is a sealed `dependents` document (a household shelf in a household): name, date of birth,
allergies, clinician-set rules, snacks, dislikes, texture. Every hard rule stays and is checked on **both** sides: no
allergen words, no under-5 foods, no unchecked products on any meal a child eats, and milk words refused on a dairy-free
parent's meals. A plausible wrong answer here is unsafe and hard to see, so the server's check is never relaxed to the
phone's alone.

- Clinical fields (allergies, a ladder step, a dairy cut, who set them) are set **only on the Settings page, by the
  parent**. They are UI-only actions.
- The coach may change non-clinical fields (name, date of birth, snacks, dislikes, texture) at once, with Undo; take a
  child off planned meals, the same way; and remove a child after a tap.
- `dependents` is in the file-envelope set but not in `bornSealedCollections` (`../inputs-inventory.md:245`). The Swift
  store treats it as born sealed and never writes it in plaintext. Seam: `data-sync-and-sealing.md`.

### 11a. The milk ladder acts (Jack, 2026-12-17: "Make it act")

A child with a cow's milk allergy may be moved up a milk ladder by their dietitian or doctor: each step allows more
forms of milk, from well-baked foods at the bottom to fresh milk at the top. Today the step is stored and never acts
(`milk-ladder-never-relaxed`); the plan stays strictly milk-free at every step. In the rebuild the step changes what the
meal plan and the coach may offer that child, under the rules below. This is a safety rule for a child: every rule
here fails towards milk-free, and the server's check is never relaxed to the phone's alone.

**The rules.**

1. **Only a person sets the step, on a clinician's say-so.** The parent sets it on the child's settings page and
   names who advised it (dietitian or doctor). The app never infers a step, never suggests moving up, never advances
   one on a date or after "it went fine", and the coach cannot set it with or without a card (UI-only,
   `coach-kit-and-actions.md` section 4). Asked, the coach explains and links to the child's page.
2. **Each step names the foods it allows.** A versioned **ladder table** (`ladder-charts.json`, one file shared by the
   app and `functions/`, a test checking the two copies are identical) holds each chart a clinician may hand out: its
   id, version, source, and for every step its name, the **milk forms** it allows (for example a well-baked form at
   step 1) and the named example foods the parent sees. Each step lists its whole allowed set, the lower steps' forms
   included, so nothing is worked out by inheritance at check time. The table's words and forms are copied from the
   published chart it names and reviewed before it ships; they are content, not code, and never written by a model.
3. **Every food carries a milk form from a fixed source, or none.** A saved food, product or dish carries `milkForm`:
   `free` (milk-free by a free-from name, a label the parent recorded as checked, or a curated table of generic
   foods), one of the table's forms, or nothing. A dish takes the highest form of its ingredients, and nothing if any
   ingredient has none. The form is set by those sources and by the parent's own pick on the food's page; the model may
   draft one only for the parent to confirm, and a drafted form counts as nothing until confirmed.
4. **Anything uncertain counts as not allowed.** For a child with a milk allergy, a food is offered only if its form
   is `free`, or the step **acts** and its form is in that step's allowed set. A food with no form (unknown milk
   content) is never offered to that child, at any step. The step **acts** only when all of these hold; otherwise the
   child is treated as step 0 (strictly milk-free, today's behaviour):
   - `ladder.step` is 1 to the chart's top step, and the chart id and version are in this build's table;
   - that chart is marked `checked`: a person has compared every step with the published chart (until then its
     steps show, a step is saved without a confirm, and nothing is asked);
   - `ladder.by` is `dietitian` or `doctor` (a step marked "Me" or with no `by` is shown, and does not act);
   - the parent confirmed the step in the Swift app (`ladder.confirmedAt` present; below);
   - `bakedMilk` is not `false` (a clinician's "no baked milk" beside a step is a contradiction, so step 0);
   - the schema gate has passed, so no household member's phone runs the frozen app (at once for a person with no
     household; below).
5. **Other rules keep their force.** A may-contain-milk label stays governed by `mayContain`, with `ask` counting as
   not allowed in a plan; the step never relaxes it. Unchecked variable products stay refused. Other allergens,
   under-5 foods and texture are unchanged. A meal two children eat is checked against each, so it holds only forms
   both steps allow. The dairy-free parent's rule is separate and unchanged.
6. **Lowering takes effect at once; raising needs a confirm.** Lowering the step, or taking the child off the ladder,
   saves at once, then re-checks the saved plan on the device, offline: every planned meal or snack that child eats
   whose form the new step no longer allows is taken off the plan and shown as "Needs a swap", with allowed swaps
   offered, and shopping lines that served only those meals drop. Raising opens a confirm page that names the child,
   the new step, the foods it newly allows (from the table) and who advised it; it saves only on "Confirm step N".
   Undo of a raise lowers at once; undo of a lowering is a raise and opens the same confirm.
   **Lowering with no connection** (Jack, 2026-12-20: "Act on it at once"): in a household the phone keeps the lower
   step in a sealed device file (`held-ladder`) and acts on it at once, the child off the planned meals the lower step
   no longer allows on this phone, until the household is heard from. Then the child comes off those meals and the
   step is saved, lower-only, so a step the other phone lowered further is never raised; the saved step is then the
   one in force. Raising with no connection stays "Not saved".

**Stored shape (compatible).** `dependents` keeps `ladder {step 0..6, at, by}` and `bakedMilk` exactly as the frozen
app writes them. Two optional keys join `ladder`: `chart` (the table's chart id and version) and `confirmedAt` (the
day the parent confirmed it). They live inside the sealed document, so the rules see no new field. The frozen app's
reader rebuilds `ladder` from the keys it knows and drops these two on any re-save; their absence makes the step act as
0, so a frozen-app rewrite fails safe and the row asks for a fresh confirm. A step saved in the frozen app has neither
key, so it never starts acting on upgrade: it shows on the child's page as "Not in use yet: confirm with the chart your
clinician gave you", and a one-time Need (section 12) asks for that confirm.

**Mixed households.** The frozen app's device check and the existing `coachTalk` path stay strictly milk-free, and the
frozen app refuses milk words on a child's meal. So the step acts only after the household's schema gate passes
(`data-sync-and-sealing.md`); until then the child's page says "Takes effect when both phones run the new app", and
plans stay milk-free. The server relaxes nothing for a request without `caps: ["ladder1"]`.

**Both sides check.** One function, `ladderAllows(child, food)`, runs on the phone and in the `talk` food variant on
the server, over the same table. It gates every path that offers food to a child: the plan builder and the coach's
`mealPlan.set` and `mealPlan.editMeal`, "Change" swaps and "Dishes you've had", snacks, the guide's suggestions, the
coach's food cards and suggestion text (a named food offered for the child goes through the same check as a plan meal),
and the shopping list built from a plan. A refusal is `ladder_disallowed`, with words: "Not on Sam's step yet: it
holds baked milk", naming the child only as the parent named them.

**Fixtures** (`ladder_fixture.json`, run by the Swift tests and `npm --prefix functions test`; each case is a child, a
step record and a proposed food, meal, plan or reply, with the expected verdict):

| Case | Expected |
| --- | --- |
| No milk allergy, a dish holding fresh milk | allowed (other rules only) |
| Milk allergy, no `ladder` | only `free` foods; a well-baked dish refused |
| Step 2 acting; a food of a step-2 form / a step-3 form | allowed / refused |
| Step 2 with `by: parent`, or no `by` | refused as step 0 |
| Step 2 with no `confirmedAt` (a frozen-app record or rewrite) | refused as step 0 |
| Unknown chart id, or a chart version newer than the build | refused as step 0 |
| Step 7, a negative step, a step above the chart's top | reader drops it; step 0 |
| Step 6 acting; a food with no `milkForm` | refused |
| A dish with one ingredient of unknown form | refused |
| A model-drafted form not yet confirmed | refused |
| Step 3 acting with `bakedMilk: false` | refused as step 0 |
| Step 3 acting, may-contain label, `mayContain: ask` | refused |
| Two children on steps 1 and 3 sharing a dinner of a step-3 form | refused for that meal |
| Schema gate not passed, step acting otherwise | refused as step 0 |
| Request without `caps: ["ladder1"]` | server stays strictly milk-free |
| Coach tool call setting `ladder` (or `child.draft` carrying it) | refused, `clinical` |
| Coach plan putting a step-3 food on a step-2 child's day | refused by the server and by the device |
| Coach reply text suggesting a disallowed snack for the child | refused |
| Lowering 3 to 1 with a saved plan holding a step-3 meal | after the offline re-check no child meal holds a step-2 or step-3 form |
| Raise written without the confirm | step unchanged |

A property test beside the fixture generates plans from random foods (unknown forms included), children and step
records, and checks that no meal a child eats holds a form outside what `ladderAllows` permits.

**What leaves the device.** Nothing new beyond what is sent today, and only under the consent's Food tick on a coach
turn that needs it: the child's existing `ladder` (step, day, who advised), plus the chart id and version and one
`acting` flag; never `confirmedAt` and never the name unless the parent chose to send it (`nameToCoach`). Logging is
reason codes and counts only: `ladder_disallowed` counts, never the food or the child.

## 12. Needs from food

Food supplies these to the Needs engine (owner `today-and-needs.md`). It never notifies on its own.

| Need | When | Resolves by |
| --- | --- | --- |
| Tonight: dish (who cooks, when) | A plan holds tonight's dinner | "I had this", "Change", one tap to swap the cook; "Use first: spinach" inside the row when a kitchen item passes its use-by tomorrow |
| Weigh-in due | The person's chosen day, nothing logged that day | The weigh-in editor inline |
| Milk ladder: confirm the step | A child's stored step does not act because it has no `confirmedAt` or a known chart (once per child, after upgrade or a frozen-app rewrite) | Opens the child's page at the ladder row; the raise confirm (section 11a) |

Ruled out by the Needs owner (`today-and-needs.md`, review pass): "Log lunch?" (a daily nag nobody asked for;
Yesterday's gaps already covers missed logging); "Use first" as its own row (it rides in Tonight; with no plan, it
heads the Kitchen page); "Food setup" as a row (it is an inline step of the plan or guide action that needs it, never a
Need).

## 13. What the coach does for food

Under decision 3 food is one specialist of the one coach (`coach-brain.md`). My lean on models, for that owner to
settle: the routing call on `claude-haiku-5-5`; reading a meal from words, or a label it was sent, on
`claude-sonnet-5-5` (meal and shelf photos and batches are cut); planning a week on `claude-opus-5-5` at medium effort, because a wrong plan for
a child is hard to spot. The code checks remain the safety net, whatever the model. These ids are the ones the spine
lists.

**Actions** (each one typed action, the same function the screen calls, rule 3; owner of the catalogue
`coach-kit-and-actions.md`, whose ids these are; spine 3a, decision 9): `meal.log`, `meal.fix`, `meal.delete`,
`meal.countAs`, `food.save`, `food.edit`, `food.delete`, `kitchen.set`, `kitchen.add`, `kitchen.use`,
`kitchen.edit`, `kitchen.remove`, `mealPlan.set`, `mealPlan.editMeal`, `mealPlan.had`, `mealPlan.setCook`,
`shopping.add`, `shopping.tick`, `shopping.untick`, `shopping.remove`, `spend.log`,
`weight.log`, `child.draft` (non-clinical only). (`food.saveBatch`, `food.setBuying` and `food.setBudget` are cut
with their features.) Each has an Undo; a plan's Undo restores the week as it
was. Each refusal has words.

**What the coach sees of food** (Food 20). It keeps today's shape: food details only on food turns, code does the sums.
That means 7 days of meals and totals, up to 80 saved foods, the kitchen, the plans, the guide's items and targets, spend
totals, children by `c<n>` with age in months, and the household under `you` and `partner`. All of it goes **only** under
the one consent's Food tick (decision 2), with no training profile needed. Which habits a meal counts toward is visible
to it under the consent's habits tick, not per-habit switches. Each answer's "what I read" line names food when food was
read.

**Leaves the device**, while the Food tick is on and only on a coach turn that needs it: the above, in plaintext for the
length of the call, as every coach turn does today. Logging is counts and reason codes only. Photos leave only when
sent. The phone tier, label and receipt reading, "When you eat", the guide and the shopping list send nothing.

**Server** (spine section 5, additive). The food specialist is the `talk` ability's `food` variant inside the new
callables (`coach-brain.md` section 5), serving the Swift app with no `no_kitchen` gate. The existing
`coachTalk` keeps its gate and caps (`train3` to `train9`) for the frozen app unchanged. The new variant reuses the
same checks and the fixture, so a plan checked by one is checked by the other.

## 14. Verdicts overruled

None of Food 1 to 20 is overruled. Two are narrowed:

- Food 13 (cookbook): its "Cook it again" draft goes with the page. The picker and the coach cover it.
- Food 18: the weekly notification becomes a Need rather than staying a default-off notification. This is within the
  verdict's "notify only if they ask".

## Seams I assumed

- `data-sync-and-sealing.md`: a durable write queue for `coachState` edits with `rev` settlement, the household store
  (create, join, leave without a key, move, bring-in), the schema gate for mixed households, round-trip of unknown keys,
  fixtures from the Dart for household shelves, `dependents` treated as born sealed, the new `shoppingLists/{uid}` and
  `settings/shopping` documents added to the rules, owned collections, backup, export and erase, and food settings in
  `accountState`'s profile.
  It also confirms that intake answers in `coachState` do not create a training profile.
- `logging-and-inputs.md`: the logging pipeline that `meal.log` sits on, the Log chooser with Food and Weight for
  everyone, and the one-event counting rules.
- `coach-brain.md`: the food specialist endpoint, the phone-tier matcher hook (whether Foundation Models is used), the
  consent's Food tick, the "what I read" line, the per-step plan within a time budget, and progress streaming.
- `coach-kit-and-actions.md`: the action catalogue above, undo by action id, the UI-only list (household join, leave
  and start-again; children's clinical fields, the milk-ladder step included), `ladder_disallowed` in the plan
  checks, and the cards named here.
- `coach-brain.md`: the `talk` food variant runs `ladderAllows` with the shared table and `caps: ["ladder1"]`.
- `today-and-needs.md`: the Needs in section 12,
  meals as rows on Today, and food series in Trends.
- `insights-and-models.md`: the `DayModel`'s 05:00 late-night rule, the "When you eat" statistics' calibration and
  the weight trend.
- `watch-and-system.md`: Health `bodyMass` reading, the camera, the QR scanner, and App Intents for "I had this" and
  "log a meal".
- `watch-and-system.md`: EventKit full access to events (asked at first Add to calendar or calendar connect) and the
  `penchant://recipe/...` route; no associated domain.
- `data-sync-and-sealing.md`: the plan meal's sibling document (per-100 g figures, tags, portions, prep start and
  minutes, eaters, saved portions, calendar blocks), sealed, on the household shelf in a household, through the
  new-field checklist; the household's `settings/dinner` and `eveningSpans/{uid}` documents, with their rules
  (server step S3b).
- `coach-brain.md`: the consent's Calendar row reads "Reads busy times only, never titles. Adds the meal blocks you
  choose."
- `build-order.md`: device runs for the label and receipt reader, the calendar link opened on both members' phones, the QR join, and a mixed household (Swift and frozen
  Flutter on two phones).

## New questions for Jack

1. *(Decided in the review pass on the lean, spine 3a decision 15; no longer asked.)* **Should the coach plan a week one day at a time, showing each day as it lands, instead of one long wait?** Today a
   week can take minutes in silence and sits near the server's time limit. Per day: faster to see, and a bad day is
   retried alone; the cost is slightly less variety across the week (inferred). Lean: per day.
2. *(Decided, Jack, 2026-12-18: a rough aim at once, marked rough.)* **Should a person with no training answer six food questions (goal, weight, age, sex, height, pregnancy or
   breastfeeding) before the meal guide shows an aim, or see a default aim marked "rough" until they do?** Asking
   blocks nothing else. Lean: show the rough aim at once and ask the questions only when they plan meals or tap "Why?".
