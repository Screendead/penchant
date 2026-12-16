// What Train does at each open (docs/fitness/coach-contract.md, "Proactive
// turns" and "Closing days"): closes the days since the last open into the
// ledger, stores the medals and high-water marks that brings, and, while the
// coach runs the plan, starts one turn with no words from the person for
// whatever occasions are due.

import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:tracker/data/day.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/actions.dart' show CheckInTopic, mondayOf;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/debrief/debrief_ask.dart'
    show DebriefAsk, debriefAsksProvider;
import 'package:tracker/train/debrief/debrief_facts.dart' show wantsFeedback;
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart' show snapshotOf, variantName;
import 'package:tracker/train/rewards/award_moment.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/train_notices.dart';

/// The device's own cap; the server's 60 a day covers these and the
/// person's messages together.
const int maxProactiveTurnsPerDay = 6;

/// The server takes at most this many triggers in one turn.
const int maxTriggersPerTurn = 4;

const Set<CoachTrigger> proactiveTriggers = <CoachTrigger>{
  CoachTrigger.afterSession,
  CoachTrigger.weekStart,
  CoachTrigger.verdictDue,
  CoachTrigger.quiet,
  CoachTrigger.checkIn,
  CoachTrigger.intakeDone,
};

/// The Sunday 17:00 that opens a week's verdict, and the next week's start.
DateTime verdictOpensAt(DateTime monday) =>
    DateTime(monday.year, monday.month, monday.day + 6, 17);

/// The Monday of the week whose verdict is due at [now]: this week from
/// Sunday 17:00, last week all Monday; otherwise null.
DateTime? verdictWeekAt(DateTime now) {
  final DateTime today = startOfDay(now);
  final DateTime monday = mondayOf(today);
  if (today.weekday == DateTime.sunday &&
      !now.isBefore(verdictOpensAt(monday))) {
    return monday;
  }
  if (today.weekday == DateTime.monday) return addDays(monday, -7);
  return null;
}

/// The week a `weekStart` turn plans at [now]: next week from Sunday 17:00,
/// otherwise this one.
DateTime weekToPlanAt(DateTime now) {
  final DateTime monday = mondayOf(startOfDay(now));
  return now.isBefore(verdictOpensAt(monday)) ? monday : addDays(monday, 7);
}

/// One proactive turn to start.
class ProactiveTurn {
  const ProactiveTurn(
    this.triggers, {
    this.checkIns = const <PendingCheckIn>[],
  });

  final List<CoachTrigger> triggers;

  /// The check-ins this turn answers, cleared from the state with its reply.
  final List<PendingCheckIn> checkIns;

  CheckInTopic? get checkInTopic => triggers.contains(CoachTrigger.checkIn)
      ? (checkIns.isEmpty ? CheckInTopic.general : checkIns.first.topic)
      : null;

  TurnAsk get ask =>
      TurnAsk(triggers: triggers, checkInTopic: checkInTopic, clears: checkIns);
}

