import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/ink_art.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/design/train_theme.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/mood/mood_history_page.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/insights/after_event_copy.dart';
import 'package:tracker/insights/before_use.dart';
import 'package:tracker/insights/before_use_copy.dart';
import 'package:tracker/insights/calendar_days.dart';
import 'package:tracker/insights/calendar_days_copy.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/experiment_copy.dart';
import 'package:tracker/insights/daily_series.dart'
    show lateUseCutoffHour, timedUses;
import 'package:tracker/insights/habit_follows.dart';
import 'package:tracker/insights/hours_after.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/last_night.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/measure_shifts.dart';
import 'package:tracker/insights/payoff.dart';
import 'package:tracker/insights/payoff_copy.dart';
import 'package:tracker/insights/places.dart';
import 'package:tracker/insights/places_copy.dart';
import 'package:tracker/insights/places_source.dart';
import 'package:tracker/insights/recovery.dart';
import 'package:tracker/insights/recovery_copy.dart';
import 'package:tracker/insights/replacement.dart';
import 'package:tracker/insights/replacement_copy.dart';
import 'package:tracker/insights/sets_off_refusal.dart';
import 'package:tracker/insights/trigger_amounts.dart';
import 'package:tracker/insights/check_in_urges.dart';
import 'package:tracker/insights/day_tags.dart';
import 'package:tracker/insights/day_tags_copy.dart';
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/experiment_page.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/last_night_provider.dart';
import 'package:tracker/insights/photos_source.dart';
import 'package:tracker/providers/photos_provider.dart';
import 'package:tracker/providers/places_provider.dart';
import 'package:tracker/providers/reminders_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/weekly_review_page.dart';
import 'package:tracker/widgets/line_offer.dart';
import 'package:tracker/widgets/link_cards.dart';
import 'package:tracker/widgets/after_event_card.dart';
import 'package:tracker/widgets/at_place_card.dart';
import 'package:tracker/widgets/bead_painter.dart';
import 'package:tracker/widgets/before_use_card.dart';
import 'package:tracker/widgets/experiment_widgets.dart';
import 'package:tracker/widgets/habit_follows_card.dart';
import 'package:tracker/widgets/trigger_amounts_card.dart';
import 'package:tracker/widgets/check_in_urges_card.dart';
import 'package:tracker/widgets/day_tags_card.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/widgets/measure_shift_card.dart';
import 'package:tracker/widgets/not_yet_box.dart';
import 'package:tracker/widgets/payoff_card.dart';
import 'package:tracker/widgets/place_sheet.dart';
import 'package:tracker/widgets/recovery_card.dart';
import 'package:tracker/widgets/replacement_card.dart';
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/year/year_data.dart';
import 'package:tracker/year/year_page.dart';
import 'package:tracker/design/skins/skin_shape.dart';

/// What follows each habit, from the whole journal and Apple Health, worked
/// out on the device.
class InsightsPage extends ConsumerStatefulWidget {
  const InsightsPage({super.key});

  static const String route = '/insights';
  static const String title = 'Insights';
  static const String connectLabel = 'Connect Apple Health';
  static const String askAgainLabel = 'Allow new Health data';
  static const String askAgainBody =
      'Penchant can read more Health data now. Tap to allow it.';
  static const String manageLabel = 'Manage Health access';
  static const String manageBody =
      'Settings > Privacy & Security > Health > Penchant';
  static const String loadingLabel = 'Working out your insights';
  static const String noHealthData = 'No Health data to read';
  static const String noHealthDataBody =
      'Penchant found no sleep, heart or activity data. '
      'If you didn’t allow it to read Health, find Health in Settings and '
      'turn it on under Data Access & Devices > Penchant.';
  static const String noHealthDataValue = 'No data';
  static const String nothingClear = 'Nothing clear yet';
  static const String onIPhone = 'Available on iPhone';
  static const String refusedHeading = 'Not enough to say';
  static const String nothingClearBody =
      'No habit has a difference that stands out from your usual days yet.';
  static const String copyLabel = 'Copy as text';

  static const String lastNightHeading = 'Last night against your usual';
  static const String costsHeading = 'What it costs';
  static const String cuttingDownHeading = 'How cutting down is going';
  static const String setsOffHeading = 'What sets it off';

  /// The level changes' heading on the "What it costs" drill-in.
  static const String shiftsHeading = 'What else changed';
  static const String shiftsNote =
      'A measure that moved to a new level and stayed there, as after an '
      'illness or a new routine. Each habit is judged with these changes '
      'allowed for, so one isn’t pinned on a habit that happened to change '
      'at the same time.';

  /// Cards "What it costs" shows before its "more" row, which also counts
  /// the level changes behind it.
  static const int previewCards = 2;
  static const String moreCosts = 'More on what it costs';
  static String more(int n) => '$n more';

  static const String earlyTitle = 'Not enough to say yet';
  static String earlyBody(int have, int need) =>
      'Each habit needs $need days with both your journal and Apple Health. '
      'You have $have.';

  // Until a section has a finding it says what will be there, never a count
  // nothing computes.
  static const String cuttingDownTitle = 'Nothing to show yet';
  static const String cuttingDownBody =
      'When a habit stays lower for a few weeks, this will show what moved '
      'with it: your sleep and heart against before, and any habit that rose '
      'around the same time.';
  static const String setsOffTitle = 'Nothing to show yet';
  static const String setsOffWhyNot = 'Habits with nothing here';
  static const String setsOffBody =
      'This will show what tends to come before each habit, such as a short '
      'night, another habit or a trigger you tag.';

  static const String calendarLabel = 'Connect Calendar';
  static const String calendarBody =
      'See which habits follow your events or come with busy days, and get '
      'Meeting suggested when you log just after one. Penchant '
      'reads only when each event starts and ends and how many people it '
      'lists, on this iPhone, never writes to your calendar, and sends none of '
      'it anywhere.';
  static const String calendarOffLabel = 'Calendar';
  static const String calendarOffValue = 'Off';
  static const String calendarOffBody =
      'To see which habits follow your events, give Penchant full access to '
      'Calendars in Settings.';
  static const String calendarFailed = 'The calendar couldn’t be opened.';

  static const String remindersLabel = 'Connect Reminders';
  static const String remindersBody =
      'See which habits come before days you complete or miss more '
      'reminders. Penchant reads only when each reminder is due and when it '
      'was completed, on this iPhone, never changes your reminders, and '
      'sends none of it anywhere.';
  static const String remindersOffLabel = 'Reminders';
  static const String remindersOffValue = 'Off';
  static const String remindersOffBody =
      'To compare your habits with your reminders, give Penchant full access '
      'to Reminders in Settings.';
  static const String remindersFailed = 'Reminders couldn’t be opened.';

  static const String placesLabel = 'Connect Places';
  static const String placesBody =
      'See which habits you log more at home, at work or elsewhere. Penchant '
      'notes the places you spend time, keeps them encrypted on this iPhone '
      'and sends none of it anywhere unless you ask to see a place on a map. '
      'Allow location Always so visits are '
      'noted while Penchant is closed.';
  static const String placesTitle = 'Places';
  static const String placesWhileUsing = 'While using';
  static const String placesWhileUsingBody =
      'Penchant notes visits only while it is open. To note them while it is '
      'closed, allow location Always for Penchant in Settings.';
  static const String placesOffValue = 'Off';
  static const String placesOffBody =
      'To see which habits you log more at each place, allow location for '
      'Penchant in Settings.';
  static const String placesEarly =
      'Places have no history before you connected them, so findings start '
      'after a few weeks of visits.';
  static const String placesRenameHint = 'Tap a place to see it and name it.';
  static const String placesRenameFailed = 'The name couldn’t be kept.';
  static const String placesFailed = 'Location couldn’t be opened.';

  static const String photosLabel = 'Add history from your photos';
  static const String photosBody =
      'Finds the places you spent time before Places was on, from when and '
      'where your photos were taken, and shows you the photos taken at a '
      'place when you name it. Nothing from your photos leaves this iPhone, '
      'and findings still come from visits.';
  static const String photosReading = 'Reading your photos';
  static const String photosTitle = 'From your photos';
  static const String photosOffValue = 'Off';
  static const String photosOffBody =
      'To add history from your photos, allow Penchant to read Photos in '
      'Settings.';
  static const String photosLimited =
      'Only the photos you shared with Penchant were read.';
  static const String photosFailed = 'Your photos couldn’t be read.';
  static const String photosAgain = 'Read photos again';
  static const String photosRemove = 'Remove photo history';
  static const String photosRemoveFailed =
      'The photo history couldn’t be removed.';

  /// "12 places from 3,400 photos, back to March 2019".
  static String photosSummary(int places, int photos, DateTime? since) {
    final NumberFormat count = NumberFormat.decimalPattern(formatLocale);
    final String found =
        '${count.format(places)} ${places == 1 ? 'place' : 'places'} from '
        '${count.format(photos)} ${photos == 1 ? 'photo' : 'photos'}';
    return since == null
        ? found
        : '$found, back to ${DateFormat.yMMMM(formatLocale).format(since)}';
  }

  /// "Looked at 12,000 of 48,000".
  static String photosProgress(int done, int total) {
    final NumberFormat count = NumberFormat.decimalPattern(formatLocale);
    return 'Looked at ${count.format(done)} of ${count.format(total)}';
  }

  /// How long after the first visit the card stops saying findings are
  /// weeks away.
  static const Duration placesEarlyFor = Duration(days: 28);

  static const String copied = 'Insights copied';
  static const String foot =
      'Worked out on this device from your journal and Apple Health; '
      'Penchant sends none of it anywhere. These are patterns in your own days, '
      'not medical advice, and a pattern doesn’t show that one thing '
      'causes another.';

  static const String footJournalOnly =
      'Worked out on this device from your journal; Penchant sends none of '
      'it anywhere. These are patterns in your own days, not medical advice, '
      'and a pattern doesn’t show that one thing causes another.';

