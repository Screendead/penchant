// What the Diagnostics console's probes read: one snapshot of what this
// device already holds, gathered when Run is tapped, kept in memory only and
// dropped with the result (docs/architecture/diagnostics.md).

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_keeper.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/diagnostics/diag_sections.dart';
import 'package:tracker/diagnostics/insights_trace_section.dart';
import 'package:tracker/diagnostics/state_sections.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/health_sync.dart';
import 'package:tracker/insights/insights_report.dart' show insightsRange;
import 'package:tracker/insights/last_report_file.dart';
import 'package:tracker/providers/day_note_provider.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/providers/package_info_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/talk.dart';

/// Where the Insights view a probe reads came from.
enum ConsoleInsightsFrom {
  /// What the Insights page showed in this launch.
  session,

  /// What the last launch kept sealed, Insights not opened since.
  kept,
}

class ConsoleSnapshot {
  const ConsoleSnapshot({
    required this.version,
    required this.build,
    required this.now,
    required this.today,
    this.vices,
    this.entries,
    this.notes,
    this.events = const <DiagEvent>[],
    this.runs = const <String, DiagRun>{},
    this.settings = const <String, Object?>{},
    this.health,
    this.healthStore,
    this.experiments,
    this.experimentKept = false,
    this.insights,
    this.insightsFrom,
    this.watch,
    this.scheduler,
    this.coachPacket,
    this.insightsTrace,
  });

  final String version;
  final String build;
  final DateTime now;
  final DateTime today;

  /// The journal as Ask reads it; null when it did not load.
  final List<Vice>? vices;
  final List<ViceActivity>? entries;
  final List<DayNote>? notes;

  /// The event log, newest first, and its launches.
  final List<DiagEvent> events;
  final Map<String, DiagRun> runs;

  /// The device's preferences as the bundle's `settings.device` has them.
  final Map<String, Object?> settings;

  /// The bundle's `health` section (sync state, the store's shape).
  final Map<String, Object?>? health;

  /// The sealed Health daily store, values and all; null when there is none
  /// or it will not open.
  final HealthDailyStore? healthStore;

  final ExperimentStore? experiments;

  /// The experiment file can be kept: a journal key is loaded.
  final bool experimentKept;

  /// The Insights view last shown, from [insightsFrom]; null when there is
  /// none. Read, never computed: a probe does not run the engine.
  final InsightsView? insights;
  final ConsoleInsightsFrom? insightsFrom;

  final Map<String, Object?>? watch;
  final Map<String, Object?>? scheduler;

  /// What the coach would be sent now ([CoachTalk.packet]); asked only by
  /// the probe that shows it.
  final Future<CoachPacket> Function()? coachPacket;

  /// The Insights engine run again, traced, as the bundle's `insights`
  /// section has it (`insightsTraceOf`, State only names); asked only by a
  /// probe that reads it, since it runs the engine.
  final Future<Map<String, Object?>> Function()? insightsTrace;

  /// The report of [insights], when it computed one.
  InsightsComputed? get computed => switch (insights?.result) {
    final InsightsComputed c => c,
    _ => null,
  };
}

/// How long the console waits for each read.
const Duration consoleWait = Duration(seconds: 20);

/// Gathers a snapshot from [container], through the reads the app already
/// makes: the Insights view is the one last shown, never computed (only the
/// Insights trace runs the engine, when a probe asks for it), and the
/// Health daily sync is not asked for. A journal read logs its timings as
/// any read does.
Future<ConsoleSnapshot> gatherConsoleSnapshot(
  ProviderContainer container,
) async {
  final DateTime now = clock.now();
  final DiagContext c = DiagContext(
    container,
    scope: DiagScope.state,
    now: now,
  );
  final DateTime today = c.read(todayProvider);
  final PackageInfo? info = await c.value(packageInfoProvider);
  final List<Vice>? vices = await c.value(viceListProvider, wait: consoleWait);
  final List<ViceActivity>? entries = await c.value(
    viceActivityRangeProvider(insightsRange(today)),
    wait: consoleWait,
  );
  final List<DayNote>? notes = await c.value(
    allDayNotesProvider,
    wait: consoleWait,
  );
  final DiagLog log = c.read(diagLogProvider);
  HealthDailyStore? store;
  try {
    final String? text = await c.read(healthStoreFileProvider).read();
    store = text == null ? null : HealthDailyStore.decode(text);
  } catch (_) {
    store = null;
  }
  final InsightsSession? session = c.read(insightsSessionProvider);
  InsightsView? view = session?.lastView;
  ConsoleInsightsFrom? from = view == null ? null : ConsoleInsightsFrom.session;
  if (view == null && session != null) {
    final LastReportFile? file = c.read(lastReportFileProvider);
    if (file != null && file.uid == session.uid) {
      view = await file.load();
      from = view == null ? null : ConsoleInsightsFrom.kept;
    }
  }
  Future<Map<String, Object?>?> section(
    Future<Map<String, Object?>> Function(DiagContext) collect,
  ) async {
    try {
      return await collect(c).timeout(diagSectionWait);
    } catch (e) {
      return <String, Object?>{diagSectionError: e.runtimeType.toString()};
    }
  }

  Future<Map<String, Object?>>? trace;
  return ConsoleSnapshot(
    version: info?.version ?? 'unknown',
    build: info?.buildNumber ?? 'unknown',
    now: now,
    today: today,
    vices: vices,
    entries: entries,
    notes: notes,
    events: log.events,
    runs: log.runs,
    settings: await section(diagDevicePrefs) ?? const <String, Object?>{},
    health: await section(diagHealth),
    healthStore: store,
    experiments: await c.value(experimentProvider),
    experimentKept: c.read(experimentFileProvider) != null,
    insights: view,
    insightsFrom: from,
    watch: await section(diagWatch),
    scheduler: await section(diagScheduler),
    coachPacket: () => container.read(coachTalkProvider).packet(),
    insightsTrace: () => trace ??= insightsTraceOf(c),
  );
}
