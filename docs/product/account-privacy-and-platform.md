# Account, privacy and platform

This part covers everything around the journal rather than in it: how a person gets in, how their journal stays
private, how they keep a copy of it, what happens without a connection, what Settings holds, how a fault gets
explained, and how the app behaves on the Mac and the Apple Watch. Penchant is a journal for one person's own use, on
iPhone, Apple Watch and Mac, with one account shared across those devices.

Words used here:
- **The journal**: everything the person has recorded: habits, entries, day notes, urges, check-ins, moods, training,
  food, weigh-ins, the coach's notes and chat, kitchen and meal plans.
- **The journal key**: the secret that encrypts the journal's content. It never reaches the server in a form the
  server can use.
- **The recovery key**: a 32-character code that unlocks the journal key on a device that has no other way to get it.
- **Sealed**: encrypted with the journal key, so only the person's own devices can read it.

## Getting in: the sign-in screen

State: shipped.

The first screen shows the Penchant mark, "A private journal of your days." and three ways in: Continue with Apple, an
email and password (with Sign in and Create account tabs), and Start without an account. A line at the foot says "Your
journal is private to your account."

Rules:
- Continue with Apple signs in or creates an account in one step. If the Apple ID's email already belongs to an email
  and password account, the screen says so and tells the person to sign in with email, then add Apple in Account
  Settings. A hint under the button says the same for people who already have an email account.
- Create account asks for email, password and a confirmation. A live checklist shows the password rule: at least 8
  characters, an upper-case letter, a lower-case letter, a number, and the two entries match. Create account stays off
  until every item passes.
- A new email account gets a verification link by email at once. The person can use the app before verifying.
- Sign-in errors are plain and do not reveal whether an address has an account: a wrong email or password both read
  "That email and password do not match an account." Other messages cover an invalid address, too many attempts, no
  connection and a disabled account.
- On the Mac, the email and password fields work with the system's password AutoFill, so saved passwords fill both at
  once.
- After sign-in, an account with no habits at all (archived ones count) goes through onboarding, once the server has
  confirmed the list is empty (see the habits and Today spec).

## Forgotten password

State: shipped.

"Forgot password?" on the sign-in form opens a small dialog with the email filled in from the form. Send link emails a
reset link.

Rules:
- The app always answers "If an account exists for that address, a link to reset its password is on its way." It
  never says whether the account exists. Only a real failure, such as no connection, shows an error instead.
- The new password is chosen on the web page the link opens, not in the app.

## Guests

State: shipped.

Start without an account gives the person a full journal with no email or Apple ID. It is meant for trying the app.
The journal lives on the server like any other, but nothing can sign back in to it, so it is lost on sign-out,
reinstall or a new device.

Rules:
- Settings shows the account as "Guest". Account Settings replaces the profile with "Save your journal": Continue with
  Apple, or add an email and password (same password rule as sign-up). Either keeps every entry and makes it a normal
  account. Adding an email sends a verification link.
- If that Apple ID or email already has its own account, saving is refused, because signing in to it would leave the
  guest journal behind. The person must choose another.
- A guest journal can be erased by the service any time after it is 30 days old. From 10 days before that, Today
  shows a warning with the days left. In the last 3 days a sheet asks the person to save it, once a day. At zero the
  warning says it can be erased at any moment. Saving the journal removes every warning at once.
- Signing out as a guest means erasing: the app asks "Erase your guest journal?", explains nothing can sign back in,
  and needs a connection. Erase and sign out deletes every record from the server and the device. If it fails partway,
  the person stays signed in and can try again to finish.
- A guest cannot restore a backup, and cannot use any Claude feature.

## Account Settings

State: shipped.

Settings > Account shows the person's profile, how they sign in, and Delete account.

