# Option D: say it, and it becomes the wheel

Not for the public repo. This design stays out of GitHub until you decide whether to file a patent.

## The idea in two sentences

You say or type a sentence or two about how you feel and why. The phone turns it into a few wheel words, each with a
strength, plus what you blamed and what you felt in your body. It shows them on a small wheel you can nudge, and saves
with one tap. The stated reasons are stored as claims the analysis then tests against your data, so it can show you
where your own explanation and the evidence agree, and where they don't.

## What runs where

The reading happens in three layers. Only the first is needed to ship.

1. **Phrase reader on the phone (always on, every platform, offline, guests too).**
   - It runs as you type, in a few milliseconds, so there is no Read button.
   - It uses a versioned phrase table: every wheel word, plus about 1,500 everyday phrases ("knackered", "on edge",
     "gutted", "buzzing", "fed up", "meh").
   - Words like "a bit" and "really" set the strength. A "not" or "never" up to three words before a feeling word
     cancels it, and the cancelled word is shown struck through so you can restore it.
   - Cue words pick the cause tags ("deadline", "boss", "slept", "run", "coffee", or any habit's name) and the body
     sensations ("chest tight", "jittery").
   - Each cause is tied to the nearest feeling in the same sentence, so "proud of the run but anxious about work" gives
     training → proud and work → anxious.
   - Every result keeps the exact words it came from, and the review screen underlines them.
   - Nothing leaves the device.
2. **Your own phrasebook (always on).**
   - When you swap a word, the log keeps that correction (for example, "meh" read as Bored, changed to Tired).
   - The phone rebuilds your phrasebook from those corrections in your sealed logs, so the next "meh" reads Tired, marked
     "learned from you".
   - There is no separate store and no server. It follows you to a new device because the logs do.
3. **Claude reading (off by default).**
   - A switch under Settings > Claude in your journal, "Read feelings with Claude", for verified accounts only, on the
     same terms as Say it.
   - It sends the text (at most 500 characters), the fixed lists of wheel words, cause tags and body words, and your
     habits as numbers made up for that one request, each with its name.
   - Claude Haiku returns the same structure, and every item must quote the text. The server and the phone both drop
     anything unquoted or not on the lists, with the same fixture file run on both sides.
   - Cap: 40 readings a day. Logs hold reason codes only.
   - Use it for languages the phrase table doesn't cover, for sarcasm and long rambles, and to read habit entries and
     a feeling from one sentence ("two coffees and I'm jittery") when Say it's habit reading is also on.
   - Apple's on-device model (iOS 26 and later, on phones with Apple Intelligence) could take this role without
     sending anything. I haven't tested how well it reads feelings, so it is a later step, not part of the first
     build.

The phrase reader alone is enough to ship: fast, private, no switch, and it works on the Mac and offline. Claude is
there for people who want a better reading and have agreed to send the words.

## Capture flow and taps

The mood log doesn't take a Log fan wedge. It lives in the fan's centre button, which becomes "Say it" for everyone.
Without any Claude switch on, that page offers only "How I feel". This keeps your 11 December one-way-to-log rule:
habits stay on the wedges, feelings in the centre.

**Phone, typed: 3 taps**

| Step | Tap |
|---|---|
| Log button | 1 |
| Centre, "How are you?" (the field has the cursor) | 2 |
| Type "Pretty anxious about tomorrow's deadline, chest is tight. Slept badly." The wheel fills in as you type. | none |
| Save | 3 |

**Phone, spoken: 4 taps**

Log, centre, microphone, Save. Recording stops itself after 1.5 s of silence. Speech is recognised on the phone, as
Say it does now.

**Nudging adds 1 or 2 taps per change.**
- Tap a word to swap it for one nearby: the same branch first, then the rest of its family.
- Tap the strength dots to set 1 to 3.
- Tap × to remove a word.
- Tap a wedge of the wheel to add a word from that family.
- Tap a cause to change which feeling it explains, or its × to remove it.
- Energy reads from the words (drained, low, steady, up, wired). One tap overrides it.

**From a random check-in: 2 taps.** The existing "Any urge right now?" notification gets a second foreground action,
"Say how I feel". It opens this page with the microphone on: speak, then Save. These logs are the valuable ones,
because their timing is random (see the model section).

**When the reading is unsure**, the Save button says "Save anyway" and the doubtful item is outlined. It is never
blocked.

## Small screens, Watch and Mac

**320 pt wide**
- The wheel is never drawn as three rings of tiny type.
- It is a donut about 170 pt across with seven wedges, each labelled once ("Fear", "Anger"…). Wedge fill is how
  strongly that family was read, in ink tints only, because colour means habits in Penchant.
- The specific words are chips under the wheel, so they never have to fit on an arc.
- Swapping or adding opens a two-level list: middle words, each with its two outer words beside it.
- The causes and body rows scroll sideways. Every touch target is at least 44 pt.
- The prototype runs at 320 and 360 wide.

**Watch** (it holds no key)
- With speech: the app or a complication opens dictation; tap Done.
- The text travels the existing path (watch message, then the phone's log queue). The phone reads and seals it.
- A confident reading saves as it is. Otherwise it waits as "1 to check" on the phone's Today.
- Without speech: turn the Crown round the seven families, tap, turn for strength, tap. That is 2 or 3 taps, and it
  stores only the family and its strength.
- Whether watchOS dictation stays on the device depends on the model and settings. That is not confirmed. The text
  is sealed only once it reaches the phone.

**Mac**
- A keyboard-first page: ⌘⇧F or Log menu > How I Feel.
- Type, then Return saves. Tab moves into the wheel, where the arrow keys walk the wedges and chips.
- The menu-bar helper gets a "How are you?" field that feeds the same log queue.
- The phrase reader works there, so the Mac gets mood logging even though it has no Health data.

## What is stored per log

A new collection, `feelings`.
- It is born sealed in the file envelope, like meals and weigh-ins. Only `ownerID` and `createdAt` are plaintext;
  every field below is inside `sealed`.
- The rules cap it at about 3 KiB, and a log of six words with full quotes fits.
- The collection carries the usual obligations: the owned-collection lists on both sides, restore, export, "Start a
  new journal", account deletion, the guest sweep, and rules tests.
- Every field is optional to the parser, so later versions can add fields without a migration.

| Field | What it holds |
|---|---|
| `v` | Format version, 1 |
| `at` | When you felt it, local time. Defaults to now; "earlier today" is allowed. |
| `via` | typed, spoken, checkIn, watch, watchCrown or mac |
| `text` | Your words, at most 500 characters. Kept only while "Keep my words" is on (default on). |
| `reader` | phrase, claude or deviceModel, plus the phrase-table version |
| `words[]` | Up to 6. Each has its wheel path (fear.nervous.anxious), strength 1–3, a source (read, swapped or added), the quote with its position, what the reader first said if you swapped it, and the reader's confidence. |
| `dropped[]` | Words read and then removed, and words cancelled by a "not" that you restored or left alone |
| `energy` | −2 to +2. Null means it was read from the words and you didn't touch it. |
| `causes[]` | Up to 4. Each has a tag (work, people, body, food, sleep, training, habit, money, home, world), the habit id when the tag is habit, the quote, and which word it explains |
| `body[]` | Up to 4 sensations from a fixed list of 12 (tight chest, racing heart, butterflies, tense, heavy, shaky or jittery, headache, queasy, hungry, tired eyes, warm, loose and easy), each with its quote |
| `secs` | Seconds from opening to saving |

Valence and energy are worked out from coordinates fixed for each wheel word in the table's version, so they are never
stored twice.

The 23 "feeling" tags Penchant already puts on habit entries get a fixed match to wheel words, so feelings tagged on
an entry and feelings logged alone count as one vocabulary.

**Changes to the wheel**
- It adds a seventh family, **Off**: Tired (Drained, Sleepy), Bored (Flat, Uninterested), Numb (Empty, Detached),
  Restless (Fidgety, Unsettled). Low-energy and flat states are the commonest around habits, and the reference wheel
  has none.
- It adds **Stressed** (Overwhelmed, Pressured) under Fear.
- "Calm" replaces the repeated "Satisfied" under Peaceful.
- "Dazed" replaces the repeated "Dismayed" under Stunned.

**Apple Health**
- Penchant keeps reading Apple's State of Mind as before.
- It writes nothing back in the first version. Its own logs would come back into that read; filtering by source can
  fix that later.

## How it shows afterwards

**Today**
- The day's line gains feelings: "09:10 anxious (work) · 18:40 proud (training)".
- The Day Dial gets an ink mark on its rim at each log's time: a small ring whose weight is the strength, notched
  outward when the log was pleasant and inward when it wasn't. There is no colour, because colour means habits.
- Tapping a mark shows the words and quotes.

**Feelings page** (from the line or the mark)
- A week strip: one column per day, with the seven families as ink bars.
- A pleasantness by energy map of this month's logs, with the last seven days darker.
- Words you use most, and your **range**: how many different feelings you named this month and how specifically.
- "What you blame and what the data says": for each cause, how often you named it next to how much it actually moved
  your mood in the model. This needs the unified model and shows nothing until it has enough data.

## What the coach gets

A new switch, "Share how I've felt", off by default, with its own versioned wording.

- **Wording 1: 28 days of daily summaries.** For each day:
  - the families felt and their peak strength;
  - mean pleasantness and energy;
  - the cause tags, each with which way it pushed;
  - counts of each body sensation.
- **Wording 2** adds each log's time and wheel words, so the coach can say "you felt drained before three of the four
  sessions you skipped". It also adds the unified model's findings that involve mood.
- **Never sent:** your text, quotes, or check-in answers.

What it takes:
- a capability bump;
- the server's input check and fixture updated;
- the function deployed before the app, as with every coach share.

## What it gives the unified model

**Per log, at its exact time**
- The strength of each of the seven families (0–3).
- Pleasantness and energy.
- How many words, and how specific (outer ring or middle).
- Each cause with the feeling it explains.
- The body sensations.
- How it was logged, how confident the reader was, and how much you corrected it.

**Joins in both directions** (the current analysis has neither)
- Mood in the 3 hours before and after each habit use.
- Mood in the 2 hours before a session, against how it went, and after it.
- Mood 1 to 3 hours after a meal, against what was in it.
- Last night's sleep against today's mood, and this evening's mood against tonight's sleep.

**Daily series**
- Mean and peak pleasantness and energy for each part of the day.
- Which families were present.
- A range score over 14 days. Emotional granularity has a standard measure: how differently you rate related negative
  words across logs. The strength dots make it possible to compute.

**Three things only this option supplies**

1. **Your stated causes, tested.**
   - Each cause tag maps to the streams that measure it: work to calendar load, work-tagged entries and late working;
     sleep to the sleep measures; training to load; food to what you ate; a habit to its use.
   - The model estimates each one's effect on your mood and sets it beside how often you blamed it.
   - It reports agreement per cause: "you named work on 11 of your 14 low logs; in your data, work-heavy days don't
     predict lower mood, and short sleep two nights before does".
   - That agreement can itself be tracked over time.
2. **What your body said against what the sensors saw.**
   - "Racing heart" or "jittery" is compared with your Watch heart rate in the 10 minutes around the log.
   - This gives a personal measure of how well your sense of your body matches the sensors (interoception), and how it
     changes with sleep, caffeine or training.
3. **The words' reliability.**
   - How often you correct a word tells the model how much to trust what the reader takes from you.
   - Random-time check-in logs are kept apart from logs you chose to make, which lean towards strong moments. The model
     corrects for that instead of treating every log the same.

**What a 0–5 scale can't do**
- Anxious-and-wired and bored-and-flat might both score 2. They go with different habits (stimulants against grazing,
  for example), and a single number averages them away.
- It can't record why, so it can't test your why.
- It can't tie a feeling to a body sensation or a time of day finer than "today".
- It can't learn what your own words mean.

## What is new against the prior art

Not legal advice; a patent attorney decides novelty. This is my reading of the survey plus general knowledge, and is
marked where it is the latter.

| Part | Status |
|---|---|
| Emotion wheel, quadrant picker, strength | Known (Plutchik, Mood Meter, How We Feel) |
| Cause tags on a mood log | Known (How We Feel; Apple State of Mind's associations) |
| Turning journal text into emotions with AI | Known. AI journaling apps such as Rosebud and Mindsera do it. From general knowledge, not the survey; the attorney should check. |
| Each wheel word tied to the words it came from, shown on an editable wheel, with corrections rebuilt into a personal phrasebook from sealed logs and no server | Narrow. Probably only a dependent claim. |
| **Stated causes stored as hypotheses and scored against the person's own multi-stream model, giving an agreement measure per cause that is tracked and steers what the coach says and what to ask next** | Not found in the survey. The strongest candidate of this option. |
| **Body sensations named in the log compared with wearable signals at that minute, giving a personal body-awareness measure that enters the model as a variable** | Research has measured body awareness (heartbeat-counting tasks). A consumer app doing it from mood logs against a watch was not found. The attorney should search. |
| How often you correct the reader setting how much each word is trusted | Plausible as a dependent claim |

The bold rows belong in a filing as dependent claims under the unified-model claim (one model over all streams, mood
as both cause and effect, choosing when to ask). Stated causes give that model data it can't get elsewhere.

## Risks and costs

**Build effort** (one competent engineer, in days)

| Part | Days |
|---|---|
| Wheel data, phrase reader, about 300 test sentences | 3 |
| Capture page: live reading, wheel, chips, swap list, energy, causes, body, accessibility | 4 |
| The new collection: rules and tests, sealing, restore, export, deletion, cleanup | 3 |
| Entry points: centre button, check-in action, Today line, dial marks | 2 |
| Feelings page | 3 |
| Watch: dictation hand-off and Crown picker | 3 |
| Mac page and menu-bar field | 1.5 |
| Claude reading: function, fixture, trial script, checks on both sides | 2.5 |
| Coach switch | 2 |
| Mood into the current Insights engine until the unified model exists | 2 |
| **Total** | **about 26** |

The unified model is separate and shared by every option. Apple's on-device model would add 2 or 3 days later.

**Upkeep**
- The phrase table is English only and grows only from our own test sentences. Nobody's words are ever collected.
- Other languages fall back to the wheel picker, or to Claude if it is switched on.

**Ways it could annoy**
- Writing takes more effort than tapping, so logs may thin out after the novelty and come mainly on bad days. The
  check-in path and the correction for chosen logs reduce the damage but don't remove it.
- Speaking feelings aloud in public is awkward. Typing covers that.
- Checking the reading every time is tedious. A confident reading saves in one tap and nudging is optional.

**Ways it could mislead**
- Misreads: sarcasm, idioms ("the meeting was a nightmare" is not Horror), double negatives. The quotes and
  struck-through cancellations keep them visible, and the correction rate measures them.
- Stated causes are biased; people over-blame work. They must never be shown as facts.
- "What you blame and what the data says" can feel like being told you are wrong about your own life. It needs the
  plainest, kindest wording in the app, and it shows only findings that pass the usual false-discovery and minimum-size
  checks.

**Privacy**
- The free text is the most sensitive thing in the journal.
- It is sealed and kept only while "Keep my words" is on.
- It leaves the phone only through the Claude switch.

## Verdict

This suits someone who will happily say a sentence about their day: it gives the richest data and the most interesting
finding (your story against your data). It doesn't suit someone who only ever taps, for whom a pure wheel picker would
log more often.

Prototype: ~/development/tracker-tools/mood/proto-d.html

How the prototype was checked: it ran in headless Chrome at 360 and 320 wide, in light and dark. There were no
script errors and nothing overflowed sideways. It was driven by five test sentences, a swap that taught it "meh", and
the save. Typed logging took 3 taps from Today's Log button to Save, as specified above. Speech is simulated: the
microphone plays sample sentences. The prototype's phrase table has about 150 entries, not the 1,500 planned.
