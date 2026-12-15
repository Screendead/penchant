# Option C: Penchant guesses, you correct

Written 2026-12-15. Outside the public repo on purpose: this may be patented, and anything pushed to GitHub counts as
published. Prototype: `~/development/tracker-tools/mood/proto-c.html` (open it in Safari or Chrome; the bar above the
phone switches scenarios).

## The idea in two sentences

When Penchant asks how you are, it has already guessed from your sleep, heart, calendar, food, training, recent logs
and the time of day, so it offers three words (one tap if one fits, the full wheel one tap away if not). Every answer
also tests the guess, and a hidden control group of prompts that show no guesses measures how much the suggestions pull
your answers, so the whole-life model can correct for it and use mood as both cause and effect.

## What you see: capture, step by step

The words are the reference wheel, redrawn (see "The word set" below): seven families, 40 everyday words, and two finer
words under each.

**The three-word card** (phone, in the app). It reads "How are you right now?", never "You seem…". Under it are three
word buttons, full width, 56 pt tall. Each shows the word, its family in small type and a filled or open dot for
pleasant or unpleasant. They are in a random order every time. Below them are "Something else" (which opens the wheel)
and "Not now".

| Path | Taps to save | What happens |
|---|---|---|
| A guess is right | **1** | You tap the word, and it is saved at once. A strip slides up with three optional extras: how strong (a little, quite, very), "+ another word" for mixed feelings, and "What's it about?" (work, people, body, sleep, food, training, money, a habit, other). It closes by itself after 4 s, or when you tap Done. |
| No guess fits | **3** | "Something else", then a family, then a word. |
| Blind prompt, about 1 in 4 at random | **2** | The wheel opens directly: a family, then a word. You are not told it is blind. |
| Prompt on the lock screen | **2** | Tap the notification, then a word on the card. Alternatively, long-press the notification, then tap one of the three word buttons. Face ID unlocks either way. |
| Watch, when a prompt arrives | **1** | Raise your wrist, then tap one of the three words in the notification. "Other" opens the watch's word list: 2 more taps. |
| Watch, started yourself | **2** | Complication, then a word. |
| Mac | **2** | Log menu (or its key), then one of the three words. "Other…" opens the wheel. |
| Blind prompt from the lock screen | **3** | Notification, family, word. |
| Blind prompt on the Watch | **3** | Answer, family, word. |

Tap counts start when the question is on screen. Starting a log yourself in the app adds the taps to open it (Log,
then Mood: two more).

