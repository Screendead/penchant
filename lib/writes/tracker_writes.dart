import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:tracker/data/updated_at.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/activity_triggers.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/habit_line.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/limits.dart' show maxSealedJsonBytes;
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/urge.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/notes/follow_up.dart';
import 'package:tracker/train/model.dart';

enum WriteOp { create, update, delete }

// A habit's own unit label (with its singular) and price, each optional. Sealed content only:
// without a journal key none of it is written.
typedef UnitAndPrice = ({
  String? unitLabel,
  String? unitSingular,
  double? costPerUnit,
  String? currency,
});

const UnitAndPrice noUnitAndPrice = (
  unitLabel: null,
  unitSingular: null,
  costPerUnit: null,
  currency: null,
);

UnitAndPrice unitAndPriceOf(Vice vice) => (
  unitLabel: vice.unitLabel,
  unitSingular: vice.unitSingular,
  costPerUnit: vice.costPerUnit,
  currency: vice.currency,
);

// Absent values are left out of the envelope, never written as null.
Map<String, Object?> _unitAndPriceContent(UnitAndPrice value) =>
    <String, Object?>{
      'unitLabel': ?value.unitLabel,
      'unitSingular': ?value.unitSingular,
      'costPerUnit': ?value.costPerUnit,
      'currency': ?value.currency,
    };

// A change to a habit's line: `(line: null)` removes it. Sealed content only,
// like [UnitAndPrice].
typedef LineChange = ({HabitLine? line});

// Likewise a habit's strength: `(strength: null)` removes it.
typedef StrengthChange = ({HabitStrength? strength});

// A write handed to the SDK: its future, and the document it leaves behind.
// [fields] holds what an update sets, through [comparableValue], so that the
// server's copy can later be checked for it.
@immutable
class SentWrite {
  const SentWrite(
    this.done, {
    required this.collection,
    required this.id,
    required this.op,
    this.fields = const <String, Object>{},
  });

  final Future<void> done;
  final String collection;
  final String id;
  final WriteOp op;
  final Map<String, Object> fields;
}

// The form a field value takes in [SentWrite.fields]: JSON-safe, and equal
// for a DateTime written and the Timestamp read back, and for a list written
// and the list read back (Dart lists compare by identity).
Object? comparableValue(Object? value) => switch (value) {
  Timestamp() => value.microsecondsSinceEpoch,
  DateTime() => value.microsecondsSinceEpoch,
  List<Object?>() => jsonEncode(value),
  _ => value,
};

// Every write the app makes. The field sets must match what firestore.rules
// accepts on create and update. With a [FieldSealer], content fields go into
// one sealed field. The rules refuse a create without one, so without a
// sealer only updates and deletes are written, in plaintext.
class TrackerWrites {
  TrackerWrites(
    this._firestore, {
    void Function()? onWrite,
    FieldSealer? sealer,
    String? Function()? zone,
    String? Function()? uid,
    void Function(String activityID)? onActivityDeleted,
  }) : _onWrite = onWrite,
       _sealer = sealer,
       _zone = zone,
       _uid = uid,
       _onActivityDeleted = onActivityDeleted;

  final FirebaseFirestore _firestore;
  final void Function()? _onWrite;
  final FieldSealer? _sealer;
  // The device's time zone as last read, or null while unknown; a log never
  // waits for it.
  final String? Function()? _zone;
  // The signed-in user's uid, read at each Train write, whose methods take
  // no owner.
  final String? Function()? _uid;
  final void Function(String activityID)? _onActivityDeleted;

  // The SDK sees the write only once the envelope exists, so an offline
  // write still queues, a moment later.
  Future<void> _sealing(
    FieldSealer sealer,
    DocumentReference<Map<String, dynamic>> doc,
    Map<String, Object?> content,
    Future<void> Function(Blob envelope) write,
  ) async {
    final Uint8List envelope;
    try {
      envelope = await sealer.seal(
        content,
        context: sealContext(doc.parent.id, doc.id),
      );
    } on FirebaseException {
      rethrow;
    } catch (e) {
      // settleWrite shows only a FirebaseException as a failed save.
      throw FirebaseException(
        plugin: 'sealer',
        code: 'failed-precondition',
        message: 'Could not seal the change: $e',
      );
    }
    return write(Blob(envelope));
  }

