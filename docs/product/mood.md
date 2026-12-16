# Mood

Mood lets a person record how they feel, in a second or two, and later see how their feelings sit beside their
habits, food, training and urges. It is still being built. Everything here is hidden until the person turns on
Settings > Preview > Mood, and that switch is for one device only. Each section says whether the feature is shipped
behind that switch, a placeholder, or a plan.

Words used here:
- **A log**: one record of how the person felt, made on the wheel.
- **A prompt**: the app asking how the person feels, after a habit log or a random check-in.
- **Pleasantness and energy**: every feeling word has a fixed place on two scales, from unpleasant to pleasant and
  from less energy to more. The app uses these places to average and compare feelings. The person never types them.

## The Mood switch

State: shipped, behind Settings > Preview > Mood.

The person turns Mood on in Settings, under Preview ("Log how you feel on a wheel. Still being built, so it may
change."). With it off, no mood surface shows on that device. With it on, the wheel, the petals on Today, the mood
history, the prompts and the Insights section appear.

Rules:
- Off by default. The choice belongs to the device, not the account. It survives sign-out, like the theme.
- The switch only hides things. Logs already made stay in the account. Export, backup, restore and account deletion
  include them whatever the switch says.
- A page that needs Mood and is reached while Mood is off says "Mood is off on this device" and where to turn it on.
- Turning Mood on while random check-ins are off offers to turn check-ins on ("Moods asked at random moments are the
  baseline that shows what changes how you feel."). The person can say "Not now".
- While Mood is on, Settings > Preview also shows the prompt settings (see Prompts) and, on a supported iPhone, the
  Apple Health switch (see Apple Health).
- The coach's mood share is an account setting, not a device setting. It is not tied to this switch (see The coach).

## Logging a feeling on the wheel

State: shipped, behind the Mood switch.

The person opens the wheel from a Mood option in the Log button's fan, or the app opens it after a prompt. The wheel
has seven coloured wedges, one per family of feelings. The person touches where they are and lifts their finger.
That one touch is a complete log: the direction picks the family, and the distance from the centre picks how strong
it is. Words, a second feeling, tags and a note are optional extras.

Rules:
- The seven families, clockwise from the top: Surprise, Joy, Love, Flat, Sadness, Fear, Anger. Their places never
  change. Each family has its own colour. Habit colours are never used for feelings, and feeling colours never look
  like habit colours.
- Strength has five levels, from the centre outward: A little, Somewhat, Quite, Very, Extremely.
- Lifting saves at once. There is no save button. The first lift writes the log. Each later change rewrites the same
  log.
- Lifting in the centre or well past the rim cancels the touch and changes nothing. The sheet says so ("Let go in the
  centre: nothing changed").
- A touch on the wheel never scrolls the sheet.
- A screen reader or keyboard user picks each family as a button. Such a pick has no strength.
- "Right now" (the default) or "Today overall" says what the log describes. A "Today overall" log describes a whole
  day. One made before 05:00 describes the day before, because a late-night log is usually about the evening.
- "+ Mixed" lets the person add a second feeling. Without it, a second touch corrects the first feeling, so a mixed
  log never happens by accident. A log holds at most two feelings. Correcting a feeling within the same family keeps
  its chosen word.
- "Can't say" is an answer too. It saves a log with no feeling. Touching the wheel afterwards replaces it with a
  feeling.
- Every change can be undone, one step at a time, back to the empty sheet. Undoing everything deletes the log.
- The header shows the last change and an Undo button. The wheel never moves on the screen as the log fills in.
- Done only closes the sheet. A swipe down or a tap outside does not close it. A back gesture or Escape acts as Done.
- When opened by a prompt, the title reads "And how do you feel?" instead of "How do you feel?".
- The log takes the time of the first lift, from the device's clock. A log opened from a habit entry takes the
  entry's time instead.
- Text in the sheet grows with the system text size up to a cap, and never overflows at the largest size.

### Feeling words

- The vocabulary holds 118 words across the seven families. Each word sits in one family and has its own place on
  the pleasantness and energy scales.
- After a touch, chips offer a word for the active feeling: the person's three most-used words in that family over
  the last 90 days, then the current word if it is not one of them, then "All <family> words". With no history, only
  the last chip shows.
- The full word list for a family has a row per everyday word, with finer words as chips on that row. Rows the
  person uses most come first.
- A word is optional. Tapping the chosen word again removes it.
- A word, once used in a saved log, keeps its meaning forever. Its label may change in a later version. Its identity
  never does.

### What it's about

- After the first answer, the person may tag the log with any of: Work, People, Body, Food, Sleep, Training, or one
  or more of their habits. At most 12 tags. Tags wait until the log has an answer.
- A log made from a habit entry starts tagged with that habit.

### Notes

- Under the wheel, "A note? Optional" takes the person's own words about what was going on. The app never asks for
  one.
- Up to 2,000 characters. Text is stored trimmed. A blank note counts as no note.
- A note typed before any touch waits, and saves with the first lift ("Saved once you touch the wheel."). After that
  it saves when typing pauses, when the field is left, and at Done.
- A note is as private as the rest of the log (see Privacy). It goes into export, backup and restore, and into a Full
  debug bundle the person chooses to send. It goes nowhere else: not to the coach, Apple Health, Ask, the Analyst,
  the letter, weekly words, crash reports or the Watch. Short descriptions of a log (in messages, screen reader
  labels and the export's feelings column) never include the note.

## Mood on the Day Dial

State: shipped, behind the Mood switch.

On Today, each "right now" log made on the day shown appears as a petal outside the dial's rim, at the minute it was
logged. A line under the dial lists the day's last few logs and opens the mood history.

Rules:
- One petal per feeling, in the family's colour. A longer petal means a stronger feeling. A feeling with no strength
  takes the middle length. "Can't say" is a hollow petal.
- Petals that would overlap move apart along the rim only as far as they must. Petals never cover the dial's hour
  numerals.
- Petals appear with the dial's sweep. Under reduce motion they fade in instead.
- Tapping a petal opens that log to edit (see Editing a log). A screen reader reads each petal, for example "Felt
  anxious, quite at 09:10".
- "Today overall" logs, and logs written after midnight about the day before, are not petals, because they have no
  single minute. They show in the line under the dial as "Overall".
- The line under the dial shows the day's last three logs, each as its time, a petal and its words, then "+n" for
  more. With none it reads "How you've felt". Tapping it opens the mood history at that day.
- With Mood off, Today shows no petals and no line, and reads no mood data.

## Mood with a habit entry

State: shipped, behind the Mood switch.

With Mood on, the habit entry sheet asks "How did you feel? (optional)" instead of offering Feeling tags. It opens
the wheel, and the log is linked to that entry.

Rules:
- A feeling logged from an entry is tagged with the entry's habit and takes the entry's time, so its petal sits by
  the entry on the dial.
- The entry sheet then shows the linked feelings under "How you felt". Removing a feeling there updates or deletes
  the log. "Change feelings" opens the log to edit.
- With Mood on, the trigger pickers no longer offer the old Feeling area or Feeling chips. Old entries keep their
  Feeling tags. The entry sheet shows them under "How you felt" as the matching feeling words, marked "From the
  entry's tags", with no way to remove them. Other features that read those tags still do.
- If the person makes a new entry, logs a feeling from it, and then never records the entry, the feeling log is
  removed too. The same happens when the person uses Undo on the entry. Deleting an entry later keeps its feelings.
- If an entry is later moved more than about a day away, it no longer shows its linked feeling and offers the wheel
  again.

## Prompts

State: shipped, behind the Mood switch.

The app can ask how the person feels at two kinds of moment: after they log a habit, and after they answer a random
check-in. Random check-ins give a fair sample of ordinary moments. Insights needs that sample to tell what changes
how the person feels.

Rules:
- Settings > Preview, under Mood, "At habit logs": Every time, About 1 in 3 (the default; logs chosen at random), or
  Never. The draw is made again at each log.
- An entry prompt comes after a habit is logged in the app, by quick log or the amount sheet. It opens the wheel
  linked to that entry and tagged with its habit. An entry already given feelings on its own sheet is not prompted
  again. Logs made outside the app (for example from the Watch) are not prompted.
- "Check-ins": Off, Once a day, A few a day (3, at random times) or Every waking hour. This setting is the random
  check-ins' own pace, so it changes check-ins too. Check-ins come at random times inside the person's reminder
  window, as a quiet notification that never names a habit. Choosing a pace while check-ins are off turns them on,
  which may ask for notification permission.
- After the person answers a check-in's urge question, the wheel opens. No extra notification is sent for the mood.
- A check-in's mood prompt can be answered until the end of that day. A late answer counts and keeps its own time.
- An entry prompt can be answered only while its wheel is open.
- A prompt opens only once the person is signed in and their journal can be opened.
- Settings shows an estimate of when findings could start to show: prompts a week (last week's habit logs at the
  chosen odds, plus check-ins), assuming most are answered, never sooner than six weeks. Beyond a year it says "over
  a year". With nothing asking, it says findings rest on the moods the person logs themselves. It is labelled as an
  estimate.

## Unanswered prompts

State: shipped, behind the Mood switch. Recorded but not yet used by any view.

Each prompt the person does not answer is kept as an "unanswered" record. Later analysis can then allow for moods
that went unrecorded, for example because the person was low.

Rules:
- A prompt counts as unanswered once it can no longer be answered (the end of its day for a check-in, the wheel
  closing with nothing saved for an entry) and no log exists for it.
- The record holds only the kind of prompt, when it came and the chance it had of being shown then. It holds no
  feeling.
- The app checks for these when Today opens, when the journal unlocks and each time the app returns to the front.
  Offline, the check waits for a connection.
- Pending prompts belong to the signed-in account on this device, and are forgotten at sign-out.
- Unanswered records appear in the export. No screen shows them yet.
- From outside, a log and an unanswered prompt look the same: both are sealed records with a time.

## Editing a log

State: shipped, behind the Mood switch.

Tapping a petal, a row in the mood history or a journal entry opens the log under "How you felt". The person can
change each feeling's word and strength, the tags and the note, then Save, or Delete with Undo.

Rules:
- Words offered first are the family's everyday words. "More words" shows the rest.
- Changing a strength here drops the record of where the finger lifted, because it would no longer match.
- An archived habit's tag stays on the log.
- Save accepts a change to the note alone.
- Delete shows an Undo. Undo puts the log back at the same time and with the same identity.
- If the journal key is missing, or a change would make the log too large, a message says so and nothing is written.
- A log this device cannot open (for example, one made by a newer version or before the key arrived) shows "These
  feelings will not open on this device."

## The mood history

State: shipped, behind the Mood switch.

The mood history ("Mood", "How you've felt, and around your habits") shows the last 30 days. It opens from the line
under the dial or from a Mood row on Insights.

Rules:
- A logged feeling counts on the calendar day it was logged. A "Today overall" log counts on the day it describes.
- "This week": petals for each day. Tapping a day scrolls to its list.
- "The last 30 days": a map with pleasant to the right and more energy higher up. Each feeling sits where its word
  sits, or where its family sits if it has no word, spread slightly so equal feelings do not hide each other. The
  last 7 days show darker. "Can't say" and feelings this version does not know have no place.
- "Journal": a count of notes in the last 30 days. It opens the Journal.
- "More views": the four placeholders (see Placeholder views).
- "Before your habits": for each habit, how many of its entries in the 30 days had a feeling logged in the two hours
  before or with them, and which feelings, most common first. Each log counts once per habit. The page says plainly
  that this is a count and does not claim one led to the other. It is worked out on the device.
- Then each day's logs, newest first ("Today", "Yesterday", then dates). Each row shows the time (or "The day
  overall"), the feelings, the tags, how it came about (with a habit entry, at a check-in, asked) and the first three
  lines of any note. A log not yet sent to the server says "Not yet synced".
- With nothing logged it reads "No feelings logged yet".

## The Journal

State: shipped, behind the Mood switch.

The Journal lists every log that has a note, newest first, with its time, feelings, tags and the whole note. A search
box finds notes by their words, feelings and tags.

Rules:
- Ordered by the day each log counts on.
- Shows 90 days at first. "Show earlier" adds 90 days each time.
- The search matches logs that contain every word typed. It looks in the note, the feelings in words and the tags.
  It runs on the device.
- With no notes, it says how to add one. With no match, it says "Nothing matches" and the query.

## Placeholder views

State: placeholder, behind the Mood switch.

Under "More views" in the mood history, four views are listed. Each opens a "Coming in a later build" page that
says what it will show.

- **Calendar** ("Two months at a glance"): every day of the last two months, coloured by how it felt; tap a day to
  read its logs.
- **Before and after**: for each feeling, what the person did in the hours before it, set against how often that
  happens anyway; and for each habit, the feelings that followed it.
- **Your notes**: notes grouped by feeling and by tag, with the words that set each feeling apart. Until then, its
  page links to the Journal.
- **Month in review**: a page for each finished month: the most logged feelings, the best and hardest days, and what
  changed from the month before.

## Mood, food, training and urges on Insights

State: shipped, behind the Mood switch. One comparison is hidden for now.

With Mood on, Insights gains a section "Mood, food, training and urges". It shows what goes with each habit among the
person's moods, meals, training, weight, urges and check-ins, in both directions. These comparisons are judged as a
group of their own, so adding them never removes or changes a finding Insights already showed.

Rules:
- Each card names the habit, says in plain words what goes together, and says what it rests on (how many days, what
  was allowed for). Cards say "goes with", never "causes". Mood differences are sized against the person's own range,
  as "a little", "noticeably" or "much", never as a number.
- "What isn't shown, and why" lists each comparison that showed nothing, with the reason: too few days yet (with the
  count), too uneven, too steady, too tangled with something else, within the noise, could be chance, too small to
  matter, or needs Apple Health.
- A comparison needs at least 21 days, at least 7 on each side, and 14 days that hold the measure. A difference
  smaller than half the person's own day-to-day spread is not shown. Across all comparisons, the share of results
  shown that are likely false is held at about one in ten.
- The weekday, slow drifts over months and the person's own other habits are allowed for. Urges and check-ins are
  only ever inputs. Nothing predicts or counts urges.
- The day's mood, for day-level comparisons, uses only check-in prompts answered within an hour of the moment the app
  chose. Logs made on an entry, logs the person started, "Today overall" logs, prompts answered later and anything the
  coach asked are left out. The usual rise and fall of mood through the day is allowed for.
- The mood comparisons: mood the day after a habit (and after more of it); mood the day before a habit; mood in the
  hours before a habit against the same hour on other days; and mood when logging a habit against check-ins at that
  hour. The last one is computed but **hidden** for now: it cannot yet allow for prompts left unanswered. It returns
  when the analysis can.
- The other comparisons: caffeine, alcohol and calories logged with meals, how late the last meal was before sleep
  (needs Apple Health), next-day calories, training days, training effort and next-day effort, weight trend,
  next-morning weight, urges noted the day before, the habit's total on days with stronger urges at entries, and
  check-in urges earlier in the day. A habit that is itself alcohol or caffeine is never compared with alcohol or
  caffeine from meals.
- If Apple Health also has State of Mind logs from other apps, and a finding there agrees or runs the other way, the
  card says so in one line. Logs Penchant wrote to Health are never read back as Health's.
- Insights reads the last 400 days of these records once each time it opens. Nothing is sent off the device. Only the
  Insights page shows these results. The coach, the weekly review, experiments, Ask, the Analyst and the letter never
  see them, and "Copy as text" leaves them out.
- With Mood on, an iPhone without Apple Health data still runs Insights on the journal alone. It says "Running on
  your journal alone", and lists under "Needs Apple Health" what it could not compare. With Mood off, nothing changes.
- With nothing to show yet, the section says it will fill once there are enough days of each record.

## Apple Health: State of Mind

State: shipped, behind the Mood switch; iPhone on iOS 18 or later.

"Write moods to Apple Health" sends each log to Health as a State of Mind. It is off by default and set per iPhone
and per account.

Rules:
- Offered only while Mood is on, when signed in, on an iPhone with iOS 18 or later. Never on a Mac.
- Turning it on asks Health for permission to write State of Mind only. If Health refuses, the switch stays off and a
  message says where to change it in the iPhone's Settings.
- Each log becomes one State of Mind. A "Right now" log becomes a momentary emotion at its time. A "Today overall" log
  becomes a daily mood on the day it describes. Health gets the log's pleasantness and the nearest of Apple's feeling
  labels. A word with no fair match sends only the pleasantness.
- Energy, strength, the exact word, tags, habits and the note never go to Health.
- While the app runs, it keeps the last 7 days of logs in step, whichever device made them: new and edited logs are
  written, and a log undone or changed to "can't say" is removed. A log deleted while the app was closed, or older
  than 7 days, keeps its Health entry.
- Turning it off asks "Remove from Health too?". Remove deletes only what Penchant wrote. Signing out leaves Health's
  copies in place.

## The coach

State: shipped. Shown in the coach's settings while Mood is on on this device, or while the share is already on.

"Share my mood and what drives it" lets the training coach see a summary of the person's mood. It is off by default
and set per account.

Rules:
- Turning it on first shows exactly what goes, and the person agrees.
- What goes, each time the person messages the coach or the coach acts on its own: for each of the last 14 days that
  holds a log, how many logs, the average pleasantness and energy, up to three of the most-picked feeling words, and
  the share of logs the app asked for.
- Never sent: times of logs, tags, linked entries, where the finger lifted, prompt odds, unanswered prompts or notes.
- It needs a verified email, like every feature that sends data to Claude.
- Because it is an account setting, it keeps sending with Mood off on this device. A device without Mood can still
  see the switch while it is on, and turn it off.
- Planned: a later version will add "what drives it" and will ask again before sending it.
- The coach does not ask for mood logs yet. A log can record that the coach asked, but nothing in the app does so.

## Privacy and where mood data goes

State: shipped.

Rules:
- Every log and unanswered prompt is end-to-end encrypted with the person's journal key. The server sees only the
  owner and the time.
- A log cannot be made without the journal key. The wheel says "Not saved" and why.
- Signed out, the wheel says "You are signed out" and saves nothing.
- Offline, logs save on the device and sync later. History rows show "Not yet synced". A delete made offline says it
  is queued.
- Export adds a moods file (each feeling in words, plus the note) and includes moods in its full data. Backup and
  restore carry moods, and restore keeps each log's links to its entry and habits.
- Deleting the account deletes moods.
- Mood data leaves the device only through: the person's own export or backup, Apple Health (if they turn it on), the
  coach's share (if they turn it on), and a Full debug bundle they choose to send.

## Planned: the next Insights model (stage 3)

State: plan, not built. Only test tools for it exist.

The plan is a single model of what affects what, across sleep, recovery, movement, training, eating, caffeine,
alcohol, each habit, mood, weight, load, place and urges. It would replace many of today's Insights cards.

Planned rules (subject to change):
- It will sit behind its own Preview switch, "New Insights model", off by default. With Mood on and that switch off,
  it would run in the background for comparison only. The page would not change.
- It will go on only after it finds enough planted links in made-up test data without showing too many false ones,
  and after it has been compared with today's cards on real data.
- Links would be graded: tested (confirmed by the person's own experiment), consistent (shown as a finding) or early
  ("still learning", with no size, never sent to the coach).
- Nothing is shown as a finding before 90 days of data. It starts learning at about 42 days. More kinds of data come
  in at 180 and 365 days.
- It will use unanswered prompts to allow for moods that went unrecorded.
- When it goes live, the coach's findings share, the weekly review and experiments will read it at the same time as
  the Insights page, so they never disagree.
- Kept as they are: habit after habit within minutes, the hours around a use, calendar events and places, triggers
  and day tags, urges at entries against check-ins, and long-term level changes.
- Mood is read as pleasantness and energy only. Feeling words would come in a later stage.
- Like today's Insights, it would run on the device and send nothing.
