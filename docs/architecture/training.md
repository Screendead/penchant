# Train

A training programme inside Penchant: a 16-week plan that starts at the person's own level and only moves on after a
clean week, and the hand-off to the Apple Watch. There is no safety screen, doctor step or pacing track (Jack,
2026-12-08). Every rule and number comes from
`docs/fitness/evidence.md` (cited by section in the code); `docs/fitness/contract.md` is the interface the parts were
built to. Route `/train` (`TrainPage.route`), from Today's menu and the Mac's View menu.

**What leaves the device.** Nothing read from Health or the journal, except a session's heart-rate summary on its sealed
log (below) and what goes through the coach's switches in Train settings, each off by default (Jack, 2026-12-08; Coach switches, below; the Health one sends weekly trends, daily
steps and workout minutes, each recent workout's type, start, length, distance and average heart rate, each logged
session's heart rate against its target and the weekly weight; habits sends daily totals and Insights findings;
calendar sends busy spans only; an intake answer the person accepted from Health or the log goes as any answer does): HRV, resting heart rate and sleep are read by `recoveryInputsProvider`, turned into a `Readiness` on the
device, and only its plain sentences are shown; the coach is sent its level alone. The two
Firestore collections below hold the profile and the session logs, sealed; a log carries its workout's heart-rate
summary (below). Notifications carry a session's title and
length, never a Health figure. The Watch is sent workouts (names, minutes, heart-rate ranges in bpm) through
WorkoutKit on the phone; the Watch app itself holds nothing of Train's.

**Engine** (`lib/train/`, pure Dart, `test/train_engine_test.dart`). `programme.dart`: the §3.3 weeks as one table
(weeks 1 to 4 rebuild from very little, 5 is the base, 7 adds intervals), the exercises with a variant for each kit,
and movement snacks. `gym_menu.dart` (exported by `programme.dart`): the gym variants the coach may program when the
kit includes `Equipment.gym` (barbell, machine and cable lifts, each `needs: {gym}`); the table never serves them.
`plan.dart`: `trainState` replays the logs from `TrainingProfile.startWeek` at `weekSetAt`
(advance after a clean week: no bad check-in and 80 % done, an unanswered next-morning check counting as fine; drop back
a week after a bad check-in, at most once in 7 days and never below the start week, so bad days hold the plan rather
than wind it back) and `upcoming` places the week on the chosen weekdays, serving nothing until a start week exists.
Nothing pauses or stops the plan. `readiness.dart` only ever eases today's session, and marks the served plan's key
with `~easy` or `~rest`; while the coach runs the plan it leaves the coach's own sessions alone
(`upcoming(coachRuns:)`), since the coach is sent readiness and decides. `heart.dart` (Tanaka) and `nutrition.dart` (§6.2) are arithmetic.

**The check-in's answers.** A `SessionLog` has `feltAfter` and `feltNextDay`, stored as chosen
(`lib/train/train_actions.dart`: `loggedSession`, `withNextDay`; `test/train_actions_test.dart`). A bad check-in is
`worse` straight after (unwell or wiped out) or `drained` or `worse` the next morning; `drained` straight after is
ordinary tiredness. Logs keep the key of the plan as served.

**Where the plan starts.** `startWeek` (sealed, optional, clamped to the programme) and `weekSetAt` (stored under the
old `screenedAt` key) say where the replay begins; logs from before `weekSetAt` are history, never wiped.
`movedToWeek` restamps both, and is what setup's placement question (`widgets/placement.dart`), the settings page's
"Move to week" picker, the Train page's "Too easy? Move up a week" and the placement card use. A profile saved before
placement (no `startWeek`) is asked once by `PlacementCard` at the top of the page, and nothing is scheduled until it
answers. Profiles and logs from the removed screen still read: `gate`, `pacingFrom` and `pacingSeen` are read past
(`gate` is still written, for builds that need it to read a profile), and pacing's `p-` keys neither anchor the replay
nor count as done, and show as "Session" in the last logs (`test/train_placement_test.dart`).

