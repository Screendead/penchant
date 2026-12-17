# Feature map: Trends, history and reports

**This is Claude's proposal, not a decision.** Every verdict below waits for Jack.

Source catalogue: `docs/product/trends-history-and-reports.md`. It has 12 sections (places and menu, the Mac,
Trends, split view, year look-back, Chapters, search, report, export, themes, reduce motion, App lock). Some sections
hold several separate features, so they are split here: **35 features, every one with a verdict.**

Verdict counts: Keep 12, Improve 18, Merge 2, Drop 1, Jack 2. No feature here is Coach-only: each keeps a free screen,
and the coach reaches it as a card.

The five open calls, as named below:

- **Call 1**: whether the current app is frozen meanwhile.
- **Call 2**: how much of the journal the coach sees (recommended: everything after one consent).
- **Call 3**: whether the eight Claude features become abilities of one coach (recommended: yes).
- **Call 4**: whether routine chat requests are handled on the phone, with Claude for open-ended ones (recommended: yes).
- **Call 5**: what the first build runs on (recommended: iPhone and Watch, iOS 26+).

Today the coach reaches nothing in this area: no navigation action, no card it designs, no setting it can change
(`docs/rebuild/today-coach-reach.md:17-22`, `:168`, `:364-379`). So every "coach reaches it" line below is new work.

Short names for evidence: "UAT x" is `docs/uat/2026-12-17/x.md`; "vision" is `docs/rebuild/uat-against-the-vision.md`;
"reach" is `docs/rebuild/today-coach-reach.md`; "catalogue" is the source catalogue above.

## The verdicts

### Places, menu and Settings

| # | Feature | Today | Verdict | Best form in the rebuild | Evidence | Open call |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Places: bar and rail | Today, Training, Food, Coach and a Log button, in a bottom bar or a left rail; each place keeps its scroll | Improve | Opening lands on today's checklist. The coach sits one tap away from every place. Keep place memory and the short fade. Fewer, clearer places; nothing reachable only by luck. | Hidden-feature table, vision:86-104. Zoe found "type what I did" only on the training-looking Coach tab (UAT zoe-2:60). | 3 (if the coach is the front door, Coach stops being a training tab); 5 (the rail only matters on a Mac or iPad) |
| 2 | Penchant (logo) menu | An unlabelled menu at the top of Today: Insights, Search, Chapters, Ask, Letter, sync line | **Drop** | Give each item a real home: Search gets a field, Chapters and the year become cards the coach and Trends show, Ask and Letter become coach abilities. Lost: nothing, once each item has a home. | The most common single obstacle: eight reports call it hidden (vision:121; UAT README theme 6). Found "by luck", "on a hunch", "by poking around" (UAT ben-2:26, marcus-2:49, sam-2:24, rosa:25). | 3 (where Ask and Letter go) |
| 3 | Sync line | "Offline...", "Sending entries...", or "All entries synced" with a time | Improve | Show it only when something is waiting or failed, at the top of the opening checklist. Silent when all is synced. The coach can answer "has everything synced?". | Catalogue "The app's places and menu". No tester mentioned it (inferred: low value while all is synced). | none |
| 4 | Settings page | One page: Account, Habits, Training, Food, Claude, Privacy and data, App, Sign out | Improve | Keep one page. Put every Claude and coach switch in one section (today they are split across two pages). Move "Make a report" out of Privacy. Every setting changeable by asking the coach, with a confirm card. | Coach switches live on Training › Coach settings, not on the Claude page (reach:88-91, :542-543). "I'd never have thought to look under privacy" (UAT gareth, vision:93). The coach cannot change a setting today (reach:168). | 2 (one consent collapses the five share switches); 3 |

### On a Mac

| # | Feature | Today | Verdict | Best form in the rebuild | Evidence | Open call |
| --- | --- | --- | --- | --- | --- | --- |
| 5 | Mac window | Opens wide enough for Today and Trends side by side; remembers size and place | Keep | Same behaviour in the Mac build. | Catalogue "On a Mac". No UAT run on a Mac (UAT README:124 lists what went untested). | 5 (no Mac in the first build if iPhone and Watch are chosen) |
| 6 | Mac Log menu and shortcuts | Log menu lists up to nine habits; Command-1 to 9 log, Command-Option-1 to 9 open the urge sheet | Keep | Same, in the Mac build. Hidden while App lock is locked, as today. | Catalogue "On a Mac"; reach:362 (coach has no part in it, none needed). | 5 |
| 7 | Mac Find and View menus | Command-F opens note search; View lists the places | Keep | Command-F opens the one search (see 25). View follows whatever places remain. | Catalogue "On a Mac". | 5 |
| 8 | Quit waits for sync | Window hides at once; app waits up to about three seconds for entries to reach the server | Keep | Same. It guards against lost entries. | Catalogue "On a Mac". Inferred: the Swift Firestore SDK has the same pending-write risk on quit. | 5 |

