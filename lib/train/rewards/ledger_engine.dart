// The stats engine over the coach's ledger and the session logs
// (docs/fitness/coach-contract.md, "Ledger, owed, rewards and standing"):
// closing days, each entry's status, owed sessions, streaks, standing and the
// medals due. Pure: everything is read from its arguments, every day is a
// local midnight from lib/data/day.dart, and nothing here is stored except
// what the caller writes back (new entries, closedThrough, new medals and the
// two high-water marks).

import 'dart:math' as math;

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart' show SessionOutcome;

/// One strength set as logged: what personal bests read.
class SetResult {
  const SetResult({required this.variant, this.reps, this.kg, this.seconds});

  final String variant;
  final int? reps;
  final double? kg;

  /// A hold's length.
  final int? seconds;
}

/// The facts of one session log that the engine reads. PR 1 builds these from
/// `SessionLog` once it carries `ref`, `makesUp`, `served` and `results`.
class LogFact {
  const LogFact({
    required this.day,
    required this.key,
    required this.outcome,
    this.ref,
    this.makesUp,
    this.minutes = 0,
    this.sets = const <SetResult>[],
    this.loggedAt,
  });

  /// The day it was trained: the planned day, or for a make-up the day it was
  /// made up.
  final DateTime day;

  /// The served plan's key.
  final String key;
  final SessionOutcome outcome;
  final SessionRef? ref;
  final SessionRef? makesUp;

  /// The served snapshot's minutes; 0 when unknown.
  final int minutes;
  final List<SetResult> sets;

  /// When it was logged; an outside workout that ends near it is this
  /// session, not training outside the plan.
  final DateTime? loggedAt;

  bool get trained => outcome != SessionOutcome.skipped;
}

/// [missed]: a closed day with nothing logged, on an entry whose
/// [MissCost.none] means nothing is owed.
enum EntryStatus { kept, partial, excused, madeUp, writtenOff, owed, missed }

/// The Monday of [day]'s week.
DateTime weekOf(DateTime day) {
  final DateTime d = startOfDay(day);
  return addDays(d, 1 - d.weekday);
}

/// A key without readiness's `~easy` or `~rest` mark.
String baseKey(String key) {
  final int i = key.indexOf('~');
  return i < 0 ? key : key.substring(0, i);
}

/// The logs, indexed once for status lookups.
class LogIndex {
  LogIndex(Iterable<LogFact> logs) {
    for (final LogFact l in logs) {
      if (!l.trained) continue;
      final SessionRef? up = l.makesUp;
      if (up != null) {
        final LogFact? had = _makeUps[up];
        if (had == null || l.day.isBefore(had.day)) _makeUps[up] = l;
        continue;
      }
      final SessionRef? ref = l.ref;
      if (ref != null) {
        _byRef[ref] = _better(_byRef[ref], l.outcome);
      } else {
        final String k = '${startOfDay(l.day)}|${baseKey(l.key)}';
        _byDayKey[k] = _better(_byDayKey[k], l.outcome);
      }
    }
  }

  final Map<SessionRef, SessionOutcome> _byRef = <SessionRef, SessionOutcome>{};
  final Map<String, SessionOutcome> _byDayKey = <String, SessionOutcome>{};
  final Map<SessionRef, LogFact> _makeUps = <SessionRef, LogFact>{};

  static SessionOutcome _better(SessionOutcome? had, SessionOutcome now) =>
      had == SessionOutcome.done ? had! : now;

  /// The best trained outcome for [e]: by ref, or by day and key for logs
  /// written before refs.
  SessionOutcome? outcomeFor(LedgerEntry e) {
    final SessionOutcome? byRef = _byRef[e.ref];
    if (byRef != null) return byRef;
    final SessionSnapshot? s = e.snapshot;
    if (s == null) return null;
    return _byDayKey['${e.ref.day}|${baseKey(s.key)}'];
  }

  /// The first done or partial log that makes [ref] up.
  LogFact? makeUpOf(SessionRef ref) => _makeUps[ref];
}

