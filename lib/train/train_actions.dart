// What Train's screen writes: the log a check-in becomes, the profile a set
// of safety answers becomes, and the plan a stored log was served. Pure, so
// the rules that decide a pause or a move to pacing can be tested off the
// screen.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart';

/// The log for [session] from the after-session sheet. The key is the plan
/// as served (readiness's mark included), which the engine's week rule
/// reads. A warning sign is the only thing stored as [Felt.worse].
SessionLog loggedSession({
  required String id,
  required ScheduledSession session,
  required SessionOutcome outcome,
  required DateTime now,
  int? effort,
  Felt? felt,
  bool warningSigns = false,
}) {
  final bool happened = outcome != SessionOutcome.skipped;
  return SessionLog(
    id: id,
    sessionKey: session.plan.key,
    plannedFor: startOfDay(session.at),
    outcome: outcome,
    loggedAt: now,
    effort: happened ? effort : null,
    feltAfter: !happened
        ? null
        : felt == null
        ? (warningSigns ? Felt.worse : null)
        : feltAfterWith(felt, warningSigns: warningSigns),
  );
}

/// [log] with the next morning's answer. Next-day "worse" is the flare that
/// moves to pacing and is stored as chosen; a warning sign reported then
/// goes where the engine reads one, the log's feltAfter.
SessionLog withNextDay(
  SessionLog log,
  Felt felt, {
  required bool warningSigns,
}) => SessionLog(
  id: log.id,
  sessionKey: log.sessionKey,
  plannedFor: log.plannedFor,
  outcome: log.outcome,
  loggedAt: log.loggedAt,
  effort: log.effort,
  feltAfter: warningSigns ? Felt.worse : log.feltAfter,
  feltNextDay: felt,
  note: log.note,
);

/// The outcome to store for a set of safety answers. Someone pacing leaves
/// it only on [returnConfirmed] (a second clear set of answers in a row and
/// a clinician's agreement, evidence §1.3); one clear set alone keeps them
/// pacing.
GateOutcome settledGate(
  GateResult result, {
  required bool pacingNow,
  required bool returnConfirmed,
}) => pacingNow && result.outcome == GateOutcome.normal && !returnConfirmed
    ? GateOutcome.pacing
    : result.outcome;

/// The day the plan starts after a set of safety answers: after the wait
/// when the normal programme has one, else today, or the day it had already
/// begun.
DateTime startAfter(
  GateResult result,
  GateOutcome settled,
  DateTime now, {
  DateTime? current,
}) {
  final DateTime today = startOfDay(now);
  if (settled == GateOutcome.normal && result.waitDays > 0) {
    return addDays(today, result.waitDays);
  }
  return current == null || current.isAfter(today)
      ? today
      : startOfDay(current);
}

/// [profile] with every setting kept and the screening replaced.
TrainingProfile rescreened(
  TrainingProfile profile,
  GateResult result, {
  required bool pacingNow,
  required bool returnConfirmed,
  required DateTime now,
}) {
  final GateOutcome gate = settledGate(
    result,
    pacingNow: pacingNow,
    returnConfirmed: returnConfirmed,
  );
  return TrainingProfile(
    gate: gate,
    screenedAt: now,
    startedOn: startAfter(result, gate, now, current: profile.startedOn),
    birthYear: profile.birthYear,
    restingHr: profile.restingHr,
    bodyKg: profile.bodyKg,
    trainAtMinute: profile.trainAtMinute,
    weekdays: profile.weekdays,
    equipment: profile.equipment,
    cardio: profile.cardio,
    notify: profile.notify,
    coachSeesHealth: profile.coachSeesHealth,
    pacingFromMinutes: gate == GateOutcome.pacing
        ? result.pacingMinutes ?? profile.pacingFromMinutes
        : null,
    // Kept in pacing by the return question: the check-in's pacing stands.
    pacingSeen: gate == GateOutcome.pacing && pacingNow,
  );
}

/// The plan a log's key was served as, rebuilt from the programme with the
/// profile's kit; null for a key the programme no longer makes.
SessionPlan? planForKey(String key, TrainingProfile profile) {
  final int mark = key.indexOf(readinessKeyMark);
  final String base = mark < 0 ? key : key.substring(0, mark);
  final ({Track track, int week})? at = sessionKeyWeek(base);
  if (at == null) return null;
  for (final SessionPlan plan in weekSessions(
    at.week,
    at.track,
    equipment: profile.equipment,
    cardio: profile.cardio,
  )) {
    if (plan.key != base) continue;
    if (mark < 0) return plan;
    final SessionPlan served = applyReadiness(
      plan,
      Readiness(
        key.substring(mark + readinessKeyMark.length) == 'rest'
            ? ReadinessLevel.rest
            : ReadinessLevel.easy,
      ),
    );
    return served.key == key ? served : plan;
  }
  return null;
}

/// The sessions logged for [day], as scheduled sessions again, so the week
/// strip and the hero can show a day's finished work.
List<ScheduledSession> loggedOn(
  DateTime day,
  List<SessionLog> logs,
  TrainingProfile profile,
) {
  final DateTime d = startOfDay(day);
  final int minute = profile.trainAtMinute.clamp(0, 24 * 60 - 1);
  return <ScheduledSession>[
    for (final SessionLog log in logs)
      if (startOfDay(log.plannedFor) == d)
        if (planForKey(log.sessionKey, profile) case final SessionPlan plan)
          ScheduledSession(
            plan: plan,
            at: DateTime(d.year, d.month, d.day, minute ~/ 60, minute % 60),
          ),
  ];
}
