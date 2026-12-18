# The Watch and the system surfaces

Owner's scope: the Apple Watch app and its complications and controls, iPhone widgets and controls, Live Activities
(the training session; Night out is cut), App Intents and Siri, HealthKit reads and writes, and the training player's
session engine with live heart-rate bounds. Also what must be seen on a device (the Simulators until a phone switches) before any of it counts.

Sources: `../keep-watch-and-widgets.md` (cited as **keep §n**), `docs/architecture/iphone-extras.md` and
`training.md`, the feature map (area and row, e.g. **training 13**), `../feature-map/debt-lessons.md` (**rule n**),
`../inputs-inventory.md` §7 (Health). Apple facts were checked on 2026-12-17 against Apple's WWDC25 sessions 275
(App Intents), 322 (workouts on iPhone), 334 (watchOS 26), 230 (AlarmKit) and the WWDC24 Live Activities session.
Apple's own "what's new" page already describes watchOS 27; nothing below needs anything past iOS and watchOS 26.
No Claude model is named here: the coach's models are `coach-brain.md`'s.

## 1. What the person sees

- **On the wrist.** The Watch app opens on today's habits with today's totals; a tap logs one, with Undo for 8 s. A
  second page lists today's sessions; a tap starts one as a workout. When the one check-in is due, it is the first row
  and can be answered on the wrist. A control in the Smart Stack, Control Centre or on the Action button logs one of a
  chosen habit in one tap. Complications show one habit's total. At a session's time the Smart Stack offers it.
- **On the Home and Lock Screens.** The Log widget (tap logs one, Undo, "What was going on?") and a "Next on your
  list" widget showing the top Need from Today. The Log control in Control Centre, on the Lock
  Screen and on the Action button.
- **While something is under way.** A running session on the Lock Screen and Dynamic Island with the step and its countdown; both appear on the Watch's
  Smart Stack too.
- **By voice.** "Log wine in Penchant" logs one and answers in a small card with Undo, without opening the app.
  No intent ever closes a running session. "Ask Penchant" and "Tell my coach" are cut (claude 10; `cut-list.md`, approved 2026-12-18).
- **Health.** Penchant asks for Health access at the moment a feature needs it, beside that feature, never at launch,
  and says "Connected" once granted. The only Health writes in the first build are workouts, from the person's
  first workout; habit and mood writes are cut (logging 5, mood 19; `cut-list.md`, approved 2026-12-18).
- **Training.** A session started on the phone, the Watch, by Siri or from a Need runs until the person ends it. No
  navigation, Siri phrase, notification tap or coach reply can end it (rule 8). With a Watch, heart rate is live and
  the Watch holds the stop ceiling. Without one, the app never mentions a Watch.

## 2. One rule for every surface: ask for an action, the iPhone app does it

Spine seam 1 says the Watch, widgets, controls and intents call actions; account 21 says no key lives on the wrist and
the iPhone writes. Both hold this way:

- **Every surface outside the app requests an action; the iPhone app process executes it.** A request is
  `ActionRequest { actionId, input, requestId, madeAt, via }`. `requestId` is the 20-character document id minted at
  the tap, so the write is idempotent (keep §10, "Compatibility facts"). `via` names the surface
  (`widget`, `watch`, `siri`, `control`, `night`) for the action's context; the sealed `loggedVia` it is stored as is
  one of the eight existing names (`widget` for all but the Watch, as today), which `logging-and-inputs.md` section 2
  maps (keep §3).
- **Where it runs.** Every intent a widget, control, Live Activity or Siri can fire is compiled into the app target
  and runs in the app's process: today by adopting `LiveActivityIntent` (keep §5); on iOS 26 also by declaring
  `supportedModes` as background (App Intents, WWDC25 session 275). Which of the two is needed for a widget-button
  intent to run in the app process on iOS 26 is to be proven on the device (inferred, not documented in what I read).
  In the app process the action goes through the store's durable outbox before it returns (rule 7), so a quit or no
  signal loses nothing.
