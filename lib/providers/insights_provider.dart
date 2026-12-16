import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show BuildContext;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/insights/daily_series.dart' show HabitUse;
import 'package:tracker/insights/day_tags.dart';
import 'package:tracker/insights/daylight.dart';
import 'package:tracker/insights/from_journal.dart';
import 'package:tracker/insights/health_sample_cache.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/health_sync.dart';
import 'package:tracker/insights/hours_after.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/insights_timing.dart';
import 'package:tracker/insights/last_report_file.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/training_outcomes.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/check_in_provider.dart';
import 'package:tracker/providers/day_note_provider.dart';
import 'package:tracker/providers/daylight_provider.dart';
import 'package:tracker/providers/places_provider.dart';
import 'package:tracker/providers/reminders_provider.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/providers/insights_streams_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/model.dart' show SessionLog;

// Health values stay on the device: ReportProviderErrors sends every provider
// failure to Crashlytics, so nothing below that reads or derives from Health
// may fail. Each returns its failure as a value instead.

final healthSourceProvider = Provider<HealthSource>(
  (ref) => ChannelHealthSource(),
);

// Read at each use, so a key loading mid-read costs no second full read.
final healthStoreFileProvider = Provider<HealthStoreFile>(
  (ref) => SealedHealthStoreFile(() => ref.read(sealedFilesProvider)),
);

/// Whether this device has shown the Health sheet from Insights. Kept on the
/// device only; HealthKit itself never says what was allowed.
final healthConnectedProvider = FutureProvider<bool>((ref) async {
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return prefs.getBool(healthConnectedKey) ?? false;
  } catch (_) {
    return false;
  }
});

const String healthConnectedKey = 'healthConnected';

/// Which set of read types the sheet last showed, so a later set can be asked
/// for. Raise with each change to readTypes in ios/Runner/HealthChannel.swift.
/// Absent for anyone who connected before it was kept.
const int healthReadTypesVersion = 9;

const String healthAskedVersionKey = 'healthAskedVersion';

/// Whether Health was connected before the app read a type it reads now, so
/// the sheet would ask for the new ones. Never shows the sheet itself.
/// The version this device last asked for decides: a set already asked for is
/// never asked for again, whatever HealthKit says, since HealthKit keeps
/// answering that it should ask while any type stays undetermined. HealthKit
/// can only say no more is needed. Workouts alone are asked again while
/// HealthKit says they were never put to the person: the sheet then
/// determines them, so it shows once.
final healthAskAgainProvider = FutureProvider.autoDispose<bool>((ref) async {
  if (defaultTargetPlatform == TargetPlatform.macOS) return false;
  final HealthSource source = ref.watch(healthSourceProvider);
  if (!await ref.watch(healthConnectedProvider.future)) return false;
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if ((prefs.getInt(healthAskedVersionKey) ?? 1) >= healthReadTypesVersion) {
      return await source.workoutReadStatus() ==
          HealthRequestStatus.shouldRequest;
    }
  } catch (_) {
    return false;
  }
  HealthRequestStatus status;
  try {
    status = await source.requestStatus();
  } catch (_) {
    status = HealthRequestStatus.unknown;
  }
  switch (status) {
    case HealthRequestStatus.shouldRequest:
      return true;
    case HealthRequestStatus.unnecessary:
      return false;
    case HealthRequestStatus.unknown:
      try {
        return await source.isAvailable();
      } catch (_) {
        return false;
      }
  }
});

bool _askedHealthAgain = false;

/// Shows the Health sheet once a run, from the page building [ref], when
/// Health is connected but a type the app reads now was never asked for;
/// never while [notNow] says so (a session under way). Call from build.
void askHealthAgainOnce(
  WidgetRef ref,
  BuildContext context, {
  bool Function()? notNow,
}) {
  ref.listen<AsyncValue<bool>>(healthAskAgainProvider, (_, next) {
    if (next.value != true || _askedHealthAgain) return;
    if (notNow?.call() ?? false) return;
    _askedHealthAgain = true;
    unawaited(connectHealth(ProviderScope.containerOf(context, listen: false)));
  });
}

