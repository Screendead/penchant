# Training

Every Training screen outside the player: choosing training, setup and the profile that grows, the programme and
where it starts, the plan page, readiness, exercises and how-tos, "last time", progress and the record, owed sessions,
streaks and medals, training settings, the coach running the plan (its weeks, blocks, bounds and commitments) and the
coach's weekly grade. The session engine, the player, cues, the Lock Screen player, Watch workouts and live heart-rate
bounds are `watch-and-system.md` §8 and §5; this section links to them and does not redesign them. The spine
(`README.md`) and its §3a win wherever this text differs.

Starting point: `../feature-map/training-and-coach.md` (cited as "training N"). Today's behaviour:
`docs/architecture/training.md`, `docs/fitness/coach-contract.md`, `docs/fitness/evidence.md`. Testers: Dan
(`dan.md`, `dan-2.md`), Alex (`alex.md`), Bev (`bev.md`, `bev-2.md`) in `docs/uat/2026-12-17/`.

## 1. What the person sees

- **Training is a choice, not a fixture.** The Training place is in the bar only for people who chose it (spine §3).
  Nobody is pushed to set it up: Today never shows "Add a training plan" to someone who has not said they want to
  move more ([zoe](../../uat/2026-12-17/zoe.md); training 1). The ways in are a Settings row ("Training"), the coach
  ("I want to run a 5k", "something easy today?"), and the Log chooser's Workout choice.
