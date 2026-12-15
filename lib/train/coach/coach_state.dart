// The coach's sealed state document, coachState/{uid}
// (docs/fitness/coach-contract.md, "Storage"): the plan it authored, what it
// remembers, the intake, the ledger and the reward records. Every list has a
// cap; the reader never throws and drops what it cannot read.

import 'dart:convert';

import 'package:cryptography/dart.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/one_event/event_change.dart';
import 'package:tracker/train/food/counts.dart' show maxItemCounts;
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart' show MealWrite;

/// The content version this build writes. A build that reads a higher one
/// shows the state but never writes it. 2: authored steps carry loads, moves
/// and bounds, and a ledger entry what its miss costs, all of which a build
/// of version 1 would drop on its next write. 3: the saved foods and the
/// photo album. 4: what a food counts as, the usuals and the unshared habits.
/// 5: the survey answers the coach marked out of date (`intake.stale`).
/// 6: a saved food's batch (`save_batch`).
const int coachStateVersion = 6;

const int maxAuthoredWeeks = 3;
const int maxMemory = 80;
const int maxLedger = 2000;
const int maxMedals = 500;
const int maxVerdicts = 520;
const int maxCommendations = 520;
const int maxMeals = 60;
const int maxPurchases = 30;
const int maxCheckIns = 3;
const int maxMoves = 60;
const int maxWorkouts = 120;
const int maxCommitments = 20;

/// Open commitments at once (Claude's choice).
const int maxOpenCommitments = 5;

/// How an outside workout was credited by the coach: as a planned session
/// done, or on top of the plan.
enum WorkoutCredit { counts, bonus }

/// A workout Health recorded, kept in the ledger as training the plan did
/// not schedule (docs/fitness/coach-contract.md, "Training outside the
/// plan"). One a log matches is that session, not outside training.
class WorkoutRecord {
  const WorkoutRecord({
    required this.id,
    required this.start,
    required this.minutes,
    required this.activity,
    this.km,
    this.avgHr,
    this.credit,
    this.creditRef,
  });

  /// `w<n>`, never reused.
  final String id;
  final DateTime start;
  final int minutes;

  /// Health's activity type in a word or two ("running", "swimming").
  final String activity;
  final double? km;
  final int? avgHr;
  final WorkoutCredit? credit;

  /// The planned session it counts as, for [WorkoutCredit.counts].
  final SessionRef? creditRef;

  static final RegExp idPattern = RegExp(r'^w\d{1,6}$');

  DateTime get end => start.add(Duration(minutes: minutes));

  // The coach's reason lives in its message's action line, not here: the
  // state holds up to [maxWorkouts] of these under its size cap.
  WorkoutRecord credited(WorkoutCredit how, SessionRef? ref) => WorkoutRecord(
    id: id,
    start: start,
    minutes: minutes,
    activity: activity,
    km: km,
    avgHr: avgHr,
    credit: how,
    creditRef: ref,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'start': instantOut(start),
    'minutes': minutes,
    'activity': activity,
    if (km case final double k) 'km': (k * 100).round() / 100,
    'avgHr': ?avgHr,
    'credit': ?credit?.name,
    if (creditRef case final SessionRef r) 'creditRef': '$r',
  };

  static WorkoutRecord? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final DateTime? start = instantIn(m['start']);
    final int? minutes = intIn(m['minutes'], 1, 1440);
    final String? activity = textIn(m['activity'], 30);
    if (id is! String || !idPattern.hasMatch(id)) return null;
    if (start == null || minutes == null || activity == null) return null;
    final Object? km = m['km'];
    return WorkoutRecord(
      id: id,
      start: start,
      minutes: minutes,
      activity: activity,
      km: km is num && km.isFinite && km >= 0 && km <= 1000
          ? km.toDouble()
          : null,
      avgHr: intIn(m['avgHr'], 30, 250),
      credit: byName(WorkoutCredit.values, m['credit']),
      creditRef: SessionRef.parse(m['creditRef']),
    );
  }
}

/// What a commitment counts, from the day it was made to its deadline:
/// logged sessions (done or partial); those and outside workouts; their
/// minutes; outside workouts' kilometres.
enum CommitMeasure { sessions, workouts, minutes, km }

enum CommitStatus { open, kept, broken }

