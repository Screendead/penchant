import 'dart:math' as math;

import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/progress/session_chart.dart';
import 'package:tracker/train/progress/session_words.dart';
import 'package:tracker/train/progress/set_fix_sheet.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';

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
  });

  final TrendKind kind;
  final String name;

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
/// an exercise has two. [nameOf] names a menu id.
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

  // Each exercise's heaviest set of each session, oldest first.
  final Map<String, List<({DateTime day, double kg})>> tops =
      <String, List<({DateTime day, double kg})>>{};
  for (final SessionLog l in done) {
    final List<StepSpec> steps = l.served?.spec.steps ?? const <StepSpec>[];
    final Map<String, double> here = <String, double>{};
    for (final SetLog r in l.results) {
      final double? kg = r.kg;
      if (r.step >= steps.length || kg == null || kg <= 0) continue;
      if ((r.reps ?? 0) <= 0) continue;
      final String variant = steps[r.step].variant;
      here[variant] = math.max(here[variant] ?? 0, kg);
    }
    for (final MapEntry<String, double> e in here.entries) {
      (tops[e.key] ??= <({DateTime day, double kg})>[]).add((
        day: doneDay(l),
        kg: e.value,
      ));
    }
  }
  final List<MapEntry<String, List<({DateTime day, double kg})>>> lifts =
      <MapEntry<String, List<({DateTime day, double kg})>>>[
        for (final MapEntry<String, List<({DateTime day, double kg})>> e
            in tops.entries)
          if (e.value.length >= 2) e,
      ]..sort((a, b) {
        final int byCount = b.value.length.compareTo(a.value.length);
        return byCount != 0
            ? byCount
            : b.value.last.day.compareTo(a.value.last.day);
      });
  final String unit = pounds ? 'lb' : 'kg';
  for (final MapEntry<String, List<({DateTime day, double kg})>> e
      in lifts.take(trendLifts)) {
    final List<({DateTime day, double kg})> all = e.value;
    final List<({DateTime day, double kg})> shown = all.length > trendSessions
        ? all.sublist(all.length - trendSessions)
        : all;
    final double first = shownLoad(shown.first.kg, pounds: pounds);
    final double last = shownLoad(shown.last.kg, pounds: pounds);
    final int weeks = (daysBetween(shown.first.day, shown.last.day) / 7)
        .round();
    final String span = weeks < 1
        ? '${shown.length} sessions'
        : '$weeks ${pluralWord(weeks, one: 'week', other: 'weeks')}';
    String amount(double v) =>
        v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
    out.add(
      Trend(
        kind: TrendKind.load,
        name: nameOf(e.key),
        now: '${loadWords(shown.last.kg, pounds: pounds)} $unit',
        change: last == first
            ? 'level over $span'
            : '${last > first ? 'up' : 'down'} '
                  '${amount((last - first).abs())} $unit in $span',
        values: <double>[for (final s in shown) s.kg],
      ),
    );
  }
  return out;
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
      _ => 'Week of ${formatShortDay(week)}',
    };
