import 'dart:math' as math;

import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/progress/session_chart.dart';
import 'package:tracker/train/progress/session_words.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/widgets/train_words.dart' show weekWords;

// What Progress shows, worked out from the logs: the totals, the trends and
// the history by week. Arithmetic on plain values.

/// The day a session was done on: the day it was planned for, or for one
/// made up later the day it was logged (as the ledger counts it).
DateTime doneDay(SessionLog log) => startOfDay(
  log.makesUp != null ? (log.loggedAt ?? log.plannedFor) : log.plannedFor,
);

/// A session's length for the totals: as it went where that is known, else
/// as planned; nothing for a skipped one.
int countedMinutes(SessionLog log) => log.outcome == SessionOutcome.skipped
    ? 0
    : minutesOf(log) ?? log.served?.minutes ?? 0;

/// Sessions done and the minutes they took.
({int sessions, int minutes}) totals(List<SessionLog> logs) {
  int sessions = 0;
  int minutes = 0;
  for (final SessionLog l in logs) {
    if (l.outcome == SessionOutcome.skipped) continue;
    sessions++;
    minutes += countedMinutes(l);
  }
  return (sessions: sessions, minutes: minutes);
}

enum TrendKind { sessions, minutes, load }

/// One line of the trends card.
class Trend {
  const Trend({
    required this.kind,
    required this.name,
    required this.now,
    required this.change,
    required this.values,
    this.variant,
  });

  final TrendKind kind;
  final String name;

  /// The exercise's menu id, for a load trend; its page opens from the row.
  final String? variant;

  /// The latest value, with its unit: "3", "118 min", "15 kg".
  final String now;

  /// How it has moved, in words.
  final String change;

  /// Oldest first; at least two.
  final List<double> values;
}

/// Most weeks, and most sessions of one exercise, a trend line covers.
const int trendWeeks = 8;
const int trendSessions = 12;

/// Most exercises given a trend.
const int trendLifts = 3;

// Both values are of whole weeks, the latest being last week.
String _moved(num now, num before, String Function(num) words) => now == before
    ? 'last week, the same again'
    : 'last week, ${now > before ? 'up' : 'down'} from ${words(before)}';

