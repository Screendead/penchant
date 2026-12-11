// Where the person is in the programme, and which session falls on which
// day. The week is replayed from the logs from the week the person chose:
// advance after a clean week with most sessions done, drop back a week after
// a bad check-in. Nothing advances on the calendar alone.

import 'dart:math' as math;

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/read.dart' show dayKey;
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart';

enum CheckInVerdict { carryOn, dropBack }

class TrainState {
  const TrainState({required this.week, this.lighterWeek = false});

  /// The programme week.
  final int week;
  final bool lighterWeek;
}

/// What one session's check-ins call for. Calling the whole session too
/// hard in its feedback, feeling unwell or wiped out straight after (the
/// answer logs made before the feedback form carry), or drained or worse
/// the next morning, eases the plan back a week; ordinary tiredness does
/// not. Soreness only in the trained muscles is not a trigger, so it has no
/// Felt.
CheckInVerdict checkInVerdict(SessionLog log) =>
    log.feltAfter == Felt.worse ||
        log.feedback?.load == LoadFeel.hard ||
        log.feltNextDay == Felt.drained ||
        log.feltNextDay == Felt.worse
    ? CheckInVerdict.dropBack
    : CheckInVerdict.carryOn;

/// The oldest session done (or partly done) 12 to 48 hours ago whose
/// next-day check is unanswered. The question is about the day, so one
/// answer covers every session of it. Unanswered, it counts as fine.
SessionLog? awaitingNextDayCheck(List<SessionLog> logs, DateTime now) {
  final Set<DateTime> answered = _answeredDays(logs);
  SessionLog? oldest;
  DateTime? oldestAt;
  for (final SessionLog log in logs) {
    if (log.outcome == SessionOutcome.skipped ||
        log.isSnack ||
        answered.contains(startOfDay(log.plannedFor))) {
      continue;
    }
    final DateTime at = log.loggedAt ?? log.plannedFor;
    final Duration age = now.difference(at);
    if (age < const Duration(hours: 12) || age > const Duration(hours: 48)) {
      continue;
    }
    if (oldestAt == null || at.isBefore(oldestAt)) {
      oldest = log;
      oldestAt = at;
    }
  }
  return oldest;
}

TrainState trainState({
  required TrainingProfile profile,
  required List<SessionLog> logs,
  required DateTime now,
}) {
  final _Position p = _position(profile, logs, now);
  return TrainState(week: p.week, lighterWeek: isLighterWeek(p.week));
}