**Data** (`lib/data/training.dart`, `data-model.md` conventions). `trainingProfiles/{uid}` and `trainingSessions`,
both born sealed with plaintext `ownerID` and `createdAt` only; rules as `urges`; days stored as `yyyy-MM-dd` keys.
The profile is read by query (a get of a missing document is denied). Both are in `Account.ownedCollections`,
`OWNED_COLLECTIONS`, export and restore. Providers in `lib/providers/train_provider.dart`; writes through
`TrackerWrites` (`saveTrainingProfile`, `recordSessionLog`, `updateSessionLog`, `deleteSessionLog`).

**Screen** (`train_page.dart`, `train_setup.dart`, `widgets/`). Before a profile: setup, with the placement question.
After: a card for anything to act on (the placement card, the next-morning check, a workout the Watch finished),
today's session with its steps, the week, progress with "Too easy? Move up a week", the coach, the last logs (tap to
delete) and the meal guide. A day's logged sessions are rebuilt from their keys (`planForKey`) since `upcoming` drops
them. `test/train_render_test.dart` renders the pieces and the page's states.

**Session player** (`lib/train/player/`, `test/train_player_test.dart`). "Start session" on today's card opens
`SessionPlayerPage`: `playerSteps` flattens the plan (warm-up, each group's rounds, each strength block as its sets with
a rest after each but the session's last, cool-down; a hold such as "20–40 s" is timed at the top of its range, each
side in turn); `SessionRun` keeps every countdown as a wall-clock end time from an injected clock, so a tick after the
screen locks catches up through whatever ended. Every step pauses (a timed step from its main button, a set or rest
from a pause button beside End early); while paused the countdown and the session clock hold and the main button is Resume. Each step shows its figure (`Block.figure`, drawn by
`lib/train/figures/exercise_figure.dart`), dose, cue and `Block.howTo` steps. A tap and a chime mark each change of
step and a countdown's last three seconds; on iOS the `keepAwake` and `chime` methods of the Watch channel
(`WorkoutChannel.swift`, answered before its iOS 17 check) hold the screen on while the player is open. It pops done
or partial, and the page logs that through the same check-in sheet and `loggedSession` as "Log it". Each set screen,
and the rest after it, has reps and load steppers filled from the last time for that variant (`lastSetsOf`), so Done
confirms them in one tap; a timed hold records its seconds. They are stored as `SessionLog.results` (24 at most, the
log's content within 4000 bytes, `lib/data/training.dart`), always in kg; Train settings' "Weights in pounds"
(`TrainingProfile.liftsInPounds`) changes only what the player shows.

**Player outside the app** (iPhone, iOS 17+ for the Live Activity; `lib/train/player/player_cues.dart`, `PlayerCues`
in `WorkoutChannel.swift`, `ios/PenchantWidgets/TrainCues.swift` and `TrainWidgets.swift`; `test/train_cues_test.dart`).
Once Start is tapped the player pushes a `SessionCue` (`sessionCue`, pure) whenever it changes: the step's name (or
"Rest"), its label (round, set, side; "Get ready" in a lead-in, "Paused"), the next line, and the countdown as a
wall-clock `from` and `ends` (a lead-in counts the step that follows it), or the seconds left while paused. The Live
Activity draws it with the system's timer text, so it ticks with no update; its stale date is the step's end, after
which it shows the cue's `over` line ("Now: Squat, set 2 of 3 · open Penchant", or "Session done"), because a
suspended app cannot advance it (no push token). On
going to the background (`paused`) it sets an alert with sound for each step change the clock alone will make in the
next 15 minutes (`SessionRun.changesAhead`: each timed step's 3 s lead-in counted, stopping at a set, which waits for
Done, and none while paused), at most 12, titled with the step that starts and its label; on `resumed` it cancels them.
They are scheduled natively, not through flutter_local_notifications, under identifiers 7000 to 7011 (7000 to 7099
kept for them), so a tap only opens the app. Closing the player ends the activity and cancels the alerts; a launch
does both too, for an app killed mid-session. Exercise names and counts only. Notification permission is the app's
existing one; the player asks for nothing.

