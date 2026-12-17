# Train's coach: the contract

The coach sets up and runs the person's plan. They talk to it in plain words ("skipping today", what they ate, "that
was too long"), and it changes the plan itself. It gives plain feedback, holds them to what they said they would do as
firmly as they asked, decides mid-session when a bound breaks, and debriefs a session afterwards. This file is the
interface between the device (`lib/train/coach/`, `lib/train/`), the server (`functions/coach_talk.js`) and the stored
data. The types and JSON codecs are in `lib/train/coach/` and `test/train_coach_contract_test.dart`. Change a shape
here only together with its type, the server's schema and every caller. `docs/architecture/training.md` says how the
screens use it.

The coach came from Jack's requests on 2026-12-08 and 2026-12-09, and so did the action set, the live workout, the
bounds and the debrief. Every specific number below is **Claude's choice** unless it says otherwise; `docs/history/handover-to-2026-12-16.md` ("Jack's calls, Train 2")
lists the ones Jack might overrule. There is no screening, doctor step or gate (Jack, 2026-12-09: "still no upfront
doctor checks or red tape").

## Architecture

```
device (journal key)                                     server (no key)
--------------------                                     ---------------
trigger (message, after a session, week start,
verdict due, quiet, check-in, intake done, breach)
  -> coachTurnRequest(...)  allowlisted JSON   ------->  coachTalk callable
                                                           validInput (refuses unknown keys)
                                                           cap 60 a day per uid
                                                           model calls with one tool per action,
                                                           each call checked and answered
                                                           "Accepted" or "Refused: <code> (hint)",
                                                           guides and data read on demand
  <------- { reason, reply: {message, actions}, cost } <--
  CoachReply.fromJson, checkAction (stateless, again)
  applier: stateful checks, then a transaction on coachState
  write coachMessages: the person's message, then the coach's reply with outcomes
  show; a refused action shows as a line under the message
```

- **Actions are tool calls** (Jack, 2026-12-08). `TOOLS` in `functions/coach_talk.js` has one tool per action type
  (never strict: the full union compiled to a grammar the API refused as too large), the reads below, and the server's web search while the buying guide is open. The
  server runs the stateless checks on each call and returns "Accepted" or "Refused: <code> (hint)", so the model can
  fix a call in the same turn; the words after the last tool results are the message, and words written beside calls
  give way to them. A message past 1500 characters is cut after its last whole sentence, so the turn's changes are kept. The device still receives `{message, actions}` and checks every action again.
- **Models.** Turns triggered by `weekStart`, `verdictDue` or `intakeDone` (or a retry of one) run on
  `claude-opus-5-5` at effort medium (`max_tokens` 16000; a week of meals for a household with a child at effort low:
  `coach-kitchen.md`, "Children"); the rest on `claude-sonnet-5-5` at effort low
  (`max_tokens` 8000, or 24000 for a `train7` message asking for a week of meals: `coach-kitchen.md`, "Models"), all
  with adaptive thinking. At most 5 model calls and 3 web searches a turn, within 110 s for all of them (90 s with photos); the
  device waits 125 s; the callable allows 360 s, for a week of meals. A `breach` turn runs on Sonnet with at most 2
  model calls in 25 s, and the device waits 30 s. Calls that only read (below) come on top of the 5, at most 3 of them, within the same
  110 s.
- **The model reads a brief, not the request** (`functions/coach/brief.js`). The checks use the request as sent; the
  model gets it as plain lines in three blocks, slowest-changing first: who they are (profile, loads, intake, meal
  guide, menu); the guides the turn comes with and where things stand (memory, block, plan, calendar, logs, ledger,
  standing, Health and habits in short, findings); this turn (chat, applied and refused, the live session, the time,
  the trigger and their words). The brief says what was not shared and what `look_up` still holds: planned sessions
  and logs in full, the intake's wording, every recent meal, Health and habits day by day, every workout.
  After a session the last block lists what the log reported (pain, what got in the way, broken bounds, an exercise called
  dull) as lines the message must answer, and the plan guide's full sessions mark each exercise a log calls dull.
- **Caching.** The tools and system prompt are one cached prefix, byte-identical for every turn of a model, and each of
  the three blocks ends at a breakpoint (four is the API's limit), so a second message within five minutes re-reads
  all that has not changed. When the model reads something, the last breakpoint moves to it. Nothing that varies may go
  in `TOOLS`, `core.md` or a guide's `when`. An app with `train3` has a prefix of its own (`TOOLS3`, and two more lines of
  index), 11,884 tokens against 10,452 without, and one with `train4` too (`TOOLS4`, `another` on a meal's item), 11,924,
  and one with `train6` beside `train4` too (`TOOLS6`, adding `mark_stale`, `log_habit` and `log_weight`).
  The one other prefix is a turn whose buying guide is open: `web_search` joins
  the tools, from the next call on when the model opened the guide itself, and the thinking written before it is dropped,
  since the API ties thinking to the tools it was written under.
- **Reads are not actions.** `open_guide`, `read_evidence` and `look_up` are served inside the turn: they never reach the
  device, never count toward the 12 actions, and are never in the refusal count. A breach turn is given all it needs and
  may not read.
- **Bounds live in code.** Lengths, numeric ranges and array sizes are checked in code on both sides, since the API's
  tool schemas do not enforce them.
- **Daily cap 60** turns per uid, shared by the person's messages and proactive turns. The device makes at most 6
  proactive turns a day.
- **The server refuses** a guest or an unverified email (`verifiedCaller`), as every Claude callable does. It logs only
  the triggers, a reason code, the model, the number of calls and searches, the names of the guides the model opened,
  the action types and refusal count, whether `health`, `habits`, `mood` and `food` were present, and how many photos there were
  (`logFields`). Never text.
- **Failure is never silent.** If the call fails, the reply is refused, or the device times out, the person's message
  stays in the chat marked "Not sent", with Try again (except at the daily limit), which re-sends the same request
  with trigger `retry` and the original trigger in `retryOf`. The device reads a reply only when the server's reason
  is `ok`.

**Capability.** The request carries `caps`, at most 12 strings matching `^[a-z0-9]{1,16}$` (8 until `train10`, so a
server older than it refuses every request of an app that sends it); the app sends `["train2", "train3", "train4", "train5", "train6", "train7", "train8", "train9", "train10", "train11"]`
(`requestCaps` in `turn.dart`). Without `train2` the server refuses, as `needs_update`, any action or step field an
older app would drop: `kg`, `bounds`, `moves`, `hrStop`, `decide`, a session over 150 minutes, a timed step over
7200 s. So the server deploys before the app, and an older app is never told "Accepted" for something it would lose.
The server checks this per call, so the tool list, and with it the cached prefix, never varies. `v` stays 1. `train3` is
photos and food (`coach-food-photos.md`); `train4`, which counts only beside it, is the meals logged since the coach last
spoke (`one-event.md`); `train5`, only beside `train4`, is the `creatineG` nutrient, refused as `needs_update` without
it (`coach-food-photos.md`, "Supplements"); `train6` is weigh-ins and the intake's dates: the request's `body`
(refused whole without it) and each intake answer's `at` and `stale`, and the `log_weight`, `mark_stale` and
`log_habit` actions, refused as `needs_update` without it, whose tools only an app with `train4` and `train6` is given
(`TOOLS6`). `train7` is the kitchen and the week's meals (`coach-kitchen.md`): the request's `kitchen` (refused whole
without it) and the `kitchen_set`, `kitchen_add`, `kitchen_use` and `set_meal_plan` actions, refused as `needs_update`
without it, whose tools only an app with `train4`, `train6` and `train7` is given (`TOOLS7`), and the request's `spend` (refused
whole without it). `train8`, only beside `train7`, is buying, the budget and a plan's prices (`coach-kitchen.md`, "Buying
and the budget"): the request's `kitchen.currency`, `buying`, `budget` and a plan's `prices` and `currency` (the request
refused whole without it), and set_meal_plan's `prices`, refused as `needs_update` without it (`TOOLS8`). The same cap
carries a household's turn (`coach-kitchen.md`, "In a household"): the request's `household`, set_meal_plan's
`partnerKcal`, `portions` and `cook`, and `cooked`, offered only with a request that carries `household` (`TOOLS8H`).
`train10`, only beside `train9` and `train4`, is a cooked batch (`coach-food-photos.md`, "A cooked batch"): a saved
food's `batch` in the request (refused whole without it) and the `save_batch` action, refused as `needs_update`
without it, whose tool is added to the list only for an app that sends it. `train11`, on its own, is the person's
daily mood: the request's `mood` (below), refused whole without it. It adds no action.

## Variant ids and the menu

The coach chooses steps only from the menu. A menu entry is `MenuItem` (`lib/train/coach/menu.dart`): `id`, `name`,
`class` (`strength`, `cardio`, `mobility`), `needs`, `perSide`, and `load` for a weighted item.

