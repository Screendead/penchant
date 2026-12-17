# Ben: Claude features (re-run with the coach answering)

- **Persona:** Ben, an accountant
- **Patience:** medium
- **Goal:** Get a written summary of my year.
- **Outcome:** partly
- **Actions taken:** 42
- **Simulator UAT pilot:** yes

## Verdict

"Once I'd dug it out, the letter was just the sort of thing I wanted. But it was hidden, switched off, and stops at six months when I asked about my year."

Would keep using: Yes, for the letter. I'd come back for a six-monthly one. But I'd want a full-year option and an obvious way in from the main screen, and the coach should point to the letter instead of saying it knows nothing about me.

## Journey

1. Opened the app on the Today screen: a clock dial with today's coffee, beer, wine, cigarettes and walks, and a Trends card at the bottom.
2. Tapped Trends. A sheet opened with totals, an average and a peak for coffee over 30 days. Useful figures, but nothing written.
3. Picked 1Y. The year chart is a dense zigzag that's hard to read. The cards under it ('Mostly 10:00-13:00', 'Most on Wednesdays') still say 'last 90 days' even though I'd picked a year. Each card covers one habit only.
4. Tapped Coach in the bottom bar while the Trends sheet was open. Nothing seemed to happen until I swiped the sheet away. Then the Coach screen was there, about training plans.
5. Typed into Coach: 'Can you write me a summary of how my year has gone?' It said it couldn't, because it had 'nothing from your year to base it on' and Train isn't set up. It offered to set up Train or to take my own rough estimates. There was a '[cost]' next to its reply.
6. Opened the Coach gear, which took me to Settings. Under 'Claude in your journal' I found 'Letter: On request, Claude writes a review of a period you choose.' It was switched off.
7. Switched Letter on. A clear message explained what gets sent and where. I tapped Turn on.
8. Nothing on that settings page said where to go to ask for a letter. I went back to Today and looked at the Trends sheet again. No letter there.
9. Tapped the little coloured logo with the arrow at the top left on a hunch. A menu opened with Insights, Search and Letter.
10. Letter screen: tapped 'Write a letter'. The only periods offered were last month, 3 months or 6 months. No year. I picked 6 months.
11. 'See what will be sent' showed the dates, 1,764 entries, '0 notes, 25 day notes' and every note in full. I tapped Send.
12. A nice animated waiting screen ran for about 15 to 20 seconds.
13. The letter arrived in sections: 'How the months moved' (monthly totals for cigarettes, coffee, beer, wine and walks), 'The back and the river' (it picked up my back-ache and river-walk notes), 'Who was there and when', and 'Worth testing' (back-ache days, darts nights, evenings with friends). At the bottom it said 'One passage was left out.' The letter is saved under All letters.
14. Stopped there. I got a good written summary, but of half a year, not the full year I wanted.

## What worked

- The letter itself is very good. It reads like a proper summary, quotes my own day notes back to me ('Back ached all day', 'Darts night at the club') and gives me monthly figures. Exactly the Sunday read I had in mind.
- It's upfront about what gets sent. I saw every entry count and every note before pressing Send, and the turn-on message explained plainly where it goes and how long it's kept. As an accountant I appreciate that.
- The coach was honest. It refused to make up a summary rather than invent numbers.
- The letter is kept in the app under 'All letters', so I can go back to it.
- The waiting screen with my entries drifting past is rather pleasant.
- The Trends sheet has clear headline numbers (total, average, peak), and the 'Mostly 10:00-13:00' and 'Most on Wednesdays' cards are written in plain English.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Settings > Claude in your journal > Letter | The Letter is exactly what I wanted, but it's switched off by default and only mentioned deep in Settings. Nothing on the main screens tells you it exists. I only found the setting because the coach's 'no' sent me poking about in the gear menu. | [shot](shots/ben-2-03-letter-hidden-in-settings-off.jpg) |
| major | Today screen, top-left logo with the small arrow | The way into Letter is a menu hidden behind the small coloured logo at top left. It doesn't look like a button. After switching Letter on, nothing told me where to find it, and I found it by luck. | none |
| major | Letter > Write a letter > Which period? | No 'last year' option for the letter. I wanted my year, and the longest it offers is 6 months, even though I have a full year of entries. | [shot](shots/ben-2-04-letter-no-year-option.jpg) |
| major | Coach tab | Asked the Coach for a year summary. It said it had nothing from my year to go on and wanted me to set up a training plan, even though the app plainly holds a year of my drinks, coffee and cigarettes. It never pointed me to the Letter, which does exactly this. | [shot](shots/ben-2-02-coach-cant-see-my-year.jpg) |
| minor | Today > Trends sheet, 1Y | With a year selected, the Trends chart is an unreadable zigzag, and the cards under it still say 'over the last 90 days'. It only shows one habit at a time, so I can't see the year as a whole there. | [shot](shots/ben-2-01-year-trends-only-numbers.jpg) |
| minor | Coach chat, header of the coach's reply | A '[cost]' sits next to the coach's reply with no explanation. Am I being charged per message? | none |
| minor | Bottom of the finished letter | 'One passage was left out.' at the end of the letter, with no hint of what was left out or why. | none |
| minor | Letter > What will be sent | '0 notes, 25 day notes'. I don't know the difference between a note and a day note. | none |
| minor | Bottom tab bar while the Trends sheet is open | Tapping Coach while the Trends sheet was open seemed to do nothing until I swiped the sheet away. Later a tap on Today also didn't register first time. | none |

## Confusing words

- Train (as in 'Train isn't set up')
- intake (coach: 'the intake is unfinished')
- notes vs day notes
- One passage was left out
- [cost]
- Claude
- Investigate
- Units vs Count

## Suggestions

- Offer 'Last 12 months' / 'This year' for the Letter, since that's what a yearly review needs.
- Put the Letter somewhere you can see it, such as a card on Today or in Trends ('Read a letter about your last 6 months'), and make the top-left logo look like a menu.
- Once Letter is switched on in Settings, tell people where to find it.
- When someone asks the Coach for a summary of their habits, point them to the Letter instead of asking them to set up training.
- Explain or hide the cost figure on coach replies.
- Say what 'One passage was left out' means, or show it.
- Make the cards under the chart follow the chosen period (1Y), and offer an all-habits year overview.

## Possibly the test setup

- The '[cost]' next to the coach reply may be a test or debug cost display rather than something real users would see.
- The tab taps that didn't register while the Trends sheet was open may be simulator tap timing during animations rather than the app.
- Red DEBUG ribbon in the corner, ignored as instructed.

## Setup

Penchant (debug build) is signed in on Today (Thu 17 Dec) with 5 entries on the dial, habit tiles for Coffee, Beer, Wine, Cigarettes and Walks, and the Trends card visible. prepare.sh took about 15 minutes, past the 10-minute foreground timeout, so I waited on it in the background. The Health seed finished with SEED DONE after Select All and Allow; the first swipe did not scroll, so I redid it from y=1400 to y=300 with a 0.8 s duration.
