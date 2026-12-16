import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';

/// The field that holds a document's content fields (a vice's name, unit,
/// category, unit label and its singular, cost per unit and currency, line,
/// strength, an activity's triggers)
/// once sealed. The structural fields every query and rule needs (ownerID,
/// createdAt, viceID, archived) stay beside it in plaintext.
const String sealedField = 'sealed';

/// The content fields each collection seals. firestore.rules lists a vice's
/// and an activity's `triggers` (`sealedAlone`, `changedContent`); a vice's
/// strength fields and an activity's later fields were sealed from the start,
/// and the rules' create and update key lists refuse them in plaintext. An
/// activity's quantity and decimal amount stay plaintext (Jack, 2026-11-06),
/// so a server-side job can aggregate them.
const List<String> viceContentFields = <String>[
  'name',
  'unit',
  'category',
  'unitLabel',
  'unitSingular',
  'costPerUnit',
  'currency',
  'lineAmount',
  'linePeriod',
  'strengthUnit',
  'servingMl',
  'abv',
  'drinkGrams',
  'caffeineMg',
];
const List<String> activityContentFields = <String>[
  'triggers',
  'urge',
  'note',
  'zone',
  'writtenAt',
  'loggedVia',
  'followUpQuestion',
  'followUpQuote',
  'followUpAnswer',
  'abv',
  'caffeineMg',
];

// A day note's text and triggers (lib/data/day_note.dart). Born sealed: the
// rules refuse them in plaintext on create and update, so no legacy note
// holds any.
const List<String> dayNoteContentFields = <String>[
  'text',
  'triggers',
  'followUpQuestion',
  'followUpQuote',
  'followUpAnswer',
];

// An urge's strength, time zone and outcome (lib/data/urge.dart). Born
// sealed, like a day note.
const List<String> urgeContentFields = <String>[
  'strength',
  'zone',
  'outcome',
  'outcomeAt',
];

// A random check-in's answer (lib/data/check_in.dart). Born sealed.
const List<String> checkInContentFields = <String>[
  'strength',
  'promptedAt',
  'zone',
  'answeredVia',
];

// A mood log or an unanswered prompt (lib/data/mood.dart). Born sealed.
const List<String> moodContentFields = <String>[
  'kind',
  'feelings',
  'cantSay',
  'span',
  'day',
  'about',
  'via',
  'prompted',
  'promptKind',
  'promptedAt',
  'odds',
  'activity',
  'vocab',
  'note',
  'zone',
];

// Train's profile and logged sessions (lib/data/training.dart). Born sealed.
const List<String> trainingProfileContentFields = <String>[
  'gate',
  'screenedAt',
  'startedOn',
  'birthYear',
  'restingHr',
  'bodyKg',
  'trainAtMinute',
  'weekdays',
  'equipment',
  'cardio',
  'notify',
  'coachSeesHealth',
  'pacingFrom',
  'pacingSeen',
  'startWeek',
  'coachHealthSeen',
  'liftsInPounds',
  'kit',
];
const List<String> trainingSessionContentFields = <String>[
  'sessionKey',
  'plannedFor',
  'outcome',
  'loggedAt',
  'effort',
  'feltAfter',
  'feltNextDay',
  'feltNextDayAt',
  'note',
  'zone',
  'served',
  'ref',
  'makesUp',
  'results',
  'hr',
  'fb',
  'br',
  't0',
  'tl',
];

const Map<String, List<String>> contentFields = <String, List<String>>{
  'vices': viceContentFields,
  'activities': activityContentFields,
  'dayNotes': dayNoteContentFields,
  'urges': urgeContentFields,
  'checkIns': checkInContentFields,
  'moods': moodContentFields,
  'trainingProfiles': trainingProfileContentFields,
  'trainingSessions': trainingSessionContentFields,
};

/// The coach's collections (lib/train/coach/store.dart): `coachState` holds
/// one file envelope (Sealer.sealFile) of the state's JSON, not field
/// content, so every generic reader of `sealed` opens it with
/// [openStateFile]; `coachMessages` is born sealed with the field envelope.
const String coachStateFileCollection = 'coachState';

/// The food log: each document one file envelope of a meal's JSON
/// (lib/train/food/meal_store.dart).
const String mealsCollection = 'meals';

/// The photos sent to the coach: each document one file envelope of a JPEG
/// (lib/train/photos/photo_store.dart).
const String coachPhotosCollection = 'coachPhotos';

/// Weigh-ins: each document one file envelope of a weigh-in's JSON
/// (lib/train/body/weigh_in_store.dart).
const String weighInsCollection = 'weighIns';