- **No second queue.** Today's App Group `log-queue.json` exists because only Dart could seal (keep §5). In the
  rebuild the outbox is the store's (`data-sync-and-sealing.md`); this section builds no queue of its own. What stays
  in the App Group is what processes without the store need to read: the snapshot (below) and Night out's record.
  If an intent ever has to run outside the app process (a widget extension launched alone), it appends to the store's
  App Group handoff file in the same `ActionRequest` shape and the app drains it on its next run, exactly as the
  queue works now. **Seam: the store owns that file.**
- **The Watch** holds no key and no token (account 21, keep §3). It sends `ActionRequest`s over WatchConnectivity
  (§3); the iPhone's link turns them into actions. A Watch control runs on the Watch (session 334), so it too only
  makes a request.
- **The snapshot** is what widgets, controls, Siri's habit list and the Watch context read. It is one derived view
  computed by one function over the store (rule 1), written to the App Group on every store change that alters it,
  holding names, units, totals and the top Need's words. It is not sealed: widgets render on the Lock Screen without
  the key, so it stays plaintext in the App Group as today (keep §2), and holds only what the Lock Screen may show.
  Night out's "Tonight" default and the Need's neutral words keep it private (§6).

This answers keep open question 1: outside surfaces still never write Firestore themselves, but the app process acts
on their requests at once instead of waiting for a Dart flush.

## 3. The Apple Watch app

Kept and redone in SwiftUI for watchOS 26 (account 21 and logging 39: Keep; training 12 and 13: Keep). The current
watch code is already Swift with no Flutter (keep §10), but it is rewritten to the new design system and to share
packages with the iPhone app, not copied.

### What it shows

1. **Habits.** The top habits (up to 8, the snapshot's order), each with today's total and a +1. Undo for 8 s cancels
   a transfer still waiting, or sends an undo. A log the iPhone has not counted after 20 s shows as waiting; on a day
   the iPhone has not reported, rows count only this watch's own logs and say so (keep §3). Kept as is: none of it was
   exercised in UAT (logging 39), so behaviour is not changed without evidence.
2. **The check-in, when due.** The one check-in (`logging-and-inputs.md` designs its questions) appears first while
   it still counts, answerable on the wrist with the same choices as the phone. The models need answers near the
   random moment (feature map §3, "One check-in"); the wrist is where that moment is often met (inferred). Shown only
   when the iPhone says it can take the answer (`caps`, below). Allowed (Jack, 2026-12-18: Lock Screen and Watch
   answers, both).
3. **Today's sessions.** Up to 6, with Start (training 13). With no profile or no sessions the page is absent, not
   empty.

No Watch wording anywhere in the iPhone app for someone with no paired Watch: setup, the player and Needs read
`WCSession.isPaired` and `isWatchAppInstalled` and stay silent otherwise ([dan](../../uat/2026-12-17/dan.md),
[dan-2](../../uat/2026-12-17/dan-2.md); account 21; what-the-app-needs §3, "Workout app permission").

### The WatchConnectivity contract

The contract stays compatible; it changes only when both sides move. The watch app is embedded in the iPhone app, so
both update together, but an installed watch app can lag its phone (keep §10). Rules:

- `context` stays `WatchContext` version 1, with the same fields (keep §3). The watch drops any other version today,
  so a version bump would blank an older watch: never bump it. New things go under **new keys** in the same
  application-context dictionary, which an older watch ignores (inferred from `WatchSession.swift` reading only the
  keys it knows; to be confirmed by the round-trip test below).
- `train` stays `TrainToday` under 4096 bytes and 6 sessions; the combined context still falls back to habits alone if
  refused (keep §3).
- Watch to iPhone messages keep `op`, `id`, `uid`, `viceID`, `at` with `op` `log` or `undo` and the same validation.
- **New keys, each gated by `caps`.** The iPhone adds `caps: [String]` to the context. The watch offers a feature
  only when the phone lists it; the phone accepts a new `op` only from a watch that sent it under a cap it lists.
  Planned: `checkin` (context key: due check-in id, its window end and its choices; message `op: "checkin"` with the
  answer and the watch time). An old iPhone app ignores an unknown `op` (inferred from `WatchLink`'s validation; to
  be proven by test).
- `LiveMessage` keeps its short keys and kinds (`hello`, `begin`, `cue`, `end`, `clear`, `v`, `s`, `c`, `stop`, `e`,
  `m`, `f`), unknown kinds dropped, unknown keys ignored (keep §4). `n` stays `Int64` (keep §4, the arm64_32 decode bug).
- **One fixture both sides read.** `test/train_live_fixture.json` and a new `watch_context_fixture.json` are
  generated from the current Dart/Swift and checked by the new Swift tests on the phone and the watch (spine §6).

The wire models (`WatchContext`, `WatchMessage`, `LiveMessage`, `TrainCue`) live in one Swift package compiled into
the iPhone app, the watch app and both widget extensions, so there is one definition of each (rule 1).

### Wrist logging in one tap

Today logging from the face is two taps, because accessory widget buttons are iPhone and iPad only (keep §3). watchOS
26 adds **controls on Apple Watch**: Control Centre, the Smart Stack and the Action button on Ultra; a control from a
watch app runs its action on the Watch (session 334). So the rebuild adds a **Log control** on the Watch, configured
per habit with `AppIntentControlConfiguration`, which makes the same `entry.log` request as a row tap. This overrules
logging 40 ("as is") by adding to it: the complication stays, and one-tap logging from the wrist was the point of the
Watch rows. Buttons inside watch complications were not shown in what I read, so complications stay display-and-open.

### Complications and the Smart Stack

- `habit-today` in circular, corner, inline and rectangular, as today (logging 40). On watchOS 26 they become
  **configurable** on the face and in the Smart Stack (return no recommendations on 26, session 334).
- A **relevant widget** (RelevanceKit, Smart Stack only, session 334) offers "Next session" from shortly before a
  session's time and "Check-in due" while one counts. It reads the watch's last context; no new data.
- The iPhone's Live Activities appear in the Smart Stack without a watch app; each supplies a `.small` layout
  (`supplementalActivityFamilies`, WWDC24 Live Activities session) so it is not a truncated Lock Screen view.
- **Theme.** Native surfaces read the design system's tokens through the shared package, not hand-copied palettes
  (keep §6 "Theme"; rule 1). The app has three themes, Terminal, Neon and Paper (Jack, 2026-12-17); widgets and the
  Watch default to Paper and follow the app's choice, as `themes-and-design.md` section 9 designs (its own question
  on following the theme stays open there).

