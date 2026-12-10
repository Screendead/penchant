// A day's sessions as Today draws them, on the dial's rim and in its card.
// Pure.

import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/home/home_providers.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/widgets/train_words.dart';
import 'package:tracker/train/ui/train_ui.dart' show TrainSessionState;

class DaySession {
  const DaySession({
    required this.id,
    required this.title,
    required this.state,
    this.start,
    this.minutes,
    this.plan,
    this.session,
    this.log,
    this.owed,
  });

  final String id;
  final String title;

  /// `today` while it is to do.
  final TrainSessionState state;

  /// When it starts, or started; null for one that was left.
  final DateTime? start;
  final int? minutes;
  final SessionPlan? plan;
  final ScheduledSession? session;
  final SessionLog? log;
  final OwedSession? owed;

  bool get done =>
      state == TrainSessionState.done || state == TrainSessionState.partial;
}

DaySession _logged(SessionLog log, TrainHome home) {
  final SessionPlan? plan = logPlan(log, home.profile, home.menu);
  final String title = logTitle(log, home.profile);
  if (log.outcome == SessionOutcome.skipped) {
    return DaySession(
      id: log.id,
      title: title,
      state: TrainSessionState.skipped,
      plan: plan,
      log: log,
    );
  }
  final DateTime ended = log.loggedAt ?? log.plannedFor;
  final int minutes = log.startedAt == null
      ? log.served?.minutes ?? plan?.minutes ?? 30
      : ended.difference(log.startedAt!).inMinutes.clamp(1, 600);
  return DaySession(
    id: log.id,
    title: title,
    state: log.outcome == SessionOutcome.partial
        ? TrainSessionState.partial
        : TrainSessionState.done,
    start: log.startedAt ?? _startOf(ended, minutes, home.profile),
    minutes: minutes,
    plan: plan,
    log: log,
  );
}

// A session logged without the player has no start. It was at the usual time
// when that had passed, and otherwise had just ended.
DateTime _startOf(DateTime ended, int minutes, TrainingProfile profile) {
  final DateTime usual = DateTime(
    ended.year,
    ended.month,
    ended.day,
    0,
    profile.trainAtMinute,
  );
  return usual.add(Duration(minutes: minutes)).isAfter(ended)
      ? ended.subtract(Duration(minutes: minutes))
      : usual;
}

/// What [day] held: what was logged on it, in time order, then what is still
/// to do today, or on a past day of this week what was left.
List<DaySession> sessionsOn(TrainHome home, DateTime day) {
  final List<DaySession> logged = <DaySession>[
    for (final SessionLog l in home.logs)
      if (sameDay(l.loggedAt ?? l.plannedFor, day)) _logged(l, home),
  ]..sort((DaySession a, DaySession b) => _at(a).compareTo(_at(b)));
  if (day == home.today) {
    return <DaySession>[
      ...logged,
      for (final ScheduledSession s in home.todays)
        DaySession(
          id: s.id,
          title: s.plan.title,
          state: TrainSessionState.today,
          start: s.at,
          minutes: s.plan.minutes,
          plan: s.plan,
          session: s,
        ),
    ];
  }
  return <DaySession>[
    ...logged,
    for (final PlanDay d in home.week)
      if (d.day == day)
        for (final (int i, PlanEntry e) in d.entries.indexed)
          if (e.log == null && e.session == null)
            DaySession(
              id: 'left-$i',
              title: e.title,
              state: e.state,
              minutes: e.minutes,
              plan: e.plan,
              owed: e.owed,
            ),
  ];
}

int _at(DaySession s) =>
    (s.start ?? s.log?.loggedAt)?.millisecondsSinceEpoch ?? 0;
