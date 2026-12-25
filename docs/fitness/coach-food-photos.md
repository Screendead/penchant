# Train's coach: photos and food

An extension of `coach-contract.md`, with the same rules: the device and the server both check, code does the
arithmetic, and everything stored is sealed. The app sends the capability `train3` beside `train2`; without it the
server offers and accepts none of this, so the server deploys before the app. `foods` and `album` raised
`coachStateVersion` to 3 (it is now 6, `lib/train/coach/coach_state.dart`): a build that reads a higher version than its
own shows the state and never writes it, so an older build cannot drop them.

## Photos

- **Attaching.** The person attaches up to 6 photos to a message, from the camera or the library on iPhone and from
  files on the Mac. Text is optional when there is a photo. Nothing goes until Send.
- **What a photo is.** The platform re-encodes each one as a JPEG: upright, long edge at most 2000 px, no metadata (so
  no place or time taken), at most 520,000 bytes (quality drops in steps until it fits, then size). The original is
  never kept.
- **Storage.** `coachPhotos/{id}`: plaintext `ownerID` and `createdAt`; `sealed` is the JPEG under
  `Sealer.sealFile`, the document path as associated data, at most 524288 + 29 bytes. Never updated. The person's
  `CoachMessage` holds `photos`: at most 6 document ids.
- **Album** (`coachState.album`, at most 300 and 40 KiB, oldest dropped from the list but not from the chat):
  `{id: "f<n>", doc, at, kind?, note?}`, oldest first. `f<n>` is the only id the coach sees; `coachState.nextPhoto`
  counts them and never goes back, so an id is never given twice. `kind` is `label`, `meal`, `kit`,
  `body` or `other`, and `note` (at most 120 characters) says what it shows; both come from the coach's `note_photo`.
