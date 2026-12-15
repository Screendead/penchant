import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/insights/daily_series.dart' as series;
import 'package:tracker/insights/daily_series.dart' show DailyHabitSeries;
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/experiment_file.dart';
import 'package:tracker/insights/from_journal.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';

final experimentFileProvider = Provider<ExperimentFile?>((ref) {
  final SealedFiles? files = ref.watch(keptSealedFilesProvider);
  return files == null ? null : ExperimentFile(files);
});

/// The signed-in user's experiments, on this device only. Empty while no key
/// is loaded. Each build moves a plan whose last measure is in to the
/// finished ones and tops up its notifications.
final experimentProvider = AsyncNotifierProvider<Experiments, ExperimentStore>(
  Experiments.new,
);

class Experiments extends AsyncNotifier<ExperimentStore> {
  ExperimentFile? _file;

  @override
  Future<ExperimentStore> build() async {
    final ExperimentFile? file = _file = ref.watch(experimentFileProvider);
    final DateTime today = ref.watch(todayProvider);
    if (file == null) return ExperimentStore.empty;
    final ExperimentStore loaded = await file.load();
    final ExperimentStore settled = loaded.settled(today);
    if (!identical(settled, loaded)) {
      if (loaded.active != null && settled.active == null) {
        diag.event(DiagCode.experimentSettled, _planFields(loaded.active!));
      }
      await _save(settled);
      if (loaded.active != null && settled.active == null) await _cancel();
    }
    if (settled.active != null) unawaited(_schedule(settled.active));
    return settled;
  }

  ExperimentStore get _current => state.value ?? ExperimentStore.empty;

  Future<void> start(ExperimentPlan plan) async {
    diag.event(DiagCode.experimentStarted, _planFields(plan));
    await _commit(_current.running(plan));
    await _schedule(plan);
  }

  Future<void> stop() async {
    if (_current.active case final ExperimentPlan plan) {
      diag.event(DiagCode.experimentStopped, _planFields(plan));
    }
    await _commit(_current.running(null));
    await _cancel();
  }

  /// "Not now" on the suggestion [key]: hidden for [experimentDismissDays].
  Future<void> dismiss(String key) =>
      _commit(_current.dismiss(key, ref.read(todayProvider)));

  /// [plan], finished and unclear, run on for [experimentExtendWeeks] more.
  Future<void> runOn(ExperimentPlan plan) async {
    if (_current.active != null) return;
    final ExperimentPlan next = plan.extended(
      experimentExtendWeeks,
      today: ref.read(todayProvider),
    );
    diag.event(DiagCode.experimentRunOn, _planFields(next));
    await _commit(
      _current.running(
        next,
        done: <ExperimentPlan>[
          for (final ExperimentPlan p in _current.finished)
            if (!identical(p, plan)) p,
        ],
      ),
    );
    await _schedule(next);
  }

  /// The running plan's notification time, or off with null.
  Future<void> setNotify(int? minutes) async {
    final ExperimentPlan? plan = _current.active;
    if (plan == null) return;
    final ExperimentPlan next = plan.copyWith(notifyMinutes: () => minutes);
    await _commit(_current.running(next));
    await _schedule(next);
  }

  /// Shows the system prompt the first time. False if refused or failed.
  Future<bool> askToNotify() async {
    try {
      return await ref.read(nudgeSchedulerProvider).requestPermission();
    } catch (e, stack) {
      reportError(e, stack, context: 'while asking to send notifications');
      return false;
    }
  }

  Future<void> _commit(ExperimentStore next) async {
    state = AsyncData<ExperimentStore>(next);
    await _save(next);
  }

  Future<void> _save(ExperimentStore next) async {
    try {
      await _file?.save(next);
    } catch (e, stack) {
      diag.event(DiagCode.experimentSaveFailed, <String, Object>{
        'kept': _file != null,
        'error': DiagReason(e.runtimeType.toString()),
      });
      // Kept in memory until the app closes.
      reportError(e, stack, context: 'while saving the experiment');
    }
  }

