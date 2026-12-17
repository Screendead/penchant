# Insights: the engine, its sources, experiments and the weekly review

## The engine

`insightsProvider` (`lib/providers/insights_provider.dart`) builds an `InsightsInput` (`lib/insights/insights_report.dart`)
from the whole journal (`viceActivityRangeProvider(insightsRange(today))`), Health's daily values and samples, and the
other sources below, and `computeInsights` turns it into an `InsightsReport`. Everything runs on the device; the page is
`InsightsPage` (`lib/insights_page.dart`). The span runs from the first entry of any habit to today; each habit is
judged only over its own span, first use to last, so days before it was logged are never "without" days. Archived
habits get no results (`skip`) but stay columns in other habits' models. A day's amount, last use and heavy days use
`lateDayOf`: an entry before `lateUseCutoffHour` (05:00) belongs to the evening before. Entries timed by a guess count
in day totals but not where clock times are compared.

### Shared rules

- **Gates** are `InsightGates` (`lib/insights/what_follows.dart`): at least `minDays` (21) usable days, 7 with and 7
  without the habit, an interval at `level` (95%), variance inflation under `maxVarianceInflation` (5).
- **Model.** Each day comparison is one least-squares fit of the outcome on the habit's column, every other habit's use
  that day (joined most used first while the design stays solvable), and the time terms (`_timeTerms`): a centred
  trend, a level per period (`periodsOf`: calendar months, one with under `minPeriodDays` usable days merged into the
  next; a one-period span splits into halves), a step at each lasting level shift of the outcome (`step_changes.dart`)
  with a week of days on each side, and each `DayCondition` that keeps the fit sound (cycle phase, `cycle_phase.dart`;
  day length, Daylight). What was held fixed is named on the finding (`heldFixed`).
- **Noise.** `judgeDays` widens the standard error for lag-1 resemblance of neighbouring days (`serialInflation`,
  from `minSerialPairs` pairs, at most `maxSerialCorrelation`) and the result must also clear a block bootstrap
  (`bootstrapBlockDays` 7, `bootstrapReplicates` 2000); failing either is `withinNoise`.
- **Refusals** (`RefusalReason`): too few days; `uneven` (one half of a one-period span used over `maxUseRateRatio` (3)
  times as often as the other beyond `unevenSignificance`, under `minMixedPeriods` periods with both kinds of day, or
  inseparable from the time terms); `entangled` (another habit on nearly the same days; names it); `withinNoise`;
  `oneDay`, `steadyAmount`, `steadyTiming`, `followsAmount`, `followsBedtime` (amount and time kinds); then, set by the
  report, `chance` and `tooSmall`.
- **One family.** Every comparison on the page with a p-value forms one Benjamini-Hochberg family at
  `falseDiscoveryRate` q = 0.1 (`controlFalseDiscoveries`): the day-after kinds and hours after (`after`) plus, as
  `alongside`, before-use, triggers, day tags, check-in urges, pairs, after-event, calendar days, places, level shifts
  (with every search that found none), falls, rises and recovery. Each kind is judged by its own `judge...` function
  against all the others' p-values, so adding a comparison anywhere tightens every kind. A refused fit still counts as a
  comparison made. The report keeps the line (`findingCutoff`, from `falseDiscoveryLine`) for experiments.
- **Floors** (`metricFloors`, sources in `docs/insights/floors-literature.md`) are applied after the family, so they
  only hide: `resolveFloors` takes each outcome's floor by its `FloorRule` and raises it to half the person's
  night-to-night typical error (`noiseShare`, `typicalError`, from `minNoisePairs` pairs). `practicalSize` measures a
  finding in floors (an amount or time effect across the habit's interquartile range of days, a use's as it is);
  under 1 is `tooSmall`. Mood is worded without numbers (`MetricCopy.inWords`).
- **Shown.** `shownFindings`: at least one floor, one of a slope and its line per habit and outcome
  (`oneOfSlopeAndLine`: the line when its Bonferroni-multiplied p is still smaller), largest standardized first. Each
  habit with no finding shows one refusal, the most telling by `refusalRank` (too small, entangled, chance, uneven,
  one day, within noise, steady or follows, too few days).

