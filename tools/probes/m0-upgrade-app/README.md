# M0 probes: in-place upgrade, queued writes, widget intents

A throwaway iOS app (`xcodegen generate`, then build the `M0Probe` scheme for a Simulator) with the shipping
bundle id `com.screendead.penchant`, so it installs over the frozen Flutter app. It reads the Flutter app's journal key
item, queues a Firestore write across a kill, and carries a widget with two intent buttons. Run on an iPhone 18 Pro
Max Simulator (iOS 26) against the emulators, 2026-12-18.

## 1. Does the Swift app read the Flutter app's keychain item with nothing typed? Yes.

- Master's Flutter app (debug, emulator define) signed in as the seed user; the emulator's `keys/<uid>` record then
  held keyID `BSEfZwKph33sCfp0zrwcyw==`.
- The probe was installed over it with `simctl install` (no uninstall) and launched: "FOUND", keyID
  `BSEfZwKph33sCfp0zrwcyw==`, the same.
- The item as flutter_secure_storage_darwin 0.3.2 wrote it: generic password, service
  `flutter_secure_storage_service`, account `penchant.journal-key.<uid>`, value
  `{"v":1,"key":<base64>,"recovery":...}`, access group `8N575942RT.com.screendead.penchant` (the app identifier;
  the app has no `keychain-access-groups` entitlement), synchronizable, accessibility `ck` =
  `kSecAttrAccessibleAfterFirstUnlock`, readable in the background after the first unlock.
- Caveats:
  - The Simulator does not enforce access groups or iCloud Keychain the way a device does. The synced item seen here
    is what a device with iCloud Keychain holds; a device that refused sync holds a `cku` (this-device-only) item
    instead. The reader must ask for `kSecAttrSynchronizableAny`, as this probe does.
  - Adding `keychain-access-groups` later stays compatible: the app identifier group remains in the app's list, so a
    query without `kSecAttrAccessGroup` still finds the item. The widget extension cannot read it, because it sits in
    the app's own group. If the new app wants extensions to reach the key, it copies it into a shared group on first
    launch.

## 2. Does a write queued offline survive the app being killed? Yes.

- Firebase iOS SDK 12.19.3 (master's pin), persistent cache, Firestore emulator under project `demo-m0probe`. That
  project's open rules for `probes/` were set through the emulator's REST API, so `demo-tracker`'s rules were left
  untouched.
- Launch 1 (`-probeMode offlineWrite`): `disableNetwork`, `setData` on `probes/<new id>`, and the listener shows
  "pending (local only)". Then `simctl terminate`.
- The emulator's `probes/` listing was taken before launch 1, after it and after the kill: the document was absent
  each time.
- Launch 2 (`-probeMode online`) writes nothing and only listens. It shows "pending" from the cache, then
  "acknowledged by emulator". The emulator listing 10 s later contains the document.
- A write queued during a first run with a broken emulator config also survived two kills and a reinstall, and
  arrived on the same relaunch.
- Gotcha: assigning `db.settings` after `useEmulator` dropped the plaintext flag, which caused TLS handshake errors.
  Set host, `isSSLEnabled = false` and the cache in one `FirestoreSettings`.

## 3. Does a widget button's intent run in the app's process? Yes, for a `LiveActivityIntent`.

- Apple, "Adding interactivity to widgets and Live Activities" (WidgetKit docs,
  developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities): a widget's intent
  runs in the widget extension by default. It runs in the app's process when `openAppWhenRun` is true, or when the
  intent conforms to `AudioPlaybackIntent`, `ForegroundContinuableIntent`, `LiveActivityIntent` or
  `PushToTalkTransmissionIntent`.
- The `LiveActivityIntent` page adds that the system launches the app process without opening the app.
- The probe had the app terminated, then the widget's buttons were tapped on the Home Screen. Each writes its process
  into the app group:
  - `MarkInAppIntent: LiveActivityIntent` recorded `com.screendead.penchant pid 29086`. The app was launched in the
    background without coming forward; the later `simctl launch` returned the same pid 29086.
  - `MarkPlainIntent: AppIntent` recorded `com.screendead.penchant.m0probewidgets pid 27181`, the widget extension.
- The intent source must be compiled into both the app and the extension targets (`Shared/`).