**Notifications** (`train_notices.dart`, `train_nudges.dart`). Ids 6000 to 6007: the next 7 sessions at the
profile's time and one 09:00 check the morning after a done session. The player's step alerts keep 7000 to 7099 (Player outside the
app). A tap opens `/train`; a check's tap also sets
`pendingTrainCheckProvider`, which the page answers with the sheet once the logs and the journal key are there. Setup
asks for permission; sign-out cancels them.

**Watch** (`watch_workouts.dart`, `ios/Runner/WorkoutChannel.swift`, `train_watch.dart`). iOS 17 and later.
`trainWatchProvider`, kept alive by `MyApp`, makes the Workout app's scheduled set equal `upcomingSessionsProvider`
(debounced, skipped when nothing sent would change), reading finished workouts first because scheduling drops their
marks. Access is asked once from a card on the page (`trainWatchAsked` in preferences: iOS cannot tell a refusal from
never asked). Sign-out schedules an empty week.

**Coach** (`lib/train/coach.dart`, `widgets/coach_card.dart`, `functions/coach.js`; Jack, 2026-12-08: "Opt-in switch,
off by default"). A card under the progress ring, hidden in emulator builds: "Review my
week" asks for a short note (what went well, what to watch, one focus, an optional meal nudge), kept sealed on the
device as `coach-week` among the kept sealed files; "Ask your coach" opens a sheet for one question (300 characters)
and a few sentences back, with an optional swap. Both send only on a tap through the callable `coachTrain` (Claude
Sonnet 5.5, a cached static system prompt, structured output, 10 a day shared by both modes). The prompt asks for the
best training advice for the person as they are, without added caution. `coachRequest` builds all that is sent: the
week and the programme's length, lighter week, readiness as `go`, `easy` or `rest`, the
coming sessions' titles, minutes and steps, the last 14 days' logs (title, outcome, effort, both check-ins, the note),
the meal guide's lines, the menu (the exercise variants the kit allows and the cardio activities) and the question.
Never the readiness reasons, birth year, weight, resting heart rate, a bpm, an id or a date
(`test/train_coach_test.dart`). The Health switch is Train settings' "Share Health with your coach"
(`TrainingProfile.coachSeesHealth`, sealed, absent reads as off), which says first exactly what goes; while on, each
request adds `health`: the 7-day means of HRV, resting heart rate and sleep for this week and last, and the median
VO2max of the last 4 weeks and the 4 before (`coachHealthFrom`; VO2max is read for the coach alone, never an Insights
outcome). This card's note changes nothing and nothing it says is applied; the coach agent (below) is what changes the plan. Server and device check
every reply alike (`functions/coach_fixture.json`): numbers and
number words must come from the request, no diagnosis, medication or promised results, and no exercise outside the
menu; a failed check is no answer. `functions/tools/coach-trial.js` runs 14 cases against the real API.

**Exercise figures** (`lib/train/figures/`). `ExerciseFigure(figure:)` draws a stick figure looping through
an exercise at its own tempo, for each id in `figureIds` (an unknown id draws `generic`). A pose is a set of absolute
segment angles held at one anchor joint, with planted hands or feet solved by two-bone IK (`pose.dart`). Most ids are
side views; a move whose arms work out to the sides (overhead press, breathe, stretch) is a front view
(`resolveFront`, `FigureDef.frontView`), both sides at full strength. Each id in
`figures.dart` is two to four eased keyframes or, for gait, cycling, stairs and the elliptical, a function of the loop
position, plus props (floor, bench, box, bar, bike, rower, dumbbells, kettlebell, a barbell's plate end on, seats,
pads, cable stations and the leg-press sled) and an optional faint path of one
joint. Colours come from the theme: the working segments in `primary` at full strength, the rest of the body in
`onSurface` blended toward the surface, far limbs fainter, props in `outline`. With animations disabled or
`animate: false` it shows the id's most telling pose. `ExerciseFigureFrame` paints one frame.
`test/train_figures_render_test.dart` pumps every id across its loop and, given `RENDER_DIR`, writes a contact sheet
(light and dark) and a four-frame strip per id: look at those after changing a pose, since a wrong pose passes every test.

**Coach agent** (`lib/train/coach/`, `functions/coach_talk.js`, `docs/fitness/coach-contract.md`; Jack, 2026-12-08).
Jack's calls: the coach owns the plan while "Let the coach run my plan" is on (one switch is the consent for its turns
going without a tap); it gives the go-ahead plainly, with no doctor caveats or "check with a professional"; its
feedback is blunt; it may suggest a purchase only with a cost and the data it rests on; the ~100-question intake;
rewards, standing, owed sessions and weekly verdicts, where a sting (a miss, a falling standing, a low grade) never
removes a medal, commendation, verdict or high-water mark; gym exercises (`Equipment.gym`, `lib/train/gym_menu.dart`);
distance medals read on the device from Health. The coach talks in the chat (`/train/coach`) and changes the plan by
actions the device checks and applies (`apply.dart`), writing weeks into `coachState`; the table programme serves any
week it has not written. The older week card ("Review my week", "Ask your coach") changes nothing; its foot says the plan is the table programme's, or the coach's while it runs the plan. The device strips the control and format characters the server refuses (`coachText` in `turn.dart`) from every text it sends, and "Start a new journal" deletes `coachState` and `coachMessages` (`CoachStore.forget`), since a state sealed under the old key refuses every write. Claude's choices,
not Jack's: Sonnet 5.5 with 60 turns a day; at most 6 proactive turns a day and 4 triggers a turn; quiet after 48
hours; the verdict from Sunday 17:00; the last 20 messages, 80 memory notes, 14 days of Health series and 28 days of
habit totals sent; at most 2 purchase suggestions a week; standing 0 to 1000 with +20 kept, -40 missed, +10 made up,
+20 a full week; the one line for chest pain, fainting, palpitations or disproportionate breathlessness, said once
and remembered.

