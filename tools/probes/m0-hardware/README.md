# M0 hardware probes: key read on a locked phone, haptics, shader cost, Screen Time, reply-ready time

A throwaway iOS app for the four M0 checks only a real iPhone can answer (`build-order.md`, "Proof on a device").
Check 5 is the background-time probe for "Your reply is ready" (`coach-brain.md`, the working state). It is called Probe, bundle id `com.screendead.penchant.probe`, team `8N575942RT`. Probe adds an app and never
replaces Penchant: its bundle id differs, so installing it leaves Penchant and its data alone. It has no
`keychain-access-groups` entitlement, so its keychain group is its own app identifier. Its one app group,
`group.com.screendead.penchant.probe`, is its own and shared only with its Screen Time extension
(`com.screendead.penchant.probe.monitor`). It cannot see Penchant's keychain items, app group or files. Delete Probe
after the checks.

## Build

```bash
cd tools/probes/m0-hardware
xcodegen generate
xcodebuild -project HardwareProbe.xcodeproj -scheme HardwareProbe -configuration Debug \
  -destination generic/platform=iOS -allowProvisioningUpdates -derivedDataPath build/dd build
# app: build/dd/Build/Products/Debug-iphoneos/HardwareProbe.app
xcrun devicectl device install app --device <phone> build/dd/Build/Products/Debug-iphoneos/HardwareProbe.app
```

The Screen Time extension, `ProbeMonitor.appex`, is built and embedded with the app. The app and the extension both
carry `com.apple.developer.family-controls` and the probe's app group. A development build needs only the Family
Controls capability; `-allowProvisioningUpdates` makes both profiles. Distribution would need Apple's approval for
each target.

When the checks are done, delete Probe from the phone (`xcrun devicectl device uninstall app --device <phone>
com.screendead.penchant.probe`, or hold its icon). Tap "Remove test keys" first: keychain items outlive the app.

For a Simulator pass, the launch arguments `-replyDelay 5` and `-runSeconds 8` shorten the waits.

## Re-run script (second round): checks 1, 2, 4 and 5, about 15 minutes

Check 3 (shaders) passed and is not repeated. Before you start: phone unlocked, Low Power Mode off. Open Probe and
allow notifications when asked.

1. **Key read, locked (about 2 minutes).** Probe › 1. Tap **Start**, then lock the phone at once with the side
   button. Leave it locked for a full minute: no taps, no Lock Screen action. Unlock, open Probe › 1 and screenshot
   the top half (the verdict and the Record). Tap "Remove test keys".
2. **Haptics (about 1 minute).** Probe › 2. Tap Play on each row and give it a thumb up or down. Each thumb now fills
   as you tap it. Screenshot the list.
3. **Screen Time Allow (about 1 minute).** Probe › 4. Tap **Allow**. If Face ID asks, approve it. Whatever happens,
   wait 10 seconds and screenshot the screen: it now shows the status before and after, how long the ask took, any
   error in full, and whether the build's profile grants Family Controls. If "Asking… N s" is still there after
   10 seconds, the call never returned: say so with the screenshot. If it says "approved", carry on with the
   rest of check 4 below (Choose apps, Start, 6 minutes of use, "I used it for 6 minutes", screenshot).
4. **Reply ready (about 5 minutes).** Probe › 5.
   - Pick **20 s** and tap **Send**. At once swipe up to the Home Screen and open another app or lock the phone.
   - If "Probe: Your reply is ready" arrives, note roughly when.
   - After 2 minutes, open Probe › 5 and screenshot the Record.
   - Repeat with **60 s**.

Send the screenshots. Then delete Probe (hold its icon › Remove App › Delete App). Deleting it touches nothing of
Penchant's.

## 1. Background key read on a locked phone

Round one asked Jack to tap a notification action on the Lock Screen without unlocking. That cannot be done: iOS
shows the unlock screen first (Jack, 2026-12-18). It says nothing about the key itself, so the check now needs no
Lock Screen tap.

What it does:

