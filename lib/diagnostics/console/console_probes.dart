// The Diagnostics console's probes: what a pasted line runs, over one
// snapshot, as plain text (docs/architecture/diagnostics.md). A probe sends
// nothing, writes no document and records no event of its own; the SQL, the
// probe and the result go into no log or report.

import 'dart:convert';

import 'package:tracker/ask/ask_answer.dart' show AskLimits, AskRows;
import 'package:tracker/ask/journal_db.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/diagnostics/console/console_snapshot.dart';
import 'package:tracker/diagnostics/console/console_tables.dart';
import 'package:tracker/diagnostics/console/console_text.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/insights_trace_section.dart'
    show insightsTraceBudget;
import 'package:tracker/insights/daily_series.dart' show DailyHabitSeries;
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/experiment_copy.dart';
import 'package:tracker/insights/from_journal.dart';
import 'package:tracker/insights/health_source.dart' show DailyOutcome;
import 'package:tracker/insights/health_sync.dart' show HealthDailyStore;
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/talk.dart' show CoachPacket;

typedef ConsoleProbeHelp = ({String usage, String about});

/// What `help` lists.
const List<ConsoleProbeHelp> consoleProbes = <ConsoleProbeHelp>[
  (usage: 'help', about: 'this list, and every table with its columns'),
  (
    usage: 'sql: <select statement>',
    about:
        'read-only SQL over Ask\'s journal tables and the console\'s own; '
        'one statement, SELECT or WITH',
  ),
  (
    usage: 'explain experiments',
    about:
        'each finding shown: whether a plan tests it, and if not, why; the '
        'suggestion and why each plan is or is not it',
  ),
  (
    usage: 'explain finding <habit> <measure>',
    about:
        'one habit and measure in the last Insights run: findings, refusals '
        'and plan; habit by number (habit_ids), id or name, measure by id',
  ),
  (
    usage: 'coach packet [<part> | all]',
    about:
        'what the coach would be sent now, by the turn\'s own code: its parts '
        'and sizes, one part, or all of it',
  ),
  (
    usage: 'coach workouts',
    about:
        'Health\'s workouts as the coach\'s state reads them: each row and '
        'whether it is recorded, the workouts stored, and the last records',
  ),
  (
    usage: 'health coverage',
    about:
        'Health sync state, and per measure the days held, the first and '
        'last, and how many lately; no values',
  ),
  (
    usage: 'events [<area> | all] [<n>]',
    about: 'the newest n events (50), of one area or all',
  ),
];

/// Runs the probe [input] over [s]: a header line naming the build, the time
/// and the probe, then its result. Never throws for anything in [input].
Future<String> runConsoleProbe(String input, ConsoleSnapshot s) async {
  final String probe = input.trim();
  String body;
  try {
    body = await _run(probe, s);
  } catch (e) {
    // Never the message: it could quote the data.
    body = 'The probe failed (${e.runtimeType}).';
  }
  return '${consoleHeader(version: s.version, build: s.build, now: s.now, probe: _oneLine(probe))}\n$body';
}

String _oneLine(String probe) {
  final String line = probe.replaceAll(RegExp(r'\s+'), ' ');
  return line.length > 80 ? '${line.substring(0, 79)}…' : line;
}

final RegExp _sqlPrefix = RegExp(r'^sql:\s*', caseSensitive: false);
final RegExp _bareSelect = RegExp(r'^(select|with)\b', caseSensitive: false);

Future<String> _run(String probe, ConsoleSnapshot s) async {
  if (_sqlPrefix.hasMatch(probe)) {
    return _sqlWithTrace(probe.replaceFirst(_sqlPrefix, ''), s);
  }
  if (_bareSelect.hasMatch(probe)) return _sqlWithTrace(probe, s);
  final List<String> words = probe.split(RegExp(r'\s+'));
  final String verb = words.first.toLowerCase();
  final String two = words.length > 1
      ? '$verb ${words[1].toLowerCase()}'
      : verb;
  switch (two) {
    case 'explain experiments':
      return _explainExperiments(s);
    case 'explain finding':
      return await _explainFinding(words.skip(2).toList(), s);
    case 'coach packet':
      return _coachPacket(words.elementAtOrNull(2), s);
    case 'coach workouts':
      return _coachWorkouts(s);
    case 'health coverage':
      return _healthCoverage(s);
  }
  switch (verb) {
    case '':
    case 'help':
      return _help();
    case 'events':
      return _events(words.skip(1).toList(), s);
  }
  return 'No probe "${_oneLine(probe)}". Type help for the list.';
}