- **Ids**: lower-case words and digits joined by hyphens, at most 40 characters (`variantIdPattern`). They are stable
  for good once shipped, because logs and ledger entries name them; a test pins every id. A kit-specific variant
  takes a kit suffix (`goblet-squat-db`, `goblet-squat-kb`). Cardio uses one id per activity (`walk`, `brisk-walk`,
  `run`, `cycle`, `row-erg`, `elliptical`, `stairs`, `swim`, `skipping`, and the conditioning moves). Mobility covers
  `breathe`, `mobility`, `stretch`, `warm-up` and the single moves a sequence is made of (`march`, `arm-circles`,
  `cat-cow` and the rest). Names collide, so names are never keys.
- **`coachMenu(kit, cardio:)`** (`lib/train/programme.dart`) lists the table's strength variants the kit allows, the
  home accessories (`home_menu.dart`), with `Equipment.gym` the 17 gym lifts (`gym_menu.dart`, each `needs: {gym}`; a
  gym does not imply the home kit), and every timed move (`timed_menu.dart`) except the bike, rower and elliptical
  when they are not the person's own activity. The fullest menu holds 100 items; the server takes 120.
- **The device builds Blocks from a spec.** For each step, the variant's figure, how-to, cue and `needs` come from the
  programme by id, and the doses come from the spec. A dose out of bounds refuses the step, and with it the session and
  the action (`StepSpec.fromJson` returns null), exactly as `adjust_dose` refuses one; nothing is clamped. A step's
  `cue` from the coach replaces the variant's cue for that session only.
- **The menu goes with every request** as `menu: [MenuItem.toJson()]`. Only what the kit allows is listed.

## Sessions (`lib/train/coach/session_spec.dart`)

