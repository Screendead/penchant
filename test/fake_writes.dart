import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/habit_line.dart';
import 'package:tracker/data/habit_strength.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/data/urge.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/writes/tracker_writes.dart';
import 'package:tracker/notes/follow_up.dart';

export 'package:tracker/writes/queued_write_journal.dart'
    show MemoryJournalStore, memoryJournal;

@immutable
class Write {
  const Write(this.op, this.id, [this.fields = const <String, Object?>{}]);

  final String op;
  final String id;
  final Map<String, Object?> fields;

  @override
  bool operator ==(Object other) =>
      other is Write &&
      other.op == op &&
      other.id == id &&
      mapEquals(other.fields, fields);

  @override
  int get hashCode => Object.hash(op, id, Object.hashAllUnordered(fields.keys));

  @override
  String toString() => 'Write($op, $id, $fields)';
}

// Records every write instead of sending it. [respond] decides how each one
// completes; by default it succeeds at once. [server] stands for the server's
// copies, keyed 'collection/id', for the check of an earlier launch's writes,
// which waits on [pendingWrites], or not at all when it is null.
class FakeTrackerWrites implements TrackerWrites {
  final List<Write> writes = <Write>[];
  Future<void> Function(Write write)? respond;
  final Map<String, Map<String, Object?>> server =
      <String, Map<String, Object?>>{};
  Future<void>? pendingWrites;
  Object? serverError;
  final List<String> checked = <String>[];
  int _ids = 0;
  // False stands for a device whose journal key has not loaded: creates
  // throw, as TrackerWrites' do.
  @override
  bool canCreate = true;

  void _requireKey() {
    if (!canCreate) {
      throw StateError('no journal key to seal a new document with');
    }
  }

  SentWrite _write(
    Write write, {
    required String collection,
    required WriteOp op,
    Map<String, Object> fields = const <String, Object>{},
  }) {
    writes.add(write);
    return SentWrite(
      respond?.call(write) ?? Future<void>.value(),
      collection: collection,
      id: write.id,
      op: op,
      fields: <String, Object>{
        for (final MapEntry<String, Object>(:key, :value) in fields.entries)
          key: comparableValue(value)!,
      },
    );
  }

  @override
  SentWrite addVice({
    required String ownerID,
    required String name,
    required Unit unit,
    ViceCategory category = ViceCategory.fallback,
    UnitAndPrice unitAndPrice = noUnitAndPrice,
    HabitLine? line,
    HabitStrength? strength,
  }) {
    _requireKey();
    return _write(
      Write('addVice', 'vice-${++_ids}', <String, Object?>{
        'ownerID': ownerID,
        'name': name,
        'unit': unit,
        'category': category,
        if (unitAndPrice != noUnitAndPrice) 'unitAndPrice': unitAndPrice,
        'line': ?line,
        'strength': ?strength,
      }),
      collection: 'vices',
      op: WriteOp.create,
    );
  }

  @override
  SentWrite updateVice(
    Vice vice, {
    String? name,
    Unit? unit,
    ViceCategory? category,
    UnitAndPrice? unitAndPrice,
    LineChange? line,
    StrengthChange? strength,
  }) => _write(
    Write('updateVice', vice.id, <String, Object?>{
      'name': ?name,
      'unit': ?unit,
      'category': ?category,
      'unitAndPrice': ?unitAndPrice,
      if (line != null) 'line': line.line,
      if (strength != null) 'strength': strength.strength,
    }),
    collection: 'vices',
    op: WriteOp.update,
    fields: <String, Object>{
      'name': ?name,
      'unit': ?unit?.name,
      'category': ?category?.name,
    },
  );

  @override
  Future<bool> fillViceCategory(String viceID, ViceCategory category) {
    writes.add(
      Write('fillViceCategory', viceID, <String, Object?>{
        'category': category,
      }),
    );
    final Map<String, Object?>? copy = server['vices/$viceID'];
    if (copy != null && copy.containsKey('category')) {
      return Future<bool>.value(false);
    }
    return (respond?.call(writes.last) ?? Future<void>.value()).then((_) {
      copy?['category'] = category.name;
      return true;
    });
  }

  @override
  SentWrite setViceArchived(String viceID, {required bool archived}) => _write(
    Write('setViceArchived', viceID, <String, Object?>{'archived': archived}),
    collection: 'vices',
    op: WriteOp.update,
    fields: <String, Object>{'archived': archived},
  );

  @override
  String newActivityID() => 'activity-${++_ids}';

