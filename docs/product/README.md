# Product docs: what the app does, area by area

This folder says what Penchant does for the person using it: each feature, what they see, and the rules it keeps. It
is written so that someone could rebuild an app that behaves the same for its user without copying how this one is
built. It names screens, labels, limits and promises; it does not name files, classes, databases or libraries, and it
leaves the re-implementer free to choose their own.

The technical layer for this implementation is [`docs/architecture/`](../architecture/), with the Train and kitchen
contracts in [`docs/fitness/`](../fitness/) and design records in [`docs/design/`](../design/). Read a product page
to learn what a feature must do; read its tech doc to learn how this app does it.

[docs-audit.md](docs-audit.md) is an audit of those existing docs (2026-12-16): which parts read as user-facing, which
as technical reference, which as neither, and every inaccuracy found, with evidence. It is the one file here that
cites code.

## States

- **shipped**: on for everyone, or behind its own switch in Settings.
- **Preview: <name>**: hidden until Settings > Preview > <name> is on. Preview switches belong to the device and are
  off by default.
- **partly built**: some of it works; the page says what is missing.
- **placeholder**: a screen or slot exists that says the feature is coming, with nothing behind it yet.

A feature described on two pages has one home. Its other page only says where it meets that area: Say it lives in
Claude in your journal, Your year in Trends, App lock and Export in Account, privacy and platform, the Apple Watch app
in Account, privacy and platform (habit logging) and Training (workouts), and the Mac menu bar in Logging and Today.

## The catalogue

Tech docs without a path are in `docs/architecture/`. "none" means no tech doc describes the feature yet.

### [Logging and Today](logging-and-today.md)

Habits, logging, Today and the Day Dial, prompts, and logging from widgets, Siri, the Watch and the Mac menu bar.

