// What the debrief reads off a session log, with no widget in sight: what
// was done, what was a best against earlier logs, which coach message is the
// log's debrief, and what the log still waits on.

import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/change.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart' show proactiveTriggers;
import 'package:tracker/train/coach/rewards.dart' show MedalAward;
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/turn.dart' show logDays;
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/widgets/train_words.dart' show durationWords;

/// How long after it was logged a session still asks for its feedback, or
/// its debrief, on Today.
const Duration debriefFreshFor = Duration(hours: 48);

/// The longest the one line of free text may be.
const int maxDebriefNote = 300;

/// What a log still waits on.
enum DebriefWant {
  /// The person has said nothing about it yet, and the coach has not
  /// written since.
  feedback,

  /// They have, and the coach has not answered since.
  debrief,
  nothing,
}

/// Whether the person has said anything about [log]: an answer to any of
/// the questions, a line of their own, or the effort and feeling of the
/// check-in sheet from before Train 2.
bool saidAnything(SessionLog log) =>
    log.feedback != null ||
    log.note != null ||
    log.effort != null ||
    log.feltAfter != null;

/// Whether [log] still waits for the person's word on it at [now]: it
/// happened, it is fresh, they have said nothing, and the coach has not
/// written since (it has then looked at the session already, and nothing
/// asks it to again). While one does, the coach opens no turn of its own
/// (`dueTurn`): the debrief asks for the session's answer once they have
/// spoken.
bool wantsFeedback(
  SessionLog log,
  DateTime now,
  Iterable<CoachMessage> messages,
) => _fresh(log, now) && !saidAnything(log) && !coachSpokeSince(log, messages);

// The session happened, is one of the plan's (a movement snack asks
// nothing), and was logged under [debriefFreshFor] ago.
bool _fresh(SessionLog log, DateTime now) {
  final DateTime? at = log.loggedAt;
  return log.outcome != SessionOutcome.skipped &&
      !log.isSnack &&
      at != null &&
      now.difference(at) < debriefFreshFor;
}

/// Whether the coach has written since [log] was saved: the rule
/// `dueTurn` asks an `afterSession` turn by, so the page and Train's open
/// never both ask for one session.
bool coachSpokeSince(SessionLog log, Iterable<CoachMessage> messages) {
  final DateTime? at = log.loggedAt;
  if (at == null) return true;
  return messages.any(
    (CoachMessage m) => m.role == MessageRole.coach && m.at.isAfter(at),
  );
}

/// The coach message that is [log]'s debrief: the first after it was saved
/// that an `afterSession` turn wrote, or, with none, the first coach message
/// after it when that came from a turn the coach opened itself (one turn
/// answers every occasion due with it). Null when there is none among
/// [messages], which hold only the chat's latest, or when another of [logs]
/// was saved between the two: the message then answers that session.
CoachMessage? debriefOf(
  SessionLog log,
  Iterable<CoachMessage> messages, {
  Iterable<SessionLog> logs = const <SessionLog>[],
}) {
  final DateTime? at = log.loggedAt;
  if (at == null) return null;
  final List<CoachMessage> since = <CoachMessage>[
    for (final CoachMessage m in messages)
      if (m.role == MessageRole.coach && m.trigger != null && m.at.isAfter(at))
        m,
  ]..sort((CoachMessage a, CoachMessage b) => a.at.compareTo(b.at));
  CoachMessage? found;
  for (final CoachMessage m in since) {
    if (m.trigger == CoachTrigger.afterSession) {
      found = m;
      break;
    }
  }
  if (found == null) {
    final CoachMessage? first = since.firstOrNull;
    if (first == null || !proactiveTriggers.contains(first.trigger)) {
      return null;
    }
    found = first;
  }
  final DateTime answered = found.at;
  final bool later = logs.any(
    (SessionLog l) =>
        l.id != log.id &&
        (l.loggedAt?.isAfter(at) ?? false) &&
        !l.loggedAt!.isAfter(answered),
  );
  return later ? null : found;
}

