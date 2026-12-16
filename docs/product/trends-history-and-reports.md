# Trends, history and reports

This part of Penchant lets a person look back at what they logged and take it out of the app. It covers how the app is
laid out (its places, menu and Settings), Trends, the year look-back, Chapters, note search, the one-page report, the
data export, themes, reduce motion and App lock.

Some rules hold everywhere here:

- A day runs from local midnight to local midnight. A day that changes the clock (daylight saving) is still one day.
- Habits are listed oldest first everywhere. A habit's colour comes from the order it was added, archived habits
  included, so archiving one never recolours the others. Five colours are used; from the sixth habit they repeat as
  hollow rings, and from the eleventh as dotted rings.
- Everything on these screens is worked out on the device. Nothing the person searches for, and no chart, look-back or
  chapter, is sent anywhere. Only a report or an export the person chooses to share leaves the device, and only through
  the system share sheet.
- An item that cannot be opened on this device (its journal key is missing or it was sealed with another key) is never
  shown as if it were empty. Screens count such items and say how many were left out.

## The app's places and menu

**State: shipped.**

The app has four places: Today, Training, Food and Coach, in that order, and one Log button. On a phone they sit in a
bar along the bottom with Log in the middle. On a wide window (a Mac, or a large phone on its side) they sit in
a rail down the left side, with the Penchant menu at the top, Log under the places and Settings at the foot. The
person moves between places with one tap. Each place remembers where it was (its scroll, its open tab) until the
person signs out.

Rules:

- The rail shows each place's icon and name. On a phone on its side it shows icons only. On a very wide window it
  shows icons and names at full width.
