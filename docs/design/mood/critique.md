# Independent critique: mood capture options A to D and the engine

Written 2026-12-15. Private and patent-sensitive: stays in this folder, never in the public repo, an issue or a PR.

How this was checked. I served the four prototypes locally and drove each in the Browser pane at 320 x 568 (C at
320 x 640) with clicks and typed text. I did not exercise any drag (A's drag-out, B's drag with floating words), a
real finger, an on-screen keyboard, the Watch or the Mac. App facts were read from the repo at master c3c7f1b2.
Two short simulations of my own are beside this file (`power_before_use.py`, `power_before_use_attached.py`).
Prior-art remarks are from memory unless a spec sourced them; none of this is legal advice.

## Verdict in six lines

- **Build A's wheel, with B's touch mechanic, C's word sheet and shortlist, and D's "about" tags.** One stable
  seven-wedge wheel; one touch sets family (angle) and strength (distance); words are optional chips underneath.
  This hybrid is not prototyped. It needs a prototype before Jack picks.
- **C is not a fourth capture.** Its picker is A's tree drawn as a fan and a list. What is new in C is who starts
  the log, the suggested words and the blind control. Those can sit on any picker, later.
- **D is an input path, not the daily logger.** Add it later by letting Say it write the same record.
- **Engine: variant A is the right choice, and it is feasible on a phone.**
- **No version delivers a statistical "wow" inside the first month.** I expected feelings-before-a-habit cards to
  do it and my own simulation says they do not (below). The first trustworthy findings arrive at two to three
  months, for frequent habits and large effects. The first month's value is the wheel, the history and the coach.
- **Three things must be settled before the first sealed log:** one word list with one id scheme, where prompted
  logs come from (random check-ins are off by default today), and which stored fields would disclose the patent
  candidate.

## The options

### A: the family dial

- **Daily use after week one: yes, at family level.** Tap a family, Save. I expect most logs to carry a family and
  no word, and often no strength. That is still useful data.
- **What breaks.**
  - **Drag for strength is cramped.** From the prototype's geometry the five bands share 56 units of a 300-unit
    dial, so about 11 pt each at 320 pt wide, under the thumb. Not exercised by me; I expect people to use the 1 to 5
    row or skip strength.
  - **The layout moves under the finger three times** (seen). After the first tap the family ring shrinks. The
    words then bloom round the full circle, so Joy's "Proud" lands at the bottom, beside Sadness. Tap Proud and it
    jumps to the right while its finer words take the left. Nothing stays put, so no muscle memory forms, and
    "position on the ring means pleasant or energised" holds for families only.
  - **Path ids bake the tree into stored data** (`joy/proud/triumphant`). Moving a word to another family later
    changes its id. Use flat word ids with the family as an attribute.
- **Worth stealing:** the seven-wedge ring ordered by pleasantness and energy; petals on the Day Dial at the minute
  logged; the prompted-or-not flag; one vocabulary shared with the habit entry sheet's Feeling tags.
- **Distinct?** Yes: the tree picker. It is also the only option that is really the wheel Jack attached.

### B: touch the field, then name it

- **Daily use: yes, and it is the fastest.** One touch saves. The risk is lazy data: the same spot every time.
- **What breaks.**
  - **Its best idea is undermined by its own design.** B's patent candidate is learning where each person puts each
    word, from picks against positions. But a word is only offered near where it already sits, and typing a word
    moves the point to that word's spot. So the app can never see someone place "stressed" far from its starting
    position, and the personal word map can barely move. Fix: also offer the person's frequent words wherever they
    touch, and never move the point when a word is typed.
  - **Which four words appear depends on millimetres** in the crowded fear and anger corner. This is my inference
    from the design (130 hand-placed words, nearest four by distance), not something I showed: my one touch landed
    beside the anger label and returned three anger words and one fear word, as it should.
  - **Words show only while the thumb is down, and lifting saves,** so there is no browsing before committing. A
    visible countdown runs while you choose a word.
  - **At 320 x 568 the wheel is about 196 pt and sits in the top half** (seen), out of easy thumb reach. The word
    buttons and save bar take the bottom after the touch.
  - A two-axis field needs translating in the head. Rim labels help; fear and anger still overlap, as the spec says.