String _help() {
  final StringBuffer out = StringBuffer('Probes:\n');
  final int w = consoleProbes.fold<int>(
    0,
    (int m, ConsoleProbeHelp p) => p.usage.length > m ? p.usage.length : m,
  );
  for (final ConsoleProbeHelp p in consoleProbes) {
    out.writeln('  ${p.usage.padRight(w)}  ${p.about}');
  }
  out
    ..writeln()
    ..writeln(
      'Tables for sql: (Ask\'s, then the console\'s own; habits.id and '
      'entries.habit_id are the numbers in habit_ids):',
    );
  for (final MapEntry<String, List<String>> t in askTables.entries) {
    out.writeln('  ${t.key}(${t.value.join(', ')})');
  }
  for (final MapEntry<String, Map<String, String>> t in diagTables.entries) {
    out.writeln('  ${t.key}(${t.value.keys.join(', ')})');
  }
  out
    ..writeln(
      'The insights_ tables run the Insights engine again, traced, when a '
      'statement names one (up to ${insightsTraceBudget.inSeconds} s).',
    )
    ..write(
      'Times are local, as entries.at. One statement, read-only, '
      '${JournalDb.maxRows} rows and ${JournalDb.budget.inMilliseconds} ms '
      'at most.',
    );
  return out.toString();
}

String _refusalWords(AskRefusal r) => switch (r) {
  AskRefusal.tooLong => 'longer than ${AskLimits.sql} characters',
  AskRefusal.notOneStatement => 'one statement only',
  AskRefusal.notSelect => 'only a SELECT or WITH that reads',
  AskRefusal.forbidden =>
    'it reads a table, column or function the console does not allow '
        '(type help)',
  AskRefusal.tooSlow => 'stopped after ${JournalDb.budget.inMilliseconds} ms',
  AskRefusal.tooBig => 'the result is over ${JournalDb.maxBytes ~/ 1024} KB',
  AskRefusal.failed => 'SQLite could not run it: check the names and syntax',
};

final RegExp _traceTable = RegExp(r'\binsights_', caseSensitive: false);

/// The trace's status line when it is not `traced`, else null.
String? _traceStatus(Map<String, Object?> trace) => trace['status'] == 'traced'
    ? null
    : 'Insights trace: ${trace['status']}'
          '${trace['status'] == 'notRun' || trace['status'] == 'notLoaded' ? ' (open Insights once and let it settle)' : ''}.';

Future<String> _sqlWithTrace(String sql, ConsoleSnapshot s) async {
  if (!_traceTable.hasMatch(sql) || s.insightsTrace == null) {
    return consoleSql(sql, s);
  }
  final Map<String, Object?> trace = await s.insightsTrace!();
  final String result = consoleSql(sql, s, trace: trace);
  return switch (_traceStatus(trace)) {
    null => result,
    final String status => '$status\n$result',
  };
}

/// [sql] over the journal and the console's tables, read-only under every
/// layer Ask's SQL runs under; the `insights_` tables hold [trace]'s rows,
/// else none.
String consoleSql(
  String sql,
  ConsoleSnapshot s, {
  Map<String, Object?>? trace,
}) {
  final List<String> missing = <String>[
    if (s.vices == null) 'habits',
    if (s.entries == null) 'entries',
    if (s.notes == null) 'day notes',
  ];
  final JournalDb db;
  try {
    db = JournalDb.build(
      vices: s.vices ?? const <Vice>[],
      entries: s.entries ?? const <ViceActivity>[],
      notes: s.notes ?? const <DayNote>[],
      today: s.today,
      diag: consoleRows(s, trace: trace),
    );
  } catch (e) {
    return 'The tables could not be built (${e.runtimeType}).';
  }
  try {
    final String result = switch (db.run(sql)) {
      AskRan(:final AskRows rows, :final bool truncated) =>
        consoleTable(
              rows.columns,
              rows.rows,
              maxRows: JournalDb.maxRows,
              maxCell: 200,
            ) +
            (truncated
                ? '\nOnly the first ${JournalDb.maxRows} rows came back.'
                : ''),
      AskRefused(:final AskRefusal refusal) =>
        'Refused (${refusal.name}): ${_refusalWords(refusal)}.',
    };
    return missing.isEmpty
        ? result
        : 'Not loaded, so empty: ${missing.join(', ')}.\n$result';
  } finally {
    db.close();
  }
}

