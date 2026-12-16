# Logging and Today

Penchant is a private journal of habits: what the person had, how much, when, and what was going on. This page
covers how they set up habits, how they log, what Today shows them, and the prompts and extras around logging
(urges, check-ins, reminders, day notes, Night out, reading a label, Say it, widgets, Siri, the Apple Watch and the
Mac menu bar). Training, food, mood, Trends, Insights and the Claude features have their own pages; this one names
them only where logging meets them.

Rules that hold everywhere on this page:

- A day is the local calendar day, midnight to midnight. A day that changes for daylight saving keeps its wall-clock
  times: 15:00 is still 15:00.
- Everything the person writes about themselves (habit names and units, entries' notes, tags, urges, strengths, day
  notes, urges and check-in answers) is end-to-end encrypted with a key only their devices hold. Amounts and times are
  stored so totals can be counted, but not what they are of.
- Logging works offline. An entry shows at once on the device and syncs later. While offline, Today says how many of
  the shown day's entries are not yet synced; a header pill says Synced or Syncing. A change the server later refuses
  shows in a banner above every screen until dismissed, even after a relaunch.
- Penchant never praises, scolds, counts streaks of abstinence or colours a total red. Words stay neutral.

States used below: **shipped**; **Preview** (hidden until a switch in Settings > Preview is on); **partly built**.

## Getting started

Shipped. On first run, an account with no habits sees a short introduction ("A journal for your habits"), then
"What would you like to keep a journal of?" with presets to pick from, or "Something else" to name one. It ends with
a "Before you start" note (a personal journal, not medical advice; entries are private and can be exported or
deleted) to acknowledge, and an offer to log something right now.

Rules:
- Presets: Alcohol (drinks), Coffee (drinks), Cigarettes (items), Vape (puffs), Cannabis (times), Energy drinks
  (drinks), Sweets (items), Gambling (times). Any number may be picked; each can be renamed, changed or archived later.
- The first-log offer logs at the current time with an amount stepper per habit; it can be skipped.
- The whole flow can be skipped. With no habits, Today shows "No habits yet" and one tile to add one.

## Habits

Shipped. A habit is anything the person wants to count. Each has a name, a unit, and optional extras: their own unit
word, a price, a strength, a line to read totals against, and a usual food or drink. Habits are listed in Settings >
Habits, which also adds new ones. A habit is archived when the person stops tracking it; it is never deleted.

Rules:
- Name: required, up to 60 characters.
- Unit: one of items, times, puffs, drinks, minutes, hours. "Own unit" (up to 20 characters, e.g. "cups", "mg") replaces
  the word everywhere, with an optional "For one" form ("cup"); without it the own word is used as typed.
- Category: Alcohol, Caffeine, Nicotine, Cannabis, Food, Gambling or Other. A new habit's category is guessed from its
  name ("wine" is Alcohol, "vape" Nicotine) and can be changed. Insights use it.
- Cost per unit (optional, up to 100,000) with a three-letter currency code. A priced habit can chart spend in Trends.
  A cost with no currency shows as a plain number.
- Strength (optional), for alcohol or caffeine only:
  - Alcohol: the size of one serving in ml (up to 5,000) and its usual strength as ABV % (up to 100), counted in the
    unit the person picks: UK units (10 ml of pure alcohol each), grams of alcohol (8 g per UK unit), or standard
    drinks, with the grams in one standard drink set by the person (up to 100).
  - Caffeine: the usual mg in one (up to 2,000).
  - A strength adds a Units view to Trends and feeds "What's still in you". It only measures: no guideline, no warnings.
  - Each entry may carry its own strength ("Strength this time"); blank uses the habit's usual.
- Also write to Apple Health (iPhone, habits with a strength): alcohol entries as alcoholic drinks, one per serving;
  caffeine entries as mg (an entry with no mg writes nothing). New entries and those of the last 30 days are written by
  that iPhone, and edits and deletes follow. Penchant never reads them back. They stay in Health after sign-out or
  account deletion. Turning it off asks whether to remove what was written too (Keep or Remove).
