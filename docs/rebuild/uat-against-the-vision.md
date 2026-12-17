# The simulated user tests against the rebuild vision

Evidence from the 2026-12-17 simulated user tests (35 reports, 22 personas) for each of Jack's rebuild goals. This
is inventory, not design. Every claim links to a report. Where a claim was also checked against code, the code is
cited as `path:line`.

## How to read this

- **Two waves.** In the first wave the coach was unreachable (`lib/train/coach/chat_page.dart:2652`, "Your coach
  can't be reached from this build"), or it failed with "Something went wrong" (Bev, Raj, Zoe). Reports named
  `<name>-2.md` are re-runs with the coach answering. Thirteen personas have a re-run: Ben, Bev, Dan, Jo, Lena,
  Marcus, Maya, Priya, Raj, Rosa, Sam and Zoe, plus Nadia (allowed to make the local test account). Bev's and
  Nadia's re-runs landed after this file was written; their main points are under (c) and (b).
- **Simulated testers.** Each tester is a model playing a persona on an iPhone simulator with seeded data. Their
  "Possibly the test setup" sections flag likely rig artefacts: the clock at 00:15–03:46 with today's entries bunched
  after midnight, lost first taps, and a "[cost]" label on coach replies that may be debug-only. These are noted
  where they matter.
- **Patience** comes from the persona table (`tools/uat/uat-personas.js:19-23` in the `uat` worktree):
  - **High:** about 70 actions or 25 minutes.
  - **Medium:** about 45 actions or 15 minutes.
  - **Low:** about 20 actions or 7 minutes. Low-patience testers give up after two or three tries.

| Patience | Personas (area) |
| --- | --- |
| high | Priya (trends), Sam (insights), Rosa (Claude), Dan (training), Nadia (privacy) |
| medium | Maya (logging), Alex (training), Jo (food), Ben (Claude), Lena (insights), Ellie (mood), Kemi (food), Marcus (mood), Chris (privacy), Gareth (trends) |
| low | Tom (logging), Raj (insights), Bev (training), Zoe (Claude), Sue (trends), Ines (mood), Pat (privacy), Liam (food), Kev (logging) |

Outcomes in brief:
- **Achieved:** Bev, Bev-2, Dan-2, Ines, Kemi, Kev, Liam, Priya, Priya-2, Rosa, Rosa-2, Sue.
- **Gave up or blocked:** Lena, Lena-2, Marcus, Marcus-2, Raj-2, Zoe.
- **Partly:** everyone else.

---

## (a) The first second: what each tester wanted on opening, and what they saw

Every seeded tester opened on Today. Today showed the Day Dial, habit tiles, a 30-day Trends strip and sometimes "Add
a training plan". Nobody's goal was answered or even pointed to by that screen. The one exception was the act of
logging, through the + button.

| Tester | Wanted on opening | Saw instead | Report |
| --- | --- | --- | --- |
| Maya | Fix yesterday's missed drinks; "is this week heavier?" | A dial with drinks she never had (rig clock); no verdict on the week | [maya](../uat/2026-12-17/maya.md), [maya-2](../uat/2026-12-17/maya-2.md) |
| Priya | Did habits change around the job change? | Eight tiles; the Wine tile shows only 30 days; Trends is at the bottom | [priya](../uat/2026-12-17/priya.md) |
| Sam | Why late wine happens; is sleep affected? | The dial and a Trends handle | [sam](../uat/2026-12-17/sam.md) |
| Rosa | Somewhere to ask a question | "I couldn't see anywhere to ask a question" | [rosa](../uat/2026-12-17/rosa.md) |
| Dan, Alex, Bev | Start training | "Add a training plan" link (found quickly) | [dan](../uat/2026-12-17/dan.md), [alex](../uat/2026-12-17/alex.md), [bev](../uat/2026-12-17/bev.md) |
| Jo, Kemi | Food | A dial with coffee and tea; "Nothing about meals there" | [jo](../uat/2026-12-17/jo.md), [kemi](../uat/2026-12-17/kemi.md) |
| Ben | A year in words | "Nothing on the screen mentioned a summary or review" | [ben](../uat/2026-12-17/ben.md) |
| Lena | The guessing game | "Nothing said 'game', 'guess' or 'call'" | [lena](../uat/2026-12-17/lena.md) |
| Ellie | Record a mood, then look back | Tonight's moods under the dial; logging via + worked at once | [ellie](../uat/2026-12-17/ellie.md) |
| Marcus | Mood the day after drinking | A "Calm" mood and a Wine trend; nothing about mood and drink | [marcus](../uat/2026-12-17/marcus.md) |
| Raj | "Just tell me one useful thing" | "3.3 cups a day … which I knew" | [raj](../uat/2026-12-17/raj.md) |
| Sue | Am I drinking more? | 1.8 glasses a day, no comparison; "Just tell me straight" | [sue](../uat/2026-12-17/sue.md) |
| Gareth | Something to show his GP | The Trends card (right data, no share) | [gareth](../uat/2026-12-17/gareth.md) |
| Zoe | Type what she did | "No place to type anything" | [zoe](../uat/2026-12-17/zoe.md) |
| Tom | Note a craving beaten; get nudges | The + button (logging-only) | [tom](../uat/2026-12-17/tom.md) |
| Kev, Liam, Ines | Log one thing | The + button. Liam and Ines logged at once. Kev first tapped the Vape tile, which was a dead end | [kev](../uat/2026-12-17/kev.md), [liam](../uat/2026-12-17/liam.md), [ines](../uat/2026-12-17/ines.md) |
| Chris, Pat | New phone; stop reminders | They went straight to the gear | [chris](../uat/2026-12-17/chris.md), [pat](../uat/2026-12-17/pat.md) |
| Nadia | Start fresh and privately | Sign-in, onboarding, then Today | [nadia](../uat/2026-12-17/nadia.md) |

Patterns:

- **Testers asked for a verdict on Today, not more figures.**
  - Raj: one plain-English insight "at the top of Today" ([raj](../uat/2026-12-17/raj.md)).
  - Sue: "a little up or down arrow on the front-page Trends box" ([sue](../uat/2026-12-17/sue.md)).
  - Bev: "I'd open the app if it said so the minute I opened it" ([bev](../uat/2026-12-17/bev.md)).
  - Lena: a "Call it" card on Today ([lena](../uat/2026-12-17/lena.md)).
  - Ben: a letter card on Today ([ben](../uat/2026-12-17/ben.md)).
  - Kemi: a "When you eat" shortcut ([kemi](../uat/2026-12-17/kemi.md)).
- **Today was blind to the other areas.** Food testers left Today at once ([jo](../uat/2026-12-17/jo.md),
  [jo-2](../uat/2026-12-17/jo-2.md), [kemi](../uat/2026-12-17/kemi.md)). Habit-only users saw a training prompt they
  did not want. Zoe found "Add a training plan" confusing ([zoe](../uat/2026-12-17/zoe.md)).
- **Today's habit tiles do not act.**
  - The Vape tile had no log button ([kev](../uat/2026-12-17/kev.md)).
  - Tapping the Coffee or Wine card did nothing ([maya-2](../uat/2026-12-17/maya-2.md)).
  - The Wine page shows 30 days only, and its summary card does nothing ([priya](../uat/2026-12-17/priya.md),
    [sam-2](../uat/2026-12-17/sam-2.md)).
- **The dial's time labels overlap** when entries are close together ([liam](../uat/2026-12-17/liam.md),
  [ines](../uat/2026-12-17/ines.md), [raj](../uat/2026-12-17/raj.md)). The seeded after-midnight clusters made this
  worse.

