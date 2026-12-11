// Training outside the plan and the person's commitments
// (docs/fitness/coach-contract.md, "Training outside the plan" and
// "Commitments"). Pure: Health's workouts go into the coach's state as the
// device reads them, and everything here is derived from that state and the
// logs at each open, as the rest of the ledger is.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/model.dart' show SessionLog, SessionOutcome;
import 'package:tracker/train/rewards/ledger_engine.dart' show LogFact;

/// A workout as Health recorded it, read on the device.
class HealthWorkout {
  const HealthWorkout({
    required this.start,
    required this.end,
    required this.activity,
    this.km,
    this.avgHr,
    this.own = false,
  });

  final DateTime start;
  final DateTime end;
  final String activity;
  final double? km;
  final int? avgHr;

  /// Saved by the Penchant watch app for a Train session: that session's
  /// workout, never training outside the plan, however late it is logged.
  final bool own;
}

/// An outside workout earns standing from this many minutes (Claude's
/// choice), for at most [outsidePerWeek] of them in a week.
const int outsideMinMinutes = 20;
const int outsidePerWeek = 3;

/// A trained log written from 15 minutes before a workout's start to three
/// hours after its end is that session: the Watch ran it, or the person
/// logged it after. Claude's reading, not Health's.
bool plannedWorkout(WorkoutRecord w, Iterable<LogFact> logs) => logs.any(
  (LogFact l) =>
      l.trained &&
      l.loggedAt != null &&
      !l.loggedAt!.isBefore(w.start.subtract(const Duration(minutes: 15))) &&
      !l.loggedAt!.isAfter(w.end.add(const Duration(hours: 3))),
);

/// What [plannedWorkout] reads of each log but a movement snack's: its
/// outcome and when it was logged.
List<LogFact> logTimes(Iterable<SessionLog> logs) => <LogFact>[
  for (final SessionLog l in logs)
    if (!l.isSnack)
      LogFact(
        day: l.plannedFor,
        key: l.sessionKey,
        outcome: l.outcome,
        loggedAt: l.loggedAt,
      ),
];

/// [state] with every workout in [found] it does not hold yet (by start),
/// from [since] on, numbered `w<n>`; the oldest go past [maxWorkouts]. A
/// Train session's own workout is not one.
CoachState recordWorkouts(
  CoachState state,
  List<HealthWorkout> found, {
  required DateTime since,
}) {
  final Set<int> known = <int>{
    for (final WorkoutRecord w in state.workouts)
      w.start.millisecondsSinceEpoch,
  };
  final List<HealthWorkout> fresh = <HealthWorkout>[
    for (final HealthWorkout h in found)
      if (!h.own &&
          !h.start.isBefore(since) &&
          h.end.isAfter(h.start) &&
          known.add(h.start.millisecondsSinceEpoch))
        h,
  ]..sort((HealthWorkout a, HealthWorkout b) => a.start.compareTo(b.start));
  if (fresh.isEmpty) return state;
  int next = state.nextWorkout;
  final List<WorkoutRecord> all = <WorkoutRecord>[
    ...state.workouts,
    for (final HealthWorkout h in fresh)
      WorkoutRecord(
        id: 'w${next++}',
        start: h.start,
        minutes: h.end.difference(h.start).inMinutes.clamp(1, 1440),
        activity: h.activity.length > 30
            ? h.activity.substring(0, 30)
            : h.activity,
        km: h.km == null || !h.km!.isFinite || h.km! < 0 || h.km! > 1000
            ? null
            : h.km,
        avgHr: h.avgHr != null && h.avgHr! >= 30 && h.avgHr! <= 250
            ? h.avgHr
            : null,
      ),
  ]..sort((WorkoutRecord a, WorkoutRecord b) => a.start.compareTo(b.start));
  return state.copyWith(
    workouts: all.length > maxWorkouts
        ? all.sublist(all.length - maxWorkouts)
        : all,
    nextWorkout: next,
  );
}

/// The workouts that are training outside the plan: not a logged session
/// and not credited as one.
List<WorkoutRecord> outsideWorkouts(CoachState state, List<LogFact> logs) =>
    <WorkoutRecord>[
      for (final WorkoutRecord w in state.workouts)
        if (w.credit != WorkoutCredit.counts && !plannedWorkout(w, logs)) w,
    ];

