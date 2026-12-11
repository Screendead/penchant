# Harden the backend before strangers can install the app

**Priority:** release blocker

## What

The rules rewrite (PR #27) is live in production since 2026-11-03, and queue item 1b added the quantity, name-length
and vice-ownership checks. Option B below was built in PR #55.

Done (PR #55):

- every activity query is bounded: the day and graph queries by their date window, history by 50-entry pages, the
  editor by its one document, Manage Data by a server-side `count()`; the day query's new index is in
  `firestore.indexes.json`;
- every query is keyed on the signed-in uid, so the previous user's data no longer shows after a sign-out;
- the client activates App Check (App Attest on the iPhone, DeviceCheck on the Mac; not at all on the emulators),
  enforced nowhere.

Left before strangers install:

- **The vice lists are unbounded,** by decision: no cap for 1.0 (`r4-vice-cap`, Jack, 2026-11-06).
- **App Check is enforced** (2026-12-11): Jack did the console steps and switched on enforcement for Cloud Firestore,
  Cloud Storage and Authentication; the callables enforce it in code. The Team ID was first set to another team, which
  refused every token until corrected to `8N575942RT`. Every device in use (two iPhones and the Mac) was accepted the
  same evening, once each app was quit and reopened. Authentication's enforcement is a Firebase preview, kept on by
  Jack's choice. The plan below is the record.
- **Budget alerts** on the production project.

## App Check: the plan (Jack, 2026-12-10: the next task after the coach's photos and food log)

What it adds: a call or a Firestore request is refused unless it comes from the app as built by this signing team. It
sits on top of the sign-in and verified-email checks and replaces neither.

**Why every token is `INVALID` today.** When the SDK cannot get a token it sends a fixed placeholder, base64 of
`{"error":"UNKNOWN_ERROR"}`, in the same header (`GACAppCheckTokenResult.m`, app-check 11.3.2; Functions, Firestore and
Auth all do it). So `INVALID` today means "this device got no token"; nothing is registered, so there is no real token
to refuse. (Later it would also cover an expired or foreign one.) A client that sends nothing is `MISSING`. Two things
each suffice to stop the iPhone, and the server's log cannot say which answered: the app is not registered, and a
development-signed build without the entitlement uses App Attest's sandbox, which App Check refuses. Both must go.

### Built (2026-12-10), enforcing nothing

1. **iPhone.** `com.apple.developer.devicecheck.appattest-environment` = `production` in
   `ios/Runner/Runner.entitlements` only: the widgets and the watch app never call Firebase. Proved on a signed release
   build: the app is signed with it and the profile, which Xcode refreshed to add App Attest, allows it.
2. **Mac and PenchantSync.** DeviceCheck, chosen by name in `lib/firebase_init.dart` rather than through the plugin's
   fallback. On a Mac running macOS 27, a probe signed with each one's own bundle ID, profile and entitlements said App
   Attest unsupported and DeviceCheck supported, and got a device token from Apple in both (`tools/app-check-probe/`).
   No Mac entitlement is needed. That proves Apple's half; whether Firebase accepts the token shows only once the app is
   registered.
3. **PenchantSync shares the app's Firebase app ID** (it carries the same `GoogleService-Info.plist`) and, through the
   keychain group, the app's cached token. So it needs no Firebase registration of its own. The exchange names the
   Firebase app and the key belongs to the team, not to a bundle ID, so its own token should be accepted too (inferred:
   Firebase documents no bundle check). What will stop it is the client API key, which allows `com.screendead.penchant`
   only, while the helper's requests say `com.screendead.penchant.sync` (Jack's step 5).
4. **A line in the device log at each launch**: `App Check (<provider>): token valid for 59 min, after 412 ms`, or
   `failed,` and the error codes; never the token. Search Console.app for `App Check (`, choosing the iPhone or the Mac;
   or on the Mac run `log show --last 1h --predicate 'eventMessage BEGINSWITH "App Check ("'`. PenchantSync's line asks
   for an uncached token, so it speaks for the helper itself. It runs only with something to write: quit Penchant, log
   from the menu bar, wait a minute.
5. **A failing token blocks nothing.** Activation makes no request; screens read Firestore's cache first and writes stop
   waiting after 10 s. Offline, the exchange fails at once. What does wait for the token is each connection to
   Firestore, each sign-in request and each callable: behind a network that swallows packets, up to URLSession's 60 s a
   request, and for Apple's own answer with no documented limit. The callable's timeout starts only after the token, so
   `callClaude` now bounds the whole call. A refusal by the server is not asked again at once: for a day after a 400 or
   404, else from 1 s doubling to 4 h, kept in memory, so a relaunch asks afresh.

### Jack's steps

Claude never handles the key. Where a page's documentation names no button, this says so.

1. Apple developer account, **Certificates, Identifiers & Profiles > Keys**: the add button (+), a **Key Name**, tick
   **DeviceCheck**, **Continue**, **Confirm**, **Download**, **Done**. The `.p8` file downloads once only. Select the
   key in the list to see its key identifier, under the name.
   (https://developer.apple.com/help/account/keys/create-a-private-key/,
   https://developer.apple.com/help/account/keys/get-a-key-identifier/)
2. Firebase console, **Project settings > Your apps**, the iOS app `com.screendead.penchant`: if **Team ID** is empty,
   the edit icon beside it, paste the team's ID, **Save**. Both providers check against it.
   (https://support.google.com/firebase/answer/9137750)
3. Firebase console, **Security > App Check > Apps** tab, the same app: register it with **App Attest**. Keep the
   1 hour token life. (https://firebase.google.com/docs/app-check/ios/app-attest-provider; names no button)
4. Same tab, same app: register it with **DeviceCheck** too, giving the `.p8` file and the key identifier from step 1.
   This is the Mac's, which shares the app's registration; there is nothing to register for PenchantSync.
   (https://firebase.google.com/docs/app-check/ios/devicecheck-provider; names no button)
5. Google Cloud console, **Credentials**, the iOS key that allows `com.screendead.penchant`: under **Application
   restrictions > iOS apps**, **Add**, `com.screendead.penchant.sync`, **Done**, **Save**. Skip it if it is listed
   already. (https://docs.cloud.google.com/docs/authentication/api-keys)
6. Quit and reopen Penchant on the iPhone and the Mac, on builds that have this change.

### Then

1. **Watch.** Each callable logs `verifications.app` as `VALID`, `INVALID` or `MISSING` (label `firebase-log-type:
   callable-request-verification`). PenchantSync calls no function, so its own log line and Firestore's metrics
   (**Security > App Check > APIs** tab) are its evidence. Go on when every device in use, a second person's included,
   has been `VALID` for three days through a relaunch on each, and PenchantSync has logged a token.
2. **Functions first**: one line in `CALLABLE` (`functions/index.js`), which every callable spreads:

   ```js
   enforceAppCheck: true,
   ```

   A device that isn't accepted then gets `unauthenticated` from every Claude feature, which the app shows as that
   feature's ordinary failure; the journal, sync and the scheduled functions go on. Removing the line and deploying
   undoes it.
3. **Then Firestore** (Jack: **Security > App Check**, expand Cloud Firestore's metrics, **Enforce**, confirm; up to 15
   minutes to take effect). A device that isn't accepted can then neither sync nor load what it hasn't cached, and a new
   install can't open the journal. Entries written meanwhile may be lost (below). Before this step, find in Firebase's
   docs that the Admin SDK in the scheduled functions is exempt (its API reference says only that "some services" let
   service accounts through) and where the console turns enforcement off (the API has an `UNENFORCED` mode; the docs
   name no button). Authentication's enforcement is a preview: leave it off.
4. Replay protection (`consumeAppCheckToken`) adds a round trip to each call and is in beta: not now.

### What could lock a device out once enforced

- **Writes queued on a refused device might be dropped, not only delayed.** The Firestore SDK throws a queued write away
  when the server answers it `permission-denied` on an open stream; refused while the stream is still opening, it keeps
  the write and tries again. A refused App Check token should be the second, but Firebase documents neither the status
  nor the moment. So Firestore's step waits until every device passes.
- **The Mac's DeviceCheck token may not be accepted at all.** Apple runs separate development and production DeviceCheck
  servers, and says nowhere whether production takes a token from a development-signed app, which is what the Mac runs.
  Only the launch line after step 4 can tell. The iPhone has no such doubt: Apple documents `production` in a
  development build.
- **PenchantSync without step 5.** It passes while the app's token is fresh (up to an hour after Penchant closes), then
  fails, and the widgets' logs wait for the app.
- A build from before this change on an iPhone: no entitlement, no token. The old `com.screendead.tracker.tracker`
  install likewise.
- Revoking the DeviceCheck key, or changing the signing team, stops the Mac within a token's life (1 hour by default).
- App Attest failing on the iPhone does not fall back to DeviceCheck; only a device without App Attest does.
- The iOS Simulator, and any run against production from it. Develop against the emulators.

Docs: https://firebase.google.com/docs/app-check/flutter/default-providers,
https://firebase.google.com/docs/app-check/cloud-functions,
https://firebase.google.com/docs/app-check/monitor-metrics,
https://firebase.google.com/docs/app-check/monitor-functions-metrics,
https://firebase.google.com/docs/app-check/enable-enforcement,
https://firebase.google.com/docs/reference/appcheck/rest/v1/EnforcementMode,
https://developer.apple.com/documentation/devicecheck/dcappattestservice/issupported,
https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.devicecheck.appattest-environment,
https://developer.apple.com/documentation/devicecheck/accessing-and-modifying-per-device-data

Health and calendar data never reach Firestore (see the [insights engine](../insights/insights-engine.md)), so the
backend holds only the user's own logs.

## Why

- SOURCED (register, before PR #55): every list query streamed unbounded data, which grows the read bill and the
  cold-start time with every year of history a journal user builds.
- INFERENCE: a privacy-positioned journal survives a bug, not a breach or a runaway bill.

## Options

- **A.** Bounded queries only.
- **B.** A, plus App Check. Read the current Firebase App Check docs for Flutter on Apple platforms first.
- **C.** B, plus per-user write-rate limits in the rules.

## Recommendation

Claude's recommendation: **B**, plus budget alerts, which cost nothing. Built in PR #55 apart from what is listed as
left above. Jack left the vice lists unbounded for 1.0 (`r4-vice-cap`).

**Effort:** M (S left, plus three days of watching before each enforcement)

**Revenue impact:** Avoids risk.

**Depends on:** nothing.

**Needs Jack:** his steps above, Firestore's enforcement, and the budget alert.
