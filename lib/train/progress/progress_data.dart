import 'dart:math' as math;

import 'package:tracker/data/day.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart' show coachMenu;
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
/// session for the [trendLifts] loaded exercises ([LiftMeasure.load]) logged
/// in the most sessions, once an exercise has two, drawn as each session's strength estimate and told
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
          if (e.value.length >= 2 && e.value.first.measure == LiftMeasure.load)
            (variant: e.key, sessions: e.value),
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
        values: <double>[for (final LiftSession s in shown) s.value],
      ),
    );
  }
  return out;
}

/// The Epley estimate of the most that could be lifted once, from a set of
/// [reps] at [kg]: kg x (1 + reps / 30). Around 8 to 12 reps that is about
/// 2 % of the one-rep max a rep, as the evidence file has it. Past about 15
/// reps it reads high as a true one-rep max, but it is read at every rep
/// count: the programme's light-dumbbell ranges run to 20, and at a fixed
/// load the figure must keep rising with the reps. Null with no load or no
/// reps.
double? estimatedMax(double kg, int reps) =>
    kg <= 0 || reps < 1 ? null : kg * (1 + reps / 30);

/// What a lift's line follows. One per exercise over its whole history, so
/// a line never mixes units.
enum LiftMeasure {
  /// The strength estimate of the best loaded set, in kilograms.
  load,

  /// The most reps in one set, for an exercise logged without a load.
  reps,

  /// The longest hold, in seconds, for one logged only as holds.
  hold,
}

// Every menu item under any kit and cardio, by id: what says a variant is a
// strength exercise. Built once; a menu is a few hundred items.
final Map<String, MenuItem> _everyItem = <String, MenuItem>{
  for (final CardioActivity c in CardioActivity.values)
    ...coachMenu(Equipment.values.toSet(), cardio: c).items,
};

/// Whether [variant] is an exercise of sets, reps or holds. An id no menu
/// holds (withdrawn) counts when its sets have reps ([liftSessions]).
bool? isLiftVariant(String variant) => switch (_everyItem[variant]) {
  null => null,
  final MenuItem m => m.variantClass == VariantClass.strength,
};

/// [variant]'s menu item under any kit; null for a withdrawn id.
MenuItem? menuItemOf(String variant) => _everyItem[variant];

/// One session of one exercise, as its page shows it.
class LiftSession {
  const LiftSession({
    required this.log,
    required this.day,
    required this.measure,
    required this.best,
    required this.value,
    required this.sets,
    required this.topKg,
    required this.topReps,
  });

  final SessionLog log;
  final DateTime day;
  final LiftMeasure measure;

  /// The set with the highest [value].
  final SetLog best;

  /// The [measure] of [best]: its [estimatedMax] in kilograms, its reps, or
  /// its seconds.
  final double value;

  /// Sets of this exercise logged in the session that the measure reads.
  final int sets;

  /// The heaviest load, and the most reps done at it; for a lift without a
  /// load, 0 and the most reps in a set.
  final double topKg;
  final int topReps;
}

/// Each exercise's sessions, oldest first, from every session not skipped,
/// by the menu id of the step each set was logged against: strength
/// exercises only (a withdrawn id when one of its sets has reps). Its
/// [LiftMeasure] is [LiftMeasure.load] once any set of it carries a load and
/// reps, and then only such sets count; else [LiftMeasure.reps] once any
/// has reps; else [LiftMeasure.hold]. A set whose step the served session
/// does not have, and a log kept without the session it was served as, are
/// left out.
Map<String, List<LiftSession>> liftSessions(List<SessionLog> logs) {
  final List<SessionLog> done = <SessionLog>[
    for (final SessionLog l in logs)
      if (l.outcome != SessionOutcome.skipped) l,
  ]..sort((SessionLog a, SessionLog b) => doneDay(a).compareTo(doneDay(b)));
  final List<(SessionLog, Map<String, List<SetLog>>)> bySession =
      <(SessionLog, Map<String, List<SetLog>>)>[];
  final Map<String, LiftMeasure> measures = <String, LiftMeasure>{};
  for (final SessionLog l in done) {
    final List<StepSpec> steps = l.served?.spec.steps ?? const <StepSpec>[];
    final Map<String, List<SetLog>> here = <String, List<SetLog>>{};
    for (final SetLog r in l.results) {
      if (r.step >= steps.length) continue;
      final LiftMeasure? m = _measureOf(r);
      if (m == null) continue;
      final String variant = steps[r.step].variant;
      if (!(isLiftVariant(variant) ?? m != LiftMeasure.hold)) continue;
      (here[variant] ??= <SetLog>[]).add(r);
      final LiftMeasure? had = measures[variant];
      if (had == null || m.index < had.index) measures[variant] = m;
    }
    bySession.add((l, here));
  }
  final Map<String, List<LiftSession>> out = <String, List<LiftSession>>{};
  for (final (SessionLog l, Map<String, List<SetLog>> here) in bySession) {
    for (final MapEntry<String, List<SetLog>> e in here.entries) {
      final LiftMeasure m = measures[e.key]!;
      final List<SetLog> sets = <SetLog>[
        for (final SetLog s in e.value)
          if (_measureOf(s) == m) s,
      ];
      if (sets.isEmpty) continue;
      (out[e.key] ??= <LiftSession>[]).add(_liftSession(l, m, sets));
    }
  }
  return out;
}