- **Request.** `photos`: at most 6 of `{id, day, kind?, note?, data}` (`data` base64 JPEG), the turn's new photos, or
  those the coach asked to see again. `album`: the newest 60 entries, `{id, day, kind?, note?}`, oldest first, with no
  image; left out while it is empty, as `photos` is. `text` is absent when only photos were sent. A `chat` message that
  had photos ends in the line `[Photos: f3, f4]`, or is that line alone; `1 no longer kept` counts deleted ones.
  `validInput` checks each is a JPEG by its first bytes and within the size; images do not count toward the
  request's character limit. Six of the largest make a request of 4.0 MiB; the function takes 32 MB
  (https://firebase.google.com/docs/functions/quotas, https://docs.cloud.google.com/run/quotas). The server puts them
  after the parts of the brief a follow-up reads from the cache and before this turn's words, each after a line naming
  its id and day. It never logs one, nor anything about what it shows: how many there were, and how many it asked for.
- **Seeing an old photo.** The server tool `see_photos {photos: [1 to 4 album ids]}`: a photo already in the request
  is answered at once. Otherwise the turn stops with `{reason: "photos", want: [ids], cost}`, having applied nothing,
  and the device sends the same request again with those photos added (6 in all, the turn's own first) and
  `again: true` (absent otherwise). One that is gone or will not open is left out, so `photos` may hold fewer than
  `want`, or be absent. A turn marked `again` never stops this way twice: the device takes a second `photos` answer, or
  one to a breach turn, as a failure. The message's cost is both calls'. The server never stops a turn marked `again`,
  a breach turn, or one that holds 6 photos already: it tells the coach to go by the album's words, as it does for an id
  the album does not have. `want` is cut to the room the request has left.
- **When the coach is shown them.** The album's lines, the food log and saved foods go to the model only in a turn that
  carries a photo, or a message where it or one of the last three is about food or photos or names a saved food: in every turn they
  would be acted on unasked. The guides `food` and `photos` come with the same turns. In any other, opening the guide
  brings them. A turn with photos has 90 s of model time, not 110, since the device's 125 s includes the upload.
- **Order and retry.** The device stores the photos, then the message naming them, then their album entries, then
  asks. Try again sends the same ones, less any deleted since, and stores nothing twice.
- **Deleting** one, from the viewer, deletes its document, its album entry and any undo holding its note; the chat then
  says "Photo deleted". One whose document is there but will not open with this device's key says "Can't be opened"
  (`UnreadablePhoto`) and can still be deleted.
  Account deletion, orphan clean-up and "Start a new journal" cover `coachPhotos`. The backup file leaves photos out
  (it is built in memory; `Account.leftOutOfBackup`) and says so, and a restore drops the album with them. The export
  gives each one as a JPEG file of its own and lists its id and date in the JSON.

### In the Swift app

The same documents, album and ids, through `coachTurn` (`docs/architecture/server.md`, "Photos that are kept"), with these
differences. A photo is sent and kept at most 1400 px and 148,000 bytes; one the older app kept larger is made smaller before
it is sent again. The person's message is in `coachThread`, whose envelope holds `photos`, the document ids. `note_photo` is
the action `photo.note` and leaves no undo; `photo.delete` always asks. There is no second whole request to see an old photo:
`see_photos` is a tool the phone answers inside the turn. A message kept for a connection keeps its photos' ids, and sends
them once there is one.

## Nutrients

`Nutrients` is a map from these keys to a number at least 0: `kcal`, `proteinG`, `carbG`, `sugarG`, `fatG`, `satFatG`,
`monoFatG`, `polyFatG`, `transFatG`, `omega3G`, `fibreG`, `saltG`, `alcoholG`, `cholesterolMg`, `caffeineMg`,
`vitAUg`, `vitCMg`, `vitDUg`, `vitEMg`, `vitKUg`, `b1Mg`, `b2Mg`, `b3Mg`, `b5Mg`, `b6Mg`, `b7Ug`, `folateUg`, `b12Ug`,
`calciumMg`, `ironMg`, `magnesiumMg`, `phosphorusMg`, `potassiumMg`, `zincMg`, `copperMg`, `manganeseMg`,
`seleniumUg`, `iodineUg`, `chlorideMg`, `cholineMg`, `creatineG` (from an app with `train5`: Supplements, below). An absent key means not known, never 0, and a total says how much
of it is known: the `known` share of a day's kcal that came from items giving that nutrient. A label's "trace", "nil"
and "<0.1 g" are 0; a figure nobody can read is left out. A tool call may give
`sodiumMg` instead of `saltG`, and `kj` instead of `kcal`; reading converts them (salt g = sodium mg x 2.5 / 1000;
kcal = kJ / 4.184). Giving both is fine when they agree within 5 % of the larger, or within a label's rounding (0.05 g of
salt, 2 kcal), and the app's own unit is then kept; else `nutrients`. An unknown key, a figure that is not a number of at
least 0, or no figure at all is `nutrients` too; a null is a figure left out; `nutrients` missing or not a map is `shape`.

The server alone takes two more in `save_food` and turns them into the app's before it checks or sends the action, so the
device never sees them: `totalCarbG`, a US label's Total Carbohydrate, which counts the fibre (`carbG` = it less
`fibreG`), and `abv`, a drink's % vol (`alcoholG` = abv x 0.789 x `basis` / 100).