EntryStatus entryStatus(LedgerEntry e, LogIndex logs) {
  switch (logs.outcomeFor(e)) {
    case SessionOutcome.done:
      return EntryStatus.kept;
    case SessionOutcome.partial:
      return EntryStatus.partial;
    case SessionOutcome.skipped:
    case null:
      break;
  }
  if (e.skip == SkipKind.excused) return EntryStatus.excused;
  if (logs.makeUpOf(e.ref) != null) return EntryStatus.madeUp;
  if (e.writtenOffAt != null) return EntryStatus.writtenOff;
  // A skip the coach chose to keep owed stays owed, at no cost.
  if (e.miss == MissCost.none && e.skip != SkipKind.owed) {
    return EntryStatus.missed;
  }
  return EntryStatus.owed;
}

/// Each day's scheduled sessions as they stood that day: the authored week's,
/// or else the table's.
typedef DayPlan = List<PlannedSession> Function(DateTime day);

/// Closes every day from the one after [CoachState.closedThrough] (or from
/// [createdAt], the first time) to yesterday: each session [planFor] gives for
/// a closing day and that has no entry yet becomes one. Entries already in the
/// ledger, and days already closed, are never touched again, so a later edit
/// to the plan cannot rewrite what was scheduled. Each new entry carries the
/// [MissCost] the intake asks for now.
({List<LedgerEntry> ledger, DateTime? closedThrough}) closeDays(
  CoachState state,
  DayPlan planFor,
  DateTime now, {
  required DateTime createdAt,
}) {
  final DateTime yesterday = addDays(startOfDay(now), -1);
  final DateTime? through = state.closedThrough;
  DateTime day = through == null ? startOfDay(createdAt) : addDays(through, 1);
  if (day.isAfter(yesterday)) {
    return (ledger: state.ledger, closedThrough: through);
  }
  final Set<SessionRef> known = <SessionRef>{
    for (final LedgerEntry e in state.ledger) e.ref,
  };
  final List<LedgerEntry> ledger = <LedgerEntry>[...state.ledger];
  final MissCost miss = missCostFor(state.intake);
  while (!day.isAfter(yesterday)) {
    final List<PlannedSession> planned = <PlannedSession>[...planFor(day)]
      ..sort(
        (PlannedSession a, PlannedSession b) =>
            a.ref.ordinal.compareTo(b.ref.ordinal),
      );
    for (final PlannedSession p in planned) {
      if (known.add(p.ref)) {
        ledger.add(
          LedgerEntry(
            ref: p.ref,
            snapshot: p.snapshot,
            closedAt: now,
            miss: miss,
          ),
        );
      }
    }
    day = addDays(day, 1);
  }
  return (ledger: ledger, closedThrough: yesterday);
}

/// [ledger] with each snapshot dropped whose session a log now holds as
/// served (the refs in [servedRefs]).
List<LedgerEntry> pruneSnapshots(
  List<LedgerEntry> ledger,
  Set<SessionRef> servedRefs,
) => <LedgerEntry>[
  for (final LedgerEntry e in ledger)
    e.snapshot != null && servedRefs.contains(e.ref) ? e.withoutSnapshot() : e,
];

// ---------------------------------------------------------------------------
// The report.

/// An owed session, for the owed card and the request.
class OwedSession {
  const OwedSession(this.entry);

  final LedgerEntry entry;

  SessionRef get ref => entry.ref;
  String? get title => entry.snapshot?.spec.title;
  int? get minutes => entry.snapshot?.minutes;
}

/// A week's standing at its end, for the history chart.
typedef StandingPoint = ({DateTime week, int points});

/// The closest medal not yet earned.
class MedalProgress {
  const MedalProgress({
    required this.rule,
    required this.have,
    required this.need,
    required this.unit,
  });

  final MedalRule rule;
  final num have;
  final num need;

  /// sessions, hours, km, weeks, made up.
  final String unit;

  double get fraction => need <= 0 ? 0 : math.min(1, have / need);

