import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/body_load/body_load_band.dart';
import 'package:tracker/body_load/body_load_day.dart';
import 'package:tracker/body_load/body_load_line.dart';
import 'package:tracker/ask/ask_from_siri.dart';
import 'package:tracker/backup/backup_page.dart';
import 'package:tracker/providers/show_day_provider.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/mood/mood_prompts.dart';
import 'package:tracker/experiment_page.dart';
import 'package:tracker/household/ui/tonight_card.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/widgets/experiment_widgets.dart';
import 'package:tracker/account/guest_expiry.dart';
import 'package:tracker/journal_key/recovery_key_screens.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/mood/mood_dial.dart';
import 'package:tracker/mood/mood_log_sheet.dart';
import 'package:tracker/data/habit_line.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/providers/habit_summary_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/notes/day_note_route.dart';
import 'package:tracker/reminder/check_ins.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/homepage.dart' show TodayHeader;
import 'package:tracker/one_event/event_book.dart';
import 'package:tracker/data/dial_layout.dart' show DialFace;
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/train/food/meal.dart' show LoggedMeal;
import 'package:tracker/train/food/ui/event_flow.dart' show changeMealFood;
import 'package:tracker/train/food/ui/food_day.dart' show FoodDay;
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/home/day_line.dart';
import 'package:tracker/train/home/day_sessions.dart';
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/home/today_session.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/ui/train_scaffold.dart';
import 'package:tracker/trends/trends_sheet.dart';
import 'package:tracker/weekly_review_page.dart';
import 'package:tracker/widget_bridge/entry_prompt.dart';
import 'package:tracker/widgets/app_menu_bar.dart';
import 'package:tracker/widgets/day_dial.dart';
import 'package:tracker/widgets/day_note_line.dart';
import 'package:tracker/widgets/day_picker.dart';
import 'package:tracker/widgets/guest_expiry_banner.dart';
import 'package:tracker/widgets/info_box.dart';
import 'package:tracker/widgets/last_night_line.dart';
import 'package:tracker/widgets/place_bar.dart';
import 'package:tracker/widgets/record_new_activity_dialog.dart';
import 'package:tracker/widgets/sync_status.dart';
import 'package:tracker/widgets/tally_row.dart';
import 'package:tracker/night_out/night_out.dart';
import 'package:tracker/night_out/night_out_sheet.dart';
import 'package:tracker/writes/log_one.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/urge.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/check_in_sheet.dart';
import 'package:tracker/widgets/urge_sheet.dart';
import 'package:tracker/writes/answer_check_in.dart';
import 'package:tracker/writes/note_urge.dart';
import 'package:tracker/design/skins/skin_shape.dart';

// Today: the day as a 24-hour dial with its meals and sessions on the rim,
// the line of the day's figures, a tally for each habit with a + that logs
// one now, the day's training, and Trends at the end of the page.
class ViceTracker extends ConsumerStatefulWidget {
  const ViceTracker({super.key, this.focusNode});

  // The shell gives Today the keyboard back through it.
  final FocusNode? focusNode;

  static const String noHabits = 'No habits yet';
  static const String addHabit = 'Add a habit';

  // Beside the rail, Today and Trends sit side by side from this width, Trends
  // as a pane: any window with a rail but a phone's on its side.
  static const double splitWidth = trainWideFrom - PlaceRail.narrowWidth;

  // Today's column in the split view: 422 at the 1200 pt default window.
  static double splitColumnWidth(double width) =>
      (width * 0.42).clamp(400.0, splitColumnMax);
  static const double splitColumnMax = 720;

  // Today's content on a window too narrow to split.
  static const double columnMax = 600;

  // The dial's side on a phone: the mock-up's 308 at 390 x 844, growing with
  // the screen, and on a short one still most of its width. [height] is the
  // window's, which a keyboard leaves alone.
  static double dialSide(double width, double height) =>
      min(width * 0.79, max(280.0, height * 0.365)).clamp(0.0, splitDialMax);

  // The split view's dial grows with the window's height to this.
  static const double splitDialMax = 480;

  @override
  ConsumerState<ViceTracker> createState() => _ViceTrackerState();
}

class _ViceTrackerState extends ConsumerState<ViceTracker> {
  static const String _storageID = 'ViceTracker.pinnedDay';

  // Null follows today, so the tab moves on at midnight.
  DateTime? pinnedDay;

  final DraggableScrollableController _sheet = DraggableScrollableController();
  late final SheetPosition _position = SheetPosition(_sheet);

