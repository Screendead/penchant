# Handover — Penchant

*Updated 2026-12-28. Audience: the next agent, or Jack. `CLAUDE.md` says what this file holds and how to keep it.
Everything this file held before 2026-12-16 (every round's calls, Claude's as-built defaults, measurements, device
notes) is in `docs/history/handover-to-2026-12-16.md`, unchanged.*

## The goal

A production-quality journal (habits, food, training, mood) for Jack's own use (`r2-privacy`, Jack, 2026-11-06: "I'm
not actually going to put it on the App Store; it's just for me"). Build it with release polish. Store, legal and
payment work waits until he decides to sell. The order stays: make what exists work, keep it safe to change, burn
down the debt, then build from `ideas/`.

**The rebuild (Jack, 2026-12-17).** Jack's stated goal: rebuild Penchant from the ground up in Swift (perhaps with
Metal), to clear the technical and UX debt of weeks of features added without one plan. Keep the useful features in
their best and most accessible form, not a port. The app comes to the user: opening it shows what it needs from them
today, to tick off; notifications only for what matters (such as check-ins the models need). The coach broadens into
the main way to use the whole app, with rich UI in its messages; the ordinary UI stays as the free, fast alternative.
What stays: the database, the Watch connection, the useful data inputs, the Terminal and Neon themes. **Nothing goes
into the new app until the whole plan is written and Jack has approved it.** He approved it with changes on
2026-12-18: `docs/rebuild/plan/` (start at `README.md`; the order is `build-order.md`). The new app is built in this
repository on the long-lived `rebuild` branch, Flutter code deleted there, the app at the root; PRs go into `rebuild`,
server changes (rules, indexes, functions) to `master` first, and `rebuild` merges into `master` at the switch.

## How to use this file

- "Do the next thing" means the top unblocked item in **Next**. Do it end to end (branch, PR, merge, with the
  pre-merge testing `CLAUDE.md` asks for). In the same PR, delete the item here; git keeps the history.
- Each item has a tag. **[cloud]**: needs no Apple tools, deploys nothing on merge, and is specced and decided, so the
  cloud lead may start it unattended. **[local]**: needs a local session (judgement, a render to look at, a deploy
  on merge, or a device). **[Mac]**: needs Xcode, the Simulator or a device. **[Jack]**: waits on Jack.
- Skip an item that is blocked and say why. Items under one number may run in parallel in separate worktrees.
- `/finish-and-pitch`: its DECIDED list is **Next**; its UNDECIDED list is **Waiting on Jack**.
- Subagents write PR bodies to uniquely named scratchpad files. A shared `pr-body.md` once put one PR's text on
  another.
- A UI change's render sits beside the same state of the reference, in one image committed with the PR; each
  difference is fixed or carried onto the next page Jack is sent.

## Now

- **The old app's code is the specification** (Jack, 2026-12-27: "I do want to keep working on the new one, but it feels like
  every time I try we end up in a rut where it just doesn't add up to the old one. Why is that? You literally have the
  blueprint right there, in code, in black and white"). The Swift app was built from a written plan of the old one and each
  piece was ticked off by its own test; nobody checked that the whole did what the old one does. A reading of the old
  code, area by area, found 324 places where the Swift app falls short of it or differs: 142 the plan promised but which were
  never built, never connected or came out weaker, 98 in no document, 62 the plan changed, 22 cuts Jack approved. From here:
  - For anything the old app (`lib/` on `master`) does, read its code first and do the same in the same moment: trigger,
    condition, frequency, default, wording, what shows after a save. Carry over behaviour, not structure.
  - A thing is done when it has been used in a running app beside the old one, on the same journal. Code nothing calls is
    not done, however well tested.
  - A difference is a fault unless Jack has said he wants it. His own calls stand: Today first, the coach's field at the foot,
    Log as a full page, one question a page, three themes, the approved cuts but for a habit's usual food or drink, which comes
    back ("keep the habit's usual drink", 2026-12-27): one tap logs its calories and caffeine too. The workout figures and the question pages are what
    he likes best in the new app: keep them.