/// The kitchen: each document one file envelope of an item's JSON
/// (lib/train/kitchen/kitchen_store.dart).
const String kitchenItemsCollection = 'kitchenItems';

/// The week's meals: each document one file envelope of a plan's JSON
/// (lib/train/kitchen/meal_plan_store.dart).
const String mealPlansCollection = 'mealPlans';

/// The children a household cooks for: each document one file envelope of
/// a child's JSON (lib/train/kitchen/dependent_store.dart).
const String dependentsCollection = 'dependents';

/// Food shops: each document one file envelope of a shop's total and what
/// goes with it (lib/train/food/spend/food_spend_store.dart).
const String foodSpendCollection = 'foodSpend';

/// Where [SealedOpener.open] puts a `coachPhotos` document's JPEG, as a
/// [Blob].
const String openedPhotoField = 'jpeg';

/// The collections whose `sealed` is a file envelope (Sealer.sealFile).
const Set<String> fileEnvelopeCollections = <String>{
  coachStateFileCollection,
  mealsCollection,
  coachPhotosCollection,
  weighInsCollection,
  kitchenItemsCollection,
  mealPlansCollection,
  foodSpendCollection,
  dependentsCollection,
};

/// The decoded JSON in a file envelope sealed for [context].
Future<Object?> openStateFile(
  FileSealer sealer,
  List<int> envelope, {
  required String context,
}) async =>
    jsonDecode(utf8.decode(await sealer.openFile(envelope, context: context)));

/// Collections whose documents were sealed from their first write, so the
/// first-launch migrator has nothing to seal there and never reads them.
const Set<String> bornSealedCollections = <String>{
  'dayNotes',
  'urges',
  'checkIns',
  'moods',
  'trainingProfiles',
  'trainingSessions',
  'coachState',
  'coachMessages',
  mealsCollection,
  coachPhotosCollection,
  weighInsCollection,
  kitchenItemsCollection,
  mealPlansCollection,
  foodSpendCollection,
};

/// Shown for a vice whose sealed fields this device cannot open.
const String lockedViceName = 'Locked habit';

/// Seals and opens the content fields of one document with the user's key.
/// [context] names the document (`vices/{id}`), so an envelope copied onto
/// another document fails to open.
abstract interface class FieldSealer {
  Future<Uint8List> seal(
    Map<String, Object?> fields, {
    required String context,
  });

  Future<Map<String, Object?>> open(
    Uint8List envelope, {
    required String context,
  });
}

/// Null while no key is available: updates stay plaintext and nothing can be
/// created (TrackerWrites.canCreate). Only the key service overrides it, and
/// only while `e2eeEnabled` is true.
final sealerProvider = Provider<FieldSealer?>((ref) => null);

String sealContext(String collection, String id) => '$collection/$id';

/// What each envelope of a listener's last snapshot opened to, so the next
/// snapshot opens only the envelopes that changed. A hit needs the same key
/// (a seal context, naming collection and id) and every byte of the envelope
/// equal: each seal draws a fresh nonce, so an edit from another device never
/// matches. Only opens made inside [snapshot] are remembered, and what a
/// snapshot did not hold is dropped when it ends, so opened content lives no
/// longer than the listener's parsed copy of it. One memo per listener and
/// key: never shared between keys.
class EnvelopeMemo<V extends Object> {
  Map<String, (Uint8List, V)> _last = <String, (Uint8List, V)>{};
  Map<String, (Uint8List, V)>? _kept;

  Future<T> snapshot<T>(Future<T> Function() openAll) async {
    if (_kept != null) return openAll();
    final Map<String, (Uint8List, V)> kept = _kept = <String, (Uint8List, V)>{};
    try {
      return await openAll();
    } finally {
      _last = kept;
      _kept = null;
    }
  }

  /// [open]'s result, or the one remembered for [key] with this [envelope].
  /// A null result (it would not open) is never remembered.
  Future<V?> open(
    String key,
    List<int> envelope,
    Future<V?> Function() open,
  ) async {
    final Map<String, (Uint8List, V)>? kept = _kept;
    if (kept == null) return open();
    final (Uint8List, V)? hit = kept[key] ?? _last[key];
    if (hit != null && _sameBytes(hit.$1, envelope)) {
      kept[key] = hit;
      return hit.$2;
    }
    final V? opened = await open();
    if (opened != null && identical(_kept, kept)) {
      kept[key] = (Uint8List.fromList(envelope), opened);
    }
    return opened;
  }
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Opens the sealed fields of the documents one listener receives. It never
/// throws, and reports each document it cannot open once.
class SealedOpener {
  SealedOpener(this.sealer);