/// Something the person said they would do, held by the coach (`commit`).
/// Settled once its deadline's day has closed; a settled one never reopens.
class Commitment {
  const Commitment({
    required this.id,
    required this.what,
    required this.made,
    required this.by,
    required this.measure,
    required this.target,
    this.status = CommitStatus.open,
    this.have,
    this.settledOn,
  });

  /// `k<n>`, never reused.
  final String id;
  final String what;
  final DateTime made;

  /// The last day that counts.
  final DateTime by;
  final CommitMeasure measure;
  final int target;
  final CommitStatus status;

  /// What it reached, stored when settled.
  final int? have;

  /// The day it was settled: its deadline, or the day its target was met.
  final DateTime? settledOn;

  static final RegExp idPattern = RegExp(r'^k\d{1,6}$');

  Commitment settled(CommitStatus to, int reached, DateTime on) => Commitment(
    id: id,
    what: what,
    made: made,
    by: by,
    measure: measure,
    target: target,
    status: to,
    have: reached,
    settledOn: on,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'what': what,
    'made': instantOut(made),
    'by': dayOut(by),
    'measure': measure.name,
    'target': target,
    'status': status.name,
    'have': ?have,
    if (settledOn case final DateTime d) 'settledOn': dayOut(d),
  };

  static Commitment? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final String? what = textIn(m['what'], 200);
    final DateTime? made = instantIn(m['made']);
    final DateTime? by = dayIn(m['by']);
    final CommitMeasure? measure = byName(CommitMeasure.values, m['measure']);
    final int? target = intIn(m['target'], 1, 100000);
    if (id is! String || !idPattern.hasMatch(id)) return null;
    if (what == null || made == null || by == null) return null;
    if (measure == null || target == null) return null;
    return Commitment(
      id: id,
      what: what,
      made: made,
      by: by,
      measure: measure,
      target: target,
      status: byName(CommitStatus.values, m['status']) ?? CommitStatus.open,
      have: intIn(m['have'], 0, 1000000),
      settledOn: dayIn(m['settledOn']),
    );
  }
}

/// Undo records kept, newest last: each may hold two copies of a week.
const int maxUndos = 24;

/// Past this size the state drops its oldest undos, which keeps room under
/// the store's limit (maxStateBytes) for what the person writes next.
const int undoStateBytes = 200 * 1024;

/// The habits wording the person last agreed to: 2 names Insights'
/// findings, which go only from there.
const int coachHabitsWords = 2;

/// The mood wording the person last agreed to: 1 names 14 days of daily mood
/// (docs/fitness/coach-contract.md, "What is sent").
const int coachMoodWords = 1;

/// One session the coach placed, with the handle the request names it by.
class PlannedSession {
  const PlannedSession(this.ref, this.snapshot);

  final SessionRef ref;
  final SessionSnapshot snapshot;

  Map<String, Object?> toJson() => <String, Object?>{
    'ref': '$ref',
    'snapshot': snapshot.toJson(),
  };

  static PlannedSession? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final SessionRef? ref = SessionRef.parse(m['ref']);
    final SessionSnapshot? s = SessionSnapshot.fromJson(m['snapshot']);
    return ref == null || s == null ? null : PlannedSession(ref, s);
  }
}

class AuthoredWeek {
  const AuthoredWeek({
    required this.weekStart,
    required this.sessions,
    required this.setAt,
    this.why,
  });

  /// A Monday.
  final DateTime weekStart;
  final List<PlannedSession> sessions;
  final DateTime setAt;
  final String? why;

  Map<String, Object?> toJson() => <String, Object?>{
    'weekStart': dayOut(weekStart),
    'sessions': <Object?>[for (final PlannedSession s in sessions) s.toJson()],
    'setAt': instantOut(setAt),
    'why': ?why,
  };

  static AuthoredWeek? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final DateTime? start = dayIn(m['weekStart']);
    final DateTime? setAt = instantIn(m['setAt']);
    if (start == null || setAt == null) return null;
    return AuthoredWeek(
      weekStart: start,
      sessions: listOf<PlannedSession>(
        m['sessions'],
        PlannedSession.fromJson,
        max: 14,
      ),
      setAt: setAt,
      why: textIn(m['why'], 400),
    );
  }
}

class MemoryNote {
  const MemoryNote({
    required this.id,
    required this.note,
    required this.topic,
    required this.at,
  });