## 4. iPhone widgets and controls

The Last week widget (logging 36) and the standing widget (training 19) are cut (`cut-list.md`, approved 2026-12-18). The Last week row
below is kept as design for a later build.

Section 3 of the feature map ("Widgets") chose: keep the Log and Last week widgets as the free, fast path; the
standing widget becomes a "Next on your list" widget. That overrules training 19, which wanted one Today widget with
quick-logs inside it, because logging 35-36 keep the log widget as is and section 3 is the reconciled choice.

| Widget | Sizes | What it does | Verdict |
| --- | --- | --- | --- |
| Log | Small, medium, large (keep §11: no extra large) | Buttons for 1, 3 or 8 chosen habits, else the 30-day top; Undo for 5 s; "What was going on?" for 5 minutes, opening the entry's note in the app | Logging 35, Keep |
| Last week | Small to extra large; Lock Screen circular, rectangular, inline | Each habit over 7 days | Logging 36, Keep |
| Next on your list | Small, medium; Lock Screen rectangular | The top Need's neutral words ("Session at 18:00", "Check-in") and, where the Need resolves by a tap, that tap as a button (Mark done, the check-in's first choice) | Training 19 via feature map §3 |
| Log control | Control Centre, Lock Screen, Action button | Logs one of the habit chosen when added | Logging 37, Keep |

- **Interactive widgets log through actions.** Every button is `Button(intent:)` on an intent from §6's catalogue,
  so a widget tap, a Siri phrase and a Watch tap are the same action (rule 3, seam 1). The Next widget's button runs
  the Need's own action (spine seam 3); the widget never computes a Need itself (rule 1).
