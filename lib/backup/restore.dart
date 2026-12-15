import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/backup/backup_file.dart';
import 'package:tracker/crypto/journal_field_sealer.dart';
import 'package:tracker/crypto/sealer.dart' show SealException;
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/updated_at.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/train/food/meal.dart' show MealVia;

/// The collections restore can write, in the order it writes them: vices
/// first, since the rules' `ownsVice` reads the stored vice with `get()`,
/// which does not see writes in the same batch.
const List<String> restorableCollections = <String>[
  'vices',
  'activities',
  'dayNotes',
  'urges',
  'checkIns',
  'moods',
  'trainingProfiles',
  'trainingSessions',
  'coachState',
  'coachMessages',
  'meals',
  weighInsCollection,
  kitchenItemsCollection,
  mealPlansCollection,
  foodSpendCollection,
  dependentsCollection,
];

// The create rules each collection's plaintext fields must pass, beside
// `sealed` and `ownerID`.
const Map<String, List<String>> _structuralFields = <String, List<String>>{
  'vices': <String>['createdAt', 'archived'],
  'activities': <String>['viceID', 'quantity', 'createdAt', 'amount'],
  'dayNotes': <String>['day', 'createdAt'],
  'urges': <String>['viceID', 'createdAt'],
  'checkIns': <String>['createdAt'],
  'moods': <String>['createdAt'],
  'trainingProfiles': <String>['createdAt'],
  'trainingSessions': <String>['createdAt'],
  'coachState': <String>['createdAt', 'rev'],
  'coachMessages': <String>['createdAt'],
  'meals': <String>['createdAt'],
  weighInsCollection: <String>['createdAt'],
  kitchenItemsCollection: <String>['createdAt'],
  mealPlansCollection: <String>['createdAt'],
  foodSpendCollection: <String>['createdAt'],
  dependentsCollection: <String>['createdAt'],
};

// Rules allow at most 20 document access calls in a batched write
// (firebase.google.com/docs/firestore/security/rules-conditions, "Access
// calls"), and do not promise that repeated get()s of one vice are cached.
// Each activity and urge create calls ownsVice() once.
const Map<String, int> _batchSize = <String, int>{
  'vices': 400,
  'activities': 20,
  'dayNotes': 400,
  'urges': 20,
  'checkIns': 400,
  'moods': 400,
  'trainingProfiles': 400,
  'trainingSessions': 400,
  'coachState': 400,
  'coachMessages': 400,
  // Up to 16 KiB each, under the 10 MiB a request may be.
  'meals': 200,
  weighInsCollection: 400,
  kitchenItemsCollection: 400,
  // Up to 256 KiB each, under the 10 MiB a request may be.
  mealPlansCollection: 30,
  foodSpendCollection: 400,
  // Up to 16 KiB each.
  dependentsCollection: 400,
};

enum SkipReason {
  /// Sealed under a journal key older than the backup's (after "Start a new
  /// journal"), so nothing can open it.
  earlierKey,

  /// Its habit is not in the backup or was itself skipped; the rules refuse an
  /// entry or urge whose habit the writer does not own.
  habitMissing,

  /// No creation time, which every create needs.
  noTime,

  /// A quantity under 1 or not whole, or an amount not above 0, which
  /// today's rules refuse on a new entry.
  badAmount,

  /// A day note whose day is not a `yyyy-MM-dd` date.
  badDay,

  /// Its content is too long for one sealed field.
  tooLong,
}

class RestoreWrite {
  const RestoreWrite(this.collection, this.id, this.data);

  final String collection;
  final String id;

  /// Without `updatedAt`: the writer adds the server time where the
  /// collection is stamped.
  final Map<String, Object> data;
}

class RestorePlan {
  const RestorePlan({
    required this.sourceUid,
    required this.destinationUid,
    required this.writes,
    required this.skipped,
    required this.trimmed,
  });

  final String sourceUid;
  final String destinationUid;

  /// In [restorableCollections] order.
  final Map<String, List<RestoreWrite>> writes;
  final Map<SkipReason, int> skipped;

  /// Documents written without fields today's rules have no place for.
  final int trimmed;

  int get total => writes.values.fold(0, (int n, List<RestoreWrite> w) {
    return n + w.length;
  });

  int count(String collection) => writes[collection]?.length ?? 0;