String _habitName(Vice? v, int? n) {
  final String number = n == null ? '#?' : '#$n';
  if (v == null) return '$number (gone)';
  if (v.locked) return '$number (locked)';
  return '$number ${v.name}${v.archived ? ' (archived)' : ''}';
}

String _insightsLine(ConsoleSnapshot s) {
  final InsightsView? view = s.insights;
  if (view == null) {
    return 'Insights: no report in this launch or kept from the last; '
        'open Insights once.';
  }
  final String from = switch (s.insightsFrom) {
    ConsoleInsightsFrom.session => 'as shown in this launch',
    ConsoleInsightsFrom.kept || null => 'as the last launch kept it',
  };
  final String result = switch (view.result) {
    InsightsComputed(:final InsightsReport report) =>
      '${report.findings.length} findings, ${report.refused.length} '
          'refusals',
    InsightsFailed() => 'the engine failed',
    null => 'no report (${view.health.runtimeType})',
  };
  return 'Insights: $from; $result'
      '${view.hoursPending ? '; hours-after still reading' : ''}'
      '${view.updating ? '; was updating' : ''}.';
}

String _rule(ExperimentRule r) => switch (r.kind) {
  ExperimentKind.none => 'none from ${experimentClock(r.fromMinutes)}',
  ExperimentKind.cutoff => 'last use by ${experimentClock(r.fromMinutes)}',
  ExperimentKind.less => 'at most ${consoleCell(r.limit)}',
};

/// What the explaining probes need from a snapshot to work out plans the way
/// Insights does; null with the reason when something did not load.
class _Plans {
  _Plans._(
    this.s,
    this.report,
    this.health,
    this.habits,
    this.live,
    this.adherence,
  );

  final ConsoleSnapshot s;
  final InsightsReport report;
  final List<DailyOutcome>? health;
  final DailyHabitSeries habits;
  final Set<String> live;
  final double adherence;
  late final DateTime today = startOfDay(s.today);
  final Map<String, Map<DateTime, double>> _outcomes =
      <String, Map<DateTime, double>>{};

  static (_Plans?, String?) of(ConsoleSnapshot s) {
    final InsightsComputed? computed = s.computed;
    if (computed == null) return (null, 'No Insights report to explain.');
    final List<ViceActivity>? entries = s.entries;
    final List<Vice>? vices = s.vices;
    if (entries == null || vices == null) {
      return (null, 'The journal did not load.');
    }
    final List<DailyOutcome>? health = switch (s.insights?.health) {
      HealthReady(:final List<DailyOutcome> values) => values,
      _ => null,
    };
    final List<ExperimentPlan> finished =
        s.experiments?.finished ?? const <ExperimentPlan>[];
    return (
      _Plans._(
        s,
        computed.report,
        health,
        DailyHabitSeries.fromUses(habitUsesFrom(entries).toList()),
        <String>{
          for (final Vice v in vices)
            if (!v.archived) v.id,
        },
        health == null
            ? experimentAdherencePrior
            : experimentAdherence(<ExperimentResult>[
                for (final ExperimentCard c in experimentCards(
                  finished,
                  health: health,
                  journal: entries,
                ))
                  c.result,
              ]),
      ),
      null,
    );
  }

  Map<DateTime, double> outcomes(String metricId) => _outcomes.putIfAbsent(
    metricId,
    () => health == null
        ? const <DateTime, double>{}
        : experimentOutcomes(health!, metricId),
  );

  /// Each finding shown with its plan or the gate that stops one, as the
  /// cards and the suggestion work them out ([experimentOffers]).
  late final Map<HabitFinding, ExperimentOffer> _offers =
      Map<HabitFinding, ExperimentOffer>.identity()
        ..addEntries(<MapEntry<HabitFinding, ExperimentOffer>>[
          for (final ({HabitFinding finding, ExperimentOffer offer}) o
              in experimentOffers(
                report,
                habits,
                today: today,
                live: live,
                adherence: adherence,
              ))
            MapEntry<HabitFinding, ExperimentOffer>(o.finding, o.offer),
        ]);

  /// Why [f] has no plan, the gate's name and its words; null when it has
  /// one.
  String? whyNoPlan(HabitFinding f) {
    if (!live.contains(f.habitId)) return 'habit archived or gone';
    return switch (_offers[f]?.block) {
      null => null,
      final ExperimentBlock b =>
        '${b.name}: ${ExperimentWhyNot.card(b, 'the habit', f.metricId, kind: experimentKindFor(f))}',
    };
  }

  ExperimentIdea? idea(HabitFinding f) => _offers[f]?.idea;

