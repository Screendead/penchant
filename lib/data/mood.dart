import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/data/activity_content.dart' show readZone, zoneField;
import 'package:tracker/data/day_note.dart' show dayKey, dayKeyPattern;
import 'package:tracker/data/json_fields.dart';
import 'package:tracker/data/limits.dart'
    show maxDayNoteLength, sealedLengthError;
import 'package:tracker/data/sealed.dart';
import 'package:tracker/mood/vocabulary.dart' show moodVocabularyVersion;

// How the person felt, from the wheel (docs/design/mood/critique.md,
// "Recommendation"), and the prompts that went unanswered. Born sealed: only
// `ownerID` and `createdAt` (the device clock) are plaintext, so the server
// cannot tell a log from a missed prompt. One document per prompt: a prompt's
// id is drawn when it is scheduled, and the log answering it or the record
// of its silence is written at that id, so the two never coexist.
//
// Every stored name here (the keys, the enums' names, family and word ids)
// is pinned by test/mood/mood_record_test.dart: sealed logs outlive builds.

const String moodsCollection = 'moods';

const String moodKindField = 'kind';
const String moodFeelingsField = 'feelings';
const String moodCantSayField = 'cantSay';
const String moodSpanField = 'span';
const String moodDayField = 'day';
const String moodAboutField = 'about';
const String moodViaField = 'via';
const String moodPromptedField = 'prompted';
const String moodPromptKindField = 'promptKind';
const String moodPromptedAtField = 'promptedAt';
const String moodOddsField = 'odds';
const String moodActivityField = 'activity';
const String moodVocabField = 'vocab';
const String moodNoteField = 'note';

const String feelingFamilyField = 'family';
const String feelingStrengthField = 'strength';
const String feelingWordField = 'word';
const String feelingTouchField = 'touch';

/// At most two feelings a log: one, or a mixed log of two.
const int maxMoodFeelings = 2;

/// Strength 1 (a little) to 5 (extremely), the wheel's five bands.
const int minMoodStrength = 1;
const int maxMoodStrength = 5;

/// About tags a log may carry: the six fixed ones and some habits. Keeps the
/// content inside one sealed field (firestore.rules' `validSealed`).
const int maxMoodAbout = 12;

/// Longest id stored for a family, word or about tag.
const int maxMoodIdLength = 60;

/// Longest note the sheets take, in UTF-16 units, as a day note's. Multi-byte
/// or escaped text can still overflow the envelope: [moodNoteError].
const int maxMoodNoteLength = maxDayNoteLength;

const String moodNoteTooLong =
    'The note is too long to save with these feelings. Shorten it.';

/// Why [log] cannot be saved with its note, or null. Sealed, so this is the
/// note's only guard.
String? moodNoteError(MoodLog log) {
  if ((log.note?.length ?? 0) > maxMoodNoteLength) {
    return 'Use $maxMoodNoteLength characters or fewer';
  }
  return sealedLengthError(log.encodedLength, tooLong: moodNoteTooLong);
}

/// [text] as a log stores it: trimmed, and null when nothing is left.
String? moodNoteOf(String text) {
  final String trimmed = text.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// The fixed about tags, in the order the sheet offers them. A habit is
/// `habit:<vice id>` ([moodHabitTag]).
const List<String> moodAboutTags = <String>[
  'work',
  'people',
  'body',
  'food',
  'sleep',
  'training',
];

const String moodHabitTagPrefix = 'habit:';

String moodHabitTag(String viceID) => '$moodHabitTagPrefix$viceID';

/// The habit an about tag names, or null for a fixed tag.
String? moodTagHabit(String tag) => tag.startsWith(moodHabitTagPrefix)
    ? tag.substring(moodHabitTagPrefix.length)
    : null;

/// What a document holds: a log, or a prompt nobody answered.
enum MoodRecordKind { log, unanswered }

/// Whether a log is how the person feels now, or how today went overall
/// (Apple Health's momentary emotion and daily mood).
enum MoodSpan { now, today }

/// Where a log was made.
enum MoodVia { wheel, entrySheet, checkIn, coachAsked, sayItLater }

/// What asked: the sheet after a habit entry, a random check-in, the coach.
enum MoodPromptKind { entry, checkIn, coach }

T? _named<T extends Enum>(List<T> values, Object? value) =>
    values.where((T v) => v.name == value).firstOrNull;

String? _id(Object? value) =>
    value is String && value.isNotEmpty && value.length <= maxMoodIdLength
    ? value
    : null;

DateTime? _ms(Object? value) => value is int
    ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true).toLocal()
    : null;

/// Where the finger lifted, as a fraction of the wheel's radius from its
/// centre, y up, to three places. Kept raw so a later wheel can be read
/// against it; nothing derived is stored.
class MoodTouch {
  const MoodTouch(this.x, this.y);

