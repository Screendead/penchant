# Insights

Insights tells the person what tends to go with each of their habits, from their own journal and, on iPhone, Apple
Health, Calendar, Reminders, places and photos. It works everything out on the device and sends none of it anywhere.
It only shows a pattern that is large enough to matter and unlikely to be chance among all the comparisons it made.
For every habit with nothing to show, it says why in one line. It never says that one thing causes another, and it is
not medical advice.

This file also covers the experiments that test a finding, the weekly review ("Last week") and Call it. Other areas
connect here: Train (its sessions are an outcome), Mood (a Preview section of this page), urges and check-ins, day
notes and entry triggers (their tags are compared), and Claude features (the weekly review in words).

States used below: **shipped**; **Preview** (behind a switch in Settings > Preview, off by default); **partly built**.

## Where Insights runs

Insights is a page in the app, reached from the app's navigation. Its full form runs on iPhone only, because Apple
Health keeps its data there. State: shipped.

Rules:
- On iPhone, Insights needs Apple Health values. Until Health is connected, the page explains in one card that it
  compares sleep, heart, activity, mindfulness, reminders and mood after days with each habit against days without
  it, and offers to connect.
- On a Mac, the page says to open the app on the iPhone. On a device with no Apple Health, it says Insights needs it.
- If Health cannot be read because the iPhone is locked, the page says so and offers "Try again". Any other read
  failure says to try again in a moment.
- If Health gives no sleep, heart or activity data at all, the page says so. It cannot tell an empty Health from
  access that was refused, so it tells the person where in system Settings to allow access.
- Exception (Preview, Mood): with Settings > Preview > Mood on, an iPhone with no Health values still gets a report
  from the journal's own comparisons. The page says it is running on the journal alone, and lists what needs Apple
  Health.

## Connecting the sources

Each source is asked for from its own card at the top of Insights, only when the person taps it. Each card says in
plain words what is read and that nothing is sent anywhere. State: shipped (iPhone).

Rules:
- **Apple Health**: one tap asks for read access to sleep (in bed, asleep, awake, core, deep, REM), heart rate,
  heart rate variability, resting heart rate, breathing rate, blood oxygen, sleeping wrist temperature, steps, active
  energy, workouts, mindful minutes, State of Mind and menstrual flow. Some types are read for Train only and never
  become Insights outcomes (cardio fitness, height, body fat, weight).
- When a new version of the app can read more Health types, an "Allow new Health data" card asks once for the new set.
  After that the person manages access in system Settings.
- Once Health is connected and has nothing new to ask, its card moves off the main page into the "What it costs"
  page.
- **Calendar**: full read access. The app reads only each timed event's start, end and number of people listed,
  never who, titles or places. It never writes to the calendar.
- **Reminders**: full read access. The app reads only each reminder's due time and completion time. It never changes
  reminders.
- **Places**: location access, asked first while in use, then upgraded to Always so visits are noted while the app is
  closed. The card says when access is only "While using". Places has no history from before it was turned on, so for
  the first four weeks the card says findings start after a few weeks of visits.
- **Photos** (offered only once Places is on): "Add history from your photos" reads each photo's time and location
  only, to find places from before Places was on. It shows progress while reading and a summary such as "12 places
  from 3,400 photos, back to March 2019". With limited photo access it reads only the shared photos and says so. The
  person can read photos again or remove the photo history. Photo history is read only on request and never
  watched.
- A refused source shows as "Off" with where to turn it on in system Settings. Coming back to the app after changing
  access in Settings is noticed without a restart.
- Calendar, Reminders, places and photos are never sent anywhere. The one exception is "Show on map" for a place,
  below.

## What Insights reads and when a day starts

Insights reads the whole journal and all of Health back to the habit's first entry, every time the page opens. State:
shipped.

Rules:
- The span is from the first entry of any habit up to today. Each habit is judged only over its own span, from its
  first entry to its last. Days before the person started logging a habit are not counted as days without it.
- "The day after" means the night that follows for sleep and night measures, and the next calendar day for daily
  measures. Today is never compared, because it is not over. Last night counts, because it is whole.
- For amounts, times of last use, heavy days and "the night before", an entry before 05:00 belongs to the evening
  before. So a drink at 01:00 counts towards the night it ended.
