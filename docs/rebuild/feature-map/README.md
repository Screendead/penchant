# Feature map: the whole proposal

**Claude's proposal, not a decision.** Everything here is a recommendation that waits on Jack. Jack answered the five
calls on the rebuild's shape on 2026-12-17, each as recommended (section 7), so the "Moves with the calls" items in
section 4 now hold. The 18 questions in section 6 are still open; question 3 is settled by the first-build call
(the Mac comes later).

The area maps hold the evidence. This page cites them, and it cites the original evidence where it settles a
disagreement between them. "Inferred" marks Claude's reasoning rather than something a report or the code shows.

| File | What it covers |
| --- | --- |
| [logging-and-today.md](logging-and-today.md) | Habits, the Log button, Today, the Day Dial, urges, check-ins, reminders, widgets, Siri, Watch logging |
| [training-and-coach.md](training-and-coach.md) | Setup, the programme, the player, Watch workouts, progress, the coach and its actions |
| [claude-features.md](claude-features.md) | The eight Claude features, the Claude gate, two server jobs |
| [food-and-kitchen.md](food-and-kitchen.md) | Meals, saved foods, kitchen, meal plan, shopping, households, children, weight, meal guide |
| [insights.md](insights.md) | The Insights engine, findings, experiments, weekly review, Call it, the year |
| [mood.md](mood.md) | The mood wheel, prompts, history, Journal, placeholder views, mood findings |
| [trends-history-and-reports.md](trends-history-and-reports.md) | Places and menu, Mac, Trends, Chapters, search, report, export, themes, App lock |
| [account-privacy-and-platform.md](account-privacy-and-platform.md) | Sign-in, guests, keys, backup, export, offline, Settings, diagnostics, Mac and Watch apps |
| [what-the-app-needs.md](what-the-app-needs.md) | Every input the app needs, when, and whether it is a checklist row, a notification or never asked |
| [debt-lessons.md](debt-lessons.md) | 12 root causes in the debt register and a testable design rule for each |

## 1. The proposal in one paragraph

Most of what Penchant does is worth keeping. Of 211 mapped rows, 151 are Keep or Improve. What fails is how people
reach it: the logo menu, Preview switches and Train-shaped gates hid features from testers
([UAT README](../../uat/2026-12-17/README.md), themes 1, 6 and 7; [uat-against-the-vision.md](../uat-against-the-vision.md) (a)).
So the proposal keeps the engines and the data and merges the surfaces. Opening the app shows **one checklist** of what
it needs today. Train's inbox already works this out on the phone (`lib/train/home/home_model.dart:337-348`); the
checklist widens it to the whole app. **One logging pipeline** takes taps, Watch, widgets, Siri and words. **One
check-in** feeds the models and is the main notification left. Five more merges each make one of: an insights engine
every screen reads, a weekly card, a notes Journal, a consent page, and a profile with no training gate on food or the
coach. The coach becomes the front door. It reaches every free screen through cards and links, and does by talk what
the UI does (rule 3 in [debt-lessons.md](debt-lessons.md)). Each screen stays as the free, fast path. Only three
things are cut outright. Each is a way of hiding something, not a feature.

## 2. Verdicts by area

A row is one feature or one part of a feature. Some areas split a catalogue section into several rows. Many features
are mapped in two areas, for example households, App lock, export, Settings, the year look-back, Say it, the Mac rows,
Tonight, the session card, the last-night line and mood findings. So rows are not a count of distinct features.

| Area | Rows | Keep | Improve | Merge | Coach | Drop | Jack |
| --- | --- | --- | --- | --- | --- | --- | --- |
| [Logging and Today](logging-and-today.md) | 50 | 20 | 15 | 10 | 3 | 0 | 2 |
| [Training and coach](training-and-coach.md) | 29 | 11 | 13 | 4 | 0 | 0 | 1 |
| [Claude features](claude-features.md) | 14 | 2 | 3 | 6 | 3 | 0 | 0 |
| [Food and kitchen](food-and-kitchen.md) | 20 | 2 | 13 | 3 | 1 | 0 | 1 |
| [Insights](insights.md) | 19 | 5 | 8 | 4 | 0 | 0 | 2 |
| [Mood](mood.md) | 22 | 5 | 6 | 8 | 1 | 1 | 1 |
| [Trends, history, reports](trends-history-and-reports.md) | 35 | 12 | 18 | 2 | 0 | 1 | 2 |
| [Account, privacy, platform](account-privacy-and-platform.md) | 22 | 6 | 12 | 1 | 0 | 1 | 2 |
| **Total** | **211** | **63** | **88** | **38** | **8** | **3** | **11** |