  double? spread(String metricId) =>
      experimentSpread(outcomes(metricId), today);

  double coverage(String metricId) =>
      experimentCoverage(outcomes(metricId), today);

  /// [ideas] ranked as the suggestion ranks them.
  List<ExperimentSuggestion> rank(Iterable<ExperimentIdea> ideas) =>
      rankExperimentIdeas(
        ideas,
        spreadOf: spread,
        coverageOf: coverage,
        floors: report.floors,
      );

  /// Why [idea] is left out of the suggestion, or null when it is in.
  String? whyLeftOut(ExperimentIdea idea) {
    final DateTime? until = s.experiments?.dismissed[idea.key];
    if (s.experiments?.putOff(idea.key, today) ?? false) {
      return 'put off until ${consoleDay(until!)}';
    }
    if (health == null) return 'Health not read in that report';
    final double? spread = this.spread(idea.metricId);
    if (spread == null) {
      return 'under $experimentSpreadMinValues values of the measure in '
          '$experimentWindowDays days';
    }
    final double coverage = this.coverage(idea.metricId);
    if (coverage <= 0) {
      return 'measure not recorded in the last $experimentRecentDays days';
    }
    if (rank(<ExperimentIdea>[idea]).isEmpty) {
      final double p = expectedPower(
        idea.expected,
        spread,
        experimentLengths.last,
        coverage: coverage,
      );
      return 'too weak: power ${consoleCell(p)} at '
          '${experimentLengths.last} weeks, under '
          '$experimentSuggestMinPower';
    }
    return null;
  }

  /// Days with the habit in the window a plan's rule is read from.
  int useDays(String habitId) => <DateTime>[
    for (final DateTime d in experimentWindow(habits, habitId, today))
      if (habits.lateDayTotal(habitId, d) > 0) d,
  ].length;
}

String _explainExperiments(ConsoleSnapshot s) {
  final StringBuffer out = StringBuffer()..writeln(_insightsLine(s));
  final Map<String, Vice> byId = <String, Vice>{
    for (final Vice v in s.vices ?? const <Vice>[]) v.id: v,
  };
  final Map<String, int> number = consoleHabitNumbers(
    s.vices ?? const <Vice>[],
  );
  final ExperimentStore? store = s.experiments;
  if (store == null) {
    out.writeln('Plans: the experiment file did not load.');
  } else {
    out.writeln(switch (store.active) {
      null => 'Running: none.',
      final ExperimentPlan p =>
        'Running: ${_habitName(byId[p.habitId], number[p.habitId])}, '
            '${p.metricId}, ${_rule(p.rule)}, from ${consoleDay(p.start)} for '
            '${p.weeks} weeks: nothing else is suggested until it ends.',
    });
    out.writeln(
      'Finished: ${store.finished.length}. Put off: '
      '${store.dismissed.length}.',
    );
  }
  if (!s.experimentKept) {
    out.writeln(
      'No journal key on this device: no plan can be kept sealed, so none '
      'is suggested.',
    );
  }
  final (_Plans? plans, String? why) = _Plans.of(s);
  if (plans == null) return (out..write(why)).toString().trimRight();
  final List<HabitFinding> findings = plans.report.findings;
  if (findings.isEmpty) {
    return (out..write('No findings shown, so nothing to test.')).toString();
  }
  final List<(HabitFinding, ExperimentIdea?)> offers =
      <(HabitFinding, ExperimentIdea?)>[
        for (final HabitFinding f in findings) (f, plans.idea(f)),
      ];
  final List<ExperimentSuggestion> ranked = plans.rank(<ExperimentIdea>[
    for (final (_, ExperimentIdea? i) in offers)
      if (i != null && !(store?.putOff(i.key, plans.today) ?? false)) i,
  ]);
  final ExperimentSuggestion? top = store?.active != null || !s.experimentKept
      ? null
      : ranked.firstOrNull;
  out
    ..writeln(
      top == null
          ? 'Suggested: none.'
          : 'Suggested: ${_habitName(byId[top.idea.habitId], number[top.idea.habitId])}, '
                '${top.idea.metricId}, ${_rule(top.idea.rule)}, '
                '${top.weeks} weeks, power ${consoleCell(top.power)}.',
    )
    ..writeln(
      'Adherence used: ${consoleCell(plans.adherence)}'
      '${plans.health == null ? ' (Health not read: the prior)' : ''}.',
    )
    ..writeln();
  final List<List<Object?>> rows = <List<Object?>>[];
  for (final (HabitFinding f, ExperimentIdea? idea) in offers) {
    String outcome;
    if (plans.whyNoPlan(f) case final String why) {
      outcome = 'no plan: $why';
    } else if (idea == null) {
      outcome = 'no plan';
    } else {
      final ExperimentSuggestion? ranks = ranked
          .where((ExperimentSuggestion r) => identical(r.idea, idea))
          .firstOrNull;
      final String? left = plans.whyLeftOut(idea);
      outcome =
          '${_rule(idea.rule)}; ${switch ((left, ranks)) {
            (final String l, _) => 'left out: $l',
            (null, final ExperimentSuggestion r) => '${identical(r, top) ? 'suggested' : 'ranked ${ranked.indexOf(r) + 1}'}: '
                '${r.weeks} weeks, power ${consoleCell(r.power)}',
            (null, null) => 'left out',
          }}';
    }
    rows.add(<Object?>[
      _habitName(byId[f.habitId], number[f.habitId]),
      f.metricId,
      f.kind.name,
      f.lagDays,
      outcome,
    ]);
  }
  out.writeln(
    consoleTable(
      <String>['habit', 'measure', 'kind', 'lag', 'plan'],
      rows,
      maxCell: 200,
    ),
  );
  final List<List<Object?>> numbers = <List<Object?>>[
    for (final (HabitFinding f, ExperimentIdea? i) in offers)
      if (i != null)
        <Object?>[
          _habitName(byId[f.habitId], number[f.habitId]),
          f.metricId,
          i.kind.name,
          i.effect,
          i.share,
          i.shrink,
          i.expected,
          plans.spread(f.metricId),
          plans.coverage(f.metricId),
        ],
  ];
  if (numbers.isNotEmpty) {
    out
      ..writeln()
      ..write(
        consoleTable(<String>[
          'habit',
          'measure',
          'plan',
          'effect',
          'share',
          'shrink',
          'expected',
          'spread',
          'coverage',
        ], numbers),
      );
  }
  return out.toString().trimRight();
}

