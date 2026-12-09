// Train's home as one value: everything Today and Plan draw, read from the
// plan, the logs, the coach's state and the Watch in one place.

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/actions.dart' show mondayOf;
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/heart.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/intake/intake_card.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/widgets/train_words.dart';

final FutureProvider<bool> _liveWatchProvider = FutureProvider<bool>((
  ref,
) async {
  final LiveWorkout? live = ref.watch(liveWorkoutProvider);
  if (live == null) return false;
  return await live.availability() == LiveAvailability.ready;
});

/// Whether starting a session here starts the workout on the Watch too.
/// False until the Watch has answered.
final Provider<bool> liveWatchReadyProvider = Provider<bool>(
  (ref) => ref.watch(_liveWatchProvider).value ?? false,
);

/// A change to the plan that can still be taken back.
typedef PlanChange = ({String id, String summary});

/// Where the person is in what they are following: the coach's block, else
/// the table programme.
class ProgrammePlace {
  const ProgrammePlace({
    required this.week,
    required this.weeks,
    this.phase,
    this.phaseIndex,
    this.phases,
    this.goal,
    this.lighterWeek = false,
    this.canMoveUp = false,
  });

  final int week;
  final int weeks;

  /// The block's phase this week falls in, by name, with its place among
  /// the block's phases; null in the table programme.
  final String? phase;
  final int? phaseIndex;
  final int? phases;
  final String? goal;
  final bool lighterWeek;

  /// The table programme, below its last week: "Too easy? Move up a week".
  final bool canMoveUp;
}

class TrainHome {
  const TrainHome({
    required this.profile,
    required this.logs,
    required this.now,
    required this.ahead,
    required this.week,
    required this.nextWeek,
    required this.inbox,
    required this.programme,
    required this.coachUsable,
    required this.coachRuns,
    required this.coachWroteWeek,
    required this.coachWroteNext,
    required this.canMove,
    required this.changes,
    required this.commitments,
    required this.owed,
    required this.stats,
    required this.coachLine,
    required this.messages,
    required this.snacks,
    required this.stairs,
  });

  final TrainingProfile profile;
  final List<SessionLog> logs;
  final DateTime now;

  /// What is still to do, from today, seven days.
  final List<ScheduledSession> ahead;

  /// Monday to Sunday of this week.
  final List<PlanDay> week;

  /// Next week's sessions: the coach's where it has written them, else the
  /// programme's at this week's level; null while the coach, who writes the
  /// weeks, has not written that one.
  final List<PlanDay>? nextWeek;
  final List<InboxItem> inbox;
  final ProgrammePlace? programme;

  /// The coach can be talked to from this device.
  final bool coachUsable;
  final bool coachRuns;

  /// This week's sessions are the coach's own, not the table's.
  final bool coachWroteWeek;

  /// Next week's sessions are the coach's own too.
  final bool coachWroteNext;

  /// A session can be moved from here.
  final bool canMove;
  final List<PlanChange> changes;
  final List<CommitmentView> commitments;
  final List<OwedSession> owed;
  final CoachStats? stats;

  /// The coach's latest words to the person.
  final CoachMessage? coachLine;

  /// The chat's newest messages, newest first.
  final List<CoachMessage> messages;
  final int snacks;
  final ({int perDay, int daysPerWeek})? stairs;

  DateTime get today => startOfDay(now);
  CoachMenu get menu => coachMenu(profile.equipment, cardio: profile.cardio);
  int get hrMaxNow => hrMax(profile.birthYear, now);

  List<ScheduledSession> get todays => <ScheduledSession>[
    for (final ScheduledSession s in ahead)
      if (sameDay(s.at, today)) s,
  ];

  /// The first session after today.
  ScheduledSession? get next =>
      ahead.where((ScheduledSession s) => !sameDay(s.at, today)).firstOrNull;

  /// Today's logs, newest first.
  List<SessionLog> get loggedToday => <SessionLog>[
    for (final SessionLog l in logs)
      if (sameDay(l.loggedAt ?? l.plannedFor, today)) l,
  ];

