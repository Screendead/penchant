// The rows of the console's own tables ([diagTables] in
// lib/ask/journal_db.dart), from a snapshot. Every value is null, an int, a
// double or a String, in the table's column order.

import 'package:tracker/ask/journal_db.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/diagnostics/console/console_snapshot.dart';
import 'package:tracker/diagnostics/console/console_text.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/what_follows.dart';

String _two(int n) => n.toString().padLeft(2, '0');

/// [at] in local time as `entries.at` has it: `yyyy-mm-dd hh:mm:ss`.
String consoleAt(DateTime at) {
  final DateTime l = at.toLocal();
  return '${consoleDay(l)} ${_two(l.hour)}:${_two(l.minute)}:${_two(l.second)}';
}

/// Each habit's number in the tables, by its document id.
Map<String, int> consoleHabitNumbers(List<Vice> vices) => <String, int>{
  for (final ({int id, Vice vice}) h in numberedHabits(vices)) h.vice.id: h.id,
};

/// A plan's key as its suggestion's ([ExperimentIdea.key]).
String experimentPlanKey(ExperimentPlan p) =>
    '${p.habitId}/${p.metricId}/${p.kind.name}';

Object? _sqlValue(Object? v) => switch (v) {
  null || int() || double() || String() => v,
  final bool b => b ? 1 : 0,
  _ => '$v',
};

List<List<Object?>> _pairs(Map<String, Object?>? map, [String prefix = '']) =>
    <List<Object?>>[
      for (final MapEntry<String, Object?> e
          in (map ?? const <String, Object?>{}).entries)
        if (e.value is Map)
          ..._pairs(<String, Object?>{
            for (final MapEntry<Object?, Object?> m
                in (e.value! as Map<Object?, Object?>).entries)
              '${m.key}': m.value,
          }, '$prefix${e.key}.')
        else
          <Object?>[
            '$prefix${e.key}',
            switch (_sqlValue(e.value)) {
              null => null,
              final Object v => '$v',
            },
          ],
    ];

List<Map<String, Object?>> _maps(Object? list) => <Map<String, Object?>>[
  for (final Object? r in (list as List<Object?>? ?? const <Object?>[]))
    if (r is Map<String, Object?>) r,
];

Object? _at(Object? list, int i) =>
    list is List<Object?> ? list.elementAtOrNull(i) : null;

/// The keys of a trace comparison (`insightsTraceJson`) that
/// `insights_tests` reads, and those it leaves out: `habit` is the alias,
/// `raw` only in a full bundle, `gates` go to `insights_gates`.
const Set<String> consoleTraceKeys = <String>{
  'i',
  'habitId',
  'metric',
  'kind',
  'lag',
  'window',
  'cut',
  'step',
  'days',
  'exposedDays',
  'unexposedDays',
  'stoppedAt',
  'engine',
  'shortfall',
  'entangledWith',
  'estimate',
  'interval',
  'pValue',
  'bootstrap',
  'standardized',
  'heldFixed',
  'sameBedtime',
  'falseDiscovery',
  'practicalSize',
  'status',
  'reason',
  'pageRefusal',
  'shownIndex',
  'experiment',
};
const Set<String> consoleTraceSkipped = <String>{'habit', 'raw', 'gates'};