## (b) Digging: what testers hunted for, how deep, and who gave up

| Thing hunted | Where it lives | Depth (taps from Today, roughly) | Who | Result |
| --- | --- | --- | --- | --- |
| Insights | Unlabelled logo menu, top left | 2 | Marcus, Marcus-2, Sam, Sam-2, Lena, Lena-2 | Found "by luck" or "by poking around". Trends says "Connect Health in Insights" with no link |
| Ask your journal | Settings › Claude in your journal (off) → toggle → back → logo menu | 5–7 | Rosa, Rosa-2, Sam-2 | Found after Settings, then a second hunt |
| Letter | Settings (off) → toggle → logo menu → Letter | 6+ | Ben, Ben-2 | Found "on a hunch" / "by luck" |
| Chapters | Settings preview toggle → logo menu | 2 (if known) | Priya | Found only because Settings mentioned it |
| Call it (the weekly guess) | Settings "try before they are finished" → logo menu › Insights › scroll past four Connect cards › Last week | 4+ | Lena, Lena-2 | Found, then blocked until Monday |
| Make a report (PDF for a GP) | Settings › Privacy and data | 3 | Gareth | "I'd never have thought to look under privacy" |
| When you eat | Food › half-hidden "Tre…" tab › card | 3 | Kemi | Found after swiping the tab row |
| Trends | Card or handle at the bottom of Today | 1 | Priya, Priya-2 | "Found Trends by chance, by dragging up a small handle" |
| Mood the day after drinking | Insights › What isn't shown, and why (47 rows) | 3 + scroll | Marcus, Marcus-2 | Found, but it reads 0 of 14 days |
| Log a beaten craving | Hold the habit in + → urge 1–5, but the count won't go below 1 | 2 | Tom | Gave up on it |
| Shopping list / saved meal plan | Nowhere | n/a | Jo, Jo-2 | Not found |
| Recovery key | Backup screen says Settings › Account; it is under Privacy and data | 3 | Chris | Found by memory |
| Moving to a new phone | Nowhere | n/a | Chris, Nadia | No guide found |
| What an account uploads | Nowhere: making one says only "Your journal is saved to" the address | n/a | Nadia-2 | Made the account without knowing ([nadia-2](../uat/2026-12-17/nadia-2.md)) |
| What leaves the phone | Spread over Backup, Diagnostics and Claude pages | many | Nadia | No single page |
| Bedtime / "what if" for caffeine | Nowhere | n/a | Maya | Not found |
| Type what I did | Only the Coach tab (training-themed) | 1 | Zoe, Zoe-2, Jo | Found by guessing |