### Comparisons of the day after

Outcomes are Health's daily values with a `metricCopy`, read `insightsLagDays` (1) after the day: the night that
follows for sleep and night measures, the next day's value for the rest. Today is never a row.

- **Use** (`whatFollows`, `InsightKind.use`): days with the habit against days without; the effect is in the outcome's
  units.
- **Amount** (`doseFollows`, `dose`): among days of use only, the day's total as the column, per `doseStep` (one unit,
  or a round step within one SD when totals are spread wider than 3 units or narrower than half). Refused
  `steadyAmount` when the totals' SD is under `minAmountSpread` (0.1) of their mean or under a week of days off the
  commonest total.
- **Time of last use** (`lastUseFollows`, `lastUse`): among days of use, the clock time of the last use per hour later,
  the day's amount held fixed. Refused `steadyTiming` (SD under `minTimingSpreadMinutes`, 30) or `followsAmount`.
- **Lines** (`doseLineFollows`, `lastUseLineFollows`): days at or over an amount, or with the last use at or after a
  time, against the rest. The cut is the clearest of at most `maxCuts` (5) grid places (`_cuts`, `_clearestCut`) and
  the interval is Bonferroni-widened for the places searched, so the search earns nothing. No claim is made about
  either side's shape.
- **One day and bedtime.** An amount or time result must survive dropping the day that pulls it furthest from zero
  (`withoutMostTelling`, else `oneDay`). For the minutes of sleep (`sleepMinutesIds`) the finding also carries the
  part left at the same bedtime (`sameBedtime`): the same model with that night's sleep onset in it, over nights within
  `maxOnsetFromMedianMinutes` of the median onset; `followsBedtime` when the two cannot be told apart. The card says
  the part (`bedtimeLine`).

### Other comparisons

- **Hours after a use** (`hours_after.dart`, iPhone, needs Health samples). Heart rate and HRV in `hoursAfterWindows`
  (0-30, 30-60, 60-120, 120-240 minutes) against the `hoursAfterBaselineMinutes` before, beyond the same change at the
  same time after waking on a control day within `hoursAfterControlReachDays` (7) whose waking is within
  `hoursAfterMaxWakeShiftMinutes` (120). The last `hoursAfterMaxEvents` (120) uses of each habit in
  `hoursAfterLookbackDays` (365); a use is left out near sleep or waking, with another habit or the same habit within
  `hoursAfterClearMinutes` (240), or with a walk; `HoursAfterShortfall` names what left out the most. Waking comes from
  the night in Health, else `wakingFromSteps` (below, Health). Its results join `after` in the family.