**Coach turns on the server** (`functions/coach_talk.js`; Jack, 2026-12-08: actions as tool calls, Opus for the plan,
web search for purchases, notification words, undo). Each action is a tool call; the server runs the stateless checks
on each and answers "Accepted" or "Refused: <code> (hint)", so the model fixes it in the same turn, then writes the
message last: the words after the last tool results are the message, and words written beside the calls give way
to them (a trial turn sent its message twice that way); a search paused mid-turn keeps both. The device still gets `{message, actions}` and checks again. Turns
triggered by `weekStart`, `verdictDue` or `intakeDone` (or a retry of one) run on Opus 5.5 at effort medium; the rest
on Sonnet 5.5 at effort low, both with adaptive thinking (with thinking off Sonnet once wrote its plan as the message).
The server's `web_search` tool (at most 3 a turn) is offered every turn and the prompt allows it only before
`suggest_purchase`, whose `url` must be one of that turn's search results and comes with `price`; queries name the
product only. `notify` sets a notification's words: with `at` a check-in (a time already pending is replaced), without
it the quiet notice (`CoachState.quietNotice`); `noticeRefusal` on both sides allows one line of at most 120
characters with no digit, link or habit name (the request's habits on the server, every habit on the device). Every
applied action except a verdict or commendation leaves an `UndoRecord` in `coachState` (field diffs as JSON, at most
24); the chat shows **Undo** under its line while the record lives (plan changes until midnight, others 7 days) and
nothing it made has changed since; undoing writes the event "Undid: ..." that the coach reads next turn. A purchase
line has **Copy link** (no URL opener in the app). A turn has 110 s for all its calls; the callable 120 s, the device
125 s. Claude's choices: those numbers, and the Opus triggers.

**Coach switches** (`TrainSettingsPage`, `lib/train/coach/shares.dart`, `coachTurnRequest` in `turn.dart`,
`test/train_coach_turn_test.dart`; Jack, 2026-12-08). Three switches, each saying exactly what goes before it turns on.
"Let the coach run my plan" (`coachState.runsPlan`, written through `intakeStoreProvider`, which holds offline edits)
lets the coach send its turns unasked; it changes when a request goes, never what it holds. "Share Health with your
coach" (`TrainingProfile.coachSeesHealth`) sends the weekly summary; the day-by-day `steps` and `workoutMinutes`
(14 days) go once `coachHealthSeen` reaches `coachHealthSeriesWords` (2), and the last 14 days' workouts (type, start,
minutes, distance, average heart rate) once it reaches `coachHealthWords` (3), the wording that names them, as do each log's `heart`
and the weekly weight; until then
the row asks once inline. Medal distance never goes. "Share habits with your coach" (`coachState.seesHabits`, the
same answer as the intake's `habits.share`) sends `habits`: each unarchived, readable habit's name, unit and daily
totals for 28 days from its creation (`coachHabitShares`, counted as Trends counts), never notes, tags, triggers,
times, urges or check-ins, and never in a notification. `coachTurnRequest` gates every block on its switch itself.
The all-on request is `request` in `functions/coach_talk_fixture.json`, which `coach_talk.test.js` feeds `validInput`;
`UPDATE_COACH_REQUEST=1` rewrites it from the Dart test after a deliberate change.

**Coach inputs and blocks** (Jack, 2026-12-08; `docs/fitness/coach-contract.md`, "What is sent" and "Blocks"). Under
the habits switch, at `habitsWords` 2, the coach gets Insights' findings on sleep, heart and skipped sessions
(`coachFindingsProvider` reads the kept report, never runs the engine; Health-derived ones need Health too).
`trainMissed` is an Insights outcome (`lib/insights/training_outcomes.dart`, `insightsTrainingProvider`): the share of
a day's logged sessions skipped or cut short. "Share calendar busy times with your coach" (`seesCalendar`, iPhone only)
sends 14 days of busy spans (`coachBusyProvider`, `busySpans`). The Health switch at words 3 adds 12 weekly means of
body mass (`HealthMetric.bodyMass`, the coach's alone, never an Insights outcome). `set_block` and `record_retest` keep a
block and append-only re-test results in `coachState`; `BlockCard` shows them on the record.

**Coach chat** (`lib/train/coach/chat_page.dart`, `/train/coach`; `functions/coach_talk.js`): bubbles newest at the
bottom, the person's in ink, each coach reply's actions as one compact card of lines (refusals in words, not codes),
verdicts and commendations as cards of their own, day labels, a still "writing" bubble (a live region, no animation),
an error row with Retry, an empty state that invites the first message, and quick replies ("Skipping today", "Too
easy", "Too hard" send; "Log a meal" fills the composer). The column stops at 720 pt on a Mac. Renders:
`test/coach_chat_render_test.dart`. The prompt's voice is checked by reading `functions/tools/coach-talk-trial.js`'s
transcript; the contract's "Where PR 1 departs" says what the prompt carries that no check does.

**Talking to the coach** (`lib/train/coach/voice/`, `test/coach_voice_test.dart`; Jack, 2026-12-08: "I want to be able
to actually *talk* to the coach, not just type"). The chat's composer has a microphone where the device can recognise
speech for the person's language on the device (`coachCanListenProvider`): the live words fill the field and nothing is
sent until Send. "Talk" in the header is hands-free: `CoachVoice` listens, and after 1.5 s with no new words puts what
was said through the composer's own Send, the same `TurnAsk` as typed words, so the coach receives only the transcript,
never audio. A coach message that reaches the thread while Talk is on is read aloud (`speak` on the speech channel,
the best premium or enhanced voice installed for the language); it keeps listening while it speaks, so the person can
talk over it: words that are all the reply's own (the microphone hearing the speaker) do not count, any other word
stops the voice and starts the next message without those echoed words. After the reply it listens afresh; a failed
turn leaves it idle until Listen. Leaving the page stops both. Action cards still land in the thread. The strip above
the composer says listening, answering or speaking, with a glyph that moves only without reduce motion. On a Mac
without an on-device model for the language, Talk reads replies aloud and the person types. Whether the phone's voice
processing keeps the loudspeaker out of the microphone needs a run on a device; the echo check is the fallback.

**Coach in the player** (`lib/train/player/live_coach.dart`, `player_coach_sheet.dart`,
`test/train_player_coach_test.dart`; Jack, 2026-12-08). Where the coach can answer, the player's header has a
microphone that opens a sheet over the session: this session's part of the chat, Talk on at once where the device can
listen, quick replies ("Too heavy", "Too easy", "Add a set", "Something hurts") and a composer. The timers run on
under it. Each turn's `TurnAsk.live` is the player itself (`LiveTurn`): the request carries `live` (the session as
served, the step, set and sets done; `docs/fitness/coach-contract.md`, "What is sent"), and `swap_exercise` or
`adjust_dose` naming its ref, or `end_session`, go to the run instead of `coachState`. A change touches only the
steps ahead: `editLive` rebuilds the changed blocks with `blockForStep`, and `SessionRun.revise` keeps the steps done
and maps the person's place by part, round, slot, set and side; the step under way keeps its clock unless it changed.
`end_session` finishes the run as "Ended early" and Log it pops partial. The log's snapshot is the session as it
ended: `servedInPlayer` (an `Expando` keyed by the plan the page opened) is read by `loggedSession`, so a swap mid-
block logs the new variant for all of that step's sets. The ref is today's session with the served key, or
`<today>/99` when readiness changed it since. Renders: `flutter test test/train_player_coach_test.dart
--dart-define=RENDER_DIR=<dir>`.

**Intake** (`lib/train/coach/intake_bank.dart`, `lib/train/intake/`, `test/train_intake_test.dart`,
`test/train_intake_render_test.dart`). About 100 questions in 15 sections, one section to a full-screen page, every
question skippable, each answer saved as given into `coachState`'s `intake` through `IntakeStore` (wired by the
coach's store), and a last page listing every answer with the "Let the coach run my plan" switch. Routes
`/train/intake`, `/train/intake/now` (the 8-week "where you are now" re-ask) and `/train/answers`. Ids are stable:
answers and their history are keyed by them. Weight, resting heart rate, kit, days and time also update the profile.
`docs/fitness/coach-contract.md`, "Intake", has the rules. **Suggested answers** (`intake_prefill.dart`, pure, `test/train_intake_prefill_test.dart`;
`intake_suggestions_provider.dart` reads): each time the intake opens it reads Health (weight, height, resting heart
rate, steps, sleep, two years of workouts) and the last 4 weeks of the habit log on the device, whatever the coach's
switches, and keeps the result in memory only. A question it answers shows the answer already filled, its source
beneath ("From Apple Health, last 30 days"), with a count on the first page; Next (or Back to answers) accepts what a
page still shows, and a touched question drops its suggestion, so nothing is saved, and nothing sent, unaccepted.
Habits match by category and unit (drinks only for alcohol; cups, drinks or items for caffeine; any nicotine habit),
and a habit in another unit stops that question's suggestion. The answers page shows the data beside a factual
answer it differs from noticeably (`prefillDisagrees`: weight or height by over 2, resting heart rate by over 5,
sleep or coffees by 1, drinks by over 3 and 30 %, a different steps, smoking or longest-run choice), or beside a
question skipped or unanswered, with Use this.

**Rewards and standing** (`lib/train/rewards/`, `test/train_ledger_test.dart`, `test/train_rewards_render_test.dart`;
the rules are in `docs/fitness/coach-contract.md`). `ledger_engine.dart` is pure: it closes days into the coach's
ledger, reads each entry's status from the logs (never the current plan), and derives owed sessions, streaks,
standing (replayed in day order, clamped 0 to 1000) and the medals due. Medals, commendations, verdicts and the two
high-water marks are never taken away. Distance medals read workout distance from Health on the device
(`workoutDistance` in `HealthChannel.swift`), never sent. The UI draws medals in `medal_glyph.dart` from theme colours,
tiers told apart by rim shape; the award moment fades in still under reduce motion. Health workouts the plan did
not cover, the coach's credits for them and its commitments also score standing (`outside.dart`; the numbers are in
the contract), and Train shows owed sessions with "Make it up" and open commitments under today's session. Render with
`flutter test test/train_rewards_render_test.dart --dart-define=RENDER_DIR=<dir>` and look after changing a glyph.

**Proactive coaching** (`lib/train/coach/proactive.dart`, `test/train_proactive_test.dart`,
`test/train_proactive_render_test.dart`). Each Train open closes the days since the last open into the ledger and
stores new medals and the high-water marks in one `coachState` transaction, then, only while "Let the coach run my
plan" is on, starts one turn with no words from the person for whatever is due (after a session, the week's start,
the Sunday-evening verdict, a finished intake, a check-in whose time came, or 48 hours quiet), at most 6 a day.
Notices 6050 (quiet) and 6051 to 6053 (check-ins) carry fixed words and no figures; a tap opens the chat and starts
the turn. Details in `docs/fitness/coach-contract.md`, "Where PR 1 departs".

**Heart rate against target** (`lib/train/session_heart.dart`, `lib/train/widgets/session_heart_line.dart`,
`test/train_session_heart_test.dart`; Jack's call 2026-12-08, the matching rule, the words version and storage are
Claude's). For a session that happened, other than a snack, the device finds the Health workout that started on its
planned day, no later than 30 minutes after the log was saved, nearest the plan's length (`workouts` in `HealthChannel.swift`, which also
finds the Watch's WorkoutKit workouts), reads its heart rate minute by minute (`heartRateByMinute`, at most 600
minutes) and counts each minute's mean against the target of the step its middle falls in, timing the plan from the
workout's start up to its first untimed step. `SessionHeart` (minutes, mean and peak bpm, minutes below, in and above)
is stored on the sealed log under `hr` with one-letter keys, about 50 bytes of the field's 4 KiB (`fitsSealedLog`
skips one that would not fit; a test checks every programme session with a 500-character note fits). `SessionHeartFill`
(kept alive by MyApp, iOS only, only while the journal key exists) fills logs of the last 2 days that have none,
retrying after 10 minutes when the logs, the profile or the Watch's finished set change. Two logs on one day may both
take the same workout. The after-session sheet shows it before logging when given `session`
(`PendingSessionHeart`); a log row shows `SessionHeartText(log.heart!)`. Heart rate was already in `readTypes`, so
`healthReadTypesVersion` is unchanged. A build from before this field rewrites a log without it when it saves the
next-day answer.

