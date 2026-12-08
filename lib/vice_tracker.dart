import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/ask/ask_from_siri.dart';
import 'package:tracker/say_it/entry_reader.dart';
import 'package:tracker/say_it/entry_words_page.dart';
import 'package:tracker/backup/backup_page.dart';
import 'package:tracker/providers/show_day_provider.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/experiment_page.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/widgets/experiment_widgets.dart';
import 'package:tracker/account/guest_expiry.dart';
import 'package:tracker/journal_key/recovery_key_screens.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/data/day.dart';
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
import 'package:tracker/widgets/log_fan.dart';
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

// Today: the day as a 24-hour dial, a tally for each habit with a + that logs
// one now, the Trends sheet peeking below them, and the Log button and its fan
// docked on the sheet's edge.
class ViceTracker extends ConsumerStatefulWidget {
  const ViceTracker({super.key});

  static const String noHabits =
      'No habits yet. Add one from Habits in the menu.';

  // From this width Today and Trends sit side by side, Trends as a pane.
  static const double splitWidth = 900;

  // Room below a snackbar for the Log button: on the sheet's peek, or at the
  // foot of Today's column in the split view.
  static double logClearance(BuildContext context, {bool split = false}) =>
      split
      ? _splitLogInset(context) + DialSize.logButton + DialSpace.xs
      : TrendsSheet.peekHeight(context) +
            DialSize.logButton / 2 +
            6 +
            DialSpace.xs;

  static double _splitLogInset(BuildContext context) =>
      max(DialSpace.m, MediaQuery.paddingOf(context).bottom);

  // Today's column in the split view: 504 at the 1200 pt default window.
  static double splitColumnWidth(double width) =>
      (width * 0.42).clamp(400.0, splitColumnMax);
  static const double splitColumnMax = 720;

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

  late final TodayLogTarget _logTarget = ref.read(todayLogTargetProvider);

