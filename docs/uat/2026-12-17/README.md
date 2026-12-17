# Simulated user test, 17 December 2026

## What this was

24 personas covered 8 areas of the app, three per area, at mostly different patience levels (high, medium, low; the persona table is in `tools/uat/uat-personas.js` in the `uat` worktree of the repo).
Each persona was an AI tester that drove the real app on an iOS simulator, against local Firebase emulators seeded with that persona's history, given a goal and no directions.
After the first run, the twelve personas who had tried the coach were run again once the coach could be reached; their reports carry the suffix `-2`.
All twelve re-ran. Nadia also re-ran once her tester was told the account lives only on the local test server (`nadia-2`).

Patience is not spread evenly in every area: Logging and Today has one medium and two low (Maya, Tom, Kev), and Food and Mood each have two medium and one low.

## Personas and outcomes

Goal and patience come from the persona table (`tools/uat/uat-personas.js:28-75`; patience wording at `:20-24`), not from the reports; several re-run reports lack or reword the goal line.

| Persona | Area | Patience | Goal (short) | First run | Re-run | Reports |
| --- | --- | --- | --- | --- | --- | --- |
| Maya | Logging and Today | medium | Fix last night's missed entries; is this week heavier; caffeine at bedtime | partly | partly | [maya](maya.md), [maya-2](maya-2.md) |
| Tom | Logging and Today | low | Note a beaten craving; get daytime check-in nudges | partly | not re-run | [tom](tom.md) |
| Kev | Logging and Today | low | Log one vape | achieved | not re-run | [kev](kev.md) |
| Priya | Trends and history | high | Did habits change around a job change; export to a spreadsheet | achieved | achieved | [priya](priya.md), [priya-2](priya-2.md) |
| Gareth | Trends and history | medium | A last-month drinking summary to show his GP | partly | not re-run | [gareth](gareth.md) |
| Sue | Trends and history | low | Is she drinking more lately | achieved | not re-run | [sue](sue.md) |
| Sam | Insights | high | What leads to late wine; is it linked to sleep | partly | partly | [sam](sam.md), [sam-2](sam-2.md) |
| Lena | Insights | medium | Play the weekly guessing game; how good a judge is she | blocked | blocked | [lena](lena.md), [lena-2](lena-2.md) |
| Raj | Insights | low | Be told one useful thing, in a few minutes | partly | gave up | [raj](raj.md), [raj-2](raj-2.md) |
| Rosa | Claude features | high | Ask her journal plain-English questions, get real answers | achieved | achieved | [rosa](rosa.md), [rosa-2](rosa-2.md) |
| Ben | Claude features | medium | A written summary of his year | partly | partly | [ben](ben.md), [ben-2](ben-2.md) |
| Zoe | Claude features | low | Tell the app her day in her own words instead of tapping | gave up | partly | [zoe](zoe.md), [zoe-2](zoe-2.md) |
| Dan | Training | high | A plan to run 5k in a few months; start today's session | partly | achieved | [dan](dan.md), [dan-2](dan-2.md) |
| Alex | Training | medium | Set up training to fit his lifting; do a session; compare with last time | partly | not re-run | [alex](alex.md) |
| Bev | Training | low | Something easy and gentle today | achieved | achieved | [bev](bev.md), [bev-2](bev-2.md) |
| Jo | Food | medium | Log today's meals; plan the week's dinners and shopping | partly | partly | [jo](jo.md), [jo-2](jo-2.md) |
| Kemi | Food | medium | When does she eat: regular window, weekends, later than she thinks | achieved | not re-run | [kemi](kemi.md) |
| Liam | Food | low | Log a takeaway | achieved | not re-run | [liam](liam.md) |
| Nadia | Account and privacy | high | Start; lock the journal; learn what leaves the phone; be able to restore | partly | partly | [nadia](nadia.md), [nadia-2](nadia-2.md) |
| Chris | Account and privacy | medium | Not lose the journal when switching phones | partly | not re-run | [chris](chris.md) |
| Pat | Account and privacy | low | Stop the reminders, keep the whisky log | partly | not re-run | [pat](pat.md) |
| Ellie | Mood | medium | Record a mood with a note; look back over two weeks | partly | not re-run | [ellie](ellie.md) |
| Marcus | Mood | medium | Does he feel worse the day after drinking | gave up | gave up | [marcus](marcus.md), [marcus-2](marcus-2.md) |
| Ines | Mood | low | Log a mood quickly | achieved | not re-run | [ines](ines.md) |

First run (24): 8 achieved (Kev, Priya, Sue, Rosa, Bev, Kemi, Liam, Ines), 13 partly, 2 gave up (Zoe, Marcus), 1 blocked (Lena).