| Feature | State | Tech doc | Design spec or prototype |
| --- | --- | --- | --- |
| [First run](logging-and-today.md#getting-started) | shipped | none |  |
| [Habits: create, edit, archive, units, cost, strength, line](logging-and-today.md#habits) | shipped | [data-model.md](../../docs/architecture/data-model.md) |  |
| [Log button, one-tap log, amount sheet, editor, undo](logging-and-today.md#logging-an-entry) | shipped | [app-structure.md](../../docs/architecture/app-structure.md), [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [What was going on? (note, tags, urge)](logging-and-today.md#what-was-going-on) | shipped | [app-structure.md](../../docs/architecture/app-structure.md) |  |
| [Today: layout, day picker, tally tiles](logging-and-today.md#today) | shipped | [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [The Day Dial](logging-and-today.md#the-day-dial) | shipped | [today-and-trends.md](../../docs/architecture/today-and-trends.md) | [day-dial/](../../docs/pitch/mockups/ui-overhaul/day-dial/) |
| [Day line, session card, Trends strip, Tonight](logging-and-today.md#day-line-session-card-and-trends-strip) | shipped | [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [What's still in you](logging-and-today.md#whats-still-in-you) | Preview: What's still in you | [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [Urges and the "Still there?" check](logging-and-today.md#urges) | shipped | [urges-and-check-ins.md](../../docs/architecture/urges-and-check-ins.md) |  |
| [Random check-ins](logging-and-today.md#random-check-ins) | shipped | [urges-and-check-ins.md](../../docs/architecture/urges-and-check-ins.md) |  |
| [Daily reminder and other notifications](logging-and-today.md#daily-reminder-and-other-notifications) | shipped | none |  |
| [Heavy-day prompt](logging-and-today.md#heavy-day-prompt) | shipped | [urges-and-check-ins.md](../../docs/architecture/urges-and-check-ins.md) |  |
| [Day notes](logging-and-today.md#day-notes) | shipped | [data-model.md](../../docs/architecture/data-model.md) |  |
| [Night out (Live Activity)](logging-and-today.md#night-out) | shipped | [iphone-extras.md](../../docs/architecture/iphone-extras.md) |  |
| [Read a label](logging-and-today.md#reading-a-label) | shipped | [iphone-extras.md](../../docs/architecture/iphone-extras.md) |  |
| [Say it to log, and earlier days](logging-and-today.md#say-it-to-log) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Home Screen and Lock Screen widgets, Control](logging-and-today.md#widgets-and-controls) | shipped | none |  |
| [Siri: Log one](logging-and-today.md#siri-and-shortcuts) | shipped | none |  |
| [Apple Watch logging](logging-and-today.md#apple-watch) | partly built | [iphone-extras.md](../../docs/architecture/iphone-extras.md) |  |
| [Mac menu bar logging](logging-and-today.md#mac-menu-bar) | shipped | [platform.md](../../docs/architecture/platform.md) (sync role only) |  |

### [Trends, history and reports](trends-history-and-reports.md)

The app's places and menus, Trends, look-backs, search, the report, export, themes, motion and App lock.

| Feature | State | Tech doc | Design spec or prototype |
| --- | --- | --- | --- |
| [Places, bar, rail, Penchant menu](trends-history-and-reports.md#the-apps-places-and-menu) | shipped | [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [Mac window and menus, quit when synced](trends-history-and-reports.md#on-a-mac) | shipped | [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [Trends](trends-history-and-reports.md#trends) | shipped | [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [Split view](trends-history-and-reports.md#the-split-view) | shipped | [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [Your year (December 1 to January 15)](trends-history-and-reports.md#the-year-look-back) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [Chapters](trends-history-and-reports.md#chapters) | Preview: Chapters | [insights.md](../../docs/architecture/insights.md) |  |
| [Search notes](trends-history-and-reports.md#search-notes) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [One-page PDF report](trends-history-and-reports.md#the-one-page-report) | shipped | [design.md](../../docs/architecture/design.md) |  |
| [Export my data](trends-history-and-reports.md#export-my-data) | shipped | [data-model.md](../../docs/architecture/data-model.md) |  |
| [Themes, light and dark](trends-history-and-reports.md#themes-and-appearance) | shipped | [design.md](../../docs/architecture/design.md) |  |
| [Reduce motion](trends-history-and-reports.md#reduce-motion) | shipped | [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [App lock](trends-history-and-reports.md#app-lock) | shipped | [design.md](../../docs/architecture/design.md) |  |

### [Insights](insights.md)

What tends to go with each habit, from the journal and, on iPhone, Health, Calendar, Reminders, places and photos.

| Feature | State | Tech doc | Design spec or prototype |
| --- | --- | --- | --- |
| [Where Insights runs](insights.md#where-insights-runs) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [Connecting Health, Calendar, Reminders, Places and Photos](insights.md#connecting-the-sources) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [What it reads, and when a day starts](insights.md#what-insights-reads-and-when-a-day-starts) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [Saved report while updating](insights.md#opening-the-page) | shipped | none |  |
| [Last night against your usual](insights.md#last-night-against-your-usual) | shipped | none |  |
| [How a finding is judged](insights.md#how-a-finding-is-judged) | shipped | [floors-literature.md](../../docs/insights/floors-literature.md) |  |
| [What it costs](insights.md#what-it-costs) | shipped | none |  |
| [How cutting down is going](insights.md#how-cutting-down-is-going) | shipped | none |  |
| [What sets it off](insights.md#what-sets-it-off) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [Places](insights.md#places) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [Daylight](insights.md#daylight) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [Self-experiments](insights.md#experiments) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [Copy as text](insights.md#copy-as-text) | shipped | none |  |
| [Mood, food, training and urges section](insights.md#mood-food-training-and-urges) | Preview: Mood | [insights.md](../../docs/architecture/insights.md) | [stage-2.md](../../docs/design/mood/stage-2.md) |
| [Last week (weekly review)](insights.md#last-week) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Call it](insights.md#call-it) | Preview: Call it | [insights.md](../../docs/architecture/insights.md) |  |
| [Your year (entry row)](insights.md#your-year) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [Calendar suggestion when tagging](insights.md#calendar-suggestion-when-tagging) | shipped | [insights.md](../../docs/architecture/insights.md) |  |
| [What leaves the device](insights.md#what-leaves-the-device) | shipped | [insights.md](../../docs/architecture/insights.md) |  |

### [Claude in your journal](claude-features.md)

Every feature that asks Claude: who may use it, what is sent, and each feature's rules. Also the two server jobs.

| Feature | State | Tech doc | Design spec or prototype |
| --- | --- | --- | --- |
| [Who may use Claude: account, switches, limits](claude-features.md#who-may-use-claude) | shipped | [claude-features.md](../../docs/architecture/claude-features.md), [server.md](../../docs/architecture/server.md) |  |
| [The "Claude is working" screen](claude-features.md#the-claude-is-working-screen) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Suggest tags from notes](claude-features.md#suggest-tags-from-notes) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Ask one question about a note](claude-features.md#ask-one-question-about-a-note) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Tag older notes](claude-features.md#tag-older-notes) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Tidy my tags](claude-features.md#tidy-my-tags) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Last week in words](claude-features.md#last-week-in-words) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Ask your journal](claude-features.md#ask-your-journal) | shipped | [ask-and-analyst.md](../../docs/architecture/ask-and-analyst.md) |  |
| [Investigate (the Analyst)](claude-features.md#investigate-the-analyst) | shipped | [ask-and-analyst.md](../../docs/architecture/ask-and-analyst.md) |  |
| [Ask from Siri](claude-features.md#ask-from-siri) | shipped | [ask-and-analyst.md](../../docs/architecture/ask-and-analyst.md) |  |
| [Letter](claude-features.md#letter) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Say it to log, and earlier days](claude-features.md#say-it-to-log-and-earlier-days) | shipped | [claude-features.md](../../docs/architecture/claude-features.md) |  |
| [Monthly habit summaries (server job)](claude-features.md#monthly-habit-summaries-server-job) | shipped | [server.md](../../docs/architecture/server.md) |  |
| [Clean-up of abandoned guest data (server job, dry run only)](claude-features.md#clean-up-of-abandoned-guest-data-server-job) | partly built | [server.md](../../docs/architecture/server.md) |  |

### [Training and the coach](training-and-coach.md)

The fixed programme, the session player, the Watch, progress and standing, and the Claude coach that can run the plan.

| Feature | State | Tech doc | Design spec or prototype |
| --- | --- | --- | --- |
| [Setting up and the start week](training-and-coach.md#setting-up) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [The programme](training-and-coach.md#the-programme-and-where-it-starts) | shipped | [training.md](../../docs/architecture/training.md) | [evidence.md](../../docs/fitness/evidence.md) |
| [Readiness: easing a day after a poor night](training-and-coach.md#readiness-easing-a-day-after-a-poor-night) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Today's session](training-and-coach.md#todays-session) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Plan](training-and-coach.md#plan) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Sessions and the player](training-and-coach.md#sessions-and-the-player) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [The coach in a session](training-and-coach.md#the-coach-in-a-session) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Bounds and breaches](training-and-coach.md#bounds-and-breaches) | shipped | [training.md](../../docs/architecture/training.md), [coach-contract.md](../../docs/fitness/coach-contract.md) |  |
| [Exercises, figures and how-tos](training-and-coach.md#exercises-figures-and-how-tos) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Step cues](training-and-coach.md#step-cues) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [The player outside the app](training-and-coach.md#the-player-outside-the-app) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Apple Watch: scheduled workouts](training-and-coach.md#apple-watch-scheduled-workouts) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Apple Watch: live workout and heart rate](training-and-coach.md#apple-watch-live-workout-and-heart-rate) | partly built | [training.md](../../docs/architecture/training.md) |  |
| [Race last time](training-and-coach.md#race-last-time) | Preview: Race last time | [training.md](../../docs/architecture/training.md) |  |
| [After a session: celebration, feedback, debrief](training-and-coach.md#after-a-session-celebration-feedback-and-debrief) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Heart rate against target](training-and-coach.md#heart-rate-against-target) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Progress and the record](training-and-coach.md#progress-and-the-record) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Standing, streaks, sessions owed, medals](training-and-coach.md#standing-streaks-sessions-owed-and-medals) | shipped | [coach-contract.md](../../docs/fitness/coach-contract.md) |  |
| [The standing widget](training-and-coach.md#the-standing-widget) | partly built | [training.md](../../docs/architecture/training.md) |  |
| [The coach: who it is and what it may see](training-and-coach.md#the-coach-who-it-is-and-what-it-may-see) | shipped | [coach-contract.md](../../docs/fitness/coach-contract.md) |  |
| [The coach chat and inbox](training-and-coach.md#the-coach-chat) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Talking to the coach, "Tell my coach" from Siri](training-and-coach.md#talking-to-the-coach-and-tell-my-coach-from-siri) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [The intake](training-and-coach.md#the-intake) | shipped | [coach-contract.md](../../docs/fitness/coach-contract.md) |  |
| [Coach running the plan](training-and-coach.md#coach-running-the-plan) | shipped | [coach-contract.md](../../docs/fitness/coach-contract.md) |  |
| [What the coach can do](training-and-coach.md#what-the-coach-can-do) | shipped | [coach-contract.md](../../docs/fitness/coach-contract.md) |  |
| [Workouts outside the plan](training-and-coach.md#workouts-outside-the-plan) | shipped | [coach-contract.md](../../docs/fitness/coach-contract.md) |  |
| [Notifications](training-and-coach.md#notifications) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Training settings and loads](training-and-coach.md#training-settings) | shipped | [training.md](../../docs/architecture/training.md) |  |
| [Private by design](training-and-coach.md#private-by-design) | shipped | [coach-contract.md](../../docs/fitness/coach-contract.md) |  |

### [Food and the kitchen](food-and-kitchen.md)

Logging meals, saved foods, the Food place, the kitchen, meal plans, shopping, spend, households, children, weigh-ins and the meal guide.

| Feature | State | Tech doc | Design spec or prototype |
| --- | --- | --- | --- |
| [Logging what you ate](food-and-kitchen.md#logging-what-you-ate) | shipped | [coach-food-photos.md](../../docs/fitness/coach-food-photos.md) | [one-event.md](../../docs/fitness/one-event.md) |
| [Photos to the coach](food-and-kitchen.md#photos-to-the-coach) | shipped | [coach-food-photos.md](../../docs/fitness/coach-food-photos.md) |  |
| [Saved foods](food-and-kitchen.md#saved-foods) | shipped | [coach-food-photos.md](../../docs/fitness/coach-food-photos.md) |  |
| [A cooked batch](food-and-kitchen.md#a-cooked-batch) | shipped | [coach-food-photos.md](../../docs/fitness/coach-food-photos.md) |  |
| [The Day view](food-and-kitchen.md#the-day-view) | shipped | [food-and-kitchen.md](../../docs/architecture/food-and-kitchen.md) |  |
| [Food Trends](food-and-kitchen.md#trends) | shipped | [food-and-kitchen.md](../../docs/architecture/food-and-kitchen.md) |  |
| [When you eat](food-and-kitchen.md#when-you-eat) | Preview: When you eat | [food-and-kitchen.md](../../docs/architecture/food-and-kitchen.md) |  |
| [The kitchen](food-and-kitchen.md#the-kitchen) | shipped | [coach-kitchen.md](../../docs/fitness/coach-kitchen.md) |  |
| [The week's meals](food-and-kitchen.md#the-weeks-meals) | shipped | [coach-kitchen.md](../../docs/fitness/coach-kitchen.md) |  |
| ["I had this"](food-and-kitchen.md#i-had-this) | shipped | [food-and-kitchen.md](../../docs/architecture/food-and-kitchen.md) |  |
| [Shopping list](food-and-kitchen.md#shopping-list) | shipped | [coach-kitchen.md](../../docs/fitness/coach-kitchen.md) |  |
| [Buying level and weekly food budget](food-and-kitchen.md#buying-level-and-weekly-food-budget) | shipped | [coach-kitchen.md](../../docs/fitness/coach-kitchen.md) |  |
| [Cookbook](food-and-kitchen.md#cookbook) | shipped | [food-and-kitchen.md](../../docs/architecture/food-and-kitchen.md) |  |
| [Food spend](food-and-kitchen.md#food-spend) | shipped | [food-and-kitchen.md](../../docs/architecture/food-and-kitchen.md) |  |
| [Households](food-and-kitchen.md#households) | partly built | [coach-kitchen.md](../../docs/fitness/coach-kitchen.md) | [household.md](../../docs/design/household.md) |
| [Tonight on Today](food-and-kitchen.md#tonight-on-today) | shipped | [today-and-trends.md](../../docs/architecture/today-and-trends.md) |  |
| [Children](food-and-kitchen.md#children) | shipped | [coach-kitchen.md](../../docs/fitness/coach-kitchen.md) |  |
| [Weigh-ins and weight](food-and-kitchen.md#weigh-ins-and-weight) | shipped | [food-and-kitchen.md](../../docs/architecture/food-and-kitchen.md) |  |
| [Eating to match (the meal guide)](food-and-kitchen.md#eating-to-match-the-meal-guide) | shipped | [food-and-kitchen.md](../../docs/architecture/food-and-kitchen.md) |  |
| [What the coach sees of food](food-and-kitchen.md#what-the-coach-sees-of-food) | shipped | [coach-kitchen.md](../../docs/fitness/coach-kitchen.md) |  |

### [Mood](mood.md)

Logging feelings on a wheel and everything built on it. All of it sits behind Settings > Preview > Mood.

| Feature | State | Tech doc | Design spec or prototype |
| --- | --- | --- | --- |
| [The Mood switch](mood.md#the-mood-switch) | shipped | [mood.md](../../docs/architecture/mood.md) |  |
| [Logging a feeling on the wheel](mood.md#logging-a-feeling-on-the-wheel) | Preview: Mood | [mood.md](../../docs/architecture/mood.md) | [critique.md](../../docs/design/mood/critique.md) |
| [Mood on the Day Dial](mood.md#mood-on-the-day-dial) | Preview: Mood | [mood.md](../../docs/architecture/mood.md) |  |
| [Mood with a habit entry](mood.md#mood-with-a-habit-entry) | Preview: Mood | [mood.md](../../docs/architecture/mood.md) |  |
| [Prompts](mood.md#prompts) | Preview: Mood | [mood.md](../../docs/architecture/mood.md) |  |
| [Unanswered prompts](mood.md#unanswered-prompts) | partly built | [mood.md](../../docs/architecture/mood.md) | [stage-3.md](../../docs/design/mood/stage-3.md) |
| [Editing a log](mood.md#editing-a-log) | Preview: Mood | [mood.md](../../docs/architecture/mood.md) |  |
| [The mood history](mood.md#the-mood-history) | Preview: Mood | [mood.md](../../docs/architecture/mood.md) |  |
| [The Journal](mood.md#the-journal) | Preview: Mood | [mood.md](../../docs/architecture/mood.md) |  |
| [Calendar, Before and after, Your notes, Month in review](mood.md#placeholder-views) | placeholder | [mood.md](../../docs/architecture/mood.md) |  |
| [Mood, food, training and urges on Insights](mood.md#mood-food-training-and-urges-on-insights) | Preview: Mood | [mood.md](../../docs/architecture/mood.md) | [stage-2.md](../../docs/design/mood/stage-2.md) |
| [Apple Health: State of Mind](mood.md#apple-health-state-of-mind) | Preview: Mood | [mood.md](../../docs/architecture/mood.md) |  |
| [The coach (mood share shipped; coach asking for a log is a placeholder)](mood.md#the-coach) | shipped | [coach-contract.md](../../docs/fitness/coach-contract.md) |  |
| [Privacy and where mood data goes](mood.md#privacy-and-where-mood-data-goes) | shipped | [mood.md](../../docs/architecture/mood.md) |  |
| [The next Insights model (stage 3)](mood.md#planned-the-next-insights-model-stage-3) | placeholder | none | [stage-3.md](../../docs/design/mood/stage-3.md) |

### [Account, privacy and platform](account-privacy-and-platform.md)

Signing in, guests, the account, encryption and keys, backup, export, Settings, diagnostics, and the Mac and Watch apps.

| Feature | State | Tech doc | Design spec or prototype |
| --- | --- | --- | --- |
| [Sign-in screen](account-privacy-and-platform.md#getting-in-the-sign-in-screen) | shipped | [app-structure.md](../../docs/architecture/app-structure.md), [platform.md](../../docs/architecture/platform.md) |  |
| [Forgotten password](account-privacy-and-platform.md#forgotten-password) | shipped | [app-structure.md](../../docs/architecture/app-structure.md) |  |
| [Guests](account-privacy-and-platform.md#guests) | shipped | none |  |
| [Account Settings](account-privacy-and-platform.md#account-settings) | shipped | none |  |
| [Signing out](account-privacy-and-platform.md#signing-out) | shipped | [app-structure.md](../../docs/architecture/app-structure.md) |  |
| [Deleting the account](account-privacy-and-platform.md#deleting-the-account) | shipped | [app-structure.md](../../docs/architecture/app-structure.md), [data-model.md](../../docs/architecture/data-model.md) |  |
| [End-to-end encryption](account-privacy-and-platform.md#end-to-end-encryption) | shipped | [sealing-and-backup.md](../../docs/architecture/sealing-and-backup.md) |  |
| [The journal key on a new device](account-privacy-and-platform.md#the-journal-key-on-a-new-device) | shipped | [sealing-and-backup.md](../../docs/architecture/sealing-and-backup.md) |  |
| [The recovery key](account-privacy-and-platform.md#the-recovery-key) | shipped | [sealing-and-backup.md](../../docs/architecture/sealing-and-backup.md) |  |
| [Start a new journal](account-privacy-and-platform.md#lost-recovery-key-start-a-new-journal) | shipped | [sealing-and-backup.md](../../docs/architecture/sealing-and-backup.md) |  |
| [Backup and restore](account-privacy-and-platform.md#backup-and-restore) | shipped | [sealing-and-backup.md](../../docs/architecture/sealing-and-backup.md), [backup-format.md](../../docs/backup-format.md) |  |
| [Export](account-privacy-and-platform.md#export) | shipped | [app-structure.md](../../docs/architecture/app-structure.md) |  |
| [Offline and refused changes](account-privacy-and-platform.md#offline-and-refused-changes) | shipped | [app-structure.md](../../docs/architecture/app-structure.md) |  |
| [App lock](account-privacy-and-platform.md#app-lock) | shipped | [design.md](../../docs/architecture/design.md) |  |
| [Households as an account matter](account-privacy-and-platform.md#households-as-an-account-matter) | shipped | [sealing-and-backup.md](../../docs/architecture/sealing-and-backup.md), [data-model.md](../../docs/architecture/data-model.md) | [household.md](../../docs/design/household.md) |
| [Settings](account-privacy-and-platform.md#settings) | shipped | none |  |
| [Settings > Preview](account-privacy-and-platform.md#settings--preview) | shipped | each feature's area doc |  |
| [About and Diagnostics](account-privacy-and-platform.md#about-and-diagnostics) | shipped | [diagnostics.md](../../docs/architecture/diagnostics.md) |  |
| [Crash reporting](account-privacy-and-platform.md#crash-reporting) | shipped | [platform.md](../../docs/architecture/platform.md) |  |
| [The Mac app](account-privacy-and-platform.md#the-mac-app) | shipped | [platform.md](../../docs/architecture/platform.md) |  |
| [The Apple Watch app](account-privacy-and-platform.md#the-apple-watch-app) | partly built | [iphone-extras.md](../../docs/architecture/iphone-extras.md) |  |
| [What leaves the device](account-privacy-and-platform.md#what-leaves-the-device) | shipped | none |  |

## Planned

- What is being built next, and in what order: the Next queue in [HANDOVER.md](../../HANDOVER.md).
- Ideas not yet scheduled, by stage: [ideas/README.md](../../ideas/README.md).
- Stage 3 of the mood work (the next Insights model) is the one plan specified here, under
  [Mood](mood.md#planned-the-next-insights-model-stage-3).

## Known gaps

Known defects, debt and what has never been checked on a device: [tech-debt/README.md](../../tech-debt/README.md).
