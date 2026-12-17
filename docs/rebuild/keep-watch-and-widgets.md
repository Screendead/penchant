# Keep list: Apple Watch, widgets and other native surfaces

This lists every native surface outside the Flutter UI that a Swift rebuild keeps or has to replace. It covers
the watch app, its complications, the WatchConnectivity and mirrored-workout wires, the App Group data, the
widgets, controls and Live Activities, the Siri intents, every method channel and the two Mac helpers. Facts
come from code. Each claim cites `path:line`. "Inferred" marks a conclusion that the code does not state.

## 1. Targets and where their code lives

| Target | Source | Platform floor | Swift lines | Notes |
| --- | --- | --- | --- | --- |
| Runner (iPhone app) | `ios/Runner/` | iOS 15 (`ios/Runner.xcodeproj/project.pbxproj`) | 6,049 | Flutter host, plus all native channels |
| PenchantWidgets (iOS widget extension) | `ios/PenchantWidgets/` | iOS 17 | 2,415 | Its widgets, intents and Live Activities also compile into Runner |
| PenchantWatch (watch app) | `ios/PenchantWatch/` | watchOS 10 | 2,787 | SwiftUI, no Flutter. Embedded in Runner. Companion set by `WKCompanionAppBundleIdentifier` in `ios/PenchantWatch/Info.plist` |
| PenchantWatchWidgets (complications) | `ios/PenchantWatchWidgets/` | watchOS 10 | 167 | WidgetKit extension inside the watch app |
| Runner (Mac app) | `macos/Runner/`, plus shared files from `ios/Runner` and `ios/PenchantWidgets` | macOS 12; 14 for the widgets | 868 own | `macos/Runner.xcodeproj/project.pbxproj:281` and `:295` point the groups at `../../ios/PenchantWidgets` and `../../ios/Runner` |
| PenchantWidgets (Mac widget extension) | Only `Info.plist` and entitlements in `macos/PenchantWidgets/`; the Swift comes from `ios/PenchantWidgets/` | macOS 14 | shared | Builds only `LastWeekWidget` and `LogWidget` (`ios/PenchantWidgets/PenchantWidgets.swift:7-16`) |
| PenchantMenuBar (Mac login item) | `macos/PenchantMenuBar/` | macOS 14 | 478 | `LSUIElement` (`macos/PenchantMenuBar/Info.plist`) |
| PenchantSync (Mac background app) | `macos/PenchantSync/` | macOS 14 | 102 | `LSBackgroundOnly`. Hosts a headless Dart engine |

There are 12,898 Swift lines in total under `ios/` and `macos/`, counted with `wc -l` and excluding generated
Flutter files.

## 2. Shared storage (App Group and other local stores)