  /// `m<n>`, never reused.
  final String id;
  final String note;
  final MemoryTopic topic;
  final DateTime at;

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'note': note,
    'topic': topic.name,
    'at': instantOut(at),
  };

  static MemoryNote? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final String? note = textIn(m['note'], 200);
    final MemoryTopic? topic = byName(MemoryTopic.values, m['topic']);
    final DateTime? at = instantIn(m['at']);
    if (id is! String || !memoryIdPattern.hasMatch(id)) return null;
    if (note == null || topic == null || at == null) return null;
    return MemoryNote(id: id, note: note, topic: topic, at: at);
  }
}

/// A meal an older build logged. Nothing writes these now: meals are
/// [MealEntry]s in `meals`.
class MealRecord {
  const MealRecord({
    required this.day,
    required this.text,
    required this.at,
    this.time,
    this.proteinG,
    this.kcal,
  });

  final DateTime day;
  final String? time;
  final String text;
  final int? proteinG;
  final int? kcal;

  /// When it was logged.
  final DateTime at;

  LoggedMeal get logged => LoggedMeal(
    plainMeal(
      day: day,
      time: time,
      text: text,
      at: at,
      proteinG: proteinG,
      kcal: kcal,
    ),
    createdAt: at,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'day': dayOut(day),
    'time': ?time,
    'text': text,
    'proteinG': ?proteinG,
    'kcal': ?kcal,
    'at': instantOut(at),
  };

  static MealRecord? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final DateTime? day = dayIn(m['day']);
    final String? text = textIn(m['text'], 300);
    final DateTime? at = instantIn(m['at']);
    if (day == null || text == null || at == null) return null;
    final Object? time = m['time'];
    return MealRecord(
      day: day,
      time: time is String && mealTimePattern.hasMatch(time) ? time : null,
      text: text,
      proteinG: intIn(m['proteinG'], 0, 400),
      kcal: intIn(m['kcal'], 0, 8000),
      at: at,
    );
  }
}

enum PurchaseStatus { open, bought, declined }

class PurchaseRecord {
  const PurchaseRecord({
    required this.id,
    required this.suggestion,
    required this.at,
    this.status = PurchaseStatus.open,
  });

  /// `p<n>`.
  final String id;
  final SuggestPurchase suggestion;
  final DateTime at;
  final PurchaseStatus status;

  static final RegExp idPattern = RegExp(r'^p\d{1,6}$');

  Map<String, Object?> toJson() => <String, Object?>{
    ...suggestion.toJson()..remove('type'),
    'id': id,
    'at': instantOut(at),
    'status': status.name,
  };

  static PurchaseRecord? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final DateTime? at = instantIn(m['at']);
    final CoachAction s = CoachAction.read(<String, Object?>{
      ...m,
      'type': 'suggest_purchase',
    });
    if (id is! String || !idPattern.hasMatch(id) || at == null) return null;
    if (s is! SuggestPurchase) return null;
    return PurchaseRecord(
      id: id,
      suggestion: s,
      at: at,
      status: byName(PurchaseStatus.values, m['status']) ?? PurchaseStatus.open,
    );
  }
}

class PendingCheckIn {
  const PendingCheckIn(this.at, this.topic, {this.text});

  final DateTime at;
  final CheckInTopic topic;

  /// The coach's words for the notification; the device's own when null.
  final String? text;

  Map<String, Object?> toJson() => <String, Object?>{
    'at': instantOut(at),
    'topic': topic.name,
    'text': ?text,
  };

  static PendingCheckIn? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final DateTime? at = instantIn(m['at']);
    final CheckInTopic? topic = byName(CheckInTopic.values, m['topic']);
    return at == null || topic == null
        ? null
        : PendingCheckIn(at, topic, text: textIn(m['text'], maxNotice));
  }
}

/// What one applied action did to one `meals` document, and how to take it
/// back: an action's meals are outside the state.
class MealUndo {
  const MealUndo({
    required this.doc,
    required this.createdAt,
    this.was,
    this.now,
    this.beside = EventChange.none,
  });

  final String doc;
  final DateTime createdAt;

  /// The meal before; null when the action logged it.
  final MealEntry? was;

  /// [mealMark] of what the action made of it; null when it deleted it.
  final String? now;

  /// The entries it made, changed and deleted, and the taps' own meals it
  /// took away (docs/fitness/one-event.md).
  final EventChange beside;

  List<EntryChange> get entries => beside.entries;

  Map<String, Object?> toJson() => <String, Object?>{
    'doc': doc,
    'createdAt': instantOut(createdAt),
    'was': ?was?.toJson(),
    'now': ?now,
    ...changeOut(beside),
  };

