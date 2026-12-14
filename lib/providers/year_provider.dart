import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/year/year_data.dart';

/// [year]'s story, from reads the app already makes: the whole-journal read
/// Insights holds (the same key, so no second read), every session log and
/// every weigh-in. Training or weigh-ins that fail to load leave their card
/// out rather than the story; the journal or the habits failing is an error.
final yearSummaryProvider = Provider.autoDispose
    .family<AsyncValue<YearSummary?>, int>((ref, int year) {
      final DateTime today = ref.watch(todayProvider);
      final AsyncValue<List<ViceActivity>> journal = ref.watch(
        viceActivityRangeProvider(insightsRange(today)),
      );
      final AsyncValue<List<Vice>> vices = ref.watch(viceListProvider);
      final AsyncValue<List<SessionLog>> sessions = ref.watch(
        everySessionLogProvider,
      );
      final AsyncValue<List<LoggedWeighIn>> weighIns = ref.watch(
        weighInsProvider,
      );
      for (final AsyncValue<Object?> core in <AsyncValue<Object?>>[
        journal,
        vices,
      ]) {
        if (core case AsyncError(
          :final Object error,
          :final StackTrace stackTrace,
        )) {
          return AsyncError<YearSummary?>(error, stackTrace);
        }
      }
      if (!journal.hasValue ||
          !vices.hasValue ||
          sessions.isLoading && !sessions.hasValue ||
          weighIns.isLoading && !weighIns.hasValue) {
        return const AsyncLoading<YearSummary?>();
      }
      return AsyncData<YearSummary?>(
        buildYearSummary(
          year: year,
          today: today,
          vices: vices.requireValue,
          journal: journal.requireValue,
          sessions: sessions.value ?? const <SessionLog>[],
          weighIns: weighIns.value ?? const <LoggedWeighIn>[],
        ),
      );
    });