- Your line (optional, set here or from an Insights card): an amount a day, or over the last 7 days (up to 100,000). It shows as a mark on the
  habit's tile on Today and a dashed line in Trends. Nothing else changes: no alerts, no streaks, no colour for going
  over.
- Usual food or drink (optional): a food from the person's food log that goes with each one-tap log of this habit and
  into the food log (see the training and food page).
- Colour: each habit's colour comes from the order habits were created, archived ones included. There are five colours;
  from the sixth habit on they repeat with a ring style. Colour always means a habit, never anything else.
- Habits list oldest first everywhere.
- Archiving (from the habit's page): the habit leaves Today, the Log button, widgets and new-entry pickers. Its entries
  stay, and Trends still offers it marked "archived". Unarchive brings it back.
- Settings > Habits lists each habit with its entry count, archived ones in their own group. If entries exist whose
  habit no longer exists (for example from an older version), a "Deleted habit" row lists them for deletion, with a
  confirmation and no Undo.
- A habit that cannot be opened on this device (its key is missing) cannot be edited; the form says so.

## Logging an entry

Shipped. An entry is one use of a habit: an amount at a moment, with optional detail. The person logs from the one Log
button, present on every place in the app. Opening it fans out wedges: a tap on a habit's wedge logs one now; a hold
opens the amount sheet for detail. Detail can also be added after a one-tap log through "What was going on?".

Rules:
- The fan has at most eight wedges: the habits (oldest first), More when they do not all fit, then, when relevant,
  Workout, Weight, Mood (Preview) and Food. Its centre is Say it while that is on (see Say it).
  - With Workout and Food present, five habits fit (four and More past that); each added wedge takes a habit's place.
  - More, or a hold on Log itself, opens the amount sheet with a habit picker.
  - With no habit and nothing else to offer, Log opens the food sheet directly.
- One-tap log: one of the habit's unit, now. Every tap is a new entry, so two taps are two entries.
- After a one-tap log a bar says "Logged 1 drink of Wine at 21:04" with Undo for 8 seconds and "What was going on?". If
  the server has not answered in 10 seconds, the bar says the entry is queued and will sync.
- The amount sheet: the habit, Quantity with Less and More buttons, the time, the strength this time (if the habit has
  one), "What was going on?" tags, "How strong was the urge?" (1 Barely to 5 Couldn't not), and a Note (one line, up
  to 500 characters). All but habit and quantity are optional. The button reads "Log 2 drinks at 21:04".
  - Quantity must be more than 0; fractions are allowed. The buttons step by 1, or by 5 (landing on multiples of 5) for
    a habit whose typical amount is 10 or more.
  - The time starts at "now" and keeps following the clock until touched, so an untouched entry is logged at the moment
    of saving. A small dial sets it in 5-minute steps with the day's other entries shown faintly; it cannot pass now. A
    date control moves the entry to another day.
  - A failed save keeps the sheet open; saving again writes the same entry, never a duplicate.
- Editing: tapping an entry (its bead on the dial, or its row in the habit's entries) opens the same sheet over it, with
  Delete. A change to an entry's time animates its bead to the new place.
- Deleting from the habit's entries (swipe left) or the editor offers Undo, which restores the entry as it was.
- Logging always returns Today to today if a past day was shown.
- On a Mac, Cmd-1 to Cmd-9 log one of the habit in that position, and the menu bar's Log menu lists each habit; holding
  a key down logs once.
- Entries say how they were logged (one tap, the sheet, a widget, the Watch, Say it, caught up, the coach, food), which
  Insights use; caught-up entries count on their day but not for time-of-day comparisons.

## What was going on?

Shipped. A light way to say why, attached to one entry: a note, tags, and the urge's strength. It opens from the bar
after a one-tap log, from a widget or the menu bar after their logs, and inside the amount sheet and editor.

Rules:
- After a one-tap log it is three steps (note, tags, urge), moved by Back and Next, each with Done and "Undo log".
  Nothing is saved until Done; Undo log removes the entry.
- Tags come from a fixed tree of areas of life, each with more specific tags: Who was there, Between people, Feeling,
  What it was for, Something happened, Work or study, Body, What I was doing, Time and routine, Place, Cue. Picking an
  area alone is allowed ("leave it at Feeling").
- The person can search tags or add their own words. Up to 10 tags per entry, each up to 60 characters.
- "Usual for <habit>": the six tags used most often with that habit, most frequent first, ties to the most recent.
- On a Mac with calendar suggestions on, a calendar event that ended in the hour before can be offered as a tag.
- With the note reader on (a Claude feature, off by default), the tags step reads the note and pre-selects the tags it
  quotes; the person can drop any. With no answer within 10 seconds, or an error, it falls back to picking by hand.
- With Mood on (Preview), feelings come from the mood wheel instead of Feeling tags, linked to the entry.

## Today

Shipped. Today is the home screen: one day at a glance. From top to bottom: the day picker and menu; the Day Dial;
the day's food line; while Mood is on, the day's feelings; a tile per habit; the day's note if any; in a two-person
household, Tonight's dinner; the training session card; and the Trends strip.

Rules:
- Days: arrows, a sideways swipe on the dial, or the date opens a calendar. No future days; no oldest limit. Today
  follows the clock past midnight and on reopening, unless the person picked another day.
- A past day shows its own entries, meals and sessions, and can be edited the same way.
- Tiles: each unarchived habit's total for the day in its units. A tile logs nothing. A tap opens the habit's entries;
  a long press (secondary click on a Mac) offers Urge and, on an iPhone, Start a night. A habit with a line shows a
  bar along the tile with the total read against the line (the day's total, or the last 7 days' for a weekly line).
- The tile of a habit just logged flashes in its colour and its number rolls.
- With no entries, the dial says "A clear day" ("so far" on today, "nothing logged" on a past day). Offline with nothing
  cached it says "Nothing on this device" and that entries made elsewhere show once back online.
- A guest account sees a warning on Today before its 30-day expiry.
- On a wide window (iPad-size or a Mac), Trends sits beside Today as a panel and its day points move Today's dial;
  Left and Right arrow keys step the day.
- In the morning, if Health has a sleeping heart rate for last night, a "Last night" line compares it with the usual and
  opens Insights.

## The Day Dial

Shipped. A 24-hour clock face with a bead for each entry at its time, in the habit's colour, sized by how big the
amount is for that habit. Meals and training sessions sit on the rim in ink, so colour means habits only. A hand and
a clock in the centre show the current minute.

Rules:
- A bead's size grows with the amount relative to the habit's typical amount (its long-run typical, else that day's
  median), within a small and a large limit.
- A habit's several entries within one hour step outward to separate rings; close beads move apart along the rim, never
  off their time.
- Meal items logged together at one minute stack outward as one group.
- Meals show as dots on the rim (a tap opens the meal); sessions as arcs at their time and length, hollow until done.
  An arc is drawn at least a short visible length and stops at midnight.
- On a day of more than 48 entries, each hour with several becomes one arc labelled with its count, split by habit in
  proportion. Tapping it opens the entry nearest the tapped time.
- A tap opens the nearest bead or mark within a finger's reach. To a screen reader the dial is one summary (day, each
  total, first and last times) and each bead is a button.
- Motion: changing day sweeps the hand round and beads spring in as it passes; a new log flies from the Log button; an
  unsynced bead has a turning dashed rim until it syncs. Under reduce motion (Settings > Reduce motion: Follow system,
  Reduce, Full) all motion is a short fade.
- While Mood is on, feelings show as petals outside the rim.

## Day line, session card and Trends strip

Shipped. Three lines on Today connect it to other places.

Rules:
- The day line shows energy, protein and caffeine from the day's meals and opens Food on that day. It is absent when
  nothing is logged. (Food page.)
- The session card shows the day's training; with Train never set up it is one quiet line into Training. (Training
  page.)
