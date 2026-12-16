import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/chapters/chapters_data.dart';
import 'package:tracker/chapters/chapters_math.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';

/// The journal as weekly series, from the reads the year look-back makes:
/// the whole-journal read Insights holds (the same key, so no second read),
/// every session log and every weigh-in. Training or weigh-ins that fail to
/// load are left out; the journal or the habits failing is an error.
final weeklyHistoryProvider = Provider.autoDispose<AsyncValue<WeeklyHistory?>>((
  ref,
) {
  final DateTime today = ref.watch(todayProvider);
  final AsyncValue<List<ViceActivity>> journal = ref.watch(
    viceActivityRangeProvider(insightsRange(today)),
  );
  final AsyncValue<List<Vice>> vices = ref.watch(viceListProvider);
  final AsyncValue<List<SessionLog>> sessions = ref.watch(
    everySessionLogProvider,
  );
  final AsyncValue<List<LoggedWeighIn>> weighIns = ref.watch(weighInsProvider);
  for (final AsyncValue<Object?> core in <AsyncValue<Object?>>[
    journal,
    vices,
  ]) {
    if (core case AsyncError(
      :final Object error,
      :final StackTrace stackTrace,
    )) {
      return AsyncError<WeeklyHistory?>(error, stackTrace);
    }
  }
  if (!journal.hasValue ||
      !vices.hasValue ||
      sessions.isLoading && !sessions.hasValue ||
      weighIns.isLoading && !weighIns.hasValue) {
    return const AsyncLoading<WeeklyHistory?>();
  }
  return AsyncData<WeeklyHistory?>(
    weeklyHistory(
      today: today,
      vices: vices.requireValue,
      journal: journal.requireValue,
      sessions: sessions.value ?? const <SessionLog>[],
      weighIns: weighIns.value ?? const <LoggedWeighIn>[],
    ),
  );
});

typedef Segmenter = Future<Segmentation> Function(List<List<double?>> series);

Segmentation _segment(List<List<double?>> series) => segmentWeeks(series);

/// Runs the segmenter off the UI isolate; its 200 resamples of a long
/// journal take long enough to drop frames.
final segmenterProvider = Provider<Segmenter>(
  (ref) =>
      (List<List<double?>> series) => compute(_segment, series),
);

final _segmentationProvider = FutureProvider.autoDispose
    .family<Segmentation, WeeklyHistory>(
      (ref, WeeklyHistory h) => ref.watch(segmenterProvider)(h.matrix),
    );

/// The chapters, oldest first: null with nothing logged; a history with
/// fewer than [chaptersFloorWeeks] weeks comes back unsplit.
final chaptersProvider = Provider.autoDispose<AsyncValue<ChapterHistory?>>((
  ref,
) {
  switch (ref.watch(weeklyHistoryProvider)) {
    case AsyncError(:final Object error, :final StackTrace stackTrace):
      return AsyncError<ChapterHistory?>(error, stackTrace);
    case AsyncData(value: null):
      return const AsyncData<ChapterHistory?>(null);
    case AsyncData(value: final WeeklyHistory h)
        when h.weeks < chaptersFloorWeeks:
      return AsyncData<ChapterHistory?>(
        chaptersFrom(
          h,
          const Segmentation(
            starts: <int>[0],
            boundaries: <Boundary>[],
            centres: <double>[],
            scales: <double>[],
          ),
        ),
      );
    case AsyncData(value: final WeeklyHistory h):
      return switch (ref.watch(_segmentationProvider(h))) {
        AsyncData(value: final Segmentation s) => AsyncData<ChapterHistory?>(
          chaptersFrom(h, s),
        ),
        AsyncError(:final Object error, :final StackTrace stackTrace) =>
          AsyncError<ChapterHistory?>(error, stackTrace),
        _ => const AsyncLoading<ChapterHistory?>(),
      };
    default:
      return const AsyncLoading<ChapterHistory?>();
  }
});

/// Where chapter names are kept: journal content, so sealed.
abstract interface class ChapterNameStore {
  Future<Map<DateTime, String>> load();
  Future<void> save(Map<DateTime, String> names);
}

/// One sealed device file under Application Support, which iOS never
/// empties: a name the person typed must not vanish with the caches.
class SealedChapterNames implements ChapterNameStore {
  SealedChapterNames(this._files);

  static const String name = 'chapter-names';

  final SealedFiles _files;

  @override
  Future<Map<DateTime, String>> load() async {
    final Uint8List? bytes = await _files.read(name);
    if (bytes == null) return <DateTime, String>{};
    try {
      final Object? json = jsonDecode(utf8.decode(bytes));
      if (json is! Map<String, Object?>) return <DateTime, String>{};
      return <DateTime, String>{
        for (final MapEntry<String, Object?>(:String key, :Object? value)
            in json.entries)
          if ((DateTime.tryParse(key), value) case (
            final DateTime at,
            final String text,
          ))
            startOfDay(at): text,
      };
    } on FormatException {
      return <DateTime, String>{};
    }
  }

  @override
  Future<void> save(Map<DateTime, String> names) => _files.write(
    name,
    utf8.encode(
      jsonEncode(<String, String>{
        for (final MapEntry<DateTime, String>(:DateTime key, :String value)
            in names.entries)
          _day(key): value,
      }),
    ),
  );

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

/// Null while no journal key is loaded: names can be neither read nor kept.
final chapterNameStoreProvider = Provider<ChapterNameStore?>((ref) {
  final SealedFiles? files = ref.watch(keptSealedFilesProvider);
  return files == null ? null : SealedChapterNames(files);
});

/// Saved names by the first week of the chapter they were given to.
final chapterNamesProvider =
    AsyncNotifierProvider<ChapterNames, Map<DateTime, String>>(
      ChapterNames.new,
    );

class ChapterNames extends AsyncNotifier<Map<DateTime, String>> {
  ChapterNameStore? _store;

  @override
  Future<Map<DateTime, String>> build() async {
    final ChapterNameStore? store = _store = ref.watch(
      chapterNameStoreProvider,
    );
    if (store == null) return <DateTime, String>{};
    return store.load();
  }

  /// Names the chapter beginning [start], replacing any name within
  /// [nameReachDays] of it; an empty [text] removes it. Shown at once, then
  /// kept; throws when it could not be kept.
  Future<void> rename(DateTime start, String text) async {
    final ChapterNameStore? store = _store;
    if (store == null) return;
    final Map<DateTime, String> next = <DateTime, String>{
      for (final MapEntry<DateTime, String> e
          in (state.value ?? const <DateTime, String>{}).entries)
        if (daysBetween(e.key, start).abs() > nameReachDays) e.key: e.value,
      if (text.trim().isNotEmpty) startOfDay(start): text.trim(),
    };
    state = AsyncData<Map<DateTime, String>>(next);
    try {
      await store.save(next);
    } catch (e, stack) {
      reportError(e, stack, context: 'while keeping a chapter name');
      rethrow;
    }
  }
}