  static const String hoursAfterNote =
      'Heart rate in the hours after a use comes from the last '
      '$hoursAfterMaxEvents uses of each habit in the past year, against '
      'the same time after waking on nearby days. Uses you time by how you '
      'feel, such as coffee when tired, can show a change that would have '
      'come anyway.';

  static String caughtUpNote(int entries) => entries == 1
      ? 'One entry you caught up on counts in day totals but not where times '
            'of day are compared, since its time was a guess.'
      : '$entries entries you caught up on count in day totals but not where '
            'times of day are compared, since their times were guesses.';

  static const String hoursAfterPending =
      'Still reading heart rate around your uses from Apple Health.';

  static const String updating =
      'Updating with anything new in your journal and Apple Health.';

  static const String weekSubtitle =
      'Totals, hours and triggers, and what changed';

  static String span(DateTime firstDay) =>
      'From ${formatDate(firstDay)} to today';

  @override
  ConsumerState<InsightsPage> createState() => _InsightsPageState();
}

class _InsightsPageState extends ConsumerState<InsightsPage> {
  bool _connecting = false;
  bool _connectingCalendar = false;
  bool _connectingReminders = false;
  bool _connectingPlaces = false;
  bool _readingPhotos = false;
  ({int done, int total})? _photosProgress;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    // Access granted in Settings shows no sheet, so coming back is the only
    // sign that Health may now have data to give.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        // Access allowed in Settings shows no prompt either. Once full,
        // asking again would read the calendar and run the engine anew.
        if (ref.read(calendarAccessProvider).value != CalendarAccess.full) {
          ref.invalidate(calendarAccessProvider);
        }
        if (ref.read(remindersAccessProvider).value != CalendarAccess.full) {
          ref.invalidate(remindersAccessProvider);
        }
        if (ref.read(placesAccessProvider).value != PlacesAccess.always) {
          ref.invalidate(placesAccessProvider);
        }
        if (ref.read(healthStateProvider).value case HealthReady(
          :final values,
        ) when values.isEmpty) {
          _retryHealth();
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    setState(() => _connecting = true);
    final bool shown = await connectHealth(container);
    if (!mounted) return;
    setState(() => _connecting = false);
    if (!shown) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Apple Health couldn’t be opened.')),
      );
    }
  }

  Future<void> _connectCalendar() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    setState(() => _connectingCalendar = true);
    await connectCalendar(container);
    if (!mounted) return;
    setState(() => _connectingCalendar = false);
    // Granted or not, a prompt that left access undecided gets a word: the
    // card would otherwise look as if the tap did nothing.
    if (await container.read(calendarAccessProvider.future) ==
        CalendarAccess.notDetermined) {
      messenger.showSnackBar(
        const SnackBar(content: Text(InsightsPage.calendarFailed)),
      );
    }
  }

  Future<void> _connectReminders() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    setState(() => _connectingReminders = true);
    await connectReminders(container);
    if (!mounted) return;
    setState(() => _connectingReminders = false);
    // Granted or not, a prompt that left access undecided gets a word: the
    // card would otherwise look as if the tap did nothing.
    if (await container.read(remindersAccessProvider.future) ==
        CalendarAccess.notDetermined) {
      messenger.showSnackBar(
        const SnackBar(content: Text(InsightsPage.remindersFailed)),
      );
    }
  }

  Future<void> _connectPlaces() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    setState(() => _connectingPlaces = true);
    final PlacesAccess? access = await connectPlaces(container);
    if (!mounted) return;
    setState(() => _connectingPlaces = false);
    if (access == null || access == PlacesAccess.notDetermined) {
      messenger.showSnackBar(
        const SnackBar(content: Text(InsightsPage.placesFailed)),
      );
    }
  }

  Future<void> _addPhotos() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    setState(() {
      _readingPhotos = true;
      _photosProgress = null;
    });
    final PhotosImport outcome = await importPlacesFromPhotos(
      container,
      onProgress: (int done, int total) {
        if (mounted) {
          setState(() => _photosProgress = (done: done, total: total));
        }
      },
    );
    container.invalidate(photosAccessProvider);
    if (!mounted) return;
    setState(() => _readingPhotos = false);
    final String message = switch (outcome) {
      PhotosImported(
        :final places,
        :final photos,
        :final since,
        :final limited,
      ) =>
        [
          InsightsPage.photosSummary(places, photos, since),
          if (limited) InsightsPage.photosLimited,
        ].join('. '),
      PhotosImportFailed(
        access: PhotosAccess.denied || PhotosAccess.restricted,
      ) =>
        InsightsPage.photosOffBody,
      PhotosImportFailed() => InsightsPage.photosFailed,
    };
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _photoOptions() async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ProviderContainer container = ProviderScope.containerOf(
      context,
      listen: false,
    );
    final _PhotosChoice? choice = await showDialog<_PhotosChoice>(
      context: context,
      builder: (BuildContext context) => SimpleDialog(
        title: const Text(InsightsPage.photosTitle),
        children: <Widget>[
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(_PhotosChoice.again),
            child: const Text(InsightsPage.photosAgain),
          ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(_PhotosChoice.remove),
            child: Text(
              InsightsPage.photosRemove,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case _PhotosChoice.again:
        await _addPhotos();
      case _PhotosChoice.remove:
        if (!await removePlacesFromPhotos(container)) {
          messenger.showSnackBar(
            const SnackBar(content: Text(InsightsPage.photosRemoveFailed)),
          );
        }
      case null:
        break;
    }
  }

  Future<void> _renamePlace(Place place) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final PlacesSync places = ref.read(placesProvider.notifier);
    final String? name = await showPlaceSheet(
      context,
      place: place,
      stays: ref.read(placesProvider).store.stays,
    );
    if (name == null) return;
    if (!await places.rename(place.id, name)) {
      messenger.showSnackBar(
        const SnackBar(content: Text(InsightsPage.placesRenameFailed)),
      );
    }
  }

  // A new read gives new values, so the engine runs again too.
  void _retryHealth() => ref.invalidate(healthStateProvider);

  void _retryJournal() => ref.invalidate(viceActivityRangeForUserProvider);

  void _retryHabits() => ref.invalidate(viceListForUserProvider);

  @override
  Widget build(BuildContext context) {
    final AsyncValue<InsightsView> view = ref.watch(insightsProvider);
    final AsyncValue<List<Vice>> habits = ref.watch(viceListProvider);
    final List<Vice>? vices = habits.value;
    // Health's state is known before the journal loads, so the card shows it.
    final HealthState? health =
        view.value?.health ?? ref.watch(healthStateProvider).value;
    final bool askAgain = ref.watch(healthAskAgainProvider).value ?? false;
    final CalendarAccess? calendar = ref.watch(calendarAccessProvider).value;
    final CalendarAccess? reminders = ref.watch(remindersAccessProvider).value;
    final PlacesAccess? placesAccess = ref.watch(placesAccessProvider).value;
    final PlacesState places = ref.watch(placesProvider);
    final PhotosAccess? photosAccess = ref.watch(photosAccessProvider).value;

    return CardPage(
      title: InsightsPage.title,
      children: <Widget>[
        // Once Health is read with nothing to ask, its card moves to the
        // drill-in, under the findings it explains.
        if (health != null && !_healthSettled(health, askAgain))
          _HealthCard(
            state: health,
            askAgain: askAgain,
            connecting: _connecting,
            onConnect: _connect,
          ),
        if (calendar != null && calendar != CalendarAccess.full)
          _EventKitCard(
            access: calendar,
            connecting: _connectingCalendar,
            onConnect: _connectCalendar,
            label: InsightsPage.calendarLabel,
            body: InsightsPage.calendarBody,
            offLabel: InsightsPage.calendarOffLabel,
            offValue: InsightsPage.calendarOffValue,
            offBody: InsightsPage.calendarOffBody,
          ),
        if (reminders != null && reminders != CalendarAccess.full)
          _EventKitCard(
            access: reminders,
            connecting: _connectingReminders,
            onConnect: _connectReminders,
            label: InsightsPage.remindersLabel,
            body: InsightsPage.remindersBody,
            offLabel: InsightsPage.remindersOffLabel,
            offValue: InsightsPage.remindersOffValue,
            offBody: InsightsPage.remindersOffBody,
          ),
        if (placesAccess != null)
          _PlacesCard(
            access: placesAccess,
            store: places.store,
            connecting: _connectingPlaces,
            onConnect: _connectPlaces,
            onRename: _renamePlace,
            photos: photosAccess,
            readingPhotos: _readingPhotos,
            photosProgress: _photosProgress,
            onAddPhotos: _addPhotos,
            onPhotoOptions: _photoOptions,
          ),
        ...switch (view) {
          AsyncError() => <Widget>[
            const SizedBox(height: DialSpace.l),
            InfoBox(
              message: 'Your journal couldn’t be loaded.',
              isError: true,
              onRetry: _retryJournal,
            ),
          ],
          _ when habits is AsyncError && vices == null => <Widget>[
            const SizedBox(height: DialSpace.l),
            InfoBox(
              message: 'Your habits couldn’t be loaded.',
              isError: true,
              onRetry: _retryHabits,
            ),
          ],
          AsyncData(:final InsightsView value) when vices != null => _body(
            value,
            vices,
          ),
          // Today's line opens here, so last night waits for no engine.
          _ => <Widget>[
            if (vices != null)
              _LastNightSection(vices: vices, marks: habitMarks(vices)),
            const _MessageCard(InsightsPage.loadingLabel, busy: true),
          ],
        },
        DialCard(
          children: <Widget>[
            if (reviewYearFor(ref.watch(todayProvider)) case final int year)
              CardRow(
                label: YearPage.title(year),
                subtitle: YearPage.rowSubtitle,
                glyph: DialGlyph.right,
                onTap: () => Navigator.of(context).pushNamed(YearPage.route),
              ),
            CardRow(
              label: WeeklyReviewPage.title,
              subtitle: InsightsPage.weekSubtitle,
              glyph: DialGlyph.right,
              onTap: () =>
                  Navigator.of(context).pushNamed(WeeklyReviewPage.route),
            ),
            if (ref.watch(moodPreviewProvider))
              CardRow(
                label: MoodHistoryPage.title,
                subtitle: MoodHistoryPage.rowSubtitle,
                glyph: DialGlyph.right,
                onTap: () => MoodHistoryPage.open(context),
              ),
          ],
        ),
        CardFoot(
          view.value != null && _journalOnly(view.value!)
              ? InsightsPage.footJournalOnly
              : InsightsPage.foot,
        ),
      ],
    );
  }

  // A report made with no Health values, which only the Mood switch lets
  // through: the page shows it where it would have said to connect Health.
  static bool _journalOnly(InsightsView view) =>
      view.result is InsightsComputed &&
      insightsRunsOnJournalAlone(view.health, mood: true);

  List<Widget> _body(InsightsView view, List<Vice> vices) {
    final bool journalOnly = _journalOnly(view);
    if (!journalOnly) {
      switch (view.health) {
        case HealthOnIPhone():
          return const <Widget>[
            _MessageCard(
              'Insights',
              body:
                  'Open Penchant on your iPhone to see what follows each '
                  'habit. Apple Health keeps its data there.',
            ),
          ];
        case HealthUnsupported():
          return const <Widget>[
            _MessageCard(
              'Insights',
              body:
                  'Insights need Apple Health, which this device doesn’t have.',
            ),
          ];
        case HealthNotConnected():
          return const <Widget>[
            _MessageCard(
              'How it works',
              body:
                  'Insights compare your sleep, heart, activity, mindfulness, '
                  'reminders and mood after days '
                  'with each habit against days without it. Connect Apple '
                  'Health to start.',
            ),
          ];
        case HealthLocked():
          return <Widget>[
            _MessageCard(
              'Health is locked',
              body:
                  'Apple Health can’t be read while your iPhone is locked. '
                  'Unlock it and try again.',
              onRetry: _retryHealth,
            ),
          ];
        case HealthFailed():
          return <Widget>[
            _MessageCard(
              'Health couldn’t be read',
              body: 'Try again in a moment.',
              onRetry: _retryHealth,
            ),
          ];
        case HealthReady():
          break;
      }
    }
    final InsightsResult? result = view.result;
    if (result == null) {
      // HealthKit answers a refused read with no samples, so this can't tell
      // an empty Health from access that wasn't allowed.
      return <Widget>[
        _MessageCard(
          InsightsPage.noHealthData,
          body: InsightsPage.noHealthDataBody,
          onRetry: _retryHealth,
        ),
      ];
    }
    if (result is InsightsFailed) {
      return <Widget>[
        _LastNightSection(vices: vices, marks: habitMarks(vices)),
        _MessageCard(
          'Insights couldn’t be worked out',
          body: 'Try again in a moment.',
          onRetry: _retryHealth,
        ),
      ];
    }
    final _Costs costs = _Costs(
      result as InsightsComputed,
      vices,
      places: ref.watch(placesProvider).store,
    );
    final List<Widget Function(double top)> costCards =
        <Widget Function(double top)>[
          for (final InsightCard card in costs.cards)
            (double top) => costs.card(card, top: top),
          for (final RecoveryCard card in costs.recovery)
            (double top) => costs.recoveryCard(card, top: top),
        ];
    final int shown = min(costCards.length, InsightsPage.previewCards);
    final int hidden = costCards.length - shown + costs.shifts.length;
    final List<Widget Function(double top)>
    cuttingDown = <Widget Function(double top)>[
      for (final PayoffCard card in costs.fallCards)
        (double top) => PayoffCardView(
          card: card,
          habit: costs.nameOf(card.habitId),
          unit: costs.unitOf(card.habitId),
          mark: costs.marks[card.habitId] ?? const HabitMark(0),
          locale: formatLocale,
          top: top,
          replacement: costs.risers[card.habitId],
          nameOf: costs.nameOf,
          unitOf: costs.unitOf,
        ),
      // A fall with nothing clear since stays a row, not a card.
      if (costs.payoffRows.isNotEmpty)
        (double top) => DialCard(
          top: top,
          children: <Widget>[
            for (final PayoffCard card in costs.payoffRows)
              CardRow(
                label: costs.nameOf(card.habitId),
                subtitle:
                    '${fallSentence(card.fall, costs.nameOf(card.habitId), formatLocale, unit: costs.unitOf(card.habitId))} '
                    '${payoffRefusal(card.refusal!)}',
              ),
          ],
        ),
      for (final ReplacementCard card in costs.replacements)
        (double top) => ReplacementCardView(
          card: card,
          nameOf: costs.nameOf,
          unitOf: costs.unitOf,
          mark: costs.marks[card.habitId] ?? const HabitMark(0),
          locale: formatLocale,
          top: top,
        ),
    ];
    final ExperimentOutlook? outlook = ref.watch(experimentOutlookProvider);
    final ExperimentSuggestion? suggestion = outlook?.suggestion;
    // Absent with the switch off, whatever a view kept from before says.
    final StreamsView? streams = ref.watch(moodPreviewProvider)
        ? StreamsView(
            result.report,
            vices,
            hour24: MediaQuery.alwaysUse24HourFormatOf(context),
            tests: ref.watch(linkTestsProvider),
          )
        : null;
    return <Widget>[
      if (journalOnly) const CardFoot(StreamsWords.journalOnly),
      if (costs.firstDay case final DateTime first)
        CardFoot(InsightsPage.span(first)),
      if (view.updating)
        const CardFoot(InsightsPage.updating)
      else if (view.hoursPending)
        const CardFoot(InsightsPage.hoursAfterPending),
      if (outlook != null && suggestion == null)
        ExperimentOutlookNote(
          line: ExperimentWhyNot.top(
            outlook,
            nameOf: costs.nameOf,
            locale: formatLocale,
          ),
          count: ExperimentWhyNot.count(outlook),
        ),
      if (outlook != null && suggestion != null) ...<Widget>[
        const CardSectionLabel(ExperimentWords.suggestionHeading),
        ExperimentSuggestionCard(
          suggestion: suggestion,
          habit: costs.nameOf(suggestion.idea.habitId),
          units: costs.unitWordsOf(suggestion.idea.habitId),
          mark: costs.marks[suggestion.idea.habitId] ?? const HabitMark(0),
          locale: formatLocale,
          onPlan: () => Navigator.of(context).push(
            ExperimentPage.route(
              ExperimentPage.plan(
                idea: suggestion.idea,
                habit: costs.nameOf(suggestion.idea.habitId),
                units: costs.unitWordsOf(suggestion.idea.habitId),
                weeks: suggestion.weeks,
              ),
            ),
          ),
          onNotNow: () => ref
              .read(experimentProvider.notifier)
              .dismiss(suggestion.idea.key),
        ),
        ExperimentOutlookNote(count: ExperimentWhyNot.count(outlook)),
      ],
      _LastNightSection(vices: vices, marks: costs.marks),
      if (ref.watch(experimentResultsProvider)
          case final List<ExperimentCard> experiments
          when experiments.isNotEmpty) ...<Widget>[
        const CardSectionLabel(ExperimentWords.resultHeading),
        for (final (int i, ExperimentCard e) in experiments.indexed)
          ExperimentResultCard(
            plan: e.plan,
            result: e.result,
            habit: costs.nameOf(e.plan.habitId),
            units: costs.unitWordsOf(e.plan.habitId),
            mark: costs.marks[e.plan.habitId] ?? const HabitMark(0),
            locale: formatLocale,
            top: i == 0 ? 0 : DialSpace.xs,
            onRunOn:
                e.result.clear ||
                    !e.plan.canRunOn ||
                    ref.watch(experimentProvider).value?.active != null
                ? null
                : () => ref.read(experimentProvider.notifier).runOn(e.plan),
          ),
      ],
      const CardSectionLabel(InsightsPage.costsHeading),
      if (costCards.isEmpty) costs.emptyBox(context),
      for (int i = 0; i < shown; i++) costCards[i](i == 0 ? 0 : DialSpace.xs),
      // Always there: the drill-in also holds the refusals, the hours-after
      // note and, once settled, the Health card.
      DialCard(
        top: DialSpace.xs,
        children: <Widget>[
          CardRow(
            label: InsightsPage.moreCosts,
            value: hidden > 0 ? Text(InsightsPage.more(hidden)) : null,
            glyph: DialGlyph.right,
            onTap: () => Navigator.of(context).push(
              DialPageRoute<void>(builder: (_) => const InsightsCostsPage()),
            ),
          ),
        ],
      ),
      const CardSectionLabel(InsightsPage.cuttingDownHeading),
      if (cuttingDown.isEmpty)
        const NotYetBox(
          InsightsPage.cuttingDownTitle,
          body: InsightsPage.cuttingDownBody,
        ),
      for (final (int i, Widget Function(double) card) in cuttingDown.indexed)
        card(i == 0 ? 0 : DialSpace.xs),
      const CardSectionLabel(InsightsPage.setsOffHeading),
      if (costs.before.isEmpty &&
          costs.follows.isEmpty &&
          costs.calendar.isEmpty &&
          costs.calendarDays.isEmpty &&
          costs.places.isEmpty &&
          costs.dayTags.isEmpty &&
          costs.triggers.isEmpty &&
          costs.checkInUrges.isEmpty)
        const NotYetBox(
          InsightsPage.setsOffTitle,
          body: InsightsPage.setsOffBody,
        ),
      for (final (int i, BeforeUseCard card) in costs.before.indexed)
        BeforeUseCardView(
          card: card,
          habit: costs.nameOf(card.habitId),
          unit: costs.unitOf(card.habitId),
          mark: costs.marks[card.habitId] ?? const HabitMark(0),
          locale: formatLocale,
          top: i == 0 ? 0 : DialSpace.xs,
        ),
      for (final (int i, FollowsCard card) in costs.follows.indexed)
        HabitFollowsCard(
          card: card,
          nameOf: costs.nameOf,
          mark: costs.marks[card.habitId] ?? const HabitMark(0),
          top: i == 0 && costs.before.isEmpty ? 0 : DialSpace.xs,
        ),
      for (final (int i, AfterEvent finding) in costs.calendar.indexed)
        AfterEventCardView(
          finding: finding,
          habit: costs.nameOf(finding.habitId),
          mark: costs.marks[finding.habitId] ?? const HabitMark(0),
          locale: formatLocale,
          top: i == 0 && costs.before.isEmpty && costs.follows.isEmpty
              ? 0
              : DialSpace.xs,
        ),
      for (final (int i, CalendarDayCard card) in costs.calendarDays.indexed)
        CalendarDayCardView(
          card: card,
          habit: costs.nameOf(card.habitId),
          mark: costs.marks[card.habitId] ?? const HabitMark(0),
          locale: formatLocale,
          top:
              i == 0 &&
                  costs.before.isEmpty &&
                  costs.follows.isEmpty &&
                  costs.calendar.isEmpty
              ? 0
              : DialSpace.xs,
        ),
      for (final (int i, AtPlace finding) in costs.places.indexed)
        AtPlaceCardView(
          finding: finding,
          habit: costs.nameOf(finding.habitId),
          place: costs.placeOf(finding.placeId),
          mark: costs.marks[finding.habitId] ?? const HabitMark(0),
          locale: formatLocale,
          top:
              i == 0 &&
                  costs.before.isEmpty &&
                  costs.follows.isEmpty &&
                  costs.calendar.isEmpty &&
                  costs.calendarDays.isEmpty
              ? 0
              : DialSpace.xs,
        ),
      for (final (int i, DayTagCard card) in costs.dayTags.indexed)
        DayTagsCard(
          card: card,
          habit: costs.nameOf(card.habitId),
          unit: costs.unitOf(card.habitId),
          mark: costs.marks[card.habitId] ?? const HabitMark(0),
          locale: formatLocale,
          top:
              i == 0 &&
                  costs.before.isEmpty &&
                  costs.follows.isEmpty &&
                  costs.calendar.isEmpty &&
                  costs.calendarDays.isEmpty &&
                  costs.places.isEmpty
              ? 0
              : DialSpace.xs,
        ),
      for (final (int i, TriggerCard card) in costs.triggers.indexed)
        TriggerAmountsCard(
          card: card,
          habit: costs.nameOf(card.habitId),
          mark: costs.marks[card.habitId] ?? const HabitMark(0),
          top:
              i == 0 &&
                  costs.before.isEmpty &&
                  costs.follows.isEmpty &&
                  costs.calendar.isEmpty &&
                  costs.calendarDays.isEmpty &&
                  costs.places.isEmpty &&
                  costs.dayTags.isEmpty
              ? 0
              : DialSpace.xs,
        ),
      for (final (int i, CheckInUrge urge) in costs.checkInUrges.indexed)
        CheckInUrgesCard(
          urge: urge,
          habit: costs.nameOf(urge.habitId),
          mark: costs.marks[urge.habitId] ?? const HabitMark(0),
          locale: formatLocale,
          top:
              i == 0 &&
                  costs.before.isEmpty &&
                  costs.follows.isEmpty &&
                  costs.calendar.isEmpty &&
                  costs.calendarDays.isEmpty &&
                  costs.places.isEmpty &&
                  costs.dayTags.isEmpty &&
                  costs.triggers.isEmpty
              ? 0
              : DialSpace.xs,
        ),
      if (costs.setsOffRefused.isNotEmpty)
        DialCard(
          top: DialSpace.xs,
          children: <Widget>[
            CardRow(
              label: InsightsPage.setsOffWhyNot,
              value: Text('${costs.setsOffRefused.length}'),
              glyph: DialGlyph.right,
              onTap: () => Navigator.of(context).push(
                DialPageRoute<void>(
                  builder: (_) => const InsightsSetsOffPage(),
                ),
              ),
            ),
          ],
        ),
      ...?streams?.section(context),
      DialCard(
        children: <Widget>[
          CardRow(
            label: InsightsPage.copyLabel,
            subtitle: 'To the clipboard, for a note or a message',
            onTap: () => _copy(costs.text(_lastNightLines(costs.marks, vices))),
          ),
        ],
      ),
    ];
  }

  // The last-night section as the page shows it now, for the copied text.
  List<String> _lastNightLines(Map<String, HabitMark> marks, List<Vice> vices) {
    final LastNight? night = ref.read(lastNightProvider).value;
    if (night == null) return const <String>[];
    final DateTime today = ref.read(todayProvider);
    final List<ViceActivity>? journal = ref
        .read(viceActivityRangeProvider(insightsRange(today)))
        .value;
    return lastNightText(
      night,
      journal == null
          ? null
          : yesterdayLines(
              journal,
              vices,
              marks,
              today,
              alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(
                context,
              ),
            ),
    );
  }

  // Health findings reach the clipboard only from this tap; nothing else may
  // copy or send them.
  Future<void> _copy(String text) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: text));
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text(InsightsPage.copied)));
  }
}

