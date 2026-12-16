# Train

A training area inside Penchant: a plan that starts at the person's own level, a coach that talks in plain words and
runs the plan when asked to, sessions played on the phone with the Apple Watch alongside, and bounds checked during a
session with the coach called only when one breaks. There is no safety screen, doctor step, pacing track or gate
(Jack, 2026-12-08 and 2026-12-09). Every rule and number of the training itself comes from `docs/fitness/evidence.md`
(cited by section in the code); `docs/fitness/coach-contract.md` is the interface between the device, the coach's
server and the stored data. Train's look (palette, numerals, motion, the kit of components) is the "Train" section of
`design.md`. It has no area of its own: Training (its Plan and Progress views), Food and Coach are places of the app, beside Today (`today-and-trends.md`,
The shell).

**What leaves the device.** Nothing read from Health or the journal, except a session's heart-rate summary on its
sealed log (Heart rate against target) and what goes through the coach's switches in Train's settings, each off by
default (Jack, 2026-12-08; Coach switches): the Health switch sends weekly trends, daily steps and workout minutes,
each recent workout's type, start, length, distance and average heart rate, each logged session's heart rate against
its target, the weekly weight, the heart rate during a session when a bound breaks or the person talks to the coach
mid-session, and at its current words a scale's latest body fat; habits sends daily totals and Insights findings; calendar sends busy spans
only; mood (a preview) sends each day's mood as two means, three word ids and a count; an intake answer the person accepted from Health or the log goes as any answer does. HRV, resting heart rate
and sleep are read by `recoveryInputsProvider`, turned into a `Readiness` on the device, and only its plain sentences
are shown; the coach is sent its level alone. Notifications carry a session's title and length, never a Health
figure. The Watch is sent workouts (names, minutes, heart-rate ranges in bpm) through WorkoutKit, and the watch app
holds today's sessions (Live workout) and, while a workout runs, that session's title, kind, stop ceiling and maximum
heart rate. The watch app saves each workout it runs to Health.

**Engine** (`lib/train/`, pure Dart, `test/train_engine_test.dart`). `programme.dart`: the §3.3 weeks as one table
(weeks 1 to 4 rebuild from very little, 5 is the base, 7 adds intervals), the exercises with a variant for each kit,
and movement snacks. `plan.dart`: `trainState` replays the logs from `TrainingProfile.startWeek` at `weekSetAt`
(advance after a clean week: no bad check-in and 80 % done, an unanswered next-morning check counting as fine; drop
back a week after a bad check-in, at most once in 7 days and never below the start week, so bad days hold the plan
rather than wind it back) and `upcoming` places the week on the chosen weekdays, serving the coach's authored weeks
where they exist and nothing until a start week exists. Nothing pauses or stops the plan. `readiness.dart` only ever
eases today's session, and marks the served plan's key with `~easy` or `~rest`; while the coach runs the plan it
leaves the coach's own sessions alone (`upcoming(coachRuns:)`), since the coach is sent readiness and decides.
`heart.dart` (Tanaka) and `nutrition.dart` (Meal guide) are arithmetic.

**Check-ins.** A `SessionLog` has `feltAfter` and `feltNextDay`, stored as chosen (`lib/train/train_actions.dart`:
`loggedSession`, `withNextDay`; `test/train_actions_test.dart`). A bad check-in is the whole session called
too hard in its feedback (`SessionFeedback.load`), `worse` straight after, or `drained` or `worse` the next morning
(`checkInVerdict`). Logging no longer asks how a session felt straight after, so `feltAfter` is on older logs only;
the next-morning answer is asked from Coach's inbox 12 to 48 hours after a session. Logs keep the key of the plan as served.

**Where the plan starts.** `startWeek` (sealed, optional, clamped to the programme) and `weekSetAt` (stored under the
old `screenedAt` key) say where the replay begins; logs from before `weekSetAt` are history, never wiped.
`movedToWeek` restamps both, and is what first run's "where to start", the settings' Programme page, "Start the
programme again", Plan's "Too easy? Move up a week" and the placement question use. A profile saved before placement
(no `startWeek`) is asked once, in Today's hero, and nothing is scheduled until it answers. Profiles and logs from the
removed screen still read: `gate`, `pacingFrom` and `pacingSeen` are read past (`gate` is still written, for builds
that need it to read a profile), and pacing's `p-` keys neither anchor the replay nor count as done
(`test/train_placement_test.dart`).

**Data** (`lib/data/training.dart`, `data-model.md` conventions). `trainingProfiles/{uid}` and `trainingSessions`,
both born sealed with plaintext `ownerID` and `createdAt` only; rules as `urges`; days stored as `yyyy-MM-dd` keys.
The profile is read by query (a get of a missing document is denied). Both are in `Account.ownedCollections`,
`OWNED_COLLECTIONS`, export and restore, as are the coach's `coachState` and `coachMessages` (Coach). Providers in
`lib/providers/train_provider.dart`; writes through `TrackerWrites` (`saveTrainingProfile`, `recordSessionLog`,
`updateSessionLog`, `deleteSessionLog`). Every key below is optional and older documents read as before. The profile
may hold `kit` (Loads). A log may hold `served` (the session as it ended, without its steps' bounds), `results` (at
most 24 sets, always in kg), `hr` (Heart rate against target), `fb` (feedback), `br` (at most 8 breaches with their
verdicts), and `t0` and `tl` (when Start was tapped, and a `StepMark` for each step or rest entered from then, at most
80, a rest stored as its step plus 100; never sent). A log's content must encode to 4000 bytes
(`maxLogContentBytes`); past it `SessionLogContent.toMap` drops, in turn, the timeline with its start, the breaches,
the snapshot's cues, its step names (the ids stay), its why, its steps' moves, then cuts the note, and with no note
left the steps' planned loads, zones and rests.

**Home** (`lib/train/home/`, `test/train_home_test.dart`; renders in `test/one_today_render_test.dart` and
`test/train_home_render_test.dart`). The places and their routes are the shell's (`today-and-trends.md`).
`/train/settings`, `/train/session/<logId>`, `/train/debrief/<logId>`, `/train/record`, `/train/intake`,
`/train/intake/now` and `/train/answers` are pushed pages. `trainHomeProvider`
(`home_providers.dart`) composes what Today, Plan and the inbox show from the profile, the logs, the coming sessions, the coach's
state and messages, the rewards record and the Watch hand-off; it is loading until profile and logs answer and null
before setup, when Plan offers first run (`TrainWelcome`). Every action is on `TrainActions` (`home_actions.dart`).

