# M0 hardware probes: key read on a locked phone, haptics, shader cost, Screen Time

A throwaway iOS app for the four M0 checks only a real iPhone can answer (`build-order.md`, "Proof on a device").
It is called Probe, bundle id `com.screendead.penchant.probe`, team `8N575942RT`. Probe adds an app and never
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

For a Simulator pass, the launch arguments `-notifyDelay 5` and `-runSeconds 8` shorten the waits.

## The script: 2 minutes, plus 6 minutes hands off, plus 6 minutes of normal phone use

Before you start: phone charged above 50%, not plugged in, Low Power Mode off.

1. **Key read, locked (about 90 s).** Open Probe › 1. Tap Start and allow notifications. Lock the phone at once with
   the side button. Wait. After a minute the notification arrives. Do not unlock. Long-press it (or swipe it left and
   tap View), then tap **Read key**. Now unlock, open Probe › 1 and screenshot. YES means the key was read while the
   phone was locked. Tap "Remove test keys".
2. **Haptics (about 30 s).** Probe › 2. Tap Play on each row and give it a thumb. Screenshot the list.
3. **Shader cost (6 minutes, hands off).** Probe › 3. Tap Run Terminal and put the phone down face up. It returns to
   the list after 3 minutes. Tap Run Neon and do the same. Screenshot both results.
4. **Screen Time (about 6 minutes of normal phone use).** Probe › 4. Tap Allow and approve with Face ID. Tap Choose
   apps and pick one app you will use now (e.g. a video app); tap Start. Use that app for 6 minutes. "Probe: Screen
   Time" notifications may appear while you do; screenshot one if it shows, then leave it. Come back to Probe › 4, tap "I used it for 6 minutes",
   and screenshot the screen (scroll to show both lists if they are long).

Send the screenshots. Then delete Probe (hold its icon › Remove App › Delete App). Probe adds an app and never
replaces Penchant, so deleting it touches nothing of Penchant's.

## 1. Background key read on a locked phone

What it does:

- **Start** writes a random 32-byte test key twice under the probe's own service, `com.screendead.penchant.probe.m0-key`:
  - one item with `kSecAttrAccessibleAfterFirstUnlock`, the class Penchant's journal key item uses;
  - a control item with `kSecAttrAccessibleWhenUnlocked`, which a locked phone must refuse.

  Both are this-device-only (not synchronizable), so nothing reaches iCloud Keychain. Start reads the first item back,
  then schedules a local notification 60 s later.
- The notification's category has one action, **Read key**, with no options. `.foreground` would open the app, and
  `.authenticationRequired` would make the phone unlock first; either would void the test.
- The notification delegate and category are set in `application(_:didFinishLaunchingWithOptions:)`. A background
  action can launch the app without building any view.
- The handler records:
  - the time and the action id;
  - `applicationState`;
  - `UIApplication.isProtectedDataAvailable`;
  - both read statuses;
  - whether the key matches.

  It writes them to a file with no file protection, so a failed write cannot pass for a failed read.

The readout is YES only when the action ran in the background with protected data unavailable, and the
AfterFirstUnlock item read back the same key. If protected data was available, the phone was not locked yet and the
screen says the run does not count. The control should then show `refused, locked (-25308)`
(`errSecInteractionNotAllowed`), which proves the phone was locked. With a passcode set, iOS discards the
WhenUnlocked keys about 10 s after locking, which is why the notification comes at 60 s.

Simulator pass, 2026-12-18 (iPhone 18 Pro Max Simulator):

- The probe was terminated before the action, so the tap cold-launched it in the background.
- Read key ran in the background ("background", key read OK, key matches).
- Protected data stayed available, because the Simulator does not lock. The readout said "not a locked test", as it
  should.

Apple's documentation, read 2026-12-18:

- "Declaring your actionable notification types" (UserNotifications,
  developer.apple.com/documentation/usernotifications/declaring-your-actionable-notification-types): a button tap
  sends the action to the app, which processes it in the background. Categories must be registered at launch.
- `UNNotificationActionOptions.foreground` (same framework): "The action causes the app to launch in the foreground",
  unlocking the device as needed. `.authenticationRequired`: "The action can be performed only on an unlocked device."
- `userNotificationCenter(_:didReceive:withCompletionHandler:)` (`UNUserNotificationCenterDelegate`): processes the
  response; the app must call the completion handler when done.
- `kSecAttrAccessibleAfterFirstUnlock` (Security): not readable after a restart until the first unlock, then readable
  until the next restart. Apple recommends it for items that background apps need.
- "Encrypting your app's files" (UIKit, developer.apple.com/documentation/uikit/encrypting-your-app-s-files): the four
  file protection levels. The default, complete until first user authentication, behaves the same way for files.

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

## 4. Screen Time crossings into the App Group

The question: can a DeviceActivityMonitor extension record threshold crossings into an App Group file that the host
app reads, on a real iPhone on iOS 26? Developers report that writes from Screen Time extensions can be dropped
silently on a device (below). The Simulator does not enforce that sandbox, so only a phone can answer.

What it does:

- **Allow** calls `AuthorizationCenter.shared.requestAuthorization(for: .individual)`. It also asks for notification
  permission, because the extension posts notifications.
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
- The screen re-reads both channels every 5 s and on returning to the app. It lists every entry with its time and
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
