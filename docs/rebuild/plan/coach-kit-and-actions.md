# Actions and the message kit

Owner of seam 1 (actions) and of the message kit: every change the app can make, and every card a coach reply can
show. Follows `README.md` (the spine). Claude's design, not a decision; where an open question would change it, a line
starting **Waits on Jack:** says which.

## 1. What the person sees

- **Whatever a screen can do, the coach can do, and the other way round.** "Add a habit for gum", "wine is 13%", "delete
  last night's second glass", "move Friday's session", "turn off all reminders": each lands as the same change the
  screen makes, with the same words, the same limits and the same Undo. Claude features row 25, training rows 25 and 28,
  logging rows 4, 6, 11 and 13, trends row 4 and account row 16 all ask for this.
- **Small things happen at once, with Undo.** A log, a move or a tick applies straight away and shows a card saying
  exactly what changed, with **Undo** and **Change** (Zoe liked this card, [zoe-2](../../uat/2026-12-17/zoe-2.md)).
  Anything that creates, edits or deletes something the person made, changes a setting, or touches many records
  shows a **confirm card** first: what will change, one button to do it, one to change it.
- **A few things the coach never does.** It links to the page instead: the journal key, the recovery key, sign-in and
  sign-out, deleting the account, App lock, pairing or leaving a household, widening what the coach may read, and the
  clinician-set rules for a child (section 4).
- **Replies are more than words.** A reply can hold charts that are the Trends charts, chips that open any day or
  page, tables, pickers, a plan to look over, a letter, a finding, a check-in to answer, and quick replies. Every card
  also reads as one plain sentence, so VoiceOver, the Watch, Siri and the frozen app all get a reply that makes sense.
- **Cards stay true.** A card points at the records it is about. If an entry is edited, the card shows the new value;
  if it is deleted, the card says so and its buttons go quiet. A chart redraws from the journal and says when it no
  longer matches the words above it.

## 2. How actions work

An **action** is one typed, named change. Every writer calls one: screens, Needs rows, the coach's phone tier, the
Claude tier, App Intents and Siri, widgets, Controls, the Watch (through the iPhone), Live Activities. The store's
write API is visible only to the actions module (Swift access control, `package` level), so a second write path does
not compile. That is debt-lessons rule 3, enforced by the compiler rather than a grep.

```swift
protocol Action: Sendable {
  static var id: ActionID { get }               // "entry.log"; stable, also the coach tool name
  associatedtype Input: Codable & Sendable      // the schema; exported to JSON Schema for the server
  static var policy: ApplyPolicy { get }        // .now(undo:) | .confirm | .uiOnly
  static var entryPoints: [EntryPoint] { get }  // .route(Route.x), .need(NeedKind.y), .intent, .watch, .coach
  static func check(_ i: Input, in: StoreSnapshot, ctx: ActionContext) -> [Refusal]   // stateful checks
  static func apply(_ i: Input, in: inout StoreTransaction, ctx: ActionContext) throws -> Receipt
  static func words(_ i: Input, _ r: Outcome, ctx: ActionContext) -> Words          // summary + every refusal
}
struct ActionContext { let person: PersonID; let units: Units; let locale: Locale; let now: Date; let via: Via }
```

- **Inputs** are a JSON Schema generated from the Swift `Input` types into `actions.schema.json`. The server reads
  that file to build the Claude tier's tools and to run the stateless checks. A CI test regenerates it and fails on a
  diff. One definition serves both sides, which is debt rule 1 applied to schemas; today the copies are hand-kept in
  `lib/train/coach/actions.dart` and `functions/coach_talk.js`.
- **Checks** come in two kinds. Stateless checks (shape, bounds, dates) run on the server and again on the phone.
  Stateful checks (the record exists, the `rev` has not moved, a per-day limit) run on the phone only. The shared
  fixture (`coach_talk_fixture.json` today) grows into `actions.fixture.json`, with cases for every action, and both
  sides run it.
- **Context.** The units, locale and country come from `ActionContext` and never from the caller's text. That closes
  `coach-talks-about-loads-in-kilograms-only` and `coach-not-sent-the-country` (debt rule 3).
- **Words.** Every refusal code has its own words in `words()`. A test lists every code `check` can return and fails
  on any that falls back to generic words (debt rule 6). This closes `server-refusal-words-never-shown` and the 13
  kitchen and plan codes that have no words today (`today-coach-reach.md`, "How it fails"). A refused weight shows the
  nearest loads (`refused-loads-lack-nearest-options`).
- **Receipt.** Every run returns a `Receipt {id, action, outcome: applied|refused(code)|needsConfirm, refs:[RecordRef],
  was/now in the person's units, undo: UndoToken?}`. The "Logged 2 coffees" line is built from the receipt and never
  from model prose. So a reply cannot claim a change it never made, which closes the gap the contract describes at
  `coach-contract.md:498-505`.