- The Trends strip at the foot of Today shows a sparkline of the chosen habit. A tap, or pulling up at the end of the
  page, raises the Trends sheet over Today. (Trends page.)
- Tonight (two-person household only, today only): the planned dinner, who cooks, children's portions, and kitchen items
  near their use-by. Its "I'll cook" / "Not me" / "Leave it to" needs a connection. (Household page.)

## What's still in you

Preview: Settings > Preview > "What's still in you", off by default, kept on the device. For each habit with a
strength, today's dial shows a soft band of how much caffeine or alcohol is estimated to remain in the body through
the day, and a line under the day line says how much is still in you now.

Rules:
- Caffeine and alcohol each have their own lane on the dial, so they never overlap.
- Caffeine is modelled as absorbed within the first hour and cleared with a half-life range of 3 to 7 hours;
  alcohol as absorbed over about 40 minutes and cleared at 6 to 10 g an hour. The band shows the range: the fast
  clearer's estimate stronger, the slow one lighter, the middle as a line. Hours still to come are fainter.
- An entry's own strength wins over the habit's. Entries with no strength count nothing, and the line says how many.
- Each line opens a view of the 24 hours around now. A bedtime can be set.
- Uses today's and yesterday's entries only. Nothing is stored or sent.

## Urges

Shipped. An urge that did not have to become an entry can be noted on its own: its strength and a few words. The
person can ask to be checked on in 15 minutes and say what happened.