- **Start** writes a random 32-byte test key twice under the probe's own service,
  `com.screendead.penchant.probe.m0-key`:
  - one item with `kSecAttrAccessibleAfterFirstUnlock`, the class Penchant's journal key item uses;
  - a control item with `kSecAttrAccessibleWhenUnlocked`, which a locked phone must refuse.

  Both are this-device-only (not synchronizable), so nothing reaches iCloud Keychain. Start reads the first item back.
- Start then begins a background task (`beginBackgroundTask(withName:expirationHandler:)`) while the app is still on
  screen. The person locks the phone at once.
- Once a second, from Start until the task's time runs out or the app is opened again, the app records:
  - the time and `applicationState`;
  - `backgroundTimeRemaining`;
  - `UIApplication.isProtectedDataAvailable`;
  - both read statuses, and whether the key matches.
- It also records when `protectedDataWillBecomeUnavailableNotification` arrives and when the expiration handler runs.
- The record is written after every read to a file with no file protection, so a failed write cannot pass for a
  failed read.

How to read it:

| Verdict | Meaning |
| --- | --- |
| YES | Every read taken in the background with protected data unavailable returned the key. |
| NO | At least one such read failed; the Record shows its status. |
| — with the orange line | No read happened while the data was locked: the app was suspended before. Run it again and lock at once. |

The line under the verdict says whether the WhenUnlocked control was refused (`-25308`, `errSecInteractionNotAllowed`)
while locked, which proves the phone really was locked. Two timings here are commonly reported, not documented by
Apple: with a passcode set, iOS withdraws protected data about 10 s after locking, and a background task gets about
30 s (the Simulator offered 30 s). If both hold, several reads land in the locked window. The Record shows the
actual times.

If no run ever reads while locked, the answer comes from Apple's documentation instead (below): an AfterFirstUnlock
item stays readable from the first unlock until the next restart. That rules out only a device lock refusing the
read. It does not prove that Penchant's background handlers get time to run.

Simulator pass, 2026-12-18 (iPhone 18 Pro Max Simulator, iOS 27.2): see "Simulator results" at the end.

Apple's documentation, read 2026-12-18:

- `kSecAttrAccessibleAfterFirstUnlock` (Security): "cannot be accessed after a restart until the device has been
  unlocked once by the user"; after that it "remains accessible until the next restart". Apple recommends it for
  items that background apps need.
- `beginBackgroundTask(withName:expirationHandler:)` (UIKit): requests extra background time. Call it "as early as
  possible", preferably before the app enters the background. The handler is called on the main thread "shortly
  before the app's remaining background time reaches 0", and every task must be ended.
- "Extending your app's background execution time" (UIKit): `applicationDidEnterBackground` has five seconds; a
  background task extends that. The maximum is in `backgroundTimeRemaining`.
- `backgroundTimeRemaining` (UIKit): valid only after the app enters the background, with a task begun in the
  foreground. "System conditions may end background execution earlier."
- `isProtectedDataAvailable` (UIKit): false while data protection is on and the device is locked. Files with the
  `complete` protection classes cannot then be read or written.
- `protectedDataWillBecomeUnavailableNotification` (UIKit): posted "shortly before protected files are locked down".

## 2. Haptics

The plan plays haptics through SwiftUI's `sensoryFeedback` (iOS 17+), "mapped from `tokens.json` `haptics`"
(`themes-and-design.md` section 5). There is no `haptics` key in today's `tokens.json`, and `logging-and-inputs.md`
names no haptic, so the mapping for the first seven rows is a proposal:

| Moment | Feedback |
| --- | --- |
| +1 log | `.increase` |
| +1 log, firmer | `.impact(weight: .medium)` |
| Undo | `.decrease` |
| Confirm (saved, plan accepted) | `.success` |
| Flow page turn | `.selection` |
| Check this (far above usual) | `.warning` |
| Error (refused, failed) | `.error` |

The last three rows are today's theme presses (`keep-themes.md` 4.8 and 5.9), kept as they are:

| Press | Pattern |
| --- | --- |
| Terminal press | `.selection`, then again at +55 ms |
| Neon press | `.impact(weight: .light)`, then again at +65 ms |
| Neon pill, place and row press | `.selection`, then again at +65 ms |

The thumbs are stored on the phone and shown as a count at the top for the screenshot.