// Read with values and nothing new to ask: the card only says so.
bool _healthSettled(HealthState state, bool askAgain) =>
    !askAgain && state is HealthReady && state.values.isNotEmpty;

/// "What it costs" in full: every card, the habits with nothing clear and
/// why, and the Health card once it has nothing to ask.
class InsightsCostsPage extends ConsumerWidget {
  const InsightsCostsPage({super.key});

  static const String lede =
      'What follows each habit in your sleep, heart, activity, mindfulness, '
      'reminders and mood';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final InsightsView? view = ref.watch(insightsProvider).value;
    final List<Vice>? vices = ref.watch(viceListProvider).value;
    final bool askAgain = ref.watch(healthAskAgainProvider).value ?? false;
    final InsightsResult? result = view?.result;
    return CardPage(
      title: InsightsPage.costsHeading,
      children: <Widget>[
        const CardFoot(lede),
        if (view != null && result is InsightsComputed && vices != null)
          ..._body(context, _Costs(result, vices), view)
        else
          const _MessageCard(InsightsPage.loadingLabel, busy: true),
        if (view?.health case final HealthState health
            when _healthSettled(health, askAgain))
          _HealthCard(state: health, askAgain: false),
        const _CaughtUpFoot(),
        const CardFoot(InsightsPage.foot),
      ],
    );
  }

  List<Widget> _body(BuildContext context, _Costs costs, InsightsView view) =>
      <Widget>[
        if (view.updating)
          const CardFoot(InsightsPage.updating)
        else if (view.hoursPending)
          const CardFoot(InsightsPage.hoursAfterPending)
        else if (costs.report.hoursAfterChecks > 0)
          const CardFoot(InsightsPage.hoursAfterNote),
        if (costs.cards.isEmpty && costs.recovery.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: DialSpace.l),
            child: costs.emptyBox(context),
          ),
        for (final (int i, InsightCard card) in costs.cards.indexed)
          costs.card(card, top: i == 0 ? DialSpace.l : DialSpace.xs),
        for (final (int i, RecoveryCard card) in costs.recovery.indexed)
          costs.recoveryCard(
            card,
            top: i == 0 && costs.cards.isEmpty ? DialSpace.l : DialSpace.xs,
          ),
        if (costs.refused.isNotEmpty) ...<Widget>[
          const CardSectionLabel(InsightsPage.refusedHeading),
          DialCard(
            top: 0,
            children: <Widget>[
              for (final HabitRefusal r in costs.refused)
                CardRow(
                  label: costs.nameOf(r.habitId),
                  subtitle: refusalReason(
                    r,
                    costs.nameOf,
                    floors: costs.report.floors,
                  ),
                ),
            ],
          ),
        ],
        if (costs.shifts.isNotEmpty)
          const CardSectionLabel(InsightsPage.shiftsHeading),
        for (final (int i, MeasureShift shift) in costs.shifts.indexed)
          MeasureShiftCard(
            shift: shift,
            nameOf: costs.nameOf,
            locale: formatLocale,
            top: i == 0 ? 0 : DialSpace.xs,
          ),
        if (costs.shifts.isNotEmpty) const CardFoot(InsightsPage.shiftsNote),
      ];
}

