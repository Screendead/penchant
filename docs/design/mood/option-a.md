# Mood, option A: the dial you already know

Kept here only; nothing about this design goes in the public repo. Prototype: `proto-a.html` in this folder.
Open it in Safari or Chrome. The "Marks" button at the top switches the rim marks between ink and family tint.

## The idea in two sentences

How you feel is logged on a dial built like Today's Day Dial: press one of seven feeling families and drag
outward for how strong it is, then optionally tap its words as they bloom around the ring. Each log lands as a
petal on the Day Dial's rim at that minute, beside the habits and meals it will be tested against.

## What is captured

**Seven families, not six.** The reference wheel has no low-energy or neutral states. In a habits app those are
likely to matter most: bored, tired and numb plausibly come before a lot of snacking, scrolling and drinking
(my inference; the model would test it). I added
a seventh family and one missing word:

- **Still**, holding four words, each with two finer words:
  - Calm: Relaxed, Settled
  - Tired: Sleepy, Drained
  - Bored: Listless, Restless
  - Numb: Empty, Detached
- **Stressed**, added under Fear, with Overwhelmed and Under pressure. It is the first of the app's existing
  feeling tags, and the wheel has no home for it.
- Everything else follows the reference tree: 6 families, 34 middle words and 68 finer words. With the
  additions, that is 7 families, 39 middle words and 78 finer words.

**The ring's layout carries meaning.** Clockwise from the top: Surprise, Joy, Love, Still, Sadness, Fear,
Anger. Pleasant feelings sit on the right and unpleasant ones on the left. Activated feelings sit at the top and
low ones at the bottom. So where you press already says something about pleasantness and energy before any word
is chosen.

**Each word has a stable id.** Ids follow the word's path, such as `joy/proud/triumphant`, and the vocabulary has
a version number. The reference repeats some words in more than one place:

- "Dismayed" appears under both Disappointed and Stunned.
- "Satisfied" appears under both Content and Peaceful.
- "Sadness" is both a family and a middle word.

Path ids keep each of these distinct. Display words can be renamed later without touching stored data. "Sadness"
as a middle word is already shown as "Sad".

**One vocabulary, not two.** The habit entry sheet already has a "Feeling" area with 23 tags, such as stressed,
bored and lonely. Twenty map exactly onto the wheel. Three are near-fits: hopeless becomes Powerless, embarrassed
becomes Mortified, and nostalgic becomes Sentimental. Examples:

| Tag | Wheel path |
|---|---|
| anxious | fear/nervous/anxious |
| low | sadness/sad |
| restless | still/bored/restless |
| embarrassed | fear/horror/mortified |
| nostalgic | love/longing/sentimental |

The rest map the same way. My recommendation: the entry sheet's Feeling area becomes the same dial in a
compact form, and old tags are read as their wheel ids. One vocabulary then spans "how I feel" and "how I felt
when I used". This is a call for you; see the calls at the end.

## The capture flow

**Opening it.** One gesture: press the Log button and drag onto a new Mood wedge, then release. That is how the
fan already works for habits. Alternatively, tap Log and then tap Mood, which is two taps.