Insights also has 7 sub-rows, not counted above: 3 Jack, 2 Keep, 1 Improve, 1 Merge. Claude features raises 3 Jack
questions outside its table. Section 6 counts all of these.

**Label differences, kept as each owner wrote them.** Say it to log is "Coach" in logging (rows 33-34) and "Merge" in
Claude features (row 12). Suggested tags from notes are "Coach" in logging (row 15) and "Improve" in Claude features
(row 3). Mood findings on Insights are "Merge" in Insights (row 14) and "Jack" in mood (row 18). In each pair the
outcome is the same; only the label differs.

**What "Coach" means.** Training gives no row "Coach", because the coach needs a verified email and has a daily cap
([training-and-coach.md](training-and-coach.md), "How to read this"). The other areas use it. They agree once one rule
holds: a feature may become coach-only if it already needed Claude, keeps one free row in the UI, or was never built.
All 8 Coach rows meet that rule. Food's buying level (row 12) keeps a Settings row. Mood's "Your notes" (row 16) is an
unbuilt placeholder, and it exists only if the coach may read notes. The other six were Claude features already.

## 3. Cross-area merges, reconciled

| Merge | What joins | Where owners disagreed, and what Claude chose |
| --- | --- | --- |
| **One opening checklist** | Today, Train's inbox, first log, guest warning, heavy-day question, session card, Tonight, weekly card, Call it, weigh-in, key and backup cards, refused changes | Logging row 22 and trends row 21 put information cards on the checklist. Insights rows 1 and 5 say "information, not a task". **Chosen:** the checklist holds only things to do or answer, so every row can be ticked off. Information (last night's sleep, a new finding, "your year is ready", a sync problem) sits in a short strip under it. An item that needs no action cannot be ticked (inferred, from the vision's "what the app needs from you"). Tonight: logging row 47 says households only, food row 16 says everyone with a plan. **Chosen: food's.** Food testers found nothing about food on Today ([jo](../../uat/2026-12-17/jo.md), [kemi](../../uat/2026-12-17/kemi.md)). Food's day: food row 5 folds the Day view into Today; logging row 44 has the day line open Food. **Chosen:** Today shows the day's meals and protein, and a tap opens the full nutrient day in Food. Which call it rests on: [what-the-app-needs.md](what-the-app-needs.md) (group A) says the checklist rests on routine requests being handled on the phone. **Chosen:** it does not. The checklist involves no chat and is worked out on the phone, as the inbox is today (`home_model.dart:389-551`; inferred). Whether the coach writes rows into it depends on how much the coach sees. |
| **One logging pipeline** | Log fan, amount sheet, widgets, Control, Siri "log one", Watch, menu bar, Say it, the coach's `log_habit` and `log_meal`, food logging | No disagreement. Say it's checks join the coach's path: one entry per amount said, the far-above-usual warning, a review card. Zoe's two coffees were saved as one ([zoe-2](../../uat/2026-12-17/zoe-2.md)). Earlier days: a checklist row ("Nothing logged Tue and Wed. Tell me?") and the coach by talk (Claude features row 12 and logging row 34 together). |
| **One label reader** | Read a label; the coach's label photos | Logging row 32 merges into one reader on the phone. Food row 2 keeps photos going to the coach. **Chosen:** one on-phone reader for drinks and food; the coach gets a photo only when that reader fails or the photo is a meal. |
| **One check-in** | Random urge check-ins, mood check-in prompts, the next-morning training check; the coach's own check-ins share its budget | Logging's merge includes the coach's check-ins; training's leaves them out. **Chosen:** random and mood check-ins become one prompt within one daily budget. The coach's check-ins share the budget and the off switch, but stay separate records. A model counts an answer only near a randomly drawn moment (`lib/insights/links/link_streams.dart:78-81`). A moment the coach picks is not random (inferred). On the checklist: mood row 9 says a due check-in stays until the end of its day. Logging row 26 says only while it still counts. **Chosen: only while it still counts** (today, 60 minutes). This changes if Jack lets late or self-logged moods count (section 6). |
| **Notifications that stay** | Check-ins, session time, the coach's check-ins, "Still there?", experiment rule, "Still going?" | [what-the-app-needs.md](what-the-app-needs.md) drops the next-morning check's 09:00 notification. Training rows 15 and 27 keep it. **Chosen: keep it.** An unanswered check counts as fine and is asked only 12 to 48 hours after (`lib/train/plan.dart:44-62`). A missed bad morning is lost to the plan's model for good, which is the kind of check-in Jack's brief keeps. The 48-hour gone-quiet notice: training keeps it while the coach runs the plan; the inventory drops it. **Chosen: drop.** It serves no model. The daily reminder goes to Jack (section 6). |
| **One insights engine and day model** | Insights' day and span rules; Trends; Ask and the deep look; mood findings; the planned next model; the weekly review | No disagreement. Every screen and the coach read one engine. Sam got three different trigger answers from three screens ([sam-2](../../uat/2026-12-17/sam-2.md)). Rule 1 in [debt-lessons.md](debt-lessons.md) makes this testable. |
| **One weekly card** | Last week, Last week in words, the coach's weekly grade, Call it's scoring, mood's month review | No disagreement. A Monday checklist row, written by the coach if the Claude features become one coach; the free figures card if not. |
| **One look back** | Your year, the year look-back (one screen, described twice), the Letter | Insights row 17 and trends row 21 merge them. Claude features row 11 keeps the Letter's own page. **Chosen:** the Letter keeps its page and preview. The year cards stay viewable without the coach. In season, both are offered from the information strip. |
| **One Journal and search** | Entry notes, day notes, mood notes, follow-up answers; note search; the mood Journal; search by meaning goes to the coach | No disagreement. Testers met "notes" and "day notes" as two things ([ben-2](../../uat/2026-12-17/ben-2.md)). One tag vocabulary for moods, entries and day notes (mood row 4). |
| **Calendar suggestion as a tag** | Logging row 14; insights row 18 | Logging merges it into the coach. Insights keeps it in the tag step. **Chosen: insights'.** It works with no coach consent, and the coach may also suggest it. Both hang on whether Calendar stays an input (section 6). |
| **One consent and privacy page** | Claude switches, the coach's shares, "What leaves the device", backup and diagnostics notes | No disagreement on the page. Its contents depend on how much the coach sees. |
| **Coach and Settings** | Trends rows 4 and 35; account rows 14 and 16 | Trends lets the coach change every setting and turn App lock on. Account keeps security settings in the UI only. **Chosen: account's.** The coach can change any setting except App lock, keys, sign-out and deletion; for those it links to the page. One rule for every security control is easier to hold than an "on, not off" rule (inferred). |
| **One profile, no Train gate** | Setup, the intake, food answers, buying level, meal guide, onboarding | No disagreement. The server refuses kitchen and plan actions without a training profile (`functions/coach_talk.js:1950-1953`). Jo's plan never saved ([jo-2](../../uat/2026-12-17/jo-2.md)). Rule 4 in [debt-lessons.md](debt-lessons.md). |
| **One household** | Food's households; account's households | No disagreement. Food owns it. The coach opens the pairing page as a card; it never pairs. |
| **Widgets** | Training row 19 (one Today widget); logging rows 35-36 (keep as is) | **Chosen:** keep the log and last-week widgets as they are, the free fast path. The standing widget becomes a "next on your list" widget beside them. This is Claude's reading; neither owner proposed it. |
| **Siri** | Logging row 38; Claude features row 10; training row 22 | **Chosen:** keep "Log wine in Penchant" with no coach. Join "Tell my coach" and "Ask Penchant" into one phrase that goes to the coach and never closes a running session ([siri item](../../../tech-debt/offline-and-write-reliability/siri-tell-my-coach-ends-a-running-session.md)). The join depends on whether the Claude features become one coach. |
| **Export column names** | Trends row 28 (Jack); account row 12 (rename) | **Chosen: Jack's question.** Account's rename overturns Jack's recorded rule that export columns keep "vice" (CLAUDE.md, 2026-11-05). |
| **Places** | Insights row 1 (a new "Patterns" place); trends row 1 (fewer places) | **Chosen:** Patterns, Trends and the Journal share one labelled History place (section 4). Each habit's page and coach cards link straight into it. |

## 4. The shape that results

**Holds whatever Jack decides on the five calls:**

- **Today**, the opening place. It shows three things, in order:
  - The checklist: due check-ins still in their window, today's sessions and owed ones, the next-morning check and
    feedback, yesterday's gaps, a question about yesterday after a heavy day, the weigh-in on its day, Monday's weekly
    card and Call it if kept, an experiment's rule, tonight's dinner, a re-test due, setup and permission rows when
    first useful, key and backup, verify email, refused changes, and guest expiry if guests stay. The list is worked out
    on the phone ([what-the-app-needs.md](what-the-app-needs.md), group A).
  - A short information strip.
  - The day: the Day Dial with mood petals, habit tiles with a visible +1, meals and protein, and the session.
- **The Log button**, on every screen. It opens the fan: habits, urge, workout, weight, mood, food, and "type or say
  it". Every way of logging writes through it (merge 2).
- **The coach**, one tap from every screen. Its messages carry cards: confirm cards, charts, links that open a page or
  a day, and buttons. It does by talk what the UI does, through the same action functions. Security controls stay in
  the UI.
- **History**: Trends (habits, nutrients, mood, weight), each habit's page, Patterns (findings, what changed and when,
  experiments), the Journal and search, the year, report and export.