  @override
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
    _requireKey();
    if (restoring != null) restored[activityID] = restoring;
    final List<String> stored = restoring?.triggers ?? triggers;
    return _write(
      Write('recordActivity', activityID, <String, Object?>{
        'ownerID': ownerID,
        'viceID': viceID,
        'quantity': quantity,
        'amount': ?amount,
        'createdAt': createdAt,
        if (stored.isNotEmpty) 'triggers': stored,
        'urge': ?(restoring?.urge ?? urge),
        'note': ?(restoring?.note ?? note),
        'loggedVia': ?(restoring?.loggedVia ?? loggedVia),
        'abv': ?(restoring?.abv ?? abv),
        'caffeineMg': ?(restoring?.caffeineMg ?? caffeineMg),
      }),
      collection: 'activities',
      op: WriteOp.create,
    );
  }

  // The whole content each create restored and each update sealed.
  final Map<String, ActivityContent> restored = <String, ActivityContent>{};
  final Map<String, ActivityContent> sealed = <String, ActivityContent>{};

  // Stands for the device's copies of entries' sealed content.
  final Map<String, ActivityContent> cached = <String, ActivityContent>{};

  @override
  Future<ActivityContent?> cachedContent(String activityID) async =>
      cached[activityID];

  @override
  bool canWrite(ActivityContent content) => canCreate || content.triggersAlone;

  @override
  SentWrite updateActivity(
    String activityID, {
    int? quantity,
    double? amount,
    DateTime? createdAt,
    ActivityContent? content,
  }) {
    if (content != null) sealed[activityID] = content;
    return _write(
      Write('updateActivity', activityID, <String, Object?>{
        'quantity': ?quantity,
        'amount': ?amount,
        'createdAt': ?createdAt,
        'triggers': ?content?.triggers,
        'urge': ?content?.urge,
        'note': ?content?.note,
      }),
      collection: 'activities',
      op: WriteOp.update,
      fields: <String, Object>{
        'quantity': ?quantity,
        'amount': ?amount,
        'createdAt': ?createdAt,
      },
    );
  }

  @override
  SentWrite deleteActivity(String activityID) => _write(
    Write('deleteActivity', activityID),
    collection: 'activities',
    op: WriteOp.delete,
  );

  @override
  SentWrite setDayNote({
    required String ownerID,
    required String day,
    required String text,
    List<String> triggers = const <String>[],
    FollowUp? followUp,
    DayNote? replacing,
  }) {
    _requireKey();
    return _write(
      Write('setDayNote', dayNoteID(ownerID, day), {
        'day': day,
        'text': text.trim(),
        'triggers': triggers,
        'followUp': ?followUp?.toMap(),
        'replacing': replacing != null,
      }),
      collection: dayNotesCollection,
      op: replacing == null ? WriteOp.create : WriteOp.update,
    );
  }

  @override
  SentWrite deleteDayNote({required String ownerID, required String day}) =>
      _write(
        Write('deleteDayNote', dayNoteID(ownerID, day)),
        collection: dayNotesCollection,
        op: WriteOp.delete,
      );

  // Mood logs and unanswered prompts written here, by id.
  final Map<String, Mood> moods = <String, Mood>{};

  @override
  String newMoodID() => 'mood-${++_ids}';

  @override
  SentWrite recordMood(
    String moodID, {
    required String ownerID,
    required DateTime createdAt,
    required MoodLog log,
  }) {
    _requireKey();
    moods[moodID] = Mood(
      id: moodID,
      ownerID: ownerID,
      createdAt: Timestamp.fromDate(createdAt),
      content: log,
    );
    return _write(
      Write('recordMood', moodID, {'createdAt': createdAt, ...log.toMap()}),
      collection: moodsCollection,
      op: WriteOp.create,
    );
  }

  @override
  SentWrite updateMood(String moodID, MoodLog log) {
    _requireKey();
    if (moods[moodID] case final Mood m) {
      moods[moodID] = Mood(
        id: m.id,
        ownerID: m.ownerID,
        createdAt: m.createdAt,
        content: log,
      );
    }
    return _write(
      Write('updateMood', moodID, log.toMap()),
      collection: moodsCollection,
      op: WriteOp.update,
    );
  }

  @override
  SentWrite deleteMood(String moodID) {
    moods.remove(moodID);
    return _write(
      Write('deleteMood', moodID),
      collection: moodsCollection,
      op: WriteOp.delete,
    );
  }

  @override
  SentWrite recordUnansweredMoodPrompt(
    String promptID, {
    required String ownerID,
    required DateTime promptedAt,
    required MoodPromptKind kind,
    double? odds,
  }) {
    _requireKey();
    final MoodMiss miss = MoodMiss(
      promptKind: kind,
      promptedAt: promptedAt,
      odds: odds,
    );
    moods[promptID] = Mood(
      id: promptID,
      ownerID: ownerID,
      createdAt: Timestamp.fromDate(promptedAt),
      content: miss,
    );
    return _write(
      Write('recordUnansweredMoodPrompt', promptID, miss.toMap()),
      collection: moodsCollection,
      op: WriteOp.create,
    );
  }

  // [moodIDsSince] answers null, as offline with nothing cached.
  bool moodsUnreadable = false;
  int moodQueries = 0;

  @override
  Future<Set<String>?> moodIDsSince(String ownerID, DateTime since) async {
    moodQueries++;
    if (moodsUnreadable) return null;
    return <String>{
      for (final Mood m in moods.values)
        if (m.ownerID == ownerID && !m.createdAt.toDate().isBefore(since)) m.id,
    };
  }

  // Urges written here, by id, for [readUrge].
  final Map<String, Urge> urges = <String, Urge>{};

  @override
  String newUrgeID() => 'urge-${++_ids}';

  @override
  SentWrite recordUrge(
    String urgeID, {
    required String ownerID,
    required String viceID,
    required DateTime createdAt,
    required int strength,
  }) {
    _requireKey();
    urges[urgeID] = Urge(
      id: urgeID,
      ownerID: ownerID,
      viceID: viceID,
      createdAt: Timestamp.fromDate(createdAt),
      content: UrgeContent(strength: strength),
    );
    return _write(
      Write('recordUrge', urgeID, {
        'viceID': viceID,
        'createdAt': createdAt,
        'strength': strength,
      }),
      collection: urgesCollection,
      op: WriteOp.create,
    );
  }

  @override
  SentWrite updateUrge(String urgeID, UrgeContent content) {
    _requireKey();
    if (urges[urgeID] case final Urge u) {
      urges[urgeID] = Urge(
        id: u.id,
        ownerID: u.ownerID,
        viceID: u.viceID,
        createdAt: u.createdAt,
        content: content,
      );
    }
    return _write(
      Write('updateUrge', urgeID, content.toMap()),
      collection: urgesCollection,
      op: WriteOp.update,
    );
  }

  @override
  SentWrite deleteUrge(String urgeID) {
    urges.remove(urgeID);
    return _write(
      Write('deleteUrge', urgeID),
      collection: urgesCollection,
      op: WriteOp.delete,
    );
  }

  @override
  Future<Urge?> readUrge(String urgeID, {required String ownerID}) async =>
      urges[urgeID];

  @override
  SentWrite recordCheckIn(
    String checkInID, {
    required String ownerID,
    required DateTime createdAt,
    required int strength,
    required DateTime promptedAt,
    required CheckInVia via,
  }) {
    _requireKey();
    return _write(
      Write('recordCheckIn', checkInID, {
        'createdAt': createdAt,
        ...CheckInContent(
          strength: strength,
          promptedAt: promptedAt,
          via: via,
        ).toMap(),
      }),
      collection: checkInsCollection,
      op: WriteOp.create,
    );
  }

  @override
  SentWrite deleteCheckIn(String checkInID) => _write(
    Write('deleteCheckIn', checkInID),
    collection: checkInsCollection,
    op: WriteOp.delete,
  );

  // Train's documents as this fake holds them, for screens that read back
  // what they wrote.
  TrainingProfile? trainingProfile;
  final Map<String, SessionLog> sessionLogs = <String, SessionLog>{};

  @override
  Future<SentWrite> saveTrainingProfile(TrainingProfile p) async {
    _requireKey();
    final bool exists = trainingProfile != null;
    trainingProfile = p;
    return _write(
      Write('saveTrainingProfile', 'profile', trainingProfileContent(p)),
      collection: trainingProfilesCollection,
      op: exists ? WriteOp.update : WriteOp.create,
    );
  }

  @override
  String newSessionLogID() => 'session-${++_ids}';

  @override
  Future<SentWrite> recordSessionLog(SessionLog log) async {
    _requireKey();
    sessionLogs[log.id] = log;
    return _write(
      Write('recordSessionLog', log.id, SessionLogContent(log).toMap()),
      collection: trainingSessionsCollection,
      op: WriteOp.create,
    );
  }

  @override
  Future<SentWrite> updateSessionLog(SessionLog log) async {
    _requireKey();
    sessionLogs[log.id] = log;
    return _write(
      Write('updateSessionLog', log.id, SessionLogContent(log).toMap()),
      collection: trainingSessionsCollection,
      op: WriteOp.update,
    );
  }

  @override
  Future<SentWrite> deleteSessionLog(String id) async {
    sessionLogs.remove(id);
    return _write(
      Write('deleteSessionLog', id),
      collection: trainingSessionsCollection,
      op: WriteOp.delete,
    );
  }

  @override
  Future<void> waitForPendingWrites() => pendingWrites ?? Future<void>.value();

  @override
  Future<Map<String, Object?>?> serverDocument(
    String collection,
    String id, {
    required String ownerID,
  }) async {
    checked.add('$collection/$id');
    if (serverError case final Object error) {
      throw error;
    }
    return server['$collection/$id'];
  }
}