Re-run of the coach twelve: 4 achieved (Priya, Rosa, Dan, Bev), 5 partly (Maya, Sam, Jo, Ben, Zoe), 2 gave up (Marcus, Raj), 1 blocked (Lena).

## What the re-run shows

The coach now answers, but it cannot see the journal, and outcomes barely moved.

| Persona | First run | Re-run | What changed |
| --- | --- | --- | --- |
| Maya | partly | partly | Coach said she had logged no meals or drinks ([maya-2](maya-2.md)). |
| Priya | achieved | achieved | Did not use the coach; hit the same wrong Wine chart again ([priya-2](priya-2.md)). |
| Sam | partly | partly | Coach said "Nothing is logged"; found Ask your journal for triggers; sleep still unanswered ([sam-2](sam-2.md)). |
| Rosa | achieved | achieved | Coach said she had logged no drinks; Ask and Investigate answered, as in the first run ([rosa-2](rosa-2.md)). |
| Dan | partly | achieved | The one case where the coach changed the result: it added run-walk sessions and a 5k date ([dan-2](dan-2.md)). |
| Jo | partly | partly | Coach logged food from typed text and wrote a meal plan, but said plans save only once Train is set up ([jo-2](jo-2.md)). |
| Ben | partly | partly | Coach said it had nothing from his year; he found the Letter in Settings, as before ([ben-2](ben-2.md)). |
| Lena | blocked | blocked | Did not ask the coach; the game is still closed on a Thursday ([lena-2](lena-2.md)). |
| Marcus | gave up | gave up | Coach said "nothing is logged" ([marcus-2](marcus-2.md)). |
| Raj | partly | gave up | Coach said it could not see his habits and pointed him to Train setup ([raj-2](raj-2.md)). |
| Zoe | gave up | partly | Coach logged one coffee of two and refused cigarettes and screen time as not shared ([zoe-2](zoe-2.md)). |
| Bev | achieved | achieved | The coach gave her a walk and a 10:00 check-in; the walk did not show on Today, and the cost label nearly made her stop ([bev-2](bev-2.md)). |

Moves: one up to achieved (Dan), one up from gave up to partly (Zoe), one down from partly to gave up (Raj), nine unchanged.

Nadia's re-run (account allowed): partly again. She made the account; the app said only that her journal was saved to her address, with nothing on what is uploaded or who can read it. Restore refused to write into an account that already held entries, after she had typed the whole key. App lock asked for the phone's passcode on a simulator without Face ID ([nadia-2](nadia-2.md)).

Why the coach could not see the journal (from code, at `rebuild-groundwork`):

- The coach is sent the habit list only while `seesHabits` is true (`lib/train/coach/talk.dart:460-462`).
- That flag is the "habits" switch in Coach settings, and it reads off unless set (`lib/train/settings/coach_settings_page.dart:367`). The seeded personas had it off.
- With no training profile, Coach settings shows only "Train is not set up yet." and none of the switches (`lib/train/settings/coach_settings_page.dart:268-274`, text at `lib/train/settings/train_settings_page.dart:43`). Sam, Rosa, Jo and Nadia saw exactly that page.
- So replies such as "you haven't logged anything" or "Nothing is logged" (Maya, Sam, Rosa, Marcus) are false statements, made while no training profile exists and the habits share is off.

## Top themes

Ordered by the number of personas who hit each. A persona counts once even if both runs hit it.