- **Training**, for people who chose it: the plan, the player, progress, training settings.
- **Food**, for people who chose it: foods, the full day of nutrients, kitchen, meal plan, shopping list, when you eat,
  weight, and the household.
- **Settings**: one page. All coach switches sit in one section. It holds a plain "What leaves the device" page and one
  "Turn off all reminders" switch.
- **Notifications**: the one check-in, session time, the coach's check-ins, "Still there?", the experiment rule,
  "Still going?" and the next-morning check. Nothing else.
- **Themes**: Terminal and Neon, built from [keep-themes.md](../keep-themes.md), plus whatever Jack decides about the
  other themes.

**Moves with the calls** (details in section 7):

- **How much the coach sees.** This sets whether the coach can write checklist rows from the journal and read notes,
  urges and mood. It also sets whether consent is one item or a list of switches.
- **One coach for the Claude features.** This sets whether Ask, the deep look, the Letter, tags and the weekly
  paragraph are coach abilities, or pages the coach links to.
- **Routine chat on the phone.** This sets whether "two coffees", "I had this" and "move Friday's session" work offline
  and without the daily cap.
- **First build.** This sets whether the Watch rows ship first and whether the Mac rows wait.

## 5. The Drop list

**Dropped outright (3).**

| What | Area, row | What is lost |
| --- | --- | --- |
| The unlabelled Penchant (logo) menu | [trends](trends-history-and-reports.md) 2 | Nothing, once Search, Chapters, Ask, Letter and Insights each have a labelled home. It was the most common single obstacle in the test (UAT theme 6). |
| Settings › Preview | [account](account-privacy-and-platform.md) 17 | Trying a half-built feature on one device. A developer build can do that (inferred). Each preview feature has its own verdict. |
| The Mood switch (the gate, not mood) | [mood](mood.md) 1 | Hiding mood on one device. Being asked for moods stays optional. |