/// The Insights trace's rows (`insightsTraceOf`'s JSON) for the
/// `insights_` tables of [diagTables], habits numbered by [number].
Map<String, List<List<Object?>>> consoleTraceRows(
  Map<String, Object?> trace,
  Map<String, int> number,
) {
  final List<Map<String, Object?>> tests = _maps(trace['comparisons']);
  List<Object?> gate(
    Map<String, Object?> c,
    String run,
    int n,
    Map<String, Object?> g,
  ) => <Object?>[
    c['i'],
    number[c['habitId']],
    c['metric'],
    c['kind'],
    run,
    n,
    g['gate'],
    _sqlValue(g['pass']),
    _sqlValue(g['value']),
    _sqlValue(g['limit']),
  ];
  return <String, List<List<Object?>>>{
    'insights_tests': <List<Object?>>[
      for (final Map<String, Object?> c in tests)
        <Object?>[
          c['i'],
          c['habitId'],
          number[c['habitId']],
          c['metric'],
          c['kind'],
          c['lag'],
          switch (c['window']) {
            final List<Object?> w => '${w.first}-${w.last}',
            _ => null,
          },
          c['cut'],
          c['step'],
          c['days'],
          c['exposedDays'],
          c['unexposedDays'],
          c['stoppedAt'],
          c['engine'],
          c['shortfall'],
          c['entangledWith'],
          c['estimate'],
          _at(c['interval'], 0),
          _at(c['interval'], 1),
          c['pValue'],
          c['bootstrap'],
          c['standardized'],
          switch (c['heldFixed']) {
            final List<Object?> h => h.join(' '),
            _ => null,
          },
          (c['sameBedtime'] as Map<String, Object?>?)?['engine'],
          (c['falseDiscovery'] as Map<String, Object?>?)?['line'],
          _sqlValue((c['falseDiscovery'] as Map<String, Object?>?)?['kept']),
          c['practicalSize'],
          c['status'],
          c['reason'],
          _sqlValue(c['pageRefusal']),
          c['shownIndex'],
          _sqlValue((c['experiment'] as Map<String, Object?>?)?['eligible']),
          (c['experiment'] as Map<String, Object?>?)?['block'],
        ].map(_sqlValue).toList(),
    ],
    'insights_gates': <List<Object?>>[
      for (final Map<String, Object?> c in tests) ...<List<Object?>>[
        for (final (int n, Map<String, Object?> g) in _maps(c['gates']).indexed)
          gate(c, 'main', n, g),
        for (final (int n, Map<String, Object?> g) in _maps(
          (c['sameBedtime'] as Map<String, Object?>?)?['gates'],
        ).indexed)
          gate(c, 'sameBedtime', n, g),
      ],
    ],
    'insights_families': <List<Object?>>[
      for (final Map<String, Object?> f in _maps(trace['families']))
        <Object?>[
          f['family'],
          f['habitId'],
          number[f['habitId']],
          f['metric'],
          f['key'],
          f['estimate'],
          _at(f['interval'], 0),
          _at(f['interval'], 1),
          f['pValue'],
          f['verdict'],
          switch (<String, Object?>{
            for (final MapEntry<String, Object?> e in f.entries)
              if (!const <String>{
                'family',
                'habit',
                'habitId',
                'metric',
                'key',
                'estimate',
                'interval',
                'pValue',
                'verdict',
              }.contains(e.key))
                e.key: e.value,
          }) {
            final Map<String, Object?> m when m.isEmpty => null,
            final Map<String, Object?> m => _pairs(
              m,
            ).map((List<Object?> p) => '${p[0]}=${p[1]}').join(' '),
          },
        ].map(_sqlValue).toList(),
      // The streams family's links, judged apart: `family` says so.
      for (final Map<String, Object?> l in _maps(
        (trace['streams'] as Map<String, Object?>?)?['links'],
      ))
        <Object?>[
          'streams',
          l['habitId'],
          number[l['habitId']],
          l['subject'],
          l['test'],
          l['estimate'],
          _at(l['interval'], 0),
          _at(l['interval'], 1),
          l['pValue'],
          l['verdict'],
          <String>[
            for (final String k in const <String>[
              'direction',
              'units',
              'exposed',
              'shown',
              'floor',
              'size',
            ])
              '$k=${l[k]}',
            for (final Map<String, Object?> g in _maps(l['gates']))
              '${g['gate']}:${g['pass']}',
          ].join(' '),
        ].map(_sqlValue).toList(),
    ],
    'insights_stages': <List<Object?>>[
      for (final Map<String, Object?> st in _maps(trace['stages']))
        <Object?>[st['stage'], st['ms']].map(_sqlValue).toList(),
    ],
  };
}

