# Train

A training programme inside Penchant: a 16-week plan that starts at the person's own level and only moves on after a
clean week, and the hand-off to the Apple Watch. There is no safety screen, doctor step or pacing track (Jack,
2026-12-08). Every rule and number comes from
`docs/fitness/evidence.md` (cited by section in the code); `docs/fitness/contract.md` is the interface the parts were
built to. Route `/train` (`TrainPage.route`), from Today's menu and the Mac's View menu.

**What leaves the device.** Nothing read from Health, except the coach's weekly trends while its switch is on (Coach,
below): HRV, resting heart rate and sleep are read by `recoveryInputsProvider`, turned into a `Readiness` on the
device, and only its plain sentences are shown; the coach is sent its level alone. The two
Firestore collections below hold the profile and the session logs, sealed. Notifications carry a session's title and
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
with `~easy` or `~rest`. `heart.dart` (Tanaka) and `nutrition.dart` (§6.2) are arithmetic.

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
or partial, and the page logs that through the same check-in sheet and `loggedSession` as "Log it".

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
outcome). The engine stays the authority: the coach changes nothing and nothing it says is applied. Server and device check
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

**Intake** (`lib/train/coach/intake_bank.dart`, `lib/train/intake/`, `test/train_intake_test.dart`,
`test/train_intake_render_test.dart`). About 100 questions in 15 sections, one section to a full-screen page, every
question skippable, each answer saved as given into `coachState`'s `intake` through `IntakeStore` (wired by the
coach's store), and a last page listing every answer with the "Let the coach run my plan" switch. Routes
`/train/intake`, `/train/intake/now` (the 8-week "where you are now" re-ask) and `/train/answers`. Ids are stable:
answers and their history are keyed by them. Weight, resting heart rate, kit, days and time also update the profile.
`docs/fitness/coach-contract.md`, "Intake", has the rules.

**Rewards and standing** (`lib/train/rewards/`, `test/train_ledger_test.dart`, `test/train_rewards_render_test.dart`;
the rules are in `docs/fitness/coach-contract.md`). `ledger_engine.dart` is pure: it closes days into the coach's
ledger, reads each entry's status from the logs (never the current plan), and derives owed sessions, streaks,
standing (replayed in day order, clamped 0 to 1000) and the medals due. Medals, commendations, verdicts and the two
high-water marks are never taken away. Distance medals read workout distance from Health on the device
(`workoutDistance` in `HealthChannel.swift`), never sent. The UI draws medals in `medal_glyph.dart` from theme colours,
tiers told apart by rim shape; the award moment fades in still under reduce motion. Render with
`flutter test test/train_rewards_render_test.dart --dart-define=RENDER_DIR=<dir>` and look after changing a glyph.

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