- An entry the person caught up on later (its time was a guess) counts in day totals but not where times of day are
  compared. A footnote on the drill-in pages says how many.
- A locked entry still counts by its habit, amount and time. Its tags do not count, so for triggers it reads as
  untagged.
- An archived habit gets no findings or refusals, but its use is still allowed for when other habits are judged.
- Workout minutes and mindful minutes count a day with no session as 0. Such a measure is left out if no day ever
  reaches its smallest change worth showing.
- Mood from State of Mind counts only from 14 days with a log. A day's mood is the average of its daily-mood logs,
  else its momentary emotions. Mood logs that this app wrote to Health are left out, so they never count twice.
- Reminders give two daily measures: reminders completed that day, and reminders due that day but not done by its
  end. Each counts from its first day above zero, and only with 14 such days.
- Train gives one daily measure: the share of planned sessions skipped or cut short. It counts only with 14 days that
  have a logged session.
- Menstrual flow is read only as which days had flow, never the amount. It is never an outcome. From it the app works
  out each day's cycle phase, but only in whole cycles of 24 to 38 days.

## Opening the page

The page shows the last result at once and works out a fresh one in the background. State: shipped.

Rules:
- The last worked-out report is kept encrypted on the device. At the next cold open it shows straight away, with the
  line "Updating with anything new in your journal and Apple Health." A report made from the journal alone is not
  kept.
- The daily comparisons show first. While heart-rate readings around uses are still being read, a line says so, and
  the hours-after findings join when they are ready.
- Under the source cards, a line gives the span: "From <first day> to today".
- Last night's check shows while the rest is still loading.
- If the journal or the habit list cannot be loaded, the page says so and offers to retry.
- The page ends with a note: worked out on this device, sent nowhere, patterns not causes, not medical advice.

## Last night against your usual

At the top of the findings, the person sees last night's sleeping heart rate, HRV and time asleep against their own
recent nights, and what they logged yesterday. State: shipped (iPhone, needs Health).

Rules:
- "Usual" is the 28 nights before last night. A measure shows only when last night has a value and at least 14 of
  those nights do.
- Each row gives last night's value, the usual (a range from the 10th to the 90th percentile, or one number when the
  range rounds to one) and whether last night was above, below or in the usual range.
- "Yesterday" lists each unarchived habit logged yesterday with its total and the time of the last entry, using the
  05:00 rule. Or it says "Nothing logged yesterday".

## How a finding is judged

Every comparison on the page is judged in the same way. Most of it is invisible to the person except as the wording
of a card or a refusal. State: shipped.

Rules:
- **Fair comparison.** A habit's effect is measured with the other habits, a trend over time and month-to-month
  changes held fixed. So a habit that only rides along with another habit, or with a season, gets no credit. Where it
  can, the comparison also holds fixed the cycle phase and the length of day. The card then says "compared within the
  same phase of your cycle" or "compared at the same length of day".
- **Enough days.** A with-and-without comparison needs 21 usable days, at least 7 with the habit and 7 without. Until
  then, "What it costs" says "Not enough to say yet: each habit needs 21 days with both your journal and Apple
  Health. You have N."
- **Clear of noise.** The difference must be clear at 95%. It must still be clear when the days are reshuffled in
  week-long blocks, and when neighbouring days that resemble each other are allowed for.
- **Not chance among many.** All comparisons on the page form one family: every habit against every measure, by
  use, amount, time and lines, plus every other kind of card below. Only findings that pass a false-discovery
  control are shown, so about one shown finding in ten at most could be chance. Others are refused as "could be
  chance, one of many comparisons".
- **Large enough to matter.** Each measure has a smallest change worth showing, taken from published research where
  one exists. It is raised to half the person's own night-to-night swing where that is larger. Examples: 21 min of
  sleep, 20 min awake, 5 bpm resting heart rate, 500 steps, 15 min of workouts, 13 min of mindfulness, one reminder a
  day, a quarter of Train sessions. A finding under it is refused as "too small to matter, under <floor>". The card
  for a finding over it carries one line on what a change of that size has been shown to go with, and names the
  study.