/// Each workout the coach counted as a planned session, as the log that
/// session would have had: done on its own day (or earlier) keeps it, done
/// later makes it up.
List<LogFact> creditFacts(CoachState state) => <LogFact>[
  for (final WorkoutRecord w in state.workouts)
    if (w.credit == WorkoutCredit.counts && w.creditRef != null)
      LogFact(
        day: startOfDay(w.start),
        key: 'outside-${w.id}',
        outcome: SessionOutcome.done,
        ref: startOfDay(w.start).isAfter(w.creditRef!.day) ? null : w.creditRef,
        makesUp: startOfDay(w.start).isAfter(w.creditRef!.day)
            ? w.creditRef
            : null,
        minutes: w.minutes,
      ),
];

/// What [c] has reached: from the day it was made to its deadline, logged
/// sessions (done or partial), those plus outside workouts, their minutes
/// (a partial log's half), or outside workouts' whole kilometres.
int commitmentProgress(
  Commitment c,
  List<LogFact> logs,
  List<WorkoutRecord> outside,
) {
  final DateTime from = startOfDay(c.made);
  bool inside(DateTime day) =>
      !startOfDay(day).isBefore(from) && !startOfDay(day).isAfter(c.by);
  final List<LogFact> trained = <LogFact>[
    for (final LogFact l in logs)
      if (l.trained && inside(l.day)) l,
  ];
  final List<WorkoutRecord> extra = <WorkoutRecord>[
    for (final WorkoutRecord w in outside)
      if (inside(w.start)) w,
  ];
  return switch (c.measure) {
    CommitMeasure.sessions => trained.length,
    CommitMeasure.workouts => trained.length + extra.length,
    CommitMeasure.minutes =>
      trained.fold<int>(
            0,
            (int sum, LogFact l) =>
                sum +
                (l.outcome == SessionOutcome.done ? l.minutes : l.minutes ~/ 2),
          ) +
          extra.fold<int>(0, (int sum, WorkoutRecord w) => sum + w.minutes),
    CommitMeasure.km =>
      extra
          .fold<double>(0, (double sum, WorkoutRecord w) => sum + (w.km ?? 0))
          .floor(),
  };
}

/// A commitment as it stands at [now]: settled ones as stored, an open one
/// whose deadline's day has closed as kept or broken by its progress.
({CommitStatus status, int have, DateTime? on}) commitmentStatus(
  Commitment c,
  List<LogFact> logs,
  List<WorkoutRecord> outside,
  DateTime now,
) {
  if (c.status != CommitStatus.open) {
    return (status: c.status, have: c.have ?? 0, on: c.settledOn ?? c.by);
  }
  final DateTime today = startOfDay(now);
  final int have = commitmentProgress(c, logs, outside);
  if (have >= c.target) {
    return (
      status: CommitStatus.kept,
      have: have,
      on: today.isAfter(c.by) ? c.by : today,
    );
  }
  if (today.isAfter(c.by)) {
    return (status: CommitStatus.broken, have: have, on: c.by);
  }
  return (status: CommitStatus.open, have: have, on: null);
}

/// [state] with every commitment whose deadline has passed, or whose target
/// is already met, settled for good.
CoachState settleCommitments(
  CoachState state,
  List<LogFact> logs,
  DateTime now,
) {
  final List<WorkoutRecord> outside = outsideWorkouts(state, logs);
  logs = <LogFact>[...logs, ...creditFacts(state)];
  bool changed = false;
  final List<Commitment> out = <Commitment>[
    for (final Commitment c in state.commitments)
      if (c.status == CommitStatus.open)
        switch (commitmentStatus(c, logs, outside, now)) {
          (status: CommitStatus.open, have: _, on: _) => c,
          (
            status: final CommitStatus s,
            have: final int have,
            on: final DateTime? on,
          ) =>
            () {
              changed = true;
              return c.settled(s, have, on ?? c.by);
            }(),
        }
      else
        c,
  ];
  if (!changed) return state;
  // The oldest settled ones go first once the list is full.
  while (out.length > maxCommitments) {
    final int i = out.indexWhere(
      (Commitment c) => c.status != CommitStatus.open,
    );
    if (i < 0) break;
    out.removeAt(i);
  }
  return state.copyWith(commitments: out);
}
