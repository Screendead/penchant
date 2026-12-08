# Train: the contract between its parts

Frozen before the build so each part can be written alone. Shared types are in `lib/train/model.dart`; the
programme's content and rules come from `docs/fitness/evidence.md` and nowhere else. Change a signature here only
together with every caller.

## What the person sees

Penchant gets a fifth area, **Train**, from Today's menu (and the Mac's View menu). First run is the safety screen
(evidence §1.2–1.3), then setup (birth year, weight, days, time, kit, cardio activity). After that Train shows today's
session big, the week ahead, how the last sessions felt, and the one-meal guide. At the session's time a notification
says what it is; a tap opens the session. On iOS 17+ with a Watch the coming week's sessions are already in the
Workout app's top section (WorkoutKit's scheduler), so he opens Workout on the Watch and taps it; the app also offers
"Preview on Watch". After the session (or the next morning) a short check-in asks how it went and how he feels; the
answers drive progression and the drop-backs. Nothing read from Health leaves the device, except the coach's weekly
trends while he has switched that on (Coach, `docs/architecture/training.md`).

## Engine (pure Dart, `lib/train/`)

```dart
// gate.dart
enum GateAnswerKind { yesNo, frequencySeverity }
class GateQuestion { final String id; final String text; final GateAnswerKind kind; final String? detail; }
const List<GateQuestion> gateQuestions;               // evidence §1.2, verbatim wording
// answers: yes/no as bool; frequencySeverity as ({int frequency, int severity}), each 0..4
GateResult gateOutcome(Map<String, Object> answers);  // evidence §1.3 exactly; missing answers count as "yes"/worst

// programme.dart
int programmeWeeks(Track track);                       // 16 for normal; pacing is open-ended
List<SessionPlan> weekSessions(int week, Track track, {required Set<Equipment> equipment, required CardioActivity cardio});
SessionPlan snackSession();                            // the 2-minute movement snack

// plan.dart
class TrainState { final int week; final bool lighterWeek; final bool paused; final String? pausedWhy; }
TrainState trainState({required TrainingProfile profile, required List<SessionLog> logs, required DateTime now});
List<ScheduledSession> upcoming({required TrainingProfile profile, required List<SessionLog> logs,
    required Readiness readiness, required DateTime now, int days = 7});   // readiness applies to today only
SessionLog? awaitingNextDayCheck(List<SessionLog> logs, DateTime now);  // a done session 12–48 h ago with no feltNextDay
CheckInVerdict checkInVerdict(SessionLog log);         // evidence §1.4
enum CheckInVerdict { carryOn, dropBack, toPacing, stopSeeDoctor }

// readiness.dart  (evidence §5.2; downgrade only)
class RecoveryInputs { final List<({DateTime day, double sdnnMs})> hrv; final List<({DateTime day, double bpm})> restingHr;
  final double? sleepHoursLastNight; final double? alcoholGramsLastEvening; final double? bodyKg; }
Readiness readinessFrom(RecoveryInputs inputs, DateTime today);
SessionPlan applyReadiness(SessionPlan planned, Readiness readiness);

// heart.dart
int hrMax(int birthYear, DateTime now);                // Tanaka 208 − 0.7·age
({int low, int high}) bpmFor(Target target, int hrMax);  // for hrPctMax targets

// nutrition.dart  (evidence §6.2)
class NutritionGuide { final int proteinLowG; final int proteinAimLowG; final int proteinAimHighG;
  final int fatLowG; final int fatHighG; final List<String> lines; }
NutritionGuide nutritionFor(TrainingProfile profile, {required bool strengthDay});
```

## Data (`lib/data/training.dart`, rules, writes, providers)

- Collection `trainingSessions`: one document per logged session, born sealed: plaintext `ownerID`, `createdAt`;
  `sealed` holds `sessionKey`, `plannedFor`, `outcome`, `loggedAt`, `effort`, `feltAfter`, `feltNextDay`,
  `feltNextDayAt`, `note`, `zone`. Create, update of `sealed` alone (the next-day check), delete. Read by `ownerID`
  and a `createdAt` window newest first (index like `urges`).
- Collection `trainingProfiles`: one document per person, id = uid, born sealed: plaintext `ownerID`, `createdAt`;
  `sealed` holds every `TrainingProfile` field. Create, update of `sealed` (plus `updatedAt` if the house rules stamp
  it), delete.
- `TrackerWrites`: `Future<SentWrite> saveTrainingProfile(TrainingProfile p)`, `String newSessionLogID()`,
  `Future<SentWrite> recordSessionLog(SessionLog log)`, `Future<SentWrite> updateSessionLog(SessionLog log)`,
  `Future<SentWrite> deleteSessionLog(String id)`; fakes in `test/fake_writes.dart`.
- Providers (`lib/providers/train_provider.dart`), all `autoDispose`, the `...ForUserProvider` + `watchForSignedInUser`
  shape:
  - `trainingProfileProvider`: `AsyncValue<TrainingProfile?>` (null before setup).
  - `sessionLogsProvider`: `AsyncValue<List<SessionLog>>`, the last 120 days, newest first.
  - `recoveryInputsProvider`: `FutureProvider<RecoveryInputs?>`, null on macOS or without Health; reads resting HR, HRV
    and sleep from `healthSourceProvider` and last evening's alcohol from the journal's alcohol-strength entries.
  - `readinessProvider`: `Provider<Readiness>` from the two above (unknown while loading).
  - `upcomingSessionsProvider`: `Provider<AsyncValue<List<ScheduledSession>>>`.
  - `trainStateProvider`: `Provider<AsyncValue<TrainState>>`.

## Notifications (`lib/train/train_nudges.dart`)

Ids 6000–6099. On profile or log change (and at launch): cancel and reschedule the next 7 days' main sessions at
`trainAtMinute` on their days, body "<title> · <minutes> min" (never a habit, never a Health figure), payload
`train:<scheduled id>`; plus a next-morning check at 09:00 after a done session, payload `train-check:<log id>`.
Category `train` with foreground actions only. A tap routes to `/train` (and for `train-check:` opens the check-in
sheet once Today has a key, like `pendingCheckInProvider`). Sign-out and deletion cancel them all
(`account_provider.dart`'s `clearDeviceFiles`). `profile.notify == false` schedules nothing.

## Watch (`lib/train/watch_workouts.dart`, `ios/Runner/WorkoutChannel.swift`)

```dart
abstract interface class WatchWorkouts {
  Future<bool> isAvailable();                                    // iOS 17+, scheduler supported
  Future<bool> requestAccess();
  Future<void> scheduleWeek(List<ScheduledSession> sessions, {required int hrMax, required CardioActivity cardio});
  Future<void> preview(ScheduledSession session, {required int hrMax, required CardioActivity cardio});
  Future<Set<String>> completedIds(DateTime since);              // ScheduledSession.id of finished Watch workouts
}
final watchWorkoutsProvider = Provider<WatchWorkouts?>;          // null on macOS and below iOS 17
```

Strength runs as `traditionalStrengthTraining` with open-goal steps named "Goblet squat 3×10"; cardio as the
profile's activity with time goals and `HeartRateRangeAlert`s in bpm. Snacks are never sent.

## Screen (`lib/train/train_page.dart` and `lib/train/widgets/`)

Route `/train` (`TrainPage.route`), Today's overflow menu item "Train", the Mac's View menu. Ink-on-paper, the Day
Dial's tokens and type, light and dark, large text, reduce motion. Rendered by `test/train_render_test.dart`.