**Arithmetic**, the same on both sides. Every computed figure is rounded to 5 significant figures (`figure`, JavaScript's
`Number(v.toPrecision(5))`) at each of these steps: a conversion; per 100 = figure x (100 / `basis`); an item = per 100 x
(amount in the food's unit / 100); a total = the items' rounded figures added in order, then rounded. An item's weight in
`known` is its kcal, the mean of the others' when it has none, or 1 when no item has any (or all are 0); the share is
rounded to 2 decimals. A total of a nutrient no item gives is absent.

Checks on a food's figures per 100 g or ml (`nutrients` when broken): kcal at most 900; every `G` at most 100; protein +
carbohydrate + fat + fibre + salt + alcohol at most 105; sugar at most carbohydrate and saturated fat at most fat (0.5 g of
rounding allowed); any `Mg` key at most 100,000 and `Ug` key at most 1,000,000. `energy` is the refusal when kcal,
protein, carbohydrate and fat are all given and kcal differs from 4P + 4C + 9F + 2 fibre + 7 alcohol by more than 25 %
(of what the macros give) and more than 30 kcal: a label misread is usually caught here, and the hint says what the macros
add up to.

An estimate in a meal is for its whole amount, so it is checked against that (`checkNutrients`). In g or ml of amount `a`:
kcal at most 9a + 10, every `G` at most a + 1, the same six at most 1.05a + 1 together. In servings or packs the weight is
unknown and only these hold, as they do for every item: kcal at most 8000, a `G` key at most 5000, the `Mg` and `Ug`
limits, the sugar and saturated-fat relations, and `energy`.

## Supplements

A supplement taken is a `log_meal` item like any other, so it needs no collection, field or screen of its own: its
name, the amount as taken (5 g, 1 serving for a tablet) and `nutrients` with `kcal: 0` and its own key, `creatineG` for
creatine and `b12Ug` for B12, the two the meal guide suggests. `kcal: 0` matters: an item without kcal weighs as the
mean of the others in a total's `known` share, so it would turn the day's protein into "at least". Its own key's share
is 0 beside any food, so neither the brief nor the Food page says "at least" or "% known" of creatine. Recording is the
coach's alone (food guide, its `train5` part); "Eating to match" shows under each supplement line what today's log
holds of it ("Logged today: 5 g"), or that none is logged and the coach takes it when told.

`creatineG` came after the other keys, and an older app's reading refuses a key it does not know. So the server refuses,
as `needs_update`, a food action giving `creatineG` to an app without `train5`, with a hint to leave it out, and only
`train5` brings the guide's Supplements part. The request's `food.today.totals` and an item's `creatineG` (beside `tap`,
`caffeineMg` and `alcoholG`) carry it once logged, and the brief words it beside today's label figures, so the coach
sees a dose already logged.

## Foods

`Food {name <=60, brand? <=40, unit: "g" | "ml", per100: Nutrients, serving?, pack?, source: "label" | "estimate", at,
photo?, counts?, batch?}` in `coachState.foods`, at most 200 and 80 KiB, the least recently used dropped. The list's order is the record of
use, the last being the most recent: saving a food or eating it moves it to the end, which is nothing to undo. `serving` and `pack` are amounts in the
food's unit. A food is named by `name`, unique ignoring case; a brand belongs in the name when two would collide.

## Actions (all need `train3`)

| type | fields | checks and effect |
| --- | --- | --- |
| `note_photo` | `photo`, `kind`, `note` <=120 | the photo is in the request or its album, else `no_photo`. Sets the album entry. |
| `save_food` | `name`, `brand?`, `unit`, `basis` (what amount the figures are for: 100, or the serving the label prints), `nutrients`, `serving?`, `pack?`, `source`, `photo?` | `basis` above 0 to 2000 (it, `serving` and `pack` out of range are `shape`); `photo` must be in the album, else `no_photo`; figures are scaled to 100 in code, then checked as above; `serving` and `pack` above 0 to 5000. The same name replaces the food. |
| `log_meal` | as before, with `items` 1 to 12 in place of `proteinG` and `kcal` | each item is `{food, amount, unit}` for a saved food (including one saved earlier in the same turn; else `no_food`) or `{name, amount, unit, nutrients}` for one that is not, its `nutrients` being the coach's estimate for that whole amount. `unit` is `g`, `ml`, `serving` or `pack`; `amount` above 0 to 5000. A serving or pack the food has no size for, g for an ml food, or more than 5000 of the food's unit in all is `unit`. `proteinG` and `kcal` beside `items` are ignored. Not `items`, 0 or over 12 of them, or one that is both forms or neither, is `shape`. Estimates are checked before any food is looked up. |
| `save_batch` (`train10`) | `name`, `items` 1 to 30, `madeG?`, `servings?` | below, "A cooked batch". |
| `fix_meal` | `meal` (`e<n>`, from the request), any of `day`, `time`, `text`, `items`, or `remove: true` | replaces those parts of the meal, or deletes it; `no_meal`. Nothing to change, or `remove` with anything else, is `shape`; a change that leaves the meal as it was is `same`; `day` is checked as `log_meal`'s is. It applies to the meal as stored when the reply lands, which the person may have edited meanwhile. |

The server answers an accepted `save_food` with the figures per 100 as saved, and an accepted `log_meal` or `fix_meal`
with the meal's 8 label figures and the day's totals with it ("at least" where only part is known), so the coach quotes
figures and never adds them up. The request gives a logged meal's kcal and protein alone, so after a `fix_meal` that
changes a meal's food the day's other totals are not given, and the server calls a change `same` only as far as it can
see one; the device decides. The server knows the 80 foods and 60 meals sent: `no_food` for an older one means saving it
again. `log_meal` without `items` is still taken, as before: it becomes
a `meals` document too, with one estimated item (1 serving, named by the text cut to 60 characters, holding `kcal` and
`proteinG`) when either figure is given, and no items when neither is.

