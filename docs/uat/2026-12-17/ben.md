# Ben: Claude features

**Persona:** Ben, an accountant. Uses the app for daily habit logging.
**Patience:** medium
**Goal:** Get a written review of a past period of his habits, from Claude.
**Outcome:** partly
**Actions taken:** 38
**Simulator UAT:** 2

## Verdict

> "Found what I wanted in the end, a decent letter about my half-year. But it took some digging, it won't do the full year, and I can't print it."

Would keep using: Yes for the letter. He would ask for one every few months, but wants a 12-month option and a way to print or share it before it is really his "Sunday read".

## Journey

1. Opened the app on the Today screen: a clock dial, today's counts, and a Trends card at the bottom. Nothing on the screen mentioned a summary or review.
2. Opened Trends and switched to 1Y. Got solid numbers: 903 cups of coffee over 365 days, 2.5 a day, plus a chart. Below that were two short written lines ("Mostly 10:00-13:00", "Most on Wednesdays"), but they were about coffee only and said "last 90 days" even though he had picked 1 year.
3. Tried the Coach tab. It said "Your coach can't be reached from this build", followed by a long block of small print about what gets sent. A dead end.
4. Went into Settings (the gear) and found "Claude in your journal", with an option called "Letter: Claude writes a review of a period you choose". That was exactly what he wanted. It was off.
5. Switched Letter on. A plain-English box explained what would be sent and that he would see it all first. Pressed Turn on.
6. Settings did not say where to get the letter. Back on Today, he eventually tried the small coloured logo at top left, and a menu opened with Insights, Search and Letter.
7. Opened Letter, then Write a letter. The choices were Last month, Last 3 months and Last 6 months. No full year, so he picked 6 months.
8. Got a clear preview: 18 June to 17 December, 1,764 entries, 25 day notes, roughly 28,000 words, and every note listed. Pressed Send.
9. A dotted animation ran while it wrote. The round magnifier slid over the "Claude is writing your letter" text for a moment. It finished in about 20 seconds.
10. Read the letter: sections called What you wrote about (grandkids, darts nights, walks by the river), Your body in the notes (back ache coming back in November), The whole period (totals for cigarettes, coffee, beer, wine and walks), and three "Worth testing" ideas. At the bottom: "One passage was left out." Tapping it did nothing. No share, print or copy button, and press-and-hold on the text did nothing either. He stopped there.

## What worked

- The Letter feature is what he was after: real sentences about his own life, quoting his own notes back to him.
- Before anything was sent he saw exactly what would go: the dates, the counts and every note. As an accountant he liked being able to check it.
- The permission box was plain English and honest about where his data goes.
- Quick: about 20 seconds to write, with a pleasant animation instead of a spinning wheel.
- Picking up the recurring back ache was useful, and slightly sobering.
- The Trends numbers for a full year (totals, averages, peak day) are clear and correct-looking.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
|---|---|---|---|
| major | Letter > Write a letter > Which period? | The letter only covers up to 6 months. No "last year" or "last 12 months" option, though he has a full year of history and that is what he wanted to read about. | [shot](shots/ben-02-letter-no-year.jpg) |
| major | Settings > Claude in your journal, and the logo menu on Today | Hard to find. Letter is off by default and buried in Settings. Once switched on, nothing says where to go next. It lives behind the small logo at top left, which does not look like a button. | none |
| minor | Coach tab | The coach is unavailable ("can't be reached from this build"), with a wall of small print underneath. He would naturally have asked a coach for a summary. | [shot](shots/ben-01-coach-off.jpg) |
| minor | Bottom of the finished letter | "One passage was left out." appears with no explanation, and tapping it does nothing. Which passage, and why? He wonders what he is not being told. | [shot](shots/ben-06-passage-left-out-no-share.jpg) |
| minor | Finished letter screen | No way to share, print, email or copy the letter. He wants to print it and read it with a cup of tea, or send it to his wife. | [shot](shots/ben-06-passage-left-out-no-share.jpg) |
| minor | Letter > The whole period | Mostly a list of totals ("2954 minutes" of walks, no comma, not in hours). The intro promised "what shifted", but there is little about change month to month, such as whether he smoked less in autumn than in summer. | [shot](shots/ben-05-letter-whole-period.jpg) |
| minor | Trends sheet, below the chart | With 1Y selected, the written lines still say "over the last 90 days", and they cover only one habit at a time. | none |
| minor | Letter writing screen | While the letter was being written, the round magnifier passed over the "Claude is writing your letter" heading and made it unreadable for a moment. | [shot](shots/ben-04-magnifier-over-text.jpg) |

## Confusing words

- "Claude in your journal"
- "Letter" (in Settings it is not obvious this means a written review)
- "One passage was left out"
- "Worth testing"
- "Investigate"
- "Units vs Count"
- "finished for the day" (tag)
- "this build"

## Suggestions

- Add a "Last 12 months" or "This year" option to the letter.
- Show a Letter or "Your year in words" card on the Today screen or in Trends, and after switching Letter on in Settings, take the user straight to it.
- Make the top-left logo look like a menu, or move Insights, Search and Letter somewhere more visible.
- Explain "One passage was left out", or let him tap it to see why.
- Add Share, Print and Copy to the finished letter.
- Have the letter compare periods (first months against last months) rather than only listing totals, and show long walk times in hours with commas.
- Keep the magnifier animation clear of the heading text.

## Possibly the test setup

- Coach says "Your coach can't be reached from this build". This is likely a test-build setting rather than a real fault.
- The red DEBUG ribbon was ignored as instructed.

## Setup

Final screenshot shows Penchant signed in on Today (Thu 17 Dec, 5 entries on the dial, tiles for Coffee, Beer, Wine, Cigarettes, Walks, Trends card), no sign-in screen. Odd: prepare.sh took about 10 min, and the Health permission sheet needed a slower touch_path to scroll to Allow (the swipe did not scroll). The relaunch via simctl needed a re-issue through the busy-run hook.
