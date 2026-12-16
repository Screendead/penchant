# Food and the kitchen

Penchant keeps a food log for one person: what they ate, its nutrients, and what it counts as among their habits. It
also keeps a kitchen (what is in the fridge, freezer and cupboards), a week of planned meals with a shopping list, a
cookbook of past recipes, food spend and weigh-ins. Two people who live together can share one kitchen and one meal
plan, and plan for the children they cook for. The person's coach (Claude) does most of the recording: it reads photos
of labels, meals and shelves, and plans the week. Code, not the coach, does every sum, and both the app and the server
check what the coach writes.

All of it is end-to-end encrypted under the person's journal key, or under a shared household key that only the two
members' devices hold. Nothing here is read on the server except to pass it to the coach on a turn the person starts
(or one the coach starts while its plan switch is on).

Food lives in the app's **Food** place, which has six tabs: Day, Meals, Kitchen, Spend, Trends and Saved foods. Food
and weight are added from the **Log** button on any screen and from the coach.

Terms used below:

- A **day** for the food log is a calendar day. "When you eat" alone counts a meal before 04:00 as the day before.
- A **week** is Monday to Sunday everywhere in this area.
- **Known share**: for a day's total of a nutrient, the share of that day's energy whose food says how much of that
  nutrient it holds. A nutrient no food gave is "not known", never 0.
- **Estimate**: a figure the coach judged rather than read from a label. The app marks it with "~".

## Logging what you ate

State: shipped.

The person logs food from the Log button's Food sheet or by telling the coach. The sheet offers a photo or words, both
of which go to the coach, and a list of foods they have had before, the most recent first, each logged in one tap.
One tap works offline. A meal of several things had before can be logged again whole. Each log says what it counts
as among the person's habits, with Undo.

Rules:

- The sheet has: Photo, "Say or type it" (both open the coach), "Log a shop" (Food spend), and the foods had before
  under "One tap, no signal needed". With no foods yet it says to send the coach a label or say what they had.
- The coach logs a meal of 1 to 12 items. Each item is either a saved food with an amount (g, ml, servings or packs),
  or a named item with the coach's estimate of its nutrients for the whole amount.
- A meal keeps its own figures. A later change to a saved food never changes a meal already logged.
- A meal has a day, an optional time and its items. The log shows the last 100 days.
- Something eaten or drunk is logged once and counts everywhere: a meal item can count as an entry of one of the
  person's habits (a coffee counts toward a caffeine habit), and a tap on such a habit logs its usual food. The habit
  side is described with habits. The first time a food could count, the person is asked what it counts as (up to 4
  habits), how much of it is one, whether it is their usual, and whether the coach may see each tap of it with its
  time. "None of these" is a valid answer.
- A meal the server refuses, however late, is named in the app's banner by its day and time, never its food.
- Meals an older version of the app logged are shown, but cannot be changed.

## Photos to the coach

State: shipped.

The person can attach up to 6 photos to a coach message: from the camera or library on iPhone, or from a file, paste
or drop on the Mac. The coach reads labels, judges meals and records kitchen shelves from them. Photos are kept in the
chat and can be deleted.

Rules:

- Text is optional when a photo is attached. Nothing is sent until Send.
- Each photo is re-encoded before it is stored: upright, downscaled to a size that keeps a label readable, with no
  location, time or other metadata, and no more than about half a megabyte. The original is never kept.
- The coach can label a photo (label, meal, kit, body, other) with a short note, and can ask to see an older photo
  again.
- Deleting a photo removes it and its note everywhere; the chat then says "Photo deleted". A photo this device cannot
  open says "Can't be opened" and can still be deleted. One that fails to load says "Didn't load".
- The backup file leaves photos out and says so. The export gives each photo as its own image file.

## Saved foods

State: shipped.

When the coach reads a label or works out a food, it saves it, so the person can log it again in one tap. Saved
foods tab lists them with search; each opens its figures, which the person can correct or delete.

Rules:

- A food has a name (unique ignoring case; at most 60 characters), an optional brand, a unit (g or ml), nutrients per
  100 of that unit, an optional serving and pack size, and where the figures came from: "From the label" or "Your
  coach's estimate".