  @override
  void initState() {
    super.initState();
    _logTarget.add(_logNow);
    _logTarget.addUrge(_urge);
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
    // The answer waits for the journal key, which may load after the tap.
    ref.listenManual(sealerProvider, (_, _) {
      _answerPendingUrge();
      _answerPendingCheckIn();
    });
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
    _logTarget.remove(_logNow);
    _logTarget.removeUrge(_urge);
    _position.dispose();
    _sheet.dispose();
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

  // A log is always now, so a past day gives way to today to show it.
  void _log(Vice vice, Offset? from) {
    if (pinnedDay != null) {
      _selectDay(ref.read(todayProvider));
    }
    logOne(ref, context, vice, from: from);
  }

  // From a key or the menu bar, which have no bead to fly in.
  void _logNow(Vice vice) => _log(vice, null);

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
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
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
        Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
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
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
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
      Navigator.of(context)
        ..popUntil((Route<dynamic> r) => r.isFirst)
        ..pushNamed(WeeklyReviewPage.route);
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
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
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
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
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
      Navigator.of(context)
        ..popUntil((Route<dynamic> r) => r.isFirst)
        ..pushNamed(dayNoteRoute(pending));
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
      Navigator.of(context).popUntil((Route<dynamic> r) => r.isFirst);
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

    // With no habits there is nothing to draw, whatever the day's query did;
    // archived ones still open in Trends.
    final bool noHabits =
        !vicesValue.hasError && listed != null && listed.isEmpty;
    if (noHabits && (allVices == null || allVices.isEmpty)) {
      return const InfoBox(message: ViceTracker.noHabits);
    }

    if (vicesValue.error ?? activitiesValue.error case final Object error) {
      return InfoBox(
        message: loadErrorMessage('this day', error),
        isError: true,
        onRetry: () {
          ref.invalidate(viceListForUserProvider, asReload: true);
          ref.invalidate(viceActivityDayForUserProvider, asReload: true);
        },
      );
    }

    final Map<String, HabitMark> marks = habitMarks(
      allVices ?? listed ?? const <Vice>[],
    );
    HabitMark markOf(Vice vice) => marks[vice.id] ?? const HabitMark(0);
    final List<Vice>? vices = listed == null ? null : tallyOrder(listed, marks);
    final List<ViceActivity>? activities = activitiesValue.value;
    // Archived habits' entries stay off Today, as do those of a habit gone.
    final List<DialEntry>? entries = vices == null || activities == null
        ? null
        : dialEntries(vices, activities, markOf);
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
    final DialColors colors = DialColors.of(context);
    // A running experiment: its strip on the days it covers and the day
    // before it starts, and the evening shaded on its "none" days.
    final ExperimentPlan? plan = ref.watch(experimentProvider).value?.active;
    final String? planHabit = plan == null
        ? null
        : <Vice>[
            ...?allVices,
          ].where((Vice v) => v.id == plan.habitId).firstOrNull?.name;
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
            onTap: () => Navigator.of(context).push(
              ExperimentPage.route(
                ExperimentPage.running(running: plan, habit: planHabit),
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
      TileAction(label: TallyRow.amountAction, onSelected: () => _record(vice)),
      TileAction(label: TallyRow.urgeAction, onSelected: () => _urge(vice)),
      if (nightOut != null && !vice.locked)
        TileAction(
          label: startNightLabel,
          unavailable: nightUnavailableReason(nightOut),
          onSelected: () =>
              showStartNightSheet(context, vice: vice, mark: markOf(vice)),
        ),
    ];
    final int? shadeFrom = planShown && plan.noneOn(day) == true
        ? plan.fromHour * 60
        : null;

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool split = constraints.maxWidth >= ViceTracker.splitWidth;
        final double column = split
            ? ViceTracker.splitColumnWidth(constraints.maxWidth)
            : constraints.maxWidth;
        // A phone on its side keeps the notch's side of Today clear.
        final double notch = split ? MediaQuery.paddingOf(context).left : 0;
        final double width = min(
          column - notch,
          split ? ViceTracker.splitColumnMax : 600.0,
        );
        final double side = min(
          split
              ? (constraints.maxHeight * 0.44).clamp(
                  DialSize.dialDiameter,
                  ViceTracker.splitDialMax,
                )
              : DialSize.dialDiameter,
          width - 2 * DialSpace.gutter,
        );

        final double height = constraints.maxHeight;
        final double peek = TrendsSheet.peekHeight(context);
        final double minSize = min(0.5, peek / height);
        final double logInset = ViceTracker._splitLogInset(context);
        final Widget? logButton = vices == null || vices.isEmpty
            ? null
            : LogButton(
                habits: <FanHabit>[
                  for (final Vice vice in vices)
                    (vice: vice, mark: markOf(vice)),
                ],
                onLog: _log,
                onRecord: _record,
                onSay: ref.watch(entryReaderProvider(EntryMode.now)) == null
                    ? null
                    : () => Navigator.of(
                        context,
                      ).pushNamed(EntryWordsPage.sayRoute),
              );

        // In the split view the Log button sits under the last tally, and at
        // the column's foot once the tallies run past it.
        Widget dockLog(Widget list) => !split || logButton == null
            ? list
            : Column(
                children: <Widget>[
                  Flexible(child: list),
                  Padding(
                    padding: EdgeInsets.only(
                      top: DialSpace.l,
                      bottom: logInset,
                    ),
                    child: logButton,
                  ),
                ],
              );

        final Widget page = noHabits
            ? Padding(
                padding: const EdgeInsets.all(DialSpace.m),
                child: Column(
                  children: <Widget>[
                    ?guestBanner,
                    const Expanded(
                      child: InfoBox(message: ViceTracker.noHabits),
                    ),
                  ],
                ),
              )
            : Center(
                child: SizedBox(
                  width: width,
                  child: dockLog(
                    ListView(
                      // Under a docked Log button the list ends at its height.
                      shrinkWrap: split && logButton != null,
                      // The mock-up's spacing: 6 above the day row and the
                      // dial, 10 above the tallies.
                      padding: EdgeInsets.fromLTRB(
                        DialSpace.m,
                        6,
                        DialSpace.m,
                        split ? 0 : DialSize.logButton / 2 + 6 + DialSpace.m,
                      ),
                      children: <Widget>[
                        ?guestBanner,
                        const RecoveryKeyCard(),
                        const BackupOfferCard(),
                        // The arrows' 40 pt circles sit 20 from the edges, their
                        // 44 pt targets 18.
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: DayPicker(
                            day: day,
                            today: today,
                            onSelect: _selectDay,
                            habits: vices ?? const <Vice>[],
                            marks: marks,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ?experimentStrip,
                        if (night != null && nightVice != null && day == today)
                          NightStrip(
                            night: night,
                            vice: nightVice,
                            mark: markOf(nightVice),
                          ),
                        // The dial's geometry is drawn for its 320 pt size, so
                        // a larger dial is that one scaled.
                        Center(
                          child: SizedBox.square(
                            dimension: side,
                            child: FittedBox(
                              child: SizedBox.square(
                                dimension: min(side, DialSize.dialDiameter),
                                child: DayDial(
                                  day: day,
                                  today: today,
                                  entries: entries,
                                  semanticsLabel: summary,
                                  offline: offline,
                                  storedTypicals: storedTypicals,
                                  onBeadTap: _openEntry,
                                  shadeFromMinute: shadeFrom,
                                  onSwipe: (int days) =>
                                      _selectDay(addDays(day, days)),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (offline && entries != null && entries.isEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: DialSpace.xs),
                            child: Text(
                              ClearDay.offlineBody,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.clearInk),
                            ),
                          ),
                        PendingDayNote(selectedDate: day),
                        if (day == today) const LastNightLine(),
                        const SizedBox(height: 10),
                        if (vices == null)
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
                                  total: entries == null
                                      ? null
                                      : totals[vice.id],
                                  day: day,
                                  onLog: (Offset from) => _log(vice, from),
                                  actions: tileActions(vice),
                                  lineTotal: switch (vice.line?.period) {
                                    null => null,
                                    LinePeriod.day =>
                                      entries == null ? null : totals[vice.id],
                                    LinePeriod.week =>
                                      weekTotals == null
                                          ? null
                                          : weekTotals[vice.id] ?? 0,
                                  },
                                ),
                            ],
                          ),
                        DayNoteLine(day: day),
                      ],
                    ),
                  ),
                ),
              );

        // Left and Right step through days: anywhere in the split view but
        // the chart, which takes them for its cursor, and on Today alone
        // under the sheet. Nothing has focus at launch, so Today takes it.
        // Cmd-1 to Cmd-9 log one of the habit in that place; on macOS the Log
        // menu has the same keys, and takes them when focus is elsewhere.
        final int back = Directionality.of(context) == TextDirection.rtl
            ? 1
            : -1;
        Widget dayKeys(Widget child) => CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _stepDay(back),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _stepDay(-back),
            for (final (int i, Vice vice)
                in (vices ?? const <Vice>[]).indexed.take(habitKeyCount))
              habitKey(i): () => _logNow(vice),
            for (final (int i, Vice vice)
                in (vices ?? const <Vice>[]).indexed.take(habitKeyCount))
              urgeKey(i): () => _urge(vice),
          },
          child: Focus(
            autofocus: true,
            skipTraversal: true,
            debugLabel: 'Today',
            child: child,
          ),
        );
        if (split) {
          return dayKeys(
            Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Container(
                  width: column,
                  padding: EdgeInsets.only(left: notch),
                  child: page,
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

        return Stack(
          children: <Widget>[
            // Today ends where the peek starts, so nothing hides under it.
            Positioned(
              left: 0,
              top: 0,
              right: 0,
              bottom: peek,
              // Covered by the open sheet, Today takes no keyboard focus.
              child: ListenableBuilder(
                listenable: _position,
                builder: (BuildContext context, Widget? child) => ExcludeFocus(
                  excluding: TrendsSheet.openness(_sheet, minSize) > 0.9,
                  child: child!,
                ),
                child: dayKeys(page),
              ),
            ),
            ListenableBuilder(
              listenable: _position,
              builder: (BuildContext context, Widget? child) {
                final double p = TrendsSheet.openness(_sheet, minSize);
                if (p <= 0) {
                  return const SizedBox.shrink();
                }
                return Positioned.fill(
                  child: ExcludeSemantics(
                    child: GestureDetector(
                      onTap: () => unawaited(
                        TrendsSheet.moveTo(context, _sheet, minSize),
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
            if (allVices != null && allVices.isNotEmpty)
              ListenableBuilder(
                listenable: _position,
                builder: (BuildContext context, Widget? child) =>
                    BlockSemantics(
                      blocking: TrendsSheet.openness(_sheet, minSize) > 0.9,
                      child: child,
                    ),
                child: TrendsSheet(
                  controller: _sheet,
                  minSize: minSize,
                  habits: trendsOrder(allVices, marks),
                  marks: marks,
                ),
              ),
            if (logButton != null)
              ListenableBuilder(
                listenable: _position,
                builder: (BuildContext context, Widget? child) {
                  final double size = _sheet.isAttached ? _sheet.size : minSize;
                  // The button rides the sheet's edge and shrinks away as it
                  // opens, gone by a quarter of the way.
                  final double shown =
                      (1 - TrendsSheet.openness(_sheet, minSize) * 4).clamp(
                        0.0,
                        1.0,
                      );
                  return Positioned(
                    left: 0,
                    right: 0,
                    top: height * (1 - size) - DialSize.logButton / 2,
                    child: IgnorePointer(
                      ignoring: shown < 0.5,
                      child: ExcludeFocus(
                        excluding: shown < 0.5,
                        child: ExcludeSemantics(
                          excluding: shown < 0.5,
                          child: Opacity(
                            opacity: shown,
                            child: Transform.scale(
                              scale: 0.6 + 0.4 * shown,
                              child: child,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
                child: Center(child: logButton),
              ),
          ],
        );
      },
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