- **Before a use** (`before_use.dart`). The measure before day d (the night that ended on d for `beforeUseMetrics`
  sleep, else d - 1's average) as the response, the habit's use, amount or first-use time on d as the column, with
  its own and every other habit's use on d - 1, the measure's previous value, the weekend, trend and period levels held
  fixed. `hourBefore`: heart rate in the hour before a use against the same hour after waking on a control day.
- **Recovery after heavy days** (`recovery.dart`). For `recoveryMetrics`, a heavy day is at or over `heavyCut` (the
  habit's upper quartile of days of use and over their median). One generalised least-squares fit (AR(1) errors) of the
  measure on a heavy day 1, 2 and 3 days before, ordinary use, other habits, the weekend and the time terms; the first
  night of a night measure comes from a second fit that also holds the night before. The first night must be clear and
  over its floor; a later night is "still off" only when its own interval excludes zero and it passes the family, and
  "back" only when two one-sided tests put it within the floor. Every fitted night counts in the family; "back" claims
  no difference and stays out of it. An amount line on the same habit shows with it on one card.
- **How cutting down is going** (`payoff.dart`, `PayoffGates`). `findFalls` finds a fall from the habit's entries
  alone: the split whose mean since, and whose latest `recentDays` (14), are both `minFall` (25%) under a baseline of up
  to `baselineDays` (91, at least 28), the weekly totals since lower by a one-sided Welch test at `fallSignificance`,
  and the largest statistic standing out among `searchShuffles` week reorderings at `searchSignificance`. At least
  `minSinceDays` (28) must have passed. Each measure since is fitted against before with a level, a step at the fall,
  a trend and the weekend. A habit that fell within `sameFallDays` (14) of another's fall is refused.
- **A habit that rose** (`replacement.dart`). For each fall, every other habit's daily amount fitted the same way: its
  own entries must place a rise within `sameFallDays`, at least `minFall` over its baseline, with `minRiserDays` (7)
  days of entries since; refused if a placebo step shows it already rising or it rose in the same weeks
  `yearBackDays` (364) before. Never worded as one replacing the other.
- **Level shifts** (`measure_shifts.dart`, `step_changes.dart`). Up to `maxLevelShifts` (3) lasting changes in each
  measure, each side at least `minShiftSideDays` (14), Miller and Siegmund's p for the largest split, a drift a line
  fits as well not counted. Shown on the drill-in only when it also beats a line, passes the family and its floor; a
  habit whose amount changed by `habitChangeRatio` (1.5) either side within `habitChangeReach` is named beside it.
- **Pairs** (`habit_follows.dart`). How often one habit follows another within `followWindow` (15 minutes), days as
  the unit, against four measures of chance, all of which it must beat: the same clock times on other days within
  `followControlReach` (21), same-day windows before and after, and the same time after waking on other days (only with
  Health sleep). Floor `followFloor` (10 points); where both directions pass, only the stronger shows.
- **After calendar events** (`after_event.dart`). Use in the `afterEventMinutes` (60) after a block of events of at
  least 15 minutes (gaps under 10 join) against the same clock time on the nearest same-kind day within 14 days with
  nothing in the 2 hours before; `afterEventMinDays` (14), floor 10 points. Busy days (`calendar_days.dart`) and
  places are under Sources.
- **Entry triggers and day tags**: under Sources, What sets it off.
- **Urge at entries against check-ins** (`check_in_urges.dart`). Days with both: the day's mean urge at entries less
  its mean at random check-ins (a check-in's 0 read as 1), tested against 0 with the day-comparison widening and
  bootstrap; `minCheckInUrgeDays` (14), floor `checkInUrgeFloor` (one step).
- **Habits with nothing in What sets it off**: `setsOffRefusals` (`sets_off_refusal.dart`) picks one reason each.

### Last night and the saved report

- **Last night** (`last_night.dart`): sleeping heart rate (readings inside the night's `bed` spans), HRV and time
  asleep for today's night against the `lastNightBaselineNights` (28) before it, shown only with a value for last night
  and `lastNightMinBaseline` (14) nights; the usual is their 10th to 90th percentile. "Yesterday" lists each unarchived
  habit logged yesterday under `lateDayOf`. It shows while the rest loads.
- **Saved report** (`last_report_file.dart`). `LastReportFile` keeps the last computed `InsightsView` as the sealed
  device file `last-report` (`report_codec.dart`), shown at the next cold open while everything is read again; an
  unreadable file is deleted. Raise `insightsViewFormat` with any change to the report's types. A report from the
  journal alone is never saved.
- **Copy as text** (`InsightsPage.copyLabel`) writes every section as plain text through each kind's `..._copy.dart`;
  it is the only way findings leave the app.

## Sources

### Health

Health (iOS only; `ios/Runner/HealthChannel.swift`, `lib/insights/health_source.dart`). Nothing read from
Health leaves the device: not Firestore, analytics or crash reports. One exception: while Train's
"Share Health with your coach" is on, each coach request carries weekly means of HRV, resting heart rate and sleep and
VO2max medians, and, once the person has agreed to the switch's second wording (`coachHealthSeen` 2), the chat coach's
requests add 14 days of daily steps and workout minutes (Coach, `training.md`). Workout distance is read for medals
and never sent. `vo2Max` is read for that alone and kept out of Insights' outcomes. `height` is read only for Train's intake suggestions (`training.md`, Intake) and kept out too. `bodyFatPercentage` is read for Train's weight page and, under the Health switch at words 5, the coach's latest body fat (`training.md`, Weigh-ins), and kept out too; `bodyMass` is drawn on the same page. Weigh-ins are never written to Health, since `bodyMass` is in `readTypes`. The only writes besides the workouts Train's watch app saves (`training.md`) are a strength habit's entries, on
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
with a log (`withEnoughMood`), floors it at half the SD of the person's daily valence (`FloorRule.ownSpread`, after Norman 2003) and words it without numbers (`MetricCopy.inWords`: "slightly less
pleasant", Health's labels for levels). Each change to `readTypes` raises `healthReadTypesVersion`. The device keeps the version it last showed the sheet for (`healthAskedVersion`), and `healthAskAgainProvider` (Insights' "Allow new Health data" card, and the sheet `askHealthAgainOnce` shows once a run from Train and the intake) asks only while that is below the current one: HealthKit's `getRequestStatusForAuthorization` can only veto (`unnecessary`), never ask again for a set already asked for, since it says `shouldRequest` for as long as any type stays undetermined and HealthKit never says what was allowed to be read.

### Calendar and Reminders

Calendar and Reminders (iOS, plus the Mac's tag picker below; EventKit, full access asked from a card on Insights, read-only, nothing kept on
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
provider errors reach Crashlytics. Insights runs them only with Health values, except in the run on the journal alone
(Mood on, below), which includes calendar and reminders without Health. Outside Insights, the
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

### What sets it off: busy days, entry triggers and day tags

Busy days are under Calendar and Reminders. Entry triggers (`lib/insights/trigger_amounts.dart`, cards in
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
difference). The weekday column is what keeps tags kept on heavy weekdays from reading as a cause. Where a habit's day-tag finding
and its entry-trigger finding name the same tag or area and point the same way, `dayTagCards` says both on one card
("By day and by entry") and takes it off the trigger card. Each unarchived habit on no before-a-use, pair (either side), calendar, place trigger or day-tag card gets one reason, on a
drill-in page (`InsightsSetsOffPage`) as What it costs keeps its refusals: `setsOffRefusals`
(`lib/insights/sets_off_refusal.dart`) picks the most telling refused comparison by `refusalRank`, else says the habit
has no entries or nothing to compare against.

### Places

Places (iOS only; Core Location visits, opt-in from a card on Insights: When In Use first, then the upgrade to
Always, which Apple shows at most once; `NSLocation...UsageDescription` strings, no background mode or paid
capability). `ios/Runner/PlacesChannel.swift` makes its `CLLocationManager` in `didFinishLaunching`, since the system
relaunches the app for a visit, and holds each visit (arrival, departure, coordinates, accuracy) in memory only, never
on disk, until Dart takes it (`lib/insights/places_source.dart`: `take`, then `ack` once sealed; `reported` on each
visit). `placesProvider` (`lib/providers/places_provider.dart`, built at launch by `MyApp`) drains them at launch, on
each report and on resume, once a key is loaded, into the sealed device file `places`: `PlaceStore`
(`lib/insights/places.dart`) drops visits less certain than `placeMaxAccuracyMeters` (200 m), clusters visits within 150 m into places numbered from 1 ("Place n" until renamed on the
card) and keeps the stays. A visit reported while no key is loaded is lost if the process ends first. `atPlace`
compares, per habit and per place (the 5 with the most waking time), the share of a day's 07:00-23:00 entries logged
during a stay there with the share of those hours spent there, by day, on days with an entry and an hour both there
and elsewhere: 14 days at least, in the report's false-discovery family, floor 10 points. Findings show under What
sets it off; names stay out of the engine and the report codec (results carry the place id). Once location is on, the card's
"Add history from your photos" (`lib/providers/photos_provider.dart`, on request only, never observing the library)
asks PhotoKit for read access and `ios/Runner/PhotosChannel.swift` reads each user-library asset's creation date and
location alone, off the main thread; limited access reads only the shared photos. Tapping a place on the card opens
`PlaceSheet` (`lib/widgets/place_sheet.dart`) to name it (`placeNameMaxLength`, 40 characters): when the person was there, from the stays,
and, only with photo access already given (it never asks), thumbnails of up to 12 photos taken during its stays (a fetch by date:
reading every asset's location took seconds) and within the place's 150 m (the channel's `near`, in memory only, never kept). Its "Show on map" asks `PlacesChannel`'s `mapSnapshot`
(`MKMapSnapshotter`) only on the tap: the one time a place's coordinates leave the device, to Apple, and the sheet
says so first. No address lookup. The card lists the places the engine judges, then the 5 others with the most time,
photo stays included. `photoRuns`
(`lib/insights/photo_stays.dart`) makes a stay of two or more photos within 150 m on one day, at most 90 minutes
apart, spanning 15 minutes or more; a lone photo gives nothing. `PlaceStore.withPhotoRuns` replaces the photo stays
(source `photos` in the file, format 2; format 1 still opens), joins them to the same places without moving a visited
one, and `withoutPhotos` removes them and the places only photos gave. `atPlace` ignores photo stays: time outside
them is unknown, and photos taken because of a habit would raise false cards. They only find and name places;
`roughLocationOfPlaces` ignores them too.

### Daylight

Daylight (`lib/insights/daylight.dart`, no network, no permission of its own). A `RoughLocation`, whole degrees,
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

## The streams family and the run without Health

Also in `mood.md`; the contract is `docs/design/mood/stage-2.md`. While the Mood switch is on, mood, food, training, weight, urges and check-ins are
compared with each habit in a false-discovery family of their own (`InsightsReport.streams`), which the page's family
never meets, and an iPhone with no Health values still gets a report from the journal's own comparisons
(`insightsRunsOnJournalAlone`), each Health-dependent one left out with its reason. With the switch off there is
no report and no journal read without Health values.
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
  people with no link who are shown any card to one in ten (the contract's section 9 holds the measurements). A
  comparison over a line is fixed in its design.
- Nothing but the Insights page and the trace reads a link (`link_leaks_test.dart`). The page is drawn to PNGs by
  `test/insights/links/link_cards_render_test.dart`.
- **Stage 3** (the model that replaces today's cards) is planned in `docs/design/mood/stage-3.md`; no engine is built
  yet. Its acceptance gates are measured by an engine-agnostic harness over made-up people with planted links
  (`test/insights/truth/`). Recovery is gated relative to the engine that shows every correlation (at least half of
  what it finds over the same links, span and strength) with a false share of at most 0.10; the CI checks fail that
  engine on false share and one that shows nothing on recovery.

## Experiments

iOS only; `lib/insights/experiment.dart`, `lib/providers/experiment_provider.dart`.

**Kinds.** Three plans (`ExperimentKind`): "none" (none of the habit from 18:00), for a with-and-without finding;
"cut-off" (none after the person's own time: a time-of-use line's cut, else the median last use down to the hour), for
a time of last use; "less" (at most half the usual day's total, the median on days with it, down to a whole amount when
every amount is whole and under an amount line's cut; a usual of 1 gives none), for an amount. A daily habit, which
never has without-days, can take a cut-off or "less". The rule is always a limit against "as usual", never "have it".

**The idea.** `experimentIdea` works the rule out from the last 90 days and the share of them it would have changed
(`ExperimentIdea.share`: for "none" only days whose every use is from 18:00, `DailyHabitSeries.firstUseMinutes`; for a
cut-off days whose last use is at or after the time; for "less" days over the limit; for a line only those it would
take across the cut); a slope's per-step effect is scaled to the change on a day the rule changes. No plan when the
rule changes none of the last 28 days (`experimentRecentDays`). A finding card (with-and-without, amount or time, read a
day or more later, a sleep, heart or activity measure in numbers with a unit: `experimentMeasure`,
`experimentKindFor`) offers "Test this for 6 weeks" on its headline finding while no plan runs; one plan at a time.

**Lengths and chances.** `ExperimentPage` offers 2, 4, 6, 8, 12 or 16 weeks, each with the 96% half-width to expect,
t(2n - 2) x spread x sqrt(2/n), n the days each way times the share of the last 28 days, from the measure's first
value, that have one (`experimentCoverage`; 0 for a measure no longer recorded, never suggested), the spread its SD over
the last 90 days (14 values at least), and how often that length would tell the expected difference from none. Every
chance is for `ExperimentIdea.expected`: the finding's effect shrunk for having been picked (`selectionShrink`, the
conditional maximum-likelihood shrink of Zhong and Prentice 2008 and Reid, Taylor and Tibshirani 2017: on the p-value
scale, the mean whose normal cut to |Z| > c has the observed z as its mean, c the highest of `findingCutoff`, the
gates' 95% and the z at which the finding would sit at the floor), on `share` of the days, kept on `adherence` of them.
`experimentAdherence` is 80% with no history, blended with the person's finished plans as if the prior were 10 test
days (the share kept of test days the rule would bind, estimated from `ExperimentResult.usualBroken`).

**The suggestion** (`experimentSuggestionProvider`, `ExperimentSuggestionCard`) heads Insights while no plan runs,
drawn only from findings the page shows (`experimentIdeas`; not an amount line shown with its recovery).
`rankExperimentIdeas` gives each the shortest length up to 8 weeks that tells its expected difference 70% of the time,
else the shortest of 8, 12 and 16 weeks clearing 30% (`experimentSureWithinWeeks`); one under 30% at 16 weeks, or with
no spread, is left out; then most likely first, shorter, larger expected difference against the floor, key. "Not now"
puts the idea (habit, measure, kind) off for 30 days (`ExperimentStore.dismissed`, in the sealed file).

**Why not.** A finding card that offers no plan says why in one muted line (`ExperimentWhyNot.card`). Button and line
come from one call (`experimentCardOffer`: the card's gates in `experimentCardBlock`, then `experimentOffer`, which
`experimentIdea` wraps), so they cannot disagree; neither shows while anything loads. Each gate is an
`ExperimentBlock`. With no suggestion, the top of Insights says why (`experimentOutlook`, `ExperimentWhyNot.top`): no
key, a plan running, no findings, the reason every finding shares, a plan put off and when it returns, a measure with
too few recent values, or the strongest lead and the weeks it would need (`experimentWeeksNeeded`, up to 156); under it,
findings shown and how many a plan could test.

**Days and result.** Days come from a stored seed (mulberry32, since `dart:math`'s `Random` promises no sequence across
SDKs): each week 3 or 4 test days, each pair of weeks 4 and 3, every week from its own stream so a run-on keeps the
planned days. Today shows the day's strip above the dial and shades the dial from the rule's time on "none" and cut-off
test days. Once the last measure is in, "Your experiment" compares the measure after test days with after "as usual"
days by a 96% Welch interval (`experimentLevel`), intention to treat: a test day the journal shows broken (a use from
the time to 05:00, or a total to 05:00 over the limit: `brokeOn`) is reported as missed and still counts
(`analyseExperiment`).

**Run-ons.** "Run it 4 more weeks" on an unclear result extends the plan from the day after its last measure is in, so
`ExperimentPlan.lookDays` sees each run-on as a new look (at most two: `canRunOn`). Each look is judged at a level from
a Lan-DeMets alpha-spending boundary (`experimentSpend`: at most 4% by the planned look, 4.4% by the first run-on, 4.8%
by the second), found by recursive numerical integration over the looks' planned days (`experimentLevels`, any number
of looks). A run-on's result says it was judged more strictly and at what level (`ExperimentWords.stricter`). A stored
result near the line can read differently after a change of level.

**Storage and older builds.** The plan (`ExperimentStore`, plans only; results are worked out again on each open) is
the sealed file `experiment` under Application Support (`DeviceFiles.keptForUser`, other users' folders removed on
first use, cleared on sign-out and deletion), so the Mac never sees it. A "none" plan is written with `fromHour`;
another kind has no `fromHour` and keeps its rule under `kind` and `param`, so a build from before the kinds reads it as
no plan (it shows none and offers a new one; notifications already scheduled still arrive for up to a week; saving a
plan there drops the other kinds' plans and the dismissals). A plan's length is only its `weekStarts`. A kind this
build does not know reads as no plan.

**Notification** (optional, `experimentNotices`, ids from 1000, a week ahead, topped up on each launch, cancelled on
stop, finish and sign-out; by default half an hour before the rule's time, between 07:00 and 17:30, or at 07:00 for
"less"): "Experiment, day 9 of 42" and the kind of day, never the habit, an amount or the person's own time.
Permission is asked only when it is turned on. Stopping removes the plan with no result.

## The weekly review

`WeeklyReviewPage` (`lib/weekly_review_page.dart`), from a row at the foot of Insights and the Monday 09:00 notification
(Settings › Reminder, off by default), reviews the last whole Monday-to-Sunday week (`reviewWeek`,
`lib/insights/weekly_review.dart`). Each habit's total and entry count against its usual, the mean of the
`reviewPriorWeeks` (4) weeks before that the habit existed for (none: new); the three busiest hours (`busiest(3)`); the
five most-used starter-tree triggers. `weeklyInsightsProvider` (`lib/providers/weekly_review_provider.dart`), only
with Health values and through the same journal query as Insights, runs `computeInsights` as of the end of the week
before and of the reviewed week and gives `insightChanges` (cards that newly stand out, cards that no longer do, worded
as the earlier report did, and those still holding) and `stillCollecting` (habits refused for too few days). The
optional paragraph in words is `claude-features.md`.

### Call it

`lib/call_it/`; Settings › Preview › Call it, off by default. On the weekly review the person calls the current week's
total for each habit and for training sessions: a central guess and a range (`range_control.dart`). The call is for the
week that holds today (`callWeekStart`) and can be made or changed only on its Monday, until midnight
(`callOpen`, `callLocksAt`). Each item starts at `suggestedCall`: the median of the last `callSuggestWeeks` (8) finished
weeks and their interquartile range, in whole steps. Sessions count the plan's sessions done, snacks aside, by the day
each was planned for; habit totals count as the review does. `scoreCalls` (`call_scoring.dart`) scores finished weeks
up to `callScoreWeeks` (26) back: each week's error is the total less the guess, and the range holds when the total is
inside it. From `callFloorWeeks` (4) scored weeks an item has a lean (guessed low or high) when the 95% t interval of its
mean error excludes zero, worded with how many weeks went that way, and the share of ranges that held. Calls live only
on the device, in the kept sealed file `call-it` (`keptForUser`, `callsVersion` 1), so iOS emptying Caches never loses
them; with no journal key they can be neither read nor made; sign-out and deletion clear it with the other sealed
files. Backup, restore and export do not carry it: the backup file holds Firestore collections only.

## Chapters

`lib/chapters/`. Behind Settings > Preview > Chapters, off by
default; a menu item after Search and `/chapters` while it is on. `chapters_math.dart` (pure, run with `compute()`)
splits whole Monday weeks of every habit, done Train sessions and weigh-ins into chapters: series standardised by
median and week-to-week noise, PELT over a summed Gaussian mean-shift cost (penalty 1.5 x series x log(weeks), chapters
at least 4 weeks, at most 12), boundary certainty from a 4-week moving-block bootstrap with a likelihood profile.
It reads `viceActivityRangeProvider(insightsRange(today))`, `everySessionLogProvider` and `weighInsProvider` only, and
claims no causes. Names the person gives are sealed in the kept file `chapter-names` (`sealing-and-backup.md`);
nothing leaves the device.

## The trace

Diagnostics' Insights section (`diagnostics.md`). A new gate in `what_follows.dart` goes through
`_Judged.check`, which returns the gate's own boolean, so the trace names it and the result cannot change; a new
comparison of the page's family
is timed with `insightsStage` and joins `InsightsRecorder.alongside` (the streams family never does: it has its own
step and its own key in the trace). The recorder is only ever written: the engine
never reads it, and `test/insights/insights_trace_test.dart` compares a traced report with an untraced one.