**Standing widget** (iPhone; `lib/train/rewards/standing_widget.dart`, `TrainStandingWidget` in
`ios/PenchantWidgets/TrainWidgets.swift`, small, medium and Lock Screen rectangular). `standingWidgetSyncProvider`,
kept alive by `MyApp`, rewrites the App Group key `train.standing` (`TrainStanding` in `TrainCues.swift`, through the
Watch channel's `standing`) whenever `rewardsViewProvider` or `upcomingSessionsProvider` changes what it holds, and
removes it when there is no coach state. The file is unsealed, so it holds only the level's name, the bar, the text to
the next level, the week streak, the owed count and the next session's title, time and minutes: never a medal (the
distance medals come from Health), a habit or a note. WidgetBridge's `clear` (sign-out) removes it too. The widget
reloads at each midnight, so "Today" and "Tomorrow" stay true and a past session drops. Not yet seen rendered.

**Tell my coach** (iPhone, iOS 17+; `lib/train/coach/siri.dart`, `TellCoachIntent` and `CoachWords` in
`ios/Runner/AppShortcuts.swift`). As Ask from Siri (`ask-and-analyst.md`): "Tell my coach in Penchant" (a phrase
cannot carry free text, so Siri then asks for the words), up to 1000 characters (`maxPersonMessage`), opens the app
(`openAppWhenRun`; `.foreground(.immediate)` on iOS 26), since the journal key that seals the message is there. Native
holds the words in memory until Dart takes them over `com.screendead.penchant/coach_words`;
`pendingCoachWordsProvider` keeps them in memory, dropped on sign-out or a change of account. Once signed in, past
the lock and the key, and with the profile read, `MyApp` brings `/train/coach` to the top or pushes it, and the chat
page fills the composer and sends them as if typed (left in the composer if a turn is running). It waits for what the
turn reads (the training profile and the session logs). Without a verified email it opens Account Settings, without
Train set up it opens Train, and in an emulator build it stays put, each saying nothing was sent. The words are never logged.