**Fast path: about 3 seconds (my estimate; the prototype's end screen times your own run).**

1. Open Mood: 1 gesture.
2. Press a family and drag outward: 1 gesture. The further you drag, the stronger. The ring is cut into five
   bands, and a light haptic tick marks each band you cross. The hub shows "3/5" as you go.
3. Save: 1 tap.

That is 3 touches in all. A tap with no drag also counts: it picks the family and stores *no* strength. It does
not store a made-up 3.

**Exact path: 5 touches, about 5 to 7 seconds (estimate).**

1. Open Mood.
2. Drag a family. The ring of families shrinks inward, and the family's middle words bloom around it, centred on
   the family you pressed.
3. Tap a middle word, such as Proud. The band re-blooms with its two finer words: Triumphant and Illustrious.
   The middle word stays as a choice, so you can stop there, and a "‹ Joy" sector takes you back.
4. Tap a finer word.
5. Save.

**Mixed feelings: up to two in one log.**

- After the first feeling, the ring is still there. Press a second family, such as Fear while Proud, and it
  becomes a second chip with its own strength and words. That adds 1 to 3 touches; there is no restart.
- Each chip can be tapped to make it active, or removed with ×.
- A third family replaces whichever chip is active. Two is the cap: a third rarely adds signal and makes the
  screen harder to read.

**Strength without dragging.** A row of 1 to 5 buttons sits under the dial. It is needed for the Mac pointer,
VoiceOver, Switch Control and anyone who just prefers to tap. It always shows the active feeling's strength, so
a drag and a tap set the same value.

**Checked in the prototype.** I drove it with scripted pointer input and checked the record it stored:

| Path | Touches | Stored |
|---|---|---|
| Fast, run | 3 | `still` at strength 2 |
| Full, two feelings, run | 8 | `fear/stressed/under-pressure` at 5 and `still/tired/drained` with no strength |
| Full, one feeling | 5, counted from the flow, not run alone | |

Scripted runs say nothing about human speed; nobody has timed a real thumb yet.

Every one of the 7 families, 39 middle words and 78 finer words was reachable by a tap at 320 pt wide, and every
label fitted inside its sector. The real press-and-drag gestures were checked by hand at 360 pt wide.

## Small screens, the Watch and the Mac

**At 320 by 568 pt (iPhone SE), measured:**

- The dial is 304 pt across and sits between the chips and the strength row, in the lower two-thirds of the
  screen.
- Family targets are 45 pt deep. Word targets are 72 pt deep; in Joy's eight words, the tightest case, each is
  87 pt wide at mid-depth and about 59 pt at its inner edge.
- Long words are shrunk to fit and never truncated. The smallest are Compassionate at 9.5 pt when it lands at
  3 or 9 o'clock, and Disappointed at 10.5 pt. In the real build, rename about five display words ("Compassionate"
  to "Kind", "Illustrious" to "Glorious") or turn the bloom so long words avoid the sides.
- Thumb reach: the strength row and Save are at the bottom. The top of the dial is the stretch. The brief asked
  for a thumb-reachable arc; the prototype blooms a full ring centred on the family pressed, and does **not**
  show thumb-side placement. In the real build, the bloom would start on the thumb's side and put each person's
  most-used words in the lower half after a couple of weeks. That is design intent, untested.

**On the Watch:**

- The families ring fills the face. Tap a family, turn the Digital Crown for strength, and confirm: 2 taps plus
  a crown turn. A crown-scrolled list of the family's words is optional.
- The Watch holds no key, so a mood travels the way habit logs do today. A new message kind goes into the
  phone's log queue, and the phone seals and saves it. Until the phone is reached, it shows as pending.
- A complication can open straight into the dial. It cannot hold the dial itself.

**On the Mac:**

- The same dial opens from the Log menu, the menu-bar helper and a keyboard shortcut.
- Keys: 1 to 7 picks a family, the up and down arrows set strength, typing jumps to a word ("anx" finds Anxious),
  and Return saves. The scroll wheel over a family also sets strength.
- The Mac has no Insights today, so mood logged there is stored and shown, but analysed only on the phone until
  the Mac gets the engine.

## What is stored per log

A new collection of mood logs, sealed whole like meals and weigh-ins. The server sees only the owner and the
time the record was created. Everything below is inside the seal:

| Field | Content |
|---|---|
| when | The time felt, local with offset. It can be earlier than the created time if backdated: "this morning", "an hour ago". |
| vocabulary | Version number. |
| feelings | One or two, each with a word id (the deepest level chosen) and a strength of 1 to 5 or empty. |
| how it was opened | Fan, Watch, Mac, Siri, a prompt, or the habit entry sheet. |
| prompted | Whether the app asked or the person chose to log. **This is the most important field for analysis; see below.** |
| note | Optional, up to 500 characters. |
| linked entry | Optional, when logged from a habit entry. |

Size is about 1 KB sealed without a note and about 2 KB with the longest note; I propose the rules cap it at 4 KB.

**Not stored, worked out on the device each time:** pleasantness and energy, from a versioned word table; whether
the log is mixed; how deep the word went. The prototype's end screen shows both the stored record and these
derived values.

**Data-shape rules this obeys:**

- It is a new collection, so no existing document changes and no migrator is needed.
- Every field except the time and one feeling is optional, and the parser never throws.
- A new collection carries the full checklist:
  - the ownership lists on device and server, kept matching;
  - restore, re-sealing and renaming ids;
  - export, "Start a new journal", account deletion and the guest sweep;
  - rules and rules tests, plus an index entry if it is ever queried by time;
  - production rules only through CI on merge, with the Firebase docs cited in the PR.

## How it appears afterwards

