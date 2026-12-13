import 'dart:convert';

import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/day_note.dart' show dayKey, parseDayKey;
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/feedback.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/supermarket.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/programme.dart' show programmeWeeks;

// Train's two collections, both born sealed: `ownerID` and `createdAt` stay
// plaintext for the queries and the rules; everything else exists only inside
// the envelope, so these readers are its only guard. Instants are UTC ms, as a
// check-in's `promptedAt`; a local day (`startedOn`, `plannedFor`) is its
// `yyyy-MM-dd` key, as a day note's, so it names the same day after the
// person crosses a time zone.

const String trainingProfilesCollection = 'trainingProfiles';
const String trainingSessionsCollection = 'trainingSessions';

// Profiles from before the screen was removed carry `gate`, `pacingFrom`
// and `pacingSeen`; they are read past. `gate` is still written, as builds
// from then read no profile without it. The week-set instant keeps the
// `screenedAt` name, which it shared with the screen's time.
const String gateField = 'gate';
const String weekSetAtField = 'screenedAt';
const String startWeekField = 'startWeek';
const String startedOnField = 'startedOn';
const String birthYearField = 'birthYear';
const String restingHrField = 'restingHr';
const String bodyKgField = 'bodyKg';
const String trainAtMinuteField = 'trainAtMinute';
const String weekdaysField = 'weekdays';
const String equipmentField = 'equipment';
const String cardioField = 'cardio';
const String notifyField = 'notify';
const String coachSeesHealthField = 'coachSeesHealth';
const String coachHealthSeenField = 'coachHealthSeen';
const String liftsInPoundsField = 'liftsInPounds';
const String kitField = 'kit';
const String householdNameField = 'householdName';
const String buyingField = 'buying';
const String foodBudgetField = 'foodBudget';
const String supermarketField = 'supermarket';
// The switches that are off, so a profile without the field has all on.
const String householdShareOffField = 'householdShareOff';
const String householdShareSeenField = 'householdShareSeen';

const String sessionKeyField = 'sessionKey';
const String plannedForField = 'plannedFor';
const String sessionOutcomeField = 'outcome';
const String loggedAtField = 'loggedAt';
const String effortField = 'effort';
const String feltAfterField = 'feltAfter';
const String feltNextDayField = 'feltNextDay';
const String feltNextDayAtField = 'feltNextDayAt';
const String sessionNoteField = 'note';
const String servedField = 'served';
const String sessionRefField = 'ref';
const String makesUpField = 'makesUp';
const String resultsField = 'results';

/// The most a log's sealed content may encode to; the rules refuse more.
const int maxLogContentBytes = 4000;
const String heartField = 'hr';
const String feedbackField = 'fb';
const String breachesField = 'br';
const String startedAtField = 't0';
const String timelineField = 'tl';

const int minBirthYear = 1900;
const int maxBirthYear = 2100;
const int minRestingHr = 25;
const int maxRestingHr = 150;
const double minBodyKg = 20;
const double maxBodyKg = 400;
const int minutesPerDay = 24 * 60;

/// Borg's scale.
const int minEffort = 6;
const int maxEffort = 20;

T? _byName<T extends Enum>(List<T> values, Object? value) =>
    value is String ? values.where((T v) => v.name == value).firstOrNull : null;

DateTime? _day(Object? value) => value is String ? parseDayKey(value) : null;

int? _intIn(Object? value, int min, int max) =>
    value is int && value >= min && value <= max ? value : null;

double? _doubleIn(Object? value, double min, double max) {
  if (value is! num) return null;
  final double v = value.toDouble();
  return v.isFinite && v >= min && v <= max ? v : null;
}

Set<T> _names<T extends Enum>(List<T> values, Object? value) => <T>{
  if (value is List<Object?>)
    for (final Object? name in value) ?_byName(values, name),
};

/// The profile's sealed content.
Map<String, Object?> trainingProfileContent(
  TrainingProfile p,
) => <String, Object?>{
  gateField: 'normal',
  weekSetAtField: p.weekSetAt.toUtc().millisecondsSinceEpoch,
  startedOnField: dayKey(p.startedOn),
  startWeekField: ?p.startWeek,
  birthYearField: p.birthYear,
  restingHrField: ?p.restingHr,
  bodyKgField: ?p.bodyKg,
  trainAtMinuteField: p.trainAtMinute,
  weekdaysField: (p.weekdays.toList()..sort()),
  equipmentField: <String>[for (final Equipment e in p.equipment) e.name],
  cardioField: p.cardio.name,
  notifyField: p.notify,
  coachSeesHealthField: p.coachSeesHealth,
  if (p.coachHealthSeen > 0) coachHealthSeenField: p.coachHealthSeen,
  if (p.liftsInPounds) liftsInPoundsField: true,
  if (p.kit case final KitLoads kit when !kit.isEmpty) kitField: kit.toJson(),
  householdNameField: ?p.householdName,
  buyingField: ?p.buying?.name,
  foodBudgetField: ?p.foodBudget?.toJson(),
  supermarketField: ?p.supermarket?.name,
  if (HouseholdShare.values.where((s) => !p.householdShares.contains(s))
      case final Iterable<HouseholdShare> off when off.isNotEmpty)
    householdShareOffField: <String>[
      for (final HouseholdShare s in off) s.name,
    ],
  if (p.householdShareSeen > 0) householdShareSeenField: p.householdShareSeen,
};

