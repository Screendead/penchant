# Insights sources: Health, Calendar and Reminders, triggers, experiments, places, daylight, note search

**Health** (iOS only; `ios/Runner/HealthChannel.swift`, `lib/insights/health_source.dart`). Nothing read from
Health leaves the device: not Firestore, analytics or crash reports. One exception (Jack, 2026-12-08): while Train's
"Share Health with your coach" is on, each coach request carries weekly means of HRV, resting heart rate and sleep and
VO2max medians, and, once the person has agreed to the switch's second wording (`coachHealthSeen` 2), the chat coach's
requests add 14 days of daily steps and workout minutes (Coach, `training.md`). Workout distance is read for medals
and never sent. `vo2Max` is read for that alone and kept out of Insights' outcomes. `height` (version 8) is read only for Train's intake suggestions (`training.md`, Intake) and kept out too. `bodyFatPercentage` (version 9) is read for Train's weight page and, under the Health switch at words 5, the coach's latest body fat (`training.md`, Weigh-ins), and kept out too; `bodyMass` is drawn on the same page. Weigh-ins are never written to Health, since `bodyMass` is in `readTypes`. The only writes besides the workouts Train's watch app saves (`training.md`) are a strength habit's entries, on
the person's say-so (A habit's strength, `data-model.md`): `numberOfAlcoholicBeverages` and `dietaryCaffeine`, never in
`readTypes`, so Insights cannot read Penchant's own samples back as an outcome; keep them out of it. Insights' daily values live in
`health-daily.json` in Caches (not backed up; `lib/insights/health_sync.dart`); each open asks the channel's
`changes` (an `HKAnchoredObjectQuery` per type from its saved anchor, state in Caches' `health-sync.json`, pure part
`HealthDays.SyncState`, tested by `tools/health-days.test.sh`) and rereads only the days named, the days since, sleep
by calendar year, and in full a type with no anchor or a deletion (HealthKit gives a deleted sample no date), then
acknowledges the generation once the store is written. Hours after a use (`lib/insights/hours_after.dart`) times each moment
from that day's waking: the night in Health, else, for a day with none (a Watch charged overnight), `wakingFromSteps`:
the first sustained steps after the longest still span from 18:00 the evening before to 15:00, read one span a night
under `wakingStepsKey`, apart from the `stepCount` spans around moments. Such moments are never set against a recorded
night's (that waking runs late), the finding's basis says waking was estimated from steps (`stepWakingDays`), and the
hour-before comparison leaves them out. Menstrual flow is read as days with flow (value 1, never the
amount) and is no outcome: `InsightsInput.from` takes it out of the outcomes and `cyclePhases`
(`lib/insights/cycle_phase.dart`) infers each day's phase from those days alone (menstrual through the bleed, luteal
the 14 days before the next start, follicular between; only in whole cycles of 24 to 38 days). The five day-after
comparisons hold it fixed as a `DayCondition` (indicator columns in `_timeTerms`) when every phase has a week of the
comparison's days; such a finding's `heldFixed` names it and its basis line says so, and nothing else shows the cycle.
`HKObserverQuery`s with hourly background delivery
(`com.apple.developer.healthkit.background-delivery`), started in `didFinishLaunching`, mark changes while the app is
closed. The Health sheet resets the anchors; a store over 30 days old is read again in full. State of Mind (iOS 18+,
`#available`-gated; older systems read no rows and observe nothing) is `moodValence`: the day's mean valence, -1 to
1, of its daily-mood logs, else its momentary emotions (`HealthDays.moodRows`), leaving out the samples Penchant wrote
itself (`HealthDays.ownMood`: this app's bundle identifier, or a `penchant.mood.` sync identifier from another of the
person's devices), so a mood log written to Health under its switch (`mood.md`) never counts twice. Writing State of
Mind changes no read type, so `healthReadTypesVersion` stays. Insights judges it only from 14 days
with a log (`withEnoughMood`), floors it at half the SD of the person's daily valence (`FloorRule.ownSpread`; Jack,
round 16 `mood-floor` A, after Norman 2003) and words it without numbers (`MetricCopy.inWords`: "slightly less
pleasant", Health's labels for levels). Each change to `readTypes` raises `healthReadTypesVersion`. The device keeps the version it last showed the sheet for (`healthAskedVersion`), and `healthAskAgainProvider` (Insights' "Allow new Health data" card, and the sheet `askHealthAgainOnce` shows once a run from Train and the intake) asks only while that is below the current one: HealthKit's `getRequestStatusForAuthorization` can only veto (`unnecessary`), never ask again for a set already asked for, since it says `shouldRequest` for as long as any type stays undetermined and HealthKit never says what was allowed to be read.

**Calendar and Reminders** (iOS, plus the Mac's tag picker below; EventKit, full access asked from a card on Insights, read-only, nothing kept on
the device or sent anywhere but in a Full debug bundle its owner sends, as each event's times and number of people
(`diagnostics.md`): each open reads again). `ios/Runner/CalendarChannel.swift` gives each timed event's start,
end and number of people listed, never who (`lib/insights/calendar_source.dart`, a year per read), which
`lib/insights/after_event.dart` compares with the hour after, and `lib/insights/calendar_days.dart` makes into daily
features (time in meetings, events, back-to-back runs, events of `calendarCrowdedAttendees` or more people, events over
`calendarLongMinutes`), each judged from `calendarDayMinDays` days above 0: whether a habit is used on more of the days
above the feature's median, with weekend, trend, period and the day before's use held fixed, in the page's family with a
10-point floor (`CalendarDay`, `report.calendarDays`, cards under What sets it off). The features never become
outcomes, so nothing compares meetings after a use. `ios/Runner/RemindersChannel.swift` gives each reminder's due and completion times alone
(`lib/insights/reminders_source.dart`), made into two daily outcomes beside Health's: reminders completed that day
(`remindersCompleted`) and due that day but not done by its end (`remindersMissed`), each from its first day above 0
and judged only with `minSessionDays` such days. Both providers turn a failure or a 30 s timeout into nothing, since
provider errors reach Crashlytics. Like everything in Insights they wait for Health values. Outside Insights, the
trigger picker (`showTriggerPicker`'s `at`: the record sheet and editor pass the sheet's time, `logOne`'s "What was
going on?" the log's; the widget's prompt passes none) reads the hour before the entry once as it opens, only with full
access already granted, and offers `work/meeting` first under "Suggested from your calendar" when an event of 15 minutes
or more ended in that hour (`lib/insights/calendar_suggestion.dart`, 3 s timeout, never picked until tapped). On macOS
that suggestion is the calendar's only use (no Insights there): the macOS Runner compiles the same
`CalendarChannel.swift` (sandbox entitlement `com.apple.security.personal-information.calendars`, Runner only), and
the picker reads `pickerCalendarSourceProvider` (`lib/providers/mac_calendar_provider.dart`), which there answers
no access until Settings' macOS-only "Suggest tags from Calendar" switch is on (per device, off by default; turning
it on asks for access, a refusal points to System Settings); `calendarSourceProvider`, which Insights reads, stays
iOS-only.

What sets it off also compares triggers (`lib/insights/trigger_amounts.dart`, cards in
`lib/widgets/trigger_amounts_card.dart`): per habit, the amount per entry on entries tagged a trigger against its other
tagged entries (untagged ones say nothing, so they are left out, and the card says how many were tagged), each day's
mean per entry as the unit, in the page's false-discovery family. A trigger counts under its tree path, its top-level
area, or as its free-text label; `HabitUse.triggers` carries them from the opened entries, so a locked entry reads as
untagged. Day-note tags are compared the same way at day level (`lib/insights/day_tags.dart`, cards in
`lib/widgets/day_tags_card.dart`): `insightsProvider` reads every note once per open through `allDayNotesProvider`
(a failed read leaves them out; a locked note reads as untagged) and `dayTagsFrom` passes each tagged day as
`InsightsInput.dayTags`. Per habit, the rows are the tagged days of its span (untagged days say nothing and are left
out, a day with no entry counts as 0) and the response its `lateDayTotal`, fitted on the tag with the habit's usual
total on that weekday (over its whole span), a trend, period levels and the day before's total held fixed, widened by
`judgeDays` and its block bootstrap like `calendarDays`; at least `minExposedDays` days each side and 10 residual days,
in the page's family, floor 20% (`dayTagFloor`, the entry triggers', read on both the held-fixed and the shown
difference). `test/insights/day_tags_test.dart` holds its null simulations (independent tags, and tags kept for the
heavy weekdays, which without the weekday column gave 42% false cards) and its power. Where a habit's day-tag finding
and its entry-trigger finding name the same tag or area and point the same way, `dayTagCards` says both on one card
("By day and by entry") and takes it off the trigger card. Each unarchived habit on no before-a-use, pair (either side), calendar, place trigger or day-tag card gets one reason, on a
drill-in page (`InsightsSetsOffPage`) as What it costs keeps its refusals: `setsOffRefusals`
(`lib/insights/sets_off_refusal.dart`) picks the most telling refused comparison by `refusalRank`, else says the habit
has no entries or nothing to compare against.