**On Today** (`TodaySession`, `today_session.dart`) one card has the shown day's sessions (`sessionsOn`, `day_sessions.dart`:
logged, still to do, or left on a past day of this week), each with its rim mark as its key, and one line from the coach
under them. A session to do has its time and length, Start, why it was eased, and opens `SessionPreviewPage`: each step
with its planned load from `plannedLoads` (the coach's figure, else the last set logged, snapped to the kit), with Start, "Log it
without the player" (`LogOutcomeSheet`) and sending it to the Watch. One done today opens its debrief, and the line is
the debrief's words or what it waits on; an older one opens its detail. With none, the row is a rest day with what comes
next, an owed session to make up, where to start, or nothing planned; the line is the coach's latest message, and with
no coach and no message there is none. A log without `t0` is placed at the usual time when that had passed, else as
ending when it was logged. A session played ends in its log and then `DebriefPage` with `celebrate: true`; one logged
without the player opens it without; a skipped one has no debrief.

**The inbox** (`CoachInbox`, `coach_inbox.dart`) is the top of Coach: the two most pressing rows (one at large text), the rest behind a
tap, and nothing while the keyboard is up. `inboxOf` (`home_model.dart`) orders them: where to start, Health wording to
agree to again, the next-morning check, a finished Watch workout, a session still waiting on the person (`debriefWant`,
After a session), owed sessions (one row for all of them), commitments due within `commitmentDueDays` (1), the intake, a
week for the coach to start, and the Workout app's permission. `TrainHome.waiting` is the inbox without what Today's card
already asks, and is what the list and Coach's count on the bar show. Owed sessions offer "Make it up", which opens the
owed snapshot and logs it with `makesUp`.

**Plan** shows the week through `planWeek`. A past day shows its logs and what the ledger holds against it; with
neither, it replays what the plan had that day, as not logged. Moving a session (any of the next seven days, at most
two a day) writes the coach's own `MoveSession` through `applyActions` into the coach's state, for people the coach
does not run too: the table's week is materialised into the coach's weeks (stamped at the epoch, so it does not read
as written by the coach), the move can be undone until midnight, and the chat gets an event. Today's plan-touching
undos show as "Changed today" with Undo. Next week shows the coach's sessions where written, else the table's days at
this week's level. The programme card says "The block" when the coach has set one; "Too easy? Move up a week" shows
only for the table programme. "Eating to match" opens the meal guide.

**First run** (`TrainFirstRun`, `lib/train/train_setup.dart`) asks one question a screen: year of birth; where and
with what; loads (only with dumbbells or kettlebells, and skippable); cardio; days; time, length and notifications;
where to start (week 1, 3, 5 or 7); and whether the coach runs the plan (only where Claude is allowed and the coach
state is writable). It saves once. Only the year holds a step; every other answer has `TrainingProfile`'s default
(Monday, Wednesday and Friday at 18:00, walking, notifications on, no kit, week 1). The profile's arrival replaces
what Plan shows, so the coach answers are written through a store read before the save.

**Settings** (`trainingSettingsRows` in `lib/train/settings/train_settings_page.dart`, listed in Settings' Training
section; `/train/settings` opens Settings; `TrainSettingsPage` holds the words). Rows that each push a page, each saving as
it changes through one pure `ProfileEdit` per setting (`settings_edits.dart`) applied to the profile as it is at save
time (`test/train_settings_edits_test.dart`): Kit and loads (Home or a gym, the kit, the loads, cardio); Schedule
(days, a quarter-hour time, session length as the intake's `schedule.minutes` answer, notifications); Units (weights in pounds); Watch; During a
session (step cues, below; kept on the device, not in the profile); About you; Programme (move to a week). "Start the programme again" confirms in a dialog and is `movedToWeek` from today: logs
kept. The coach's page (`TrainCoachSettingsPage`: the three switches, the intake's tone and push answers at
`/train/answers`, each tap's share) is Settings > Coach, beside Claude in your journal.

**Loads** (`lib/train/loads.dart`, pure, `test/train_loads_test.dart`). A profile's `kit` (sealed) holds a dumbbell
and a kettlebell rack, each plates on handles (`PlateRack`: a handle weight, one or two handles, up to 12 plate sizes
and 40 plates of a size) or fixed weights (`ListRack`: up to 40, with one count for all of them; an adjustable implement is a `ListRack` of its
settings with an optional `range`, its lightest, heaviest and step, kept only so the editor reopens as a range), in kg to 0.01,
whatever unit is shown. `rackLoads` lists what a rack can be set to, ascending, at most 200 kg: plates go on in pairs,
one each end, and two implements at one load share them. Each weighted menu item says how it is loaded
(`MenuItem.load`: `db` one dumbbell, `db2` one in each hand, `kb`, `bar`, `machine`); `loadsFor` gives the list that
holds its loads, and with no list any load goes. `coachLoads` sends the `db`, `db2` and `kb` lists as `profile.loads`,
at most 40 each, thinned evenly keeping both ends. `startingLoad` is the step's `kg`, else the last logged load, moved
to the nearest in the list (a step's too, since it may predate a change of kit); `nextLoad` steps through the list, and without one the player steps 2.5 kg or 5 lb.
`LoadsEditorPage` sets a rack without typing, as Adjustable, Plates or Fixed: an adjustable range (lightest, heaviest
and step stepped, or a common set; worked out in the unit shown, so 3 to 24 kg in 1.5s gives 15 settings, at most 40),
handles and a count of each plate size stepped in pairs, or fixed weights from chips, with "Loads you can make" (`rackLoads` itself, a pair and one alone) and one
sheet, `askForWeight`, for a size the lists lack. "Use any load instead" clears the rack; taking the kit away keeps it
for when it returns.

**Exercise menu** (`lib/train/programme.dart`, `home_menu.dart`, `gym_menu.dart`, `timed_menu.dart`;
`test/train_how_to_test.dart`, sheets from `test/train_menu_render_test.dart`). `coachMenu(kit, cardio:)` is what
the coach authors from: the table's strength variants the kit allows; the home accessories (`homeVariants`: bridges,
wall sit, clamshell, side leg raise, band walk and pull-apart, knee and incline push-ups, lateral raise, curl,
triceps extension, plank, dead bug, bird dog, superman, Russian twist, bicycle crunch); with `Equipment.gym`, its 17
lifts (`needs: {gym}`; a gym does not imply the home kit); and every timed move (`timedMoves`) except the bike, rower
and elliptical when they are not the person's own activity. Timed moves are cardio (the activities, swimming,
skipping, and jumping jacks, high knees, mountain climbers and burpees) or mobility (breathing and the warm-up,
mobility and stretching moves). Each item has a name, a figure, a one-line cue and two to four how-to lines; a
strength item also has its default range and rest, `needs`, and a `LoadKind` when weighted. The fullest menu holds 100
items, under the server's 120. The table never serves the home accessories. Its strength warm-ups and "Breathe and
stretch" are sequences of moves; its cardio warm-ups stay one step of the activity at an easy pace. A coach's
`warm-up`, `mobility` or `stretch` step written without moves is shown as a default sequence (as many moves as fit at
30 s or more, at most 8, scaled to the step); one under 60 s, or so long a move would pass 600 s, keeps one figure.

**Exercise figures** (`lib/train/figures/`). `ExerciseFigure(figure:)` draws a stick figure looping through an
exercise at its own tempo, for each id in `figureIds` (an unknown id draws `generic`). A pose is a set of absolute
segment angles held at one anchor joint, with planted hands or feet solved by two-bone IK (`pose.dart`). Most ids are
side views; a move whose arms work out to the sides (overhead and band press, breathe, stretch) is a front view
(`resolveFront`, `FigureDef.frontView`), both sides at full strength. Each id in `figures.dart` is two to four eased
keyframes or, for gait, cycling, stairs, the elliptical and other rhythmic moves, a function of the loop position,
plus props (floor, bench or sofa, box, stairs, step, wall, door and towel, band and its anchor, a book under the heels,
bar, bike, rower, dumbbells, kettlebell, a barbell's plate end on, seats, pads, cable stations, the leg-press sled,
the assisted pull-up machine, a mat, a rope, a water line) and an optional faint path of one joint. A grip on
something that moves with the body is placed by `_keys(adjust:)`, which re-solves the pose from the first solve's
joints so it never drifts. Every variant draws its own movement and kit: a figure that would show a different
exercise or the wrong weight gets its own id, sharing keyframes with its kin through one builder. Bodyweight, band and
accessory moves are in `figures_home.dart` and warm-up and mobility moves in `figures_warmup.dart` (both parts of
`figures.dart`); poses `Pose` cannot carry (a front view whose pelvis moves, side-lying seen from the front, a
twisting V-sit, a spine bent in two segments, open book seen from above) are keyframed as plain numbers and built
into a `Rig` directly. Held positions breathe on a 4.6 s loop and their working segments glow with each breath out
(`FigureDef.pulse`). Colours come from the theme: the working segments in `ExerciseFigure.accent` (the theme's
`primary` by default) at full strength, the rest of the body in `onSurface` blended toward the surface, far limbs
fainter, props in `outline`. A change of `figure` cross-fades (320 ms, 150 ms under reduce motion), so one widget
steps through a step's moves. With animations disabled or `animate: false` it shows the id's most telling pose.
`ExerciseFigureFrame` paints one frame. `test/train_figures_render_test.dart` pumps every id across its loop and,
given `RENDER_DIR`, writes a contact sheet (light and dark), a four-frame strip per id and `drift.txt` (how far each
hand and foot moves over its loop): look at those after changing a pose, since a wrong pose passes every test.
Every catalogued exercise has a drawing of its own, not `generic` (`test/train_figure_match_test.dart`). A stored step
this build has no entry for (a newer build's id, a retired one) is drawn from its id and name by `figureForExercise`
(`lib/train/figures/figure_match.dart`): ordered word rules, most specific first (a leg swing before a kettlebell swing,
a walking lunge before a walk), with the kit the words name choosing the variant (a dumbbell or kettlebell goblet
squat). Nothing matched leaves the figure null, as before. The server refuses an off-menu id in an action, so the coach's
live plans never reach it; read by id and name alone, every catalogued item but `step-up` gets its own drawing back.

**A session's steps** (`lib/train/model.dart`, `lib/train/coach/session_spec.dart`). A `Block` may carry `kg` (a
strength step's planned load of one implement), `bounds` and `moves` (`BlockMove`: 2 to 8 mobility or cardio moves of
10 to 600 s adding up to a timed step's seconds, each with its name, figure, length and cue; never a step of its own,
so set and step indexes keep their meaning). A `SessionPlan` may carry `hrStop`. `StepBounds` (`lib/train/bounds.dart`)
holds `hr` (whole percent of the maximum heart rate, 40 to 110), `kg` and `reps` ranges; `hrStop` is 60 to 115 percent.
`checkStep` and `checkSession` refuse in the server's order, with `load` (a `kg` the kit cannot make, the outcome
naming the two nearest), `moves` or `bounds`. Sessions run to 240 minutes, a cardio step to 14400 s, any other to
7200 s. A dose change's `bounds` replaces only the ranges it names (`StepBounds.over`), so a load range alone keeps the
rep and heart-rate ranges. A swap drops the step's cue, load and load range and keeps its heart and rep ranges; a new length rescales a
sequence's moves, and if any would leave 10 to 600 s the step becomes one move.

**Bounds** (`lib/train/bounds.dart`, `bounds_watch.dart`, `test/train_bounds_test.dart`). Every step of a session
under way is held to the coach's bounds, else `defaultBounds` for its `StepKind` (`stepKind` reads the session's kind,
the step's place and its target): a step with a heart-rate target is held to it; other cardio to its kind's row
(warm-up 50 to 70 %, easy 57 to 70, steady 64 to 76, tempo 77 to 87, interval work 80 to 95, recovery at most 70,
cool-down at most 65); breathing, mobility and stretching to the row's high end in a warm-up or cool-down and nothing in
the main part; a strength step to 2 reps either side of its range and 10 % either side of a planned load, with no
heart-rate range. The stop ceiling is the coach's `hrStop`, else 105 % (`stopBpmOf`). Two intake answers, read through
`boundsAnswers`, change the defaults: pregnant removes the heart-rate ranges and stops at 90 %; a medicine that holds
the heart rate down removes them and sets no default stop. Percentages become bpm at the edges (`liveBounds`,
`bpmOfPct`) with the maximum Train uses for every target. `BoundsWatch` is the pure judge. Readings pass `HeartGate`
first (a jump over 30 bpm within 5 s is dropped; out-of-order readings too). A range is not judged in a step's first
30 s (60 s for the top of interval work) and breaks once every reading has stayed outside it for the kind's window
(warm-up and easy 90 s, steady and tempo 60, interval work 20, recovery 30, cool-down 120, a coach's range on a
strength step 60 across its sets and rests), on at least 3 readings with no gap over 20 s, reported as the stretch's
mean, once per step and kind. A load or rep count breaks when its set is confirmed (load judged before reps; one
breach a set). The stop breaks after 20 s at or over the ceiling, whatever the step, and again only once a reading is
10 bpm under; the Watch checks the same ceiling and its report (`watchStop`) is the same stop, counted once. Nothing is
judged while paused.