  Future<void> _schedule(ExperimentPlan? plan) async {
    if (plan == null) return;
    try {
      await ref
          .read(nudgeSchedulerProvider)
          .scheduleExperiment(experimentNotices(plan, DateTime.now()));
    } catch (e, stack) {
      reportError(e, stack, context: 'while scheduling the experiment');
    }
  }

  Future<void> _cancel() async {
    try {
      await ref.read(nudgeSchedulerProvider).cancelExperiment();
    } catch (e, stack) {
      reportError(e, stack, context: 'while cancelling the experiment');
    }
  }
}

Map<String, Object> _planFields(ExperimentPlan plan) => <String, Object>{
  'habit': DiagId(plan.habitId),
  'metric': DiagReason(plan.metricId),
  'kind': plan.kind,
  'weeks': plan.weekStarts.length,
};

/// [metricId]'s Health values by local day, several in a day averaged.
Map<DateTime, double> experimentOutcomes(
  List<DailyOutcome> values,
  String metricId,
) => series.OutcomeSeries.fromOutcomes(<series.DailyOutcome>[
  for (final DailyOutcome o in values)
    if (o.metricId == metricId)
      series.DailyOutcome(date: o.date, metricId: o.metricId, value: o.value),
]).days(metricId);

typedef ExperimentCard = ({ExperimentPlan plan, ExperimentResult result});

/// Each finished plan's result, newest first, from Health and the journal
/// as Insights reads them; null while either loads.
final experimentResultsProvider = Provider.autoDispose<List<ExperimentCard>?>((
  ref,
) {
  final List<ExperimentPlan> finished =
      ref.watch(experimentProvider).value?.finished ?? const <ExperimentPlan>[];
  if (finished.isEmpty) return const <ExperimentCard>[];
  final HealthState? health = ref.watch(healthStateProvider).value;
  if (health is! HealthReady) return null;
  final DateTime today = ref.watch(todayProvider);
  final List<ViceActivity>? journal = ref
      .watch(viceActivityRangeProvider(insightsRange(today)))
      .value;
  if (journal == null) return null;
  return experimentCards(finished, health: health.values, journal: journal);
});

/// Each of [finished] with its result from [health] and [journal].
List<ExperimentCard> experimentCards(
  List<ExperimentPlan> finished, {
  required List<DailyOutcome> health,
  required List<ViceActivity> journal,
}) => <ExperimentCard>[
  for (final ExperimentPlan plan in finished)
    (
      plan: plan,
      result: analyseExperiment(
        plan,
        outcomes: experimentOutcomes(health, plan.metricId),
        uses: <ExperimentUse>[
          for (final ViceActivity a in journal)
            if (a.viceID == plan.habitId &&
                a.measure > 0 &&
                !a.createdAt.toDate().isBefore(plan.start))
              (at: a.createdAt.toDate(), amount: a.measure.toDouble()),
        ],
      ),
    ),
];

/// [metricId]'s spread over the last 90 days, for the plan screen; null
/// while Health loads or with too few values.
final experimentSpreadProvider = Provider.autoDispose.family<double?, String>((
  ref,
  metricId,
) {
  final HealthState? health = ref.watch(healthStateProvider).value;
  if (health is! HealthReady) return null;
  return experimentSpread(
    experimentOutcomes(health.values, metricId),
    startOfDay(ref.watch(todayProvider)),
  );
});

/// [metricId]'s share of nights (or days) with a value in the window, for the
/// plan screen and the suggestion; null while Health loads.
final experimentCoverageProvider = Provider.autoDispose.family<double?, String>(
  (ref, metricId) {
    final HealthState? health = ref.watch(healthStateProvider).value;
    if (health is! HealthReady) return null;
    return experimentCoverage(
      experimentOutcomes(health.values, metricId),
      startOfDay(ref.watch(todayProvider)),
    );
  },
);

/// The journal Insights reads, as each habit's days, for working out a plan's
/// rule; null while it loads.
final experimentHabitsProvider = Provider.autoDispose<DailyHabitSeries?>((ref) {
  final DateTime today = ref.watch(todayProvider);
  final List<ViceActivity>? journal = ref
      .watch(viceActivityRangeProvider(insightsRange(today)))
      .value;
  if (journal == null) return null;
  return DailyHabitSeries.fromUses(habitUsesFrom(journal).toList());
});