- **Words on the Lock Screen.** Widgets and the Next widget name habits, which they do today. The Next widget never
  shows an amount, a mood or a note; a Need's widget words are a separate, neutral field the Needs engine supplies.
  **Seam: `today-and-needs.md` gives each Need a `lockScreenWords`.**
- Training has no standing number (Jack, 2026-12-17: "Drop the number, keep the rest"), so the Next widget's medium
  size shows the week streak and the owed count under the Need, never a score or level (training 18).
- Reload: on every snapshot write, at midnight, and at the end of the Undo and "What was going on?" windows (keep §6).

## 5. Live Activities

Both stay local: no push token, `NSSupportsLiveActivities` only (keep §6). Both carry names and counts only
(training 11).

**Night out** (logging 31) is cut (`cut-list.md`, approved 2026-12-18). The design, kept for a later build: started from a habit's page or by asking the coach ("start a night on beer"). The
Lock Screen says "Tonight" unless the person chose to show the habit's name. +1 runs locked (`.alwaysAllowed`
authentication policy, keep §6) and goes through the same `entry.log` action with `via: night`; starting and ending are
`nightOut.start` and `nightOut.end`. The night ends at the first
06:00 at least an hour away or 8 hours after the start; the 8-hour figure is the current code's (`NightPlan.swift`)
and ActivityKit's limit as the architecture doc states it, not re-checked against Apple's docs today. One night at a
time. On the Watch it appears in the Smart Stack; whether its +1 runs there and where is to be proven on a device
(inferred that the intent runs on the iPhone, as Live Activities come from the iPhone).