/// The turn due at [now], or null. [messages] are the chat's latest, any
/// order; [failedToday] counts turns tried today that wrote nothing.
/// [tapped] is a coach notice's trigger, due whatever the clock says.
///
/// An occasion counts as done once any proactive coach message is written
/// on or after its start, since one turn answers every trigger due with it.
///
/// While a session still waits for the person's word on it
/// ([wantsFeedback]), only a tapped notice is due: the debrief asks the
/// session's turn once they have answered, and a turn before then would
/// answer it unheard.
ProactiveTurn? dueTurn({
  required CoachState state,
  required List<CoachMessage> messages,
  required List<SessionLog> logs,
  required DateTime now,
  required int trainAtMinute,
  int failedToday = 0,
  CoachTrigger? tapped,
}) {
  if (!state.runsPlan) return null;
  final DateTime today = startOfDay(now);
  final List<CoachMessage> proactive = <CoachMessage>[
    for (final CoachMessage m in messages)
      if (m.role == MessageRole.coach && proactiveTriggers.contains(m.trigger))
        m,
  ];
  final int turnsToday =
      proactive.where((CoachMessage m) => !m.at.isBefore(today)).length +
      failedToday;
  if (turnsToday >= maxProactiveTurnsPerDay) return null;

  bool doneSince(DateTime start) =>
      proactive.any((CoachMessage m) => !m.at.isBefore(start));
  DateTime? lastCoachAt;
  for (final CoachMessage m in messages) {
    if (m.role != MessageRole.coach) continue;
    if (lastCoachAt == null || m.at.isAfter(lastCoachAt)) lastCoachAt = m.at;
  }

  final Set<CoachTrigger> due = <CoachTrigger>{?tapped};
  if (logs.any((SessionLog l) => wantsFeedback(l, now, messages))) {
    return tapped == null ? null : ProactiveTurn(<CoachTrigger>[tapped]);
  }

  final DateTime? finished = state.intake.reaskedAt ?? state.intake.finishedAt;
  if (finished != null &&
      (lastCoachAt == null || lastCoachAt.isBefore(finished))) {
    due.add(CoachTrigger.intakeDone);
  }

  final List<PendingCheckIn> checkIns = <PendingCheckIn>[
    for (final PendingCheckIn c in state.checkIns)
      if (!c.at.isAfter(now)) c,
  ]..sort((PendingCheckIn a, PendingCheckIn b) => a.at.compareTo(b.at));
  if (checkIns.isNotEmpty) due.add(CoachTrigger.checkIn);

  if (verdictWeekAt(now) case final DateTime week
      when !state.verdicts.any((VerdictRecord v) => v.week == week) &&
          !doneSince(verdictOpensAt(week))) {
    due.add(CoachTrigger.verdictDue);
  }

  final DateTime toPlan = weekToPlanAt(now);
  final bool authored = state.weeks.any(
    (AuthoredWeek w) =>
        w.weekStart == toPlan && w.setAt.millisecondsSinceEpoch > 0,
  );
  if (!authored && !doneSince(verdictOpensAt(addDays(toPlan, -7)))) {
    due.add(CoachTrigger.weekStart);
  }

  if (lastCoachAt ?? state.takenOverAt case final DateTime since
      when logs.any(
        (SessionLog l) => !l.isSnack && (l.loggedAt?.isAfter(since) ?? false),
      )) {
    due.add(CoachTrigger.afterSession);
  }

  if (state.lastContactAt case final DateTime last
      when !now.isBefore(coachQuietAt(last, trainAtMinute))) {
    due.add(CoachTrigger.quiet);
  }

  if (due.isEmpty) return null;
  final List<CoachTrigger> ordered = <CoachTrigger>[
    for (final CoachTrigger t in const <CoachTrigger>[
      CoachTrigger.intakeDone,
      CoachTrigger.checkIn,
      CoachTrigger.verdictDue,
      CoachTrigger.weekStart,
      CoachTrigger.afterSession,
      CoachTrigger.quiet,
    ])
      if (due.contains(t)) t,
  ];
  return ProactiveTurn(
    ordered.take(maxTriggersPerTurn).toList(),
    checkIns: checkIns,
  );
}

/// Each day's sessions as they stood that day: the coach's week where it
/// wrote one, otherwise the table as served on the morning of that day.
DayPlan dayPlanFor({
  required TrainingProfile profile,
  required List<SessionLog> logs,
  required List<AuthoredWeek> weeks,
}) => (DateTime day) {
  if (authoredWeekFor(weeks, day) case final AuthoredWeek w) {
    return <PlannedSession>[
      for (final PlannedSession s in w.sessions)
        if (s.ref.day == day) s,
    ];
  }
  // Logs of the day itself would hide its sessions as already done.
  final List<SessionLog> before = <SessionLog>[
    for (final SessionLog l in logs)
      if (startOfDay(l.plannedFor).isBefore(day)) l,
  ];
  return <PlannedSession>[
    for (final ScheduledSession t in upcoming(
      profile: profile,
      logs: before,
      readiness: const Readiness.unknown(),
      now: day,
      days: 1,
    ))
      if (SessionRef.parse(t.ref) case final SessionRef ref)
        if (snapshotOf(t.plan) case final SessionSnapshot snap)
          PlannedSession(ref, snap),
  ];
};

/// What an open writes to the state.
class OpenEdit {
  const OpenEdit(this.state, this.newMedals);

  final CoachState state;
  final List<MedalAward> newMedals;
}