**Self-experiments** (iOS only; round 17 option C, Jack, 2026-11-13; kinds and the suggestion, Jack, 2026-12-15).
Three kinds of plan (`ExperimentKind`, `lib/insights/experiment.dart`): "none" (none of the habit from 18:00), for a
with-and-without link; "cut-off" (none after a time of the person's own: a time-of-use line's cut, else the median
last use down to the hour), for a time of last use; "less" (at most half the usual day's total, the median on days with
it, down to a whole amount when every amount is whole and under an amount line's cut; a usual of 1 gives none), for an
amount. A daily habit, which never has the without-days a with-and-without comparison needs, can take a cut-off or
"less". `experimentIdea` works the rule out from the last 90 days of the journal and the share of them it would have
changed (`ExperimentIdea.share`: for "none" only days whose every use is from 18:00, since an earlier use keeps the day
a day with the habit (`DailyHabitSeries.firstUseMinutes`); for a cut-off days whose last use is at or after the time;
for "less" days whose total is over the limit; for a line only those it would take across the cut); a slope's per-step effect is scaled to the change on a day the
rule changes. No plan is worked out when the rule changes none of the last 28 days (`experimentRecentDays`), so a
habit given up since gets none. A finding card (with-and-without, amount or time, a day or more later, a sleep, heart or activity
measure in numbers, each with a unit: step count's is "steps", more or fewer; `experimentKindFor`) offers "Test this for 6 weeks" while no plan runs (one at a time).
`ExperimentPage` sets 2, 4, 6, 8, 12 or 16 weeks, each with the 96% half-width to expect, t(2n − 2) × spread × √(2/n), n the
days each way times the share of the last 28 days, from the measure's first value, that have one (`experimentCoverage`;
0 for a measure no longer recorded, which is then never suggested), the spread its SD over the last 90 days (14 values at least), and words for how often that length would tell the expected difference
from none. Every chance stated is for `ExperimentIdea.expected`, and the words say what it allows for: the finding's
effect, shrunk for having been picked (`selectionShrink`), on `share` of the days, kept on `adherence` of them. The
shrink is the conditional maximum-likelihood one (Zhong and Prentice 2008; Reid, Taylor and Tibshirani 2017 for a
Benjamini-Hochberg pick): on the p-value's scale, the mean whose normal cut to |Z| > c has the observed z as its mean,
c the highest of the false-discovery line the report kept findings under (`InsightsReport.findingCutoff`, k·q/m from
`falseDiscoveryLine`), the gates' 95% and the z at which the finding would have been the person's floor; near the line
it shrinks hard, far above it hardly. Adherence (`experimentAdherence`) is 80% with no plan behind, then blended with
the person's own finished plans as if the prior were 10 test days: of their test days the rule would bind (estimated
from how often their as-usual days broke it, `ExperimentResult.usualBroken`), the share kept.