Round one's rows kept their first thumb on screen: each row got a `Binding(get:set:)` computed from an `@AppStorage`
string, and SwiftUI did not redraw a List row when only that binding's value changed (the count line did redraw).
Reproduced in the Simulator. Each row now takes the vote as a plain value and a closure. In the Simulator every row's
up and down thumbs now fill and clear, and the count matches.

## 3. Shader cost

- An `MTKView` draws one fragment shader full screen (`App/Backgrounds.metal`):
  - **Terminal**: green phosphor glyph rain, 3 pt scanlines, a vignette and a moving refresh band
    (`keep-themes.md` 4.4 and 4.5).
  - **Neon**: an outrun sky with stars, a striped sun and a rolling perspective grid, under the same scanlines and
    vignette (5.5 and 5.6).

  These stand in for the cost of a moving backdrop. They are not the shipping art.
- Each run lasts 3 minutes at the plan's ambient rate (`themes-and-design.md` section 8): Terminal 15 fps, Neon 20 fps.
  A switch runs them at 60 fps instead. Auto-lock is held off during a run.
- Every frame is its own command buffer. Its GPU time is `gpuEndTime - gpuStartTime` (`MTLCommandBuffer`; Apple: both
  are host times in seconds, set once the GPU finishes).
- Frames per second counts completed frames over the run. `ProcessInfo.thermalState` is sampled each second; the
  screen shows start, worst and end, plus Low Power Mode and the drawable size in pixels.
- YES means:
  - the rate held (at least 95% of the target);
  - the GPU averaged under 4.17 ms a frame (a quarter of a 60 Hz frame; Claude's bar, not the plan's);
  - the phone never got hotter than "fair".

  The plan's own bar is an Instruments energy trace of Today in the device run (section 8). This probe does not
  replace that.

Simulator pass, 8 s at 15 fps: 0.20 ms a frame on the Mac's GPU, 15.0 fps. That number says nothing about a phone.

**Results on Jack's iPhone, 2026-12-18: all YES. Thermal state nominal throughout.**

| Run | Rate | GPU per frame (average) | GPU busy |
| --- | --- | --- | --- |
| Terminal, ambient | 15 fps | 1.24 ms | 1.9% |
| Neon, ambient | 20 fps | 1.80 ms | 3.6% |
| Terminal, 60 fps | 60 fps | 2.42 ms | 14.5% |
| Neon, 60 fps | 60 fps | 2.20 ms | 13.2% |

Every run is under the 4.17 ms bar. "GPU busy" is GPU time per second of wall time.

## 4. Screen Time crossings into the App Group

The question: can a DeviceActivityMonitor extension record threshold crossings into an App Group file that the host
app reads, on a real iPhone on iOS 26? Developers report that writes from Screen Time extensions can be dropped
silently on a device (below). The Simulator does not enforce that sandbox, so only a phone can answer.

What it does:

- **Allow** calls `AuthorizationCenter.shared.requestAuthorization(for: .individual)`. It also asks for notification
  permission, because the extension posts notifications.
  - In round one, Allow "does nothing at all" on Jack's phone (2026-12-18): no Face ID sheet and no message.
  - The cause is not known yet. The signed build carries `com.apple.developer.family-controls` (checked with
    `codesign -d --entitlements`), and the handler did set a message on a throw.
  - So the ask now shows everything it can: "Asking… N s" while it waits, the status before the ask and live after
    it (from `AuthorizationCenter.shared.$authorizationStatus`), how long the call took, any error in full with its
    domain and code, and whether the embedded profile names the Family Controls entitlement.
  - In the Simulator: see "Simulator results".
- **Choose apps** opens a `FamilyActivityPicker`. Probe never learns which apps were picked: it gets only opaque
  tokens.
- **Start** clears the earlier record. It then calls `DeviceActivityCenter().startMonitoring` with:
  - a schedule from 00:00 to 23:59, repeating daily;
  - a ladder of five events on the selection, at 1, 5, 15 and 30 minutes and 1 hour;
  - `includesPastActivity: false` on each event, so earlier use today does not count.

  The 6-minute script should cross the 1- and 5-minute steps.
