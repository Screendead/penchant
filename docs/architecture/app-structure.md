# App structure: platforms, providers, reads and writes, account, offline, tests

Flutter over Firebase Auth + Firestore (project `screendead-vice-tracker`) for iOS 15+ and macOS 12+ only (macOS 12 is
Xcode 27's and Flutter's floor); `firebase_options.dart` throws elsewhere. Both platforms are bundle ID
`com.screendead.penchant` (tests `com.screendead.penchant.RunnerTests`) on one Firebase iOS app registration
(`r2-mac-config`, 2026-11-05: the console offered no macOS app), so `macos/Runner/GoogleService-Info.plist` copies the
iOS file and the macOS options carry its `ios` app id.

**Riverpod without codegen.** `lib/providers/` is all hand-written. `userProvider` is a plain `StreamProvider` over
`authStateChanges()`, `userProfileProvider` one over `userChanges()`. Each Firestore query is a `...ForUserProvider`,
a `StreamProvider.autoDispose.family` over a snapshot stream, behind a uid-supplying wrapper (Provider chain). The
Manage Data count is a `FutureProvider.autoDispose.family` over a `count()` aggregation; while `offlineProvider` says
offline or the server cannot answer, it counts cached documents, says which, and retries after a server failure. Don't
add a query provider that watches `userProvider` itself: that shape leaked the previous user's data.
`trackerWritesProvider` is a plain `Provider` of the write layer; `packageInfoProvider` a `FutureProvider` over
`PackageInfo.fromPlatform()` for the version in Settings > About; `todayProvider` a `NotifierProvider` of the start of
the local day, moved on at local midnight and app resume; `appearanceProvider` one of Light / Dark / Match system, per
device in shared_preferences. Match that style.

**Reads and writes both go through providers.** Widgets read via `ref.watch(...)` on a provider of `AsyncValue` and
write via `ref.read(trackerWritesProvider)`: one `TrackerWrites` (`lib/writes/tracker_writes.dart`) makes every screen
write, each to one document. Its write methods (among them `addVice`, `updateVice`, `setViceArchived`,
`fillViceCategory`, `recordActivity`, `updateActivity`, `deleteActivity`, `deleteDayNote`; the class holds the full
list, including urges, check-ins, day notes, moods and Train's profile and session logs) return a `SentWrite`, some
through a `Future`: the SDK's future unchanged, the document, and for an update the fields set. `newActivityID` only
mints an id; `cachedContent`, `readUrge` and `moodIDsSince` read. Timeouts, error messages and Undo stay in the widgets, which pass the write to
`ref.read(rejectedWritesProvider.notifier).settle(write, '<what, named at write time>')`. That runs `settleWrite`
(`lib/writes/settle_write.dart`): an acknowledgement within `writeTimeout` (10 s; `e2e.yml` builds with
`--dart-define=WRITE_TIMEOUT_MS=5000`) is success, a timeout is queued (the UI says it will
sync, `record-timeout`), and only a `FirebaseException` fails. It keeps listening: a later refusal goes to
`RejectedWrites` (`lib/writes/rejected_writes.dart`, the signed-in user's refused changes, cleared on uid change),
which `MaterialApp.builder` (`lib/widgets/rejected_writes_banner.dart`) shows above every screen until dismissed. The
SDK keeps queued writes across launches but answers only the launch that made them, so `settle` also journals each
write (`lib/writes/queued_write_journal.dart`, a JSON file per Firebase project in Application Support) until its
future completes. On sign-in, a launch takes the user's leftover entries, awaits `waitForPendingWrites()` (it resolves
after a refusal as after success), reads each document's server copy with an `ownerID` query bounded to its id (the
rules deny a get of a missing document), and names in the banner each write that copy lacks (`refusedAmong`). A failed
check keeps its writes for the next launch; sign-out and account deletion clear the journal with the cache.