**Session engine** (`lib/train/player/session_engine.dart`, `session_run.dart`, `breach_flow.dart`,
`test/train_session_engine_test.dart`). `SessionEngine` is one session with no screen: a `SessionRun`, the
`BoundsWatch`, a `HeartLog` and the breach under way. A page forwards taps, a tick a few times a second and what the
Watch says (`attach`), and draws what it reads there. `playerSteps` flattens the plan (warm-up, each group's rounds,
each strength block as its sets with a rest after each but the session's last, cool-down); `SessionRun` keeps every
countdown as a wall-clock end time from an injected clock, so a tick after the screen locks catches up. It keeps each
strength set as a draft (`draft`: what was entered, else today's last set of the step, else last time's from
`lastSetsOf`, else the plan), stepped through the kit's loads (`loadAfter`), confirmed by `confirm` and editable or
struck afterwards; holds record their seconds. `timeline` is a `StepMark` per step or rest entered, in wall-clock
seconds since Start, pauses included; past 80 marks it drops rests and collapses repeats. `engine.log` (a `RunLog`)
and `loggedRun` make the `SessionLog`: outcome, results (the first 24 sets; the coach is sent the last 24), breaches,
`startedAt` and the timeline. `servedInPlayer` gives the log the session as it ended. **The last step runs on**
(`SessionRun.runsOn`, every kind but a snack): when the session's last step is timed, its planned end does not end
the session; the run goes to `PlayerPhase.over`, counting `overBy` (pauses left out) until the person finishes, by
Finish, Next, Done on the wrist or End, each of which ends it as done with `_finishedAt` then. Earlier steps, rests
and intervals still move on by the clock, so a locked phone never stalls mid-session. Nothing caps the time over. The
Watch's saved workout holds the real length, which a session's detail and Progress read first; the log's `loggedAt`
less `startedAt` matches it when the phone finishes the session, and runs late when an end from the wrist reaches a
suspended phone late. A hold left over time keeps its real seconds (at most 3600).

**A breach** (`BreachFlow`, `BreachBook`). A breach holds the run (`SessionRun.hold`, which Resume cannot lift) and
opens one panel at a time; a second breach while one is open is dropped (it can break again), except a stop the Watch
reports, which waits its turn. A breach on the session's very last set gets no panel and no record. A load or rep
count first offers 8 s of "Wrong number? Fix it" (fixed, it was never a breach, and the corrected set is judged again
when the session moves on). Then the coach is asked on a `breach` turn, with 30 s to answer (`coachBreachTimeout`);
the engine is that turn's `LiveTurn`, so the reply's `decide` and changes reach the run. The device answers itself,
with one of three lines (`NoCoach`), when the coach cannot be called or does not answer in time, is not sent the heart
rate for a heart-rate breach, or has answered six this session (`maxBreachAsks`). Its answers: above the range, a 60 s
rest, and the second time the cool-down; over the stop ceiling, the cool-down, and the second time the end; anything
else carries on, each with its own one-line reason. The coach's seven verdicts are operations on the run: carry on
(`release`, with `BoundsWatch.loosen` moving the broken bound to what was measured, for this session only), rest (a
countdown, then on), ease and push (the reply's changes to what is ahead, then on; with no change, as carry on), skip
(`skipExercise`, in every remaining round), cooldown (`toCooldown`: the outcome becomes partial; with no cool-down
ahead it ends the session, already in it it carries on) and end (`endEarly`, "Ended early", not resumable). The
ceiling itself never moves, and carry on or push over it is refused; ease with no change resumes. A reply landing
after the device answered is refused as `late`. Each answered breach is a `BreachRecord` for the log; the person
ending the session from a panel records `end` by `device` when nothing was decided yet.

**The breach panel** (`lib/train/player/breach_overlay.dart`, parts in `breach_cards.dart`;
`test/train_breach_overlay_test.dart`, renders from real flows in `test/train_breach_render_test.dart`). While
`engine.breach` is set the player lays `BreachOverlay` over its whole page. It draws `flow.panel` afresh on each
build, and on its own ticker while a countdown runs (once a second under reduce motion); the flow notifies only of
changes it did not make itself, so the player rebuilds after the panel's own buttons. The ground is the wash of the
zone the heart rate is in (`BreachPanel.zone`, from the flow's `hrMax`), the work phase's for a load or a rep count,
paper while a set waits on "Wrong number? Fix it", the rest's while a rest counts down, and the error tint once a
stop has ended the session. The measured value is a `TrainNumeral` over a `TrainRangeBar` with the stop ceiling (the
ceiling alone for a stop, which carries no step range), heard as one sentence. A card says who decided (the coach, or
"The app's call" with `noCoach.words`), the decision in words, the reason, the coach's message, whether it changed
the steps ahead, and what a cool-down means from here. There is exactly one main button, in the hue of what it starts
(flare to go on, dusk for the cool-down, ink to end), and a quiet "End session" (`onEnd`), absent when the main
button itself ends the session or once it has ended. Stages cross-fade over `stepChange`. The reading is announced as
the panel opens and each new stage as it arrives, never the countdown; focus moves into the panel and nothing beneath
it can be touched or heard. Once the flow is over the panel fades out and lets touches through until the player
removes it.

**The player** (`lib/train/player/`: `session_player.dart`, `player_views.dart`, `player_frame.dart`,
`player_pulse.dart`, `player_words.dart`; `test/train_player_test.dart`, renders in `test/train_render_test.dart`)
opens from the session preview's Start; home's `start` only opens it. `SessionPlayerPage` owns one `SessionEngine`
for its lifetime, built from the profile's maximum heart rate, the kit's loads, last time's sets (`lastSetsOf`),
pounds, the intake's two bounds answers (`boundsAnswers`) and the coach's turn. A 200 ms ticker calls `engine.tick()`
and rebuilds while a running step's ring and strip, the live heart chart or a breach move; otherwise (a set waiting
for Done, the lead-in, a pause) only when the tick's snapshot changes, about once a second; the page keeps no session state beyond what is animating. `PlayerViews` turns the engine's moment into
a `PlayerView` (ring, body, actions) and `PlayerFrame` lays it out, ring left and controls right from wide; past 1.3
times the text on a phone a set's ring shrinks to bring its load and reps up the screen. A set's load steps through
the loads the kit makes (`PlayerLoadStepper`, a 9-value window), opening at the coach's figure, else last time's
snapped to the kit, else none. Effects (sound, haptics, step notifications) fire from the difference between two
ticks' snapshots, so a step changed by the Watch or the coach sounds the same as one changed by a tap. Start asks
`LiveWorkout.start` with the engine's stop ceiling and attaches the engine; with no Watch, or a start that fails,
the session runs the same and one quiet line under the ring says why heart rate is not live (`WatchLink`; a failed
start says its `LiveStartProblem` in words, `player_pulse.dart`), and "Starting on your Watch…" while the workout has
not yet come back. After a failed start, a workout for the session that comes up on the Watch later (late, or begun
again on the wrist) is followed from then (`_followLate`). A single
timed step with a heart target shows the live rate, its zone and range over the session's graph shaded by step
(`PlayerHeartCard`); other steps keep the small pulse bar. While `engine.breach` is set `BreachOverlay` covers the
page, with the session's name and held clock, and the page takes no pointer or semantics; the panel's "End session"
asks the player's one leave question (Keep going, End and save, Discard). At the end the page writes the log itself
(`loggedRun` over `engine.log`, one id across retries, journalled through `rejectedWritesProvider`), closes the
engine saving the workout, and replaces its route with the debrief on that log. A discard writes nothing and
discards the workout; a session ended early with no set kept and under a minute gone (`worthSaving`) is discarded.

**Race last time** (Preview, `lib/train/ghost/`, off by default: `ghostPreviewProvider`, key `preview.ghost`, one row in
`previewSettingsRows`). When on, the player picks the latest log begun in the player of a session with the same title
(or `sessionKey`), however recent a run of the same shape; failing that, the latest of the same kind and player-step count
(`lastRunOf`, Jack, 2026-12-16). `GhostMatch` records which rule picked it and the chip's sheet says so. It reads its Health workout once through `sessionWorkoutHeartProvider`,
held in memory for the page. `GhostTrack` keys each `StepMark` by (step, rest, nth time it began), so repeated rounds and
skips line up step by step; each stretch of last time's heart rate starts where this run's did and is cut where this
run's ended. The live chart draws it dashed in `muted`; `GhostChip` under the heart card gives "now, last time" (only with
a live rate and a reading of last time within 15 s) and the pace at the current step's start; it fades in (150 ms under
reduce motion). Nothing new is stored or
sent. Unit test: `test/ghost_track_test.dart`; renders: `test/ghost_frames_render_test.dart`.

**A workout started on the wrist** (`lib/train/player/player_follow.dart`). `watchStartedProvider` listens to the
Watch's start command and state alongside `upcomingSessionsProvider` and yields the session and its start time.
`MyApp` (`lib/main.dart`) listens to it and calls `openWatchStarted`, which pushes the player with `watchStart`
unless one is already open; the player starts its engine as of that moment, attaches, and ticks forward to now. The
provider's first value is null and it looks again in a microtask, so a workout already running at launch arrives as
a change.

**The player outside the app** (iPhone, iOS 17+ for the Live Activity; `lib/train/player/player_cues.dart`,
`PlayerCues` in `WorkoutChannel.swift`, `ios/PenchantWidgets/TrainCues.swift` and `TrainWidgets.swift`;
`test/train_cues_test.dart`). From the run, `sessionCue` (pure) gives the step's name (or "Rest"), its label (round,
set, side; "Get ready" in a lead-in, "Paused"), the next line, and the countdown as a wall-clock `from` and `ends`, or
the seconds left while paused. The Live Activity draws it with the system's timer text, so it ticks with no update;
past its stale date it shows the cue's `over` line ("Now: Squat, set 2 of 3 · open Penchant", or "Session done"),
since a suspended app cannot advance it. A last step that runs on carries `runsOn` from before its end, so a
suspended app still shows it right: the timer counts down to the planned end and then up past it, under "Over time"
and "finish in Penchant when you stop"; once over, the cue's `ends` is `overSince`. In the background, unless a Watch following the session taps its steps (`WatchLink.live` with
Watch taps on: those alerts would only reach the locked iPhone's Watch, which holds them, below), the player sets an
alert, with sound while Sounds is on, for each step change
the clock alone will make in the next 15 minutes (`stepAlerts` over `SessionRun.changesAhead`, stopping at a set,
which waits for Done, and none while paused; the last step's end, when it runs on, alerts "Time’s up: keep going"
rather than "Session done"), at most 12, scheduled natively under identifiers 7000 to 7011 (7000 to
7099 kept for them), cancelled on return, on closing the player and at launch. A last step that runs on also gets
one "Still going?" alert ("Finish in Penchant when you stop") 30 minutes past its planned end (`stillGoingAt`, sent
by `PlayerCues.stillGoing` whenever it moves, set from before the end since the app may be suspended then), under
identifier 7100, apart from the step alerts so a return to the app keeps it; a pause cancels it and resuming sets it
again. It goes when the session finishes or ends from the phone, the Watch or the Live Activity, on closing the
player and at launch; a tap opens the app on the player. Snacks never run on, so never get it, and the session never
ends by itself. `liveCue` is what the Watch shows, move
by move inside a timed step. On iOS the Watch channel's `keepAwake` holds the screen on, and `chime` sounds a lead-in's
end and the last three seconds of a countdown, only while Sounds is on (`player_effects.dart`); a broken bound sounds
regardless. Exercise names and counts only; the player asks for no permission of its own.

