# Train

A training programme inside Penchant: a safety screen, a 16-week plan that only moves on after a clean week, a
symptom-led pacing track, and the hand-off to the Apple Watch. Every rule and number comes from
`docs/fitness/evidence.md` (cited by section in the code); `docs/fitness/contract.md` is the interface the parts were
built to. Route `/train` (`TrainPage.route`), from Today's menu and the Mac's View menu.

**What leaves the device.** Nothing read from Health, except the coach's weekly trends while its switch is on (Coach,
below): HRV, resting heart rate and sleep are read by `recoveryInputsProvider`, turned into a `Readiness` on the
device, and only its plain sentences are shown; the coach is sent its level alone. The two
Firestore collections below hold the profile and the session logs, sealed. Notifications carry a session's title and
length, never a Health figure. The Watch is sent workouts (names, minutes, heart-rate ranges in bpm) through
WorkoutKit on the phone; the Watch app itself holds nothing of Train's.

**Engine** (`lib/train/`, pure Dart, `test/train_engine_test.dart`). `gate.dart`: the safety questions (§1.2) and
`gateOutcome` (§1.3: any section A yes sees a doctor; a DSQ-PEM item at 2/2 or worse paces only if the follow-ups say
feeling worse lasts 14 h or more, starts the next day, or a brisk half hour has not gone well; recent symptoms wait 7
days); a missing answer counts as the worst. `gateQuestionsFor` is the list to ask: the follow-ups join after an
answered item scores, and the pacing walk's length once complete answers pace (`TrainingProfile.pacingFromMinutes`). `programme.dart`: the §3.3 weeks as one table, the exercises with a
variant for each kit, movement snacks, and pacing's ladder of walks (5 to 60 min), started at the walk he names and
grown at most three steps. `plan.dart`: `trainState` replays the logs (advance
after a clean week with 80 % done and every next-morning check answered; drop back a week on a bad check-in; pacing on
a next-day flare or two drop-backs in 21 days; stop on a warning sign) and `upcoming` places the week on the chosen
weekdays. `readiness.dart` only ever eases today's session, and marks the served plan's key with `~easy` or `~rest`.
`heart.dart` (Tanaka) and `nutrition.dart` (§6.2) are arithmetic.

**The check-in's two answers.** A `SessionLog` has `feltAfter` and `feltNextDay` and no field for a warning sign, so
the worst value in each stands for the worst thing it can mean (table at the top of `plan.dart`): `feltAfter == worse`
is a warning sign and stops the plan. The screen therefore never writes a sheet's choice raw:
`lib/train/train_actions.dart` (`loggedSession`, `withNextDay`; `test/train_actions_test.dart`) folds the
warning-sign answer in, turns a plain "worse" after a session into drained, and sets `feltAfter` to worse when the
sign is reported the next morning. Logs keep the key of the plan as served.

**Screening and the profile.** `screenedAt` restarts the replay, so only new safety answers restamp it
(`rescreened`); the settings page carries `gate`, `screenedAt` and `startedOn` through. A 7-day wait is a later
`startedOn`. "See a doctor first" is saved like any outcome, and the way back (`TrainGate(cleared: true)`) asks for the
doctor's clearance and then sections B and C. Pacing the answers chose ends with answers that no longer pace. Pacing a
check-in chose (worse the day after a session) ends only on his confirming a second clear screen and a clinician's
agreement (`settledGate`); the model has nowhere to count screens, so that is his word. A re-screen that keeps such
pacing stores `pacingSeen`, so the next one asks again; the walk answer (`pacingFromMinutes`) is cleared on leaving
pacing, and a check-in's move to pacing starts at 5 minutes and grows to 20.

**Data** (`lib/data/training.dart`, `data-model.md` conventions). `trainingProfiles/{uid}` and `trainingSessions`,
both born sealed with plaintext `ownerID` and `createdAt` only; rules as `urges`; days stored as `yyyy-MM-dd` keys.
The profile is read by query (a get of a missing document is denied). Both are in `Account.ownedCollections`,
`OWNED_COLLECTIONS`, export and restore. Providers in `lib/providers/train_provider.dart`; writes through
`TrackerWrites` (`saveTrainingProfile`, `recordSessionLog`, `updateSessionLog`, `deleteSessionLog`).