  Set<String> ids(String collection) => <String>{
    for (final RestoreWrite w in writes[collection] ?? const <RestoreWrite>[])
      w.id,
  };
}

sealed class RestoreRefusal implements Exception {
  const RestoreRefusal();
}

/// The backup holds a collection this build cannot write.
class UnknownCollection extends RestoreRefusal {
  const UnknownCollection(this.collection);

  final String collection;
}

/// The account holds documents that are not this backup's, from an earlier
/// run of it. [counts] is per collection.
class AccountNotEmpty extends RestoreRefusal {
  const AccountNotEmpty(this.counts);

  final Map<String, int> counts;
}

/// Firestore document ids for the restored documents: the same for every run
/// of one backup into one account, so a second run finds what the first
/// wrote. A day note's, a training profile's and the coach state's ids are
/// fixed by the rules.
String restoredID(
  String collection,
  StoredDocument doc, {
  required String sourceUid,
  required String destinationUid,
}) {
  if (collection == 'dayNotes') {
    return '${destinationUid}_${doc.data['day']}';
  }
  if (collection == 'trainingProfiles' ||
      collection == coachStateFileCollection) {
    return destinationUid;
  }
  final List<int> digest = const DartSha256()
      .hashSync(
        utf8.encode(
          'penchant:v1:restore-id:$sourceUid\n$collection\n${doc.id}\n'
          '$destinationUid',
        ),
      )
      .bytes;
  const String alphabet =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  return String.fromCharCodes(<int>[
    for (int i = 0; i < 20; i++) alphabet.codeUnitAt(digest[i] % 62),
  ]);
}

class _Skip implements Exception {
  const _Skip(this.reason);

  final SkipReason reason;
}

final RegExp _day = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$');