- **Mood in words.** Mood findings and refusals never use numbers. They say "slightly", "noticeably" or "much" more or
  less pleasant, and use Health's own labels for levels.
- **Habits that move together.** A habit used on nearly the same days as another is refused: "Used together with
  <habit>, so the two can't be told apart".
- **Uneven logging.** A habit logged far more at some times than others is refused, because a change in logging
  could pass for an effect.
- **One day.** An amount or time finding that rests on one unusual day is refused.
- Cards say "went with" or "averages", never "caused".

## What it costs

This section shows what follows each habit in sleep, heart, activity, mindfulness, reminders, mood and Train: the
strongest two cards on the page, then "More on what it costs" with a count of the rest. State: shipped.

Rules:
- **With and without.** "On nights after Coffee, your deep sleep averages 18 min less." Each card gives the size, a
  range, and how many days it rests on ("From 64 days, 22 of them with Coffee").
- **More of it.** Among days with the habit, the effect of each extra amount: "On days with 1 more drink logged for
  Wine, your time asleep that night averages 9 min less."
- **Later last use.** Among days with the habit, the effect of each hour later the last use comes. The day's amount is
  held fixed. Refused when the last use comes at nearly the same time each day, or later only because more was had.
- **A line in the amount** ("From 3 drinks a day: ...") and **a cut-off time** ("Last use at 15:00 or later: ...").
  The app looks for the line at a few places and judges it as if it had tested them all, so picking the best line
  gives no free findings. The difference is between the two sides. It does not claim that nothing changes under the
  line.
- **At the same bedtime.** For minutes of sleep, an amount or time finding also says how much is left at the same
  bedtime, or that it can't be told apart from bedtime.
- **Hours after a use.** Heart rate and HRV in four windows after a use (the first half hour, half an hour to an hour,
  one to two hours, two to four hours). Each is set against the hour before and against the same time after waking
  on a nearby day without the habit. Rules: the last 120 uses of each habit in the past year; the control day within
  7 days, with waking within 2 hours of the same clock time; uses left out near sleep or waking, with another habit
  or the same habit within 4 hours, or with a walk. Needs 10 days of uses and 10 of controls. If no night is recorded
  (the Watch was charging), waking is estimated from the morning's first sustained steps, and the card says so. A
  note warns that uses timed by how the person feels (coffee when tired) can show a change that would have come
  anyway. The smallest heart-rate change shown is 2 bpm.
- **Recovery after heavy days.** For sleep, HRV and resting heart rate: the three nights after a heavy day against
  ordinary nights. A heavy day is one at or over the habit's upper quartile of days with it, and over its median.
  The first night must be clear on its own. Each later night is "still off" only when clear, and "back" only when
  shown to be within the smallest change; an unclear night is never called recovered. When the same habit has an
  amount-line finding, the two show on one card.
- **What else changed.** On the drill-in only: a measure that moved to a new level and stayed there, as after an
  illness or a new routine ("From 12 March, your resting heart rate averaged 4 bpm higher than before"). It names any
  habit whose daily amount changed by half or more at the same time, saying the two can't be told apart. Habits are
  judged with these changes allowed for.
- **Not enough to say.** The drill-in lists, by name, each habit with no finding and the one reason that says most:
  too small to matter, then used with another habit, then could be chance, then logged unevenly, then resting on one
  day, then within the noise, then steady amount or time, then too few days.
- With no cards: "Nothing clear yet. No habit has a difference that stands out from your usual days yet."

## How cutting down is going

When a habit's logged amount falls and stays lower, this section shows what moved with it. State: shipped.

Rules:
- A fall is found from the habit's entries alone, never from a measure. The level since must be at least a quarter
  under the baseline, and so must the latest 14 days. The weekly totals must be clearly lower. The baseline is up to
  91 days before the fall (at least 28), and at least 28 days must have passed since.
- The card says "Your logged amount of Coffee fell from about 4 drinks a day to 1.5". It then shows each measure since
  the fall against before (sleep, heart, activity), allowing for any drift that was already under way.