**Step cues** (Jack, 2026-12-13; `player_cues.dart`, `player_effects.dart`, `lib/train/settings/session_cues.dart`,
`StepSounds` in `WorkoutChannel.swift`, `TrainTaps` and `TrainWorkout.feel` in `TrainWorkout.swift`, `TrainCue.shown` in
`TrainModel.swift`; `test/train_cues_test.dart`, `tools/watch-model.test.sh`). Each step is known by an id,
`liveStepId` ("12.0", a move "12.2"), and has two lines of words (`spokenStep`): before it, "Brisk walk next, 10
minutes", "Goblet squat next, set 1 of 3, 8 to 12 reps", "Rest next, 90 seconds"; as it begins, "Brisk walk", "Goblet
squat, set 1 of 3", "Rest, 90 seconds"; "Nearly done" before the session's end and "Session done" at it. Three cues,
each a switch under Settings > Training > During a session, kept in this device's preferences (`train.cues.*`, the native
side reads its copy, so a launch in the background knows them): *Watch taps* (on), three rising `directionUp` taps
0.35 s apart (`TrainTaps.stepGap`) as a step begins and two light `click`s 5 s before a timed step of 15 s or more ends
(`stepWarnBefore`, `stepWarnMinimum`; `TrainTaps` keeps the same two numbers), a pattern no system alert uses (they
use `notification`) and under a second, since a haptic pauses the heart-rate sensor; the end of the session keeps its
own tap. *Sounds* (on), a chime made in code, two rising notes as a step begins and one soft one before it ends, and
the step alerts' sound. *Spoken cues* (on), the words, spoken only while headphones (wired, Bluetooth or AirPods) are
the route unless *Speak without headphones* (off) allows the speaker. `StepSounds` plays both through one `.playback`
session in the `voicePrompt` mode with `duckOthers` and `interruptSpokenAudioAndMixWithOthers`, given back with
`notifyOthersOnDeactivation` a moment after the last sound, so music and podcasts dip and carry on; the playback
category ignores the Ring/Silent switch (the Sounds switch is the control) and follows the route to AirPods, which
`AudioServicesPlaySystemSound` never reaches. While the coach's talk holds the session for its microphone it is left
as it is. Each step's word (`now` or `soon`) sounds once whichever asks first: the player (`_stepSounds`, from
`liveCue`, at each step and 5 s before a timed one ends) or the Watch's marks. Runner has the `audio` background mode
for this; a mark arriving in the background starts the sound there.

Who is awake at a step's boundary decides who cues it. The phone player in front: the player, and the Watch if one
follows. The iPhone locked in a pocket with the session on the Watch: the watch app, which runs under its workout
session, keeps the steps itself (each cue carries the steps the clock alone will move through, `liveAhead`, up to 24,
ending at the next set, which waits for Done), taps the wrist, and sends a mark (`LiveMessage` `m`, with the step and
`soon` or `now`) over the mirror and as a WatchConnectivity message, which wakes the iPhone app in the background;
the iPhone finds the words in the last cue it sent (`TrainCue.words`) and `StepSounds` sounds them. The iPhone locked
with no Watch: nothing of the app runs, so the step alerts sound, and no words are spoken. The Watch's notification
delegate keeps the iPhone's step alerts (thread `train-player`) quiet while its own taps cue the steps, and shows
every other notification over the workout.

**Coach in a session** (`lib/train/player/live_coach.dart`, `player_coach_sheet.dart`,
`test/train_player_coach_test.dart`). Where the coach can answer, a sheet over the session holds this session's part
of the chat, Talk on at once where the device can listen, quick replies ("Too heavy", "Too easy", "Add a set",
"Something hurts") and a composer; the timers run on under it. Each turn's `TurnAsk.live` is the running session
(`LiveTurn`, which `SessionEngine` implements): the request carries `live` (the session as served, the step, the
confirmed sets, the heart rate while Health is shared at words 4 or later, and a breach under way), and
`swap_exercise` or `adjust_dose` naming its ref, `end_session`, or a `decide` go to the run instead of the coach's
state. A change touches only the steps ahead: `editLive` rebuilds the changed blocks with `blockForStep`, and
`SessionRun.revise` keeps the steps done and maps the person's place by part, round, slot, set and side. The ref is
today's session with the served key, or `<today>/99` when readiness changed it since.

**Live workout** (iPhone and Apple Watch, iOS and watchOS 17+; `ios/PenchantWatch/TrainWorkout.swift`,
`ios/Runner/LiveWorkoutChannel.swift`, `lib/train/live/`). A session can run as a workout on the Watch, started from
either device, each following the other. The watch app owns it: `TrainWorkout` runs an `HKWorkoutSession` and its live
builder (strength as traditional strength training indoors; elliptical, rowing and stairs indoors; other cardio with
location unknown), and saves the workout to Health with the brand name Penchant and the session's id
(`PenchantSession`) in its metadata. It mirrors the session to the iPhone only once prepared, and the iPhone's
`LiveMirror` holds it from `workoutSessionMirroringStartHandler`, set in `didFinishLaunching` because the system
launches the app for a start at the wrist. Every message is small JSON (`LiveMessage`,
`ios/PenchantWatch/TrainModel.swift`; Dart's side `live_wire.dart`; `test/train_live_fixture.json` is read by both
sides' tests) sent with `sendToRemoteWorkoutSession` and never waited on (a cue also goes as a WatchConnectivity
message while the watch is reachable, and the watch keeps the newer of the two by `n`, milliseconds since the epoch
and so an `Int64`: a plain `Int` is 32 bits on watches that run the arm64_32 slice, where such a cue failed to
decode; while the mirror is down the watch's state goes the same way, so a start that gave up waiting for the mirror
(`askedFor`) is taken up again and Dart keeps sending cues): the watch sends heart rate and active energy
at most every 3 s, each stamped with the session, its state and its start, so a lost message costs nothing; the iPhone
sends the step to show (`TrainCue`) and may pause, resume or end. The link returns with a new session object each
time, so the iPhone sends its begin and last cue again, and what the watch said while no Flutter engine listened is
held natively (720 readings) and replayed when Dart attaches. Pause and resume are not replayed after a drop. The
watch checks the stop ceiling itself (`StopCeiling`: 20 s at or over it on at least 3 readings with no gap over 20 s,
re-armed 10 bpm under, not while paused), fills its screen with a stop, haptics included, and tells the iPhone; it
never ends the workout by itself. The face shows the step (`TrainFace.shown`: the cue, or past its end with no newer
word the step the clock has moved on to through its steps ahead, "Get ready" through a lead-in), a large countdown to
the next step or the set of sets, "Next" and the next step's name, and the heart rate against the step's range (a step
the watch moved on to alone has none until the iPhone sends it); the session's own clock shows only before any cue.
A pause holds the step shown with its seconds left (`freeze`), and a resume counts on from there (`thaw`), so the watch
never moves through steps not reached while the iPhone sleeps.
The last step sent has no `next`: past its end, unless more steps follow than were sent, the watch shows "Over time", counts
up from it and offers Done (`overTime` in `TrainViews.swift`), and the iPhone's over-time cue (no countdown, label
"Over time") gives the session's clock and the same Done, which finishes the session there. An end is `stopActivity`, then `endCollection` and `finishWorkout` (or
`discardWorkout`: an end at the wrist under 60 s is a mis-tap) once stopped, then the ended message with the summary,
then `end()`; the ended message also goes as a WatchConnectivity user info, so the iPhone learns of an end made out of
its reach. Dart sees all of it as `LiveWorkout` (`live_workout.dart`, `liveWorkoutProvider`, null off iOS,
`unavailable` before iOS 17; `FakeLiveWorkout` for tests), with readings kept in `HeartLog` (`live_heart.dart`: a
reading stands 10 s on screen and is fresh for the coach for 30 s; zones split at 60, 70, 80 and 90 % of maximum).
`liveStopBpmProvider` gives the Watch its ceiling in bpm. The watch's list of today's sessions (`TrainToday`: id,
title, kind, minutes, start, activity, stop ceiling and the maximum heart rate; at most 6, 4096 bytes, snacks left
out) rides in the WatchConnectivity application context under the key `train`, beside the habits' `context`, whose
version stays 1; `TrainWatch` publishes it when the coming sessions change and after local midnight. Both apps ask to
share workouts and read heart rate and active energy at the first start from Train, never at launch, and only while
`statusForAuthorizationRequest` says `shouldRequest` for that set: a set apart from Insights' reads, so one more
Health sheet the first time (watchOS 6 and later show the watch's on the watch, so the iPhone needs no
`handleAuthorizationForExtension`), and none after. Insights' own sheet (`askHealthAgainOnce`, when
`healthReadTypesVersion` rises) never opens over a session under way. The Watch page reads the share answer without asking (`accessAnswer`), so its Allow button shows only while workouts were never answered or were refused.
A start from the iPhone never hangs and always says why it failed (`LiveStartProblem`, the names crossing the channel
as they are). Dart asks Health first (`requestAccess`, untimed: the sheet is the person's to read), then calls
`start`. Natively one pending start holds Dart's result, answered once (`answer`). A 25 s deadline (`answerWait`) is
armed before `authorised()` and `startWatchApp`: the latter's completion is reported (Apple's forum, not its docs)
never to come with the watch off or out of reach. Whichever comes first settles it: launched is true, then the 30 s
wait for the mirror (`startWait`); otherwise `phoneHealth`, `notLaunched` or `noAnswer`, with `gaveUp(why)` sending
Dart `{"t": "fail", "why": …}`. Dart's own `.timeout` (30 s, `liveStartTimeout`) covers a native side that never
answers and ends the native wait. On the watch, `begin()`'s Health-refused and failed exits send a `LiveMessage` of
kind `f` (`why`: `health` or `failed`) by WatchConnectivity under `trainFailed` (a message while reachable, else a
user info) for a start the iPhone asked for. The iPhone takes it only while that start is waiting and the word is under
2 minutes old, as `watchHealth` or `watchFailed`; its id is not compared, since the watch only guesses it from today's
list. Either app from before this drops the other's new key, and an old
watch app's failure ends at the deadline as `noAnswer`. The watch reports no OS version. Every watch target's
deployment target is watchOS 10.0, the documented floor of mirroring and WorkoutKit, so an installed watch app is
never too old for either.
`tools/watch-model.test.sh` covers Train's model too (not run by CI). None of it is yet proven on a device.