  /// [c]'s entries, and the meals it changed as they were before.
  static Map<String, Object?> changeOut(EventChange c) => <String, Object?>{
    if (c.entries.isNotEmpty)
      'entries': <Object?>[for (final EntryChange e in c.entries) e.toJson()],
    if (c.meals.isNotEmpty)
      'taps': <Object?>[
        for (final MealWrite m in c.meals)
          if (m.was case final MealEntry was)
            <String, Object?>{
              'doc': m.id,
              'createdAt': instantOut(m.createdAt),
              'was': was.toJson(),
            },
      ],
  };

  static EventChange changeIn(Map<String, Object?> m) => EventChange(
    entries: listOf<EntryChange>(m['entries'], EntryChange.fromJson),
    meals: listOf<MealWrite>(m['taps'], _tapIn),
  );

  static MealWrite? _tapIn(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? doc = textIn(m['doc'], 128);
    final DateTime? at = instantIn(m['createdAt']);
    final MealEntry? was = MealEntry.fromJson(m['was']);
    return doc == null || at == null || was == null
        ? null
        : MealWrite(doc, createdAt: at, creates: false, was: was);
  }

  static MealUndo? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? doc = textIn(m['doc'], 128);
    final DateTime? at = instantIn(m['createdAt']);
    final MealEntry? was = MealEntry.fromJson(m['was']);
    if (doc == null || at == null || (m['was'] != null && was == null)) {
      return null;
    }
    return MealUndo(
      doc: doc,
      createdAt: at,
      was: was,
      now: textIn(m['now'], 64),
      beside: changeIn(m),
    );
  }
}

/// A short digest of [entry], to tell whether it has changed since.
String mealMark(MealEntry entry) => base64Url.encode(
  const DartSha256()
      .hashSync(utf8.encode(jsonEncode(entry.toJson())))
      .bytes
      .sublist(0, 12),
);

/// How to take back one applied action: what it added to and dropped from
/// each list in the state, and each other field's value before and after,
/// as JSON. Undone only while the state still holds what it made.
class UndoRecord {
  const UndoRecord({
    required this.id,
    required this.at,
    required this.until,
    required this.summary,
    required this.changes,
    this.meal,
    this.logged = EventChange.none,
    this.took = const <String>[],
  });

  /// `u12`: the id an [ActionOutcome] points at.
  final String id;
  final DateTime at;

  /// After this it can no longer be undone.
  final DateTime until;

  /// The outcome's line: "Moved Strength A to Thursday".
  final String summary;

  /// Field name to `{add: [...], drop: [{i, v}]}` for a list, or
  /// `{was, now}` for any other value (null when absent).
  final Map<String, Object?> changes;

  /// The meal it logged, changed or deleted.
  final MealUndo? meal;

  /// What a `log_habit` did to the entries, and to the taps' meals.
  final EventChange logged;

  /// The taps a `log_habit` took (docs/fitness/one-event.md), changed or
  /// not, which no later one takes again.
  final List<String> took;

  static final RegExp idPattern = RegExp(r'^u\d{1,6}$');

  UndoRecord withLogged(EventChange to, List<String> took) => UndoRecord(
    id: id,
    at: at,
    until: until,
    summary: summary,
    changes: changes,
    meal: meal,
    logged: to,
    took: took,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'at': instantOut(at),
    'until': instantOut(until),
    'summary': summary,
    'changes': changes,
    'meal': ?meal?.toJson(),
    if (!logged.isEmpty) 'logged': MealUndo.changeOut(logged),
    if (took.isNotEmpty) 'took': took,
  };

  static UndoRecord? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? id = m['id'];
    final DateTime? at = instantIn(m['at']);
    final DateTime? until = instantIn(m['until']);
    final String? summary = textIn(m['summary'], 160);
    final Object? changes = m['changes'];
    if (id is! String || !idPattern.hasMatch(id)) return null;
    if (at == null || until == null || summary == null) return null;
    final MealUndo? meal = MealUndo.fromJson(m['meal']);
    if (m['meal'] != null && meal == null) return null;
    final EventChange logged = MealUndo.changeIn(mapIn(m['logged']));
    final List<String> took = listOf<String>(
      m['took'],
      (Object? t) => textIn(t, 128),
      max: maxItemCounts,
    );
    if (changes is! Map<String, Object?> ||
        (changes.isEmpty && meal == null && logged.isEmpty && took.isEmpty)) {
      return null;
    }
    return UndoRecord(
      id: id,
      at: at,
      until: until,
      summary: summary,
      changes: changes,
      meal: meal,
      logged: logged,
      took: took,
    );
  }
}

