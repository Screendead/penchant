// What Train's home does when something is tapped: start a session, log
// one, answer what waits in the inbox, move a session. Each write goes
// through TrackerWrites or the coach's store and is settled as every other
// write is.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/errors/firestore_errors.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/apply.dart';
import 'package:tracker/train/coach/chat_page.dart' show coachDraftProvider;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/debrief/debrief_page.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/home/home_sheets.dart';
import 'package:tracker/train/home/session_preview_page.dart';
import 'package:tracker/train/home/train_place.dart';
import 'package:tracker/train/intake/intake_card.dart';
import 'package:tracker/train/intake/intake_page.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/progress/session_detail_page.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/train_actions.dart';
import 'package:tracker/train/train_notices.dart';
import 'package:tracker/train/train_setup.dart'
    as setup
    show TrainSettingsPage, saveTrainingProfile;
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/widgets/session_check_in_sheet.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// Train's home in action, for the page [context] and [ref] belong to.
class TrainActions {
  TrainActions(this.ref, this.context);

  final WidgetRef ref;
  final BuildContext context;

  static const String droppedBack =
      'Noted. Your plan eases back from tomorrow.';
  static String movedUp(int week) => 'Moved to week $week.';
  static const String watchRefused =
      'Penchant is not allowed to add workouts to your Watch. You can allow '
      'it in the Settings app.';
  static const String sendFailed =
      'That session could not be sent to your Watch.';
  static const String sentToWatch = 'Sent to the Workout app on your Watch.';
  static const String moveFull = 'That day already has two sessions.';
  static const String moveFailed = 'Not moved. Try again when you are online.';
  static const String undoFailed = 'That change can no longer be undone.';

  // One sheet at a time, whatever asks for it.
  static bool _sheetOpen = false;

  ScaffoldMessengerState get _messenger => ScaffoldMessenger.of(context);

  void _say(ScaffoldMessengerState messenger, String words) =>
      messenger.showSnackBar(SnackBar(content: Text(words)));

  bool _canWrite(ScaffoldMessengerState messenger) {
    if (ref.read(trackerWritesProvider).canCreate) return true;
    _say(messenger, noJournalKeyMessage);
    return false;
  }

  Future<bool> _send(
    ScaffoldMessengerState messenger,
    Future<SentWrite> Function(TrackerWrites writes) write,
    String what,
  ) async {
    final RejectedWrites rejected = ref.read(rejectedWritesProvider.notifier);
    try {
      final SentWrite sent = await write(ref.read(trackerWritesProvider));
      if (!await rejected.settle(sent, what)) _say(messenger, queuedMessage);
      return true;
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while saving in Train');
      _say(messenger, 'Not saved. ${firestoreErrorMessage(e)}');
      return false;
    }
  }

  Future<T?> _sheet<T>(Future<T?> Function() show) async {
    if (_sheetOpen) return null;
    _sheetOpen = true;
    try {
      return await show();
    } finally {
      _sheetOpen = false;
    }
  }

  int? get _hrMax {
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    return profile == null ? null : hrMax(profile.birthYear, clock.now());
  }

  // -------------------------------------------------------------------------
  // Places.

  void go(TrainPlace place) => ref.read(trainPlaceProvider.notifier).go(place);

  /// The Coach place: ready to type with [compose], and with the turn a tap
  /// asks for with [tapped].
  void openCoach({bool compose = false, CoachTrigger? tapped}) {
    if (compose) ref.read(coachDraftProvider.notifier).request();
    go(TrainPlace.coach);
    if (tapped != null) {
      unawaited(ref.read(proactiveCoachProvider.notifier).open(tapped: tapped));
    }
  }