  /// Today's session as done, once nothing of today is left to do.
  SessionLog? get doneToday => todays.isNotEmpty
      ? null
      : loggedToday
            .where((SessionLog l) => l.outcome != SessionOutcome.skipped)
            .firstOrNull;

  /// The inbox as Today lists and counts it: without what its hero already
  /// asks (where to start, how today's session went).
  List<InboxItem> get waiting {
    final String? done = doneToday?.id;
    return <InboxItem>[
      for (final InboxItem item in inbox)
        if (item.kind != InboxKind.placement &&
            !(item.kind == InboxKind.debrief &&
                done != null &&
                item.log?.id == done))
          item,
    ];
  }

  /// The coach's words after [log], if it has spoken since.
  CoachMessage? debriefOf(SessionLog log) {
    final DateTime? at = log.loggedAt;
    if (at == null) return null;
    return messages
        .where(
          (CoachMessage m) =>
              m.role == MessageRole.coach &&
              m.trigger == CoachTrigger.afterSession &&
              !m.at.isBefore(at),
        )
        .lastOrNull;
  }
}

// The state fields a change to the plan touches (apply.dart's own list).
const Set<String> _planFields = <String>{'weeks', 'ledger', 'moves'};

ProgrammePlace? _programme(
  TrainingProfile profile,
  TrainState? state,
  CoachState? coach,
  DateTime today,
) {
  final TrainingBlock? block = coach?.block;
  if (block != null) {
    final int week = block.weekOf(today);
    if (week >= 1 && week <= block.weeks) {
      final BlockPhase? phase = block.phaseOf(week);
      return ProgrammePlace(
        week: week,
        weeks: block.weeks,
        phase: phase?.name,
        phaseIndex: phase == null ? null : block.phases.indexOf(phase) + 1,
        phases: block.phases.length,
        goal: block.goal,
      );
    }
  }
  if (state == null || profile.startWeek == null) return null;
  final bool coachRuns = coach?.runsPlan ?? false;
  return ProgrammePlace(
    week: state.week,
    weeks: programmeWeeks(),
    lighterWeek: state.lighterWeek,
    canMoveUp: !coachRuns && state.week < programmeWeeks(),
  );
}