**Screen** (`train_page.dart`, `train_gate.dart`, `train_setup.dart`, `widgets/`). Before a profile: the questions one
card at a time, the result, then setup. After: a card for anything to act on (a pause, a move to pacing, the
next-morning check, a workout the Watch finished), today's session with its steps, the week, progress, the last logs
(tap to delete) and the meal guide. A day's logged sessions are rebuilt from their keys (`planForKey`) since `upcoming`
drops them. `test/train_render_test.dart` renders the pieces and the page's states.

**Notifications** (`train_notices.dart`, `train_nudges.dart`). Ids 6000 to 6007: the next 7 sessions at the
profile's time and one 09:00 check the morning after a done session. A tap opens `/train`; a check's tap also sets
`pendingTrainCheckProvider`, which the page answers with the sheet once the logs and the journal key are there. Setup
asks for permission; sign-out cancels them.

**Watch** (`watch_workouts.dart`, `ios/Runner/WorkoutChannel.swift`, `train_watch.dart`). iOS 17 and later.
`trainWatchProvider`, kept alive by `MyApp`, makes the Workout app's scheduled set equal `upcomingSessionsProvider`
(debounced, skipped when nothing sent would change), reading finished workouts first because scheduling drops their
marks. Access is asked once from a card on the page (`trainWatchAsked` in preferences: iOS cannot tell a refusal from
never asked). Sign-out schedules an empty week.

**Coach** (`lib/train/coach.dart`, `widgets/coach_card.dart`, `functions/coach.js`; Jack, 2026-12-08: "Opt-in switch,
off by default"). A card under the progress ring, hidden while the plan is paused and in emulator builds: "Review my
week" asks for a short note (what went well, what to watch, one focus, an optional meal nudge), kept sealed on the
device as `coach-week` among the kept sealed files; "Ask your coach" opens a sheet for one question (300 characters)
and a few sentences back, with an optional swap. Both send only on a tap through the callable `coachTrain` (Claude
Sonnet 5.5, a cached static system prompt, structured output, 10 a day shared by both modes). `coachRequest` builds all
that is sent: the track, week (pacing's level on that track), lighter week, readiness as `go`, `easy` or `rest`, the
coming sessions' titles, minutes and steps, the last 14 days' logs (title, outcome, effort, both check-ins, the note),
the meal guide's lines, the menu (the exercise variants the kit allows and the cardio activities) and the question.
Never the readiness reasons, birth year, weight, resting heart rate, a bpm, an id or a date
(`test/train_coach_test.dart`). The Health switch is Train settings' "Share Health with your coach"
(`TrainingProfile.coachSeesHealth`, sealed, absent reads as off), which says first exactly what goes; while on, each
request adds `health`: the 7-day means of HRV, resting heart rate and sleep for this week and last, and the median
VO2max of the last 4 weeks and the 4 before (`coachHealthFrom`; VO2max is read for the coach alone, never an Insights
outcome). The engine stays the authority: the coach changes nothing and nothing it says is applied. A red-flag word
(chest pain, palpitations, fainting, unusual breathlessness and their forms) in the question or a note, or a warning
sign in a check-in, stops the request on the device and refuses it on the server, showing `RedFlagNotice`; the model's
own `stop` does the same. Server and device check every reply alike (`functions/coach_fixture.json`): numbers and
number words must come from the request, no diagnosis, medication or promised results, and no exercise outside the
menu; a failed check is no answer. `functions/tools/coach-trial.js` runs 15 cases against the real API.

**Exercise figures** (`lib/train/figures/`). `ExerciseFigure(figure:)` draws a stick figure looping through
an exercise at its own tempo, for each id in `figureIds` (an unknown id draws `generic`). A pose is a set of absolute
segment angles held at one anchor joint, with planted hands or feet solved by two-bone IK (`pose.dart`). Most ids are
side views; a move whose arms work out to the sides (overhead press, breathe, stretch) is a front view
(`resolveFront`, `FigureDef.frontView`), both sides at full strength. Each id in
`figures.dart` is two to four eased keyframes or, for gait, cycling, stairs and the elliptical, a function of the loop
position, plus props (floor, bench, box, bar, bike, rower, dumbbells, kettlebell) and an optional faint path of one
joint. Colours come from the theme: the working segments in `primary` at full strength, the rest of the body in
`onSurface` blended toward the surface, far limbs fainter, props in `outline`. With animations disabled or
`animate: false` it shows the id's most telling pose. `ExerciseFigureFrame` paints one frame.
`test/train_figures_render_test.dart` pumps every id across its loop and, given `RENDER_DIR`, writes a contact sheet
(light and dark) and a four-frame strip per id: look at those after changing a pose, since a wrong pose passes every test.