- **The Swift app is on Jack's iPhone again, 0.3.0 (4576), since 08:29 on 2026-12-28** ("Put it on"; 4570 from 02:59 before it), over
  the Flutter one, which can go back the same day if he asks. Every area had been built and used beside the old app first, a day's
  logging in both on one journal with every figure the same (#862; server half #864, #865). What he found in its first quarter of an
  hour, all fixed in 4576:
  - *Read a label* made nonsense of a can: it read live video on the phone and moved on at the first figure two frames agreed on.
    The old app's way was a photo to the coach. The page does that now, and says so when the coach can't be reached (#867).
  - A label photo sent to the coach with no words was saved and not logged, and a drink the coach logged counted for its habit only
    if the coach thought to say so. Both fixed on the server (#866).
  - The quick replies over the coach's field drew their Terminal brackets twice (#867).
  - Not seen yet: the real camera on a real can.
- The Flutter app stays frozen. While he was back on it (27 Dec) it learned to clear the Swift app's waiting notifications at launch
  (#861) and to draw the workout figures as this app does ("yes please put the new app's workout figurines in the old app too",
  #863, `Skin.paintFigure`). His Mac keeps Flutter build 3155.
- **Each merge here goes on his iPhone by itself** (Jack, 2026-12-31, choosing "Build it" for builds that land by themselves; it
  replaces "only when he says so"). A job on his Mac films the merge being used, builds it and installs it while his phone is locked;
  one that changes his data asks him first, and he can put any of the last five back. How a merge gets its film: `CLAUDE.md`, "Builds
  on his iPhone". Do not install by hand while the job is on.
- **A rest day has its own figure** (Jack, 2026-12-25: "why is there a still person squatting representing a rest day?"). It was
  the next session's first exercise, held still. With no session left today, Training now shows someone rocking in a hammock
  (`App/Figure/FigureHammock.swift`).
- **Three things the Swift app lacked are back** (Jack, 2026-12-25, of a list of seven): "I want to keep Habit entries written to
  Health, deleting your account from inside the app, and photos the coach can look back at." So two rows of the cut list are
  reversed and `delete-proof-1` ("hold it back") is answered. Night out, Ask from Siri, experiments and search by meaning stay out.
  Health: `App/Health/HabitHealth*.swift`, the older app's sync identifiers, so a rewrite replaces its samples. Photos: `App/Photos/`,
  `coachPhotos` as the older app writes them, `photos1` and `see_photos` in `functions/coach_turn/`. Delete account: `App/Erase/`,
  proven from the screens on the local servers (`tools/erase-proof.js`), never on the live one: that needs a throwaway account,
  which only Jack can make.
- **Check the coach by saying things to the app.** Using the three together on 2026-12-25 showed that the app on Jack's phone lost part
  of ordinary sentences ("2 coffees and a croissant" kept the croissant): the phone and the server each passed their own
  checks, and nothing had said a sentence through both. `tests/Coach/CoachLiveTrial.swift` now does, five conversations at a time. About
  200 made-up sentences found that and some two dozen smaller faults, all fixed (#850 to #857 on `master`, the rest here). Run it before
  calling any change to the coach or to logging done.
- **Found by deleting an account that had used the coach** (2026-12-25). iOS's web cache kept the last message to the coach on the disk
  in plain text: the words, the photo, the journal parts and the sign-in token (Firebase Functions streams over `URLSession.shared`).
  It is off, and what it left is removed at launch (`App/Live/PlainFiles.swift`), as is an export whose share sheet was cut off. To check it again: type an odd word, then search
  every file of the app's containers for it. And a new email account could not reach the coach at all: no link was sent, "Verify"
  opened nothing, and a verified email went on being refused for up to an hour. All three work now, through the screens.
- **A habit's strength is set by hand** (`App/Habit/StrengthFlow.swift`), as in the older app: Health needs one, and until now only a label
  or the coach could give it. A habit that counts in grams or standard drinks keeps doing so, whoever changes it.
- **The coach first answered on the live server on 2026-12-24.** Jack's first message failed ("Claude is busy"): since
  its first deploy on 19 December `coachTurn` had read Firestore as an identity with no role there, and every local
  drive passed, because the emulators check no access. Asked for the role, Jack said "why would it need that when the
  old app works fine?"; it does not, so the coach now opens no database (#842, `docs/architecture/server.md`). His words
  would also have lost the drink in them: it now logs everything it is told (#843; `coach-log-trial.js` scores it).
  Before saying a function works live, read its identity's roles and find one live call that worked.
- **A drink is food and a habit's entry, one event** (Jack, 2026-12-24: "it's also a food, so it has nutrients and amounts
  and stuff. the previous app's coach did that"; the plan said so and it was never built). `OneEvent` (Actions) saves,
  changes, moves, deletes and undoes the two together; a meal has its first entry's id. The coach sends each such thing as
  one `meal.log` whose item carries `counts`. A short line the phone reads itself ("glass of wine") goes in at once with
  the food it had last time, asks Claude for it the first time, and goes in as the entry alone when Claude cannot be
  asked. Not brought over from the older app: "counted by what it holds" for food typed on the Food page without the
  coach, matching a tap to what the coach is told after it, and a habit's usual food (cut by the plan).
- The simulated user test of 2026-12-17 is done: `docs/uat/2026-12-17/README.md` (index, themes, limits). Its
  harness is on the `tools/uat`, `tools/uat-harness`, `tools/uat-health` and `tools/uat-functions` branches.
- Rebuild: plan approved 2026-12-18 (`docs/rebuild/plan/`); milestones in Next. The second person's phone keeps the
  frozen app until the new one covers what that person uses (one app id: the new app replaces the old in place).
- The second person's iPhone: Ad Hoc build 2942 (mood stage 1). Later Ad Hoc builds failed with "No Accounts". Xcode
  is signed in (Jack, 2026-12-20, with a screenshot): the likely cause is `xcodebuild` run inside the sandbox, which
  cannot see the account. Run the Ad Hoc export outside the sandbox before calling it a sign-in problem.
- Mood is behind Settings › Preview › Mood; the five round 34 demos are behind their own Preview switches. All are
  off by default.
- **Today is the home (Jack, 2026-12-21, after the first Swift build reached his phone)**, superseding "the app
  opens in the conversation": "i thought today would be the primary, with the coach text input at the bottom of the
  screen". The app launches on Today, with the Needs walk-through over it when a Need is due. Coach is not a place in
  the bar: every place's root has an "Ask or tell your coach" row above the bar with the Log button beside it, and the
  conversation opens over the whole window from it (`Navigator.openCoach`). The bar is icons only (`AppIcon`), Settings
  is at the top right of every place (`PlaceHeader`), and a swipe from the left edge goes back on every pushed page.

## Next

**The current app is frozen (Jack, 2026-12-17, "Freeze it"; 2026-12-18: no last release either): fixes for things
that break on the phones, and installs, only.** Start no item below except 0a to 0c, 1 and 9, and no `tech-debt/`
work. The cloud lead takes none of them. The items stay as input to the rebuild.

0a. **Known-answer vectors** [done 2026-12-18]: 27 files under `fixtures/known-answers/` (about 1,400 cases),
    made by the real Dart (generators in `test/known_answers_*.dart`, skipped unless `KNOWN_ANSWERS_DIR` is set;
    `test/known_answers_reverse_test.dart` checks every file in CI). Not pinned yet: statistics beyond the figures,
    the heavy-day test, Call it scores, chapters; populated nested training-session parts (README "Not here yet").
0b. **`rebuild`: skeleton and M1's logic** [done 2026-12-18, all merged, CI green]: Flutter deleted, XcodeGen at the
    root, `swift.yml` and the optional `store-emulators.yml`. Store (sealing, keys, recovery text, backup, every
    reader to the vectors, the Firestore layer with outbox, auth, key handover, sign-out, Start a new journal),
    Actions inside the Store package (only it writes; M1's actions with undo; `fixtures/actions/`), ActionsFirebase
    (the journal glue, emulator-tested under master's rules), Engine (days, figures, usualByNow, the training
    engine, the Needs engine and status line), CoachPhone (entry checks and the words parser), Wire (Watch and
    App Group models), Kit (tokens for Paper, Terminal, Neon). Every call on Jack's pages is answered (2026-12-19).
0d. **M1's screens** [done 2026-12-19, all merged, CI green]: the spine (app model, journal model, one route type,
    the preview journal, `tools/render-screens.sh`), sign-in and the key pages, first run with six presets, Today
    (Day Dial, rows with +1, the day line "3 vapes. Usually 4 by now.", day arrows, Undo), the Log flow (chooser,
    amount, time, "What was going on?", edit, delete), a habit's page (entries, Your line, Edit, Archive), Kit's
    shared controls and tokens, the live backend over the emulators, an app test target, and
    `tools/record-clip.sh` (a UI-test walkthrough recorded in the Simulator against the emulators; the clip is not
    committed). Renders per piece under `docs/rebuild/plan/prototype/m1/`. Open, none blocking M2: Sign in with
    Apple untested (needs a signed build and the capability on the App ID); a new phone offline with an empty cache
    not tried; "Start a new journal" from the recovery-key page not walked live; pending beads and all motion seen
    only in stills; habit edit lacks category, price and strength. Deviations from the prototype for Jack's eye:
    flow pages hide the status bar so Back and Close sit in its row; email sign-in is email then password (the
    prototype's link sign-in has no backend); Today keeps day arrows and a gear (no monogram: no name is stored);
    first run offers six presets with none ticked. Next: M2 (`build-order.md`).
0e. **M2** [done 2026-12-19, all merged, CI green]: the app opens in Coach (bar: Coach, Today), or in the Needs
    walk-through when something is due (refused changes, recovery key, verify email, yesterday's gaps with "Nothing"
    saving a clean day under the new `dayStates` rules, #606); the phone tier answers typed or spoken logs offline with
    Undo and a review card (82 of 100 test phrasings read whole); the mood wheel with "+ Mixed"; urges and "Still
    there?"; the check-in with its notification and one daily budget of 6; day notes with tags, weight and workouts by
    hand; the label reader (Vision, nothing kept); Settings, Reminders, What you track; NeedState in a sealed device
    file. `tools/record-clip.sh` walks it end to end. Fixed on the way: flow pages had Back, Close and Not now in the
    status bar's row, where iOS swallows taps; they now sit under the status bar. Open: notifications and Lock Screen
    answers not yet seen arriving; Sign in with Apple untested; the "which one?" card for an unclear feeling word;
    a rating on another scale than 10. Calls on the morning page (Waiting on Jack). Next: M3 and M4
    (`build-order.md`).
0f. **M4** [built 2026-12-19, all merged, CI green]: the Watch app (habit list, one-tap log, Undo, complications,
    the Log control, the check-in card; the wire keeps milliseconds as the frozen Watch does, proven by
    `fixtures/known-answers/28-watch-context.json`), iPhone widgets (Log, Next, the control; the old kinds kept so
    placed widgets survive), "Log wine in Penchant" with a snippet and Undo, check-in answers from the Lock Screen,
    the Next widget and the Watch, Health reads with observer queries, Terminal and Neon with their press and moment
    effects as skin hooks, backup and restore in format 2 (moods, meals, coachState, dayStates and households now
    restore). Open: nothing in M4 has run beyond builds, unit tests and still renders: no Watch Simulator or device
    run, no widget timeline or Siri run, no notification arriving (they need a signed build); Terminal's contact
    sheet was not rebuilt after its last round; a check-in answer from the Watch or a widget is stored as
    `notification` (the data contract allows only notification or sheet; changing it is a call); no Mark done
    intent for the Next widget. Terminal and Neon wait on Jack's eye (contact sheets in
    `docs/rebuild/plan/prototype/m4/`, `m4c/neon/`). Next: M3 (Claude in Coach), after the morning page.
0g. **M3, Claude in Coach** [built 2026-12-19, all merged; server deployed and dormant until an account consents]:
    consent (card, flow, area gate, What leaves the device, the read line; stored on `accountState/{uid}.consent`, and
    unticking an area turns off the frozen app's matching coach switches), the allowance (about a hundred messages a
    day, bands with "about two thirds left"; a spent message kept and sent when it returns), the working row with Stop,
    waiting for a connection and "Your reply is ready", the router and abilities (talk, log, ask with queries run on the
    phone, notes and tags, Claude's other names for habits), the reply chart over proven figures. Server: `coachTurn`
    in `functions/coach_turn/`, rules for `accountState`, `allowances`, `coachThread` (#661), shared fixtures (#659).
    Proven live once on the emulators with a real key (`tools/record-clip.sh <out> coach`): "am I drinking more than
    last month?" answered "Yes, a bit more than the same days last month." with a chart and "Claude · read: habits",
    5 calls (clip in `tracker-tools/m3/clip/`). Open: the coach thread is still in memory (`coachThread` exists on the
    server but the phone does not store it yet); the Watch, widgets, Siri and notifications are unproven on a device
    (they need a signed build); mood and weight proposals from the log ability; BGContinuedProcessingTask unprobed.
    Next: the remaining milestones in `build-order.md` (M5 History, M7a food logging and M8 training for the switch
    build).
0h. **The switch build, M7a food logging and M8 training** [merged 2026-12-19; the Watch workout, the training coach
    and the player do not work, see 0m]: Screen Time
    logging (the alarms, each day sealed in `screenDays`), the coach thread stored, coach state writes, meals, the
    session engine and heart-rate judge, programme and start week, nutrition goals and the Food place, saved foods,
    coach food and training abilities, training setup and About you, the plan and today's session, the player and
    Lock Screen player, the Watch workout, progress; intake answers and chosen areas in `appState/{uid}` (never the old
    app's `coachState`), the Food tab kept by choice (first run, Settings › What you track, or Coach's `areas.set`).
    PRs #693, #699, #711 (eleven pieces), #713 on `rebuild`; server #694 and #714, rules #712 on master, all deployed.
    Then (2026-12-20): plan and session actions with Undo until midnight and coach proposals through them (#721),
    medal and longest-run write-back with a medal card in Coach (#721), Undo for saved foods and the rest of the meal
    guide (#717), guide entries for Food, the plan, Progress and medals (#721, server copy #722), account deletion and
    the orphan sweep reach the Swift collections (#716), `eraseAllowance` (#720).
    Then: closing days at each open (#724), the plan page's "Changed today" with Undo until midnight and strength in
    Add a session (#726), Dart vectors for the session engine and foods (#725) with two rounding fixes (#727).
    Open: closing before each coach turn and at midnight, Health workouts settled in the close, `pruneSnapshots`; the
    medal card on Today's strip; distance medals (no Health distance read); the Swift app's own Delete account
    (`history-and-settings.md`); ports of `usedFood`, `amountOf`, `nutrientsFor`; a saved meal's amounts round to 0.01 in
    `MealFlow` (the frozen app keeps five significant figures); the server's food variant still offers
    the frozen meal and food tools (only `areas.set` comes from the catalogue); a Food toggle waits for its transaction
    before the bar changes; nothing here has run on a device (Watch, widgets, player, notifications need a signed
    build).
0i. **Overnight, 2026-12-20** [all merged, `rebuild` CI green]: household shelves for food (#734: the household key
    opened, `settings/food` kept, the member's summary written in the frozen shape; a mixed-household emulator test)
    and in backups (#736, restore unchanged); closing before coach turns and at midnight, commitments settled (#732);
    food rounding, `usedFood`/`amountOf`/`nutrientsFor` ports, the Food switch at once (#731); master synced into
    `rebuild` (#730); the switch-day clip test (#733, `tools/record-clip.sh <out> day`; clip in
    `tracker-tools/switch/clip/`) and the three bugs it found (#735: a near-empty session saves nothing, a saved
    session keeps its name, "eggs on toast"). M5 History: spine #737, owners #739 to #747, Dart vectors 32 and 33
    on master (#745, #738). Open: the M5 follow-ups PR (partial Trends chart, habit coverage, follow-up answers in
    search, old records opening, mood palette into Kit, the whole-journal cache on writes, Terminal's five-place
    bar); the coach by talk for History; the strip's lines into History and the bedtime line; device runs.
0j. **M7b, the meal plan and the household** [built 2026-12-20 on `rebuild`, all merged, CI green]: spine #750;
    shelves on Firestore #756; kitchen with Undo #759; household pages and door #760; shopping and Log a shop #757;
    children and the milk ladder, the week with "I had this", dinners and dinner time, weight and When you eat, and
    the spine wiring #765 (replacing #758, #762, #761, #763). Master: rules #751 (deployed), vectors 34 to 37 and 39
    (#752, #764), the coach server's guide and unknown-key rule #766. Open: week planning by the coach (server S3b
    and the phone's second wave); undo for shopping, children and dinners (UI-only actions get no token); a lasting
    "Needs a swap" marker; the coach schema copies behind `rebuild`'s; device runs (the mixed household with a plan,
    the QR join, the calendar link, the receipt reader, lowering a step offline). The five open M7b calls above.
0k. **Week planning and M9** [built 2026-12-20 on `rebuild`, all merged, CI green]: the coach plans dinners a day
    at a time (#768 server, deployed, with a fix for strict tools carrying integer bounds that failed every `talk`
    call; #769 phone, children sent as `c<n>` with age in months, the partner as Partner). M9: spine #770; account,
    erase, export, App lock, About and Diagnostics in #775 (replacing #771 to #774), with Face ID's usage string,
    erase stopping waiting sends and session saves, Firestore reopened after a terminate, widgets and the Watch
    wiped. GitGuardian flagged a throwaway emulator test password in #771's history (gone from the code; dismissing
    the alert or rewriting history is Jack's). Since then: #777 (coach aliases `you`/`partner`/`c<n>`, History by
    talk answered on the phone), #778 (server reads planned meals as `kitchen.plans`, deployed). Open: Create
    account's wording (call); device runs for everything since M4.
0l. **M6, patterns** [built 2026-12-20 on `rebuild`, merged, CI green]: spine #779; master: rules for `dateMarkers`
    and `calls` #781 (deployed), `coachLong` with `look`, `letter`, `week` #783 (deployed; charges every trigger,
    caps limit 120), sync #791; the eight pieces in #793 (replacing #782, #784 to #790): Patterns page and Today's
    strip, chapters and Mark a date, the weekly card, Call it's range line and practice round, Look back and the
    year, the letter, the deeper look, the weekly read, and both collections through sweep, backup, restore and
    export. The statistics model is built and hidden (`passedItsGates`, `showsNotClear`, `comparesScreenTime` all
    false): on 40 made-up people at 180 days it found 2% of strong planted links where its gate needs 37%, with no
    false finds (#787's report; the floor and the false sign line both refuse). Built to the do-nothing side of the
    five patterns calls. The plan disagrees on Call it's Need (insights-and-models 8 says a walk-through page;
    today-and-needs and the Day 100 fixture say it opens from the strip's weekly card): built as the fixture says.
    Then: coach tools on master for `mark_date`, `unmark_date`, `call_it` and the pattern blocks #795 (deployed); the
    phone tier's pattern answers, a letter's left-out lines and the letter running in the background #796; the
    report reading the whole journal, "new" until seen and the remaining description kinds #797; sealed device
    files opened only by name, shut on close, sign-out and erase #798; the phone's coach wire for patterns #799 (with
    #801, which fixed the two together); the moment block on the server #800 (deployed; offered only once the phone
    sends `parts.moments`, which it does not yet); removing a marked date waits for a tap on Patterns and in Coach,
    with a general confirm card for catalogue actions #802, master's schema copies #804; the store emulator suite's
    flakes (cold Simulator boot starving short waits; the job now boots it first and every suite warms a transaction)
    #803. Left: the phone sending `parts.moments`; the Habits consent row naming marked dates, letters and
    descriptions; the weekly read's stored grade and calls; the Dart golden tool under `tools/rebuild/` (chapters,
    Call it); the calibration workflow needs a copy on master before its schedule fires (it will run red until the
    model passes); making the model pass its gate (research).
0m. **The rework (Jack, 2026-12-23)** [local, in flight]. A fresh check of the whole rebuild found the store, the
   engines and the sweep worth keeping and much of the rest unfinished; Jack: "Rework, yes, with the aim of fixing
   every issue you've identified." Work goes in the order he uses the app, each area ending in a build he can try.
   - **Where it stands (2026-12-27).** Jack has the Flutter app back (Now, above). What had sent the Swift app back on the 24th was the coach: it
     had never worked live, then it left part of a sentence out, then logged a drink without its food. All three are fixed
     (#842 to #844 on `master`, #841 here), and the coach now does what the older one did (next item). Open: his ten minutes
     with the Watch on.
   - **The coach does what the older one did** (Jack, 2026-12-24: "Build them first", before the app goes back on his
     phone). Comparing the two servers' tools that night found what the approved plan keeps and nobody had built. Built
     since (#846 to #848 on `master`; `CoachBook.swift` in Actions, `App/CoachBook/`): notes it is given back every
     turn, the older coach's among them; commitments, on the plan as "You said"; a grade for a finished week and praise;
     check-ins it sets; its own questions, on one card with Answer (`CoachQuestionsFlow`) and first under About you, and
     acted on as soon as the last page is done;
     something to buy, from a page its search found; an owed session let go and an outside workout counted; and speaking
     first about a session, a week or a check-in (`CoachOpens`), the message bar showing how it begins. The first two of
     those openings come only while it runs the plan, as before. The older coach searched the web only to find something
     to buy, and so does this one. What the coach adds keeps its Undo over a restart (`UndoToken.isKept`); a change to a
     record that was there already keeps it only while the app runs. Not brought over: marking an answer out of date (it
     writes the new answer instead), and album photos it can look at again.
     `PENCHANT_CLOCK_AHEAD=<seconds>` opens a Debug build on a later day, to see what waits for one (back on today, what
     was said on the later day sorts after it and Clear leaves it).
     Using each of them found about thirty faults that every test had passed; the ones worth knowing: a coach told only
     dates names the wrong weekday, so every dated record it is sent says its own (`dated`, `turn.js`); the phone's word
     list misses messages about training, so a desk the router finds reads the plan and the answers first (`DESK_PARTS`).
     Before any rebuilt area is called done, read what the older app does (`docs/product/` on `master`) and try both.
   - **In, and used on the Simulator** with the real coach on a journal of 5,000 to 10,000 entries: Today, one-tap
     logging, the label reader, the three themes, food, dinners and shopping, the plan, a whole session on the phone
     alone and another on the Watch alone, History, the weekly review, Call it, the letter, and the coach changing all
     of it by talk with Undo. A change shows at once with the server frozen (`ShelvesHeard`, `OwnStates`).
   - **Never met the hardware**: phone and Watch as one session (`SessionHost` against a stand-in Watch only: Apple's
     Simulator joins neither WatchConnectivity nor HealthKit mirroring), the camera reading by itself, chime and voice
     through a speaker or with the phone locked, Screen Time, Health with a passcode.
   - **The model of what goes with what** (`Packages/Engine/Sources/Engine/Insights/Model/`) shows only at Settings ›
     About › Diagnostics. On made-up people it finds nothing before three months and about half the strong links by
     twelve, 6 in 100 of them wrong. Jack judges it on his own journal before it goes on the Patterns page.
   - **How it is run**, since 13 of the 134 faults were in how it was made, not in the code:
     - **Built means used**: end to end on a journal of about 10,000 entries, with the real coach where it answers, and
       on the Watch before a Watch claim. Pictures and tests all passed while the app killed itself on a big journal.
     - One person owns the assembled app and drives it, with two or three owners of pieces beside them, never more on
       this Mac. Pieces merge behind one run of the checks.
     - In the order Jack uses it: habits and labels, food, training with the Watch, the coach. Nothing new starts while
       something he will open first has not been driven.
     - A fault seen in one's own picture is fixed or put on the next page Jack is sent, never only noted.
     - Each milestone gets one short clip and one question, and the next waits for the answer.
     - Every message to Jack says what has not been seen working and what has never met production.
     - After any install: launch it, read that launch's log for `failed-precondition`, `permission-denied` and
       `unavailable`, and see each main list arrive from the server, before telling him it is ready.
     - A picture is "the one he picked" only where the record shows him picking it.
   - **Timing a tap**: launch a Debug build with `PENCHANT_LATENCY_PROBE=1` (and `PENCHANT_LATENCY_PROFILE=1` for where
     the time went) and read the log's `com.screendead.penchant.latency` (`App/Spine/LatencyHarness.swift`).
   - `devicectl … launch --console` closes the app when the capture is stopped, so never stop one while Jack may be in
     the app: say when it runs, and open the app again after.

0c. **The M0 probes** [Mac], one `needs-mac` issue: first the in-place upgrade on the Simulator (the old Flutter
    build installed in a Simulator, then the Swift build over it, reading the old app's keychain item for the journal
    key), then every other M0 probe the Simulator can answer; a result page with a clip each. Results, 2026-12-18:
    five of the seven probes are done, all yes (in-place keychain read, Firestore queued write across a kill,
    widget-button intent in the app's process, the frozen `coachTalk` guard with changes, a conversation rebuilt
    without thinking blocks), recorded in `docs/rebuild/plan/build-order.md` (M0). The three that need hardware (the
    background key read, haptics, shader cost) run on Jack's iPhone in a throwaway probe app with its own bundle id, a
    few minutes per check, deleted after (Jack, 2026-12-18). After each probe session, check that Penchant is still
    installed and opens; reinstall it if not (his note). On his phone: shader cost yes, Screen Time records reach the
    app yes (2026-12-18); the background key read yes, haptics 8 of 10 good, reply-ready about 24 s of background time
    (2026-12-19; build-order.md M0, items 6-10). Done; Probe stays on his phone until he deletes it.

1. **The second person's iPhone** [Mac]: the Ad Hoc build of `master` (`install-adhoc.sh`), run outside the
   sandbox. Jack's own devices follow `master` after each merge.
2. **Backup version 3** [cloud]. Add a device-files section to the backup, so chapter names (#504) and Call it's
   calls (#503) go through backup, restore and export. `BackupFile.version` to 3, `docs/backup-format.md` updated,
   and a restore test under a new key. Spec: Jack's round 34 answers ("Kept storage"; backup, restore and export:
   "Yes"), in the history file, "Jack's calls, rounds 33 and 34". Install asks Jack first (backup touches keys).
3. **The four mood views, for real** [local], in this order: two-month calendar; before and after (it replaces the
   history's "before each habit" only once it is at least as good); your notes read back (by feeling, by tag,
   distinctive words); month in review. They replace the placeholders from #526. Prototypes:
   `docs/pitch/round-34/p3-calendar.html`, `p1-before-after.html`, `p5-journal.html`, `p6-month.html`.
4. **Claude reads mood notes for themes** [local]. Jack: "Yes, now". A callable in `functions/` on the shared limits
   (`docs/architecture/claude-features.md`), its own switch (off by default), notes in view sent on a tap, a daily cap,
   refused to guests and unverified emails, counts logged only, the Lens screen, and the exact payload documented.
   Deploys on merge.
5. **Mood stage 3: the new model** [local]. Spec: `docs/design/mood/stage-3.md` (pass mark in section 13). Steps:
   the engine (variant A), the unanswered-prompt stream fed to it, the coach's findings share, the weekly review and
   its words, and the experiments moved onto it under the same switch. Then a replay on Jack's Full debug bundle
   (For Jack to do), then Jack sees the comparison with today's cards before the switch goes on.
6. **Demo leftovers** [local]: Call it's Monday reminder; Race last time on strength sets (it needs a design for
   last time on a set: reps and load) and the fade of its dashed line; device passes of all five demos [Mac].
7. **Mood stages 4 to 6** [local] (round 32, Jack 2026-12-15; `docs/design/mood/engine.md` section 12): 4 the
   ask-and-test loop, and the coach citing findings and proposing experiments; 5 Mood on the Watch and the Mac; 6 Say
   it writes feelings, with stated causes tested (its only gate was the wheel shipping, so it may go earlier).
8. **Insights sources that waited on a paid Apple team** [Mac]. Decided (Jack, 2026-11-08: "add them all"; weather:
   round 18 `weather` C), and nothing waits on the signing team since 2026-12-10. Each starts with a signing probe:
   Focus, Apple Music listening (MusicKit), Journaling Suggestions, weather through WeatherKit. Build them into the
   engine stage 3 leaves. Background: `ideas/paid-team/more-data-sources.md`. Assumes the paid team exists (the old file said so on 2026-12-10); if not, it goes back to set aside.
9. **Pitch the open calls** [local] under Waiting on Jack, on a new page. First read `dailyOrphanCleanup`'s
   recent dry-run logs (read-only `gcloud logging read`, allowed by `CLAUDE.md`).
10. **Design the coach's own research** [local]. Jack asked for it on 2026-12-10 ("I know that's a big ask to be
    able to do that safely and sensibly"). Claude owes him a design to decide on; nothing is built.
11. **Correct stale `CLAUDE.md` lines** [local] found on 2026-12-11: Catch up (folded into Say it), the Train caps,
    `monthlySummaries`' fields, and the Health wording that now covers a scale's body fat. Keep under the size test.
12. **Burn down `tech-debt/`** [cloud], medium then low, one class per PR. Cloud takes only items that touch none of
    `functions/`, `firestore.rules`, `firestore.indexes.json`, `lib/crypto/` or `lib/backup/` and need no device;
    the rest are [local].

## Waiting on Jack

Nothing. The page of 2026-12-28 (https://claude.ai/artifact/7JHF3hKWmeKHSKKqJqUxvt) was answered: **put it on**. It also told
him what `intake-import-1` (**copy them once**) means now that he went back to the old app for a day: answers changed there since do
not come across. A tested patch that takes the later answer waits outside the repo; it goes in only if he asks.

**Answered on the fifteen-call page** (https://claude.ai/artifact/RSSBMTj5rxKG6jPZsqQgsH, 2026-12-20, answers in its
`answers` collection): `switch-install-3`, **install it now** (the new app over the old on his iPhone and Watch);
`intake-import-1`, **copy them once** (first launch copies his intake answers into `appState`, then never reads the
old file); `second-phone-1`, **update it** (current `master` Ad Hoc); `ladder-chart-1`, **a published UK chart**
(not the dietitian's: one widely used published UK chart, copied word for word, checked by Jack before it acts);
`typed-dinner-1`, **Coach fills the recipe**; `ladder-offline-1`, **act on it at once**; `milk-form-1`, **carry the
form over**; `saved-in-picker-1`, **after the old app retires**; `delete-proof-1`, **hold it back**, answered on 2026-12-25
(Now, above: he wants it, and the app no longer calls `eraseAllowance`; `allowances` in the rules and the sweep, and that
callable, can go once the older app has, by hand: a deploy cannot remove a function); `create-words-1`, **point to sign-in**
("Couldn't create that account. If you already have one, sign in."); `falls-rises-1`, **shown untested**;
`not-clear-1`, **closest pair and why**; `screen-calendar-1`, **Screen Time from 90 days**; `made-up-people-1`,
**rewrite it for the new app**; `model-gate-1`, **ship the rest**.

**Answered on the switch page** (https://claude.ai/artifact/RSSdG2HyKtHaXEZtYCmzC9, 2026-12-19): `screen-store-1`,
**in your journal** (a sealed `screenDays` record a day; rules in this PR; the Swift app moves its device file in);
`food-tab-1`, **Food tab now, kept by choice** (shown because the person chose Food at first run, in Settings or by
asking Coach, never hidden for not logging); `intake-store-1`, **new app keeps its own** (intake answers and chosen
areas in a sealed `appState/{uid}`, never the old app's `coachState`). His note: "We don't need to add permanent
backcompat for an app which will be entirely retired within the week."

**Answered, 2026-12-19:** `mood-number-2` on https://claude.ai/artifact/PtGdRbepni4QAS8jHBVNsv: **open the wheel
there** (`logging-and-inputs.md` section 5).

**Answered on the morning page** (https://claude.ai/artifact/RpS4nF83ZFCw7H2Ce9VcTX, 2026-12-19): `aliases-1`, **add
other names**, filled for the person (built-in list, Claude in the background from M3, corrections;
`logging-and-inputs.md` section 3); `logbutton-1`, **in the bar, everywhere** (`today-and-needs.md` section 5).

**Answered on the Screen Time page** (https://claude.ai/artifact/6HL3Vio7qzuD1F5dsfAUuQ, 2026-12-19): `screentime-1`,
**alarms from the switch, no report page** (`insights-and-models.md` section 3). Jack asked again why the app cannot
just read Screen Time data; answered in chat (Apple offers no API that returns the figures to any app). Jack still has
to request Apple's Family Controls distribution approval before the second phone's Ad Hoc builds can carry it.

**Answered on the morning page** (https://claude.ai/artifact/1J2Ma5Lt8gGYZ4LLaoPjko, 2026-12-18):
- `mood-1`: **the wheel** (Jack: "The options on the wheel are better than the current app's"). The live field is
  dropped; `logging-and-inputs.md` section 5 is the wheel.
- `probe-2`: **Yes, install it.** Probe was reinstalled on Jack's iPhone the same day for checks 1, 2 and 5
  (`tools/probes/m0-hardware/README.md`, re-run script); results go into `build-order.md`'s M0 block.
- `screentime-1`: not answered there; answered on the Screen Time page above.

Rebuild, second calls, on https://claude.ai/artifact/5annTvU9n6xniQtF6cp26u (answers in its database, collection
`answers`). Jack answered all 17 on 2026-12-17, all as recommended except the milk ladder ("Make it act": the step
changes what the meal plan allows, designed as a safety rule in `docs/rebuild/plan/food-and-household.md`): no guest
accounts; Terminal, Neon and one light theme; a +1 on each tile; the evening notification dropped; Call it kept with
its fixes; Calendar the only extra source; labelled plain descriptions in Insights; resisted-urge counts and plain
comparison lines; self-logged moods counted, adjusted; Clean day saved; weekly windows wait for the next open; the
standing number dropped (streaks, owed sessions, medals kept); food spend kept small; a year letter; the export's columns renamed "habit" in the new app; the orphan clean-up kept
dry.

Rebuild, third page, "the plan" (https://claude.ai/artifact/Brzo2tDWvUHvo3gMBKe3mo): Jack answered every call on
2026-12-18; nothing from it waits. Two new calls followed from those answers (below, answered). Applied in `docs/rebuild/plan/`: the direction right with changes (copy and the
no-subtitle rule, terse coach replies, Plan your week's chips, macros and calendar blocks, a "How many glasses of
wine?" line with draggable handles, fuller mood words, the Needs walk-through open at launch with "Not now", a status
line in place of "Nothing needed."); the app opens in the conversation (C; superseded 2026-12-21, Today is the home:
see Now); the cut list with changes (the label
reader stays, streamlined; nutrition goals stay); about a hundred messages a day; no warm server; 6 notifications a
day; check-ins once a day, rising when a pattern needs it; Lock Screen and Watch answers allowed; no second app id;
the phone switches as soon as the new app covers what Jack uses, never before logging works; no last release; the
coach and the Watch in one build after logging; patterns wait for the new model; Comic Code in every build he makes;
no recovery key ever revoked; the other leans as written; the plan approved, built on `rebuild` in this repository.

Rebuild, two calls, pitched 2026-12-18 on https://claude.ai/artifact/7FrMpBBH4taycWthk9tcGf (slug
32a9a9c8-500c-41a9-952a-89ee05900450, `db_list` collection `answers`; ids `switch-1`, `probe-1`). Jack answered both
on 2026-12-18; nothing from it waits. Applied in `docs/rebuild/plan/build-order.md`:

- **Before his phone switches** ("Those, plus training with the Watch"): habits, the label reader, the coach, logging
  meals and nutrition goals, and training with the Watch. The switch build is M7a (food logging) and M8 (training)
  together, after the Claude and Watch build; backup and restore ship in it. History, the meal plan and household
  screens, patterns and the M9 rows follow after the switch.
- **Hardware checks** ("Yes, on my phone"): a throwaway probe app on his iPhone for a few minutes per check. His note:
  "Just make sure to reinstall the old one after every time you need to put the test one on, if putting the test app
  on my phone replaces the old one." The probe app has its own bundle id and does not replace Penchant; after each
  probe session the run still checks that Penchant is installed and opens, and reinstalls it if not.

Also 2026-12-18, in chat, applied in `docs/rebuild/plan/`: dinner scheduling redesigned (one household dinner time,
prep blocks from each recipe's minutes, cooks and eaters scheduled around both people's evening busy spans, only
conflicts asked; `food-and-household.md` section 6); copy rules with his rejected examples
(`themes-and-design.md`); the mood picker compared two ways in the prototype, his pick (`logging-and-inputs.md`).

**Design direction (Jack, 2026-12-17):** full-screen cards and windows; several steps become a full-window multi-page
form; each screen quiet, with negative space ("Focused and intentional is the name of the game"). Before building,
cheap clickable placeholders in the browser show the UI's shape for his feedback (`docs/rebuild/plan/prototype/`).
2026-12-18: no subtitles unless truly needed.

Pitched on the second rebuild page as `orphans-1`:

- **Orphaned data clean-up: start deleting?** Firebase deletes guest accounts after 30 days but leaves their
  Firestore data. A nightly job (04:30 UTC, `functions/cleanup.js`) finds that data. When two runs a day apart agree
  the account is gone, it logs what it would delete. It deletes nothing while `DELETE_ORPHANED_DATA` in
  `functions/index.js` is `false`. Six runs (2026-11-08 to 11-13) found nothing to act on. Options: A, turn deletion
  on (a one-line PR, deployed on merge; risk: a fault deletes live data, held back by the two-run rule); B, keep it
  dry. Claude's recommendation waits on reading the recent logs. If
  nothing is done: data of deleted guest accounts stays in Firestore, at little cost.
## For Jack to do

- **Request Apple's Family Controls distribution entitlement** for Penchant and its Screen Time extension, on the
  Apple developer site. Without it the second phone's Ad Hoc builds cannot carry Screen Time logging (Jack's phone,
  on development builds, does not need it). Approval can take days to weeks.
- **Send a Full debug bundle** from Diagnostics, once Mood has a few weeks of data. Mood stage 3's replay needs it.
- **Try Train 2 on the iPhone and Watch**: one session started from the Watch and one from the iPhone. The checklist
  is in the history file, "Known gaps, Train 2". No live-workout check is recorded as done.
- **Firebase console:** turn on the production Anonymous sign-in provider, if guest start is wanted.
- **The old app:** delete the `com.screendead.tracker.tracker` install from the phone; then its two iOS
  registrations in the Firebase console can go, and its API key can be revoked there.
- **Waits on a release:** the domain (`penchant.com` held, `penchant.app` parked), the support and legal pages, an
  App Store search for Penchant, and the privacy-policy details (`r2-privacy`).

## Known gaps

Every known gap, bug and limit is in `tech-debt/README.md`.

## Feature catalogue

What the app does today, by area: `docs/product/README.md`.

## Backlog

What to build later, as pitches: `ideas/README.md`.

## Set aside, with reasons

- **The "Bring your kitchen in?" page** (Claude, 2026-12-17): deleting it is work in the frozen app, and the page is
  always skipped there. The rebuild's household design brings a person's kitchen in without it.
- **Rebasing or force-pushing a pushed branch** to tidy its history: force-pushing needs Jack. Merge `master` in
  instead.
- **Android, the web app, PR previews** (C6, C11): removed 2026-11-03; re-add only on a new call. Cloud Functions
  came back with `r8-bead-size` (Jack, 2026-11-06).
- **Harm-reduction framing, and the moderation, alcohol-only and quit-counter positionings** (C15, C16): the app is a
  neutral journal. Goals survive as an optional feature.
- **The label camera's Claude fallback**: only if Jack's use shows the on-device read misses often.
- Ideas set aside from the backlog are recorded in `ideas/README.md`.