  /// Whether [addVice], [recordActivity], [setDayNote], [recordUrge],
  /// [recordCheckIn], [recordMood] and Train's writes can write: the journal key has
  /// loaded. Callers check first and tell the user rather than lose input.
  bool get canCreate => _sealer != null;

  /// Whether [updateActivity] can write [content]: anything but a legacy
  /// entry's triggers needs the journal key.
  bool canWrite(ActivityContent content) =>
      _sealer != null || content.triggersAlone;

  FieldSealer _createSealer() {
    final FieldSealer? sealer = _sealer;
    if (sealer == null) {
      throw StateError('no journal key to seal a new document with');
    }
    return sealer;
  }

  SentWrite _issued(SentWrite write) {
    _onWrite?.call();
    return write;
  }

  CollectionReference<Map<String, dynamic>> get _vices =>
      _firestore.collection('vices');

  CollectionReference<Map<String, dynamic>> get _activities =>
      _firestore.collection('activities');

  SentWrite addVice({
    required String ownerID,
    required String name,
    required Unit unit,
    ViceCategory category = ViceCategory.fallback,
    UnitAndPrice unitAndPrice = noUnitAndPrice,
    HabitLine? line,
    HabitStrength? strength,
  }) {
    // doc().set() rather than add(), which the backend treats the same, so
    // the id is known before the server answers.
    final FieldSealer sealer = _createSealer();
    final DocumentReference<Map<String, dynamic>> vice = _vices.doc();
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          vice,
          <String, Object?>{
            'name': name,
            'unit': unit.name,
            'category': category.name,
            ..._unitAndPriceContent(unitAndPrice),
            ...?line?.content,
            ...?strength?.content,
          },
          (Blob envelope) => vice.set({
            sealedField: envelope,
            'ownerID': ownerID,
            'createdAt': FieldValue.serverTimestamp(),
            'archived': false,
          }),
        ),
        collection: _vices.id,
        id: vice.id,
        op: WriteOp.create,
      ),
    );
  }

  // Sealed, the whole content is written again, so [vice] supplies what is
  // unchanged, and a legacy vice's plaintext fields are removed. A null
  // [unitAndPrice] keeps the vice's; a given one replaces all three, so a
  // null inside it clears that value. [line] and [strength] likewise: null
  // keeps the vice's.
  SentWrite updateVice(
    Vice vice, {
    String? name,
    Unit? unit,
    ViceCategory? category,
    UnitAndPrice? unitAndPrice,
    LineChange? line,
    StrengthChange? strength,
  }) {
    final FieldSealer? sealer = _sealer;
    if (sealer == null) {
      if (unitAndPrice != null && unitAndPrice != unitAndPriceOf(vice)) {
        throw StateError('no journal key to seal a unit label or price with');
      }
      if (line != null && line.line != vice.line) {
        throw StateError('no journal key to seal a line with');
      }
      if (strength != null && strength.strength != vice.strength) {
        throw StateError('no journal key to seal a strength with');
      }
      return _update(_vices, vice.id, {
        'name': ?name,
        'unit': ?unit?.name,
        'category': ?category?.name,
      });
    }
    if (vice.locked) {
      throw StateError('a locked vice has no content to write back');
    }
    return _sealedUpdate(sealer, _vices, vice.id, <String, Object?>{
      'name': name ?? vice.name,
      'unit': (unit ?? vice.unit).name,
      'category': (category ?? vice.category).name,
      ..._unitAndPriceContent(unitAndPrice ?? unitAndPriceOf(vice)),
      ...?(line == null ? vice.line : line.line)?.content,
      ...?(strength == null ? vice.strength : strength.strength)?.content,
    });
  }

  // Sets [category] only if the server's copy still has none, so a stale
  // cache cannot overwrite a category chosen on another device. A transaction
  // needs the server, so offline this fails rather than queues; true when it
  // wrote. A sealed copy is left alone: every sealed write carries a category,
  // the plaintext migrator's included.
  Future<bool> fillViceCategory(String viceID, ViceCategory category) {
    final DocumentReference<Map<String, dynamic>> vice = _vices.doc(viceID);
    return _firestore.runTransaction<bool>((Transaction transaction) async {
      final DocumentSnapshot<Map<String, dynamic>> current = await transaction
          .get(vice);
      final Map<String, dynamic>? data = current.data();
      if (data == null || data.containsKey('category') || isSealed(data)) {
        return false;
      }
      transaction.update(vice, {'category': category.name});
      return true;
    });
  }

  SentWrite setViceArchived(String viceID, {required bool archived}) {
    return _update(_vices, viceID, {'archived': archived});
  }

  // Generated on the device without a round trip, so a caller can hold one
  // id across retries and every retry writes the same document.
  String newActivityID() => _activities.doc().id;

  // A new entry's sealed content also says where and how it was logged:
  // the device's time zone, the device clock now, and [loggedVia]. A
  // [restoring] entry's content (an undone delete) is written back as it was.
  SentWrite recordActivity(
    String activityID, {
    required String ownerID,
    required String viceID,
    required int quantity,
    double? amount,
    required DateTime createdAt,
    List<String> triggers = const <String>[],
    int? urge,
    String? note,
    LoggedVia? loggedVia,
    double? abv,
    double? caffeineMg,
    ActivityContent? restoring,
  }) {
    final FieldSealer sealer = _createSealer();
    final DocumentReference<Map<String, dynamic>> activity = _activities.doc(
      activityID,
    );
    final ActivityContent content =
        restoring ??
        ActivityContent(
          triggers: triggers,
          urge: urge,
          note: note,
          zone: _zone?.call(),
          writtenAt: clock.now(),
          loggedVia: loggedVia,
          abv: abv,
          caffeineMg: caffeineMg,
        );
    return _issued(
      SentWrite(
        // Sealed even without triggers, so the stored shape does not say
        // whether the entry has any.
        _sealing(
          sealer,
          activity,
          content.toMap(),
          (Blob envelope) => activity.set({
            'amount': ?amount,
            'createdAt': createdAt,
            'ownerID': ownerID,
            'quantity': quantity,
            'viceID': viceID,
            sealedField: envelope,
            ...updatedNow,
          }),
        ),
        collection: _activities.id,
        id: activityID,
        op: WriteOp.create,
      ),
    );
  }

  // Only the given fields are written: an untouched field may hold a legacy
  // value that the parser shows as a default. The quantity, amount and time
  // stay plaintext (Jack 2026-11-06); [content] is the whole new envelope
  // (ViceActivity.content with the answers changed), so what the user cannot
  // edit survives, and must be null for an entry whose envelope would not
  // open. Without a key only a legacy entry's triggers can change, in
  // plaintext; any other content fails like a refused save.
  SentWrite updateActivity(
    String activityID, {
    int? quantity,
    double? amount,
    DateTime? createdAt,
    ActivityContent? content,
  }) {
    final Map<String, Object> plaintext = <String, Object>{
      'amount': ?amount,
      'createdAt': ?createdAt,
      'quantity': ?quantity,
    };
    final FieldSealer? sealer = _sealer;
    if (sealer == null && content != null && !content.triggersAlone) {
      return _issued(
        SentWrite(
          Future<void>.error(
            FirebaseException(
              plugin: 'sealer',
              code: 'failed-precondition',
              message: 'The journal key has not loaded',
            ),
          ),
          collection: _activities.id,
          id: activityID,
          op: WriteOp.update,
        ),
      );
    }
    if (sealer == null || content == null) {
      return _update(_activities, activityID, {
        ...plaintext,
        if (content != null) triggersField: writeTriggers(content.triggers),
      }, stamp: true);
    }
    final DocumentReference<Map<String, dynamic>> doc = _activities.doc(
      activityID,
    );
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          doc,
          content.toMap(),
          (Blob envelope) => doc.update({
            ...plaintext,
            sealedField: envelope,
            triggersField: FieldValue.delete(),
            ...updatedNow,
          }),
        ),
        collection: _activities.id,
        id: activityID,
        op: WriteOp.update,
        fields: <String, Object>{
          for (final MapEntry<String, Object>(:key, :value)
              in plaintext.entries)
            key: comparableValue(value)!,
        },
      ),
    );
  }

  // The content of an entry as this device holds it (a write it just queued
  // included), to seal again whole when its answers change; null when it is
  // not on the device, will not open, or no key has loaded.
  Future<ActivityContent?> cachedContent(String activityID) async {
    final FieldSealer? sealer = _sealer;
    if (sealer == null) {
      return null;
    }
    try {
      final DocumentSnapshot<Map<String, dynamic>> doc = await _activities
          .doc(activityID)
          .get(const GetOptions(source: Source.cache));
      final Map<String, dynamic>? data = doc.data();
      if (data == null) {
        return null;
      }
      final Map<String, Object?>? opened = await SealedOpener(
        sealer,
      ).open(_activities.id, activityID, data);
      if (isSealed(data) && opened == null) {
        return null;
      }
      return ActivityContent.read(contentOf(data, opened));
    } on FirebaseException {
      return null;
    }
  }

  SentWrite deleteActivity(String activityID) {
    _onActivityDeleted?.call(activityID);
    return _issued(
      SentWrite(
        _activities.doc(activityID).delete(),
        collection: _activities.id,
        id: activityID,
        op: WriteOp.delete,
      ),
    );
  }

  CollectionReference<Map<String, dynamic>> get _dayNotes =>
      _firestore.collection(dayNotesCollection);

  // The note about [day] (a [dayKey]), under its one id. With no [replacing]
  // note this is a create; with one, an update of the envelope alone, since
  // the rules fix `ownerID`, `day` and `createdAt`. A create where another
  // device already made that day's note is refused, and settles as such.
  // Callers check [dayNoteError] first: past the envelope the seal fails.
  SentWrite setDayNote({
    required String ownerID,
    required String day,
    required String text,
    List<String> triggers = const <String>[],
    FollowUp? followUp,
    DayNote? replacing,
  }) {
    final FieldSealer sealer = _createSealer();
    if (replacing != null && replacing.locked) {
      throw StateError('a locked day note cannot be replaced unseen');
    }
    final DocumentReference<Map<String, dynamic>> note = _dayNotes.doc(
      dayNoteID(ownerID, day),
    );
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          note,
          dayNoteContent(text: text, triggers: triggers, followUp: followUp),
          (Blob envelope) => replacing == null
              ? note.set({
                  sealedField: envelope,
                  'ownerID': ownerID,
                  'day': day,
                  'createdAt': FieldValue.serverTimestamp(),
                  ...updatedNow,
                })
              : note.update({sealedField: envelope, ...updatedNow}),
        ),
        collection: _dayNotes.id,
        id: note.id,
        op: replacing == null ? WriteOp.create : WriteOp.update,
      ),
    );
  }

  SentWrite deleteDayNote({required String ownerID, required String day}) {
    final String id = dayNoteID(ownerID, day);
    return _issued(
      SentWrite(
        _dayNotes.doc(id).delete(),
        collection: _dayNotes.id,
        id: id,
        op: WriteOp.delete,
      ),
    );
  }

  CollectionReference<Map<String, dynamic>> get _urges =>
      _firestore.collection(urgesCollection);

  // On the device, so Undo and the check-in can name the urge before the
  // server answers.
  String newUrgeID() => _urges.doc().id;

  // Born sealed, like a day note. `createdAt` is the device clock, as an
  // entry's is: a pending server timestamp matches no range query, so an
  // urge noted offline would vanish from Trends.
  SentWrite recordUrge(
    String urgeID, {
    required String ownerID,
    required String viceID,
    required DateTime createdAt,
    required int strength,
  }) {
    final FieldSealer sealer = _createSealer();
    final DocumentReference<Map<String, dynamic>> urge = _urges.doc(urgeID);
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          urge,
          UrgeContent(strength: strength, zone: _zone?.call()).toMap(),
          (Blob envelope) => urge.set({
            sealedField: envelope,
            'ownerID': ownerID,
            'viceID': viceID,
            'createdAt': createdAt,
          }),
        ),
        collection: _urges.id,
        id: urgeID,
        op: WriteOp.create,
      ),
    );
  }

  // The whole envelope again: the rules let nothing else change.
  SentWrite updateUrge(String urgeID, UrgeContent content) {
    final FieldSealer sealer = _createSealer();
    final DocumentReference<Map<String, dynamic>> urge = _urges.doc(urgeID);
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          urge,
          content.toMap(),
          (Blob envelope) => urge.update({sealedField: envelope}),
        ),
        collection: _urges.id,
        id: urgeID,
        op: WriteOp.update,
      ),
    );
  }

  SentWrite deleteUrge(String urgeID) {
    return _issued(
      SentWrite(
        _urges.doc(urgeID).delete(),
        collection: _urges.id,
        id: urgeID,
        op: WriteOp.delete,
      ),
    );
  }

  // One urge, from the server or else this device's cache: the check-in's
  // answer reseals the whole content, so it needs the strength. Null when
  // the urge is gone, will not open, or nothing answers.
  Future<Urge?> readUrge(String urgeID, {required String ownerID}) async {
    final FieldSealer? sealer = _sealer;
    if (sealer == null) {
      return null;
    }
    final DocumentReference<Map<String, dynamic>> doc = _urges.doc(urgeID);
    DocumentSnapshot<Map<String, dynamic>>? snapshot;
    try {
      snapshot = await doc.get();
    } on FirebaseException {
      try {
        snapshot = await doc.get(const GetOptions(source: Source.cache));
      } on FirebaseException {
        return null;
      }
    }
    final Map<String, dynamic>? data = snapshot.data();
    if (data == null || data['ownerID'] != ownerID) {
      return null;
    }
    final Urge urge = await Urge.open(snapshot, data, SealedOpener(sealer));
    return urge.locked ? null : urge;
  }

  CollectionReference<Map<String, dynamic>> get _checkIns =>
      _firestore.collection(checkInsCollection);

  // Born sealed and never changed: the rules allow create and delete only.
  // [checkInID] is drawn when the prompt is scheduled, so a press heard
  // twice names one document. `createdAt` is the device clock at answering,
  // as an entry's is.
  SentWrite recordCheckIn(
    String checkInID, {
    required String ownerID,
    required DateTime createdAt,
    required int strength,
    required DateTime promptedAt,
    required CheckInVia via,
  }) {
    final FieldSealer sealer = _createSealer();
    final DocumentReference<Map<String, dynamic>> checkIn = _checkIns.doc(
      checkInID,
    );
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          checkIn,
          CheckInContent(
            strength: strength,
            promptedAt: promptedAt,
            zone: _zone?.call(),
            via: via,
          ).toMap(),
          (Blob envelope) => checkIn.set({
            sealedField: envelope,
            'ownerID': ownerID,
            'createdAt': createdAt,
          }),
        ),
        collection: _checkIns.id,
        id: checkInID,
        op: WriteOp.create,
      ),
    );
  }

  SentWrite deleteCheckIn(String checkInID) {
    return _issued(
      SentWrite(
        _checkIns.doc(checkInID).delete(),
        collection: _checkIns.id,
        id: checkInID,
        op: WriteOp.delete,
      ),
    );
  }

  CollectionReference<Map<String, dynamic>> get _moods =>
      _firestore.collection(moodsCollection);

  // On the device, so Undo can name the log before the server answers. A
  // prompt draws its id when it is scheduled, and its log or its silence is
  // written there.
  String newMoodID() => _moods.doc().id;

  // Born sealed. `createdAt` is the device clock when logged, as an urge's
  // is, so a log made offline still falls in the window query. A log with no
  // zone takes the device's.
  SentWrite recordMood(
    String moodID, {
    required String ownerID,
    required DateTime createdAt,
    required MoodLog log,
  }) {
    final FieldSealer sealer = _createSealer();
    final DocumentReference<Map<String, dynamic>> mood = _moods.doc(moodID);
    final MoodLog content = log.zone == null ? log.inZone(_zone?.call()) : log;
    _checkMoodSize(content);
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          mood,
          content.toMap(),
          (Blob envelope) => mood.set({
            sealedField: envelope,
            'ownerID': ownerID,
            'createdAt': createdAt,
          }),
        ),
        collection: _moods.id,
        id: moodID,
        op: WriteOp.create,
      ),
    );
  }

  // The whole envelope again (a word, about tags or a second feeling added
  // after the lift saved it): the rules let nothing else change. Pass the
  // log as read, so its zone and anything a later build stored survive.
  SentWrite updateMood(String moodID, MoodLog log) {
    final FieldSealer sealer = _createSealer();
    final DocumentReference<Map<String, dynamic>> mood = _moods.doc(moodID);
    _checkMoodSize(log);
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          mood,
          log.toMap(),
          (Blob envelope) => mood.update({sealedField: envelope}),
        ),
        collection: _moods.id,
        id: moodID,
        op: WriteOp.update,
      ),
    );
  }

  SentWrite deleteMood(String moodID) {
    return _issued(
      SentWrite(
        _moods.doc(moodID).delete(),
        collection: _moods.id,
        id: moodID,
        op: WriteOp.delete,
      ),
    );
  }

  // A prompt nobody answered, written once it can no longer be answered, at
  // the prompt's own id. `createdAt` is when it came.
  SentWrite recordUnansweredMoodPrompt(
    String promptID, {
    required String ownerID,
    required DateTime promptedAt,
    required MoodPromptKind kind,
    double? odds,
  }) {
    final FieldSealer sealer = _createSealer();
    final DocumentReference<Map<String, dynamic>> mood = _moods.doc(promptID);
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          mood,
          MoodMiss(
            promptKind: kind,
            promptedAt: promptedAt,
            odds: odds,
            zone: _zone?.call(),
          ).toMap(),
          (Blob envelope) => mood.set({
            sealedField: envelope,
            'ownerID': ownerID,
            'createdAt': promptedAt,
          }),
        ),
        collection: _moods.id,
        id: promptID,
        op: WriteOp.create,
      ),
    );
  }

  // The ids written since [since], by the one query the rules allow (a get
  // of a missing document is denied): from the server, or else this device's
  // cache, which holds a log made offline. Null when neither answers, so a
  // silence is written later, never over a log. A prompt's log or silence is
  // created no earlier than the prompt, so [since] is the earliest prompt.
  Future<Set<String>?> moodIDsSince(String ownerID, DateTime since) async {
    final Query<Map<String, dynamic>> query = _firestore
        .collection('moods')
        .where('ownerID', isEqualTo: ownerID)
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(since))
        .orderBy('createdAt', descending: true);
    Set<String> ids(QuerySnapshot<Map<String, dynamic>> s) => <String>{
      for (final QueryDocumentSnapshot<Map<String, dynamic>> d in s.docs) d.id,
    };
    try {
      return ids(await query.get());
    } on FirebaseException {
      try {
        return ids(await query.get(const GetOptions(source: Source.cache)));
      } on FirebaseException {
        return null;
      }
    }
  }

  static void _checkMoodSize(MoodContent content) {
    if (content.encodedLength > maxSealedJsonBytes) {
      throw ArgumentError('a mood log too large to seal');
    }
  }

  String _ownerID() =>
      _uid?.call() ?? (throw StateError('no signed-in user to write for'));

  CollectionReference<Map<String, dynamic>> get _trainingProfiles =>
      _firestore.collection(trainingProfilesCollection);

  CollectionReference<Map<String, dynamic>> get _trainingSessions =>
      _firestore.collection(trainingSessionsCollection);

  // The one document per person, under their uid. A second save replaces the
  // envelope alone: the rules refuse a changed `createdAt`, and a set() over
  // an existing document is judged as that update. The lookup is a query
  // because the rules deny a get of a missing document.
  Future<SentWrite> saveTrainingProfile(TrainingProfile p) async {
    final FieldSealer sealer = _createSealer();
    final String ownerID = _ownerID();
    final DocumentReference<Map<String, dynamic>> profile = _trainingProfiles
        .doc(ownerID);
    final Query<Map<String, dynamic>> lookup = _firestore
        .collection('trainingProfiles')
        .where('ownerID', isEqualTo: ownerID)
        .limit(1);
    // When neither answers, a create; if a profile exists after all, the
    // rules refuse it and the write settles as failed.
    bool exists = false;
    try {
      exists = (await lookup.get()).docs.isNotEmpty;
    } on FirebaseException {
      try {
        exists = (await lookup.get(
          const GetOptions(source: Source.cache),
        )).docs.isNotEmpty;
      } on FirebaseException {
        exists = false;
      }
    }
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          profile,
          trainingProfileContent(p),
          (Blob envelope) => exists
              ? profile.update({sealedField: envelope})
              : profile.set({
                  sealedField: envelope,
                  'ownerID': ownerID,
                  'createdAt': clock.now(),
                }),
        ),
        collection: _trainingProfiles.id,
        id: ownerID,
        op: exists ? WriteOp.update : WriteOp.create,
      ),
    );
  }

  // On the device, so the next-morning check can name the log before the
  // server answers.
  String newSessionLogID() => _trainingSessions.doc().id;

  // Born sealed. `createdAt` is the device clock, as an urge's is, so a log
  // made offline still falls in the window query.
  Future<SentWrite> recordSessionLog(SessionLog log) async {
    final FieldSealer sealer = _createSealer();
    final String ownerID = _ownerID();
    final DateTime now = clock.now();
    final DocumentReference<Map<String, dynamic>> doc = _trainingSessions.doc(
      log.id,
    );
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          doc,
          SessionLogContent(
            log,
            zone: _zone?.call(),
            feltNextDayAt: log.feltNextDay == null ? null : now,
          ).toMap(),
          (Blob envelope) => doc.set({
            sealedField: envelope,
            'ownerID': ownerID,
            'createdAt': log.loggedAt ?? now,
          }),
        ),
        collection: _trainingSessions.id,
        id: log.id,
        op: WriteOp.create,
      ),
    );
  }

  // The whole envelope again: the rules let nothing else change. The stored
  // time zone and next-day time, which [SessionLog] does not carry, are kept
  // when this device can read them; the next-day time is stamped when the
  // answer first arrives.
  Future<SentWrite> updateSessionLog(SessionLog log) async {
    final FieldSealer sealer = _createSealer();
    final String ownerID = _ownerID();
    final SessionLogContent? stored = await _readSessionLog(
      sealer,
      log.id,
      ownerID,
    );
    final DateTime? feltNextDayAt = switch (log.feltNextDay) {
      null => null,
      final Felt felt when stored?.log.feltNextDay == felt =>
        stored?.feltNextDayAt ?? clock.now(),
      _ => clock.now(),
    };
    final DocumentReference<Map<String, dynamic>> doc = _trainingSessions.doc(
      log.id,
    );
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          doc,
          SessionLogContent(
            log,
            zone: stored?.zone,
            feltNextDayAt: feltNextDayAt,
          ).toMap(),
          (Blob envelope) => doc.update({sealedField: envelope}),
        ),
        collection: _trainingSessions.id,
        id: log.id,
        op: WriteOp.update,
      ),
    );
  }

  Future<SentWrite> deleteSessionLog(String id) async => _issued(
    SentWrite(
      _trainingSessions.doc(id).delete(),
      collection: _trainingSessions.id,
      id: id,
      op: WriteOp.delete,
    ),
  );

  // From the server or else this device's cache; null when it is gone, will
  // not open, or nothing answers.
  Future<SessionLogContent?> _readSessionLog(
    FieldSealer sealer,
    String id,
    String ownerID,
  ) async {
    final DocumentReference<Map<String, dynamic>> doc = _trainingSessions.doc(
      id,
    );
    DocumentSnapshot<Map<String, dynamic>> snapshot;
    try {
      snapshot = await doc.get();
    } on FirebaseException {
      try {
        snapshot = await doc.get(const GetOptions(source: Source.cache));
      } on FirebaseException {
        return null;
      }
    }
    final Map<String, dynamic>? data = snapshot.data();
    if (data == null || data['ownerID'] != ownerID) return null;
    final Map<String, Object?>? opened = await SealedOpener(
      sealer,
    ).open(trainingSessionsCollection, id, data);
    return opened == null ? null : SessionLogContent.read(id, opened);
  }

  // [stamp] adds [updatedNow] to the write but not to [SentWrite.fields]: an
  // unresolved server timestamp has no value to check the server's copy for.
  SentWrite _update(
    CollectionReference<Map<String, dynamic>> collection,
    String id,
    Map<String, Object> fields, {
    bool stamp = false,
  }) {
    return _issued(
      SentWrite(
        collection.doc(id).update({...fields, if (stamp) ...updatedNow}),
        collection: collection.id,
        id: id,
        op: WriteOp.update,
        fields: <String, Object>{
          for (final MapEntry<String, Object>(:key, :value) in fields.entries)
            key: comparableValue(value)!,
        },
      ),
    );
  }

  // [SentWrite.fields] is empty: the envelope does not exist yet when the
  // write is handed back, so a later launch cannot check the server for a
  // queued sealed edit.
  SentWrite _sealedUpdate(
    FieldSealer sealer,
    CollectionReference<Map<String, dynamic>> collection,
    String id,
    Map<String, Object?> content,
  ) {
    final DocumentReference<Map<String, dynamic>> doc = collection.doc(id);
    return _issued(
      SentWrite(
        _sealing(
          sealer,
          doc,
          content,
          (Blob envelope) => doc.update({
            sealedField: envelope,
            for (final String field in contentFields[collection.id]!)
              field: FieldValue.delete(),
          }),
        ),
        collection: collection.id,
        id: id,
        op: WriteOp.update,
        fields: const <String, Object>{},
      ),
    );
  }

  // Resolves once every write queued before the call, an earlier launch's
  // included, has been accepted or refused; it does not say which.
  Future<void> waitForPendingWrites() => _firestore.waitForPendingWrites();

  // The server's copy of a document [ownerID] owns, or null when it holds
  // none. A query, not a get: the rules deny a get of a missing document, so
  // a get could not tell it from any other denial. Equality on ownerID
  // ordered by document id is served by the automatic single-field index.
  Future<Map<String, Object?>?> serverDocument(
    String collection,
    String id, {
    required String ownerID,
  }) async {
    final QuerySnapshot<Map<String, dynamic>> found = await _firestore
        .collection(collection)
        .where('ownerID', isEqualTo: ownerID)
        .orderBy(FieldPath.documentId)
        .startAt([id])
        .endAt([id])
        .get(const GetOptions(source: Source.server));
    return found.docs.isEmpty ? null : found.docs.single.data();
  }
}