**Lost inside another verdict.**

| What | Area, row | What is lost |
| --- | --- | --- |
| Search by meaning on the phone | [trends](trends-history-and-reports.md) 25 | Meaning search with no network and no consent. No tester used it. |
| Full-screen "Claude is working" growth and its animation | [claude](claude-features.md) 2 | The animation Ben liked. The status lines, timer and Stop stay. |
| The Tag older notes page | [claude](claude-features.md) 5 | A page you can start without the coach. If the features stay separate, this becomes Improve and the page stays. |
| "Your notes" mood placeholder | [mood](mood.md) 16 | A view nobody used. It is dropped only if the coach may not read notes. |
| The Cookbook page | [food](food-and-kitchen.md) 13 | Nothing. It is derived, and it becomes a picker in the plan. |
| Copy as text on Insights | [insights](insights.md) 13 | A separate button. It joins the share path. |
| Account's photo address field | [account](account-privacy-and-platform.md) 4 | A field that puzzled Nadia. |
| The Feeling area of the trigger tree | [mood](mood.md) 7 | A second way to say how an entry felt. Old Feeling tags stay readable. |
| Device-only chapter names | [trends](trends-history-and-reports.md) 23 | Nothing. They become synced "mark a date" markers, a new optional collection. |
| Notifications: weekly review ready, gone quiet, intake re-ask, heavy-day prompt and the weigh-in (each now a checklist row, or notified only if asked) | [what-the-app-needs.md](what-the-app-needs.md) group C; [food](food-and-kitchen.md) 18 | Being told at a set time. The checklist asks on the next open instead. |
| The Mac background sync helper | [account](account-privacy-and-platform.md) 20 | Nothing, if a Swift app needs no headless engine (inferred). Mac only. |
| Renaming habits "Habit A" in the weekly text | [claude](claude-features.md) 7 | A privacy step. It goes only if the coach sees everything. |

