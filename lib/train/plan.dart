// Where the person is in the programme, and which session falls on which
// day. The week is replayed from the logs under docs/fitness/evidence.md
// §1.4 and §3.3: advance only after a clean week, drop back a week on a bad
// check-in, move to pacing on a flare the day after or a second drop-back
// within 21 days, and stop for a doctor on a warning sign. Nothing advances
// on the calendar alone.

import 'dart:math' as math;

import 'package:tracker/data/day.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/readiness.dart';

enum CheckInVerdict { carryOn, dropBack, toPacing, stopSeeDoctor }

class TrainState {
  const TrainState({
    required this.week,
    this.lighterWeek = false,
    this.paused = false,
    this.pausedWhy,
    this.track = Track.normal,
    this.note,
  });

  /// The programme week, or the level while pacing.
  final int week;
  final bool lighterWeek;

  /// No sessions until the person acts on [pausedWhy] (sees a doctor and
  /// answers the safety questions again), or until the start day.
  final bool paused;
  final String? pausedWhy;

  /// The track being served, which check-ins can move to pacing before the
  /// profile says so.
  final Track track;

  /// Something to act on while training goes on: the move to pacing, or the
  /// four-weekly re-screen while pacing.
  final String? note;
}

// The check-in questions (§1.4). A [SessionLog] has two [Felt] answers and no
// other field, so each pair of questions folds into one, and the worst value
// in each slot stands for the worst thing it can mean:
//
//   feltAfter    good, fine   back to normal, no warning signs   carry on
//                drained      not back to normal after an hour   drop back
//                worse        a warning sign (chest pain, palpitations,
//                             fainting or disproportionate breathlessness)
//                                                                stop: see a doctor
//   feltNextDay  good, fine   nothing unusual                    carry on
//                drained      breathing or heart rate unusual    drop back
//                worse        more exhausted, foggy, unwell or sore all over
//                             (the 12–48 h flare)                move to pacing
//
// A warning sign has no field of its own, so it is recorded as feltAfter
// worse whenever it is reported, the next morning included; [feltAfterWith]
// folds a screen's Felt choice and its warning-sign answer that way.

/// The log's feltAfter from how he says he feels and the warning-sign
/// question: a warning sign is always [Felt.worse]; without one, feeling
/// worse an hour on is not being recovered, [Felt.drained].
Felt feltAfterWith(Felt chosen, {required bool warningSigns}) => warningSigns
    ? Felt.worse
    : chosen == Felt.worse
    ? Felt.drained
    : chosen;

/// What one session's check-ins call for (§1.4); the worst answer wins.
/// Soreness only in the trained muscles is not a trigger, so it has no Felt.
CheckInVerdict checkInVerdict(SessionLog log) {
  if (log.feltAfter == Felt.worse) return CheckInVerdict.stopSeeDoctor;
  if (log.feltNextDay == Felt.worse) return CheckInVerdict.toPacing;
  if (log.feltAfter == Felt.drained || log.feltNextDay == Felt.drained) {
    return CheckInVerdict.dropBack;
  }
  return CheckInVerdict.carryOn;
}