The iPhone app, its widget extension, the watch app and the complications all name the App Group
`group.com.screendead.penchant` (each target's `.entitlements`). On the Mac the group is
`$(TeamIdentifierPrefix)com.screendead.penchant`, as `ios/PenchantWidgets/Snapshot.swift:7-11` notes. The
watch's group is a separate container on another device: the same identifier does not share data across devices
(platform behaviour; the code reflects it, since the watch gets everything through WatchConnectivity). The
iPhone keeps `watch.train` and the watch keeps a key of the same name, but they are separate stores.

### iPhone and Mac App Group

| Key or file | Type | Writer | Readers | Shape and citation |
| --- | --- | --- | --- | --- |
| `widgets.snapshot` | JSON string (UserDefaults) | Dart via `widgets` channel `save` (`ios/Runner/WidgetBridge.swift:46`) | Widgets, intents, WatchLink, menu bar | `Snapshot` (`ios/PenchantWidgets/Snapshot.swift:14`). Built by `widgetSnapshot` (`lib/data/widget_snapshot.dart:13`, version 1). Fields: `version`, `uid`, `days` (7 day keys), `habits[]` {`id`, `name`, `unitOne`, `unitOther`, `slot`, `style`, `week`, `weekEntries`, `entries30`}, `top` (8 ids by 30-day count). Unarchived, unlocked habits only (`lib/data/widget_snapshot.dart:40`) |
| `log-queue.json` | JSON file in the group container | Widgets, controls, Siri, Night out +1, menu bar, WatchLink | Dart flush, PenchantSync | `[QueuedLog]` {`op` log/delete, `id` (20-char Firestore-style id), `uid`, `viceID`, `createdAt` ms, `via`?} (`ios/PenchantWidgets/LogQueue.swift:13`, `:195`). Every read-modify-write uses `NSFileCoordinator` (`:213`). The Dart twin is `lib/data/queued_log.dart:41` |
| `widgets.lastLog` | JSON Data | Log intents, menu bar | Widgets (Undo, "What was going on?") | `LastLog` {`id`, `viceID`, `at`, `asked`?}. Undo window 5 s, ask window 5 min (`ios/PenchantWidgets/LogQueue.swift:41-44`) |
| `nightOut.night` | JSON Data | NightOut | Night +1 intent, NightChannel | `NightRecord` (`ios/PenchantWidgets/NightOut.swift:23`, `ios/PenchantWidgets/NightPlan.swift:28`) |
| `train.standing` | JSON string | Dart via `workouts` channel `standing` (`ios/Runner/WorkoutChannel.swift:442`) | `TrainStandingWidget` | `TrainStanding` v1 {`level`, `progress`, `toNext`, `streak`, `owed`, `next` {`title`, `at` ms, `minutes`}} (`ios/PenchantWidgets/TrainCues.swift:65-67`) |
| `watch.train` | Data | Dart via `live_workout` `publishToday` (`ios/Runner/LiveWorkoutChannel.swift:79`) | WatchLink, sent to the watch | `TrainToday` JSON (`ios/Runner/WatchLink.swift:156`) |
| `watch.seen` | JSON Data | WatchLink | WatchLink | `WatchSeen`: the last 200 watch log ids, with an undone flag (`ios/Runner/WatchLink.swift:121`, `:152`) |
| `watch.ledger` | JSON Data | WatchLink | WatchLink | `[WatchLedgerEntry]`: writes the snapshot does not show yet (`ios/Runner/WatchLink.swift:153`) |
| `menubar.heartbeat` | Double (seconds) | Menu bar, every 60 s | Mac widgets (`QueuedWait`) | `ios/PenchantWidgets/LogQueue.swift:122`. Counts as stale after 10 min |
| `menubar.flushOutcome` | String | PenchantSync on quit | Menu bar | `flushed`, `retry` or `blocked`: the names of `BackgroundFlushOutcome` (`lib/widget_bridge/widget_bridge.dart:95`, `ios/PenchantWidgets/LogQueue.swift:110`, `macos/PenchantSync/PenchantSyncApp.swift:97`) |

### Watch App Group (on the watch)

| Key | Content | Citation |
| --- | --- | --- |
| `watch.context` | The last `WatchContext` received | `ios/PenchantWatch/WatchStore.swift:8` |
| `watch.outbox` | `[WatchLog]` made on the watch, kept until counted (3 days at most) | `ios/PenchantWatch/WatchStore.swift:9`, `ios/PenchantWatch/WatchModel.swift:109` |
| `watch.train` | The last `TrainToday` received | `ios/PenchantWatch/WatchStore.swift:10` |
| `watch.train.active` | `TrainActive` for a workout under way, so it survives a relaunch | `ios/PenchantWatch/WatchStore.swift:11` |

### Not in the App Group

- `trainWatchPlanIds`, in standard UserDefaults: maps WorkoutKit plan UUIDs to session ids for 90 days
  (`ios/Runner/WorkoutChannel.swift:81`, `:272-280`).
- StepSounds preferences (sounds, voice, speaker), in standard UserDefaults (`ios/Runner/WorkoutChannel.swift:487-492`).
- Places: an "asked for Always" flag, in standard UserDefaults (`ios/Runner/PlacesChannel.swift:165`).
- Health anchored-sync state, in Caches so that iCloud never backs it up (`ios/Runner/HealthChannel.swift:1030-1040`).
- The backup export temp folder (`ios/Runner/AppDelegate.swift:217`).

### Darwin notifications and URL scheme

- `com.screendead.penchant.log-queue-changed`, posted by whichever process changes the queue
  (`ios/PenchantWidgets/LogQueue.swift:100`, `:273`).
- `com.screendead.penchant.menubar.show`, posted by the Mac app at launch (`ios/PenchantWidgets/LogQueue.swift:115`).
- The URL scheme `com.screendead.penchant` (both Runners' `Info.plist`), with two hosts:
  - `what-was-going-on/<activityID>` (`EntryLink`, `ios/PenchantWidgets/LogQueue.swift:83`)
  - `log/<habitID>`, used on the watch only (`WatchHabitLink`, `ios/PenchantWatch/WatchModel.swift:236`)

## 3. Apple Watch: habit logging over WatchConnectivity

### What the watch is

The watch app has two pages, habits and Train (`ios/PenchantWatch/TrainRoot.swift:3`). It holds no key, Auth token
or journal entry, only the iPhone's last context and its own outbox (`ios/PenchantWatch/WatchStore.swift:3-6`).

On the habits page, a tap on a row creates a `WatchLog` with an id made on the watch (`ios/PenchantWatch/WatchSession.swift:63`). It
plays a success haptic, then hands the log to `transferUserInfo` (`ios/PenchantWatch/WatchSession.swift:95`). Undo is offered for
8 s (`ios/PenchantWatch/WatchModel.swift:106`). It cancels a transfer that has not left (`ios/PenchantWatch/WatchSession.swift:80`); if the transfer
has left, it sends an undo message instead. A log the iPhone has not counted after 20 s is shown as waiting
(`ios/PenchantWatch/WatchModel.swift:108`). When the context's day is not today, each row counts only this watch's own logs
(`ios/PenchantWatch/WatchModel.swift:209-216`).

### WatchConnectivity keys

| Key | API | Direction | Payload | Sent when | Unreachable or offline |
| --- | --- | --- | --- | --- | --- |
| `context` | `updateApplicationContext` | iPhone to watch | JSON `WatchContext` v1 {`version`, `uid`?, `day`, `habits[]` {`id`, `name`, `unitOne`, `unitOther`, `slot`, `style`, `today`}, `received[]`} (`ios/PenchantWatch/WatchModel.swift:9-41`). At most 8 habits (`ios/Runner/WatchLink.swift:81`); `received` holds up to 60 ids | On snapshot save, clear, `removeLogs`, each watch message, activation, watch state change, and `publishToday` (`ios/Runner/WatchLink.swift:178-198`, `:294-310`, `ios/Runner/LiveWorkoutChannel.swift:86`). Skipped unless the session is activated, paired and the watch app installed (`ios/Runner/WatchLink.swift:205`), and when the context equals the last one sent | Each send replaces the last whole. The system delivers the latest when the devices meet. The watch keeps the last one received (`watch.context`) |
| `train` | Same `updateApplicationContext` dictionary as `context` | iPhone to watch | `TrainToday` JSON Data: at most 4096 bytes and 6 sessions (`ios/PenchantWatch/TrainModel.swift:15-18`) | Alongside `context`, only when signed in and the list is for the context's day (`ios/Runner/WatchLink.swift:213-221`) | If the combined context is refused, the habits are sent without `train` (`ios/Runner/WatchLink.swift:226-232`). No `train` key means no sessions (`ios/PenchantWatch/WatchSession.swift:156-158`) |
| `op`, `id`, `uid`, `viceID`, `at` | `transferUserInfo` | Watch to iPhone | `WatchMessage` with `op` set to `log` or `undo` (`ios/PenchantWatch/WatchModel.swift:60-101`). Validated: 20-char alphanumeric id, uid and viceID 1-128 chars, viceID without `/`, `at` > 0 | At the tap, or when the session activates for taps made before (`ios/PenchantWatch/WatchSession.swift:88-104`) | Queued by the system and delivered even if the app ends. The watch outbox holds the log until a context counts it |
| `trainEnded` | `transferUserInfo` | Watch to iPhone | `LiveMessage` kind `e` | At workout end, beside the mirrored message (`ios/PenchantWatch/TrainWorkout.swift:574`) | Always arrives later. The iPhone drops it if it is not newer than the last end (`ios/Runner/LiveWorkoutChannel.swift:391-398`) |
| `trainFailed` | `sendMessage`, or `transferUserInfo` if unreachable or the send fails | Watch to iPhone | `LiveMessage` kind `f`, with `why` set to `health` or `failed` | A start asked from the phone did not begin (`ios/PenchantWatch/TrainWorkout.swift:170-192`) | The iPhone ignores it once older than 120 s (`ios/Runner/LiveWorkoutChannel.swift:353`) |
| `trainCue` | `sendMessage` | iPhone to watch | `LiveMessage` kind `cue` | Every Dart `cue`, alongside the mirror (`ios/Runner/LiveWorkoutChannel.swift:197-208`) | Sent only while reachable; otherwise dropped. The watch keeps the higher `n` of the two roads (`ios/PenchantWatch/TrainWorkout.swift:355-359`) |
| `trainMark` | `sendMessage` | Watch to iPhone | `LiveMessage` kind `m` {`s`, `w`: soon or now} | Each step begins or nears its end (`ios/PenchantWatch/TrainWorkout.swift:396-404`) | Reachable only. It wakes the iPhone app in the background. The iPhone sounds each mark once and drops marks older than 20 s (`ios/Runner/LiveWorkoutChannel.swift:492`) |
| `trainState` | `sendMessage` | Watch to iPhone | `LiveMessage` kind `s` | When the mirror is not linked (`ios/PenchantWatch/TrainWorkout.swift:296-313`) | Reachable only. It lets the iPhone treat the workout as running without a mirror (`ios/Runner/LiveWorkoutChannel.swift:465-484`) |

### What the iPhone does with a watch log

- It adopts the watch clock time, but never a time later than its own clock (`ios/Runner/WatchLink.swift:251`).
- It drops an id it has already taken (`WatchSeen.take`).
- It adds the log to `LogQueue` with `via: "watch"`, then tells Night out and reloads the widgets
  (`ios/Runner/WatchLink.swift:245-275`).
- It honours an undo only for a log it took and has not already undone. The undo goes through `LogQueue.undo`.
- From then on, the log is written exactly as a widget's is (section 5), with `loggedVia: watch`
  (`lib/widget_bridge/log_queue.dart:117-125`).
- `loggedVia` is sealed content, not a plaintext field (`lib/data/activity_content.dart:17`, `:27`).

### Watch totals

The iPhone computes the watch's totals in `WatchContext.build` (`ios/Runner/WatchLink.swift:87-114`). It starts
from the snapshot's column for today. It adds the queue's unwritten logs and the ledger of writes made after the
last snapshot, and subtracts unmatched deletes. `WatchTally` (`ios/Runner/WatchLink.swift:41-77`) tracks what a
foreground flush wrote. The headless flush saves no snapshot.

### Complications

- One widget, `habit-today`, in four families: circular, corner, inline and rectangular
  (`ios/PenchantWatchWidgets/Complications.swift:160-165`).
- It shows one habit's total from the watch store and reloads at local midnight.
- A tap opens the app on that habit through `WatchHabitLink` (`ios/PenchantWatchWidgets/Complications.swift:98`,
  `ios/PenchantWatch/PenchantWatchApp.swift:19`).
- It cannot log directly: accessory widget buttons are iPhone and iPad only (`ios/PenchantWatchWidgets/Complications.swift:5-9`).
- When the habit list changes, the watch calls `invalidateConfigurationRecommendations` (`ios/PenchantWatch/WatchSession.swift:115`).

### Background wake

`.backgroundTask(.watchConnectivity)` takes the context and holds for up to 5 s
(`ios/PenchantWatch/PenchantWatchApp.swift:35`, `ios/PenchantWatch/WatchSession.swift:123`).

## 4. Apple Watch: Train workouts

There are three separate routes.

| Route | Who starts | Mechanism | Citation |
| --- | --- | --- | --- |
| Wrist start | Tap on one of today's sessions on the watch | Watch `HKWorkoutSession` and `HKLiveWorkoutBuilder`, mirrored to the iPhone | `ios/PenchantWatch/TrainWorkout.swift:71` |
| Phone start | Dart `start` on `live_workout` | `HKHealthStore.startWatchApp(toHandle:)` launches the watch app. The watch guesses the session from the activity, and the first `begin` message names it | `ios/Runner/LiveWorkoutChannel.swift:283-330`, `ios/PenchantWatch/TrainWorkout.swift:83-99` |
| Scheduled plans | Dart `scheduleWeek` on `workouts` | WorkoutKit `WorkoutScheduler` puts plans in Apple's Workout app. Plan UUIDs are a name-based hash of the session id. `completedIds` reads completed plans and the HK workouts carrying a plan | `ios/Runner/WorkoutChannel.swift:128-148`, `:286-298`, `lib/train/watch_workouts.dart:159` |

### Workout facts (wrist and phone starts)

- The watch owns the workout. It records the workout and saves it to Health with brand metadata and
  `PenchantSession` = the session id (`ios/PenchantWatch/TrainWorkout.swift:547-548`, `ios/PenchantWatch/TrainHealth.swift:24`).
- The iPhone tells its own workouts from others by that key or the watch bundle id (`ios/Runner/HealthChannel.swift:576`, `:631`).
- Health access: share workouts; read heart rate and active energy (`ios/PenchantWatch/TrainWorkout.swift:118-126`).
  The iPhone asks for the same set.
- The watch checks the stop ceiling itself (`StopCeiling`, `ios/PenchantWatch/TrainModel.swift:266`): a 20 s window
  of at least 3 readings. It then shows a stop screen with strong haptics and never ends the workout on its own
  (`ios/PenchantWatch/TrainWorkout.swift:499-523`).
- It sends readings to the iPhone at most every 3 s (`:36`).
- A wrist end before 60 s is not saved (`:38`).
- It moves through the steps ahead by itself while the iPhone sleeps (`TrainCue.shown`, `ios/PenchantWatch/TrainModel.swift:150`).
- It taps on each step and warns before a timed step ends (`TrainTaps`, `ios/PenchantWatch/TrainWorkout.swift:678`).
- During a workout it silences the iPhone's step notifications, which carry thread `train-player` (`:715`).
- It recovers a running workout after a crash (`:102`, `:724`).
- `WKBackgroundModes` is `workout-processing` (`ios/PenchantWatch/Info.plist`).

### Mirrored-session messages (HealthKit `sendToRemoteWorkoutSession`, not WatchConnectivity)

All messages are `LiveMessage` JSON with short keys (`ios/PenchantWatch/TrainModel.swift:184-261`). A message whose
kind is unknown is dropped (`:256`), and unknown keys are ignored. The Dart twin is `lib/train/live/live_wire.dart`.
One fixture, `test/train_live_fixture.json`, is read by both sides' tests.

| `t` | Direction | Fields used | Meaning |
| --- | --- | --- | --- |
| `hello` | iPhone to watch | none | A new mirrored session; the watch replies with its state |
| `begin` | iPhone to watch | `id`, `title`, `kind`, `ceiling`, `max` | Which session this is |
| `cue` | iPhone to watch | `cue` (`TrainCue`: `n` Int64, `title`, `label`, `ends`, `left`, `total`, `set`, `sets`, `lo`, `hi`, `next`, `paused`, `s`, `now`, `ahead[]`, `more`, `taps`) | The step to show |
| `end` | iPhone to watch | `save` | End the workout, optionally without saving |
| `clear` | iPhone to watch | none | Dismiss the stop screen |
| `v` | Watch to iPhone | `at`, `bpm`, `kcal`, `st`, `t0`, `by` | Vitals |
| `s` | Watch to iPhone | `st`, `t0`, `by`, `at`, `ceiling` | State |
| `c` | Watch to iPhone | `c`: pause, resume, done, next or end | A wrist command |
| `stop` | Watch to iPhone | `bpm`, `at`, `ceiling` | Ceiling breached |
| `e` | Watch to iPhone | `save`, `secs`, `avg`, `peak`, `kcal`, `at` | Ended |
| `m` | Watch to iPhone | `s`, `w`, `at` | Step mark |
| `f` | Watch to iPhone | `id`, `why`, `at` | Phone start failed (WatchConnectivity only) |

### Link resilience

- Each new mirrored session gets `hello`, plus the last `begin` and `cue`. If an `end` is still pending, it is
  re-sent and the activity stopped (`ios/Runner/LiveWorkoutChannel.swift:402-427`).
- The watch retries mirroring up to 6 times, 5 s apart (`ios/PenchantWatch/TrainWorkout.swift:257-272`, `:643-654`).
- While no Dart listener is attached, the iPhone holds events for Dart, keeping up to 720 readings
  (`ios/Runner/LiveWorkoutChannel.swift:93-130`).
- The start deadlines are 25 s for the watch app to open and 30 s for the mirror to arrive (`:138`, `:141`).
- Mirroring needs iOS 17. Runner targets iOS 15, so the code sits behind availability checks (`:12-13`).

### Watch-only Train UI (SwiftUI)

- Today's list, workout metrics, heart zones, step bar, controls, stop screen and summary
  (`ios/PenchantWatch/TrainViews.swift`).
- `-penchantDemo` launch flags render each state with made-up data (`ios/PenchantWatch/TrainWorkout.swift:729-752`,
  `ios/PenchantWatch/WatchSession.swift:166-205`).

## 5. Logging from outside the app: the queue and its flush

1. A widget button, a control, Siri, the Night out +1, the menu bar or WatchLink appends a `QueuedLog` and posts
   the Darwin notification (`ios/PenchantWidgets/LogQueue.swift:236-247`, `:273-281`).
2. A running app hears the notification and invokes `flush` on the `widgets` channel (`ios/Runner/WidgetBridge.swift:124-185`).
3. Dart reads `pendingLogs` and writes each log through `TrackerWrites.recordActivity`, or `deleteActivity` for a
   delete. It writes only logs past the 7 s hold (`lib/data/queued_log.dart:97`, `ios/PenchantWidgets/LogQueue.swift:187`).
   The write uses the queued id as the document id and the tap time as `createdAt`
   (`lib/widget_bridge/log_queue.dart:116-127`).
4. Dart then calls `removeLogs`.

### When the app is not running

- **iOS.** Log intents adopt `LiveActivityIntent`, so iOS runs them in the app's process
  (`ios/PenchantWidgets/LogIntents.swift:121-133`). `BackgroundFlush` waits out the hold under a background
  task, then flushes in a headless engine with the `backgroundFlushMain` entrypoint
  (`ios/Runner/WidgetBridge.swift:297-311`, `:400-401`, `lib/main.dart:119`). A `BGAppRefreshTask`
  (`com.screendead.penchant.flush-log-queue`, `ios/PenchantWidgets/LogQueue.swift:286`; `UIBackgroundModes`
  `fetch`) is the fallback. The run budget is 25 s (`ios/Runner/WidgetBridge.swift:311`).
- **Mac.** The menu bar helper hears the notification and launches PenchantSync once the hold has passed.
  PenchantSync runs `macSyncFlushMain` (`lib/main.dart:127`, `macos/PenchantSync/PenchantSyncApp.swift:60-70`)
  with a 40 s budget (`:35`). It leaves an outcome for the helper (`:92-101`).
- **Offline.** A run that cannot finish leaves logs queued. The same document id is written again on the next
  run, so nothing doubles (`ios/Runner/WidgetBridge.swift:423-427`). The Mac helper retries on network return
  and on wake, with a backoff of 1, 4, 15 and 40 minutes (`macos/PenchantMenuBar/PenchantMenuBarApp.swift:289-290`).
  A `blocked` outcome waits for the app (`:396-403`).

### Why outside processes never write

- None of these processes ever holds the journal key or an Auth token. Only Dart seals and writes
  (`ios/PenchantWidgets/LogQueue.swift:7-12`).
- A queued log always records one unit of the habit (`defaultQuantity`, `ios/PenchantWidgets/NightPlan.swift:28-30`).

## 6. Widgets, controls and Live Activities

| Surface | Kind | Families or placement | Data | Interaction | Citation |
| --- | --- | --- | --- | --- | --- |
| Last week | `LastWeek` static | iOS: system small to extra large, accessory circular, rectangular, inline. Mac: system small to extra large | Snapshot | None. Shows a notice while queued logs wait on the Mac | `ios/PenchantWidgets/LastWeekWidget.swift:46-63` |
| Log | `Log` with app-intent configuration | System small, medium, large | Snapshot plus queue, `LastLog` | Log one; Undo for 5 s; "What was going on?" link for 5 min. Picks up to 1, 3 or 8 habits, or the 30-day top | `ios/PenchantWidgets/LogWidget.swift:8-13`, `:71-77`, `:199-220` |
| Log control | `LogControl`, iOS 18 | Control Centre, Lock Screen, Action button | Snapshot | `LogOneIntent` for the chosen habit | `ios/PenchantWidgets/LogControl.swift:28-37` |
| Night out | Live Activity `NightAttributes` | Lock Screen and Dynamic Island | `NightRecord` in the group | +1 (`NightLogIntent`, runs even while locked: `authenticationPolicy .alwaysAllowed`) | `ios/PenchantWidgets/NightOut.swift:10-20`, `:141-167`, `ios/PenchantWidgets/NightWidget.swift:116` |
| Train session | Live Activity `TrainSessionAttributes` | Lock Screen and Dynamic Island | Pushed by Dart `sessionCue` and `sessionEnd` | None | `ios/PenchantWidgets/TrainCues.swift:11-58`, `ios/PenchantWidgets/TrainWidgets.swift:8` |
| Training standing | `TrainStandingWidget` static | System small, medium, accessory rectangular | `train.standing` | None | `ios/PenchantWidgets/TrainWidgets.swift:161-169` |
| Watch complication | `habit-today` | See section 3 | Watch store | Opens the app on the habit | `ios/PenchantWatchWidgets/Complications.swift:160` |

### Live Activity facts

- Both Live Activities update locally only (`pushType: nil`, `ios/PenchantWidgets/NightOut.swift:68`).
- A night ends at 06:00 local time, or 8 h after the start, whichever comes first
  (`ios/PenchantWidgets/NightPlan.swift:8-22`).
- At launch, nights that no longer belong are ended (`ios/Runner/AppDelegate.swift:28`), and so are Train
  activities (`:30`).
- Night out is iPhone only.
- The Lock Screen shows the habit's name only if the person chose it at start (`ios/PenchantWidgets/NightOut.swift:17`).

### Theme

The native surfaces use only the Day Dial palette, hand-copied from `lib/design/tokens.json`
(`ios/PenchantWidgets/Theme.swift:11-12`, `ios/PenchantWatch/WatchTheme.swift:3-5`). No Swift file under `ios/`
or `macos/` mentions Neon or Terminal (grep). The Terminal and Neon themes therefore exist only in Dart today.

## 7. Siri, Shortcuts and App Intents

| Intent | Where it runs | Phrases or role | Data path | Citation |
| --- | --- | --- | --- | --- |
| `LogOneIntent` | App process on iOS; extension or app on the Mac | "Log {habit} in Penchant", "Log one in Penchant"; also widget buttons and the control | Queue, as in section 5 | `ios/PenchantWidgets/LogIntents.swift:60-89`, `ios/Runner/AppShortcuts.swift:13-20` |
| `UndoLogIntent` | Same | Widget Undo only (not discoverable) | Queue delete | `ios/PenchantWidgets/LogIntents.swift:92-119` |
| `NightLogIntent` | App process | Night +1 only | Queue | `ios/PenchantWidgets/NightOut.swift:141` |
| `AskJournalIntent` | Opens the app (iOS) | "Ask Penchant", and others | Question held in memory and handed to Dart over `ask_question` `take`; at most 300 UTF-16 units | `ios/Runner/AppShortcuts.swift:50-121` |
| `TellCoachIntent` | Opens the app (iOS) | "Tell my coach in Penchant", and others | Words held in memory and handed to Dart over `coach_words`; at most 1000 units | `ios/Runner/AppShortcuts.swift:127-195` |

- `HabitEntity` and `HabitQuery` read habits from the snapshot (`ios/PenchantWidgets/LogIntents.swift:9-42`).
- Each snapshot save refreshes the shortcut parameters (`ios/Runner/WidgetBridge.swift:55-58`).

## 8. Method channels (Flutter to native)

Each channel exists only because the UI is Flutter. The table records what each one does natively, which a Swift app
would call directly (inferred).

| Channel | Swift | Dart | Methods | Purpose |
| --- | --- | --- | --- | --- |
| `widgets` | `ios/Runner/WidgetBridge.swift:16` (iOS and Mac) | `lib/widget_bridge/widget_bridge.dart` | `save`, `clear`, `pendingLogs`, `removeLogs`, `backgroundDone`, `log` (Mac); native to Dart: `flush` | Snapshot and queue |
| `entry_prompt` | `ios/Runner/WidgetBridge.swift:193` | `lib/widget_bridge/entry_prompt.dart` | `take`; native to Dart: `changed` | "What was going on?" link |
| `live_workout` plus `/events` | `ios/Runner/LiveWorkoutChannel.swift:15-16` | `lib/train/live/live_channel.dart` | `publishToday`, `availability`, `requestAccess`, `accessAnswer`, `status`, `start`, `cue`, `pause`, `resume`, `clear`, `end`; events of the `LiveMessage` maps plus `fail` | Watch workout |
| `workouts` | `ios/Runner/WorkoutChannel.swift:20` | `lib/train/watch_workouts.dart`, `player/player_effects.dart`, `player/player_cues.dart`, `settings/session_cues.dart`, `rewards/standing_widget.dart` | `isAvailable`, `requestAccess`, `scheduleWeek`, `preview`, `completedIds`, `keepAwake`, `chime`, `stepSound`, `cuePrefs`, `sessionCue`, `sessionEnd`, `stepAlerts`, `stillGoing`, `standing` | WorkoutKit, step sounds and speech, step notifications (ids 7000-7099), Train Live Activity, standing widget |
| `night_out` | `ios/Runner/NightChannel.swift:8` | `lib/night_out/night_out.dart` | `status`, `start`, `reconcile`, `end` | Night Live Activity |
| `ask_question`, `coach_words` | `ios/Runner/AppShortcuts.swift:96`, `:170` | `lib/ask/ask_from_siri.dart`, `lib/train/coach/siri.dart` | `take`; native to Dart: `changed` | Siri hand-off |
| `health` | `ios/Runner/HealthChannel.swift:11` | `lib/insights/health_source.dart`, `lib/health_write/health_write.dart`, `lib/mood/state_of_mind.dart`, `lib/train/session_heart.dart`, `lib/train/rewards/rewards_source.dart` | About 20 methods (read daily values, samples, workouts, heart-rate series; write and delete entries and State of Mind; anchored `changes`) | HealthKit. Background-delivery observers start at launch (`:1193`). Day arithmetic in `HealthDays.swift` imports no HealthKit |
| `calendar`, `reminders` | `CalendarChannel.swift` (iOS and Mac), `RemindersChannel.swift` | `lib/insights/calendar_source.dart`, `reminders_source.dart` | `access`, `requestAccess`, `events` / `reminders` | Times only, never titles |
| `places`, `photos` | `PlacesChannel.swift`, `PhotosChannel.swift` | `lib/insights/places_source.dart`, `photos_source.dart` | `access`, `requestAccess`, `start`, `take`, `ack`, `mapSnapshot`, native `reported` / `read`, `near`, native `progress` | Visit monitoring starts at launch (`ios/Runner/PlacesChannel.swift:25`) |
| `speech` | `SpeechChannel.swift` (iOS and Mac) | `lib/say_it/speech.dart` | `available`, `requestAccess`, `start`, `stop`, `speak`, `stopSpeaking` | On-device recognition only |
| `sentence_embedding` | `SentenceEmbeddingChannel.swift` (iOS and Mac) | `lib/notes/note_meaning.dart` | `available`, `embed` | NaturalLanguage embeddings |
| `label` | `LabelChannel.swift` | `lib/label/label_source.dart` | `read` | Vision text from a photo |
| `household_scan` | `HouseholdScanChannel.swift` | `lib/household/qr_scanner.dart` | `scan` | QR scanner |
| `coach_photos` | `ios/Runner/CoachPhotosChannel.swift`, `macos/Runner/CoachPhotosChannel.swift` | `lib/train/photos/photo_source.dart` | iOS: `camera`, `library`, `share`; Mac: `library`, `paste`, `drops`, `share`, native `dropped` | Re-encoded by `CoachPhotoEncoder.swift` (pure Swift, both apps) |
| `power` | `PowerChannel.swift` (separate iOS and Mac copies) | `lib/providers/power_provider.dart` | `state`; native `changed` | Low Power Mode and thermal state |
| `secret_clipboard`, `device_auth`, `backup_files` | `ios/Runner/AppDelegate.swift:131-331`, `macos/Runner/MainFlutterWindow.swift:52-194` | `lib/journal_key/secret_clipboard.dart`, `lib/app_lock/device_auth.dart`, `lib/backup/backup_service.dart` | `copy`; `status`, `authenticate`; `save`, `pick` | Key copy, app lock, backup file panels |
| `penchant/auth_fields/<id>` (platform view) | `macos/Runner/AuthFieldPlatformView.swift:12` | `lib/widgets/native_auth_field.dart` | `layout`, `setText`, `configure`, `setObscured`, `focus`, `blur`; native `changed`, `focusChanged`, `tab`, `submitted` | Native AppKit sign-in fields: a workaround for Flutter on macOS (`platform.md`) |

## 9. Mac helpers

### PenchantMenuBar

- A login item registered by the app with `SMAppService.loginItem` (`macos/Runner/AppDelegate.swift:49-79`).
- It lists the snapshot's habits with today's counts. A click queues a log; Undo and "What was going on?" follow
  (`macos/PenchantMenuBar/PenchantMenuBarApp.swift:85-112`).
- It polls the group once a second while open (`:72-78`).
- It writes the heartbeat (`ios/PenchantWidgets/LogQueue.swift:117-133`).
- It exits when its bundle on disk has been replaced, or when it belongs to another copy of the app (`Staleness`,
  `macos/PenchantMenuBar/PenchantMenuBarApp.swift:253`).
- It launches PenchantSync to flush (`FlushLauncher`, `:281`).

### PenchantSync

- A background-only app that cannot be activated (`macos/PenchantSync/PenchantSyncApp.swift:18`).
- It loads the enclosing app's `App.framework` and runs Dart headless (`:60-70`).
- It shares the app's keychain access group, so the Auth session and journal key are the app's
  (`macos/PenchantSync/*.entitlements`, comment at `:8-11`).

### The Mac app itself

- It stays alive with no window, to keep flushing (`macos/Runner/AppDelegate.swift:95-97`).
- On quit it waits up to 4.5 s for Dart to confirm writes (`:30-35`).
- It handles `EntryLink` URLs (`:112-124`).

## 10. Already Swift, or lives in Dart

### Classification by import

| Group | Files | Flutter import | Carries over as Swift (by evidence) |
| --- | --- | --- | --- |
| Watch app and complications | All of `ios/PenchantWatch/`, `ios/PenchantWatchWidgets/` | None | Yes: no Flutter dependency |
| Shared wire models | `WatchModel.swift`, `TrainModel.swift` (Foundation only), `TrainHealth.swift` | None | Yes. `tools/watch-model.test.sh` compiles them with `WatchLink.swift`, `Snapshot.swift` and `LogQueue.swift` and runs their tests on the Mac |
| Widget extension | All of `ios/PenchantWidgets/` | None | Yes. `NightPlan.swift` has `tools/night-plan.test.sh` |
| WatchLink | `ios/Runner/WatchLink.swift` | None | Yes. It calls `LiveWorkoutChannel` statics and `LogQueue` |
| Pure helpers | `ios/Runner/HealthDays.swift`, `ios/Runner/CoachPhotoEncoder.swift` | None | Yes |
| Menu bar helper | `macos/PenchantMenuBar/PenchantMenuBarApp.swift` | None | Yes |
| Every channel file, both AppDelegates, PenchantSync | `ios/Runner/*Channel.swift`, `WidgetBridge.swift`, `AppShortcuts.swift`, `AppDelegate.swift`, `macos/Runner/*`, `macos/PenchantSync/*` | `Flutter` / `FlutterMacOS` | The native work inside (HealthKit, WorkoutKit, EventKit, Vision and others) is Swift. The channel layer and engine hosting are Flutter-only |

Neither shell test is referenced by any workflow in `.github/workflows/` (grep). They run only by hand.

### Logic that lives only in Dart today (and that native code depends on)

| Logic | Dart | Native that depends on it |
| --- | --- | --- |
| Building the widget snapshot (ranking, 7-day columns, which habits show) | `lib/data/widget_snapshot.dart` | Widgets, watch context, menu bar, intents |
| Sealing and writing queued logs; hold and cancel rules (`readyLogs`); refusal handling | `lib/widget_bridge/log_queue.dart`, `lib/data/queued_log.dart` | Every outside log, watch logs included |
| Background flush entrypoints and outcomes | `lib/main.dart:118-127`, `lib/widget_bridge/background_flush.dart` | `BackgroundFlush`, PenchantSync, menu bar |
| Today's Train list for the watch, debounced | `lib/train/train_watch.dart:180`, `lib/train/live/live_wire.dart:42` | `watch.train` |
| Cue generation and the live-workout state machine | `lib/train/live/live_wire.dart:91`, `lib/train/live/live_workout.dart` | Watch cues, marks, step sounds |
| WorkoutKit session maps, completion matching | `lib/train/watch_workouts.dart`, `lib/train/train_watch.dart:150`, `:256` | `scheduleWeek`, `completedIds` |
| Night `base` and reconcile from journal entries | `lib/night_out/night_out.dart` | `NightRecord` |
| Standing figures, step alerts, Train Live Activity content | `lib/train/rewards/standing_widget.dart`, `lib/train/player/player_cues.dart` | Standing widget, Train activity, notifications |
| Entry prompt UI | `lib/widget_bridge/entry_prompt.dart` | `EntryLink` |

### Compatibility facts a rebuild must keep (from code)

- **Firestore documents.** A watch log becomes an activity whose document id is the watch-made 20-char id. It has
  the tap time as `createdAt`, one unit, and sealed `loggedVia: watch` (`lib/widget_bridge/log_queue.dart:117-125`).
- **Watch wire versions.** An installed watch app may be older or newer than the iPhone app. It drops a context
  whose version is not 1 (`ios/PenchantWatch/WatchModel.swift:53`) and ignores an unknown `LiveMessage` kind.
- **Saved Health workouts.** Health keeps `PenchantSession` metadata on saved workouts, which the iPhone reads
  back (`ios/Runner/HealthChannel.swift:631`).
- **Scheduled WorkoutKit plans.** Plan UUIDs come from a fixed namespace plus the session id
  (`ios/Runner/WorkoutChannel.swift:82`, `:256-268`). Plans already scheduled on a device carry those UUIDs
  (inferred: a different derivation would not match them in `completedIds`).

## 11. Where docs and code disagree

| Doc claim | Code | Note |
| --- | --- | --- |
| `docs/architecture/iphone-extras.md:18`: Log widget sizes include extra large | `ios/PenchantWidgets/LogWidget.swift:77` lists small, medium and large only. The intent declares an extra-large size (`:12`) that is never offered | Code wins |
| `ios/Runner/NightChannel.swift:4` names `lib/night_out/night_out_bridge.dart` | That file does not exist; the channel is used in `lib/night_out/night_out.dart:116` | Stale comment |
| `docs/architecture/iphone-extras.md:78` lists when the context is sent | Code also sends on activation, on watch state change and after `publishToday` (`ios/Runner/WatchLink.swift:294-310`, `ios/Runner/LiveWorkoutChannel.swift:86`) | Doc incomplete |

## 12. Open questions for the plan

1. The watch, widgets, intents and menu bar never write to Firestore; they only queue for the app. Should the
   queue stay the single write path for outside logs, or should a Swift app write directly from intents and
   helpers? Writing directly would mean a Swift sealing implementation that is byte-compatible with Dart's.
2. PenchantSync exists to host a headless Dart engine. Does a Swift Mac app still need a separate background
   process, or can the menu bar helper flush itself?
3. Should the watch wire keep `WatchContext` version 1 and the `LiveMessage` short keys exactly as they are, so
   an old watch app keeps working during the switch?
4. The native palettes are Day Dial only. Should widgets, complications and the watch follow the Terminal and Neon
   themes, which exist only in Dart today?
5. Should the watch get more than habit logging and Train, for example check-ins the statistical models need? Its
   context currently carries only the top 8 habits and today's sessions.
6. There are three watch workout routes (wrist start, phone start, WorkoutKit plans). Which stay?
7. Should `tools/watch-model.test.sh` and `tools/night-plan.test.sh` join CI before the rebuild touches the shared
   models?
8. Runner targets iOS 15 while every widget, Live Activity and mirroring feature needs iOS 17. Should a rebuild
   start at iOS 17 (or later) and drop the availability branches?