  final FieldSealer? sealer;
  final Set<String> _reported = <String>{};
  final EnvelopeMemo<Object> _memo = EnvelopeMemo<Object>();

  /// Runs [openAll], one snapshot's opens: within it a document whose
  /// envelope is unchanged since the previous snapshot is not opened again
  /// ([EnvelopeMemo]). Opens outside it are never remembered.
  Future<T> snapshot<T>(Future<T> Function() openAll) =>
      _memo.snapshot(openAll);

  /// Every document of one snapshot opened at once by [open], in order,
  /// leaving out those it gives null for; inside [snapshot].
  Future<List<T>> openSnapshot<T extends Object>(
    Iterable<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    Future<T?> Function(String id, Map<String, dynamic> data) open,
  ) => snapshot(
    () async => <T>[
      for (final T? item in await Future.wait(<Future<T?>>[
        for (final QueryDocumentSnapshot<Map<String, dynamic>> doc in docs)
          open(doc.id, doc.data()),
      ]))
        ?item,
    ],
  );

  /// The JSON in a file envelope kept beside a document's own (a plan's
  /// ticks), remembered as [open] remembers; throws when it will not open.
  Future<Object?> openBesideFile(
    List<int> envelope, {
    required String context,
  }) async {
    final FieldSealer? sealer = this.sealer;
    if (sealer is! FileSealer) {
      throw StateError('this key cannot open a file envelope');
    }
    return _memo.open(
      context,
      envelope,
      () async =>
          openStateFile(sealer as FileSealer, envelope, context: context),
    );
  }

  /// Null for a plaintext document, and for a sealed one that will not open;
  /// [isSealed] tells them apart. A `coachState` document's state comes back
  /// whole under `state`, so it cannot overwrite the plaintext `rev`; a
  /// `coachPhotos` document's JPEG under [openedPhotoField].
  Future<Map<String, Object?>?> open(
    String collection,
    String id,
    Map<String, dynamic> json,
  ) async {
    if (!isSealed(json)) {
      return null;
    }
    final String context = sealContext(collection, id);
    try {
      final Object? envelope = json[sealedField];
      final FieldSealer? sealer = this.sealer;
      if (envelope is! Blob) {
        throw const FormatException('the sealed field is not bytes');
      }
      if (sealer == null) {
        throw StateError('no key on this device');
      }
      return await _memo.open(
            context,
            envelope.bytes,
            () => _open(sealer, collection, context, envelope.bytes),
          )
          as Map<String, Object?>?;
    } catch (e, stack) {
      if (_reported.add(context)) {
        diag.event(DiagCode.sealedOpenFailed, <String, Object>{
          'collection': DiagReason(collection),
          'doc': DiagId(id),
          'error': DiagReason(e.runtimeType.toString()),
          'key': sealer != null,
        });
        reportError(e, stack, context: 'while opening $context');
      }
      return null;
    }
  }

  Future<Map<String, Object?>> _open(
    FieldSealer sealer,
    String collection,
    String context,
    Uint8List envelope,
  ) async {
    if (fileEnvelopeCollections.contains(collection)) {
      if (sealer is! FileSealer) {
        throw StateError('this key cannot open a file envelope');
      }
      final FileSealer files = sealer as FileSealer;
      if (collection == coachPhotosCollection) {
        return <String, Object?>{
          openedPhotoField: Blob(
            await files.openFile(envelope, context: context),
          ),
        };
      }
      final Object? json = await openStateFile(
        files,
        envelope,
        context: context,
      );
      if (collection == coachStateFileCollection) {
        return <String, Object?>{'state': json};
      }
      return json is Map<String, dynamic>
          ? json
          : throw const FormatException('the file is not a JSON map');
    }
    return sealer.open(envelope, context: context);
  }
}

bool isSealed(Map<String, dynamic> json) => json.containsKey(sealedField);

/// The map a parser reads content fields from: the document itself when it is
/// plaintext, the opened fields when sealed, or nothing when they would not
/// open.
Map<String, Object?> contentOf(
  Map<String, dynamic> json,
  Map<String, Object?>? opened,
) => isSealed(json) ? (opened ?? const <String, Object?>{}) : json;

/// [json] with its envelope replaced by the [opened] fields, or unchanged
/// when there are none.
Map<String, dynamic> unsealed(
  Map<String, dynamic> json,
  Map<String, Object?>? opened,
) => opened == null
    ? json
    : <String, dynamic>{
        for (final MapEntry<String, dynamic>(:key, :value) in json.entries)
          if (key != sealedField) key: value,
        ...opened,
      };