- A habit that fell within 14 days of another habit's fall is refused, since the two can't be told apart.
- **A habit that rose around then.** Another habit whose daily amount rose by a quarter or more, its rise placed
  within 14 days of the fall, shows on the same card ("Around the same time, your logged amount of Vape rose ...").
  Rules: it needs 7 days with entries since the fall. It is refused if it was already rising before, or rose at the
  same time of year the year before. The card never says one habit took the other's place.
- A fall with nothing clear since stays a single row with the reason.
- Until there is a fall: "Nothing to show yet. When a habit stays lower for a few weeks, this will show what moved
  with it."

## What sets it off

This section shows what tends to come before each habit. State: shipped.

Rules:
- **Before a use.** The night before a day with the habit (time asleep, HRV, resting heart rate): whether the habit
  was used that day, how much, and how early. Yesterday's use of every habit, the measure's previous value and the
  weekend are held fixed. On iPhone with heart-rate readings: heart rate in the hour before a use, against the same
  hour after waking on a control day.
- **One habit after another.** "Coffee and Cigarettes tend to come together: you log Cigarettes in the 15 minutes
  after Coffee 62% of the time. Your usual timing of each would give 18%." The pair must beat chance measured four
  ways: the same clock times on other days, the same day a while before and after, and the same time after waking.
  It needs a difference of at least 10 points. Where each habit follows the other, only the stronger way shows.
- **After calendar events.** Whether a habit is logged in the hour after an event ends more or less often than at the
  same clock time on a nearby day with no event. Rules: events under 15 minutes are left out. Events under 10 minutes
  apart join into one block. The control day is within 14 days and of the same kind (weekday or weekend), with no
  event in the 2 hours before. Needs 14 days. Needs a difference of 10 points.
- **Busy days.** Whether a habit is used on more of the days with more time in meetings, more events, back-to-back
  runs, events of 5 or more people, or events over 45 minutes. Each feature counts only once it has 14 days above
  zero. Weekend, trend, month and the day before's use are held fixed. Needs a difference of 10 points.
- **At a place.** Whether a habit is logged at a place more than the time spent there would give: "On days you spend
  time at Place 1, you log 62% of your waking Coffee there". Rules: the 5 places with the most waking time; waking
  hours 07:00 to 23:00; days that have an entry and at least an hour both at the place and elsewhere; 14 such days;
  a difference of 10 points. Places found only from photos never count here, because the time outside them is
  unknown.
- **Entry triggers.** Per habit, the amount on entries tagged with a trigger against its other tagged entries.
  Untagged entries say nothing and are left out, and the card says how many were tagged. A trigger counts under its
  full path, its top-level area, or its own words. Needs a difference of 20%.
- **Day tags.** Per habit, the day total on days whose day note holds a tag against its other tagged days. Untagged
  days are left out. A tagged day with no entry counts as 0. The usual total for that weekday, trend, month and the
  day before are held fixed. Needs 7 days each side and a difference of 20%. When a day tag and an entry trigger name
  the same thing and point the same way, one card says both ("By day and by entry").
- **Urge at entries against check-ins.** The urge noted at a habit's entries against the urge at random check-ins,
  on days with both. A check-in's 0 counts as 1, the lowest an entry can say. Needs 14 days. Needs a difference of
  one step on the 1 to 5 scale. The card says entries are moments the person chose, and check-ins come at random.
- **Habits with nothing here.** A row with a count opens a page giving each unarchived habit with no card here one
  reason: the most telling refused comparison, or that there is nothing to compare it with yet, or no entries.
- Until there is a card: "Nothing to show yet. This will show what tends to come before each habit, such as a short
  night, another habit or a trigger you tag."
- Calendar measures never become outcomes. So nothing ever compares meetings after a use.
- There is no "after sunset" comparison. At a fixed clock hour, an evening habit would look tied to darkness through
  winter alone.

## Places

The person's places are found from their visits, numbered "Place 1", "Place 2" and so on, and named by the person.
State: shipped (iPhone).

Rules:
- Visits within 150 m of each other are one place. Visits less certain than 200 m are left out.
- Places and stays are kept encrypted on the device. A visit noted while the journal key is not loaded is kept only
  until the app closes.
- The Places card lists the places the app judges, then the 5 others with the most time. Tapping one opens a sheet
  where the person names it (up to 40 characters). The sheet shows when they were there: visits and dates, whether
  they are there now, and, from 4 finished visits, their usual days and hours.