Rules:
- Profile: display name, email and photo address, saved with Update Profile. The page reports what was saved.
- Changing the email asks for the current password, then sends a link to the new address. The address changes only
  when that link is followed. An account that signs in only with Apple cannot change its email here ("Your Apple ID
  manages this address").
- For an email account, a row says "Email verified" or "Email not verified" with Resend link. The status refreshes when
  the page opens and when the person comes back to the app, since the link is usually opened elsewhere.
- Sign in with Apple: Add links an Apple ID to the account, so either way of signing in opens the same journal. If the
  Apple ID already has its own Penchant account, nothing changes and the page explains how to free it. Once on, the row
  says Apple signs in to this journal.
- Claude features need a verified email, or Apple sign-in (Apple's addresses count as verified). Until then they say
  "Add and verify an email address first." and lead here.

## Signing out

State: shipped.

Sign out sits at the bottom of Settings. It first waits a few seconds for entries made on this device to reach the
server.

Rules:
- If entries have not synced within about five seconds, the app asks: "Entries not synced. Signing out now deletes
  them." The person can cancel and reconnect, or Sign out anyway.
- Signing out removes from this device everything of the journal: the cached copy, the queue of unsent changes, every
  encrypted device file and the diagnostics event log. Device-only choices such as the theme and Preview switches stay.
- Every open page closes and the sign-in screen shows.

## Deleting the account

State: shipped.

Settings > Account > Delete account permanently removes the account and everything in it. There is no separate
"delete everything but keep the account". The nearest thing is Start a new journal (see Lost recovery key), which
abandons old entries but keeps the account.

Rules:
- A confirmation says what goes and that it cannot be undone, with three choices: Cancel, Export first (opens the
  export and stops) and Continue.
- The person then proves it is them: their password for an email account, or Apple's own sheet for an account with
  Apple. Deleting an Apple account also revokes Penchant's access to that Apple ID.
- Deletion needs a connection. If any entry on this device has not synced, it refuses before removing anything.
- In order: the person leaves any household (the other member keeps it), then every record they own is deleted from
  the server, then the journal key's record, then the sign-in account itself, then everything on this device.
- If it fails before anything is removed: "Your account is not deleted. Nothing was removed." If it fails partway:
  "Some entries may already be gone; try again to finish."
- On success the app returns to the sign-in screen and says the account and all of its data are deleted.
- Records in Apple Health that Penchant wrote stay in Health. They are the person's Health data.

## End-to-end encryption

State: shipped.

The content of the journal is encrypted on the person's own devices with a key only those devices hold. The server
stores it but cannot read it, and neither can anyone who runs it. The person does nothing to set this up: the key is
made at first sign-in and passed between their Apple devices by iCloud Keychain.

Rules:
- Sealed: everything the person writes or picks: habit names, units, prices and lines; an entry's triggers, urge
  strength, note, time zone and how it was logged; day notes; urges and check-ins; moods; training plans and sessions;
  meals, photos sent to the coach, weigh-ins, kitchen, meal plans, food spend; the coach's state and messages.
- Not sealed, so the server can read it: which person owns each record, when it was made, and for entries which habit
  and how much. A server job uses amounts to make monthly totals. Whether a habit is archived is also readable. The
  email, display name and photo address sit with the sign-in service, unsealed.
- Each sealed record is bound to its own place, so content cannot be moved from one record to another unnoticed. A
  record rolled back to an older sealed version, or a changed plaintext time, amount or habit, is not detected.
- Journals from before encryption are sealed in place after a launch with a connection. Settings > Privacy and data
  shows an Encryption row while this runs ("Sealing habits: n", "Sealing waits for a connection", "Sealing will try
  again"), and the count when done.
- A record the device cannot open (sealed under another key) shows as "Locked habit" or a locked entry rather than
  failing. It cannot be edited.
- Files the app keeps on the device that hold journal content, findings or Health-derived values are sealed too, and
  are deleted at sign-out. A file that will not open is discarded and rebuilt.
- The copy of habit names and today's totals that the widgets, menu bar and watch show is kept on the device for them.
- With no journal key loaded yet, nothing new can be created: each place that creates says the key has not loaded and
  keeps what the person typed. Edits to old unsealed records still work.

## The journal key on a new device

State: shipped.

On a second device, the journal key usually arrives through iCloud Keychain by itself. Until it does, the journal is
held behind a page, so nothing is shown or written under the wrong key.

Rules:
- With no key on the device but one known to the account, the device shows "Opening your journal: Waiting for your
  journal key from iCloud Keychain". It checks again every few seconds and on returning to the app. When the key
  arrives the journal opens with nothing typed.
- After two minutes the page adds "Still waiting. iCloud Keychain can take a while; you can enter your recovery key
  instead." Enter recovery key instead is there from the start, as is Sign out.
- If the device holds a different key from the account's, it goes straight to recovery-key entry ("This device needs
  your journal key").
- Offline with no key, the journal stays empty and nothing can be created. No gate shows; it rechecks until it can ask
  the server.
- If two devices start at once with no key anywhere, one key wins for the account and the other device asks for its
  recovery key.

## The recovery key

State: shipped.

The recovery key is the one way back into the journal if every device and iCloud Keychain are lost. Settings > Privacy
and data > Recovery key shows it and helps the person keep a copy.

Rules:
- Format: 32 characters in 8 groups of 4, from an alphabet with no easily confused letters. The last characters are a
  checksum. Typing is forgiving: lowercase, spaces and hyphens are accepted, and I, L and O are read as 1, 1 and 0.
- The page shows the key, where this device keeps the journal key ("kept in iCloud Keychain" or "kept on this device
  only", with iCloud's refusal if there was one), Copy and Share.
- Copy puts it on the clipboard for 2 minutes, for this device only on iPhone. On the Mac the copy can reach the
  person's other Apple devices.
- "I've saved it" asks for the last group of four from the saved copy. A match marks the key as saved for the account,
  on every device. A mismatch says so and offers to show the key again.
- Entering a key checks it as typed and says exactly what is wrong: a character not used in keys (naming its group
  and place), the wrong length, one character that looks wrong while the rest check out, not a valid key, or a valid
  key for a different journal.
- Today offers "Save your recovery key" seven days after the first entry (or after the key was made, with no entries)
  until the key is saved or the card dismissed. Dismissing is remembered for the account.

## Lost recovery key: Start a new journal

State: shipped.

"I've lost my key" on the unlock page explains that without the key nobody, including Penchant's makers, can open the
entries. The only way forward is a new journal key.

Rules:
- Start a new journal makes a new journal key and recovery key for the same account. Old entries stay in the account
  but show as locked for good.
- It also deletes the coach's state and every coach message, meal, coach photo, weigh-in, kitchen item, meal plan and
  food shop. Offline, those deletes wait for the connection; the new journal does not wait.
- A household this device was in cannot be opened until the other member shows a pairing code again (see Households).
- Keep looking goes back to the unlock page.

## Backup and restore

State: shipped.

Settings > Privacy and data > Backup saves one encrypted file of the whole journal wherever the person chooses (Files,
iCloud Drive, any folder), and restores such a file into an empty account. Nothing is kept anywhere else.

Rules:
- The file opens only with the recovery key that was current when it was saved. Without it the file is useless to
  anyone. Only its creation time, the account it came from and the wrapped key are readable; no counts, names or
  dates of entries. Its size reveals only a rough power of two.
- It holds every record the person owns except photos sent to the coach, plus the household kitchen, plans, children
  and saved batches this device can open, and the person's own household summary (never the other member's).
  Device-only things are not in it: Health values, places, experiment plans, letters, Chapters names and Call it
  guesses.
- Saving needs every entry synced and the key loaded. The app opens the new file again with this device's recovery
  key before offering it; if that fails it is not offered.
- The page shows the date of the last backup saved from this device.
- Today offers "Save a backup" once a month: only once the recovery key is saved and a month old, and when no backup or
  dismissal from this device is less than 30 days old. It is never a notification.
- Restore: choose a file, see when it was saved, enter its recovery key, and the app checks every record first. Each
  failure has its own message and writes nothing: not a backup, saved by a newer version, incomplete, damaged, wrong
  recovery key, altered, or holding a kind of record this version does not know.
- Restore writes only into an account with nothing in it, so nothing is mixed or overwritten. It says what the account
  already holds when it refuses. Guests are refused.
- Before writing, it shows the counts by kind and the target account, then "Restore n documents". It shows progress.
- Every record is re-encrypted under the signed-in account's own key. The backup's key is never adopted, so the
  account keeps its own recovery key; the page says to save that key and make a new backup.
- If restore stops (connection or server), running it again with the same file and key writes only what is missing.
  Records restored already are left alone. Records it cannot write are counted with a reason: sealed under an earlier
  key, habit missing, no time, an amount no longer accepted, an unreadable day, too long.
- Household items land in the restored account's own kitchen, plans and children. Restore never re-joins a household.

## Export

State: shipped.

Settings > Privacy and data > Export my data hands the whole journal, decrypted, to the share sheet as spreadsheet and
data files. It is the one copy that needs no key.

Rules:
- Files: entries as CSV and the whole journal as JSON, plus CSVs for day notes, urges, check-ins, moods, training,
  food, weigh-ins, kitchen and food spend where there are any, each coach photo as a JPEG, and the household's kitchen,
  plans, children, batches and the person's own summary.
- It reads from the server, so it needs a connection and never gives a silently partial copy.
- A record that will not open is exported still sealed.
- The files are plain text: whoever receives them can read everything.

## Offline and refused changes

State: shipped.

The app works without a connection. Entries made offline show at once and are sent when the connection returns.

Rules:
- A footer says "Offline. New entries sync when you reconnect." once the app has been unable to reach the server for
  about three seconds. Online, it says "Sending entries to the server" or "All entries synced · last at" a time.
- Unsent changes survive quitting and relaunching.
- If the server later refuses a change, a banner lists each refused one by habit, amount, day and time, with the
  reason, and a Dismiss button. A refusal found only on a later launch is listed the same way.
- Things that need the server say so when offline instead: sign-out with unsynced entries, account deletion, export,
  backup, restore, household changes, and every Claude feature ("You're offline").

## App lock

State: shipped.

Settings > App > App lock asks for Face ID, Touch ID or the device passcode when Penchant opens.

Rules:
- Turning it on asks the person to authenticate first. Without a device passcode it says "Set a passcode on this
  device to use App lock." A cancel leaves it off.
- The lock returns once the app has been away for a minute or more.
- On iPhone, a plain cover hides the journal whenever the app is inactive, so the app switcher shows nothing.
- The lock screen asks once by itself; after a cancel it waits for its Unlock button.
- The choice belongs to the device.

## Households as an account matter

State: shipped.

Two people, each on their own account and phone, can share one kitchen, meal plan and children (see the food and
kitchen spec for what sharing does). This section covers joining and leaving.

Rules:
- Settings > Food > Household starts or joins one. A household is at most two people. Pairing is in person: one phone
  shows a QR code and its typed form, the other scans or types it. A shown code lasts 15 minutes. A code sent by message
  works once, for 24 hours; the app warns to send it only in an end-to-end encrypted message.
- The household's content is sealed with a household key that the server never holds. Each member keeps it locked
  under their own journal key, so whatever restores their journal restores the household.
- Joining needs the journal key on the device. A person already in a household must leave before joining another.
- Joining asks whether to bring the person's own kitchen in or start empty.
- Each member chooses, by agreeing to plain words, what of their own goes to the other member's phone and coach.
  Nothing goes until they agree. The journal, habits, weight, training, health answers and photos are never shared.
- Leave household: the other member keeps it. It moves to a fresh key, so nothing written afterwards opens for the one
  who left. The leaver can keep a copy of the kitchen and plan; if that copy fails they stay in until they retry or leave
  without one.
- After Start a new journal, Settings shows "Needs pairing again". The other member shows a code from Pair a device
  again, and this device scans it with Pair this device again. Nothing in the household changes.
- Deleting the account leaves the household first.

## Settings

State: shipped.

Settings gathers every account and device choice in one page, in sections. Rows that open a page belong to the spec
named beside them.

Rules, in order:
- **Account**: shows the email, or "Guest". Opens Account Settings (above).
- **Habits**: Your habits (add, edit, archive habits; habits and Today spec); Reminder, showing its time or Off
  (reminders and check-ins); on the Mac only, Suggest tags from Calendar (below).
- **Training**: the training profile's rows, or a note when there is none yet (training spec).
- **Food**: shown when it has rows: Your supermarket (once a training profile exists), the food budget, children, and
  Household with its state: Off, Sharing a kitchen, or Needs pairing again (food spec).
- **Claude**: Coach, "Whether it runs your plan, and what it sees" (training spec); Claude in your journal (Notes, Ask,
  Letter, Say it; Claude features spec).
- **Privacy and data**: Export my data; Make a report (PDF; trends and reports spec); Backup; Recovery key; and while
  old records are being sealed, Encryption. A foot says deletion is under Account.
- **App**: App lock; Appearance (theme and light or dark; trends spec); Reduce motion; About, showing the version.
- **Preview** (below).
- **Sign out**, then a foot: "Your journal is private to your account. A household shares only its kitchen, meal plan
  and children, and what each of you chooses to share."
- Suggest tags from Calendar (Mac): off until turned on, which asks macOS for calendar access. Penchant reads only each
  event's start, end and number of people, on that Mac, never writes, and sends none of it. If access is refused, the
  row says where to grant it, and notices a grant made while the page is open.

## Settings > Preview

State: shipped, as a set of switches for features still being built.

Preview lists unfinished features the person can try. Its foot says "Features you can try before they are finished.
On this device only." Each switch is off by default and belongs to the device, not the account; turning one off only
hides the feature, never deletes what it recorded.

Rules:
- Mood: logging feelings on a wheel and everything built on it (mood spec). Turning it on offers to turn random
  check-ins on. While on, Preview also shows mood prompt settings and, on a supported iPhone, Write moods to Apple
  Health.
- When you eat: eating window and weekend shift in Food's trends (food spec).
- Race last time: during a session, heart rate from the last run of it, step by step (training spec).
- Chapters: history split into stretches where several things changed together (trends spec).
- Call it: guess the week on Monday; the weekly review scores it (insights spec).
- What's still in you: Today's dial shows how much of the day's caffeine and alcohol is still in the body, with a
  bedtime the person sets while it is on (habits and Today spec).

## About and Diagnostics

State: shipped.

Settings > About shows the version and build, the open-source licences, and Diagnostics: "What to send when something
doesn't work as it should." Diagnostics explains a fault from the person's own data without anything leaving the
device unless they send it.

Rules:
- **Event log**: the app records what happened and the ids it touched, never what the person wrote: watch and workout
  starts, Health syncs, Claude calls and failures, the coach's writes, refused changes, records that would not open,
  Insights timings, experiments. It keeps two weeks, at most 2,000 events (timings kept apart so they never push out a
  rare failure). It is sealed on the device, sent only in a bundle, and wiped at sign-out. The page lists the newest
  200, filterable by area.
- **Send a debug bundle** makes one file and hands it to the share sheet. The person picks the scope each time:
  - State only (default): settings, counts and dates, sync and key status, watch and scheduler state, the event log,
    and how Insights reached its findings, with habits numbered rather than named. Nothing the person wrote.
  - Full: all of that plus the journal, notes, food, training, weigh-ins, Health values and the calendar times and places
    Insights compares, unencrypted. The page says to send it only to one's own Mac.
  - A part that fails or takes too long is left out with its error type; the rest still go. The device's temporary copy
    is removed once the share completes (on the Mac, ten minutes later).
- **Console**: a text box for a read-only probe (type help for the list), Run, and the result as text with Copy and
  Share. A probe changes nothing, sends nothing and is not logged. Its result can hold the person's own words and leaves
  the device only through Copy or Share.

## Crash reporting

State: shipped.

Release builds send crash and error reports to the app's crash reporting service so faults can be fixed.

Rules:
- A report carries the error, where in the app it happened, and a fixed description of what the app was doing. It
  never carries what the person typed, a habit name or an amount.
- There is no switch to turn it off. Test builds against the local emulators send nothing.

## The Mac app

State: shipped.

On the Mac, Penchant is a normal windowed app with the same journal, plus a menu bar item and a background helper so
logging works with the window closed.

Rules:
- Closing the window keeps the app running. Clicking its Dock icon brings the window back.
- Quit hides the windows at once and waits up to about three seconds for unsent changes to reach the server. Anything
  still unsent goes at the next launch.
- The menu bar item starts at login and stays when the app quits. Its "Today" list shows each habit with today's total
  and +1. A tap logs one, with Undo for 5 seconds and "What was going on?" (which opens Penchant on that entry) for 5
  minutes. It says how the log will sync: shortly, when Penchant opens, or to open Penchant.
- Signed out, the menu bar item says "Sign in to Penchant to log from here." With no habits it says to add one in
  Penchant. Open Penchant opens the app. Its Quit hides the item until the next login or the app's next launch; logging
  from widgets keeps working meanwhile.
- With Penchant closed, a hidden helper writes logs from the menu bar and the Mac widgets, sealed, once each is past its
  undo window. It retries when the network returns, when the Mac wakes, and on a backoff for about an hour. A log that
  needs the app (a key to recover, a refused log) waits for the app. Nothing of the journal outlives a helper run.
- Mac-only: Suggest tags from Calendar (see Settings).

## The Apple Watch app

State: partly built. The app is built and ships inside the iPhone app, but has not yet been tried on a real watch.

The watch shows the person's top habits with today's totals and logs one with a tap. It also runs Train's workouts
(training spec). It holds no key and no journal: the iPhone writes every log.

Rules:
- The list shows up to eight habits, in the app's order, with today's total. A tap logs one, with a haptic and an Undo
  for 8 seconds.
- Logs go to the iPhone, which writes them sealed. If the iPhone has not sent today's totals yet, the watch counts only
  its own logs and says so. A log the iPhone has not counted within about 20 seconds shows as waiting.
- With nobody signed in on the iPhone it says "Sign in on your iPhone". With no habits it says to add one there. Before
  the iPhone app has run, it says the habits show once it has been opened.
- Watch face complications show one habit's total, reset at local midnight, and open the app on that habit. Logging
  from the face is two taps.

## What leaves the device

State: shipped.

A summary of every path out, for anyone checking Penchant's privacy promise.

Rules:
- To Penchant's server: the journal, with content sealed (see End-to-end encryption). Sign-in details go to the
  sign-in service. Each request proves it comes from the genuine app on a genuine device.
- To Claude: only through the Claude features and the coach, each off by default or sent on a tap, as their own specs
  describe. Ask and the Analyst run their database work on the device.
- To the other household member: the household's kitchen, plan and children, and only the parts of one's own
  summary one has agreed to share, sealed so only the two phones can read them.
- To Apple Health: only what the person turns on (strength habit entries, Train's workouts, moods behind a switch).
  It stays in Health.
- Crash reports, as above.
- Only by the person's own action through the share sheet or save panel: exports, backups, debug bundles and console
  results.
- Never: anything read from Health, Calendar, Reminders, places or photos, except through the coach's own opt-in
  switches.