  Map<String, Object?> toJson() => <String, Object?>{
    'title': rule.title,
    'progress': (fraction * 100).round() / 100,
    'have': have is int ? have : (have * 10).round() / 10,
    'need': need,
    'unit': unit,
  };
}

/// What the coach is told of the person's record: [toJson]'s keys are the
/// `stats` allowlist (docs/fitness/coach-contract.md).
class CoachStats {
  const CoachStats({
    required this.points,
    required this.level,
    required this.changeThisWeek,
    required this.bestLevel,
    required this.streak,
    required this.longestStreak,
    required this.sessionsThisWeek,
    required this.minutesThisWeek,
    required this.sessionsLastWeek,
    required this.minutesLastWeek,
    required this.doneShare4Weeks,
    required this.owed,
    required this.moves14Days,
    required this.medals14Days,
    required this.nextMedals,
  });

  final int points;

  /// Index into [standingLevels].
  final int level;
  final int changeThisWeek;
  final int bestLevel;
  final int streak;
  final int longestStreak;
  final int sessionsThisWeek;
  final int minutesThisWeek;
  final int sessionsLastWeek;
  final int minutesLastWeek;

  /// Kept or partial among the entries of the last 28 closed days that were
  /// not excused; null with none.
  final double? doneShare4Weeks;
  final int owed;
  final int moves14Days;

  /// Titles.
  final List<String> medals14Days;
  final List<MedalProgress> nextMedals;

  String get levelName => standingLevels[level].name;

  /// The points the next level starts at, or null at the top.
  int? get nextLevelFrom =>
      level + 1 < standingLevels.length ? standingLevels[level + 1].from : null;

  /// How far through this level, 0 to 1; 1 at the top.
  double get levelProgress {
    final int? next = nextLevelFrom;
    if (next == null) return 1;
    final int from = standingLevels[level].from;
    return (points - from) / (next - from);
  }

  static const Set<String> keys = <String>{
    'standing',
    'streak',
    'thisWeek',
    'lastWeek',
    'doneShare4Weeks',
    'owed',
    'moves14Days',
    'medals14Days',
    'nextMedals',
  };

  Map<String, Object?> toJson() => <String, Object?>{
    'standing': <String, Object?>{
      'points': points,
      'level': levelName,
      'changeThisWeek': changeThisWeek,
      'best': standingLevels[bestLevel].name,
    },
    'streak': <String, Object?>{'current': streak, 'longest': longestStreak},
    'thisWeek': <String, Object?>{
      'sessions': sessionsThisWeek,
      'minutes': minutesThisWeek,
    },
    'lastWeek': <String, Object?>{
      'sessions': sessionsLastWeek,
      'minutes': minutesLastWeek,
    },
    'doneShare4Weeks': doneShare4Weeks == null
        ? null
        : (doneShare4Weeks! * 100).round() / 100,
    'owed': owed,
    'moves14Days': moves14Days,
    'medals14Days': medals14Days,
    'nextMedals': <Object?>[
      for (final MedalProgress m in nextMedals) m.toJson(),
    ],
  };
}

/// Everything derived at one open.
class RewardsReport {
  const RewardsReport({
    required this.statuses,
    required this.owed,
    required this.stats,
    required this.history,
    required this.newMedals,
    required this.longestStreak,
    required this.bestLevel,
    required this.keptWeeks,
    this.outside = const <WorkoutRecord>[],
    this.commitments = const <CommitmentView>[],
  });

  /// Every entry's status, in ledger order.
  final List<(LedgerEntry, EntryStatus)> statuses;

  /// Open owed entries, oldest first.
  final List<OwedSession> owed;
  final CoachStats stats;

  /// Standing at the end of each week from the first event to this one
  /// (this week's is its points so far).
  final List<StandingPoint> history;

  /// Medals earned and not yet in [CoachState.medals], to store and announce.
  final List<MedalAward> newMedals;

  /// High-water marks to store: never below what the state already holds.
  final int longestStreak;
  final int bestLevel;