/// "What sets it off" for the habits with nothing there: why, one line each.
class InsightsSetsOffPage extends ConsumerWidget {
  const InsightsSetsOffPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final InsightsView? view = ref.watch(insightsProvider).value;
    final List<Vice>? vices = ref.watch(viceListProvider).value;
    final InsightsResult? result = view?.result;
    final _Costs? costs = result is InsightsComputed && vices != null
        ? _Costs(result, vices)
        : null;
    return CardPage(
      title: InsightsPage.setsOffHeading,
      children: <Widget>[
        if (costs == null)
          const _MessageCard(InsightsPage.loadingLabel, busy: true)
        else if (costs.setsOffRefused.isNotEmpty) ...<Widget>[
          const CardSectionLabel(InsightsPage.refusedHeading),
          DialCard(
            top: 0,
            children: <Widget>[
              for (final SetsOffRefusal r in costs.setsOffRefused)
                CardRow(
                  label: costs.nameOf(r.habitId),
                  subtitle: costs.setsOffReasonOf(r),
                ),
            ],
          ),
        ],
        const _CaughtUpFoot(),
        const CardFoot(InsightsPage.foot),
      ],
    );
  }
}

// The report as both "What it costs" views show it: the habits the page
// knows, by name, unit and mark.
class _Costs {
  _Costs(
    InsightsComputed computed,
    List<Vice> vices, {
    PlaceStore places = const PlaceStore(),
  }) : report = computed.report,
       _places = places,
       marks = habitMarks(vices),
       _names = <String, String>{for (final Vice v in vices) v.id: v.name},
       _units = <String, Unit>{for (final Vice v in vices) v.id: v.unit},
       _unitWords = <String, UnitWords>{
         for (final Vice v in vices) v.id: v.units,
       } {
    cards = insightCards(<HabitFinding>[
      for (final HabitFinding f in report.findings)
        if (_names.containsKey(f.habitId)) f,
    ], floors: report.floors);
    follows = followsCards(<HabitFollows>[
      for (final HabitFollows f in report.follows)
        if (_names.containsKey(f.leadId) && _names.containsKey(f.followerId)) f,
    ]);
    refused = <HabitRefusal>[
      for (final HabitRefusal r in report.refused)
        if (_names.containsKey(r.habitId)) r,
    ]..sort((a, b) => nameOf(a.habitId).compareTo(nameOf(b.habitId)));
    before = beforeUseCards(<BeforeUse>[
      for (final BeforeUse b in report.beforeUse)
        if (_names.containsKey(b.habitId)) b,
    ], floors: report.floors);
    final ({Map<(String, String), Recovery> joined, List<Recovery> rest})
    split = joinRecovery(cards, <Recovery>[
      for (final Recovery r in report.recovery)
        if (_names.containsKey(r.habitId)) r,
    ]);
    joined = split.joined;
    recovery = recoveryCards(split.rest);
    final List<PayoffCard> payoffs = payoffCards(<Payoff>[
      for (final Payoff p in report.payoffs)
        if (_names.containsKey(p.habitId)) p,
    ], floors: report.floors);
    final Map<String, DateTime> fellOn = <String, DateTime>{
      for (final PayoffCard p in payoffs) p.habitId: p.fall.day,
    };
    // A rise joins the payoff card stating the same fall, so the fall is
    // said once.
    final List<ReplacementCard> rises = replacementCards(<Replacement>[
      for (final Replacement r in report.replacements)
        if (_names.containsKey(r.habitId) && _names.containsKey(r.riserId)) r,
    ]);
    risers = <String, ReplacementCard>{
      for (final ReplacementCard r in rises)
        if (fellOn[r.habitId] == r.fall.day) r.habitId: r,
    };
    replacements = <ReplacementCard>[
      for (final ReplacementCard r in rises)
        if (!risers.containsKey(r.habitId)) r,
    ];
    fallCards = <PayoffCard>[
      for (final PayoffCard p in payoffs)
        if (p.findings.isNotEmpty || risers.containsKey(p.habitId)) p,
    ];
    payoffRows = <PayoffCard>[
      for (final PayoffCard p in payoffs)
        if (p.findings.isEmpty && !risers.containsKey(p.habitId)) p,
    ];
    calendar = afterEventCards(<AfterEvent>[
      for (final AfterEvent a in report.afterEvent)
        if (_names.containsKey(a.habitId)) a,
    ]);
    calendarDays = calendarDayCards(<CalendarDay>[
      for (final CalendarDay c in report.calendarDays)
        if (_names.containsKey(c.habitId)) c,
    ]);
    this.places = atPlaceCards(<AtPlace>[
      for (final AtPlace a in report.atPlace)
        if (_names.containsKey(a.habitId)) a,
    ]);
    final ({List<DayTagCard> days, List<TriggerCard> entries}) tagged =
        dayTagCards(
          <HabitDayTags>[
            for (final HabitDayTags h in report.dayTags)
              if (_names.containsKey(h.habitId)) h,
          ],
          triggerCards(<HabitTriggers>[
            for (final HabitTriggers h in report.triggers)
              if (_names.containsKey(h.habitId)) h,
          ]),
        );
    dayTags = tagged.days;
    triggers = tagged.entries;
    checkInUrges = checkInUrgeCards(<CheckInUrge>[
      for (final CheckInUrge u in report.checkInUrges)
        if (_names.containsKey(u.habitId)) u,
    ]);
    shifts = <MeasureShift>[
      for (final MeasureShift s in report.shifts)
        MeasureShift(
          metricId: s.metricId,
          shift: s.shift,
          found: s.found,
          habits: <HabitChange>[
            for (final HabitChange c in s.habits)
              if (_names.containsKey(c.habitId)) c,
          ],
        ),
    ];
    // A legacy entry of a vice that is gone would date the span from a habit
    // the page doesn't show.
    firstDay = insightsFirstDay(computed.firstDays, _names.containsKey);
    setsOffRefused = setsOffRefusals(
      habitIds: <String>[
        for (final Vice v in vices)
          if (!v.archived) v.id,
      ],
      report: report,
      shown: <String>{
        for (final BeforeUseCard c in before) c.habitId,
        for (final FollowsCard c in follows)
          for (final HabitFollows f in <HabitFollows>[
            c.headline,
            ...c.others,
          ]) ...<String>[f.leadId, f.followerId],
        for (final AfterEvent a in calendar) a.habitId,
        for (final CalendarDayCard c in calendarDays) c.habitId,
        for (final AtPlace a in this.places) a.habitId,
        for (final DayTagCard c in dayTags) c.habitId,
        for (final TriggerCard c in triggers) c.habitId,
        for (final CheckInUrge u in checkInUrges) u.habitId,
      },
      logged: computed.firstDays.keys.toSet(),
    )..sort((a, b) => nameOf(a.habitId).compareTo(nameOf(b.habitId)));
  }