- **What the day needs from them is on Today, not in Training.** Today's session, an owed session, the next-morning
  check, session feedback, a Watch workout to log, a re-test, "Week not written", "Anything changed?" are Needs
  owned by `today-and-needs.md` §2. Training never keeps a second inbox (rule 1; training 4, 21's inbox exception).
- **Training itself is three things:** the **Plan** (this week, next week, the goal it builds to), **Progress** (totals,
  lifts, history, the record) and the **player** (`watch-and-system.md` §8). Setup and settings are pages pushed from
  them. The landing page follows the focused-page rule (`themes-and-design.md` 4a; prototype `#training`): one
  headline (today's session, or the next one), one primary (Start), then rows: This week, Progress, Training settings.
- **The coach can do all of it.** Every change on these screens is an action in `coach-kit-and-actions.md` §3.4, and
  the coach shows the same screens as cards (`planPreview`, `sessionPreview`, `progress`, `moment`, `link`). The
  screens stay free and offline; the coach costs allowance.

The three tester journeys, rebuilt:

- **Dan** ("I want to run a 5k"). Setup's first question is the goal; he taps "Run a 5k" and "Outside". The plan header
  reads "Week 1 of 16 · walking now, running from week 5 · building to 30 minutes of easy running". Monday and
  Wednesday, before he joined, are blank, not "Not logged". If he wants a dated race, one line under the header offers
  "Pick a race date" (with the coach consent: the coach writes a block; without it: the date shows and the free plan
  runs on).
- **Alex** (gym, lifting). Setup offers "A gym" with barbell, rack, cables and machines. His plan's strength days are
  back squat, bench, row, Romanian deadlift. Every set in the preview and the player shows "last time 20 kg × 15".
  Today being a rest day, the plan's "Do a session today" picks Saturday's session and files it under today.
- **Bev** (no training, "something easy and gentle"). The coach answers with a `sessionPreview` of a 20-minute walk and
  a confirm "Put it on today". It lands on Today as a session Need she can Start or Mark done. She never sets up
  Training; nothing tells her she skipped a step (rule 4, rule 6; [bev-2](../../uat/2026-12-17/bev-2.md)).

## 2. Choosing training and setting up

**Training 1 (Improve) and 23 (Merge into setup as one profile that grows).**

What the person sees: a four-page flow (`themes-and-design.md` 4a), one question per page. A one-answer page
advances on the tap; a page where several can be ticked has one primary, Continue, pinned above the keyboard so it
never jumps (Alex and Bev both missed it once). Kit is its own page after the place, never chips under it.

1. **What for?** "Run a 5k", "Get stronger", "Build muscle", "Just move more", "Something else" (a text line). This
   is the goal the plan header names.
2. **Where and with what?** Home, A gym, Outside (several may be ticked). Kit chips follow the place: home kit
   (dumbbells, kettlebells, band, bench, pull-up bar); gym kit (barbell, squat rack, cables, machines, dumbbells,
   pull-up bar); outside (nothing, or a pool or a rope). Loads are not asked here; the player learns them (§6) and
   Settings › Loads edits them.
3. **When?** Days and a time. Length defaults to 20 minutes for "Just move more" and 30 otherwise (Bev nearly quit at
   45). No notifications question: the session reminder is offered when the first session is due
   (`today-and-needs.md` §6; training 1, 27).
4. **Where are you starting from?** Four plain levels, each saying where it enters the programme (§3).

Then "Building your plan" with a progress line, never a grey button (Dan's ten seconds). The plan is computed on the
phone from the table, so it is instant offline (inferred: the delay Dan saw was the profile write and coach-state
read, not the table; the Swift build writes the profile through the store's durable queue and shows the plan at once,
rule 7).

What is gone: the year-of-birth screen moves to "About you" (asked only when heart-rate targets need an age, and
prefilled from Health's date of birth where readable); the coach switch and its wall of text move out of setup
entirely ("Let the coach run my plan" is a Need, `today-and-needs.md` §2, and the one consent covers what is read;
UAT theme 7). The cardio step's "run as on your Watch" wording shows only with a paired Watch.

**The profile that grows** (training 23). The 120-question intake stays as data (`coachState.intake`, the same ids)
but stops being a place people are sent. Three paths fill it:

- the coach asks one question when a turn needs it (`coach.askQuestion`, rendered as a `question` block);
- the "Anything changed?" Need every 8 weeks or when the coach marks answers stale (`intake.markStale`), opening only
  the stale questions as a flow, one per page (fixes `intake-sections-open-the-whole-review`, rule 6);
- "About you" in Settings › Training, the whole bank by section, each section its own route and a flow of one
  question per page, for people who want it.

Health-suggested answers stay as today: read on the phone, shown with their source, saved only when accepted.
The word "intake" never reaches the person; the coach's brief calls it "what you've told me" (rule 6;
`today-and-needs.md` §7).

**Coach path.** "Set me up for a 5k, three mornings a week" runs `training.setProfile` with the parsed answers and
shows a confirm card with the same four answers as chips; nothing is set up silently.

**Where the new answers live** (coexistence, spine §5; `data-sync-and-sealing.md` §7 level 1). The frozen app's
rewrite of `trainingProfiles` drops unknown keys and enum values, so nothing new goes there:

| Answer | Stored as | Frozen app sees |
| --- | --- | --- |
| Goal | intake `goals.main` (text) and, with a date, `goals.date`; both exist in the bank today | the answers, as today |
| Outside, pool | intake `kit.more`, as today (its six choices stay; the frozen reader keeps at most 8 choices per answer, `lib/train/coach/intake.dart` `listOf(..., max: 8)`, and rewrites the whole `coachState` on any coach edit, so `kit.more` gains nothing) | the text answer; its profile keeps `place: home`, no kit |
| Rope, barbell, rack, cables, machines | a new intake id, `kit.gymKit` (multi, five choices plus none), plus the profile's existing `gym` equipment flag for the gym ones. The frozen reader keeps answers for any id matching `intakeIdPattern` (`intake.dart`, `IntakeState.fromJson`) | the answer kept as stored; a gym with its existing 17 lifts |
| Days, time, length, start week | the existing `TrainingProfile` keys and `startWeek`/`weekSetAt` | unchanged |

The store's round-trip test (rule 9) proves it before M8 with a vector generated from the Dart `CoachState`: an
8-choice answer and an answer under an id the frozen bank does not know, both surviving a frozen rewrite. `coachState`
stays at `v` 6.

## 3. The programme and where it starts

**Training 2 (Improve).** The fixed 16-week programme (`evidence.md` §3.2, machine form §3.3) stays the free plan that
needs no coach: it moves only on work done (advance after a clean week, drop back one week after a bad check-in, at
most once in 7 days, never below the start week).

**Start week.** The four levels map to weeks 1, 3, 5 and 7 as today. The person sees the level, not the number on day
one: "Week 1 of your plan" with "(entered at programme week 5, from your level)" in small type on the plan header,
because "Week 3 of 16" on day one read as failure to Dan, Alex and Bev (UAT theme 10). Changing it later is
`training.setStartWeek`, which restamps `weekSetAt` and keeps every log (as today's `movedToWeek`).

**Nothing before the start is "Not logged".** Days before `weekSetAt` render blank. A past day of this week after the
start with nothing logged reads "Skipped" only once that day has closed into the ledger (§8), so a plan started on a
Thursday never shows Monday as missed (`lib/train/home/plan_place.dart:417` today).

**What it builds to** (one function, rule 1). `planHeadline(profile, intake, coachState, today)` returns the header
line and is the only producer of "Week n of m", the goal and the test date, for the plan page, the coach's brief, the
Need page and the widget. With a coach block: the block's week, its goal and its next re-test. Without: the table's
week, the stage in words ("easy walks", "easy base", "building"), and what week 16 reaches in the person's activity.
Dan's "header still says Week 3 of 16 after the coach set a 12-week block" cannot recur, since both read the same
function (training 5, 24; `uat-against-the-vision.md` open question 8).

**The chosen activity.** The table's targets are effort, not activity: weeks 1-4 are walking by design (the BMJ return
phases, §3.2), and from week 5 the Z2 and interval sessions are played in the person's chosen cardio. For running, a
Z2 session's work block is run-walk (1 minute running, 2 walking, repeated) until the person reports it easy, then
longer runs; this progression is **judgement** (`evidence.md` §10.6 marks run-walk for beginners as judgement, and
§10.3 says no weekly progression rate was sourced). The header says so: "walking now, running from week 5".
Whether today's table already plays Z2 in the chosen activity from week 5 is inferred from training.md's "cardio
warm-ups stay one step of the activity"; Dan only saw weeks 3 and 4.
**Waits on Jack:** whether the free plan gets a dated running path (a race on a date, without the coach). On the lean
it does not: a date needs written weeks, which is the coach's job (§9); without consent the date shows on the header
and the table runs on.

**Gym kit in the table.** Strength A/B/C keep their patterns (squat or lunge, hinge, push, pull, core; §4.4) and gain
a barbell and a machine variant per pattern, chosen when the kit has them. Alex's "sofa and towel" moves never reach
someone who ticked a gym. Fixes `kit-cannot-describe-common-equipment` and `shared-and-unclear-figures` (separate
pull-up and chin-up).

**Content gaps carried as work, not placeholders** (rule 5): a cool-down on strength days
(`strength-sessions-have-no-cool-down`); the evidence rules not yet built (`evidence-rules-not-built`) are either built
in M8 or removed from the copy that promises them. Movement snacks keep their engine role and get the words "short
walks between sitting" instead of "Movement snacks"; "a full week borrows a free one" becomes "train on a free day
and it counts for the week" (Dan).

## 4. The plan page

**Training 5 (Improve).** A full page, free and offline.

Top to bottom: the header (`planHeadline`); this week, one row a day, each session with its time, length and state
(to do, done, partial, moved, owed, excused, skipped, blank before the start); then rows one step in: Next week,
"Changed today" (Undo per change until midnight), "You said" (open commitments, §9), the block and its re-test dates
when the coach set one, and "Change something", which opens the coach with the plan as context. A session's row opens
its page; moving, skipping and owing are pages of a short flow from there, never controls on the week.

What the person can do, each an action:

| Do | Action | Notes |
| --- | --- | --- |
| Move a session to another of the next seven days | `session.move` | drag or Move; at most two a day; Undo until midnight |
| Skip, owed or excused | `session.skip` | owed only where the miss cost says so (§8) |
| Do a past or future session today | `session.doToday` (new, seam) | files the log under today, never the planned day; Alex's Saturday session dated "Sat 19 Dec" cannot recur (training 4, 17) |
| Start | `session.start` | opens the player (`watch-and-system.md` §8) |
| Log it without the player | `session.logWithoutPlayer` | |
| Make up an owed session | `owed.makeUp` (new, seam) | logs the owed snapshot with `makesUp`; today a UI path with no catalogue id |
| Write one off | `owed.writeOff` | |
| Change the start week | `training.setStartWeek` | "Too easy? Move up a week" only on the table programme |
| Edit the week (coach running the plan) | `plan.setWeek` | preview as a `planPreview` diff first |

Two sessions at one time say "Do both, or pick one" (Dan). A session preview hides an empty "How to do it" (Dan; §5).

## 5. Readiness, exercises and how-tos

**Readiness (training 3, Keep).** Same rule (`evidence.md` §5.2): HRV against the 10-day baseline, raised resting heart
rate, under 6 hours' sleep, or last evening's alcohol over 0.25 g/kg turns an interval day easy. It only ever eases.
Its reason shows on the session's Need ("Eased: short sleep") and on the preview, from one function's sentences
(rule 1). While the coach runs the plan it leaves the coach's sessions alone and the coach is told the level, as
today. Weight for the alcohol scaling comes from the one weight (`food-and-household.md`); 65 kg when none, said in
the reason ("using a default weight"). HealthKit reads are `watch-and-system.md` §7's.
What the coach is sent is settled by the one consent's Health area (spine decision 2): the reasons, not only the
level, go when Health is ticked (training 3's open call, answered by that decision).

**Exercises, figures and how-tos (training 9, Improve).** Keep the looping figures, one per exercise and kit, drawn in
the design system's colours (`themes-and-design.md`), the one-line cue and two to four how-to lines. Every move gets
its own how-to, including the moves inside timed steps (`timed-step-moves-have-no-how-to`; Dan's empty "How to do it"
is probably this, inferred). A how-to is reachable three ways: in the preview, in the player, and from the coach as a
`link` to the exercise page. A test fails when any menu id lacks a figure or how-to lines (rule 5). The menu follows
the kit, so the person never sees a move they cannot do.

## 6. Last time

**Training 14 (Merge into the player and session detail, always on).** One pure function,
`lastTime(exerciseId, kit, logs) -> (load, reps, day)?`, reads the most recent log of that exercise (same menu id and
kit). It feeds: the preview's set rows, the player's set rows (the player reads it; `watch-and-system.md` §8 owns the
view), session detail, a lift's page, the first weight the player offers (snapped to the kit's loads), and the coach's
brief. With heart rate, last time's line is drawn dashed on the session chart. No Preview switch (rule 5). Earlier
history from another app is out of scope: no importer exists (`inputs-inventory.md`), and Alex's numbers start with
his first session here.

## 7. Progress and the record

**Training 17 (Improve), 16 (Keep).** One Progress page, free.

Top to bottom: the goal with its test date and block progress (`progress` block component, same as in the chat);
totals (sessions, hours, distance once Health gives one); weekly trend (sessions and minutes, from two whole weeks);
the three most-done lifts with their trend and "All lifts"; the weekly grades (§10); medals; history, newest first,
paged by four weeks. Each lift opens its page (estimate dots over time, best set ringed, every session); each session
opens its detail (heart rate against target, timeline, breaches, the debrief, "last time", corrections).

Rules carried over: the Epley estimate as today, labelled past 15 reps; a log is dated by when it was done, never in
the future (a test, Alex); "Kg lifted" is the sum of load × reps over confirmed sets from one function, so 3 × 15 ×
20 reads 900 (Alex's 853 is unexplained; the function and its test replace whatever produced it; training 6).
Heart rate against target is matched in the background from Health and stored on the sealed log as today (`hr`).
Correcting a set (`session.fixSet`, new, seam) and deleting a log (`session.deleteLog`, new, seam) are actions, so the
coach can do them on request. Body photos stay where `food-and-household.md` puts the weight page.

The coach links here with `link` blocks to a lift or a session (training 17) and shows a lift trend as a `chart`.

## 8. Owed sessions, streaks and medals, with no standing number

**Training 18 (Jack, 2026-12-17: "Drop the number, keep the rest").** What stays: owed sessions, week streaks, medals that are never taken away,
and the person's choice of what a miss costs. These are how the plan holds people to their word, and the coach uses
them. Where it shows: owed sessions as one Need row ("Owed: Strength B") with `Do it today` and `Write it off`;
streak and medals on Progress and in the record; a new medal as a `moment` card on Today's strip and in the chat
(one restrained motion, no praise words).

Rules (`coach-contract.md`, "Ledger, owed, rewards and standing", unchanged): days close into the ledger on each
open, from the logs, never the current plan; a miss cost is frozen on its entry; excused and no-cost misses neither
keep nor break a week; medals, `longestStreak` and `bestLevel` are high-water marks. Every explanation of these rules
on screen is generated from the same constants the engine uses (`standing-rule-words-follow-constants-only`, rule 1).
Closing days runs on every app open and before each coach turn, with or without a coach running the plan, and with
or without the coach consent.

**The miss cost, asked plainly.** Today it comes from three intake answers. The rebuild asks one question the first
time a session is missed: "When you miss a session, should you owe it?" `Yes, I'll owe it` / `No, let it go`. The
answer writes the existing intake ids (`style.skip`, `push.noExcuses`) so the frozen
app prices misses the same way, and each ledger entry still stamps `miss` as today.

**No standing number.** The 0 to 1000 standing score and its eight named levels (Unproven to Unbreakable) are not
built:
- no standing, no levels, no "100 to Showing up" anywhere: not on Progress, the widget, a Need, a medal or a coach
  reply (Alex found the levels confusing);
- full and light misses then differ in nothing the person sees (both owed, both break the streak; they differed only
  in −40 against −10), so the question above offers two answers, and "light" is written as full for new entries. The
  ledger keeps its shape and the miss cost stays stamped on each entry, so the frozen app on the Mac still shows its
  own standing from the same ledger;
- `bestLevel` keeps being written by the frozen app and is never read or written by the Swift app;
- an owed row says only "Owed" and what to do about it, never what the miss cost;
- the widget shows streak and owed count (`watch-and-system.md` §4);
- the coach brief carries owed and streak, never a standing figure; `coach.commend` and `owed.writeOff` stay.

**Workouts outside the plan (training 26, Keep).** Health workouts no session covers are recorded on open as today.
One no-session workout today or yesterday is a Need, "Count Tuesday's run as Wednesday's session?", answered by
`workout.credit` (owned by `today-and-needs.md`).

## 9. The coach running the plan

**Training 24 (Improve), 25 (Improve), 8 (Keep, bounds side).** What the person sees: a Need, once, after training is
set up and the coach consent given: "Let your coach run your plan?" with one line, "It writes your weeks and can
change them without asking; you can undo any change until midnight." `Yes` / `No`. The same switch is in Settings ›
Training › Coach. That is the whole consent for unasked turns; what the coach reads is the one consent (spine
decision 2). The switch is `coach.setRunsPlan` (new, seam), writing `coachState.runsPlan` as today.

**While it runs:**
- **Its weeks.** The coach writes this week and next (`plan.setWeek`) into `coachState`'s authored weeks (at most 3
  kept), checked by the same server and phone checks as today (`coach_talk_fixture.json`: `week_start`, `past`,
  `per_day`, `off_menu`, `load`, `bounds`, `moves`). The table serves any week it has not written, so a failed turn
  never leaves an empty week. "Week not written" is a Need with `Write my week`.
- **Blocks and re-tests.** `plan.setBlock` sets 8 to 12 weeks with phases and up to 8 re-tests; the plan header and
  Progress show the block, its goal and the next date through `planHeadline` (Dan). A re-test date is a Need on the
  day with a result field (`plan.recordRetest`); today nothing asks for it at all (`what-the-app-needs.md` §3).
- **Bounds.** Each authored step may carry bounds; otherwise `defaultBounds` from the evidence (with pregnancy and
  heart-rate-limiting medicine adjusting them, as today). How a breach is judged and decided is
  `watch-and-system.md` §8; this section only shows the stored breaches on session detail.
- **Commitments.** Up to 5 open ("3 sessions by Sunday"), shown on the plan under "You said", settled on open, a due
  one as a Need (`commitment.make` / `.drop`).
- **Debriefs.** After a session the debrief lands in the conversation and on the session's detail, with its plan
  changes as receipts (training 15). Feedback can be "Nothing to report" and can be cleared (`session.feedback`,
  rule 6).
- **Proactive turns.** Triggers as today (`afterSession`, `weekStart`, the weekly grade, a coach check-in whose time
  came, a finished profile round), at most 6 a day from the one allowance, never when under a quarter is left
  (`coach-brain.md`). They start on an open of the app, any place, not only Training (the Flutter app's `TrainHost`
  rule that launching into Today never counts is dropped: in the rebuild Today is where the person is, and the work is
  invisible until its result arrives as a strip line or a Need). Running them with the app closed is not designed
  here: the journal key is not available in the background (`today-and-needs.md` §6), so a background turn could
  not seal its reply (inferred from that seam). The 48-hour "gone quiet" notice is gone, replaced by nothing; this
  overrules training 27's "quiet notice while the coach runs the plan", following `today-and-needs.md` §6's list.

**With the switch off**, the coach still changes the plan when asked, each change a receipt with Undo (moves and
skips) or a confirm card (a whole week), as `coach-kit-and-actions.md` §2 sets.

**No Train-shaped gate (rule 4).** Today the server refuses session, block and ledger actions as `no_plan` without a
training profile, so Bev's walk had nowhere to go. In the rebuild:
- `session.add` (new, seam) puts one session (a walk, a stretch, any menu item) on a day with no profile and no plan.
  It is stored as a one-day authored week in `coachState` (which exists for anyone who has talked to the coach or
  answered a question) with no `takenOverAt`, so it never starts the ledger for someone without a plan, and it shows
  as Today's session Need. The frozen app does not serve authored weeks without a profile (its `upcoming` serves
  nothing until a start week exists), so it will not show these; a named parity difference.
- With no profile the coach's training variant still answers training questions, shows `sessionPreview` cards and
  offers "Make this a plan" (`training.setProfile`); it never says "Train isn't set up" (Bev).
- No feature outside Training reads `trainingProfiles` (food answers come through the store's one `Profile` type,
  `data-sync-and-sealing.md`). Tests: food, kitchen, shopping, the coach and Needs each work with no training
  profile; `session.add` and `session.start` of a quick session work with no profile.

**Storage and offline.** `coachState` is one sealed document written in transactions with `rev + 1`, and Firestore
transactions fail when the client is offline ("Transactions will fail when the client is offline", Firebase docs,
Transaction and batched writes). So every person-made change to it (a move, a skip, a write-off, an answer, a
commitment, the switch) goes through the store's durable queue and is settled against `rev` when back online (rule 7;
seam already assumed by `food-and-household.md`). Meanwhile the plan shows the change at once with a small "Saving"
mark; a change that conflicts on settle is replayed on the fresh state, or, if its check now refuses (the session was
moved on the Mac), becomes a "Refused changes" Need with the reason in words (rule 6). Device-derived changes (closing
days, medals) are recomputed at the next open, as today. A state written by a newer version is read, never written
(`coachStateVersion` gate, rule 9).

## 10. The weekly grade

**Merged with the weekly card** (`insights-and-models.md` §7; Claude features 7; feature-map merge "one weekly
paragraph"). While the coach runs the plan, the `week` ability (`coach-brain.md`, Opus at low effort) returns the
grade and its paragraph in the same call as the week's words, so one week gets one text. This section owns only where
it shows and where it is kept:

- shown on the Monday card's training page (one line, "2 of 3 sessions. 1 owed. 4 weeks in a row.", then the grade
  and the paragraph one step in; `insights-and-models.md` section 7), and on
  Progress under "Weekly grades", newest first, kept for good;
- stored where `weekly_verdict` stores it today: the grade in `coachState.verdicts` (at most 520), the paragraph in
  `coachMessages`, so the frozen app's record still shows it (inferred from the contract's storage section).