**On Today's dial:** a petal on the outside of the rim at the minute logged.

- Its length shows strength.
- Filled means pleasant and hollow means unpleasant.
- Two feelings in one log are two petals side by side.

Petals differ in form from habit beads (filled circles inside) and meals (dots on the rim). Tapping one shows
the words. The prototype's end screen draws this on a mock Day Dial.

**A mood history view.** It opens from a mood tile on Today or from Trends:

- a strip per day of the petals;
- a week of pleasantness and energy as a band;
- the words you used most this month;
- one line about your range of words: "You named 14 different feelings this month, up from 9".

**Colour is a call for you.** The brief said "in that family's colour". Penchant's design rule is that colour on
the dial means habits and nothing else. The natural emotion colours collide with the five habit colours: anger is
red, joy is amber, sadness is blue and fear is purple. My default is ink petals. The prototype's toggle shows a
muted tint per family, chosen to stay clear of the habit colours, so you can judge it.

**Dark mode and the decorated themes.** Ink petals become paper petals on the dark ground. The decorated themes
(Terminal, Lava, Neon and the others) would draw petals in their own chrome ink. I have not checked how each one
draws meal dots today.

## How it feeds the coach

A new switch, **"Share how I feel"**, is off by default. Its wording is versioned like the Health switch's, in
two levels:

- **Level 1:** each day for 28 days: number of logs, average pleasantness and energy, the top two families, and
  how many different words were used.
- **Level 2:** each log for 14 days: time, word, strength, and whether it was prompted.

Notes are never sent at either level.

**What this needs:**

- One new capability flag. Nine of the twelve slots are used, so three remain.
- A server check on the new fields, and a test fixture update.
- The function deployed before the app, as with every coach change.

**What the coach can do with it** includes "your sessions done while Drained score lower on enjoyment", or
moving a hard session off a run of bad evenings. Under the unified model it may only claim links the model
supports, a rule that belongs with the model rather than this option.

**Not in version 1: writing to Apple's State of Mind.** Penchant already reads State of Mind as a mood outcome,
so writing its own logs there would count each one twice. A later "Also save to Apple Health" switch could pair
the write with a read that skips Penchant's own samples. The app already filters by its own source when deleting
from Health; the read would need the same filter, which I have not checked is straightforward.

## What it gives the unified model

**A correction to the brief first.** The app does already test some things in the other direction: last night's
sleep and heart-rate variability against the next day's habit use, heart rate in the hour before a use, and
calendar, places and habits against later habits. What is really missing:

- every source other than Health and habits: food, training, weight, spend, urges, and mood itself;
- one joint model rather than about 18 separate comparisons;
- searching over time lags instead of fixing one per comparison;
- running without Health at all.

**This option supplies these variables:**

| Grain | Variables |
|---|---|
| Each log, timed to the minute | Family, as one of seven (a family-mix vector when two feelings are logged); pleasantness and energy from the word table; strength; mixed or not; word depth; prompted or not |
| Each day | Average and lowest pleasantness and energy; variability (how much mood swings from one log to the next); share of mixed logs; number of distinct words, which is a measure of emotional granularity; time of the first low log |
| Time of day | The petal sits on the same 24-hour clock as habit uses, meals, sessions and sleep. Mood therefore lines up with events within minutes (the hour before a drink, two hours after a session) and with nights (the evening before, the morning after) without resampling. |

**What this makes possible that a 0 to 5 scale cannot:**

- **Different feelings, different routes.** Bored and Anxious might both be "2 out of 5", but they lead to
  different habits. Boredom before snacking and anxiety before a drink are different findings with different
  remedies. A single number merges them.
- **Mood as cause, not only outcome.** Momentary logs before a use test "this feeling leads to that habit". Logs
  after a use, a meal or a session test the reverse. Night-and-morning pairs test loops such as Drained evening
  → drink → poor deep sleep → Irritable morning.
- **Energy separate from pleasantness.** Tired and Sad sit apart on the energy axis. Training load and sleep
  should move energy far more than pleasantness. One number cannot show that.
- **Mixed states as their own signal.** Proud and Nervous together, before a big day, is its own pattern.
- **Granularity as an outcome.** Research links finer naming of negative feelings with less drinking under
  distress. My memory is Kashdan and colleagues, *Psychological Science*, 2010, "emotion differentiation";
  check the citation before relying on it. The model can test whether this person's range of words widens as a
  habit falls.