/// The habit [text] names: its number in the tables, its id, or its name.
Vice? _habitNamed(String text, List<Vice> vices) {
  final String t = text.startsWith('#') ? text.substring(1) : text;
  final int? n = int.tryParse(t);
  if (n != null) {
    for (final ({int id, Vice vice}) h in numberedHabits(vices)) {
      if (h.id == n) return h.vice;
    }
    return null;
  }
  return vices.where((Vice v) => v.id == text).firstOrNull ??
      vices
          .where(
            (Vice v) => !v.locked && v.name.toLowerCase() == t.toLowerCase(),
          )
          .firstOrNull;
}

Future<String> _explainFinding(List<String> words, ConsoleSnapshot s) async {
  if (words.length < 2) {
    return 'Usage: explain finding <habit> <measure>, e.g. explain finding 1 '
        'sleepAsleep. Habits by number are in habit_ids; measures in '
        'findings.metric.';
  }
  final List<Vice>? vices = s.vices;
  if (vices == null) return 'The habits did not load.';
  final String metric = words.last;
  final Vice? habit = _habitNamed(
    words.sublist(0, words.length - 1).join(' '),
    vices,
  );
  if (habit == null) {
    return 'No habit "${_oneLine(words.sublist(0, words.length - 1).join(' '))}". '
        'Try its number: sql: select * from habit_ids';
  }
  final Map<String, int> number = consoleHabitNumbers(vices);
  final Map<String, Vice> byId = <String, Vice>{
    for (final Vice v in vices) v.id: v,
  };
  final MetricCopy? copy = metricCopy(metric);
  final StringBuffer out = StringBuffer()
    ..writeln(_insightsLine(s))
    ..writeln('Habit: ${_habitName(habit, number[habit.id])}, id ${habit.id}.')
    ..writeln(
      'Measure: $metric${copy == null ? ' (not a measure Insights names)' : ', ${copy.name}'}'
      '; a plan can test it: ${experimentMeasure(metric) ? 'yes' : 'no'}.',
    );
  final (_Plans? plans, String? why) = _Plans.of(s);
  if (plans == null) return (out..write(why)).toString().trimRight();
  final List<HabitFinding> findings = <HabitFinding>[
    for (final HabitFinding f in plans.report.findings)
      if (f.habitId == habit.id && f.metricId == metric) f,
  ];
  final List<HabitRefusal> refused = <HabitRefusal>[
    for (final HabitRefusal r in plans.report.refused)
      if (r.habitId == habit.id && r.metricId == metric) r,
  ];
  out.writeln(
    'Days with it in the last $experimentWindowDays: '
    '${plans.useDays(habit.id)}. Values of the measure in that report: '
    '${plans.outcomes(metric).length}'
    '${plans.health == null ? ' (Health not read)' : ''}.',
  );
  if (findings.isEmpty && refused.isEmpty) {
    out.writeln('Neither a finding nor a refusal in that run.');
    if (s.insightsTrace == null) return out.toString().trimRight();
    final Map<String, Object?> trace = await s.insightsTrace!();
    if (_traceStatus(trace) case final String status) {
      return (out..write(status)).toString();
    }
    final Map<String, List<List<Object?>>> rows = consoleTraceRows(
      trace,
      number,
    );
    final List<String> cols = diagTables['insights_tests']!.keys.toList();
    final List<List<Object?>> tests = <List<Object?>>[
      for (final List<Object?> r in rows['insights_tests']!)
        if (r[cols.indexOf('habit_doc')] == habit.id &&
            r[cols.indexOf('metric')] == metric)
          r,
    ];
    final List<String> fam = diagTables['insights_families']!.keys.toList();
    final List<List<Object?>> families = <List<Object?>>[
      for (final List<Object?> r in rows['insights_families']!)
        if (r[fam.indexOf('habit_doc')] == habit.id &&
            r[fam.indexOf('metric')] == metric)
          r,
    ];
    if (tests.isEmpty && families.isEmpty) {
      return (out..write(
            'The traced run of the engine made no comparison of the two: '
            'too few days of one or the other, or a family that did not '
            'run. Coverage: sql: select * from insights_tests where '
            'habit_id = ${number[habit.id]}',
          ))
          .toString();
    }
    const List<String> show = <String>[
      'kind',
      'lag_days',
      'usable_days',
      'exposed_days',
      'stopped_at',
      'engine',
      'status',
      'reason',
      'effect',
      'p_value',
    ];
    if (tests.isNotEmpty) {
      out
        ..writeln(
          'From the Insights trace (gates: sql: select * from '
          'insights_gates where habit_id = ${number[habit.id]} and metric '
          "= '$metric'):",
        )
        ..writeln(
          consoleTable(show, <List<Object?>>[
            for (final List<Object?> r in tests)
              <Object?>[for (final String c in show) r[cols.indexOf(c)]],
          ], maxCell: 200),
        );
    }
    if (families.isNotEmpty) {
      out
        ..writeln('Other families:')
        ..write(consoleTable(fam, families, maxCell: 200));
    }
    return out.toString().trimRight();
  }
  if (findings.isNotEmpty) {
    out
      ..writeln()
      ..writeln('Findings shown:')
      ..writeln(
        consoleTable(
          <String>[
            'kind',
            'lag',
            'usable',
            'exposed',
            'effect',
            'low',
            'high',
            'p',
            'z-size',
            'step',
            'cut',
            'held fixed',
          ],
          <List<Object?>>[
            for (final HabitFinding f in findings)
              <Object?>[
                f.kind.name,
                f.lagDays,
                f.usableDays,
                f.exposedDays,
                f.effect,
                f.interval.low,
                f.interval.high,
                f.pValue,
                f.standardized,
                f.step,
                f.cut,
                (f.heldFixed.toList()..sort()).join(' '),
              ],
          ],
        ),
      );
    for (final HabitFinding f in findings) {
      final ExperimentIdea? idea = plans.idea(f);
      final String plan = switch ((plans.whyNoPlan(f), idea)) {
        (final String why, _) => 'no plan: $why',
        (null, null) => 'no plan',
        (null, final ExperimentIdea i) =>
          '${_rule(i.rule)}, expected ${consoleCell(i.expected)}; '
              '${plans.whyLeftOut(i) ?? 'can be suggested'}',
      };
      out.writeln('Plan for ${f.kind.name}, lag ${f.lagDays}: $plan.');
    }
  }
  if (refused.isNotEmpty) {
    out
      ..writeln()
      ..writeln('Refused:')
      ..write(
        consoleTable(
          <String>[
            'kind',
            'lag',
            'usable',
            'exposed',
            'reason',
            'with',
            'effect',
            'p',
          ],
          <List<Object?>>[
            for (final HabitRefusal r in refused)
              <Object?>[
                r.kind.name,
                r.lagDays,
                r.usableDays,
                r.exposedDays,
                r.reason.name,
                switch (r.entangledWith) {
                  null => null,
                  final String id => _habitName(byId[id], number[id]),
                },
                r.effect,
                r.pValue,
              ],
          ],
        ),
      );
  }
  return out.toString().trimRight();
}