*The suggestion* (`experimentSuggestionProvider`, `ExperimentSuggestionCard`) heads Insights while no plan runs. It
draws only on findings the page shows, so on nothing the false-discovery step refused (`experimentIdeas`: each shown
finding of a live habit a kind of plan tests, daily habits included through a cut-off or "less", except an amount line
shown with its recovery, whose card offers no plan). Plans are ranked by `rankExperimentIdeas`: each gets the shortest
length up to 8 weeks at which it would tell its expected difference from none 70% of the time, else the shortest of 8,
12 and 16 weeks that clears the 30% bar (`experimentSureWithinWeeks`), with the measure's spread and coverage, so a plan
suggested at 8 weeks before 12 and 16 existed still is; one under 30% at 16 weeks, or with no spread, is left out; then most likely first, the shorter
plan, the larger expected difference against the floor, the key. Simulated (an independent check's harness, rerun
2026-12-15) for a daily coffee whose last cup from 16:00 costs deep sleep, 56 nights, spread 16: the card shows in 3.4%
of 3,000 runs with a 12 min effect and 0.37% with none, and with no effect over three habits and three sleep measures
in 0.5% of 600 (58.5% when it drew on leaning links). Its reach is low because the honest figure (shrunk, 80% kept,
96%) must still clear the 30% bar: at 12 or 18 min the truth itself would be told under 30% of the time at 80% kept, so
any card shown there overstates (stated 51% and 42%, 13% and 28% came true). Where the truth clears the bar, stated
and realised agree: 44% stated and 42% found at 24 min, 49% and 55% at 30 min, 80% kept. A card shown with no effect
still states about 50% (2% came true). A cut placed past the true step (17:00 for a 16:00 one) moves nothing, which no
correction sees. In the in-repo `test/insights/experiment_suggestion_sim_test.dart` a plan (mostly "Test this") is
offered in over 40% of runs with the effect and the card shows in under 5% without one. "Not now" puts that idea (habit, measure, kind) off for 30 days (`ExperimentStore.dismissed`, in the
sealed file, so it names no link outside it).