class MoveRecord {
  const MoveRecord(this.from, this.to, this.at);

  final SessionRef from;
  final SessionRef to;
  final DateTime at;

  Map<String, Object?> toJson() => <String, Object?>{
    'from': '$from',
    'to': '$to',
    'at': instantOut(at),
  };

  static MoveRecord? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final SessionRef? from = SessionRef.parse(m['from']);
    final SessionRef? to = SessionRef.parse(m['to']);
    final DateTime? at = instantIn(m['at']);
    return from == null || to == null || at == null
        ? null
        : MoveRecord(from, to, at);
  }
}

class CoachState {
  const CoachState({
    this.version = coachStateVersion,
    this.rev = 0,
    this.runsPlan = false,
    this.seesHabits = false,
    this.habitsWords = 0,
    this.seesCalendar = false,
    this.seesMood = false,
    this.moodWords = 0,
    this.weeks = const <AuthoredWeek>[],
    this.memory = const <MemoryNote>[],
    this.nextMemory = 1,
    this.intake = const IntakeState(),
    this.ledger = const <LedgerEntry>[],
    this.closedThrough,
    this.medals = const <MedalAward>[],
    this.verdicts = const <VerdictRecord>[],
    this.commendations = const <CommendationRecord>[],
    this.longestStreak = 0,
    this.bestLevel = 0,
    this.meals = const <MealRecord>[],
    this.purchases = const <PurchaseRecord>[],
    this.nextPurchase = 1,
    this.checkIns = const <PendingCheckIn>[],
    this.moves = const <MoveRecord>[],
    this.lastContactAt,
    this.takenOverAt,
    this.quietNotice,
    this.undos = const <UndoRecord>[],
    this.nextUndo = 1,
    this.workouts = const <WorkoutRecord>[],
    this.nextWorkout = 1,
    this.commitments = const <Commitment>[],
    this.nextCommitment = 1,
    this.block,
    this.retestResults = const <RetestResult>[],
    this.nextRetest = 1,
    this.foods = const <Food>[],
    this.album = const <AlbumPhoto>[],
    this.nextPhoto = 1,
    this.usuals = const <String, Usual>{},
    this.unshared = const <String>{},
  });

  /// The content version it was written by.
  final int version;

  /// Raised by one on every write; the rules hold the plaintext copy to the
  /// stored one plus one.
  final int rev;

  /// "Let the coach run my plan": proactive turns and authored weeks. Off
  /// until the person turns it on.
  final bool runsPlan;

  /// "Share my habits with the coach". Off until turned on.
  final bool seesHabits;

  /// The habits wording last agreed to; findings go from [coachHabitsWords].
  final int habitsWords;

  /// "Share calendar busy times with your coach". Off until turned on.
  final bool seesCalendar;

  /// "Share my mood and what drives it". Off until turned on. An older build
  /// that rewrites the state drops it, which turns sharing off.
  final bool seesMood;

  /// The mood wording last agreed to; nothing goes below [coachMoodWords].
  final int moodWords;
  final List<AuthoredWeek> weeks;
  final List<MemoryNote> memory;
  final int nextMemory;
  final IntakeState intake;
  final List<LedgerEntry> ledger;

  /// The last day the ledger closed.
  final DateTime? closedThrough;
  final List<MedalAward> medals;
  final List<VerdictRecord> verdicts;
  final List<CommendationRecord> commendations;

  /// High-water marks: kept even if the logs behind them are deleted.
  final int longestStreak;
  final int bestLevel;
  final List<MealRecord> meals;
  final List<PurchaseRecord> purchases;
  final int nextPurchase;
  final List<PendingCheckIn> checkIns;
  final List<MoveRecord> moves;

  /// The last time the person opened Train or the coach spoke.
  final DateTime? lastContactAt;

  /// When [runsPlan] was first turned on: blocks count from here.
  final DateTime? takenOverAt;

  /// The coach's words for the notice when the person goes quiet; the
  /// device's own when null.
  final String? quietNotice;

  /// The applied actions that can still be undone, oldest first.
  final List<UndoRecord> undos;
  final int nextUndo;