**The grade waits for the next open** (Jack, 2026-12-17: "Wait for the next open"), instead of closing at the end of
Monday. It is written on the first open after Sunday 17:00, for the latest finished week only, so a month away costs
one Opus turn, not four; earlier unopened weeks keep their figures card and get no grade, and say so. If the frozen
app already wrote that week's verdict, no turn runs and the stored one shows. `coach.weeklyVerdict` drops its `late`
check (`insights-and-models.md` section 7 holds the shared window rule).

## 11. Training settings

**Training 28 (Improve), 10 (Keep).** Settings › Training, each row a page, each change an action so the coach can
make it too:

| Row | Holds | Action |
| --- | --- | --- |
| Goal | the goal and an optional date | `training.setProfile` |
| Where and kit | places, kit chips | `training.setProfile` |
| Loads | dumbbell and kettlebell racks: adjustable, plates or fixed, in the unit the person owns | `training.setLoads` (no longer read-only to the coach) |
| Schedule | days, time, length | `training.setProfile` |
| Programme | start week; "Start again" keeps every log | `training.setStartWeek` |
| During a session | step cues per device (taps, sounds, spoken) | `cue.set`; behaviour is `watch-and-system.md` §8 |
| Coach | "Let the coach run my plan" | `coach.setRunsPlan` (seam) |
| About you | the profile bank by section | `intake.answer` |
| Units | lives in Settings › Units, app-wide (`SettingKey`) | `setting.set` |