/// The trends there is enough to draw: sessions and minutes for each whole
/// week since the first log (the last [trendWeeks], this week left out as
/// unfinished), once there are two such weeks; and the top load of each
/// session for the [trendLifts] exercises logged in the most sessions, once
/// an exercise has two, drawn as each session's strength estimate and told
/// in reps when the load has not moved. [nameOf] names a menu id.
List<Trend> progressTrends(
  List<SessionLog> logs,
  DateTime today, {
  required bool pounds,
  required String Function(String variant) nameOf,
}) {
  final List<SessionLog> done = <SessionLog>[
    for (final SessionLog l in logs)
      if (l.outcome != SessionOutcome.skipped) l,
  ]..sort((SessionLog a, SessionLog b) => doneDay(a).compareTo(doneDay(b)));
  final List<Trend> out = <Trend>[];
  if (done.isEmpty) return out;

  final DateTime thisWeek = weekOf(today);
  final DateTime firstWeek = weekOf(doneDay(done.first));
  final int whole = daysBetween(firstWeek, thisWeek) ~/ 7;
  if (whole >= 2) {
    final int shown = math.min(whole, trendWeeks);
    final List<double> sessions = List<double>.filled(shown, 0);
    final List<double> minutes = List<double>.filled(shown, 0);
    for (final SessionLog l in done) {
      final int back = daysBetween(weekOf(doneDay(l)), thisWeek) ~/ 7;
      if (back < 1 || back > shown) continue;
      sessions[shown - back]++;
      minutes[shown - back] += countedMinutes(l);
    }
    out
      ..add(
        Trend(
          kind: TrendKind.sessions,
          name: 'Sessions a week',
          now: '${sessions.last.round()}',
          change: _moved(
            sessions.last,
            sessions[shown - 2],
            (num n) => '${n.round()}',
          ),
          values: sessions,
        ),
      )
      ..add(
        Trend(
          kind: TrendKind.minutes,
          name: 'Minutes a week',
          now: '${minutes.last.round()} min',
          change: _moved(
            minutes.last,
            minutes[shown - 2],
            (num n) => '${n.round()}',
          ),
          values: minutes,
        ),
      );
  }

  final List<({String variant, List<LiftSession> sessions})> lifts =
      <({String variant, List<LiftSession> sessions})>[
        for (final MapEntry<String, List<LiftSession>> e in liftSessions(
          done,
        ).entries)
          if (e.value.length >= 2) (variant: e.key, sessions: e.value),
      ]..sort((a, b) {
        final int byCount = b.sessions.length.compareTo(a.sessions.length);
        return byCount != 0
            ? byCount
            : b.sessions.last.day.compareTo(a.sessions.last.day);
      });
  final String unit = loadUnit(pounds: pounds);
  for (final ({String variant, List<LiftSession> sessions}) lift in lifts.take(
    trendLifts,
  )) {
    final List<LiftSession> all = lift.sessions;
    final List<LiftSession> shown = all.length > trendSessions
        ? all.sublist(all.length - trendSessions)
        : all;
    final double first = shownLoad(shown.first.topKg, pounds: pounds);
    final double last = shownLoad(shown.last.topKg, pounds: pounds);
    final int weeks = (daysBetween(shown.first.day, shown.last.day) / 7)
        .round();
    final String span = weeks < 1
        ? '${shown.length} sessions'
        : '$weeks ${pluralWord(weeks, one: 'week', other: 'weeks')}';
    final int repsBefore = shown.first.topReps;
    final int repsNow = shown.last.topReps;
    out.add(
      Trend(
        kind: TrendKind.load,
        name: nameOf(lift.variant),
        variant: lift.variant,
        now: loadWords(shown.last.topKg, pounds: pounds),
        change: last != first
            ? '${last > first ? 'up' : 'down'} '
                  '${weightNumber((last - first).abs())} $unit in $span'
            // At a fixed weight the reps are what move.
            : repsNow != repsBefore
            ? 'reps ${repsNow > repsBefore ? 'up' : 'down'} from '
                  '$repsBefore to $repsNow in $span'
            : 'level over $span',
        values: <double>[for (final LiftSession s in shown) s.strength],
      ),
    );
  }
  return out;
}

/// Most reps in a set the strength estimate reads. Past about 15 a set is
/// endurance more than strength, and the rule stops holding
/// (docs/fitness/evidence.md, Strength: reps, reported RIR and load).
const int estimateMaxReps = 15;

/// The Epley estimate of the most that could be lifted once, from a set of
/// [reps] at [kg]: kg x (1 + reps / 30). Around 8 to 12 reps that is about
/// 2 % of the one-rep max a rep, as the evidence file has it. Null outside 1
/// to [estimateMaxReps] reps or with no load.
double? estimatedMax(double kg, int reps) =>
    kg <= 0 || reps < 1 || reps > estimateMaxReps ? null : kg * (1 + reps / 30);

/// One session of one exercise, as its page shows it.
class LiftSession {
  const LiftSession({
    required this.log,
    required this.day,
    required this.best,
    required this.estimate,
    required this.sets,
    required this.topKg,
    required this.topReps,
  });

  final SessionLog log;
  final DateTime day;

  /// The set with the highest [estimate]; with none in reach of the
  /// estimate, the heaviest set with the most reps.
  final SetLog best;

  /// [estimatedMax] of [best]; null when no set was of 1 to
  /// [estimateMaxReps] reps.
  final double? estimate;

  /// Loaded sets of this exercise logged in the session.
  final int sets;

  /// The heaviest load, and the most reps done at it.
  final double topKg;
  final int topReps;

  /// What a line of this exercise plots: the estimate, else the top load.
  double get strength => estimate ?? topKg;
}