/// [state] with the days closed through yesterday, served snapshots
/// dropped, new medals and high-water marks stored, and, when [contact],
/// [now] as the last contact. The first close starts at
/// [CoachState.takenOverAt], or with none, today: nothing before it counts.
OpenEdit openEdit(
  CoachState state, {
  required DayPlan planFor,
  required List<LogFact> logs,
  required Set<SessionRef> servedRefs,
  required DateTime now,
  required bool contact,
  double? workoutKm,
  List<HealthWorkout>? workouts,
}) {
  final DateTime? anchor = state.takenOverAt;
  final ({List<LedgerEntry> ledger, DateTime? closedThrough}) closed =
      state.closedThrough == null && anchor == null
      ? (ledger: state.ledger, closedThrough: addDays(startOfDay(now), -1))
      : closeDays(state, planFor, now, createdAt: anchor ?? now);
  CoachState s = state.copyWith(
    ledger: pruneSnapshots(closed.ledger, servedRefs),
    closedThrough: closed.closedThrough,
  );
  if (workouts != null) {
    s = recordWorkouts(s, workouts, since: workoutsSince(s, now));
  }
  s = settleCommitments(s, logs, now);
  final RewardsReport report = rewardsReport(
    state: s,
    logs: logs,
    now: now,
    workoutKm: workoutKm,
    nameOf: (String id) => variantName(id) ?? id,
  );
  return OpenEdit(
    s.copyWith(
      medals: <MedalAward>[...s.medals, ...report.newMedals],
      longestStreak: math.max(s.longestStreak, report.longestStreak),
      bestLevel: math.max(s.bestLevel, report.bestLevel),
      lastContactAt: contact ? now : null,
    ),
    report.newMedals,
  );
}

/// Workouts are kept from when the ledger began, and at most 60 days back.
DateTime workoutsSince(CoachState s, DateTime now) {
  final DateTime floor = addDays(startOfDay(now), -60);
  final DateTime begin = startOfDay(
    s.takenOverAt ?? s.ledger.firstOrNull?.ref.day ?? now,
  );
  return begin.isBefore(floor) ? floor : begin;
}

bool _sameRecord(CoachState a, CoachState b) =>
    a.closedThrough == b.closedThrough &&
    a.workouts.length == b.workouts.length &&
    a.nextWorkout == b.nextWorkout &&
    a.commitments
            .where((Commitment c) => c.status == CommitStatus.open)
            .length ==
        b.commitments
            .where((Commitment c) => c.status == CommitStatus.open)
            .length &&
    a.ledger.length == b.ledger.length &&
    a.medals.length == b.medals.length &&
    a.longestStreak == b.longestStreak &&
    a.bestLevel == b.bestLevel &&
    a.ledger.where((LedgerEntry e) => e.snapshot != null).length ==
        b.ledger.where((LedgerEntry e) => e.snapshot != null).length;

/// The first value [provider] settles on, or null on an error or after
/// [wait].
Future<T?> settledValue<T>(
  Ref ref,
  ProviderListenable<AsyncValue<T>> provider, {
  Duration wait = const Duration(seconds: 15),
}) {
  final Completer<T?> done = Completer<T?>();
  final ProviderSubscription<AsyncValue<T>> sub = ref.listen<AsyncValue<T>>(
    provider,
    (AsyncValue<T>? _, AsyncValue<T> next) {
      if (done.isCompleted || next.isLoading && !next.hasValue) return;
      done.complete(next.hasError ? null : next.value);
    },
    fireImmediately: true,
  );
  final Timer timer = Timer(wait, () {
    if (!done.isCompleted) done.complete(null);
  });
  return done.future.whenComplete(() {
    timer.cancel();
    sub.close();
  });
}

/// Award moments waiting to be shown, oldest first. Train shows them.
final awardQueueProvider = NotifierProvider<AwardQueue, List<AwardMomentData>>(
  AwardQueue.new,
);

class AwardQueue extends Notifier<List<AwardMomentData>> {
  @override
  List<AwardMomentData> build() => const <AwardMomentData>[];

  void add(Iterable<AwardMomentData> awards) {
    if (awards.isEmpty) return;
    state = <AwardMomentData>[...state, ...awards];
  }

  AwardMomentData? take() {
    if (state.isEmpty) return null;
    final AwardMomentData first = state.first;
    state = state.sublist(1);
    return first;
  }
}

/// A proactive turn running or failed, for the chat.
class ProactiveView {
  const ProactiveView({this.running = false, this.ask, this.failure});