  static MoodTouch? read(Object? value) {
    if (value is! Map) return null;
    final Object? x = value['x'];
    final Object? y = value['y'];
    if (x is! num || y is! num) return null;
    if (!x.isFinite || !y.isFinite || x.abs() > 2 || y.abs() > 2) return null;
    return MoodTouch(x.toDouble(), y.toDouble());
  }

  final double x;
  final double y;

  static double _round(double v) => (v * 1000).roundToDouble() / 1000;

  Map<String, Object?> toMap() => <String, Object?>{
    'x': _round(x),
    'y': _round(y),
  };

  @override
  bool operator ==(Object other) =>
      other is MoodTouch &&
      _round(other.x) == _round(x) &&
      _round(other.y) == _round(y);

  @override
  int get hashCode => Object.hash(_round(x), _round(y));
}

/// One feeling: always a family; a strength when it came from a touch; a
/// word when one was picked. Ids are kept as stored, so one a later build
/// added survives this build's reseal.
class MoodFeeling {
  const MoodFeeling({
    required this.family,
    this.strength,
    this.word,
    this.touch,
    this.rest = const <String, Object?>{},
  });

  static MoodFeeling? read(Object? value) {
    if (value is! Map) return null;
    final String? family = _id(value[feelingFamilyField]);
    if (family == null) return null;
    final Object? strength = value[feelingStrengthField];
    return MoodFeeling(
      family: family,
      strength:
          strength is int &&
              strength >= minMoodStrength &&
              strength <= maxMoodStrength
          ? strength
          : null,
      word: _id(value[feelingWordField]),
      touch: MoodTouch.read(value[feelingTouchField]),
      rest: <String, Object?>{
        for (final MapEntry<Object?, Object?> e in value.entries)
          if (e.key is String && !_feelingKeys.contains(e.key))
            e.key! as String: e.value,
      },
    );
  }

  final String family;

  /// Null for a pick by keyboard, screen reader or the Watch, which has no
  /// strength step.
  final int? strength;
  final String? word;
  final MoodTouch? touch;

  /// Keys a later build stored on the feeling, written back as they were.
  final Map<String, Object?> rest;

  MoodFeeling withWord(String? word) => MoodFeeling(
    family: family,
    strength: strength,
    word: word,
    touch: touch,
    rest: rest,
  );

  Map<String, Object?> toMap() => <String, Object?>{
    ...rest,
    feelingFamilyField: family,
    feelingStrengthField: ?strength,
    feelingWordField: ?word,
    feelingTouchField: ?touch?.toMap(),
  };

  @override
  bool operator ==(Object other) =>
      other is MoodFeeling &&
      other.family == family &&
      other.strength == strength &&
      other.word == word &&
      other.touch == touch;

  @override
  int get hashCode => Object.hash(family, strength, word, touch);
}

const Set<String> _feelingKeys = <String>{
  feelingFamilyField,
  feelingStrengthField,
  feelingWordField,
  feelingTouchField,
};

/// A document's sealed content. [read] never throws: a missing or mistyped
/// value reads as absent, and keys this build does not know, and values of
/// its own keys it cannot name (a later build's `via`), are kept in [rest]
/// and written back over its own, so a reseal here loses nothing a later
/// build stored.
sealed class MoodContent {
  const MoodContent({this.zone, this.rest = const <String, Object?>{}});

  /// Null for a kind this build does not know, which it must not reseal.
  static MoodContent? read(Map<String, Object?> content) {
    final Map<String, Object?> rest = <String, Object?>{
      for (final MapEntry<String, Object?> e in content.entries)
        if (!_known.contains(e.key) || _unnamed(e.key, e.value)) e.key: e.value,
    };
    final Object? kind = content[moodKindField];
    return switch (_named(MoodRecordKind.values, kind)) {
      MoodRecordKind.unanswered => MoodMiss._read(content, rest),
      MoodRecordKind.log => MoodLog._read(content, rest),
      null when kind == null => MoodLog._read(content, rest),
      null => null,
    };
  }

  /// The device's IANA time zone when written.
  final String? zone;
  final Map<String, Object?> rest;

  Map<String, Object?> toMap();

  /// The content's JSON, as the envelope holds it before padding.
  int get encodedLength => utf8.encode(jsonEncode(toMap())).length;
}

const Set<String> _known = <String>{
  moodKindField,
  moodFeelingsField,
  moodCantSayField,
  moodSpanField,
  moodDayField,
  moodAboutField,
  moodViaField,
  moodPromptedField,
  moodPromptKindField,
  moodPromptedAtField,
  moodOddsField,
  moodActivityField,
  moodVocabField,
  moodNoteField,
  zoneField,
};