String _size(Object? v) => switch (v) {
  null => 'null',
  final List<Object?> l => '${l.length} items',
  final Map<Object?, Object?> m => '${m.length} keys',
  final String t => '${t.length} characters',
  _ => '$v',
};

Future<String> _coachPacket(String? part, ConsoleSnapshot s) async {
  final CoachPacket? got = await s.coachPacket?.call();
  final Map<String, Object?>? packet = got?.request;
  final String unloaded = got == null || got.unloaded.isEmpty
      ? ''
      : '\nNot loaded, so sent as none or defaults: '
            '${got.unloaded.join(', ')}.';
  if (packet == null) {
    return 'No packet: it needs someone signed in, a training profile and '
        'the session logs loaded.$unloaded';
  }
  const JsonEncoder pretty = JsonEncoder.withIndent('  ');
  final String assumed =
      'As a turn you start now, without words or photos (trigger message), '
      'built by the turn\'s own code and not sent.$unloaded';
  if (part == null) {
    final List<String> keys = packet.keys.toList();
    return '$assumed\n'
        '${consoleTable(<String>['part', 'size', 'json'], <List<Object?>>[
          for (final String k in keys) <Object?>[k, _size(packet[k]), jsonEncode(packet[k]).length],
        ])}\n'
        'coach packet <part> prints one part; coach packet all prints it all.';
  }
  if (part.toLowerCase() == 'all') return '$assumed\n${pretty.convert(packet)}';
  if (!packet.containsKey(part)) {
    return 'No part "${_oneLine(part)}". Parts: ${packet.keys.join(', ')}.';
  }
  return '$assumed\n"$part": ${pretty.convert(packet[part])}';
}

