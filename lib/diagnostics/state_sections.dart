// The "State only" sections of a debug bundle: no content, only names,
// counts, dates, switches and codes (docs/architecture/diagnostics.md).

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/crypto/e2ee_enabled.dart';
import 'package:tracker/crypto/key_service.dart';
import 'package:tracker/crypto/key_wiring.dart';
import 'package:tracker/crypto/plaintext_migration.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/diagnostics/diag_sections.dart';
import 'package:tracker/firebase_init.dart' show useFirebaseEmulators;
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/health_sync.dart';
import 'package:tracker/insights/report_codec.dart' show insightsViewFormat;
import 'package:tracker/journal_key/recovery_key_state.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/device_files_provider.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/turn.dart' show requestCaps;
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/watch_workouts.dart';

final List<DiagSection> stateSections = <DiagSection>[
  const DiagSection(id: 'build', collect: _build),
  const DiagSection(id: 'settings', collect: _settings),
  const DiagSection(id: 'collections', collect: _collections),
  const DiagSection(id: 'health', collect: diagHealth),
  const DiagSection(id: 'sealing', collect: _sealing),
  const DiagSection(id: 'watch', collect: diagWatch),
  const DiagSection(id: 'scheduler', collect: diagScheduler),
  const DiagSection(id: 'experiment', collect: _experiment),
  const DiagSection(id: 'events', collect: _events),
];

String? _day(DateTime? d) => d == null
    ? null
    : '${d.year.toString().padLeft(4, '0')}-'
          '${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}';

String? _utc(DateTime? d) => d?.toUtc().toIso8601String();

Future<Object?> _build(DiagContext c) async => <String, Object?>{
  'mode': kReleaseMode
      ? 'release'
      : kProfileMode
      ? 'profile'
      : 'debug',
  'emulators': useFirebaseEmulators,
  'dart': kIsWeb ? null : Platform.version.split(' ').first,
  'run': diag.run,
  'caps': requestCaps,
  'formats': <String, Object?>{
    'coachState': coachStateVersion,
    'healthReadTypes': healthReadTypesVersion,
    'insightsView': insightsViewFormat,
    'diagLog': DiagLog.fileVersion,
  },
};

/// Preference strings that are a choice's name or a date, never words.
const Set<String> _plainStringPrefs = <String>{
  'appearance',
  'theme',
  'reduceMotion',
  'checkIns.drawnThrough',
};

/// [prefs] by key, uids in keys replaced: booleans and numbers as they are,
/// strings only from [_plainStringPrefs], else their length.
Map<String, Object?> diagPrefs(Map<String, Object?> prefs, String? uid) {
  final List<String> keys = prefs.keys.toList()..sort();
  return <String, Object?>{
    for (final String key in keys)
      (uid == null || uid.isEmpty
          ? key
          : key.replaceAll(uid, '<uid>')): switch (prefs[key]) {
        final bool b => b,
        final num n => n,
        final String s when _plainStringPrefs.contains(key) => s,
        final String s => 'text(${s.length})',
        final List<Object?> l => 'list(${l.length})',
        _ => 'other',
      },
  };
}

/// Every shared_preferences key on the device as [diagPrefs] gives it.
Future<Map<String, Object?>> diagDevicePrefs(DiagContext c) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  return diagPrefs(<String, Object?>{
    for (final String k in prefs.getKeys()) k: prefs.get(k),
  }, c.read(insightsUidProvider));
}

Future<Object?> _settings(DiagContext c) async {
  final TrainingProfile? p = await c.value<TrainingProfile?>(
    trainingProfileProvider,
  );
  final CoachState? s = await c.value<CoachState?>(coachStateProvider);
  return <String, Object?>{
    'device': await diagDevicePrefs(c),
    'training': p == null
        ? null
        : <String, Object?>{
            'startWeek': p.startWeek,
            'startedOn': _day(p.startedOn),
            'weekSetAt': _utc(p.weekSetAt),
            'trainAtMinute': p.trainAtMinute,
            'weekdays': p.weekdays.toList()..sort(),
            'equipment': <String>[for (final Equipment e in p.equipment) e.name]
              ..sort(),
            'cardio': p.cardio.name,
            'notify': p.notify,
            'coachSeesHealth': p.coachSeesHealth,
            'coachHealthSeen': p.coachHealthSeen,
            'liftsInPounds': p.liftsInPounds,
            'householdShares': p.householdShares.length,
            'householdShareSeen': p.householdShareSeen,
          },
    'coach': s == null
        ? null
        : <String, Object?>{
            'version': s.version,
            'rev': s.rev,
            'runsPlan': s.runsPlan,
            'seesHabits': s.seesHabits,
            'habitsWords': s.habitsWords,
            'seesCalendar': s.seesCalendar,
            'weeks': s.weeks.length,
            'memory': s.memory.length,
            'ledger': s.ledger.length,
            'meals': s.meals.length,
            'checkIns': s.checkIns.length,
            'undos': s.undos.length,
            'closedThrough': _day(s.closedThrough),
            'lastContactAt': _utc(s.lastContactAt),
            'takenOverAt': _utc(s.takenOverAt),
          },
  };
}