  final bool running;

  /// The turn running, or the one that failed, for Retry.
  final TurnAsk? ask;
  final TalkFailure? failure;
}

/// What started a recording of the coach's state.
enum CoachOpenBy {
  /// An open of Train or a tapped coach notice, which may start a turn.
  open,

  /// Launch, resume or midnight: the days closed, no turn.
  close,

  /// A message the person is about to send.
  message,
}

/// How a recording of the coach's state ended, as its `coach.open` event
/// says.
enum CoachOpenOutcome {
  written,

  /// Nothing new to write.
  unchanged,
  noUser,

  /// No coach state, or it did not settle.
  noState,
  notWritable,
  profileUnsettled,
  logsUnsettled,
  noStore,
  storeRefused,
  storeThrew,
  storeTimeout,

  /// The coach went away mid-way (sign-out).
  gone,
}

/// How Health's workouts read went for one recording.
enum CoachHealthRead {
  ok,

  /// Health could not say: not this platform, or the channel answered an
  /// error.
  none,
  threw,
  timeout,

  /// Not asked: the recording stopped before it.
  notAsked,
}

/// How long a recording waits for Health's channel, and for each write, so
/// that no recording stays in flight for good.
const Duration coachHealthWait = Duration(seconds: 10);
const Duration coachWriteWait = Duration(seconds: 20);

/// How long a message waits for the coach's state to catch up with Health
/// before it goes with the state as stored.
const Duration turnRefreshWait = Duration(seconds: 5);

final proactiveCoachProvider = NotifierProvider<ProactiveCoach, ProactiveView>(
  ProactiveCoach.new,
);

typedef _Recorded = ({CoachState? written, ProactiveTurn? turn});

class ProactiveCoach extends Notifier<ProactiveView> {
  bool _opening = false;
  bool _closing = false;
  bool _openNext = false;
  CoachTrigger? _waitingTap;
  DateTime? _failedDay;
  int _failed = 0;

  // The recording in flight, open's or closeDays', to the state it wrote.
  Future<CoachState?>? _recording;

  @override
  ProactiveView build() => const ProactiveView();

  /// The failed turn was retried from the chat.
  void clearFailure() => state = const ProactiveView();

  /// Runs at each open of Train, and for a tapped coach notice. Without
  /// [turn] it closes the days and stores the medals but starts no turn:
  /// the debrief of a session just logged asks for its own.
  Future<void> open({CoachTrigger? tapped, bool turn = true}) async {
    if (_opening) {
      _waitingTap = tapped ?? _waitingTap;
      return;
    }
    if (_closing) {
      _waitingTap = tapped ?? _waitingTap;
      _openNext = _openNext || turn;
      return;
    }
    _opening = true;
    try {
      final _Recorded r = await _tracked(CoachOpenBy.open, tapped, turn);
      if (r.turn case final ProactiveTurn t) await _runTurn(t, r.written);
    } catch (e, stack) {
      reportError(e, stack, context: 'while opening the coach');
    } finally {
      _opening = false;
    }
    final CoachTrigger? next = _waitingTap;
    _waitingTap = null;
    if (next != null && ref.mounted) await open(tapped: next);
  }

  /// Closes the days since the last open and records Health's new workouts,
  /// so that what Today says is owed is true, with nothing sent to the
  /// coach: no turn, and no contact with it. The state it wrote, or null
  /// when it wrote none.
  Future<CoachState?> closeDays() => _closeDays(CoachOpenBy.close);

  /// Before each turn the person starts, since a workout that reached
  /// Health while the app stayed open is otherwise missing from what the
  /// coach is told: waits for a recording already in flight, then records
  /// again, within [turnRefreshWait] in all. The newest state written, or
  /// null when none was.
  Future<CoachState?> refreshForTurn() async {
    final Stopwatch watch = Stopwatch()..start();
    CoachState? written;
    if (_recording case final Future<CoachState?> pending) {
      written = await pending.timeout(turnRefreshWait, onTimeout: () => null);
      if (_recording != null) return written;
    }
    final Duration left = turnRefreshWait - watch.elapsed;
    if (left <= Duration.zero || !ref.mounted) return written;
    final CoachState? again = await _closeDays(
      CoachOpenBy.message,
    ).timeout(left, onTimeout: () => null);
    return again ?? written;
  }