/// Never throws. Null when the start day or the birth year will not read:
/// without them there is no programme. Any other missing or out-of-range
/// value reads as the default.
TrainingProfile? readTrainingProfile(Map<String, Object?> content) {
  final DateTime? startedOn = _day(content[startedOnField]);
  final int? birthYear = _intIn(
    content[birthYearField],
    minBirthYear,
    maxBirthYear,
  );
  if (startedOn == null || birthYear == null) return null;
  final DateTime weekSetAt =
      readWrittenAt(content[weekSetAtField]) ?? startedOn;
  final TrainingProfile defaults = TrainingProfile(
    weekSetAt: weekSetAt,
    startedOn: startedOn,
    birthYear: birthYear,
  );
  final Object? weekdays = content[weekdaysField];
  final Set<int> days = <int>{
    if (weekdays is List<Object?>)
      for (final Object? d in weekdays) ?_intIn(d, 1, 7),
  };
  final Object? notify = content[notifyField];
  final Object? coachSeesHealth = content[coachSeesHealthField];
  final Object? startWeek = content[startWeekField];
  return TrainingProfile(
    weekSetAt: weekSetAt,
    startedOn: startedOn,
    birthYear: birthYear,
    startWeek: startWeek is int ? startWeek.clamp(1, programmeWeeks()) : null,
    restingHr: _intIn(content[restingHrField], minRestingHr, maxRestingHr),
    bodyKg: _doubleIn(content[bodyKgField], minBodyKg, maxBodyKg),
    trainAtMinute:
        _intIn(content[trainAtMinuteField], 0, minutesPerDay - 1) ??
        defaults.trainAtMinute,
    weekdays: days.isEmpty ? defaults.weekdays : days,
    equipment: _names(Equipment.values, content[equipmentField]),
    cardio:
        _byName(CardioActivity.values, content[cardioField]) ?? defaults.cardio,
    notify: notify is bool ? notify : defaults.notify,
    // Absent in profiles saved before the coach: off.
    coachSeesHealth: coachSeesHealth == true,
    coachHealthSeen: _intIn(content[coachHealthSeenField], 0, 100) ?? 0,
    liftsInPounds: content[liftsInPoundsField] == true,
    kit: switch (KitLoads.fromJson(content[kitField])) {
      KitLoads(isEmpty: true) => null,
      final KitLoads kit => kit,
    },
    householdName: switch (content[householdNameField]) {
      final String n
          when n.trim().isNotEmpty && n.trim().length <= householdNameMax =>
        n.trim(),
      _ => null,
    },
    buying: BuyingLevel.read(content[buyingField]),
    foodBudget: FoodBudget.read(content[foodBudgetField]),
    supermarket: Supermarket.read(content[supermarketField]),
    householdShares: switch (_names(
      HouseholdShare.values,
      content[householdShareOffField],
    )) {
      final Set<HouseholdShare> off => <HouseholdShare>[
        for (final HouseholdShare s in HouseholdShare.values)
          if (!off.contains(s)) s,
      ],
    },
    householdShareSeen: _intIn(content[householdShareSeenField], 0, 100) ?? 0,
  );
}

/// A logged session's sealed content: the log, and two fields [SessionLog]
/// does not carry, the time zone when it was logged and when the next-day
/// answer came.
class SessionLogContent {
  const SessionLogContent(this.log, {this.zone, this.feltNextDayAt});

  final SessionLog log;

  /// The device's IANA time zone when the session was logged.
  final String? zone;
  final DateTime? feltNextDayAt;

  /// The content, fitted to [maxLogContentBytes]: past it the timeline goes,
  /// then the breaches, then the snapshot's cues, its step names (the ids
  /// stay), its why and its steps' moves, and then the note is cut. A log
  /// still too long with no note left loses its steps' planned loads (the
  /// sets logged keep the loads used), then their zones, then their rests.
  /// The snapshot never holds the steps' bounds: they are the plan's.
  Map<String, Object?> toMap() {
    final Map<String, Object?>? served = log.served?.forLog.toJson();
    final Map<String, Object?> m = _map(served);
    void dropSteps(String key) {
      if (served != null) _dropStepKey(served, key);
    }

    final List<void Function()> drops = <void Function()>[
      () => m
        ..remove(startedAtField)
        ..remove(timelineField),
      () => m.remove(breachesField),
      () => dropSteps('cue'),
      () => dropSteps('name'),
      () => (served?['spec'] as Map<String, Object?>?)?.remove('why'),
      () => dropSteps('moves'),
      () => _cutNote(m),
      () => dropSteps('kg'),
      () => dropSteps('zone'),
      () => dropSteps('restSec'),
    ];
    for (final void Function() drop in drops) {
      if (_fits(m)) break;
      drop();
    }
    return m;
  }