/// The share of test days kept, from the plans finished
/// ([experimentAdherence]); the prior while they load.
final experimentAdherenceProvider = Provider.autoDispose<double>((ref) {
  final List<ExperimentCard>? cards = ref.watch(experimentResultsProvider);
  return experimentAdherence(<ExperimentResult>[
    for (final ExperimentCard c in cards ?? const <ExperimentCard>[]) c.result,
  ]);
});

/// What [finding]'s card offers: the plan that would test it from the
/// person's own days, its estimate shrunk for the report's selection, or the
/// first gate that stops one ([ExperimentBlock]); null while anything it
/// needs loads. [withRecovery]: the card shows it with its recovery.
ExperimentOffer? experimentCardOffer(
  WidgetRef ref,
  HabitFinding finding, {
  required bool withRecovery,
}) {
  final bool hasKey = ref.watch(experimentFileProvider) != null;
  final ExperimentStore? store = ref.watch(experimentProvider).value;
  if (experimentCardBlock(
        finding,
        withRecovery: withRecovery,
        hasKey: hasKey,
        running: store?.active != null,
      )
      case final ExperimentBlock block) {
    return (idea: null, block: block);
  }
  if (store == null) return null;
  final DailyHabitSeries? habits = ref.watch(experimentHabitsProvider);
  final InsightsResult? result = ref.watch(insightsProvider).value?.result;
  if (habits == null || result is! InsightsComputed) return null;
  return experimentOffer(
    finding,
    habits,
    today: ref.watch(todayProvider),
    cutoff: result.report.findingCutoff,
    floors: result.report.floors,
    adherence: ref.watch(experimentAdherenceProvider),
  );
}

/// What the top of Insights says about experiments: the most telling of the
/// plans the findings shown could be tested by ([experimentOffers],
/// [experimentOutlook]) not put off, or why there is none, with the counts;
/// null while anything loads.
final experimentOutlookProvider = Provider.autoDispose<ExperimentOutlook?>((
  ref,
) {
  final ExperimentStore? store = ref.watch(experimentProvider).value;
  if (store == null) return null;
  final InsightsView? view = ref.watch(insightsProvider).value;
  final InsightsResult? result = view?.result;
  final HealthState? health = view?.health;
  if (result is! InsightsComputed || health is! HealthReady) return null;
  final DailyHabitSeries? habits = ref.watch(experimentHabitsProvider);
  final List<Vice>? vices = ref.watch(viceListProvider).value;
  if (habits == null || vices == null) return null;
  // A legacy entry's habit that is gone, or one archived, is never
  // suggested.
  final Set<String> live = <String>{
    for (final Vice v in vices)
      if (!v.archived) v.id,
  };
  final DateTime today = startOfDay(ref.watch(todayProvider));
  final Map<String, Map<DateTime, double>> outcomes =
      <String, Map<DateTime, double>>{};
  Map<DateTime, double> of(String metricId) => outcomes.putIfAbsent(
    metricId,
    () => experimentOutcomes(health.values, metricId),
  );
  return experimentOutlook(
    experimentOffers(
      result.report,
      habits,
      today: today,
      live: live,
      adherence: ref.watch(experimentAdherenceProvider),
    ),
    hasKey: ref.watch(experimentFileProvider) != null,
    store: store,
    today: today,
    spreadOf: (String metricId) => experimentSpread(of(metricId), today),
    coverageOf: (String metricId) => experimentCoverage(of(metricId), today),
    floors: result.report.floors,
  );
});

/// The one experiment Insights suggests ([experimentOutlookProvider]); null
/// while one runs, the plan cannot be kept sealed, anything loads, or none
/// would settle enough.
final experimentSuggestionProvider =
    Provider.autoDispose<ExperimentSuggestion?>(
      (ref) => ref.watch(experimentOutlookProvider)?.suggestion,
    );