Who gave up while digging, and where:

- **Marcus.** Gave up in both waves. He went from Trends to the logo menu, to Insights, to "What isn't shown", to
  Mood, to "Before and after" ("Coming in a later build"). The placeholder string is in
  `lib/mood/mood_view_placeholders.dart:51` ([marcus](../uat/2026-12-17/marcus.md),
  [marcus-2](../uat/2026-12-17/marcus-2.md)).
- **Lena.** Blocked in both waves. She dug for about 22–24 actions to reach a closed Monday-only window. The copy is
  in `lib/call_it/call_it_section.dart:39-41` ([lena](../uat/2026-12-17/lena.md),
  [lena-2](../uat/2026-12-17/lena-2.md)).
- **Ellie.** Partly. Three of the four "More views" on Mood are placeholders ([ellie](../uat/2026-12-17/ellie.md)).
- **Tom.** Stopped on the craving: "nowhere to put it down without it saying I'd had a fag"
  ([tom](../uat/2026-12-17/tom.md)).
- **Raj-2.** Would not set up training to get an answer about coffee ([raj-2](../uat/2026-12-17/raj-2.md)).
- **Jo.** Stopped. Every food planning route ends at the coach ([jo](../uat/2026-12-17/jo.md)).

The logo menu was the most common single obstacle. Eight reports name it as hidden:
- [ben](../uat/2026-12-17/ben.md), [ben-2](../uat/2026-12-17/ben-2.md)
- [marcus](../uat/2026-12-17/marcus.md), [marcus-2](../uat/2026-12-17/marcus-2.md)
- [sam](../uat/2026-12-17/sam.md), [sam-2](../uat/2026-12-17/sam-2.md)
- [rosa](../uat/2026-12-17/rosa.md), [rosa-2](../uat/2026-12-17/rosa-2.md)

Lena and Priya also reached features only through it. The second most common was features that are **off by
default**: Letter, Ask and Investigate.
- Settings gives no next step after a feature is switched on ([ben](../uat/2026-12-17/ben.md),
  [rosa](../uat/2026-12-17/rosa.md)).
- Rosa asked for the feature to be offered "right there" when she tries to use it ([rosa](../uat/2026-12-17/rosa.md)).

## (c) The coach as front door

### Questions testers put to the coach