  Future<CoachState?> _closeDays(CoachOpenBy by) async {
    if (_opening || _closing) return null;
    _closing = true;
    CoachState? written;
    try {
      written = (await _tracked(by, null, false)).written;
    } catch (e, stack) {
      reportError(e, stack, context: 'while closing the coach’s days');
    } finally {
      _closing = false;
    }
    final CoachTrigger? tapped = _waitingTap;
    if ((tapped != null || _openNext) && ref.mounted) {
      _waitingTap = null;
      _openNext = false;
      unawaited(open(tapped: tapped));
    }
    return written;
  }

  Future<_Recorded> _tracked(CoachOpenBy by, CoachTrigger? tapped, bool ask) {
    final Future<_Recorded> run = _record(by, tapped, ask);
    final Future<CoachState?> written = run.then(
      (_Recorded r) => r.written,
      onError: (Object _) => null,
    );
    _recording = written;
    unawaited(
      written.whenComplete(() {
        if (identical(_recording, written)) _recording = null;
      }),
    );
    return run;
  }

  /// Closes the days, records Health's workouts and the medals that brings,
  /// and works out the turn due; one `coach.open` event says how it went.
  Future<_Recorded> _record(
    CoachOpenBy by,
    CoachTrigger? tapped,
    bool ask,
  ) async {
    final Stopwatch watch = Stopwatch()..start();
    CoachOpenOutcome outcome = CoachOpenOutcome.gone;
    CoachHealthRead health = CoachHealthRead.notAsked;
    List<HealthWorkout>? rows;
    int fresh = 0;
    int stored = -1;
    try {
      final bool contact = by == CoachOpenBy.open;
      const _Recorded nothing = (written: null, turn: null);
      final String? uid = ref.read(userProvider).value?.uid;
      if (uid == null) {
        outcome = CoachOpenOutcome.noUser;
        return nothing;
      }
      final CoachState? read = await settledValue<CoachState?>(
        ref,
        coachStateProvider,
      );
      if (!ref.mounted) return nothing;
      if (read == null) {
        outcome = CoachOpenOutcome.noState;
        return nothing;
      }
      if (!read.writable) {
        outcome = CoachOpenOutcome.notWritable;
        return nothing;
      }
      final TrainingProfile? profile = await settledValue<TrainingProfile?>(
        ref,
        trainingProfileProvider,
      );
      if (!ref.mounted) return nothing;
      if (profile == null) {
        outcome = CoachOpenOutcome.profileUnsettled;
        return nothing;
      }
      final List<SessionLog>? logs = await settledValue(
        ref,
        everySessionLogProvider,
      );
      if (!ref.mounted) return nothing;
      if (logs == null) {
        outcome = CoachOpenOutcome.logsUnsettled;
        return nothing;
      }
      final CoachStore store;
      try {
        store = ref.read(coachStoreProvider);
      } catch (_) {
        outcome = CoachOpenOutcome.noStore;
        return nothing;
      }
      final List<StoredMessage> messages =
          await settledValue(ref, coachMessagesProvider) ??
          const <StoredMessage>[];
      if (!ref.mounted) return nothing;
      final CoachTalk talk = ref.read(coachTalkProvider);
      final DateTime now = clock.now();
      final DateTime today = startOfDay(now);
      if (_failedDay != today) {
        _failedDay = today;
        _failed = 0;
      }
      final ProactiveTurn? turn =
          !ask || _turnTaken(talk) || ref.read(coachCallProvider) == null
          ? null
          : dueTurn(
              state: read,
              messages: <CoachMessage>[
                for (final StoredMessage m in messages) m.message,
              ],
              logs: logs,
              now: now,
              trainAtMinute: profile.trainAtMinute,
              failedToday: _failed,
              tapped: tapped,
            );

      final DayPlan planFor = dayPlanFor(
        profile: profile,
        logs: logs,
        weeks: read.weeks,
      );
      final List<LogFact> facts = logFacts(logs);
      final Set<SessionRef> served = <SessionRef>{
        for (final SessionLog l in logs)
          if (l.served != null)
            if (SessionRef.parse(l.ref) case final SessionRef r) r,
      };
      final double? km = await _workoutKm(read, now);
      final (List<HealthWorkout>? found, CoachHealthRead how) = await _workouts(
        read,
        now,
      );
      rows = found;
      health = how;
      OpenEdit edit(CoachState s) => openEdit(
        s,
        planFor: planFor,
        logs: facts,
        servedRefs: served,
        now: now,
        contact: contact && s.runsPlan,
        workoutKm: km,
        workouts: found,
      );
      final OpenEdit preview = edit(read);
      fresh = preview.state.nextWorkout - read.nextWorkout;
      stored = preview.state.workouts.length;
      List<MedalAward> medals = const <MedalAward>[];
      CoachState? written;
      outcome = CoachOpenOutcome.unchanged;
      if (contact && read.runsPlan || !_sameRecord(read, preview.state)) {
        try {
          written = await store
              .update(uid, (CoachState current) {
                final OpenEdit e = edit(current);
                medals = e.newMedals;
                return e.state;
              })
              .timeout(coachWriteWait);
          outcome = CoachOpenOutcome.written;
          stored = written.workouts.length;
        } on CoachStateRefused {
          outcome = CoachOpenOutcome.storeRefused;
          return nothing;
        } on TimeoutException {
          outcome = CoachOpenOutcome.storeTimeout;
          return nothing;
        } catch (e, stack) {
          outcome = CoachOpenOutcome.storeThrew;
          reportError(e, stack, context: 'while closing the coach’s days');
          return nothing;
        }
      }
      for (final MedalAward m in medals) {
        try {
          await store
              .addMessage(
                uid,
                CoachMessage(role: MessageRole.event, at: now, medal: m.id),
              )
              .timeout(coachWriteWait);
        } catch (e, stack) {
          reportError(e, stack, context: 'while recording a medal');
        }
      }
      if (ref.mounted) {
        ref.read(awardQueueProvider.notifier).add(<AwardMomentData>[
          for (final MedalAward m in medals) AwardMomentData.medal(m),
        ]);
      }
      return (written: written, turn: turn);
    } finally {
      diag.event(DiagCode.coachOpen, <String, Object>{
        'by': by,
        'outcome': outcome,
        'health': health,
        if (rows != null) 'rows': rows.length,
        if (rows != null) 'own': rows.where((HealthWorkout w) => w.own).length,
        'fresh': fresh,
        if (stored >= 0) 'stored': stored,
        'ms': watch.elapsed,
      });
    }
  }