/// Each exercise's sessions, oldest first: every loaded set (a load and at
/// least one rep) of every session not skipped, by the menu id of the step
/// it was logged against. Bodyweight and timed sets have no load and are
/// left out, as is a set whose step the served session does not have.
Map<String, List<LiftSession>> liftSessions(List<SessionLog> logs) {
  final List<SessionLog> done = <SessionLog>[
    for (final SessionLog l in logs)
      if (l.outcome != SessionOutcome.skipped) l,
  ]..sort((SessionLog a, SessionLog b) => doneDay(a).compareTo(doneDay(b)));
  final Map<String, List<LiftSession>> out = <String, List<LiftSession>>{};
  for (final SessionLog l in done) {
    final List<StepSpec> steps = l.served?.spec.steps ?? const <StepSpec>[];
    final Map<String, List<SetLog>> here = <String, List<SetLog>>{};
    for (final SetLog r in l.results) {
      final double? kg = r.kg;
      if (r.step >= steps.length || kg == null || kg <= 0) continue;
      if ((r.reps ?? 0) <= 0) continue;
      (here[steps[r.step].variant] ??= <SetLog>[]).add(r);
    }
    for (final MapEntry<String, List<SetLog>> e in here.entries) {
      (out[e.key] ??= <LiftSession>[]).add(_liftSession(l, e.value));
    }
  }
  return out;
}

/// [variant]'s sessions, oldest first ([liftSessions]).
List<LiftSession> liftHistory(List<SessionLog> logs, String variant) =>
    liftSessions(logs)[variant] ?? const <LiftSession>[];

LiftSession _liftSession(SessionLog log, List<SetLog> sets) {
  SetLog heaviest = sets.first;
  SetLog? best;
  double? estimate;
  for (final SetLog s in sets) {
    final double kg = s.kg!;
    final int reps = s.reps!;
    if (kg > heaviest.kg! || (kg == heaviest.kg! && reps > heaviest.reps!)) {
      heaviest = s;
    }
    final double? e = estimatedMax(kg, reps);
    if (e != null && (estimate == null || e > estimate)) {
      estimate = e;
      best = s;
    }
  }
  return LiftSession(
    log: log,
    day: doneDay(log),
    best: best ?? heaviest,
    estimate: estimate,
    sets: sets.length,
    topKg: heaviest.kg!,
    topReps: heaviest.reps!,
  );
}

/// An estimate as the person reads it: to the half kilogram or the whole
/// pound, without the unit. The estimate is not good to more.
String estimateNumber(double kg, {bool pounds = false}) => weightNumber(
  pounds ? (kg / kgPerPound).roundToDouble() : (kg * 2).round() / 2,
);

/// "16 kg × 12", held on one line.
String setWords(SetLog set, {bool pounds = false}) =>
    '${loadNumber(set.kg ?? 0, pounds: pounds)}\u00A0${loadUnit(pounds: pounds)}'
    '\u00A0×\u00A0${set.reps ?? 0}';

/// How the estimate moved from the first to the last of [sessions] (oldest
/// first, each with an estimate): "Up 9 % in 14 weeks: 16 kg × 8 to
/// 16 kg × 12". Null with fewer than two.
String? liftSummary(List<LiftSession> sessions, {bool pounds = false}) {
  final List<LiftSession> read = <LiftSession>[
    for (final LiftSession s in sessions)
      if (s.estimate != null) s,
  ];
  if (read.length < 2) return null;
  final LiftSession first = read.first;
  final LiftSession last = read.last;
  final int weeks = (daysBetween(first.day, last.day) / 7).round();
  final String span = weeks < 1
      ? '${read.length} sessions'
      : '$weeks ${pluralWord(weeks, one: 'week', other: 'weeks')}';
  final int pct = ((last.estimate! / first.estimate! - 1) * 100).round();
  final String from = setWords(first.best, pounds: pounds);
  final String to = setWords(last.best, pounds: pounds);
  if (pct == 0) return 'Level over $span: $from to $to';
  return '${pct > 0 ? 'Up' : 'Down'} ${pct.abs()} % in $span: $from to $to';
}

/// One row of the history: a logged session, or one the ledger holds that
/// was never logged ([log] null, and nothing opens from it).
class HistoryEntry {
  const HistoryEntry({
    required this.day,
    required this.title,
    required this.outcome,
    this.log,
    this.spec,
    this.owed = false,
    this.status,
  });

  final DateTime day;
  final String title;