Future<Object?> _collections(DiagContext c) async {
  final Map<String, CollectionCensus> census = await c
      .read(accountProvider)
      .census();
  return <String, Object?>{
    for (final MapEntry<String, CollectionCensus> e in census.entries)
      e.key: <String, Object?>{
        'server': e.value.server,
        'cached': e.value.cached,
        'first': _day(e.value.first),
        'last': _day(e.value.last),
      },
  };
}

/// HealthKit's sync state as ios/Runner/HealthDays.swift keeps it
/// (`SyncState`): which types have anchors and how many days each metric
/// has waiting. It holds no value.
Map<String, Object?> diagHealthSync(Object? json) {
  if (json is! Map) return <String, Object?>{'present': false};
  final Object? days = json['days'];
  final Object? whole = json['whole'];
  final Object? anchors = json['anchors'];
  return <String, Object?>{
    'present': true,
    'generation': json['generation'],
    'metrics': json['metrics'],
    'anchored': anchors is Map ? (anchors.keys.toList()..sort()) : null,
    'whole': whole is Map ? (whole.keys.toList()..sort()) : null,
    'waitingDays': days is Map
        ? <String, Object?>{
            for (final MapEntry<Object?, Object?> e in days.entries)
              '${e.key}': e.value is Map ? (e.value! as Map).length : null,
          }
        : null,
  };
}

/// The Health daily store's shape: per metric how many days hold a value,
/// and the first and last; never a value.
Map<String, Object?> diagHealthStore(HealthDailyStore? store) {
  if (store == null) return <String, Object?>{'present': false};
  return <String, Object?>{
    'present': true,
    'through': _day(store.through),
    'built': _day(store.built),
    'metrics': <String, Object?>{
      for (final String id in store.metrics.toList()..sort())
        id: () {
          final List<DateTime> days =
              (store.values[id]?.keys.toList() ?? <DateTime>[])..sort();
          return <String, Object?>{
            'days': days.length,
            'first': _day(days.firstOrNull),
            'last': _day(days.lastOrNull),
          };
        }(),
    },
  };
}

/// The `health` section, which the console's `health coverage` shows too.
Future<Map<String, Object?>> diagHealth(DiagContext c) async {
  Object? sync;
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    try {
      final File file = File(
        '${(await getApplicationCacheDirectory()).path}/health-sync.json',
      );
      sync = await file.exists()
          ? diagHealthSync(jsonDecode(await file.readAsString()))
          : <String, Object?>{'present': false};
    } catch (e) {
      sync = <String, Object?>{diagSectionError: e.runtimeType.toString()};
    }
  }
  HealthDailyStore? store;
  bool unreadable = false;
  try {
    final String? text = await c.read(healthStoreFileProvider).read();
    store = text == null ? null : HealthDailyStore.decode(text);
    unreadable = text != null && store == null;
  } catch (_) {
    unreadable = true;
  }
  return <String, Object?>{
    'readTypesVersion': healthReadTypesVersion,
    'sync': sync,
    'store': unreadable
        ? <String, Object?>{'present': true, 'unreadable': true}
        : diagHealthStore(store),
  };
}

String _keyState(JournalKeyState? s) => switch (s) {
  null => 'loading',
  KeyReady() => 'ready',
  KeyNeedsRecovery() => 'needsRecovery',
  KeyUnknown() => 'unknown',
};

Future<List<String>?> _fileNames(SealedFiles? files) async {
  if (files == null) return null;
  final List<String> names = await files.names();
  // A span file's name is random; only how many there are says anything.
  final int samples = names
      .where((String n) => n.startsWith('samples-'))
      .length;
  return <String>[
    for (final String n in names)
      if (!n.startsWith('samples-')) n,
    if (samples > 0) 'samples-* ($samples)',
  ]..sort();
}

