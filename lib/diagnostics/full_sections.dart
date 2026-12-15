// The "Full" sections of a debug bundle: the person's own data, opened, so
// tools/debug-bundle/ can run the app's code on it on the Mac
// (docs/architecture/diagnostics.md). Each is read the way the app reads it:
// through Account and the sealer, the sealed device files and the providers.

import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/diag_sections.dart';
import 'package:tracker/diagnostics/diag_values.dart';
import 'package:tracker/diagnostics/insights_capture.dart';
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

/// Every Full section's id starts with this, so a reader (and a test) tells
/// them from State only's.
const String diagFullPrefix = 'full.';

/// The collections a Full bundle carries: every owned one but the coach's
/// photos, half a megabyte each, which State only counts.
final List<String> diagFullCollections = <String>[
  for (final String c in Account.ownedCollections)
    if (c != 'coachPhotos') c,
];

/// How long one collection may take: read from the server, a page at a
/// time, and opened.
const Duration _collectionWait = Duration(minutes: 2);

/// How long the Insights section waits for a run when this launch has none.
const Duration insightsRunWait = Duration(seconds: 90);

final List<DiagSection> fullSections = <DiagSection>[
  for (final String collection in diagFullCollections)
    DiagSection(
      id: '$diagFullPrefix$collection',
      scope: DiagScope.full,
      wait: _collectionWait,
      collect: (DiagContext c) => _collection(c, collection),
    ),
  const DiagSection(
    id: '${diagFullPrefix}household',
    scope: DiagScope.full,
    wait: _collectionWait,
    collect: _household,
  ),
  const DiagSection(
    id: '${diagFullPrefix}healthDaily',
    scope: DiagScope.full,
    collect: _healthDaily,
  ),
  const DiagSection(
    id: '${diagFullPrefix}insights',
    scope: DiagScope.full,
    wait: Duration(minutes: 2),
    collect: _insights,
  ),
  const DiagSection(
    id: '${diagFullPrefix}experiment',
    scope: DiagScope.full,
    collect: _experiment,
  ),
  const DiagSection(
    id: '${diagFullPrefix}settings',
    scope: DiagScope.full,
    collect: _settings,
  ),
  const DiagSection(
    id: '${diagFullPrefix}coachRequest',
    scope: DiagScope.full,
    collect: _coachRequest,
  ),
];

Future<Object?> _collection(DiagContext c, String collection) async =>
    <Object?>[
      for (final StoredDocument d
          in await c.read(accountProvider).readOpened(collection))
        diagDocumentOut(d.id, d.data),
    ];

Future<Object?> _household(DiagContext c) async {
  final HouseholdExport? h = await c.read(accountProvider).openedHousehold();
  if (h == null) return null;
  return diagValueOut(<String, Object?>{
    'kitchen': <Object?>[
      for (final LoggedKitchenItem k in h.kitchen)
        <String, Object?>{
          'id': k.id,
          'createdAt': k.createdAt,
          'rev': k.rev,
          'entry': k.entry.toJson(),
        },
    ],
    'plans': <Object?>[
      for (final LoggedMealPlan p in h.plans)
        <String, Object?>{
          'id': p.id,
          'createdAt': p.createdAt,
          'rev': p.rev,
          'plan': p.plan.toJson(),
        },
    ],
    'summary': h.summary,
    'children': h.children,
    'batches': h.batches,
  });
}

/// The Health daily store as the sealed file holds it: every metric's value
/// by day, Train's included.
Future<Object?> _healthDaily(DiagContext c) async {
  final String? text = await c.read(healthStoreFileProvider).read();
  return text == null ? null : jsonDecode(text);
}

/// Whether Insights has finished: an error, or a view neither updating nor
/// waiting for hours-after, whose result is null when there is no report
/// (no Health, a locked phone, the Mac).
bool _settled(AsyncValue<InsightsView> v) =>
    v.hasError ||
    switch (v.value) {
      final InsightsView view => !view.updating && !view.hoursPending,
      null => false,
    };

/// What the Insights engine was last given and made: the run the page
/// shows, or, when this launch has none, the one opening Insights makes.
/// With it, the experiment the page would suggest.
Future<Object?> _insights(DiagContext c) async {
  final InsightsSession? session = c.read(insightsSessionProvider);
  if (session == null) return <String, Object?>{'computed': false};
  if (session.lastComputed == null) {
    await c.until(insightsProvider, _settled, wait: insightsRunWait);
  }
  final (EngineInputs, InsightsComputed)? run = session.lastComputed;
  if (run == null) {
    return <String, Object?>{
      'computed': false,
      'health': switch (c.read(insightsProvider).value?.health) {
        null => null,
        final HealthState h => h.runtimeType.toString(),
      },
    };
  }
  final ExperimentSuggestion? suggested = await c.until(
    experimentSuggestionProvider,
    (ExperimentSuggestion? s) => s != null,
    wait: const Duration(seconds: 5),
  );
  return <String, Object?>{
    'computed': true,
    'inputs': engineInputsOut(run.$1),
    'phone': insightsReportOut(run.$1, run.$2),
    'suggestion': suggested == null
        ? null
        : <String, Object?>{
            'key': suggested.idea.key,
            'weeks': suggested.weeks,
            'power': suggested.power,
          },
  };
}

Future<Object?> _experiment(DiagContext c) async {
  final ExperimentStore? store = await c.value(experimentProvider);
  return store == null ? null : jsonDecode(utf8.decode(store.encode()));
}

/// Every shared_preferences value as it is.
Future<Object?> _settings(DiagContext c) async {
  final SharedPreferences prefs = await SharedPreferences.getInstance();
  final List<String> keys = prefs.getKeys().toList()..sort();
  return <String, Object?>{
    for (final String k in keys) k: diagValueOut(prefs.get(k)),
  };
}

({String uid, DateTime at, Map<String, Object?> request})? _lastCoachRequest;

/// Keeps [request], the coach turn this launch is sending for [uid], for a
/// Full bundle: exactly what the coach receives, each photo's bytes left
/// out. Memory only.
void diagKeepCoachRequest(String uid, Map<String, Object?> request) {
  _lastCoachRequest = (
    uid: uid,
    at: clock.now(),
    request: <String, Object?>{
      ...request,
      if (request['photos'] case final List<Object?> photos)
        'photos': <Object?>[
          for (final Object? p in photos)
            if (p case final Map<String, Object?> m)
              <String, Object?>{
                for (final MapEntry<String, Object?> e in m.entries)
                  e.key: e.key == 'data' && e.value is String
                      ? 'base64(${(e.value! as String).length})'
                      : e.value,
              }
            else
              p,
        ],
    },
  );
}

/// Forgets the kept coach request: at sign-out and deletion.
void diagForgetCoachRequest() => _lastCoachRequest = null;

Future<Object?> _coachRequest(DiagContext c) async {
  final ({String uid, DateTime at, Map<String, Object?> request})? last =
      _lastCoachRequest;
  if (last == null || last.uid != c.read(insightsUidProvider)) return null;
  return <String, Object?>{
    'at': last.at.toUtc().toIso8601String(),
    'request': diagValueOut(last.request),
  };
}