  final InsightsReport report;
  final Map<String, HabitMark> marks;
  final Map<String, String> _names;
  final Map<String, Unit> _units;
  final Map<String, UnitWords> _unitWords;
  late final List<InsightCard> cards;
  late final List<HabitRefusal> refused;
  late final List<BeforeUseCard> before;
  late final List<RecoveryCard> recovery;

  /// Recovery joined to the line in the amount on its habit and measure.
  late final Map<(String, String), Recovery> joined;

  Recovery? recoveryOf(HabitFinding f) =>
      f.kind == InsightKind.doseLine ? joined[(f.habitId, f.metricId)] : null;

  /// Falls shown as cards, in order, and the rest as rows after them.
  late final List<PayoffCard> fallCards;
  late final List<PayoffCard> payoffRows;

  /// Rises by the habit that fell, joined to its payoff card.
  late final Map<String, ReplacementCard> risers;

  /// Rises with no payoff card for the same fall, each a card of its own.
  late final List<ReplacementCard> replacements;
  late final List<AfterEvent> calendar;
  late final List<CalendarDayCard> calendarDays;
  late final List<AtPlace> places;
  final PlaceStore _places;
  late final List<FollowsCard> follows;
  late final List<DayTagCard> dayTags;

  /// Entry trigger cards, less each finding said on a [dayTags] card.
  late final List<TriggerCard> triggers;

  /// The urge at a habit's entries against random check-ins, where found.
  late final List<CheckInUrge> checkInUrges;
  late final List<MeasureShift> shifts;
  late final DateTime? firstDay;

  /// The unarchived habits with nothing under "What sets it off", and why.
  late final List<SetsOffRefusal> setsOffRefused;

  String setsOffReasonOf(SetsOffRefusal r) =>
      setsOffReason(r, nameOf, placeOf: placeOf, floors: report.floors);

  String nameOf(String id) => _names[id] ?? 'a removed habit';
  Unit unitOf(String id) => _units[id] ?? Unit.fallback;
  UnitWords unitWordsOf(String id) => _unitWords[id] ?? UnitWords(unitOf(id));
  String placeOf(int id) => _places.labelOf(id);

  Widget card(InsightCard card, {required double top}) => _FindingCard(
    card: card,
    habit: nameOf(card.habitId),
    unit: unitOf(card.habitId),
    units: unitWordsOf(card.habitId),
    mark: marks[card.habitId] ?? const HabitMark(0),
    locale: formatLocale,
    top: top,
    recoveryOf: recoveryOf,
  );

  Widget recoveryCard(RecoveryCard card, {required double top}) =>
      RecoveryCardView(
        card: card,
        habit: nameOf(card.habitId),
        unit: unitOf(card.habitId),
        mark: marks[card.habitId] ?? const HabitMark(0),
        locale: formatLocale,
        top: top,
      );

  // With no card: every habit still short of the days a comparison needs
  // says how far the furthest along has come; otherwise nothing is clear.
  ({String title, String body, double? progress}) emptyCopy() {
    const InsightGates gates = InsightGates();
    final bool early =
        refused.isNotEmpty &&
        refused.every(
          (HabitRefusal r) =>
              r.reason == RefusalReason.tooFewDays &&
              r.usableDays < gates.minDays,
        );
    if (!early) {
      return (
        title: InsightsPage.nothingClear,
        body: InsightsPage.nothingClearBody,
        progress: null,
      );
    }
    final int have = refused.map((HabitRefusal r) => r.usableDays).reduce(max);
    return (
      title: InsightsPage.earlyTitle,
      body: InsightsPage.earlyBody(have, gates.minDays),
      progress: have / gates.minDays,
    );
  }

  Widget emptyBox(BuildContext context) {
    final ({String title, String body, double? progress}) copy = emptyCopy();
    return NotYetBox(
      copy.title,
      body: copy.body,
      progress: copy.progress,
      art: InkArt.chart,
      wash: TrainColors.of(context).tide.wash,
    );
  }