The amount sheet (`RecordNewActivityDialog`, `lib/widgets/record_new_activity_dialog.dart`, a modal bottom sheet), the
Log button held (`TodayLogTarget.hold`, `today-and-trends.md`), takes one `newActivityID()` per sheet, so a retry after a failed save writes the same document. The entry editor
(`ViceActivityEditorPage`) is the same sheet over the stored entry, with Delete: the one editor every entry opens, from
its bead, its row in the habit's entries or a deep link. A meal's one editor is `changeMealFood`
(`lib/train/food/ui/event_flow.dart`): the change sheet, which for a meal of several items lists each item's amount, with
the meal's only delete. Their stepper (`AmountFields`) steps
by 5 for a habit whose stored typical is 10 or more (`storedTypicalsProvider`), landing on multiples of 5, else by 1. One-tap "log one"
(`logOne`, `lib/writes/log_one.dart`: a Log-fan wedge tap, a habit key, the Mac's Log menu) logs 1 (`defaultQuantity`; there is no per-habit default) now with a
new id per tap, so two taps are two entries. Its Undo bar (`showUndoBar`, `lib/widgets/undo_bar.dart`;
`undo-duration`: 8 seconds) also asks "What was going on?" (`askWhatWasGoingOn`, `lib/writes/what_was_going_on.dart`:
the trigger picker for that entry, its pick saved by `updateActivity`, nothing after Undo; opening it closes the bar,
so the picker offers Undo log while open, which the record sheet's and editor's pickers do not), and shows at once, since the entry is on the device when written, and says queued after 10 s
unanswered. Both Undo through `undoLog`.

**What was going on?** (round 20, Jack, 2026-11-15). `askWhatWasGoingOn` opens `WhatWasGoingOnSheet`
(`lib/widgets/what_was_going_on_sheet.dart`), three panels over `NotePanels` (`lib/widgets/note_panels.dart`): the
note, tags, the urge. Only Back and Next move between them (no swipe; an off-stage panel takes no focus, semantics or
taps), with Done, the step count and Undo log on each; what it saves, and how, is as before. With a `NoteReader`
(`claude-features.md`) and a note, the tags panel shows the note and turns each phrase the reader quotes into a selected chip the
person can drop; with no reader, no note, an error or 10 s without an answer it is the hand picker, which is always
there. Nothing is saved until Done. The record sheet and the entry editor keep `showTriggerPicker`, which returns
the triggers alone. While Mood is on, the pickers offer no Feeling tags and the sheet takes feelings from the wheel, linked
to the entry (`mood.md`, Where moods show).

Every Firebase Auth call goes through `ref.read(accountProvider)`, one `Account` (`lib/account/account.dart`):
sign-in, register (plus verification email), Sign in with Apple, anonymous guest start, linking a guest to email and
password (same uid, then verification email), linking Apple to the signed-in account, password reset,
re-authentication, profile and email changes, sign-out, and account-wide Firestore work.
`fetchData` pages the user's vices and activities for export from the server, so offline it fails
rather than return a partial cache (`lib/account/export.dart` builds CSV and JSON; `exportShareProvider` hands them to
the share sheet). `deleteAccount` re-authenticates (not a guest: no password), deletes every owned document in batches
of 500, then the Auth user; a failure after the first batch is a `DeletionIncompleteException`; any other removed
nothing. A guest's sign-out is that deletion (Jack, 2026-11-06), since nothing can sign back in to a guest's uid and
its documents would stay on the server for good; offline it fails before removing anything and the guest stays signed
in. Sign-out and deletion first wait up to 5 s for pending writes, throwing `UnsyncedEntriesException` rather than
discard them silently or let one land after the sweep, then `terminate()` Firestore and `clearPersistence()`. The Dart
instance keeps the settings `firebase_init.dart` gave it (cache, or emulator host); the plugin builds a fresh native
instance from them on the next call. User-facing Auth error text comes from `authErrorMessage`
(`lib/account/auth_errors.dart`), never Firebase's message; account and deletion copy is in
`lib/account/account_copy.dart`.

**Sign in with Apple** (Jack, 2026-12-11: the preferred way in). The sign-in screen's first button, above the email
forms and the guest start, is "Continue with Apple" (`AppleSignInButton`, `lib/design/apple_button.dart`: black or
white as Apple's guidelines require, the logo the system font's Apple glyph). It is firebase_auth's own
`AppleAuthProvider` through `signInWithProvider`, `linkWithProvider` and `reauthenticateWithProvider`, which the
plugin runs natively (`ASAuthorizationController`) on iOS and macOS alike; it asks Apple only for the scopes added, so
`Account` adds `email` and `name`. An Apple ID Firebase has not seen becomes a new, empty account, so an existing
account adds Apple from Account Settings ("Sign in with Apple", or "Continue with Apple" in a guest's "Save your
journal"): linking keeps the uid, and with it the journal key (`keys/{uid}`, keychain `penchant.journal-key.<uid>`)
and every sealed entry. The app never merges or migrates accounts: an Apple ID that already has an account
(`credential-already-in-use`), or whose email belongs to another (`email-already-in-use`), is refused with words that
say what to do, and the screen never uses the updated credential Firebase's error carries. On the sign-in screen,
`account-exists-with-different-credential` (the Apple ID's email has an email account) says to sign in with that
email and add Apple; a line under the button says the same in advance, since under Hide My Email an existing user
would get a second, empty account instead. Firebase itself may link on sign-in: its users page lists Apple as a
trusted provider that "overwrites" an untrusted one with the same email, such as an unverified password (read from
firebase.google.com/docs/auth/users, not seen on a device). Closing Apple's sheet (`canceled`, `isAppleCancel`) says nothing. An
account that signs in only with Apple shows its email read-only (changing it needs a password it lacks) and no
verification row; Apple counts as verified for Claude in the app (`signsInWithApple`) and on the server
(`claude-features.md`, `server.md`). Deleting an account with Apple, whatever else it has, re-authenticates with
Apple's sheet instead of a password, then, after the pending-writes wait and before the first batch, revokes the Apple
token with the sheet's one-use authorization code (`revokeTokenWithAuthorizationCode`, which the App Store requires
and which needs the Apple provider's Services ID and key in the Firebase console); a refusal there removes nothing,
and after a later failure the same Apple ID still signs in to the uid. Runner's entitlements (iOS, and macOS Debug and
Release) carry `com.apple.developer.applesignin`; PenchantSync and the widgets never sign in.

**Provider chain.** Each `...ForUserProvider` family is keyed on the uid (and its other parameters) and wrapped by a
plain `Provider.autoDispose` (or `.family`) of `AsyncValue` selecting the uid from `userProvider` via
`watchForSignedInUser` (`lib/providers/signed_in_user.dart`): `viceListProvider` and the activity day, history, graph,
single-activity and count providers. `unarchivedViceListProvider` filters `viceListProvider` on the device rather than
querying `archived`: a field filter matches only documents holding the field, and vices written before 2024-08-14 lack
it. The wrapper is loading, with no value, while nobody is signed in, and each user's query is a separate provider,
because riverpod carries a provider's last value into a rebuild's loading state: one provider rebuilt on a user change
leaked the previous account's data. Widgets watch the wrapper; tests override it with an `AsyncValue`, or override the
family to test the wrapper. Families and wrappers are all `autoDispose`, so leaving a day, range or page closes its
listener; an unwatched wrapper would keep its family's listener open, deaf once sign-out terminates Firestore, so the
same user signing back in would see a frozen list. No activity provider depends on the vice list: the day query
filters on `ownerID` and `createdAt` alone (an `in` filter on vice IDs takes at most 30) and Today drops activities of
vices it does not draw. `null` means loading; an empty list, no data. Never gate UI on `ref.read(provider.future)`: in
riverpod 3 a read with no other listener pauses the stream and the future never resolves; render loading and error
from the watched `AsyncValue`. A `User` is a snapshot that profile updates and `reload()` never change; only
`userChanges()` re-emits after them, and also on every token refresh. So only screens showing the profile watch
`userProfileProvider`: Account Settings (calling `Account.reloadUser()` on opening and app resume, for a verification
made elsewhere), Settings (a `select` on email and guest status), and Today's `guestDaysLeftProvider`
(`lib/account/guest_expiry.dart`, the warning before Firebase's 30-day clean-up deletes a guest account). Linking a
guest leaves `userProvider`'s `User` anonymous, so guest checks ask `Account.isGuest`; the chain stays on
`userProvider`.

**Query bounds.** Day and graph queries are bounded by their date window, but for weigh-ins, which are listened to
whole by owner while a screen or Train's notices need them (a few hundred small documents in years; `training.md`,
Weigh-ins); Today follows the last 100 days of meals
(`mealLogDays`, for someone with coach state) and Train's logs of `sessionLogDays`; the cookbook listens to the last 52 weeks of meal plans, one document a week, only while it is open; history pages 50 at a time
(`ViceActivityHistoryPage.pageSize`, plus one to learn whether older entries exist); while Mood is on, Today listens
to the shown day's moods (two days, for a late "today overall"), the entry sheet to the three days around its entry, and
the mood history to 31 days of moods plus one plain read of 30 days of entries per open, the mood journal to 91 days
of moods, 90 more for each "Show earlier"; the calendar sheet reads one
month for its dots (the day query's shape and index); the editor listens to its one document; Manage Data counts each
vice's activities with a server-side `count()`, which is not live, ignores writes queued on the device, and fails
offline. Insights, Ask and the weekly review read every activity from 2000 (the date picker's floor) to today, an
unbounded activity query, through `readJournal` (`lib/providers/journal_read.dart`, behind
`viceActivityRangeForUserProvider`): once per open, not a listener, so a log written meanwhile shows on the next open.
A device's first read for a uid, one 7 days after its last full read, and every read where Firestore has no disk cache
(emulator builds) is the full `get()`; it keeps a cursor per uid in shared_preferences (the newest server `updatedAt`
seen less 5 minutes, or the epoch, and the full read's date; timestamps only, cleared with the cache on sign-out and
deletion). Any other open asks the server for entries with `updatedAt` at or after the cursor, one `count()` of the
range, and reads the range from the cache with the delta laid over it; a count that differs (a delete elsewhere, an
evicted entry, an unstamped create by an older build) or any failure (offline, an index building) falls back to the
full `get()`, which offline answers from the cache. An older build's edit elsewhere changes neither cursor nor count,
so this device may miss it for up to 7 days. Ordinary open (an estimate): a read per entry the delta returns (at least
the newest, which the 5-minute overlap returns again) plus 1 per 1,000 entries counted; a full read costs one per
entry. A shorter range (the heavy-day window, a review week) is a plain `get()`. Ask also reads every day note once
per open (`allDayNotesProvider`: `ownerID` equality alone, the automatic index). Habits learns whether
entries of a deleted (or foreign) habit exist by one more `count()`, every owned activity, less each habit's count
(`deletedHabitCountProvider`, shown only when every count is the server's); only then is its "Deleted habit" row there,
and `DeletedHabitPage` reads every owned activity once per open (the export's shape, paged by document id, from the
server), then every owned vice, to list those of no vice. Their deletes are confirmed on the page, with no Undo: the
rules refuse recreating an entry whose vice the writer does not own. The vice lists have no limit (`r4-vice-cap`, under
Days in `data-model.md`).

**One event, logged once** (`docs/fitness/one-event.md`; `lib/one_event/`). Anything that logs, changes or deletes an
entry that may be food goes through `OneEvent` (`oneEventProvider`), never `TrackerWrites` alone: `tap` for an entry,
`editEntry` for a change, `deleteRest` beside a delete (`undoLog` and `deleteWithUndo` call it). It returns the entry's own
`SentWrite` for the caller to settle and follows the rest itself, banner included.
- `EventDesk` (pure) plans a step as an `EventChange`: every document once, with what it was, so its inverse is the Undo.
  `EventService` writes one, entries before meals, one step at a time. `applyActions` plans on a desk too, a fresh one for
  each run of the transaction (`OneEvent.coachDesk`), and returns `Applied.entries` beside `Applied.meals`.
- An entry's food is read the other way round, from `eventBookProvider`: one map, built once for each change to the food
  log and empty until the coach was first used. A row asks it by id (`entryFoodProvider`) and reads nothing.
- `oneEventKeeperProvider` (listened in `main.dart`, so never by the headless flush) holds the coach state and the food log
  open for the next tap, and runs `complete` on open, on resume and after a flush. `complete` looks on the device first, so
  an ordinary open reads nothing from the server; a tap from elsewhere it finishes only on the server's word, because a
  second `set` of one id wins whole (`tests/firestore-rules/rules.test.js`, "one event written by two devices"). Its
  refusals are dropped, not shown.
- `test/one_event_world.dart` is two devices and a server that apply writes; `test/one_event_test.dart` covers the contract's
  tables on it.

Tests in `test/` run without Firebase, overriding providers in a `ProviderScope` or `ProviderContainer`
(`test/fakes.dart` builds models and a mocked `User`). Firestore writes go through `TrackerWrites` and Auth calls
through `Account`, so fakes cover every write path: `test/fake_writes.dart` records each write (for
`trackerWritesProvider.overrideWithValue`), `test/fake_account.dart` likewise for `accountProvider` and
`exportShareProvider`. Code calling `FirebaseFirestore.instance` or `FirebaseAuth.instance` directly is untestable
that way; `integration_test/` drives the real app on an iOS Simulator against the emulators instead (CLAUDE.md's Commands covers
it and the rules suite).

**Offline.** Production Firestore has disk persistence and an explicit 100 MB cache (`_configureFirestoreCache`,
`lib/firebase_init.dart`); the emulator path has persistence off. Every write awaits through `settleWrite` (Reads and
writes, in this file). `ViceActivity.pending` carries `hasPendingWrites`; the day and history providers listen with
`includeMetadataChanges: true` so the server's acknowledgement clears it. `offlineProvider` is true once a vices
listener has answered from cache for three seconds; it drives the offline banner and an empty day's offline wording.
`syncStatusProvider` (`lib/providers/sync_status_provider.dart`) drives the header's Synced/Syncing pill and the menu
footer: `TrackerWrites` reports each write as issued, and the tracker calls `waitForPendingWrites()` again after each
(a wait covers only writes issued before it, earlier sessions' included), so Synced means every write is acknowledged.
The day's "not yet synced" note shows only offline. The whole-journal read (Query bounds) waits up to 2 s for queued
writes before its `count()`, which skips the cache and queued writes, and offline answers from the cache as before.

**Household seam** (`lib/household/household_providers.dart`, `household_kitchen.dart`). `householdProvider` (a
`householdForUserProvider` family behind `watchForSignedInUser`) resolves the account's household and opens its key:
`NoHousehold`, `HouseholdOpen` or `HouseholdLocked`. `kitchenStoreProvider` and `mealPlanStoreProvider` follow it: the
personal Firestore stores in none (or with no journal key), the household's stores while open, and
`UnavailableKitchenStore` (reads nothing, refuses writes) while it loads or is locked, never the personal stores in its
place. A household write's `SentWrite.collection` is the household path, so `settleKitchen` and `settleMealPlan` skip the
queued-write journal for it: a transaction is never queued, and needs a connection. A household plan's shopping
ticks are the exception, a plain update of `ticks` alone that queues offline (`HouseholdMealPlanStore.writeTicks`);
`settleTicks` skips the journal for them too.

**Household pages** (`lib/household/ui/`, Settings > Household, route `/settings/household`; stills in
`docs/pitch/round-29/household/`). `HouseholdPage` shows each state: none (Start, Join; both need the journal key),
open (members as "You" and "The other member" until summaries carry a name, What you share, Pair a device again, Leave
household) and locked (Pair this device again, which is `join` re-pairing). It calls `finishMove` once per household id
whenever `HouseholdOpen.needsMove`. Start creates the household, then "Bring your kitchen in?" (`BringInPage`, through
`kitchenBringInProvider`, which nothing provides since the bring-in runs by itself, so the page steps aside) and `InvitePage`: the QR
(`HouseholdQr`, the `barcode` package, dark modules on a light field in both themes), the code in groups, a countdown
from `clock`, and "Send code instead", which makes a sent code (`inviteSentFor`) for the share sheet and withdraws the
shown one; leaving the page withdraws an unspent shown code, never a sent one. It says "Joined." when the household
gains a member. `JoinPage` opens the iPhone's camera (`qr_scanner.dart` over `ios/Runner/HouseholdScanChannel.swift`,
an AVFoundation QR reader that returns the text and keeps nothing) with "Type the code instead"; the Mac types it, with
the recovery key's typo checks in household words (`householdCodeProblem`). The code never reaches an error report,
log or route name. `JoinConfirmPage` joins, then bring-in and `SharePage`. Leaving asks with "Keep a copy of the
kitchen and plan" checked; the copy goes through the personal stores, bounded by `leaveCopyTimeout`, and a copy that
fails or times out leaves the person in the household. A locked member cannot leave from here yet (`leave` takes a
`HouseholdOpen`).
