// Runs the app's own code on a loaded bundle (bundle_loader.dart): the
// Insights engine on what the phone's engine was given, compared with what
// it made; the experiment Insights would suggest, through the app's
// providers; Today's totals for the bundle's day. README.md says how.

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/diagnostics/insights_capture.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/experiment_file.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/insights_trace.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/widgets/app_menu_bar.dart' show tallyOrder;
import 'package:tracker/widgets/day_dial.dart';

import 'bundle_loader.dart';

/// The engine run again on the phone's inputs.
typedef InsightsReplay = ({
  EngineInputs inputs,
  InsightsComputed result,

  /// `{firstDays, report}`, the shape the phone's run is kept in.
  Map<String, Object?> json,
});

InsightsReplay? replayInsights(LoadedBundle b) {
  final EngineInputs? inputs = b.engineInputs;
  if (inputs == null) return null;
  final InsightsComputed result = InsightsComputed(
    computeInsights(inputs.toInput()),
    firstDays: insightsFirstDays(inputs.activities),
  );
  return (
    inputs: inputs,
    result: result,
    json: insightsReportOut(inputs, result),
  );
}

/// Where two JSON values differ, as paths, at most [limit]; doubles equal
/// to [tolerance] of their size.
List<String> jsonDiff(
  Object? a,
  Object? b, {
  int limit = 50,
  double tolerance = 1e-9,
}) {
  final List<String> out = <String>[];
  void walk(Object? x, Object? y, String at) {
    if (out.length >= limit) return;
    if (x is Map && y is Map) {
      for (final Object? k in <Object?>{...x.keys, ...y.keys}) {
        if (!x.containsKey(k)) {
          out.add('$at.$k: only in the replay');
        } else if (!y.containsKey(k)) {
          out.add('$at.$k: only on the phone');
        } else {
          walk(x[k], y[k], '$at.$k');
        }
      }
    } else if (x is List && y is List) {
      if (x.length != y.length) {
        out.add('$at: ${x.length} on the phone, ${y.length} in the replay');
      }
      for (int i = 0; i < x.length && i < y.length; i++) {
        walk(x[i], y[i], '$at[$i]');
      }
    } else if (x is num && y is num) {
      final double scale = x.abs() > y.abs()
          ? x.abs().toDouble()
          : y.abs().toDouble();
      if ((x - y).abs() > tolerance * (scale < 1 ? 1 : scale)) {
        out.add('$at: $x on the phone, $y in the replay');
      }
    } else if (x != y) {
      out.add('$at: $x on the phone, $y in the replay');
    }
  }

  walk(a, b, r'$');
  return out;
}

// What a trace comparison is keyed on, and the fields the diff reads: the
// engine's own, not experiment eligibility (which needs the phone's key and
// file) or names.
String _traceKey(Map<String, Object?> c) =>
    '${c['habitId']} ${c['metric']} ${c['kind']} lag ${c['lag']}'
    '${c['window'] == null ? '' : ' hours ${c['window']}'}';

const List<String> _traceFields = <String>[
  'days',
  'exposedDays',
  'gates',
  'stoppedAt',
  'engine',
  'estimate',
  'interval',
  'pValue',
  'bootstrap',
  'sameBedtime',
  'falseDiscovery',
  'status',
  'reason',
];

/// The phone's Insights trace (section `insights`) against one traced on
/// this Mac from [insights]' inputs: per comparison, every gate, verdict and
/// number that differs. A trace of another run than `full.insights` (the
/// window or coverage differ) is said to be one, not diffed.
List<String> replayTraceDiff(LoadedBundle b, InsightsReplay insights) {
  final Object? phone = b.bundle.sections['insights'];
  if (phone is! Map<String, Object?>) {
    return <String>['The bundle has no Insights trace.'];
  }
  if (phone['status'] != 'traced') {
    return <String>['The phone made no trace: ${phone['status']}.'];
  }
  final Map<String, Object?> mac = insightsTraceJson(
    traceInsights(insights.inputs.toInput()),
    names: TraceNames(
      habitOrder: <String>[
        for (final Vice v in b.vices ?? const <Vice>[]) v.id,
      ],
      showTags: b.isFull,
    ),
    full: b.isFull,
  );
  if (jsonDiff(phone['window'], mac['window']).isNotEmpty ||
      jsonDiff(phone['coverage'], mac['coverage']).isNotEmpty) {
    return <String>[
      'The phone traced another run than the one full.insights holds '
          '(window or coverage differ): not compared.',
    ];
  }
  Map<String, Map<String, Object?>> byKey(Object? list) =>
      <String, Map<String, Object?>>{
        for (final Object? c in (list as List<Object?>? ?? const <Object?>[]))
          if (c is Map<String, Object?>) _traceKey(c): c,
      };
  final Map<String, Map<String, Object?>> p = byKey(phone['comparisons']);
  final Map<String, Map<String, Object?>> m = byKey(mac['comparisons']);
  final List<String> out = <String>[];
  for (final String k in <String>{...p.keys, ...m.keys}) {
    final Map<String, Object?>? x = p[k];
    final Map<String, Object?>? y = m[k];
    if (x == null || y == null) {
      out.add('$k: only ${x == null ? 'in the replay' : 'on the phone'}');
      continue;
    }
    for (final String f in _traceFields) {
      for (final String d in jsonDiff(x[f], y[f], limit: 10)) {
        out.add('$k.$f${d.substring(1)}');
      }
    }
  }
  for (final String d in jsonDiff(
    (phone['families'] as List<Object?>?)
        ?.map(
          (Object? f) =>
              <String, Object?>{...?(f as Map<String, Object?>?)}
                ..remove('habit'),
        )
        .toList(),
    (mac['families'] as List<Object?>?)
        ?.map(
          (Object? f) =>
              <String, Object?>{...?(f as Map<String, Object?>?)}
                ..remove('habit'),
        )
        .toList(),
  )) {
    out.add('families${d.substring(1)}');
  }
  for (final String d in jsonDiff(
    _streamsLessNames(phone['streams']),
    _streamsLessNames(mac['streams']),
  )) {
    out.add('streams${d.substring(1)}');
  }
  return out;
}

