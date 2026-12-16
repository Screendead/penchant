import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/call_it/calls.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/model.dart';

/// Finished weeks the starting call is drawn from.
const int callSuggestWeeks = 8;

/// The furthest back calls are scored.
const int callScoreWeeks = 26;

/// Where calls are kept.
abstract interface class CallStore {
  Future<List<WeekCall>> load();

  Future<void> save(List<WeekCall> calls);
}

class SealedCallStore implements CallStore {
  SealedCallStore(this._files);

  final SealedFiles _files;

  @override
  Future<List<WeekCall>> load() async =>
      readCalls(await _files.read(callsFile));

  @override
  Future<void> save(List<WeekCall> calls) =>
      _files.write(callsFile, writeCalls(calls));
}

/// Null while no journal key is loaded, when calls can be neither read nor
/// made.
final callStoreProvider = Provider<CallStore?>((ref) {
  final SealedFiles? files = ref.watch(keptSealedFilesProvider);
  return files == null ? null : SealedCallStore(files);
});

/// Every call on this device, oldest week first.
final callsProvider = AsyncNotifierProvider.autoDispose<Calls, List<WeekCall>>(
  Calls.new,
);

class Calls extends AsyncNotifier<List<WeekCall>> {
  CallStore? _store;

  @override
  Future<List<WeekCall>> build() async {
    final CallStore? store = _store = ref.watch(callStoreProvider);
    if (store == null) return const <WeekCall>[];
    return store.load();
  }

  /// Replaces the call for [call]'s week. Throws when it cannot be saved.
  Future<void> put(WeekCall call) async {
    final List<WeekCall> was = await future;
    final CallStore? store = _store;
    if (store == null) throw StateError('no journal key');
    final List<WeekCall> next = <WeekCall>[
      for (final WeekCall c in was)
        if (c.weekStart != call.weekStart) c,
      call,
    ]..sort((a, b) => a.weekStart.compareTo(b.weekStart));
    await store.save(next);
    state = AsyncData<List<WeekCall>>(next);
  }
}

/// Something a call can guess: a habit or the sessions done.
class CallSubject {
  const CallSubject({
    required this.id,
    required this.name,
    required this.label,
    this.mark,
  });

  final String id;
  final String name;

  /// Words an amount in its units: `3 drinks`.
  final String Function(num) label;

  /// Null for sessions, which take no habit colour.
  final HabitMark? mark;
}

/// What the call card and sheet read: the current week, what can be called
/// and the week totals scored against.
class CallHistory {
  const CallHistory({
    required this.week,
    required this.listed,
    required this.known,
    required this.totals,
  });

  /// The Monday starting this week.
  final DateTime week;

  /// What this week's call offers: unarchived habits oldest first, then
  /// sessions while a training profile exists.
  final List<CallSubject> listed;

  /// [listed] and archived habits, by id, for naming older calls.
  final Map<String, CallSubject> known;

  /// Per item, each week's total by its Monday, this week's so far.
  final Map<String, Map<DateTime, num>> totals;

  /// The [callSuggestWeeks] finished weeks before this one, oldest first,
  /// those known for [id].
  List<num> recent(String id) => <num>[
    for (int i = callSuggestWeeks; i >= 1; i--)
      if (totals[id]?[addDays(week, -7 * i)] case final num t) t,
  ];
}

String sessionsLabel(num n) =>
    '${formatCount(n)} ${pluralWord(n, one: 'session', other: 'sessions')}';

const String sessionsName = 'Training sessions';