/// Opens every document of [backup] at its original path with the backup's
/// key and seals it again for its new path with [destination], the signed-in
/// account's own key. Writes nothing. Throws [UnknownCollection].
Future<RestorePlan> planRestore(
  OpenedBackup backup, {
  required String destinationUid,
  required FieldSealer destination,
  required AesGcm aes256,
  void Function(int done, int total)? onProgress,
}) async {
  for (final String collection in backup.collections.keys) {
    if (!restorableCollections.contains(collection)) {
      throw UnknownCollection(collection);
    }
  }
  final String sourceUid = backup.header.uid;
  final JournalFieldSealer source = JournalFieldSealer(
    backup.journalKey.sealer(aes256),
  );
  final Map<String, String> viceIDs = <String, String>{};
  final Map<String, List<RestoreWrite>> writes = <String, List<RestoreWrite>>{};
  final Map<SkipReason, int> skipped = <SkipReason, int>{};
  int trimmed = 0;
  final int total =
      backup.collections.values.fold(
        0,
        (int n, List<StoredDocument> docs) => n + docs.length,
      ) +
      backup.households.fold(0, (int n, HouseholdBackup h) {
        return n + h.documentCount;
      });
  int done = 0;

  for (final String collection in restorableCollections) {
    final List<RestoreWrite> out = writes[collection] = <RestoreWrite>[];
    for (final StoredDocument doc
        in backup.collections[collection] ?? const <StoredDocument>[]) {
      try {
        Uint8List? file;
        String from = collection;
        if (fileEnvelopeCollections.contains(collection)) {
          file = await _openFile(collection, doc, source);
          // A tap's meal has its entry's id.
          if (collection == mealsCollection && _isTap(_jsonIn(file))) {
            from = 'activities';
          }
        }
        final String id = restoredID(
          from,
          doc,
          sourceUid: sourceUid,
          destinationUid: destinationUid,
        );
        final Map<String, Object> fields = _structural(
          collection,
          doc.data,
          viceIDs,
        );
        final Blob sealed = file != null
            ? await _resealFile(
                collection,
                file,
                destination,
                id: id,
                sourceUid: sourceUid,
                destinationUid: destinationUid,
              )
            : await _seal(
                destination,
                collection == moodsCollection
                    ? _Renames(
                        sourceUid,
                        destinationUid,
                      ).mood(await _content(collection, doc, source))
                    : await _content(collection, doc, source),
                sealContext(collection, id),
              );
        final Set<String> known = <String>{
          'ownerID',
          sealedField,
          updatedAtField,
          ..._structuralFields[collection]!,
          ...?contentFields[collection],
        };
        if (doc.data.keys.any((String key) => !known.contains(key))) {
          trimmed++;
        }
        out.add(
          RestoreWrite(collection, id, <String, Object>{
            ...fields,
            'ownerID': destinationUid,
            sealedField: sealed,
          }),
        );
        if (collection == 'vices') {
          viceIDs[doc.id] = id;
        }
      } on _Skip catch (skip) {
        skipped.update(skip.reason, (int n) => n + 1, ifAbsent: () => 1);
      }
      onProgress?.call(++done, total);
    }
  }
  // The household's kitchen and plans land in this account's own, never
  // back in the household: the uid is new and the other member's copy is
  // newer. A move keeps every id, so the first household's copy of one wins.
  // What the member brought in (bringInOwnShelves) lands over the own
  // document it came from, and once their bring-in finished an own kitchen
  // item the household no longer holds is left out, as a copy out on
  // leaving does.
  final Set<String> landed = <String>{};
  final Map<String, StoredDocument> own = <String, StoredDocument>{
    for (final HouseholdShelf shelf in const <HouseholdShelf>[
      HouseholdShelf.kitchenItems,
      HouseholdShelf.dependents,
    ])
      for (final StoredDocument doc
          in backup.collections[_ownCollection(shelf)] ??
              const <StoredDocument>[])
        '${shelf.name}/${broughtInDocId(sourceUid, shelf.name, doc.id)}': doc,
  };
  final Set<String> heldItems = <String>{};
  final List<Map<String, dynamic>> batches = <Map<String, dynamic>>[];
  bool broughtIn = false;
  for (final HouseholdBackup h in backup.households) {
    final JournalFieldSealer? household = await _openHousehold(
      h,
      backup,
      aes256,
    );
    if (household != null &&
        await _broughtIn(h, household, sourceUid: sourceUid)) {
      broughtIn = true;
    }
    for (final HouseholdShelf shelf in HouseholdShelf.values) {
      // The shared settings stay with the household; the restored account
      // keeps the buying and budget on its own training profile.
      final String? collection = switch (shelf) {
        HouseholdShelf.kitchenItems => kitchenItemsCollection,
        HouseholdShelf.mealPlans => mealPlansCollection,
        HouseholdShelf.dependents => dependentsCollection,
        HouseholdShelf.batches || HouseholdShelf.settings => null,
      };
      // The household's batches join the restored account's saved foods.
      if (shelf == HouseholdShelf.batches) {
        for (final StoredDocument doc
            in h.shelves[shelf.name] ?? const <StoredDocument>[]) {
          try {
            if (landed.contains('${shelf.name}/${doc.id}')) continue;
            if (household == null) throw const _Skip(SkipReason.earlierKey);
            final Map<String, dynamic>? food = _jsonIn(
              await _openFile(householdShelfPath(h.hid, shelf), doc, household),
            );
            if (food != null) batches.add(food);
            landed.add('${shelf.name}/${doc.id}');
          } on _Skip catch (skip) {
            skipped.update(skip.reason, (int n) => n + 1, ifAbsent: () => 1);
          } finally {
            onProgress?.call(++done, total);
          }
        }
        continue;
      }
      if (collection == null) continue;
      for (final StoredDocument doc
          in h.shelves[shelf.name] ?? const <StoredDocument>[]) {
        try {
          if (landed.contains('${shelf.name}/${doc.id}')) continue;
          if (household == null) throw const _Skip(SkipReason.earlierKey);
          final Object? createdAt = doc.data['createdAt'];
          if (createdAt is! Timestamp) throw const _Skip(SkipReason.noTime);
          final Uint8List file = await _openFile(
            householdShelfPath(h.hid, shelf),
            doc,
            household,
          );
          final StoredDocument? from = own['${shelf.name}/${doc.id}'];
          final String id = from == null
              ? restoredID(
                  '$householdsCollection/${shelf.name}',
                  doc,
                  sourceUid: sourceUid,
                  destinationUid: destinationUid,
                )
              : restoredID(
                  collection,
                  from,
                  sourceUid: sourceUid,
                  destinationUid: destinationUid,
                );
          if (from != null) {
            writes[collection]!.removeWhere((RestoreWrite w) => w.id == id);
            if (shelf == HouseholdShelf.kitchenItems) heldItems.add(id);
          }
          writes[collection]!.add(
            RestoreWrite(collection, id, <String, Object>{
              'createdAt': createdAt,
              'ownerID': destinationUid,
              sealedField: await _resealFile(
                collection,
                file,
                destination,
                id: id,
                sourceUid: sourceUid,
                destinationUid: destinationUid,
              ),
            }),
          );
          landed.add('${shelf.name}/${doc.id}');
        } on _Skip catch (skip) {
          skipped.update(skip.reason, (int n) => n + 1, ifAbsent: () => 1);
        } finally {
          onProgress?.call(++done, total);
        }
      }
    }
  }
  if (broughtIn) {
    final Set<String> ownItems = <String>{
      for (final MapEntry<String, StoredDocument> e in own.entries)
        if (e.key.startsWith('${HouseholdShelf.kitchenItems.name}/'))
          restoredID(
            kitchenItemsCollection,
            e.value,
            sourceUid: sourceUid,
            destinationUid: destinationUid,
          ),
    };
    writes[kitchenItemsCollection]!.removeWhere(
      (RestoreWrite w) => ownItems.contains(w.id) && !heldItems.contains(w.id),
    );
  }
  final StoredDocument? stateDoc =
      (backup.collections[coachStateFileCollection] ?? const <StoredDocument>[])
          .firstOrNull;
  final List<RestoreWrite> states =
      writes[coachStateFileCollection] ?? <RestoreWrite>[];
  if (batches.isNotEmpty && stateDoc != null && states.isNotEmpty) {
    final Map<String, dynamic>? json = _jsonIn(
      await _openFile(coachStateFileCollection, stateDoc, source),
    );
    if (json != null) {
      String nameOf(Object? f) => f is Map && f['name'] is String
          ? (f['name'] as String).trim().toLowerCase()
          : '';
      final Set<String> shared = <String>{
        for (final Object f in batches) nameOf(f),
      };
      // First, as the most recently used: a state holding the most foods
      // keeps the first it reads and drops the rest.
      json['foods'] = <Object?>[
        ...batches,
        for (final Object? f
            in json['foods'] is List
                ? json['foods'] as List
                : const <Object?>[])
          if (!shared.contains(nameOf(f))) f,
      ];
      final RestoreWrite was = states.first;
      states[0] = RestoreWrite(was.collection, was.id, <String, Object>{
        ...was.data,
        sealedField: await _resealFile(
          coachStateFileCollection,
          utf8.encode(jsonEncode(json)),
          destination,
          id: was.id,
          sourceUid: sourceUid,
          destinationUid: destinationUid,
        ),
      });
    }
  }
  return RestorePlan(
    sourceUid: sourceUid,
    destinationUid: destinationUid,
    writes: writes,
    skipped: skipped,
    trimmed: trimmed,
  );
}