/// The oldest session done (or partly done) 12 to 48 hours ago whose
/// next-day check is unanswered: the window in which a flare shows (§1.1).
/// The question is about the day, so one answer covers every session of it.
SessionLog? awaitingNextDayCheck(List<SessionLog> logs, DateTime now) {
  final Set<DateTime> answered = _answeredDays(logs);
  SessionLog? oldest;
  DateTime? oldestAt;
  for (final SessionLog log in logs) {
    if (log.outcome == SessionOutcome.skipped ||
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
  return TrainState(
    week: p.week,
    lighterWeek: p.track == Track.normal && isLighterWeek(p.week),
    paused: p.paused,
    pausedWhy: p.pausedWhy,
    track: p.track,
    note: p.note,
  );
}

/// The main sessions of the next [days] days from today, at the profile's
/// time, leaving out any already logged. Days past the current week repeat
/// it: the next week is earned, not scheduled. [readiness] changes today's
/// sessions only. Snacks are never here.
List<ScheduledSession> upcoming({
  required TrainingProfile profile,
  required List<SessionLog> logs,
  required Readiness readiness,
  required DateTime now,
  int days = 7,
}) {
  final _Position p = _position(profile, logs, now);
  if (p.paused && !p.beforeStart) return const <ScheduledSession>[];
  final DateTime today = startOfDay(now);
  final DateTime origin = startOfDay(profile.startedOn);
  final List<SessionPlan> week = weekSessions(
    p.week,
    p.track,
    equipment: profile.equipment,
    cardio: profile.cardio,
  );
  final bool daily = isDailyWeek(p.week, p.track);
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
    // A check-in today that drops back or moves to pacing starts tomorrow:
    // nothing more today.
    if (d.isBefore(origin) || d.isBefore(p.since)) continue;
    final List<SessionPlan> plans = daily
        ? <SessionPlan>[week[daysBetween(p.since, d) % week.length]]
        : layout[d.weekday] ?? const <SessionPlan>[];
    for (final SessionPlan plan in plans) {
      if (logged.contains(_dayKey(d, plan.key))) continue;
      final SessionPlan shown = i == 0 ? applyReadiness(plan, readiness) : plan;
      out.add(
        ScheduledSession(
          plan: shown,
          at: DateTime(d.year, d.month, d.day, minute ~/ 60, minute % 60),
          swappedFrom: identical(shown, plan) ? null : plan,
        ),
      );
    }
  }
  return out;
}

// ---------------------------------------------------------------------------
// The replay.

const String _seeDoctorWhy =
    'See a doctor before you start training. Until then, keep to gentle '
    'everyday movement that feels light.';
const String _stopWhy =
    'You noted a warning sign after a session. Stop training and see a '
    'doctor; once you are free of symptoms, answer the safety questions '
    'again to restart.';
const String _pacingNote =
    'Your check-ins show effort costing you more than it should, so your '
    'plan has moved to gentle pacing. Tell your GP, and answer the safety '
    'questions again.';
const String _rescreenNote =
    'It has been four weeks: answer the safety questions again to see where '
    'you are.';

class _Position {
  const _Position({
    required this.track,
    required this.week,
    required this.since,
    this.paused = false,
    this.pausedWhy,
    this.beforeStart = false,
    this.note,
  });

  final Track track;
  final int week;

  /// The day the current week (or level) began.
  final DateTime since;
  final bool paused;
  final String? pausedWhy;
  final bool beforeStart;
  final String? note;
}

_Position _position(
  TrainingProfile profile,
  List<SessionLog> logs,
  DateTime now,
) {
  final DateTime today = startOfDay(now);
  final DateTime origin = startOfDay(profile.startedOn);
  if (profile.gate == GateOutcome.seeDoctor) {
    return _Position(
      track: Track.normal,
      week: 1,
      since: origin,
      paused: true,
      pausedWhy: _seeDoctorWhy,
    );
  }

  // Answering the safety questions again starts afresh: logs from before it
  // are history (Salman: "restart the process when symptom-free").
  final DateTime screenDay = startOfDay(profile.screenedAt);
  final DateTime begin = screenDay.isAfter(origin) ? screenDay : origin;
  final List<SessionLog> relevant = <SessionLog>[
    for (final SessionLog l in logs)
      if (!startOfDay(l.plannedFor).isBefore(begin) &&
          !(l.loggedAt?.isBefore(profile.screenedAt) ?? false))
        l,
  ]..sort((SessionLog a, SessionLog b) => a.plannedFor.compareTo(b.plannedFor));

  if (relevant.any(
    (SessionLog l) => checkInVerdict(l) == CheckInVerdict.stopSeeDoctor,
  )) {
    return _Position(
      track: profile.track,
      week: 1,
      since: begin,
      paused: true,
      pausedWhy: _stopWhy,
    );
  }

  // The logs reach back only so far, so the oldest one's key, which records
  // the week it was served under, anchors the replay; with no logs at all
  // the replay starts at week 1 and stays there.
  Track track = profile.track;
  final int pacingStart = pacingStartLevel(profile.pacingFromMinutes);
  int week = profile.track == Track.pacing ? pacingStart : 1;
  DateTime since = begin;
  SessionLog? first;
  ({Track track, int week})? firstKey;
  for (final SessionLog l in relevant) {
    firstKey = sessionKeyWeek(l.sessionKey);
    if (firstKey != null) {
      first = l;
      break;
    }
  }
  if (first != null &&
      firstKey != null &&
      !(profile.track == Track.pacing && firstKey.track == Track.normal)) {
    track = firstKey.track;
    week = math.max(1, firstKey.week);
    if (track != profile.track || week != 1) {
      since = startOfDay(first.plannedFor);
    }
  } else if (profile.track == Track.pacing) {
    // A pacing re-screen keeps the level reached before it, or starts at the
    // walk the new answers name if that is longer.
    DateTime? latest;
    for (final SessionLog l in logs) {
      final DateTime day = startOfDay(l.plannedFor);
      if (day.isBefore(origin) || !day.isBefore(begin)) continue;
      final ({Track track, int week})? k = sessionKeyWeek(l.sessionKey);
      if (k == null || k.track != Track.pacing) continue;
      if (latest == null || day.isAfter(latest)) {
        latest = day;
        week = math.max(pacingStart, k.week);
      }
    }
  }
  int pacingTop = pacingTopLevel(pacingStart);
  if (track == Track.pacing) week = week.clamp(1, pacingTop);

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
    if (v == CheckInVerdict.dropBack || v == CheckInVerdict.toPacing) {
      if (track == Track.pacing) {
        week = math.max(1, week - 1);
      } else if (v == CheckInVerdict.toPacing ||
          (lastDrop != null && daysBetween(lastDrop, d) <= 21)) {
        // Twice within 21 days is judgement (§1.4).
        track = Track.pacing;
        week = 1;
        pacingTop = pacingTopLevel(1);
      } else {
        lastDrop = d;
        week = isLighterWeek(week) ? week : math.max(1, week - 1);
      }
      since = d;
      continue;
    }
    if (d.isAfter(today) || daysBetween(since, d) < 7) continue;
    final int planned = track == Track.pacing
        ? 7
        : weekSessions(
            week,
            track,
            equipment: profile.equipment,
            cardio: profile.cardio,
          ).length;
    final List<SessionLog> window = <SessionLog>[
      for (int k = 7; k >= 1; k--) ...?byDay[addDays(d, -k)],
    ];
    if (!_cleanWeek(window, planned)) continue;
    if (track == Track.pacing && week >= pacingTop) continue;
    week++;
    since = d;
  }

  final String? note = track != profile.track
      ? _pacingNote
      : track == Track.pacing && daysBetween(screenDay, today) >= 28
      ? _rescreenNote
      : null;
  final bool beforeStart = today.isBefore(origin);
  final int wait = daysBetween(today, origin);
  return _Position(
    track: track,
    week: week,
    since: since,
    paused: beforeStart,
    pausedWhy: beforeStart
        ? 'Your plan starts ${wait == 1 ? 'tomorrow' : 'in $wait days'}.'
        : null,
    beforeStart: beforeStart,
    note: note,
  );
}

CheckInVerdict _worst(List<SessionLog>? logs) {
  CheckInVerdict worst = CheckInVerdict.carryOn;
  for (final SessionLog l in logs ?? const <SessionLog>[]) {
    final CheckInVerdict v = checkInVerdict(l);
    if (v.index > worst.index) worst = v;
  }
  return worst;
}

/// §3.3 advanceWeekRequires over the last 7 days: every check-in clean and
/// every training day's next-day check answered, at least 80 % of the week's sessions done, and readiness
/// downgrades on no more than 2 days. A downgraded session done counts as
/// done.
bool _cleanWeek(List<SessionLog> window, int planned) {
  final Set<DateTime> answered = _answeredDays(window);
  final Set<String> done = <String>{};
  final Set<DateTime> downgraded = <DateTime>{};
  for (final SessionLog l in window) {
    if (checkInVerdict(l) != CheckInVerdict.carryOn) return false;
    if (l.outcome != SessionOutcome.skipped &&
        !answered.contains(startOfDay(l.plannedFor))) {
      return false;
    }
    if (l.sessionKey.contains(readinessKeyMark)) {
      downgraded.add(startOfDay(l.plannedFor));
    }
    if (l.outcome == SessionOutcome.done) {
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