  // The Trends sheet over the page, or null while it is only the strip at the
  // page's end. [from] is where the strip's top was, as a share of the
  // sheet's height, for the sheet to rise from and fall back to.
  ({double from, bool pulled, bool keys})? _trends;
  bool _risen = false;
  final ScrollController _scroll = ScrollController();
  final GlobalKey _stripKey = GlobalKey(debugLabel: 'Trends strip');
  final GlobalKey _sheetArea = GlobalKey(debugLabel: 'Trends sheet area');
  final FocusNode _stripFocus = FocusNode(debugLabel: 'Trends strip');

  late final TodayLogTarget _logTarget = ref.read(todayLogTargetProvider);
  late final AppLifecycleListener _resumed;

  @override
  void initState() {
    super.initState();
    _logTarget.add(_log);
    _logTarget.addUrge(_urge);
    _logTarget.addHold(_record);
    _position.addListener(_onSheet);
    pinnedDay =
        PageStorage.maybeOf(context)?.readState(context, identifier: _storageID)
            as DateTime?;
    ref.listenManual<bool>(
      pendingNudgeLogProvider,
      (bool? _, bool pending) => _openNudgeLog(pending),
      fireImmediately: true,
    );
    ref.listenManual<bool>(
      pendingWeeklyReviewProvider,
      (bool? _, bool pending) => _openWeeklyReview(pending),
      fireImmediately: true,
    );
    ref.listenManual<bool>(
      pendingExperimentProvider,
      (bool? _, bool pending) => _showExperiment(pending),
      fireImmediately: true,
    );
    ref.listenManual<DateTime?>(
      pendingDayNoteProvider,
      (DateTime? _, DateTime? day) => _openDayNote(day),
      fireImmediately: true,
    );
    ref.listenManual<DateTime?>(
      pendingShowDayProvider,
      (DateTime? _, DateTime? day) => _showDay(day),
      fireImmediately: true,
    );
    ref.listenManual<SiriQuestion?>(
      siriQuestionReadyProvider,
      (SiriQuestion? _, SiriQuestion? question) => _openSiriQuestion(question),
      fireImmediately: true,
    );
    ref.listenManual<EntryPrompt?>(
      entryPromptReadyProvider,
      (EntryPrompt? _, EntryPrompt? prompt) => _openEntryPrompt(prompt),
      fireImmediately: true,
    );
    ref.listenManual<({NudgeAction action, String urgeID})?>(
      pendingUrgeAnswerProvider,
      (_, _) => _answerPendingUrge(),
      fireImmediately: true,
    );
    ref.listenManual<PendingCheckIn?>(
      pendingCheckInProvider,
      (_, _) => _answerPendingCheckIn(),
      fireImmediately: true,
    );
    ref.listenManual<MoodPromptRequest?>(
      pendingMoodPromptProvider,
      (_, _) => _openMoodPrompt(),
      fireImmediately: true,
    );
    // The answer waits for the journal key, which may load after the tap.
    ref.listenManual(sealerProvider, (_, _) {
      _answerPendingUrge();
      _answerPendingCheckIn();
      _openMoodPrompt();
      _sweepMoodPrompts();
    });
    _resumed = AppLifecycleListener(onResume: _sweepMoodPrompts);
    _sweepMoodPrompts();
    ref.listenManual<int?>(
      guestDaysLeftProvider,
      (int? _, int? days) => _warnGuest(days),
      fireImmediately: true,
    );
  }