String _ownCollection(HouseholdShelf shelf) => switch (shelf) {
  HouseholdShelf.kitchenItems => kitchenItemsCollection,
  HouseholdShelf.dependents => dependentsCollection,
  _ => throw ArgumentError(shelf),
};

// Whether the backed-up household lists [sourceUid] in `settings/broughtIn`.
Future<bool> _broughtIn(
  HouseholdBackup h,
  JournalFieldSealer household, {
  required String sourceUid,
}) async {
  for (final StoredDocument doc
      in h.shelves[HouseholdShelf.settings.name] ?? const <StoredDocument>[]) {
    if (doc.id != householdBroughtInDoc) continue;
    final Object? envelope = doc.data[sealedField];
    if (envelope is! Blob) return false;
    try {
      final Object? json = jsonDecode(
        utf8.decode(
          await household.openFile(
            envelope.bytes,
            context: sealContext(
              householdShelfPath(h.hid, HouseholdShelf.settings),
              doc.id,
            ),
          ),
        ),
      );
      return json is Map &&
          json['members'] is List &&
          (json['members'] as List).contains(sourceUid);
    } on Object {
      return false;
    }
  }
  return false;
}

// The household key from the member's wrap, opened with the backup's journal
// key; null when it will not open or is not the household's.
Future<JournalFieldSealer?> _openHousehold(
  HouseholdBackup h,
  OpenedBackup backup,
  AesGcm aes256,
) async {
  try {
    final HouseholdKey key = await HouseholdKey.unwrap(
      h.wrapped,
      aes256: aes256,
      journalKey: backup.journalKey,
      hid: h.hid,
      uid: backup.header.uid,
    );
    if (key.keyID != h.keyID) return null;
    return JournalFieldSealer(key.sealer(aes256));
  } on SealException {
    return null;
  } on ArgumentError {
    return null;
  }
}