**After a session** (`DebriefPage(logId:, celebrate:)`, `lib/train/debrief/`, `test/train_debrief_test.dart`). One
route in three parts over one saved log, read from `everySessionLogProvider`. *Done* is celebrated once per log and
launch (`DebriefAsks.takeCelebration`): the ring closes, a `TrainBurst` runs, the figures count up, and average and
peak heart rate join when `debriefVitalsProvider` finds them (the log's own heart, else the Watch's summary, else
Health, looked for again over 25 s; shown, never written). Bests come from `sessionBests`, a pure comparison with
earlier logs that never counts a first go at an exercise; medals from `medalsOf`. As the celebration starts the page
stores the session's medals without a coach turn (`ProactiveCoach.open(turn: false)`) and shows each award once the
burst lands. A partial log gets a part-closed ring and one neutral line. *Feedback* is six optional questions (the
whole session, enjoyment, each exercise, where it hurt, what got in the way, next time) and a free line of 300
characters, saved with the note in one `updateSessionLog` of `log.withFeedback(f).withNote(n)` made from the latest
copy, so a heart summary written meanwhile is kept. *Debrief* is the `afterSession` turn: `DebriefAsks.afterFeedback`
asks once, once the answers are saved or the page is left, while the coach runs the plan, the coach can be called,
the log is within the request's days and no coach message is newer than the log; first it waits up to 8 s for the
answers to reach `sessionLogsProvider`, so the request carries them. Otherwise the page offers "Ask for your
debrief". The reply is `debriefOf(log, messages)`: the first coach message after the log from an `afterSession`
turn, else the first after it the coach opened itself. Its applied plan changes show as was-and-now rows from
`ActionOutcome.what`, `was` and `now`, and "Undo these changes" undoes them newest first (`undoOrder`). Today reads
`debriefWant`: feedback while a log is under `debriefFreshFor` (48 hours) old, nothing was said and the coach has not
written since (once it has, it has looked at the session, and the row goes; `wantsFeedback`, which holds back the
coach's own turns, reads the same), a debrief while something was said and the coach has not answered since.

**Movement snacks** (`SessionLog.isSnack`: key `snack` or `snack-…`). Log > Workout plays a snack in the player
with no Watch (Plan only mentions them). Its log has no `ref` and no snapshot, so nothing may take it for the day's session: the player closes
on it with a line instead of the debrief; it asks no feedback, debrief or next-morning check and starts no
`afterSession` turn; standing, medals, the week's counts and the outside-workout match leave it out (`logFacts`,
`logTimes`); its title comes from `planForKey`. The coach is not sent it (`logs` leaves it out): the server names a
ref-less log by its day, renders no kind and takes a day's last listed log as the session just done, so a snack
would read as the day's session. Progress still lists it.

**Structured feedback** (`SessionFeedback`, `lib/train/feedback.dart`; sealed log key `fb` with one-letter keys and
enum names): `enjoy` 1 to 5; `load` easy, right or hard; up to 12 `[step, feel]` pairs (easy, right, hard, pain); up
to 6 pain areas of 10; up to 6 blockers of 10; `next` more, same or less. The request sends it as `logs[].feedback`
with long keys. It cannot record "nothing hurt" as an answer, nor be cleared once given.