/// Week totals counted as the weekly review counts them: each entry's
/// measure, by local Monday-to-Sunday weeks. Sessions are the plan's done
/// sessions, snacks aside, by the day they were planned for.
final callHistoryProvider = Provider.autoDispose<AsyncValue<CallHistory>>((
  ref,
) {
  final DateTime week = callWeekStart(ref.watch(todayProvider));
  final List<WeekCall>? calls = ref.watch(callsProvider).value;
  final AsyncValue<List<Vice>> vices = ref.watch(viceListProvider);
  if (vices case AsyncError(:final error, :final stackTrace)) {
    return AsyncError<CallHistory>(error, stackTrace);
  }
  final List<Vice>? all = vices.value;
  if (calls == null || all == null) return const AsyncLoading<CallHistory>();
  int back = callSuggestWeeks;
  for (final WeekCall c in calls) {
    back = max(back, (daysBetween(c.weekStart, week) / 7).ceil());
  }
  back = min(back, callScoreWeeks);
  final DateTime start = addDays(week, -7 * back);
  final AsyncValue<List<ViceActivity>> journal = ref.watch(
    viceActivityRangeProvider((start: start, end: addDays(week, 7))),
  );
  if (journal case AsyncError(:final error, :final stackTrace)) {
    return AsyncError<CallHistory>(error, stackTrace);
  }
  final AsyncValue<TrainingProfile?> profile = ref.watch(
    trainingProfileProvider,
  );
  final AsyncValue<List<SessionLog>> logs = ref.watch(sessionLogsProvider);
  final List<ViceActivity>? entries = journal.value;
  if (entries == null || profile.isLoading) {
    return const AsyncLoading<CallHistory>();
  }
  final bool training = profile.value != null;
  if (training && logs.isLoading) return const AsyncLoading<CallHistory>();

  DateTime weekOf(DateTime at) {
    final DateTime day = startOfDay(at);
    return addDays(day, DateTime.monday - day.weekday);
  }

  final Map<String, HabitMark> marks = habitMarks(all);
  final Map<String, Map<DateTime, num>> totals = <String, Map<DateTime, num>>{};
  for (final Vice v in all) {
    if (v.id == sessionsItem) continue;
    final DateTime from = weekOf(v.createdAt.toDate());
    totals[v.id] = <DateTime, num>{
      for (DateTime w = start; !w.isAfter(week); w = addDays(w, 7))
        if (!w.isBefore(from)) w: 0,
    };
  }
  for (final ViceActivity a in entries) {
    final Map<DateTime, num>? weeks = totals[a.viceID];
    if (weeks == null) continue;
    final DateTime w = weekOf(a.createdAt.toDate());
    weeks[w] = (weeks[w] ?? 0) + a.measure;
  }
  final List<SessionLog>? sessions = logs.value;
  if (sessions != null) {
    // Logs reach back [sessionLogDays]; a week starting earlier is partial.
    final DateTime from = addDays(
      weekOf(addDays(ref.watch(todayProvider), -sessionLogDays)),
      7,
    );
    final Map<DateTime, num> weeks = totals[sessionsItem] = <DateTime, num>{
      for (DateTime w = from; !w.isAfter(week); w = addDays(w, 7)) w: 0,
    };
    for (final SessionLog l in sessions) {
      if (l.isSnack || l.outcome != SessionOutcome.done) continue;
      final DateTime w = weekOf(l.plannedFor);
      if (weeks.containsKey(w)) weeks[w] = weeks[w]! + 1;
    }
  }
  CallSubject habit(Vice v) => CallSubject(
    id: v.id,
    name: v.name,
    label: v.units.label,
    mark: marks[v.id],
  );
  const CallSubject sessionsSubject = CallSubject(
    id: sessionsItem,
    name: sessionsName,
    label: sessionsLabel,
  );
  final List<CallSubject> listed = <CallSubject>[
    for (final Vice v in all)
      if (!v.archived && v.id != sessionsItem) habit(v),
    if (training) sessionsSubject,
  ];
  return AsyncData<CallHistory>(
    CallHistory(
      week: week,
      listed: listed,
      known: <String, CallSubject>{
        for (final Vice v in all)
          if (v.id != sessionsItem) v.id: habit(v),
        if (sessions != null) sessionsItem: sessionsSubject,
      },
      totals: totals,
    ),
  );
});