/// Whether a debrief can still be asked for [log]: it happened, and it is
/// recent enough to be among the logs a turn sends.
bool canAskDebrief(SessionLog log, DateTime now) {
  final DateTime? at = log.loggedAt;
  return log.outcome != SessionOutcome.skipped &&
      !log.isSnack &&
      at != null &&
      now.difference(at) < const Duration(days: logDays - 1);
}

/// What [log] waits on at [now], for Today's inbox. [coachOn] is whether the
/// coach can be called at all (`coachCallProvider != null`).
DebriefWant debriefWant(
  SessionLog log, {
  required Iterable<CoachMessage> messages,
  required DateTime now,
  required bool coachOn,
}) {
  if (!_fresh(log, now)) return DebriefWant.nothing;
  final bool spoke = coachSpokeSince(log, messages);
  if (!saidAnything(log)) {
    return spoke ? DebriefWant.nothing : DebriefWant.feedback;
  }
  return coachOn && !spoke ? DebriefWant.debrief : DebriefWant.nothing;
}

/// One exercise of a session as it was done, for its row of the feedback
/// form.
class ExerciseDone {
  const ExerciseDone({
    required this.step,
    required this.variant,
    required this.name,
    required this.done,
    this.figure,
  });

  /// The index into the served spec's steps, which `StepFeedback.step` is.
  final int step;
  final String variant;
  final String name;

  /// "3 × 10 at 12.5 kg", "10 · 8 · 6", "20 min".
  final String done;
  final String? figure;
}

String _repsWords(List<SetLog> sets, bool inPounds) {
  final List<int> reps = <int>[
    for (final SetLog s in sets)
      if (s.reps != null) s.reps!,
  ];
  final List<int> holds = <int>[
    for (final SetLog s in sets)
      if (s.reps == null && s.seconds != null) s.seconds!,
  ];
  if (reps.isEmpty) {
    return holds.toSet().length == 1 && holds.length > 1
        ? '${holds.length} × ${durationWords(Duration(seconds: holds.first))}'
        : holds.map((int s) => durationWords(Duration(seconds: s))).join(' · ');
  }
  final Set<double> loads = <double>{
    for (final SetLog s in sets)
      if (s.reps != null && s.kg != null && s.kg! > 0) s.kg!,
  };
  final bool everyLoaded = sets
      .where((SetLog s) => s.reps != null)
      .every((SetLog s) => s.kg != null && s.kg! > 0);
  final String count = reps.toSet().length == 1 && reps.length > 1
      ? '${reps.length} × ${reps.first}'
      : reps.join(' · ');
  if (loads.isEmpty || !everyLoaded) return count;
  if (loads.length == 1) {
    return '$count at ${loadWords(loads.first, pounds: inPounds)}';
  }
  final List<double> sorted = loads.toList()..sort();
  return '$count, to ${loadWords(sorted.last, pounds: inPounds)}';
}

String _plannedWords(StepSpec step) {
  if (step.seconds case final int s) return durationWords(Duration(seconds: s));
  if (step.sets != null && step.reps != null) {
    return '${step.sets} × ${repsWords(step.reps!)}';
  }
  return step.reps == null
      ? (step.sets == null ? '' : '${step.sets} sets')
      : repsWords(step.reps!);
}

/// What a log came to.
class SessionFacts {
  const SessionFacts({
    required this.title,
    required this.day,
    required this.outcome,
    required this.plannedMinutes,
    required this.sets,
    required this.everySet,
    required this.endedAtLimit,
    required this.exercises,
    required this.share,
    this.kind,
    this.minutes,
    this.moved,
  });