  String text(List<String> lastNight) {
    final ({String title, String body, double? progress}) empty = emptyCopy();
    return insightsText(
      cards: cards,
      refused: refused,
      floors: report.floors,
      firstDay: firstDay,
      nameOf: nameOf,
      unitOf: unitOf,
      locale: formatLocale,
      lastNight: lastNight,
      emptyTitle: empty.title,
      emptyBody: empty.body,
      recoveryOf: recoveryOf,
      recovery: <List<String>>[
        for (final RecoveryCard card in recovery)
          recoveryText(
            card,
            nameOf(card.habitId),
            formatLocale,
            unit: unitOf(card.habitId),
          ),
      ],
      cuttingDown: <List<String>>[
        for (final PayoffCard card in <PayoffCard>[...fallCards, ...payoffRows])
          <String>[
            ...payoffText(
              card,
              nameOf(card.habitId),
              formatLocale,
              unit: unitOf(card.habitId),
            ),
            if (risers[card.habitId] case final ReplacementCard rise)
              ...replacementRiserText(rise, nameOf, unitOf, formatLocale),
          ],
        for (final ReplacementCard card in replacements)
          replacementText(card, nameOf, unitOf, formatLocale),
      ],
      setsOff: <List<String>>[
        for (final BeforeUseCard card in before)
          beforeUseText(
            card,
            nameOf(card.habitId),
            formatLocale,
            unit: unitOf(card.habitId),
          ),
        for (final FollowsCard card in follows) followsText(card, nameOf),
        for (final AfterEvent a in calendar)
          afterEventText(a, nameOf(a.habitId), formatLocale),
        for (final CalendarDayCard c in calendarDays)
          calendarDayText(c, nameOf(c.habitId), formatLocale),
        for (final AtPlace a in places)
          atPlaceText(a, nameOf(a.habitId), placeOf(a.placeId), formatLocale),
        for (final DayTagCard card in dayTags)
          dayTagText(
            card,
            nameOf(card.habitId),
            formatLocale,
            unit: unitOf(card.habitId),
          ),
        for (final TriggerCard card in triggers)
          triggerText(card, nameOf(card.habitId)),
        for (final CheckInUrge u in checkInUrges)
          checkInUrgeText(u, nameOf(u.habitId), formatLocale),
      ],
      setsOffRefused: <String>[
        for (final SetsOffRefusal r in setsOffRefused)
          '${nameOf(r.habitId)}: ${setsOffReasonOf(r)}',
      ],
      shifts: <List<String>>[
        for (final MeasureShift s in shifts)
          measureShiftText(s, formatDate(s.shift.at), nameOf, formatLocale),
      ],
    );
  }
}

/// The page as it shows it, in plain text: last night's rows ([lastNight],
/// from [lastNightText]), then the findings and refusals.
String insightsText({
  required List<InsightCard> cards,
  required List<HabitRefusal> refused,
  Map<String, double> floors = const <String, double>{},
  required DateTime? firstDay,
  required String Function(String habitId) nameOf,
  Unit Function(String habitId) unitOf = _anyUnit,
  required String locale,
  List<String> lastNight = const <String>[],
  String emptyTitle = InsightsPage.nothingClear,
  String emptyBody = InsightsPage.nothingClearBody,
  Recovery? Function(HabitFinding line) recoveryOf = _noRecovery,
  List<List<String>> recovery = const <List<String>>[],
  List<List<String>> cuttingDown = const <List<String>>[],
  List<List<String>> setsOff = const <List<String>>[],
  List<String> setsOffRefused = const <String>[],
  List<List<String>> shifts = const <List<String>>[],
}) {
  final StringBuffer out = StringBuffer(InsightsPage.title);
  if (firstDay != null) out.write('\n${InsightsPage.span(firstDay)}');
  if (lastNight.isNotEmpty) {
    out.write('\n\n${InsightsPage.lastNightHeading}');
    for (final String line in lastNight) {
      out.write('\n$line');
    }
  }
  out.write('\n\n${InsightsPage.costsHeading}\n');
  if (cards.isEmpty && recovery.isEmpty) {
    out.write('$emptyTitle: $emptyBody\n');
  }
  for (final InsightCard card in cards) {
    final HabitFinding f = card.headline;
    final String habit = nameOf(f.habitId);
    final Unit unit = unitOf(f.habitId);
    final String? bedtime = bedtimeLine(f, locale, unit: unit);
    final Recovery? after = recoveryOf(f);
    out
      ..write('\n$habit · ${card.family.label}\n')
      ..write(
        after == null
            ? '${findingSentence(f, habit, locale, unit: unit)}\n'
            : '${recoveryJoinedSentence(f, after, habit, locale, unit: unit)}\n',
      )
      ..write(bedtime == null ? '' : '$bedtime\n')
      ..write('${findingRange(f, locale)}\n')
      ..write('${findingBasis(f, habit, locale: locale, unit: unit)}\n');
    if (findingEvidence(f) case final String evidence) {
      out.write('$evidence\n');
    }
    if (after != null) {
      out
        ..write('${recoveryRange(after, locale, joined: true)}\n')
        ..write(
          '${recoveryJoinedBasis(f, after, locale: locale, unit: unit)}\n',
        );
    }
    for (final HabitFinding other in card.others) {
      out.write(switch (recoveryOf(other)) {
        final Recovery r =>
          '${recoveryJoinedLine(other, r, locale, unit: unit)}\n',
        null => '${findingLine(other, locale, unit: unit)}\n',
      });
    }
  }
  for (final List<String> card in recovery) {
    out.write('\n${card.join('\n')}\n');
  }
  if (refused.isNotEmpty) {
    out.write('\n${InsightsPage.refusedHeading}\n');
    for (final HabitRefusal r in refused) {
      out.write(
        '${nameOf(r.habitId)}: ${refusalReason(r, nameOf, floors: floors)}\n',
      );
    }
  }
  if (shifts.isNotEmpty) {
    out.write('\n${InsightsPage.shiftsHeading}\n');
    for (final List<String> card in shifts) {
      out.write('\n${card.join('\n')}\n');
    }
    out.write('\n${InsightsPage.shiftsNote}\n');
  }
  if (cuttingDown.isNotEmpty) {
    out.write('\n${InsightsPage.cuttingDownHeading}\n');
    for (final List<String> card in cuttingDown) {
      out.write('\n${card.join('\n')}\n');
    }
  }
  if (setsOff.isNotEmpty || setsOffRefused.isNotEmpty) {
    out.write('\n${InsightsPage.setsOffHeading}\n');
    for (final List<String> card in setsOff) {
      out.write('\n${card.join('\n')}\n');
    }
  }
  if (setsOffRefused.isNotEmpty) {
    out.write('\n${InsightsPage.refusedHeading}\n');
    for (final String line in setsOffRefused) {
      out.write('$line\n');
    }
  }
  out.write('\n${InsightsPage.foot}\n');
  return out.toString();
}

Unit _anyUnit(String _) => Unit.fallback;

Recovery? _noRecovery(HabitFinding _) => null;

class _HealthCard extends StatelessWidget {
  const _HealthCard({
    required this.state,
    required this.askAgain,
    this.connecting = false,
    this.onConnect,
  });

  final HealthState? state;

  /// Connected before the app read a type it reads now.
  final bool askAgain;
  final bool connecting;

  /// Shows the Health sheet; null where no state offers it.
  final VoidCallback? onConnect;

  @override
  Widget build(BuildContext context) {
    CardRow sheetRow(String label, String subtitle) => CardRow(
      label: label,
      subtitle: subtitle,
      enabled: !connecting,
      glyph: connecting ? null : DialGlyph.right,
      trailing: connecting
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: onConnect,
    );
    final Widget row = switch (state) {
      HealthNotConnected() => sheetRow(
        InsightsPage.connectLabel,
        'Sleep, heart and activity totals, read on this iPhone only',
      ),
      HealthReady() when askAgain => sheetRow(
        InsightsPage.askAgainLabel,
        InsightsPage.askAgainBody,
      ),
      HealthOnIPhone() => const CardRow(
        label: 'Apple Health',
        subtitle: 'Health data stays on your iPhone',
        value: Text(InsightsPage.onIPhone),
      ),
      HealthUnsupported() => const CardRow(
        label: 'Apple Health',
        value: Text('Not on this device'),
      ),
      null => const CardRow(label: 'Apple Health'),
      HealthReady(:final values) when values.isEmpty => const CardRow(
        label: 'Apple Health',
        subtitle: 'Nothing shared, or access not allowed',
        value: Text(InsightsPage.noHealthDataValue),
      ),
      _ => const CardRow(
        label: 'Apple Health',
        subtitle: 'Read on this iPhone only',
        value: Text('Connected'),
      ),
    };
    return DialCard(
      children: <Widget>[
        row,
        // A type refused on the sheet is never asked again; only Settings
        // changes it. An empty Health already says so below the card.
        if (state case HealthReady(:final values) when values.isNotEmpty)
          const CardRow(
            label: InsightsPage.manageLabel,
            subtitle: InsightsPage.manageBody,
          ),
      ],
    );
  }
}

/// Asks for calendar or Reminders access, or says where to allow it once
/// refused.
class _EventKitCard extends StatelessWidget {
  const _EventKitCard({
    required this.access,
    required this.connecting,
    required this.onConnect,
    required this.label,
    required this.body,
    required this.offLabel,
    required this.offValue,
    required this.offBody,
  });

  final CalendarAccess access;
  final bool connecting;
  final VoidCallback onConnect;
  final String label;
  final String body;
  final String offLabel;
  final String offValue;
  final String offBody;

  @override
  Widget build(BuildContext context) => DialCard(
    children: <Widget>[
      if (access == CalendarAccess.notDetermined)
        CardRow(
          label: label,
          subtitle: body,
          enabled: !connecting,
          glyph: connecting ? null : DialGlyph.right,
          trailing: connecting
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
          onTap: onConnect,
        )
      else
        CardRow(label: offLabel, subtitle: offBody, value: Text(offValue)),
    ],
  );
}

/// Asks for location, says where to allow it, and lists the places found,
/// each tapped to name it.
class _PlacesCard extends StatelessWidget {
  const _PlacesCard({
    required this.access,
    required this.store,
    required this.connecting,
    required this.onConnect,
    required this.onRename,
    required this.photos,
    required this.readingPhotos,
    required this.photosProgress,
    required this.onAddPhotos,
    required this.onPhotoOptions,
  });

  final PlacesAccess access;
  final PlaceStore store;
  final bool connecting;
  final VoidCallback onConnect;
  final ValueChanged<Place> onRename;

  /// Null where there is no photo library.
  final PhotosAccess? photos;
  final bool readingPhotos;
  final ({int done, int total})? photosProgress;
  final VoidCallback onAddPhotos;
  final VoidCallback onPhotoOptions;