Map<String, Object> _structural(
  String collection,
  Map<String, dynamic> data,
  Map<String, String> viceIDs,
) {
  final Object? createdAt = data['createdAt'];
  if (createdAt is! Timestamp) {
    throw const _Skip(SkipReason.noTime);
  }
  switch (collection) {
    case 'vices':
      return <String, Object>{
        'createdAt': createdAt,
        'archived': data['archived'] == true,
      };
    case 'activities':
      final Object? quantity = data['quantity'];
      final Object? amount = data['amount'];
      if (quantity is! int || quantity < 1) {
        throw const _Skip(SkipReason.badAmount);
      }
      if (amount != null && (amount is! num || amount <= 0)) {
        throw const _Skip(SkipReason.badAmount);
      }
      return <String, Object>{
        'viceID': _vice(data, viceIDs),
        'quantity': quantity,
        'createdAt': createdAt,
        'amount': ?amount,
      };
    case 'dayNotes':
      final Object? day = data['day'];
      if (day is! String || !_day.hasMatch(day)) {
        throw const _Skip(SkipReason.badDay);
      }
      return <String, Object>{'day': day, 'createdAt': createdAt};
    case 'urges':
      return <String, Object>{
        'viceID': _vice(data, viceIDs),
        'createdAt': createdAt,
      };
    case 'checkIns' ||
        'moods' ||
        'trainingProfiles' ||
        'trainingSessions' ||
        'coachMessages' ||
        'meals' ||
        weighInsCollection ||
        kitchenItemsCollection ||
        mealPlansCollection ||
        foodSpendCollection ||
        dependentsCollection:
      return <String, Object>{'createdAt': createdAt};
    case 'coachState':
      // The rules create a state only at rev 1.
      return <String, Object>{'createdAt': createdAt, 'rev': 1};
  }
  throw UnknownCollection(collection);
}

String _vice(Map<String, dynamic> data, Map<String, String> viceIDs) =>
    viceIDs[data['viceID']] ?? (throw const _Skip(SkipReason.habitMissing));

// A sealed document's fields as its envelope holds them, unread and passed on
// whole, so fields this build does not know survive; a legacy plaintext one's
// content fields, with the category the first-launch migrator would guess.
Future<Map<String, Object?>> _content(
  String collection,
  StoredDocument doc,
  JournalFieldSealer source,
) async {
  final Object? envelope = doc.data[sealedField];
  if (envelope is Blob) {
    try {
      return await source.open(
        envelope.bytes,
        context: sealContext(collection, doc.id),
      );
    } on Object {
      throw const _Skip(SkipReason.earlierKey);
    }
  }
  final Object? name = doc.data['name'];
  return <String, Object?>{
    for (final String field in contentFields[collection] ?? const <String>[])
      if (doc.data.containsKey(field)) field: doc.data[field],
    if (collection == 'vices' &&
        !doc.data.containsKey('category') &&
        name is String)
      'category': guessCategory(name).name,
  };
}

// A file envelope opened at its old path.
Future<Uint8List> _openFile(
  String collection,
  StoredDocument doc,
  JournalFieldSealer source,
) async {
  final Object? envelope = doc.data[sealedField];
  if (envelope is! Blob) {
    throw const _Skip(SkipReason.earlierKey);
  }
  try {
    return await source.openFile(
      envelope.bytes,
      context: sealContext(collection, doc.id),
    );
  } on Object {
    throw const _Skip(SkipReason.earlierKey);
  }
}

Map<String, dynamic>? _jsonIn(List<int> bytes) {
  try {
    final Object? json = jsonDecode(utf8.decode(bytes));
    return json is Map<String, dynamic> ? json : null;
  } on FormatException {
    return null;
  }
}

bool _isTap(Object? meal) =>
    meal is Map<String, dynamic> && meal['via'] == MealVia.tap.name;

