# Priya: Trends and history

- **Persona:** Priya, a numbers person who wants to see how her habits have changed over time
- **Patience:** high
- **Goal:** Find out whether her drinking and other habits changed, and when
- **Outcome:** achieved
- **Actions taken:** 70
- **Method:** simulator UAT pilot

## Verdict

"Chapters nailed it: drinking dropped right around 20 July and the gym went up. But a weekly chart that first told me the opposite, plus a hidden menu, means I'll be double-checking it against the CSV."

Would keep using: Yes, mainly for Trends, Chapters and the clean CSV export. But I'd cross-check any surprising chart against the export until I trust it to load correctly every time.

## Journey

1. Opened Penchant on Today: a dial plus 8 habit cards (Coffee, Tea, Wine, Beer, Gym, Run, Takeaway, Social media). Tapped Wine. It showed "513 entries", a "Last 30 days: 17 glasses" card and a list of entries, but no long-term chart. Tapping the summary card did nothing.
2. Went back and scrolled Today. Found a "Trends" card at the bottom. Tapping it opened a proper Trends sheet: habit chips, 7D/30D/90D/1Y, Day/Week, Count/Units, totals, average, peak, and a line chart with a rolling average.
3. Picked Wine, 1Y, Week. It showed 51 glasses in the last year and a flat zero until September, then wine "starting" in September. That clashed with the 513 entries on the Wine page. Taken at face value it would have told me I started drinking wine after the job change, which is the opposite of the truth.
4. Picked Beer, 1Y, Week: a clear drop from about 5–6 pints a week to about 1, starting mid-July. That fits the job change.
5. Scrolled down the Beer view: time-of-day wheel ("Mostly 19:00–22:00"), a weekday-by-hour heatmap ("Most on Saturdays") and a "What set it off" chart ("Who was there 100%"). Swiped back up too far and the whole Trends sheet closed. It did remember my last selection when I reopened it.
6. Fast swipes wouldn't scroll the habit chips sideways; a slower drag did. Looked at Gym (up from about 2 to 3 a week from July), Run (August spike, otherwise similar), Takeaway (slowly drifting down), Social media (steady around 500 minutes a week). 1Y is the longest range, though my history is longer.
7. Tried the Coach tab: "Your coach can't be reached from this build".
8. Settings > Privacy and data > "Export my data – CSV, JSON". It spun for about 15 seconds with no message, then the iOS share sheet showed "3 Documents". Saved to Files (On My iPhone). No "done" confirmation back in Penchant.
9. Opened Files: penchant-day-notes CSV (1 KB), penchant-entries CSV (543 KB) and penchant-export JSON (1.3 MB). Opened the entries CSV: a clean table with time, vice, quantity, unit, IDs, triggers, time zone. Wine rows go back to November 2025, so the "zero until September" chart couldn't be right.
10. Back in Trends, switched Wine to Day view: 452 glasses in the last year, clearly about 1.5–2 a day until July, then lower. Switched back to Week: now 450 glasses and the correct shape (about 12 a week falling to about 4 in mid-July). So the first weekly wine chart I saw was wrong and later corrected itself. 513 is all-time entries, so that number is fine.
11. Checked Coffee (flat, about 14 a week) and Tea (slightly up).
12. Settings had shown a "Chapters" preview toggle switched on. I eventually found it by tapping the Penchant logo at top left, which opens an unlabelled menu: Insights, Search, Chapters.
13. Chapters gave me the answer in one screen: "Changed around 20 Jul, give or take a week". Since then: Wine 3.8 a week (down from 12), Beer 1.1 (down from 5.3), Gym 3 (up from 1.9), with small bar charts for both periods.
14. Looked at Insights: it only offers to connect Apple Health, Calendar, Reminders and Places. Didn't connect anything; not needed for my question.
15. Tried once to make the wrong wine chart happen again (Coffee 30D Day, then Wine 1Y Week). It came up correct (450 glasses) both times. Stopped there.

## What worked