  Widget? _photosRow() {
    final PhotosAccess? photos = this.photos;
    if (photos == null) return null;
    if (readingPhotos) {
      final ({int done, int total})? progress = photosProgress;
      return CardRow(
        label: InsightsPage.photosReading,
        subtitle: progress == null
            ? null
            : InsightsPage.photosProgress(progress.done, progress.total),
        enabled: false,
        trailing: const SizedBox.square(
          dimension: 18,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }
    if (store.hasPhotos) {
      return CardRow(
        label: InsightsPage.photosTitle,
        subtitle: <String>[
          InsightsPage.photosSummary(
            store.places.where((p) => p.photoStays > 0).length,
            store.photosRead,
            store.photosSince,
          ),
          if (photos == PhotosAccess.limited) InsightsPage.photosLimited,
        ].join('. '),
        glyph: DialGlyph.right,
        onTap: onPhotoOptions,
      );
    }
    if (photos == PhotosAccess.denied || photos == PhotosAccess.restricted) {
      return const CardRow(
        label: InsightsPage.photosLabel,
        subtitle: InsightsPage.photosOffBody,
        value: Text(InsightsPage.photosOffValue),
      );
    }
    return CardRow(
      label: InsightsPage.photosLabel,
      subtitle: photos == PhotosAccess.limited
          ? '${InsightsPage.photosBody} ${InsightsPage.photosLimited}'
          : InsightsPage.photosBody,
      glyph: DialGlyph.right,
      onTap: onAddPhotos,
    );
  }

  @override
  Widget build(BuildContext context) {
    final DateTime? since = store.since;
    final bool early =
        since == null ||
        DateTime.now().difference(since) < InsightsPage.placesEarlyFor;
    // Every place a finding can name comes first, in the engine's order,
    // then placeMaxPlaces of the rest by all time spent, photo stays included.
    final List<int> judged = judgedPlaces(
      store.stays,
      through: addDays(startOfDay(DateTime.now()), -1),
    );
    final Map<int, Duration> spent = <int, Duration>{};
    for (final PlaceStay s in store.stays) {
      if (s.departure case final DateTime left) {
        spent[s.placeId] =
            (spent[s.placeId] ?? Duration.zero) + left.difference(s.arrival);
      }
    }
    int rank(Place p) {
      final int i = judged.indexOf(p.id);
      return i < 0 ? judged.length : i;
    }

    final List<Place> shown = List<Place>.of(store.places)
      ..sort((a, b) {
        final int byJudged = rank(a).compareTo(rank(b));
        if (byJudged != 0) return byJudged;
        final int byTime = (spent[b.id] ?? Duration.zero).compareTo(
          spent[a.id] ?? Duration.zero,
        );
        return byTime != 0 ? byTime : a.id.compareTo(b.id);
      });
    return DialCard(
      children: <Widget>[
        switch (access) {
          PlacesAccess.notDetermined => CardRow(
            label: InsightsPage.placesLabel,
            subtitle: InsightsPage.placesBody,
            enabled: !connecting,
            glyph: connecting ? null : DialGlyph.right,
            trailing: connecting
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : null,
            onTap: onConnect,
          ),
          PlacesAccess.whenInUse => CardRow(
            label: InsightsPage.placesTitle,
            subtitle: InsightsPage.placesWhileUsingBody,
            value: const Text(InsightsPage.placesWhileUsing),
            enabled: !connecting,
            onTap: onConnect,
          ),
          PlacesAccess.always => CardRow(
            label: InsightsPage.placesTitle,
            subtitle: early
                ? InsightsPage.placesEarly
                : shown.isEmpty
                ? null
                : InsightsPage.placesRenameHint,
          ),
          PlacesAccess.denied || PlacesAccess.restricted => const CardRow(
            label: InsightsPage.placesTitle,
            subtitle: InsightsPage.placesOffBody,
            value: Text(InsightsPage.placesOffValue),
          ),
        },
        if (access == PlacesAccess.always || access == PlacesAccess.whenInUse)
          for (final Place p in shown.take(judged.length + placeMaxPlaces))
            CardRow(
              label: p.label,
              value: Text(switch (p.visits) {
                0 => 'From photos',
                1 => '1 visit',
                final int n => '$n visits',
              }),
              glyph: DialGlyph.right,
              onTap: () => onRename(p),
            ),
        if (access == PlacesAccess.always || access == PlacesAccess.whenInUse)
          ?_photosRow(),
      ],
    );
  }
}

enum _PhotosChoice { again, remove }

class _MessageCard extends StatelessWidget {
  const _MessageCard(this.title, {this.body, this.busy = false, this.onRetry});

  final String title;
  final String? body;
  final bool busy;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final bool still = MediaQuery.disableAnimationsOf(context);
    return DialCard(
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Semantics(
            liveRegion: busy,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        title,
                        style: DialTypeScale.bodyL.copyWith(
                          fontWeight: FontWeight.w600,
                          color: scheme.onSurface,
                        ),
                      ),
                    ),
                    if (busy && !still)
                      const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                  ],
                ),
                if (body != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      body!,
                      style: DialTypeScale.body.copyWith(color: colors.muted),
                    ),
                  ),
                if (onRetry != null)
                  Padding(
                    padding: const EdgeInsets.only(top: DialSpace.xs),
                    child: TextButton(
                      onPressed: onRetry,
                      child: const Text('Try again'),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _FindingCard extends ConsumerWidget {
  const _FindingCard({
    required this.card,
    required this.habit,
    required this.unit,
    required this.mark,
    required this.locale,
    required this.top,
    this.units,
    this.recoveryOf = _noRecovery,
  });

  final InsightCard card;
  final String habit;
  final Unit unit;
  final UnitWords? units;
  final HabitMark mark;
  final String locale;
  final double top;
  final Recovery? Function(HabitFinding line) recoveryOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final HabitFinding finding = card.headline;
    final TextStyle small = DialTypeScale.bodyS.copyWith(color: colors.muted);
    final String? bedtime = bedtimeLine(finding, locale, unit: unit);
    final Recovery? after = recoveryOf(finding);
    // The button and the line saying why there is none come from one call,
    // so they can never disagree; neither while anything loads.
    final ExperimentOffer? offer = experimentCardOffer(
      ref,
      finding,
      withRecovery: after != null,
    );
    final ExperimentIdea? idea = offer?.idea;
    return DialCard(
      top: top,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  HabitPip(mark: mark),
                  const SizedBox(width: DialSpace.xs),
                  Expanded(
                    child: Text(
                      '$habit · ${card.family.label}',
                      style: DialTypeScale.label.copyWith(color: colors.muted),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                after == null
                    ? findingSentence(finding, habit, locale, unit: unit)
                    : recoveryJoinedSentence(
                        finding,
                        after,
                        habit,
                        locale,
                        unit: unit,
                      ),
                style: DialTypeScale.bodyL.copyWith(color: scheme.onSurface),
              ),
              if (bedtime != null) ...<Widget>[
                const SizedBox(height: DialSpace.xs),
                Text(
                  bedtime,
                  style: DialTypeScale.bodyS.copyWith(color: scheme.onSurface),
                ),
              ],
              const SizedBox(height: DialSpace.s),
              ExcludeSemantics(
                child: SizedBox(
                  height: 14,
                  width: double.infinity,
                  child: CustomPaint(
                    painter: _RangePainter(
                      finding: finding,
                      ink: scheme.onSurface,
                      surface: scheme.surfaceContainerLow,
                      zero: colors.spoke,
                      track: colors.line,
                      square: skinSquare(context),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: DialSpace.xs),
              Text(findingRange(finding, locale), style: small),
              Text(
                findingBasis(finding, habit, locale: locale, unit: unit),
                style: small,
              ),
              if (findingEvidence(finding) case final String evidence)
                Text(evidence, style: small),
              if (after != null) ...<Widget>[
                Text(recoveryRange(after, locale, joined: true), style: small),
                Text(
                  recoveryJoinedBasis(
                    finding,
                    after,
                    locale: locale,
                    unit: unit,
                  ),
                  style: small,
                ),
              ],
              if (card.others.isNotEmpty) const SizedBox(height: DialSpace.s),
              for (final HabitFinding other in card.others)
                Text(
                  switch (recoveryOf(other)) {
                    final Recovery r => recoveryJoinedLine(
                      other,
                      r,
                      locale,
                      unit: unit,
                    ),
                    null => findingLine(other, locale, unit: unit),
                  },
                  style: DialTypeScale.bodyS.copyWith(color: scheme.onSurface),
                ),
              if (<HabitFinding>[finding, ...card.others]
                      .where(
                        (HabitFinding f) =>
                            f.kind == InsightKind.doseLine && f.cut != null,
                      )
                      .firstOrNull
                  case final HabitFinding line) ...<Widget>[
                const SizedBox(height: DialSpace.s),
                LineOffer(habitId: card.habitId, cut: line.cut!),
              ],
              if (offer?.block case final ExperimentBlock block)
                ExperimentWhyNotLine(
                  ExperimentWhyNot.card(
                    block,
                    habit,
                    finding.metricId,
                    kind: experimentKindFor(finding),
                  ),
                ),
              if (idea != null)
                ExperimentButton(
                  onPressed: () => Navigator.of(context).push(
                    ExperimentPage.route(
                      ExperimentPage.plan(
                        idea: idea,
                        habit: habit,
                        units: units ?? UnitWords(unit),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

// The range as a bar beside a zero tick, on a track scaled so both fit with
// room either side. The words above carry the numbers; this only shows how far
// the range sits from zero.
class _RangePainter extends CustomPainter {
  _RangePainter({
    required this.finding,
    required this.ink,
    required this.surface,
    required this.zero,
    required this.track,
    this.square = false,
  });

  final HabitFinding finding;
  final Color ink;
  final Color surface;
  final Color zero;
  final Color track;
  // Square ends and a square mark, for a skin with no curves.
  final bool square;

  @override
  void paint(Canvas canvas, Size size) {
    final double low = finding.interval.low, high = finding.interval.high;
    final double reach = <double>[
      low.abs(),
      high.abs(),
    ].reduce((a, b) => a > b ? a : b);
    if (reach == 0) return;
    double x(double v) => size.width / 2 + v / reach * (size.width / 2 - 6);
    final double mid = size.height / 2;
    canvas
      ..drawLine(
        Offset(0, mid),
        Offset(size.width, mid),
        Paint()
          ..color = track
          ..strokeWidth = 2,
      )
      ..drawLine(
        Offset(x(0), 0),
        Offset(x(0), size.height),
        Paint()
          ..color = zero
          ..strokeWidth = 2,
      )
      ..drawLine(
        Offset(x(low), mid),
        Offset(x(high), mid),
        Paint()
          ..color = ink
          ..strokeWidth = 6
          ..strokeCap = square ? StrokeCap.butt : StrokeCap.round,
      );
    final Offset at = Offset(x(finding.effect), mid);
    if (square) {
      canvas
        ..drawRect(
          Rect.fromCenter(center: at, width: 12, height: 12),
          Paint()..color = ink,
        )
        ..drawRect(
          Rect.fromCenter(center: at, width: 6, height: 6),
          Paint()..color = surface,
        );
      return;
    }
    canvas
      ..drawCircle(at, 6, Paint()..color = ink)
      ..drawCircle(at, 3, Paint()..color = surface);
  }

  @override
  bool shouldRepaint(_RangePainter old) =>
      old.finding != finding ||
      old.ink != ink ||
      old.surface != surface ||
      old.zero != zero ||
      old.track != track ||
      old.square != square;
}

/// How many of the journal's entries were caught up, whose times of day the
/// comparisons leave out ([timedUses]); nothing when none.
class _CaughtUpFoot extends ConsumerWidget {
  const _CaughtUpFoot();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DateTime today = ref.watch(todayProvider);
    // The page's own journal read, so this costs no query of its own.
    final List<ViceActivity>? journal = ref
        .watch(viceActivityRangeProvider(insightsRange(today)))
        .value;
    final int caughtUp =
        journal
            ?.where((ViceActivity a) => a.loggedVia == LoggedVia.caughtUp)
            .length ??
        0;
    if (caughtUp == 0) return const SizedBox.shrink();
    return CardFoot(InsightsPage.caughtUpNote(caughtUp));
  }
}

/// The full last-night check, at the top of Insights: sleeping heart rate,
/// HRV and time asleep against the nights before, and what was logged the
/// day before. Today's line is its first row. Nothing while Health is read.
class _LastNightSection extends ConsumerWidget {
  const _LastNightSection({required this.vices, required this.marks});

  final List<Vice> vices;
  final Map<String, HabitMark> marks;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final LastNight? night = ref.watch(lastNightProvider).value;
    if (night == null) return const SizedBox.shrink();
    final DateTime today = ref.watch(todayProvider);
    // The page's own journal read, so this costs no query of its own; no
    // "nothing logged" before it answers.
    final List<ViceActivity>? journal = ref
        .watch(viceActivityRangeProvider(insightsRange(today)))
        .value;
    final List<Widget> rows = <Widget>[
      for (final NightRow row in nightRows(night))
        _NightRow(label: row.label, value: row.value, note: row.note),
      if (journal != null)
        for (final YesterdayLine line in yesterdayLines(
          journal,
          vices,
          marks,
          today,
          alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
        ))
          _YesterdayRow(mark: line.mark, text: line.text),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const CardSectionLabel(InsightsPage.lastNightHeading),
        DialCard(top: 0, inset: 0, children: rows),
      ],
    );
  }
}

/// One measure's row: its label, each number with its unit ("6 h 50 m" is
/// two) and the note against the usual.
typedef NightRow = ({String label, List<(String, String)> value, String note});

/// The rows of the last-night check, in the order shown.
List<NightRow> nightRows(LastNight night) => <NightRow>[
  if (night.sleepingHeartRate case final NightCompare c)
    (
      label: 'Sleeping heart rate',
      value: <(String, String)>[('${c.shownValue}', 'bpm')],
      note: lastNightHeartNote(c),
    ),
  if (night.heartRateVariability case final NightCompare c)
    (
      label: 'HRV',
      value: <(String, String)>[('${c.shownValue}', 'ms')],
      note: lastNightHrvNote(c),
    ),
  if (night.asleep case final NightCompare c)
    (
      label: 'Sleep',
      value: <(String, String)>[
        ('${c.shownValue ~/ 60}', 'h'),
        ('${c.shownValue % 60}', 'm'),
      ],
      note: lastNightSleepNote(c),
    ),
];

/// "Yesterday: Wine 3 drinks, last at 22:05", with the habit's mark; or the
/// one line saying nothing was logged.
typedef YesterdayLine = ({HabitMark? mark, String text});

/// What was logged the day before, as the engine keys it: a use before
/// 05:00 counts to the evening before, so last night's drinks after midnight
/// are yesterday's. Habits in creation order; archived ones left out.
List<YesterdayLine> yesterdayLines(
  List<ViceActivity> journal,
  List<Vice> vices,
  Map<String, HabitMark> marks,
  DateTime today, {
  required bool alwaysUse24HourFormat,
}) {
  final DateTime from = addDays(
    today,
    -1,
  ).add(const Duration(hours: lateUseCutoffHour));
  final DateTime to = today.add(const Duration(hours: lateUseCutoffHour));
  final Map<String, ({num total, DateTime last})> used =
      <String, ({num total, DateTime last})>{};
  for (final ViceActivity a in journal) {
    final DateTime at = a.createdAt.toDate();
    if (at.isBefore(from) || !at.isBefore(to)) continue;
    final ({num total, DateTime last})? had = used[a.viceID];
    used[a.viceID] = (
      total: (had?.total ?? 0) + a.measure,
      last: had == null || at.isAfter(had.last) ? at : had.last,
    );
  }
  final List<Vice> shown = <Vice>[
    for (final Vice v in vices)
      if (!v.archived && used.containsKey(v.id)) v,
  ]..sort((a, b) => marks[a.id]!.creationIndex - marks[b.id]!.creationIndex);
  if (shown.isEmpty) {
    return const <YesterdayLine>[
      (mark: null, text: 'Nothing logged yesterday'),
    ];
  }
  return <YesterdayLine>[
    for (final Vice v in shown)
      (
        mark: marks[v.id],
        text:
            'Yesterday: ${v.name} ${v.units.label(used[v.id]!.total)}, '
            'last at ${formatTime(used[v.id]!.last, alwaysUse24HourFormat: alwaysUse24HourFormat)}',
      ),
  ];
}

/// The check as text, one row a line: "Sleeping heart rate: 57 bpm, usual
/// 54 · 3 above". [yesterday] is null while the journal has not answered.
List<String> lastNightText(
  LastNight night,
  List<YesterdayLine>? yesterday,
) => <String>[
  for (final NightRow row in nightRows(night))
    '${row.label}: '
        '${row.value.map(((String, String) v) => '${v.$1} ${v.$2}').join(' ')}'
        ', ${row.note}',
  if (yesterday != null)
    for (final YesterdayLine line in yesterday) line.text,
];

/// "usual 54 · 3 above", "usual 54 · in your usual range".
String lastNightHeartNote(NightCompare c) =>
    'usual ${c.shownUsual} · ${switch (c.side) {
      NightSide.above => '${c.shownBy} above',
      NightSide.below => '${c.shownBy} below',
      NightSide.usual => 'in your usual range',
    }}';

/// "usual range 45–51 · below"; a range whose ends round to one number is
/// "usual 48".
String lastNightHrvNote(NightCompare c) {
  final int low = c.low.round();
  final int high = c.high.round();
  final String usual = low == high ? 'usual $low' : 'usual range $low–$high';
  return '$usual · ${switch (c.side) {
    NightSide.above => 'above',
    NightSide.below => 'below',
    NightSide.usual => low == high ? 'in your usual range' : 'within it',
  }}';
}

/// "usual 7 h 15 m · 25 min under".
String lastNightSleepNote(NightCompare c) =>
    'usual ${formatSleep(c.usual)} · ${switch (c.side) {
      NightSide.above => '${c.shownBy} min over',
      NightSide.below => '${c.shownBy} min under',
      NightSide.usual => 'in your usual range',
    }}';

/// Minutes as "6 h 50 m".
String formatSleep(double minutes) {
  final int whole = minutes.round();
  return '${whole ~/ 60} h ${whole % 60} m';
}

class _NightRow extends StatelessWidget {
  const _NightRow({
    required this.label,
    required this.value,
    required this.note,
  });

  final String label;

  /// Each number with its unit: "6 h 50 m" is two.
  final List<(String, String)> value;
  final String note;

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    final DialType type = DialType.of(context);
    final TextStyle small = DialTypeScale.bodyS.copyWith(color: colors.muted);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: <Widget>[
                Expanded(
                  child: Text(
                    label,
                    style: DialTypeScale.body.copyWith(color: scheme.onSurface),
                  ),
                ),
                Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      for (final (int i, (String number, String unit))
                          in value.indexed) ...<InlineSpan>[
                        TextSpan(text: number, style: type.monoM),
                        TextSpan(
                          text: i == value.length - 1 ? ' $unit' : ' $unit ',
                          style: small,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(note, style: small),
          ],
        ),
      ),
    );
  }
}

class _YesterdayRow extends StatelessWidget {
  const _YesterdayRow({required this.text, this.mark});

  final String text;
  final HabitMark? mark;

  @override
  Widget build(BuildContext context) {
    final DialColors colors = DialColors.of(context);
    final HabitMark? mark = this.mark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
      child: Row(
        children: <Widget>[
          if (mark != null) ...<Widget>[
            HabitPip(mark: mark),
            const SizedBox(width: DialSpace.xs),
          ],
          Expanded(
            child: Text(
              text,
              style: DialTypeScale.bodyS.copyWith(color: colors.muted),
            ),
          ),
        ],
      ),
    );
  }
}