- If photo access was already given, the sheet shows up to 12 photos taken at that place during its stays. It never
  asks for photo access itself.
- "Show on map" sends the place's location to Apple's map service to draw a picture, only on that tap. The sheet says
  so first. This is the only time a place's location leaves the device. There is no address lookup.
- Photo history: two or more photos within 150 m on one day, at most 90 minutes apart and spanning 15 minutes or
  more, make a stay. A lone photo gives nothing. Photo stays join existing places without moving them. Removing photo
  history removes those stays and any places that only photos gave.

## Daylight

Length of day is allowed for without any permission or network. State: shipped.

Rules:
- The rough location is the place with the most time, else the city of the device's time zone. Travel is ignored.
- Day length counts as a fixed condition only when it does not make the comparison too unsure. It seldom joins,
  because month-to-month terms already cover most of it.

## Experiments

From a finding, the person can run a randomised test of it on their own days: a rule on about half the days, picked
at random, and "as usual" on the rest. State: shipped (iPhone only).

Rules:
- **Kinds of rule.** "None" (none of the habit from 18:00), for a with-and-without finding. "Cut-off" (none after a
  time: the finding's cut-off, else the usual last use rounded to the hour), for a time finding. "Less" (at most half
  a usual day's total, rounded to whole amounts where all amounts are whole), for an amount finding. A daily habit can
  take a cut-off or "less". A rule is always a limit, never "have it".
- **What can be tested.** Only findings the page shows, about sleep, heart or activity measured in numbers, read the
  next day or later. Not same-day or hours-after findings, mood, or a finding shown with its recovery. The rule must
  have changed some of the last 28 days and the last 90. The habit must be on at least 7 of the last 90 days. The
  measure needs 14 values in the last 90 days. One experiment runs at a time. The journal key must be on the phone.
- **Why not.** A finding card that cannot be tested says why in one muted line ("Can't be tested: it's about the same
  day"). A finding that can be tested offers "Test this for 6 weeks" on its headline.
- **Suggestion.** While no experiment runs, the top of Insights may suggest one: "An experiment to try: No Coffee after
  14:00 on 21 of the next 42 days". It says what the journal shows and what to expect, already allowing for chance in
  how the finding was picked, the days the rule changes, and test days not kept. It is suggested only if the plan has
  at least a 30% chance of a clear answer within 16 weeks. It picks the shortest length that reaches 70% within 8
  weeks, else the shortest that reaches 30%. "Not now" puts that idea off for 30 days.
- With no suggestion, one line says why: no key, an experiment running, no findings, the reason they all share, an
  idea put off and when it returns, too few recent values, or the strongest lead and the weeks it would need. A small
  line counts the findings shown and how many could be tested.
- **Planning.** The person picks 2, 4, 6, 8, 12 or 16 weeks (6 by default). Each length shows the likely range and how
  often it would tell the expected difference from none. Every week has 3 or 4 rule days, so weekends land on both
  sides. The experiment starts tomorrow.
- **Daily.** Today shows the day's rule, or "As usual today", and shades the Day Dial from the rule's time on rule
  days.
- **Notification** (optional, asked for only when turned on). It says "Experiment, day 9 of 42" and the kind of day,
  never the habit, an amount or the person's own time. By default it comes half an hour before the rule's time (between
  07:00 and 17:30), or at 07:00 for "less".
- **Result.** Once the last measure is in, "Your experiment" compares the measure after rule days with after
  as-usual days, with a 96% range. A rule day the journal shows was broken is reported as missed but still counts as a
  rule day.
- **Run on.** An unclear result offers "Run it 4 more weeks", at most twice. Each run-on is judged more strictly, and
  the result says how strictly, so running on can't make chance look like a result.
- **Stop.** Stopping removes the plan and its notifications, with no result.
- The plan is kept encrypted on the iPhone only. Results are worked out again from Health and the journal each time.

## Copy as text

The person can copy the whole page as plain text for a note or message. State: shipped.

Rules:
- It copies last night's rows, yesterday's line, every card with its range and basis, the refusals, the level
  changes, cutting down, what sets it off, and the closing note.
- This tap is the only way Insights findings leave the app.

## Mood, food, training and urges

With Settings > Preview > Mood on, Insights adds a section comparing each habit with mood, meals, training, weight,
urges and check-ins. State: Preview (Mood).

Rules:
- It is judged as its own family, apart from the rest of the page. Turning it on never adds or removes a finding
  elsewhere.
- Each card says what goes together, never why. Urges and check-ins only ever explain a habit. They are never an
  outcome and never counted.
- It lists what isn't shown and why, and, without Health, what needs Apple Health.
- Detail is in the Mood area.

## Last week

The weekly review shows the last whole Monday-to-Sunday week, reached from a row at the foot of Insights. State:
shipped.

Rules:
- **Totals.** Each habit's total for the week and its usual: the average of the four weeks before, counting only weeks
  the habit existed. A habit new in the last four weeks says so. Each total also gives the number of entries.
- **Busiest hours.** The three hours of the day with the most entries.
- **Most common triggers.** The five most-used triggers from the app's own list.
- **What the journal found.** Findings new this week, findings no longer clear ("It held a week earlier; with last
  week's days it no longer does"), how many still hold, and "Still collecting": habits with too few days yet.
  Findings need Apple Health. On a Mac this part says to open the app on the iPhone.
- **In words** (optional, off by default, a Claude feature). After a disclosure, the week's figures are sent to be
  written as a short paragraph, with habits renamed Habit A, Habit B. The page says it was written by Claude from the
  figures below. Detail is in the Claude features area.
- Foot: "A total is what you logged, not a score."

## Call it

On the weekly review, the person guesses this week's total for each habit and for Train sessions, and later sees how
well they guess. State: Preview (Settings > Preview > Call it).

Rules:
- A call is for the Monday-to-Sunday week that holds today. It can be made or changed only on that Monday, until
  midnight, and then it locks.
- For each item the person sets a best guess and a range they are fairly sure of. Each starts at the median of the
  last 8 finished weeks, with the middle half of those weeks as the range. Any item can be skipped.
- Training sessions count the plan's sessions done, not snacks, by the day each was planned for. Habit totals count
  as the weekly review counts them.
- Finished weeks, up to 26 back, are scored against their totals. A chart shows each range, the guess, and the week's
  real total, filled when it fell inside.
- From 4 scored weeks the person sees whether they guess steadily low or high ("You guess Wine about 3 drinks low; low
  in 5 weeks of 7") and how often their ranges held, against "a well-judged range holds about half". Before 4 weeks
  it says how many are scored. With no clear lean: "No steady lean yet".
- Calls are encrypted with the journal key and kept on the device only. Without the key loaded, calls can't be read or
  made. They are not yet in backup, restore or export.

## Your year

From 1 December to 15 January, a row at the foot of Insights opens a year in review. State: shipped.

Rules:
- It is a run of cards, each a dial of the year: a cover with every habit, a card per habit logged on enough days
  (with its busiest and quietest month), Training sessions done, and weigh-ins, each only when there is enough to
  draw.
- A journal begun during the year says "Since <day>". Nothing is stored or sent.

## Calendar suggestion when tagging

Outside Insights, Calendar also suggests a trigger. State: shipped.

Rules:
- When the person tags what was going on for an entry, and an event of 15 minutes or more ended in the hour before
  it, "Meeting" is offered first under "Suggested from your calendar". It is never picked until tapped.
- On iPhone this needs Calendar access already given on Insights. On a Mac, where there is no Insights, it needs
  Settings > "Suggest tags from Calendar" (per device, off by default). Turning it on asks for access.

## What leaves the device

Rules:
- Nothing read from Health, Calendar, Reminders, places or photos, and no finding, is sent to the app's servers,
  analytics or crash reports.
- The exceptions, each only on the person's own action or switch: Copy as text; Show on map (a place's location, to
  Apple); the weekly review in words (renamed figures, while on); Train's coach shares (Train area); and a full debug
  bundle the person chooses to send (Diagnostics area).
- Kept on the device, encrypted with the journal key: the last report, places and stays, the experiment plan, calls,
  and the Health values kept so the next open reads only what changed. The Health copy can be dropped and read again
  at any time.