- Chapters is exactly the screen I wanted: it found the July change by itself and put the before/after numbers for wine, beer and gym side by side. Brilliant for my question.
- The Trends sheet is properly good for a numbers person: range and day/week switches, totals, averages, peaks, a rolling average with an adjustable window, time-of-day wheel and a weekday-by-hour heatmap.
- Units for alcohol (with the ml and % shown) and caffeine totals are a nice touch.
- The export is real data: a tidy, one-row-per-entry CSV with ISO times and time zones, a separate notes CSV, and a full JSON. Opened straight away in Files as a table.
- "Export my data – CSV, JSON" is clearly labelled and easy to find in Settings.
- Trends remembers which habit and range I was last looking at.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Trends sheet > Wine > 1Y > Week (first view of the session) | The first time I opened Wine in Trends (1Y, Week) it said 51 glasses in the last year, with zero until September. The real figure is about 450, falling in July. It only showed the right numbers after I flipped to Day and back to Week. This nearly gave me the opposite answer to my question, and now I don't fully trust a chart the first time it appears. I couldn't make it happen again later, and I didn't save a screenshot of the wrong version (priya-05 shows the corrected Day view). | [shots/priya-05-wine-day-view-452.jpg](shots/priya-05-wine-day-view-452.jpg) |
| major | Today > logo at top left > Chapters | Chapters, the one screen that actually answers "did anything change around X", is hidden behind the Penchant logo in a menu with no label. I only found it because Settings mentioned it, and even there it's a "Preview" toggle. | [shots/priya-06-chapters-liked.jpg](shots/priya-06-chapters-liked.jpg) |
| minor | Today > Wine habit page | The Wine page only shows the last 30 days and a long list of entries. Tapping the summary card does nothing, and nothing points you to Trends. I had to discover the Trends card by scrolling to the bottom of Today. | [shots/priya-01-wine-only-30-days.jpg](shots/priya-01-wine-only-30-days.jpg) |
| minor | Trends sheet range and habit chips | The longest Trends range is 1 year, though I have more history than that. I can't put two habits (e.g. wine and beer, or total alcohol) on one chart, and I can't mark a date like "new job" to compare before and after. | [shots/priya-02-max-range-1y-no-overlay.jpg](shots/priya-02-max-range-1y-no-overlay.jpg) |
| minor | Settings > Privacy and data > Export my data | Export spun for about 15 seconds with no message, and after saving to Files there was no confirmation in the app that it had worked. I had to go into Files to check. | [shots/priya-03-export-spinner.jpg](shots/priya-03-export-spinner.jpg) |
| minor | Trends sheet | Scrolling back up inside the Trends sheet past the top closes the whole sheet, which threw me out mid-analysis. | none |

## Confusing words

- "Who was there 100%"
- "95 mg" (unexplained figure under "Caffeine, last 7 days")
- "Chapters" (as a menu name, without context)
- "Units" (next to Count, for alcohol)
- "Mostly 08:00–11:00" next to "43% of it before noon"
- "What set it off"

## Suggestions

- Put Chapters somewhere visible (a card on Today or a tab inside Trends), and link to it from each habit page.
- Add a link from a habit page to its Trends view, or make the "Last 30 days" card open it.
- Add an "All time" range, a way to overlay two habits or combine alcohol, and a way to mark a life event on the chart.
- Never show a chart from half-loaded data: show a loading state until the full range is in.
- Show progress text while the export is being prepared, and a confirmation when it's done.
- Explain the small figures (95 mg, "Who was there") with a label or tooltip.
- Don't let an over-scroll inside Trends close the sheet.

## Possibly the test setup

- The wrong first weekly Wine chart (51 glasses, zero before September) may have been the year's history still loading in this test setup. It corrected itself and didn't come back.
- Coach says it can't be reached from this build, so I couldn't try asking it.
- Several taps seemed to be ignored: the logo menu needed two taps twice, the Penchant icon needed two taps after going Home, the Trends card didn't open once right after going back, and fast swipes didn't scroll the habit chips. All of these came straight after another action, so it may be simulator timing rather than the app.
- The Chapters preview toggle was already on in this setup; a normal user may not have it on.
- Ignored the red DEBUG ribbon.

## Setup

Final screenshot shows Penchant (debug build) signed in on Today, Thu 17 Dec, with 7 entries on the dial and habit tiles (Coffee 3, Tea 1, Gym 1, Social media 72 min); no sign-in screen. Health seeding finished (SEED DONE). The Health swipe needed touch_path instead of swipe. The seeder displayed "health: 30/400 days" mid-run.