| Group | Question (paraphrased or quoted) | Tester |
| --- | --- | --- |
| Habits | "tell me one useful thing about my habits" | Raj, Raj-2 |
| Habits | "Is my wine and coffee heavier than usual this week?" | Maya-2 |
| Habits | "Do I feel worse the day after I drink?" | Marcus-2 |
| Habits | What leads to my late glass of wine, and does it affect my sleep? | Sam-2 |
| Habits | "What was going on in the weeks I drank the most wine?" | Rosa-2 |
| Habits (logging) | "had 2 coffees this morning … 3 cigs … tiktok like an hour" | Zoe, Zoe-2 |
| Food (logging) | Breakfast, lunch and tea typed in one go | Jo-2 |
| Food | "plan family dinners for the rest of this week" plus a shopping list | Jo-2 |
| Food | Save the dinners as my plan, with a list to tick off | Jo-2 |
| Training | "I want to run 5k in a few months, my plan is all walking, will it get me running?" | Dan-2 |
| Training | Doctor says exercise more; hate gyms; something easy and gentle today? | Bev (failed) |
| How to use the app | "ok how do i share my habits with you then" | Zoe-2 |
| History | "Can you write me a summary of how my year has gone?" | Ben-2 |
| Wanted to ask, but the coach was unreachable | Bedtime caffeine (Maya); Does this plan reach 5k? (Dan); trends (Priya); triggers and sleep (Sam); the year (Ben); mood the day after (Marcus); food planning (Jo); one insight (Raj) | wave one |

No tester asked the coach about mood except in the habit-and-mood question above. Ellie and Ines never tried it.

### What the coach did well (wave two)

- **Training.** It answered "No, not as it stood". It set a 12-week run-walk block ending in a dated 5k, with Undo
  ([dan-2](../uat/2026-12-17/dan-2.md)).
- **Food logging.** It split typed meals, stated its assumptions, gave a total with a Change/Undo card, and flagged
  the odd after-midnight meals ([jo-2](../uat/2026-12-17/jo-2.md)).
- **Dinner planning.** "Sensible quick dinners" and a full shopping list ([jo-2](../uat/2026-12-17/jo-2.md)).
- **Honesty.** It said what it had not done ([zoe-2](../uat/2026-12-17/zoe-2.md)). It refused to invent a summary
  ([ben-2](../uat/2026-12-17/ben-2.md)).

### What the coach could not do or see

- **It cannot see habits unless they are shared, and it said "nothing is logged".** Five reports:
  - "haven't logged any meals or drinks" ([maya-2](../uat/2026-12-17/maya-2.md))
  - "flatly wrong" ([marcus-2](../uat/2026-12-17/marcus-2.md))
  - "Nothing is logged" ([sam-2](../uat/2026-12-17/sam-2.md))
  - "haven't logged any drinks" ([rosa-2](../uat/2026-12-17/rosa-2.md))
  - "can't see any of my habits" ([raj-2](../uat/2026-12-17/raj-2.md))

  In code, an unshared habit gives the reason `no_habits` (`lib/train/coach/actions.dart:2482`). The device words for
  it are "your habits aren't shared with your coach" (`lib/train/coach/chat_words.dart:141`). The server tells the
  model that none can be logged (`functions/coach_talk.js:2301`). Inferred: the "nothing is logged" wording comes
  from the model reading an empty share, not from a missing journal.
- **It cannot log unshared habits.** It logged coffee but not cigarettes or social media. It logged "the two coffees"
  as one 500 ml entry ([zoe-2](../uat/2026-12-17/zoe-2.md)).
- **It cannot save a meal plan or make a tick-off list without Train.** It suggested copying the list into Notes
  ([jo-2](../uat/2026-12-17/jo-2.md)).
- **It cannot reach the app's own features.**
  - It never pointed to Letter ([ben-2](../uat/2026-12-17/ben-2.md)).
  - It never pointed to Ask your journal ([rosa-2](../uat/2026-12-17/rosa-2.md)).
  - It could not walk Zoe through the menus and sent her to "Train settings" ([zoe-2](../uat/2026-12-17/zoe-2.md)).
  - Testers asked for a button in the chat instead ([zoe-2](../uat/2026-12-17/zoe-2.md),
    [raj-2](../uat/2026-12-17/raj-2.md)).