- The extension, `ProbeMonitor` (`Monitor/ProbeMonitor.swift`), runs on `intervalDidStart`, `intervalDidEnd` and
  each `eventDidReachThreshold`. Each time, it records `{event, at}` on three channels:
  - **File:** one JSON line appended to `screen-time-crossings.jsonl` in the App Group container. The file has no
    file protection, since the extension may run while the phone is locked.
  - **UserDefaults:** the same entry appended to `UserDefaults(suiteName: "group.com.screendead.penchant.probe")`.
    If the file write throws, the error goes here too.
  - **Notification:** a local notification, "Extension ran: <event>", followed by what the extension itself sees
    after writing: whether the container exists, whether the file write threw, and how many entries it reads back
    from the file and defaults. This shows the extension ran even if both App Group writes were dropped.
- The screen re-reads both channels every second and on returning to the app. It lists every entry with its time and
  any write errors. It shows one verdict per channel:
  - **YES:** at least one threshold crossing arrived in that channel.
  - **NO:** none arrived, the person tapped "I used it for 6 minutes", and more than 5 minutes have passed since
    Start.
  - **—** (dash): neither yet.

How to read it:

| What the screen shows | What it means |
| --- | --- |
| File YES | The design works: the extension can hand crossings to the app through the App Group. |
| File NO, defaults YES | Use UserDefaults, not a file. |
| Both NO, notifications say "file ok" and count the entries | The extension wrote and reads its own writes, but the app does not see them. Its view of the group is separate. Plan another channel. |
| Both NO, notifications show an error or "container nil" | The extension ran, but its writes were refused. Plan another channel. |
| Both NO, no notifications | The thresholds never fired. Re-run before concluding anything about writes. |
| `intervalDidStart` listed with no thresholds | Writes work. The thresholds did not fire in the time used. |

Developers also report on iOS 26 that thresholds can fire early, in bursts or not at all (thread 862167), so the times
are worth reading.

Sources, read 2026-12-18:

- DeviceActivity (developer.apple.com/documentation/deviceactivity):
  - the framework "provides a privacy-preserving way for an application to monitor" app and website activity;
  - an extension can be warned before a schedule starts or ends, or when an activity nears a threshold.
- `DeviceActivityMonitor` (same framework): subclass it and make the subclass the extension's principal class. The
  callbacks it lists include `intervalDidStart(for:)` and `eventDidReachThreshold(_:activity:)`.
- `DeviceActivityEvent` (same framework):
  - `init(applications:categories:webDomains:threshold:includesPastActivity:)`;
  - `includesPastActivity` says whether the system counts device activity "before your app starts monitoring the
    event".
- FamilyControls (developer.apple.com/documentation/familycontrols):
  - `AuthorizationCenter.requestAuthorization(for:)`, where `.individual` needs the device owner's approval and a
    biometric confirmation;
  - `FamilyActivityPicker` lets the person choose apps, categories and websites "without revealing their choices to
    the app";
  - the Family Controls capability adds `com.apple.developer.family-controls`.
- "Requesting the Family Controls entitlement" (FamilyControls):
  - distribution needs Apple's approval, requested separately for each Screen Time extension, including Device
    Activity Monitor;
  - with automatic signing, Xcode moves a development capability to distribution.
- Apple Developer Forums, which are reports, not documentation:
  - 728044 (2023): Apple DTS says UserDefaults writes from a monitor callback leave the process synchronously.
    It adds that Screen Time extensions cannot pass sensitive data, such as which apps someone uses, out to the
    app, and that UserDefaults is no way round that. A report extension's shared-defaults writes worked in the
    Simulator but not on a device, and DTS called that expected.
  - 818297 (iOS 18.3, device): a DeviceActivityReport extension's App Group defaults and file writes, network,
    notifications and pasteboard all failed silently. DTS confirmed this is intentional. That thread is about the
    report extension; this probe tests the monitor extension.
  - 862167 (iOS 26): asks, without an answer, whether a monitor extension can hand data over through App Group
    defaults or a file. It reports early, burst and skipped thresholds.

## 5. "Your reply is ready" background time

