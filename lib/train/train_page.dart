import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/claude/claude_working.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/train_gate.dart';
import 'package:tracker/train/train_notices.dart';
import 'package:tracker/train/train_setup.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/widgets/coach_card.dart';
import 'package:tracker/train/widgets/gate_cards.dart';
import 'package:tracker/train/widgets/meal_card.dart';
import 'package:tracker/train/widgets/progress_card.dart';
import 'package:tracker/train/widgets/session_blocks.dart';
import 'package:tracker/train/widgets/session_check_in_sheet.dart';
import 'package:tracker/train/widgets/session_hero.dart';
import 'package:tracker/train/widgets/train_words.dart';
import 'package:tracker/train/widgets/week_strip.dart';
import 'package:tracker/widgets/circle_button.dart';
import 'package:tracker/widgets/dial_page.dart' show DialPage;
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// Train: the safety questions and setup before a plan exists; after, today's
/// session, the week, how the last sessions felt and the meal guide.
class TrainPage extends ConsumerStatefulWidget {
  const TrainPage({super.key});

  static const String route = '/train';
  static const String title = 'Train';
  static const String settingsTooltip = 'Plan settings';

  static const String logLabel = 'Log it';
  static const String previewLabel = 'Preview on Watch';
  static const String onWatchLine =
      'This week’s sessions are already in the Workout app on your Watch.';
  static const String previewFailed =
      'That session could not be shown for your Watch.';
  static const String backToToday = 'Back to today';
  static const String alsoToday = 'Also today';

  static const String watchTitle = 'On your Apple Watch';
  static const String watchBody =
      'Train can put each week’s sessions in the Workout app on your Watch, '
      'with their heart-rate targets, so a session is one tap there.';
  static const String watchAllow = 'Allow';
  static const String watchRefused =
      'Penchant is not allowed to add workouts to your Watch. You can allow '
      'it in the Settings app.';

  static const String finishedTitle = 'Finished on your Watch';
  static const String checkTitle = 'How do you feel today?';
  static String checkBody(String session) =>
      'A quick check the day after $session. It decides what comes next.';
  static const String checkAction = 'Answer';
  static const String yesterdaysSession = 'yesterday’s session';

  static const String rescreenTitle = 'Four weeks on';
  static const String pacingTitle = 'Moved to pacing';
  static const String pausedTitle = 'Paused';
  static const String startsTitle = 'Not started yet';
  static const String clearedAction = 'A doctor has cleared me';
  static const String retakeAction = 'Answer the safety questions';
  static const String startsFoot =
      'If symptoms come back before then, answer the safety questions '
      'again: the 7 days start over.';
  static const String stopPaused =
      'Your plan is paused. It restarts when you answer the safety '
      'questions again.';
  static const String droppedBack =
      'Noted. Your plan eases back from tomorrow.';
  static const String movedToPacing =
      'Noted. Your plan moves to gentle pacing.';

  static const String snacksTitle = 'Movement snacks';
  static String snacksLine(int n) =>
      '$n two-minute ${pluralWord(n, one: 'walk', other: 'walks')} through '
      'the day, at any easy pace.';
  static String stairsLine(int perDay, int days) =>
      'And $perDay brisk stair '
      '${pluralWord(perDay, one: 'climb', other: 'climbs')} a day, on $days '
      'days this week: three flights each.';

  static const String recentLabel = 'Last sessions';
  static const Object coachTag = ('coach', 'week');
  static const String coachReading =
      'Your coach is reading your last two weeks';
  static const String coachSent =
      'Sent: your plan, the last two weeks’ logs and the meal guide';
  static const String coachSentHealth =
      'Sent: your plan, the last two weeks’ logs, the meal guide and '
      'Health’s weekly figures';
  static const String coachFailed =
      'Your coach couldn’t write a note just now. Try again later.';
  static const String deleteTitle = 'Delete this log?';
  static const String deleteBody =
      'The session goes back to not logged, and your plan is worked out '
      'again without it.';
  static const String loadFailed = 'Train could not load';

