# Train

A training programme inside Penchant: a safety screen, a 16-week plan that only moves on after a clean week, a
symptom-led pacing track, and the hand-off to the Apple Watch. Every rule and number comes from
`docs/fitness/evidence.md` (cited by section in the code); `docs/fitness/contract.md` is the interface the parts were
built to. Route `/train` (`TrainPage.route`), from Today's menu and the Mac's View menu.

**What leaves the device.** Nothing read from Health: HRV, resting heart rate and sleep are read by
`recoveryInputsProvider`, turned into a `Readiness` on the device, and only its plain sentences are shown. The two
Firestore collections below hold the profile and the session logs, sealed. Notifications carry a session's title and
length, never a Health figure. The Watch is sent workouts (names, minutes, heart-rate ranges in bpm) through
WorkoutKit on the phone; the Watch app itself holds nothing of Train's.

**Engine** (`lib/train/`, pure Dart, `test/train_engine_test.dart`). `gate.dart`: the safety questions (§1.2) and
`gateOutcome` (§1.3: any section A yes sees a doctor; a DSQ-PEM item at 2/2 or worse paces; recent symptoms wait 7
days); a missing answer counts as the worst. `programme.dart`: the §3.3 weeks as one table, the exercises with a
variant for each kit, movement snacks, and pacing's four levels. `plan.dart`: `trainState` replays the logs (advance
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
doctor's clearance and then sections B and C. Someone pacing leaves it only by confirming a second clear screen and a
clinician's agreement (`settledGate`); the model has nowhere to count screens, so that is his word.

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