  // After the frame: it may fire from initState, where no provider may change.
  void _warnGuest(int? days) {
    if (days == null || days > GuestExpiry.sheetDays) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final DateTime today = ref.read(todayProvider);
      if (ref.read(guestSheetShownProvider) == today) {
        return;
      }
      ref.read(guestSheetShownProvider.notifier).shownOn(today);
      unawaited(showGuestExpirySheet(context, days));
    });
  }

  @override
  void dispose() {
    _resumed.dispose();
    _logTarget.remove(_log);
    _logTarget.removeUrge(_urge);
    _logTarget.removeHold(_record);
    _position.dispose();
    _sheet.dispose();
    _scroll.dispose();
    _stripFocus.dispose();
    super.dispose();
  }

  void _selectDay(DateTime day) {
    final DateTime today = ref.read(todayProvider);
    final DateTime? pinned = day.isBefore(today) ? day : null;
    setState(() {
      pinnedDay = pinned;
    });
    PageStorage.maybeOf(
      context,
    )?.writeState(context, pinned, identifier: _storageID);
  }

  // From the day shown now, not the one last built, so keys pressed within a
  // frame each count.
  void _stepDay(int days) {
    final DateTime today = ref.read(todayProvider);
    final DateTime shown = pinnedDay ?? today;
    _selectDay(addDays(shown.isAfter(today) ? today : shown, days));
  }

  bool get _shown => ref.read(trainPlaceProvider) == TrainPlace.today;

  // Back to Today, with every page over it closed: where a notice's tap lands
  // before it opens what it is about.
  void _toToday() => showPlace(Navigator.of(context), ref, TrainPlace.today);

  // A log is always now, so a past day gives way to today to show it. [from]
  // is where its bead leaves from; with the dial out of sight it has nowhere
  // to fly to.
  void _log(Vice vice, {Offset? from}) {
    if (pinnedDay != null) {
      _selectDay(ref.read(todayProvider));
    }
    logOne(ref, context, vice, from: _shown && _trends == null ? from : null);
  }

  double? _stripTop() {
    final RenderObject? strip = _stripKey.currentContext?.findRenderObject();
    final RenderObject? area = _sheetArea.currentContext?.findRenderObject();
    if (strip is! RenderBox || area is! RenderBox) return null;
    final double top = strip.localToGlobal(Offset.zero, ancestor: area).dy;
    return (1 - top / area.size.height).clamp(0.05, 0.9);
  }

  void _openTrends({bool pulled = false}) {
    if (_trends != null) return;
    setState(() {
      _risen = false;
      _trends = (
        from: _stripTop() ?? 0.2,
        pulled: pulled,
        keys: _stripFocus.hasFocus,
      );
    });
  }

  // The sheet is back where the strip is: the strip takes over.
  void _onSheet() {
    final ({double from, bool pulled, bool keys})? trends = _trends;
    if (trends == null) return;
    final double p = TrendsSheet.openness(_sheet, trends.from);
    if (p > 0.01) {
      _risen = true;
    } else if (_risen && p <= 0.0005) {
      final bool keys =
          FocusManager.instance.highlightMode == FocusHighlightMode.traditional;
      setState(() => _trends = null);
      if (keys) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _stripFocus.requestFocus();
        });
      }
    }
  }

  void _pullTrends(double dy) {
    if (_trends == null) {
      // On a page too short to scroll the strip gets every drag.
      if (dy < 0) _openTrends(pulled: true);
      return;
    }
    final double? height = _sheetArea.currentContext?.size?.height;
    if (_sheet.isAttached && height != null && height > 0) {
      _sheet.jumpTo((_sheet.size - dy / height).clamp(_trends!.from, 1.0));
    }
  }

  void _pulledTrends(double velocity) {
    final ({double from, bool pulled, bool keys})? trends = _trends;
    if (trends == null || !_sheet.isAttached) return;
    final bool open = velocity.abs() > 300
        ? velocity < 0
        : TrendsSheet.openness(_sheet, trends.from) > 0.2;
    if (!open && !_risen) {
      setState(() => _trends = null);
      return;
    }
    unawaited(TrendsSheet.moveTo(context, _sheet, open ? 1 : trends.from));
  }

  // An urge is noted now, so a past day gives way to today, as a log does.
  void _urge(Vice vice) {
    if (pinnedDay != null) {
      _selectDay(ref.read(todayProvider));
    }
    unawaited(UrgeSheet.show(context, vice));
  }

  // A check-in's answer, or a tap on it. Waits, still pending, until the
  // journal key has loaded, since the answer reseals the urge. After the
  // frame, as it may fire from initState.
  void _answerPendingUrge() {
    if (ref.read(pendingUrgeAnswerProvider) == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final ({NudgeAction action, String urgeID})? pending = ref.read(
        pendingUrgeAnswerProvider,
      );
      final String? uid = ref.read(userProvider).value?.uid;
      if (!mounted || pending == null || uid == null) {
        return;
      }
      final writes = ref.read(trackerWritesProvider);
      if (!writes.canCreate) {
        return;
      }
      ref.read(pendingUrgeAnswerProvider.notifier).clear();
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
      final Urge? urge = await writes.readUrge(pending.urgeID, ownerID: uid);
      final Vice? vice = urge == null
          ? null
          : (ref.read(viceListProvider).value ?? const <Vice>[])
                .where((Vice v) => v.id == urge.viceID)
                .firstOrNull;
      if (!mounted) {
        return;
      }
      if (urge == null || vice == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('That urge is no longer here')),
        );
        return;
      }
      _toToday();
      final UrgeOutcome? outcome = switch (pending.action) {
        NudgeAction.urgePassed => UrgeOutcome.passed,
        NudgeAction.urgeStillThere => UrgeOutcome.stillThere,
        NudgeAction.urgeHadOne => UrgeOutcome.hadOne,
        _ => null,
      };
      if (outcome == null) {
        unawaited(UrgeSheet.show(context, vice, urge: urge));
        return;
      }
      unawaited(
        answerUrge(
          ref,
          messenger,
          urge,
          outcome,
          viceName: vice.name,
          alwaysUse24HourFormat: h24,
        ),
      );
      if (outcome == UrgeOutcome.hadOne) {
        _record(vice);
      }
    });
  }

  // A random check-in's answer, or a tap on it. Waits, still pending, for
  // sign-in and the journal key; the answer keeps the time the press came.
  // After the frame, as it may fire from initState.
  void _answerPendingCheckIn() {
    if (ref.read(pendingCheckInProvider) == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final PendingCheckIn? pending = ref.read(pendingCheckInProvider);
      if (!mounted ||
          pending == null ||
          ref.read(userProvider).value == null ||
          !ref.read(trackerWritesProvider).canCreate) {
        return;
      }
      ref.read(pendingCheckInProvider.notifier).clear();
      final int? strength = pending.strength;
      if (strength == null) {
        if (ref.read(pendingCheckInProvider.notifier).answered(pending.id)) {
          return;
        }
        _toToday();
        unawaited(
          CheckInSheet.show(
            context,
            checkInID: pending.id,
            promptedAt: pending.promptedAt,
          ),
        );
        return;
      }
      unawaited(
        answerCheckIn(
          ref,
          ScaffoldMessenger.of(context),
          checkInID: pending.id,
          promptedAt: pending.promptedAt,
          answeredAt: pending.heardAt,
          strength: strength,
          via: CheckInVia.notification,
        ),
      );
    });
  }

  // A prompted wheel, after a check-in's answer or a habit log. Waits, still
  // pending, for sign-in and the journal key. Its prompt closes with the
  // wheel, and its silence is written if nothing was logged.
  void _openMoodPrompt() {
    if (ref.read(pendingMoodPromptProvider) == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        openPendingMoodPrompt(
          context,
          ProviderScope.containerOf(context, listen: false),
        ),
      );
    });
  }

  // Unanswered prompts past answering, written once the key is here: at
  // open, when the key loads, on each return to the app.
  void _sweepMoodPrompts() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(
          sweepMoodPrompts(ProviderScope.containerOf(context, listen: false)),
        );
      }
    });
  }

  void _record(Vice? vice) {
    RecordNewActivityDialog.show(context, initialViceID: vice?.id);
  }

  // The notification's "Log something": back to Today, then the Log, as if
  // the Log button were held. After the frame, as it may fire from initState.
  void _openNudgeLog(bool pending) {
    if (!pending) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !ref.read(pendingNudgeLogProvider)) {
        return;
      }
      ref.read(pendingNudgeLogProvider.notifier).clear();
      _toToday();
      _record(null);
    });
  }

  // The weekly review notification's tap: back to Today, then the review.
  void _openWeeklyReview(bool pending) {
    if (!pending) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !ref.read(pendingWeeklyReviewProvider)) {
        return;
      }
      ref.read(pendingWeeklyReviewProvider.notifier).clear();
      _toToday();
      Navigator.of(context).pushNamed(WeeklyReviewPage.route);
    });
  }

  // An experiment notification's tap: back to Today on today, where the
  // strip shows the day's plan.
  void _showExperiment(bool pending) {
    if (!pending) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !ref.read(pendingExperimentProvider)) {
        return;
      }
      ref.read(pendingExperimentProvider.notifier).clear();
      _toToday();
      _selectDay(ref.read(todayProvider));
    });
  }

  // Another page's "Open … in Today": back to Today on that day (today for a
  // day still to come).
  void _showDay(DateTime? day) {
    if (day == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final DateTime? pending = ref.read(pendingShowDayProvider);
      if (!mounted || pending == null) {
        return;
      }
      ref.read(pendingShowDayProvider.notifier).clear();
      _toToday();
      final DateTime today = ref.read(todayProvider);
      _selectDay(pending.isAfter(today) ? today : startOfDay(pending));
    });
  }

  // A heavy-day notification's tap: back to Today, then that day's note.
  void _openDayNote(DateTime? day) {
    if (day == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final DateTime? pending = ref.read(pendingDayNoteProvider);
      if (!mounted || pending == null) {
        return;
      }
      ref.read(pendingDayNoteProvider.notifier).clear();
      _toToday();
      Navigator.of(context).pushNamed(dayNoteRoute(pending));
    });
  }

  // A widget's or the menu bar's "What was going on?": back to Today, then
  // the picker on that entry.
  void _openEntryPrompt(EntryPrompt? prompt) {
    if (prompt == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(entryPromptReadyProvider) != prompt) {
        return;
      }
      ref.read(pendingEntryPromptProvider.notifier).clear();
      _toToday();
      unawaited(openEntryPrompt(context, ref, prompt));
    });
  }

  // A question from Siri: Ask, or the place that says why it cannot be
  // asked.
  void _openSiriQuestion(SiriQuestion? question) {
    if (question == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ref.read(siriQuestionReadyProvider) != question) return;
      openSiriQuestion(
        Navigator.of(context),
        ScaffoldMessenger.of(context),
        ref,
        question,
      );
    });
  }

  void _openEntry(DialEntry entry) {
    Navigator.of(
      context,
    ).pushNamed('/vices/${entry.vice.id}/activities/${entry.id}');
  }

  @override
  Widget build(BuildContext context) {
    final DateTime today = ref.watch(todayProvider);
    final DateTime selected = pinnedDay ?? today;
    final DateTime day = selected.isAfter(today) ? today : selected;

    final AsyncValue<List<Vice>> vicesValue = ref.watch(
      unarchivedViceListProvider,
    );
    final List<Vice>? allVices = ref.watch(viceListProvider).value;
    final AsyncValue<List<ViceActivity>> activitiesValue = ref.watch(
      viceActivityDayProvider(day),
    );
    final List<Vice>? listed = vicesValue.value;

    // The tallies have nothing to show and the dial no bead to come; the
    // day's food and training are still there.
    final bool noHabits =
        !vicesValue.hasError && listed != null && listed.isEmpty;
    final Object? error =
        vicesValue.error ?? (noHabits ? null : activitiesValue.error);

    final FoodDay? food = ref.watch(foodDayProvider(day));
    final EventBook book = ref.watch(eventBookProvider);
    final Map<String, HabitMark> marks = habitMarks(
      allVices ?? listed ?? const <Vice>[],
    );
    HabitMark markOf(Vice vice) => marks[vice.id] ?? const HabitMark(0);
    final List<Vice>? vices = listed == null ? null : tallyOrder(listed, marks);
    final List<ViceActivity>? activities = activitiesValue.value;
    // Archived habits' entries stay off Today, as do those of a habit gone.
    final List<DialEntry>? entries = noHabits
        ? const <DialEntry>[]
        : vices == null || activities == null
        ? null
        : dialEntries(
            vices,
            activities,
            markOf,
            eventOf: (String entry) => switch (book[entry]) {
              null => null,
              final EntryFood f => '${f.meal.id}:${f.index}',
            },
          );
    final Map<String, num> totals = dayTotals(
      vices ?? const <Vice>[],
      entries ?? const <DialEntry>[],
    );
    // Only a week line costs a query: the 7 days ending on the shown day.
    final bool weekLines =
        vices?.any((Vice v) => v.line?.period == LinePeriod.week) ?? false;
    final List<ViceActivity>? week = weekLines
        ? ref.watch(viceActivityWeekProvider(day)).value
        : null;
    final Map<String, num>? weekTotals = week == null ? null : <String, num>{};
    for (final ViceActivity a in week ?? const <ViceActivity>[]) {
      weekTotals![a.viceID] = (weekTotals[a.viceID] ?? 0) + a.measure;
    }
    final bool offline = ref.watch(offlineProvider).value ?? false;
    final int? guestDaysLeft = ref.watch(guestDaysLeftProvider);
    final Widget? guestBanner =
        guestDaysLeft == null || guestDaysLeft > GuestExpiry.bannerDays
        ? null
        : Padding(
            padding: const EdgeInsets.only(bottom: DialSpace.xs),
            child: GuestExpiryBanner(daysLeft: guestDaysLeft),
          );
    final Map<String, double> storedTypicals = ref.watch(
      storedTypicalsProvider,
    );
    final String? summary = entries == null
        ? null
        : DayDial.summary(
            day,
            today,
            vices!,
            <num>[for (final Vice v in vices) totals[v.id]!],
            <DateTime>[for (final DialEntry e in entries) e.at],
            alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
          );
    final bool h24 = MediaQuery.alwaysUse24HourFormatOf(context);
    final List<HabitLoad>? loads = ref.watch(bodyLoadTodayProvider);
    final TrainHome? training = ref.watch(trainHomeProvider).value;
    final TrainActions act = TrainActions(ref, context);
    final List<RimMark> rim = <RimMark>[
      if (training != null)
        ...sessionMarks(
          sessionsOn(training, day),
          alwaysUse24HourFormat: h24,
          onTap: (DaySession s) => openDaySession(act, s, today),
        ),
      // Until the beads are there, every meal would seem to have none.
      if (food != null && entries != null)
        ...mealMarks(
          food,
          beads: <String>{for (final DialEntry e in entries) e.id},
          alwaysUse24HourFormat: h24,
          onTap: (LoggedMeal m) => m.editable
              ? unawaited(changeMealFood(context, m))
              : FoodPage.open(context, ref, day: day),
        ),
      ...moodRimMarks(
        moodsShownOn(ref, day),
        day,
        colors: MoodColors.of(context),
        alwaysUse24HourFormat: h24,
        onTap: (Mood m) => MoodLogSheet.show(context, m),
      ),
    ];
    final String? spoken = summary == null
        ? null
        : <String>[summary, ?DayDial.marksSummary(rim)].join(' ');
    final DialColors colors = DialColors.of(context);
    // A running experiment: its strip on the days it covers and the day
    // before it starts, and the evening shaded on its "none" days.
    final ExperimentPlan? plan = ref.watch(experimentProvider).value?.active;
    final Vice? planVice = plan == null
        ? null
        : <Vice>[
            ...?allVices,
          ].where((Vice v) => v.id == plan.habitId).firstOrNull;
    final String? planHabit = planVice?.name;
    final bool planShown =
        plan != null &&
        planHabit != null &&
        (plan.indexOf(day) != null ||
            (day == today && plan.start.isAfter(today)));
    final Widget? experimentStrip = planShown
        ? ExperimentStrip(
            plan: plan,
            habit: planHabit,
            day: day,
            locale: formatLocale,
            units: planVice!.units,
            onTap: () => Navigator.of(context).push(
              ExperimentPage.route(
                ExperimentPage.running(
                  running: plan,
                  habit: planHabit,
                  units: planVice.units,
                ),
              ),
            ),
          )
        : null;
    // A night out: offered from each tile on an iPhone, where the status is
    // known (iOS says whether it can run), and shown above the dial while it
    // runs.
    final NightOutStatus? nightOut = ref.watch(nightOutProvider);
    final Night? night = nightOut?.night;
    final Vice? nightVice = night == null
        ? null
        : <Vice>[
            ...?allVices,
          ].where((Vice v) => v.id == night.viceID).firstOrNull;
    List<TileAction> tileActions(Vice vice) => <TileAction>[
      TileAction(label: TallyRow.urgeAction, onSelected: () => _urge(vice)),
      if (nightOut != null && !vice.locked)
        TileAction(
          label: startNightLabel,
          unavailable: nightUnavailableReason(nightOut),
          onSelected: () =>
              showStartNightSheet(context, vice: vice, mark: markOf(vice)),
        ),
    ];
    // A cut-off past midnight falls on the day after; "less" has no hour.
    final int? shadeFrom =
        planShown &&
            plan.noneOn(day) == true &&
            plan.kind != ExperimentKind.less &&
            plan.fromMinutes < Duration.minutesPerDay
        ? plan.fromMinutes
        : null;

    // Between the header and the Trends strip, in either layout.
    List<Widget> content(double side) => <Widget>[
      ?guestBanner,
      const RecoveryKeyCard(),
      const BackupOfferCard(),
      ?experimentStrip,
      if (night != null && nightVice != null && day == today)
        NightStrip(night: night, vice: nightVice, mark: markOf(nightVice)),
      if (error != null)
        InfoBox(
          message: loadErrorMessage('this day', error),
          isError: true,
          onRetry: () {
            ref.invalidate(viceListForUserProvider, asReload: true);
            ref.invalidate(viceActivityDayForUserProvider, asReload: true);
          },
        )
      else ...<Widget>[
        // The dial's geometry is drawn for its 320 pt size, so a larger dial
        // is that one scaled; a smaller one lays itself out, which keeps its
        // tap targets whole.
        // The line below takes the strip under its lowest numeral.
        Align(
          alignment: Alignment.topCenter,
          heightFactor: 1 - DayLine.overlap / side,
          child: SizedBox.square(
            dimension: side,
            child: FittedBox(
              child: SizedBox.square(
                dimension: min(side, DialFace.side),
                child: DayDial(
                  day: day,
                  today: today,
                  entries: entries,
                  marks: rim,
                  habitless: noHabits,
                  semanticsLabel: spoken,
                  offline: offline,
                  storedTypicals: storedTypicals,
                  onBeadTap: _openEntry,
                  shadeFromMinute: shadeFrom,
                  onSwipe: (int days) => _selectDay(addDays(day, days)),
                  underlay: day == today && loads != null && loads.isNotEmpty
                      ? BodyLoadBand(
                          loads: loads,
                          today: today,
                          layout: ref.watch(bandLayoutProvider),
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
        if (offline && !noHabits && entries != null && entries.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: DialSpace.xs),
            child: Text(
              ClearDay.offlineBody,
              textAlign: TextAlign.center,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: colors.clearInk),
            ),
          ),
        DayLine(day: day),
        if (day == today) const BodyLoadLines(),
        MoodDayLine(day: day),
        PendingDayNote(selectedDate: day),
        if (day == today) const LastNightLine(),
        const SizedBox(height: 3),
        if (noHabits)
          const _AddHabit()
        else if (vices == null)
          const Padding(
            padding: EdgeInsets.all(DialSpace.m),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          TallyGrid(
            children: <Widget>[
              for (final Vice vice in vices)
                TallyRow(
                  key: ValueKey<String>('tally-${vice.id}'),
                  vice: vice,
                  mark: markOf(vice),
                  total: entries == null ? null : totals[vice.id],
                  day: day,
                  onTap: () => Navigator.of(
                    context,
                  ).pushNamed('/vices/${vice.id}/activities'),
                  actions: tileActions(vice),
                  lineTotal: switch (vice.line?.period) {
                    null => null,
                    LinePeriod.day => entries == null ? null : totals[vice.id],
                    LinePeriod.week =>
                      weekTotals == null ? null : weekTotals[vice.id] ?? 0,
                  },
                ),
            ],
          ),
      ],
      DayNoteLine(day: day),
      const SizedBox(height: DialSpace.xs),
      if (day == today) const TonightCard(),
      TodaySession(day: day, today: today),
    ];

    final Widget picker = DayPicker(
      day: day,
      today: today,
      onSelect: _selectDay,
      habits: vices ?? const <Vice>[],
      marks: marks,
    );

    // Left and Right step through days: anywhere in the split view but the
    // chart, which takes them for its cursor, and on Today alone under the
    // sheet. Nothing has focus at launch, so Today takes it.
    final int back = Directionality.of(context) == TextDirection.rtl ? 1 : -1;
    Widget dayKeys(Widget child) => CallbackShortcuts(
      bindings: <ShortcutActivator, VoidCallback>{
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
            _stepDay(back),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
            _stepDay(-back),
      },
      child: Focus(
        focusNode: widget.focusNode,
        autofocus: true,
        skipTraversal: true,
        debugLabel: 'Today',
        child: child,
      ),
    );

    // A wide window has the menu in its rail.
    final bool rail = trainIsWide(context);
    final double top = MediaQuery.paddingOf(context).top;
    final Size window = MediaQuery.sizeOf(context);
    Widget header(double gutter) => Padding(
      padding: EdgeInsets.only(top: top),
      child: rail
          ? Padding(
              padding: EdgeInsets.fromLTRB(gutter, 20, gutter, 0),
              child: picker,
            )
          : TodayHeader(picker: picker),
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool split =
            rail && constraints.maxWidth >= ViceTracker.splitWidth;
        final double bottom = MediaQuery.paddingOf(context).bottom;

        if (split) {
          _trends = null;
          final double column = ViceTracker.splitColumnWidth(
            constraints.maxWidth,
          );
          const double gutter = 22;
          return dayKeys(
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(
                  width: column,
                  child: Column(
                    children: <Widget>[
                      header(gutter),
                      const OfflineBanner(),
                      Expanded(
                        child: SingleChildScrollView(
                          padding: EdgeInsets.fromLTRB(
                            gutter,
                            6,
                            gutter,
                            DialSpace.m + bottom,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: content(
                              min(
                                column - 2 * gutter,
                                (window.height * 0.46).clamp(
                                  DialSize.dialDiameter,
                                  ViceTracker.splitDialMax,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: allVices == null || allVices.isEmpty
                      ? const SizedBox.shrink()
                      : TrendsSheet.pane(
                          habits: trendsOrder(allVices, marks),
                          marks: marks,
                          onOpenDay: _selectDay,
                        ),
                ),
              ],
            ),
          );
        }

        final double width = min(constraints.maxWidth, ViceTracker.columnMax);
        final ({double from, bool pulled, bool keys})? trends = _trends;
        return Stack(
          children: <Widget>[
            Positioned.fill(
              // Covered by the open sheet, Today takes no keyboard focus and
              // is not read out.
              child: ExcludeFocus(
                excluding: trends != null,
                child: ExcludeSemantics(
                  excluding: trends != null,
                  child: dayKeys(
                    Center(
                      child: SizedBox(
                        width: width,
                        child: Column(
                          children: <Widget>[
                            header(DialSpace.m + 2),
                            const OfflineBanner(),
                            Expanded(
                              child: SingleChildScrollView(
                                controller: _scroll,
                                padding: EdgeInsets.fromLTRB(
                                  DialSpace.m,
                                  2,
                                  DialSpace.m,
                                  DialSpace.m + bottom,
                                ),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: <Widget>[
                                    ...content(
                                      ViceTracker.dialSide(
                                        width,
                                        window.height,
                                      ),
                                    ),
                                    if (allVices != null &&
                                        allVices.isNotEmpty) ...<Widget>[
                                      const SizedBox(height: 14),
                                      TrendsStrip(
                                        key: _stripKey,
                                        habits: trendsOrder(allVices, marks),
                                        marks: marks,
                                        focusNode: _stripFocus,
                                        onOpen: _openTrends,
                                        atEnd: () =>
                                            !_scroll.hasClients ||
                                            _scroll.position.extentAfter < 1,
                                        onPull: _pullTrends,
                                        onPulled: _pulledTrends,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (trends != null)
              ListenableBuilder(
                listenable: _position,
                builder: (BuildContext context, Widget? child) {
                  final double p = TrendsSheet.openness(_sheet, trends.from);
                  return Positioned.fill(
                    child: ExcludeSemantics(
                      child: GestureDetector(
                        onTap: () => unawaited(
                          TrendsSheet.moveTo(context, _sheet, trends.from),
                        ),
                        child: ColoredBox(
                          color: colors.scrim.withValues(
                            alpha: colors.scrim.a * p,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            Positioned(
              key: _sheetArea,
              left: 0,
              right: 0,
              top: top,
              bottom: 0,
              child: trends == null || allVices == null || allVices.isEmpty
                  ? const IgnorePointer(child: SizedBox.expand())
                  : TrendsSheet(
                      controller: _sheet,
                      minSize: trends.from,
                      rises: !trends.pulled,
                      focusClose: trends.keys,
                      habits: trendsOrder(allVices, marks),
                      marks: marks,
                    ),
            ),
          ],
        );
      },
    );
  }
}

// In the tallies' place before there is a habit.
class _AddHabit extends StatelessWidget {
  const _AddHabit();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final DialColors colors = DialColors.of(context);
    void add() => Navigator.of(context).pushNamed('/vices/add');
    return Semantics(
      button: true,
      label: '${ViceTracker.noHabits}. ${ViceTracker.addHabit}',
      excludeSemantics: true,
      onTap: add,
      child: Material(
        color: scheme.surface.withValues(alpha: 0),
        shape: RoundedRectangleBorder(
          borderRadius: skinRadius(context, DialRadius.tile),
          side: BorderSide(color: colors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: add,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 12, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        ViceTracker.noHabits,
                        style: DialTypeScale.bodyS.copyWith(
                          color: colors.muted,
                        ),
                      ),
                      Text(
                        ViceTracker.addHabit,
                        style: DialTypeScale.label.copyWith(
                          color: scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                StrokeIcon(DialGlyph.plus, size: 20, color: scheme.onSurface),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// Trends lists the habits in use first, then the archived ones, each oldest
// first, so the default (the first) is never archived while one is in use.
List<Vice> trendsOrder(List<Vice> vices, Map<String, HabitMark> marks) {
  int order(Vice a, Vice b) => (marks[a.id]?.creationIndex ?? 0).compareTo(
    marks[b.id]?.creationIndex ?? 0,
  );
  return <Vice>[
    ...vices.where((Vice v) => !v.archived).toList()..sort(order),
    ...vices.where((Vice v) => v.archived).toList()..sort(order),
  ];
}