- **Its framing is training-only.**
  - The subtitle reads "Changes your plan when you ask" (`lib/train/coach/coach_place.dart:32`,
    `lib/train/coach/chat_page.dart:2763`).
  - Every starter chip is about training ([bev](../uat/2026-12-17/bev.md), [raj](../uat/2026-12-17/raj.md),
    [zoe](../uat/2026-12-17/zoe.md)).
  - Coach settings says only "Train is not set up yet" ([jo](../uat/2026-12-17/jo.md),
    [rosa](../uat/2026-12-17/rosa.md), [nadia](../uat/2026-12-17/nadia.md), [sam-2](../uat/2026-12-17/sam-2.md)).
- **It has no Health or sleep.** Investigate (a separate Claude feature) said the journal holds no sleep records
  right after Health was connected ([sam-2](../uat/2026-12-17/sam-2.md)).
- **Plan changes it made did not show on the plan.** Training still said "Week 3 of 16" after the coach set a
  12-week block. The 5k date was not shown ([dan-2](../uat/2026-12-17/dan-2.md)).
- **Friction in the chat itself.**
  - Replies take 20–40 seconds ([jo-2](../uat/2026-12-17/jo-2.md), [dan-2](../uat/2026-12-17/dan-2.md)).
  - Return adds a new line instead of sending ([maya-2](../uat/2026-12-17/maya-2.md), [zoe](../uat/2026-12-17/zoe.md),
    [zoe-2](../uat/2026-12-17/zoe-2.md)).
  - Pre-filled text could not be cleared ([jo-2](../uat/2026-12-17/jo-2.md)).
  - The "[cost]" label made testers nervous ([dan-2](../uat/2026-12-17/dan-2.md), [ben-2](../uat/2026-12-17/ben-2.md),
    [rosa-2](../uat/2026-12-17/rosa-2.md)).
  - Unasked lectures about caffeine and training ([zoe-2](../uat/2026-12-17/zoe-2.md)).
- **What it set up did not show.** It gave Bev a walk and a 10:00 check-in, but the walk was not on Today to tick off,
  and the reply opened with "Training isn't set up for you yet" ([bev-2](../uat/2026-12-17/bev-2.md)).
- **No way forward when it fails.** "Something went wrong. Try again", with no reason and no alternative
  ([bev](../uat/2026-12-17/bev.md), [raj](../uat/2026-12-17/raj.md), [zoe](../uat/2026-12-17/zoe.md)). Bev asked for
  a button to today's gentle session instead.

### Ask your journal and Investigate (the other conversational surface)

Rosa and Sam-2 got real answers from Ask and Investigate:
- the heaviest weeks with a chart
- tags in those weeks
- a written comparison with Stressed at 45% against 23%
- a note search for "manager" over 27 days

([rosa](../uat/2026-12-17/rosa.md), [rosa-2](../uat/2026-12-17/rosa-2.md), [sam-2](../uat/2026-12-17/sam-2.md))

Problems they hit:
- Questions were chopped to their first words. This may be the rig's typing.
- Notes were cut off and could not be opened.
- The tag charts had unlabelled bars.
- The newest answer was buried mid-page.
- Investigate cannot read note text.
- Figures disagreed between Ask and Investigate.
- Rosa asked what separates Investigate from Ask.

## (d) What testers loved and want kept

