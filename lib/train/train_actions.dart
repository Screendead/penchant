// What Train's screen writes: the log a check-in becomes, the profile a
// change of week becomes, and the plan a stored log was served. Pure, so the
// rules can be tested off the screen.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/session_spec.dart' show StepSpec;
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart';

/// The log for [session] from the after-session sheet. The key is the plan
/// as served (readiness's mark included), which the engine's week rule
/// reads.
/// The session the player served in place of the plan it opened with, after
/// the coach changed it mid-session, keyed by that plan object: the page logs
/// the session it opened, so the log's snapshot reads what was served here.
final Expando<SessionPlan> servedInPlayer = Expando<SessionPlan>('served');

SessionLog loggedSession({
  required String id,
  required ScheduledSession session,
  required SessionOutcome outcome,
  required DateTime now,
  int? effort,
  Felt? felt,
  String? makesUp,
  List<SetLog> results = const <SetLog>[],
  SessionFeedback? feedback,
  List<BreachRecord> breaches = const <BreachRecord>[],
  DateTime? startedAt,
  List<StepMark> timeline = const <StepMark>[],
}) {
  final bool happened = outcome != SessionOutcome.skipped;
  return SessionLog(
    id: id,
    sessionKey: session.plan.key,
    plannedFor: startOfDay(session.at),
    outcome: outcome,
    loggedAt: now,
    effort: happened ? effort : null,
    feltAfter: happened ? felt : null,
    served: snapshotOf(servedInPlayer[session.plan] ?? session.plan)?.forLog,
    ref: makesUp == null ? session.ref : null,
    makesUp: makesUp,
    results: happened ? results.take(maxSetResults).toList() : const <SetLog>[],
    feedback: happened && feedback?.isEmpty == false ? feedback : null,
    breaches: happened
        ? breaches.take(maxLogBreaches).toList()
        : const <BreachRecord>[],
    startedAt: happened ? startedAt : null,
    timeline: happened
        ? timeline.take(maxTimelineMarks).toList()
        : const <StepMark>[],
  );
}

/// What a session in the player leaves for its log (`SessionEngine.log`):
/// how far it went ([SessionOutcome.partial] when it was ended early or cut
/// short to its cool-down), the sets as done, the bounds broken and what
/// was decided, when Start was tapped, and where the session was when.
typedef RunLog = ({
  SessionOutcome outcome,
  List<SetLog> results,
  List<BreachRecord> breaches,
  DateTime? startedAt,
  List<StepMark> timeline,
});

/// [loggedSession] for a session that ran in the player, from what its run
/// left.
SessionLog loggedRun({
  required String id,
  required ScheduledSession session,
  required RunLog run,
  required DateTime now,
  int? effort,
  Felt? felt,
  String? makesUp,
  SessionFeedback? feedback,
}) => loggedSession(
  id: id,
  session: session,
  outcome: run.outcome,
  now: now,
  effort: effort,
  felt: felt,
  makesUp: makesUp,
  results: run.results,
  feedback: feedback,
  breaches: run.breaches,
  startedAt: run.startedAt,
  timeline: run.timeline,
);

/// Each variant's last set as logged, newest log first in [logs]: what the
/// player fills a set in with.
Map<String, ({int? reps, double? kg})> lastSetsOf(List<SessionLog> logs) {
  final Map<String, ({int? reps, double? kg})> out =
      <String, ({int? reps, double? kg})>{};
  final List<SessionLog> newestFirst = <SessionLog>[...logs]
    ..sort(
      (SessionLog a, SessionLog b) =>
          (b.loggedAt ?? b.plannedFor).compareTo(a.loggedAt ?? a.plannedFor),
    );
  for (final SessionLog l in newestFirst) {
    final List<StepSpec> steps = l.served?.spec.steps ?? const <StepSpec>[];
    final Map<String, ({int? reps, double? kg})> here =
        <String, ({int? reps, double? kg})>{};
    for (final SetLog r in l.results) {
      if (r.step >= steps.length || r.reps == null) continue;
      here[steps[r.step].variant] = (reps: r.reps, kg: r.kg);
    }
    for (final MapEntry<String, ({int? reps, double? kg})> e in here.entries) {
      out.putIfAbsent(e.key, () => e.value);
    }
  }
  return out;
}

/// [log] with the next morning's answer; everything else it held stays.
SessionLog withNextDay(SessionLog log, Felt felt) => log.withNextDay(felt);

/// [profile] placed at [week] from [now]: the replay starts there, with the
/// logs kept as history. A start day still ahead (from the removed wait)
/// becomes today.
TrainingProfile movedToWeek(TrainingProfile profile, int week, DateTime now) {
  final DateTime today = startOfDay(now);
  return profile.copyWith(
    startWeek: week.clamp(1, programmeWeeks()),
    weekSetAt: now,
    startedOn: profile.startedOn.isAfter(today) ? today : null,
  );
}

/// The plan a log's key was served as, rebuilt from the programme with the
/// profile's kit; null for a key the programme no longer makes.
SessionPlan? planForKey(String key, TrainingProfile profile) {
  final int mark = key.indexOf(readinessKeyMark);
  final String base = mark < 0 ? key : key.substring(0, mark);
  final int? week = sessionKeyWeek(base);
  if (week == null) return null;
  for (final SessionPlan plan in weekSessions(
    week,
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