/// Shows the Health sheet. False when it could not be shown. Takes the
/// container rather than a page's ref, which may be disposed by the time the
/// sheet closes (a sign-out pops every page).
Future<bool> connectHealth(ProviderContainer container) async {
  final bool shown;
  try {
    shown = await container.read(healthSourceProvider).requestAuthorization();
  } on PlatformException {
    return false;
  }
  if (!shown) return false;
  try {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.setBool(healthConnectedKey, true);
    await prefs.setInt(healthAskedVersionKey, healthReadTypesVersion);
  } catch (_) {
    // Asked again next launch.
  }
  container.invalidate(healthConnectedProvider);
  // A read refused before the sheet was answered is kept as no samples.
  container.read(insightsSessionProvider)?.samples.clear();
  unawaited(container.read(healthSampleCacheProvider)?.clear());
  container.invalidate(_samplesProvider);
  return true;
}

sealed class HealthState {
  const HealthState();
}

/// macOS: Health lives on the iPhone.
final class HealthOnIPhone extends HealthState {
  const HealthOnIPhone();
}

final class HealthUnsupported extends HealthState {
  const HealthUnsupported();
}

final class HealthNotConnected extends HealthState {
  const HealthNotConnected();
}

/// HealthKit refuses reads while the device is locked.
final class HealthLocked extends HealthState {
  const HealthLocked();
}

final class HealthFailed extends HealthState {
  const HealthFailed();
}

/// Empty when Health has nothing for the range, which is no data, not zero.
final class HealthReady extends HealthState {
  const HealthReady(this.values);

  final List<DailyOutcome> values;
}

// sleepingHeartRate's query holds up the whole read and its cost on a year
// of nights is unmeasured: measure it on a device before reading it here.
// vo2Max, bodyMass and bodyFatPercentage are Train's alone, height Train's
// intake's (docs/architecture/training.md).
final Set<HealthMetric> _engineMetrics = {
  for (final m in HealthMetric.values)
    if (m != HealthMetric.sleepingHeartRate &&
        m != HealthMetric.vo2Max &&
        m != HealthMetric.bodyMass &&
        m != HealthMetric.bodyFatPercentage &&
        m != HealthMetric.height)
      m,
};

final healthStateProvider = FutureProvider.autoDispose<HealthState>((
  ref,
) async {
  if (defaultTargetPlatform == TargetPlatform.macOS) {
    return const HealthOnIPhone();
  }
  final DateTime today = ref.watch(todayProvider);
  final ({DateTime start, DateTime end}) range = insightsRange(today);
  final HealthSource source = ref.watch(healthSourceProvider);
  final HealthStoreFile file = ref.watch(healthStoreFileProvider);
  final bool connected = await ref.watch(healthConnectedProvider.future);
  try {
    if (!await source.isAvailable()) return const HealthUnsupported();
    if (!connected) return const HealthNotConnected();
    return switch (await timedInsightsStage(
      'Health daily sync',
      () => syncHealthDaily(
        source: source,
        file: file,
        metrics: _engineMetrics,
        range: range,
        today: today,
        // Left before the read finished: the value would be thrown away.
        alive: () => ref.mounted,
      ),
    )) {
      null => const HealthFailed(),
      HealthUnavailable() => const HealthUnsupported(),
      HealthValues(:final List<DailyOutcome> values) => HealthReady(values),
    };
  } on PlatformException catch (e) {
    return switch (e.code) {
      healthDatabaseInaccessible => const HealthLocked(),
      healthNotDetermined => const HealthNotConnected(),
      _ => const HealthFailed(),
    };
  } catch (_) {
    return const HealthFailed();
  }
});

typedef _SamplesKey = ({
  List<ViceActivity> activities,
  DateTime today,
  InsightsSession? session,
});

