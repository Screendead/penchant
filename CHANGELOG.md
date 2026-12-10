# Changelog

Newest first. Each release gets a `## [X.Y.Z]` section matching the `version:` in `pubspec.yaml`; the release workflow
publishes that section as the GitHub release notes, and it is the source for the App Store "What's New" text. Add a
line under `[Unreleased]` in the PR that makes the change, worded for the person using the app. Seeded from the merged
pull request titles (`gh pr list --state merged`).

## [Unreleased]

### Added

- Send your coach photos: up to six with a message. It reads a food label and saves every figure on it, vitamins and
  minerals included, logs what you ate by weight, serving or pack, and leaves out and tells you about any figure it can't
  read. It also looks at meals without a label, your kit, and how you look against an earlier photo.
- Your coach keeps the foods you have shown it, so next time "the same granola, 50 g" is enough, and a wrong amount is put
  right when you say so.
- Food: what you ate each day, with energy, protein against your aim, the rest of the label, and vitamins and
  minerals against recommended daily intakes; trends over 7, 30 and 90 days; and your saved foods, whose figures you can
  correct. An estimate is marked as one, and a figure nobody gave is never counted as zero.
- Progress photos: put two side by side.
- Log a drink or a snack once and it counts everywhere. Tap a habit and its usual food goes into your food log with it, or
  tell your coach and the habit counts too. One thing can count as several habits, and if you do both, it is matched and
  counted once. You choose, habit by habit, whether your coach sees each tap.
- Log a food you have had before with one tap, with or without a connection.
- Your coach knows what you have logged since you last spoke, caffeine and alcohol included, and brings it up only where it
  matters to what you are talking about. "Had another one" is enough to log one more.
- Each message from your coach shows what it cost to write, beside its time.
- Your coach and the other Claude features are now run from London instead of the United States.

### Changed

- One app instead of two: Today, Plan, Progress and Coach are in one bar, with one Log button in the middle of it, and
  down the left of a Mac or iPad window. Train is no longer behind the menu.
- One Today: your dial also shows the meals that are not habits, as ink dots on its rim, and your session, as a bar as
  long as it lasts that fills in when it is done. Two habits logged by one thing sit together. Under the dial is the
  day's energy, protein and caffeine, then your tallies, and then your session with your coach's latest line.
- Food is in the Log button, beside your habits.
- What your coach is waiting to hear from you is at the top of Coach, with its count on the bar.
- Trends is at the end of Today, and opens as before.
- Your coach costs less to talk to and answers sooner: it looks up the rules and the parts of your history a message
  calls for, rather than reading everything each time.
- When your coach suggests something to buy, it looks for a shop in your own currency.

### Fixed

- A photo just sent to your coach no longer reads "Photo deleted" while it is still uploading, and a meal just logged
  can be undone straight away.

## [0.2.0] - 2026-11-11

### Added

- Insights finds where the line is: "On days with 4 drinks or more logged for Beer, your time asleep that night
  averages 25 min less than on days with fewer", and a cut-off hour for the last use (#232).