/// How many `coach.open` events `coach workouts` shows.
const int coachOpenEventsShown = 8;

Future<String> _coachWorkouts(ConsoleSnapshot s) async {
  final CoachWorkoutsRead? r = await s.coachWorkouts?.call();
  if (r == null) return 'Not on this device.';
  final StringBuffer out = StringBuffer();
  final CoachState? state = r.state;
  final List<HealthWorkout>? rows = r.rows;
  out.writeln(
    'Health read: ${r.health.name}'
    '${rows == null ? '' : ', ${rows.length} rows, ${rows.where((HealthWorkout w) => w.own).length} Penchant\'s own'}'
    '; the read has no row limit. HealthKit access: '
    '${r.access?.name ?? 'unknown'} (shouldRequest: some read type was '
    'never asked for, and reads of it return nothing).',
  );
  if (state == null) {
    out.writeln('No coach state, so no window and nothing recorded.');
  } else {
    out
      ..writeln(
        'Window: from ${consoleAt(r.since!)} (the ledger\'s start, at most '
        '60 days back). takenOverAt ${state.takenOverAt == null ? '-' : consoleAt(state.takenOverAt!)}, '
        'closedThrough ${state.closedThrough == null ? '-' : consoleDay(state.closedThrough!)}, '
        'nextWorkout ${state.nextWorkout}, ${state.workouts.length} stored.',
      )
      ..writeln();
  }
  if (rows != null) {
    final Set<int> known = <int>{
      for (final WorkoutRecord w in state?.workouts ?? const <WorkoutRecord>[])
        w.start.millisecondsSinceEpoch,
    };
    String recorded(HealthWorkout h) {
      if (known.contains(h.start.millisecondsSinceEpoch)) return 'yes';
      if (h.own) return 'own';
      if (r.since != null && h.start.isBefore(r.since!)) return 'before';
      if (!h.end.isAfter(h.start)) return 'empty';
      return 'no';
    }

    out
      ..writeln('Health\'s rows, oldest first:')
      ..writeln(
        consoleTable(
          <String>['start', 'activity', 'min', 'own', 'recorded', 'planned'],
          <List<Object?>>[
            for (final HealthWorkout h in rows)
              <Object?>[
                consoleAt(h.start),
                h.activity,
                h.end.difference(h.start).inMinutes,
                h.own,
                recorded(h),
                plannedWorkout(
                  WorkoutRecord(
                    id: '-',
                    start: h.start,
                    minutes: h.end.difference(h.start).inMinutes,
                    activity: h.activity,
                  ),
                  r.logs,
                ),
              ],
          ],
        ),
      )
      ..writeln();
  }
  if (state != null) {
    final DateTime from = addDays(startOfDay(s.now), -14);
    final List<WorkoutRecord> recent = <WorkoutRecord>[
      for (final WorkoutRecord w in state.workouts)
        if (!w.start.isBefore(from)) w,
    ];
    out
      ..writeln('Stored in the coach\'s state, last 14 days:')
      ..writeln(
        consoleTable(
          <String>['id', 'start', 'activity', 'min', 'credit'],
          <List<Object?>>[
            for (final WorkoutRecord w in recent)
              <Object?>[
                w.id,
                consoleAt(w.start),
                w.activity,
                w.minutes,
                w.credit?.name,
              ],
          ],
        ),
      )
      ..writeln();
  }
  final List<DiagEvent> opens = <DiagEvent>[
    for (final DiagEvent e in s.events)
      if (e.code == DiagCode.coachOpen) e,
  ];
  out
    ..writeln('Records of the coach\'s state (coach.open), newest first:')
    ..write(
      consoleTable(
        <String>['at', 'run', 'fields'],
        <List<Object?>>[
          for (final DiagEvent e in opens.take(coachOpenEventsShown))
            <Object?>[consoleAt(e.at), e.run, diagEventFields(e)],
        ],
        maxCell: 200,
        footer:
            '(the last ${opens.length < coachOpenEventsShown ? opens.length : coachOpenEventsShown} '
            'of ${opens.length})',
      ),
    );
  return out.toString();
}