  /// The Mondays of weeks kept, oldest first.
  final List<DateTime> keptWeeks;

  /// Workouts Health recorded that no log or credit made a planned session.
  final List<WorkoutRecord> outside;

  /// Every commitment as it stands, in the order made.
  final List<CommitmentView> commitments;
}

/// A commitment with its status and progress at the report's time.
typedef CommitmentView = ({
  Commitment commitment,
  CommitStatus status,
  int have,
});

enum _Week { kept, broken, neutral }

class _Event {
  const _Event(this.day, this.rank, this.ordinal, this.kind);

  final DateTime day;

  /// Within a day: the day's entries (by ordinal), then make-ups, then the
  /// week's bonus.
  final int rank;
  final int ordinal;
  final StandingEvent kind;
}

const List<int> _sessionSteps = <int>[10, 50, 100];
const List<int> _hourSteps = <int>[10, 25, 50, 100];
const List<int> _kmSteps = <int>[50, 100, 250, 500];
const List<int> _streakSteps = <int>[4, 12, 26, 52];
const int _madeGood = 5;
const int _blockDays = 28;
const double _blockShare = 0.75;

MedalRule ruleFor(String id) => medalRules.firstWhere(
  (MedalRule r) => r.id.endsWith('-') ? id.startsWith(r.id) : r.id == id,
);

/// Derives everything from [state] and [logs] at [now]. [logs] must be the
/// whole history: an entry whose log has aged out of a shorter window reads
/// as owed. [workoutKm] is the distance of finished workouts since
/// [CoachState.takenOverAt] or the state's start, read from Health on the
/// device; null leaves the distance medals alone. [nameOf] names a variant id
/// for a personal best's detail.
RewardsReport rewardsReport({
  required CoachState state,
  required List<LogFact> logs,
  required DateTime now,
  double? workoutKm,
  String Function(String variant)? nameOf,
}) => _report(
  state: state,
  // A workout the coach counted as a session is that session's log.
  logs: <LogFact>[...logs, ...creditFacts(state)],
  outside: outsideWorkouts(state, logs),
  now: now,
  workoutKm: workoutKm,
  nameOf: nameOf,
);