- **Durability.** `apply` writes through the store's durable queue before it returns (debt rule 7; owned by
  `data-sync-and-sealing.md`). Undo tokens live in the same sealed, durable store.
- **Batches.** A reply may carry up to 12 actions, as today. Each one checks and applies alone, and a refusal never
  blocks the rest. `entry.logMany` exists so that a set of entries the person reviewed saves as one change with one
  Undo.

### Undo, one rule for every action

- An action with `policy .now(undo:)` returns an `UndoToken` holding the inverse change and the `rev` of every record
  it touched.
- `undo {token}` is itself an action. It is refused as `changed` if a record has moved since, as `gone` if a record is
  deleted, and as `expired` after its window.
- Windows: plan changes until the person's local midnight; everything else 7 days. Both are kept from today
  (`apply.dart:446,526-528`).
- Actions that have no undo today get one:
  - `log_weight` restores or deletes the weigh-in;
  - the kitchen actions restore the item rows they changed;
  - `set_meal_plan` restores the previous week's plan document whole;
  - `cooked` and "I had this" undo as one change.
- Three actions keep **no undo**, because each is the coach's own record rather than the person's data:
  - `coach.weeklyVerdict` and `coach.commend`;
  - `session.decide`, since the session has already acted on it.
- Undo tokens stay readable as the frozen app's `UndoRecord`s where the coach made the change, so Undo still works from
  the Mac thread. This seam is with `data-sync-and-sealing.md`, because `coachStateVersion` gates writes (debt rule 9).

### The parity rule and its tests

**Rule.** Every action has at least one UI entry point and is a coach tool. The only exceptions are the actions on the
UI-only list (section 4), which have no coach tool and no confirm card in the kit. The coach can still link to their
page.

1. **Registry test.** It walks every type that conforms to `Action`.
   - Each action needs ≥1 `.route` or `.need` entry point and `.coach`, unless it is on the UI-only list. Actions on
     that list must not have `.coach`.
   - Every `.route` is a `Route` constant that resolves (debt rule 6).
   - Every action id appears in `actions.schema.json` exactly when it has `.coach`.
2. **Same-result test** (debt rule 3). For each action, the fixture inputs go through the UI view model and through
   the coach path.
   - The coach path is an action call decoded from a tool-call JSON, as the server sends it.
   - Both runs use a seeded in-memory store, in pounds and kilograms and in two locales.
   - The two store diffs and the two `Receipt.words` must be equal.
3. **No second writer.** This holds by compilation: the store's write API is `package`-visible to `Actions` only.
4. **Server equality.** The server runs `actions.fixture.json` against the stateless checks; the phone runs it
   against both kinds of check. This is the current fixture mechanism, extended.

## 3. The catalogue

Columns: **id**; **inputs** (main fields; ids are record ids, never names, rule 2); **checks** (refusal codes);
**undo**; **policy** (now = applies at once with Undo, confirm = card first); **UI entry points**. "Coach" is implied
for every row. Existing coach action names are kept as aliases in the server's tool map, so the frozen app's
`coachState` reads them.

### 3.1 Habits and entries

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `habit.create` | name, unit or own word, category?, cost?, strength? | `same_name`, `unit`, `strength` | delete if no entries since | confirm | First run presets; Settings › Habits › Add |
| `habit.edit` | habitId, changed fields | as create; `locked` (no key) | restore fields | confirm | Habit page › Edit |
| `habit.archive` / `habit.unarchive` | habitId | `already` | inverse | confirm | Habit page; Settings › Habits |
| `habit.setLine` | habitId, amount?, per day/week (null clears) | `amount` | restore | confirm | Habit page › Your line; finding card "Set a line" (logging row 6) |
| `habit.setUsualFood` | habitId, foodId? | `no_food` | restore | confirm | Habit page |
| `entry.log` (alias `log_habit`) | habitId, quantity, at, tags?, note?, urgeLevel?, via | `future`, `unknown_habit`, `archived`, `counted`, `amount`; far above usual becomes `needsConfirm`, not a refusal | delete | now | Log fan tap and hold; tile +1; widget; Control; Siri; Watch; Night out |
| `entry.logMany` | entries[] ≤40, caughtUp | each as `entry.log` | delete all | confirm (review card) | Needs "Nothing logged Tue and Wed"; Log fan › type or say it |
| `entry.edit` | entryId, quantity?, at?, strength? | `gone`, `changed`, `future` | restore | confirm | Entry sheet (logging row 11) |
| `entry.delete` | entryId | `gone`; deletes its linked meal by rule 2 | restore both | confirm | Entry sheet › Delete |
| `entry.setContext` | entryId, tags?, note?, urge? | `gone`, `too_many_tags` | restore | now | "What was going on?" step (logging row 13) |
| `urge.log` | level 1–5, words?, at | `future` | delete | now | Log fan › Urge (logging row 25) |
| `urge.resolve` | urgeId, passed/still/had | `gone` | restore | now | "Still there?" notification; urge row |
| `checkIn.answer` | promptId, urge 0–5, mood? | `closed` (outside its window), `answered` | none needed: a re-answer replaces it in-window | now | Check-in notification; Needs row; chat check-in block |
| `day.note` | day, text ≤2000 (empty clears) | `future`, `long` | restore | now | Today › day note; Needs heavy-day row |
| `day.markClean` | day | `has_entries` | delete mark | now | Needs "anything to add to yesterday?" |
| `nightOut.start` / `.end` | habitId | `running` | end / restart | now | Tile long press |
| `marker.add` / `.remove` | date, name | `long` | inverse | now | History › Chapters |

