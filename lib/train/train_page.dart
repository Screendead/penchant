import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/providers/insights_provider.dart'
    show askHealthAgainOnce;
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
import 'package:tracker/train/coach/chat_page.dart';
import 'package:tracker/train/coach/messages.dart' show CoachTrigger;
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/store.dart' show coachStateProvider;
import 'package:tracker/train/coach/talk.dart' show coachCallProvider;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/session_spec.dart' show SessionSnapshot;
import 'package:tracker/train/intake/intake_card.dart';
import 'package:tracker/train/intake/intake_edits.dart' show IntakeMode;
import 'package:tracker/train/intake/intake_page.dart';
import 'package:tracker/train/rewards/ledger_engine.dart'
    show CommitmentView, OwedSession;
import 'package:tracker/train/rewards/award_moment.dart';
import 'package:tracker/train/rewards/rewards_page.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/rewards/rewards_widgets.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/session_heart.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/train_notices.dart';
import 'package:tracker/train/train_setup.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/widgets/coach_card.dart';
import 'package:tracker/train/widgets/commitments_card.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/train/widgets/meal_card.dart';
import 'package:tracker/train/widgets/placement.dart';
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

/// Train: setup before a plan exists; after, today's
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

  static const String droppedBack =
      'Noted. Your plan eases back from tomorrow.';
  static const String moveUpLabel = 'Too easy? Move up a week';
  static String movedUp(int week) => 'Moved to week $week.';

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
  static const String talkToCoach = 'Talk to your coach';
  static const String tellCoach = 'Tell your coach about you';
  static const String coachFailed =
      'Your coach couldn’t write a note just now. Try again later.';
  static const String deleteTitle = 'Delete this log?';
  static const String deleteBody =
      'The session goes back to not logged, and your plan is worked out '
      'again without it.';
  static const String loadFailed = 'Train could not load';

  static const String setupLine = 'A few details, and your plan starts today.';

  @override
  ConsumerState<TrainPage> createState() => _TrainPageState();
}

class _TrainPageState extends ConsumerState<TrainPage> {
  bool _begun = false;
  bool _saving = false;