`SessionSpec {kind, title, warmup[], groups[{rounds, steps[]}], cooldown[], why, hrStop?}`. A step is
`StepSpec {variant, sets, reps, restSec, seconds, zone, cue, kg?, bounds?, moves?}`. Checks (`checkSession`,
`checkStep`, in the server's order):

| Field | Bound |
| --- | --- |
| kind | walk, easy, intervals, strength (snacks stay the engine's) |
| title | 1 to 40 chars; why up to 300 |
| warm-up, cool-down | at most 4 steps each; groups 1 to 8, each with 1 to 8 steps and 1 to 12 rounds; 20 steps in all |
| strength step | needs sets (1 to 6) and reps, no seconds; zone `rir` (0 to 5) or `rpe` |
| reps | `8–12`, `10`, `AMRAP`, or a hold `20–40 s`; 1 to 50 reps, holds 5 to 180 s |
| cardio step | needs seconds (10 to 14400), no sets or reps; zone `hr` (40 to 100 % of max) or `rpe` (6 to 20) |
| mobility step | needs seconds (10 to 7200); zone `rpe` at most |
| restSec | 0 to 600 |
| kind vs steps | a strength session holds at least one strength step; walk, easy and intervals hold none |
| length | `estimateMinutes` 5 to 240 (40 s of work per set, doubled per side, plus rest; rounded to 5) |
| `kg` | Loads, below |
| `moves` | Moves, below |
| `bounds`, `hrStop` | Bounds, below |

`rounds` on a cool-down step is passed over; on a warm-up step it is refused.

A session as served is kept as a `SessionSnapshot {key, minutes, spec}`. Step `name`s are filled in by the device, so
the snapshot still reads if a variant is ever withdrawn. How-to text and figures are not stored; they are looked up by
id when drawn. Keys: the table's (`n-w03-int`, `~easy`/`~rest` when readiness eased it), and the coach's
`c-<yyyyMMdd>-<ordinal>`. `sessionKeyWeek` returns null for `c-` keys (as for the old `p-` keys), so coach sessions
never move the table's replay.

**Table sessions.** `Block` carries `variant` (a menu id). `snapshotOf(SessionPlan)` turns any served plan, table or
coach, into a snapshot, and `planFromSnapshot` takes a menu back: every log's `served` and every ledger entry's
snapshot come from it. Table weeks are not copied into `coachState` ahead of time. The first change to a session of a
table week (move, skip, swap, adjust) first copies that whole week into `coachState.weeks` as an authored week
(`_materialise` in `apply.dart`, keeping the table's keys and refs), then applies the change. Authored weeks are served whenever
they exist, not only while the coach runs the plan.

**Days close and standing run whenever a `coachState` exists**, whether or not `runsPlan` is on: the ledger records
the table's sessions as well as the coach's, so what was scheduled is never lost.

**Readiness goes to the coach while it runs the plan.** `upcoming(..., coachRuns: true)` serves a coach-written
session as written. The request's `plan` carries `readiness` and `runsPlan`, and the prompt makes the call the
coach's. Table sessions, and every session while the coach does not run the plan, still ease as before.

**Session refs.** The request names each scheduled session `"yyyy-MM-dd/<ordinal>"` (`SessionRef`). The ordinal is
given when the session is placed, unique on its day, and never reused.

## Loads

- **The kit's loads** (`TrainingProfile.kit`, sealed profile key `kit`, about 300 bytes at most): how the loads are
  made up, so the editor reopens as it was left. `{"db": Rack, "kb": Rack}`, each optional. A `Rack` is
  `{"t": "plates", "h": <handle kg>, "n": <handles, 1 or 2>, "p": [[<plate kg>, <how many plates>], ...]}` (at most 12
  plate sizes, at most 40 plates of a size) or `{"t": "list", "n": <how many of each, 1 or 2>, "w": [<kg>, ...]}` (at
  most 40), which for an adjustable implement also holds `"r": [<lightest kg>, <heaviest kg>, <step kg>]`. Loads come
  from `w` alone; `r` only reopens the editor as a range, and one that will not read is dropped, keeping `w`. All
  weights in kg to 0.01, whatever unit the editor shows.
- **What a rack can be set to** (`lib/train/loads.dart`, pure): `rackLoads(rack, {together})`, ascending and unique,
  at most 200 kg. For `plates`, a handle carries plates in pairs (one each end): one implement may use every pair; two
  implements at the same load (`together: 2`, which needs `n` 2) share them. For `list`, `together: 2` needs `n` 2.
- **Which loads a menu item takes.** `MenuItem.load`: `db` (one dumbbell at a time), `db2` (a dumbbell in each hand),
  `kb`, `bar` (the bar with its plates), `machine`; absent for bodyweight, band and timed items.
- **Request.** `profile.loads`: `{"db": [...], "db2": [...], "kb": [...]}`, each at most 40 numbers from 0.5 to 200,
  ascending (equal neighbours allowed), thinned evenly keeping both ends (`coachLoads`). A list that is absent means
  any load is allowed.
- **A step's load.** `StepSpec.kg` (0.5 to 500), only on a strength step whose menu item has `load`, else `load`. It
  is the load of one implement. When `profile.loads` holds that item's list, `kg` must be in it (within 0.005), else
  `load` with the two nearest in the hint ("Goblet squat: 8 kg is not a load the kit makes; nearest 7.5 or 10 kg").
  `adjust_dose` takes `kg` too; it is checked against the step itself when the request holds the session.
  Only a load the call sets is checked, on the server and the device alike: a load already in the plan that the kit
  cannot make (planned before the kit changed) refuses no change to another step, nor one leaving `kg` out.
- **In a session** (`SessionRun`, `lib/train/player/session_run.dart`) a set's load steps through the item's list
  (2.5 kg or 5 lb steps when there is none), starting at the step's `kg`, else the last logged load for the variant,
  either moved to the nearest in the list (a step planned before the kit changed may hold a load it cannot make). The
  player Start opens runs it through `SessionEngine`.
- **A logged set can be corrected**: `SessionLog.withResults` and `updateSessionLog`.

## Moves

A timed step may be a sequence. `StepSpec.moves`: 2 to 8 of `{"id": <a mobility or cardio menu id>, "seconds": 10 to
600}`, their seconds summing to the step's `seconds`, else `moves`; each id on the menu, else `off_menu`. On the device
`Block.moves` holds each move's name, figure, length and cue, and the player shows each in turn inside the one step.
It is never a step of its own, so `SetLog.step`, `live.step`, `adjust_dose`'s `step` and the table's keys keep their
meaning. The table's strength warm-ups and "Breathe and stretch" are written as moves. A new length for the step
rescales its moves; if any would leave 10 to 600 s the step becomes one move.

## Bounds

- `StepSpec.bounds`: `{"hr": Range, "kg": Range, "reps": Range}`, at least one. A `Range` is `{"low": n, "high": n}`
  with at least one end and `low` no greater than `high`. `hr` is in whole percent of the person's HRmax, 40 to 110
  (above 100 is allowed because a predicted maximum is an estimate); `kg` 0 to 500 and `reps` 0 to 100, on strength
  steps only. Refusal `bounds`. `adjust_dose` takes `bounds`: each range it names replaces that range of the step's
  whole, and the ranges it leaves out stay (a load range alone keeps the rep and heart-rate ranges). A range cannot be
  removed this way, only replaced.
- `SessionSpec.hrStop`: 60 to 115, whole percent of HRmax: the ceiling at which the session stops whatever the step.
  Refusal `bounds`. The prompt asks for an `hrStop` and bounds on the working steps of every session written.
- A step with no bounds from the coach (the table programme, weeks written before bounds existed) gets the device's
  defaults (`defaultBounds` in `lib/train/bounds.dart`; the numbers and their sources are in `evidence.md`, "Session
  bounds").
- **Checked on the device** (`BoundsWatch`, pure, clock injected). Kinds: `hr_high`, `hr_low`, `hr_stop`, `kg_high`,
  `kg_low`, `reps_high`, `reps_low`. Heart rate is judged over a sustained window, never one sample; a load or a rep
  count when its set is confirmed. One breach per step and kind in a session, except `hr_stop`, which re-arms once
  the heart rate has settled.
- **Units.** A spec holds heart rate as percent of HRmax; everything measured, shown, sent in `live` or kept on a log
  is bpm. The device turns a percent into bpm with the HRmax Train uses for every target (`lib/train/heart.dart`), the
  one it sends as `live.hr.max`; the Watch is given its stop ceiling in bpm. `live.breach`'s `value`, `low` and
  `high`, and a logged breach's `value`, are bpm for a heart-rate kind (for `hr_stop`, `high` is the ceiling and `low`
  is absent), kg for a load kind, a count for a rep kind.
- **Windows** (evidence.md's "Session bounds", the same whether the range is the coach's or the default). A step's
  range is not judged in its first 30 s (60 s for the high end of an interval's work). It is broken when every reading
  stayed outside it for the window of the step's kind, on at least 3 readings with no gap over 20 s: warm-up 90 s,
  easy 90, steady 60, tempo 60, interval work 20, recovery 30, cool-down 120, and 60 for a coach's range on a strength
  step (across its sets and rests). A reading more than 30 bpm from the one before it and within 5 s of it is dropped
  as sensor error. `hr_stop`, on the iPhone and on the Watch alike: at or over the ceiling for 20 s, on at least 3
  readings with no gap over 20 s; it re-arms once a reading is 10 bpm under. Each arming yields one stop: whichever
  device reports it first, the other's is dropped. Nothing is judged while paused.
- **Defaults** (`defaultBounds`), for a step the coach gave no bounds: a step with its own heart-rate target is bounded
  by that target; any other cardio, warm-up or cool-down step by its kind's row in evidence.md (breathing, mobility
  and stretching: only the row's high end in a warm-up or cool-down, nothing in the main part); a strength step has no
  heart-rate range (wrist heart rate is poor under load), `reps` from 2 under its planned range to 2 over it (a breach
  is a count beyond those), and, when it has a planned `kg`, `kg` within 10 percent of it. A session with no `hrStop`
  stops at 105 percent. Two intake answers change the defaults: with `body.pregnancy` saying pregnant, no heart-rate
  ranges and a stop at 90; with `health.hrMeds` yes, no heart-rate ranges and no default stop (the coach sets one
  from a peak reached on the medicine). Pregnant wins over the medicine.
- A bound loosened by a `carry_on` (or an ease or push with no change) moves to the measured value in memory, for the
  running session only: the stored spec is never rewritten by a breach. The stop ceiling never moves.

## Actions (`lib/train/coach/actions.dart`)

The reply is `{message: 1–1500 chars, actions: [≤12]}` (`CoachReply`). Each action is `{type, ...}`. An action that
fails to read becomes a `RefusedAction(type, reason)`, an unknown type is `unknown_type`, and anything past 12 is
`too_many`. None of these stops the rest of the reply from applying. `checkAction(action, menu, now, habits:, shared:,
answered:, loads:, live:)` runs the stateless checks: `shared` the names of the habits the request carried, `answered`
the ids of the answers given. The applier (`apply.dart`) runs the stateful ones, then applies all accepted actions in one
`coachState` transaction, in the order given. **No action touches a day before today.**

| type | fields | stateless checks | stateful checks and effect |
| --- | --- | --- | --- |
| `set_week` | `weekStart` (Monday), `sessions[{day, session: SessionSpec}]` ≤14, `why` ≤400 | one of the request's `weekStarts`; days inside it, none past; ≤2 a day; each session passes `checkSession` | Replaces that week's sessions on today or later. Past days and today's session, if already logged, stay. Each session gets a ref and a snapshot. A refusal leaves the week as it was. |
| `move_session` | `session` ref, `to` day | neither day past; `to` ≤ today+13; not the same day | The session exists in the plan; ≤2 on `to`. Records a `MoveRecord`. |
| `skip_session` | `session`, `owed` bool, `why` ≤200 | not past, ≤ today+13 | Removes it from the plan and appends a `LedgerEntry` with `skip: owed` or `excused`, the snapshot, and the miss cost the intake asks for. |
| `swap_exercise` | `session`, `from`, `to` variant ids | `to` on the menu; same class as `from`; not equal | `from` is in that session; every matching step swaps, keeping its doses and its heart and rep ranges, dropping its cue, load and load range. |
| `adjust_dose` | `session`, `step` index, any of `sets reps restSec seconds zone rounds kg bounds` | at least one field; each in bounds | The step exists; the result still passes `checkStep` and `checkSession`. `rounds` sets the step's group; `bounds` replaces only the ranges it names. |
| `log_meal` | `day`, `time` HH:mm?, `text` ≤300, `proteinG` 0–400?, `kcal` 0–8000? | within the last 7 days, not future | Writes a `meals` document; with `items`, and for `fix_meal`, `save_food`, `save_batch` (`train10`) and `note_photo`, see `coach-food-photos.md`. |
| `remember` | `note` ≤200, `topic` | — | Memory not full (80); full is `memory_full`. Gets id `m<n>`. |
| `forget` | `memory` (`m12`) | — | The note exists. |
| `ask_intake` | `section`, `kind`, `text` ≤200, `choices`/`low`/`high`/`lowWord`/`highWord`/`unit` by kind, `why` | an `IntakeQuestion` that reads | ≤10 open, ≤40 kept; gets id `c<n>`; asked in the chat and listed in the intake. ≤3 per reply. |
| `commend` | `title` ≤60, `text` ≤400 | — | None this ISO week yet. Writes the words as the coach message, and a `CommendationRecord`. |
| `weekly_verdict` | `week` (Monday), `grade` A B C D F, `text` ≤1500 | the week has ended or ends today; not older than the week before last | None yet for that week. Writes the paragraph as its own coach message and a `VerdictRecord {week, grade, messageId}`. |
| `write_off_owed` | `owed` ref, `why` ≤200 | — | The ledger entry is owed and open. Stamps `writtenOffAt`. |
| `suggest_purchase` | `item` ≤80, `why` ≤400, `basis` ≤200, `costLow` ≤ `costHigh` 0–100000, `currency` ISO 4217, `url` (https, ≤500), `price` | `url` one of this turn's search results; the prompt asks for a shop in their own currency (the request gives no country: an answer, an earlier buy or their own words do, else the coach asks) | ≤2 a week; not the same item while it is open. A `PurchaseRecord` (`p<n>`) shows with Bought it and No; Bought it asks which kit it adds. |
| `notify` | `text` ≤120, `at` local `yyyy-MM-ddTHH:mm`?, `topic`? | one line, no digit or link (`noticeRefusal`), no habit's name; `at` ≥15 min ahead, ≤14 days, 07:00–21:59 | With `at`, a check-in notification (≤3 pending; a time already pending is replaced); without, the quiet notice's words (`CoachState.quietNotice`). |
| `schedule_check_in` | `at`, `topic` | as `notify`'s `at` | Superseded by `notify`; still read. |
| `credit_workout` | `workout` (`w<n>`), exactly one of `session` ref or `bonus: true`, `why` ≤200 | a `session` not in the future, ≤13 days back | The workout exists, is not credited (`no_workout`, `already_credited`) and is not itself a logged session (`logged_session`). With `session`: the workout is within 6 days of it (`too_far`), no other workout is credited to it, no log keeps or makes it up (`kept`), it is in the ledger or today's plan (`no_session`), and it is not excused or written off (`not_owed`); it then counts as that session done. With `bonus`: +20 standing on top. |
| `commit` | `what` ≤200, `by` day, `measure` sessions workouts minutes km, `target` (sessions and workouts 1–14, minutes 10–1500, km 1–500) | `by` not past, ≤ today+28 | ≤5 open (`too_many_open`). A `Commitment` (`k<n>`) the ledger checks at each open. |
| `set_block` | `start`, `weeks`, `goal`, `phases[{weeks, name, focus}]`, `retests[{day, title, measure}]`, `why` | Blocks, below | Replaces the block whole. |
| `record_retest` | `retest` (`t<n>`), `day`, `value` > 0 | day not ahead, ≤13 back | One per re-test (`no_retest`, `already_given`). |
| `end_session` | `why` ≤200 | only in a turn carrying `live` (else `no_live`) | Ends the session under way; in a breach reply it reads as `decide` `end`. |
| `log_weight` (`train6`) | `kg` 20–400, `waistCm` 40–250?, `neckCm` 20–80?, `hipsCm` 50–250?, `at` local `yyyy-MM-ddTHH:mm`? (absent: now) | each figure in bounds (else `shape`); `at` not ahead of now (`future`), ≤6 days back (`too_old`) | Writes a `weighIns` document (`food-and-kitchen.md`, Weigh-ins) after the state, `via` coach. No undo: the editor changes or deletes it. |
| `decide` | `verdict`, `why` 1–240, `restSec` 15–600 | only in a turn whose `live` has a `breach` (else `no_breach`); A breach, below | Goes to the running session, never to `coachState`. |
| `kitchen_set`, `kitchen_add`, `kitchen_use`, `set_meal_plan` (`train7`; a child's servings `train9`) | `coach-kitchen.md`, "Actions" and "Children" | `coach-kitchen.md`, "Actions", "Plan checks" and "Children" | Kitchen items and the week's plan are documents of their own (`kitchenItems`, `mealPlans`), written after the state, never in it. No undo: the kitchen page edits the kitchen, and a plan is replaced by another. |
| `mark_stale` (`train6`) | `answers` 1–12 intake ids, distinct; `why` ≤200? | each an answer the request sent, not skipped (`no_answer`) | Not all already marked (`same`). Marks each in `intake.stale` with the time; its question comes back on the re-ask card (Intake). The answer stands, and is sent, until a newer one is given. |
| `log_habit` (`train6`) | `habit` ≤60 (a name from the request's `habits`), `amount` 0.01–1000, `day`, `time` HH:mm?, `another: true`? | within the last 7 days, not future; habits shared (`no_habits`); the name one of theirs, any case (`unknown_habit`), and only one (`same_name`) | Habits shared on the device too, the habit unarchived and unlocked. Not when a meal earlier in the reply made an entry of that habit that day (`counted`). An entry through the one-event service, matched as a coach's item is (`one-event.md`, "A habit entry from the coach"). |

**Outcomes.** The applier writes each action's `ActionOutcome {type, applied, reason, summary, undo, link, what, was,
now, day, meal, est}` on the coach message. `summary` is a line for the chat ("Moved Strength A to Thursday"), or a refusal's hint;
`what`, `was` and `now` name the thing a plan change touched and its value before and after, in the person's units,
shown on the device and never sent; nor are a meal's `day`, `meal` and `est` (`coach-food-photos.md`). The next request carries `refused: [{type, reason}]` and `applied: [{type,
summary}]` from the last turn, so the coach knows what took and can correct what did not.

**Undo.** Every applied action except a verdict, a commendation or a `decide` leaves an `UndoRecord` in `coachState`
(field diffs, at most 24; a meal's documents in `meal`, a `log_habit`'s in `logged` with the taps it took in `took`), and the outcome's `undo` names
it. A `log_habit`'s `summary` names the habit, so it is not sent once habits stop being shared. The chat offers Undo while the record lives (a change to
the plan until midnight, anything else for 7 days) and nothing it made has changed since; undoing writes the event
"Undid: ..." that the coach reads on its next turn.

## Proactive turns

These run only while `coachState.runsPlan` is on. Each is a turn with no text from the person, at most once per
occasion; one turn joins the due triggers (at most 4), at most 6 a day, counting failures. Triggers (`CoachTrigger`):

- `afterSession`: on opening Train, if a log was written since the coach's last message; the debrief asks for it
  itself (After a session). One turn covers every new log.
- `weekStart`: the first open from Monday 00:00 if this week has no authored week. Also on Sunday from 17:00 for next
  week, together with the verdict.
- `verdictDue`: the first open from Sunday 17:00 to the end of the following Monday, if the week has no verdict.
- `quiet`: every contact reschedules one local notification 48 hours out, at the profile's training time, with the
  coach's words from `notify` or fixed ones. Tapping it, or opening the app after it fires, starts a `quiet` turn.
- `checkIn`: tapping a check-in notification set by `notify`. Its topic goes as `checkInTopic`.
- `intakeDone`: finishing the intake, or a re-ask; retried at open when no coach message follows the finish.

`breach` is a turn of its own, from the player (A breach).

**Closing days.** Each Train open closes the days since the last into the ledger in one transaction with new medals
(an `event` message each), `longestStreak`, `bestLevel` and, while the coach runs the plan, `lastContactAt`. The first
close starts at `takenOverAt`, or with none at the open's day. A past table day is `upcoming` as of that morning with
only earlier logs and no readiness. An occasion is done once any proactive coach message is written on or after its
start.

**Notifications.** Ids 6050 (quiet) and 6051 to 6053 (check-ins), inside Train's 6000 to 6099 block. Payload
`coach:quiet` or `coach:checkIn`; a tap opens the Coach place and starts the turn. Id 6060 says answers are due again
(Intake), payload `train-reask`, whatever `runsPlan` is; a tap opens the re-ask. They never carry a habit, a Health
figure, an amount or a digit. Sign-out and deletion cancel them with Train's.

## What is sent (allowlist)

`coachTurnRequest` (`lib/train/coach/turn.dart`) builds the only thing that leaves the device. The server's
`validInput` refuses any key it does not list. A Dart test pins the key set at each level, and a Node test feeds a
request with an extra key and expects a refusal. Never sent: the uid, the email, Firestore ids, the readiness reasons,
urges, check-ins, day notes, the session timeline and the outcomes' was and now. The only ids sent are variant ids and
the request's own handles (session refs, `m<n>`, `c<n>`, `p<n>`, `w<n>`, `t<n>`, `f<n>`, `e<n>`, step indexes).

**Always:**

| key | contents |
| --- | --- |
| `v`, `caps`, `triggers`, `retryOf?`, `text?` (≤1000), `checkInTopic?` | the turn |
| `now` | `{date: "yyyy-MM-dd", weekday, time: "HH:mm"}` |
| `profile` | age (from birth year), body kg, typed resting HR, weekdays, training time, kit, cardio activity, `loads`. Absent, with `plan` and `block`, for a person who never set Train up: `menu` is then empty, `kitchen` and `household` absent (no meal guide), and the server refuses `NO_PLAN_TYPES` as `no_plan` and the kitchen's actions as `no_kitchen` in the turn, as the app does (fixture `noPlan`). Old apps always send it, so an app sending none before the function deploys is safe, but the old function tells the coach nothing of it: deploy the function first |
| `intake` | every answered question that still applies as `{id, section, q, a}` (skipped ones as `skipped: true`), the coach's questions with their state, and `reaskDue`. With `train6` (Jack, 2026-12-11) each answer has `at`, the day it was given, and `stale: true` while marked out of date; the brief writes them beside the answer, a date and not an age, so the cached part changes only when an answer does |
| `memory` | `[{id, topic, note, at: date}]` |
| `plan` | the table's week and lighter week; readiness as `go`/`easy`/`rest`; from today to today+13, each day's sessions as `{ref, key, title, kind, minutes, spec}`; whether this week and next are authored, with their Mondays as `weekStarts` (the only weeks `set_week` takes); `runsPlan` |
| `logs` | the last 28 days (`logDays`): `{ref?, day, title, kind, outcome, effort, after, nextDay, note, minutes, spec, results?, heart?, feedback?, breaches?}`, with the snapshot as served, movement snacks' left out; `heart` only while Health is shared at words 3; `breaches` without a heart-rate kind's `value` unless Health is shared at words 4 |
| `ledger` | the last 28 days' entries: `{ref, title, status}` (kept, partial, missed, owed, excused, writtenOff, madeUp), and every open owed entry |
| `stats` | `CoachStats`: standing points and level, its change this week, current and longest streak, sessions and minutes this week and last, done share over 4 weeks, owed count, moves in 14 days, medals in 14 days, `nextMedals` |
| `records` | the last 8 verdicts `{week, grade}`, the last 4 commendation titles, open purchase suggestions, pending check-ins |
| `meals` | the last 7 days of `MealRecord`, and the meal guide (`nutritionFor` with the intake): from this build `items`, at most 10 `{text, why?, does?, wont?, evidence?}` (`text`, not `what`: an outcome's `what` never leaves the device) of at most 300 characters each, the brief writing each item with its reasons; older builds sent `guide`, the sentences alone, which the brief still reads. Optional and the same for every app, so it needs no capability: an older app never sends it and the function deploys first. The fixture's `mealItems.request` is this build's |
| `chat` | the last 20 messages `{role, at: "yyyy-MM-dd HH:mm", text}`, each cut to 1000 chars |
| `refused`, `applied` | the last turn's refused actions, and its applied ones with their summaries |
| `commitments` | the newest 20: `{id, what, made, by, measure, target, have, status}` |
| `menu` | as above |
| `body` (`train6`) | the weigh-ins as Train holds them: `weighIns`, the latest 8 `{at: "yyyy-MM-ddTHH:mm", kg, waistCm?, neckCm?, hipsCm?}` newest first; `weeks`, up to 12 `{weekStart, meanKg, count}` means of them; `fat`, at most 2 `{pct, date, method}`: the latest Navy estimate from a weigh-in's tape (`tape`) and, only under the Health switch at words 5, the latest body fat a scale wrote to Health (`scale`). Absent when the weigh-ins did not load. `profile.bodyKg` is the latest weigh-in, else the profile's number |
| `kitchen` (`train7`) | the plan's `targets` (the meal guide's protein and fat figures and `diet.meals`), the kitchen's `items` by handle `i<n>`, and this week's and next week's stored `plans` without their steps: `coach-kitchen.md`, "The request". Items and plans absent when they did not load in 3 s |
| `spend` (`train7`) | food shopping by week, numbers only: `currency` (three capitals), `weeks`, the four Monday weeks before this one `{weekStart, total}` oldest first, `thisWeek` so far, and `budget` once a weekly budget can be set. Totals sum the shops in the latest shop's currency. Never a shop's name, note or day. Absent with no shop in those five weeks or when the shops did not load in 3 s. The deployed function refuses a request with a key it does not know, so it deploys before an app that sends this |
| `food`, `album?`, `photos?`, `again?` | the food log's totals, meals and saved foods; the album's entries; at most 6 photos, those just sent or that the coach asked to see again: `coach-food-photos.md`; with `train4`, `food.new`, a day's `partial`, and an item's `tap`, `caffeineMg` and `alcoholG`: `one-event.md`; an item's `creatineG`: `coach-food-photos.md` |

**While "Share Health with your coach" is on** (`TrainingProfile.coachSeesHealth`), what goes depends on the version
of the switch's words the person last agreed to (`coachHealthSeen`, sealed; the switch and Today's inbox ask once
when it is below the current `coachHealthWords`):

- always: `health`, today's `CoachHealth` (HRV, resting HR and sleep as 7-day means for this week and last; VO2max as
  4-week medians);
- from words 2 (`coachHealthSeriesWords`): `steps` and `workoutMinutes`, the daily totals for 14 days;
- from words 3 (`coachHealthDetailWords`): `workouts`, the last 14 days of Health's workouts (at most 40),
  `{id, date, time, activity, minutes, km?, avgHr?, planned, credit?, creditRef?}`; each log's `heart`
  `{minutes, avgBpm, maxBpm, belowMin?, inMin?, aboveMin?}`; and `health.bodyKg`, up to 12 `{weekStart, meanKg}`
  weekly means of `HealthMetric.bodyMass`;
- from words 4 (`coachHealthLiveWords`, naming "your heart rate during a session when it leaves the range your coach
  set, or when you ask your coach mid-session"): `live.hr`, and the `value` of a heart-rate breach, live or on a log.
  Until then heart-rate breaches are answered by the device alone;
- from words 5 (`coachHealthBodyFatWords`, the current words, naming "the latest body fat a scale wrote to Health"):
  `body.fat`'s `scale` entry, the latest day of `HealthMetric.bodyFatPercentage` with its date.

**While "Share habits with your coach" is on** (`coachState.seesHabits`, the same answer as the intake's
`habits.share`), `habits` is `[{name, unit, days: [{date, total}]}]`: daily totals of each unarchived, readable habit
for 28 days. No entry notes, tags, triggers, times, urges or check-ins; habit names never go into a notification.
Under the words that name findings (`coachState.habitsWords` ≥ `coachHabitsWords`, 2), `findings` is up to 12 of
`[{habit, outcome, kind, lagDays, effect, low, high, unit, days, pValue, statement}]`: Insights' findings on sleep,
HRV, resting and sleeping heart rate, workout minutes and `trainMissed`, read from the kept report, never by running
the engine. Health-derived outcomes go only while Health is shared too.

**While "Share calendar busy times with your coach" is on** (`coachState.seesCalendar`, iPhone only), `calendar.busy`
is up to 150 `{start, end: "yyyy-MM-ddTHH:mm"}` spans from now to 14 days ahead (`busySpans`). Never a title, place,
note, attendee count or calendar.

**While "Share my mood and what drives it" is on** (`coachState.seesMood`, off by default; Jack, 2026-12-15) and the
person has agreed to its words (`coachState.moodWords` ≥ `coachMoodWords`, 1), `mood` (`train11`) is
`{days: [{date, logs, pleasantness?, energy?, words, prompted}]}`: one entry for each of the last 14 days to today
(`moodDays`) that holds a mood log, oldest first, each log on the day it counts on (a "today overall" log on the day
it describes). `logs` counts the day's logs, "can't say" included; `pleasantness` and `energy`, each -1 to 1 to two
places, are the mean of the logs' points, a log's point the mean of its feelings' and a feeling's its word's
coordinates in the vocabulary, else its family's (`lib/mood/mood_point.dart`), absent when no log named a feeling;
`words` are up to 3 vocabulary ids (word, else family), most picked first; `prompted` is the share of the logs the
app asked for, 0 to 1. Never a log's time, its about tags (they name habits), touch point, linked entry, a
prompt's odds, or a prompt nobody answered (`coachMoodDays`, `lib/train/coach/coach_mood.dart`). The server takes
at most 14 days with distinct dates, ids matching `^[a-z]{1,40}$`, and refuses any other key. Words 2 will add what
drives the mood (`docs/design/mood/engine.md`, section 8) and is asked again before it goes. An older build that
rewrites `coachState` drops `seesMood`, which turns sharing off; `coachStateVersion` stays 6 so older builds keep
writing the plan.

**Once a block exists:** `block` is `{start, weeks, week, goal, phases[{weeks, name, focus}], retests[{id, day,
title, measure, placed, result?}], results[{title, measure, day, value}]}`.

**From inside a session**, `live` is `{ref, spec, step, variant, round?, rounds?, set?, sets?, side?, state,
elapsedSec, done: [{step, sets}], hr?, breach?}`: the session as served now (changes included), the step under way by
its index in the spec, the set and round, whether the person is ready, working, resting, paused or finished, the time
since Start, and the sets done of each step.

- `sets` is this session's confirmed sets, at most 24 of `{step, reps, kg, seconds}`; with none confirmed yet it is
  the current step's set count (a whole number 1 to 6), which older apps send. The server takes either.
- `hr`, only at Health words 4: `{now, mean30, peak}` in bpm (30 to 240), `max` (the HRmax the percentages use, 100 to
  240) and `series` (at most 60 whole bpm, one mean per 10 s, oldest first).
- `breach`: `{kind, step: 0 to 19, value, low, high, count: 1 to 20}`: the measured value, the range it broke, and how
  many breaches this session has had.

`swap_exercise` and `adjust_dose` naming `live.ref`, `end_session` and `decide` change the run in place and only the
steps still ahead; they are never written to `coachState`. The log keeps the session as it ended (`servedInPlayer` in
`lib/train/train_actions.dart`). A mid-session message is at most 200 characters and read aloud (prompt only).

## A breach

This is `BreachFlow` (`lib/train/player/breach_flow.dart`), run by the `SessionEngine` the player Start opens owns.

1. The player holds the run and shows a full-screen panel: what was measured, against which range.
2. For a load or rep count, 8 s of "Wrong number? Fix it" first, which returns to the set.
3. If the coach can be called (for a heart-rate kind, only with Health shared at words 4) and has been asked fewer than
   6 times this session, one turn with trigger `breach` and `live.breach` set. A breach is not sent while an earlier
   breach turn is in flight.
4. Otherwise, or when no `decide` the device accepts has come back within 30 s, the device answers with its own
   default and says why the coach was not asked ("Your coach couldn't be reached", "Your coach isn't sent your heart
   rate" or "Your coach has answered six times this session") above its one-line reason: `hr_high` rests 60 s, and
   a second one the device answers in a session goes to the cool-down; `hr_stop` goes to the cool-down, and a second
   ends the session; the others carry on.
5. The reply holds exactly one `decide`, and may hold `adjust_dose` or `swap_exercise` on `live.ref`, and `remember`.
6. The panel shows the verdict, the coach's `why` and the message, and one button that does it. Anything in a reply
   that lands after the device answered is refused as `late`.

`decide`: `{"type": "decide", "verdict": V, "why": <1 to 240 characters>, "restSec": <15 to 600>}`. Verdicts:

| verdict | what the device does |
| --- | --- |
| `carry_on` | resumes; the broken bound moves to the measured value for that step, so it does not fire again |
| `rest` | counts `restSec` down on the panel, then resumes (`restSec` required, else `rest_sec`) |
| `ease`, `push` | applies the reply's dose edits to what is ahead, then resumes; with no edit, as `carry_on` |
| `skip` | skips what is left of this exercise, in every remaining round |
| `cooldown` | goes straight to the cool-down (the outcome becomes partial; ends the session when there is none; carries on when already in it) |
| `end` | ends the session as "Ended early"; it cannot be resumed |

Refusals: `no_breach` (the request's `live` has no `breach`), `rest_sec`, `stop_verdict` (`carry_on` or `push` on
`hr_stop`; an `ease` with no edit there resumes), `one_decide` (a second `decide` in one reply), `breach_turn` (in a
breach reply, anything but `decide`, `remember`, and `adjust_dose` or `swap_exercise` on `live.ref`), `needs_update`.
An `end_session` in a breach reply is read as `decide` `end`. A breach turn that ends with no accepted `decide` returns
the turn reason `no_decide`, and the device answers itself; a `decide` taken before a later call fails, or with no
words after it, ships with its `why` as the message. `decide` leaves no undo. A request with trigger `breach` (or
`retryOf: 'breach'`) and no `live.breach` is refused.

## After a session

- **Feedback** (`SessionFeedback`, `lib/train/feedback.dart`; sealed log key `fb`, short keys, about 100 bytes):
  `enjoy` 1 to 5; `load` `easy`, `right` or `hard`; `steps`, at most 12 of `{step, feel}` with `feel` `easy`,
  `right`, `hard` or `pain`; `pain`, at most 6 of `neck`, `shoulder`, `elbow`, `wrist`, `upperBack`, `lowerBack`,
  `hip`, `knee`, `ankle`, `foot`; `blockers`, at most 6 of `time`, `energy`, `sleep`, `stress`, `kit`, `space`,
  `motivation`, `soreness`, `illness`, `weather`; `next` `more`, `same` or `less`. Every part optional. Request:
  `logs[].feedback` with those long keys.
- **Breaches kept on the log** (sealed key `br`): at most 8 of `{kind, step, value, verdict, by}` with `by` `coach` or
  `device`. Request: `logs[].breaches`.
- **The session's timeline** (sealed keys `t0`, the start in epoch ms, and `tl`, at most 160 whole numbers: pairs of
  spec step index and seconds from the start, a rest as the step index plus 100): what the session's graph shades the
  heart rate by. Never sent.
- **The debrief** is the `afterSession` turn. The debrief screen starts it itself while "Let the coach run my plan" is
  on, and otherwise on a tap of "Ask for your debrief". The reply shows there and stays in the chat.

## Blocks (`lib/train/coach/block.dart`; Jack, 2026-12-08: multi-week blocks with re-tests)

`set_block` replaces the current block whole: 8 to 12 weeks from this Monday or next, 1 to 6 phases whose weeks add up
to the block's, up to 8 re-tests (`{day, title ≤40, measure: minutes|reps|kg|km}`) inside the block and not past; the
device numbers them `t<n>`. Authored weeks reach only this week and next, so a re-test is a date until the coach places
it in that week's `set_week`, titled as the re-test. `record_retest {retest, day, value}` appends a result. Results live
in `coachState.retestResults`, outside the block, and are never removed; the record's Block section shows the block and
every result.

## Reply checks (server and device, `functions/coach_talk_fixture.json`)

`checkTurnReply` in `functions/coach_talk.js` and `CoachReply.fromJson` plus `checkAction` in Dart run the same
fixture (`test/train_coach_apply_test.dart`). Each case gives a reply and a menu with today's date, and may carry a
`context` (`caps`, `loads`, `live`, `habits` in place of the top-level shared names, `intake` with the answers the
request sent); cases whose `caps` lack `train2`, or that expect `needs_update`, are the server's alone. The expected
outcome is `ok` or a reason for the whole reply, and one reason (or `null`) per action.

- **Whole reply**: `message` 1 to 1500 chars, no control or format characters other than newlines, no link; `actions`
  an array. Anything else gets `shape`, and the device shows the error with Try again.
- **Per action**: the stateless checks above. A failed action is marked and the reply is kept.
- **Not checked in the prose**: numbers (the coach sets doses, costs, grades and targets, and states figures it
  worked out; the prompt says to quote the request's figures and not invent measurements), diagnosis or medication
  (it would refuse plain talk about conditions the person listed), and off-menu exercise names (the coach must be able
  to talk about a swim or a barbell to buy; exercises are menu-only in actions). Nor does anything refuse a reply whose
  words claim a change it sent no action for, or check the one health line below: both rest on the prompt and on
  `functions/tools/coach-talk-trial.js`, which applies each reply to a simulated state (`coach-talk-sim.js`) and flags
  likely unbacked claims for a reader.

## The system prompt

The prompt is `functions/coach/core.md` with one line a guide added; read it there, as nothing here copies it. It holds
what every turn needs: how a turn works (one tool call per action, the message written last), who the person is (coach
the person in the brief, never assume sex, age, goal or diet; plain and direct when no style was chosen), how it coaches
(push as hard as the intake says, area by area; hold them to their word as firmly as they asked; what a miss costs),
changing a session and its loads, the one health line, and writing the reply. `notify`'s and `commit`'s limits are in
their tools' descriptions.

**Guides** (`functions/coach/guides/<name>.md`, registered in `functions/coach/guides.js`) hold the rest, one area each:
`plan`, `blocks`, `live`, `breach`, `debrief`, `week-review`, `food`, `buying`, `body`, `pain`, `workouts`, and `photos`
with `train3`, which also has its own part of `food`, as `train4` has. A guide
reaches the model as its rules, the evidence sections it names and the data it needs, in one of three ways:

- **With the turn, unasked**: by trigger (`weekStart` and `intakeDone` bring `plan` and `blocks`, `afterSession`
  `debrief`, `verdictDue` `week-review`, `breach` `breach`), or by what the request holds (`live` mid-session; `body`
  for a pregnancy, a birth in the last year or a heart-rate medicine on every turn, since those bind every change;
  `pain` after a log with pain; `workouts` for one not yet credited). However `plan` arrives, `body` comes with it for
  the menopause or a condition, and `pain` for an injury.
- **With the turn, by their words**: `plan`, `blocks` and `buying` have an `asked` pattern ("set my week", "should I
  buy"), which saves the call that would open them. It is only a head start: what it misses, the model opens. With
  `train3`, `food` and `photos` come with a photo or talk of either (`about`), without their evidence and data. With `train4`, the
  meals logged since the coach last spoke come in the last block of every turn but a breach or a live one, as background
  whose title says when to use it (`one-event.md`, "What the coach gets").
- **Opened by the model** with `open_guide`, from the index in the prompt. `read_evidence` gives any other section of
  the bundle by id, `look_up` a part of the request the brief leaves out. Nothing is given twice in a turn.

**To add a guide**: write `functions/coach/guides/<name>.md` and add its entry to `GUIDES` (when to open it, its
evidence sections, the data it brings, the turns it comes with); a test checks that each resolves. New data the
model should be able to ask for is an entry in `PARTS` (`brief.js`). If the tool list passes about 10,000 tokens, a
guide can bring its own tools (`defer_loading`; the registry says how).

**The one health line.** If this turn's text, or a log from today, reports chest pain or tightness, fainting or
near-fainting, palpitations, or breathlessness far out of proportion to the effort, the coach says in one line that
it should be checked promptly, remembers it (topic health), and goes straight on; it never repeats it unless a new
report comes. Nothing on the device or the server checks the prose for it.

**The evidence bundle** is `functions/coach_evidence.md` (in `functions/`, since `docs/` is not deployed), built by
`functions/tools/coach-evidence.js` from `docs/fitness/evidence.md`: the Summary, then everything from §1.2 up to
§14, less §3.3 (the default track's machine-readable plan, which the §3.2 table already states). The intro, §1.1,
§14 and the References stay out. `functions/coach_talk.test.js` checks that the committed bundle equals the tool's output,
so after a change to `evidence.md` run `node functions/tools/coach-evidence.js` and commit both; `functions.yml` runs
on a change to `evidence.md`. `guides.js` splits it by heading when it loads: a section's id is its number (`4.4`), or
its title in lower case joined by hyphens where it has none (`default-bounds`), and a "Coach rules" paragraph inside a
section is `<id>.rules`. Renaming a section a guide names fails the test. It also checks the prompt, the guides and the
evidence hold none of the removed screen's words (`DSQ`,
`Safety gate`, `PAR-Q`, `PACING`, `post-exertional`, `see a doctor`, `GP visit`).

## Storage

**Why not `trainingProfiles`.** Its sealed field is limited to 4125 bytes, and a build that predates the coach rewrites
the whole profile envelope on every save, which would wipe state it does not know. So the state goes in its own
document, under its own larger cap.

### `coachState/{uid}`: one sealed document per person (`CoachState`, `lib/train/coach/coach_state.dart`)

- **Plaintext fields**: `ownerID`, `createdAt` and `rev` (an int). **Sealed**: everything in `CoachState.toJson`,
  sealed with `Sealer.sealFile`'s padding (a length prefix padded to a power of two from 4096), the document path as
  the associated data.
- **Rules**: read is `request.auth.uid == uid || resource.data.ownerID == request.auth.uid`, so a transaction's get of
  a missing document and the `ownerID` query of backup and deletion are allowed; delete needs `ownsExisting()`.
  Create needs `createsOwn()`, `uid == request.auth.uid`, exactly `sealed, ownerID, createdAt, rev`, `createdAt is
  timestamp`, `rev == 1`, and `validSealedLarge(sealed)`. Update may change only `sealed` and `rev`, and needs
  `rev + 1` and `validSealedLarge` (`sealed.size() > 29 && sealed.size() <= 262144 + 29`).
- **Two devices, one blob.** Every write is a Firestore transaction (`CoachStore`): read, open, change, seal, write
  with `rev + 1`, so a write based on a stale copy is refused, never silently merged. Offline, a person's edit (an
  intake answer, a switch, Bought it) is held in memory, shown as saved when back online, and retried every 30 s
  (`intakeStoreProvider`). A device-derived change (closing days, medals) is recomputed at the next open.
- **Version.** The content carries `v`, written as `coachStateVersion`, now 6: from 2, authored steps may carry `kg`, `moves`
  and `bounds`, and a ledger entry its `miss`; from 3, `foods`, `album` and `nextPhoto` (`coach-food-photos.md`); from 4, the usuals and unshared habits; from 5, `intake.stale`; from 6, a saved food's `batch`. An
  older build would drop them on its next write. A build that reads
  a `v` above its own shows the state, the coach's plan included, and never writes it (`CoachState.writable`), so an
  older app can read the coach's plan but not change it until updated.
- **Read** by an `ownerID` query with `limit(1)`. `CoachState.fromJson` never throws, and a list that won't read
  becomes empty.
- **Caps and pruning.** Authored weeks 3, memory 80, ledger 2000, medals 500, verdicts and commendations 520 each,
  meals 60, purchases 30, check-ins 3, moves 60, workouts 120, commitments 20 (5 open), undos 24, foods 200, album 300. A ledger entry drops
  its snapshot once a done or partial log holds its own; authored weeks older than last week are dropped after their
  days close; meals older than 14 days and moves older than 28 days are dropped. Verdict paragraphs and commendation
  words live in `coachMessages`, never here. If the encoded state will not fit, the write is refused with `state_full`
  and nothing is lost.

### `coachMessages`: append-only sealed messages (`CoachMessage`, `lib/train/coach/messages.dart`)

- **Plaintext fields**: `ownerID` and `createdAt` (the device clock). **Sealed**: `CoachMessage.toJson` in the
  ordinary field envelope, at most 4000 bytes (`maxMessageBytes`); the device cuts the outcomes' words first, then
  which meal each was, then the chat text. A verdict paragraph is never cut.
- **Rules**: read and delete need `ownsExisting()`. Create needs `createsOwn()`, exactly `sealed, ownerID, createdAt`,
  `createdAt is timestamp`, and `validSealed`. No update.
- **Index**: `ownerID` ascending, `createdAt` descending. The chat reads the newest 50 and pages back.
- **Cost**: a `coach` message holds `cost`, what the turn's model calls and searches cost in US dollars (`turnCost` in
  `functions/coach_talk.js`, whose prices change with its models). The chat shows it beside the time; it is never sent
  back to the coach. Absent on older messages; a call that timed out is not counted.
- **Roles**: `person` (text); `coach` (text, trigger, outcomes, and `verdictWeek`/`verdictGrade` or `commendation`);
  `event` (a medal, or "Undid: ..."). A reply holding a verdict is written as two messages: the chat text, then the
  verdict paragraph.

### `trainingSessions`: optional fields (`lib/data/training.dart`)

- `served`: the `SessionSnapshot` as the session ended, without its steps' bounds.
- `ref`: the `SessionRef` it was scheduled as; `makesUp`: the ref of the owed entry it makes up.
- `results`: `[{step, reps?, kg?, seconds?}]` for each set recorded, at most 24; `step` indexes the snapshot's steps,
  `kg` is always kilograms (the profile's `liftsInPounds` changes only what is shown), `seconds` is a timed hold.
- `hr`, `fb`, `br`, `t0`, `tl`: the heart-rate summary, feedback, breaches and timeline above.

All are optional, so existing documents read unchanged. **Budget:** the log's content must encode to at most 4000
bytes, or the rules refuse it. When over, the device drops, in order: the timeline with its start, the breaches, the
snapshot's `cue`s, its step `name`s (the ids remain), `why`, its steps' `moves`, then cuts the note, and with no note
left the steps' planned loads, zones and rests. A test encodes a log at every bound and asserts it fits.

### Everything a collection needs

`Account.ownedCollections` and `OWNED_COLLECTIONS` in `functions/cleanup.js` both hold `coachState`,
`coachMessages`, `meals`, `coachPhotos`, `weighIns`, `kitchenItems`, `mealPlans` and `dependents` (matched by a test). Export,
backup, restore, "Start a new journal" (`CoachStore.forget`) and account deletion cover them,
less the photos in a backup (`Account.leftOutOfBackup`). Restore re-seals the
state at the new path with `rev` 1 (opening it with `openFile` under the source path, sealing it with `sealFile` under
the destination's) and rewrites each verdict's and commendation's `messageId`, and each undo's meal, to
the restored document's id.

## Consent

Each Claude feature is off by default or sent only on a tap. The coach keeps to it:

- **Nothing is sent until the person sends a message or turns on "Let the coach run my plan"** (`runsPlan`, off by
  default; Jack, 2026-12-08: that one switch is the consent for proactive turns). First run and the intake's last page
  offer it with its plain meaning. While it is on, the coach makes the proactive turns above, authors weeks and
  debriefs on its own. While it is off, the chat works on a tap, and the plan is the table.
- The Health, habits, calendar and mood switches are separate and off by default. The mood switch shows while
  Settings › Preview › Mood is on, and wherever it is on. Each says exactly what goes before it
  turns on, and a wider version of its words is agreed to again before more goes.

## Intake (types in `lib/train/coach/intake.dart`)

- **One section to a page**, every question skippable, with Back; a progress bar over the pages. "Save and finish
  later" keeps the answers so far in `coachState`. A summary page lists every answer, tapping one edits it, and holds
  the "Let the coach run my plan" switch. Routes `/train/intake`, `/train/intake/now` (the re-ask) and
  `/train/answers` ("Your answers", also from the Coach settings page).
- **The bank** (`lib/train/coach/intake_bank.dart`, 120 questions in 15 sections; `intakeQuestion(id, state)` looks
  one up, bank or coach-added):

  | section | examples (id: kind) |
  | --- | --- |
  | goals | `goals.main`: text; `goals.look`: multi; `goals.more`: multi; `goals.sport`; `goals.date`: text |
  | history | `history.peak`: text; `history.sports`: multi; `history.yearsOff`: number |
  | health | `health.conditions`, `health.injuries`, `health.meds`: text; `health.hrMeds`: yes/no; `health.restingHr`; `health.energy`: scale (re-ask) |
  | body | `body.weight`: number kg (re-ask); `body.height`: number cm; `body.waist` (re-ask); `body.sex`; `body.cycle`; `body.pregnancy`; `body.menopause` |
  | activity | `activity.steps`: choice; `activity.job`: choice; `activity.now`: text (re-ask) |
  | strength | `strength.pushUps`, `strength.squats`: number (re-ask); `strength.weak`: multi |
  | diet | `diet.meals`: number; `diet.way`; `diet.pattern`; `diet.protein`: choice; `diet.cook`: scale; `diet.alcohol`: number (re-ask) |
  | sleep | `sleep.hours`: number (re-ask); `sleep.quality`: scale (re-ask) |
  | habits | `habits.share`: yes/no (sets `seesHabits`); `habits.worst`: text |
  | schedule | `schedule.days`: multi; `schedule.time`: choice; `schedule.minutes`: number |
  | kit | `kit.have`: multi; `kit.more`; `kit.gym`: yes/no; `kit.budget`: choice |
  | push | `push.cardio` … `push.overall`: scale 1–10 (re-ask); `push.noExcuses`: yes/no |
  | style | `style.tone`, `style.length`, `style.praise`, `style.skip`, `style.excuses`: choice; `style.swearing`: yes/no |
  | motivation | `motivation.why`, `motivation.quit`, `motivation.stakes`: text |
  | now | `now.feel`: scale (re-ask); `now.week`, `now.barrier`: text (re-ask) |

- **Ids**: `<section>.<word>` (`intakeIdPattern`), stable because answers and history are keyed by them. A reworded
  question keeps its id; a changed meaning gets a new id. Answers store the choice text, so the bank only ever adds
  choices; a question keeps at most 8 (older builds cut answers there), and wider lists go in sibling questions.
- **Who is asked what.** `IntakeQuestion.askIf` says whether a question applies, from the answers so far and the age
  from the profile's birth year; `askedIn` lists only those. `body.sex` is female, male or "Neither of these fits me".
  `body.pregnancy` (not pregnant; a trimester; gave birth in the last year), `body.menopause` (no, in it, past it) and
  `body.cycle` (regular, irregular, none, on hormonal contraception) are never asked of someone who answered male;
  pregnancy only at 55 or under, the menopause from 35 and not while pregnant, the cycle not while pregnant or past the
  menopause. An unanswered sex hides nothing, and an unknown age asks both. An answer whose question no longer applies
  stays on the device and is neither sent nor read (`intakePregnant`, `intakeOnHrMeds`, `intakeMenopause`,
  `intakeChoice`).
- **Answers** (`IntakeAnswer`): one of `text` (≤1000), `choices`, `number`, or `yes`; or `skipped`; each with `at`.
  History moves only in a re-ask round: an answer from before the round goes to `history[id]` (the last 6) when a new
  one is given; any other edit replaces the answer.
- **Re-ask every 8 weeks** (`intakeReaskWeeks`): Today's inbox opens the intake on the `reask` questions only.
  Finishing sets `reaskedAt` and starts an `intakeDone` turn. The coach sees `reaskDue`.
- **Answers the coach marks out of date** (`mark_stale`; Jack, 2026-12-11) are kept in `intake.stale` (id to when).
  One stays marked until an answer newer than the mark is given. While any is, the card ("A few answers to bring up
  to date") shows. The round asks those questions, a coach-added one included, and, only if they are due as well, the
  8-week ones. Finishing a round clears the marks made before it opened, answered or skipped. It sets `reaskedAt`
  only when the 8-week questions were due, so a mark never moves the 8-week clock.
- **Told when due** (Jack, 2026-12-11): one local notification, "A few of your answers are due for an update.", at
  the profile's training time on the day the 8-week questions fall due, or at the first training time an hour or more
  after the newest mark. Whichever is next is scheduled; once its time has passed it is not scheduled again, so each
  falls due once (`reaskNotice`, `lib/train/train_notices.dart`). It names no question, answer or habit.
- **Coach-added questions** come from `ask_intake`, ids `c1`, `c2` and so on, asked in the chat and on their own page,
  "From your coach". They are never re-asked.
- **Writes.** Every change is a pure `CoachState -> CoachState` edit applied by `IntakeStore.update` to a fresh read in
  the transaction; choices and yes/no save at once, typed answers after 800 ms or on leaving the page. `habits.share`
  sets `seesHabits`; turning on `runsPlan` first stamps `takenOverAt`. `body.weight`, `health.restingHr`, `kit.have`,
  `schedule.days` and `schedule.time` reach the profile through `saveTrainingProfile`.
- **What the answers change on the device:** the profile (above); the default bounds (`body.pregnancy` pregnant,
  `health.hrMeds` yes; Bounds); what a miss costs (Ledger, below); the meal guide (`goals.look`, `body.height`,
  `diet.meals`, `diet.way`, pregnancy, `body.feeding` and `body.babyMonths`, and the menopause;
  `docs/fitness/evidence.md` §6.2). Everything else is for the coach alone. No action sets a bank answer: what the
  person says in the chat (breastfeeding, a way of eating) the coach acts on at once and keeps with `remember`, and
  `mark_stale` brings back an answer it contradicts; the device's guide follows the answer once given.

## Ledger, owed, rewards and standing (types in `lib/train/coach/rewards.dart`)

All of this is derived from the ledger and the logs, never from the current plan. The engine is
`lib/train/rewards/ledger_engine.dart` (re-exported from `lib/train/coach/ledger_engine.dart`); it reads `LogFact`s,
not `SessionLog`s, and the logs must be the whole history (`everySessionLogProvider`), less movement snacks' (`logFacts`), which are no session of the plan.

**Closing days.** At each open, every day from `closedThrough + 1` to yesterday closes. For each session the plan had
on that day that has no ledger entry yet, a `LedgerEntry {ref, snapshot, closedAt, miss}` is appended (dedup by ref),
then `closedThrough` becomes yesterday (`closeDays`).

**What a miss costs** (`missCostFor`, frozen on each entry as `miss`, written only when not full, so a later answer
never re-prices a past miss and a ledger stored before reads as before): `style.skip` "Make me owe it" is full, "Let
it go, and help me get back to it" none; then a yes to `push.noExcuses`, or "Tell me it’s an excuse" for
`style.excuses`, is full; anything else, no answer included, is light.

**Status of an entry** (`ledger_engine.dart`, pure):

| status | when |
| --- | --- |
| `kept` | a done log with that `ref` (or the same day and key, for logs from before refs) |
| `partial` | a partial log, as `kept` |
| `excused` | `skip: excused` |
| `madeUp` | otherwise, a later done or partial log has `makesUp` equal to this ref |
| `writtenOff` | otherwise, `writtenOffAt` is set |
| `missed` | a closed day with none of the above whose miss costs nothing (and not skipped as owed) |
| `owed` | `skip: owed`, or a closed day with none of the above |

**Owed sessions** are every open `owed` entry. Today shows one row for them, with "Make it up", which opens the
snapshot and logs it with `makesUp`. They stay until made up or written off by the coach.

**Streak.** A week (Monday to Sunday) is *kept* when it has at least one entry and every entry is kept, partial,
excused, or made up within that same week. A week with no entries, only excused ones, or a miss that costs nothing,
neither breaks nor extends the streak. A week that is not kept resets it to 0. **Longest** is the high-water mark
`longestStreak`.

**Standing** (`standingStep`): points from 0 to 1000, replayed over the ledger in day order (within a day entries by
ordinal, then make-ups, then the week's +20 dated its Sunday), starting at 0:

| event | points |
| --- | --- |
| kept | +20 (`standingKept`) |
| partial | +5 |
| missed, full cost | −40 (`standingMissed`) |
| missed, light cost | −10 (`standingMissedLight`) |
| missed, no cost; excused | 0 |
| made up later | +10 (`standingMadeUp`; the miss stands) |
| full kept week | +20 (`standingFullWeek`) |
| outside workout of 20 minutes or more | +10, at most 3 a week |
| bonus credit | +20 |
| commitment kept / broken | +20 / −40, whatever the miss cost |

The levels are Unproven 0, Showing up 100, Regular 200, Committed 350, Consistent 500, Disciplined 650, Relentless 800
and Unbreakable 950. `bestLevel` is a stored high-water mark. The standing itself is never stored.

**Medals** (`medalRules`) are awarded by the device at each open and stored once in `coachState.medals` with an
`event` message. They are never removed:

| id | rule |
| --- | --- |
| `first-session` | first done log |
| `first-full-week` | first kept week |
| `streak-4`, `streak-12`, `streak-26`, `streak-52` | the streak reaches 4, 12, 26 or 52 |
| `sessions-10`, `sessions-50`, `sessions-100` | done logs |
| `hours-10`, `hours-25`, `hours-50`, `hours-100` | done logs' snapshot minutes, plus half of partial ones |
| `km-50`, `km-100`, `km-250`, `km-500` | walking, running and cycling distance of workouts, read on the device from Health (`workoutDistance`), never sent |
| `block-<n>` | the n-th 4-week block since `takenOverAt` with at least 75 % of its entries kept or partial (excused ones left out) |
| `pb-<variantId>` | the first time a strength variant's best set beats an earlier best, after at least two sessions of it |
| `made-good` | 5 owed sessions made up |

**Commendations** come only from `commend`, at most one per ISO week. **Verdicts** come from `weekly_verdict`; each
week has one grade, and its paragraph is kept for good in `coachMessages`.

**Stings never take a reward away.** Standing falls, the streak resets and owed sessions pile up, but medals,
commendations, verdicts, `longestStreak` and `bestLevel` stay. There are no money stakes.

## Training outside the plan (`lib/train/coach/outside.dart`)

Each Train open, and each turn the person starts (a recording runs first, waited for up to 5 s, so a workout that reached Health while the app stayed open is not missed), reads every one of Health's workouts since the ledger began (at most 60 days back; the channel's read has no row limit) and records new ones in
`coachState.workouts` (`WorkoutRecord`, `w<n>`, deduplicated by start, the newest 120 kept; a new one is written even when it pushes the oldest out). A workout is planned when
a logged session's `loggedAt` falls from 15 minutes before its start to 3 hours after its end; otherwise it is outside
the plan. A credit against a session enters the ledger as a done log of that session (as `makesUp` when the workout
came after the session's day).

## Commitments

`commit` stores a `Commitment` in `coachState.commitments` (≤20 kept, ≤5 open). Progress counts from the day made to
`by`: logged sessions, logged sessions plus outside workouts, their minutes (a partial log counts half), or outside
workouts' km. Each open settles it: kept as soon as the target is met, broken the day after `by` if not. A settled one
is stored with `have` and `settledOn`, so later logs never flip it. Open ones show on Plan, settled ones on the record.

## The live workout

`lib/train/live/live_workout.dart` is the device's interface to a workout running on the Watch (`LiveWorkout`, with
`FakeLiveWorkout` for tests and renders); `docs/architecture/training.md` says how it is carried. The watch app runs
the workout session and saves the workout to Health; the phone follows it. Heart rate from it reaches the coach only
as `live.hr` above.