String _healthCoverage(ConsoleSnapshot s) {
  final StringBuffer out = StringBuffer();
  final Object? sync = s.health?['sync'];
  out.writeln(
    'Sync state: ${sync == null ? 'not on this platform' : jsonEncode(sync)}',
  );
  final Object? shape = s.health?['store'];
  if (shape is Map && shape['unreadable'] == true) {
    return (out..write('The daily store will not open.')).toString();
  }
  final HealthDailyStore? store = s.healthStore;
  if (store == null) {
    return (out..write('No daily store on this device.')).toString();
  }
  final DateTime today = startOfDay(s.today);
  int within(Map<DateTime, double> days, int n) {
    final DateTime from = addDays(today, -n);
    return days.keys
        .where((DateTime d) => !d.isBefore(from) && d.isBefore(today))
        .length;
  }

  out.writeln(
    'Store: read through ${consoleDay(store.through)}, last read whole '
    '${consoleDay(store.built)}; metrics asked: ${store.metrics.length}.',
  );
  final List<String> ids = <String>{
    ...store.metrics,
    ...store.values.keys,
  }.toList()..sort();
  out.write(
    consoleTable(
      <String>[
        'measure',
        'name',
        'days',
        'first',
        'last',
        'last 28',
        'last 90',
        'coverage',
        'testable',
      ],
      <List<Object?>>[
        for (final String id in ids)
          () {
            final Map<DateTime, double> days =
                store.values[id] ?? const <DateTime, double>{};
            final List<DateTime> sorted = days.keys.toList()..sort();
            return <Object?>[
              id,
              metricCopy(id)?.name,
              days.length,
              sorted.isEmpty ? null : consoleDay(sorted.first),
              sorted.isEmpty ? null : consoleDay(sorted.last),
              within(days, experimentRecentDays),
              within(days, experimentWindowDays),
              experimentCoverage(days, today),
              experimentMeasure(id),
            ];
          }(),
      ],
    ),
  );
  return out.toString();
}

String _events(List<String> words, ConsoleSnapshot s) {
  DiagArea? area;
  int n = 50;
  for (final String w in words) {
    final int? count = int.tryParse(w);
    if (count != null) {
      n = count.clamp(1, 2000);
      continue;
    }
    if (w.toLowerCase() == 'all') continue;
    area = DiagArea.values.where((DiagArea a) => a.name == w).firstOrNull;
    if (area == null) {
      return 'No area "${_oneLine(w)}". Areas: '
          '${DiagArea.values.map((DiagArea a) => a.name).join(', ')}.';
    }
  }
  final List<DiagEvent> all = <DiagEvent>[
    for (final DiagEvent e in s.events)
      if (area == null || e.code.area == area) e,
  ];
  final List<DiagEvent> shown = all.take(n).toList();
  return consoleTable(
    <String>['at', 'code', 'run', 'fields'],
    <List<Object?>>[
      for (final DiagEvent e in shown)
        <Object?>[consoleAt(e.at), e.code.wire, e.run, diagEventFields(e)],
    ],
    maxRows: n,
    maxCell: 200,
    footer: '(${shown.length} of ${all.length} events, newest first)',
  );
}
