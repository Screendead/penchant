# Mood option: touch where you are, then name it

Prototype: `proto-b.html` beside this file (open it in a browser; it fits a 360 x 740 phone and works at 320 wide).
Its check, `check-proto-b.mjs`, drives the prototype in headless Chrome at 360 x 740, 320 x 568 and 320 x 640 (dark,
reduced motion). It runs a full log by touch, the five-tap finer-word path, the keyboard path, "Can't say", a mixed
feeling and cancelling a drag. It asserts the stored record matches this spec, the tap counts, legible wheel labels
(11 px or more), no sideways overflow and no script errors. All 65 checks pass.

## The idea in two sentences

The wheel becomes a round field: left to right is unpleasant to pleasant, bottom to top is low to high energy, and
distance from the centre is how strong the feeling is, so one touch logs a feeling even when you have no word for it.
As your thumb moves, the nearest words from the wheel (plus the calm, tired and flat states the wheel lacks) float
above it; you can tap one to name the feeling more exactly, or leave it unnamed.

## Capture, step by step

From Today:

1. Tap **Log**. The fan opens.
2. Tap **Feeling**. The wheel sheet opens.
3. Touch the wheel where you are and let go. **That is a saved log.** While your thumb is down, the nearest word
   and a three-step strength mark float above it, and the four nearest words appear as buttons under the wheel.
   Dragging off the wheel's edge and letting go cancels.
4. Optional: tap one of the four words (or **No word for it**). If that word has finer words under it, they appear as
   a second row ("More exactly: Worried, Anxious"); one more tap swaps in the finer word.