Future<Object?> _sealing(DiagContext c) async {
  final JournalKeyState? key = c.read(journalKeyProvider).value;
  final RecoveryKeyStatus? recovery = c.read(recoveryKeyStatusProvider);
  final MigrationStatus migration = c.read(plaintextMigrationProvider);
  final HouseholdState? household = c.read(householdProvider).value;
  return <String, Object?>{
    'e2ee': c.read(e2eeEnabledProvider),
    'sealer': c.read(sealerProvider) != null,
    'key': <String, Object?>{
      'state': _keyState(key),
      'checkedWithServer': key is KeyReady ? key.record != null : null,
      'otherKeyHere': key is KeyNeedsRecovery ? key.otherKeyHere : null,
      'pending': c.read(journalKeyPendingProvider),
      'awaitingSync': c.read(journalKeyAwaitingSyncProvider),
      'needsRecoveryKey': c.read(journalNeedsRecoveryKeyProvider),
    },
    'recoveryKey': recovery == null
        ? null
        : <String, Object?>{
            'saved': recovery.saved,
            'cardDismissed': recovery.cardDismissed,
            'location': recovery.location?.name,
            'syncRefused': recovery.syncRefused,
            'syncRefusalStatus': recovery.syncRefusalStatus,
          },
    'migration': <String, Object?>{
      'phase': migration.phase.name,
      'sealed': migration.sealed,
    },
    'household': switch (household) {
      null => 'loading',
      NoHousehold() => <String, Object?>{'state': 'none'},
      HouseholdLocked(:final String why) => <String, Object?>{
        'state': 'locked',
        'why': why,
      },
      final HouseholdOpen h => <String, Object?>{
        'state': 'open',
        'members': h.members.length,
        'needsMove': h.needsMove,
        'moving': h.movingFrom != null,
      },
    },
    'deviceFiles': <String, Object?>{
      'caches': await _fileNames(c.read(sealedFilesProvider)),
      'kept': await _fileNames(c.read(keptSealedFilesProvider)),
    },
  };
}

/// The `watch` section, also the console's `watch_link` table.
Future<Map<String, Object?>> diagWatch(DiagContext c) async {
  final LiveWorkout? live = c.read(liveWorkoutProvider);
  if (live == null) return <String, Object?>{'supported': false};
  return <String, Object?>{
    'supported': true,
    'availability': (await live.availability()).name,
    'healthAccess': switch (await live.accessAnswer()) {
      true => 'allowed',
      false => 'refused',
      null => 'unknown',
    },
    'state': live.state.name,
    'linked': live.linked,
    'session': live.sessionId != null,
    'startedOnWatch': live.startedOnWatch,
    'startedAt': _utc(live.startedAt),
    'samples': live.samples.length,
    'startProblem': live.startProblem?.name,
    'summary': live.summary == null
        ? null
        : <String, Object?>{
            'saved': live.summary!.saved,
            'seconds': live.summary!.length.inSeconds,
          },
  };
}

/// The `scheduler` section, also the console's `scheduler` table.
Future<Map<String, Object?>> diagScheduler(DiagContext c) async {
  final WatchWorkouts? workouts = c.read(watchWorkoutsProvider);
  if (workouts == null) return <String, Object?>{'supported': false};
  final TrainWatchState s = c.read(trainWatchProvider);
  final WatchSchedule? last = s.schedule;
  return <String, Object?>{
    'supported': true,
    'available': s.available,
    'asked': s.asked,
    'allowed': s.allowed,
    'completedLately': s.completed.length,
    'last': last == null
        ? null
        : <String, Object?>{
            'outcome': last.outcome.name,
            'sent': last.sent,
            'built': last.built,
            'wanted': last.wanted,
            'held': last.held,
          },
  };
}

Future<Object?> _experiment(DiagContext c) async {
  final ExperimentStore? store = await c.value(experimentProvider);
  if (store == null) return <String, Object?>{'loaded': false};
  return <String, Object?>{
    'loaded': true,
    'kept': c.read(experimentFileProvider) != null,
    // The finding it tests is an Insights result: not State only's.
    'active': store.active?.toJson()?..remove('finding'),
    'finished': store.finished.length,
    'putOff': store.dismissed.length,
  };
}

Future<Object?> _events(DiagContext c) async => diag.toJson();