// Seals a file's bytes again for its new path. The coach state and a meal
// name other documents by id, which are renamed as those are.
Future<Blob> _resealFile(
  String collection,
  Uint8List bytes,
  FieldSealer destination, {
  required String id,
  required String sourceUid,
  required String destinationUid,
}) async {
  if (destination is! FileSealer) {
    throw StateError('The destination key cannot seal a file envelope');
  }
  return Blob(
    await (destination as FileSealer).sealFile(
      collection == coachStateFileCollection
          ? restoredStateBytes(
              bytes,
              sourceUid: sourceUid,
              destinationUid: destinationUid,
            )
          : collection == mealsCollection
          ? _restoredMeal(bytes, _Renames(sourceUid, destinationUid))
          : bytes,
      context: sealContext(collection, id),
    ),
  );
}

List<int> _restoredMeal(List<int> bytes, _Renames to) {
  final Map<String, dynamic>? json = _jsonIn(bytes);
  if (json == null) return bytes;
  to.meal(json);
  return utf8.encode(jsonEncode(json));
}

// Renames in place, as [restoredID] renames the documents, the ids one
// document's JSON holds of others (docs/fitness/one-event.md). A habit or an
// entry the backup does not hold stays a name of nothing.
class _Renames {
  const _Renames(this.sourceUid, this.destinationUid);

  final String sourceUid;
  final String destinationUid;

  String id(String collection, String old) => restoredID(
    collection,
    (id: old, data: const <String, dynamic>{}),
    sourceUid: sourceUid,
    destinationUid: destinationUid,
  );

  void _field(Object? json, String field, String collection) {
    if (json is! Map<String, dynamic>) return;
    if (json[field] case final String old) json[field] = id(collection, old);
  }

  static List<dynamic> _list(Object? json, String field) =>
      switch (json is Map<String, dynamic> ? json[field] : null) {
        final List<dynamic> l => l,
        _ => const <dynamic>[],
      };

  // A mood log names the entry it was made from and habits among its about
  // tags.
  Map<String, Object?> mood(Map<String, Object?> content) {
    final Map<String, Object?> out = <String, Object?>{...content};
    if (out[moodActivityField] case final String entry) {
      out[moodActivityField] = id('activities', entry);
    }
    if (out[moodAboutField] case final List<dynamic> about) {
      out[moodAboutField] = <dynamic>[
        for (final Object? tag in about)
          if (tag is String && moodTagHabit(tag) != null)
            moodHabitTag(id('vices', moodTagHabit(tag)!))
          else
            tag,
      ];
    }
    return out;
  }

  void meal(Object? json) {
    for (final Object? item in _list(json, 'items')) {
      for (final Object? count in _list(item, 'counts')) {
        _field(count, 'habit', 'vices');
        _field(count, 'entry', 'activities');
      }
    }
  }

  void food(Object? json) {
    if (json is! Map<String, dynamic>) return;
    for (final Object? h in _list(json['counts'], 'habits')) {
      _field(h, 'habit', 'vices');
    }
  }

  void undo(Object? json) {
    if (json is! Map<String, dynamic>) return;
    if (json['changes'] case {'foods': final Object? foods}) {
      _list(foods, 'add').forEach(food);
      for (final Object? dropped in _list(foods, 'drop')) {
        if (dropped is Map<String, dynamic>) food(dropped['v']);
      }
    }
    if (json['took'] case final List<dynamic> took) {
      json['took'] = <dynamic>[
        for (final Object? t in took) t is String ? id('activities', t) : t,
      ];
    }
    if (json['logged'] case final Map<String, dynamic> logged) {
      _change(logged);
    }
    final Object? of = json['meal'];
    if (of is! Map<String, dynamic>) return;
    _field(of, 'doc', _isTap(of['was']) ? 'activities' : mealsCollection);
    meal(of['was']);
    _change(of);
  }

  // An event's entries before and after, and the taps' meals it changed.
  void _change(Map<String, dynamic> of) {
    for (final Object? entry in _list(of, 'entries')) {
      if (entry is! Map<String, dynamic>) continue;
      for (final String side in <String>['was', 'now']) {
        _field(entry[side], 'id', 'activities');
        _field(entry[side], 'habit', 'vices');
      }
    }
    for (final Object? tap in _list(of, 'taps')) {
      _field(tap, 'doc', 'activities');
      if (tap is Map<String, dynamic>) meal(tap['was']);
    }
  }