  // A session picked from the week strip, shown in place of today's.
  String? _pickedId;
  bool _sheetOpen = false;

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
        unawaited(ref.read(proactiveCoachProvider.notifier).open());
      }
    });
    ref.listenManual<CoachTrigger?>(
      pendingCoachOpenProvider,
      (_, _) => _openPendingCoach(),
      fireImmediately: true,
    );
    ref.listenManual(
      awardQueueProvider,
      (_, _) => WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(_showAwards()),
      ),
      fireImmediately: true,
    );
  }

  // A tap on a coach notice: the chat, and the turn it asks for.
  void _openPendingCoach() {
    if (ref.read(pendingCoachOpenProvider) == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final CoachTrigger? trigger = ref.read(pendingCoachOpenProvider);
      if (!mounted || trigger == null) return;
      ref.read(pendingCoachOpenProvider.notifier).clear();
      unawaited(Navigator.of(context).pushNamed(CoachChatPage.route));
      unawaited(
        ref.read(proactiveCoachProvider.notifier).open(tapped: trigger),
      );
    });
  }

  bool _awarding = false;

  // One at a time, over whichever page is on top.
  Future<void> _showAwards() async {
    if (_awarding) return;
    _awarding = true;
    try {
      while (mounted) {
        final AwardMomentData? next = ref
            .read(awardQueueProvider.notifier)
            .take();
        if (next == null) break;
        await showAwardMoment(context, next);
      }
    } finally {
      _awarding = false;
    }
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
    List<SetLog> results = const <SetLog>[],
    String? makesUp,
  }) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (_sheetOpen || !_canWrite(messenger)) return;
    _sheetOpen = true;
    final SessionCheckInAnswer? answer = await SessionCheckInSheet.show(
      context,
      plan: session.plan,
      initialOutcome: initialOutcome,
      session: session,
    );
    _sheetOpen = false;
    if (answer == null || !mounted) return;
    final SessionLog log = loggedSession(
      id: ref.read(trackerWritesProvider).newSessionLogID(),
      session: session,
      outcome: answer.outcome,
      effort: answer.effort,
      felt: answer.feltAfter,
      now: clock.now(),
      results: results,
      makesUp: makesUp,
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
    _sayIfEased(messenger, log);
  }

  Future<void> _askNextDay(SessionLog log) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (_sheetOpen || !_canWrite(messenger)) return;
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    _sheetOpen = true;
    final Felt? answer = await NextDayCheckSheet.show(
      context,
      sessionTitle: _titleOf(log, profile) ?? TrainPage.yesterdaysSession,
    );
    _sheetOpen = false;
    if (answer == null || !mounted) return;
    final SessionLog updated = withNextDay(log, answer);
    if (!await _send(
      messenger,
      (TrackerWrites w) => w.updateSessionLog(updated),
      'Not saved: how you felt after training',
    )) {
      return;
    }
    ref.read(pendingTrainCheckProvider.notifier).markAnswered(log.id);
    if (mounted) _sayIfEased(messenger, updated, was: log);
  }

  // Said once when a check-in moves the plan back a week; the engine holds
  // the week instead at the start week, in a lighter week or within a week
  // of the last drop, and then nothing is said.
  void _sayIfEased(
    ScaffoldMessengerState messenger,
    SessionLog log, {
    SessionLog? was,
  }) {
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    final List<SessionLog>? logs = ref.read(sessionLogsProvider).value;
    if (profile == null || logs == null) return;
    final DateTime now = clock.now();
    final List<SessionLog> others = <SessionLog>[
      for (final SessionLog l in logs)
        if (l.id != log.id) l,
    ];
    final int before = trainState(
      profile: profile,
      logs: <SessionLog>[...others, ?was],
      now: now,
    ).week;
    final int after = trainState(
      profile: profile,
      logs: <SessionLog>[...others, log],
      now: now,
    ).week;
    if (after < before) {
      messenger.showSnackBar(
        const SnackBar(content: Text(TrainPage.droppedBack)),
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
  Future<void> _start(
    ScheduledSession session,
    int hrMax, {
    String? makesUp,
  }) async {
    final PlayerResult? result = await SessionPlayerPage.open(
      context,
      plan: session.plan,
      hrMax: hrMax,
      lastSets: lastSetsOf(
        ref.read(sessionLogsProvider).value ?? const <SessionLog>[],
      ),
      inPounds: ref.read(trainingProfileProvider).value?.liftsInPounds ?? false,
    );
    if (result == null || !mounted) return;
    await _log(
      session,
      initialOutcome: result.outcome,
      results: result.results,
      makesUp: makesUp,
    );
  }

  // An owed session in the player, as it was served; its log is planned for
  // the day it was owed from and makes that entry up.
  Future<void> _makeUp(
    OwedSession owed,
    TrainingProfile profile,
    int hrMax,
  ) async {
    final SessionSnapshot? snapshot = owed.entry.snapshot;
    if (snapshot == null) return;
    final DateTime day = owed.ref.day;
    final int minute = profile.trainAtMinute.clamp(0, 24 * 60 - 1);
    await _start(
      ScheduledSession(
        plan: planFromSnapshot(
          snapshot,
          coachMenu(profile.equipment, cardio: profile.cardio),
        ),
        at: DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60),
      ),
      hrMax,
      makesUp: '${owed.ref}',
    );
  }

  Future<void> _preview(ScheduledSession session) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (!await ref.read(trainWatchProvider.notifier).preview(session)) {
      messenger.showSnackBar(
        const SnackBar(content: Text(TrainPage.previewFailed)),
      );
    }
  }

  Future<void> _saveFirst(TrainSettings settings) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    setState(() => _saving = true);
    await askToNotify(ref, settings);
    await saveTrainingProfile(ref, messenger, settings.first(clock.now()));
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _moveTo(TrainingProfile profile, int week) async {
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (_saving) return;
    setState(() => _saving = true);
    final bool saved = await saveTrainingProfile(
      ref,
      messenger,
      movedToWeek(profile, week, clock.now()),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (saved && profile.startWeek != null) {
      messenger.showSnackBar(SnackBar(content: Text(TrainPage.movedUp(week))));
    }
  }

  @override
  Widget build(BuildContext context) {
    askHealthAgainOnce(ref, context);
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
      // Without the journal key a profile that exists reads as none, so
      // setup waits for the key; once begun it stays through a reload, which
      // would otherwise lose the answers.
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
    return DialPage(
      title: TrainPage.title,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, DialSpace.l, 4, 0),
          child: Text(
            TrainPage.setupLine,
            style: Theme.of(context).textTheme.bodyLarge,
          ),
        ),
        TrainSetupForm(
          saveLabel: 'Start',
          saving: _saving,
          askStart: true,
          onSave: _saveFirst,
        ),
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
      weeks: programmeWeeks(),
      sessionsDone: doneCount,
      lighterWeek: state.lighterWeek,
    );
    final List<Widget> recent = _recent(context, profile, logs, today);

    // A plan saved before the starting point was asked: nothing is
    // scheduled until it is answered.
    if (profile.startWeek == null) {
      return <Widget>[
        const SizedBox(height: DialSpace.l),
        PlacementCard(
          saving: _saving,
          onChosen: (int week) => _moveTo(profile, week),
        ),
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
    final int snacks = snacksPerDay(state.week);
    final ({int perDay, int daysPerWeek})? stairs = stairSnacks(state.week);

    final ScheduledSession? shown = hero;
    return <Widget>[
      const SizedBox(height: DialSpace.l),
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
      ?_intakeCard(),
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
      ..._owedAndPromised(profile, today, max),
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
      ?_rewards(),
      if (state.week < programmeWeeks())
        TextButton(
          onPressed: _saving ? null : () => _moveTo(profile, state.week + 1),
          child: const ButtonWords(TrainPage.moveUpLabel),
        ),
      ?_coach(profile, state, upcoming, logs, today),
      if (ref.watch(coachCallProvider) != null) ...<Widget>[
        const SizedBox(height: DialSpace.m),
        FilledButton.tonal(
          onPressed: () => Navigator.of(context).pushNamed(CoachChatPage.route),
          child: const ButtonWords(TrainPage.talkToCoach),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pushNamed(IntakePage.route),
          child: const ButtonWords(TrainPage.tellCoach),
        ),
      ],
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

  /// The intake's card: to start it, finish it, or answer the eight-weekly
  /// questions; only where the coach can work.
  Widget? _intakeCard() {
    if (ref.watch(coachCallProvider) == null) return null;
    final CoachState? coach = ref.watch(coachStateProvider).value;
    final IntakeCardState? card = intakeCardState(
      coach?.intake ?? const CoachState().intake,
      clock.now(),
    );
    if (card == null) return null;
    return Padding(
      padding: const EdgeInsets.only(bottom: DialSpace.m),
      child: IntakeCard(
        state: card,
        intake: coach?.intake ?? const CoachState().intake,
        onOpen: (IntakeMode mode) => Navigator.of(context).pushNamed(
          mode == IntakeMode.reask ? IntakePage.reaskRoute : IntakePage.route,
        ),
      ),
    );
  }

  /// Owed sessions, each with "Make it up", and the commitments still open.
  List<Widget> _owedAndPromised(
    TrainingProfile profile,
    DateTime today,
    int hrMax,
  ) {
    final RewardsView? view = ref.watch(rewardsViewProvider).value;
    if (view == null) return const <Widget>[];
    final List<CommitmentView> open = <CommitmentView>[
      for (final CommitmentView c in view.report.commitments)
        if (c.status == CommitStatus.open) c,
    ];
    return <Widget>[
      if (view.owed.isNotEmpty) ...<Widget>[
        const SizedBox(height: DialSpace.m),
        OwedCard(
          owed: view.owed,
          today: today,
          onMakeUp: (OwedSession o) => _makeUp(o, profile, hrMax),
        ),
      ],
      if (open.isNotEmpty) ...<Widget>[
        const SizedBox(height: DialSpace.m),
        CommitmentsCard(open: open, today: today),
      ],
    ];
  }

  /// The standing strip, once the coach has a state.
  Widget? _rewards() {
    final RewardsView? view = ref.watch(rewardsViewProvider).value;
    if (view == null) return null;
    return RewardsStrip(
      stats: view.stats,
      latest: view.latest,
      onTap: () => Navigator.of(context).pushNamed(RewardsPage.route),
    );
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
      resultTag: TrainPage.coachTag,
      coachRunsPlan: ref.watch(coachStateProvider).value?.runsPlan ?? false,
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
        await ref.read(coachNoteProvider.notifier).keep(note, uid: uid);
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
              subtitle: <String>[
                _logWords(log),
                if (log.heart case final SessionHeart h) heartLine(h),
              ].join('\n'),
              value: Text(
                daysBetween(log.plannedFor, today) < 2
                    ? dayWord(log.plannedFor, today)
                    : formatShortDay(log.plannedFor),
              ),
              onTap: () => _delete(log),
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
    '${feltWord(felt).toLowerCase()} after',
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