  void openSession(String logId) => unawaited(
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        settings: RouteSettings(name: '/train/session/$logId'),
        builder: (BuildContext context) => SessionDetailPage(logId: logId),
      ),
    ),
  );

  Future<void> openDebrief(String logId, {bool celebrate = false}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          settings: RouteSettings(name: '/train/debrief/$logId'),
          builder: (BuildContext context) =>
              DebriefPage(logId: logId, celebrate: celebrate),
        ),
      );

  void openIntake(IntakeCardState state) => unawaited(
    Navigator.of(context).pushNamed(
      state == IntakeCardState.reask ? IntakePage.reaskRoute : IntakePage.route,
    ),
  );

  // -------------------------------------------------------------------------
  // Sessions.

  /// What [session] holds, with Start and logging it. [makesUp] names the
  /// owed session it stands in for.
  Future<void> preview(ScheduledSession session, {String? makesUp}) async {
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    final SessionPreviewChoice? choice = await Navigator.of(context).push(
      MaterialPageRoute<SessionPreviewChoice>(
        builder: (BuildContext context) => SessionPreviewPage(
          session: session,
          hrMax: _hrMax,
          inPounds: profile?.liftsInPounds ?? false,
          loads: plannedLoads(
            session.plan,
            profile?.kit,
            lastSetsOf(
              ref.read(sessionLogsProvider).value ?? const <SessionLog>[],
            ),
          ),
          makeUp: makesUp != null,
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case SessionPreviewChoice.start:
        await start(session, makesUp: makesUp);
      case SessionPreviewChoice.log:
        await logWithoutPlayer(session, makesUp: makesUp);
      case SessionPreviewChoice.watch:
        await sendToWatch(session);
    }
  }

  /// What a session that is done or was left held: its steps, nothing to
  /// start.
  void look(SessionPlan plan, DateTime day) {
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (BuildContext context) => SessionPreviewPage(
            session: ScheduledSession(plan: plan, at: day),
            hrMax: _hrMax,
            inPounds: profile?.liftsInPounds ?? false,
            loads: const <int, double>{},
            readOnly: true,
          ),
        ),
      ),
    );
  }

  /// The player, then the session's log, then its debrief.
  Future<void> start(ScheduledSession session, {String? makesUp}) async {
    final ScaffoldMessengerState messenger = _messenger;
    final PlayerResult? result = await SessionPlayerPage.open(
      context,
      plan: session.plan,
      hrMax: _hrMax,
      lastSets: lastSetsOf(
        ref.read(sessionLogsProvider).value ?? const <SessionLog>[],
      ),
      inPounds: ref.read(trainingProfileProvider).value?.liftsInPounds ?? false,
    );
    if (result == null || !context.mounted) return;
    await _record(
      messenger,
      session,
      result.outcome,
      results: result.results,
      makesUp: makesUp,
      celebrate: true,
    );
  }

  /// A session done away from the player: how much of it, its log as today,
  /// then its debrief.
  Future<void> logWithoutPlayer(
    ScheduledSession session, {
    String? makesUp,
  }) async {
    final ScaffoldMessengerState messenger = _messenger;
    if (!_canWrite(messenger)) return;
    final SessionOutcome? outcome = await _sheet(
      () => LogOutcomeSheet.show(context, sessionTitle: session.plan.title),
    );
    if (outcome == null || !context.mounted) return;
    await _record(messenger, session, outcome, makesUp: makesUp);
  }

  /// A session the Watch reports finished: logged as done, then its debrief.
  Future<void> logFromWatch(ScheduledSession session) =>
      _record(_messenger, session, SessionOutcome.done);

  Future<void> _record(
    ScaffoldMessengerState messenger,
    ScheduledSession session,
    SessionOutcome outcome, {
    List<SetLog> results = const <SetLog>[],
    String? makesUp,
    bool celebrate = false,
  }) async {
    if (!_canWrite(messenger)) return;
    final SessionLog log = loggedSession(
      id: ref.read(trackerWritesProvider).newSessionLogID(),
      session: session,
      outcome: outcome,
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
    if (!context.mounted) return;
    _sayIfEased(messenger, log);
    if (outcome == SessionOutcome.skipped) return;
    await openDebrief(log.id, celebrate: celebrate);
  }

  /// An owed session as it was served, to do now: its log is planned for the
  /// day it was owed from and makes that entry up.
  Future<void> makeUp(OwedSession owed) async {
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    final SessionSnapshot? snapshot = owed.entry.snapshot;
    if (profile == null || snapshot == null) {
      go(TrainPlace.plan);
      return;
    }
    final DateTime day = owed.ref.day;
    final int minute = profile.trainAtMinute.clamp(0, 24 * 60 - 1);
    await preview(
      ScheduledSession(
        plan: planFromSnapshot(
          snapshot,
          coachMenu(profile.equipment, cardio: profile.cardio),
        ),
        at: DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60),
      ),
      makesUp: '${owed.ref}',
    );
  }

  Future<void> sendToWatch(ScheduledSession session) async {
    final ScaffoldMessengerState messenger = _messenger;
    final bool sent = await ref
        .read(trainWatchProvider.notifier)
        .preview(session);
    _say(messenger, sent ? sentToWatch : sendFailed);
  }

  Future<void> askWatch() async {
    final ScaffoldMessengerState messenger = _messenger;
    await ref.read(trainWatchProvider.notifier).ask();
    if (!ref.read(trainWatchProvider).allowed) _say(messenger, watchRefused);
  }

  // -------------------------------------------------------------------------
  // The inbox's answers.

  /// The next-morning check for [log]'s day.
  Future<void> askNextDay(SessionLog log) async {
    final ScaffoldMessengerState messenger = _messenger;
    if (!_canWrite(messenger)) return;
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    final Felt? answer = await _sheet(
      () =>
          NextDayCheckSheet.show(context, sessionTitle: logTitle(log, profile)),
    );
    if (answer == null || !context.mounted) return;
    final SessionLog updated = withNextDay(log, answer);
    if (!await _send(
      messenger,
      (TrackerWrites w) => w.updateSessionLog(updated),
      'Not saved: how you felt after training',
    )) {
      return;
    }
    ref.read(pendingTrainCheckProvider.notifier).markAnswered(log.id);
    if (context.mounted) _sayIfEased(messenger, updated, was: log);
  }

  // Said once when an answer moves the plan back a week; the engine holds
  // the week instead at the start week, in a lighter week or within a week
  // of the last drop, and then nothing is said.
  void _sayIfEased(
    ScaffoldMessengerState messenger,
    SessionLog log, {
    SessionLog? was,
  }) {
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    final List<SessionLog>? logs = ref.read(sessionLogsProvider).value;
    if (profile == null || logs == null || profile.startWeek == null) return;
    final DateTime now = clock.now();
    final List<SessionLog> others = <SessionLog>[
      for (final SessionLog l in logs)
        if (l.id != log.id) l,
    ];
    int week(SessionLog? with_) => trainState(
      profile: profile,
      logs: <SessionLog>[...others, ?with_],
      now: now,
    ).week;
    if (week(log) < week(was)) _say(messenger, droppedBack);
  }

  /// The first-run question, then the plan from the week chosen.
  Future<void> askPlacement() async {
    final int? week = await _sheet(() => PlacementSheet.show(context));
    if (week == null || !context.mounted) return;
    await _moveTo(week, say: false);
  }

  /// One week on in the table programme.
  Future<void> moveUp() async {
    final TrainState? state = ref.read(trainStateProvider).value;
    if (state == null || state.week >= programmeWeeks()) return;
    await _moveTo(state.week + 1, say: true);
  }

  Future<void> _moveTo(int week, {required bool say}) async {
    final ScaffoldMessengerState messenger = _messenger;
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    if (profile == null) return;
    final bool saved = await setup.saveTrainingProfile(
      ref,
      messenger,
      movedToWeek(profile, week, clock.now()),
    );
    if (saved && say) _say(messenger, movedUp(week));
  }

  /// The Health wording to agree to again: sharing what it now says, or no
  /// Health at all.
  Future<void> askHealthAgain() async {
    final ScaffoldMessengerState messenger = _messenger;
    final bool? share = await _sheet(
      () => HealthAgainSheet.show(
        context,
        disclosure: setup.TrainSettingsPage.healthDisclosure,
      ),
    );
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    if (share == null || profile == null || !context.mounted) return;
    await setup.saveTrainingProfile(
      ref,
      messenger,
      share
          ? profile.copyWith(
              coachSeesHealth: true,
              coachHealthSeen: coachHealthWords,
            )
          : profile.copyWith(coachSeesHealth: false),
    );
  }

  // -------------------------------------------------------------------------
  // The plan.

  /// Asks which session moves where and writes the move to the coach's
  /// state, as the coach's own `move_session` is written: the week it
  /// touches is kept from then on, the move can be undone until midnight,
  /// and the chat is told.
  Future<void> moveSession({ScheduledSession? initial}) async {
    final ScaffoldMessengerState messenger = _messenger;
    final TrainingProfile? profile = ref.read(trainingProfileProvider).value;
    final List<SessionLog>? logs = ref.read(sessionLogsProvider).value;
    final User? user = ref.read(userProvider).value;
    final List<ScheduledSession> ahead =
        ref.read(upcomingSessionsProvider).value ?? const <ScheduledSession>[];
    if (profile == null || logs == null || user == null || ahead.isEmpty) {
      return;
    }
    if (!_canWrite(messenger)) return;
    final DateTime now = clock.now();
    final DateTime today = startOfDay(now);
    final ({ScheduledSession session, DateTime to})? choice = await _sheet(
      () => MoveSessionSheet.show(
        context,
        sessions: ahead,
        days: <DateTime, int>{
          for (int i = 0; i < 7; i++)
            addDays(today, i): ahead
                .where(
                  (ScheduledSession s) => startOfDay(s.at) == addDays(today, i),
                )
                .length,
        },
        today: today,
        initial: initial,
      ),
    );
    final SessionRef? from = SessionRef.parse(choice?.session.ref);
    if (choice == null || from == null) return;

    final CoachMenu menu = coachMenu(profile.equipment, cardio: profile.cardio);
    final CoachStore store = ref.read(coachStoreProvider);
    Applied? applied;
    try {
      await store.update(user.uid, (CoachState current) {
        final Applied a = applyActions(
          state: current,
          actions: <CoachAction>[MoveSession(session: from, to: choice.to)],
          menu: menu,
          now: now,
          table: upcoming(
            profile: profile,
            logs: logs,
            readiness: ref.read(readinessProvider),
            now: now,
            days: planAheadDays + 1,
          ),
          logs: logs,
          newMessageId: store.newMessageId,
          loads: coachLoads(profile.kit),
        );
        applied = a;
        return a.state;
      });
    } on CoachStateRefused {
      _say(messenger, moveFailed);
      return;
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while moving a training session');
      _say(messenger, moveFailed);
      return;
    }
    final ActionOutcome? outcome = applied?.outcomes.firstOrNull;
    if (outcome == null || !outcome.applied) {
      _say(messenger, outcome?.reason == 'per_day' ? moveFull : moveFailed);
      return;
    }
    final String said = outcome.summary ?? 'Moved';
    await store.addMessage(
      user.uid,
      CoachMessage(role: MessageRole.event, at: clock.now(), text: said),
    );
    _say(messenger, '$said.');
  }

  /// Takes back one of the changes to the plan.
  Future<void> undo(String id) async {
    final ScaffoldMessengerState messenger = _messenger;
    final String? refused = await ref.read(coachTalkProvider).undo(id);
    if (refused != null) {
      _say(messenger, refused == 'offline' ? moveFailed : undoFailed);
    }
  }
}

/// The load each step of [plan] starts at, by its index among the plan's
/// steps (warm-up, each group's steps once, cool-down): the coach's own
/// figure, else the last one logged for the exercise, set to the nearest
/// load the person's kit holds. Steps with nothing to say are left out.
Map<int, double> plannedLoads(
  SessionPlan plan,
  KitLoads? kit,
  Map<String, LastSet> lastSets,
) {
  final List<Block> steps = <Block>[
    ...plan.warmup,
    for (final BlockGroup g in plan.groups) ...g.blocks,
    ...plan.cooldown,
  ];
  return <int, double>{
    for (final (int i, Block b) in steps.indexed)
      if (startingLoad(
            loadsFor(b.load, kit),
            stepKg: b.kg,
            lastKg: b.load == null ? null : lastSets[b.variant]?.kg,
          )
          case final double kg)
        i: kg,
  };
}