  void state(Map<String, dynamic> json) {
    _list(json, 'foods').forEach(food);
    if (json['usuals'] case final Map<String, dynamic> usuals) {
      json['usuals'] = <String, dynamic>{
        for (final MapEntry<String, dynamic> e in usuals.entries)
          id('vices', e.key): e.value,
      };
    }
    if (json['unshared'] case final List<dynamic> unshared) {
      json['unshared'] = <dynamic>[
        for (final Object? h in unshared) h is String ? id('vices', h) : h,
      ];
    }
    _list(json, 'undos').forEach(undo);
  }
}

/// The coach state's JSON [bytes] with each verdict's and commendation's
/// `messageId`, and every habit, entry and meal named, renamed as
/// [restoredID] renames the document, and `rev` 1. The photo album goes, with the undos that name
/// a photo: a backup holds no photos. Bytes that are not a JSON map pass on
/// unchanged.
List<int> restoredStateBytes(
  List<int> bytes, {
  required String sourceUid,
  required String destinationUid,
}) {
  final Map<String, dynamic>? json = _jsonIn(bytes);
  if (json == null) {
    return bytes;
  }
  for (final String records in <String>['verdicts', 'commendations']) {
    final Object? list = json[records];
    if (list is! List<dynamic>) continue;
    for (final Object? record in list) {
      if (record is! Map<String, dynamic>) continue;
      final Object? messageId = record['messageId'];
      if (messageId is! String) continue;
      record['messageId'] = restoredID(
        'coachMessages',
        (id: messageId, data: const <String, dynamic>{}),
        sourceUid: sourceUid,
        destinationUid: destinationUid,
      );
    }
  }
  json.remove('album');
  final Object? undos = json['undos'];
  if (undos is List<dynamic>) {
    undos.removeWhere(
      (Object? u) =>
          u is Map<String, dynamic> &&
          u['changes'] is Map<String, dynamic> &&
          (u['changes'] as Map<String, dynamic>).containsKey('album'),
    );
  }
  _Renames(sourceUid, destinationUid).state(json);
  if (json.containsKey('rev')) {
    json['rev'] = 1;
  }
  return utf8.encode(jsonEncode(json));
}

Future<Blob> _seal(
  FieldSealer sealer,
  Map<String, Object?> content,
  String context,
) async {
  try {
    return Blob(await sealer.seal(content, context: context));
  } on ArgumentError {
    throw const _Skip(SkipReason.tooLong);
  } on JsonUnsupportedObjectError {
    throw const _Skip(SkipReason.tooLong);
  }
}

/// What a run will write after [existing], the ids the account already holds
/// per collection: those of an earlier, cut-short run are left as they are.
/// Throws [AccountNotEmpty] when any other document is there.
({RestorePlan plan, int alreadyThere}) checkAgainst(
  RestorePlan plan,
  Map<String, Set<String>> existing,
) {
  final Map<String, int> foreign = <String, int>{};
  for (final MapEntry<String, Set<String>>(:key, :value) in existing.entries) {
    final Set<String> mine = plan.ids(key);
    final int others = value.where((String id) => !mine.contains(id)).length;
    if (others > 0) {
      foreign[key] = others;
    }
  }
  if (foreign.isNotEmpty) {
    throw AccountNotEmpty(foreign);
  }
  int alreadyThere = 0;
  final Map<String, List<RestoreWrite>> remaining =
      <String, List<RestoreWrite>>{};
  for (final MapEntry<String, List<RestoreWrite>>(:key, :value)
      in plan.writes.entries) {
    final Set<String> there = existing[key] ?? const <String>{};
    remaining[key] = <RestoreWrite>[
      for (final RestoreWrite w in value)
        if (!there.contains(w.id)) w,
    ];
    alreadyThere += value.length - remaining[key]!.length;
  }
  return (
    plan: RestorePlan(
      sourceUid: plan.sourceUid,
      destinationUid: plan.destinationUid,
      writes: remaining,
      skipped: plan.skipped,
      trimmed: plan.trimmed,
    ),
    alreadyThere: alreadyThere,
  );
}

abstract interface class RestoreTarget {
  /// From the server: the ids of [uid]'s documents in [collection].
  Future<Set<String>> ownedIDs(String collection, String uid);

  /// One atomic batch of creates.
  Future<void> commit(List<RestoreWrite> writes);
}

class FirestoreRestoreTarget implements RestoreTarget {
  FirestoreRestoreTarget(this._firestore);

