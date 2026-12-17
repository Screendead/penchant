# Priya: Trends and history (re-run with the coach answering)

- **Persona:** Priya
- **Patience:** high
- **Goal:** See how her drinking changed over time, and get her data out
- **Outcome:** achieved
- **Actions taken:** 42
- **Simulator UAT:** 2

## Verdict

"The charts told me what I wanted to know, my drinking dropped in July, but only after one screen gave me numbers that were flat-out wrong, and that's the kind of thing that makes me double-check everything."

Would keep using: Yes, probably. The export alone earns its place because I can do my own analysis in a spreadsheet. But I'd check any in-app chart against the CSV before trusting it, until the wrong Wine totals are fixed.

## Journey

1. Opened the app on Today: a 24-hour clock face and eight habit tiles (Coffee, Tea, Wine, Beer, Gym, Run, Takeaway, Social media).
2. Tapped the Wine tile. It said 513 entries in all, but the only summary was "Last 30 days: 17 glasses", followed by a long list of entries by day. Tapping the summary card did nothing, so I couldn't see a longer time range there.
3. Went back and spotted a handle at the bottom of Today. Dragging it up showed a "Trends" card, and tapping that opened a full Trends sheet with habit chips, 7D/30D/90D/1Y, Day/Week and Count/Units.
4. Picked Wine, then 1Y, then Week. The first result was wrong: total 51 glasses in 364 days, a flat zero until September, then a small hump. That made no sense next to the 513 entries.
5. Switched to Beer (1Y, Week): about 5 pints a week until mid-July, then a sharp drop to about 1 a week. Dragging across the chart gave me a weekly readout (for example "26 Jun–2 Jul 5 pints avg 5.3"), so I could pin down when it happened.
6. Scrolled down the sheet and found "Mostly 19:00–22:00", a day-by-hour heatmap ("Most on Saturdays") and a "What set it off" tag chart.
7. Scrolled back up and the whole sheet collapsed back to Today. Opened it again.
8. Swiped the chip row sideways and found "+ Compare" and "+ Health". Turned on Compare with Wine. Now Wine showed as a red line at roughly 12–15 a week, dropping to about 4 in mid-July. That is the complete opposite of the Wine-only chart I'd seen a minute earlier.
9. Picked Wine as the main habit again. This time it said 450 glasses, 8.7 a week, peak 16, with the same mid-July drop. So the first "51 glasses" screen was wrong.
10. Checked Gym: about 2 a week in spring, rising to about 3 a week from June onwards.
11. My answer: my drinking (wine and beer) fell sharply in about mid-July, right when I changed jobs, and gym went up slightly around then too.
12. Went to Settings (the gear) and scrolled to Privacy and data, where "Export my data — CSV, JSON" was easy to see. Tapped it: a spinner for roughly 10 seconds, then the share sheet with "3 Documents". Chose Save to Files and then Save, on "On My iPhone".
13. Penchant gave no message that the save had worked. I opened the Files app myself and found penchant-day-notes (CSV), penchant-entries (CSV, 543 KB) and penchant-export (JSON, 1.3 MB).
14. Opened the entries CSV: a clean table with time, vice, quantity, unit, vice_id, entry_id, triggers, urge, note and time_zone columns, going back to November 2025. I could load that straight into a spreadsheet.

## What worked

- The Trends sheet is genuinely good for someone like me: 1Y by week with a rolling average made the mid-July change obvious at a glance.
- Dragging across the chart to read an exact week with its average is exactly what I want.
- Compare puts two habits on one chart, which helped me see that wine and beer both dropped at the same time.
- The time-of-day and day-by-hour views are lovely extras.
- Units (alcohol units with ml and %) next to the glass counts is a thoughtful touch.
- Export is easy to find in Settings and says up front that it's CSV and JSON. The entries CSV is clean and tidy, with ids, time zone and tags, and goes back over a year.

## Frustrations and roadblocks

| Severity | Where | What | Screenshot |
| --- | --- | --- | --- |
| major | Trends sheet, Wine, right after switching from 30D to 1Y and Day to Week | The Wine trend first showed the wrong numbers: "Total 51 glasses, last 364 days", with a flat zero until September. Later the same view showed 450 glasses and a completely different shape. If I hadn't happened to use Compare I would have drawn exactly the wrong conclusion (that I started drinking wine in September). This kills my trust in every number on that screen. | [shots/priya-2-02-wine-1y-51-vs-513.jpg](shots/priya-2-02-wine-1y-51-vs-513.jpg) |
| major | Trends sheet with Compare plus Wine, while Beer was the main habit | With Compare on, the Wine line clearly contradicted the Wine-only chart I had just looked at, with no hint of which one was right. | [shots/priya-2-03-compare-wine-contradicts.jpg](shots/priya-2-03-compare-wine-contradicts.jpg) |
| minor | Wine habit page, and the hidden Trends card on Today | Each habit's own page only summarises the last 30 days, and tapping the summary does nothing. There's no route from a habit to its longer-term trend. I only found Trends by chance, by dragging up a small handle at the bottom of Today. | [shots/priya-2-01-wine-only-30-days.jpg](shots/priya-2-01-wine-only-30-days.jpg) |
| minor | Trends sheet, scrolling up | Scrolling back up inside the Trends sheet collapses the whole sheet, so I lost my place and had to open it and pick my settings again. | none |
| minor | Trends sheet | There's no "all alcohol" total, and no way to mark a date (like my job change) and compare before with after. I had to judge the change by eye. | none |
| minor | Settings > Export my data | After Save to Files, Penchant showed no message that the export had worked. I had to go into the Files app to check. | none |

## Confusing words

- "vice" as a column heading in the CSV (the app calls them habits)
- "What set it off" with "Who was there 100%" (the bar chart has no axis, so I couldn't tell what it was counting)
- Coffee's unit is "drink" in the CSV but "cups" in the app
- "avg 4.3" in the readout next to "Average 1.0 per week" on the same screen (two different averages, both called average)

## Suggestions

- Fix the Trends numbers so they're always right, or show a clear "still loading" state instead of half-finished totals.
- On each habit's page, add a link from the 30-day card to the full trend.
- Make the Trends handle on Today easier to spot.
- Add a combined alcohol total, and a way to mark a date and compare before with after.
- Show a short "Saved 3 files" message after export, and name the CSV column "habit" rather than "vice".

## Possibly the test setup

- The Home button press didn't take me to the home screen, so I opened the Files app another way. That's probably the simulator, not the app.
- The wrong first Wine trend (51 glasses) may have come from the data still loading after quickly switching ranges. It could be timing in the test setup, but nothing on screen said it was loading.

## Setup

Final screenshot shows Penchant (debug build) signed in on Today, Thu 17 Dec, 7 entries on the dial and tally tiles populated; no sign-in screen. Odd: prepare.sh took about 10 minutes (it ran alongside two other prepare runs) but passed; Health seed completed.
