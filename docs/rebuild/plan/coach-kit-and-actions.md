# Actions and the message kit

Owner of seam 1 (actions) and of the message kit: every change the app can make, and every card a coach reply can
show. Follows `README.md` (the spine). Approved by Jack with the plan on 2026-12-18, his changes
applied.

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
- **Replies are calm: one card per reply, one idea per card** (Jack's design direction, spine section 1). A card can
  be a chart that is the Trends chart, a figure, a link, a plan to look over, a letter, a finding or a check-in. Under
  it sits one quiet line saying who answered and what was read (none for a phone reply; "Claude ·
  read: habits, health"), then at most one ghost button and one text link as replies. No chip rows. Every card also
  reads as one plain sentence, so VoiceOver, the Watch, Siri and the frozen app all get a reply that makes sense.
- **Anything with more than one decision opens a flow.** The reply carries a `flow` card: one sentence and one
  button that opens the whole window as a multi-page form (`themes-and-design.md` 4a): logging a meal in three pages,
  planning dinners day by day, setting up check-ins. The flow ends back in the conversation as a `receipt` with Undo.
  The prototype's `#coach*` and `#dinners/*` routes show it.
- **Cards stay true.** A card points at the records it is about. If an entry is edited, the card shows the new value;
  if it is deleted, the card says so and its buttons go quiet. A chart redraws from the journal and says when it no
  longer matches the words above it.

## 2. How actions work

An **action** is one typed, named change. Every writer calls one: screens, Needs, the coach's phone tier, the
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
  - `weight.log` restores or deletes the weigh-in;
  - the kitchen actions restore the item rows they changed;
  - `mealPlan.set` restores the previous week's plan document whole;
  - `mealPlan.had` ("I had this", with its cooked mark) undoes as one change.
- Three actions keep **no undo** because each is the coach's own record rather than the person's data (others have none
  because nothing is stored or the way back is another action: `place.open`, `session.start`, `.next`, `.setDone`):
  - `coach.weeklyVerdict` and `coach.commend`;
  - `session.decide`, since the session has already acted on it.
- Undo tokens live with the message in `coachThread`, which the frozen app never reads, so a change made from the
  phone's conversation is undone from the phone (or from the screen that shows the record). A change the frozen app's
  coach made keeps its own `UndoRecord` in `coachMessages`, undone from the Mac as today (debt rule 9).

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
5. **Plan check, before any Swift.** A script over `docs/rebuild/plan/*.md` finds every backticked id of the form
   `area.verb` and fails on one that is not a catalogue row (conditional rows included), an
   alias, a coach-only record, a part name, an intake id, a query id, an ability variant (`talk.train`) or a stored
   field path (`coachState.verdicts`); once Swift exists the registry test takes over. Run once in the review pass:
   every action id in the twelve files resolves.

## 3. The catalogue

Columns: **id**; **inputs** (main fields; ids are record ids, never names, rule 2); **checks** (refusal codes);
**undo**; **policy** (now = applies at once with Undo, confirm = card first); **UI entry points**. "Coach" is implied
for every row. Existing coach action names are kept as aliases in the server's tool map, so the frozen app's
`coachState` reads them. These ids are canonical in every section of the plan (spine 3a, decision 9).

### 3.1 Habits and entries

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `habit.create` | name, unit or own word, category?, cost?, strength? | `same_name`, `unit`, `strength` | delete if no entries since | confirm | First run presets; Settings › What you track › Add a habit |
| `habit.edit` | habitId, changed fields | as create; `locked` (no key) | restore fields | confirm | Habit page › Edit |
| `habit.archive` / `habit.unarchive` | habitId | `already` | inverse | confirm | Habit page; Settings › What you track |
| `habit.setLine` | habitId, amount?, per day/week (null clears) | `amount` | restore | confirm | Habit page › Your line; finding card "Set a line" (logging row 6) |
| *(cut, logging 7; `cut-list.md`)* `habit.setUsualFood` | habitId, foodId? | `no_food` | restore | confirm | Habit page |
| `entry.log` (alias `log_habit`) | habitId, quantity, at, tags?, note?, urgeLevel?, via | `future`, `unknown_habit`, `archived`, `amount`; far above usual becomes `needsConfirm`, not a refusal | delete | now | Log chooser; row +1; widget; Control; Siri; Watch |
| `entry.logMany` | entries[] ≤40, caughtUp | each as `entry.log` | delete all | confirm (review card) | Needs "Nothing logged Tue and Wed"; Log › type or say it |
| `entry.edit` | entryId, quantity?, at?, strength? | `gone`, `changed`, `future` | restore | confirm | Entry sheet (logging row 11) |
| `entry.delete` | entryId | `gone`; deletes its linked meal by rule 2 | restore both | confirm | Entry sheet › Delete |
| `entry.setContext` | entryId, tags?, note?, urge? | `gone`, `too_many_tags` | restore | now | "What was going on?" step (logging row 13) |
| `urge.log` | level 1–5, words?, at | `future` | delete | now | Log › Urge (logging row 25) |
| `urge.resolve` | urgeId, passed/still/had | `gone` | restore | now | "Still there?" notification; urge row |
| `checkIn.answer` | promptId, urge 0–5, mood? | `closed` (outside its window), `answered` | none needed: a re-answer replaces it in-window | now | Check-in notification; Need page; chat check-in block |
| `day.note` | day, text ≤2000 (empty clears) | `future`, `long` | restore | now | The day › Add a note about this day; Log › Something else › Note |
| `day.markClean` | day, habitIds? (all habits when absent) | `has_entries` (one of those habits has an entry that day) | delete mark | now | Needs "anything to add to yesterday?" |
| *(cut, logging 31; `cut-list.md`)* `nightOut.start` / `.end` | habitId | `running`, `no_night` | end / restart | now | Tile long press; Live Activity End; Watch. Its +1 is `entry.log` with `via: night` |
| `marker.add` | date, name | `long` | inverse | now | History › Look back and Patterns |
| `marker.remove` | markerId | `gone` | restore | confirm (it deletes what the person made: Jack, 2026-12-18) | History › Look back and Patterns |

Each habit row carries a +1 that runs `entry.log` (Jack, 2026-12-17), so the row is one of its entry points.
"Clean day" is saved (Jack, 2026-12-17): `day.markClean` writes a `dayStates` mark the models read as a day with
nothing, not a day unlogged. There is no evening "Anything to add to today?" notification (Jack, 2026-12-17: dropped);
the morning Need page "anything to add to yesterday?" is the only entry point for `day.markClean`.

### 3.2 Mood

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `mood.log` | wordId or family + "can't say", strength, now or today overall, tags?, note?, entryId? | `unknown_word`, `future` | delete | now | Log › Mood; the mood page after a habit log (mood row 8) |
| `mood.edit` / `mood.delete` | moodId, fields | `gone` | restore | confirm | Mood sheet (mood row 11, one sheet) |

The coach maps a spoken word to a vocabulary id. When the word is unclear it shows a `question` card with that family's words as one-tap choices, never a guessed id (mood row 3).

### 3.3 Food, kitchen and weight

No action here reads the training profile (debt rule 4). A test runs each one with no profile.

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `meal.log` (alias `log_meal`) | day, time?, items or foodId, photoIds? | `future`, `no_food`, `unit`, `nutrients`, `energy` | delete with its habit entry | now | Log › A meal; recent foods |
| `meal.fix` / `meal.delete` (alias `fix_meal`) | mealId, items? | `gone` | restore | confirm | Food day › meal |
| `meal.countAs` | mealId, habitId or none | `gone` | restore | now | Meal card "What does it count as?" |
| `food.save` / `.edit` / `.delete` (alias `save_food`) | food fields | `nutrients`, `energy`, `in_use` (delete) | restore | confirm | Foods page |
| *(cut, food 4; `cut-list.md`)* `food.saveBatch` (alias `save_batch`) | ingredients, portions | `nutrients`, `needs_update` | delete, restore kitchen | confirm | Kitchen › "I cooked" |
| *(cut, food 2 for new photos; old photos stay deletable; `cut-list.md`)* `photo.caption` / `photo.delete` (alias `note_photo`) | photoId, caption | `no_photo` | restore | now | Photo strip |
| `kitchen.add` / `.set` / `.edit` / `.use` / `.remove` | item fields, amounts; `.set` replaces one place's items (a shelf photo) | `no_item`, `kitchen_full` | restore rows | now | Kitchen page: add by hand, a new UI entry (food row 8); item › Edit |
| `mealPlan.set` (alias `set_meal_plan`) | week, meals[], cook? | the current plan checks: `over_budget`, `child_meals`, `child_allergen`, `ladder_disallowed`, `avoid`, `portions`, `leftover`, `kitchen_only`, `prices` | restore previous plan | confirm | Meal plan › Edit week |
| `mealPlan.editMeal` | week, slot, dishId or text | as above | restore | confirm | Plan › meal › Change; "Dishes you've had" picker (food row 13) |
| `mealPlan.had` ("I had this") | plannedMealId | `already_cooked`, `gone` | one undo for the meal, the cooked mark and the kitchen use | now | Needs Tonight row; plan meal (food row 10) |
| `mealPlan.setCook` | plannedMealId, personRef | `not_household` | restore | now | Tonight row (food row 16) |
| `shopping.tick` / `.untick` / `.add` / `.remove` | lineId or text; hand lines go to `shoppingLists/{uid}` or the household shelf | `gone` | inverse | now | Shopping list (food row 11) |
| *(cut, food 12; `cut-list.md`)* `food.setBuying` / `food.setBudget` | level / weeklyBudget (null clears) | `amount` | restore | confirm | Settings › Food (food row 12) |
| `child.draft` | childRef?, non-clinical fields (name, date of birth, snacks, dislikes, texture) | `clinical` (allergies, rules and the ladder step are refused: section 4), `gone` | restore, or delete a new child | confirm | Child's settings page |
| `weight.log` (alias `log_weight`) | kg or lb as entered, tape?, at | `future`, `shape` | delete | now | Log › Weight; Needs weigh-in row |
| `weight.edit` / `.delete` | weighInId | `gone` | restore | confirm | Weight page |

| `spend.log` / `.edit` / `.delete` | total, at, from: typed\|receipt | `amount`, `future` | delete / restore | now | Food and Log › "Log a shop"; the Week's shops line (food section 8) |

Food spend is kept small (Jack, 2026-12-17): `spend.log` and the Week's total line, no Spend tab.

The milk ladder acts (Jack, 2026-12-17; `food-and-household.md` section 11a). `mealPlan.set`, `mealPlan.editMeal`,
and every card or reply that offers a food to a child run `ladderAllows` in their checks and refuse with
`ladder_disallowed`. The step itself is set only on the child's settings page by the parent: lowering saves at once,
raising saves only on the page's own confirm sheet. It is UI-only (section 4): no coach tool, no confirm card, and
`child.draft` carrying `ladder` is refused `clinical`.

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
| `session.pause` / `.resume` / `.next` / `.setDone` | none (the running session) | `no_live`, `paused` | inverse for pause and resume; none for next and set done | now | Player; Watch; Live Activity; Siri "Pause my workout", "Next step" |
| `session.end` (alias `end_session`) | why? | `no_live` | none | confirm | Player › End; Watch; Live Activity |
| `session.logWithoutPlayer` | sessionRef, or a workout outside the plan (type, start, minutes, distance?, effort?); results? | `logged` | delete log | confirm | Session card; Log › Workout |
| `session.feedback` | logId, answers or "nothing" | `gone` | replace | now | After-session screen; Need page (training row 15) |
| `session.morningCheck` | logId, fine/sore/hurt | `closed` | replace | now | Need page; 09:00 notification |
| `session.decide` (alias `decide`) | verdict, why, restSec | breach-only codes | none | now | Player breach sheet (the app's own default) |
| `owed.writeOff` / `workout.credit` | as today | `not_owed`, `already_credited`, `too_far`, `kept` | restore | now | Progress › Owed; Needs "Count Tuesday's run?" |
| `commitment.make` / `.drop` | as `commit` | `too_many_open` | delete | confirm | Plan › You said |
| `commitment.settle` | commitmentId, kept or didn't | `gone`, `not_due` | restore | now | Needs "Commitment due" row (`Kept`, `Didn't`); Plan › You said |
| `session.doToday` | sessionRef from another day | `logged`, `running`, `past` | restore (back to its day) | now | Needs owed-session row › Do it today; Plan |
| `session.add` | day, menu item or quick session, minutes | `per_day`, `past`; works with no profile (rule 4) | delete | now | Plan › Add; Log › Workout |
| `owed.makeUp` | owed ref | `not_owed`, `running` | restore | now | Progress › Owed; Needs owed row (starts or logs the snapshot with `makesUp`) |
| `session.fixSet` | logId, set index, reps or load | `fits`, `gone` | restore | now | Session log › Edit set |
| `session.deleteLog` | logId | `gone` | restore | confirm | Session log › Delete |
| `coach.setRunsPlan` | on or off | — | restore | confirm | Training settings › Let the coach run my plan; Needs "Let your coach run your plan?" |
| `purchase.mark` | purchaseId, bought (with kit) or no | `gone` | restore | now | Purchase card (training row 21: the missing flow is built) |
| `cue.set` | step cue kind, on/off | — | restore | now | Training settings › Cues (row 10) |
| `intake.answer` / `intake.markStale` | questionId, answer or "skip" | `no_answer`, `same` | restore | now | Profile pages; question block |

**Coach-only records.** They have no UI entry and no person-facing write:

- `coach.remember` and `coach.forget`;
- `coach.askQuestion` (`ask_intake`);
- `coach.commend` and `coach.weeklyVerdict`;
- `coach.suggestPurchase`;
- `reminder.coachCheckIn` (`notify`): at most one a day, outside the random check-in budget, never within 30 minutes
  of a random moment (spine 3a, decision 2).

These are the coach's own notes, not changes to the person's journal, so parity does not apply to them. The registry
test lists them by name, so the list cannot grow silently.

The person can still see and delete the memory notes on "What your coach remembers". That page lacks deletion today
(`chat_page.dart:2705-2830`), so `coach.forget` gets a UI entry point there.

Training has no standing number (Jack, 2026-12-17: dropped); no action reads or shows one. Week streaks, owed
sessions and medals stay, so `coach.commend` and `owed.writeOff` stay.

The coach's weekly grade waits for the next open (Jack, 2026-12-17): `coach.weeklyVerdict` has no `late` check. It
grades the last finished week on the first open after Sunday 17:00, however late, and a week is graded once.

### 3.5 Insights, notes and tags

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| *(cut, insights 12; `cut-list.md`)* `experiment.start` / `.stop` | findingId, rule, days | `running`, `no_finding` | stop / resume | confirm | Finding card › Try it (insights row 12) |
| *(cut, insights 12; `cut-list.md`)* `experiment.runOn` | experimentId, extra days | `not_running`, `spent` (alpha spending allows no more) | back to the old end | confirm | Experiment card › Run on |
| `finding.dismiss` | findingId or ideaId | `gone` | restore | now | Finding card › Not useful; Patterns idea › Dismiss |
| *(cut, insights 12; `cut-list.md`)* `experiment.ruleDay` | day, kept? | `not_rule_day` | replace | now | Needs rule row |
| `tags.apply` | targets[], tags[] | `gone`, `too_many_tags` | restore | confirm (review) | Entry or mood sheet; Journal |
| `tags.merge` | from[], to | `same` | split back | confirm | Tag editor › Merge (claude row 6's free path) |
| `letter.save` / `.delete` | letterId | `gone` | restore | now | Letter page. Letters live in a sealed device file (`letters`), as today; the cutover handover carries the old file (`data-sync-and-sealing.md` section 9) |
| `callIt.guess` | week, habitId, low, high | `closed` (the week has ended), `range` | replace | now | The weekly card, opened from the Monday "Guess this week" Need page or the coach's Monday message, and from the week's strip line any day until Sunday ends |

Call it stays with its fixes (Jack, 2026-12-17): a Monday Need page, a guess open any day of that week (every guess
is scored; the score says how many came after Wednesday, `insights-and-models.md` section 8), a first score from past
weeks at once, and calls kept in backup (`calls`).

### 3.6 Settings, notifications and sharing out

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `setting.set` | key from the `SettingKey` registry, value | per key | restore | confirm | Settings rows; each key names its row's route |
| `reminders.allOff` / `.restore` | — | — | restore previous set | confirm | Settings › Reminders › Turn off all reminders (logging row 28) |
| `checkIns.set` | pace off, once, or up to three a day (starts at once and rises only when a pattern needs it: Jack, 2026-12-18; spine 3a, decision 1), window | `window` | restore | confirm | Settings; Needs offer (logging row 26, mood row 9) |
| `moodPrompts.set` | never / 1 in 3 / always | — | restore | confirm | Settings › Reminders |
| `source.connect` | health/calendar/… | the system permission sheet is the check | — (Settings › Privacy) | confirm, tap-only: the card's button is the person's tap, which raises Apple's own sheet; the grant itself stays UI-only (section 4) | Patterns "Connect"; Need page (insights row 2) |
| `export.start` | all or range | `busy` | — (writes a file to the share sheet only) | confirm, tap-only | History › Report and export (Settings › Your data links there; trends row 27, account row 12) |
| `report.make` | range, habits | `empty` | — | confirm, tap-only | History › Report |
| `diagnostics.bundle` | level state-only | — | — | confirm, tap-only | About › Diagnostics (account row 18) |
| `consent.narrow` | areas to untick | — | re-tick needs the UI (section 4) | confirm | Settings › Privacy › The consent |
| `need.putAway` | needId, until (tomorrow or for good, as the Need's kind allows) | `gone`, `not_put_away_able` (Closing-tier Needs cannot be put away for good) | bring back | now | Every Need page's "Not now"; writes `NeedState` (`today-and-needs.md` section 2) |

`SettingKey` covers every non-security setting: units, theme, bedtime, reduce motion, step cues, reminder times, and
each mood and food switch. The registry test checks that each key names an existing Settings route.
"Tap-only" means the confirm card's button is the person's tap, which then opens the system share sheet: the coach can
prepare it but never send it.

The `theme` key takes `terminal`, `neon` or `paper` (Jack, 2026-12-17: three themes); an unknown stored id reads as
`paper`. There are no guest accounts (Jack, 2026-12-17), so no action has a guest path.

### 3.7 Opening a place

| id | inputs | checks | undo | policy | UI entry points |
| --- | --- | --- | --- | --- | --- |
| `place.open` | a `Route` constant and its params (a place, a day, a record) | `no_route`, `gone`; over a running session it opens above the player, never in place of it | none (Back) | now | Every screen's navigation; Siri `OpenPlaceIntent`; widgets; notifications |

`place.open` writes nothing to the store. In a reply it is shown as a **link block** (section 5), which runs it, so the
phone tier, Siri and the Watch call the same action the coach's links do.

### 3.8 Not actions

- Read-only answers (counts, charts, tables) read the store and the insights engine. They write nothing.

## 4. UI-only controls

The coach never holds a confirm card for these. When asked, it explains and shows a **link** block (`place.open`) to the page, and
the change needs the person's own tap on that page.

| Control | Why UI-only |
| --- | --- |
| Journal key, recovery key (show, copy, rotate, "I've saved it") | A key in a model's context or a chat message is a key leaked; what a new recovery key does to the old one is `data-sync-and-sealing.md` section 5's (debt rule 12) |
| Start a new journal; restore from a backup | Irreversible, or overwrites the journal (account rows 10-11) |
| Make a backup | The file holds the whole journal and is saved through the save panel, which only the person can drive; the coach links to Settings › Your data › Backup and restore |
| Sign in, sign out, change email or password, link Apple | Account identity (account rows 4-5) |
| Delete the account | Irreversible (account row 6) |
| App lock on and off | A security control. **Overrules trends row 35** (coach may turn it on), as the feature map chose account row 14's rule: one rule for every security control |
| Pair, join or leave a household; per-person household shares | Pairing is in person by QR (account row 15, food row 15); a household key moves |
| **Widening** what the coach reads (the one consent and each area) | The Claude tier must never widen its own sight. The consent block (section 5) is the real consent component rendered in the chat, so Zoe's "button in the chat" ([zoe-2](../../uat/2026-12-17/zoe-2.md), claude row 1) works, but the change is the person's tap on the component. No model output can produce a consent tap. Narrowing by talk is allowed (`consent.narrow`) |
| A child's clinician-set allergies, rules and milk-ladder step | A plausible wrong value is unsafe and hard to spot (food row 17: the settings page stays the place to record them). The ladder step now changes what plans may offer (`food-and-household.md` 11a), so it is set only by the parent on a clinician's say-so: lowering saves at once, raising only through the page's own confirm sheet. The coach never infers, suggests or advances a step |
| Full diagnostics bundle; the grant of Health and system permissions | Content leaves through the share sheet; Apple's own sheets grant permissions (`source.connect` only raises the sheet on the person's tap) |

## 5. The message kit

### 5.1 The envelope

What the server returns from the Claude tier, what the phone tier builds, and what is sealed into `coachThread`:

```json
{ "v": 1, "role": "coach", "text": "Logged 2 coffees.", "answeredBy": "phone",
  "read": ["habits.today"], "blocks": [ { "type": "receipt", "id": "b1", "alt": "Logged 2 coffees at 09:10. Undo available.", "...": "..." } ],
  "actions": [ { "tool": "entry.log", "input": { "...": "..." } } ] }
```

- `text` must read alone: 1 to 1500 characters, plain, with no links or markdown (today's rule). The frozen app
  never reads `coachThread` (spine 3a, decision 5), so the envelope carries no legacy `outcomes` and needs no
  frozen-reader test.
- `answeredBy` and `read` are owned by `coach-brain.md`; this section owns only their place in the envelope.
- `blocks` holds at most 12. Each block has `type`, `id` and `alt`, where `alt` is one plain sentence used by
  VoiceOver, the Watch, spoken replies, Siri and any client that does not know the type.
- The model never writes figures into a block. Blocks carry **references** (record ids, a series spec, a query id).
  The phone fills them from the store and the one insights engine, so a chart in a reply and a chart on Trends are
  one view (spine seam 5; debt rules 1 and 2).
- **Size.** A `coachThread` message uses the file envelope, at most 16 KiB of plaintext (`data-sync-and-sealing.md`
  section 8). Worst case, worked: 1500 characters of text is at most 6000 bytes of UTF-8; 12 blocks of references with
  their `alt` sentences about 300 bytes each, 3600; 12 actions about 200 each, 2400; one chart snapshot of 60 points
  about 1500; the read line and keys under 500: about 14 KB, inside the bound. The encoder refuses a message over the
  bound by dropping the chart snapshot first (the chart redraws from its spec), and a test builds the worst case and
  one byte over.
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
| `link` | `target`: `{route, params}` / `{day}` / `{record: {kind, id}}`; `style`: `chip` or `button` | A chip inline under the text, or a full-width button that runs `place.open` to push the page or sheet | Link trait; label names the place ("Open Thursday") | Missing record → chip grey, "No longer there". A route that is not a `Route` constant fails the server check |
| `chart` | `spec` (`series: [{habit\|nutrient\|mood\|weight\|category, id, measure}]`, `range` (a span or `"all"`), `view: line \| hours \| weekdays`, `compare?` (any series, mood and weight included), `line?`), or `query` id; `snapshot` (phone-written) | The Trends chart component, same marks, a caption from the engine's figures, tap → Trends at that spec | Swift Charts views take Apple's audio graph (`AXChartDescriptor`); plus a one-line summary from the engine | Always live. If live values differ from `snapshot` → "Updated since this reply" with the old figure |
| `stat` | `figure` (engine function id, args) | One figure with its comparison (as allowed below) | Label is the sentence | Live, as chart |
| `table` | `query` id or `spec`, `columns`, `maxRows` ≤20 | Rows from the on-phone query; whole note opens from a row (Rosa) | A table with headers; rows readable one by one | Re-runs on open; deleted rows vanish; "No matches" in plain words |
| `form` | `fields`: `amount{habitId}` / `time` / `day` / `choice{options}` / `number{unit,min,max}`; `submit` (`tool`, `inputTemplate`) | One field: its native control in the card (the amount flow's stepper, the time page). More than one field: a `flow` card instead | Each control native and labelled; adjustable traits | Submit runs the action, then becomes a `receipt`. Stale record → as confirm |
| `replies` | `options[]` ≤2 (`label`, `send` text or `tool` and `input`) | One ghost button and one text link under the card; a tap sends | Buttons | Gone once the person sends anything |
| `flow` | `flow` (a `Route` constant naming the flow), `prefill` (its inputs so far), `label` | One sentence and one primary button that opens the full-window flow at its first unanswered page | Button names the flow ("Plan the week") | The flow's last primary is its only write; it lands back here as a `receipt`. Leaving part-way writes nothing and leaves the card as it was |
| `question` | `questionId`, `kind` | One question in the card: choices as one-tap answers; number as a stepper; text as a field (intake today) | Native | Answered elsewhere → "You answered: …" |
| `checkIn` | `promptId`, `closesAt` | A `flow` card that opens the check-in's two pages: the 0–5 urge scale, then the mood field and its words | As the check-in flow | After `closesAt` → "This check-in has closed", nothing to tap. An answer counts only inside the window (`link_streams.dart:78-81`) |
| `sessionPreview` | `sessionRef` or a `draft` | Steps, minutes, loads in the person's units; **Start** (`session.start`) | List of steps | Moved or done → shows the new day or "Done"; Start off |
| `planPreview` | `week`, `draft` or stored | Seven days, each session or meal, with diffs against the stored plan | Day by day | Stored plan changed → "Plan changed since", diff recomputed |
| `mealPlanPreview` | `week`, `draft` | Dinners with cook, use-first items, shopping count; **Save plan**, **Open shopping list** | Day by day | As planPreview |
| `letter` | `letterId` | Title, period, first lines; **Read**, Share, Print, Copy | Button opens the full page | Deleted → "Letter deleted" |
| `finding` | `findingId` | The Patterns card: plain sentence, strength, **Why?** | As on Patterns | Withdrawn by the engine → "No longer holds", with why |
| `progress` | `kind` (goal, block, steps), `id` or `steps[]` | A bar or ring with words | `accessibilityValue` as a percentage and words | Live |
| `working` | `steps[]`, `startedAt` | Status lines ("Counting"), elapsed time, **Stop**, Back keeps it running (claude row 2) | Announced as it changes, at most every 5 s | Replaced by the reply; Stop really drops it |
| `labelRead` | `photoLocalId`, `fields` (read on the phone), `target` tool | The photo crop, the values read, **Save** | Values read aloud as fields | The photo is local only; gone → values stay, image removed |
| `consent` | `areas` (preselected none) | The real consent component, the same view as Settings › Privacy | As that page | Ignores any `areas` the model sent; the person ticks |
| `note` | `noteRef` | A quote of the note with its day; **Open note** | Quote trait | Edited → live text; deleted → "Note deleted" |
| `day` | `day` | A small Day Dial of that day; tap opens it | The dial's existing summary | Live |
| `moment` | `kind` (medal, year card, week card), `id` | The medal or card as on its own page, with the theme's moment motion (section 5.3; reduce motion: fade) | Label states the medal or week plainly, no praise words | Live; never removed |
| `needs` | none (always today's list from the Needs engine) | One card: "3 things today" and **Start**, which runs the walk-through; at the top of the thread it is "2 things left" after "Not now"; when empty, the status line (`today-and-needs.md` section 1) | As Today's Need slot | Live; a Need answered anywhere clears here |
| `list` | `kind` (shopping, kitchen), optional filter | Tickable lines bound to the shopping and kitchen actions; **Add** field at the foot | Each line a toggle | Live; ticks write through the actions, with Undo |
| `photo` | `photoLocalId` or a meal or shelf photo ref | The image, tap to full screen | Label from the record ("Dinner photo, Tuesday") | Photo gone → "Photo removed" |
| `session` | none (the running session) | The player's controls in small: step, time, **Pause**, **Next**, **Done** | As the player | Ends with the session → becomes its summary |
| `notice` | `kind` (allowance, failure, gate, clarify-none), `code` | One plain sentence for the reason code, the way forward as a button (Verify, Allow this area, Retry, Try tomorrow); the allowance kind shows the day's meter | Label is the sentence | Never changes |

**When a reply needs a `flow`.** A `form`, `review`, `mealPlanPreview` or `planPreview` with more than one decision
is never shown inline: the reply carries a `flow` card instead, and the flow's pages render those blocks one decision
at a time. A `form` with one field, a `confirm` and a `review` of one row stay inline. The server's block check
enforces it.

**The chart reply** is one card: a label, one large figure, the comparison in words, one chart.

Cards other sections name map onto these: clarify is `replies` (two readings as chips) or `form`; an answer is
`text` plus `stat`, `chart` or `table`; the consent card is `consent`; allowance, failure and the area gate are
`notice` (`coach-brain.md` sections 4, 8 and 11).

**A block whose target is not built yet is not offered.** Each build declares its routes and block types in `caps`;
the server's Route check uses that list, so before Trends exists (M5) a chart renders without a tap action, and no
`link` to a missing place passes the check (rule 5).

### 5.3 What makes a reply a pleasure

The goal asks for replies that are "useful and joyful". The kit gets there through craft, never through praise words
(the plain-words rule stands):

- **Speed you can feel.** Phone-tier replies land in under 100 ms with the card already filled; a receipt's glyph
  ticks in as the store confirms.
- **Things you can touch.** Every figure is a live block: drag across a chart to read days, tick a shopping line,
  pause the session, all inside the thread.
- **Each theme's own voice** (three themes: Terminal, Neon, Paper). Terminal types text out with a cursor and draws charts as phosphor traces that settle;
  a receipt prints as a log line. Neon brings a chart's line up with a glow sweep and a medal `moment` with a short
  light bloom. Paper uses ink-like reveals. All fall back to a fade under reduce motion.
- **Small earned moments.** Ending a week's Needs, a new longest run: one `moment` block,
  once, never repeated for the same event.

`themes-and-design.md` mocks two replies per theme (a receipt with Undo and a chart answer) for Jack's eye before M3.

**Counts and comparison lines** (Jack, 2026-12-17: both). `stat` carries an optional `compare` line built by code
from `ComparisonWords` (`insights-and-models.md` section 4), always with its numbers: "1.8 a day. Usually 1.4.", "up
from 1.4". Never a comparison without numbers (Jack's copy rules, `themes-and-design.md` 4a). A `stat` may show resisted urges as a plain count ("3 urges this week, 2 let pass"). No block carries
praise or blame words; a test greps every template against the banned list.

**Descriptions** (Jack, 2026-12-17). A `description` block joins the kit: a plain average, split or count, labelled
"description, not a finding" in its first line and in its `alt`, with no "Try it" and no cause words. It never feeds
`finding` blocks or the coach's findings context.

**Self-logged moods count, adjusted** (Jack, 2026-12-17). The `checkIn` block's "closed" state also says "you can
still log a mood", and every mood `finding` block names what counted ("from 9 check-ins and 21 moods you logged,
adjusted for when you chose to log").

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
4. The reply: `text` "Logged 2 coffees." Then a `receipt` with Undo, and `replies`: "What was going on?" (opens
   that one-page flow) and "Log something else". The mood prompt rides along at its odds (mood row 8). There is no advice nobody asked for
   (Zoe).

   `answeredBy: "phone"`, `read: ["habits"]`.
5. **What leaves the device:** only the entry, through ordinary sync. Plaintext `viceID`, `quantity` and `createdAt`;
   the rest sealed. Nothing goes to Claude.

### 6.2 "am I drinking more than last month?"

1. **Phone tier.** It is a count and a comparison. "Drinking" maps to the habits whose category is alcohol. An unclear
   mapping becomes a `question` card: one-tap choices of the person's habits.
2. The reply:
   - one chart card: the label, one large figure per the engine's one function on the day model (insights row 3:
     entries before 05:00 count to the evening before), its comparison in words, and a `chart` with spec
     `{series: [wine, beer], range: "this month", compare: "previous month"}` whose tap opens Trends;
   - `replies`: "Why?" and "Show by weekday".
3. "Why?" goes to the **Claude tier** under the consent. It sends the daily totals and findings the consent allows,
   and the reply carries `finding` blocks. **What leaves the device:** only on "Why?", and only what `read` lists.

The stat says "1.8 a day this month, up from 1.4" (trends row 9), its comparison words from `ComparisonWords`.

### 6.3 "plan dinners for the week"

1. The **Claude tier**, meal-plan specialist (`coach-brain.md`). There is no training profile gate (debt rule 4; the
   cause of Jo's failure, [jo-2](../../uat/2026-12-17/jo-2.md)).
2. A `working` block streams "Read your kitchen (14 items)", "Checked the children's rules". Then reply text and a
   `flow` card, "Seven dinners are ready to look over", opening the dinners flow (`food-and-household.md` section 6).
3. The flow's pages (prototype `#dinners/0` to `/10`; the buying level page is cut with food row 12): "Three of you are
   eating", with the child's milk ladder step shown as set by a parent on a dietitian's advice, never offered for
   change; then one dinner per page, each stating "Milk-free" or naming the allowed form, with `Keep` or "Another
   idea"; the first time only, a page asking the household's dinner time; then "The week" (`mealPlan.set`): one page
   with the week already scheduled, each day's row saying who cooks, when, and who eats when, worked out from the
   dinner time, each recipe's prep minutes and both people's shared evening busy spans (`food-and-household.md`
   section 6, dinner scheduling). Only days with a conflict are highlighted, each with one tap to change (another
   cook, an earlier prep, "Save me a portion"). Then **Add to calendar**, whose events link to the recipe by
   `penchant://` ids. No page asks who preps or who eats, and none explains the checks or the links.
4. The phone runs the child and allergen checks again before saving; the server ran them too.
5. Save lands back in the thread as a `receipt` with **Undo**, which restores the previous plan (new), and a text
   link "Open shopping list". Tonight's Need follows from the stored plan.
6. **What leaves the device:**
   - the kitchen;
   - the meal guide and food answers;
   - the household and children's rules;
   - 14 days of meals.

   The busy spans used for scheduling never go to Claude: the phone schedules after the plan arrives.

   All under the consent, each listed in `read`.

### 6.4 "write me a letter about this year"

1. The **Claude tier**, letter specialist. Before anything is sent, a `confirm` shows the letter's preview: the period,
   how many notes and entries, and a "See everything sent" link to the full preview page. Claude row 11 keeps the
   preview even under one consent. Its button reads **Send and write**.
2. A `working` block shows the time and Stop. If the person leaves, the letter waits as a strip line; a "ready"
   notification exists only if the M0 probe shows a local post works (spine 3a, decision 7; training row 21).
3. The result is a `letter` block with Read, Share, Print and Copy. The letter is saved sealed on the device as today,
   and its receipt lists any dropped passage and why (Ben).
4. **What leaves the device:** the notes and entries of the period, after the preview tap. Nothing is kept on the
   server.

The confirm offers 1, 3, 6 or 12 months, or "this year" (Jack, 2026-12-17: "Yes, add a year"); "this year" is the
default in December and January. A period too large for the payload is trimmed from its start, and the confirm says
so before Send ("Covers 14 March to today").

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
- **9. Mixed clients.** The conversation lives in `coachThread`, which the frozen app never reads, so no frozen client sends a Swift turn to Claude.

## Seams I assumed

- `data-sync-and-sealing.md`:
  - the store's `package`-visible write API, its durable queue and `rev` per record;
  - sealed undo tokens on `coachThread` messages;
  - the `coachThread` collection and its 16 KiB envelope.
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

## Questions for Jack

None open. Decided on the lean (Jack, 2026-12-18): a single reversible change Claude proposes applies at once with
Undo; anything that edits or deletes what the person made, changes a setting or touches many records waits for a tap.
