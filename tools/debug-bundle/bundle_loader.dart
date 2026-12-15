// Turns a Full debug bundle back into the app's own types, through the app's
// own parsers, for replay.dart. Code only: bundles never enter the repository
// (README.md).

import 'dart:convert';

import 'package:tracker/account/account.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/diag_values.dart';
import 'package:tracker/diagnostics/full_sections.dart';
import 'package:tracker/diagnostics/insights_capture.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/health_sync.dart';
import 'package:tracker/providers/insights_session.dart';

typedef BundleDocument = ({String id, Map<String, dynamic> data});

class LoadedBundle {
  LoadedBundle._(this.bundle);

  /// Throws [FormatException] for a file that is not a bundle this build
  /// reads.
  factory LoadedBundle.decode(String text) =>
      LoadedBundle.of(DiagBundle.decode(text));

  factory LoadedBundle.of(DiagBundle bundle) {
    final LoadedBundle b = LoadedBundle._(bundle);
    for (final String collection in diagFullCollections) {
      final Object? docs = b._full(collection);
      b.documents[collection] = docs is List<Object?>
          ? <BundleDocument>[
              for (final Object? d in docs)
                if (diagDocumentIn(d) case final BundleDocument doc) doc,
            ]
          : null;
    }
    return b;
  }

  final DiagBundle bundle;

  /// Each Full collection's documents as stored, opened; null when the
  /// bundle lacks it (State only, or the section failed).
  final Map<String, List<BundleDocument>?> documents =
      <String, List<BundleDocument>?>{};

  Object? _full(String id) => bundle.sections['$diagFullPrefix$id'];

  bool get isFull => bundle.scope == DiagScope.full;

  /// The section ids that hold only an error, with the error's type.
  Map<String, Object?> get failedSections => <String, Object?>{
    for (final MapEntry<String, Object?> e in bundle.sections.entries)
      if (e.value case {
        diagSectionError: final Object? type,
      } when (e.value! as Map<Object?, Object?>).length == 1)
        e.key: type,
  };

  List<StoredDocument> _stored(String collection) => <StoredDocument>[
    for (final BundleDocument d in documents[collection] ?? <BundleDocument>[])
      (id: d.id, data: d.data),
  ];

  /// Every document as [Account.fetchData] would give it (no photos, no
  /// household), for the export's own writers: `exportJson`, `exportCsv`
  /// and the rest read a bundle as they read an export.
  AccountData get accountData => AccountData(
    vices: _stored('vices'),
    activities: _stored('activities'),
    dayNotes: _stored('dayNotes'),
    urges: _stored('urges'),
    checkIns: _stored('checkIns'),
    trainingProfiles: _stored('trainingProfiles'),
    trainingSessions: _stored('trainingSessions'),
    coachState: _stored('coachState'),
    coachMessages: _stored('coachMessages'),
    meals: _stored('meals'),
    weighIns: _stored(weighInsCollection),
    kitchenItems: _stored(kitchenItemsCollection),
    mealPlans: _stored(mealPlansCollection),
    foodSpend: _stored(foodSpendCollection),
    dependents: _stored(dependentsCollection),
  );

  /// A document opened in the bundle passes its fields as opened; one that
  /// would not open on the phone keeps its envelope and parses as locked.
  static Map<String, Object?>? _opened(Map<String, dynamic> data) =>
      isSealed(data) ? null : data;

  List<Vice>? get vices => switch (documents['vices']) {
    null => null,
    final List<BundleDocument> docs => <Vice>[
      for (final BundleDocument d in docs)
        Vice.fromJson(id: d.id, json: d.data, opened: _opened(d.data)),
    ],
  };

  /// Oldest first.
  List<ViceActivity>? get activities => switch (documents['activities']) {
    null => null,
    final List<BundleDocument> docs =>
      <ViceActivity>[
        for (final BundleDocument d in docs)
          ViceActivity.fromJson(
            id: d.id,
            json: d.data,
            opened: _opened(d.data),
          ),
      ]..sort(
        (ViceActivity a, ViceActivity b) => a.createdAt.compareTo(b.createdAt),
      ),
  };

  List<DayNote>? get dayNotes => switch (documents['dayNotes']) {
    null => null,
    final List<BundleDocument> docs => <DayNote>[
      for (final BundleDocument d in docs)
        DayNote.fromJson(id: d.id, json: d.data, opened: _opened(d.data)),
    ],
  };

  /// The Insights section: whether the phone had a run, and if so what the
  /// engine was given, what it made and what it suggested.
  Map<String, Object?>? get _insights => switch (_full('insights')) {
    final Map<String, Object?> m => m,
    _ => null,
  };

  bool get insightsComputed => _insights?['computed'] == true;

  EngineInputs? get engineInputs =>
      insightsComputed ? engineInputsIn(_insights!['inputs']) : null;

  /// `{firstDays, report}` as the phone's engine made them.
  Map<String, Object?>? get phoneReport => switch (_insights?['phone']) {
    final Map<String, Object?> m => m,
    _ => null,
  };

  /// The experiment the phone suggested, `{key, weeks, power}`; null for
  /// none, or none within five seconds of the bundle being made.
  Map<String, Object?>? get phoneSuggestion =>
      switch (_insights?['suggestion']) {
        final Map<String, Object?> m => m,
        _ => null,
      };

  ExperimentStore? get experiments => switch (_full('experiment')) {
    null => null,
    final Object json => ExperimentStore.decode(utf8.encode(jsonEncode(json))),
  };

  HealthDailyStore? get healthDaily => switch (_full('healthDaily')) {
    null => null,
    final Object json => HealthDailyStore.decode(jsonEncode(json)),
  };

  /// Every shared_preferences value on the phone.
  Map<String, Object?>? get settings => switch (_full('settings')) {
    final Map<String, Object?> m => diagValueIn(m)! as Map<String, Object?>,
    _ => null,
  };

  /// The newest coach request the phone sent this launch, photos' bytes
  /// left out.
  Map<String, Object?>? get coachRequest => switch (_full('coachRequest')) {
    {'request': final Object? r} => switch (diagValueIn(r)) {
      final Map<String, Object?> m => m,
      _ => null,
    },
    _ => null,
  };

  /// The bundle's moment in this machine's zone; its day is a local
  /// midnight only when [zoneMatches].
  DateTime get createdAt => bundle.createdAt.toLocal();

  DateTime get day => startOfDay(createdAt);

  /// Whether this machine's offset at [createdAt] is the phone's.
  bool get zoneMatches =>
      createdAt.timeZoneOffset.inMinutes == bundle.utcOffsetMinutes;
}