RewardsReport _report({
  required CoachState state,
  required List<LogFact> logs,
  required List<WorkoutRecord> outside,
  required DateTime now,
  double? workoutKm,
  String Function(String variant)? nameOf,
}) {
  final DateTime today = startOfDay(now);
  final DateTime thisWeek = weekOf(today);
  final DateTime? through = state.closedThrough;
  final LogIndex index = LogIndex(logs);

  final List<(LedgerEntry, EntryStatus)> statuses =
      <(LedgerEntry, EntryStatus)>[
        for (final LedgerEntry e in state.ledger) (e, entryStatus(e, index)),
      ];

  final List<OwedSession> owed =
      <OwedSession>[
        for (final (LedgerEntry e, EntryStatus s) in statuses)
          if (s == EntryStatus.owed) OwedSession(e),
      ]..sort((OwedSession a, OwedSession b) {
        final int byDay = a.ref.day.compareTo(b.ref.day);
        return byDay != 0 ? byDay : a.ref.ordinal.compareTo(b.ref.ordinal);
      });

  // Weeks: only those wholly closed are judged.
  final Map<DateTime, List<(LedgerEntry, EntryStatus)>> byWeek =
      <DateTime, List<(LedgerEntry, EntryStatus)>>{};
  for (final (LedgerEntry, EntryStatus) es in statuses) {
    byWeek.putIfAbsent(weekOf(es.$1.ref.day), () => []).add(es);
  }
  final DateTime? lastClosedWeek = through == null
      ? null
      : (through.weekday == DateTime.sunday
            ? weekOf(through)
            : addDays(weekOf(through), -7));

  _Week judge(DateTime monday) {
    final List<(LedgerEntry, EntryStatus)> week =
        byWeek[monday] ?? const <(LedgerEntry, EntryStatus)>[];
    final DateTime sunday = addDays(monday, 6);
    bool any = false;
    // A miss that costs nothing ([MissCost.none]) never breaks the run,
    // nor lets the week count as kept.
    bool short = false;
    for (final (LedgerEntry e, EntryStatus s) in week) {
      switch (s) {
        case EntryStatus.excused:
          continue;
        case EntryStatus.missed:
          short = true;
        case EntryStatus.kept:
        case EntryStatus.partial:
          any = true;
        case EntryStatus.madeUp:
          final DateTime when = startOfDay(index.makeUpOf(e.ref)!.day);
          if (!when.isAfter(sunday)) {
            any = true;
          } else if (e.miss == MissCost.none) {
            short = true;
          } else {
            return _Week.broken;
          }
        case EntryStatus.writtenOff:
        case EntryStatus.owed:
          if (e.miss != MissCost.none) return _Week.broken;
          short = true;
      }
    }
    return any && !short ? _Week.kept : _Week.neutral;
  }

  final List<DateTime> keptWeeks = <DateTime>[];
  int run = 0;
  int longest = 0;
  if (lastClosedWeek != null && byWeek.isNotEmpty) {
    DateTime monday = byWeek.keys.reduce(
      (DateTime a, DateTime b) => a.isBefore(b) ? a : b,
    );
    while (!monday.isAfter(lastClosedWeek)) {
      switch (judge(monday)) {
        case _Week.kept:
          run++;
          keptWeeks.add(monday);
          longest = math.max(longest, run);
        case _Week.broken:
          run = 0;
        case _Week.neutral:
          break;
      }
      monday = addDays(monday, 7);
    }
  }

  // Standing, replayed in day order.
  final List<_Event> events = <_Event>[];
  for (final (LedgerEntry e, EntryStatus s) in statuses) {
    DateTime day = e.ref.day;
    if (e.skip != null) {
      final DateTime skipped = startOfDay(e.closedAt);
      if (skipped.isBefore(day)) day = skipped;
    }
    StandingEvent? kind;
    switch (s) {
      case EntryStatus.kept:
        kind = StandingEvent.kept;
      case EntryStatus.partial:
        kind = StandingEvent.partial;
      case EntryStatus.excused:
      case EntryStatus.missed:
        kind = null;
      case EntryStatus.madeUp:
      case EntryStatus.writtenOff:
      case EntryStatus.owed:
        kind = switch (e.miss) {
          MissCost.full => StandingEvent.missed,
          MissCost.light => StandingEvent.missedLight,
          MissCost.none => null,
        };
    }
    // A miss on a day not yet closed (a skip ahead) is known now.
    if (kind != null && !day.isAfter(today)) {
      events.add(_Event(day, 0, e.ref.ordinal, kind));
    }
    if (s == EntryStatus.madeUp) {
      DateTime up = startOfDay(index.makeUpOf(e.ref)!.day);
      if (up.isBefore(day)) up = day;
      if (!up.isAfter(today)) {
        events.add(_Event(up, 1, e.ref.ordinal, StandingEvent.madeUp));
      }
    }
  }
  // Today's (and any unclosed day's) sessions count as soon as they are
  // logged, not only once their day closes.
  final Set<SessionRef> inLedger = <SessionRef>{
    for (final LedgerEntry e in state.ledger) e.ref,
  };
  final Map<SessionRef, SessionOutcome> pending =
      <SessionRef, SessionOutcome>{};
  for (final LogFact l in logs) {
    final SessionRef? ref = l.ref;
    if (ref == null || l.makesUp != null || !l.trained) continue;
    if (inLedger.contains(ref) || ref.day.isAfter(today)) continue;
    if (through != null && !ref.day.isAfter(through)) continue;
    pending[ref] = LogIndex._better(pending[ref], l.outcome);
  }
  for (final MapEntry<SessionRef, SessionOutcome> p in pending.entries) {
    events.add(
      _Event(
        p.key.day,
        0,
        p.key.ordinal,
        p.value == SessionOutcome.done
            ? StandingEvent.kept
            : StandingEvent.partial,
      ),
    );
  }
  for (final DateTime monday in keptWeeks) {
    events.add(_Event(addDays(monday, 6), 2, 0, StandingEvent.fullWeek));
  }
  final Map<DateTime, int> outsideInWeek = <DateTime, int>{};
  for (final WorkoutRecord w in outside) {
    final DateTime day = startOfDay(w.start);
    if (day.isAfter(today)) continue;
    if (w.credit == WorkoutCredit.bonus) {
      events.add(_Event(day, 1, 0, StandingEvent.outsideBonus));
      continue;
    }
    if (w.minutes < outsideMinMinutes) continue;
    final int n = outsideInWeek[weekOf(day)] ?? 0;
    if (n >= outsidePerWeek) continue;
    outsideInWeek[weekOf(day)] = n + 1;
    events.add(_Event(day, 1, 0, StandingEvent.outside));
  }
  final List<CommitmentView> commitments = <CommitmentView>[];
  for (final Commitment c in state.commitments) {
    final ({CommitStatus status, int have, DateTime? on}) v = commitmentStatus(
      c,
      logs,
      outside,
      now,
    );
    commitments.add((commitment: c, status: v.status, have: v.have));
    if (v.on case final DateTime on when v.status != CommitStatus.open) {
      events.add(
        _Event(
          on,
          2,
          0,
          v.status == CommitStatus.kept
              ? StandingEvent.commitKept
              : StandingEvent.commitBroken,
        ),
      );
    }
  }
  events.sort((_Event a, _Event b) {
    final int byDay = a.day.compareTo(b.day);
    if (byDay != 0) return byDay;
    final int byRank = a.rank.compareTo(b.rank);
    return byRank != 0 ? byRank : a.ordinal.compareTo(b.ordinal);
  });

  int points = 0;
  int bestLevel = state.bestLevel;
  int pointsBeforeThisWeek = 0;
  final List<StandingPoint> history = <StandingPoint>[];
  if (events.isNotEmpty) {
    DateTime week = weekOf(events.first.day);
    int i = 0;
    while (!week.isAfter(thisWeek)) {
      final DateTime next = addDays(week, 7);
      while (i < events.length && events[i].day.isBefore(next)) {
        points = standingStep(points, events[i].kind);
        bestLevel = math.max(bestLevel, standingLevel(points));
        i++;
      }
      if (week.isBefore(thisWeek)) pointsBeforeThisWeek = points;
      history.add((week: week, points: points));
      week = next;
    }
  }

  // Counts.
  int doneLogs = 0;
  double minutes = 0;
  int weekSessions(DateTime monday) =>
      logs.where((LogFact l) => l.trained && weekOf(l.day) == monday).length;
  int weekMinutes(DateTime monday) => logs
      .where((LogFact l) => l.trained && weekOf(l.day) == monday)
      .fold(
        0,
        (int sum, LogFact l) =>
            sum +
            (l.outcome == SessionOutcome.done ? l.minutes : l.minutes ~/ 2),
      );
  for (final LogFact l in logs) {
    if (l.outcome == SessionOutcome.done) {
      doneLogs++;
      minutes += l.minutes;
    } else if (l.outcome == SessionOutcome.partial) {
      minutes += l.minutes / 2;
    }
  }
  final double hours = minutes / 60;
  final int madeUp = statuses
      .where(((LedgerEntry, EntryStatus) es) => es.$2 == EntryStatus.madeUp)
      .length;

  double? share;
  if (through != null) {
    final DateTime from = addDays(through, -27);
    int counted = 0;
    int done = 0;
    for (final (LedgerEntry e, EntryStatus s) in statuses) {
      if (e.ref.day.isBefore(from) || e.ref.day.isAfter(through)) continue;
      if (s == EntryStatus.excused) continue;
      counted++;
      if (s == EntryStatus.kept || s == EntryStatus.partial) done++;
    }
    share = counted == 0 ? null : done / counted;
  }

  // Medals.
  final Set<String> held = <String>{
    for (final MedalAward a in state.medals) a.id,
  };
  final List<MedalAward> fresh = <MedalAward>[];
  void award(String id, [String? detail]) {
    if (held.add(id)) fresh.add(MedalAward(id, now, detail: detail));
  }

  if (doneLogs >= 1) award('first-session');
  if (keptWeeks.isNotEmpty) award('first-full-week');
  for (final int n in _streakSteps) {
    if (longest >= n) award('streak-$n');
  }
  for (final int n in _sessionSteps) {
    if (doneLogs >= n) award('sessions-$n');
  }
  for (final int n in _hourSteps) {
    if (hours >= n) award('hours-$n');
  }
  if (workoutKm != null) {
    for (final int n in _kmSteps) {
      if (workoutKm >= n) award('km-$n');
    }
  }
  if (madeUp >= _madeGood) award('made-good');

  final DateTime? takenOver = state.takenOverAt;
  if (takenOver != null && through != null) {
    final DateTime start = startOfDay(takenOver);
    for (int n = 1; ; n++) {
      final DateTime first = addDays(start, _blockDays * (n - 1));
      final DateTime last = addDays(first, _blockDays - 1);
      if (last.isAfter(through)) break;
      int counted = 0;
      int done = 0;
      for (final (LedgerEntry e, EntryStatus s) in statuses) {
        if (e.ref.day.isBefore(first) || e.ref.day.isAfter(last)) continue;
        if (s == EntryStatus.excused) continue;
        counted++;
        if (s == EntryStatus.kept || s == EntryStatus.partial) done++;
      }
      if (counted > 0 && done >= counted * _blockShare) {
        award('block-$n', 'Block $n');
      }
    }
  }

  for (final ({String variant, String detail}) pb in personalBests(logs)) {
    final String id = 'pb-${pb.variant}';
    if (!knownMedal(id)) continue;
    final String name = nameOf?.call(pb.variant) ?? pb.variant;
    award(id, '$name, ${pb.detail}');
  }

  // The two closest medals not yet earned.
  final List<MedalProgress> next = <MedalProgress>[];
  void nextOf(List<int> steps, String prefix, num have, String unit) {
    for (final int n in steps) {
      if (!held.contains('$prefix$n')) {
        next.add(
          MedalProgress(
            rule: ruleFor('$prefix$n'),
            have: have,
            need: n,
            unit: unit,
          ),
        );
        return;
      }
    }
  }

  nextOf(_sessionSteps, 'sessions-', doneLogs, 'sessions');
  nextOf(_hourSteps, 'hours-', hours, 'hours');
  if (workoutKm != null) nextOf(_kmSteps, 'km-', workoutKm, 'km');
  nextOf(_streakSteps, 'streak-', run, 'weeks');
  if (!held.contains('made-good') && madeUp > 0) {
    next.add(
      MedalProgress(
        rule: ruleFor('made-good'),
        have: madeUp,
        need: _madeGood,
        unit: 'made up',
      ),
    );
  }
  next.sort(
    (MedalProgress a, MedalProgress b) => b.fraction.compareTo(a.fraction),
  );

  final DateTime fortnight = addDays(today, -13);
  final List<MedalAward> all = <MedalAward>[...state.medals, ...fresh];
  final CoachStats stats = CoachStats(
    points: points,
    level: standingLevel(points),
    changeThisWeek: points - pointsBeforeThisWeek,
    bestLevel: bestLevel,
    streak: run,
    longestStreak: math.max(state.longestStreak, longest),
    sessionsThisWeek: weekSessions(thisWeek),
    minutesThisWeek: weekMinutes(thisWeek),
    sessionsLastWeek: weekSessions(addDays(thisWeek, -7)),
    minutesLastWeek: weekMinutes(addDays(thisWeek, -7)),
    doneShare4Weeks: share,
    owed: owed.length,
    moves14Days: state.moves
        .where((MoveRecord m) => !startOfDay(m.at).isBefore(fortnight))
        .length,
    medals14Days: <String>[
      for (final MedalAward a in all)
        if (!startOfDay(a.at).isBefore(fortnight)) ruleFor(a.id).title,
    ],
    nextMedals: next.take(2).toList(),
  );

  return RewardsReport(
    statuses: statuses,
    owed: owed,
    stats: stats,
    history: history,
    newMedals: fresh,
    longestStreak: stats.longestStreak,
    bestLevel: bestLevel,
    keptWeeks: keptWeeks,
    outside: outside,
    commitments: commitments,
  );
}