// The streams family of a trace without each link's habit alias, which
// depends on the habit list the trace was named from.
Object? _streamsLessNames(Object? streams) => switch (streams) {
  final Map<String, Object?> s => <String, Object?>{
    ...s,
    'links': <Object?>[
      for (final Object? l in s['links'] as List<Object?>? ?? const <Object?>[])
        <String, Object?>{...?(l as Map<String, Object?>?)}..remove('habit'),
    ],
  },
  _ => streams,
};

/// Settling a finished plan cancels its notifications; here there are none.
class _NoNotifications implements NudgeScheduler {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

class _FixedToday extends Today {
  _FixedToday(this._day);

  final DateTime _day;

  @override
  DateTime build() => _day;
}

/// An experiment file held in memory, so the app's own [Experiments] loads
/// the bundle's plans and settles them as it would on the phone.
class _MemoryExperimentFile implements ExperimentFile {
  _MemoryExperimentFile(this._store);

  ExperimentStore _store;

  @override
  String get uid => 'replay';

  @override
  Future<ExperimentStore> load() async => _store;

  @override
  Future<void> save(ExperimentStore store) async => _store = store;
}

/// The experiment Insights would suggest from [insights], through the app's
/// own providers; null when it would suggest none.
Future<ExperimentSuggestion?> replaySuggestion(
  LoadedBundle b,
  InsightsReplay insights,
) async {
  final List<ViceActivity> journal = insights.inputs.activities;
  final ProviderContainer container = ProviderContainer(
    overrides: <Override>[
      todayProvider.overrideWith(() => _FixedToday(insights.inputs.today)),
      nudgeSchedulerProvider.overrideWithValue(_NoNotifications()),
      experimentFileProvider.overrideWithValue(
        _MemoryExperimentFile(b.experiments ?? ExperimentStore.empty),
      ),
      insightsProvider.overrideWithValue(
        AsyncData<InsightsView>((
          health: HealthReady(insights.inputs.health),
          result: insights.result,
          hoursPending: false,
          updating: false,
        )),
      ),
      healthStateProvider.overrideWith(
        (Ref ref) async => HealthReady(insights.inputs.health),
      ),
      viceListProvider.overrideWithValue(
        AsyncData<List<Vice>>(b.vices ?? const <Vice>[]),
      ),
      viceActivityRangeProvider.overrideWith(
        (Ref ref, ActivityRange range) =>
            AsyncData<List<ViceActivity>>(<ViceActivity>[
              for (final ViceActivity a in journal)
                if (!a.createdAt.toDate().isBefore(range.start) &&
                    a.createdAt.toDate().isBefore(range.end))
                  a,
            ]),
      ),
    ],
  );
  try {
    final ProviderSubscription<ExperimentSuggestion?> sub = container.listen(
      experimentSuggestionProvider,
      (_, _) {},
    );
    final ProviderSubscription<Object?> health = container.listen(
      healthStateProvider,
      (_, _) {},
    );
    await container.read(experimentProvider.future);
    await container.read(healthStateProvider.future);
    await Future<void>.delayed(Duration.zero);
    final ExperimentSuggestion? s = sub.read();
    sub.close();
    health.close();
    return s;
  } finally {
    container.dispose();
  }
}

/// Today's tiles for [day] as the app totals them: each unarchived habit in
/// tile order, from [vices] and [activities].
Map<String, num> replayDayTotals(
  List<Vice> vices,
  List<ViceActivity> activities,
  DateTime day,
) {
  final Map<String, HabitMark> marks = habitMarks(vices);
  final List<Vice> listed = tallyOrder(<Vice>[
    for (final Vice v in vices)
      if (!v.archived) v,
  ], marks);
  final DateTime start = startOfDay(day);
  final DateTime end = addDays(start, 1);
  return dayTotals(
    listed,
    dialEntries(listed, <ViceActivity>[
      for (final ViceActivity a in activities)
        if (!a.createdAt.toDate().isBefore(start) &&
            a.createdAt.toDate().isBefore(end))
          a,
    ], (Vice v) => marks[v.id] ?? const HabitMark(0)),
  );
}

/// A report for the console, naming what ran and what differs.
Future<String> describeReplay(LoadedBundle b) async {
  final StringBuffer out = StringBuffer()
    ..writeln(
      'Bundle: build ${b.bundle.build} (${b.bundle.version}), '
      '${b.bundle.os} ${b.bundle.osVersion}, ${b.bundle.scope.wire}, '
      'made ${b.bundle.createdAt.toIso8601String()} '
      '(UTC${b.bundle.utcOffsetMinutes >= 0 ? '+' : ''}'
      '${b.bundle.utcOffsetMinutes} min)',
    );
  if (!b.zoneMatches) {
    out
      ..writeln()
      ..writeln(
        'WARNING: this machine is at UTC${b.createdAt.timeZoneOffset.inMinutes >= 0 ? '+' : ''}'
        '${b.createdAt.timeZoneOffset.inMinutes} min at that moment, the '
        'phone at ${b.bundle.utcOffsetMinutes}. Days are local midnights, so '
        'everything below may shift. Rerun with TZ set to the phone\'s zone, '
        'e.g. TZ=Europe/London flutter test ...',
      );
  }
  if (b.failedSections.isNotEmpty) {
    out.writeln('Sections that failed on the phone: ${b.failedSections}');
  }
  if (!b.isFull) {
    out.writeln('State only: nothing to replay.');
    return out.toString();
  }

  out
    ..writeln()
    ..writeln('== Documents');
  for (final MapEntry<String, List<BundleDocument>?> e in b.documents.entries) {
    out.writeln('${e.key}: ${e.value?.length ?? 'missing'}');
  }

  out
    ..writeln()
    ..writeln('== Insights');
  final InsightsReplay? insights = replayInsights(b);
  if (insights == null) {
    out.writeln('The phone had no Insights run to replay.');
  } else {
    final InsightsReport r = insights.result.report;
    out.writeln(
      'Inputs: ${insights.inputs.activities.length} entries, '
      '${insights.inputs.health.length} Health values, '
      '${insights.inputs.samples.length} sample series, '
      '${insights.inputs.events.length} calendar events, '
      '${insights.inputs.stays.length} place stays, today '
      '${insights.inputs.today.toIso8601String()}',
    );
    out.writeln(
      'Replayed: ${r.findings.length} findings shown, '
      '${r.refused.length} refused',
    );
    final Map<String, Object?>? phone = b.phoneReport;
    if (phone == null) {
      out.writeln('No phone report to compare.');
    } else if (phone['format'] != insights.json['format']) {
      out.writeln(
        'The phone wrote report format ${phone['format']}, this build '
        '${insights.json['format']}: not compared.',
      );
    } else {
      final List<String> diff = jsonDiff(phone, insights.json);
      out.writeln(
        diff.isEmpty
            ? 'Same report as the phone.'
            : 'Differs from the phone:\n  ${diff.join('\n  ')}',
      );
    }

    out
      ..writeln()
      ..writeln('== Insights trace');
    final List<String> trace = replayTraceDiff(b, insights);
    out.writeln(
      trace.isEmpty
          ? 'Every comparison passed and failed the same gates as on the phone.'
          : trace.join('\n'),
    );

    out
      ..writeln()
      ..writeln('== Experiment suggestion');
    final ExperimentSuggestion? s = await replaySuggestion(b, insights);
    out
      ..writeln('Phone: ${b.phoneSuggestion ?? 'none'}')
      ..writeln(
        'Replay: ${s == null ? 'none' : '{key: ${s.idea.key}, weeks: ${s.weeks}, power: ${s.power}}'}',
      );
  }

  out
    ..writeln()
    ..writeln('== Today, ${b.day.toIso8601String().substring(0, 10)}');
  final List<Vice>? vices = b.vices;
  final List<ViceActivity>? activities = b.activities;
  if (vices == null || activities == null) {
    out.writeln('The bundle lacks the habits or the journal.');
  } else {
    final Map<String, Vice> byId = <String, Vice>{
      for (final Vice v in vices) v.id: v,
    };
    replayDayTotals(vices, activities, b.day).forEach((String id, num total) {
      out.writeln('${byId[id]?.name ?? id} ($id): $total');
    });
  }

  out
    ..writeln()
    ..writeln('== Coach');
  final Map<String, Object?>? request = b.coachRequest;
  out.writeln(
    request == null
        ? 'No coach turn this launch.'
        : 'Last request sent: ${(request.keys.toList()..sort()).join(', ')}',
  );
  return out.toString();
}
