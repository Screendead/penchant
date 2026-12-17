# Gareth: Trends and history

**Persona:** Gareth
**Patience:** medium
**Goal:** Find a summary of his whisky intake and send it to his doctor (GP)
**Outcome:** partly
**Actions taken:** 24
**Session:** simulator UAT 3

## Verdict

"Got there in the end with the three-month one, but if I'd trusted '1 month' I'd have told my GP I'd had one dram all month, and she'd not have believed me."

Would keep using: Yes for logging and the Trends page, which is clear. For the doctor I'd use the 3-month report and walk her through the weekly table. I'd want a proper 'last 30 days' option before I'd trust the report on its own.

## Journey

1. Opened the app. On the front page I saw a 'Trends' card at the bottom: Whisky, last 30 days, 0.3 drams a day. Looked like the right place.
2. Tapped Trends. It showed what I wanted: 9 drams in the last 30 days, 12.6 units, worst day was 2 drams on Wed 18 Nov. Plain and clear.
3. Looked for a way to send that to the doctor. Scrolled to the bottom of Trends: nice charts (mostly 8 to 11pm, most on Wednesdays) but no share or send button anywhere.
4. Tapped 'Units' to see units, since that's what GPs ask about. The chart changed to units, but the boxes at the top still said drams and 0.3 per day.
5. Closed Trends and tried the gear. Scrolled down Settings and found 'Privacy and data', then 'Make a report - PDF'. That was it, though I'd never have thought to look under privacy.
6. The Report page said it was a PDF to show a doctor. Spot on. Ticked Whisky and picked '1 month'.
7. Underneath it said '1 December 2026 to 17 December 2026'. That's not the last month, it's this month so far, 17 days. Most of my drams were in November.
8. Made it anyway. Tidy one page, but it said 1 dram in total. That would give my GP the wrong idea completely. Dry days are coloured solid black and labelled 'none logged', which looks bad at a glance.
9. Went back and picked '3 months' (1 Oct to 17 Dec). This one was useful: 20 drams, 28 units, and a week-by-week table with units. The doctor can read off the last four or five weeks herself.
10. Tapped 'Share PDF'. Nothing happened for a second, then the iPhone share sheet came up with Print, Save to Files, Copy and More. I stopped there, since I could print it or send it on from here.

## What worked

- The Report page states its purpose up front, a PDF for a doctor. Once I found it, I knew I was in the right place.
- The 3-month report is clear and fits on one page: totals, units, a calendar, and a weekly table in drams and units. A GP could read it in a minute.
- It warns you before sharing that the file can't be taken back once it's out. Fair enough.
- The Trends screen gives a straight answer: 9 drams, 12.6 units in 30 days, and when I usually have a dram.
- Notes are left out by default, so my own scribbles don't go to the surgery unless I choose.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Settings > Make a report > Period | '1 month' on the report means the calendar month so far (1 to 17 December), not the last 30 days. My report showed 1 dram when I really had 9 in the past month. Anyone who doesn't read the small date line will send their doctor a wrong figure. There's no 'last 30 days' choice, even though Trends uses 30 days. | [gareth-02](shots/gareth-02-one-month-is-17-days.jpg) |
| major | Your report (1 month) | The 1-month report I made gave a falsely low picture: '1 total dram, 1 of 17 days'. I had to use 3 months to get November in, which means the doctor gets extra weeks she didn't ask for. | [gareth-03](shots/gareth-03-report-only-december.jpg) |
| major | Trends sheet and Settings | Trends gives the exact summary I wanted, but there's no share button on it. The report is tucked away in Settings under 'Privacy and data', which isn't where a normal person would look for 'something to show my GP'. | [gareth-01](shots/gareth-01-trends-no-share.jpg) |
| minor | Report calendar | In the report, days with no whisky are solid black and labelled 'none logged'. Black looks like a warning, and 'none logged' sounds like I forgot to record, not that I didn't drink. A dry day ought to look like a good thing. | [gareth-03](shots/gareth-03-report-only-december.jpg) |
| minor | Trends, Count/Units switch | Switching Trends to 'Units' only changes the chart. The boxes above still say drams and '0.3 per day'. | none |
| minor | Your report > Share PDF | Pressing 'Share PDF' did nothing for a second or so before the share sheet appeared. I nearly pressed it again. | none |

## Confusing words

- "none logged"
- "Days with an entry"
- "by calendar month"
- "Entries (vs Total drams - same number, why both?)"
- "Units, last 7 days ... 35 ml at 40%"
- "Compare" / "Health" chips

## Suggestions

- Add a 'Last 30 days' or 'Last 4 weeks' choice to the report, and make that the default.
- Put a 'Make a report' or share button right on the Trends screen.
- Show dry days in a calm colour, labelled 'none' or 'dry day', not black 'none logged'.
- Put a one-line summary at the top of the report, e.g. 'Average 3 units a week over the last 4 weeks', as GPs think in units per week.
- Make the Units switch change the summary boxes too.

## Possibly the test setup

- The share sheet showed only Preview and More, with no Mail or Messages. That's probably because it's a test phone with no accounts set up, not the app's fault.
- The pause before the share sheet appeared may just be the simulator being slow.

## Setup

Penchant is signed in on Today (Thu 17 Dec) with Whisky and Walks habits and a 30-day Whisky trends chart with history; today's tallies are 0 ("A clear day so far"). No sign-in screen. The app first showed a blank screen for about 30 s after relaunch, then loaded, and the Health seed finished with SEED DONE.