On the device, the `ActionOutcome` of an applied `log_meal` or `fix_meal` also holds, all optional and never sent: `day`,
the meal's day; `meal`, its document id (absent once deleted); and `est: true` when any of its figures is an estimate.
The chat's row opens that meal and puts `~` for `summary`'s "about". `summary` names the items that fit in 160
characters and counts the rest ("and 3 more").

Each leaves an undo for 7 days. A meal's undo record carries `meal: {doc, createdAt, was?, now?}`: `was` is the entry
before (none for a meal logged) and `now` a digest of what the action made (none for one deleted). Undoing deletes the
logged meal, puts `was` back, or creates it again at its first `createdAt`; a meal edited or deleted since is refused
`changed`. Past 200 KiB the state drops its oldest undos.

The shared cases are in `functions/coach_talk_fixture.json` under `train3`: `foods`, `album` and `meals` (`{e1: entry}`,
what the request's handles name) are the state every case starts from, at the fixture's `now`. Each of `cases` is `{name,
actions, expect: [null or the refusal code, one per action], caps?}` (`caps`, for the server alone, in place of
`train3.request`'s) with, where they apply, `meals` (each write in order: null
for a deletion, else `{day, time?, items, totals, known?}`, `known` only for shares under 1), `foods` (`{name, per100}`
after the reply, and `serving`, `pack` and `batch` where a case gives them), `album` (`{id, kind, note}`), and the device's own `summary` and `hint`. `train3.request` holds `caps`,
`food`, `album` and `photos` as this build sends them: laid over the top-level `request`, which stays an older build's, it
is a whole request the server must take.

## A cooked batch

The person says what went into a pot and what it made; the coach calls `save_batch` and the app, never the model, adds
the figures up and saves the dish as a food, so a portion later is an ordinary `log_meal` of it by g, serving or pack.
Fields: `name` (the dish and the day, "Chilli, 14 Dec"); `items`, 1 to 30, each exactly a `log_meal` item (a saved food
by name, or an estimate for its whole amount), never `another`; `madeG`, the whole batch cooked, above 0 to 5000 g;
`servings`, the portions it made, an integer 1 to 40. One of `madeG` and `servings` is required; any of this out of
range is `shape`. Estimates are checked as in a meal, and each must give kcal, protein, carbohydrate, fat and fibre (0 where
it has none; else `nutrients`), since one short of them would take them from the whole pot; then the items resolve as `log_meal`'s do (`no_food`, `unit`).

Arithmetic, the same on both sides (`batchFood` in `lib/train/food/meal.dart`, `FoodState.batch` in
`functions/coach/food.js`): the items' total as a meal's (`NutrientTotals.of`, `totalsOf`), keeping only the nutrients
whose `known` share is 1, so a figure some ingredient lacks is left out rather than understated. With `madeG`: per 100 =
total x (100 / madeG), `pack` = madeG, `serving` = figure(madeG / servings) when servings is given, and per 100 is
checked as a label's (`nutrients`, `energy`: a cooked weight too small for what went in is caught here). With servings
alone the batch has no weight: per 100 holds one serving (total x (1 / servings)), `serving` is 100 and `pack` 100 x
servings, checked as an estimate of unknown weight. Such a food is `weightless`: g or ml of it is `unit`, with a hint to
ask what the batch weighed, and the app shows it per serving. No figure known for every item is `nutrients`. The unit is
g, `source` is `estimate` when any item is one, else `label`; the same name replaces the food, keeping its `counts`.

Stored: the food as any other, with `batch {items: [{name, amount, unit}], madeG?, servings?}` (`FoodBatch`), inside the
sealed coach state, so no rules change. `coachStateVersion` is 6, so an older build shows the state but never writes
it, and cannot drop `batch`. The server answers with the figures per 100 g (or
per serving), with a weight and servings one serving's, and names any label nutrient left out, so the coach quotes
them.

Request (`train10`): each of `food.foods` may carry `batch {madeG?, servings?, items?}`, `items` only for the 20 foods
used most recently, at most 30; the brief calls it a batch they cooked, says what it made or that its weight is not
known, and lists what went in only in `look_up meals`, for a correction (saved again whole under its name). The food
guide's "Cooking a batch" and a line of the kitchen guide come only with `train10`; words like "it made about 2 kg"
bring the kitchen guide, so the ingredients leave the kitchen (`kitchen_use`) in the same turn. Saved foods on the
Food page mark a batch, say what it made and list what went in; a weightless one shows its serving's figures and has
no figures page or counts, both being in g.

**In a household**, `save_batch` saves to the household's `batches` shelf (`data-model.md`,
Households), sealed under the household key, never the coach state: both members see it in Saved foods (marked
"household batch"; deleting it deletes it for both; it has no figures page or counts there, its coach saving it again to
correct it), and both coaches get it among the request's `foods` and log portions of it by name. One saved under the name
of one already there replaces it at its id. A member's labels stay their own. The coach also keeps the batch as kitchen
stock (food guide): `kitchen_add` under its name with its cooked weight, and `kitchen_use` of each portion logged; the results of `save_batch`
and of a portion's `log_meal` say so while the turn has a kitchen, and a message naming a saved batch brings the kitchen
guide with the kitchen list. No
new capability: it ships under `train10`, which the app sends (`lib/train/coach/turn.dart`).