5. The sheet closes itself 8 seconds after the last touch (the app's existing undo window), with **Undo** until then.
   **Done** closes it sooner.

Tap counts:

| Path | Taps |
| --- | --- |
| Feeling with no word, from Today | 3 |
| With a word | 4 |
| With a finer word | 5 |
| From a prompt notification | 2 (open, touch); 3 with a word |
| From the Watch | 2 (complication, touch); 3 with a word |

Other cases:

- **Mixed feelings.** After the first touch, **+ Mixed** lets a second touch add a second point, e.g. proud and
  anxious at once. That is one extra tap plus the touch. At most two points per log, each with up to two words.
- **Can't say.** A button at the top logs that you checked in but couldn't place it at all. It is one tap, and it is
  a different answer from "No word for it", which still has a place on the wheel.
- **Right now or today overall.** A two-way switch at the top, defaulting to "Right now". It matches Apple's
  momentary-emotion and daily-mood kinds; an evening prompt would open on "Today overall".
- **Typing.** A "type a word" box under the wheel places the point at that word's spot and names it in one go. This is
  the path for a keyboard or VoiceOver user who cannot drag. The wheel also takes arrow keys (Shift for bigger steps)
  and Return. The box hides once the log is saved, to give a small screen its room back.

The tap-to-save behaviour is what makes this "one touch". If you would rather have an explicit Save button, every count
above goes up by one.

## The words

The vocabulary holds 130 words in one versioned list:

- **Your wheel's words.** They are reworded so each reads after "I feel ___": Terror became Terrified, Rage became
  Furious, Horror became Horrified, Suffering became Hurting, Despair became Despairing.
  - Duplicates are merged: Satisfied and Dismayed each appeared twice, and Sadness was both a core and a middle word.
    Peaceful's second finer word (the duplicate Satisfied) becomes At ease.
  - Three words that read oddly as feelings are swapped: Illustrious for Confident, Zeal for Driven, Rapture for Rapt.
    Elation becomes Elated, Jubilation becomes Jubilant, Tenderness becomes Tender, Envy becomes Envious, Disgust
    becomes Disgusted, Shameful becomes Ashamed, Neglected stays.
  - Desire is dropped as a word. Passionate (one of Apple's labels) takes its place, with Infatuated and Attracted
    under it. Longing stays but loses its finer words: Attracted moved under Passionate, and Sentimental stands alone.
- **Added low-energy and neutral states.** Tired, sleepy, exhausted, drained, lethargic, bored, numb, flat,
  indifferent, calm, relaxed, serene, at ease and okay. The wheel has almost nothing in the bottom half of the field,
  where a habits app most needs words.
- **Habit-relevant states:** craving, restless, tense, stressed, overwhelmed.
- **The 23 feeling words the app already uses as entry triggers** (stressed, bored, low, lonely, ...). Entry triggers
  and mood logs then share one vocabulary, so the analysis can join them.
- **Every one of Apple's 38 State of Mind labels**, so writing to Health loses no word that Apple can hold.

The six core families no longer act as words. They show as faint labels around the rim (joy, surprise, fear, anger,
sadness, tired, calm, love) so the field reads as a wheel at a glance. The middle ring keeps its job: a middle word
opens its two finer words. That is how the wheel's three rings become granularity without three screens.

**Placements are placeholders.** The prototype's positions are my hand-set first guesses. The build would set each
word's spot from published valence and arousal ratings for English words, then let each person's own use move it (see
"What is new"). The ratings are Warriner, Kuperman and Brysbaert, 2013, *Behavior Research Methods*: 13,915 English
words, rated by about 1,800 people
([source](https://macsphere.mcmaster.ca/handle/11375/22965)).

**Fear and anger.** Both sit up and to the left: unpleasant and keyed up. Position alone barely separates them, which is
the known weakness of a two-axis grid. The word step is what separates them: touching that area offers Anxious, Tense,
Scared and Nervous or, a little further left, Angry, Frustrated and Agitated.

## On a 320 pt screen, the Watch and the Mac

**iPhone at 320 pt wide.** The wheel shrinks with the screen height: 336 pt on a tall phone, about 220 pt on a
320 x 568 screen. The prototype checks there's no sideways overflow and that the save bar stays on screen at 320 x 568.

- The words float above the point, never below, so the thumb never covers them. Near the top edge they overlap the
  controls above the wheel for as long as you're touching.
- The whole disc is the touch target. Precision barely matters, because the word step corrects the position.
- The word buttons wrap to two rows, with no word smaller than 13 pt.
- The wheel's own labels are sized from the drawn wheel, never under 11 pt.
- In the prototype, the word buttons are drawn 32 to 36 pt tall. In the app their touch areas would be 44 pt even
  where the drawn button is smaller.

**Watch.** The round field suits a watch screen.

1. Raise your wrist and tap the complication. That opens the wheel full screen.
2. Touch and let go: the log is saved. A light tap on the wrist confirms it.
3. Turning the Digital Crown steps through the four nearest words, and tapping one adds it.

That is 2 touches counting the complication, or 3 with a word.

The Watch holds no key, so it sends the log to the phone as a new kind of message on the existing path. The phone seals
and saves it. If the phone is out of reach, the message waits in the existing queue. A watch face complication cannot
hold the wheel itself, only the button that opens it.

**Mac.** The same sheet, which you click or drag with the mouse.

- Arrow keys move the point and Return saves.
- Typing jumps the point to a word: "anx" then Return gives Anxious.
- The menu bar's Log menu gains "Feeling…".

## What is stored for each log

A new collection, sealed from birth in the same file envelope as meals and weigh-ins.

- **Plaintext:** the owner id and the device's creation time, nothing else.
- **Sealed:** everything below, about 300 bytes per log (the prototype measured 296 for a one-word log). The rules
  would cap the sealed blob at 2 KiB.

| Field | What it holds |
| --- | --- |
| `v` | Record version (1). |
| `lexicon` | Version of the word list in force. A word moved in a later version never rewrites old logs. |
| `kind` | `moment` or `day`. |
| `at` | When the feeling was. Defaults to now; editable, like other entries. |
| `writtenAt` | When it was written. |
| `source` | `self` if you started it, `prompt` if a prompt asked. Self-started logs lean towards notable moments, so the model needs to know which is which. |
| `via` | `fan`, `notification`, `watch`, `mac`, `siri` or `typed`. |
| `points` | 0 to 2 points. Each holds: |
| ↳ `pleasant` | -1 to 1. |
| ↳ `energy` | -1 to 1. |
| ↳ `words` | 0 to 2 word ids. |
| ↳ `offered` | The 4 word ids that were offered, kept even when none was picked. Learning what a word means to you needs both what you picked and what you passed over. |
| ↳ `named` | `picked`, `unknown` ("No word for it") or `none` (left unnamed). |
| `unplaced` | True for "Can't say". There are then no points. |
| `nameMs` | Milliseconds from opening to naming, or empty. A cheap, private signal of how hard the feeling was to name. |

Strength is not stored. It is the point's distance from the centre, worked out when read.

Data-shape rules:

- Every content field is optional to the parser, and parsing never throws.
- An unknown word id from a newer build is kept as it is.
- Nothing existing changes shape, so no migrator is needed.

Like every collection, the new one must:

- join the owned-collections list on the device and the cleanup list on the server (a test checks they match);
- be handled by restore, which must re-seal it;
- be covered by export, "Start a new journal", account deletion and the guest sweep;
- have rules tests;
- have the same date-range index the other sealed collections use;
- reach production rules only through CI, with Firebase's docs cited in the PR.

### Writing to Apple Health (State of Mind)

I checked Apple's documentation today. A State of Mind sample holds:

- a kind (momentary emotion or daily mood);
- a valence from -1 to 1;
- labels from a fixed list of 38;
- associations (the "about what") from a fixed list of 18: work, family, health, fitness, money and so on.

How a log maps onto it:

- **Valence** comes from the log's `pleasant`. Both run -1 to 1, but in a round field a strong, energetic, pleasant
  feeling (top right of the rim) has a `pleasant` of only about 0.7. So the value written is `pleasant` divided by the
  wheel's half-width at that energy: the rim reaches 1 on both sides at any energy. A mixed log writes the average of
  its two points.
- **Labels:** 111 of the 130 words map to an Apple label, many words to one (Furious, Hostile and Hateful all become
  angry). The 19 with no fair match (craving, restless, focused, tender, nostalgic and others) are written with no
  label.
- **Associations:** this option asks for none, so none are written.
- **Lost in Health:** energy, strength, the second point's position and the exact word. Penchant keeps all of them in
  its own record.

The read-back loop: Penchant already reads Health's valence as an outcome. Without care, its own written samples would
come back as a second copy. The read must skip samples whose source is Penchant; the app already filters by its own
source when deleting what it wrote. Penchant's logs enter the analysis from its own sealed records, at full detail.
Entries made in Apple's own Mindfulness app still come in as valence-only readings. A source filter does not change the
list of types Penchant reads; asking for write access to State of Mind is a new permission prompt.

The Health side keeps to a plain number. The design ties no changing shape to the valence value, which keeps clear of
the Apple filing on that idea.

## How it shows afterwards

- **On Today's dial.** Each log is a small ink ring on the rim at its time, with a dot inside at the logged position: a
  wheel in miniature. It is ink only, because colour on the dial means habits. A "?" ring marks "Can't say". Tapping a
  mark shows "15:09 · Anxious, strong".
- **On Today's line.** "Felt: 09:10 calm · 15:09 anxious".
- **Feelings history.** Opened from Trends, or by tapping a mark:
  - The wheel as a map of the last 30 days: dots fading with age, with a toggle to shade them by time of day.
  - Two thin lines over weeks: how pleasant, and how much energy, as daily averages with a band for each day's spread.
  - The month's words, with a count of how many different ones you used and the same for last month. This shows,
    plainly, whether you are getting better at naming what you feel.
  - **Your words.** After about 20 uses of a word, the map shows where you put it against where it started. For
    example: "Your 'stressed' sits higher and less unpleasant than most people's, close to where others put
    'excited'."

## What the coach gets

The coach gets a new switch, **Share feelings**, off by default, separate from Share Health and Share habits, with
versioned wording.

- **Wording 1: daily summaries for 28 days.** For each day:
  - how pleasant and how energetic you felt on average;
  - how much it swung;
  - how many logs, and how many of them were prompted;
  - the three words you used most.
- **Wording 2: adds each log for the last 14 days.** Time, place on the wheel, words and strength.
- Once the joint analysis exists, also its findings that involve feelings, under the same rule as habit findings: only
  what the analysis supports.
- **Never sent:** naming time, the offered words, the "Can't say" and "No word" flags on individual logs. Their
  daily counts are in the summary.
- **The usual plumbing:** a new capability level, the server's input check and its fixture updated, and the function
  deployed before the app.

What this lets the coach say, as illustrations rather than findings:

- "You've logged tired-but-fine three mornings running after late sessions; today is an easy day."
- "Your low-energy, unpleasant evenings have been the ones that ended in a drink. Want to try a walk on the next one?"

## What it gives the joint analysis

This section lists what this option supplies. The model itself is a separate design.

| Variable | Grain | Timing |
| --- | --- | --- |
| Pleasantness, energy and strength of each point | Each log | The felt time, to the minute, on its own clock (irregular). |
| Words | Each log | Each word is a second, independent reading of the same moment: the word's own place on the wheel, learned per person. |
| Prompted or self-started | Each log | Used to weight the logs: prompted ones are a fair sample of your day, self-started ones are not. |
| Daily summaries: average pleasant, average energy, lowest point, swing (change between successive logs), number of logs, share named, share "no word", "Can't say" count | Day | Computed on the device from the logs. |
| Feeling before and after an event: the nearest log in the 3 hours before and after a habit use, a session, a meal, a calendar event's end, waking | Event-anchored | For both directions: feeling then use, use then feeling. |
| How finely you name feelings: how many different words you use for nearby spots, over a rolling 4 weeks | 4 weeks | A slow outcome in its own right. |
| Apple Mindfulness entries from other sources | Each sample | Pleasantness only; energy missing. |

What this gives that a 0-5 scale cannot:

1. **Tired is not sad.** On a 0-5 scale both are a 2. Here they differ on energy. Sleep, training and caffeine plausibly
   move energy more than pleasantness, so a single score would blur them together. That is a hypothesis each person's
   data would test, not a finding.
2. **Which bad feeling comes before a habit.** Keyed up and unpleasant (restless, tense) is a different state from
   flat and unpleasant (bored, low), and they call for different fixes. A single score cannot tell the analysis which
   one precedes your drinks.
3. **Feelings as a cause, not only an outcome.** Logs are timed to the minute and anchored around events. So the
   analysis can test feeling, then use, as well as use, then feeling, and the same for sessions and meals.
4. **Naming as an outcome.** Kashdan, Ferssizidis, Collins and Muraven (2010, *Psychological Science*) sampled
   underage social drinkers at random moments. Among those with intense negative feelings, the ones who named them
   more precisely drank less ([PubMed](https://pubmed.ncbi.nlm.nih.gov/20696854/)). Tracking your naming over months is
   therefore worth doing in a habits app. That it matters for you is a hypothesis.
5. **Mixed feelings** are recorded as mixed, not averaged into a 3.
6. **"I don't know"** is recorded and counted. A 0-5 scale forces a number.
7. **The Health export is direct.** Apple's valence uses the same -1 to 1 scale as the pleasant axis, after the
   rim adjustment described under Health.

## What is new, against what already exists

What is not new:

- **The interface's core is not new.** Yale's Mood Meter and the How We Feel app already ask you to pick an
  energy-by-pleasantness quadrant, then a word.
- **Others are old too:** the Russell Affect Grid (one touch on a two-axis grid, 1989), emotion wheels, and Apple's
  valence slider. Mood-to-activity correlations are common.

What I think is different. This is my inference; a patent attorney judges novelty.

- **Position and word are kept as two separate measurements, plus what was offered.** In How We Feel you choose a
  coloured region and then a word, and the word appears to be the stored entry. I could not confirm whether it also
  stores a position, so a patent attorney must check this. Here the person's own touch is the measurement, the word is a
  second reading of it, and the set of words offered is kept too. Together these let the app learn where each person
  really puts each word ("your 'stressed' is other people's 'excited'"), then read their words through that personal
  map. This is the strongest candidate here, and it only works if the joint model uses it.
- **Prompts that ask for only the half the model needs.** Because a log is one touch, a prompt can ask just "touch
  where you are" (2 seconds) when the model is short of timing data, or "which word fits?" at a known spot when it is
  short on what your words mean. That rationing of questions, driven by the model's own uncertainty, is the second
  candidate. It also belongs to the joint-model design.
- **Naming skill tracked as an outcome** inside the same analysis as habits, training and food.
- **The capture gesture itself:** the four nearest words floating above the thumb, saving on lift, finer words from
  the middle ring. This is a narrow claim at most.

Two facts, not opinions:

- **Penchant's repo is public**, and it already describes reading Apple's valence as an outcome. None of this design
  can go into the repo, an issue or a PR before a filing decision.
- The **US software-patent test** needs a concrete technical method. "Learn each person's word map from offered and
  picked words, and use it to read their logs" is closer to that than "find what affects mood".

## Risks and costs

**Build effort** (my estimates, for one engineer who knows the app):

| Piece | Days |
| --- | --- |
| Wheel, word list, sheet, undo, keyboard and VoiceOver | 3 |
| Storage: collection, rules and tests, restore, export, deletion, cleanup lists, index | 2 |
| Today mark and Feelings history | 3 |
| Watch | 2 |
| Mac (shares the wheel) | 0.5 |
| Health writing with the own-source filter, and its switch | 1.5 |
| Coach switch, wording, server checks | 2 |
| Prompts | 1 |
| Feeding the variables to the analysis (not the model itself) | 1.5 |
| **Total** | **About 16** |

A first cut of about 7 days covers capture on the phone, storage, the Today mark and the variables, and leaves out the
Watch, Health, the coach and the history page.

**Upkeep:**

- the word list and its versions;
- the per-person word maps (needs the joint model);
- the Apple label mapping, if Apple extends its list.

**How it could annoy:**

- **A blank wheel is abstract.** The first open needs one line of explanation, and the axis labels must stay legible.
- **Accidental logs from a stray touch.** The undo window and drag-off-to-cancel cover this; the Watch, where wrists
  brush things, is the riskiest.
- **Prompt fatigue,** on top of the existing three-a-day urge check-ins.
- **Words that feel wrong.** Some wheel words are florid. Showing only four at a time helps.

**How it could mislead:**

- **Self-started logs over-represent strong moments.** The analysis must weight by prompted versus self-started, or it
  will find effects that are only about when people choose to log.
- **Your own scale drifts.** Where "a bit low" sits can shift over months, so long-run trends in position are softer
  than they look. The words help anchor it.
- **Logging a feeling can change it.**
- **The coach could over-read thin data.** It must be held to what the analysis supports.

**Privacy:**

- Feelings are among the most sensitive things in the journal. All of it is sealed, and nothing leaves the device
  except under its own switch.
- Prompts say only "How are you right now?" and never name a feeling, a habit or an amount.

## Calls for you

1. **Where it lives in the Log fan.** Your round-27 rule is: one Log button in the app, plus the coach; the Watch,
   widgets, menu bar, Siri and notifications stay, as the same button on another device. A Feeling wedge in the Log
   button fits that rule, and so does answering a prompt notification.
   - The cost is space. The fan holds at most 8 wedges, and Workout, Weight and Food take 3. A Feeling wedge leaves 4
     for habits (or 3 plus More) unless the fan grows to 9.
   - Options: a wedge that takes a habit place; a ninth wedge; or the Log button's long-press.
   - **Recommendation:** the wedge, shown only once you turn feelings on, so nobody who doesn't use it loses a place.
2. **Write to Apple Health?**
   - **Recommendation:** yes, as a switch that is off by default, with Penchant's own samples skipped on read. It makes
     the logs useful outside Penchant and costs one permission prompt.
3. **Prompts.** Either ride on the existing three-a-day urge check-ins, alternating feeling and urge (one stream, no
   extra notifications), or add a separate feeling prompt.
   - **Recommendation:** ride on the check-ins, and let the analysis choose which question each check-in asks once it
     exists.
4. **No warning or crisis screen is built in.** A run of very unpleasant logs gets the same treatment as any other
   data. Say if you want one.

## Verdict

Best for someone who wants a feeling logged in two seconds, often without a word, and clean numbers for the analysis.