| # | Theme | Personas (count) | Reports |
| --- | --- | --- | --- |
| 1 | The coach could not help with the goal. First run: "can't be reached from this build" (Maya, Priya, Sam, Rosa, Dan, Jo, Ben, Marcus, Lena) or "Your coach didn't answer. Something went wrong" (Raj, Bev, Zoe). Re-run: it answered, but said it could not see the journal or that nothing was logged (Maya, Sam, Rosa, Ben, Marcus, Raj, Zoe), or could not save a meal plan without Train (Jo). | Maya, Priya, Sam, Rosa, Dan, Jo, Ben, Marcus, Lena, Raj, Bev, Zoe (12) | [maya](maya.md), [priya](priya.md), [sam](sam.md), [rosa](rosa.md), [dan](dan.md), [jo](jo.md), [ben](ben.md), [marcus](marcus.md), [lena](lena.md), [raj](raj.md), [bev](bev.md), [zoe](zoe.md); re-runs [maya-2](maya-2.md), [sam-2](sam-2.md), [rosa-2](rosa-2.md), [jo-2](jo-2.md), [ben-2](ben-2.md), [marcus-2](marcus-2.md), [raj-2](raj-2.md), [zoe-2](zoe-2.md) |
| 2 | The Coach tab reads as training-only ("Changes your plan when you ask", training prompts), so people were unsure it was the place to ask about habits, food or logging; it never pointed to Ask your journal or the Letter. | Maya, Sam, Rosa, Ben, Raj, Bev, Zoe, Jo (8) | [maya-2](maya-2.md), [sam-2](sam-2.md), [rosa-2](rosa-2.md), [ben-2](ben-2.md), [raj](raj.md), [bev](bev.md), [zoe-2](zoe-2.md), [jo-2](jo-2.md) |
| 3 | A per-reply cost label on coach messages worried people ("am I being charged?"). Several reports guessed it was debug-only; the code shows it in every build, not just debug (`lib/train/coach/chat_page.dart:1018`, and `:1042` for the Terminal theme; format in `lib/train/coach/chat_words.dart:32`). | Sam, Rosa, Dan, Jo, Ben, Marcus, Raj, Zoe (8) | [sam-2](sam-2.md), [rosa-2](rosa-2.md), [dan-2](dan-2.md), [jo-2](jo-2.md), [ben-2](ben-2.md), [marcus-2](marcus-2.md), [raj-2](raj-2.md), [zoe-2](zoe-2.md) |
| 4 | Numbers that were wrong or disagreed: Wine 1Y Week first showed 51 glasses, later 450 (Priya, both runs); "853 kg lifted" for 3 x 15 x 20 kg (Alex); report "1 month" means month to date, giving 1 dram not 9 (Gareth); 34 vs 29 stressed entries and 9.2 vs 8.3 glasses between answers (Rosa); "two coffees" logged as one (Zoe); Food Trends "Today" row is really yesterday (Kemi); two different "averages" on one Trends screen (Sue, Sam, Priya). | Priya, Alex, Gareth, Rosa, Zoe, Kemi, Sue, Sam (8) | [priya](priya.md), [priya-2](priya-2.md), [alex](alex.md), [gareth](gareth.md), [rosa](rosa.md), [rosa-2](rosa-2.md), [zoe-2](zoe-2.md), [kemi](kemi.md), [sue](sue.md), [sam](sam.md) |
| 5 | Trends gives figures with no plain verdict ("up from last month", "above your usual"), and has unlabelled or unclear figures (the "95 mg" under the caffeine total; "over the last 90 days" with 1Y selected; Units switch changes only the chart). | Maya, Sue, Raj, Priya, Sam, Ben, Gareth (7) | [maya](maya.md), [sue](sue.md), [raj](raj.md), [raj-2](raj-2.md), [priya](priya.md), [sam](sam.md), [ben](ben.md), [gareth](gareth.md) |
| 6 | Key features are hidden behind the unlabelled logo menu at top left of Today (Insights, Search, Ask your journal, Letter, Chapters), and Ask, Investigate and Letter are also off by default in Settings. Trends says "Connect Health in Insights" with no link. | Priya, Sam, Rosa, Ben, Marcus, Lena (6) | [priya](priya.md), [sam](sam.md), [sam-2](sam-2.md), [rosa](rosa.md), [rosa-2](rosa-2.md), [ben](ben.md), [ben-2](ben-2.md), [marcus](marcus.md), [marcus-2](marcus-2.md), [lena](lena.md), [lena-2](lena-2.md) |
| 7 | Long privacy text blocks at the coach step of training setup and on the coach-off page; people did not read them. | Dan, Alex, Bev, Rosa, Jo (5) | [dan](dan.md), [alex](alex.md), [bev](bev.md), [rosa](rosa.md), [jo](jo.md) |
| 8 | Tapping a habit card or its summary card on Today does nothing useful (no log action, no link to Trends). | Kev, Maya, Priya, Sam (4) | [kev](kev.md), [maya-2](maya-2.md), [priya](priya.md), [priya-2](priya-2.md), [sam-2](sam-2.md) |
| 9 | The tab bar is dead while the Trends sheet is open: a tab tap changes the page underneath, seen only after Trends is closed. All four reports are re-runs. | Maya, Ben, Lena, Raj (4) | [maya-2](maya-2.md), [ben-2](ben-2.md), [lena-2](lena-2.md), [raj-2](raj-2.md) |
| 10 | A new training plan starts at "Week 3 of 16" or "Week 7 of 16" and marks days before sign-up "Not logged". | Dan, Alex, Bev (3) | [dan](dan.md), [dan-2](dan-2.md), [alex](alex.md), [bev](bev.md) |
| 11 | Time labels on the Day Dial overlap. Also noted in the setup lines of several other reports, where entries cluster just after midnight. | Liam, Ines, Raj (3) | [liam](liam.md), [ines](ines.md), [raj](raj.md) |
| 12 | Return in the coach box adds a new line instead of sending; typed text first missing, then doubled. | Maya, Zoe, Jo (3) | [maya-2](maya-2.md), [zoe](zoe.md), [zoe-2](zoe-2.md), [jo-2](jo-2.md) |
| 13 | Insights shows "Nothing to show yet" / "No findings to test yet" despite months of tagged history; "0 of 14 days with a mood at a check-in" with no explanation of a check-in. | Sam, Marcus (2) | [sam](sam.md), [sam-2](sam-2.md), [marcus](marcus.md), [marcus-2](marcus-2.md) |
| 14 | Mood "More views" (Calendar, Before and after, Your notes) say "Coming in a later build"; nothing shows mood the day after a habit. | Ellie, Marcus (2) | [ellie](ellie.md), [marcus](marcus.md), [marcus-2](marcus-2.md) |
| 15 | No clear account of moving to a new phone or restoring: backup text says the key is in Account (it is under Privacy and data); a guest can save a backup but restore needs an account; the recovery-key check goes silent on a correct answer. | Chris, Nadia (2) | [chris](chris.md), [nadia](nadia.md) |
| 16 | Training setup does not fit the person: no goal asked (5k), no outdoor option, "A gym" offers home kit only and builds a sofa-and-towel plan. | Dan, Alex (2) | [dan](dan.md), [dan-2](dan-2.md), [alex](alex.md) |
| 17 | Single-persona blockers: no way to note a beaten urge without logging a cigarette (Tom); "Call it" opens only on Mondays (Lena, both runs); no way to plan dinners or keep a shopping list without the coach (Jo); Letter stops at 6 months and cannot be shared (Ben); reminders already off with Settings still showing "Reminder 21:00" (Pat); Ask cuts notes off and sent half-typed questions (Rosa); Ask/Investigate cannot use Health sleep (Sam). | Tom, Lena, Jo, Ben, Pat, Rosa, Sam | [tom](tom.md), [lena](lena.md), [jo](jo.md), [ben](ben.md), [pat](pat.md), [rosa](rosa.md), [sam-2](sam-2.md) |