- Nutrients cover energy, the label's macros (protein, carbohydrate, sugars, fat, saturates, fibre, salt), other fats,
  alcohol, cholesterol, caffeine, vitamins, minerals, choline and creatine. A field left empty means the label does not
  say.
- Corrections are checked as the coach's are: energy at most 900 kcal per 100; no gram figure over 100 per 100; the
  main parts together at most about 105 per 100; sugars no more than carbohydrate and saturates no more than fat; and
  energy must roughly agree with what protein, carbohydrate, fat, fibre and alcohol add up to (within 25% or 30 kcal).
  A failure is said in plain words.
- The person keeps up to 200 saved foods; the least recently used goes first.
- A correction made offline is held while the app is open and retried; if the app quits first it is lost, and the page
  says so when the change is made.
- Deleting a food leaves past meals as they were ("Meals you've already logged keep the figures they had").
- A food can carry its habit counts ("Your usual for ..."), editable here.

## A cooked batch

State: shipped.

The person tells the coach what went into a pot and what it made (a cooked weight, a number of portions, or both).
The app adds up the ingredients and saves the dish as a food, so a portion later is logged like any other food.

Rules:

- A batch is named by the dish and the day ("Chilli, 14 Dec"); 1 to 30 ingredients; a cooked weight up to 5000 g
  and/or 1 to 40 portions.
- Only nutrients known for every ingredient are kept, so a figure is left out rather than understated.
- With no cooked weight, the batch is counted per portion only; logging it by weight is refused, and the coach asks
  what it weighed.
- Saved foods marks it "A batch you cooked", says what it made and lists what went in.
- The coach takes the ingredients out of the kitchen and adds the batch to it as stock.
- In a household the batch is the household's: both members see it ("Your household's batch"), both coaches can log
  portions of it, and deleting it deletes it for both ("Delete it for both of you").

## The Day view

State: shipped.

The Day tab shows one day's food: energy and protein against the person's meal guide, the meals (latest first), then
every nutrient with how much of it is known. A calendar marks days with a meal. Each meal opens one editor.

Rules:

- The day can be moved back up to 100 days, never ahead of today. A dot marks each day with a meal.
- Protein shows against the meal guide's aim band (from Training's meal guide, once Training is set up); "Why ...?"
  opens the reasons for the figures.
- Vitamins and minerals show against UK recommended daily intakes (EU ones for vitamins E and K, pantothenic acid,
  biotin and manganese), by the person's age and sex; a few show as a maximum ("At most ... a day"). A breastfeeding
  parent who cut out dairy sees higher calcium and iodine references.
- A nutrient no food gave is listed under "Not known", never as 0. A part-known total says "80% known". A total with an
  estimate in it starts with "~".
- Each meal shows the habits it counted as. Its editor changes an item's amount, takes an item out, swaps the food, or
  deletes the meal, with one Undo. A meal with nothing to count edits directly.
- Until the journal key has loaded, the page shows loading, never an empty day.
- With nothing logged it says "Nothing logged" and how to log; the "Eating to match" card (the meal guide in full)
  stays.

## Trends

State: shipped.

The Trends tab charts one nutrient a day over 7, 30 (the default) or 90 days, against the meal guide's aim or the
reference intake.

Rules:

- The average counts only days with a meal that gives the figure. A day with no meal is a gap, not a zero. A
  part-known day is drawn paler.
- Tapping a day opens it in the Day view. A nutrient on the Day view opens its trend.

## When you eat

State: behind a Preview switch, Settings > Preview > When you eat (off by default, set per device).

A page, opened from a row on the Trends tab, that describes when the person eats: each day's first and last meal as a
bar, their usual window, and how weekends differ. It is descriptive only: no target window and no fasting language.

Rules:

- A meal before 04:00 belongs to the day before; the page's day runs from 04:00 to 04:00. Times wrap around midnight
  (23:30 and 00:30 are an hour apart).
- Only days with two or more meals count. The page needs 10 such days before it shows figures, and says how many it
  has so far.
- The usual first and last meal are the middle values over the latest 28 counted days.
- The weekend shift shows only with at least 6 weekend days and 15 weekdays, and only when the difference is
  statistically clear (a 90% interval); otherwise it says weekends run about the same, or that there are too few days.
  The same test governs the change against the 4 weeks before.
- It lists each day back 100 days. Offline it uses what the device holds and says so. Nothing is stored or sent.