| Feature | Quote | Report |
| --- | --- | --- |
| + button, one-tap log | "Plus, Takeaway, done. That's all I want from it" | [liam](../uat/2026-12-17/liam.md) |
| + button | "Plus, Mood, tap, done. I might actually keep doing this." | [ines](../uat/2026-12-17/ines.md) |
| + button | "the plus button does it in one tap, so fine, it can stay" | [kev](../uat/2026-12-17/kev.md) |
| Hold-to-log sheet (amount, day, time on one sheet; dial drag) | "Logging the wine I forgot was a joy" | [maya-2](../uat/2026-12-17/maya-2.md) |
| Saved-then-Undo pattern | "the 'Saved' bar with Undo told me it worked" | [ines](../uat/2026-12-17/ines.md) |
| Repeat meal | "Logging yesterday's soup took one tap, lovely." | [jo](../uat/2026-12-17/jo.md) |
| Typed food logging | "Telling it what I ate is a dream" | [jo-2](../uat/2026-12-17/jo-2.md) |
| Mood logging | "the nicest mood logger I've tried" | [ellie](../uat/2026-12-17/ellie.md) |
| Before your habits (mood) | Shows anxiety before wine; "only counting, not saying one caused the other" | [ellie](../uat/2026-12-17/ellie.md) |
| Coffee still in you | "excellent: an honest range instead of a fake-precise number" | [maya](../uat/2026-12-17/maya.md) |
| Trends time-of-day ring and weekday heatmap | "told me something true about myself in two seconds" | [marcus](../uat/2026-12-17/marcus.md) |
| Trends depth | "properly good for a numbers person" | [priya](../uat/2026-12-17/priya.md) |
| Chapters | "Chapters nailed it: drinking dropped right around 20 July" | [priya](../uat/2026-12-17/priya.md) |
| CSV/JSON export | "The export alone earns its place" | [priya-2](../uat/2026-12-17/priya-2.md) |
| When you eat | "Three sentences and a chart told me more about my eating than six weeks of logging." | [kemi](../uat/2026-12-17/kemi.md) |
| Letter | "Exactly the Sunday read I had in mind." | [ben-2](../uat/2026-12-17/ben-2.md) |
| Ask / Investigate | "it gave me a proper answer, stress and all" | [rosa-2](../uat/2026-12-17/rosa-2.md) |
| Session player | "The workout player is slick" | [alex](../uat/2026-12-17/alex.md) |
| Gentle session | "ten minutes of breathing and stretching is something even I can manage" | [bev](../uat/2026-12-17/bev.md) |
| Coach plan fix | "it sorted me out properly" | [dan-2](../uat/2026-12-17/dan-2.md) |
| GP report (3 months) | "A GP could read it in a minute." | [gareth](../uat/2026-12-17/gareth.md) |
| Backup screen | "the most honest I've seen" | [nadia](../uat/2026-12-17/nadia.md) |
| Recovery key check | "made me feel looked after" | [chris](../uat/2026-12-17/chris.md) |
| Random check-ins | "Getting nudged was easy, fair enough." | [tom](../uat/2026-12-17/tom.md) |
| Honest, cautious wording and on-device claims | "That matters to a sceptic like me." | [marcus-2](../uat/2026-12-17/marcus-2.md) |
| Previews before sending to Claude | "As an accountant I appreciate that." | [ben-2](../uat/2026-12-17/ben-2.md) |
| Leave-session dialog | "What you did counts." praised as no guilt-tripping | [alex](../uat/2026-12-17/alex.md) |

Testers mentioned the Terminal and Neon themes nowhere. Inferred: the seeded runs used the default theme.

## (e) Words and concepts that confused people

The table counts reports that list the word under "Confusing words" or that complain about it.

| Word or concept | Reports | Note |
| --- | --- | --- |
| Train / "Train is not set up yet" / intake | 10 | jo, jo-2, rosa, rosa-2, nadia, ben-2, marcus-2, raj-2, sam-2, zoe-2. Dan-2 also asked why "Tell your coach about you" came after setup. The tab is called Training; the coach says Train |
| Coach / "Changes your plan when you ask" | 6 | zoe, zoe-2, raj, raj-2, maya-2, rosa-2: "what plan? I don't have one" |
| Units vs Count | 9 | ben, ben-2, marcus, marcus-2, raj, raj-2, sue, sam-2, priya |
| "95 mg" under caffeine | 4 | maya, priya, raj, sam |
| Two different "averages" on one screen | 3 | sue, sam, priya-2 |
| [cost] on coach replies | 7 | dan-2, ben-2, jo-2, raj-2, rosa-2, sam-2, zoe-2 |
| "this build" / "Coming in a later build" | 4 | ben, jo, rosa, ellie, plus marcus' blocker |
| Insights (not visible anywhere) | 4 | marcus, marcus-2, sam, sam-2 |
| check-in (as against logging a mood) | 2 | marcus, marcus-2. The code requires "a mood at a check-in" (`lib/insights/links/mood_copy.dart:42`) |
| "Call it" / "This week's call" / "locks that night" / "Last week" | 2 | lena, lena-2 |
| Findings / "Within the noise" / "no more often than your usual timing of each would give" / "could be tested" | 2 | sam, sam-2 |
| Standing / Unproven / "100 to Showing up" / medals | 1 | alex |
| "a full week borrows a free one" / "effort 12–14 of 20" / "Movement snacks" / "Log it without the player" | 4 | dan, dan-2, alex, bev |
| "Week 3 of 16" or "Week 7 of 16" on day one; "Not logged" before sign-up | 4 | dan, dan-2, alex, bev |
| query / rows / "No rows" / "Show query" / "Pct heavy" / "Counted on this device" | 2 | rosa, rosa-2 |
| Investigate vs Ask | 2 | rosa, rosa-2 |
| "One passage was left out"; notes vs day notes | 2 | ben, ben-2 |
| "Letter" / "Claude in your journal" / Claude | 3 | ben, ben-2, tom |
| "What set it off" / "Who was there 100%" | 3 | priya, priya-2, sam |
| Mood wheel: "Out is stronger", "+ Mixed", "Lifting saves", "Today overall vs Right now", "Can't say" | 2 | ines, ellie |
| "none logged" (a dry day); "by calendar month" | 1 | gareth. The report's "1 month" is a calendar month (`lib/report/report_page.dart:154`) |
| "Private to your account" for a guest; "Journal key kept in iCloud Keychain"; "Nothing is kept anywhere else" | 2 | nadia, chris |
| puffs / items (units of count) | 2 | kev, tom |
| "Ask about heavy days" / "Random check-ins" | 2 | pat, tom |
| "sealed in your journal" | 3 | alex, bev, tom |
| Kitchen / Spend / "Log a shop" | 1 | jo-2 |
| vice (a CSV column) | 1 | priya-2 |