/// [s]'s rows for every table in [diagTables]; the `insights_` tables only
/// from [trace], the Insights trace, when given.
Map<String, List<List<Object?>>> consoleRows(
  ConsoleSnapshot s, {
  Map<String, Object?>? trace,
}) {
  final Map<String, int> number = consoleHabitNumbers(
    s.vices ?? const <Vice>[],
  );
  List<Object?> plan(String state, ExperimentPlan p) => <Object?>[
    state,
    p.habitId,
    number[p.habitId],
    p.metricId,
    p.kind.name,
    p.lagDays,
    p.kind == ExperimentKind.less ? null : p.fromMinutes,
    p.limit,
    consoleDay(p.start),
    p.weeks,
    experimentPlanKey(p),
    null,
  ];
  final ExperimentStore? store = s.experiments;
  final List<HabitFinding> findings =
      s.computed?.report.findings ?? const <HabitFinding>[];
  final List<HabitRefusal> refused =
      s.computed?.report.refused ?? const <HabitRefusal>[];
  return <String, List<List<Object?>>>{
    'habit_ids': <List<Object?>>[
      for (final MapEntry<String, int> e in number.entries)
        <Object?>[e.value, e.key],
    ],
    'runs': <List<Object?>>[
      for (final MapEntry<String, DiagRun> r in s.runs.entries)
        <Object?>[r.key, r.value.build, consoleAt(r.value.startedAt)],
    ],
    'events': <List<Object?>>[
      for (final DiagEvent e in s.events)
        <Object?>[
          e.run,
          e.seq,
          consoleAt(e.at),
          e.code.wire,
          e.code.area.name,
          e.code.timing ? 1 : 0,
        ],
    ],
    'event_fields': <List<Object?>>[
      for (final DiagEvent e in s.events)
        for (final MapEntry<String, Object> f in e.fields.entries)
          <Object?>[
            e.run,
            e.seq,
            f.key,
            '${f.value}',
            switch (f.value) {
              final num n => n.toDouble(),
              final bool b => b ? 1.0 : 0.0,
              _ => null,
            },
          ],
    ],
    'settings': _pairs(s.settings),
    'health_days': <List<Object?>>[
      for (final MapEntry<String, Map<DateTime, double>> m
          in s.healthStore?.values.entries ??
              const <MapEntry<String, Map<DateTime, double>>>[])
        for (final MapEntry<DateTime, double> d in m.value.entries)
          <Object?>[m.key, consoleDay(d.key), d.value],
    ],
    'experiments': <List<Object?>>[
      if (store?.active case final ExperimentPlan p) plan('running', p),
      for (final ExperimentPlan p
          in store?.finished ?? const <ExperimentPlan>[])
        plan('finished', p),
      for (final MapEntry<String, DateTime> d
          in store?.dismissed.entries ?? const <MapEntry<String, DateTime>>[])
        <Object?>[
          'putOff',
          d.key.split('/').first,
          number[d.key.split('/').first],
          d.key.split('/').elementAtOrNull(1),
          d.key.split('/').elementAtOrNull(2),
          null,
          null,
          null,
          null,
          null,
          d.key,
          consoleDay(d.value),
        ],
    ],
    'findings': <List<Object?>>[
      for (final HabitFinding f in findings)
        <Object?>[
          f.habitId,
          number[f.habitId],
          f.metricId,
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
        ],
    ],
    'refusals': <List<Object?>>[
      for (final HabitRefusal r in refused)
        <Object?>[
          r.habitId,
          number[r.habitId],
          r.metricId,
          r.kind.name,
          r.lagDays,
          r.usableDays,
          r.exposedDays,
          r.reason.name,
          r.entangledWith,
          r.effect,
          r.pValue,
        ],
    ],
    'watch_link': _pairs(s.watch),
    'scheduler': _pairs(s.scheduler),
    if (trace != null) ...consoleTraceRows(trace, number),
  };
}