  /// Null for a session never logged.
  final SessionOutcome? outcome;
  final SessionLog? log;
  final SessionSpec? spec;

  /// Still to be made up.
  final bool owed;

  /// What the ledger made of a session never logged.
  final EntryStatus? status;

  /// "Tue 8 Dec · 31 min · avg 118 bpm".
  String get detail {
    final String day = sessionDayWords(this.day);
    final SessionLog? l = log;
    if (l == null) {
      return switch (status) {
        EntryStatus.excused => '$day · excused',
        EntryStatus.writtenOff => '$day · written off',
        _ => '$day · missed, owed',
      };
    }
    final int? planned = l.served?.minutes;
    final int? took = minutesOf(l);
    switch (l.outcome) {
      case SessionOutcome.skipped:
        return owed ? '$day · skipped, owed' : '$day · skipped';
      case SessionOutcome.partial:
        return <String>[
          day,
          if (took != null && planned != null && took < planned)
            '$took of $planned min'
          else if ((took ?? planned) case final int m)
            '$m min',
          'ended early',
        ].join(' · ');
      case SessionOutcome.done:
        return <String>[
          day,
          if ((took ?? planned) case final int m) '$m min',
          if (l.heart case final SessionHeart h)
            'avg ${h.avgBpm} bpm'
          else if (l.results.isNotEmpty)
            '${l.results.length} '
                '${pluralWord(l.results.length, one: 'set', other: 'sets')}',
        ].join(' · ');
    }
  }
}

/// The history, newest week first and newest session first within a week:
/// every log, and from the ledger's [statuses] each session that was owed,
/// excused or written off without ever being logged. [titleOf] names a log
/// kept without the session it was served as.
List<({DateTime week, List<HistoryEntry> entries})> historyWeeks(
  List<SessionLog> logs, {
  List<(LedgerEntry, EntryStatus)> statuses =
      const <(LedgerEntry, EntryStatus)>[],
  required String? Function(SessionLog log) titleOf,
}) {
  final Set<SessionRef> owed = <SessionRef>{
    for (final (LedgerEntry e, EntryStatus s) in statuses)
      if (s == EntryStatus.owed) e.ref,
  };
  final Set<SessionRef> logged = <SessionRef>{
    for (final SessionLog l in logs) ?SessionRef.parse(l.ref),
  };
  final List<HistoryEntry> all = <HistoryEntry>[
    for (final SessionLog l in logs)
      HistoryEntry(
        day: l.outcome == SessionOutcome.skipped
            ? startOfDay(l.plannedFor)
            : doneDay(l),
        title: l.served?.spec.title ?? titleOf(l) ?? 'Session',
        outcome: l.outcome,
        log: l,
        spec: l.served?.spec,
        owed:
            l.outcome == SessionOutcome.skipped &&
            owed.contains(SessionRef.parse(l.ref)),
      ),
    for (final (LedgerEntry e, EntryStatus s) in statuses)
      if (!logged.contains(e.ref) &&
          (s == EntryStatus.owed ||
              s == EntryStatus.excused ||
              s == EntryStatus.writtenOff))
        HistoryEntry(
          day: e.ref.day,
          title: e.snapshot?.spec.title ?? 'Session',
          outcome: null,
          spec: e.snapshot?.spec,
          owed: s == EntryStatus.owed,
          status: s,
        ),
  ]..sort((HistoryEntry a, HistoryEntry b) => b.day.compareTo(a.day));
  final List<({DateTime week, List<HistoryEntry> entries})> weeks =
      <({DateTime week, List<HistoryEntry> entries})>[];
  for (final HistoryEntry e in all) {
    final DateTime week = weekOf(e.day);
    if (weeks.isEmpty || weeks.last.week != week) {
      weeks.add((week: week, entries: <HistoryEntry>[]));
    }
    weeks.last.entries.add(e);
  }
  return weeks;
}

/// "This week", "Last week", then "Week of 23 Nov".
String historyWeekWords(DateTime week, DateTime today) =>
    switch (daysBetween(week, weekOf(today))) {
      0 => 'This week',
      7 => 'Last week',
      _ => weekWords(week),
    };