  /// [menu] names a step and finds its figure; [inPounds] words the loads.
  factory SessionFacts.of(
    SessionLog log, {
    required CoachMenu menu,
    String? title,
    bool inPounds = false,
  }) {
    final SessionSpec? spec = log.served?.spec;
    final List<StepSpec> steps = spec?.steps ?? const <StepSpec>[];
    final int warm = spec?.warmup.length ?? 0;
    final int main = spec == null
        ? 0
        : spec.groups.fold<int>(0, (int n, GroupSpec g) => n + g.steps.length);
    final Map<int, List<SetLog>> byStep = <int, List<SetLog>>{};
    for (final SetLog r in log.results) {
      byStep.putIfAbsent(r.step, () => <SetLog>[]).add(r);
    }
    final Set<int> reached = <int>{
      ...byStep.keys,
      for (final StepMark m in log.timeline)
        if (!m.rest) m.step,
    };
    // With no trace of where the session went, every exercise is offered.
    final bool traced = reached.isNotEmpty;
    final List<ExerciseDone> exercises = <ExerciseDone>[
      for (int i = warm; i < warm + main && i < steps.length; i++)
        if (!traced || reached.contains(i))
          ExerciseDone(
            step: i,
            variant: steps[i].variant,
            name: steps[i].name ?? menu[steps[i].variant]?.name ?? 'Exercise',
            figure: blockForStep(steps[i], menu).figure,
            done: switch (byStep[i]) {
              final List<SetLog> sets => _repsWords(sets, inPounds),
              null => _plannedWords(steps[i]),
            },
          ),
    ].take(maxFeedbackSteps).toList();

    int planned = 0;
    if (spec != null) {
      for (final GroupSpec g in spec.groups) {
        for (final StepSpec s in g.steps) {
          if (s.seconds == null && s.reps != null) {
            planned += (s.sets ?? 1) * g.rounds;
          }
        }
      }
    }
    final int done = log.results.length;
    double moved = 0;
    for (final SetLog r in log.results) {
      if (r.reps != null && r.kg != null) moved += r.reps! * r.kg!;
    }
    final int? minutes = measuredMinutes(log);
    final int plannedMinutes = log.served?.minutes ?? 0;
    final double share = log.outcome == SessionOutcome.done
        ? 1
        : planned > 0 && done > 0
        ? (done / planned).clamp(0.08, 0.92)
        : minutes != null && plannedMinutes > 0
        ? (minutes / plannedMinutes).clamp(0.08, 0.92)
        : 0.5;
    return SessionFacts(
      share: share,
      title: spec?.title ?? title ?? 'Session',
      day: log.plannedFor,
      kind: spec?.kind,
      outcome: log.outcome,
      minutes: minutes,
      plannedMinutes: plannedMinutes,
      sets: done,
      moved: moved <= 0 ? null : (inPounds ? moved / kgPerPound : moved),
      everySet:
          log.outcome == SessionOutcome.done &&
          planned > 0 &&
          done >= (planned > maxSetResults ? maxSetResults : planned),
      endedAtLimit: log.breaches.any(
        (BreachRecord b) =>
            b.verdict == BreachVerdict.end || b.kind == BreachKind.hrStop,
      ),
      exercises: exercises,
    );
  }

  final String title;
  final DateTime day;
  final SessionKind? kind;
  final SessionOutcome outcome;

  /// The session's length as measured, from Start to the log or else the
  /// Health workout's; null when neither is known.
  final int? minutes;

  /// The plan's estimate.
  final int plannedMinutes;

  /// Sets and holds logged.
  final int sets;

  /// Reps times load over every set, in the person's unit; null with no
  /// loaded set.
  final double? moved;

  /// Finished, with every planned set logged.
  final bool everySet;

  /// Ended by the session's heart-rate limit, or by the coach on a breach.
  final bool endedAtLimit;

  /// The exercises the session got to, in order, at most 12: the main
  /// part's steps, not the warm-up or the cool-down.
  final List<ExerciseDone> exercises;

  /// How much of the session was done, 0 to 1, for its ring: 1 when
  /// finished, else the share of its sets, or of its minutes.
  final double share;