- **Worth stealing:** distance from the centre as strength, with no second control; save on lift with the app's
  existing undo window; "Can't say" as a real answer; "Right now / Today overall"; the Apple Health valence mapping;
  storing the raw touch point.
- **Distinct?** Yes: position, not category. But it is a wheel in shape only.

### C: Penchant guesses, you correct

- **Daily use: highest answer rate per prompt, if prompts are tolerated.** Four a day on top of urge check-ins is
  the usual way experience sampling dies in a consumer app. Fine for a motivated owner.
- **What breaks.**
  - **For months the "guess" will mostly be "your usual words at this time of day".** The spec says so for the first
    20 answers. That it lasts much longer is my inference: nothing in the engine's figures suggests a per-person
    predictor beats the person's own base rates before several months of data.
  - **The blind control is clever and slow.** By the spec's own arithmetic a 10-point pull takes four to five months
    to pin down, per person.
  - **Guessed words on the Watch and the lock screen are Health-derived values held unsealed, one copy on another
    device.** The spec raises it as a call; I would say no until the model earns it.
  - **The one-tap Watch answer is unverified.** Phone notification actions are foreground-only because nothing in
    the background holds the key. Whether a Watch action can queue the answer needs a device test.
  - The family named "Low" clashes with the app's existing feeling tag "low", which A maps to Sadness.
- **Worth stealing:**
  - **The word sheet.** One row per everyday word with its two finer words as chips on the same row. It was the
    most legible word step of the four at 320 pt, and every word is one tap. Order rows by the person's own use.
  - **A three-word shortlist built from the person's own frequency**, not from Health. It gives the one-tap answer
    without the circular "bad sleep, so we offered Tired, so sleep predicts tired" problem.
  - "What's it about?" tags, "never suggest this word", unanswered prompts kept.
  - The half-fan is thumb-reachable, but its labels are rotated; Surprise reads vertically.
- **Distinct?** As a picker, no. As a way of starting a log, yes.

### D: say it

- **Daily use: once a day at best.** A sentence several times a day will not survive week two, and the spec itself
  expects logs to thin out and skew to bad days. As an evening entry it is the richest of the four.
- **What breaks.**
  - **"3 taps" hides the typing.** The count is Log, centre, Save, plus a sentence. On a 320 x 568 screen the
    keyboard leaves room for the text box and little else (my estimate; the prototype never shows a keyboard), so
    checking what was read means dismissing the keyboard first.
  - The phrase table has about 150 entries against 1,500 planned, English only. In my test "knackered and a bit
    wound up about work, not sad though, chest tight" read correctly except that "wound up" became Aggravated
    (Anger); many people would mean tense.
  - The wheel can add a feeling by tapping a wedge (not exercised), but it is small, about 170 pt, and secondary to
    the text.
- **Worth stealing:** named causes kept as claims and tested ("you blame work; your data points at sleep"), the
  most interesting single insight in any option; body sensations against Watch heart rate; negation handling;
  quotes tied to each word.
- **Distinct?** Yes: language. Cheapest as an extension of Say it and the day note, which already exist.

## The engine

### Feasible on a phone?

Yes. The compute estimate is believable: a few dozen small regressions and a bootstrap for shown links is seconds
in an isolate. Compute is not the constraint. Days of data, calibration and complexity are.

### Trustworthy and interesting?

- **Trustworthy: yes, if it keeps the existing discipline** (floors, bootstrap, null calibration, refusals with
  reasons, "goes with"). The grades and the rule that only an experiment earns "tested" are the right spine.
- **At 90 days, expect nought to three links, not "about 3".** The simulation plants four strong links per person
  at a standardised size of 0.40 and finds 44% of them with 21 nodes. Next-day effects that large are uncommon in
  real life (my judgement), and the simulation is Gaussian with one lag.