**Waits on Jack:** whether each habit tile carries a +1 that logs one. If not, the tile entry point leaves
`entry.log`, and nothing else changes.

**Waits on Jack:** whether "Clean day" is saved, so the models can tell a day with nothing from a day not logged. If
not, `day.markClean` is not built (rule 5) and the Needs row offers only "Log something".

**Waits on Jack:** whether the daily "Anything to add to today?" notification stays. If it stays, it is one more
`.need`-less entry point for `entry.log` and `day.markClean`, from its actions.

### 3.2 Mood

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `mood.log` | wordId or family + "can't say", strength, now or today overall, tags?, note?, entryId? | `unknown_word`, `future` | delete | now | Log fan › Mood; wheel after a habit log (mood row 8) |
| `mood.edit` / `mood.delete` | moodId, fields | `gone` | restore | confirm | Mood sheet (mood row 11, one sheet) |

The coach maps a spoken word to a vocabulary id. When the word is unclear it shows that family's chips as a choice
block, never a guessed id (mood row 3).

### 3.3 Food, kitchen and weight

No action here reads the training profile (debt rule 4). A test runs each one with no profile.

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `meal.log` (alias `log_meal`) | day, time?, items or foodId, photoIds? | `future`, `no_food`, `unit`, `nutrients`, `energy` | delete with its habit entry | now | Log fan › Food; recent foods |
| `meal.fix` / `meal.delete` (alias `fix_meal`) | mealId, items? | `gone` | restore | confirm | Food day › meal |
| `meal.countAs` | mealId, habitId or none | `gone` | restore | now | Meal card "What does it count as?" |
| `food.save` / `.edit` / `.delete` (alias `save_food`) | food fields | `nutrients`, `energy`, `in_use` (delete) | restore | confirm | Foods page |
| `food.saveBatch` (alias `save_batch`) | ingredients, portions | `nutrients`, `needs_update` | delete, restore kitchen | confirm | Kitchen › "I cooked" |
| `photo.caption` / `photo.delete` (alias `note_photo`) | photoId, caption | `no_photo` | restore | now | Photo strip |
| `kitchen.add` / `.set` / `.use` / `.remove` | item fields, amounts | `no_item`, `kitchen_full` | restore rows | now | Kitchen page: add by hand, a new UI entry (food row 8) |
| `mealPlan.set` (alias `set_meal_plan`) | week, meals[], cook? | the current plan checks: `over_budget`, `child_meals`, `child_allergen`, `avoid`, `portions`, `leftover`, `kitchen_only`, `prices` | restore previous plan | confirm | Meal plan › Edit week |
| `mealPlan.editMeal` | week, slot, dishId or text | as above | restore | confirm | Plan › meal › Change; "Dishes you've had" picker (food row 13) |
| `mealPlan.had` ("I had this") | plannedMealId | `already_cooked`, `gone` | one undo for the meal, the cooked mark and the kitchen use | now | Needs Tonight row; plan meal (food row 10) |
| `mealPlan.setCook` | plannedMealId, personRef | `not_household` | restore | now | Tonight row (food row 16) |
| `shopping.tick` / `.add` / `.remove` | lineId or text | `gone` | inverse | now | Shopping list (food row 11) |
| `food.setBuying` | level, weeklyBudget? | `amount` | restore | confirm | Settings › Food (food row 12) |
| `weight.log` (alias `log_weight`) | kg or lb as entered, tape?, at | `future`, `shape` | delete | now | Log fan › Weight; Needs weigh-in row |
| `weight.edit` / `.delete` | weighInId | `gone` | restore | confirm | Weight page |

**Waits on Jack:** whether food spend stays. If it stays, `spend.log {total, at, from: typed|receipt}` joins this
table with a Log fan row. If not, it is not built and old spend data stays readable.

**Waits on Jack:** the milk ladder. If its step is to change what the plan allows, `mealPlan.set` reads it in its
checks. Either way the step itself is set only on the child's settings page (section 4).