## The food log

`meals/{id}`: plaintext `ownerID` and `createdAt` (when it was logged); `sealed` is `MealEntry {v: 1, day, time?, text,
items[{name, food?: true (from the saved food of that name), amount, unit, est, nutrients}], at}` under `sealFile`, at most 16384 + 29 bytes. Update may change only
`sealed`. An item keeps its own nutrients, scaled to the amount, so editing a food later never changes a past meal.
Index `ownerID` ascending, `createdAt` descending; the app follows the last 100 days. Backed up, restored, exported,
deleted and cleaned up with everything else. `coachState.meals` keeps what older builds logged until its 14 days pass
and is shown with the rest; new meals are never written there.

Request: `food` `{today: {date, totals, known?}, days: [{date, totals, known?}] (the 7 before today that have a meal, the 8 label
nutrients only), meals: [{id: "e<n>", day, time?, text, items: [{name, amount, unit, est, kcal?, proteinG?, creatineG?}]}] (last 7
days, at most 60), foods: [{name, brand?, unit, per100 (the 8 label nutrients), serving?, pack?, source}] (the 80 used most
recently)}`. The 8 label nutrients are `kcal`, `proteinG`, `carbG`, `sugarG`, `fatG`, `satFatG`, `fibreG`, `saltG`.
`known` is `{key: share}`, 0 to 1, for the totals given only in part; `foods` run from the most recently used. Meals an
older build kept count in the totals and stay in `meals.recent`, with no `e<n>`. `food` is left out when the log could not
be read within 3 s. `e<n>` is given per request, oldest first; the device keeps the map to document ids for the length of the turn.

## The Food page

`FoodPage` (`lib/train/food/ui/food_page.dart`) is the Food place in the shell (`showPlace`, `TrainPlace.food`); Today's
day line opens it on a day (`FoodPage.open`), and `/train/food` shows the same page as a route. It lists and edits;
adding food is the Log button's Food and the coach. Six tabs (`FoodTab`):

- **Day**: a day at a time: energy, protein against the meal guide's range, the other label nutrients, then vitamins
  and minerals against reference intakes, each with how much of the day is known; the day's meals, each opening its
  one editor (`changeMealFood`), where an amount can be changed or the meal deleted; and, once Train is set up, the
  "Eating to match" row (`EatingPage`).
- **Meals**: the coach's meal plan for this week and next (`MealsView`, `coach-kitchen.md`).
- **Kitchen**: the kitchen list (`coach-kitchen.md`).
- **Spend**: the food shops logged, typed or read from a receipt (`lib/train/food/spend/`; `data-model.md`, Food spend).
- **Trends**: any nutrient over 7, 30 and 90 days, with the eating clock row.
- **Saved foods**: the saved foods, whose figures can be read and corrected.

An estimate is always marked as one. Reference intakes and their source are in `evidence.md`.