// The measure a set can be read by at best; null for one that holds none.
LiftMeasure? _measureOf(SetLog s) {
  final int reps = s.reps ?? 0;
  if (reps > 0 && (s.kg ?? 0) > 0) return LiftMeasure.load;
  if (reps > 0) return LiftMeasure.reps;
  if ((s.seconds ?? 0) > 0) return LiftMeasure.hold;
  return null;
}

/// [variant]'s sessions, oldest first ([liftSessions]).
List<LiftSession> liftHistory(List<SessionLog> logs, String variant) =>
    liftSessions(logs)[variant] ?? const <LiftSession>[];

/// One row of the list of lifts.
typedef LiftRow = ({String variant, String name, List<LiftSession> sessions});

/// Every exercise in [liftSessions], the one done most recently first.
/// [nameOf] names a menu id; a withdrawn one takes the name its log kept,
/// else its id. Two of one name are told apart by their kit.
List<LiftRow> liftList(
  List<SessionLog> logs, {
  required String? Function(String variant) nameOf,
}) {
  final List<LiftRow> rows =
      <LiftRow>[
        for (final MapEntry<String, List<LiftSession>> e in liftSessions(
          logs,
        ).entries)
          (
            variant: e.key,
            name: nameOf(e.key) ?? _keptName(e.value, e.key) ?? e.key,
            sessions: e.value,
          ),
      ]..sort((LiftRow a, LiftRow b) {
        final int byDay = b.sessions.last.day.compareTo(a.sessions.last.day);
        return byDay != 0 ? byDay : a.name.compareTo(b.name);
      });
  final Map<String, int> named = <String, int>{};
  for (final LiftRow r in rows) {
    named[r.name] = (named[r.name] ?? 0) + 1;
  }
  return <LiftRow>[
    for (final LiftRow r in rows)
      if (named[r.name]! > 1)
        (
          variant: r.variant,
          name: '${r.name}, ${_kitWords(r.variant)}',
          sessions: r.sessions,
        )
      else
        r,
  ];
}

String? _keptName(List<LiftSession> sessions, String variant) {
  for (final LiftSession s in sessions.reversed) {
    for (final StepSpec step
        in s.log.served?.spec.steps ?? const <StepSpec>[]) {
      if (step.variant == variant && step.name != null) return step.name;
    }
  }
  return null;
}

String _kitWords(String variant) {
  final MenuItem? item = menuItemOf(variant);
  if (item == null) return variant;
  if (item.needs.isEmpty) return 'no kit';
  return <String>[
    for (final Equipment e in item.needs)
      switch (e) {
        Equipment.pullUpBar => 'pull-up bar',
        Equipment.dumbbells => 'dumbbells',
        Equipment.kettlebell => 'kettlebell',
        Equipment.band => 'band',
        Equipment.bench => 'bench',
        Equipment.gym => 'gym',
      },
  ].join(' and ');
}