const Map<String, List<Enum>> _enumFields = <String, List<Enum>>{
  moodSpanField: MoodSpan.values,
  moodViaField: MoodVia.values,
  moodPromptKindField: MoodPromptKind.values,
};

// A string in one of this build's enum fields that names none of its values.
bool _unnamed(String key, Object? value) =>
    value is String &&
    (_enumFields[key]?.every((Enum v) => v.name != value) ?? false);

double? _odds(Object? value) =>
    value is num && value.isFinite && value > 0 && value <= 1
    ? value.toDouble()
    : null;

/// A mood log.
final class MoodLog extends MoodContent {
  const MoodLog({
    this.feelings = const <MoodFeeling>[],
    this.cantSay = false,
    this.span = MoodSpan.now,
    this.day,
    this.about = const <String>[],
    this.via = MoodVia.wheel,
    this.prompted = false,
    this.promptKind,
    this.promptedAt,
    this.odds,
    this.activityID,
    this.vocab = moodVocabularyVersion,
    this.laterFeelings = const <Object?>[],
    this.note,
    super.zone,
    super.rest,
  });

  factory MoodLog._read(Map<String, Object?> c, Map<String, Object?> rest) {
    final Object? feelings = c[moodFeelingsField];
    final Object? about = c[moodAboutField];
    final Object? day = c[moodDayField];
    final Object? vocab = c[moodVocabField];
    final Object? note = c[moodNoteField];
    return MoodLog(
      feelings: <MoodFeeling>[
        if (feelings is List)
          for (final Object? f in feelings.take(maxMoodFeelings))
            ?MoodFeeling.read(f),
      ],
      cantSay: c[moodCantSayField] == true,
      span: _named(MoodSpan.values, c[moodSpanField]) ?? MoodSpan.now,
      day: day is String && dayKeyPattern.hasMatch(day) ? day : null,
      about: <String>[
        if (about is List)
          for (final Object? t in about.take(maxMoodAbout)) ?_id(t),
      ],
      via: _named(MoodVia.values, c[moodViaField]) ?? MoodVia.wheel,
      prompted: c[moodPromptedField] == true,
      promptKind: _named(MoodPromptKind.values, c[moodPromptKindField]),
      promptedAt: _ms(c[moodPromptedAtField]),
      odds: _odds(c[moodOddsField]),
      activityID: _id(c[moodActivityField]),
      vocab: vocab is int && vocab > 0 ? vocab : moodVocabularyVersion,
      laterFeelings: feelings is List
          ? feelings.skip(maxMoodFeelings).toList()
          : const <Object?>[],
      // Kept whole whatever its length: cut here, a reseal would lose what a
      // later build allowed.
      note: note is String && note.trim().isNotEmpty ? note : null,
      zone: readZone(c[zoneField]),
      rest: rest,
    );
  }

  /// Up to [maxMoodFeelings]; empty when [cantSay].
  final List<MoodFeeling> feelings;

  /// "Can't say": an answer with nothing named.
  final bool cantSay;
  final MoodSpan span;

  /// For [MoodSpan.today], the local day it describes (`yyyy-MM-dd`), which
  /// an evening log written after midnight would otherwise miss.
  final String? day;

  /// [moodAboutTags] and [moodHabitTag]s, in the order picked.
  final List<String> about;
  final MoodVia via;

  /// Whether the app asked, as against the person starting the log: kept
  /// apart because self-started logs come at chosen moments.
  final bool prompted;
  final MoodPromptKind? promptKind;

  /// When the prompt came.
  final DateTime? promptedAt;

  /// The chance, 0 to 1, that the prompt was shown when it was.
  final double? odds;

  /// The habit entry this log was made from, by its activity id.
  final String? activityID;

  /// The vocabulary version the ids were picked from.
  final int vocab;

  /// Feelings past [maxMoodFeelings] that a later build stored, kept as they
  /// were until the feelings are changed here.
  final List<Object?> laterFeelings;

  /// What was going on, in the person's own words, to read later. Never sent
  /// anywhere: not to the coach, Ask, the Analyst, the letter or Health.
  final String? note;

  /// A log names something: a feeling or "can't say".
  bool get answered => cantSay || feelings.isNotEmpty;