### Trends

| # | Feature | Today | Verdict | Best form in the rebuild | Evidence | Open call |
| --- | --- | --- | --- | --- | --- | --- |
| 9 | Trends strip on Today | Habit name, small chart and daily average at the foot of Today; tap or pull up to open Trends | Improve | One plain sentence and an arrow: "Wine: 1.8 a day this month, up from 1.4". Visible without scrolling or a drag handle. Each habit page links to its own trend. Not a checklist item (it asks nothing of the person). | "Just tell me straight"; wants an up or down arrow (UAT sue, vision:67). Found Trends "by chance, by dragging up a small handle" (UAT priya-2, vision:95). Habit page's 30-day card leads nowhere (UAT priya, priya-2). Strip overflows at the largest text (tech-debt `accessibility-and-localization/trends-strip-overflow-at-largest-text.md`). | none |
| 10 | Trends sheet: chart, range, buckets, moving average, figures | One habit; 7, 30, 90 days or 1 year; day or week; moving average; total, average, peak | Improve | Never draw from partial data: show loading until the whole range is in. Add an "All time" range. Over-scroll must not close it. One word for one average. The coach shows it as a card preset to the question ("wine this year, by week") with a link into the full screen. | 51 glasses shown, true figure about 450: "the opposite answer to my question" (UAT priya, priya-2, both major). The sheet watches one live range query per habit (`lib/trends/trends_sheet.dart:578-583`); inferred cause: the first result came from a part-filled local cache. Wants all time (UAT priya). Over-scroll closed the sheet (UAT priya, priya-2). "avg 0.6" against "Average 0.3" on one screen (UAT sue, priya-2). Praised as "properly good for a numbers person" (vision:248). | none |
| 11 | Personal line on the chart | A habit's daily or weekly limit drawn on the chart; "Over your line" count | Keep | Same, in the chart and in the coach's chart card. | Catalogue "Trends", Figures. No complaint in UAT. | none |
| 12 | Reading the chart | Drag readout, arrow keys, screen reader adjust, spoken summary | Keep | Same in SwiftUI, including the spoken summary. | Readout "exactly what I want" (UAT priya-2). | none |
| 13 | Open a day from the chart | A tap shows that day's dial read only (sheet) or moves Today's dial (wide) | Keep | Same. A day becomes a link target the coach can open ("show me 18 November"). | Catalogue "Trends". The coach has no navigation action today (reach:368). | none |
| 14 | When it happens (hour ring) | 24-hour profile from at most 90 days, busiest three hours, share before noon | Improve | Follow the chosen range, or say plainly when it is capped at 90 days. | "Told me something true about myself in two seconds" (UAT marcus, vision:247). At 1Y the card still says "last 90 days" (UAT ben-2, ben). Cap is `hourProfileMaxDays` (`lib/trends/trends_sheet.dart:276-279`). | none |
| 15 | An average week (weekday grid) | Weekday-by-hour grid; names the busiest weekday | Improve | Same as 14: say which days it covers in words that match the range picked. | Praised with 14 (vision:247). Same period mismatch (UAT ben-2). | none |
| 16 | Compare | Up to three other habits as thin lines | Improve | Add a group total, such as all alcohol. The compared lines must load with the same "complete or loading" rule as 10. | No "all alcohol" total (UAT priya, priya-2, sue). The compared Wine line contradicted the Wine-only chart (UAT priya-2, major). | none |
| 17 | Spend and Units views | Priced habits show spend; strength habits show units (alcohol, caffeine) | Improve | Switching to Units must change the figure tiles, not only the chart. Say what a unit is, once. | Units switch left the tiles in drams (UAT gareth). "Units" and "95 mg" not understood (UAT sue, priya). Units praised as "a nice touch" (UAT priya). | none |
| 18 | Health under the line | A chosen Health measure drawn dashed under the habit line (iPhone) | Improve | Keep. "Connect Health" becomes a button that connects, not a pointer to a menu nobody finds. | Trends says "Connect Health in Insights" with no link (`lib/trends/trends_sheet.dart:303`; UAT marcus, marcus-2, vision:88). | none (Health stays on the device; the coach's view of it is call 2) |
| 19 | What set it off | Tagged entries per bucket split by trigger area | Improve | Label what is counted, with an axis or a count. Plain names for areas. | "Who was there 100%" with no axis (UAT priya, priya-2); "What set it off" listed as confusing (UAT priya). | none |
| 20 | Split view | Today and Trends side by side on a wide window | Keep | Same, on Mac and iPad. | Catalogue "The split view". Untested in UAT. | 5 |

### History

| # | Feature | Today | Verdict | Best form in the rebuild | Evidence | Open call |
| --- | --- | --- | --- | --- | --- | --- |
| 21 | The year look-back ("Your <year>") | Swipeable year cards, 1 December to 15 January, at the foot of Insights | **Merge** into one "look back" coach ability with the Letter | In season it is a checklist item ("Your 2026 is ready"). The coach shows the cards and, on request, writes the year in words. The cards stay viewable without the coach. | Ben wanted "a year in words"; the coach said it had "nothing from your year" and the Letter stops at six months (UAT ben, ben-2). Year row sits at the bottom of Insights (UAT lena-2:23). | 2 (the coach must see the year's habits); 3 (Letter becomes a coach ability) |
| 22 | Chapters | Splits history into steady stretches and says what changed; behind Settings › Preview | Improve | Out of Preview. The coach answers "did anything change around X?" with a Chapters card. Add "mark a date" (a job change) and compare before with after. | "Chapters nailed it: drinking dropped right around 20 July" (UAT priya, vision:249). Found only through the Preview toggle (vision:91). Wants to mark a life event (UAT priya, priya-2). Timing on a real journal unproven (tech-debt `unverified-on-device/preview-demos-device-pass.md`). | 2 (the coach can cite chapters only if it sees habits; inferred: chapters can still be worked out on the device and only the result shared) |
| 23 | Chapter names | A private name per chapter, sealed, kept on this device only | Improve | Fold into "mark a date": a sealed, synced life-event marker shown on Trends and Chapters. A new optional collection, so it needs rules and a test. | Catalogue "Chapters", Names (does not sync today). Data shape rule allows optional additions (CLAUDE.md, Hard rules). Inferred: a device-only name is lost on a new phone. | none |
| 24 | Search notes (by words) | Finds words in entry notes, day notes and follow-up answers; tap opens the item | Improve | A visible search field (not behind the logo menu) as the free path. The coach runs the same search on the device and shows matches as a card with counts and links. | Rosa's "manager" search through Ask (27 days) "felt like magic" (UAT rosa:35, :45). Search sat in the logo menu (vision:121). | 4 (the search runs on the phone, with no Claude call) |
| 25 | Search by meaning | Optional on-device model adds up to 10 "close in meaning" notes | **Merge** into the coach's search | Open-ended "find where I felt…" questions go to the coach. Lost: meaning search with no network and no consent. | Catalogue "Search notes" (off by default; "often loose"). No tester used it (inferred from a grep of every UAT report). | 2, 4 |

### Reports and export

| # | Feature | Today | Verdict | Best form in the rebuild | Evidence | Open call |
| --- | --- | --- | --- | --- | --- | --- |
| 26 | The one-page report (PDF) | Pick habits, 1/3/6/12 calendar months, notes on or off; PDF made on device; Share | Improve | Default "last 30 days" and "last 4 weeks"; drop calendar months as the meaning of "1 month". A top line such as "3 units a week over 4 weeks". Dry days calm and labelled "none". Reached by a Share button on Trends and by asking the coach ("make a report for my GP"), which shows the preview and Share. | "1 month" is the month so far: 1 dram shown, 9 true (UAT gareth, major). Label code: `lib/report/report_page.dart:145-155` ("by calendar month"). "A GP could read it in a minute" (vision:257). Preview and share unproven on a device (tech-debt `unverified-on-device/live-activity-app-lock-and-sharing.md`). | none |
| 27 | Export my data | CSV of entries, full JSON, other CSVs and photos, through the share sheet | Improve | Show progress and say when it is done. Write photos as a stream, not all in memory. Startable from a coach card with one button. | "The export alone earns its place" (UAT priya-2, vision:250). 10 to 15 s spinner with no message, no confirmation (UAT priya, priya-2). Every photo held in memory (`lib/account/export.dart:123`; tech-debt `offline-and-write-reliability/export-holds-every-photo-in-memory.md`). | none |
| 28 | Export columns named "vice" | The entries CSV says "vice" where the app says "habit" | **Jack** | Question: may the export's "vice" columns be renamed "habit" in the rebuild, breaking anyone's spreadsheet built on the old names? | "vice" confused a tester (UAT priya-2). Export columns keep "vice" by Jack's rule (CLAUDE.md, Architecture: "export columns keep vice", 2026-11-05). | none |
| 29 | "Export first" before account deletion | Deleting an account offers an export first | Keep | Same. If the coach can start deletion, it shows this offer too. | Catalogue "Export my data". | none |

### Look and feel, and lock

| # | Feature | Today | Verdict | Best form in the rebuild | Evidence | Open call |
| --- | --- | --- | --- | --- | --- | --- |
| 30 | Terminal and Neon themes | Two dark-only themes with their own type and decoration | Keep | Rebuilt as specified in `docs/rebuild/keep-themes.md`, with every corner square in Terminal. The coach can switch theme. | Jack's stated keep (`docs/rebuild/README.md`). Round shapes left in Terminal (tech-debt `design-drift/terminal-theme-keeps-round-shapes.md`). | none |
| 31 | The other eight themes | Paper (default), Midwinter, Deep Freeze, Lava, Abyss, Bloom, Blueprint, Ink | **Jack** | Question: does the rebuild keep only Terminal and Neon plus one plain light theme (needed as the default and for widgets and the Watch, which use Paper today), and drop the rest? | Jack's keep list names only Terminal and Neon (`docs/rebuild/README.md`). Widgets and the Watch use Paper (catalogue "Themes"). No tester mentioned any theme (vision:265). | none |
| 32 | Light or dark choice | Match system, Light or Dark | Keep | Same, shown only for themes that have both. | Catalogue "Themes". | none (its use depends on 31) |
| 33 | Theme decorations and switch-overs | Snow, flurries, press reactions; still under reduce motion | Improve | Keep only what Terminal and Neon draw, such as the Terminal typewriter reveal in the coach. Drop the rest with their themes. | Typewriter reveal in coach messages (reach:201). Inferred: the others go with 31. | none (follows 31) |
| 34 | Reduce motion | Follow system, Reduce or Full; fades replace travel everywhere | Keep | Same. Follow the system by default. | Catalogue "Reduce motion". Day Dial and year dial fade under it (catalogue). | none |
| 35 | App lock | Face ID, Touch ID or passcode on open and after a minute away; covers the app switcher | Improve | Label it "Face ID or passcode" and say what happens without Face ID. Prove it on a device. The coach may turn it on; turning it off always goes through the system check (inferred safety rule, Claude's view). | Label promised Face ID and asked for the passcode (UAT nadia, nadia-2, major). Unproven on a device (tech-debt `unverified-on-device/live-activity-app-lock-and-sharing.md`). A neutral widget and icon are parked (ideas `later/discreet-mode.md`). | none |

## Strongest cross-area merges

| Merge | Features | Why | Evidence |
| --- | --- | --- | --- |
| One "find in my journal" | Search notes (24), search by meaning (25), Ask your journal (Claude features), the mood Journal search (Mood) | Three ways to look for the same words, in three places. One field and one coach ability. | Rosa's note count through Ask (UAT rosa:35). Mood Journal search missed moods without a note (UAT ellie:50). Depends on calls 3 and 4. |
| One "look back" | Year look-back (21), the Letter, weekly review in words (Claude features) | People asked for a year in words and found a six-month letter in a hidden menu. | UAT ben, ben-2. Depends on calls 2 and 3. |
| One "what changed and why" | Chapters (22), Insights, Call it (Insights) | Each answers part of "did something change, and why". The coach can show whichever card fits. | vision:383 (open question 2); UAT priya (Chapters), lena (Call it three levels deep). Depends on call 3. |
| One habit view | Habit page 30-day card (Logging), Trends strip (9), Trends sheet (10) | The habit page shows 30 days and leads nowhere; Trends is found by chance. | UAT priya, priya-2. |
| Share from where you look | Report (26), Trends sheet (10), coach answers | The data a GP needs is on Trends, but Share lives in Settings › Privacy. | UAT gareth (major). |
| One Health connection | Health under the line (18), Insights' Connect cards, the coach's Health share | Three switches for one permission; Trends points at Insights with no link. | `lib/trends/trends_sheet.dart:303`; reach:93-99; UAT marcus-2. Depends on call 2. |
| One coach settings section | Settings › Claude in your journal (4), Training › Coach settings | The two pages disagree about where Claude switches live. | reach:542-543. Depends on calls 2 and 3. |
| Food trends inside Trends | Food Trends (Food), Trends (10) | Two chart screens with the same parts (inferred from the catalogue; not checked in code). | reach:467. |

## What users wanted that does not exist

| Wanted | Evidence |
| --- | --- |
| A plain "up or down from before" sentence, and an arrow on Today's strip | UAT sue (major); vision:67 |
| An "All time" range in Trends | UAT priya |
| A group total, such as all alcohol | UAT priya, priya-2, sue |
| Mark a life event (a job change) and compare before with after | UAT priya, priya-2 |
| A link from a habit's page to its trend | UAT priya, priya-2 |
| A Share or "Make a report" button on Trends | UAT gareth (major) |
| A "last 30 days" report as the default, with a units-per-week top line | UAT gareth (major) |
| An all-habits overview of the year in Trends | UAT ben-2 |
| A year (12 months) in words | UAT ben, ben-2 (the Letter stops at six months) |
| Export progress and a "saved 3 files" confirmation | UAT priya, priya-2 |
| Asking the coach about trends and history at all | Wanted by Priya, Ben, Marcus, Sam (vision:151-152); the coach reaches nothing here (reach:364-379) |