## (f) Notifications and reminders

Asked for:
- **Daytime check-ins on urges.** "a few quiet nudges during the day asking about urges", found and switched on
  ([tom](../uat/2026-12-17/tom.md)). He also wanted it offered after logging, not buried in Settings.
- **A Monday reminder for the weekly guess.** Asked for in both of Lena's runs. Her re-run found only a general habit
  reminder ([lena](../uat/2026-12-17/lena.md), [lena-2](../uat/2026-12-17/lena-2.md)).
- **A nudge when a slow coach reply is ready**, so the user can leave the screen ([jo-2](../uat/2026-12-17/jo-2.md)).
- **Check-ins that the models need, explained.** Marcus's day-after-drinking analysis needs "a mood at a check-in".
  Nothing told him what one is or how to start ([marcus](../uat/2026-12-17/marcus.md),
  [marcus-2](../uat/2026-12-17/marcus-2.md)). This is the clearest case of a notification the statistics need and
  the user never set up.

Would hate, or found noisy:
- **Pat wants the buzzing stopped.** All four switches were already off, yet Settings still shows "Reminder 21:00".
  He asked for one "Turn off all reminders" switch. "if the buzzing keeps up I'd just delete the app"
  ([pat](../uat/2026-12-17/pat.md)). Rig caveat: notifications were off at the phone level from the start.
- **The Watch badge.** A "1" badge on Coach asks Dan to allow sessions on a Watch he does not have, and he cannot
  dismiss it ([dan](../uat/2026-12-17/dan.md)).
- **Reminder settings are wordy.** Four switches, each with a paragraph; "Ask about heavy days" confused people
  ([tom](../uat/2026-12-17/tom.md), [pat](../uat/2026-12-17/pat.md)).
- **Training setup asks about notifications up front.** Bev said Don't Allow ([bev](../uat/2026-12-17/bev.md)).
  Dan and Alex allowed ([dan](../uat/2026-12-17/dan.md), [alex](../uat/2026-12-17/alex.md)).

## (g) Less patient testers against patient ones

**Low patience (nine testers).** They broke on the first dead end, never on depth, because they never went deep.

| Tester | Broke at | Report |
| --- | --- | --- |
| Liam, Ines, Kev | Did not break. + logged in one or two taps. Kev lost one try on the Vape tile | [liam](../uat/2026-12-17/liam.md), [ines](../uat/2026-12-17/ines.md), [kev](../uat/2026-12-17/kev.md) |
| Sue | Achieved, but "had to do the sums myself" | [sue](../uat/2026-12-17/sue.md) |
| Bev | The coach failed first. She nearly quit at "Step 1 of 7" and the 45-minute default. Achieved via setup | [bev](../uat/2026-12-17/bev.md) |
| Tom | No zero-count urge entry; gave up on the craving | [tom](../uat/2026-12-17/tom.md) |
| Pat | Nothing left to switch off | [pat](../uat/2026-12-17/pat.md) |
| Raj | Coach error after 9 actions / 2 minutes. In the re-run, "set up Train" | [raj](../uat/2026-12-17/raj.md), [raj-2](../uat/2026-12-17/raj-2.md) |
| Zoe | Coach error. In the re-run, cigarettes not logged, "go dig through training settings" | [zoe](../uat/2026-12-17/zoe.md), [zoe-2](../uat/2026-12-17/zoe-2.md) |