/// The stats the coach is sent (`stats` in the request).
CoachStats coachStats({
  required CoachState state,
  required List<LogFact> logs,
  required DateTime now,
  double? workoutKm,
}) => rewardsReport(
  state: state,
  logs: logs,
  now: now,
  workoutKm: workoutKm,
).stats;

/// Each variant's first personal best: the first session whose best set beats
/// every earlier one, after at least two earlier sessions of it. A rep set
/// beats the best so far with more reps at the same or more kg, or more kg at
/// the same or more reps; a hold beats it by lasting longer.
List<({String variant, String detail})> personalBests(List<LogFact> logs) {
  final List<LogFact> ordered =
      logs.where((LogFact l) => l.trained && l.sets.isNotEmpty).toList()
        ..sort((LogFact a, LogFact b) => a.day.compareTo(b.day));
  final Map<String, ({double kg, int reps, int seconds})> best =
      <String, ({double kg, int reps, int seconds})>{};
  final Map<String, int> sessions = <String, int>{};
  final Set<String> done = <String>{};
  final List<({String variant, String detail})> out =
      <({String variant, String detail})>[];

  bool beats(
    ({double kg, int reps, int seconds}) s,
    ({double kg, int reps, int seconds}) b,
  ) => s.seconds > 0 || b.seconds > 0
      ? s.seconds > b.seconds
      : (s.kg >= b.kg && s.reps > b.reps) || (s.kg > b.kg && s.reps >= b.reps);

  ({double kg, int reps, int seconds}) higher(
    ({double kg, int reps, int seconds}) a,
    ({double kg, int reps, int seconds}) b,
  ) {
    if (a.seconds != b.seconds) return a.seconds > b.seconds ? a : b;
    if (a.kg != b.kg) return a.kg > b.kg ? a : b;
    return a.reps >= b.reps ? a : b;
  }

  for (final LogFact l in ordered) {
    final Map<String, ({double kg, int reps, int seconds})> top =
        <String, ({double kg, int reps, int seconds})>{};
    for (final SetResult s in l.sets) {
      final ({double kg, int reps, int seconds}) v = (
        kg: s.kg ?? 0,
        reps: s.reps ?? 0,
        seconds: s.seconds ?? 0,
      );
      if (v.reps == 0 && v.seconds == 0) continue;
      final ({double kg, int reps, int seconds})? had = top[s.variant];
      top[s.variant] = had == null ? v : higher(had, v);
    }
    for (final MapEntry<String, ({double kg, int reps, int seconds})> t
        in top.entries) {
      final ({double kg, int reps, int seconds})? had = best[t.key];
      final int before = sessions[t.key] ?? 0;
      if (had != null &&
          before >= 2 &&
          !done.contains(t.key) &&
          beats(t.value, had)) {
        done.add(t.key);
        out.add((variant: t.key, detail: _setWords(t.value)));
      }
      best[t.key] = had == null ? t.value : higher(had, t.value);
      sessions[t.key] = before + 1;
    }
  }
  return out;
}

String _setWords(({double kg, int reps, int seconds}) s) {
  if (s.seconds > 0) return '${s.seconds} s hold';
  if (s.kg <= 0) return '${s.reps} reps';
  final String kg = s.kg == s.kg.roundToDouble()
      ? s.kg.toStringAsFixed(0)
      : s.kg.toStringAsFixed(1);
  return '${s.reps} reps at $kg kg';
}