- **Correcting a known bias.** People mostly log when they feel strongly. Because each log records whether it
  was prompted, the model can weight random-time prompted logs as the unbiased sample and self-chosen logs as
  events. The app already has random-time check-ins ("Any urge right now?", three a day). They can become
  "How are you?" and open this dial, under the same rules: the action opens the app, and the notification never
  names a habit or a feeling.

## What is new, and what is not

These are inferences from a web survey, not legal advice. A patent attorney decides.

**Not new, all prior art:**

- emotion wheels;
- family-then-word pickers (Yale's Mood Meter, the How We Feel app);
- radial menus;
- intensity sliders;
- tagging a mood with causes;
- mood-to-habit correlations.

**Possibly new, but narrow on its own:**

- the press-a-family-and-drag-outward gesture that sets family and strength at once;
- the bloom that draws the families inward to make room for the words.

Apple's 2023 filing covers a mood-logging screen where a shape changes with the value. A petal whose length
follows strength is close to that, so the attorney should read Apple's claims against it. Fallbacks if needed:
the strength row alone, or petals of fixed size marked with 1 to 5 dots.

**Where this option helps a patent: the data it emits, not the gesture.** Three things together give the unified
model what it needs for the stronger claims:

- Each log keeps the word path and a strength that may be empty.
- Each log records whether it was prompted.
- Each log shares one clock with every other stream.

With these, the model can treat words as noisy readings of a hidden state and learn what each word means for
this person. It can also choose when to prompt from its own uncertainty.

**Fair summary: as a capture method, A is the most conventional of the three options.** Its value is that it
feels native to Penchant and is fast.

## Risks and costs

**Build effort: about 13 to 19 working days for one engineer, excluding the unified model.** These are estimates:

| Part | Days |
|---|---|
| The dial, the new collection and its full checklist, rules and tests | 5 to 7 |
| Petals on the Day Dial and the history view | 2 to 3 |
| Watch and Mac | 2 to 3 |
| The coach switch and server changes | 2 |
| Prompted check-ins and a stopgap feed into today's Insights as an outcome | 2 to 4 |

**Upkeep:**

- The vocabulary and its version, word renames, and the word table.
- One more collection to carry through every future change to restore, export and deletion.

**How it could annoy:**

- Prompts nag. Keep them within the existing three-a-day budget, and let the person say "fewer".
- Seventy-eight finer words feel like homework. They stay optional, and the fast path never shows them.
- Changing your mind: pressing a different family adds a second feeling rather than replacing the first, so a
  correction needs the small × on the chip. A long-press to swap would fix this.
- Some reference words are odd in British English ("Illustrious", "Zeal", "Jubilation"). Rename them before
  shipping.

**How it could mislead:**

- Self-chosen logs over-represent strong moments. The prompted flag corrects this only if some prompted logs
  exist.
- The sense of a strength number drifts over months.
- A word table's pleasantness and energy values are a starting guess until the model learns the person's own.
- Two feelings at full strength are averaged into one number by naive analysis. The model must keep them as
  separate feelings.

**Conflicts with standing rules:**

- Family colour on the rim versus "colour means habits": see the calls.
- A Mood wedge in the Log fan versus fan space: see the calls.

## Calls for you

**1. The entry point.** The fan holds at most 8 wedges: up to 5 habits, Workout, Weight and Food.

- **(a, recommended)** Add a Mood wedge to the fan, shown only once mood is switched on. The fan then shows 4
  habits and More. It keeps "one way to log", since the fan stays the one place you log from.
- **(b)** Add no wedge, and open mood by holding the Day Dial's hub. The habit slot stays, but nobody finds it.
- **(c)** Open mood only from Say it and the prompts. That is too hidden for a fast log.

**2. Colour on the rim.**

- **(a, recommended)** Ink petals; the families' colours live only inside the mood view.
- **(b)** Relax the rule and give the seven families muted tints of their own. They will still be confused with
  habits at small sizes.

**3. One vocabulary.** Should the habit entry sheet's 23 Feeling tags become the same wheel, with old tags read
as their mapped words? I recommend yes.

**4. The two additions.** Keep the seventh family, Still, and the added word Stressed? I recommend yes. Without
them, the wheel cannot record low-energy states at all, which I expect matter for lapses.

## Verdict

Choose A if the goal is the fastest, most native-feeling mood log, one that lives on the dial people already
read every day. Its claim to patent novelty is weak and rests on the model it feeds.