**Progress** (`ProgressPlace`, `lib/train/progress/`, arithmetic pure in `progress_data.dart`,
`test/train_progress_test.dart`). Standing (`rewardsViewProvider`'s stats, read only), totals (sessions, hours, and
distance once Health gives a kilometre), trends, medals and history. `totals` counts a session done or partly done,
with its minutes as it went (Health's, else the planned). `progressTrends` gives sessions and minutes per whole week
since the first log, this week left out, up to 8 weeks, once two whole weeks exist, and for the 3 loaded exercises logged in
most sessions (`liftSessions`, each needing two) up to 12 sessions: the line is each session's strength estimate, the
figure its top load, the words the change in top load or, when it has not moved (fixed dumbbells), in the reps done at
it. `historyWeeks` lists every log, plus
the ledger's sessions owed, excused or written off and never logged, newest first under their Monday's week; history
reads `everySessionLogProvider` once and lays out 4 more weeks (`ProgressPlace.weeksAtATime`) as the scroll nears its
end. The standing and medals cards open the record, `RewardsPage` (`/train/record`): the standing chart and its rule
(`standingRuleWords`, worded from the ledger's constants), streaks, the block, the medal cabinet, commendations,
verdicts and settled commitments. Owed sessions and making one up belong to Today. The Weight card opens the weight
page (Weigh-ins).

*Every lift* (`LiftsPage`, `/train/progress/lifts`, `lifts_page.dart`, opened from the "All n lifts" card under the
trends, which shows whenever any lift is logged, trend or not). `liftList`: every exercise in `liftSessions`, the one
done most recently first, each with its latest best set, its sessions and its line in small, opening its page. A lift
is a step whose menu id is a strength item in any kit (`isLiftVariant`; a withdrawn id counts when its sets have reps,
and takes the name its snapshot kept); two of one name are told apart by kit. Each lift has one `LiftMeasure` over its
whole history, so a line never mixes units: `load` (the estimate below) once any set has a load and reps, and then
only such sets count; else `reps`, the most reps in a set (the player records no load on a bodyweight step, so there
is no added load to read, and a harder version is another menu id with its own page); else `hold`, the longest hold in
seconds. Logs kept without a snapshot have no step names and are left out.

*A lift's page* (`LiftPage`, `/train/progress/lift`, `lift_page.dart`, opened from a load trend or the list; renders in
`test/train_lift_render_test.dart`). 3 months, 6 months, 1 year or all: each session's estimate as a dot against real
time, a line through them, the best set ringed (the first session that reached the range's highest estimate), the
latest estimate as the figure (with no load, the most reps or the longest hold, and the note says what that is),
`liftSummary`'s change in words, and every session of the exercise newest first (12, then
all), each opening its detail. The estimate is Epley's (`estimatedMax`: kg × (1 + reps ÷ 30)) on the session's best
set, read at every rep count; around 8 to 12 reps it is about 2 % of the one-rep max a rep, as
`docs/fitness/evidence.md` has it. Past about 15 reps it overstates a true one-rep max, and the page says so, but it
stays read: the programme's light-dumbbell ranges run to 20, and at a fixed load the line must keep rising with the reps,
so every session with a loaded set has a dot and the Progress trend plots the same figure. Shown to the half kilogram or the whole pound (`estimateNumber`). A range
change crossfades the chart, since another range has other points. Nothing is stored: it is all worked out from the logs.

**A session's detail** (`SessionDetailPage(logId)`). It watches `sessionLogByIdProvider` and, on iOS,
`sessionWorkoutHeartProvider`, which matches the log to a Health workout (`matchWorkout`, taking the one Penchant's
watch app saved for that session before any other on the day) and reads its series in 10-second buckets
(`WorkoutHeartSource.series`); nothing read is stored. `sessionGraph` (`session_chart.dart`) puts the series and the
log's timeline on one clock: the origin is the earlier of the workout's start and `startedAt`, each mark runs to the
next, and a rest carries no range. A log without a timeline draws unshaded and says why; a log without Health data
says which of four reasons applies (`HeartMissing`) and still shows the stored `SessionHeart` figures. The session's
length is Health's workout, else the timeline's span, else the stored heart minutes, else the plan's. A heart-rate
breach is placed on the line only where a reading within 3 bpm of its recorded value lies in its step's spans
(`markOf`); the stop line is the session's authored ceiling (`authoredStopBpm`). Sets are corrected through
`SetFixSheet` (plain values in and out); the page applies the answer with `withSetFixed`, checks `fitsSealedLog` and
writes `SessionLog.withResults` through `updateSessionLog`; "I didn't do this set" removes it. Timed steps are
read-only. The coach's debrief is `debriefOf`; Delete asks in a dialog.

**The heart-rate chart** (`TrainHeartChart`, `lib/train/ui/train_heart_chart.dart`, imported directly, not through
the kit's barrel). It takes readings as seconds and beats, spans as start, end, phase and an optional range, marks,
and a stop line, and knows nothing of logs or Health. Zones come from `trainZoneOf` over the maximum. Readings more
than `gap` apart are separate runs (`heartRuns`: 15 s by default, 1.5 buckets for Health's series), and
`heartZoneMinutes` counts a reading for the time until the next. The whole-session form has axes, a key, a touch
cursor and a peak label (the bucket holding the workout's highest reading shows that reading, so tile, label and
`SessionHeart.maxBpm` agree); `.live` is the compact form for the player. Both draw in once over
`TrainMotion.graphDraw`, are whole at once under reduce motion, and are one semantics node saying `heartSummary`.

**Heart rate against target** (`lib/train/session_heart.dart`, `test/train_session_heart_test.dart`; Jack's call
2026-12-08). For a session that happened, other than a snack, the device finds the Health workout that started on its
planned day, no later than 30 minutes after the log was saved, nearest the plan's length (`workouts` in
`HealthChannel.swift`, which also finds the Watch's workouts), reads its heart rate minute by minute
(`heartRateSeries`) and counts each minute's mean against the target of the step its middle
falls in, timing the plan from the workout's start up to its first untimed step. `SessionHeart` (minutes, mean and
peak bpm, minutes below, in and above) is stored on the sealed log under `hr` with one-letter keys (`fitsSealedLog`
skips one that would not fit). `SessionHeartFill` (kept alive by `MyApp`, iOS only, only while the journal key exists)
fills logs of the last 2 days that have none, retrying after 10 minutes when the logs, the profile or the Watch's
finished set change.

**Standing, misses and medals** (`lib/train/rewards/`, `lib/train/coach/rewards.dart`, `test/train_ledger_test.dart`,
`test/train_rewards_render_test.dart`; the rules are in `docs/fitness/coach-contract.md`). `ledger_engine.dart` is
pure: it closes days into the coach's ledger, reads each entry's status from the logs (never the current plan), and
derives owed sessions, streaks, standing (replayed in day order, clamped 0 to 1000) and the medals due. What a miss
costs comes from the intake (`missCostFor`): `style.skip` "Make me owe it" is full, "Let it go, and help me get back
to it" is none, then a yes to `push.noExcuses` or excuses called out (`style.excuses`) is full, and anything else, no
answer included, is light. `closeDays` (and a coach's `skip_session`) stamps it on each new `LedgerEntry` as `miss`,
so a later answer never re-prices a past miss. Full: −40, owed, and the week's streak breaks. Light: −10, owed, the
streak breaks, and a make-up's +10 wins it back. None: the entry reads missed, costs nothing, is not owed and leaves
its week neither kept nor broken, though it counts in the done share and block medals and a make-up still earns +10.
A broken commitment costs −40 whatever the setting. Medals, commendations, verdicts and the two high-water marks are
never taken away. Distance medals read workout distance from Health on the device (`workoutDistance` in
`HealthChannel.swift`), never sent. Medal glyphs are drawn in `medal_glyph.dart` from theme colours, tiers told apart
by rim shape. Health workouts the plan did not cover, the coach's credits for them and its commitments also score
standing (`outside.dart`).

**Standing widget** (iPhone; `lib/train/rewards/standing_widget.dart`, `TrainStandingWidget` in
`ios/PenchantWidgets/TrainWidgets.swift`). `standingWidgetSyncProvider`, kept alive by `MyApp`, rewrites the App Group
key `train.standing` (through the Watch channel's `standing`) whenever what it holds changes, and removes it when
there is no coach state or on sign-out. The file is unsealed, so it holds only the level's name, the bar, the text to
the next level, the week streak, the owed count and the next session's title, time and minutes. The widget reloads at
each midnight. Not yet seen rendered.

**Coach** (`lib/train/coach/`, `functions/coach_talk.js`, `docs/fitness/coach-contract.md`; Jack, 2026-12-08). The
coach talks in the Coach place and changes the plan by actions the device checks and applies (`apply.dart`), writing
weeks into `coachState`; the table programme serves any week it has not written. Jack's calls: it owns the plan while
"Let the coach run my plan" is on (one switch is the consent for its turns going without a tap); it gives the
go-ahead plainly, with no doctor caveats; it may suggest a purchase only with a cost and the data it rests on; the
intake; rewards, standing, owed sessions and weekly verdicts, where a sting never removes a reward; gym exercises;
distance medals read on the device. Its state (`CoachState`, `coach_state.dart`) is one sealed `coachState/{uid}`
document written in transactions through `CoachStore`; its messages are append-only sealed `coachMessages`. The
state's content version is `coachStateVersion`, 6 (4 added the usuals and unshared habits, 5 `intake.stale`, 6 a saved food's `batch`); from 3, authored steps may carry loads, moves and bounds, a ledger entry
its miss cost, and the state the saved foods and the photo album, which an older build would drop, so an older build shows the state (the coach's plan included) but
never writes it (`CoachState.writable`) until updated. "Start a new journal" deletes `coachState` and `coachMessages`
(`CoachStore.forget`), since a state sealed under the old key refuses every write. The device strips the control and
format characters the server refuses (`coachText` in `turn.dart`) from every text it sends.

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

**A turn** (`talk.dart`, `turn.dart`, `functions/coach_talk.js`). `coachTurnRequest` builds all that is sent, with
`caps: ["train2", "train3", "train4", "train5", "train6", "train7", "train8", "train9", "train10"]` (`requestCaps`): the first lets the server accept the loads, bounds, moves, longer sessions
and `decide`, the second photos and food, the third the meals logged since the coach last spoke, the fourth creatine
(`creatineG`), the fifth weigh-ins and dated answers, the sixth the kitchen and the week's meals (Kitchen and meal plan, below), the seventh buying, the budget and a plan's prices, and in a household turn a household's (below), the eighth children, the ninth a cooked batch (`save_batch`; `coach-food-photos.md`, "A cooked batch"); without one the server refuses what it brings as `needs_update`. Each action is a tool call; the server checks each
statelessly and answers "Accepted" or "Refused: <code> (hint)", so the model fixes it in the same turn, then writes
the message last. Turns triggered by `weekStart`, `verdictDue` or `intakeDone` run on Opus 5.5 at effort medium, the
rest on Sonnet 5.5 at effort low, all with adaptive thinking, at most 5 model calls within 110 s, 90 s with photos (the device
125 s, `coachTalkTimeout`); a message asking for a week of meals runs on Opus within 330 s, 310 s with photos, and the device
waits 365 s (`coach-kitchen.md`, "Models"); the callable allows 360 s, and each call is streamed and cut to what is left
of its turn's budget; a `breach` turn runs on Sonnet with at most 2 model calls in 25 s and the device
waits 30 s. The model reads a brief of the request (`functions/coach/brief.js`) under a short prompt
(`functions/coach/core.md`); the rules and evidence for one area are a guide (`functions/coach/guides/`), which comes with
the turns that need it or is opened with `open_guide`, and `look_up` and `read_evidence` fetch the rest. These reads
happen inside the turn and never reach the device (the contract's "The system prompt" says how to add a guide). The server's `web_search` (at most 3 a turn) is in the request only while the buying guide is open, for `suggest_purchase`, whose `url` must
be one of that turn's results. `notify` sets a notification's words (one line of at most 120 characters with no
digit, link or habit name, `noticeRefusal` on both sides): with `at` a check-in, without it the quiet notice. The
device reads a reply only when the server's reason is `ok`, checks every action again (`checkAction`, with the kit's
loads and the live session) and applies the accepted ones in one transaction. Each applied action's `ActionOutcome`
carries a summary and, for a change to the plan, `what`, `was` and `now` (in the person's units, kept on the device,
never sent); every applied action except a verdict, commendation or `decide` leaves an `UndoRecord` (at most 24),
shown as Undo while it lives (plan changes until midnight, others 7 days) and nothing it made has changed since;
undoing writes the event "Undid: ..." that the coach reads next turn. A purchase line has Copy link.

**Proactive turns** (`lib/train/coach/proactive.dart`, `test/train_proactive_test.dart`). Each visit from Today to Training
or Coach is an open (Food stays calm, as Today does: `TrainPlace.ofTraining`) (`TrainHost`), as is a coach notice's tap; launching into Today is not, so it never sends
anything to the coach or counts as contact with it: on launch, on resume, at midnight and before each turn the person starts `closeDays` only closes days and records Health's new
workouts, so that what is owed is true and the coach sees a workout that synced while the app stayed open, and a medal it finds waits for a place of training. Before a
turn the person starts (`refreshForTurn`) it first waits for a recording already in flight, and the whole wait is at most 5 s, so a hung read never holds a message;
each Health read in a recording gives up after 10 s and each write after 20 s, so none stays in flight. Every recording logs one `coach.open` event (who started it,
Health's rows and Penchant's own among them, workouts newly recorded, written or why not, ms), and the console's `coach workouts` shows the read
(`diagnostics.md`). An open closes the
days since the last open into the ledger and stores new medals and the high-water marks in one `coachState`
transaction, then, only while "Let the coach run my plan" is on, starts one turn with no words from the person for
whatever is due (after a session, the week's start, the Sunday-evening verdict, a finished intake, a check-in whose
time came, or 48 hours quiet), at most 6 a day and 4 triggers a turn. Notices 6050 (quiet) and 6051 to 6053
(check-ins) carry the coach's words or fixed ones, never a figure; a tap opens the Coach place and starts the turn. While any log still wants the
person's answers (`wantsFeedback`) only a tapped turn starts, and none while the debrief's own ask runs; the shell
opens the coach only while its route is in front, so the after-session turn never goes out without the answers.

**Was and now, and words.** What the coach changed is stored on the outcome as three strings in the person's units
(`ActionOutcome.what`, `was`, `now`, made in `lib/train/coach/change.dart` as the action is applied) and drawn by the
kit's `TrainChangeRow` (`lib/train/ui/train_change.dart`) in the chat, the debrief, and a session's detail: the old value struck through, then the new; Undone swaps which is struck. Anything that opens Coach ready
to type calls `coachDraftProvider.request()` and shows the Coach place; the conversation in front takes the draft and
focuses its field, and the debrief leaves through `debriefLeftForProvider`, which the home follows and clears. Loads
are put into words only by `lib/train/loads.dart` (`loadWords`), durations by `durationWords`, a planned session's
time by `sessionWhenWords`, and the coach's weekday and date by `weekdayName` and `dateWords`.

**Household switches** (`TrainingProfile.householdName`, `householdShares`, `householdShareSeen`; sealed profile
fields `householdName`, `householdShareOff`, the switches turned off, and `householdShareSeen`). The three parts a household member's summary
may carry to the other member's phone and from there to their coach: diet and allergies, nutrition targets, cooking
(`HouseholdShare`). All on by default, but a part goes only once `householdShareSeen` reaches `householdShareWords`
(1), the version of the words on "What you share" (`lib/household/ui/share_page.dart`), which the person agrees to at
the end of pairing or by turning a switch in Settings > Household; a wider version is agreed to again before more
goes (`sharesWithHousehold`). The same page sets the name the other member sees. `householdSummaryWriterProvider`
(`lib/household/household_summary_providers.dart`) writes the summary from these alone. With no Train profile the
switches cannot be saved, and nothing is shared.

**Coach switches** (Settings' Coach page, `lib/train/coach/shares.dart`, `coachTurnRequest`,
`test/train_coach_turn_test.dart`; Jack, 2026-12-08). Three switches, each saying exactly what goes before it turns on.
"Let the coach run my plan" (`coachState.runsPlan`, written through `intakeStoreProvider`, which holds offline edits)
lets the coach send its turns unasked; it changes when a request goes, never what it holds. "Share Health with your
coach" (`TrainingProfile.coachSeesHealth`) sends the weekly summary (7-day means of HRV, resting heart rate and sleep
for this week and last, VO2max medians); what else goes depends on the words last agreed to (`coachHealthSeen`): at
`coachHealthSeriesWords` (2) the daily `steps` and `workoutMinutes` for 14 days; at `coachHealthDetailWords` (3) the
last 14 days' workouts (type, start, minutes, distance, average heart rate), each log's `heart` and 12 weekly means of
body mass; at `coachHealthLiveWords` (4) `live.hr` and the value of a heart-rate breach, live or on a log; at
`coachHealthBodyFatWords` (5, `coachHealthWords`, the current words; round 27) a scale's latest body fat as `body.fat`'s
`scale` entry (Weigh-ins). Until the person agrees to the current words, the row and Coach's inbox ask once.
Medal distance never goes. "Share habits with your coach" (`coachState.seesHabits`, the same answer as the intake's
`habits.share`) sends each unarchived, readable habit's name, unit and daily totals for 28 days (`coachHabitShares`),
never notes, tags, triggers, times, urges or check-ins, and never in a notification; under the words that name them
(`habitsWords` 2) it adds Insights' findings on sleep, heart and skipped sessions (`coachFindingsProvider` reads the
kept report and never runs the engine; Health-derived ones need Health too). "Share calendar busy times with your
coach" (`seesCalendar`, iPhone only) sends 14 days of busy spans (`busySpans`). "Share my mood and what drives it"
(`seesMood`, `moodWords`; shown under Settings › Preview › Mood, or while on; `train11`) sends, for each of the last 14 days
with a mood log, its count, mean pleasantness and energy, top three word ids and prompted share (`coachMoodDays`;
coach-contract.md, "What is sent"). `coachTurnRequest` gates every block
on its switch itself. The all-on request is `request` in `functions/coach_talk_fixture.json`, which
`coach_talk.test.js` feeds `validInput`; `UPDATE_COACH_REQUEST=1` rewrites it from the Dart test after a deliberate
change. `set_block` and `record_retest` keep a block and append-only re-test results in `coachState`; the record shows
them.

**The Coach place** (`lib/train/coach/coach_place.dart`, `chat_page.dart`, `chat_words.dart`,
`test/train_coach_render_test.dart`). Under the inbox, the one place the coach speaks at length: `CoachConversation`, newest at the foot, grouped
by local day, 50 messages at a time. Each coach message carries its outcomes as rows in plain words (`outcomeLine`:
the stored summary, what a change replaced and became, Undo while it lives, a purchase's Copy link; a refusal says why through `refusalWords`, a refused
load adds the stored hint, and `needs_update` asks for an update). A `log_habit` that took a tap reads "Matched to
your 23:10 Late nights" with It was another and Undo, while its undo record holds the tap (`one-event.md`). A question from `ask_intake` is answered in its row
when it is a choice or yes or no, otherwise through the intake. From the logs the thread adds, at each log's time, the
person's structured feedback as what they said (`feedbackSentences`) and each breach the device decided itself
(`deviceDecisionLine`); an after-session message links to the log it speaks of (`debriefedLog`). A turn the person
starts lives in `coachTurnProvider`, one for the app, reset for a new person and at local midnight; a failed turn keeps
the words marked "Not sent", with Try again except at the daily limit. Offline, Send is disabled. With no coach
callable (`coachCallProvider` null: no verified email, or an emulator build) the thread ends in a card saying what
talking to the coach sends. Quick replies: "Skipping today", "Too easy", "Too hard" send; "Log a meal" fills the
composer. The prompt's voice is checked by reading `functions/tools/coach-talk-trial.js`'s transcript.

**Photos in the chat** (`lib/train/photos/`, `docs/fitness/coach-food-photos.md`,
`test/train_coach_photos_render_test.dart`, `test/train_coach_photos_test.dart`). `PhotoSource` is the platform's
picker, null where there is none: the camera or the library on iPhone (`ios/Runner/CoachPhotosChannel.swift`; PHPicker
asks for no library access), the open panel, a paste or a drop on the window on the Mac
(`macos/Runner/CoachPhotosChannel.swift`). Both encode through `ios/Runner/CoachPhotoEncoder.swift`, which downsamples
from the source and draws afresh, so no metadata comes along; originals are read one at a time and nothing is written
to disk, the share sheet included (it takes the image from memory). `readPick` refuses anything outside the contract.
The composer holds at most 6 and hides the quick replies meanwhile, since a tap would send without them. Each photo
gets its document id as it is sent, which is how the thread knows the stored message holds a pending one. `CoachPhoto`
decodes at the size shown and `PhotosKept` keeps the last 40 read in memory, dropped on sign-out. A failed read says
"Didn’t load", never "Photo deleted". `deleteCoachPhoto` takes the album entry first, in a transaction that needs a
connection, then the document. Progress opens `BodyPhotosPage`, the album's `body` photos two at a time, once there is
one.

**Talking to the coach** (`lib/train/coach/voice/`, `test/coach_voice_test.dart`; Jack, 2026-12-08). The composer has
a microphone where the device can recognise speech for the person's language on the device
(`coachCanListenProvider`): the live words fill the field and nothing is sent until Send. "Talk" is hands-free:
`CoachVoice` listens, and after 1.5 s with no new words puts what was said through the composer's own Send, so the
coach receives only the transcript, never audio. A coach message that arrives while Talk is on is read aloud with the
best voice installed for the language; it keeps listening while it speaks, and words that are all the reply's own (the
microphone hearing the speaker) do not count, while any other word stops the voice and starts the next message. A
failed turn leaves it idle until Listen. Leaving stops both. On a Mac without an on-device model, Talk reads replies
aloud and the person types. Whether the phone's voice processing keeps the loudspeaker out of the microphone needs a
run on a device; the echo check is the fallback.

**Tell my coach** (iPhone, iOS 17+; `lib/train/coach/siri.dart`, `TellCoachIntent` and `CoachWords` in
`ios/Runner/AppShortcuts.swift`). "Tell my coach in Penchant" (Siri then asks for the words), up to 1000 characters,
opens the app, since the journal key that seals the message is there. Native holds the words in memory until Dart
takes them over `com.screendead.penchant/coach_words`; `pendingCoachWordsProvider` keeps them in memory, dropped on
sign-out or a change of account. Once signed in, past the lock and the key, and with the profile read, `MyApp` opens
`/train/coach` and the conversation sends them as if typed (left in the composer if a turn is running). Without a
verified email it opens Account Settings, without Train set up it opens Train, and in an emulator build it stays put,
each saying nothing was sent. The words are never logged.

**Intake** (`lib/train/coach/intake_bank.dart`, `lib/train/intake/`, `test/train_intake_test.dart`). 112 questions in
15 sections, one section to a full-screen page, every question skippable, each answer saved as given into
`coachState`'s `intake` through `IntakeStore`, and a last page listing every answer with the "Let the coach run my
plan" switch. Routes `/train/intake`, `/train/intake/now` (the 8-week "where you are now" re-ask, and the answers the
coach marked out of date with `mark_stale`, which `intake.stale` keeps until a newer answer or the round's end; the
round fixes what it asks when it opens, and restamps `reaskedAt` only when the 8-week questions were due) and
`/train/answers`. Ids are stable, and answers store the choice text, so the bank only ever adds choices; a question
keeps at most 8 (older builds cut there), wider lists going in sibling questions (`goals.more`, `kit.more`).
`IntakeQuestion.askIf` says whether a question applies, from the answers so far and the age from the profile's birth
year; `askedIn` lists only those (or all with `all: true`), and the page filters against the draft, so answering
`body.sex` shows or hides its neighbours at once. `body.pregnancy`, `body.menopause` and `body.cycle` are never asked
of someone who answered Male; pregnancy only at 55 or under, menopause from 35 and not while pregnant, the cycle not
while pregnant or past the menopause; an unanswered sex hides nothing, and an unknown age asks both. `body.feeding`
(only breast milk, partly, no; re-asked every 8 weeks) and `body.babyMonths` are asked only after "I had a baby in the
last year"; `intakeBabyWeeks` ages the months by the time since they were given. An answer whose
question no longer applies stays on the device, is not sent, and is ignored by the readers (`intakePregnant`,
`intakeOnHrMeds`, `intakeMenopause`, `intakeChoice` and others). What the answers change on the device: weight,
resting heart rate, kit, days and time update the profile; pregnancy and a heart-rate-limiting medicine change the
default bounds; the style answers set what a miss costs; goal, height, meals, way of eating, pregnancy, breastfeeding
and the menopause shape the meal guide. **Suggested answers** (`intake_prefill.dart`, pure; `intake_suggestions_provider.dart`
reads): each time the intake opens it reads Health (weight, height, resting heart rate, steps, sleep, two years of
workouts) and the last 4 weeks of the habit log on the device, whatever the switches, and keeps the result in memory
only. A suggested answer shows filled with its source beneath; Next accepts what a page still shows, and a touched
question drops its suggestion, so nothing is saved or sent unaccepted. The answers page shows the data beside a
factual answer it differs from noticeably (`prefillDisagrees`), or beside one skipped, with Use this.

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