  bool get early => outcome == SessionOutcome.partial;

  /// "Done. Every set.", "Done.", "12 sets done.", "18 minutes done.".
  String get headline {
    if (!early) return everySet ? 'Done. Every set.' : 'Done.';
    if (sets > 0) return sets == 1 ? 'One set done.' : '$sets sets done.';
    return switch (minutes) {
      null => 'Part of it done.',
      1 => 'One minute done.',
      final int m => '$m minutes done.',
    };
  }

  /// One quiet line under the figures of a session that stopped before its
  /// end; null for one that finished.
  String? get earlyLine => !early
      ? null
      : endedAtLimit
      ? 'It ended at the session’s heart-rate limit. Everything before '
            'that counts.'
      : 'You stopped before the end. What you did counts.';
}

/// The heart-rate zone, 1 to 5, of [bpm] against a maximum of [hrMax]: a
/// tenth of the maximum each from 60%.
int heartZone(int bpm, int hrMax) {
  final double share = hrMax <= 0 ? 0 : bpm / hrMax;
  return share < 0.6
      ? 1
      : share < 0.7
      ? 2
      : share < 0.8
      ? 3
      : share < 0.9
      ? 4
      : 5;
}

/// The medals [log]'s session earned among [medals]: those awarded from
/// when it was saved to 12 hours after, before any later session was.
List<MedalAward> medalsOf(
  SessionLog log,
  Iterable<MedalAward> medals,
  Iterable<SessionLog> logs,
) {
  final DateTime? at = log.loggedAt;
  if (at == null) return const <MedalAward>[];
  DateTime? next;
  for (final SessionLog l in logs) {
    final DateTime? t = l.loggedAt;
    if (l.id != log.id &&
        t != null &&
        t.isAfter(at) &&
        (next == null || t.isBefore(next))) {
      next = t;
    }
  }
  final DateTime until = at.add(const Duration(hours: 12));
  return <MedalAward>[
    for (final MedalAward m in medals)
      if (!m.at.isBefore(at.subtract(const Duration(minutes: 1))) &&
          m.at.isBefore(until) &&
          (next == null || m.at.isBefore(next)))
        m,
  ];
}

/// [log]'s length in whole minutes from Start to when it was saved, else its
/// Health workout's; null when neither is known.
int? measuredMinutes(SessionLog log) {
  final DateTime? from = log.startedAt;
  final DateTime? to = log.loggedAt;
  if (from != null && to != null && to.isAfter(from)) {
    final int minutes = (to.difference(from).inSeconds / 60).round();
    if (minutes >= 1 && minutes <= 600) return minutes;
  }
  return log.heart?.minutes;
}

enum BestKind { load, reps, hold, length }

/// Something [log] did that no earlier log had.
class SessionBest {
  const SessionBest({
    required this.kind,
    required this.title,
    required this.detail,
    this.variant,
  });

  final BestKind kind;

  /// "Heaviest goblet squat".
  final String title;

  /// "15 kg, up from 12.5 kg".
  final String detail;

  /// The exercise, for all but [BestKind.length].
  final String? variant;
}

String _lower(String name) =>
    name.isEmpty ? name : '${name[0].toLowerCase()}${name.substring(1)}';