The question (`build-order.md` M0; `coach-brain.md`, the working state; spine 3a, decision 7):

- A Claude reply takes tens of seconds. If the person sends a message and leaves the app, can the app keep running
  long enough to post a local notification when the reply arrives?
- The plan allows no remote push. If the app cannot, the reply waits as a strip line on Today.

The mechanism is the one Apple gives for finishing a task the person started: `beginBackgroundTask`, begun at Send
while the app is on screen (sources under check 1).

What it does:

- **Send** begins the background task and starts a simulated reply: a timer of 20, 30, 45 or 60 s.
- Once a second, the app writes a tick: the time, `applicationState` and `backgroundTimeRemaining`. The last tick
  shows when the app was suspended.
- When the wait is over, the app adds the notification "Your reply is ready" with no trigger, so it appears at once.
  It appears only if the app was still running.
- The record keeps:
  - when the reply arrived and the app's state then;
  - whether the notification was accepted;
  - the time first offered (`backgroundTimeRemaining` at the first background tick);
  - when the expiration handler ran;
  - the time granted (from leaving the screen to the expiration handler, or to the last tick).
- The task is kept until the system ends it, or the person comes back. So one run measures both whether this reply
  made it and how long the app could have waited.

How to read it:

| Verdict | Meaning |
| --- | --- |
| YES | The reply arrived on time (within 3 s of the wait) with the app off screen, and the notification was posted. |
| NO | The system ended the time first, or the reply only arrived after the person came back. |
| — with the orange line | The app was on screen when the reply came. The run does not count. |

"Time granted" is the number the plan needs. If it is about 30 s (as in the Simulator), replies under about 25 s can be notified, and
longer ones fall back to the strip line.

iOS 26 also has `BGContinuedProcessingTask` (BackgroundTasks): a task the person starts that keeps running with
system progress UI. It is not probed here. It would be the next thing to try if 30 s is too short.

## Simulator results


Second round, 2026-12-18, iPhone 18 Pro Max Simulator (iOS 27.2). Every control on checks 1, 2, 4 and 5 was tapped,
except check 5's 30 s and 45 s segments, and check 4's Choose apps, Start and "I used it", which need approval.
The Simulator has no passcode and does not withdraw protected data, so it proves the plumbing only.

- **Check 1.** Tapped Start, then locked the Simulator.
  - The app read both items once a second in the background. `backgroundTimeRemaining` was 30 s at the first
    background read, and the expiration handler ran 26 s after the app left the screen.
  - Protected data stayed available throughout, so the verdict stayed "—" with the orange line, as it should.
  - "Remove test keys" cleared the record.
- **Check 2.** The round-one bug reproduced on the old build: after the first thumb, rows stopped redrawing while the
  count still changed. On the new build, a first pass rated rows with up, down and a clearing second tap.
  After a relaunch, the votes were still there. A second pass tapped Play and then the opposite thumb on all 10 rows.
  Every row redrew, and the count read 3 good, 7 bad, 0 not rated, as expected.
- **Check 4.** Allow showed "Asking… 0 s", then the system's "Would Like to Access Screen Time" sheet, then its
  full-screen "Allow with Passcode" page. Don't Allow made the screen show
  `Threw after 16.3 s: authorizationCanceled [FamilyControls.FamilyControlsError 5]`, with the status before and
  after both "not asked".
  - Allowing needs a passcode, which this run did not enter, so Choose apps and Start stayed disabled here. "Stop and
    clear" ran.
  - The "Asking… N s" counter is driven by a 1 s timer. The system sheet covered it, so it was not seen counting.
  - The Simulator showed the sheet, while Jack's phone showed nothing. So round one's "does nothing" is specific to
    the device, and its next tap will show which case it is.
  - Both signed profiles name `com.apple.developer.family-controls` (checked in the built app and extension).
- **Check 5.**
  - 20 s wait: the app was offered 29 s, the reply arrived at +21 s in the background, and "Your reply is ready
    (20 s)" appeared on the Home Screen. Verdict YES. The expiration handler ran 26 s after the app left the screen.
  - 60 s wait: the expiration handler ran at +27 s and the reply never arrived. Verdict NO.
  - Clear emptied the record.