What the low-patience group shows:
- **What worked was a single obvious control.** The + button.
- **What failed was any answer that needed setup, Settings or interpretation.** None of them found the logo menu,
  Settings toggles, Insights or Ask. Raj, Zoe and Bev went to the Coach tab first because it looked like the place to
  talk. The coach then failed or asked for setup.
- **Sue and Raj wanted a sentence, not a dashboard.**

**Medium patience (ten testers).** They found features after one or two detours, then hit walls inside them:
- Ben found the Letter but it stops at six months (`lib/letter/letter_payload.dart:20`, `[1, 3, 6]`).
- Gareth's "1 month" report gave a wrong low total.
- Marcus found "Before and after" was a placeholder, and saw "0 of 14" days.
- Ellie hit three placeholder views.
- Lena found the game closed until Monday.
- Jo found planning routed to the coach.
- Alex found gym kit missing and a home workout for a gym-goer.
- Chris had a backup but no new-phone guide.

Marcus and Lena are the only testers who gave up or were blocked in both waves.

**High patience (five testers).** They reached real answers, then lost trust over correctness and contradictions:
- Priya's first weekly Wine chart showed 51 glasses where the true figure was about 450
  ([priya](../uat/2026-12-17/priya.md), [priya-2](../uat/2026-12-17/priya-2.md)).
- Sam saw triggers in Trends and Ask, but Insights said "Nothing to show yet"
  ([sam-2](../uat/2026-12-17/sam-2.md)).
- Rosa's Ask and Investigate figures disagreed ([rosa-2](../uat/2026-12-17/rosa-2.md)).
- Dan's plan header disagreed with the coach's block ([dan-2](../uat/2026-12-17/dan-2.md)).
- Nadia's correct recovery-key entry gave no feedback ([nadia](../uat/2026-12-17/nadia.md)).

High-patience runs took 62–85 actions. All five got part or all of what they came for. Each still named
discoverability as a major problem.

**Common ground.** The same coach and logo-menu walls appear in both the medium and high groups.
- Testers with more patience got past the walls.
- Testers with less patience stopped at them.
- The low-patience group never reached the walls.

---

## Open questions for the plan

1. Should the coach see every logged habit by default, with on-device answers where possible? Five testers were told
   "nothing is logged" ([maya-2](../uat/2026-12-17/maya-2.md), [marcus-2](../uat/2026-12-17/marcus-2.md),
   [sam-2](../uat/2026-12-17/sam-2.md), [rosa-2](../uat/2026-12-17/rosa-2.md), [raj-2](../uat/2026-12-17/raj-2.md)).
   Or should it ask once, in the chat, with a yes button?
2. Should Ask, Investigate, Letter, Chapters, Insights and Call it be one conversational front door, or stay separate
   surfaces that the coach links to? Today testers hunt for each one.
3. What is the "today's list" on opening? Candidates from the reports:
   - verdicts ("up from last month")
   - due check-ins
   - the guess window
   - today's session
   - meals to log
4. Which check-ins do the statistical models need? How are they asked for without becoming Pat's buzzing? Does an
   ordinary mood log count as one?
5. Should food planning, the shopping list and meal saving work without Train? Should Train stop being a gate for
   non-training features?
6. Which unfinished or preview features are cut rather than carried as placeholders? Testers named Mood's three
   views, "Before and after", "Claude working" and Call it's Monday-only window.
7. How should resisted urges (a zero-count entry) and per-session units such as "a vape" fit the existing document
   shape?
8. What single source of truth stops screens from contradicting each other? Examples: Trends against Insights, Ask
   against Investigate, the plan against the coach, Food Day against "When you eat" on the day boundary.