  Future<void> _runTurn(ProactiveTurn turn, CoachState? written) async {
    // Read again after the waits above: a turn that went meanwhile, the
    // debrief's included, may be the one that answers these occasions.
    final CoachTalk talk = ref.read(coachTalkProvider);
    if (!ref.mounted || _turnTaken(talk)) return;
    state = ProactiveView(running: true, ask: turn.ask);
    TalkResult result;
    try {
      result = await talk.turn(turn.ask, written: written);
    } catch (e, stack) {
      reportError(e, stack, context: 'while the coach opened a turn');
      result = const TalkResult.failed(TalkFailure.other);
    }
    if (!ref.mounted) return;
    if (result.ok) {
      state = const ProactiveView();
    } else {
      _failed++;
      state = ProactiveView(ask: turn.ask, failure: result.failure);
    }
  }

  // A turn is in flight, or the debrief is waiting to ask for one.
  bool _turnTaken(CoachTalk talk) =>
      talk.busy ||
      ref.read(debriefAsksProvider).values.any((DebriefAsk a) => a.running);

  Future<(List<HealthWorkout>?, CoachHealthRead)> _workouts(
    CoachState s,
    DateTime now,
  ) async {
    try {
      final List<HealthWorkout>? rows = await ref
          .read(healthWorkoutSourceProvider)
          .workouts(workoutsSince(s, now))
          .timeout(coachHealthWait);
      return (rows, rows == null ? CoachHealthRead.none : CoachHealthRead.ok);
    } on TimeoutException {
      return (null, CoachHealthRead.timeout);
    } catch (_) {
      return (null, CoachHealthRead.threw);
    }
  }

  Future<double?> _workoutKm(CoachState s, DateTime now) async {
    final DateTime? since = s.takenOverAt ?? s.ledger.firstOrNull?.ref.day;
    if (since == null) return null;
    try {
      return await ref
          .read(workoutDistanceSourceProvider)
          .workoutKm(startOfDay(since))
          .timeout(coachHealthWait);
    } catch (_) {
      return null;
    }
  }
}