  // The note cut to what fits, whole characters kept; removed when none
  // does.
  void _cutNote(Map<String, Object?> m) {
    final String? note = log.note;
    if (note == null) return;
    final List<int> noteBytes = utf8.encode(note);
    int keep = noteBytes.length;
    while (!_fits(m)) {
      keep -= _bytes(m) - maxLogContentBytes;
      // Back to a character boundary: a continuation byte is 10xxxxxx.
      while (keep > 0 && (noteBytes[keep] & 0xC0) == 0x80) {
        keep--;
      }
      if (keep <= 0) {
        m.remove(sessionNoteField);
        return;
      }
      m[sessionNoteField] = utf8.decode(noteBytes.sublist(0, keep));
    }
  }

  static int _bytes(Map<String, Object?> m) =>
      utf8.encode(jsonEncode(m)).length;

  static bool _fits(Map<String, Object?> m) => _bytes(m) <= maxLogContentBytes;

  static void _dropStepKey(Map<String, Object?> served, String key) {
    final Object? spec = served['spec'];
    if (spec is! Map<String, Object?>) return;
    void drop(Object? steps) {
      if (steps is! List) return;
      for (final Object? s in steps) {
        if (s is Map<String, Object?>) s.remove(key);
      }
    }

    drop(spec['warmup']);
    drop(spec['cooldown']);
    final Object? groups = spec['groups'];
    if (groups is List) {
      for (final Object? g in groups) {
        if (g is Map<String, Object?>) drop(g['steps']);
      }
    }
  }

  Map<String, Object?> _map(Map<String, Object?>? served) => <String, Object?>{
    sessionKeyField: log.sessionKey,
    plannedForField: dayKey(log.plannedFor),
    sessionOutcomeField: log.outcome.name,
    loggedAtField: ?log.loggedAt?.toUtc().millisecondsSinceEpoch,
    effortField: ?log.effort,
    feltAfterField: ?log.feltAfter?.name,
    feltNextDayField: ?log.feltNextDay?.name,
    feltNextDayAtField: ?feltNextDayAt?.toUtc().millisecondsSinceEpoch,
    sessionNoteField: ?log.note,
    zoneField: ?zone,
    servedField: ?served,
    sessionRefField: ?log.ref,
    makesUpField: ?log.makesUp,
    if (log.results.isNotEmpty)
      resultsField: <Map<String, Object?>>[
        for (final SetLog r in log.results.take(maxSetResults)) r.toJson(),
      ],
    heartField: ?log.heart?.toJson(),
    if (log.feedback case final SessionFeedback f when !f.isEmpty)
      feedbackField: f.toStored(),
    if (log.breaches.isNotEmpty)
      breachesField: <Map<String, Object?>>[
        for (final BreachRecord b in log.breaches.take(maxLogBreaches))
          b.toJson(),
      ],
    startedAtField: ?log.startedAt?.toUtc().millisecondsSinceEpoch,
    if (log.timeline.isNotEmpty) timelineField: StepMark.toStored(log.timeline),
  };

  /// Never throws. Null when the session's key, day or outcome will not
  /// read; any other bad value reads as absent.
  static SessionLogContent? read(String id, Map<String, Object?> content) {
    final Object? key = content[sessionKeyField];
    final DateTime? plannedFor = _day(content[plannedForField]);
    final SessionOutcome? outcome = _byName(
      SessionOutcome.values,
      content[sessionOutcomeField],
    );
    if (key is! String || key.isEmpty || plannedFor == null) return null;
    if (outcome == null) return null;
    final Object? note = content[sessionNoteField];
    return SessionLogContent(
      SessionLog(
        id: id,
        sessionKey: key,
        plannedFor: plannedFor,
        outcome: outcome,
        loggedAt: readWrittenAt(content[loggedAtField]),
        effort: _intIn(content[effortField], minEffort, maxEffort),
        feltAfter: _byName(Felt.values, content[feltAfterField]),
        feltNextDay: _byName(Felt.values, content[feltNextDayField]),
        note: note is String && note.trim().isNotEmpty ? note : null,
        served: SessionSnapshot.fromJson(content[servedField]),
        ref: _ref(content[sessionRefField]),
        makesUp: _ref(content[makesUpField]),
        results: <SetLog>[
          if (content[resultsField] case final List<Object?> raw)
            for (final Object? r in raw.take(maxSetResults))
              ?SetLog.fromJson(r),
        ],
        heart: SessionHeart.fromJson(content[heartField]),
        feedback: SessionFeedback.fromStored(content[feedbackField]),
        breaches: <BreachRecord>[
          if (content[breachesField] case final List<Object?> raw)
            for (final Object? b in raw.take(maxLogBreaches))
              ?BreachRecord.fromJson(b),
        ],
        startedAt: readWrittenAt(content[startedAtField]),
        timeline: StepMark.fromStored(content[timelineField]),
      ),
      zone: readZone(content[zoneField]),
      feltNextDayAt: readWrittenAt(content[feltNextDayAtField]),
    );
  }
}

String? _ref(Object? value) =>
    SessionRef.parse(value) == null ? null : value! as String;