What worked, as reported (for balance; same counting):

| What | Personas |
| --- | --- |
| One-tap and hold-to-log from the + button | Maya, Kev, Liam, Ines, Zoe, Tom, Jo |
| The session player (countdown, timer, clear blocks, honest no-Watch note) | Dan, Alex, Bev |
| Plain, honest privacy and opt-in wording | Sam, Rosa, Nadia, Ben |
| Trends detail views (time of day, weekday heatmap, rolling average) | Maya, Priya, Sam, Rosa |
| Ask your journal and Investigate answers, once found | Rosa, Sam |
| Chapters, the CSV export, the caffeine sheet, Food "When you eat", the mood logger, the Letter | Priya; Priya; Maya; Kemi; Ellie, Ines; Ben |

## Limits of the evidence

- The re-runs are the same personas with the same goals and seeds, not new people. A second look by the same tester profile is not independent.
- The test date is Thursday 17 December. "Call it" opens only on Mondays, so Lena was always going to be blocked.
- The first run's coach could not be reached from the test build ("can't be reached from this build" or "Something went wrong"). First-run coach findings are about the unreachable state, not the coach's answers.
- Nadia's first-run tester would not create the test account. Her re-run did, but restore into a fresh account (one with no entries) was still not tried.
- Screenshots are missing for some reports: Chris's and Liam's reports link screenshots that were not saved (the links are broken); Jo's first run, Kemi and Sam's re-run saved none.
- The DEBUG ribbon is visible in every run.
- "[cost]" in the reports replaces a per-reply figure of a few US cents shown on coach messages.
- The simulator clock read between about 00:15 and 03:50, and seeded "today" entries cluster just after midnight. This skewed Maya's caffeine curve, stopped her logging a morning coffee, and caused the day mismatch Kemi saw.
- Many reports note first taps that did not register, often straight after a sheet opened or closed. Testers flagged these as possibly simulator timing; they are not counted as themes here.
- The Setup lines of Sam's and Marcus's re-runs say preparation was still running, while their journeys describe a working app. Those Setup lines appear stale (inferred).
- The simulators were not signed in to iCloud and had no Face ID or Apple Watch, so iCloud backup, App lock and live heart rate went untested (Nadia, Chris, Dan, Alex, Bev).
- Pat's reminders were already off at the start, so turning them off was not tested.

## Open questions for the plan

- Should the habits share default stay off, and should it be reachable without a training profile?
- Should the per-reply cost label show in release builds?
- Should a Monday run be added so "Call it" can be tested?
- Should a run restore a backup into a fresh account?