**Food page** (`lib/train/food/ui/`, `/train/food`). The app's Food place (`today-and-trends.md`, The shell), also opened on a day by Today's
line of figures and a rim mark of a meal an older build logged. It has no add button of its own: food is added from the Log button's Food
and the coach (Jack, 2026-12-11, round 27 call 1B). Three views. *Day*
(`food_day.dart` works it out, pure): energy and protein against the guide, the meals (the latest first, each with the
habits it counted as, each opening its one editor, `changeMealFood`, which holds the meal's only delete; figures nobody has said read "your usual", not "estimate"), then each nutrient with the share
of the day's energy whose food gives it; a nutrient nobody gave is named under "Not known" and never shown as 0, and a
figure with an estimate in it starts with `~`. *Trends*: the average is over days with a meal that give the figure, so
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

**When you eat** (`lib/train/food/clock/`; Jack, round 34). Off by default behind Settings > Preview > When you eat; a row on Food's Trends
tab opens it. `eating_clock.dart` (pure) reads only `foodLogProvider`: a meal before 04:00 belongs to the day before, times use circular
statistics (23:30 and 00:30 are an hour apart), the usual first and last meal are medians over the latest 28 days with two meals or more, and
the weekend shift and the change against the 28 days before show only when their 90% bootstrap interval allows it (6 weekend days and 15 weekdays
for the shift). The page lists each day back 100 days as a bar from first to last meal on a 04:00-to-04:00 axis. It is descriptive: no target
window, no fasting language. Nothing is stored or sent, and no rule, index or Health read is involved.

**Kitchen and meal plan** (round 28; `docs/fitness/coach-kitchen.md`, the contract; `lib/train/kitchen/`,
`lib/train/coach/kitchen_apply.dart`, `functions/coach/kitchen.js`, `functions/coach/guides/kitchen.md`). The coach
records the kitchen from photos (`kitchen_set` for a whole fridge, freezer or cupboard, `kitchen_add`) and takes out what
a cooked dish used (`kitchen_use`), so the list stays true without daily photos; `set_meal_plan` writes a Monday-to-Sunday
week of meals built to the meal guide's protein and fat (`MealTargets`, sent as `kitchen.targets`) and an energy figure
the coach states, checked on both sides (`plan_check.dart`, the fixture's train7 cases), never naming a food it was told
they avoid. Each item is a `kitchenItems` document and each week a `mealPlans` document, sealed in the file envelope
and never part of `coachState`, so a household could later share them (the contract's last section). Like weigh-ins,
the writes come back from `applyActions` and are made after the state, settled into the banner; none leaves an undo.
The Food place shows the week's meals (today first; a meal's recipe; "Tell my coach" opens the coach's composer
prefilled, so the coach logs it and takes what it used out of the kitchen; today's meals also carry "I had this", which
logs it and takes its recipe out of the kitchen itself), the kitchen (editing only: rename, amount, place, remove) and a shopping list (`shopping.dart`:
the plan's cooked meals to Sunday less the kitchen, matched by name; a spoonful is never to buy) with Share. Its lines
tick off as bought: a tick adds the line to the kitchen and records what it added, unticking takes that back, and the
ticks are a second sealed field `ticks` on the plan document, written by a plain update so they queue offline, reset by
the plan's `at` (`shopping_ticks.dart`; the contract's "Ticks"). With "Your supermarket" set (the profile's sealed `supermarket`),
each line links to that shop's search for it (`supermarket.dart`, `openLinkProvider`, url_launcher). Seven optional diet questions
(`diet.skill` to `diet.budget`) tell the coach how they cook. Settings > Food's "Buying" and "Weekly food budget" (the
profile's sealed `buying` and `foodBudget`; `food_pages.dart`) reach it as `kitchen.buying` and `kitchen.budget`
(`train8`): from the kitchen alone a plan may use only what the kitchen holds, a budget needs every bought thing priced
and the total within 110 % of it, both checked on both sides; the plan, the meal and the list show the coach's prices as
"est." with the total beside the budget (`cost_line.dart`; `coach-kitchen.md`, "Buying and the budget"). A message asking for a week of meals gets 24000 tokens.
After changing the guide or the tools, run `functions/tools/coach-kitchen-trial.js` (three turns, about $0.50).
The cookbook (`cookbook.dart`, `ui/cookbook_page.dart`; the first row of the Kitchen and the last of the Meals links card, neither counting
its dishes, since a count would open the year-long watch) folds the plans of the
last 52 weeks (`cookbookPlansProvider`, the same query as `mealPlansProvider` with an earlier `since`; a household store
gets an instance of its own so its write `rev`s are not the book's) into one entry per dish: cooked meals on days up to
today, matched by `sameName`, the latest day's recipe kept. Its "last" says today, yesterday, a weekday within the
week, else the date. A household's cooked marks give "Cooked N times, last by you
or the other member"; without marks (any personal plan) it says "Planned", never "Cooked". A recipe shows no prices
(they were for their week); "Cook it again" opens the coach with a draft asking for it in next week's plan. Nothing is
stored; in a household only the household's plans are read, not ones written before joining.
Children (`train9`; `coach-kitchen.md`, "Children"; `children_pages.dart`, `dependent.dart`, `child_food.dart`): each
child the household cooks for is a sealed `dependents` document (a household shelf in a household), sent as
`dependents` by `c<n>` with age in months; set_meal_plan's `children` and `childOnly` give their servings, and both sides
refuse their allergens' words, under-5 foods and unchecked products on any meal they eat, and milk words on a milk-free
parent's meals (`body.dairyFree`). `functions/tools/coach-children-trial.js` is the household-and-child trial.
In a household (`train8`; `coach-kitchen.md`, "The coach in a household") the request's `household` carries the shared
kitchen (`k<n>`) and plans (`s<n>`, each meal's cook, portions and cooked mark), the partner's summary as their switches
allow and the last 48 hours of uses, under `you` and `partner`, never a uid; `kitchen` keeps only this person's targets.
`set_meal_plan` gains `partnerKcal`, `portions` and `cook`, each person's day checked on their own servings; `cooked`
marks a planned meal and takes its uses in one transaction (`lib/household/household_cook.dart`), the second coach
refused as `already_cooked`. Each member's phone keeps its summary (`lib/household/household_summary.dart`,
`householdSummaryWriterProvider`). `functions/tools/coach-household-trial.js` runs one two-person week (about $0.50).
"I had this" (`plan_log.dart`, `ui/had_this.dart`) logs today's planned meal at once through `OneEvent.logAgain`,
offline too, with Undo: one item named after the meal, `serving` unit, the plan's per-serving figures (a leftover's from
its source) times the person's servings (their `portions` entry by uid in a household plan, else 1; none for a meal
they eat none of or only the children eat). Then (Jack, 2026-12-15) it takes the meal's whole recipe out of the kitchen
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
marked. Undo
removes the log and puts back what each item gave (`putBack`: the item as it was when nothing changed it since, else
the amount added, made again when gone), and unmarks the meal while the mark is still this tap's (`uncookInHousehold`
in a household; the summary's uses go too). The row and the meal sheet then read "Had at 13:05", matched by name
against the day's logged meals (the coach's too), and the coach draft says it is logged, and out of the kitchen when
it is marked cooked. The coach's request shows a cooked mark only in a household plan (`cooked: true`); alone, the
draft's words are what tell it. Stills: `test/had_this_render_test.dart`; logic: `test/had_this_kitchen_test.dart`.

**Food spend** (round 29, Jack, 2026-12-13; `lib/train/food/spend/`; storage in `data-model.md`, Food spend). "Log a
shop" (`showShopSheet`) records a food shop's total, typed or read from a photo of the receipt, with an optional shop,
note and day; it is opened from the Food place's Spend tab and from the Log button's Food sheet (no wedge of its own:
the fan holds eight). The receipt is read on the iPhone by the label reader (`labelSourceProvider`, Vision's text
recognition; nothing kept or sent), and `readReceipt` proposes a total only when every line naming one agrees, else
offers each figure to tap; the person saves it. The Spend tab shows this week's total and the four weeks before it,
against `weeklyFoodBudgetProvider`, the Settings > Food budget when it is in the spend's currency, and each shop of those weeks to edit or
delete. The coach is sent the weekly totals only (`spend`, `train7`; `docs/fitness/coach-contract.md`), never a shop,
note or day; stills in `test/food_spend_render_test.dart`.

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

**Notifications** (`train_notices.dart`, `train_nudges.dart`). Ids 6000 to 6007: the next 7 sessions at the profile's
time and one 09:00 check the morning after a done session; 6050 to 6053 the coach's (Proactive turns); 6060 that
intake answers are due again (`reaskNotice`: the 8-week day, or the training time after the coach marks some out of
date; each once, since a time passed is never scheduled again; it names nothing); 6080 to 6083 the weekly weigh-in
(Weigh-ins); the player's step alerts keep 7000 to 7099. A tap opens `/train`; a check's tap also sets
`pendingTrainCheckProvider`, which Train answers once the logs and the journal key are there; the re-ask's sets
`pendingReaskOpenProvider`, and `MyApp` pushes `/train/intake/now`. Sign-out cancels them.

**Weigh-ins** (round 27, Jack, 2026-12-11; `lib/train/body/`, `test/weigh_in_test.dart`, renders in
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
setting (on, a weekday and a quarter hour from 05:00 to 23:00; Monday 08:00 to start) is kept in shared_preferences per
uid on the device, so an older build saving the profile cannot switch it back on; it sits in Schedule under the
sessions' switch. Once a training profile exists it is scheduled at the next 4 such times (ids 6080 to 6083, so a week
without opening the app still leaves some), skipping a day that already has a weigh-in. Title "Weigh-in", body "Step on
the scale and log it.", never a number; "Log weight" and a tap bring the app forward (`pendingWeighInProvider`, which
`TrainHost` answers with the sheet once the journal key can seal it); "Later" does nothing.

