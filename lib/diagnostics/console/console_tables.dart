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

/// [s]'s rows for every table in [diagTables].
Map<String, List<List<Object?>>> consoleRows(ConsoleSnapshot s) {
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
  };
}