**The training session** (training 11, Keep). Step name, label, next step, and the countdown drawn with the system
timer so it ticks without updates; the over-time state counts up past a last step that runs on (training.md, "The
player outside the app"). On iOS 26 the "needs iOS 17" gate goes (feature map §7, first build). Added: Pause/Resume
and Done-for-a-set buttons on the activity, each an intent to the session host (§8), since a set waits for Done and
today the person must unlock to give it. A `.small` layout for the Watch's Smart Stack, hidden while the watch app
itself runs that session's workout (the watch shows its own face).

**Step alerts while locked** keep their present form: at most 12 local notifications for the clock's own step changes
in the next 15 minutes, plus one "Still going?" 30 minutes past a run-on last step (training.md). AlarmKit was
considered (it breaks through Silent and Focus and gives a countdown Live Activity, session 230) and not chosen: it
needs its own permission, would sound through a Focus for a rest ending, and one developer report says alarms fire
late on locked iOS 26 devices. Decided on the lean (Jack, 2026-12-18): ordinary notifications.

## 6. App Intents and Siri

One catalogue of intents, each a thin wrapper on an action from `coach-kit-and-actions.md` (seam 1); none writes
anything itself. Compiled into the app target (App Intents may now live in a Swift package, session 275), so the
watch, widgets and app share them.

| Intent | Phrases | Mode | Result |
| --- | --- | --- | --- |
| `LogHabitIntent(habit, amount = 1)` | "Log {habit} in Penchant", "Log one in Penchant" | Background | `entry.log`. Result snippet: "Logged 1 glass of wine" with Undo, as an interactive snippet (`SnippetIntent`); also `UndoableIntent`, so the system undo gesture works |
| `UndoLastLogIntent` | none (widgets, snippet) | Background | Removes the request's entry inside its window |
| `NightPlusOneIntent` | none (Live Activity) | Background, `.alwaysAllowed` | `entry.log`, `via: night` |
| `CoachIntent(words)` | "Ask Penchant", "Tell my coach in Penchant", and the others both have today | Dynamic foreground | See below |
| `StartSessionIntent(session?)` | "Start my session in Penchant" | Foreground | `session.start`: starts the session host (§8); refuses with words if one is running |
| `SessionControlIntent(op)` | "Pause my workout", "Next step" (Penchant phrases) | Background | `session.pause`, `.resume`, `.next`, `.setDone` on the running session |
| `CheckInIntent(answer)` | none (notification, Watch, Next widget) | Foreground (opens the app on the answer) until Jack allows background answers and the M0 probe passes (`data-sync-and-sealing.md` section 4) | `checkIn.answer` for the due check-in |
| `OpenPlaceIntent(place)` | "Open Today in Penchant", and the other places | Foreground (`onAppIntentExecution` navigation) | `place.open`; over a running session it opens above the player, never in place of it |

- **One coach phrase** is cut (claude 10 and training 22's Siri half; `cut-list.md`, approved 2026-12-18). "Log wine in Penchant"
  (logging 38) stays. The design, kept for a later build (feature map §3 "Siri"): Both phrase
  families run `CoachIntent`, which hands the words to the coach pipeline (`coach-brain.md`). If the phone tier
  answers (a log, a count, an undo), the answer comes back as a snippet in Siri, in the background, with no app
  opened, but only once the key is readable there; otherwise it continues in the foreground (`data-sync-and-sealing.md`
  section 4). Otherwise the intent calls `continueInForeground` and the coach opens with the words already sent, as a
  sheet above whatever is showing, including the player. 1000 characters at most, as today (keep §7).
- **The unverified** get the phone-tier answer or "The coach needs a verified email", in words (rule 6). There are
  no guest accounts (Jack, 2026-12-17), so `CoachIntent` has no guest branch.
- `HabitEntity` reads the snapshot (keep §7), with `@ComputedProperty` for today's total so Shortcuts never sees a
  stale copy. Habits are `IndexedEntity` so Spotlight finds "Log wine".
- **Confirmations.** Only an amount far above usual asks first, with `requestConfirmation` and a snippet (the Log
  pipeline's warning, `logging-and-inputs.md`); a plain +1 never asks.
- Not adopted: Visual Intelligence search and onscreen entities. Nothing in the feature map asks for them.

## 7. HealthKit

One `HealthSource` in the app, the only code that imports HealthKit on the phone (rule 1). Readings are stored in the
sealed device file as today (`health-daily`, inputs-inventory §2); only the statistics engine and the coach's
summaries read them (`insights-and-models.md`, `coach-brain.md`).

**Reads.** The `readTypes` set of inputs-inventory §7 is kept whole: sleep stages and spans, heart rate and sleeping
heart rate, HRV, resting heart rate, respiratory rate, blood oxygen, wrist temperature, steps, active energy,
workouts with distance, mindful minutes, State of Mind, menstrual flow, VO2 max, body mass, body fat, height. A change
to the set raises a read-types version that offers "Allow new Health data" once, as a Need, never over a running
session (training.md). Anchored, background-delivered sync as today, with its anchors in Caches so iCloud never backs
them up (keep §2). Health is unreadable while the phone is locked (session 322 states this for privacy), so a
background delivery while locked defers its read to the next unlock (inferred from that rule; prove on device).

**When it asks** (insights 2, Improve; what-the-app-needs §4). At the moment a feature first needs a type, beside that
feature: a pattern card or the coach saying "this needs sleep from Health" with Connect; Train's first start for the
workout set. After the sheet, the card shows "Connected" and refreshes with no second tap
([sam](../../uat/2026-12-17/sam.md), [sam-2](../../uat/2026-12-17/sam-2.md)). The coach's "Connect Health" is a card
that runs the same action; the sheet itself is the system's.

**Writes**, each behind its own switch, off by default. The habit and State of Mind writes are cut (logging 5, mood
19; `cut-list.md`, approved 2026-12-18); workouts stay:

| What | When | Verdict |
| --- | --- | --- |
| `numberOfAlcoholicBeverages`, `dietaryCaffeine` per entry | Per habit switch; on switching off, Keep or Remove | Logging 5, Keep |
| State of Mind per mood log; own writes skipped on read | Per device switch | Mood 19, Keep (iOS 18 floor moot on 26) |
| Workouts from the Watch, with `PenchantSession` metadata | First workout | Training 13, Keep |
| Workouts from the iPhone when no Watch runs the session | First session started with Health on | New, below |

`PenchantSession` metadata and the watch bundle id stay how the app tells its own workouts from others (keep §10).
The coach's "Health summaries" under the one consent are what leaves (§10).

**Readiness** (training 3, Keep) reads HRV, resting heart rate and sleep through the same source; its reason shows on
the session's Need ("Eased: short sleep"). **Heart rate against target** (training 16) matches a session to its
Health workout by `PenchantSession` first, time second.

## 8. The training player and the session engine

### The person's view

The player is rebuilt as it behaves now (training 6, Keep), with training 6's fixes. A session, once started, belongs
to the app, not to a screen: the person can leave the player, open the coach, answer Siri, open a notification or a
widget, lock the phone, and come back to the same moment. Only End (save or discard) ends it, from the player, the
Watch, the Live Activity, or the coach's `session.end` with its confirm card.

### How it works (rule 8)

```swift
@MainActor final class SessionHost {          // one per app process, created at launch
  private(set) var run: SessionRun?           // pure engine state; nil when no session
  func start(_ plan: SessionPlan, from: StartSource) throws   // refuses while run != nil
  func apply(_ op: SessionOp)                  // tap, tick, wrist command, coach decide
  func end(save: Bool) async                   // the only way a run stops
}
```

- `SessionHost` lives outside the view tree; the player view only observes it. Dismissing, replacing or popping the
  player does nothing to the run. Every navigation entry point (deep link, `OpenPlaceIntent`, `CoachIntent`,
  notification tap, the coach's open-a-page card) presents above the player when a run exists.
- **Test:** with a run going, fire every deep link, every intent in §6 and every notification category; assert the
  run's step, sets and timeline are unchanged and no end was recorded. This is the Siri bug's test
  (`siri-tell-my-coach-ends-a-running-session`).
- **Durable progress** (rule 7). Each confirmed set, step change and breach is appended to a sealed device file before
  the tap returns; at launch, a run found there with no end is resumed by wall clock (the engine already keeps every
  countdown as an end time, training.md "Session engine"). With an iPhone workout session running, HealthKit's own
  recovery relaunches the app after a crash (session 322).
- **One engine, three faces.** `SessionRun`, the bounds judge and the cue builder are one pure Swift package with no
  UIKit or HealthKit import, used by the player, the Live Activity's cue, the Watch's cue and the coach's `live` turn
  (rule 1, rule 3). Equality with today's Dart engine is proven by known-answer vectors generated from
  `test/train_session_engine_test.dart` scenarios and `test/train_bounds_test.dart` (spine §6).

### Live heart-rate bounds

Same rules (training 8, Keep): per-step ranges from the coach else `defaultBounds`, the `HeartGate`, the per-kind
windows, the 20 s stop at the ceiling re-armed 10 bpm under, nothing judged while paused, the breach panel, 30 s for
the coach, then the device's own answer (training.md "Bounds", "A breach"). Two changes:

- **One stop-ceiling function.** Today the Watch has its own `StopCeiling` beside Dart's `BoundsWatch` (keep §4). The
  rebuild compiles the one judge into both, so the wrist and the phone cannot disagree (rule 1). The Watch still
  checks it itself, so the stop shows even while the phone sleeps.
- **Add the rest-extension gate on recovery steps** (training 8;
  `tech-debt/train-and-coach/recovery-steps-judged-as-a-plain-range.md`).

What leaves the device: the live heart rate and breach value go to the coach on a breach or in-session turn only
under the one consent's Health area (spine decision 2), as today at words 4 (inputs-inventory §7).

### Two Watch routes, plus one for no Watch

- **Wrist start and phone start** (training 13): the Watch owns an `HKWorkoutSession` mirrored to the iPhone; the
  `LiveMessage` wire as in §3; start deadlines 25 s and 30 s, always with a reason on failure (training.md). Apple
  still recommends starting on the Watch and mirroring when one is present (session 322).
- **Scheduled plans in the Workout app** (training 12) are cut (`cut-list.md`, approved 2026-12-18); kept as design for a later build: WorkoutKit, plan UUIDs from the same fixed namespace plus the
  session id so plans already on a device still match (keep §10). Permission asked only when a Watch is paired, as a
  dismissible Need, never a badge ([dan](../../uat/2026-12-17/dan.md)).
- **No Watch: an iPhone workout session.** iOS 26 lets the iPhone run `HKWorkoutSession` with a live builder; heart
  rate comes from a paired Bluetooth heart-rate strap or earbuds that speak the standard heart-rate profile, and the
  workout is saved to Health (session 322). The rebuild starts one for a session started on a phone with no paired
  Watch, while Health is on. Gains: live heart rate and bounds for strap wearers, a saved workout, crash recovery.
  Whether it also keeps the app running while locked, so spoken cues sound with no Watch, is not stated in what I
  read: to be proven on the phone before the step alerts are dropped for this case. Session 322 also says the first
  start shows a prompt that workout data stays readable while locked. New Health write: an iPhone workout, with
  `PenchantSession`.

### Cues

Watch taps, sounds and spoken cues per device (training 10, Keep). Whoever is awake at a step's boundary cues it, and
each word sounds once (training.md "Step cues"). The coach may turn a cue on or off when asked (training 10).

## 9. Notifications this section owns

Only the session's: the step alerts (identifiers kept in one reserved range) and "Still going?". Taps open the player
on the running session. The check-in and every other notification are `today-and-needs.md`'s; mirrored to the Watch
by the system. Whether a check-in answered from a notification on the Watch can be written without opening the phone
depends on the store sealing in the background. `data-sync-and-sealing.md` section 4 states the rule: a check-in
answer is foreground, never in the plaintext handoff file, until Jack allows background answers and the M0 probe
shows the key readable after first unlock. The step alerts are in `today-and-needs.md` section 6's table and its
pending count (12).

## 10. What leaves the device

| Surface | What leaves, to where |
| --- | --- |
| Watch, widgets, controls, Night out, Siri logging | Nothing directly. The iPhone app writes the sealed entry to Firestore as any log |
| `CoachIntent` | The words, to the coach pipeline, as a coach turn under the one consent (`coach-brain.md`) |
| HealthKit reads | Nothing raw. Summaries under the consent's Health area, as `coach-brain.md` lists; live heart rate on in-session turns |
| HealthKit writes | To the person's Health store only (alcohol, caffeine, State of Mind, workouts) |
| WorkoutKit | Plans to the person's Workout app |
| Live Activities | Nothing: local updates, no push token |
| Watch link | iPhone to Watch over WatchConnectivity and HealthKit's mirror only |

The "What leaves the device" page (account 22) carries these lines.

## 11. Proof on a device (rule 10)

Nothing in this section has been seen on a device today (keep §10, `tech-debt/unverified-on-device/*`). A milestone
that includes a surface counts only after a recorded run showing the list below: on the iPhone and Watch Simulators
until a phone switches, then on Jack's iPhone and paired Watch (`build-order.md` section 4). Items only hardware shows
(haptics, the locked live workout, the 32-bit slice) wait for the probe device Jack chooses (`HANDOVER.md`) or the
switch:

1. **Watch logging.** A tap on the wrist logs one; the iPhone shows it within a minute with `via: watch`; Undo inside
   8 s leaves no entry; a tap with the phone off arrives once when it returns, never twice.
2. **Watch control.** The Log control in the Smart Stack and Control Centre logs one with the phone locked.
3. **Complication and relevant widget.** Total updates after a log; "Next session" appears before a session time.
4. **Widgets and control on the iPhone.** Log, Undo, "What was going on?" opening the entry; the Lock Screen control
   with the phone locked; the app killed first each time.
5. **Siri.** "Log wine in Penchant" with the app killed answers in a snippet and Undo works; fired during a running
   session, the session is intact afterwards.
6. *(Night out is cut.)*
7. **Live workout.** Start on the phone and on the wrist; heart rate on both; the phone locked through two step
   changes with taps and spoken cues; a forced stop ceiling (a low test ceiling) shows on the wrist; the workout
   saved to Health with `PenchantSession`; out of range and back.
8. **Session survival.** Kill the app mid-session and relaunch: same step, sets kept.
9. **iPhone-only workout** with a heart-rate strap, if the route ships.
10. **Health.** Each permission asked beside its feature; "Connected" without a second tap; each write visible in
    the Health app (workouts only in the first build).

Also in CI, before the device run (spine 3a, decision 12): the wire and engine packages are built for a generic
watchOS device, which compiles the `arm64_32` slice, and their tests run on the arm64 Watch simulator; the device run
proves the 32-bit slice. watchOS 26 moved Series 9 and later and Ultra 2 to arm64 (session 334); older watches still
run arm64_32 (inferred), and the 32-bit `Int` cue bug passed a 64-bit-only test (`watch-model-tests-not-in-ci`), so
the wire package uses fixed-width integers only. Each
run is recorded in the PR with what was seen; `build-order.md` places them in milestones.

## 12. Verdicts in scope

| Row | Verdict | Here |
| --- | --- | --- |
| Logging 35, 37, 39 | Keep | Honoured (§4, §3) |
| Logging 5, 31, 36 | Keep | Cut (`cut-list.md`, approved 2026-12-18) |
| Logging 38 | Keep | Honoured (§6) |
| Logging 40 | Keep as is | **Overruled in part:** a Watch Log control added on watchOS 26 for one-tap wrist logging |
| Training 3, 6, 8, 10, 11, 13, 16 | Keep | Honoured (§7, §8, §5) |
| Training 12 | Keep | Cut (`cut-list.md`, approved 2026-12-18) |
| Training 19 | Merge into one Today widget | Cut (`cut-list.md`, approved 2026-12-18); "Next on your list" stays |
| Training 22 | Improve | Its Siri half is cut; no intent closes a session |
| Claude 10 | Merge | Cut (`cut-list.md`, approved 2026-12-18) |
| Mood 19 | Keep | Cut (`cut-list.md`, approved 2026-12-18) |
| Account 21 | Keep | Honoured: no key on the wrist; never mention a Watch to someone without one |
| Insights 2 | Improve | Honoured for Health (§7) |

Debt-lessons rules satisfied: 1 (one snapshot function, one wire package, one bounds judge, tokens not copies), 3
(every surface calls the same actions), 6 (every refusal in words: intents, failed starts), 7 (durable outbox and
session progress), 8 (`SessionHost` and its test), 9 (`caps`-gated keys, context version never bumped), 10 (§11).

## Seams I assumed

- **Food** (`food-and-household.md` section 6): the app registers the `penchant://` URL scheme and opens
  `penchant://recipe/...` (ids only) on the recipe page. No associated domain and no hosted association file.

- **Actions** (`coach-kit-and-actions.md`, whose ids these are; spine 3a, decision 9): `entry.log`, `undo`,
  `checkIn.answer`, `nightOut.start` and `.end` (+1 is `entry.log` with `via: night`), `session.start`,
  `session.pause`, `.resume`, `.next`, `.setDone`, `session.end`, `place.open` exist as typed actions with input schemas and words, callable from the app
  process without a view. Action words fit a Siri snippet.
- **The store** (`data-sync-and-sealing.md`): a durable outbox that accepts an `ActionRequest` with a caller-minted
  20-character id, tap time as `createdAt` and sealed `loggedVia`, idempotent on re-write; an App Group handoff file
  for requests made outside the app process; whether the journal key is readable in the background after first
  unlock; and the cutover answer on bundle id and App Group. There is no second app id (Jack, 2026-12-18): the Swift app
  replaces the frozen app in place, so the two never share a phone and the App Group, snapshot, queue and Watch
  companion pass from one to the other at the handover.
- **Needs** (`today-and-needs.md`): the top Need with neutral `lockScreenWords` and the action that resolves it by a
  tap, for the Next widget and the Watch's relevant widget; the check-in's window.
- **The check-in** (`logging-and-inputs.md`): its questions fit a Watch screen (a few choices), and an answer with the
  watch time counts as near the random moment.
- **Coach pipeline** (`coach-brain.md`): a phone-tier answer can return within Siri's time as words plus one card;
  the coach accepts a turn while a session runs and never navigates away from it.
- **Design system** (`themes-and-design.md`): tokens exported to a Swift package that widget and watch targets can
  link without UIKit.
- **Build order** (`build-order.md`): milestones carry §11's runs; CI builds watch slices for both architectures.

## Questions for Jack

None open. Decided on 2026-12-18 (Jack): the Watch may answer the check-in; step alerts on a locked phone with no
Watch stay ordinary notifications.