  static String setupLine(GateResult result, DateTime now) =>
      switch (result.outcome) {
        GateOutcome.seeDoctor =>
          'Set your plan up now, and it will be waiting once a doctor has '
              'cleared you.',
        GateOutcome.pacing => 'A few details, and gentle pacing starts today.',
        GateOutcome.normal when result.waitDays > 0 =>
          'A few details. Your plan starts on '
              '${formatDay(startAfter(result, result.outcome, now))}, after '
              '${result.waitDays} days free of symptoms.',
        GateOutcome.normal => 'A few details, and your plan starts today.',
      };

  @override
  ConsumerState<TrainPage> createState() => _TrainPageState();
}

class _TrainPageState extends ConsumerState<TrainPage> {
  // First run: the safety questions' result, once setup follows it.
  GateResult? _gateResult;
  bool _begun = false;
  bool _saving = false;

  // A session picked from the week strip, shown in place of today's.
  String? _pickedId;
  bool _sheetOpen = false;

  // The coach's review found a warning sign: its card says stop.
  bool _coachStopped = false;

  @override
  void initState() {
    super.initState();
    ref.listenManual<String?>(
      pendingTrainCheckProvider,
      (_, _) => _answerPendingCheck(),
      fireImmediately: true,
    );
    // The answer waits for the logs and the journal key, which may load
    // after the tap.
    ref.listenManual(sessionLogsProvider, (_, _) => _answerPendingCheck());
    ref.listenManual(sealerProvider, (_, _) => _answerPendingCheck());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(ref.read(trainWatchProvider.notifier).refreshCompleted());
      }
    });
  }

  // A tap on the next-morning notification. After the frame, as it may fire
  // from initState.
  void _answerPendingCheck() {
    if (ref.read(pendingTrainCheckProvider) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final String? id = ref.read(pendingTrainCheckProvider);
      final List<SessionLog>? logs = ref.read(sessionLogsProvider).value;
      if (!mounted ||
          id == null ||
          logs == null ||
          _sheetOpen ||
          !ref.read(trackerWritesProvider).canCreate) {
        return;
      }
      final PendingTrainCheck pending = ref.read(
        pendingTrainCheckProvider.notifier,
      );
      pending.clear();
      if (pending.answered(id)) return;
      for (final SessionLog log in logs) {
        if (log.id == id && log.feltNextDay == null) {
          unawaited(_askNextDay(log));
          return;
        }
      }
    });
  }

  bool _canWrite(ScaffoldMessengerState messenger) {
    if (ref.read(trackerWritesProvider).canCreate) return true;
    messenger.showSnackBar(const SnackBar(content: Text(noJournalKeyMessage)));
    return false;
  }

  // Sends [write] and settles it; false when it could not be sent.
  Future<bool> _send(
    ScaffoldMessengerState messenger,
    Future<SentWrite> Function(TrackerWrites writes) write,
    String what,
  ) async {
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    try {
      final SentWrite sent = await write(ref.read(trackerWritesProvider));
      if (!await rejected.settle(sent, what)) {
        messenger.showSnackBar(const SnackBar(content: Text(queuedMessage)));
      }
      return true;
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while saving a training session');
      messenger.showSnackBar(
        SnackBar(content: Text('Not saved. ${firestoreErrorMessage(e)}')),
      );
      return false;
    }
  }

  Future<void> _log(
    ScheduledSession session, {
    SessionOutcome? initialOutcome,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (_sheetOpen || !_canWrite(messenger)) return;
    _sheetOpen = true;
    final SessionCheckInAnswer? answer = await SessionCheckInSheet.show(
      context,
      plan: session.plan,
      initialOutcome: initialOutcome,
    );
    _sheetOpen = false;
    if (answer == null || !mounted) return;
    final SessionLog log = loggedSession(
      id: ref.read(trackerWritesProvider).newSessionLogID(),
      session: session,
      outcome: answer.outcome,
      effort: answer.effort,
      felt: answer.feltAfter,
      warningSigns: answer.redFlag,
      now: clock.now(),
    );
    if (!await _send(
      messenger,
      (TrackerWrites w) => w.recordSessionLog(log),
      'Not saved: a training session',
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _pickedId = null);
    await _say(messenger, checkInVerdict(log));
  }

  Future<void> _askNextDay(SessionLog log) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (_sheetOpen || !_canWrite(messenger)) return;
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    _sheetOpen = true;
    final NextDayAnswer? answer = await NextDayCheckSheet.show(
      context,
      sessionTitle: _titleOf(log, profile) ?? TrainPage.yesterdaysSession,
    );
    _sheetOpen = false;
    if (answer == null || !mounted) return;
    final SessionLog updated = withNextDay(
      log,
      answer.felt,
      warningSigns: answer.redFlag,
    );
    if (!await _send(
      messenger,
      (TrackerWrites w) => w.updateSessionLog(updated),
      'Not saved: how you felt after training',
    )) {
      return;
    }
    ref.read(pendingTrainCheckProvider.notifier).markAnswered(log.id);
    if (mounted) await _say(messenger, checkInVerdict(updated));
  }

  // What a check-in changed, said once; the page shows the rest.
  Future<void> _say(
    ScaffoldMessengerState messenger,
    CheckInVerdict verdict,
  ) async {
    switch (verdict) {
      case CheckInVerdict.carryOn:
        return;
      case CheckInVerdict.dropBack:
        messenger.showSnackBar(
          const SnackBar(content: Text(TrainPage.droppedBack)),
        );
      case CheckInVerdict.toPacing:
        messenger.showSnackBar(
          const SnackBar(content: Text(TrainPage.movedToPacing)),
        );
      case CheckInVerdict.stopSeeDoctor:
        await showDialog<void>(
          context: context,
          builder: (BuildContext context) => AlertDialog(
            title: const Text(RedFlagNotice.title),
            content: const Text(
              '${RedFlagNotice.body}\n\n${TrainPage.stopPaused}',
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
    }
  }

  Future<void> _delete(SessionLog log) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final bool? delete = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text(TrainPage.deleteTitle),
        content: const Text(TrainPage.deleteBody),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (delete != true || !mounted) return;
    await _send(
      messenger,
      (TrackerWrites w) => w.deleteSessionLog(log.id),
      'Not deleted: a training session',
    );
  }

  // The player hands back how far the session went; logging it is the same
  // sheet and write as "Log it".
  Future<void> _start(ScheduledSession session, int hrMax) async {
    final SessionOutcome? outcome = await SessionPlayerPage.open(
      context,
      plan: session.plan,
      hrMax: hrMax,
    );
    if (outcome == null || !mounted) return;
    await _log(session, initialOutcome: outcome);
  }

  Future<void> _preview(ScheduledSession session) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (!await ref.read(trainWatchProvider.notifier).preview(session)) {
      messenger.showSnackBar(
        const SnackBar(content: Text(TrainPage.previewFailed)),
      );
    }
  }

  Future<void> _saveFirst(GateResult result, TrainSettings settings) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final DateTime now = clock.now();
    setState(() => _saving = true);
    await askToNotify(ref, settings);
    await saveTrainingProfile(
      ref,
      messenger,
      settings.profile(
        gate: result.outcome,
        screenedAt: now,
        startedOn: startAfter(result, result.outcome, now),
        pacingFromMinutes: result.pacingMinutes,
      ),
    );
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<TrainingProfile?> profile = ref.watch(
      trainingProfileProvider,
    );
    final bool keyed = ref.watch(sealerProvider) != null;
    return switch (profile) {
      AsyncError<TrainingProfile?>(:final Object error) => DialPage(
        title: TrainPage.title,
        children: <Widget>[_Problem(error)],
      ),
      AsyncData<TrainingProfile?>(value: final TrainingProfile p) => _plan(
        context,
        p,
      ),
      // Without the journal key a profile that exists reads as none, so the
      // questions wait for the key; once begun they stay through a reload,
      // which would otherwise lose the answers.
      AsyncData<TrainingProfile?>() when _begun || keyed => _firstRun(context),
      AsyncLoading<TrainingProfile?>() when _begun => _firstRun(context),
      _ => const DialPage(
        title: TrainPage.title,
        children: <Widget>[_Loading()],
      ),
    };
  }

  Widget _firstRun(BuildContext context) {
    _begun = true;
    final GateResult? result = _gateResult;
    return DialPage(
      title: TrainPage.title,
      children: <Widget>[
        // Kept while setup shows, so going back finds the answers as left.
        Visibility(
          visible: result == null,
          maintainState: true,
          child: Padding(
            padding: const EdgeInsets.only(top: DialSpace.xl),
            child: TrainGate(
              firstRun: true,
              onDone: (GateResult r, {required bool returnConfirmed}) =>
                  setState(() => _gateResult = r),
            ),
          ),
        ),
        if (result != null) ...<Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, DialSpace.s, 4, 0),
            child: Text(
              TrainPage.setupLine(result, clock.now()),
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ),
          TrainSetupForm(
            saveLabel: result.outcome == GateOutcome.seeDoctor
                ? 'Save'
                : 'Start',
            saving: _saving,
            onSave: (TrainSettings s) => _saveFirst(result, s),
          ),
          const SizedBox(height: DialSpace.xs),
          TextButton(
            onPressed: () => setState(() => _gateResult = null),
            child: Text(
              'Back to your answers',
              style: TextStyle(color: DialColors.of(context).muted),
            ),
          ),
        ],
      ],
    );
  }

  Widget _plan(BuildContext context, TrainingProfile profile) {
    final AsyncValue<TrainState> state = ref.watch(trainStateProvider);
    final AsyncValue<List<ScheduledSession>> upcoming = ref.watch(
      upcomingSessionsProvider,
    );
    final AsyncValue<List<SessionLog>> logs = ref.watch(sessionLogsProvider);
    final Widget settings = CircleButton(
      icon: DialGlyph.gear,
      tooltip: TrainPage.settingsTooltip,
      onPressed: () => TrainSettingsPage.open(context),
    );
    final Object? error = state.error ?? upcoming.error ?? logs.error;
    if (error != null) {
      return DialPage(
        title: TrainPage.title,
        action: settings,
        children: <Widget>[_Problem(error)],
      );
    }
    if (!state.hasValue || !upcoming.hasValue || !logs.hasValue) {
      return DialPage(
        title: TrainPage.title,
        action: settings,
        children: const <Widget>[_Loading()],
      );
    }
    return DialPage(
      title: TrainPage.title,
      action: settings,
      children: _planChildren(
        context,
        profile,
        state.requireValue,
        upcoming.requireValue,
        logs.requireValue,
      ),
    );
  }

  List<Widget> _planChildren(
    BuildContext context,
    TrainingProfile profile,
    TrainState state,
    List<ScheduledSession> upcoming,
    List<SessionLog> logs,
  ) {
    final DateTime today = ref.watch(todayProvider);
    final DateTime now = clock.now();
    final TrainWatchState watch = ref.watch(trainWatchProvider);
    final int doneCount = logs
        .where(
          (SessionLog l) =>
              l.outcome == SessionOutcome.done &&
              !startOfDay(l.plannedFor).isBefore(startOfDay(profile.startedOn)),
        )
        .length;
    final Widget progress = ProgressCard(
      week: state.week,
      weeks: programmeWeeks(state.track),
      sessionsDone: doneCount,
      lighterWeek: state.lighterWeek,
    );
    final List<Widget> recent = _recent(context, profile, logs, today);

    if (state.paused) {
      final bool notStarted = today.isBefore(startOfDay(profile.startedOn));
      final bool doctor = profile.gate == GateOutcome.seeDoctor;
      return <Widget>[
        const SizedBox(height: DialSpace.xl),
        _Notice(
          glyph: notStarted ? DialGlyph.habits : DialGlyph.alert,
          alert: !notStarted,
          title: notStarted
              ? TrainPage.startsTitle
              : doctor
              ? GateResultCard.doctorTitle
              : TrainPage.pausedTitle,
          body: state.pausedWhy ?? '',
          foot: notStarted ? TrainPage.startsFoot : null,
          action: notStarted
              ? OutlinedButton(
                  onPressed: () => TrainGatePage.open(context),
                  child: const ButtonWords(TrainPage.retakeAction),
                )
              : FilledButton(
                  onPressed: () => TrainGatePage.open(context, cleared: doctor),
                  child: ButtonWords(
                    doctor ? TrainPage.clearedAction : TrainPage.retakeAction,
                  ),
                ),
        ),
        if (notStarted) ...<Widget>[
          const SizedBox(height: DialSpace.m),
          WeekStrip(sessions: upcoming, logs: logs, today: today),
        ],
        ...recent,
        const SizedBox(height: DialSpace.m),
        MealCard(guide: nutritionFor(profile, strengthDay: false)),
      ];
    }

    final List<ScheduledSession> todays = <ScheduledSession>[
      for (final ScheduledSession s in upcoming)
        if (sameDay(s.at, today)) s,
    ];
    final List<ScheduledSession> loggedToday = loggedOn(today, logs, profile);
    final List<ScheduledSession> strip = <ScheduledSession>[
      ...loggedToday,
      ...upcoming,
    ];
    final ScheduledSession? fallback =
        todays.firstOrNull ?? loggedToday.lastOrNull;
    ScheduledSession? hero = fallback;
    for (final ScheduledSession s in strip) {
      if (s.id == _pickedId) hero = s;
    }
    final SessionLog? heroLog = hero == null ? null : logFor(hero, logs);
    final bool heroToday = hero == null || sameDay(hero.at, today);
    final int max = hrMax(profile.birthYear, now);
    final bool onWatch =
        watch.allowed && hero != null && hero.plan.kind != SessionKind.snack;

    final SessionLog? awaiting = awaitingNextDayCheck(logs, now);
    final ScheduledSession? finished = _finishedOnWatch(
      watch,
      profile,
      todays,
      logs,
      now,
    );
    final int snacks = snacksPerDay(state.week, state.track);
    final ({int perDay, int daysPerWeek})? stairs = stairSnacks(
      state.week,
      state.track,
    );

    final ScheduledSession? shown = hero;
    return <Widget>[
      const SizedBox(height: DialSpace.l),
      if (state.note case final String note) ...<Widget>[
        _Notice(
          glyph: DialGlyph.shield,
          title: state.track == profile.track
              ? TrainPage.rescreenTitle
              : TrainPage.pacingTitle,
          body: note,
          action: OutlinedButton(
            onPressed: () => TrainGatePage.open(context),
            child: const ButtonWords(TrainPage.retakeAction),
          ),
        ),
        const SizedBox(height: DialSpace.m),
      ],
      if (awaiting != null) ...<Widget>[
        _Notice(
          glyph: DialGlyph.pencil,
          title: TrainPage.checkTitle,
          body: TrainPage.checkBody(
            _titleOf(awaiting, profile) ?? TrainPage.yesterdaysSession,
          ),
          action: FilledButton(
            onPressed: () => _askNextDay(awaiting),
            child: const Text(TrainPage.checkAction),
          ),
        ),
        const SizedBox(height: DialSpace.m),
      ],
      if (finished != null) ...<Widget>[
        _Notice(
          glyph: DialGlyph.check,
          title: TrainPage.finishedTitle,
          body: '${finished.plan.title} · ${finished.plan.minutes} min',
          action: FilledButton(
            onPressed: () =>
                _log(finished, initialOutcome: SessionOutcome.done),
            child: const Text(TrainPage.logLabel),
          ),
        ),
        const SizedBox(height: DialSpace.m),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(4, DialSpace.xs, 4, 0),
        child: SessionHero(
          // A new ring for a new session, drawn on again.
          key: ValueKey<String?>(shown?.id),
          session: shown,
          now: now,
          readiness: heroToday && heroLog == null
              ? ref.watch(readinessProvider)
              : const Readiness.unknown(),
          onStart: shown != null && heroLog == null && heroToday
              ? () => _start(shown, max)
              : null,
          action: shown == null
              ? null
              : heroLog != null
              ? _Logged(heroLog)
              : !heroToday
              ? TextButton(
                  onPressed: () => setState(() => _pickedId = null),
                  child: const Text(TrainPage.backToToday),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    OutlinedButton(
                      onPressed: () => _log(shown),
                      child: const Text(TrainPage.logLabel),
                    ),
                    if (onWatch) ...<Widget>[
                      const SizedBox(height: DialSpace.xs),
                      OutlinedButton(
                        onPressed: () => _preview(shown),
                        child: const ButtonWords(TrainPage.previewLabel),
                      ),
                      const SizedBox(height: DialSpace.s),
                      Text(
                        TrainPage.onWatchLine,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall!.copyWith(
                          color: DialColors.of(context).muted,
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ),
      if (shown != null) ...<Widget>[
        const SizedBox(height: DialSpace.xl),
        SessionBlocks(plan: shown.plan, hrMax: max),
      ],
      for (final ScheduledSession other in todays)
        if (heroToday && other.id != shown?.id)
          DialCard(
            top: DialSpace.m,
            children: <Widget>[
              CardRow(
                label: other.plan.title,
                subtitle: '${TrainPage.alsoToday} · ${other.plan.minutes} min',
                glyph: DialGlyph.right,
                onTap: () => setState(() => _pickedId = other.id),
              ),
            ],
          ),
      if (snacks > 0)
        Padding(
          padding: const EdgeInsets.only(top: DialSpace.m),
          child: _Notice(
            title: TrainPage.snacksTitle,
            body: <String>[
              TrainPage.snacksLine(snacks),
              if (stairs != null)
                TrainPage.stairsLine(stairs.perDay, stairs.daysPerWeek),
            ].join(' '),
            foot: snackSession().why,
          ),
        ),
      const SizedBox(height: DialSpace.m),
      WeekStrip(
        sessions: strip,
        logs: logs,
        today: today,
        onSelected: (ScheduledSession s) =>
            setState(() => _pickedId = s.id == fallback?.id ? null : s.id),
      ),
      if (watch.available && !watch.asked) ...<Widget>[
        const SizedBox(height: DialSpace.m),
        _Notice(
          title: TrainPage.watchTitle,
          body: TrainPage.watchBody,
          action: OutlinedButton(
            onPressed: () => ref.read(trainWatchProvider.notifier).ask(),
            child: const Text(TrainPage.watchAllow),
          ),
        ),
      ],
      if (watch.available && watch.asked && !watch.allowed)
        const CardFoot(TrainPage.watchRefused),
      const SizedBox(height: DialSpace.m),
      progress,
      ?_coach(profile, state, upcoming, logs, today),
      ...recent,
      const SizedBox(height: DialSpace.m),
      MealCard(
        guide: nutritionFor(
          profile,
          strengthDay: <ScheduledSession>[
            ...todays,
            ...loggedToday,
          ].any((ScheduledSession s) => s.plan.kind == SessionKind.strength),
        ),
      ),
    ];
  }

  // The coach's card; none where it cannot work (an emulator build).
  Widget? _coach(
    TrainingProfile profile,
    TrainState state,
    List<ScheduledSession> upcoming,
    List<SessionLog> logs,
    DateTime today,
  ) {
    final bool allowed = ref.watch(claudeAllowedProvider);
    final Coach? coach = ref.watch(coachProvider);
    if (allowed && coach == null) return null;
    // Kept warm while shared, so a tap sends at once.
    if (profile.coachSeesHealth) ref.watch(coachHealthProvider);
    final bool offline = ref.watch(offlineProvider).value ?? false;
    Map<String, Object?> request(
      CoachMode mode,
      CoachHealth? health, [
      String? question,
    ]) => coachRequest(
      mode: mode,
      profile: profile,
      state: state,
      upcoming: upcoming,
      logs: logs,
      readiness: ref.read(readinessProvider),
      now: clock.now(),
      health: health,
      question: question,
    );
    return CoachCard(
      reach: !allowed
          ? CoachReach.needsEmail
          : offline
          ? CoachReach.offline
          : CoachReach.ready,
      today: today,
      note: ref.watch(coachNoteProvider).value,
      stopped: _coachStopped,
      resultTag: TrainPage.coachTag,
      onAccount: () => Navigator.of(context).pushNamed('/settings/account'),
      onReview: (BuildContext from) => _review(
        from,
        coach!,
        () async => request(CoachMode.week, await _health(profile)),
      ),
      onAsk: (BuildContext from) => CoachAskSheet.show(
        from,
        offline: offline,
        onAsk: (String question) async => coach!.ask(
          request(CoachMode.ask, await _health(profile), question),
          clock.now(),
        ),
      ),
    );
  }

  Future<CoachHealth?> _health(TrainingProfile profile) async {
    if (!profile.coachSeesHealth) return null;
    try {
      return await ref.read(coachHealthProvider.future);
    } catch (_) {
      return null;
    }
  }

  Future<void> _review(
    BuildContext from,
    Coach coach,
    Future<Map<String, Object?>> Function() build,
  ) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final String? uid = ref.read(userProvider).value?.uid;
    if (uid == null) return;
    final Map<String, Object?> request = await build();
    if (!mounted || !from.mounted) return;
    if (coachRedFlagIn(request)) {
      setState(() => _coachStopped = true);
      return;
    }
    final ClaudeWork work = ClaudeWork(
      status: TrainPage.coachReading,
      detail: request.containsKey('health')
          ? TrainPage.coachSentHealth
          : TrainPage.coachSent,
    );
    unawaited(showClaudeWorking(from, work, resultTag: TrainPage.coachTag));
    final CoachAnswer answer = await coach.ask(request, clock.now());
    if (!mounted) {
      work.finish(ClaudeWorkEnd.failed);
      return;
    }
    switch (answer) {
      case CoachWeekAnswer(:final CoachNote note):
        setState(() => _coachStopped = false);
        await ref.read(coachNoteProvider.notifier).keep(note, uid: uid);
        work.finish(ClaudeWorkEnd.answered);
      case CoachStop():
        setState(() => _coachStopped = true);
        work.finish(ClaudeWorkEnd.answered);
      case CoachFailed(:final CoachFailure why):
        work.finish(ClaudeWorkEnd.failed);
        messenger.showSnackBar(
          SnackBar(
            content: Text(switch (why) {
              CoachFailure.enough => CoachAskSheet.enough,
              CoachFailure.offline => CoachAskSheet.offlineLine,
              CoachFailure.other => TrainPage.coachFailed,
            }),
          ),
        );
      case CoachAskAnswer():
        work.finish(ClaudeWorkEnd.failed);
    }
  }

  // A session the Watch finished that has no log yet: today's, or
  // yesterday's as the plan stood then.
  ScheduledSession? _finishedOnWatch(
    TrainWatchState watch,
    TrainingProfile profile,
    List<ScheduledSession> todays,
    List<SessionLog> logs,
    DateTime now,
  ) {
    if (watch.completed.isEmpty) return null;
    final List<ScheduledSession> candidates = <ScheduledSession>[
      ...todays,
      ...upcoming(
        profile: profile,
        logs: logs,
        readiness: const Readiness.unknown(),
        now: now.subtract(const Duration(days: 1)),
        days: 1,
      ),
    ];
    for (final ScheduledSession s in candidates) {
      if (watch.completed.contains(s.id) && logFor(s, logs) == null) return s;
    }
    return null;
  }

  List<Widget> _recent(
    BuildContext context,
    TrainingProfile profile,
    List<SessionLog> logs,
    DateTime today,
  ) {
    if (logs.isEmpty) return const <Widget>[];
    return <Widget>[
      const CardSectionLabel(TrainPage.recentLabel),
      DialCard(
        top: 0,
        children: <Widget>[
          for (final SessionLog log in logs.take(5))
            CardRow(
              label: _titleOf(log, profile) ?? 'Session',
              subtitle: _logWords(log),
              value: Text(
                daysBetween(log.plannedFor, today) < 2
                    ? dayWord(log.plannedFor, today)
                    : formatShortDay(log.plannedFor),
              ),
              // A log that changed the plan stays: the way back from a pause
              // or from pacing is the safety questions, not a deletion.
              onTap: checkInVerdict(log) == CheckInVerdict.carryOn
                  ? () => _delete(log)
                  : null,
            ),
        ],
      ),
    ];
  }
}

String? _titleOf(SessionLog log, TrainingProfile? profile) =>
    profile == null ? null : planForKey(log.sessionKey, profile)?.title;

// "Done · effort 13 · fine after · good the next day".
String _logWords(SessionLog log) => <String>[
  switch (log.outcome) {
    SessionOutcome.done => 'Done',
    SessionOutcome.partial => 'Part of it',
    SessionOutcome.skipped => 'Skipped',
  },
  if (log.effort case final int effort) 'effort $effort',
  if (log.feltAfter case final Felt felt)
    // Only a warning sign is stored as worse straight after.
    felt == Felt.worse
        ? 'a warning sign'
        : '${feltWord(felt).toLowerCase()} after',
  if (log.feltNextDay case final Felt felt)
    '${feltWord(felt).toLowerCase()} the next day',
].join(' · ');

// The line in place of the hero's button once its session is logged.
class _Logged extends StatelessWidget {
  const _Logged(this.log);

  final SessionLog log;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final DialColors colors = DialColors.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (log.outcome != SessionOutcome.skipped) ...<Widget>[
          StrokeIcon(DialGlyph.check, size: 18, color: colors.muted),
          const SizedBox(width: DialSpace.xs),
        ],
        Flexible(
          child: Text(
            _logWords(log),
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium!.copyWith(color: colors.muted),
          ),
        ),
      ],
    );
  }
}