  /// Workouts Health recorded since the ledger began, oldest first.
  final List<WorkoutRecord> workouts;
  final int nextWorkout;
  final List<Commitment> commitments;
  final int nextCommitment;

  /// The coach's current block, replaced whole by the next set_block.
  final TrainingBlock? block;

  /// Append-only: every re-test result, whatever block set it.
  final List<RetestResult> retestResults;
  final int nextRetest;

  /// From the least to the most recently used ([withFood], [usedFood]).
  final List<Food> foods;

  /// The photos sent, oldest first.
  final List<AlbumPhoto> album;
  final int nextPhoto;

  /// By habit id. One whose food is gone is kept, and is no usual until the
  /// food is back ([usualOf]).
  final Map<String, Usual> usuals;

  /// The habits whose taps the coach may not see.
  final Set<String> unshared;

  /// What goes with one of [habit]; null when nothing does.
  ({Usual usual, Food food})? usualOf(String habit) {
    final Usual? u = usuals[habit];
    final Food? f = u == null ? null : foodNamed(foods, u.food);
    return u == null || f == null ? null : (usual: u, food: f);
  }

  /// The album with each of [docs] in it, new ones numbered on from the
  /// last. One already there keeps its id.
  CoachState withPhotos(Iterable<String> docs, DateTime at) {
    final List<String> fresh = <String>[
      for (final String d in docs)
        if (!album.any((AlbumPhoto p) => p.doc == d)) d,
    ];
    if (fresh.isEmpty) return this;
    return copyWith(
      album: fittingAlbum(<AlbumPhoto>[
        ...album,
        for (final (int i, String d) in fresh.indexed)
          AlbumPhoto(id: 'f${nextPhoto + i}', doc: d, at: at),
      ]),
      nextPhoto: nextPhoto + fresh.length,
    );
  }

  /// Without the photo in document [doc], nor an undo that holds its note.
  CoachState withoutPhoto(String doc) => copyWith(
    album: <AlbumPhoto>[
      for (final AlbumPhoto p in album)
        if (p.doc != doc) p,
    ],
    undos: <UndoRecord>[
      for (final UndoRecord u in undos)
        if (!jsonEncode(u.changes['album']).contains(jsonEncode(doc))) u,
    ],
  );

  CoachState copyWith({
    int? version,
    int? rev,
    bool? runsPlan,
    bool? seesHabits,
    int? habitsWords,
    bool? seesCalendar,
    bool? seesMood,
    int? moodWords,
    List<AuthoredWeek>? weeks,
    List<MemoryNote>? memory,
    int? nextMemory,
    IntakeState? intake,
    List<LedgerEntry>? ledger,
    DateTime? closedThrough,
    List<MedalAward>? medals,
    List<VerdictRecord>? verdicts,
    List<CommendationRecord>? commendations,
    int? longestStreak,
    int? bestLevel,
    List<MealRecord>? meals,
    List<PurchaseRecord>? purchases,
    int? nextPurchase,
    List<PendingCheckIn>? checkIns,
    List<MoveRecord>? moves,
    DateTime? lastContactAt,
    DateTime? takenOverAt,
    String? quietNotice,
    List<UndoRecord>? undos,
    int? nextUndo,
    List<WorkoutRecord>? workouts,
    int? nextWorkout,
    List<Commitment>? commitments,
    int? nextCommitment,
    TrainingBlock? block,
    List<RetestResult>? retestResults,
    int? nextRetest,
    List<Food>? foods,
    List<AlbumPhoto>? album,
    int? nextPhoto,
    Map<String, Usual>? usuals,
    Set<String>? unshared,
  }) => CoachState(
    version: version ?? this.version,
    rev: rev ?? this.rev,
    runsPlan: runsPlan ?? this.runsPlan,
    seesHabits: seesHabits ?? this.seesHabits,
    habitsWords: habitsWords ?? this.habitsWords,
    seesCalendar: seesCalendar ?? this.seesCalendar,
    seesMood: seesMood ?? this.seesMood,
    moodWords: moodWords ?? this.moodWords,
    weeks: weeks ?? this.weeks,
    memory: memory ?? this.memory,
    nextMemory: nextMemory ?? this.nextMemory,
    intake: intake ?? this.intake,
    ledger: ledger ?? this.ledger,
    closedThrough: closedThrough ?? this.closedThrough,
    medals: medals ?? this.medals,
    verdicts: verdicts ?? this.verdicts,
    commendations: commendations ?? this.commendations,
    longestStreak: longestStreak ?? this.longestStreak,
    bestLevel: bestLevel ?? this.bestLevel,
    meals: meals ?? this.meals,
    purchases: purchases ?? this.purchases,
    nextPurchase: nextPurchase ?? this.nextPurchase,
    checkIns: checkIns ?? this.checkIns,
    moves: moves ?? this.moves,
    lastContactAt: lastContactAt ?? this.lastContactAt,
    takenOverAt: takenOverAt ?? this.takenOverAt,
    quietNotice: quietNotice ?? this.quietNotice,
    undos: undos ?? this.undos,
    nextUndo: nextUndo ?? this.nextUndo,
    workouts: workouts ?? this.workouts,
    nextWorkout: nextWorkout ?? this.nextWorkout,
    commitments: commitments ?? this.commitments,
    nextCommitment: nextCommitment ?? this.nextCommitment,
    block: block ?? this.block,
    retestResults: retestResults ?? this.retestResults,
    nextRetest: nextRetest ?? this.nextRetest,
    foods: foods ?? this.foods,
    album: album ?? this.album,
    nextPhoto: nextPhoto ?? this.nextPhoto,
    usuals: usuals ?? this.usuals,
    unshared: unshared ?? this.unshared,
  );

