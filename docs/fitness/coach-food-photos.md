# Train's coach: photos and food

An extension of `coach-contract.md`, with the same rules: the device and the server both check, code does the
arithmetic, and everything stored is sealed. The app sends the capability `train3` beside `train2`; without it the
server offers and accepts none of this, so the server deploys before the app. `coachStateVersion` is 3: an older
build would drop `foods` and `album` on its next write, so it shows the state and never writes it.

## Photos

- **Attaching.** The person attaches up to 6 photos to a message, from the camera or the library on iPhone and from
  files on the Mac. Text is optional when there is a photo. Nothing goes until Send.
- **What a photo is.** The platform re-encodes each one as a JPEG: upright, long edge at most 2000 px, no metadata (so
  no place or time taken), at most 520,000 bytes (quality drops in steps until it fits, then size). The original is
  never kept.
- **Storage.** `coachPhotos/{id}`: plaintext `ownerID` and `createdAt`; `sealed` is the JPEG under
  `Sealer.sealFile`, the document path as associated data, at most 524288 + 29 bytes. Never updated. The person's
  `CoachMessage` holds `photos`: at most 6 document ids.
- **Album** (`coachState.album`, at most 300, oldest dropped from the list but not from the chat):
  `{id: "f<n>", doc, at, kind?, note?}`. `f<n>` is the only id the coach sees. `kind` is `label`, `meal`, `kit`,
  `body` or `other`, and `note` (at most 120 characters) says what it shows; both come from the coach's `note_photo`.
- **Request.** `photos`: at most 6 of `{id, day, kind?, note?, data}` (`data` base64 JPEG), the turn's new photos, or
  those the coach asked to see again. `album`: the newest 60 entries, `{id, day, kind?, note?}`, with no image.
  `validInput` checks each is a JPEG by its first bytes and within the size; images do not count toward the
  request's character limit. The server puts them before the text, each after a line naming its id and day. It never
  logs one, nor anything about what it shows.