/// How long the hours-after read may take before it is left out.
const Duration hoursAfterReadTimeout = Duration(seconds: 60);

/// The Health samples around the journal's uses that [hoursAfter] needs, by
/// [HealthSampleMetric.id]: the time in bed over the past year in one read,
/// steps over each night near a use that it does not hold (under
/// [wakingStepsKey]), then one span a day per measure, in pages, the
/// measures side by side.
/// A span ending before yesterday is read once per session, and kept sealed
/// on the device between launches: the Watch may still add to yesterday's.
/// Empty when any read fails or [hoursAfterReadTimeout] passes, which leaves
/// the hours-after comparisons out rather than the page: someone who
/// connected Health before heart rate was read gets `not-determined` here,
/// and the Health card already offers the sheet again.
final _samplesProvider = FutureProvider.autoDispose
    .family<Map<String, List<HealthSample>>, _SamplesKey>((ref, key) async {
      const Map<String, List<HealthSample>> none =
          <String, List<HealthSample>>{};
      final HealthSource source = ref.read(healthSourceProvider);
      final InsightsSession? session = key.session;
      final HealthSampleCache? disk = switch (ref.read(
        healthSampleCacheProvider,
      )) {
        final HealthSampleCache cache when cache.uid == session?.uid => cache,
        _ => null,
      };
      final Map<SampleSpanKey, List<HealthSample>> settledSpans =
          <SampleSpanKey, List<HealthSample>>{};
      final DateTime settled = addDays(startOfDay(key.today), -1);
      int spansRead = 0;
      int spansKept = 0;
      Future<List<HealthSample>?> read(
        HealthSampleMetric metric,
        List<({DateTime start, DateTime end})> spans,
      ) async {
        final List<HealthSample> got = <HealthSample>[];
        for (final ({DateTime start, DateTime end}) span in spans) {
          final SampleSpanKey kept = (
            metric: metric.id,
            start: span.start,
            end: span.end,
          );
          final bool keep = session != null && !span.end.isAfter(settled);
          if (keep) {
            if (session.samples[kept] case final List<HealthSample> known) {
              settledSpans[kept] = known;
              spansKept++;
              got.addAll(known);
              continue;
            }
          }
          final List<HealthSample> spanSamples = <HealthSample>[];
          spansRead++;
          await for (final HealthSampleRead page in healthSamplePages(
            source,
            metric,
            span.start,
            span.end,
          )) {
            if (!ref.mounted) return null;
            switch (page) {
              case HealthUnavailable():
                return null;
              case HealthSamples(:final List<HealthSample> samples):
                spanSamples.addAll(samples);
            }
          }
          if (keep) {
            session.samples[kept] = spanSamples;
            settledSpans[kept] = spanSamples;
          }
          got.addAll(spanSamples);
        }
        return got;
      }

      Future<Map<String, List<HealthSample>>> readAll() async {
        if (disk != null) await session!.loadSamples(disk);
        if (!ref.mounted) return none;
        final List<HealthSample>? bed = await read(HealthSampleMetric.bed, [
          (start: insightsBedFrom(key.today), end: startOfDay(key.today)),
        ]);
        if (bed == null || !ref.mounted) return none;
        final List<HabitUse> uses = habitUsesFrom(key.activities).toList();
        final List<({DateTime start, DateTime end})> nights =
            insightsWakingReads(uses, key.today, bed: bed);
        final List<HealthSample>? wakingSteps = nights.isEmpty
            ? const <HealthSample>[]
            : await read(HealthSampleMetric.stepCount, nights);
        if (wakingSteps == null || !ref.mounted) return none;
        final HoursAfterPlan plan = insightsHoursAfterPlan(
          uses,
          key.today,
          bed: bed,
          wakingSteps: wakingSteps,
        );
        if (plan.reads.isEmpty) return none;
        final List<List<HealthSample>?> got = await Future.wait([
          for (final HealthSampleMetric m in insightsSampleMetrics)
            read(m, plan.reads),
        ]);
        if (got.contains(null)) return none;
        if (disk != null) unawaited(disk.keepOnly(settledSpans));
        return <String, List<HealthSample>>{
          HealthSampleMetric.bed.id: bed,
          wakingStepsKey: wakingSteps,
          for (int i = 0; i < insightsSampleMetrics.length; i++)
            insightsSampleMetrics[i].id: got[i]!,
        };
      }

      try {
        return await timedInsightsStage(
          'hours-after samples',
          () => readAll().timeout(hoursAfterReadTimeout),
        );
      } catch (_) {
        return none;
      } finally {
        insightsTimingLog(
          'Insights hours-after spans: $spansRead read, $spansKept kept',
        );
      }
    });