  /// Whether this build may write it back.
  bool get writable => version <= coachStateVersion;

  Map<String, Object?> toJson() => <String, Object?>{
    'v': version,
    'rev': rev,
    'runsPlan': runsPlan,
    'seesHabits': seesHabits,
    if (habitsWords > 0) 'habitsWords': habitsWords,
    if (seesCalendar) 'seesCalendar': true,
    if (seesMood) 'seesMood': true,
    if (moodWords > 0) 'moodWords': moodWords,
    'weeks': <Object?>[for (final AuthoredWeek w in weeks) w.toJson()],
    'memory': <Object?>[for (final MemoryNote n in memory) n.toJson()],
    'nextMemory': nextMemory,
    'intake': intake.toJson(),
    'ledger': <Object?>[for (final LedgerEntry e in ledger) e.toJson()],
    if (closedThrough != null) 'closedThrough': dayOut(closedThrough!),
    'medals': <Object?>[for (final MedalAward a in medals) a.toJson()],
    'verdicts': <Object?>[for (final VerdictRecord v in verdicts) v.toJson()],
    'commendations': <Object?>[
      for (final CommendationRecord c in commendations) c.toJson(),
    ],
    'longestStreak': longestStreak,
    'bestLevel': bestLevel,
    'meals': <Object?>[for (final MealRecord m in meals) m.toJson()],
    'purchases': <Object?>[
      for (final PurchaseRecord p in purchases) p.toJson(),
    ],
    'nextPurchase': nextPurchase,
    'checkIns': <Object?>[for (final PendingCheckIn c in checkIns) c.toJson()],
    'moves': <Object?>[for (final MoveRecord m in moves) m.toJson()],
    if (lastContactAt != null) 'lastContactAt': instantOut(lastContactAt!),
    if (takenOverAt != null) 'takenOverAt': instantOut(takenOverAt!),
    'quietNotice': ?quietNotice,
    if (undos.isNotEmpty)
      'undos': <Object?>[for (final UndoRecord u in undos) u.toJson()],
    'nextUndo': nextUndo,
    'workouts': <Object?>[for (final WorkoutRecord w in workouts) w.toJson()],
    'nextWorkout': nextWorkout,
    'commitments': <Object?>[
      for (final Commitment c in commitments) c.toJson(),
    ],
    'nextCommitment': nextCommitment,
    if (block != null) 'block': block!.toJson(),
    if (retestResults.isNotEmpty)
      'retestResults': <Object?>[
        for (final RetestResult r in retestResults) r.toJson(),
      ],
    if (nextRetest > 1) 'nextRetest': nextRetest,
    if (foods.isNotEmpty)
      'foods': <Object?>[for (final Food f in foods) f.toJson()],
    if (album.isNotEmpty)
      'album': <Object?>[for (final AlbumPhoto p in album) p.toJson()],
    if (nextPhoto > 1) 'nextPhoto': nextPhoto,
    if (usuals.isNotEmpty)
      'usuals': <String, Object?>{
        for (final MapEntry<String, Usual> e in usuals.entries)
          e.key: e.value.toJson(),
      },
    if (unshared.isNotEmpty) 'unshared': unshared.toList()..sort(),
  };

