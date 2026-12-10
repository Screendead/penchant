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
- the client activates App Check (App Attest with the DeviceCheck fallback; the debug provider on the emulators),
  enforced nowhere.

Left before strangers install:

- **The vice lists are unbounded,** by decision: no cap for 1.0 (`r4-vice-cap`, Jack, 2026-11-06).
- **App Check is enforced nowhere, and no device's token is accepted yet.** The function logs show every signed-in
  call carrying a token judged `INVALID` (2026-12-10). The plan is below.
- **Budget alerts** on the production project.

## App Check: the plan (Jack, 2026-12-10: the next task after the coach's photos and food log)

What it adds: a call or a Firestore request is refused unless it comes from the app as built by this signing team. It
sits on top of the sign-in and verified-email checks and replaces neither.

1. **Entitlement** (Claude). `com.apple.developer.devicecheck.appattest-environment` = `production` on the iOS Runner:
   App Check refuses tokens from App Attest's sandbox. Prove that the release build signs.
2. **Console** (Jack: it needs a private key, which Claude never handles). Create a DeviceCheck key in the Apple
   developer account; in Firebase, Security > App Check, register the app with App Attest, and with DeviceCheck using
   that key and the team's ID.
3. **The Mac.** Apple says `DCAppAttestService.isSupported` is false in an app running on a Mac, so the Mac must pass
   by DeviceCheck, which `firebase_app_check` falls back to by itself. Prove it in the app and in `PenchantSync`, a
   separate process with its own bundle ID that also writes to Firestore. If `PenchantSync` can't get a token, give it
   one through the App Group from the app, or let the app write its queue, before step 6.
4. **Watch, enforcing nothing.** Each callable logs `verifications.app` as `VALID`, `INVALID` or `MISSING` (label
   `firebase-log-type: callable-request-verification`). Go on when every device in use, a second person's included,
   has been `VALID` for three days, through a relaunch and a week-old token refresh on each.
5. **Functions first**: `enforceAppCheck: true` in `CALLABLE`. A deploy undoes it, so it is the safe half. An emulator
   build calls no function, so nothing there changes.
6. **Then Firestore** (Jack, the console's Enforce button, after its own metrics show the same; up to 15 minutes to
   take effect). A mistake here would stop every read and write on an unregistered build until it is undone, so check
   first, from Firebase's docs, that the Admin SDK in the scheduled functions is exempt and that Enforce can be turned
   off again. Authentication's enforcement is a preview: leave it off.
7. Replay protection (`consumeAppCheckToken`) adds a round trip to each call and is in beta: not now.

A debug build on the simulator against production would need a debug token; develop against the emulators instead.

Docs: https://firebase.google.com/docs/app-check/flutter/default-providers,
https://firebase.google.com/docs/app-check/ios/app-attest-provider,
https://firebase.google.com/docs/app-check/ios/devicecheck-provider,
https://firebase.google.com/docs/app-check/cloud-functions,
https://firebase.google.com/docs/app-check/monitor-functions-metrics,
https://firebase.google.com/docs/app-check/enable-enforcement,
https://developer.apple.com/documentation/devicecheck/dcappattestservice/issupported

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

**Needs Jack:** steps 2 and 6 above, and the budget alert.