**Pound racks stay pounds** (`pound-racks-show-converted-plates`, rule 1). Loads are stored in kg to 0.01 as today
(the frozen app reads them), but each rack also keeps the unit it was entered in; the editor and the player show a
pound rack's own plates, and `loadWords` is the only formatter. Where that unit flag is stored without breaking the
frozen app's profile rewrite is a seam (`data-sync-and-sealing.md`; an intake-style key in `coachState` is the lean,
inferred). A refused load from the coach shows the nearest loads the kit can make
(`refused-loads-lack-nearest-options`, rule 3).

Watch rows (pairing, Workout app permission) are `watch-and-system.md`'s; the permission is a dismissible Need only
when a Watch is paired (Dan's badge).

## 12. Notifications

None are owned here. Session time (offered when the first session is due), the next-morning check (09:00) and the
coach's check-in are in `today-and-needs.md` §6, under its caps and its one switch; step alerts and "Still going?" are
`watch-and-system.md` §9. The intake re-ask and the default weigh-in reminder become Needs (training 27).

## 13. What leaves the device

| What | To where | When |
| --- | --- | --- |
| The profile, plan, logs, ledger, `coachState`, coach messages | Firestore, sealed with the journal key; plaintext only `ownerID`, `createdAt`, `rev` | always, as today (training 29) |
| The training part of the coach brief: profile, plan, block, recent logs with feedback and heart-rate summaries, loads in the person's unit, readiness level and reasons, owed and streak, commitments | the coach pipeline (`coach-brain.md`) | on a turn, only with the one consent's Training area ticked; Health-derived parts only with Health ticked |
| The week's training counts and grade inputs | the `week` endpoint | weekly, with consent (`insights-and-models.md` §7) |
| Medal distance, readiness inputs (HRV, resting heart rate, sleep) as raw values | nowhere | never |
| Session plans | the person's Workout app via WorkoutKit | `watch-and-system.md` §10 |

The coach's brief sends the weight unit and the country with every training turn (`coach-talks-about-loads-in-kilograms-only`,
`coach-not-sent-the-country`; rule 3). The "What leaves the device" page (`history-and-settings.md`) carries these
lines.