LiftSession _liftSession(
  SessionLog log,
  LiftMeasure measure,
  List<SetLog> sets,
) {
  // [liftSessions] passes only sets the measure reads.
  double valueOf(SetLog s) => switch (measure) {
    LiftMeasure.load => estimatedMax(s.kg!, s.reps!)!,
    LiftMeasure.reps => s.reps!.toDouble(),
    LiftMeasure.hold => s.seconds!.toDouble(),
  };
  SetLog heaviest = sets.first;
  SetLog best = sets.first;
  double value = valueOf(best);
  for (final SetLog s in sets) {
    final double kg = s.kg ?? 0;
    final int reps = s.reps ?? 0;
    final double topKg = heaviest.kg ?? 0;
    if (kg > topKg || (kg == topKg && reps > (heaviest.reps ?? 0))) {
      heaviest = s;
    }
    final double v = valueOf(s);
    if (v > value) {
      value = v;
      best = s;
    }
  }
  return LiftSession(
    log: log,
    day: doneDay(log),
    measure: measure,
    best: best,
    value: value,
    sets: sets.length,
    topKg: measure == LiftMeasure.load ? heaviest.kg! : 0,
    topReps: heaviest.reps ?? 0,
  );
}

/// An estimate as the person reads it: to the half kilogram or the whole
/// pound, without the unit. The estimate is not good to more.
String estimateNumber(double kg, {bool pounds = false}) => weightNumber(
  pounds ? (kg / kgPerPound).roundToDouble() : (kg * 2).round() / 2,
);

/// "16 kg × 12", held on one line.
String setWords(SetLog set, {bool pounds = false}) =>
    '${loadNumber(set.kg ?? 0, pounds: pounds)} ${loadUnit(pounds: pounds)}'
    ' × ${set.reps ?? 0}';

/// [s]'s best set: "16 kg × 12", "12 reps" or "45 s".
String bestWords(LiftSession s, {bool pounds = false}) => switch (s.measure) {
  LiftMeasure.load => setWords(s.best, pounds: pounds),
  LiftMeasure.reps => _count(s.best.reps ?? 0, 'rep', 'reps'),
  LiftMeasure.hold => '${s.best.seconds ?? 0} s',
};

/// [s]'s figure without its unit: the estimate ([estimateNumber]), the
/// reps or the seconds.
String valueNumber(LiftSession s, {bool pounds = false}) =>
    s.measure == LiftMeasure.load
    ? estimateNumber(s.value, pounds: pounds)
    : '${s.value.round()}';

/// The unit [valueNumber] is in, short ("kg", "reps", "s") or spoken.
String valueUnit(
  LiftMeasure measure, {
  bool pounds = false,
  bool spoken = false,
  int count = 2,
}) => switch (measure) {
  LiftMeasure.load =>
    spoken ? (pounds ? 'pounds' : 'kilograms') : loadUnit(pounds: pounds),
  LiftMeasure.reps => count == 1 ? 'rep' : 'reps',
  LiftMeasure.hold => spoken ? (count == 1 ? 'second' : 'seconds') : 's',
};

String _count(int n, String one, String other) =>
    '$n ${pluralWord(n, one: one, other: other)}';

/// How the line moved from the first to the last of [sessions] (oldest
/// first): "Up 9 % in 14 weeks: 16 kg × 8 to 16 kg × 12", or with no load
/// "Up 4 reps in 14 weeks: 8 to 12". Null with fewer than two.
String? liftSummary(List<LiftSession> sessions, {bool pounds = false}) {
  if (sessions.length < 2) return null;
  final LiftSession first = sessions.first;
  final LiftSession last = sessions.last;
  final int weeks = (daysBetween(first.day, last.day) / 7).round();
  final String span = weeks < 1
      ? '${sessions.length} sessions'
      : '$weeks ${pluralWord(weeks, one: 'week', other: 'weeks')}';
  if (last.measure != LiftMeasure.load) {
    final int from = first.value.round();
    final int to = last.value.round();
    final String unit = last.measure == LiftMeasure.reps
        ? pluralWord(to, one: 'rep', other: 'reps')
        : 's';
    if (from == to) return 'Level over $span: $to $unit each time';
    final int by = (to - from).abs();
    final String moved = last.measure == LiftMeasure.reps
        ? _count(by, 'rep', 'reps')
        : '$by s';
    return '${to > from ? 'Up' : 'Down'} $moved in $span: $from to '
        '$to $unit';
  }
  final int pct = ((last.value / first.value - 1) * 100).round();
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