Rules:
- Opened from a habit tile's long press (Urge), a screen reader's Urge action, or on a Mac Option-Cmd-1 to 9 and Log >
  Urge.
- New urge: "How strong is it?" (1 to 5), optional words, and "Ask 'Still there?' in 15 minutes" (per device; the first
  time asks for notification permission). Done saves it now, with Undo.
- 15 minutes later a quiet notification asks "Still there?" with Passed, Still there and Had one. It never names the
  habit or strength. Each answer opens the app to save it (it needs the journal key). Had one also opens the amount
  sheet on that habit.
- Tapping a past urge (in Trends' day view) shows "How strong was it?", "What happened?" (Passed, Still there, Had one)
  and Delete. Answering in the app, Undo or Delete cancels that urge's notification; signing out cancels all.
- Urges never count in totals, averages, Ask or the letter. Trends shows them as hollow rings along the chart's foot
  and lists them in its day view. Insights uses them only as inputs set against the habit, with Mood on (Insights page).
- No praise, streaks or counts of urges passed.
- Urges are included in the export.

## Random check-ins

Shipped, off by default, per device: Settings > Reminder > Random check-ins. At random moments a quiet notification
asks "Any urge right now?" and the person answers 0 to 5. The answers give a baseline of everyday urges, so Insights
can compare urges at entries with urges at ordinary moments.

Rules:
- A window From and Until, default 9:00 to 21:00, at least 3 hours, within one day. Turning on asks for notification
  permission.
- Three a day by default, one at a random second in each third of the window. With Mood on, Settings > Preview sets the
  pace: once a day, three a day, or once in each waking hour (at most 16 a day).
- Moments are drawn a few days ahead and never redrawn by opening the app, so prompt times are not tied to app use.
  Changing the window or pace redraws them.
- Press and hold the notification to answer 0 to 5; tapping it opens a sheet with 0 (None) to 5 (Couldn't not), Not
  now, and Turn off check-ins. The answer is saved with Undo; a repeated press of one prompt is ignored.
- The prompt never names a habit. An answer is about any urge, and counts at the time it was given.
- Turning off cancels every prompt, shown or waiting. Signing out forgets the setting and the drawn moments.
- With Mood on, an answer also opens the mood wheel (Mood page).
- Answers are included in the export.

## Daily reminder and other notifications

Shipped. Every notification is quiet, off until the person turns it on, set per device, and never names a habit or
amount.

Rules:
- Daily reminder (Settings > Reminder, default 21:00): "Anything to add to today?" every day at the set time. Press and
  hold for "Log something" (opens the Log button, after sign-in if needed) or "Clean day" (writes nothing; the press is
  the point).
- Weekly review: Monday 9:00, "Last week's review is ready." (Insights page).
- Ask about heavy days: see Heavy-day prompt.
- Urge "Still there?" and random check-ins: see above.
- Training, weigh-in and experiment notifications belong to their pages.
- If notifications are off for Penchant in the system, the switch says so and how to turn them on.
- Actions that save something always open the app, because saving needs the journal key.

## Heavy-day prompt

Shipped, off by default, per device: Settings > Reminder > "Ask about heavy days", with a time (default 21:00). On a
day the person logs much more of a habit than usual, one notification asks "Anything different about today?" and
opens a note about that day.

Rules:
- A day is heavy for a habit when its total is above the total of nine in ten of that habit's days with use in the 90
  days before. It needs at least 10 such days and a first entry at least 30 days old.
- One notification at the set time, naming no habit or amount. If the day only becomes heavy after that time, it comes
  at 9:00 next morning, asking about yesterday.
- It is withdrawn if the day stops being heavy (an entry deleted or changed).
- Logs made while the app is closed count from the next open.

## Day notes

Shipped. A few lines about what made a day different, kept with that day.

Rules:
- Up to 2,000 characters. "What made the day different" prompts it.
- Started from the heavy-day prompt; once written, it shows on Today under the tiles as "Note · ..." and a tap opens it
  to edit or delete (delete asks first and cannot be undone). Note search also opens day notes.
- There is no other way to start a note on an arbitrary day from Today.
- Ask, the letter and the export read day notes; they are encrypted like entries.

## Night out

Shipped on iPhone with iOS 17 or later; not on the Mac. For a night of drinking (or any habit), the Lock Screen counts
that habit from now with a +1 that logs one without unlocking.

Rules:
- Started from a habit tile's long press, "Start a night". Unavailable, with the reason, on older iOS, with Live
  Activities off for Penchant, or while a night is already running (one at a time).
- By default the Lock Screen says "Tonight" with no habit name or colour; "Show <habit>'s name and colour" turns that on,
  warning that anyone who sees the Lock Screen will see it.
- The count is the habit's total since the start, from every source: the app, widgets, controls, Siri and the +1.
  Undoing, editing or deleting in the app updates it.
- It ends by itself at the first 06:00 at least an hour away, or after 8 hours, whichever is sooner, or when ended from
  Today, which shows the running night with End. Signing out ends it.
- Nothing leaves the device for it; updates are local.

## Reading a label

Shipped on iPhone. In the habit form's Strength section, "Read a label" takes or chooses a photo of a can or bottle
and fills in its strength, size or caffeine.

Rules:
- Read on the phone. The photo and the words in it are not kept or sent; the sheet says so. Choosing a photo gives no
  access to the rest of the library.
- It never guesses. A strength counts only when the label marks it as alcohol by volume; volumes in ml, cl or l are
  sure; fl oz and pints are offered as US and UK unless a metric size beside them agrees; a size after "per" or "/" is a
  reference, not the container; caffeine is an mg figure labelled caffeine (per-100 ml figures scaled by the one size
  found). Values out of reason (over 80% ABV, under 5 ml) are dropped.
- One sure value is picked; several, or only unsure ones, are offered with none picked.
- "Fill in" only sets the form; nothing is saved until the habit is saved. Nothing found says so and offers another
  photo. A device with no camera can still choose a photo.

## Say it to log

Shipped, off by default, per device: Settings > Claude > "Say it to log" and "Say it for earlier days". The person
says or types what they had ("Two pints at the pub with Sam, about an hour ago"); Claude suggests entries; they check,
change or remove each and save.

Rules:
- While either switch is on, the Log button's centre becomes Say it.
- Turning a switch on first shows exactly what is sent and asks again. When Read it is tapped: the words, the time now,
  the allowed days, and the unarchived habits' names and units go to Penchant's server and on to Claude. Habit names,
  encrypted everywhere else, leave the device here. Entries, notes, Health, places and calendar stay on the device.
  Anthropic does not train on it and deletes it within 30 days.
- Speech is turned into words on the iPhone; the recording never leaves it, and the words show before anything is sent.
  Where the device has no on-device speech model, only typing is offered.
- Now: up to 500 characters, up to 10 entries, placed today or yesterday (so "last night" works).
- Earlier days ("Catch up"): pick 1 to 7 days from the last 14, describe each, up to 2,000 characters and 40 entries.
  These entries are marked as caught up.
- Each suggestion shows its habit (tap to change), amount (Less and More), time (never past now), the words it came
  from and up to 4 tags, and Remove. An amount far above the habit's usual is flagged to check. Anything without a
  clear habit and amount is left out, and the page says so. Nothing is saved until Save (or Save all).
- Needs a verified email (or Sign in with Apple), not a guest. Daily limits: about 60 readings a day for now and 10 for
  earlier days; past it, "That's enough reading for today."
- On failure the words stay in the box to try again.

## Widgets and controls

Shipped. Habits can be logged from the Home Screen, Lock Screen and Control Centre without opening the app; the logs
are written when the app or its background sync next runs.

Rules:
- Log widget (iPhone and Mac): the person's top 1, 3 or 8 habits (by size), chosen or by default the most logged in the
  last 30 days. A tap logs one now; for 5 seconds the same place offers Undo. For 5 minutes after, "What was going on?"
  opens the app on that entry. It shows today's totals and the week.
- Last week widget: every habit over the last 7 days, on the Home Screen, Lock Screen (iPhone) and Mac.
- Control (Control Centre, Lock Screen, Action button): logs one of a chosen habit.
- Widgets show "Open Penchant" when there is nothing to show yet (after sign-in, or before the app has run today).
- A widget log counts at the moment of the tap, even if written later. A log waiting too long shows as waiting.
- Signing out stops widgets logging for that account.

## Siri and Shortcuts

Shipped (iOS 17 and macOS 14 or later). "Log <habit> in Penchant" or "Log one in Penchant" logs one now and answers
"Logged 1 drink of Wine." The same action is available in Shortcuts, Spotlight and the Action button.

Rules:
- Siri asks "Which habit?" if none is named. Signed out, or a habit not found, it says it could not log.
- "Ask Penchant" and "Tell my coach" are covered on the Ask and Training pages.

## Apple Watch

Partly built: the Watch app ships inside the iPhone app but has not yet been confirmed on a real watch. The Watch
shows the person's top habits with today's totals; a tap logs one.

Rules:
- Shows up to the eight habits the widgets show, in the app's order, with today's totals as the iPhone last reported.
- A tap logs one with a haptic and adds it to the total at once. Undo for 8 seconds cancels or withdraws it.
- The Watch holds no key and no journal: the iPhone writes each log. A log the iPhone has not counted after 20 seconds
  shows as waiting. On a day the iPhone has not reported, the Watch counts only its own logs and says so.
- Signed out on the iPhone, the Watch shows nothing.
- Complications show one habit's total, reset at midnight, and open the app on that habit (logging from the watch face
  is two taps).
- Training uses the Watch for workouts (Training page).

## Mac menu bar

Shipped on the Mac. A menu bar item stays after Penchant quits, listing Today's habits with their totals and a +1 each.

Rules:
- A +1 logs one now; a line says "Logged 1 drink of Wine" with Undo and "What was going on?" (opens the app on it).
- With Penchant closed, the logs are written in the background; nothing of the person's is kept by that sync after it
  runs.
- Signed out, it says so and offers Open Penchant. If a log cannot be saved, it says to try again in the app.
- On quit, Penchant waits up to 3 seconds for pending writes before closing.