## The kitchen

State: shipped.

The Kitchen tab lists what is in the fridge, freezer and cupboards, each with a rough amount and, where a photo
showed it, whether it is opened and its use-by date. The coach keeps it: a photo of a whole shelf or place brings that
place up to date, and cooking takes out what a dish used, so one set of photos lasts.

Rules:

- The person edits only: rename, change the amount and unit (g, ml, items, or "some"), move between places, or
  remove. Editing counts toward no total.
- Names are 1 to 60 characters; amounts above 0. A kitchen holds at most 300 items.
- The coach can replace a whole place from a photo of it, add items (an item of the same name and place gains the
  amount when the unit matches), and take an amount out (an item at 0 is removed).
- A passed use-by date is marked "passed".
- Alone, edits made offline are kept on the device and saved once back online. In a household, kitchen changes need
  a connection.
- With no items it says to send the coach photos of the fridge, freezer and cupboards.

## The week's meals

State: shipped.

The Meals tab shows the coach's plan for this week (today first), then each day with its totals against its targets,
and next week once planned. A meal opens its recipe: ingredients (each marked when the kitchen holds it), steps,
active time and figures for one serving. The person asks the coach for a plan. The empty next week says "Your coach
plans it from Sunday, or now if you ask"; no rule makes the coach plan meals unasked, so a rebuild should either do
so or change those words.

Rules:

- A plan covers one Monday-to-Sunday week, this one or next. A new plan replaces the week from today on; past days
  keep what they had. One plan per week.
- Each meal is breakfast, lunch, dinner or snack, with an optional time. It is either cooked (a recipe of 1 to 15
  ingredients, 3 to 6 steps, servings it makes, active minutes, figures per serving) or leftovers of a dish cooked
  earlier in the same week ("Leftovers from Monday").
- The plan is built to the person's meal guide: each day's energy within 10% of the plan's stated target (the coach
  states one from 1200 to 6000 kcal); protein from the guide's minimum (or 90% of the bottom of its aim, if higher) to
  115% of the top of its aim; fat from 90% of the guide's lower figure to 120% of its upper; and the number of meals the
  person said they eat. A day can be marked "Not held
  to the targets" with a reason (a meal out, a fast day).
- The plan never names a food the person said they avoid or are allergic to. A leftover is never eaten more times
  than its dish makes.
- The plan follows the person's cooking answers (skill, time on weekdays and weekends, kit, who they cook for,
  leftovers) and the Buying level and budget (Settings > Food).
- "Tell my coach" opens the coach with "I had ... from my plan" written out; the coach logs it and takes what it used
  out of the kitchen.
- "Ask your coach for one" opens the coach with "Make me a meal plan for next week." A plan takes the coach up to about
  six minutes.
- Figures marked "~" are the coach's estimates for one serving.
- The plan has no undo; the person asks for another.

## "I had this"

State: shipped.

Today's planned meals carry "I had this". One tap logs the meal at once, takes its recipe out of the kitchen and marks
it cooked, with Undo. The row then reads "Had at 13:05".

Rules:

- It logs one item named after the meal, at the plan's per-serving figures times the person's servings (1 alone; their
  own portion in a household). A meal they eat none of, or only the children eat, logs nothing.
- Leftovers, or a meal already marked cooked, are logged only; the kitchen stays as it is.
- Taking out matches each ingredient to kitchen items by name and measure. Spoonfuls (tsp, tbsp) are staples and are
  never taken. Of several items with one name, the soonest use-by goes first, then fridge, cupboard, freezer. An item
  short gives all it has; one not held, held with no amount, or in another unit is left alone. The bar names each case.
- Alone it works offline. In a household the take-out and mark need a connection: offline the meal is logged, the
  kitchen is left, and the bar says so. A meal cooked once for both is taken out once, whoever taps first.
- Undo removes the log, puts back what each item gave, and unmarks the meal if this tap marked it.
- A meal counts as had when a logged meal that day has its name, whoever logged it.

## Shopping list

State: shipped.

From the Meals tab, the shopping list shows what the plan's cooked meals from today to Sunday need, less what the
kitchen holds. Ticking a line as bought puts it in the kitchen; unticking takes it back out. The list can be shared as
plain text and linked to a supermarket's search.