*Why not* (Jack, 2026-12-15). A finding card that offers no plan says why in one muted line
(`ExperimentWhyNot.card`). The button and the line come from one call (`experimentCardOffer`: the card's gates in
`experimentCardBlock`, then `experimentOffer`, which `experimentIdea` wraps), so they cannot disagree; neither shows
while anything loads. Each gate is an `ExperimentBlock`. With no suggestion, the top of Insights says why in one line
(`experimentOutlook`, `ExperimentWhyNot.top`): no key, a plan running, no findings, the reason every finding shares,
a plan put off and when it returns, a measure with too few recent values, or the strongest lead (highest chance at 16
weeks) and the weeks it would need to reach the 30% bar (`experimentWeeksNeeded`, up to 156). Under it, or under the
suggestion, small: findings shown and how many a plan could test. The card puts its button on the headline finding
only, so a testable finding among a card's others counts at the top but offers no button.

The days come from a stored seed (mulberry32, since `dart:math`'s `Random` promises no sequence across SDKs), the same
for every kind: each week draws 3 or 4 test days, each pair of weeks 4 and 3, every week from its own stream so "Run it
4 more weeks" keeps the days planned. The rule is always a limit against "as usual", never "have it". Today shows the
day's strip above the dial and shades the dial from the rule's time on "none" and cut-off test days. Once the last
measure is in, Insights' "Your experiment" compares the measure after test days with after "as usual" days by a 96%
Welch interval (`experimentLevel`), intention to treat: a test day the journal shows broken (a use from the time to 05:00, or a total to
05:00 over the limit: `brokeOn`) is reported as missed and still counts as a test day (`analyseExperiment`;
`test/experiment_test.dart` and `test/experiment_kinds_test.dart` run a null simulation per kind, about 4% clear,
and a 14 min effect on the 80% of test days kept, found at the stated rate, centred on 11.2). An
independent check (2026-12-15) found the verdict at or under 5% with no effect at every length under lag-1
correlation 0.5 or 0.8, a weekly cycle, nights missing more at weekends and adherence that falls on weekends and after
bad nights (2.8 to 4.8%; the kind never reaches the interval, so one kind stands for all). That check's 95% figures predate the 96% level. When the true effect is the one promised, lines and amount
slopes are found at about the promised rate at 80% kept (a time line's 8 weeks 18% against 22%, an amount slope's 16%
against 14%); a time slope's promise assumes the late use moves to the cut-off (dropped instead, far more comes true);
"none from 18:00" from a with-and-without link promised 1.8 min where any use costs and 1.2 to 1.7 came true (3.8
promised before the share counted only days with no earlier use).

*Run-ons.* "Run it 4 more weeks" on an unclear result extends the plan from the day after its last measure is in,
never straight on, so `ExperimentPlan.lookDays` sees each run-on as a new look (at most two: `canRunOn`). Judged afresh
at 95% each time, no effect came out clear 7.8% of the time after one run-on and 9.7% after two. Now each look is
judged at a level from an alpha-spending boundary (Lan and DeMets): `experimentSpend` lets noise come out clear at
most 4% by the planned look, 4.4% by the first run-on and 4.8% by the second, the boundaries found by recursive
numerical integration over the looks' planned days (`experimentLevels`; a 6-week plan's run-ons are judged at 98.99%
and 99.07%). A run-on's result says it was judged more strictly and at what level (`ExperimentWords.stricter`).
Simulated, 30,000 runs each, with no effect: after two run-ons 4.62 to 4.86% clear at independent nights (6 weeks:
3.97%, 4.44%, 4.86%, each ±0.13), 2.7 to 3.4% at lag-1 correlation 0.5. The 12- and 16-week plans
need no new spend: `experimentLevels` takes any looks, and `test/insights/experiment_runon_sim_test.dart` (30,000 runs
a cell with `--dart-define=RUNON_SIM_RUNS=30000`, 2,000 by default) finds, by the planned look, first run-on and second,
12 weeks 3.80%, 4.15%, 4.57% at independent nights and 2.26%, 2.50%, 2.71% at lag-1 correlation 0.5; 16 weeks 3.96%,
4.42%, 4.83% and 2.31%, 2.50%, 2.73% (each ±0.13). The planned look moved from 95% to 96%, so a
stored result near the line can read unclear after the update. The
plan (`ExperimentStore`, plans only; results are worked out again from Health and the journal on each open) is the
sealed file `experiment` under Application Support, not Caches (`DeviceFiles.keptForUser`, same layout, other users'
folders removed on first use, cleared with the rest on sign-out and deletion), so the Mac never sees it. A "none" plan
is written as before; another kind has no `fromHour` and keeps its rule under `kind` and `param`, so a build from
before the kinds, which requires `fromHour`, reads it as no plan rather than as "none from 18:00": there it shows no
running plan and offers a new one, notifications already scheduled still arrive for up to a week, and saving any plan
there drops the other kinds' plans and the dismissals. A plan's length is only its `weekStarts`, so a build from before
12 and 16 weeks reads such a plan, run on or not, as any other (`test/experiment_kinds_test.dart`), and a step-count plan
shows its numbers without a unit there. A kind this build does not know reads as no plan. Its optional
notification (`experimentNotices`, ids from 1000, a week ahead, topped up on each launch, cancelled on stop, finish and
sign-out; first offered half an hour before the rule's time, between 07:00 and 17:30, or at 07:00 for "less") says
"Experiment, day 9 of 42" and what kind of day it is ("a none day, from 18:00", or
"a test day"), never the habit, an amount or the person's own time; the instruction is shown in the app. Permission is asked only
when it is turned on. Stopping removes the plan with no result.

**Places** (iOS only; Core Location visits, opt-in from a card on Insights: When In Use first, then the upgrade to
Always, which Apple shows at most once; `NSLocation...UsageDescription` strings, no background mode or paid
capability). `ios/Runner/PlacesChannel.swift` makes its `CLLocationManager` in `didFinishLaunching`, since the system
relaunches the app for a visit, and holds each visit (arrival, departure, coordinates, accuracy) in memory only, never
on disk, until Dart takes it (`lib/insights/places_source.dart`: `take`, then `ack` once sealed; `reported` on each
visit). `placesProvider` (`lib/providers/places_provider.dart`, built at launch by `MyApp`) drains them at launch, on
each report and on resume, once a key is loaded, into the sealed device file `places`: `PlaceStore`
(`lib/insights/places.dart`) clusters visits within 150 m into places numbered from 1 ("Place n" until renamed on the
card) and keeps the stays. A visit reported while no key is loaded is lost if the process ends first. `atPlace`
compares, per habit and per place (the 5 with the most waking time), the share of a day's 07:00-23:00 entries logged
during a stay there with the share of those hours spent there, by day, on days with an entry and an hour both there
and elsewhere: 14 days at least, in the report's false-discovery family, floor 10 points. Findings show under What
sets it off; names stay out of the engine and the report codec (results carry the place id). Once location is on, the card's
"Add history from your photos" (`lib/providers/photos_provider.dart`, on request only, never observing the library)
asks PhotoKit for read access and `ios/Runner/PhotosChannel.swift` reads each user-library asset's creation date and
location alone, off the main thread; limited access reads only the shared photos. Tapping a place on the card opens
`PlaceSheet` (`lib/widgets/place_sheet.dart`; Jack, 2026-11-13) to name it: when the person was there, from the stays,
and, only with photo access already given (it never asks), thumbnails of up to 12 photos taken during its stays (a fetch by date:
reading every asset's location took seconds) and within the place's 150 m (the channel's `near`, in memory only, never kept). Its "Show on map" asks `PlacesChannel`'s `mapSnapshot`
(`MKMapSnapshotter`) only on the tap: the one time a place's coordinates leave the device, to Apple, and the sheet
says so first. No address lookup. The card lists the places the engine judges, then the 5 others with the most time,
photo stays included. `photoRuns`
(`lib/insights/photo_stays.dart`) makes a stay of two or more photos within 150 m on one day, at most 90 minutes
apart, spanning 15 minutes or more; a lone photo gives nothing. `PlaceStore.withPhotoRuns` replaces the photo stays
(source `photos` in the file, format 2; format 1 still opens), joins them to the same places without moving a visited
one, and `withoutPhotos` removes them and the places only photos gave. `atPlace` ignores photo stays: time outside
them is unknown, and in simulation (#296) photos set off by a habit raised false cards above the family's rate even
counting only the hours they cover, with too few days to find a real difference. They only find and name places;
`roughLocationOfPlaces` ignores them too.

**Note search** (`lib/notes/note_search_page.dart`, `/search`, from the Penchant menu and the Mac's Edit > Find,
Cmd-F, which `MyApp` hands `AppMenuBar` while someone is signed in and the app is not covered). It searches entry
notes, day notes and saved follow-up answers on the device, from the whole-journal read and `allDayNotesProvider`;
locked items are skipped and counted. Word search (`lib/notes/note_search.dart`, pure) folds case and diacritics
(`FoldedText` keeps each folded unit's span of the original for highlights), drops English stop words unless the
query is nothing else, lets a word of three letters or more match words it begins, and ranks every word (or the
query as written) above some words (more of them first), recent first within each; results group by day and open
the entry editor or day note sheet by their routes. Meaning search (`lib/notes/note_meaning.dart`) asks
`ios/Runner/SentenceEmbeddingChannel.swift` (both Runners) for Apple's `NLEmbedding.sentenceEmbedding` in the
device's first language, embeds notes lazily in batches of 64, keeps the vectors in memory for the signed-in uid,
and adds notes matching no word from cosine 0.40, below every word match under "Close in meaning". It is off by
default behind a per-device switch on the page (`noteSearchMeaning`), shown only where the embedding exists:
on `tools/note-search-trial.swift`'s made-up notes it put an expected note in the top 3 for 8 of 15 queries against
words' 10 and combined 11, and 1 of its 25 meaning-only results was expected. Keep that script's rules in step.

**Daylight** (`lib/insights/daylight.dart`, no network, no permission of its own). A `RoughLocation`, whole degrees,
held in memory only: the place with the most stay time (`roughLocationOfPlaces`), else the device time zone's city
(`deviceTimeZoneProvider`, `flutter_timezone`, 2 s timeout; `lib/insights/zone_locations.dart`, generated from the
system's `zone.tab` by `tools/zone-locations.py`); an unknown zone gives none. One location serves the whole span
(travel ignored). `sunTimes` is the sunrise equation with NOAA's terms (upper limb, refraction), polar days 24 or 0
hours. `dayLengths` is a `DayCondition.measure` (a quantity, not levels) in `InsightsInput.conditions`: `_timeTerms`
adds it as one centred column only when every day has a value, its own inflation against the trend, month and shift
terms and the habit's column's beside them are both within `maxVarianceInflation`, so it never turns a comparison into
a refusal by itself. Over months it is nearly all month levels and trend and seldom joins; a finding that held it says
"compared at the same length of day". No "after sunset" comparison: at a fixed clock hour, a habit logged in the
evening would look tied to darkness through winter alone.

**Your year** (`lib/year/`, `lib/providers/year_provider.dart`). A row at the foot of Insights, beside Last week, from
December 1 to January 15 (`reviewYearFor`: this year through December, last year until the 15th) opens `YearPage`
(`/insights/year`): a swipeable run of cards, each one dial of the year in the Day Dial's grammar (January at the top,
months as spokes, quarters heavier, each day a stroke in from the rim scaled to the habit's 95th-percentile day, a
hand tip where a running year has reached). A cover with one ring per habit (oldest outermost), a card per habit
logged on at least `habitFloorDays` days (busiest and quietest month by daily average over that month's days in the
span, counted only with `monthFloorDays` of them), Training (the plan's sessions logged done, snacks excluded, from
`everySessionLogProvider`) and Weigh-ins (the year's first and latest, the rest as an ink line) when there is enough to
draw; no card is zero-filled. `buildYearSummary` is a pure fold; the journal comes from the same
`viceActivityRangeProvider(insightsRange(today))` key Insights reads, so opening it costs no second read. A journal
begun mid-year says "Since <day>"; nothing is stored or sent. The dial draws round once over 1.6 s when its card first
shows; under reduce motion it fades in over 150 ms (`AnimationBehavior.preserve`).

**The streams family and the run without Health** (`mood.md`, Insights; the contract is
`docs/design/mood/stage-2.md`). While the Mood switch is on, mood, food, training, weight, urges and check-ins are
compared with each habit in a false-discovery family of their own (`InsightsReport.streams`), which the page's family
never meets, and an iPhone with no Health values still gets a report from the journal's own comparisons
(`insightsRunsOnJournalAlone`), each Health-dependent one left out with its reason. With the switch off, everything
in this file is as it was: no report and no journal read without Health values.
- **The family** is eighteen comparisons (`linkTests`, `lib/insights/links/`), each one link per habit and subject:
  five of the wheel's mood (`mood_links.dart`: the day after a use and after more of it, the day before, the three
  hours before a use, and as an entry is logged), ten of food, training and weight (`body_links.dart`: a day's
  caffeine, alcohol, kcal and last meal, sessions and their effort, the weight trend, and the next day's kcal,
  effort and weigh-in) and three of urges and check-ins (`urge_links.dart`: a noted urge the day before, the urge
  at the day's first entry against its total, check-ins before the usual first use). Urges and check-ins are only
  ever the column judged, never the response and never counted. It has its own Benjamini-Hochberg step
  (`judgeLinks`) after the page's family is judged; neither reads the other's p-values, so the page's family gains
  no comparison and loses no finding (`test/insights/links/streams_off_test.dart`).
- **What each holds fixed**, its least days and its floor are in the contract's section 5. Every one holds the
  weekday, a trend and a level per period; a comparison through `whatFollows` runs on a private `OutcomeSeries` and
  must hold the weekday (`mustHold`) or refuse. The two day-after mood comparisons also hold the mood on the
  habit's own day (`moodThatDay`), so a low day that brought the habit on is not read as the habit lowering the day
  after, and read both days from the check-ins before the habit (`moodBeforeHabit`), so a habit with none before it
  refuses. Only `food.day.lastMeal` needs Health (sleep onset) and refuses without it.
- **The run on the journal alone** makes the page's comparisons that need no Health value (habit after habit,
  calendar, places, entry triggers, day tags, the check-in card, the reminder and training outcomes) and the whole
  streams family; what was left out is listed under "Needs Apple Health" (`StreamsReport.unavailable`). Such a
  report is not kept in `last-report`, and experiments stay unavailable.
- **Calibration** is measured, never tuned: each comparison's null and power simulations sit beside it
  (`test/insights/links/mood_*`, `body_*`, `urge_*`), and `link_family_null_test.dart` holds the share of made-up
  people with no link who are shown any card to one in ten (measured 8.8% of 400, 7.2% of 1,000; the contract's
  section 9, which also holds what an independent check on a harsher made-up person found, fixed and left open). A
  comparison over a line is fixed in its design.
- Nothing but the Insights page and the trace reads a link (`link_leaks_test.dart`). The page is drawn to PNGs by
  `test/insights/links/link_cards_render_test.dart`.
- **Stage 3** (the model that replaces today's cards) is planned in `docs/design/mood/stage-3.md`; no engine is built
  yet. Its acceptance gates are measured by an engine-agnostic harness over made-up people with planted links
  (`test/insights/truth/`). Recovery is gated relative to the engine that shows every correlation (at least half of
  what it finds over the same links, span and strength) with a false share of at most 0.10; the CI checks fail that
  engine on false share and one that shows nothing on recovery.

**Chapters** (`lib/chapters/`, round 34, Jack picked it 2026-12-16). Behind Settings > Preview > Chapters, off by
default; a menu item after Search and `/chapters` while it is on. `chapters_math.dart` (pure, run with `compute()`)
splits whole Monday weeks of every habit, done Train sessions and weigh-ins into chapters: series standardised by
median and week-to-week noise, PELT over a summed Gaussian mean-shift cost (penalty 1.5 x series x log(weeks), chapters
at least 4 weeks, at most 12), boundary certainty from a 4-week moving-block bootstrap with a likelihood profile.
It reads `viceActivityRangeProvider(insightsRange(today))`, `everySessionLogProvider` and `weighInsProvider` only, and
claims no causes. Names the person gives are sealed in the kept file `chapter-names` (`sealing-and-backup.md`);
nothing leaves the device.

**The trace** (Diagnostics' Insights section, `diagnostics.md`). A new gate in `what_follows.dart` goes through
`_Judged.check`, which returns the gate's own boolean, so the trace names it and the result cannot change; a new
comparison of the page's family
is timed with `insightsStage` and joins `InsightsRecorder.alongside` (the streams family never does: it has its own
step and its own key in the trace). The recorder is only ever written: the engine
never reads it, and `test/insights/insights_trace_test.dart` compares a traced report with an untraced one.

**Call it** (`lib/call_it/`; Settings › Preview › Call it, off by default). On the weekly review the person guesses
next week's total for each habit and for training sessions: a central guess and a range (`range_control.dart`).
Finished weeks are scored against the journal's week totals (`call_scoring.dart`): which way the guesses lean and how
often the ranges hold, worded only after enough weeks. Calls live only on the device, in the kept sealed file
`call-it` (`keptForUser`, `callsVersion` 1), so iOS emptying Caches never loses them; sign-out and deletion clear it
with the other sealed files. Backup, restore and export do not carry it yet: the backup file (`BackupFile.version`
2) holds Firestore collections only.