// A card that says one thing and offers at most one action.
class _Notice extends StatelessWidget {
  const _Notice({
    required this.body,
    this.title,
    this.glyph,
    this.alert = false,
    this.foot,
    this.action,
  });

  final String? title;
  final String body;
  final DialGlyph? glyph;

  /// The glyph in the error colour: a stop, not a nudge.
  final bool alert;
  final String? foot;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    final ColorScheme scheme = theme.colorScheme;
    final DialColors colors = DialColors.of(context);
    return DialCard(
      top: 0,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (title != null || glyph != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: DialSpace.xs),
                  child: Row(
                    children: <Widget>[
                      if (glyph != null) ...<Widget>[
                        StrokeIcon(
                          glyph!,
                          size: MediaQuery.textScalerOf(
                            context,
                          ).scale(20).clamp(20, 30),
                          color: alert ? scheme.error : scheme.onSurface,
                        ),
                        const SizedBox(width: DialSpace.xs),
                      ],
                      if (title != null)
                        Expanded(
                          child: Semantics(
                            header: true,
                            child: Text(
                              title!,
                              style: DialType.of(
                                context,
                              ).displayM.copyWith(fontSize: 20, height: 1.2),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              Text(body, style: theme.textTheme.bodyMedium),
              if (foot != null)
                Padding(
                  padding: const EdgeInsets.only(top: DialSpace.xs),
                  child: Text(
                    foot!,
                    style: theme.textTheme.bodySmall!.copyWith(
                      color: colors.muted,
                    ),
                  ),
                ),
              if (action != null)
                Padding(
                  padding: const EdgeInsets.only(top: DialSpace.m),
                  child: action,
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.only(top: 96),
    child: Center(
      child: SizedBox.square(
        dimension: 24,
        child: CircularProgressIndicator(strokeWidth: 2),
      ),
    ),
  );
}

class _Problem extends StatelessWidget {
  const _Problem(this.error);

  final Object error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: DialSpace.xl),
    child: Semantics(
      liveRegion: true,
      child: _Notice(
        glyph: DialGlyph.alert,
        alert: true,
        title: TrainPage.loadFailed,
        body: firestoreErrorMessage(error),
      ),
    ),
  );
}