- **Seeing an old photo.** The server tool `see_photos {photos: [1 to 4 album ids]}`: a photo already in the request
  is answered at once. Otherwise the turn stops with `{reason: "photos", want: [ids], cost}`, having applied nothing,
  and the device sends the same request again with those photos added (6 in all, the turn's own first) and
  `again: true`. A turn marked `again` never stops this way twice. The message's cost is both calls'.
- **Deleting** one, from the viewer, deletes its document and its album entry; the chat then says "Photo deleted".
  Account deletion, orphan clean-up and "Start a new journal" cover `coachPhotos`. The backup file leaves photos out
  (it is built in memory) and says so.

## Nutrients

`Nutrients` is a map from these keys to a number at least 0: `kcal`, `proteinG`, `carbG`, `sugarG`, `fatG`, `satFatG`,
`monoFatG`, `polyFatG`, `transFatG`, `omega3G`, `fibreG`, `saltG`, `alcoholG`, `cholesterolMg`, `caffeineMg`,
`vitAUg`, `vitCMg`, `vitDUg`, `vitEMg`, `vitKUg`, `b1Mg`, `b2Mg`, `b3Mg`, `b5Mg`, `b6Mg`, `b7Ug`, `folateUg`, `b12Ug`,
`calciumMg`, `ironMg`, `magnesiumMg`, `phosphorusMg`, `potassiumMg`, `zincMg`, `copperMg`, `manganeseMg`,
`seleniumUg`, `iodineUg`, `chlorideMg`, `cholineMg`. An absent key means not known, never 0, and a total says how much
of it is known: the `known` share of a day's kcal that came from items giving that nutrient. A tool call may give
`sodiumMg` instead of `saltG`, and `kj` instead of `kcal`; reading converts them (salt g = sodium mg x 2.5 / 1000;
kcal = kJ / 4.184). Giving both is fine when they agree within 5 %, else `nutrients`.

Checks on a food's figures per 100 g or ml (`nutrients` when broken): kcal at most 900; every `G` at most 100; protein +
carbohydrate + fat + fibre + salt + alcohol at most 105; sugar at most carbohydrate and saturated fat at most fat (0.5 g of
rounding allowed); any `Mg` key at most 100,000 and `Ug` key at most 1,000,000. `energy` is the refusal when kcal,
protein, carbohydrate and fat are all given and kcal differs from 4P + 4C + 9F + 2 fibre + 7 alcohol by more than 25 %
and more than 30 kcal: a label misread is usually caught here, and the hint says what the macros add up to.

## Foods

`Food {name <=60, brand? <=40, unit: "g" | "ml", per100: Nutrients, serving?, pack?, source: "label" | "estimate", at,
photo?}` in `coachState.foods`, at most 200, the least recently used dropped. `serving` and `pack` are amounts in the
food's unit. A food is named by `name`, unique ignoring case; a brand belongs in the name when two would collide.

## Actions (all need `train3`)

| type | fields | checks and effect |
| --- | --- | --- |
| `note_photo` | `photo`, `kind`, `note` <=120 | the photo is in the request or its album, else `no_photo`. Sets the album entry. |
| `save_food` | `name`, `brand?`, `unit`, `basis` (what amount the figures are for: 100, or the serving the label prints), `nutrients`, `serving?`, `pack?`, `source`, `photo?` | `basis` above 0 to 2000; figures are scaled to 100 in code, then checked as above; `serving` and `pack` above 0 to 5000. The same name replaces the food. |
| `log_meal` | as before, with `items` 1 to 12 in place of `proteinG` and `kcal` | each item is `{food, amount, unit}` for a saved food (including one saved earlier in the same turn; else `no_food`) or `{name, amount, unit, nutrients}` for one that is not, its `nutrients` being the coach's estimate for that whole amount. `unit` is `g`, `ml`, `serving` or `pack`; `amount` above 0 to 5000. A serving or pack the food has no size for, or g for an ml food, is `unit`. |
| `fix_meal` | `meal` (`e<n>`, from the request), any of `day`, `time`, `text`, `items`, or `remove: true` | replaces those parts of the meal, or deletes it; `no_meal`. |

The server answers an accepted `log_meal` or `fix_meal` with the totals the code worked out and the day's totals with
it, so the coach quotes figures and never adds them up. `log_meal` without `items` is still taken, as before.
Each leaves an undo for 7 days.

## The food log

`meals/{id}`: plaintext `ownerID` and `createdAt` (when it was logged); `sealed` is `MealEntry {v: 1, day, time?, text,
items[{name, food?, amount, unit, est, nutrients}], at}` under `sealFile`, at most 16384 + 29 bytes. Update may change only
`sealed`. An item keeps its own nutrients, scaled to the amount, so editing a food later never changes a past meal.
Index `ownerID` ascending, `createdAt` descending; the app follows the last 100 days. Backed up, restored, exported,
deleted and cleaned up with everything else. `coachState.meals` keeps what older builds logged until its 14 days pass
and is shown with the rest; new meals are never written there.

Request: `food` `{today: {date, totals}, days: [{date, totals}] (the 7 before today that have a meal, the 8 label
nutrients only), meals: [{id: "e<n>", day, time?, text, items: [{name, amount, unit, est, kcal?, proteinG?}]}] (last 7
days, at most 60), foods: [{name, brand?, unit, per100 (the 8 label nutrients), serving?, pack?, source}] (the 80 used most
recently)}`. The 8 label nutrients are `kcal`, `proteinG`, `carbG`, `sugarG`, `fatG`, `satFatG`, `fibreG`, `saltG`.
`e<n>` is given per request, oldest first; the device keeps the map to document ids for the length of the turn.

## The Food page

Route `/train/food`, from Plan's "Eating to match" card, the chat's meal rows and Today. A day at a time: energy, protein
against the meal guide's range, the other label nutrients, then vitamins and minerals against reference intakes, each
with how much of the day is known; the day's meals, each opening to its items, where an amount can be changed or the
meal deleted; trends over 7, 30 and 90 days for any nutrient; and saved foods, whose figures can be read and corrected.
An estimate is always marked as one. Reference intakes and their source are in `evidence.md`.