## 14. Verdicts in scope

| Row | Verdict | Here |
| --- | --- | --- |
| Training 1 Setting up | Improve | Honoured: goal first, Outside, gym kit, short default, notifications later, no coach wall, coach path (§2) |
| Training 2 Programme | Improve | Honoured: start week explained, no "Not logged" before the start, headline, activity, cool-down (§3); the dated running path is a question |
| Training 3 Readiness | Keep | Honoured (§5) |
| Training 4 Today's session | Merge into Needs | Honoured; rows owned by `today-and-needs.md`; `session.doToday` files by the day done |
| Training 5 Plan | Improve | Honoured (§4); one source of truth through `planHeadline` |
| Training 9 How-tos | Improve | Honoured (§5) |
| Training 14 Race last time | Merge | Honoured (§6) |
| Training 15 After a session | Improve | Screens' parts honoured (§9); player and celebration are `watch-and-system.md`'s |
| Training 16 Heart rate against target | Keep | Honoured (§7) |
| Training 17 Progress | Improve | Honoured (§7) |
| Training 18 Standing | Jack | Number dropped; streaks, owed sessions and medals kept (Jack, 2026-12-17; §8) |
| Training 19 Standing widget | Merge | Overruled by `watch-and-system.md` §4 ("Next on your list"); not redesigned here |
| Training 23 Intake | Merge | Honoured (§2) |
| Training 24 Coach running the plan | Improve | Honoured; proactive turns run on any open, not in the background (§9) |
| Training 25 What the coach can do | Improve | Honoured with six new ids, now catalogue rows (`coach-kit-and-actions.md` 3.4) |
| Training 26 Outside workouts | Keep | Honoured (§8) |
| Training 27 Notifications | Improve | Honoured except the quiet notice, overruled by `today-and-needs.md` §6 (§9) |
| Training 28 Settings | Improve | Honoured (§11) |
| Training 29 Private by design | Keep | Honoured (§13) |