### 3.4 Training

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `training.setProfile` | goal, days, time, kit, cardio, start level | `kit`, `days` | restore | confirm | Training setup (training row 1) |
| `training.setLoads` | kit item, plates or fixed sets, unit | `unit`, `plates` | restore | confirm | Training settings › Loads (row 28, no longer read-only) |
| `training.setStartWeek` | week | `week` | restore (keeps logs) | confirm | Plan › Start week |
| `plan.setWeek` (alias `set_week`) | weekStart, sessions[] | the current codes: `week_start`, `past`, `per_day`, `off_menu`, `load`, `bounds`, `moves`, … | restore until midnight | confirm (now while the coach runs the plan) | Plan › Edit week |
| `plan.setBlock` / `plan.recordRetest` | as today | `phases`, `no_retest`, `already_given` | restore / delete | confirm / now | Plan header; Needs re-test row |
| `session.move` (alias `move_session`) | sessionRef, to day | `past`, `too_far`, `same_day`, `per_day`, `no_session` | restore until midnight | now | Plan › drag or Move |
| `session.skip` (alias `skip_session`) | sessionRef, owed or excused, why? | `past`, `too_far` | restore | now | Plan › Skip; Needs session row |
| `session.swapExercise` / `session.adjustDose` | as today | `off_menu`, `kind`, `dose`, `zone`, `load`, `bounds` | restore | now | Session preview; player |
| `session.start` | sessionRef or quick session | `running` (one at a time) | none; End is the way back | now | Needs session row › Start; Plan |
| `session.end` (alias `end_session`) | why? | `no_live` | none | confirm | Player › End |
| `session.logWithoutPlayer` | sessionRef, results? | `logged` | delete log | confirm | Session card |
| `session.feedback` | logId, answers or "nothing" | `gone` | replace | now | After-session screen; Needs row (training row 15) |
| `session.morningCheck` | logId, fine/sore/hurt | `closed` | replace | now | Needs row; 09:00 notification |
| `session.decide` (alias `decide`) | verdict, why, restSec | breach-only codes | none | now | Player breach sheet (the app's own default) |
| `owed.writeOff` / `workout.credit` | as today | `not_owed`, `already_credited`, `too_far`, `kept` | restore | now | Progress › Owed; Needs "Count Tuesday's run?" |
| `commitment.make` / `.drop` | as `commit` | `too_many_open` | delete | confirm | Plan › You said |
| `purchase.mark` | purchaseId, bought (with kit) or no | `gone` | restore | now | Purchase card (training row 21: the missing flow is built) |
| `cue.set` | step cue kind, on/off | — | restore | now | Training settings › Cues (row 10) |
| `intake.answer` / `intake.markStale` | questionId, answer or "skip" | `no_answer`, `same` | restore | now | Profile pages; question block |

**Coach-only records.** They have no UI entry and no person-facing write:

- `coach.remember` and `coach.forget`;
- `coach.askQuestion` (`ask_intake`);
- `coach.commend` and `coach.weeklyVerdict`;
- `coach.suggestPurchase`;
- `reminder.coachCheckIn` (`notify`).

These are the coach's own notes, not changes to the person's journal, so parity does not apply to them. The registry
test lists them by name, so the list cannot grow silently.

The person can still see and delete the memory notes on "What your coach remembers". That page lacks deletion today
(`chat_page.dart:2705-2830`), so `coach.forget` gets a UI entry point there.

**Waits on Jack:** whether training keeps its 0 to 1000 standing number. If it goes, no action reads or shows it.
`coach.commend` and `owed.writeOff` stay.

**Waits on Jack:** whether the coach's weekly grade waits for the next open rather than closing after one day. If yes,
`coach.weeklyVerdict` drops its `late` check.

### 3.5 Insights, notes and tags

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `experiment.start` / `.stop` | findingId, rule, days | `running`, `no_finding` | stop / resume | confirm | Finding card › Try it (insights row 12) |
| `experiment.ruleDay` | day, kept? | `not_rule_day` | replace | now | Needs rule row |
| `tags.apply` | targets[], tags[] | `gone`, `too_many_tags` | restore | confirm (review) | Entry or mood sheet; Journal |
| `tags.merge` | from[], to | `same` | split back | confirm | Tag editor › Merge (claude row 6's free path) |
| `letter.save` / `.delete` | letterId | `gone` | restore | now | Letter page |
| `callIt.guess` | week, habitId, low, high | `closed`, `range` | replace | now | Needs Monday row |

**Waits on Jack:** whether Call it is kept. If it is cut, `callIt.guess` and its Needs row are not built.

### 3.6 Settings, notifications and sharing out

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `setting.set` | key from the `SettingKey` registry, value | per key | restore | confirm | Settings rows; each key names its row's route |
| `reminders.allOff` / `.restore` | — | — | restore previous set | confirm | Settings › Turn off all reminders (logging row 28) |
| `checkIns.set` | cadence off/once/few/hourly, window | `window` | restore | confirm | Settings; Needs offer (logging row 26, mood row 9) |
| `moodPrompts.set` | never / 1 in 3 / always | — | restore | confirm | Settings › Mood |
| `source.connect` | health/calendar/… | the system permission sheet is the check | — (Settings › Privacy) | confirm | Patterns "Connect"; Needs row (insights row 2) |
| `export.start` | all or range | `busy` | — (writes a file to the share sheet only) | confirm, tap-only | Settings › Privacy and data › Export (trends row 27, account row 12) |
| `report.make` | range, habits | `empty` | — | confirm, tap-only | History › Report |
| `diagnostics.bundle` | level state-only | — | — | confirm, tap-only | About › Diagnostics (account row 18) |
| `consent.narrow` | areas to untick | — | re-tick needs the UI (section 4) | confirm | Settings › Privacy › What the coach reads |

`SettingKey` covers every non-security setting: units, theme, bedtime, reduce motion, step cues, reminder times, Night
out privacy, and each mood and food switch. The registry test checks that each key names an existing Settings route.
"Tap-only" means the confirm card's button is the person's tap, which then opens the system share sheet: the coach can
prepare it but never send it.

**Waits on Jack:** which themes stay besides Terminal and Neon. That changes the `theme` key's values, nothing else.

**Waits on Jack:** whether guest accounts stay. If they do, every action works for a guest through the screens and the
phone tier. The Claude tier refuses a guest, and its cards offer "Make an account".

### 3.7 Not actions

- Opening a place, a day or a record changes nothing, so it is a **link block** (section 5), not an action. Its
  targets are `Route` constants.
- Read-only answers (counts, charts, tables) read the store and the insights engine. They write nothing.

## 4. UI-only controls

The coach never holds a confirm card for these. When asked, it explains and shows an **open** block to the page, and
the change needs the person's own tap on that page.

| Control | Why UI-only |
| --- | --- |
| Journal key, recovery key (show, copy, rotate, "I've saved it") | A key in a model's context or a chat message is a key leaked; what a new recovery key does to the old one is `data-sync-and-sealing.md` section 5's (debt rule 12) |
| Start a new journal; restore from a backup | Irreversible, or overwrites the journal (account rows 10-11) |
| Sign in, sign out, change email or password, link Apple | Account identity (account rows 4-5) |
| Delete the account | Irreversible (account row 6) |
| App lock on and off | A security control. **Overrules trends row 35** (coach may turn it on), as the feature map chose account row 14's rule: one rule for every security control |
| Pair, join or leave a household; per-person household shares | Pairing is in person by QR (account row 15, food row 15); a household key moves |
| **Widening** what the coach reads (the one consent and each area) | The Claude tier must never widen its own sight. The consent block (section 5) is the real consent component rendered in the chat, so Zoe's "button in the chat" ([zoe-2](../../uat/2026-12-17/zoe-2.md), claude row 1) works, but the change is the person's tap on the component. No model output can produce a consent tap. Narrowing by talk is allowed (`consent.narrow`) |
| A child's clinician-set allergies, rules and milk-ladder step | A plausible wrong value is unsafe and hard to spot (food row 17: the settings page stays the place to record them) |
| Full diagnostics bundle; Health and system permissions | Content leaves through the share sheet; Apple's own sheets grant permissions |

## 5. The message kit

### 5.1 The envelope

What the server returns from the Claude tier, what the phone tier builds, and what is sealed into `coachMessages`:

```json
{ "v": 1, "role": "coach", "text": "Logged 2 coffees.", "answeredBy": "phone",
  "read": ["habits.today"], "blocks": [ { "type": "receipt", "id": "b1", "alt": "Logged 2 coffees at 09:10. Undo available.", "...": "..." } ],
  "actions": [ { "tool": "entry.log", "input": { "...": "..." } } ] }
```

- `text` must read alone: 1 to 1500 characters, plain, with no links or markdown (today's rule). The frozen Flutter
  app shows `text` and the legacy `outcomes`. The phone writes `outcomes` for every receipt, so the Mac thread shows
  the change rows and Undo. Unknown keys such as `blocks` are kept and ignored, which is debt rule 9. That the frozen
  reader ignores unknown keys is **inferred** from its never-throwing parsers; `data-sync-and-sealing.md` must test it.
- `answeredBy` and `read` are owned by `coach-brain.md`; this section owns only their place in the envelope.
- `blocks` holds at most 12. Each block has `type`, `id` and `alt`, where `alt` is one plain sentence used by
  VoiceOver, the Watch, spoken replies, Siri and any client that does not know the type.
- The model never writes figures into a block. Blocks carry **references** (record ids, a series spec, a query id).
  The phone fills them from the store and the one insights engine, so a chart in a reply and a chart on Trends are
  one view (spine seam 5; debt rules 1 and 2).
- **Size.** A sealed message is at most 4000 bytes (`coach-contract.md`, Storage). Blocks are references, so they are
  small. A chart's snapshot is capped at 60 points, and past that only its digest is stored.
- **Checks.** The server checks block shape, `Route` targets, ids and the number of blocks, in the same fixture as
  actions. The phone checks that each reference resolves. A block that fails is dropped, and its `alt` shows as text.
- **Streaming.** The Firebase Apple SDK has a streaming callable API (`stream()` returning `StreamResponse` messages,
  then a result), and the server sends chunks with `sendChunk`. The working block can therefore show step lines while
  a long turn runs. The SDK version this needs is documented inconsistently; `coach-brain.md` checks it against the
  pinned SDK.

### 5.2 Blocks

"Changes or goes" means what happens when the record a block points at is edited, or is deleted.

| type | JSON (beyond `type`, `id`, `alt`) | Renders as | Accessibility | Changes or goes |
| --- | --- | --- | --- | --- |
| `text` | `text` | A paragraph in the theme's body style; Terminal types it out (reduce motion: none) | Read as written | Never changes |
| `receipt` | `receipt` (`action`, `refs`, `outcome`, `was`, `now`, `undo`) | The change row: glyph, line, was → now, **Undo** and **Change**; a refusal in quiet style with its words and a way forward | One element. Label is the line; actions are Undo and Change | Line is the snapshot at apply time. Edited → adds "Changed since". Deleted → "Deleted", Undo off |
| `confirm` | `proposal` (`tool`, `input`), `label`, `destructive?`, `preview` (block ids) | A card with what will change, then primary button `label` and **Change** | The button names the change ("Delete 21:40 wine"); destructive is read as such | `rev` moved → "This changed since; ask again", button off. Tapped → becomes a `receipt` |
| `review` | `proposals[]` (each a tool and input), `ticked[]` | A list with a tick each, the far-above-usual warning inline, and **Save ticked** | Each row is a toggle with its line | Run as one `entry.logMany`; rows whose habit was archived are unticked and marked |
| `link` | `target`: `{route, params}` / `{day}` / `{record: {kind, id}}`; `style`: `chip` or `button` | A chip inline under the text, or a full-width button that pushes the page or sheet | Link trait; label names the place ("Open Thursday") | Missing record → chip grey, "No longer there". A route that is not a `Route` constant fails the server check |
| `chart` | `spec` (`series: [{habit\|nutrient\|mood\|weight, id, measure}]`, `range`, `compare?`, `line?`), or `query` id; `snapshot` (phone-written) | The Trends chart component, same marks, a caption from the engine's figures, tap → Trends at that spec | Swift Charts views take Apple's audio graph (`AXChartDescriptor`); plus a one-line summary from the engine | Always live. If live values differ from `snapshot` → "Updated since this reply" with the old figure |
| `stat` | `figure` (engine function id, args) | One figure with its comparison (as allowed below) | Label is the sentence | Live, as chart |
| `table` | `query` id or `spec`, `columns`, `maxRows` ≤20 | Rows from the on-phone query; whole note opens from a row (Rosa) | A table with headers; rows readable one by one | Re-runs on open; deleted rows vanish; "No matches" in plain words |
| `form` | `fields`: `amount{habitId}` / `time` / `day` / `choice{options}` / `number{unit,min,max}`; `submit` (`tool`, `inputTemplate`) | Native pickers in the card (the amount sheet's stepper, the time dial) | Each control native and labelled; adjustable traits | Submit runs the action, then becomes a `receipt`. Stale record → as confirm |
| `replies` | `options[]` (`label`, `send` text or `tool` and `input`) | Chips under the last message; a tap sends | Buttons | Gone once the person sends anything |
| `question` | `questionId`, `kind` | Yes/no and choice as chips; number as a stepper; text as a field (intake today) | Native | Answered elsewhere → "You answered: …" |
| `checkIn` | `promptId`, `closesAt` | The 0–5 urge scale, then the mood wheel | As the check-in sheet | After `closesAt` → "This check-in has closed", nothing to tap. An answer counts only inside the window (`link_streams.dart:78-81`) |
| `sessionPreview` | `sessionRef` or a `draft` | Steps, minutes, loads in the person's units; **Start** (`session.start`) | List of steps | Moved or done → shows the new day or "Done"; Start off |
| `planPreview` | `week`, `draft` or stored | Seven days, each session or meal, with diffs against the stored plan | Day by day | Stored plan changed → "Plan changed since", diff recomputed |
| `mealPlanPreview` | `week`, `draft` | Dinners with cook, use-first items, shopping count; **Save plan**, **Open shopping list** | Day by day | As planPreview |
| `letter` | `letterId` | Title, period, first lines; **Read**, Share, Print, Copy | Button opens the full page | Deleted → "Letter deleted" |
| `finding` | `findingId` | The Patterns card: plain sentence, strength, **Why?**, **Try it** | As on Patterns | Withdrawn by the engine → "No longer holds", with why |
| `progress` | `kind` (goal, block, experiment, steps), `id` or `steps[]` | A bar or ring with words | `accessibilityValue` as a percentage and words | Live |
| `working` | `steps[]`, `startedAt` | Status lines ("Ran 3 queries on this phone"), elapsed time, **Stop**, Back keeps it running (claude row 2) | Announced as it changes, at most every 5 s | Replaced by the reply; Stop really drops it |
| `labelRead` | `photoLocalId`, `fields` (read on the phone), `target` tool | The photo crop, the values read, **Save** | Values read aloud as fields | The photo is local only; gone → values stay, image removed |
| `consent` | `areas` (preselected none) | The real consent component, the same view as Settings › Privacy | As that page | Ignores any `areas` the model sent; the person ticks |
| `note` | `noteRef` | A quote of the note with its day; **Open note** | Quote trait | Edited → live text; deleted → "Note deleted" |
| `day` | `day` | A small Day Dial of that day; tap opens it | The dial's existing summary | Live |
| `moment` | `kind` (medal, year card, week card), `id` | The medal or card as on its own page, with one restrained motion (reduce motion: fade) | Label states the medal or week plainly, no praise words | Live; never removed |

**Waits on Jack:** whether Penchant may show resisted urges and a plain comparison line such as "a bit above your
usual". If not, `stat` shows two figures side by side with no comparison words, and no block shows urge counts.

**Waits on Jack:** whether Insights also shows plain descriptions with no test behind them. If yes, a `description`
block joins the kit, labelled "description, not a finding". If not, the coach answers such questions with `stat` and
`chart` only.

**Waits on Jack:** whether moods a person logs themselves count toward mood findings. If yes, the `checkIn` block's
"closed" state also says "you can still log a mood", and the finding block names what counted.

**On the Watch and in Siri.** A receipt with Undo renders as an App Intents interactive snippet. `SnippetIntent` is
new in iOS 26 and is the only way to put working buttons in a snippet (Apple, App Intents, "SnippetIntent"). Every
other block falls back to its `alt`. The snippet's design is owned by `watch-and-system.md`.

## 6. Five conversations

### 6.1 "had two coffees"

1. Typed from Today's "type or say it" or in Coach. The **phone tier** parses it (`logging-and-inputs.md` owns the
   parser). It is offline, free and instant.
2. "Two coffees" is one amount, so it becomes **one entry of quantity 2** in Coffee's unit. This is Say it's "one
   entry per amount said" rule (claude row 12). With a volume unit it is 2 × the usual serving. The count must rise
   by 2, which is the fix for Zoe ([zoe-2](../../uat/2026-12-17/zoe-2.md)).
3. If 2 is far above the person's usual (the monthly summary), the reply shows a `confirm` instead.
4. The reply: `text` "Logged 2 coffees." Then a `receipt` with Undo and Change, and `replies`: "What was going on?",
   "Log something else". The mood prompt rides along at its odds (mood row 8). There is no advice nobody asked for
   (Zoe).

   `answeredBy: "phone"`, `read: ["habits"]`.
5. **What leaves the device:** only the entry, through ordinary sync. Plaintext `viceID`, `quantity` and `createdAt`;
   the rest sealed. Nothing goes to Claude.

### 6.2 "am I drinking more than last month?"

1. **Phone tier.** It is a count and a comparison. "Drinking" maps to the habits whose category is alcohol. An unclear
   mapping becomes a `replies` choice of the person's habits.
2. The reply:
   - a `stat` per alcohol habit, from the engine's one function, on the day model (insights row 3: entries before
     05:00 count to the evening before);
   - a `chart` with spec `{series: [wine, beer], range: "this month", compare: "previous month"}`;
   - a `link` to Trends;
   - `replies`: "Why?", "Show by weekday".
3. "Why?" goes to the **Claude tier** under the consent. It sends the daily totals and findings the consent allows,
   and the reply carries `finding` blocks. **What leaves the device:** only on "Why?", and only what `read` lists.

**Waits on Jack:** the plain comparison line. The stat says "1.8 a day this month, up from 1.4" (trends row 9) only if
Jack allows comparison wording.

### 6.3 "plan dinners for the week"

1. The **Claude tier**, meal-plan specialist (`coach-brain.md`). There is no training profile gate (debt rule 4; the
   cause of Jo's failure, [jo-2](../../uat/2026-12-17/jo-2.md)).
2. If the buying level is unset, a `form` comes first: a choice of "Use what I have", "Buy a few things" or "Buy
   freely", plus an optional budget, submitting `food.setBuying` (food row 12).
3. A `working` block streams "Read your kitchen (14 items)", "Checked the children's rules". Then a `mealPlanPreview`
   (draft), a `confirm` "Save plan" with proposal `mealPlan.set`, and a `link` "Open shopping list".
4. The phone runs the child and allergen checks again before saving; the server ran them too.
5. Save gives a `receipt` with **Undo**, which restores the previous plan (new). Tonight's Needs row follows from the
   stored plan.
6. **What leaves the device:**
   - the kitchen;
   - the meal guide and food answers;
   - the household and children's rules;
   - 14 days of meals;
   - the budget.

   All under the consent, each listed in `read`.

### 6.4 "write me a letter about this year"

1. The **Claude tier**, letter specialist. Before anything is sent, a `confirm` shows the letter's preview: the period,
   how many notes and entries, and a "See everything sent" link to the full preview page. Claude row 11 keeps the
   preview even under one consent. Its button reads **Send and write**.
2. A `working` block shows the time and Stop. If the person leaves, a notification says the letter is ready (training
   row 21).
3. The result is a `letter` block with Read, Share, Print and Copy. The letter is saved sealed on the device as today,
   and its receipt lists any dropped passage and why (Ben).
4. **What leaves the device:** the notes and entries of the period, after the preview tap. Nothing is kept on the
   server.

**Waits on Jack:** whether a 12-month or "this year" letter is wanted. If not, the confirm offers the last 6 months
and says that is the limit.

### 6.5 "move Friday's session"

1. **Phone tier.** It resolves "Friday's session" against the plan.
   - With two sessions that day, a `replies` asks which.
   - The target day is a `form` with `day` choices limited to the legal days (the `per_day`, `too_far` and `past`
     checks run before showing them), and a `sessionPreview`.
2. Picking Saturday runs `session.move`, which gives a `receipt` "Moved Strength A to Saturday" with Undo until
   midnight, and `link` "Open plan".
3. If a session is running, the chat opens as the player's sheet, and nothing in this flow can end or cover the
   player. The session lives outside the view tree (debt rule 8; the Siri item).
4. If the coach runs the plan, the next proactive turn sees the move as an applied action.
5. **What leaves the device:** nothing beyond sync.

## 7. Debt-lessons rules this section satisfies

- **1. One source of truth.** One schema file for both sides; figures in blocks from the engine; receipt words from
  the action.
- **2. Links by id.** Every reference is an id; `entry.delete` removes the linked meal; a block on a missing record
  says so.
- **3. The coach is the same actions.** One dispatcher, a compile-time single writer, and the same-result test.
- **4. No training gate.** The food and coach actions are tested with no profile.
- **5. No placeholders.** Actions waiting on Jack are built whole or not at all; the purchase "Bought it" flow is
  built.
- **6. Words match the state.** Every refusal has its own words; every route is a constant.
- **7. Durable writes.** Through the store's queue, with undo tokens durable.
- **8. Navigation never ends a session.** Link blocks and Siri never close the player.
- **9. Mixed clients.** `text` and `outcomes` stay for the frozen app; unknown keys are kept.

## Seams I assumed

- `data-sync-and-sealing.md`:
  - the store's `package`-visible write API, its durable queue and `rev` per record;
  - sealed undo tokens readable as the frozen app's `UndoRecord`s;
  - a test that the frozen reader keeps and ignores `blocks`;
  - the `coachMessages` 4000-byte budget.
- `coach-brain.md`:
  - the router and specialists turn their tool calls into this catalogue's tools;
  - `answeredBy`, `read` and the consent contents;
  - the phone tier calls actions directly;
  - streaming support in the pinned Firebase SDK.
- `logging-and-inputs.md`: the words parser (amount rules, habit matching), the label reader, and the logging pipeline
  behind `entry.log` and `meal.log`.
- `today-and-needs.md`: `NeedKind` entry points, `Route` constants, and how the coach sheet sits over the player.
- `insights-and-models.md`: named figure functions for `stat` and `chart`, finding ids, the check-in window, and the
  on-phone query runner for `query` ids.
- `themes-and-design.md`: the chart, card, dial and picker components blocks render with; the motion rules.
- `watch-and-system.md`: Siri, App Intents snippets, Controls and the Watch, calling actions through the same
  dispatcher.
- `food-and-household.md`: the meal-plan checks and children's rules behind `mealPlan.set`.

## New questions for Jack

1. **When the coach (Claude, not the phone) proposes a change to your plan or your entries, should it apply at once
   with Undo, or wait for your tap?** Today it applies at once with Undo, and Zoe liked seeing the card. Waiting for a
   tap is safer, but adds a tap to every change. **Lean:** single, reversible changes (a log, a move, a tick) apply at
   once with Undo. Anything that edits or deletes what you made, changes a setting, or touches many records waits for
   your tap. That is the design above, so if you do nothing it stands.