  MoodLog copyWith({
    List<MoodFeeling>? feelings,
    bool? cantSay,
    MoodSpan? span,
    String? Function()? day,
    List<String>? about,
    String? Function()? note,
  }) => MoodLog(
    feelings: feelings ?? this.feelings,
    cantSay: cantSay ?? this.cantSay,
    span: span ?? this.span,
    day: day == null ? this.day : day(),
    about: about ?? this.about,
    via: via,
    prompted: prompted,
    promptKind: promptKind,
    promptedAt: promptedAt,
    odds: odds,
    activityID: activityID,
    vocab: vocab,
    laterFeelings: feelings == null && cantSay != true
        ? laterFeelings
        : const <Object?>[],
    note: note == null ? this.note : note(),
    zone: zone,
    rest: span == null
        ? rest
        : (<String, Object?>{...rest}..remove(moodSpanField)),
  );

  MoodLog inZone(String? zone) => MoodLog(
    feelings: feelings,
    cantSay: cantSay,
    span: span,
    day: day,
    about: about,
    via: via,
    prompted: prompted,
    promptKind: promptKind,
    promptedAt: promptedAt,
    odds: odds,
    activityID: activityID,
    vocab: vocab,
    laterFeelings: laterFeelings,
    note: note,
    zone: zone,
    rest: rest,
  );

  @override
  Map<String, Object?> toMap() => <String, Object?>{
    moodKindField: MoodRecordKind.log.name,
    moodFeelingsField: <Object?>[
      if (!cantSay) ...<Object?>[
        for (final MoodFeeling f in feelings.take(maxMoodFeelings)) f.toMap(),
        ...laterFeelings,
      ],
    ],
    moodCantSayField: cantSay,
    moodSpanField: span.name,
    moodDayField: ?day,
    moodAboutField: about.take(maxMoodAbout).toList(),
    moodViaField: via.name,
    moodPromptedField: prompted,
    moodPromptKindField: ?promptKind?.name,
    moodPromptedAtField: ?promptedAt?.toUtc().millisecondsSinceEpoch,
    moodOddsField: ?odds,
    moodActivityField: ?activityID,
    moodVocabField: vocab,
    moodNoteField: ?note,
    zoneField: ?zone,
    ...rest,
  };
}

/// A prompt that went unanswered: when it came, its odds and what asked, so
/// silence is data.
final class MoodMiss extends MoodContent {
  const MoodMiss({
    required this.promptKind,
    required this.promptedAt,
    this.odds,
    super.zone,
    super.rest,
  });

  factory MoodMiss._read(Map<String, Object?> c, Map<String, Object?> rest) =>
      MoodMiss(
        promptKind: _named(MoodPromptKind.values, c[moodPromptKindField]),
        promptedAt: _ms(c[moodPromptedAtField]),
        odds: _odds(c[moodOddsField]),
        zone: readZone(c[zoneField]),
        rest: rest,
      );

  final MoodPromptKind? promptKind;
  final DateTime? promptedAt;
  final double? odds;

  @override
  Map<String, Object?> toMap() => <String, Object?>{
    moodKindField: MoodRecordKind.unanswered.name,
    moodPromptKindField: ?promptKind?.name,
    moodPromptedAtField: ?promptedAt?.toUtc().millisecondsSinceEpoch,
    moodOddsField: ?odds,
    zoneField: ?zone,
    ...rest,
  };
}

class Mood {
  Mood({
    required this.id,
    required this.ownerID,
    required this.createdAt,
    this.content,
    this.pending = false,
  });

  /// Never throws: a missing or mistyped field reads as its default.
  factory Mood.fromJson({
    required String id,
    required Map<String, dynamic> json,
    bool pending = false,
    Map<String, Object?>? opened,
  }) => Mood(
    id: id,
    ownerID: readString(json['ownerID']),
    createdAt: readTimestamp(json['createdAt'], pending: pending),
    content: opened == null ? null : MoodContent.read(opened),
    pending: pending,
  );

  static Future<Mood> open(
    DocumentSnapshot<Map<String, dynamic>> doc,
    Map<String, dynamic> json,
    SealedOpener opener,
  ) async => Mood.fromJson(
    id: doc.id,
    json: json,
    pending: doc.metadata.hasPendingWrites,
    opened: await opener.open(moodsCollection, doc.id, json),
  );

  final String id;
  final String ownerID;

  /// The device clock when logged, or when an unanswered prompt came.
  final Timestamp createdAt;

  /// Null when the envelope will not open here, or holds a kind of record
  /// this build does not know: such a document is never written back.
  final MoodContent? content;

  /// A local write the server has not acknowledged yet.
  final bool pending;

  bool get locked => content == null;

  DateTime get at => createdAt.toDate();

  MoodLog? get log => switch (content) {
    final MoodLog l => l,
    _ => null,
  };

  MoodMiss? get miss => switch (content) {
    final MoodMiss m => m,
    _ => null,
  };

  /// The local day a log counts on: its own day for a "today overall" log,
  /// else the day of [at].
  String get dayKeyOf => log?.day ?? dayKey(at);
}