typedef InsightsRunner = Future<InsightsReport> Function(InsightsInput input);

/// Where the engine runs: another isolate, since its cost grows with the
/// square of the habit count. Tests run it in place.
final insightsRunnerProvider = Provider<InsightsRunner>(
  (ref) => _inAnotherIsolate,
);

// Top level, so the closure sent to the isolate holds the input alone.
Future<InsightsReport> _inAnotherIsolate(InsightsInput input) =>
    Isolate.run(() => computeInsights(input));

sealed class InsightsResult {
  const InsightsResult();
}

final class InsightsComputed extends InsightsResult {
  const InsightsComputed(
    this.report, {
    this.firstDays = const <String, DateTime>{},
  });

  final InsightsReport report;

  /// Each habit's first day in the journal, by vice ID.
  final Map<String, DateTime> firstDays;
}

final class InsightsFailed extends InsightsResult {
  const InsightsFailed();
}

// Keyed on what the engine reads, so a re-read that changed nothing reuses
// the result. The archived habits are a string, since a Set is equal only to
// itself, so renaming a habit doesn't run the engine again.
// A Firestore document ID never holds a '/', so it parts the IDs.
const String engineArchivedSeparator = '/';

final _engineProvider = FutureProvider.autoDispose
    .family<InsightsResult, EngineInputs>((ref, key) async {
      try {
        final InsightsInput input = key.toInput();
        final InsightsRunner run = ref.read(insightsRunnerProvider);
        return InsightsComputed(
          await timedInsightsStage(
            key.samples.isEmpty ? 'engine, daily' : 'engine, with hours-after',
            () => run(input),
          ),
          firstDays: insightsFirstDays(key.activities),
        );
      } catch (_) {
        return const InsightsFailed();
      }
    });

/// What the Insights screen shows. Loading until Health has answered and, when
/// it has values, the journal too; a journal failure is an error. With no
/// Health values the report is null: there is nothing to compare against.
/// While the Mood switch is on, an iPhone with no Health values (not
/// connected, none to read, or none there) still gets a report, from the
/// journal's own streams ([insightsRunsOnJournalAlone]).
/// The daily report shows first; while [hoursPending] the hours-after read
/// is still going, and the report is computed again once it lands, so a
/// daily finding can then move into the many-comparisons correction's
/// "could be chance". While [updating], the view is the one this session
/// last showed, or at a cold open the one the last launch kept sealed, kept
/// up while every read is made again.
typedef InsightsView = ({
  HealthState health,
  InsightsResult? result,
  bool hoursPending,
  bool updating,
});

/// Puts the view the last launch kept into [session] while it has none yet,
/// so a view computed meanwhile is never replaced. Never fails.
final _savedViewProvider = FutureProvider.autoDispose
    .family<void, InsightsSession>((ref, session) async {
      final LastReportFile? file = ref.watch(lastReportFileProvider);
      if (file == null || file.uid != session.uid) return;
      final InsightsView? saved = await file.load();
      if (saved != null) session.lastView ??= saved;
    });