- Insights looks at what comes before a use: your sleep, heart rate variability and resting heart rate the day
  before, and your heart rate in the hour before (#233).
- Insights notices two habits that tend to come together within 15 minutes, well above chance, and leaves out pairs
  that both simply follow waking (#236, #259).
- Insights keeps a lasting change of level in a Health measure from being blamed on a habit, and lists it behind
  More in "What it costs" (#241, #251).
- "How cutting down is going": when a habit falls by a quarter and stays down, Insights compares your Health measures
  before and since, and says when another habit rose around the same time (#242, #243).
- Insights says how long a heavy day takes to wear off: how far the next nights are from your usual, and the first
  night back (#240, #258).
- On iPhone, Insights can read your calendar (only after you tap Connect Calendar) and compare use in the hour after
  an event ends with nearby days without one (#239).
- A "Last week" review from Insights, with an optional Monday 09:00 notification under Settings › Reminder (#231).
- Trends can draw other habits over the chosen one (#234).
- Mac widgets say "Saved. Open Penchant to sync" when they hold logs and the menu bar helper is not running (#250).
- Undo on a widget log made offline reaches the server once online (#226).

- The Recovery key page says where this device keeps your journal key: in iCloud Keychain, or on this device only.
- Insights, from the Penchant menu: connect Apple Health on iPhone, then see what follows each habit over the last
  year ("On nights after Coffee, your deep sleep averages 18 min less", with its range), and which habits have too
  little to say and why. Worked out on the device; Health data never leaves it (#173).
- Insights checks every habit against every Health measure at once, so it now allows for that: a difference that
  could be a fluke among so many checks is listed as "Could be chance: one of many comparisons" rather than shown as a
  finding (#175).
- Insights reads your whole journal, not just the last year, with Apple Health over the same span, and says where it
  starts ("From 3 March 2024 to today"). "Copy as text" puts the findings and the reasons for the rest on the
  clipboard, for a note or a message. Penchant sends none of it anywhere; the text goes where you paste it, and with
  Handoff on, the clipboard also reaches your other Apple devices (#179).
- Insights now finds things about a habit you keep up every day: how the amount goes with what follows ("On days
  with one more drink logged for Coffee, your deep sleep that night averages 6 min less") and how the time of your
  last one does ("On days your last use of Coffee is an hour later, ..."), among the days you had it. An entry before
  05:00 counts toward the day before, for both. A habit whose amount or time barely changes says so instead, as does
  a last use that only comes later because you had more, and a result that rests on one unusual day is not shown
  (#185).
- Insights looks at the hours after each use, not just the next day: "One to two hours after Coffee, your heart rate,
  set against the hour before, averages 6 bpm higher than at the same time after waking without it". Each use is
  compared with nearby days at the same time after waking, using your sleep from Apple Health, so the climb after
  getting up and a walk don't count; a use within an hour of waking or near bed is left out and the page says so. It
  reads heart rate from Apple Health around your last 120 uses of each habit in the past year, and shows the daily
  findings while it reads. Worked out on the device; Health data never leaves it (#187).
- Insights shows fewer, clearer cards: a difference too small to matter (under 10 min of sleep a night, say) is
  listed under "Not enough to say" instead, each habit gets one card for its sleep, one for its heart and so on, with
  its other findings there as short lines, and the six largest show first, the rest behind "Show more" (#192).
- On the Mac, a log from the menu bar or a widget saves while Penchant is closed: the menu bar helper starts Penchant
  out of sight, with no window or Dock icon, to save it, and it quits again once done. Online that takes seconds.
  Offline, the log stays queued and the helper tries again when the network comes back or the Mac wakes, and on a
  backoff for about an hour. Opening Penchant meanwhile brings up the app as usual.
- Groundwork for finer-grained insights on iPhone: Penchant can read heart rate, heart rate variability and breathing
  rate readings with their times from Apple Health, not only daily totals, and works out your heart rate while
  asleep each night. Insights now also asks for access to heart rate. Read-only and kept on the device (#178).
- Groundwork for insights on iPhone: Penchant can read daily sleep, heart, breathing, oxygen, wrist temperature,
  step and energy totals from Apple Health, read-only and kept on the device. Insights asks for access.
- On the Mac, Penchant sits in the menu bar, and stays there after the app quits: a small helper that starts at login
  lists today's count for each habit, and a click on one logs one now, with Undo for five seconds. A log made while the
  app is closed is marked "Saved — syncs shortly", or "Saved — open Penchant to sync" when only the app can save it
  (its journal key needs recovery, or the server refused it). The menu's Quit hides the item until the next login or
  launch, and logs from the widgets go on saving meanwhile. Closing the window no longer quits the app; click the Dock
  icon or Open Penchant to bring it back.
- A "Last week" widget for the iPhone and iPad Home Screen, in every size, and the Lock Screen: every habit over the
  last 7 days on a week dial in the app's colours. It updates whenever the app is open and changes, and clears when
  you sign out.
- A "Log" widget in small, medium and large: tap a habit to log one, and tap Undo in the same place within 5 seconds
  to take it back. It shows your 1, 3 or 8 most logged habits of the last 30 days, or the ones you pick in its
  settings. A tap is kept on the device and saved to your journal in the background when iOS allows, or the next
  time you open Penchant; on the Mac, while Penchant is open.
- "Log one" for Control Centre, the Lock Screen and the Action button (iOS 18), and for Siri and Shortcuts ("Log
  Coffee in Penchant").
- The Last week and Log widgets on the Mac, in Notification Centre and on the desktop.
- Settings has a Reduce motion row: Follow system, Reduce or Full, saved on each device. Reduce swaps travel and sweeps
  for short fades; Full keeps the dial, log fan, tallies, Undo timer, status pills, the Trends chart's range morph and
  page changes moving even when the system asks for less (sheets, dialogs and small fades still follow the system).
- Settings › Reminder sends one quiet notification a day at a time you choose; it is off until you turn it on, and
  only then asks to send notifications. Press and hold it to log something, or tap Clean day to close it.
- On a day of more than 48 entries, Today's dial draws each busy hour as one arc labelled with its count, coloured by
  habit, instead of a heap of beads. Tap it to open the entry nearest that time; with VoiceOver it opens the hour's
  latest entry, and its actions list every entry.
- End-to-end encryption is on. The first launch makes your journal key, keeps it in iCloud Keychain, and seals your
  habits' names, units and categories, and any entry triggers, in the background; dates and amounts stay readable
  to the server. Save the recovery key (Settings › Account, or the card Today shows a week in): a device without
  the key asks for it before opening your journal.
- Settings › Appearance lets you choose Light or Dark, or keep matching your phone; each device remembers its own
  choice. Export my data is now one tap from Settings, as well as under Account.
- On the Mac, the sign-in Email and Password fields offer AutoFill from Passwords, as on iPhone.
- A large or fullscreen Mac window uses its room: the dial grows with the window's height (up to 480 pt), Today's
  column widens, and the Trends chart takes the height the rest of the pane leaves. Trends' habit chips wrap onto
  more rows, Synced sits beside the Trends title, and the Log button sits under your last habit.
- The Mac window opens at 1200 x 780, wide enough for Trends to sit beside Today, and reopens at the size and place
  you left it. It narrows to 390 pt, where the phone layout returns.
- Pages open with a soft fade-through instead of sliding in. A drag on the dial too short to change the day eases
  it back instead of snapping. With Reduce Motion on, pages and a day change fade instead (the old day's entries
  fade out before the new day's fade in).
- The offline and "not saved" notices are rounded pills that drop in from the top on a spring and lift away when
  they clear, instead of bars that appear and vanish at once. With Reduce Motion on they fade.
- In Trends, switching between 7 days, 30 days, 90 days and a year keeps the chart up while the new range loads, then
  morphs its line into the new range, instead of putting a spinner in its place.
- A habit's history opens with a Last 30 days card: the total, a 24-hour ring of when it happened, and the
  three hours that hold the most.
- Insights is organised by question: What it costs (the two largest findings, then "More on what it costs" for the
  rest and the habits with nothing clear yet), How cutting down is going, and What sets it off. The last two say
  what they will show until Penchant can work them out. At the top, last night against your usual: sleeping heart
  rate, HRV while in bed and time asleep against your past four weeks, with what you logged the day before. Each
  morning until noon, Today shows last night's sleeping heart rate in one line under the dial; a tap opens Insights,
  where the check shows while the rest is still being worked out. Copy as text includes it. Health data stays on
  your iPhone.

### Fixed

- Insights splits off what bedtime does on the minutes of sleep. An amount or a time of last use still leads with
  the whole difference, and a line under it says how much of that is left when you fall asleep at the same time
  (read from Apple Health): "11 min less per hour later, 4 min of it at the same bedtime", or "none of it clear at
  the same bedtime" when a late habit only means a later night, or "too few nights with a bedtime to tell the part at
  the same bedtime". A night whose bedtime reads more than six hours from your usual one is left out of that line. A
  result that hangs on one unusual day now says "rests on one unusual day" rather than "within the noise", and the
  sentences read for any habit name ("On days your last use of Gummies is an hour later, ...") (#190).
- Insights says nothing about an archived habit: no finding and no "Not enough to say" row, on the page or in Copy as
  text. Its entries still count, so a habit you had on the same days is not credited with what it did (#189).
- Insights asks for Apple Health data added since you connected it: if you connected before Penchant read heart rate,
  the Health card says "Allow new Health data", and a tap shows the Health sheet for the new types only. The card also
  says where to change Health access later (Settings > Privacy & Security > Health > Penchant).
- Insights no longer credits a habit with a change that happened while you had stopped logging it, or before you
  logged it every day: a habit logged far more, or far less, in one half of its time than the other is listed as
  "Used far more at some times than others", and a slow drift or a sudden change in a Health measure is allowed for
  before any habit is compared. A habit used every day now says it has too few days without it, rather than asking
  you to wait (#181).
- Once a second month holds about ten days of a habit's entries, Insights compares it with itself month by month, so
  cutting it down, or logging it less often, from one month to the next no longer hides what follows it or reads as its
  effect. A change in use and a change in the outcome inside the same month can still read as an effect, and a shorter
  span is judged as before. A habit whose use varies in only one month of several is listed as "Used far more at some
  times than others" (#183).
- Sleep from Apple Health no longer counts the time you lay awake as asleep when another sleep app also records
  the night: each sleep's time asleep, stages and awake time now come from one source, Apple Watch when it recorded
  most of that sleep, and so does your heart rate while asleep. A night the Watch caught only part of, or a nap only
  the Watch caught, takes the rest from the app that recorded it (#182).
- Sleep from Apple Health no longer adds another app's evening or daytime sleep to a night Apple Watch recorded:
  a sleep only the other app saw, before the night's main sleep that the Watch recorded, is left out. What the app
  recorded after the Watch stopped, a night the app alone recorded, and a night's naps when its main sleep is the
  app's still count (#186).
- On iPhone and iPad, a tap on the Log widget or the Log one control, or a log from Siri or Shortcuts, now reaches
  your journal seconds after its Undo window closes even while Penchant is closed: iOS starts Penchant in the
  background to save it. If that is cut short, the tap still waits on the device and saves later, as before.
- Opening or closing a page in dark mode no longer flashes white halfway through the transition.
- A notice shown while the keyboard opens no longer jumps off the top of the screen for a frame.

- With large text, the offline and refused-change banners no longer push Today off the screen: each stops at a third
  of the screen and scrolls, and the sync status beside the menu stops growing at twice its size.
- A device that opens on "Unlock your journal" because iCloud Keychain has not yet brought the key from your
  other device now checks again every few seconds and when you return to the app, and opens the journal by itself
  once the key arrives.
- The recovery key box on the unlock screen is one line high where the key fits, instead of leaving an empty
  second line under it.
- Switching between Sign in and Create account is smooth: Email and Password stay put and keep what you typed,
  while the password confirmation and checklist ease in or out in step with the tab instead of the screen jumping.
- iOS AutoFill fills the email as well as the password on the sign-in screen, and offers to save the email and
  password after you sign in, so a changed email reaches the saved password.

### Added

- A daily server check for data left behind by guest accounts that expired: Firebase removes an unused guest account
  after 30 days but not its habits and entries. For now the check only records what it would remove; nothing is
  deleted.
- Habits can be stored sealed: a habit's name and unit travel in one encrypted field, with dates, ids and entry
  amounts left plain so every list and chart works as before. The rules accept both shapes; sealing stays off until
  the encryption work is complete (until then everything is written as before).
- The journal key service, still switched off: on first need the app makes your journal key, keeps it in iCloud
  Keychain so your other Apple devices get it with nothing to do, and stores on the server only the key's id and a
  copy that only your recovery key opens. A device without the key asks for the recovery key, or starts a new
  journal. Deleting your account also deletes that record.
- Groundwork for end-to-end encryption: the code to make a key for your account, keep it in iCloud Keychain, seal and
  open data with it, and write it out as a recovery key. The app does not use it yet, so nothing is encrypted.
- Once end-to-end encryption is on, the first launch with your key seals the habits, and the triggers of
  entries, you created before it, in the background, and removes their readable copies from the server. It waits
  for a connection, picks up where it left off if interrupted, and Settings shows its progress.
- A recovery key screen, under Account settings and offered on Today a week in: the key in large groups with Copy
  and Share, then a check that you typed its last group back. A device without the journal key will ask for it before
  any screen opens, the entry field points to a mistyped character, and the page offers Sign out and a lost-key path
  to a new journal. Switched off until the whole encryption stack and the key service land.
- A guest journal is erased 30 days after it starts unless it is saved to an email. From day 20 Today says how many
  days are left, and in the last 3 days a sheet asks once a day; both lead to saving it to an email.
- Recording or editing an entry can say what was going on: the habit's usual triggers as one-tap chips, areas of
  life with more specific options inside, or your own words, which become a choice once used three times. It is
  optional, and the Log fan still logs one in one tap. The history list shows each entry's triggers.
- Each habit has a category (alcohol, caffeine, nicotine, cannabis, food, gambling or other), picked in the habit
  editor. Habits made before this get one guessed from their name the first time the app opens, which you can change.
- A new account starts with a short welcome: pick the habits to keep a journal of from a list (Alcohol, Coffee,
  Cigarettes, Vape, Cannabis, Energy drinks, Sweets, Gambling, or one you name yourself), read the one-line
  disclaimer, and log a first entry if you like. An account that already has habits never sees it.
- A monthly server job stores each habit's typical amount over the last three months, and the Day Dial sizes beads
  against it, falling back to the shown day's median until it has run.
- Quantities can be decimals, such as 1.5 drinks or 0.25 hours, in the record dialog and the entry editor, written
  with your region's decimal mark. Totals, charts and the CSV export (a new `amount` column) count them exactly.
- Start without an account: the sign-in screen opens a guest journal, and Account Settings saves it to an email and
  password later with every entry kept. Signing out of a guest journal erases it
  from the server and the device, after a warning, and refuses offline rather than leave part of it behind.
- Crashes and errors are reported to the developer through Firebase Crashlytics, with the error and where it
  happened, never your habits or amounts.
- On the Mac, Cmd-1 to Cmd-9 log one of the first nine habits in Today's order, with the same Undo as the +; a Log
  menu in the menu bar lists them by name. A hardware keyboard on an iPad gets the same keys on Today.
- Changing day slides the day's name in from the side it lies on, and the dial's sweep fades out once the hand has
  gone round instead of vanishing.
- Logging works with no signal: an offline banner, a "Not yet synced" mark on entries the server has not received,
  and an empty day offline says the device may not have it rather than calling it clear.
- A change saved offline that the server later refuses (for example, an entry for a vice deleted on another device)
  is named in a banner at the top of the screen until you dismiss it, instead of disappearing without a word.
  That holds across a restart too: a change made offline and refused after you closed the app is named the next
  time it opens and syncs.
- Account Settings exports your data as CSV and JSON, deletes the account with everything in it, resends the
  verification email and changes the email address; sign-in has a password-reset link. Signing out clears this
  device's copy of your data, and asks first if entries have not synced (#54).
- The app builds for the Mac, on macOS 12 Monterey or later (#47).
- On a window 900 pt wide or more (a Mac, or an iPad on its side), Trends sits beside Today as a pane instead of a
  sheet: the dial and tallies on the left, with the Log button under them, and the chart on the right. A day picked on
  the chart moves Today's dial to it. Resizing across 900 pt keeps the day and habit you picked. The left and right
  arrow keys step through days, except on the chart, where they move its cursor.

### Changed

- Insights reads from Apple Health only what changed since the last open and stays current in the background; a
  second open in one session shows the report at once (#230, #253).
- Opening Insights after a fresh launch shows the last report at once, marked "Updating…", while the new one is
  worked out. The saved report is encrypted with your journal key (#260).
- The Health numbers Penchant keeps on the device between launches are encrypted with your journal key, and removed
  when you sign out or delete your account (#257).
- Insights is stricter about days that resemble their neighbours, so a run of similar days counts for less (#245).
- Tapping an entry opens it in the amount sheet, with Delete and Undo; the stepper moves by 5 for habits usually
  logged in tens (#238).
- A day in Trends opens from its point on the chart (#237).
- Copying the recovery key on iPhone stays off your other devices and clears after 2 minutes; the Mac says other
  Apple devices can paste it (#225, #235).
- Quitting on the Mac hides the window at once and waits up to 3 seconds for unsynced entries (#244, #246).
- The Log widget is redrawn to match the Dial widgets: your top habit is a dial with a + button, and the others are
  pills with today's count and a + button, each lit with a soft glow of its colour.
- Holding a habit in the Log fan opens an amount sheet instead of the record dialog: the habit's name at the top, a
  large amount with − and + to step it (or type a decimal), and one button that says what it will log and when.
  Editing an entry uses the same amount stepper.
- An entry can carry up to ten triggers, picked from the starter tree (Social, Feeling, Work, Body, Routine, Place,
  Craving) or typed in; exports include them as a "triggers" column.
- On a clear day the dial's every-3-hours spokes fade with the others, as in the design, so the clear dial is
  quieter; the 00, 06, 12 and 18 labels still give the time.
- Trends by week shows whole weeks only: the range rounds down to a whole number of weeks (30 days shows 28, 90 shows
  84, a year shows 364), so the oldest point no longer reads low from holding a few days.
- Habits and each habit's history are in the Day Dial style: Habits lists active habits, then archived ones, with
  each habit's colour and entry count; a habit's history groups its entries by day with a daily total. Archive and
  Edit habit live on the history page.
- Deleting an entry is a swipe left on its history row, and every delete (history and editor alike) shows the bar
  with an 8-second Undo that puts the entry back as it was.
- Sign-in and account creation are one screen with a Sign in / Create account switch, and the password rules tick
  off as you type. Settings and Account Settings use the new card style with a round back button, and Settings
  shows your email and the app's version at a glance. Moving through rows, the sign-in switch and sliders with a
  keyboard now shows a clear ring around the one in focus.
- Today matches its design: the Penchant icon and name at the top open a menu with Habits, Settings and whether
  your entries have synced, in place of the side drawer, and a pill beside them says Synced, Syncing or Offline. The
  dial, the five tallies, the Log button and the Trends peek all fit on one iPhone screen, the light theme lifts its
  cards and sheets with soft shadows, a habit at zero fades in its row, and the icons are the design's line icons.
- Today is a 24-hour dial: each entry is a coloured bead at the time it happened, sized against your usual amount
  that day, with the time beside it on a quiet day and the clock hand on today. Under it, a row per habit gives the
  day's total and a + that logs one now, with eight seconds to Undo. The Log button opens a fan of your habits: tap
  one to log it now, hold it for the amount and time. Tap a bead to edit its entry; change the day with the arrows, a
  swipe across the dial or the calendar, which goes back as far as you like and marks the days each habit was
  logged. The radar and bar charts are gone.
- Trends replaces the Graph tab: a sheet that peeks under Today with a sparkline of a habit and its daily average,
  and pulls up over the dial. Pick a habit (archived ones last), 7, 30 or 90 days or a year, by day or by week, and
  how many days or weeks the average line spans; it gives the total, the average and the peak, and when in the day
  the habit happens. Drag across the chart to read a day, and tap one to open its dial. The Log button sits on the
  sheet's edge. Chart dates are spaced to fit every month's name. From a keyboard the arrow keys move along the chart
  and Enter opens the day; VoiceOver reads the day under the cursor and swipes up or down to move it.
- The app is called Penchant, and it says "habit" wherever it said "vice". Exports are named `penchant-…`.
- Penchant installs as a new app (`com.screendead.penchant`) on iPhone and Mac: an earlier build stays beside it until
  you delete it, and you sign in again in the new one. Your data is unchanged.
- A new look: paper and ink colours from the app icon, the Red Hat typefaces built into the app, and light and
  dark themes that follow your device's appearance setting (the app was dark only).
- Every colour meets the WCAG 2.2 AA contrast minimum in both themes: text fields, outlined buttons, sheet handles
  and the smoothing slider's track have a clearly visible edge, the usage graph's raw line is darker,
  and dark mode's secondary text is a little brighter. The time picker shows which of hour and
  minute is selected and draws its typed-in fields with an edge, and a button focused from the keyboard has an ink
  ring (paper in dark).
- A new app icon: the Today chart's shape, one colour per segment, on a light background.
- The history list opens an entry by tapping the row only; the separate pencil button is gone.
- A screen that cannot load its data says why and offers Retry, instead of spinning forever; so does the app when it
  cannot start. Save and delete errors read the same plain wording on every screen, and every error is written to the
  device log.
- Saving, editing, deleting, adding or editing a vice and archiving no longer report a slow connection as a failure:
  after ten seconds the screen closes and says the change will sync. Buttons stay disabled while their change is in flight.
- Dates, times and numbers follow your device's region: day order and digit grouping, with one format for each
  across the Today menu, the graph, the history list and the date fields. The history list follows the device's
  24-Hour Time setting. The app is in English.
- Manage Data's activity counts work offline: each row counts what this device holds and says so, rather than going
  blank. Your Vices also shows the offline banner.
- An archived vice's history stays reachable: its Manage Data row opens it, marked "Archived", and the Graph lists it
  last as "(archived)" instead of opening on it.
- A signed-in launch no longer flashes the sign-in screen while the saved session loads.
- Today and the Graph move on at midnight, and on returning to the app the next day, instead of staying on yesterday.
- The activity editor shows changes made elsewhere while it is open, until you edit that field.
- The Graph keeps its vice, range and smoothing when you switch tabs, and loads only while it is showing.
- The iPhone and Mac builds get Firebase through Swift Package Manager instead of CocoaPods, which Firebase no
  longer publishes to. Nothing changes in the app.
- On iPhone, the screen shown while the app opens is the app's paper colour, dark in dark mode, instead of white.

### Fixed

- Signing out no longer leaves the last change's Undo bar on the sign-in screen, where its Undo would have acted
  on the account just left.
- Today's sync pill no longer breaks the screen when writes settle and start again faster than its fade.
- Vices created before archiving existed now show on Today and in the record dialog, so you can log against them.
- The usage graph puts each entry on the right day, and shows the whole of today, across a daylight-saving change.
- The usage graph: weekly view counts weeks back from today, so the newest point is a whole week rather than a
  short remainder that looked like a drop; the smoothing control, its caption and the average always agree; the
  lines no longer dip below zero; and axis labels no longer repeat or overlap, at any text size. Long vice names on
  the Today chart are cut short instead of running into their neighbours.
- Today keeps vice names readable at large text sizes: a title that does not fit drops its amount before its name is
  cut, and when any name is cut, a key below the chart lists every vice with its total. The chart's titles no longer
  run into the rows above and below it; at the largest sizes, when there is no room left for the chart, the key
  takes its place.
- Today shows every vice's amount: when a title has no room for its amount, the key below the chart lists every
  vice with its total, instead of that amount appearing nowhere. The radar's rings are labelled in whole numbers,
  without the "0.0" that sat at its centre.
- The rules tests' firebase-tools install no longer breaks its own file-matching code: the minimatch override now
  replaces only the versions the advisory names. A test checks every composite query in the app against
  `firestore.indexes.json`, since the emulators never enforce indexes.
- The Mac app builds for release, as one app for both Apple silicon and Intel Macs.

### Internal

- Groundwork for Insights, nothing to see yet: an on-device engine that compares a measure (such as sleep) after
  days with each habit against days without, judges each habit only between its first and last use, credits each
  habit only for its own share when habits share days, and says nothing below 21 days or when the difference could be
  noise.
- The decisions page asks round 9: where Archive lives, whether Appearance is a picker, and where Export sits, each
  with the mock-up beside the built screen.
- Test builds against the Firebase emulators no longer turn on App Check, which the emulators never check; the
  App Store build is unchanged.
- The decisions page asks round 8: six calls from the Day Dial and the Mac split view, each with the mock-up beside
  the built app; the round-5 radar calls and the settled e2e-in-CI call are gone.
- The Cloud Functions dev toolchain no longer pulls in the vulnerable `glob` and `minimatch` (an npm override moves the
  unused `rimraf` dependency of `google-gax` to 6.1.4).

## [0.1.0] - Unreleased

### Added

- Day navigation, activity history, an activity editor and a usage graph (#28).
- Today shows bars below three vices and the radar from three up, a quiet "clean day" state, a queued-save message
  when a save is waiting to sync, and an 8 second Undo (#36).
- Vices can be archived: an archived vice disappears from recording and from Today but keeps its history (#12).
- The app shows its version and build number under Settings > About.

### Changed

- Firestore rules require a positive quantity, vice names of at most 60 characters, and an activity's vice to belong
  to the person logging it (#33).
- Firestore rules fixed for activity Undo and delete, and for cross-account overwrites (#27).
- Flutter and dependencies upgraded; iOS 26 build stabilised (#12, #13).
- Android, web, Cloud Functions and hosting removed; the app targets iOS and macOS (#34).

### Internal

- Quality gates in CI, pinned Flutter and actions (#25); end-to-end tests on an iOS Simulator against the Firebase
  emulators (#29); handover notes, the tech-debt register and the product ideas backlog (#24, #26, #35).

### Earlier history

- Add vice (#3) and a homepage layout rework (#2).