Rules:

- Lines are matched to the kitchen by name. A spoonful is never to buy: it is "in" when the kitchen holds that name at
  all, otherwise under "Check there is enough". The foot counts how many things are already in the kitchen.
- A tick adds what was left to buy (a count rounded up to whole) to the kitchen item of that name and unit, or makes a
  new item in the place that name is usually kept (else the cupboard). Unticking takes the same amount off; an item
  since removed or changed to another unit is left alone. A ticked line keeps its place in the list.
- Ticks belong to the plan they were made on. A new plan for the week starts with no ticks.
- Ticks work offline, alone or in a household; a household's ticks reach the shared kitchen once a member's phone is
  online, exactly once.
- Share leaves out ticked lines.
- "Your supermarket" (Settings > Food, or the list's foot): Tesco, Sainsbury's, Asda, Morrisons, Ocado, Waitrose,
  Aldi, Lidl, Iceland or M&S. With one set, each line links to that shop's search for its name, opening the shop's app
  when installed.
- When the plan has prices, each line to buy shows the coach's estimate, marked "est.".
- Empty states: no plan ("No meals planned"), nothing left to cook this week, or everything already in.

## Buying level and weekly food budget

State: shipped.

In Settings > Food the person sets how much the coach plans for them to buy, and an optional weekly food budget. The
coach prices its plans from usual supermarket prices it knows (no web lookup) and keeps them within the budget. Every
price is labelled an estimate.

Rules:

- Buying: "Use what's in my kitchen", "Buy a few things" (about 3 to 8 bought), "Buy freely", or not set. From the
  kitchen alone, a plan may use only what the kitchen holds plus spoonfuls and water, and may cover fewer days, which
  the coach says.
- Budget: 1 to 10,000 a week in the device region's currency; the currency is kept with the amount. "Ask the coach to
  suggest one" opens the coach with a draft; the coach gives an amount and its reason but cannot set it. "Remove the
  budget" clears it.
- With a budget, every bought ingredient must be priced and the total must be at most 110% of the budget.
- The meals and the list show "Estimated shopping" with the budget beside it; the total turns red above the budget.
- In a household both settings are the household's: "Shared with" the other member's name; either can change them
  (with a connection); both coaches plan to them. When the household forms, the creator's values win, the joiner's fill
  what is unset. Each person's own settings return if they leave.

## Cookbook

State: shipped.

The cookbook gathers every recipe the person's meal plans have held over the last 52 weeks, up to today, one entry per
dish with its latest recipe. It is the first row of the Kitchen tab and the last link on the Meals tab.

Rules:

- A dish joins once its planned day comes. Dishes are matched by name.
- Each entry says "Planned N times, last ..." or, in a household with cooked marks, "Cooked N times, last by you" (or
  the other member's name). "Last" reads today, yesterday, a weekday within the week, else the date.
- A recipe shows no prices. "Cook it again" opens the coach with a draft asking for the dish in next week's plan.
- In a household, only the household's plans are read, not ones from before joining. Nothing is stored.

## Food spend

State: shipped.

"Log a shop" records a food shop's total, typed or read from a photo of the receipt, with an optional shop, note and
day. The Spend tab shows this week's total and the four weeks before, against the weekly budget, and each shop.

Rules:

- A total is 0.01 to 10,000 in a currency; shop name up to 60 characters, note up to 200.
- Opened from the Spend tab or the Log button's Food sheet.
- On iPhone the receipt is read on the device; nothing of the photo is kept or sent. A total is proposed only when
  every total line on the receipt agrees; otherwise each figure is offered to tap. No total found, or no camera, is
  said plainly. The person always saves it.
- Weeks are Monday to Sunday. The budget shows only when it is in the same currency as the spend.
- In a household, spend stays each person's own and no budget is shown against it.
- The coach sees only weekly totals, never a shop, note or day.
- Each shop can be changed or deleted, with Undo.

## Households

State: shipped. Not built: per-person portions on the Meals tab (it totals one serving); a "start again" for an
unwanted join.

Two people who live together, each on their own phone and account, can share one kitchen and one meal plan. Their
coaches plan for both: cook once, portion two ways. Their journals, habits, weight and training stay private. Pairing
happens in person or by a code sent privately.

Rules:

- A household is exactly two people. Settings > Household: "Start a household" or "Join a household". The device
  needs the person's journal key first.
- The starter shows a QR code with a typed code under it, valid 15 minutes, or "Send code instead": a code valid for
  just under 24 hours, sent by the share sheet, to be sent only in a private, end-to-end encrypted message. A code works
  once.
- The joiner scans (iPhone) or types the code. Typing errors are caught and located ("Character 3 of group 2 looks
  wrong"). The joiner confirms "Join this household?". Clear refusals: code used, expired, wrong, household full,
  already in a household.
- On joining, each person's own kitchen items and children are brought into the household automatically. An item
  both had (same name, case and plural ignored, same unit) is kept once with the household's amount. Their own copies
  are untouched. The joiner's meal plan stays personal; the household's plan starts from the starter's.
- "What you share": the name the other member sees (up to 40 characters), and three switches, each on by default:
  "My diet and allergies", "My nutrition targets" (which hint at weight and goals) and "My cooking". Nothing goes until
  the person agrees to the words; wider words in future are agreed again. Each part goes, encrypted, to the other
  member's phone and from there to their coach when they talk to it. Turning one off removes it on the next update.
  Without Training set up, nothing is shared.
- Always shared: the kitchen, the meal plan with its shopping ticks, batches, children, and the buying level and
  budget. Never shared: journal, habits, weight, weigh-ins, body or health answers, logged meals, chat, training,
  photos, food spend. What each took from the shared kitchen in the last 48 hours is visible to both coaches.
- The coach plans the household's week with each person's servings and energy target, checks each person's day on
  their own servings, respects both people's allergies and avoids, and records who cooks. Marking a meal cooked takes
  its ingredients out once; a second coach or phone finds it done.
- Kitchen and plan changes need a connection (shopping ticks excepted). Two changes at once never overwrite each
  other; the later one is reapplied on the fresh copy.
- Leaving: "Leave household", optionally keeping a copy of the kitchen and plan. The remaining member's phone moves
  the household to a fresh key, so nothing written afterwards opens for the leaver. There is no removing the other
  person; whoever wants out leaves.
- A device with a new journal key is paired again from the other phone ("Pair a device again"); nothing in the
  household changes.
- Deleting an account leaves its household first. A backup carries the household's kitchen and plans; a restore puts
  them in the restored account's own kitchen and does not rejoin.
- The server sees who shares a household with whom, counts and times, never contents.

## Tonight on Today

State: shipped (households only).

In a household of two, Today shows a Tonight card: the household's dinner, its time and dish (tap for the recipe),
who said they will cook it or who cooked it and when, the children's portions, and up to three kitchen items to use
first.

Rules:

- Shown only on today, when a dinner is planned that the adults eat. Not shown for a single account.
- "Use first" lists items whose use-by falls within two days, soonest first; a tap opens the kitchen.
- Either member sets who cooks: "I'll cook", "Not me", "Leave it to" the other member, with Undo. The coach sees and
  can set the same thing.
- Setting who cooks needs a connection; offline the button is off and says so. A meal already cooked cannot be
  reassigned. If the other phone changed tonight's dinner, the card says so.

## Children

State: shipped.

In Settings > Food > Children, the person adds each child the household cooks for, with what their clinician decided.
The meal plan feeds them by hard rules the app and server both enforce. "The app plans from what you tell it; your
child's dietitian decides reintroduction."

Rules:

- A child has a name or nickname, date of birth, whether the plan feeds them (on by default), snacks a day (0, 1 or 2;
  by default 2 from 12 months, none before), and whether the coach is told their name (off: the coach knows them by
  age alone; the date of birth is never sent).
- Also recorded: cow's milk protein allergy and how it shows (quick, delayed, not sure) with other words for milk;
  other allergies; "may contain" (avoid, fine, ask me); soya and baked milk (allowed, not allowed, not said); the
  milk-ladder step with its date and who set it; clinician notes; main milk (breast milk, formula and amount, a plant
  drink and amount, cow's milk only without a milk allergy, none); supplements; texture; dislikes; labels checked as
  safe.
- The coach plans at most 4 children. A child's servings are a quarter to 4 servings in quarters; a meal can be "Only
  the children".
- On any meal a child eats, the plan refuses: any word for their allergens (milk's many names included; "lactose-free
  milk", goat's and sheep's milk count as milk); for under-5s rice drink, whole nuts, honey, added sugar and syrups,
  juice, jam, salt, stock, gravy, soy or fish sauce, processed meats, crisps and raw jelly; for under-16s shark,
  swordfish and marlin; and, with a milk allergy, products whose recipe varies unless free-from or checked by the
  parent. Baked-milk and ladder foods never appear.
- A child fed by the plan gets at least 3 meals a day and exactly their snacks.
- A breastfeeding parent who says they cut out dairy for the baby gets milk-free meals and a meal-guide item on
  calcium and iodine. The coach never sets a ladder step or suggests cutting out dairy.
- In a household, children are shared by both members.

## Weigh-ins and weight

State: shipped.

The person logs a weigh-in from the Log button (once Training is set up), a weekly notification on iPhone, or the
Weight page. Optional tape measurements give a body-fat estimate. The Weight page charts weigh-ins and Apple Health's
weights with a trend line.

Rules:

- A weigh-in has a time (never in the future), a weight (20 to 400 kg, or 45 to 880 lb, in the person's units), and
  optional waist, neck and hips in cm. The sites follow the US Navy method: waist at the navel for a man, at its
  narrowest for a woman; hips for a woman only; neck below the voice box.
- One editor adds, changes or deletes a weigh-in, with Undo.
- The latest weigh-in is the weight the whole app uses (meal guide, coach, settings). Changing weight in About you
  saves a weigh-in.
- The Weight page: 1 month, 3 months, 1 year or all; weigh-ins and Health's daily weights (iPhone, five years back;
  a day with a weigh-in hides Health's point); a trend whose weighting halves each week. Then body fat, "estimated":
  the latest tape estimate (needs sex and height) and the latest scale reading from Health, each with date, method and
  an accuracy note; no ranges, colours or advice. Then the 10 latest weigh-ins and the rest under "Earlier".
- Penchant never writes a weigh-in to Health.
- The weekly notification (iPhone only): on by default once Training is set up, Monday 08:00, any weekday and quarter
  hour from 05:00 to 23:00, set in Training's schedule settings. "Weigh-in: Step on the scale and log it." It never
  shows a number. A day that already has a weigh-in is skipped. "Log weight" opens the editor; "Later" does nothing.
- The coach sees weigh-ins and can log one. In a household the other member never sees them.

## Eating to match (the meal guide)

State: shipped (needs Training set up).

A page, from a card on the Day view, that says what to eat for the person's goal: protein a day first, then up to 10
items in all, each with what to do, why for this person with the figures behind it, what it does and won't do, and how
strong the evidence is. "Why ...?" under the protein aim opens every item's reasons in full.

Rules:

- The goal comes from Training's answers: losing fat, building muscle, or keeping as is. Protein in g per kg of body
  weight is higher for losing or gaining than for keeping, and is adjusted for age over 65, a high BMI, pregnancy,
  breastfeeding (extra grams by the baby's age) and the menopause. Without a weigh-in a stand-in weight is used and
  said.
- A deficit is at most 500 kcal a day, and while breastfeeding waits until the baby is about 6 weeks old; weekly loss
  at most 0.5 kg.
- Breastfeeding and pregnancy bring vitamin D, iodine, DHA and a 200 mg caffeine cap; creatine is suggested only when
  neither applies; a vegan diet brings B12. Under each supplement line: what today's log holds of it, or that the coach
  records it when told.
- An unanswered question that would change the guide (such as feeding) offers to answer it.

## What the coach sees of food

State: shipped.

Rules:

- On a coach turn the coach is sent the last 7 days of meals, the day totals, the 80 most recently used saved foods,
  the kitchen, this week's and next week's plans, the weekly spend totals, the meal guide's targets, the buying level
  and budget, the children (as above) and, in a household, the other member's shared summary. The food details go to
  the model only when the message or photo is about food or the kitchen.
- A habit's taps reach the coach only while the person lets it see that habit (asked once per habit; changeable in
  Settings > Coach).
- The coach records supplements (creatine, B12) as zero-calorie items; "Eating to match" shows what today's log holds
  of each.
- Every coach change to the food log can be undone for 7 days. Kitchen and plan changes have no undo.