  /// Never throws; whatever will not read reads as empty.
  static CoachState fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    return CoachState(
      version: intIn(m['v'], 1, 1 << 20) ?? coachStateVersion,
      rev: intIn(m['rev'], 0, 1 << 40) ?? 0,
      runsPlan: m['runsPlan'] == true,
      seesHabits: m['seesHabits'] == true,
      habitsWords: intIn(m['habitsWords'], 0, 1000) ?? 0,
      seesCalendar: m['seesCalendar'] == true,
      seesMood: m['seesMood'] == true,
      moodWords: intIn(m['moodWords'], 0, 1000) ?? 0,
      weeks: listOf<AuthoredWeek>(
        m['weeks'],
        AuthoredWeek.fromJson,
        max: maxAuthoredWeeks,
      ),
      memory: listOf<MemoryNote>(
        m['memory'],
        MemoryNote.fromJson,
        max: maxMemory,
      ),
      nextMemory: intIn(m['nextMemory'], 1, 999999) ?? 1,
      intake: IntakeState.fromJson(m['intake']),
      ledger: listOf<LedgerEntry>(
        m['ledger'],
        LedgerEntry.fromJson,
        max: maxLedger,
      ),
      closedThrough: dayIn(m['closedThrough']),
      medals: listOf<MedalAward>(
        m['medals'],
        MedalAward.fromJson,
        max: maxMedals,
      ),
      verdicts: listOf<VerdictRecord>(
        m['verdicts'],
        VerdictRecord.fromJson,
        max: maxVerdicts,
      ),
      commendations: listOf<CommendationRecord>(
        m['commendations'],
        CommendationRecord.fromJson,
        max: maxCommendations,
      ),
      longestStreak: intIn(m['longestStreak'], 0, 10000) ?? 0,
      bestLevel: intIn(m['bestLevel'], 0, standingLevels.length - 1) ?? 0,
      meals: listOf<MealRecord>(m['meals'], MealRecord.fromJson, max: maxMeals),
      purchases: listOf<PurchaseRecord>(
        m['purchases'],
        PurchaseRecord.fromJson,
        max: maxPurchases,
      ),
      nextPurchase: intIn(m['nextPurchase'], 1, 999999) ?? 1,
      checkIns: listOf<PendingCheckIn>(
        m['checkIns'],
        PendingCheckIn.fromJson,
        max: maxCheckIns,
      ),
      moves: listOf<MoveRecord>(m['moves'], MoveRecord.fromJson, max: maxMoves),
      lastContactAt: instantIn(m['lastContactAt']),
      takenOverAt: instantIn(m['takenOverAt']),
      quietNotice: textIn(m['quietNotice'], maxNotice),
      undos: listOf<UndoRecord>(m['undos'], UndoRecord.fromJson, max: maxUndos),
      nextUndo: intIn(m['nextUndo'], 1, 999999) ?? 1,
      workouts: listOf<WorkoutRecord>(
        m['workouts'],
        WorkoutRecord.fromJson,
        max: maxWorkouts,
      ),
      nextWorkout: intIn(m['nextWorkout'], 1, 999999) ?? 1,
      commitments: listOf<Commitment>(
        m['commitments'],
        Commitment.fromJson,
        max: maxCommitments,
      ),
      nextCommitment: intIn(m['nextCommitment'], 1, 999999) ?? 1,
      block: TrainingBlock.fromJson(m['block']),
      retestResults: listOf<RetestResult>(
        m['retestResults'],
        RetestResult.fromJson,
        max: maxRetestResults,
      ),
      nextRetest: intIn(m['nextRetest'], 1, 999999) ?? 1,
      foods: listOf<Food>(m['foods'], Food.fromJson, max: maxFoods),
      album: listOf<AlbumPhoto>(m['album'], AlbumPhoto.fromJson, max: maxAlbum),
      nextPhoto: intIn(m['nextPhoto'], 1, 999999) ?? 1,
      usuals: <String, Usual>{
        for (final MapEntry<String, Object?> e in mapIn(m['usuals']).entries)
          e.key: ?Usual.fromJson(e.value),
      },
      unshared: listOf<String>(
        m['unshared'],
        (Object? id) => textIn(id, 128),
      ).toSet(),
    );
  }
}