/// The main sessions of the next [days] days from today, at the profile's
/// time, leaving out any already logged. Days past the current week repeat
/// it: the next week is earned, not scheduled. A day inside one of the
/// coach's [authored] weeks serves that week's sessions instead of the
/// table's. [readiness] changes today's sessions only, and only the table's
/// while [coachRuns]: then an authored week's sessions are the coach's call,
/// and it is sent the readiness level to make it. Snacks are never here.
/// None until the person has chosen where to start.
List<ScheduledSession> upcoming({
  required TrainingProfile profile,
  required List<SessionLog> logs,
  required Readiness readiness,
  required DateTime now,
  int days = 7,
  List<AuthoredWeek> authored = const <AuthoredWeek>[],
  CoachMenu? menu,
  bool coachRuns = false,
}) {
  if (profile.startWeek == null) return const <ScheduledSession>[];
  final _Position p = _position(profile, logs, now);
  final DateTime today = startOfDay(now);
  final List<SessionPlan> week = weekSessions(
    p.week,
    equipment: profile.equipment,
    cardio: profile.cardio,
  );
  final bool daily = isDailyWeek(p.week);
  final Map<int, List<SessionPlan>> layout = daily
      ? const <int, List<SessionPlan>>{}
      : _layout(week, profile.weekdays);
  final Set<String> logged = <String>{
    for (final SessionLog l in logs) _dayKey(l.plannedFor, l.sessionKey),
  };
  final int minute = profile.trainAtMinute.clamp(0, 24 * 60 - 1);

  final List<ScheduledSession> out = <ScheduledSession>[];
  for (int i = 0; i < days; i++) {
    final DateTime d = addDays(today, i);
    // A check-in today that drops back starts tomorrow: nothing more today.
    if (d.isBefore(p.since)) continue;
    final AuthoredWeek? week0 = authoredWeekFor(authored, d);
    final bool coachWrote = week0 != null && menu != null;
    final List<(String, SessionPlan)> plans = coachWrote
        ? <(String, SessionPlan)>[
            for (final PlannedSession s in week0.sessions)
              if (s.ref.day == d)
                ('${s.ref}', planFromSnapshot(s.snapshot, menu)),
          ]
        : <(String, SessionPlan)>[
            for (final (int k, SessionPlan plan)
                in (daily
                        ? <SessionPlan>[
                            week[daysBetween(p.since, d) % week.length],
                          ]
                        : layout[d.weekday] ?? const <SessionPlan>[])
                    .indexed)
              ('${dayKey(d)}/${k + 1}', plan),
          ];
    for (final (String ref, SessionPlan plan) in plans) {
      if (logged.contains(_dayKey(d, plan.key))) continue;
      final SessionPlan shown = i == 0 && !(coachRuns && coachWrote)
          ? applyReadiness(plan, readiness)
          : plan;
      out.add(
        ScheduledSession(
          plan: shown,
          at: DateTime(d.year, d.month, d.day, minute ~/ 60, minute % 60),
          swappedFrom: identical(shown, plan) ? null : plan,
          ref: ref,
        ),
      );
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// The replay.

class _Position {
  const _Position({required this.week, required this.since});

  final int week;

  /// The day the current week began.
  final DateTime since;
}

_Position _position(
  TrainingProfile profile,
  List<SessionLog> logs,
  DateTime now,
) {
  final DateTime today = startOfDay(now);
  final int start = (profile.startWeek ?? 1).clamp(1, programmeWeeks());
  // Choosing a week starts afresh from it: logs from before are history.
  final DateTime setDay = startOfDay(profile.weekSetAt);
  final DateTime begin = setDay.isAfter(today) ? today : setDay;
  final List<SessionLog> relevant = <SessionLog>[
    for (final SessionLog l in logs)
      if (!startOfDay(l.plannedFor).isBefore(begin) &&
          !(l.loggedAt?.isBefore(profile.weekSetAt) ?? false))
        l,
  ]..sort((SessionLog a, SessionLog b) => a.plannedFor.compareTo(b.plannedFor));

  // The logs reach back only so far, so the oldest one's key, which records
  // the week it was served under, anchors the replay.
  int week = start;
  DateTime since = begin;
  for (final SessionLog l in relevant) {
    final int? keyed = sessionKeyWeek(l.sessionKey);
    if (keyed == null) continue;
    week = math.max(1, keyed);
    if (week != start) since = startOfDay(l.plannedFor);
    break;
  }

  final Map<DateTime, List<SessionLog>> byDay = <DateTime, List<SessionLog>>{};
  for (final SessionLog l in relevant) {
    byDay.putIfAbsent(startOfDay(l.plannedFor), () => <SessionLog>[]).add(l);
  }

  DateTime? lastDrop;
  // A check-in's verdict takes effect the day after its session; today's
  // sessions can already set tomorrow's week.
  final DateTime end = addDays(today, 1);
  for (DateTime d = addDays(since, 1); !d.isAfter(end); d = addDays(d, 1)) {
    final CheckInVerdict v = _worst(byDay[addDays(d, -1)]);
    // At most one drop a week, and never below the chosen start: bad days
    // hold the week, they cannot wind it back to the beginning.
    if (v == CheckInVerdict.dropBack &&
        (lastDrop == null || daysBetween(lastDrop, d) >= 7)) {
      lastDrop = d;
      final int back = isLighterWeek(week) ? week : week - 1;
      if (back >= start && back != week) {
        week = back;
        since = d;
      }
      continue;
    }
    if (d.isAfter(today) || daysBetween(since, d) < 7) continue;
    final int planned = weekSessions(
      week,
      equipment: profile.equipment,
      cardio: profile.cardio,
    ).length;
    final List<SessionLog> window = <SessionLog>[
      for (int k = 7; k >= 1; k--) ...?byDay[addDays(d, -k)],
    ];
    if (!_cleanWeek(window, planned)) continue;
    week++;
    since = d;
  }
  return _Position(week: week, since: since);
}

CheckInVerdict _worst(List<SessionLog>? logs) {
  CheckInVerdict worst = CheckInVerdict.carryOn;
  for (final SessionLog l in logs ?? const <SessionLog>[]) {
    final CheckInVerdict v = checkInVerdict(l);
    if (v.index > worst.index) worst = v;
  }
  return worst;
}

/// A clean week over the last 7 days: no check-in that eases the plan back,
/// at least 80 % of the week's sessions done, and readiness downgrades on no
/// more than 2 days. A downgraded session done counts as done; an
/// unanswered next-morning check counts as fine.
bool _cleanWeek(List<SessionLog> window, int planned) {
  final Set<String> done = <String>{};
  final Set<DateTime> downgraded = <DateTime>{};
  for (final SessionLog l in window) {
    if (checkInVerdict(l) != CheckInVerdict.carryOn) return false;
    if (l.sessionKey.contains(readinessKeyMark)) {
      downgraded.add(startOfDay(l.plannedFor));
    }
    if (l.outcome == SessionOutcome.done &&
        sessionKeyWeek(l.sessionKey) != null) {
      done.add(_dayKey(l.plannedFor, l.sessionKey));
    }
  }
  return planned > 0 &&
      done.length * 5 >= planned * 4 &&
      downgraded.length <= 2;
}

/// Days with a next-day answer on any of their sessions.
Set<DateTime> _answeredDays(List<SessionLog> logs) => <DateTime>{
  for (final SessionLog l in logs)
    if (l.feltNextDay != null) startOfDay(l.plannedFor),
};

String _dayKey(DateTime day, String key) {
  final DateTime d = startOfDay(day);
  final int mark = key.indexOf(readinessKeyMark);
  return '${d.year}-${d.month}-${d.day} ${mark < 0 ? key : key.substring(0, mark)}';
}

// ---------------------------------------------------------------------------
// Placing a week's sessions on weekdays.

bool _isHard(SessionPlan p) =>
    p.kind == SessionKind.intervals || p.kind == SessionKind.strength;

bool _isIntervals(SessionPlan p) => p.kind == SessionKind.intervals;

bool _isLegHeavy(SessionPlan p) =>
    p.kind == SessionKind.strength &&
    (p.key.endsWith('str-a') || p.key.endsWith('str-c'));

/// Sessions on the chosen weekdays, at most two a day (lifting first). A week
/// with more than two a day's worth borrows the free days furthest from the
/// chosen ones. Hard sessions (intervals, strength) are placed by trying every
/// arrangement: never two interval days in a row, no intervals the day after
/// leg-heavy strength (A or C), strength and intervals on different days
/// where possible (§4.1), and as few hard days back to back as the days
/// allow, counting Sunday to Monday. Easy sessions fill the emptiest days.
Map<int, List<SessionPlan>> _layout(
  List<SessionPlan> sessions,
  Set<int> chosen,
) {
  final List<int> days =
      chosen.where((int d) => d >= 1 && d <= 7).toSet().toList()..sort();
  if (days.isEmpty) days.addAll(const <int>[1, 3, 5]);
  final int needed = math.min(7, (sessions.length + 1) ~/ 2);
  while (days.length < needed) {
    days
      ..add(_farthestFreeDay(days))
      ..sort();
  }
  final int n = days.length;
  final List<SessionPlan> hard = sessions.where(_isHard).toList();
  final List<SessionPlan> easy = sessions
      .where((SessionPlan p) => !_isHard(p))
      .toList();

  List<int> best = List<int>.filled(hard.length, 0);
  int bestCost = 1 << 30;
  final List<int> pick = List<int>.filled(hard.length, 0);
  final int combos = math.pow(n, hard.length).toInt();
  for (int c = 0; c < combos; c++) {
    int x = c;
    // The last session varies fastest, so among equal costs the first found
    // keeps the sessions in their order through the week.
    for (int i = hard.length - 1; i >= 0; i--) {
      pick[i] = x % n;
      x ~/= n;
    }
    final int cost = _placementCost(pick, hard, days);
    if (cost < bestCost) {
      bestCost = cost;
      best = List<int>.of(pick);
    }
  }

  final Map<int, List<SessionPlan>> byDay = <int, List<SessionPlan>>{
    for (final int d in days) d: <SessionPlan>[],
  };
  for (int i = 0; i < hard.length; i++) {
    byDay[days[best[i]]]!.add(hard[i]);
  }
  // Easy sessions go to the emptiest day, then away from their own kind: not
  // two of a kind on one day, nor on neighbouring days.
  final int cap = sessions.length <= 2 * n ? 2 : 3;
  for (final SessionPlan p in easy) {
    final String family = _family(p);
    bool same(int day) =>
        byDay[day]!.any((SessionPlan q) => _family(q) == family);
    int? target;
    List<int>? targetScore;
    for (final int d in days) {
      final List<SessionPlan> l = byDay[d]!;
      if (l.length >= cap) continue;
      final List<int> score = <int>[
        l.length,
        if (same(d)) 1 else 0,
        if (days.any((int o) => _cyclicGap(o, d) == 1 && same(o))) 1 else 0,
      ];
      if (targetScore == null || _less(score, targetScore)) {
        target = d;
        targetScore = score;
      }
    }
    byDay[target ?? days.first]!.add(p);
  }
  return <int, List<SessionPlan>>{
    for (final MapEntry<int, List<SessionPlan>> e in byDay.entries)
      e.key: <SessionPlan>[
        ...e.value.where((SessionPlan p) => p.kind == SessionKind.strength),
        ...e.value.where((SessionPlan p) => p.kind != SessionKind.strength),
      ],
  };
}

int _placementCost(List<int> pick, List<SessionPlan> hard, List<int> days) {
  final int n = days.length;
  final List<List<SessionPlan>> per = List<List<SessionPlan>>.generate(
    n,
    (_) => <SessionPlan>[],
  );
  for (int i = 0; i < hard.length; i++) {
    per[pick[i]].add(hard[i]);
  }
  int cost = 0;
  for (final List<SessionPlan> l in per) {
    final int intervals = l.where(_isIntervals).length;
    final int strength = l.length - intervals;
    if (l.length > 2 || intervals > 1 || strength > 1) cost += 1000;
    if (l.length == 2) cost += 30;
    if (intervals > 0 && strength > 0) cost += 20;
  }
  for (int a = 0; a < n; a++) {
    for (int b = 0; b < n; b++) {
      if (a == b || per[a].isEmpty || per[b].isEmpty) continue;
      if ((days[b] - days[a]) % 7 != 1) continue;
      cost += 10;
      if (!per[a].any(_isIntervals) && !per[b].any(_isIntervals)) cost += 5;
      if (per[a].any(_isIntervals) && per[b].any(_isIntervals)) cost += 100;
      if (per[a].any(_isLegHeavy) && per[b].any(_isIntervals)) cost += 40;
    }
  }
  return cost;
}

/// A session's template within its week: its key without the count suffix.
String _family(SessionPlan p) => p.key.replaceFirst(RegExp(r'-\d+$'), '');

int _cyclicGap(int a, int b) {
  final int diff = (a - b).abs();
  return math.min(diff, 7 - diff);
}

bool _less(List<int> a, List<int> b) {
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return a[i] < b[i];
  }
  return false;
}

/// The free day furthest from the chosen ones, then with the fewest chosen
/// neighbours, then the earliest.
int _farthestFreeDay(List<int> days) {
  int best = 0;
  List<int>? bestScore;
  for (int c = 1; c <= 7; c++) {
    if (days.contains(c)) continue;
    int gap = 7;
    for (final int d in days) {
      gap = math.min(gap, _cyclicGap(c, d));
    }
    final int neighbours = days.where((int d) => _cyclicGap(c, d) == 1).length;
    final List<int> score = <int>[-gap, neighbours];
    if (bestScore == null || _less(score, bestScore)) {
      best = c;
      bestScore = score;
    }
  }
  return best;
}

/// The coach's week holding [day], if it wrote one.
AuthoredWeek? authoredWeekFor(List<AuthoredWeek> weeks, DateTime day) {
  for (final AuthoredWeek w in weeks) {
    final int offset = daysBetween(w.weekStart, startOfDay(day));
    if (offset >= 0 && offset < 7) return w;
  }
  return null;
}