**The wheel, redrawn for a 320 pt screen.**
- **Step 1, the family: a half-fan of seven families at the bottom of the screen, within thumb reach.**
  - It echoes the Log fan, so it reads as part of the app.
  - Its shape is a half-ellipse taller than it is wide, so it uses the screen's height and gives the labels room.
  - **Order**, left to right: Sadness, Fear, Anger, Surprise, Joy, Love, Low. The unpleasant families are on the left,
    the pleasant on the right, the high-energy ones over the top, and the low-energy ones at the two ends.
  - **Markers:** a filled, open or half dot marks each family as pleasant, unpleasant or mixed, so the fan needs no
    colour (colour stays reserved for habits).
  - **Size on a 320 pt screen** (worked out from the prototype's geometry):
    - the top sector is about 63 pt wide at its outer edge;
    - the end sectors are about 90 pt tall;
    - each label has at least 98 pt along its spoke, at about 14 pt type.
  - On the Mac the fan becomes a seven-column strip. The prototype also has a plain list version (seven rows of
    52 pt) for comparison.
- **Step 2, the word.**
  - A sheet of rows, one per everyday word and 52 pt each, with that word's two finer words as chips on the same row.
  - Tap the row for the everyday word, or a chip for the finer word, so you never need a third level.
  - The longest family has eight rows.
  - At 320 pt every row fits on one line in Red Hat, including "Exasperated, Agitated, Frustrated" (checked in the
    prototype). In a wider fallback font a row wraps its chips onto a second line, and nothing is lost.
- **Undo:** Back returns to the fan; "Families" returns from the words.

**On the Watch.**
- The phone works out the three words for each upcoming prompt when it schedules the prompt, and sends them ahead with
  the scheduled prompts. The Watch holds no journal key, so it cannot work out its own guesses.
- I infer, without having tested it, that a watch notification can only show buttons fixed when it was scheduled. If
  so, the words can be up to a few hours old. The record notes how old they were, and the model allows for it.
- The tap travels the same route watch logs use today: a queued message to the phone, which seals it.
- Complications cannot hold buttons, so the complication opens a "How are you?" screen with the latest three words.
- The Watch's own heart rate never changes the words: the Watch has no model.

**On the Mac.**
- The Mac has no Health data and no Insights today. Its guesses therefore use only what the journal holds: time of day,
  your recent moods, habits logged in the last few hours, meals, and today's training.
- They are worse, and the record says they came from the Mac, so the bias measurement treats them separately.
- The menu bar's Log menu shows the three words. "Other…" opens the wheel in a small window, with the fan replaced by a
  seven-column strip. Keys 1, 2 and 3 pick a word.

**Lock screen.**
- The notification's visible text is only "How are you right now?". It names no mood word, habit or amount, which
  matches the rule that notifications never name a habit or amount.
- Its long-press buttons are the three guessed words. That holds only if you agree to it (call 8 below).
  - Under iOS's default preview setting ("when unlocked"), the buttons appear only after Face ID recognises you; this
    needs checking on the device.
  - Because the words are planned ahead, they sit unsealed in iOS's list of pending notifications until the prompt
    fires.
- The buttons open the app to save the answer, as the random check-ins do today, because nothing in the background
  holds the journal key.
- An optional lock-screen widget opens the card.

## When it asks

There is a daily budget, default 4 and at most 6, with quiet hours. Ignore three prompts in a row and it drops one a day
for a week.

**At least half of the prompts are random.** They follow the same draw as today's urge check-ins: one at a random
moment in each part of the day. They are the clean backbone, the only prompts that sample your day fairly.

**The rest go where an answer teaches the most.**
- **After a calendar event ends** (10 to 30 minutes after; random within that window).
- **In the hour a habit use is likely.** Penchant learns your usual times for each habit and asks inside that hour, so
  the record captures your mood before a use as well as after.
- **Where the whole-life model is least sure.** If it cannot yet tell whether, for example, late caffeine goes with an
  irritable evening, it places a prompt in that situation.

**Scheduling.**
- Every prompt is planned at the last time you opened the app, from what was known then (your calendar and your
  learned habit times). Nothing in the background reads the journal.
- Each prompt records why it was sent and its chance of being picked. The analysis can then reweight the event-timed
  prompts, which deliberately over-sample particular moments.

**After a log.**
- After you log a habit, Today can show the card inline as a single row, which you can ignore.
- This is off by default: it is the prompt most likely to annoy.

## The word set

The reference is a third party's graphic, so the words below are kept but the layout is new.

| Family | Everyday words (finer words under each) |
|---|---|
| **Fear** | Scared, Terrified, Insecure, Nervous, Horrified, **Stressed (Overwhelmed, Pressured)** |
| **Anger** | Rage, Exasperated, Irritable, Envious, Disgusted |
| **Sadness** | Suffering, Sad, Disappointed, Ashamed, Neglected, Despairing |
| **Surprise** | Stunned, Confused, Amazed, Overcome, Moved |
| **Joy** | Content, Happy, Cheerful, Proud, Optimistic, Enthusiastic, Elated, Enthralled |
| **Love** | Peaceful, Tender, Desire, Longing, Affectionate |
| **Low (new)** | Calm (Relaxed, Settled); Tired (Drained, Sleepy); Bored (Listless, Restless); Numb (Empty, Detached); Meh (Indifferent, Flat) |

**Changes from the reference.**
- **A seventh family for low-energy and neutral states.** The wheel had none, and in a habits app they matter most:
  tired, bored, numb and restless are classic reasons for coffee, snacks and scrolling.
- **"Stressed" added under Fear.** It is on the app's own list of feeling tags for habit entries, but the wheel lacks
  it.
- **Duplicates removed.**
  - "Satisfied" under Peaceful became "Serene".
  - "Dismayed" under Stunned became "Startled".
  - The middle-ring "Sadness" is now "Sad", so it no longer repeats its family's name.
- **Nouns turned into adjectives,** so each word completes "I feel…": Terror became Terrified, Horror Horrified, Envy
  Envious, Disgust Disgusted, Shameful Ashamed, Despair Despairing, Elation Elated, Tenderness Tender, Jubilation
  Jubilant.

**What each word carries.**
- **A stable id**, family.word.finer, so later renames never break history.
- **Starting values for pleasantness and energy**, each from -1 to 1. These come from published word norms (Warriner,
  Kuperman and Brysbaert 2013, about 14,000 English words rated by valence and arousal).
- **A per-person adjustment, learned over time.** Your "Fine" may sit lower than most people's, and the model learns
  that from how your words go with your other signals.

**Most words map onto Apple's State of Mind labels**, so the record could be written to Health. Whether to write to
Health is one of your calls (below).

## How the guess works

**Inputs, worked out on the phone at the moment of asking.**
- **Sleep and recovery:** last night's sleep against your usual, and HRV and resting heart rate against your usual.
- **Activity:** steps in the last 2 hours.
- **Calendar:** minutes since the last event ended, and how many hours of events today.
- **Habits and food:** habits logged in the last 3 hours and their amounts; caffeine and alcohol in the last 6 hours,
  from meals and strength habits; hours since the last meal.
- **Training:** today's session and how it felt.
- **Your recent moods:** your last mood and how long ago it was.
- **Time:** time of day, weekday, and cycle phase if Health has it.

Anything missing is simply missing. That covers the Mac, a skipped night and no Watch.

**Output.**
- **A probability for each of the seven families**, plus a predicted pleasantness and energy.
- **Within a family, the word is the one you use most** in similar states.

**The model.**
- It is small and on the phone: a regularised multinomial model updated after every answer.
- It starts from a neutral prior. For the first 20 answers it offers your most-used words for that time of day, and it
  labels nothing as a guess.
- **If you choose the unified model,** this guesser becomes that model's one-step-ahead forecast for mood, so there is
  one model, not two.

**Choosing the three words** is the core mechanism. The three are not simply the top three.
1. The first is the best word in the most likely family.
2. The second is the best word in the next most likely family. It is never from the same family as the first.
3. The third depends on how sure the model is.
   - **When it is sure**, the third word comes from the third most likely family.
   - **When it is unsure and the first two are on the same side** of pleasant and unpleasant, the third is a contrast
     word: the likeliest word on the other side. That way the card never offers three variations of one mood.
   - **When it is unsure and the first two already straddle the line**, the third comes from the next family, as in
     the prototype's late-evening scenario.
4. The order is shuffled.
5. Any word you have marked "never suggest this" (long-press a word) is skipped.

**Why these three?**
- It appears after you answer, never before. Seeing the reasons first would push the answer.
- It names the inputs that moved the guess most, for example "Slept 5 h 40, your usual is 7 h 10; 4 h of meetings since
  9; two coffees".

## Suggestion bias: the real risk, and how the design counters it

Offering words changes what people pick. You may tap "Tired" because it is there, when you would have said "Bored".
Worse, the bias loops back into the analysis. The guesser offers "Tired" because you slept badly, you accept, and the
analysis then "discovers" that bad sleep goes with tiredness, partly because the guesser put the word there. A design
that ignores this produces confident, circular findings.

**Measures in the design.**
1. **A hidden control group.** About 1 in 4 prompts, chosen at random, shows no guesses and opens the wheel directly.
   The guesser still works out the three words it would have shown and stores them, unseen. That allows two
   measurements:
   - Both are counted by family. The three words always come from three different families, so the question is simply
     whether your answer's family was one of the three. Exact-word matches are too sparse to measure.
   - **How often the guess is truly right:** how often your blind answer's family is one of the hidden three.
   - **How much the suggestions pull:** the same rate when the words are shown, minus the blind rate.
   - Penchant shows both figures to you in the mood history view.
   - **How fast these become usable.** At 4 prompts a day, about 1 a day is blind, so after a month there are roughly
     30 blind answers against 90 shown ones. At that point the pull is known only to about ±10 points (one standard
     error). A large pull, around 25 points, becomes clear in about two months; a 10-point pull takes four to five.
     (This is my arithmetic on proportions, not a simulation.)
   - **When the blind share rises.** It goes up (to 1 in 2 at most) only when the pull is above 10 points even at the
     low end of its range, meaning the estimate minus two standard errors. That stops noise from triggering it.
2. **Analysis that knows which answers were suggested.** Every record stores whether its word was offered, what else
   was offered, and in what order.
   - The whole-life model weights blind and random-prompt answers fully, and corrects suggested answers by the
     measured pull.
   - Once there are at least 60 blind answers, a mood finding must point the same way on the blind answers alone (the
     same direction, not separately significant). Otherwise it is shown as "could be the suggestions".
   - Before that, mood findings carry an "early" label, so the first two months of mood insights are provisional.
3. **Shown words chosen to resist the pull:** a random order, never three words from one family, and a contrast word
   when the guess is unsure and its first two words sit on the same side of pleasant and unpleasant.
4. **Neutral wording.** The card asks "How are you right now?". It never says "You seem tired", never shows how
   confident the guess is, and never gives reasons before you answer.
5. **Unanswered prompts are kept, with no words.** People skip prompts more on bad days, so silence is information. The
   model treats skipped prompts as missing for a reason, not as nothing.

**What remains.**
- The control group costs some convenience: a quarter of prompts take two taps instead of one.
- The pull can only be measured on average, not for each answer, and it takes months to pin down (above).
- **The blind arm changes the interface as well as hiding the words:** the wheel instead of the card. So the pull
  figure measures the whole card against the wheel, including taking a close-enough word to save two taps, not the
  suggestion alone. For the analysis that is the right quantity, but it is not a pure measure of priming.
- For someone who simply always taps the first word, the blind arm catches it: their pull figure will be large and the
  analysis will lean on blind answers.

## What is stored per log

There is a new journal collection for moods. Like meals and weigh-ins it is born sealed: only the owner and the time it
was written are plaintext, and everything else sits in one sealed blob, under 2 KiB, with the rules capping it at
4 KiB. Every field is optional. There is no change to any existing document, so no migration is needed. Readers
tolerate missing or odd fields and never throw.

| Field | Meaning |
|---|---|
| `at`, `tz` | When you felt it, and your time zone then. |
| `words` | One to three words, each a stable word id plus an optional strength (1 to 3). |
| `about` | Optional causes, from the fixed list. |
| `note` | Optional text, up to 280 characters. |
| `via` | Where it was logged: card, wheel, lock screen, watch, Mac, after a log. |
| `prompt` | Why it was asked (random, after event, likely-use hour, model unsure, or yourself). Also: when the prompt fired, its chance of being picked, how many seconds you took to answer, and how many minutes old its guesses were. |
| `offer` | Blind or shown; the three words in the order shown (or the hidden three when blind); each one's probability; the guesser version; which one you picked, if any. |
| `lex` | The version of the word list, so pleasantness and energy can be recomputed if the word values improve. |

**Kept on the phone only, as a sealed file:** the guesser's learned weights, and your "never suggest" words.

**A new collection needs the full checklist**, as meals and weigh-ins did:
- rules with size bounds, and rules tests;
- an index entry;
- joining the owned-collections lists on both the app and the server;
- restore re-sealing it;
- export, "Start a new journal", account deletion and the guest sweep.

**Health-derived data in the stored record is a call for you** (call 4 below).

## Afterwards: where moods show up

**Today, on the dial.**
- Each mood is an ink mark on the inner edge of the dial at its time. A pleasant mood is a filled dot and an unpleasant
  one is open. Higher energy sits further out from the centre.
- Colour on the dial still means habits only.
- The latest word appears in small type under the date. Tap it for the day's moods.

**Mood history** (a new page, reached from that word and from Trends).
- **This week as a map:** pleasantness across, energy up. Each log is a dot, and the week's centre is a ring.
- **A day strip:** each day's moods along a 24-hour line, with habit uses as ticks under it, so "mood, then use" is
  visible.
- **Your words:** the ones you use most, and your range. Range here means how many different words you use and how
  evenly. Research links finer emotional vocabulary to wellbeing, and this tracks it over months.
- **How good the guesses are:** "Right 3 times in 5 when it couldn't show you anything. Seeing the words made you pick
  one 6 points more often." Few apps can tell you that.
- **What the guesses miss:** moods that were far from the guess. These are the moments no signal explains, and the
  model studies them separately (see below).

**Insights:** mood findings in both directions, worded as today ("goes with", never "causes"). They carry a note when
they hold only on suggested answers.

## What the coach gets

There is a new switch, **"Share how I've felt"**, off by default with its own versioned wording, like the other
sharing switches.

**When on, the coach receives:**
- 14 days of moods: word, family, pleasantness, energy, strength, time and the "about" tags. It does not receive notes.
- A one-line daily summary per day.
- Mood findings from the analysis, in both directions.
- Whether each answer was blind or suggested.

**Never sent:**
- the guesser's reasons, because they would leak Health values past the Health switch;
- skipped prompts;
- your "never suggest" words.

**What it lets the coach do:**
- shift a session when you have been flat and drained for three days;
- say "you train better on days that start Calm than days that start Stressed", if the model supports it;
- ask for a mood prompt after a hard session, through its existing scheduled check-ins.

**Plumbing.** This follows the pattern every coach share has used: the server learns the new field first, with its
test fixture, and refuses it to older app builds. The function deploys before the app.

## What it gives the whole-life model

**Variables, each time-stamped to the minute:**
- pleasantness and energy;
- the seven family shares;
- strength;
- "about" tags;
- how different the mood was from the guess (the surprise);
- range of words used, per week.

**Grain.** Irregular momentary readings, 3 to 6 a day, which the model can also read as morning, afternoon, evening and
daily figures.

**Timing.** Readings are minutes apart around habit uses and events, so the model can look at lags of 30 minutes to 3
hours as well as day to day.

**Weights.** Each reading carries its chance of being picked and whether it was blind or suggested.

**What this makes possible that a 0 to 5 scale cannot:**
1. **Tired is not sad.** Energy separates them. In a habits app that is the difference between "you reach for coffee
   when tired" and "you drink when low"; a single number merges them.
2. **Family-specific links**, for example "Anger evenings go with more alcohol; Bored afternoons go with snacking". A
   single score averages these away.
3. **Mood as a cause and an effect within the day.** Readings sit just before likely habit uses (by design) and after
   them. So the model can test mood leading to a use in the next hours, and a use leading to mood at the next reading.
   Today the app only treats daily valence as an outcome of habits.
4. **Surprise as its own variable.** The part of your mood that sleep, heart, calendar and time of day do not explain
   is the part a habit may be answering. The model can ask whether unexplained low moods precede uses, which is
   sharper than asking whether low moods do.
5. **How predictable you are, as an outcome.** One example: "on weeks you train three times your mood is harder to
   predict from sleep". The same applies to your range of words.
6. **Readings it can trust.** The blind control group means the model knows how much of the mood data the app itself
   put there. None of the apps surveyed can say that.

## What's genuinely new, and what isn't

This is my reading of the prior-art survey, to be tested by a patent attorney. It is not a legal opinion.

**Already common, so not ours:**
- emotion wheels and two-step pickers (How We Feel's quadrant-then-word picker);
- predicting mood from phone and wearable signals: academic passive-sensing studies, and a published US application
  (20200245949) on forecasting mood changes from phone data;
- adaptive timing of mood prompts, and skipping low-value questions;
- per-person mood networks.

**Possibly new.**
1. **A hidden, randomised control arm.** The guesser stores the words it would have offered on prompts where it showed
   none. That measures each person's suggestion pull and feeds it into the causal analysis, which weights suggested
   answers by it and requires findings to hold on blind answers. The survey did not look for this specifically. Within
   what it covered, nothing measures and corrects suggestion bias inside a self-tracking loop.
2. **The rule for picking the three words.** Best word, a different family, then either the next family or a contrast
   word chosen by how sure the model is, under a never-suggest list.
3. **The gap between the guess and the answer as a variable.** It goes into the same model that does the guessing,
   tested as a cause of habit uses.
4. **The same model guesses, chooses when to ask and judges its own guesses.** It is the whole-life model's forecast; it
   asks where that model is least sure; and its forecast errors are the model's own check. This only holds if the
   unified model is built.

**Patent judgement.**
- Idea 1 and idea 3, together with the unified model's design, are the strongest material to claim.
- The capture UI alone, meaning the fan and the row of finer words, is a narrow claim at most.
- Two things are unchecked:
  - Whether any EMA research uses suggested answers with a blind control arm. That is a specific search for the
    attorney.
  - The status of Apple's 2023 valence-logging patent, which covers a different screen but the same territory.

## Risks and costs

**Build: about 33 engineer-days, ±30%. These are estimates, not measured.** The table sums to 32.5.

| Part | Days |
|---|---|
| Word set, card, wheel and extras | 5 |
| Sealed collection and its full checklist | 3 |
| Guesser, three-word choice, blind arm, its sealed state, plus tests including null simulations showing the bias correction removes a planted pull | 7 |
| Prompt planning | 3 |
| Watch: words sent ahead, notification buttons, new queue message | 3 |
| Lock screen | 1.5 |
| Mac menu | 1 |
| Dial marks and history page | 4 |
| Coach switch and server | 2 |
| Mood in the analysis (measurement and weighting, not the unified model itself) | 3 |

Agents shorten the calendar time. The Watch and lock-screen parts still need your phone and watch to check.

**Upkeep.**
- Checking that the guess quality and the pull stay sane.
- Versioning the word list.
- The predictor gets slightly retuned as the unified model changes.

**Ways it could annoy or mislead.**
- **Creepiness.** An app that guesses "Lonely" at 23:40 on a Friday after two drinks can feel intrusive. The guard is
  that you can bar any word from guesses with a long-press, and the reasons only show after you answer. Even so, some
  people will dislike being guessed at. A setting turns guesses off and leaves a plain wheel.
- **The guess as a mirror.** Being told "Drained" often enough may make it so. The blind arm measures this pull on
  average; it cannot stop it in the moment.
- **Prompt fatigue.** The budget, quiet hours and back-off limit it, but four a day is a real ask.
- **A cold start of about two weeks.** Before 20 answers it offers your usual words and does not pretend to guess.
- **Stale words on the Watch and lock screen.** They were worked out when the prompt was planned. The record tracks
  how old they are, and the analysis allows for it.
- **A weaker Mac.** Its guesses use only the journal.
- **A wrong guess with a bias of its own.** If the guesser is systematically wrong for you, you see three wrong words
  and take three taps. The fix is that a guesser right less than 1 time in 3 on blind prompts falls back to your usual
  words.

## Calls for you (with my recommendation)

1. **Where you start a mood log yourself, given your "one way to log" rule.**
   - Recommendation: a Mood wedge in the Log fan, taking the fifth habit slot when you have five habits ("More"
     already absorbs extras).
   - Prompts are the app asking, not a second way to log.
   - The other way would be prompts and Say it only, with no button. That is cleaner, but you could not log a strong
     feeling the moment you notice it.
2. **The seventh "Low" family and "Stressed".** Recommendation: add both. Without them the wheel cannot say tired or
   bored, states that often come before a habit use.
3. **Using urge history to time prompts.** Today urges are kept out of all analysis.
   - Recommendation: time prompts from habit times only.
   - Leave urges out unless you want "before likely urges" literally.
4. **Storing the offered words and their probabilities in the sealed journal.** They are a coarse function of Health
   data, so storing them is a narrow new exception to "Health never leaves the device". The only existing one is a
   session's heart-rate summary.
   - Recommendation: store them, sealed. Without them, bias correction is lost on reinstall or a second device.
   - The alternative is a sealed file on the phone only.
5. **Writing moods to Apple Health as State of Mind.**
   - Recommendation: not at first.
   - Penchant already reads State of Mind as a mood source, so writing its own entries would feed it its own answers.
     That can be solved by reading only other apps' entries, but it is one more thing to get right.
   - Revisit once moods are stable.
6. **The 23 "feeling" tags on habit entries.** Recommendation: map them onto the same word ids. A "stressed" tag on a
   drink then counts as a weak, suggested-grade mood reading at that moment, marked as coming from a tag.
7. **The inline card after a habit log.** Recommendation: off by default.
8. **Guessed words on the lock screen and the Watch.**
   - **Yes:** one tap on the Watch and two on the lock screen. The three words are planned ahead from Health and
     journal signals and held unsealed until the prompt fires, in iOS's pending notifications and on the Watch, which
     holds no key.
   - **No:** the prompt stays generic and the words appear only in the app. That costs one more tap on the Watch, and
     nothing derived ever sits outside sealing.
   - Recommendation: yes, with a setting to turn it off. The Watch already holds your habit names unsealed in the same
     way, and the one-tap answer on the wrist is the point of this option.

## Verdict

Suits someone who will answer three to five quick prompts a day and wants rich mood data for almost no effort, and
not someone who wants logging to be a deliberate act or who would bristle at an app guessing their feelings.

## The prototype

`~/development/tracker-tools/mood/proto-c.html` is one self-contained file. Open it in Safari or Chrome, on the Mac or
on the phone.

**The bar above the phone switches:**
- **Scenario:** short night and meetings, after a run, late after two drinks.
- **Where the prompt appears:** app, lock screen, Watch.
- **Prompt type:** the real mix with 1 in 4 blind, always shown, or always blind.
- **Wheel:** fan or list.

**What it does:**
- **Every path** in the tap table works, with a running tap count.
- **The three words** are chosen by the rule described above.
- **Long-press** on the lock-screen notification works; right-click does the same with a mouse.
- **Saving** shows the optional extras, which close after 4 s.
- **The final screen** shows the record that would be stored, with the sealed part as JSON. After a blind prompt it
  shows whether your answer was among the hidden three, and it explains "Why these three?".

**Checks.**
- It respects light and dark mode and reduced motion.
- A built-in self-test (add `?selftest` to the address) drives every path in each scenario. It also checks the tap
  counts, the stored fields, that the three words always come from three families, that the blind share is near 1 in 4,
  the fan's target sizes and that word rows fit.
- It passed 40 of 40 at 320 and 360 pt wide in headless Chrome, with no script errors.
- `?w=320` narrows the phone.

**Simplifications:**
- The guesser is three hand-written scenarios, not a model.
- The Mac menu, the "never suggest this word" long-press and starting a log yourself (Log, then Mood) are described
  above but not built.
- Long-press was tested only with synthetic events. A real touch-and-hold in iOS Safari is untested, but tapping the
  notification works either way.
- The fan-size check only proves each sector is at least 44 pt along its longer side. By the geometry, the upper
  sectors are about 41 pt wide at mid-depth at 320 pt.