/// The bests [log] set against [earlier] logs (any order; [log] itself and
/// anything after it are passed over): for each exercise it had done
/// before, a heavier load than ever, or with no heavier load more reps in a
/// set at its top load, or a longer hold; and a longer session than any
/// measured before. An exercise done for the first time is not a best.
List<SessionBest> sessionBests(
  SessionLog log,
  Iterable<SessionLog> earlier, {
  required String Function(String variant) nameOf,
  bool inPounds = false,
}) {
  final DateTime at = log.loggedAt ?? log.plannedFor;
  final List<SessionLog> before = <SessionLog>[
    for (final SessionLog l in earlier)
      if (l.id != log.id &&
          l.outcome != SessionOutcome.skipped &&
          (l.loggedAt ?? l.plannedFor).isBefore(at))
        l,
  ];
  Map<String, List<SetLog>> byVariant(SessionLog l) {
    final List<StepSpec> steps = l.served?.spec.steps ?? const <StepSpec>[];
    final Map<String, List<SetLog>> out = <String, List<SetLog>>{};
    for (final SetLog r in l.results) {
      if (r.step < steps.length) {
        out.putIfAbsent(steps[r.step].variant, () => <SetLog>[]).add(r);
      }
    }
    return out;
  }

  final Map<String, List<SetLog>> past = <String, List<SetLog>>{};
  for (final SessionLog l in before) {
    byVariant(l).forEach(
      (String v, List<SetLog> sets) =>
          past.putIfAbsent(v, () => <SetLog>[]).addAll(sets),
    );
  }
  double topKg(Iterable<SetLog> sets) => sets.fold<double>(
    0,
    (double m, SetLog s) =>
        s.reps != null && (s.reps ?? 0) > 0 && (s.kg ?? 0) > m ? s.kg! : m,
  );
  int topReps(Iterable<SetLog> sets, double atLeastKg) => sets.fold<int>(
    0,
    (int m, SetLog s) =>
        (s.kg ?? 0) >= atLeastKg && (s.reps ?? 0) > m ? s.reps! : m,
  );
  int topHold(Iterable<SetLog> sets) => sets.fold<int>(
    0,
    (int m, SetLog s) =>
        s.reps == null && (s.seconds ?? 0) > m ? s.seconds! : m,
  );

  final List<SessionBest> bests = <SessionBest>[];
  byVariant(log).forEach((String variant, List<SetLog> sets) {
    final List<SetLog>? old = past[variant];
    if (old == null || old.isEmpty) return;
    final String name = _lower(nameOf(variant));
    final double kg = topKg(sets);
    final double oldKg = topKg(old);
    if (kg > oldKg && oldKg > 0) {
      bests.add(
        SessionBest(
          kind: BestKind.load,
          variant: variant,
          title: 'Heaviest $name',
          detail:
              '${loadWords(kg, pounds: inPounds)}, up from '
              '${loadWords(oldKg, pounds: inPounds)}',
        ),
      );
      return;
    }
    final int reps = topReps(sets, oldKg);
    final int oldReps = topReps(old, oldKg);
    if (kg >= oldKg && reps > oldReps && oldReps > 0) {
      bests.add(
        SessionBest(
          kind: BestKind.reps,
          variant: variant,
          title: 'Most reps, $name',
          detail:
              '$reps in a set'
              '${oldKg > 0 ? ' at ${loadWords(oldKg, pounds: inPounds)}' : ''}'
              ', up from $oldReps',
        ),
      );
      return;
    }
    final int hold = topHold(sets);
    final int oldHold = topHold(old);
    if (hold > oldHold && oldHold > 0) {
      bests.add(
        SessionBest(
          kind: BestKind.hold,
          variant: variant,
          title: 'Longest $name',
          detail:
              '${durationWords(Duration(seconds: hold))}, up from ${durationWords(Duration(seconds: oldHold))}',
        ),
      );
    }
  });
  bests.sort(
    (SessionBest a, SessionBest b) => a.kind.index.compareTo(b.kind.index),
  );

  final int? minutes = measuredMinutes(log);
  final int longest = before.fold<int>(
    0,
    (int m, SessionLog l) =>
        (measuredMinutes(l) ?? 0) > m ? measuredMinutes(l)! : m,
  );
  if (minutes != null && longest > 0 && minutes > longest) {
    bests.add(
      SessionBest(
        kind: BestKind.length,
        title: 'Longest session yet',
        detail: '$minutes min, up from $longest',
      ),
    );
  }
  return bests;
}