/// Loading until the profile and the logs have answered; null before Train
/// is set up.
final trainHomeProvider = Provider.autoDispose<AsyncValue<TrainHome?>>((ref) {
  ref.watch(todayProvider);
  final AsyncValue<TrainingProfile?> profile = ref.watch(
    trainingProfileProvider,
  );
  final AsyncValue<List<SessionLog>> logs = ref.watch(sessionLogsProvider);
  if (profile is AsyncError<TrainingProfile?>) {
    return AsyncError<TrainHome?>(profile.error, profile.stackTrace);
  }
  if (logs is AsyncError<List<SessionLog>>) {
    return AsyncError<TrainHome?>(logs.error, logs.stackTrace);
  }
  if (!profile.hasValue || !logs.hasValue) {
    return const AsyncLoading<TrainHome?>();
  }
  final TrainingProfile? p = profile.value;
  if (p == null) return const AsyncData<TrainHome?>(null);
  final List<SessionLog> l = logs.value!;

  final DateTime now = clock.now();
  final DateTime today = startOfDay(now);
  final CoachState? coach = ref.watch(coachStateProvider).value;
  final TrainState? state = ref.watch(trainStateProvider).value;
  final RewardsView? rewards = ref.watch(rewardsViewProvider).value;
  final TrainWatchState watch = ref.watch(trainWatchProvider);
  final bool coachUsable = ref.watch(coachCallProvider) != null;
  final List<CoachMessage> messages = <CoachMessage>[
    for (final StoredMessage m
        in ref.watch(coachMessagesProvider).value ?? const <StoredMessage>[])
      m.message,
  ];
  final List<ScheduledSession> ahead =
      ref.watch(upcomingSessionsProvider).value ?? const <ScheduledSession>[];
  final CoachMenu menu = coachMenu(p.equipment, cardio: p.cardio);
  final List<AuthoredWeek> authored = coach?.weeks ?? const <AuthoredWeek>[];
  final bool coachRuns = coach?.runsPlan ?? false;
  final List<OwedSession> owed = rewards?.owed ?? const <OwedSession>[];
  final List<CommitmentView> commitments = <CommitmentView>[
    for (final CommitmentView c
        in rewards?.report.commitments ?? const <CommitmentView>[])
      if (c.commitment.status == CommitStatus.open) c,
  ];

  final DateTime monday = mondayOf(today);
  final List<PlanDay> week = planWeek(
    monday: monday,
    now: now,
    profile: p,
    logs: l,
    ahead: ahead,
    menu: menu,
    statuses: rewards?.report.statuses ?? const <(LedgerEntry, EntryStatus)>[],
    owed: owed,
    authored: authored,
  );
  final DateTime nextMonday = addDays(monday, 7);
  final List<PlanDay>? nextWeek =
      coachRuns && authoredWeekFor(authored, nextMonday) == null
      ? null
      : planWeek(
          monday: nextMonday,
          now: now,
          profile: p,
          logs: l,
          ahead: upcoming(
            profile: p,
            logs: l,
            readiness: const Readiness.unknown(),
            now: now,
            days: daysBetween(today, nextMonday) + 7,
            authored: authored,
            menu: menu,
            coachRuns: coachRuns,
          ),
          menu: menu,
          authored: authored,
        );

  final List<ScheduledSession> yesterdays = p.startWeek == null
      ? const <ScheduledSession>[]
      : upcoming(
          profile: p,
          logs: l,
          readiness: const Readiness.unknown(),
          now: now.subtract(const Duration(days: 1)),
          days: 1,
          authored: authored,
          menu: menu,
        );

  return AsyncData<TrainHome?>(
    TrainHome(
      profile: p,
      logs: l,
      now: now,
      ahead: ahead,
      week: week,
      nextWeek: nextWeek,
      inbox: inboxOf(
        profile: p,
        logs: l,
        now: now,
        finishedOnWatch: finishedOnWatch(
          completed: watch.completed,
          candidates: <ScheduledSession>[
            for (final ScheduledSession s in ahead)
              if (sameDay(s.at, today)) s,
            ...yesterdays,
          ],
          logs: l,
        ),
        owed: owed,
        commitments: commitments,
        intake: coachUsable
            ? intakeCardState(coach?.intake ?? const CoachState().intake, now)
            : null,
        weekToStart:
            coachUsable &&
            coachRuns &&
            p.startWeek != null &&
            authoredWeekFor(authored, weekToPlanAt(now)) == null,
        watchAsk: watch.available && !watch.asked,
      ),
      programme: _programme(p, state, coach, today),
      coachUsable: coachUsable,
      coachRuns: coachRuns,
      coachWroteWeek:
          (authoredWeekFor(authored, today)?.setAt.millisecondsSinceEpoch ??
              0) >
          0,
      coachWroteNext: authoredWeekFor(authored, nextMonday) != null,
      canMove: (coach?.writable ?? true) && ahead.isNotEmpty,
      changes: <PlanChange>[
        for (final UndoRecord u
            in (coach?.undos ?? const <UndoRecord>[]).reversed)
          if (u.until.isAfter(now) && u.changes.keys.any(_planFields.contains))
            (id: u.id, summary: u.summary),
      ],
      commitments: commitments,
      owed: owed,
      stats: rewards?.stats,
      coachLine: messages
          .where((CoachMessage m) => m.role == MessageRole.coach)
          .firstOrNull,
      messages: messages,
      snacks: state == null ? 0 : snacksPerDay(state.week),
      stairs: state == null ? null : stairSnacks(state.week),
    ),
  );
});