Rows 6, 7, 8 (bounds judging), 10-13, 20-22 are `watch-and-system.md`'s and `coach-brain.md`'s.

## 15. Debt-lessons rules this section satisfies

- **1. One source of truth:** `planHeadline`, `lastTime`, the lifted-total function, readiness sentences and rule
  words from the ledger's constants; the goal in one intake answer read by plan, coach and Progress.
- **2. Links by id:** a make-up names its owed entry's `ref`; a credit names the workout id; nothing by name.
- **3. Coach and UI share actions:** every row in §4 and §11 is a catalogue action; loads in the person's unit.
- **4. No Train-shaped gates:** `session.add` and the coach without a profile; tests in §9.
- **5. No placeholders:** "last time" always on; every move has a how-to; promised evidence rules built or unworded.
- **6. Copy matches state:** no "Not logged" before the start; "Nothing to report"; refusals in words; no "intake".
- **7. Durable writes:** `coachState` changes queued and settled against `rev`.
- **9. Mixed builds:** new answers in places the frozen app keeps; `coachState` `v` 6; read-only above it.
- **10. Seen on a device:** M8's device run (`build-order.md`) covers setup to Progress on Jack's phone.
- **Equal to the Dart engine (spine section 6).** A known-answer fixture set generated from the Dart code on a tools
  branch (`lib/train/programme.dart`, `lib/train/plan.dart`, `lib/train/readiness.dart`,
  `lib/train/coach/ledger_engine.dart`, `lib/train/rewards/`): programme advance and drop-back, start week and
  `weekSetAt`, `planHeadline`, readiness and its eased sessions, closing days into the ledger, owed and miss costs,
  and medals, each over synthetic profiles and logs (the standing number is not ported; the ledger's miss costs are,
  so the frozen app's standing still reads right), checked exactly by Swift tests and listed in
  `build-order.md` section 4. It includes a **two-client case**: the Swift and Dart closers each close the same days
  of one `coachState` under the `rev` check, in both orders, and the ledger ends with one entry per day, no owed or
  skipped entry written twice.

## Seams I assumed

- `coach-kit-and-actions.md` (new ids in its style, for §3.4; added there in the review pass):
  - `session.doToday` (sessionRef from another day; logs under today; checks `logged`, `running`);
  - `session.add` (day, menu item or quick session, minutes; works with no profile; undo delete);
  - `owed.makeUp` (owed ref; starts or logs the snapshot with `makesUp`);
  - `session.fixSet` and `session.deleteLog` (log id, set index or whole log; checks `fits`, `gone`; undo restore);
  - `coach.setRunsPlan` (on or off; confirm; restore).
- `data-sync-and-sealing.md`: a durable queue for `coachState` edits with `rev` settlement and replay; that an answer
  under the new `kit.gymKit` id survives the frozen app's rewrite of `coachState`; where a rack's entered unit is kept;
  that writing intake answers or a one-day authored week does not create a training profile.
- `today-and-needs.md`: the training Needs as listed in its §2 plus the miss-cost question as a one-time row on
  the first missed session; proactive turns starting on any open.
- `coach-brain.md`: the `talk.train` variant serves people with no profile without saying "Train isn't set up"; the
  `week` ability takes only the latest finished week on catch-up.
- `insights-and-models.md`: the weekly card's training line reads sessions done against planned from the ledger.
- `watch-and-system.md`: the player reads `lastTime` and the kit's loads; `session.start` accepts a `session.add`
  session.
- `themes-and-design.md`: figures, the `progress` and `moment` components, the plan's day rows.
- `server`: the fixture loses `no_plan` for `session.add` and quick sessions; `NO_PLAN_TYPES` shrinks accordingly.

## New questions for Jack

1. **Should the free training plan (no coach) include a dated running path, such as "a 5k on 12 March"?** Today the
   fixed 16-week plan is walking for its first four weeks and has no race date; Dan only got a 5k plan by asking the
   coach. Options: **(a)** the free plan names its activity and what it builds to ("running from week 5, building to
   30 minutes of easy running"), and a race date is the coach's job; no new training content, but a person without
   the coach consent gets no dated plan. **(b)** Write a fixed run-walk-to-5k path into the free plan, chosen when
   the goal is "Run a 5k": more content, and the progression is judgement, since the evidence file sources no
   beginner running rate. **Lean: (a)**, because the coach already writes dated blocks well ("it sorted me out
   properly", Dan) and a fixed race path would be the first unsourced plan in the app. If you do nothing, (a) stands.