*The coach* is sent them as Train data, as it is the food log (coach-contract.md, `body`), and logs one with
`log_weight`; a scale's body fat goes only under the Health switch at words 5.

**Watch scheduling** (`watch_workouts.dart`, `ios/Runner/WorkoutChannel.swift`, `train_watch.dart`). iOS 17 and later.
`trainWatchProvider`, kept alive by `MyApp`, makes the Workout app's scheduled set equal `upcomingSessionsProvider`
(debounced, skipped when nothing sent would change), reading finished workouts first because scheduling drops their
marks, and publishes today's sessions to the watch app (Live workout). Access is asked once from Coach's inbox
(`trainWatchAsked` in preferences: iOS cannot tell a refusal from never asked); at launch the answer is only read
(`requestAccess(ask: false)`), never asked. Sign-out schedules an empty week. `scheduleWeek` returns what happened
(`WatchSchedule`: unsupported, not allowed, failed, or how many of the sessions sent the Workout app could run, the
scheduler's cap took, and the scheduler holds when re-read afterwards, since `schedule` and `remove` report nothing).
The Watch page says it in words (`TrainWatchPage.scheduleWords`). That proves what this iPhone's scheduler holds, not
what reached the Watch, and is worded so; a week the scheduler did not take all it could of is tried again at the
next change. Send to your Watch
is WorkoutKit's preview sheet, whose `workoutPreview` modifier reports nothing of Add. The channel answers when the
sheet closes, and the app then says "If you tapped Add, look for it in the Workout app on your Watch", never "Sent".