- **Within-day mood data does not rescue the first month.** The engine already allows for it (section 2 point 5
  and variant A's 2-hour window). I tested the obvious early card, "which feeling family comes before this habit,
  against your random check-ins", under Benjamini-Hochberg at 0.1 with a 60% answer rate:

  | Where the before-use feeling comes from | Weeks | Habit used | Chance of finding a family that rises from 15% of logs to about 35% |
  |---|---|---|---|
  | Random prompts that happen to fall in the 3 hours before | 4 | daily | 2% |
  | Same | 13 | twice daily | 48% |
  | Asked on the habit entry itself (60% answered) | 4 | twice daily | 22% |
  | Same | 8 | daily / twice daily | 30% / 54% |
  | Same | 13 | daily / twice daily | 50% / 80% |

  A rise from 15% to about 26% is found under a third of the time in every row. Simulated, with invented base rates; treat as
  rough. Two things follow:
  - **Random prompts alone almost never land before a use.** The feeling has to be asked on the entry sheet, which
    is A's "one vocabulary" call. That call is a prerequisite, not a nicety.
  - **Seven categories are a weak outcome.** A continuous pleasantness or energy score should need fewer logs (not
    simulated). That is the real argument for recording strength and a touch point on every log.

### What I would cut or change

- **Drop the third "control" dimension.** No capture measures it; it would come from word norms alone. Use two
  continuous dimensions plus the family as a category. Family is what separates fear from anger.
- **Demote the per-person word map.** It needs a position and a word on the same log. Only B supplies that on
  every log, and B censors it (above). With around 130 words, few will reach the uses needed. Later experiment.
- **Simulate the prompt-timing tilt before building it.** Prompts are planned at the last app open, so the model
  cannot know the state it is meant to score; in practice it would tilt by time of day and calendar. "A quarter
  fewer prompts" is a target, not a result.
- **Slice 1 contradicts the document's own rule.** Section 2 says not to add new tests to today's single
  false-discovery family; slice 1 then adds about seven food, training and weight features to it, each against
  every outcome. The document says to re-run calibration and check for lost findings. Simpler: give the new
  streams their own family from day one.
- **The Health gate.** Today Insights does not run without Health values. Mood findings for a journal-only user,
  and anything on the Mac, need that gate lifted. It is listed as a call; it is a prerequisite.

### The minimum version

1. **Month one, no statistics claimed:** the wheel, dial marks, a history view, and counts shown plainly ("what
   you logged around your drinks this month"). The coach gets daily summaries.
2. **From about two months:** pleasantness and energy before and after each habit, session and meal, against the
   prompted baseline; mood both ways at day grain in the existing engine (last night's sleep to today's mood, this
   evening's mood to tonight's sleep and tomorrow's use); a loop card when both directions hold.
3. **The coach citing a finding by id,** with the phone rendering the numbers. Cheap, and the most visible trust
   feature in the design.

The map, lag search, grouped-then-fine testing and the experiment chooser are the six-month product.

### What this does to the patent case

The draft claim has seven elements. My cuts fall on the ones the document calls most novel:

- **Kept and built early:** the graph on each node's own clock (c), the grades (g), the coach restricted to links
  the device renders. The engine document itself lists most of the underlying methods as published.
- **Kept, later:** the experiment chooser (e).
- **Deferred until simulation supports them:** the per-person measurement model (b) and prompts chosen by
  expected information (d).

So ordering by usefulness builds the least patentable parts first. Jack ranked usefulness first, and I agree. If
he wants the patent as well, the claim rests on (b) and (d), and those need evidence that they work before they
are worth claiming. Whether a filing can be made from the design documents before anything is built is a question
for the attorney.

## Recommendation

**Capture: A's wheel as the base. Not prototyped; make the prototype before deciding.**
- Seven wedges, full size, never re-laid-out, ordered by pleasantness and energy as A has them.
- Touch inside a wedge; distance from the centre is strength (B). With the families filling the dial each strength
  band is about 22 pt by my arithmetic, twice A's. Every touch therefore carries a strength; a pick by keyboard,
  VoiceOver or the Watch with no strength step stores none.
- Lifting saves, with Undo. This is B's rule, and it is safe here because the wheel is labelled and still: there is
  nothing to explore with the thumb down. No countdown; the sheet stays until Done.
- Under the wheel, chips: the person's most-used words in that family, then "All Fear words" opening C's sheet.
- Optional "about" tags. Up to two feelings per log. "Can't say" kept.
- The same wheel replaces the Feeling tags on the habit entry sheet.
- Stored: family, strength, word, raw touch point, prompted flag, about tags.
- Why: it is the wheel Jack asked for, a log becomes a remembered spot, and one touch yields a family and a
  near-continuous strength.

**Engine: variant A, in the minimum form above first.**

**Build order.**
1. **Before any merge:** prototype the hybrid; fix one word list and id scheme; make the patent call with an
   attorney; put this folder and the private engine package under version control in a private repo.
2. **Capture on the phone:** wheel, chips, word sheet, sealed collection with its full checklist, dial marks,
   history.
3. **The wheel on the habit entry sheet,** old tags read as their mapped words.
4. **Prompted logs:** after a random urge check-in is answered the app is already open, so show the wheel then. No
   new notifications. Turning mood on must offer to turn check-ins on, or there is no baseline.
5. **Coach switch** (daily summaries first).
6. **Mood in the existing engine,** in its own family, with the Health gate lifted for journal-only streams;
   before-and-after cards on pleasantness and energy; cite-by-id for the coach.
7. **Watch** (complication, wheel, Crown for strength, explicit confirm) and **Mac.**
8. **Private engine, stage one:** grouped nodes, both directions, the map, shadow run against today's cards.
9. **Experiment chooser.** Then, only if simulation supports them: prompt tilting, the word map, and C's
   model-driven guesses with the blind arm.
10. **Say it writes feelings** into the same record (D), with causes tested.

## Flags: wrong or unverified in the specs

**About the app**
- **Random check-ins are off by default, per device** (Settings, Reminder). Every option and the engine treat
  "three a day" as an existing stream of unbiased samples.
- **A says check-ins "can become" How are you?** That would end the existing entry-urge against check-in-urge
  comparison. B alternates the two, which halves both. Asking mood after the urge answer keeps both.
- **Fan arithmetic.** The fan holds 8 wedges and three are fixed. With a Mood wedge and five or more habits it
  shows 3 habits and More, not A's "4 habits and More". C's "takes the fifth habit slot" also understates it: two
  habits leave the fan. B has it right.
- **"The reference wheel has no low-energy states" is overstated.** By A's own transcription it has Content,
  Peaceful, Relieved and Satisfied. What it lacks is low-energy unpleasant and neutral: tired, bored, numb. A and C
  put Calm in the same new family as Numb, which makes that family's pleasantness meaningless; D does not. The
  three specs name the family three ways (Still, Low, Off).
- **Four word lists.** A has 7/39/78 with path ids and duplicates kept; B has 130 flat words with duplicates
  merged; C has 40 everyday words including Meh; D replaces the duplicate words differently again. Ids are
  permanent once a log is sealed.
- **Jack's premise** that only one direction is tested is partly wrong, as A and the engine already say.

**About prior art (from memory; for the attorney)**
- **B's gesture may be closer to prior art than the spec says.** I recall the original Mood Meter app letting you
  drag across a pleasantness-by-energy field with the word under the finger shown as you move. Unverified. If so,
  B's capture claim is gone and only the offered-set idea remains.
- **C's blind control has relatives:** holdout groups that hide recommendations to measure their pull are standard
  in recommender evaluation, and split-ballot designs in surveys. The per-person use feeding a causal model may
  still be new.
- **The Warriner word norms' licence is unconfirmed.** A search today confirmed the paper, not the terms. B, C and
  the engine all seed from it. For about 130 words, hand-set values or our own ratings avoid the question.

**About secrecy**
- **The capture record can disclose the candidate.** The engine holds stored prompt probabilities and unanswered
  prompts out of slice 1, but B's `offered` and C's `offer` and pick chance are the same kind of tell and would
  merge with the capture. My recommended record carries none of them; the offered shortlist is stored only after
  the filing decision.
- **The normal pipeline is public.** Handover items, needs-jack calls, PR text and the architecture docs all live
  in the public repo, so this feature cannot go through the cloud lead as written without describing itself.
- **This folder is not under version control.** Today's design work sits in untracked files, against the standing
  rule that real work lives in git.