**Cut only if Jack says so** (section 6): Call it, food spend, Places and photo history, the Calendar and Reminders
sources, the eight other themes, guest accounts, the standing number, and the daily reminder notification.

## 6. Questions for Jack

Each stands alone. "Lean" is Claude's view, never a decision. Questions 6, 17 and 18 were raised on this page or in
[what-the-app-needs.md](what-the-app-needs.md); no area owner gave them a Jack verdict. The rest come from the area
maps.

| # | Question | Today | Options and their cost | Claude's lean | If Jack does nothing | Evidence |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | Should the rebuilt app have guest accounts, used without an email? | A guest keeps a full journal but cannot restore it, use any Claude feature or the coach, and may be erased after 30 days. | **Keep:** warn at the start that a lost phone loses the journal; guests get the free screens only, plus any coach help that runs on the phone without Claude, if routine requests are handled there. **Drop:** no trying the app without an account; Apple sign-in asks for little. | Drop. In a coach-first app a guest gets little of the main way in. Guests mostly serve testing (inferred). | Guests stay, with no Claude. | [account](account-privacy-and-platform.md) 3; [claude](claude-features.md) questions; [nadia](../../uat/2026-12-17/nadia.md); `functions/index.js:395-400` |
| 2 | Should the daily server job that finds data left by erased guest accounts start deleting it? | It has counted that data, and never deleted it, since it was built. | **Go live:** the data is removed. **Stay dry:** it stays in the database. | Go live if guests are dropped, once the count has been checked. | Data stays. | [claude](claude-features.md) 14; [keep-server-contract.md](../keep-server-contract.md) |
| 3 | Is the Mac app in the first build, later, or never? | A Mac app with a menu bar logger, keyboard logging and a background helper. No tester used it. | **First build:** more work before anything ships. **Later:** Mac users wait. **Never:** the menu bar and keyboard logging are lost. This is the first-build call put another way. | Later, after iPhone and Watch. | Decided with the first-build call. | [account](account-privacy-and-platform.md) 20; [mac-quit item](../../../tech-debt/unverified-on-device/mac-quit-waits-for-sync.md) |
| 4 | Does a daily "Anything to add to today?" notification stay? | Opt-in, at 21:00. | **Keep it opt-in:** people chose it themselves. **Drop it:** a morning checklist row, "anything to add to yesterday?", replaces it. | Drop. Notifications are kept for what the models need. The logging owner leaned the other way: people opt in to it. | It stays opt-in. | [logging](logging-and-today.md) 27; [pat](../../uat/2026-12-17/pat.md); `lib/reminder/daily_nudge.dart:23-26` |
| 5 | May Penchant show resisted urges back to the person? May it show a plain line such as "a bit above your usual" on Today and Trends? | The app never praises or scolds and shows no streaks. It shows no urge counts and no comparison sentence. | **Both:** answers Tom's "it only shows my failures" and Sue's "just tell me straight"; presses on the no-praise rule. **Either alone.** **Neither:** the rule stays strict. | Both, as plain counts and comparisons, with no praise words. | Neither is built. The Trends sentence ("up from 1.4") waits on this. | [logging](logging-and-today.md) 50; [trends](trends-history-and-reports.md) 9; [tom](../../uat/2026-12-17/tom.md), [sue](../../uat/2026-12-17/sue.md) |
| 6 | May each habit tile carry a visible +1 button that logs one? | "A tile logs nothing." A tap opens an entries list that leads nowhere. | **Yes:** a tap on the tile still opens the habit's page; the +1 logs. More reach, small risk of logging by accident. **No:** tiles log nothing; logging stays in the Log button. | Yes. It reverses a stated rule, so it is asked here. | Tiles log nothing. | [logging](logging-and-today.md) 19; [kev](../../uat/2026-12-17/kev.md); `lib/vice_tracker.dart:882-884` |
| 7 | Does training keep its 0 to 1000 standing score and named levels? | Score, eight levels, week streaks, owed sessions and medals. | **Keep all:** the one tester who saw the levels found them confusing. **Keep streaks, owed sessions and medals; drop the number:** simpler; the coach still holds people to their word. | Drop the number and keep the rest. | All stays. | [training](training-and-coach.md) 18; [alex](../../uat/2026-12-17/alex.md) |
| 8 | Is food spend worth keeping? | "Log a shop", from a receipt or typed, and a Spend tab against the weekly budget. Nobody used it. | **Keep:** one "Log a shop" row and a weekly total on the meal plan, with no tab. **Cut:** the coach loses the weekly totals; old spend data stays readable. | Keep it small, as described. The evidence is thin either way. | The Spend tab stays. | [food](food-and-kitchen.md) 14; [jo](../../uat/2026-12-17/jo.md) |
| 9 | The milk ladder is a clinician-set step for a child with a milk allergy, recorded in the household's settings. If it stays, should its step change what the meal plan allows? | The step is stored and never relaxes anything. | **Make it act:** the plan follows the step. **Stop asking:** the field goes. | Either, but never a field that does nothing. | A stored field with no effect. | [food](food-and-kitchen.md) 17; [milk-ladder item](../../../tech-debt/food-and-household/milk-ladder-never-relaxed.md) |
| 10 | Are Calendar, Reminders, Places and photo history worth rebuilding as inputs? | Read on the phone only, for Insights and the tag step. No tester connected any. | **Keep each:** more work, more permissions. **Drop:** their findings go; Daylight falls back to the time zone's city. | Decide from Jack's own use, which counts more here than the test. | All are rebuilt. | [insights](insights.md) 2, 10, 18; [inputs-inventory.md](../inputs-inventory.md) (open question on these inputs) |
| 11 | Should Insights also show plain descriptions with no statistical test behind them, clearly labelled? | Only tested findings show. Everything else is refused. | **Add the tier:** testers get the plain answers they asked for, with a risk of being read as causes. **Keep the bar:** findings stay rare and honest. | Add it, labelled "description, not a finding". | Plain answers stay missing. | [insights](insights.md) 6; [raj](../../uat/2026-12-17/raj.md), [sam](../../uat/2026-12-17/sam.md) |
| 12 | Keep "Call it", the weekly game of guessing each habit's total? | Preview, Monday only. No tester completed it. | **Keep:** a Monday checklist row, a guess any day that week, a first score from past weeks at once, calls in backup. **Cut:** the calibration score is lost. | Keep, with those fixes. Lena was blocked by the Monday window, not the idea. | A preview nobody reaches. | [insights](insights.md) 16; [lena](../../uat/2026-12-17/lena.md); `lib/call_it/calls.dart:145-150` |
| 13 | Should moods a person logs themselves count toward "mood the day after a habit"? | Only moods answered within 60 minutes of a random check-in count. Marcus logged moods for three weeks and saw "0 of 14". | **Check-ins only:** cleaner statistics, slower answers. **Also self-logged, adjusted:** answers sooner, with a bias to correct. | Also count them, adjusted, and say on the result what counts. | Check-ins only. | [mood](mood.md) 18; [marcus](../../uat/2026-12-17/marcus.md); `lib/insights/links/link_streams.dart:78-81` |
| 14 | May the export's "vice" columns be renamed "habit"? | Jack's rule since 2026-11-05: export columns keep "vice". A tester was confused by them. | **Rename:** a clearer file; a spreadsheet built on the old names breaks. **Keep:** no breakage. | Rename in the rebuild, with a note in the export. | "vice" stays. | [trends](trends-history-and-reports.md) 28; [account](account-privacy-and-platform.md) 12; [priya-2](../../uat/2026-12-17/priya-2.md) |
| 15 | Which themes besides Terminal and Neon stay? | Ten themes. Paper is the default, and widgets and the Watch use it. | **Terminal, Neon and one plain light theme:** less to build. **All ten:** more to build and test. | Terminal, Neon and one light theme. | All ten. | [trends](trends-history-and-reports.md) 31; [keep-themes.md](../keep-themes.md) |
| 16 | Is a 12-month or "this year" letter wanted? | Claude's letter about the journal stops at six months. Ben asked for a year in both runs. | **Yes:** longer periods are trimmed from the start, as today. **No:** six months stays the limit. | Yes. | Six months. | [claude](claude-features.md) 11; [ben](../../uat/2026-12-17/ben.md); `lib/letter/letter_payload.dart:20` |
| 17 | Should "Clean day" be saved, so the models can tell a day with none from a day not logged? | The reminder's "Clean day" button saves nothing. | **Save it:** an optional new field, with a rules change and a test. **Leave it:** forgotten days read as zero. | Save it. | Forgotten days read as zero. | [what-the-app-needs.md](what-the-app-needs.md) section 1; `lib/reminder/daily_nudge.dart:25,146` |
| 18 | Should the coach's weekly grade and Call it wait for the next open, instead of closing after one day? | No open from Sunday 17:00 to the end of Monday means no grade that week. Call it locks at Monday midnight. | **Wait for the next open:** no week is lost. **Keep the window:** a timelier grade. | Wait for the next open. | Weeks with no open get nothing. | [what-the-app-needs.md](what-the-app-needs.md) section 3; `lib/train/coach/proactive.dart:60-69` |