/// Train's logged sessions as [trainingOutcomes], from those already read;
/// never waited for, so a slow read leaves them out of this run alone.
final insightsTrainingProvider = Provider.autoDispose<List<DailyOutcome>>((
  ref,
) {
  final String? uid = ref.watch(insightsUidProvider);
  if (uid == null) return const <DailyOutcome>[];
  final DateTime since = addDays(ref.watch(todayProvider), -sessionLogDays);
  final List<SessionLog>? logs = ref
      .watch(sessionLogsForUserProvider((uid: uid, since: since)))
      .value;
  return logs == null ? const <DailyOutcome>[] : trainingOutcomes(logs);
});

/// Whether Insights runs with no Health values in [state]: only while the
/// Mood switch is on ([mood]), and only where Health has settled on having
/// none. A locked phone or a failed read passes; the Mac stays as it is.
bool insightsRunsOnJournalAlone(HealthState state, {required bool mood}) =>
    mood &&
    switch (state) {
      HealthNotConnected() || HealthUnsupported() => true,
      HealthReady(:final List<DailyOutcome> values) => values.isEmpty,
      HealthOnIPhone() || HealthLocked() || HealthFailed() => false,
    };

final insightsProvider = Provider.autoDispose<AsyncValue<InsightsView>>((ref) {
  final InsightsSession? session = ref.watch(insightsSessionProvider);
  if (session != null && session.lastView == null) {
    ref.watch(_savedViewProvider(session));
  }
  AsyncValue<InsightsView> waiting() => switch (session?.lastView) {
    final InsightsView last => AsyncData<InsightsView>((
      health: last.health,
      result: last.result,
      hoursPending: last.hoursPending,
      updating: true,
    )),
    null => const AsyncLoading<InsightsView>(),
  };
  AsyncValue<InsightsView> shown(InsightsView view) {
    session?.lastView = view;
    final InsightsView? saved = session?.savedView;
    // A report made without Health values is not kept: the file is the last
    // view with them.
    final bool withHealth = switch (view.health) {
      HealthReady(:final List<DailyOutcome> values) => values.isNotEmpty,
      _ => false,
    };
    if (session != null &&
        view.result is InsightsComputed &&
        withHealth &&
        !(identical(saved?.result, view.result) &&
            saved?.hoursPending == view.hoursPending)) {
      final LastReportFile? file = ref.read(lastReportFileProvider);
      if (file != null && file.uid == session.uid) {
        session.savedView = view;
        unawaited(file.save(view));
      }
    } else if (session != null &&
        (view.health is HealthNotConnected ||
            view.health is HealthUnsupported) &&
        saved?.health.runtimeType != view.health.runtimeType) {
      final LastReportFile? file = ref.read(lastReportFileProvider);
      if (file != null && file.uid == session.uid) {
        session.savedView = view;
        unawaited(file.clear());
      }
    }
    return AsyncData<InsightsView>(view);
  }

  final HealthState? state = ref.watch(healthStateProvider).value;
  if (state == null) return waiting();
  // The whole journal is read once per open, billed per document, so it is
  // read only when there is Health data to compare it with, or the Mood
  // switch gives it streams of its own to be compared with.
  final List<DailyOutcome>? values = switch (state) {
    HealthReady(:final List<DailyOutcome> values) when values.isNotEmpty =>
      values,
    _
        when insightsRunsOnJournalAlone(
          state,
          mood: ref.watch(moodPreviewProvider),
        ) =>
      const <DailyOutcome>[],
    _ => null,
  };
  if (values != null) {
    const Map<String, List<HealthSample>> none = <String, List<HealthSample>>{};
    final DateTime today = ref.watch(todayProvider);
    final AsyncValue<List<ViceActivity>> activities = ref.watch(
      viceActivityRangeProvider(insightsRange(today)),
    );
    if (activities case AsyncError(
      :final Object error,
      :final StackTrace stackTrace,
    )) {
      return AsyncError<InsightsView>(error, stackTrace);
    }
    final List<ViceActivity>? journal = activities.value;
    // The page says when the habits fail to load.
    final List<Vice>? vices = ref.watch(viceListProvider).value;
    if (journal == null || vices == null) return waiting();
    final String archived = ([
      for (final Vice v in vices)
        if (v.archived) v.id,
    ]..sort()).join(engineArchivedSeparator);
    // With no Health values there is no sample to read either.
    final Map<String, List<HealthSample>>? samples = values.isEmpty
        ? none
        : ref
              .watch(
                _samplesProvider((
                  activities: journal,
                  today: today,
                  session: session,
                )),
              )
              .value;
    // Waiting for the calendar spares a run of the engine without it; it
    // answers at once without access.
    final DateTime? firstDay = ref.watch(calendarSourceProvider) == null
        ? null
        : insightsFirstDay(insightsFirstDays(journal), (_) => true);
    final List<CalendarEvent>? events = firstDay == null
        ? noCalendarEvents
        : ref
              .watch(calendarEventsProvider((from: firstDay, today: today)))
              .value;
    // Likewise for Reminders, which answer at once without access. Every
    // source is watched before any is waited for, so their reads overlap
    // rather than each timing out after the last.
    final List<DailyOutcome>? reminders =
        ref.watch(remindersSourceProvider) == null
        ? noReminderOutcomes
        : ref.watch(reminderOutcomesProvider(today)).value;
    final PlacesState places = ref.watch(placesProvider);
    final AsyncValue<RoughLocation?> location = ref.watch(
      roughLocationProvider,
    );
    // Every note, read once like the journal; a failed read leaves the day
    // tags out rather than the page.
    final AsyncValue<List<DayNote>> notes = ref.watch(allDayNotesProvider);
    // Likewise every answered check-in.
    final AsyncValue<List<CheckInAnswer>> checkIns = ref.watch(
      allCheckInsProvider,
    );
    // Null, with nothing read, while the Mood switch is off.
    final AsyncValue<InsightStreams?> streams = ref.watch(
      insightStreamsProvider(journal),
    );
    if (events == null ||
        reminders == null ||
        !places.ready ||
        location.isLoading ||
        (notes.isLoading && !notes.hasValue) ||
        (checkIns.isLoading && !checkIns.hasValue) ||
        (streams.isLoading && !streams.hasValue)) {
      return waiting();
    }
    final List<DayTags> dayTags = dayTagsFrom(notes.value ?? const <DayNote>[]);
    InsightsResult? report(Map<String, List<HealthSample>> read) {
      final EngineInputs inputs = EngineInputs(
        activities: journal,
        health: values,
        samples: read,
        today: today,
        archived: archived,
        events: events,
        reminders: reminders,
        training: ref.watch(insightsTrainingProvider),
        stays: places.store.stays,
        location: location.value,
        dayTags: dayTags,
        checkIns: checkIns.value ?? const <CheckInAnswer>[],
        streams: streams.value,
      );
      if (session?.resultFor(inputs) case final InsightsResult kept) {
        insightsTimingLog('Insights engine: reused');
        return kept;
      }
      final InsightsResult? computed = ref.watch(_engineProvider(inputs)).value;
      // A failure is worked out again on the next open.
      if (computed is InsightsComputed) session?.keepResult(inputs, computed);
      return computed;
    }

    // The daily report stays up while the one with hours-after computes.
    final InsightsResult? full = samples == null ? null : report(samples);
    if (full == null) {
      // Ahead of a daily report, the full one this session already showed.
      if (session?.lastView case final InsightsView last
          when !last.hoursPending && last.result != null) {
        return waiting();
      }
    }
    final InsightsResult? daily = full ?? report(none);
    if (daily == null) return waiting();
    return shown((
      health: state,
      result: daily,
      hoursPending: full == null,
      updating: false,
    ));
  }
  return shown((
    health: state,
    result: null,
    hoursPending: false,
    updating: false,
  ));
});
