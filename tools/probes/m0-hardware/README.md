# M0 hardware probes: key read on a locked phone, haptics, shader cost

A throwaway iOS app for the three M0 checks only a real iPhone can answer (`build-order.md`, "Proof on a device").
It is called Probe, bundle id `com.screendead.penchant.probe`, team `8N575942RT`. It installs beside Penchant and
never replaces it. It has no app group and no `keychain-access-groups` entitlement, so its keychain group is its own
app identifier. It cannot see Penchant's keychain items, app group or files.

## Build

```bash
cd tools/probes/m0-hardware
xcodegen generate
xcodebuild -project HardwareProbe.xcodeproj -scheme HardwareProbe -configuration Debug \
  -destination generic/platform=iOS -allowProvisioningUpdates -derivedDataPath build/dd build
# app: build/dd/Build/Products/Debug-iphoneos/HardwareProbe.app
xcrun devicectl device install app --device <phone> build/dd/Build/Products/Debug-iphoneos/HardwareProbe.app
```

When the checks are done, delete Probe from the phone (`xcrun devicectl device uninstall app --device <phone>
com.screendead.penchant.probe`, or hold its icon). Tap "Remove test keys" first: keychain items outlive the app.

For a Simulator pass, the launch arguments `-notifyDelay 5` and `-runSeconds 8` shorten the waits.

## The 2-minute script (plus 6 minutes hands off)

Before you start: phone charged above 50%, not plugged in, Low Power Mode off.

1. **Key read, locked (about 90 s).** Open Probe › 1. Tap Start and allow notifications. Lock the phone at once with
   the side button. Wait. After a minute the notification arrives. Do not unlock. Long-press it (or swipe it left and
   tap View), then tap **Read key**. Now unlock, open Probe › 1 and screenshot. YES means the key was read while the
   phone was locked. Tap "Remove test keys".
2. **Haptics (about 30 s).** Probe › 2. Tap Play on each row and give it a thumb. Screenshot the list.
3. **Shader cost (6 minutes, hands off).** Probe › 3. Tap Run Terminal and put the phone down face up. It returns to
   the list after 3 minutes. Tap Run Neon and do the same. Screenshot both results.

Send the screenshots. Then delete Probe.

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