## 7. The five calls, and what the other answer would have changed

All five were answered as recommended (Jack, 2026-12-17). On one coach Jack added: it need not be one model call; a
cheap routing call can pass each request to an endpoint with its own prompt, model and effort. On the current app:
frozen. The rows below stay as the record of what each other answer would have changed.

| Call | Recommended | Proposals that change if it goes the other way |
| --- | --- | --- |
| **Is the current app frozen meanwhile?** | Freeze it (Jack's answer; the page recommended it). | **Frozen:** the Siri bug that ends a running session (training row 7), the cost label (training row 20) and the preview features are only written into the rebuild's spec. **Not frozen:** these quick fixes could ship first: a Call it card, an explained check-in, the cost label and the Siri fix ([what-the-app-needs.md](what-the-app-needs.md), question 7). Preview can stay in the old app (account row 17). One risk grows: old and new builds in one household can drop each other's data (food row 15; [debt-lessons.md](debt-lessons.md) rule 9). A schema version must gate writes before the new app joins a household. |
| **How much of the journal the coach sees** | Everything, after one consent. | **Less** (today's separate share switches): consent becomes a list of switches shown in one place (claude row 1, mood row 20). Logging by talk works only for shared habits; Zoe was refused cigarettes this way ([zoe-2](../../uat/2026-12-17/zoe-2.md)). Note follow-ups, tagging notes and "Your notes" stay separate note-only requests, or drop (claude rows 3-4, mood row 16). The deep look cannot read notes (claude row 9). The weekly text keeps renaming habits (claude row 7). The coach cannot write checklist rows from urges, mood or notes. The privacy promise on Insights needs less rewording (insights row 19). |
| **Do the eight Claude features become abilities of one coach?** | Yes. | **No:** the Claude features' Merge and Coach rows become Improve: the same fixes on their own pages, which the coach links to (claude header). Say it stays a separate feature, on after one consent and placed in the Log fan (logging row 33). "Tell my coach" and "Ask Penchant" stay two phrases. The working screen becomes a shared component. The weekly paragraph and the coach's weekly grade stay two texts. Tag older notes keeps a page. The one-consent page becomes one disclosure per ability. |
| **Are routine chat requests handled on the phone?** | Yes; Claude only for open-ended ones. | **No (all to Claude):** the coach is unusable offline (account row 13), and a guest gets no coach help at all (account row 3). "Two coffees", "I had this", "move Friday's session" and "too heavy" each cost a model call and a turn of the daily cap (logging rows 11 and 33, food rows 1 and 10, training rows 5 and 7). Findings the coach explains leave the phone (insights rows 7 and 19). The checklist is still worked out on the phone, as the inbox is today (inferred: it involves no chat). |
| **What the first build runs on** | iPhone and Watch, iOS 26 or later. | **With the Mac:** keyboard logging, the menu bar, the quit-time sync wait, split view, the Mac Calendar switch and photo paste come into scope (logging 12, 21, 41-42; trends 5-8, 20). The Mac has no on-device speech (training row 22). Patterns needs a Mac answer (insights row 1). **Without the Watch:** Watch logging, complications, scheduled and live workouts, and heart-rate bounds wait. The live workout's proof on a device moves later (training rows 8, 12-13; logging 39-40). **Below iOS 26:** the Lock Screen player's iOS 17 gate, the State of Mind iOS 18 floor and the newer App Intents come back (training row 11, mood row 19, claude row 10). |