  final FirebaseFirestore _firestore;

  // A batch the server has not acknowledged by then is reported as cut
  // short; it may still land, and a second run then finds it there.
  static const Duration commitTimeout = Duration(seconds: 60);

  // The export's query shape: ownerID equality ordered by document id, served
  // by the automatic single-field index.
  @override
  Future<Set<String>> ownedIDs(String collection, String uid) async {
    final Set<String> ids = <String>{};
    // No photo is ever this backup's, so one is enough to refuse on.
    final int size = Account.leftOutOfBackup.contains(collection)
        ? 1
        : Account.pageSize;
    Query<Map<String, dynamic>> page = _firestore
        .collection(collection)
        .where('ownerID', isEqualTo: uid)
        .orderBy(FieldPath.documentId)
        .limit(size);
    while (true) {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await page.get(
        const GetOptions(source: Source.server),
      );
      ids.addAll(snapshot.docs.map((doc) => doc.id));
      if (size == 1 || snapshot.docs.length < size) {
        return ids;
      }
      page = page.startAfterDocument(snapshot.docs.last);
    }
  }

  @override
  Future<void> commit(List<RestoreWrite> writes) {
    final WriteBatch batch = _firestore.batch();
    for (final RestoreWrite w in writes) {
      batch.set(_firestore.collection(w.collection).doc(w.id), <String, Object>{
        ...w.data,
        if (stampedCollections.contains(w.collection)) ...updatedNow,
      });
    }
    return batch.commit().timeout(commitTimeout);
  }
}

class RestoreResult {
  const RestoreResult({
    required this.written,
    required this.alreadyThere,
    required this.skipped,
    required this.trimmed,
    required this.planned,
    this.stoppedBy,
  });

  /// Per collection, by this run.
  final Map<String, int> written;
  final int alreadyThere;
  final Map<SkipReason, int> skipped;
  final int trimmed;

  /// What this run set out to write.
  final int planned;

  /// Why it stopped before the end; null once everything is written.
  final Object? stoppedBy;

  int get writtenTotal => written.values.fold(0, (int a, int b) => a + b);
}

/// Reads what [plan]'s account holds, refuses unless it is empty or holds only
/// an earlier run of this plan, then writes the rest in batches. Throws
/// [AccountNotEmpty] before writing anything; a failed batch stops the run and
/// is reported in the result.
Future<RestoreResult> runRestore(
  RestorePlan plan,
  RestoreTarget target, {
  void Function(int written, int total)? onProgress,
}) async {
  final ({RestorePlan plan, int alreadyThere}) checked = checkAgainst(
    plan,
    await existingIDs(target, plan.destinationUid),
  );
  return writePlan(
    checked.plan,
    target,
    alreadyThere: checked.alreadyThere,
    onProgress: onProgress,
  );
}

Future<Map<String, Set<String>>> existingIDs(
  RestoreTarget target,
  String uid,
) async => <String, Set<String>>{
  for (final String collection in Account.ownedCollections)
    collection: await target.ownedIDs(collection, uid),
};

/// Writes [plan] as checked by [checkAgainst].
Future<RestoreResult> writePlan(
  RestorePlan plan,
  RestoreTarget target, {
  required int alreadyThere,
  void Function(int written, int total)? onProgress,
}) async {
  final Map<String, int> written = <String, int>{};
  final int total = plan.total;
  int done = 0;
  Object? stoppedBy;
  outer:
  for (final String collection in restorableCollections) {
    final List<RestoreWrite> all =
        plan.writes[collection] ?? const <RestoreWrite>[];
    final int size = _batchSize[collection]!;
    for (int start = 0; start < all.length; start += size) {
      final List<RestoreWrite> batch = all.sublist(
        start,
        start + size > all.length ? all.length : start + size,
      );
      try {
        await target.commit(batch);
      } on Object catch (e) {
        stoppedBy = e;
        break outer;
      }
      written.update(
        collection,
        (int n) => n + batch.length,
        ifAbsent: () => batch.length,
      );
      done += batch.length;
      onProgress?.call(done, total);
    }
  }
  return RestoreResult(
    written: written,
    alreadyThere: alreadyThere,
    skipped: plan.skipped,
    trimmed: plan.trimmed,
    planned: total,
    stoppedBy: stoppedBy,
  );
}