- Coach shows a count on its button when something is waiting for the person there.
- Settings has one way in: a gear at the top right of every place on a narrow screen, or the rail's foot on a wide one.
- The Penchant menu (the app's mark at the top of Today, or the top of the rail) holds: Insights; Search; Chapters
  (only while its Preview switch is on); Ask your journal and Letter (each only while it is turned on and the person
  may use Claude features); and a sync line.
- The sync line says one of: "Offline. New entries sync when you reconnect."; "Sending entries to the server"; or "All
  entries synced", with the time of the last sync when known.
- Switching place is a short fade-through. Under reduce motion the new place fades in and nothing moves.
- Settings is one page of sections: Account; Habits; Training; Food (only when it has something to show); Claude;
  Privacy and data (export, report, backup, recovery key, sealing); App (App lock, Appearance, Reduce motion, About);
  and Sign out.
- Links from other screens open Settings at the right section.

### On a Mac

- The window opens large enough to show Today and Trends side by side, and remembers its size and place. It has a
  minimum size about that of a phone.
- The menu bar has a Log menu with each habit (up to nine). Command-1 to Command-9 log the habit in that position;
  Command-Option-1 to 9 open the urge sheet for it. These work from any place.
- Edit > Find (Command-F) opens note search, or brings it to the front if it is already open.
- View lists the four places.
- On Quit the window disappears at once. The app waits until every entry has reached the server, or about three
  seconds, then exits.

## Trends

**State: shipped.**

Trends shows how one habit has gone over time. At the foot of Today is a strip with the chosen habit's name, a small
chart of its recent days and its daily average. A tap on the strip, or a pull up once Today is scrolled to its end,
raises Trends over Today as a sheet. The person picks a habit, a range and day or week buckets, and sees a chart with a
moving average, the range's totals, when in the day the habit happens, an average week, and what set it off. On a wide
window Trends is always open beside Today.

Rules:

- **Habit.** Chips list the habits in use, oldest first, then archived habits marked "archived". The default is the
  first habit in use, never an archived one. The choice is kept while the app runs, and across the narrow and wide
  layouts.
- **Range.** 7 days, 30 days, 90 days or 1 year, counted back from today. The default is 30 days.
- **Buckets.** By day or by week. By week, the range is rounded down to whole weeks, so no week is short (30 days shows
  four weeks).
- **Moving average.** A curve over the chart. The person steps it longer or shorter, up to 30 buckets, or turns it off.
  It starts at 7 days, or 4 weeks by week. It can never be longer than the range allows.
- **Figures.** Total for the range, average per day or per week, and the peak day or week with its date. If the habit
  has a personal line (a daily or weekly limit) whose period matches the buckets, the line is drawn on the chart and
  "Over your line" (how many days or weeks went past it) takes the peak's place. When the period does not match, a
  note says which view shows the line.
- **Reading the chart.** Dragging across the chart reads out each day or week. Arrow keys and a screen reader's adjust
  move the same cursor. The chart has a spoken summary.
- **Opening a day.** In the sheet, a tap on a day shows that day's dial and totals, read only, with its urges and a way
  back. On a wide window, the tap moves Today's dial to that day instead, and says so to a screen reader.
- **When it happens.** A 24-hour profile of the habit, from at most the last 90 days of the range, with the busiest
  three hours and the share before noon.
- **An average week.** A weekday-by-hour grid over the same days. Each weekday is averaged over how many times it falls
  in the window. It names the busiest weekday.
- **Compare.** Up to three other habits can be drawn over the chosen one as thin lines of their totals, on one count
  scale whatever their units. They are named in the summary, readout and legend.
- **Count, Spend and Units.** A habit with a price adds Spend: the chart shows totals times the price, in its currency,
  with tiles for the last 7 days and the whole range. A habit with a strength (for example caffeine or alcohol) adds
  Units: the chart shows the amount of the substance. Entries with no strength count nothing in Units, and a note says
  how many. Spend and Units show no compared habits and no personal line.
- **Health under the line** (iPhone only). Once the person turns on the Health chip, the app offers each Health
  measure that has numeric values in the range (not mood). The chosen measure is drawn as a dashed line under the
  habit's, each bucket the mean of its days, on its own scale. Where Health has no value there is a gap. Sleep counts on
  the day the night ended. If Health is not connected, locked, or empty, a line says so ("Connect Health in Insights to
  draw it here", and so on). Health is never read before the chip is turned on. Only which measure was chosen is kept.
- **What set it off.** Under the chart, each bucket's tagged entries are split by trigger area. An entry tagged in
  several areas counts an equal share to each. Free-text tags count as "Own words". When there are more than four
  areas, the three most tagged are shown and the rest merge into "Other". It shares the chart's cursor.
- **Empty range.** A habit with no entries in the range says so instead of drawing a chart.
- **Closing.** The sheet goes away when dragged back down to the strip, or with Close. While it is open, Today behind
  it is not read out or focusable; the place bar stays.
- **Keyboard.** Left and Right step Today's day when the chart does not have focus.

## The split view

**State: shipped.**

On a wide window, Today and Trends sit side by side. Trends is always open there, with no strip and no Close. Today's
day and the Trends choice carry over when the window is resized across the switch.

Rules:

- The split appears whenever the rail is shown, except on a small phone on its side.
- A tap on a day in the chart moves Today's dial to that day.
- Left and Right step Today's day from anywhere in the split view, unless the chart has focus.

## The year look-back

**State: shipped (seasonal).**

From December 1 to January 15, Insights offers "Your <year>": the year told as a short set of swipeable cards, worked
out on the device. The first card shows the whole year as one dial, a ring per habit (oldest outside), with how many
days had an entry and how many had nothing logged. A card follows for each habit used enough, then training and weight
when there is enough of each.

Rules:

- In December it looks at the current year; from January 1 to 15, at the year just ended. Outside those dates the row
  is not shown.
- The year runs from January 1 (or the journal's first entry, if later) to today (while the year is running) or to
  December 31. The cover says "January to today", "Since <date>, so far" and so on.
- A habit gets a card only with at least 5 days with an entry. Its card shows its ring, total, days with an entry out
  of the days in the span, and its busiest and quietest month by average per day.
- A month counts for busiest or quietest only if at least 7 of its days fall in the span. Busiest and quietest show
  only when at least two months count and they differ.
- Archived habits are included; deleted habits are not.
- Training gets a card with at least 3 planned sessions marked done (movement snacks do not count). It shows the
  number of sessions, the time trained and the first session. Time counts only sessions with a measured length
  (timed in the app, or a matching Health workout); planned length is never counted as time trained.
- Weight gets a card with at least 2 weigh-ins: first, latest and the change.
- If nothing was logged that year, the page says so.
- The foot says it was worked out on the device, nothing is sent, and a total is what was logged, not a score.
- The dial draws itself in once when shown; under reduce motion it fades in.

## Chapters

**State: behind Settings > Preview > Chapters (off by default).**

Chapters splits the person's history into stretches that held steady, and marks where several things changed together.
It opens from the Penchant menu. Each chapter is a card with its dates and up to three lines on what was different
from the chapter before (for example "Gym 3.4 a week (up from 1.1)"). A chapter opens to show weekly averages before,
during and after it, and the person can give it a name only they see.

Rules:

- It reads whole weeks, Monday to Sunday. The week under way and a first part-week are left out.
- It needs at least 16 whole weeks. With fewer, it says how many weeks there are and how many more are needed.
- It looks at each habit (archived ones included), training sessions done, and weight. A series takes part only with
  at least 8 weeks holding a value.
- A chapter is never shorter than 4 weeks, and there are at most 12. A flat, noisy history comes out as one chapter,
  and the page says the weeks have held steady.
- Each change has a certainty. A sure change is "Changed around <date>, give or take <weeks>". A change the data only
  half supports is a dashed line and reads "Maybe changed around ...".
- The latest chapter runs "to now" and says how many weeks so far.
- The result is the same for the same journal. It is worked out on the device and nothing is sent.
- The page says it shows what moved together and when, not why.
- **Names.** A name is private journal content, so it is encrypted and kept on this device only (it does not sync to
  other devices). Naming needs the journal key on the device. An empty name removes it. A name stays with its chapter
  if the chapter's start moves by up to two weeks; otherwise it is kept but not shown.
- Turning the Preview switch off hides the menu item; names already kept stay.

## Search notes

**State: shipped.**

Search finds words in the person's own writing: notes on entries, day notes, and answers to follow-up questions. It
opens from the Penchant menu, or Command-F on a Mac. Results show the note with the match highlighted, the habit or
"Day note", and the date; a tap opens the entry or the day note.

Rules:

- Matching ignores case and accents.
- Notes with every word of the query (or the query as written) come first, then notes with some of the words (more
  words first). Within each group, the most recent come first.
- At most 100 results are shown; the count line says how many there were.
- An entry whose habit has been deleted shows as "Deleted habit".
- Items that cannot be opened on this device are counted in a line and not searched.
- **Search by meaning** (optional, per device, off by default, Apple devices only where the system offers it): adds up
  to 10 notes worded differently but close in meaning, always below every word match, under "Close in meaning", with a
  note that these are often loose. It uses a model on the device.
- Nothing typed in search is sent anywhere, and the page says so.
- With no notes at all, the page says notes added to entries and days are searched here.

## The one-page report

**State: shipped.**

The report is a PDF to show a doctor, a counsellor or someone close. In Settings > Privacy and data > Make a report the
person picks habits, a period and whether to include notes. The app makes the PDF on the device, shows its pages, warns
that a shared file is outside Penchant's encryption for good, and offers Share PDF.

Rules:

- **Habits.** None are chosen at first; at least one is needed. Archived habits can be chosen and are marked.
- **Period.** 1, 3, 6 or 12 calendar months ending today (the first of the earliest month to the end of today). The
  page shows the exact dates.
- **Include notes** (off by default). Off, the report holds only amounts, times and tags from Penchant's own list: no
  entry notes, day notes or tags in the person's own words. On, they are included.
- Nothing from Apple Health is ever included.
- **Per habit:** total, days with an entry, average a day, number of entries, and total in the habit's strength unit if
  it has one; a calendar grid per month of each day's total, shaded from green (lighter days) through white to red
  (heavier days) by how far each day sits from the period's average among days with use, and dark for days with
  nothing logged; with fewer than 5 days with use, no shading; each week's total (weeks start on the region's first
  weekday; short first and last weeks are labelled); the busiest hours, from the last 90 days of the period; and the
  six most common tags. With notes on, notes on entries and a Day notes section.
- One habit over up to three months fits one page.
- Paper size is A4, or Letter in regions that use it. The PDF names no author.
- Each page says when it was made, that days run midnight to midnight local time, and "Page n of m".
- Entries or habits that could not be opened are left out, and the report says so.
- It reads the journal from the server, so it needs a connection.
- The shared file is temporary: leaving the preview deletes the app's copy.

## Export my data

**State: shipped.**

In Settings > Privacy and data > Export my data, the person gets a copy of everything they logged as files they can
open elsewhere, through the share sheet. The copy is readable: it is outside Penchant's encryption.

Rules:

- Always: one spreadsheet (CSV) of every habit entry, oldest first, and one complete JSON file.
- Also, only when the person has any: day notes, urges, check-ins, moods, training sessions, food, weigh-ins, kitchen
  items and food spend, each as its own CSV; household files; and the coach's photos as JPEG images.
- File names carry the date of the export.
- The entries file keeps its older columns in place as new ones are added. An entry whose habit is gone keeps its habit
  id and leaves the name blank. Several tags on one entry are joined with "; ".
- It reads the journal from the server, so it needs a connection. A failure says why.
- Before deleting an account, the person is offered "Export first".

## Themes and appearance

**State: shipped.**

In Settings > App > Appearance the person picks a theme and whether it is light or dark. Each theme is shown as a small Day
Dial in its own colours. A theme changes the colours, the type and, for most themes, adds its own decoration and small
animations; habits keep their colours in every theme.

Rules:

- **Light or dark:** Match system (the default), Light or Dark.
- **Themes:** Paper (ink on warm paper, the default), Midwinter (pine, cranberry and gold, under snow), Terminal (green
  phosphor on black), Deep Freeze (glacial ice), Lava (basalt over molten rock), Abyss (the deep sea, lit from within),
  Neon (synthwave after dark), Bloom (a garden that grows), Blueprint (white lines on blue, or pencil on paper) and Ink
  (true black at night, cool white by day).
- Terminal, Lava, Abyss and Neon are dark only, and Bloom is light only. With one of these, the light or dark choice is
  replaced by a line saying so, and the choice returns with another theme.
- Both choices are kept on this device only and survive sign-out. The app opens in the chosen theme from its first
  frame. A theme a newer build added, opened on an older build, shows as Paper.
- A change cross-fades. Some themes play a short switch-over when picked.
- Decorated themes may react to presses and to saving an entry (for example Midwinter's snow falls and a saved entry
  brings a flurry). Paper and Ink have no decoration. Under reduce motion, decorations stay still.
- The app's own colours are ink on paper (paper on ink in dark). The five habit colours mean habits only and are never
  used for buttons or other controls.
- Home Screen widgets and the Watch always use Paper's colours.
- Fonts are bundled with the app; nothing is fetched. Numbers use figures of equal width so columns line up.

## Reduce motion

**State: shipped.**

In Settings > App > Reduce motion the person chooses Follow system (the default), Reduce or Full. Reduce swaps travel and
sweeps for short fades everywhere: sheets, dialogs, the dial, place switches, charts and theme decoration. Full keeps
everything moving even if the system asks for less.

Rules:

- The choice is kept on this device only.
- Under reduce motion, nothing needs motion to be understood: anything that would sweep, slide or count up appears in
  place or fades in.

## App lock

**State: shipped (off by default).**

App lock keeps the journal behind Face ID, Touch ID or the device passcode. The person turns it on in Settings > App >
App lock; it turns on only after one successful check. While locked, the app shows only its mark, "Penchant is locked" and
an Unlock button, and names nothing from the journal.

Rules:

- It locks when the app starts, and when the person comes back after being away for 1 minute or more.
- The system's own unlock prompt does not count as being away.
- On iPhone, the app is covered whenever it is not in front, so the app switcher shows no journal content. On a Mac,
  losing focus does not cover it.
- The lock screen asks once by itself, then waits for its button.
- If the device no longer has a passcode, the app opens and App lock turns itself off.
- Without a passcode on the device, App lock cannot be turned on, and Settings says to set one.
- The choice is kept per device.
- While locked on a Mac, the Log menu does not list habits.
