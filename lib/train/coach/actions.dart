// What the coach's reply asks the device to do (docs/fitness/coach-contract.md,
// "Actions"). The server cannot read or write the journal, so every change to
// the plan, memory, intake or rewards is an action the device checks and
// applies. This file reads each one and runs the checks that need no state;
// the checks against the stored plan, memory and ledger are the applier's.

import 'package:tracker/data/day.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/food/counts.dart' show countOf;
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/coach/intake_bank.dart'
    show dairyFreeId, dairyFreeYes;
import 'package:tracker/train/kitchen/child_food.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/plan_check.dart';
import 'package:tracker/train/loads.dart';

/// The most actions one reply may carry; the rest are refused.
const int maxActionsPerReply = 12;
const int maxReplyMessage = 1500;

/// Days ahead the coach may place or move a session to.
const int planAheadDays = 13;

enum MemoryTopic {
  health,
  injury,
  body,
  food,
  schedule,
  preference,
  life,
  goal,
  other,
}

enum CheckInTopic { session, week, food, general }

/// A week's letter grade; no E.
enum Grade {
  a,
  b,
  c,
  d,
  f;

  String get letter => name.toUpperCase();

  static Grade? read(Object? value) =>
      values.where((Grade g) => g.letter == value).firstOrNull;
}

sealed class CoachAction {
  const CoachAction();

  String get type;

  Map<String, Object?> toJson();

  /// Every action type, as the reply names it.
  static const List<String> types = <String>[
    'set_week',
    'move_session',
    'skip_session',
    'swap_exercise',
    'adjust_dose',
    'log_meal',
    'fix_meal',
    'save_food',
    'save_batch',
    'note_photo',
    'remember',
    'forget',
    'ask_intake',
    'commend',
    'weekly_verdict',
    'write_off_owed',
    'suggest_purchase',
    'schedule_check_in',
    'notify',
    'credit_workout',
    'commit',
    'set_block',
    'record_retest',
    'end_session',
    'decide',
    'mark_stale',
    'log_habit',
    'log_weight',
    'kitchen_set',
    'kitchen_add',
    'kitchen_use',
    'set_meal_plan',
    'cooked',
  ];

  /// The action [json] describes, or a [RefusedAction] saying why not.
  /// Never throws. An unknown type is refused as `unknown_type`, never fatal
  /// to the rest of the reply.
  static CoachAction read(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? type = m['type'];
    if (type is! String) return const RefusedAction('?', 'shape');
    final CoachAction? action = switch (type) {
      'set_week' => SetWeek._read(m),
      'move_session' => MoveSession._read(m),
      'skip_session' => SkipSession._read(m),
      'swap_exercise' => SwapExercise._read(m),
      'adjust_dose' => AdjustDose._read(m),
      'log_meal' => LogMeal._read(m),
      'fix_meal' => FixMeal._read(m),
      'save_food' => SaveFood._read(m),
      'save_batch' => SaveBatch._read(m),
      'note_photo' => NotePhoto._read(m),
      'remember' => Remember._read(m),
      'forget' => Forget._read(m),
      'ask_intake' => AskIntake._read(m),
      'commend' => Commend._read(m),
      'weekly_verdict' => WeeklyVerdict._read(m),
      'write_off_owed' => WriteOffOwed._read(m),
      'suggest_purchase' => SuggestPurchase._read(m),
      'schedule_check_in' => ScheduleCheckIn._read(m),
      'notify' => Notify._read(m),
      'credit_workout' => CreditWorkout._read(m),
      'commit' => Commit._read(m),
      'set_block' => SetBlock._read(m),
      'record_retest' => RecordRetest._read(m),
      'end_session' => EndSession._read(m),
      'decide' => Decide._read(m),
      'mark_stale' => MarkStale._read(m),
      'log_habit' => LogHabit._read(m),
      'log_weight' => LogWeight._read(m),
      'kitchen_set' => KitchenSet._read(m),
      'kitchen_add' => KitchenAdd._read(m),
      'kitchen_use' => KitchenUse._read(m),
      'set_meal_plan' => SetMealPlan._read(m),
      'cooked' => Cooked._read(m),
      _ => const RefusedAction('?', 'unknown_type'),
    };
    return action ?? RefusedAction(type, 'shape');
  }
}

/// An action that did not read: its type as given and a reason code.
final class RefusedAction extends CoachAction {
  const RefusedAction(this.type, this.reason);

  @override
  final String type;
  final String reason;

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'refused': reason,
  };
}

/// One session placed by `set_week`.
class PlacedSession {
  const PlacedSession(this.day, this.session);

  final DateTime day;
  final SessionSpec session;

  Map<String, Object?> toJson() => <String, Object?>{
    'day': dayKey(day),
    'session': session.toJson(),
  };

  static PlacedSession? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final DateTime? day = dayIn(m['day']);
    final SessionSpec? s = SessionSpec.fromJson(m['session']);
    return day == null || s == null ? null : PlacedSession(day, s);
  }
}

/// The coach's plan for one Monday-to-Sunday week from today on: it
/// replaces every session of that week on today or later, and leaves past
/// days alone.
final class SetWeek extends CoachAction {
  const SetWeek({
    required this.weekStart,
    required this.sessions,
    required this.why,
  });

  final DateTime weekStart;
  final List<PlacedSession> sessions;
  final String why;

  @override
  String get type => 'set_week';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'weekStart': dayKey(weekStart),
    'sessions': <Map<String, Object?>>[
      for (final PlacedSession s in sessions) s.toJson(),
    ],
    'why': why,
  };

  static SetWeek? _read(Map<String, Object?> m) {
    final DateTime? start = dayIn(m['weekStart']);
    final String? why = textIn(m['why'], 400);
    final Object? raw = m['sessions'];
    if (start == null || why == null || raw is! List || raw.length > 14) {
      return null;
    }
    final List<PlacedSession> sessions = <PlacedSession>[];
    for (final Object? s in raw) {
      final PlacedSession? p = PlacedSession.fromJson(s);
      if (p == null) return null;
      sessions.add(p);
    }
    return SetWeek(weekStart: start, sessions: sessions, why: why);
  }
}

final class MoveSession extends CoachAction {
  const MoveSession({required this.session, required this.to});

  final SessionRef session;
  final DateTime to;

  @override
  String get type => 'move_session';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'session': '$session',
    'to': dayKey(to),
  };

  static MoveSession? _read(Map<String, Object?> m) {
    final SessionRef? s = SessionRef.parse(m['session']);
    final DateTime? to = dayIn(m['to']);
    return s == null || to == null ? null : MoveSession(session: s, to: to);
  }
}

/// Takes a session off the plan. `owed` true leaves it owed until made up
/// or written off; false excuses it (ill, travelling), costing no standing.
final class SkipSession extends CoachAction {
  const SkipSession({
    required this.session,
    required this.owed,
    required this.why,
  });

  final SessionRef session;
  final bool owed;
  final String why;

  @override
  String get type => 'skip_session';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'session': '$session',
    'owed': owed,
    'why': why,
  };

  static SkipSession? _read(Map<String, Object?> m) {
    final SessionRef? s = SessionRef.parse(m['session']);
    final Object? owed = m['owed'];
    final String? why = textIn(m['why'], 200);
    if (s == null || owed is! bool || why == null) return null;
    return SkipSession(session: s, owed: owed, why: why);
  }
}

final class SwapExercise extends CoachAction {
  const SwapExercise({
    required this.session,
    required this.from,
    required this.to,
  });

  final SessionRef session;
  final String from;
  final String to;

  @override
  String get type => 'swap_exercise';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'session': '$session',
    'from': from,
    'to': to,
  };

  static SwapExercise? _read(Map<String, Object?> m) {
    final SessionRef? s = SessionRef.parse(m['session']);
    final Object? from = m['from'];
    final Object? to = m['to'];
    if (s == null || from is! String || to is! String) return null;
    if (!variantIdPattern.hasMatch(from) || !variantIdPattern.hasMatch(to)) {
      return null;
    }
    return SwapExercise(session: s, from: from, to: to);
  }
}

/// New doses for one step of one session, by its index in
/// [SessionSpec.steps]; `rounds` applies to the step's group, and each
/// range `bounds` names replaces the step's, the others kept.
final class AdjustDose extends CoachAction {
  const AdjustDose({
    required this.session,
    required this.step,
    this.sets,
    this.reps,
    this.restSec,
    this.seconds,
    this.zone,
    this.rounds,
    this.kg,
    this.bounds,
    this.unread,
  });

  final SessionRef session;
  final int step;
  final int? sets;
  final String? reps;
  final int? restSec;
  final int? seconds;
  final Zone? zone;
  final int? rounds;

  /// The load of one implement, in kilograms.
  final double? kg;
  final StepBounds? bounds;

  /// The refusal for a load or bounds given that did not read (`load`,
  /// `bounds`): [checkAction] returns it. Never written.
  final String? unread;

  @override
  String get type => 'adjust_dose';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'session': '$session',
    'step': step,
    'sets': ?sets,
    'reps': ?reps,
    'restSec': ?restSec,
    'seconds': ?seconds,
    'zone': ?zone?.toJson(),
    'rounds': ?rounds,
    if (kg case final double k) 'kg': (k * 100).round() / 100,
    'bounds': ?bounds?.toJson(),
  };

  static AdjustDose? _read(Map<String, Object?> m) {
    final SessionRef? s = SessionRef.parse(m['session']);
    final int? step = intIn(m['step'], 0, maxSessionSteps - 1);
    if (s == null || step == null) return null;
    final Object? reps = m['reps'];
    final double? kg = stepKgIn(m['kg']);
    final StepBounds? bounds = StepBounds.fromJson(m['bounds']);
    final AdjustDose a = AdjustDose(
      session: s,
      step: step,
      sets: intIn(m['sets'], 1, 6),
      reps: reps is String && repsInBounds(reps) ? reps : null,
      restSec: intIn(m['restSec'], 0, 600),
      seconds: intIn(m['seconds'], 10, maxStepSeconds),
      zone: Zone.fromJson(m['zone']),
      rounds: intIn(m['rounds'], 1, 12),
      kg: kg,
      bounds: bounds,
      unread: m['kg'] != null && kg == null
          ? 'load'
          : m['bounds'] != null && bounds == null
          ? 'bounds'
          : null,
    );
    // A field given but out of bounds refuses the whole action, as does an
    // action that changes nothing.
    for (final (String k, Object? v) in <(String, Object?)>[
      ('sets', a.sets),
      ('reps', a.reps),
      ('restSec', a.restSec),
      ('seconds', a.seconds),
      ('zone', a.zone),
      ('rounds', a.rounds),
    ]) {
      if (m[k] != null && v == null) return null;
    }
    final bool any = <Object?>[
      a.sets,
      a.reps,
      a.restSec,
      a.seconds,
      a.zone,
      a.rounds,
      a.kg,
      a.bounds,
      a.unread,
    ].any((Object? v) => v != null);
    return any ? a : null;
  }
}

/// A meal for the food log: either [items], whose figures the device works
/// out, or the older shape of words and at most two figures.
final class LogMeal extends CoachAction {
  const LogMeal({
    required this.day,
    required this.text,
    this.time,
    this.proteinG,
    this.kcal,
    this.items,
  });

  final DateTime day;

  /// "HH:mm", local.
  final String? time;
  final String text;
  final int? proteinG;
  final int? kcal;

  /// 1 to [maxMealItems]; [proteinG] and [kcal] are then null.
  final List<MealItemSpec>? items;

  @override
  String get type => 'log_meal';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'day': dayKey(day),
    'time': ?time,
    'text': text,
    'proteinG': ?proteinG,
    'kcal': ?kcal,
    if (items case final List<MealItemSpec> list)
      'items': <Object?>[for (final MealItemSpec i in list) i.toJson()],
  };

  static LogMeal? _read(Map<String, Object?> m) {
    final DateTime? day = dayIn(m['day']);
    final String? text = textIn(m['text'], maxMealText);
    final Object? time = m['time'];
    if (day == null || text == null) return null;
    if (time != null && (time is! String || !mealTimePattern.hasMatch(time))) {
      return null;
    }
    final List<MealItemSpec>? items = MealItemSpec.listIn(m['items']);
    if (m['items'] != null && items == null) return null;
    final int? protein = intIn(m['proteinG'], 0, 400);
    final int? kcal = intIn(m['kcal'], 0, 8000);
    if (items == null &&
        ((m['proteinG'] != null && protein == null) ||
            (m['kcal'] != null && kcal == null))) {
      return null;
    }
    return LogMeal(
      day: day,
      time: time as String?,
      text: text,
      proteinG: items == null ? protein : null,
      kcal: items == null ? kcal : null,
      items: items,
    );
  }
}

/// Changes parts of a logged meal, or deletes it.
final class FixMeal extends CoachAction {
  const FixMeal({
    required this.meal,
    this.day,
    this.time,
    this.text,
    this.items,
    this.remove = false,
  });

  /// `e<n>`, from the request.
  final String meal;
  final DateTime? day;
  final String? time;
  final String? text;
  final List<MealItemSpec>? items;
  final bool remove;

  static final RegExp idPattern = RegExp(r'^e\d{1,3}$');

  @override
  String get type => 'fix_meal';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'meal': meal,
    if (day case final DateTime d) 'day': dayKey(d),
    'time': ?time,
    'text': ?text,
    if (items case final List<MealItemSpec> list)
      'items': <Object?>[for (final MealItemSpec i in list) i.toJson()],
    if (remove) 'remove': true,
  };

  static FixMeal? _read(Map<String, Object?> m) {
    final Object? meal = m['meal'];
    if (meal is! String || !idPattern.hasMatch(meal)) return null;
    final DateTime? day = dayIn(m['day']);
    final String? text = textIn(m['text'], maxMealText);
    final Object? time = m['time'];
    final List<MealItemSpec>? items = MealItemSpec.listIn(m['items']);
    if ((m['day'] != null && day == null) ||
        (m['text'] != null && text == null) ||
        (m['items'] != null && items == null) ||
        (items?.any((MealItemSpec i) => i.another) ?? false) ||
        (time != null &&
            (time is! String || !mealTimePattern.hasMatch(time)))) {
      return null;
    }
    final bool remove = m['remove'] == true;
    final bool changes =
        day != null || text != null || time != null || items != null;
    if (remove == changes) return null;
    return FixMeal(
      meal: meal,
      day: day,
      time: time as String?,
      text: text,
      items: items,
      remove: remove,
    );
  }
}

/// Saves a food, its figures given for [basis] and kept per 100.
final class SaveFood extends CoachAction {
  const SaveFood({
    required this.name,
    required this.unit,
    required this.basis,
    required this.nutrients,
    required this.source,
    this.brand,
    this.serving,
    this.pack,
    this.photo,
  });

  final String name;
  final String? brand;
  final FoodUnit unit;

  /// The amount, in [unit], the figures are for.
  final double basis;

  /// Null where the figures given did not read: [checkAction] refuses it.
  final Nutrients? nutrients;
  final double? serving;
  final double? pack;
  final FoodSource source;
  final String? photo;

  Nutrients? get per100 => nutrients?.scaled(100 / basis);

  @override
  String get type => 'save_food';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'name': name,
    'brand': ?brand,
    'unit': unit.name,
    'basis': numberOut(basis),
    'nutrients': nutrients?.toJson(),
    if (serving case final double v) 'serving': numberOut(v),
    if (pack case final double v) 'pack': numberOut(v),
    'source': source.name,
    'photo': ?photo,
  };

  static SaveFood? _read(Map<String, Object?> m) {
    final String? name = textIn(m['name'], maxFoodName);
    final String? brand = textIn(m['brand'], maxFoodBrand);
    final FoodUnit? unit = byName(FoodUnit.values, m['unit']);
    final double? basis = amountIn(m['basis'], maxFoodBasis);
    final FoodSource? source = byName(FoodSource.values, m['source']);
    final double? serving = amountIn(m['serving'], maxFoodAmount);
    final double? pack = amountIn(m['pack'], maxFoodAmount);
    final Object? photo = m['photo'];
    if (name == null ||
        unit == null ||
        basis == null ||
        source == null ||
        m['nutrients'] is! Map ||
        (m['brand'] != null && brand == null) ||
        (m['serving'] != null && serving == null) ||
        (m['pack'] != null && pack == null) ||
        (photo != null &&
            (photo is! String || !photoIdPattern.hasMatch(photo)))) {
      return null;
    }
    return SaveFood(
      name: name,
      brand: brand,
      unit: unit,
      basis: basis,
      nutrients: Nutrients.read(m['nutrients']),
      serving: serving,
      pack: pack,
      source: source,
      photo: photo as String?,
    );
  }
}

/// Saves a batch the person cooked as a food: [items] are what went in, and
/// the device adds them up and divides by what it made (`apply.dart`).
final class SaveBatch extends CoachAction {
  const SaveBatch({
    required this.name,
    required this.items,
    this.madeG,
    this.servings,
  });

  final String name;

  /// 1 to [maxBatchItems], each as a `log_meal` item, never `another`.
  final List<MealItemSpec> items;

  /// The whole batch cooked, in g.
  final double? madeG;

  /// 1 to [maxBatchServings]; at least one of it and [madeG].
  final int? servings;

  @override
  String get type => 'save_batch';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'name': name,
    'items': <Object?>[for (final MealItemSpec i in items) i.toJson()],
    if (madeG case final double g) 'madeG': numberOut(g),
    'servings': ?servings,
  };

  static SaveBatch? _read(Map<String, Object?> m) {
    final String? name = textIn(m['name'], maxFoodName);
    final List<MealItemSpec>? items = MealItemSpec.listIn(
      m['items'],
      max: maxBatchItems,
    );
    final double? madeG = amountIn(m['madeG'], maxFoodAmount);
    final int? servings = intIn(m['servings'], 1, maxBatchServings);
    if (name == null ||
        items == null ||
        items.any((MealItemSpec i) => i.another) ||
        (m['madeG'] != null && madeG == null) ||
        (m['servings'] != null && servings == null) ||
        (madeG == null && servings == null)) {
      return null;
    }
    return SaveBatch(
      name: name,
      items: items,
      madeG: madeG,
      servings: servings,
    );
  }
}

/// Says what a photo shows, in its album entry.
final class NotePhoto extends CoachAction {
  const NotePhoto({
    required this.photo,
    required this.kind,
    required this.note,
  });

  final String photo;
  final PhotoKind kind;
  final String note;

  @override
  String get type => 'note_photo';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'photo': photo,
    'kind': kind.name,
    'note': note,
  };

  static NotePhoto? _read(Map<String, Object?> m) {
    final Object? photo = m['photo'];
    final PhotoKind? kind = byName(PhotoKind.values, m['kind']);
    final String? note = textIn(m['note'], maxPhotoNote);
    if (photo is! String || !photoIdPattern.hasMatch(photo)) return null;
    if (kind == null || note == null) return null;
    return NotePhoto(photo: photo, kind: kind, note: note);
  }
}

final class Remember extends CoachAction {
  const Remember({required this.note, required this.topic});

  final String note;
  final MemoryTopic topic;

  @override
  String get type => 'remember';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'note': note,
    'topic': topic.name,
  };

  static Remember? _read(Map<String, Object?> m) {
    final String? note = textIn(m['note'], 200);
    final MemoryTopic? topic = byName(MemoryTopic.values, m['topic']);
    return note == null || topic == null
        ? null
        : Remember(note: note, topic: topic);
  }
}

/// `m12`: a memory note's handle as the request numbered it.
final RegExp memoryIdPattern = RegExp(r'^m\d{1,6}$');

final class Forget extends CoachAction {
  const Forget(this.memoryId);

  final String memoryId;

  @override
  String get type => 'forget';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'memory': memoryId,
  };

  static Forget? _read(Map<String, Object?> m) {
    final Object? id = m['memory'];
    return id is String && memoryIdPattern.hasMatch(id) ? Forget(id) : null;
  }
}

/// A follow-up question for the intake, asked in the chat and kept in the
/// intake under [IntakeSection].
final class AskIntake extends CoachAction {
  const AskIntake({required this.question, this.why});

  final IntakeQuestion question;
  final String? why;

  @override
  String get type => 'ask_intake';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    ...question.toJson(withId: false),
    'why': ?why,
  };

  static AskIntake? _read(Map<String, Object?> m) {
    final IntakeQuestion? q = IntakeQuestion.fromJson(<String, Object?>{
      ...m,
      'id': 'c0',
    }, coachAdded: true);
    if (q == null) return null;
    final Object? why = m['why'];
    return AskIntake(question: q, why: why == null ? null : textIn(why, 200));
  }
}

/// The most answers one `mark_stale` names.
const int maxStaleAnswers = 12;

/// Marks intake answers out of date: their questions come back on the
/// re-ask card, and each answer stands until a new one is given.
final class MarkStale extends CoachAction {
  const MarkStale(this.answers, {this.why});

  /// The answers' ids as the request sent them, 1 to [maxStaleAnswers].
  final List<String> answers;
  final String? why;

  @override
  String get type => 'mark_stale';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'answers': answers,
    'why': ?why,
  };

  static MarkStale? _read(Map<String, Object?> m) {
    final List<Object?> raw = listIn(m['answers']);
    final List<String> ids = <String>[
      for (final Object? id in raw)
        if (id is String && intakeIdPattern.hasMatch(id)) id,
    ];
    if (ids.isEmpty ||
        ids.length != raw.length ||
        ids.length > maxStaleAnswers ||
        ids.toSet().length != ids.length) {
      return null;
    }
    final Object? why = m['why'];
    final String? said = why == null ? null : textIn(why, 200);
    if (why != null && said == null) return null;
    return MarkStale(ids, why: said);
  }
}

/// The most one `log_habit` counts.
const double maxHabitAmount = 1000;

/// An entry on one of the person's habits, by the name the request's habits
/// gave it, counted through the one-event service.
final class LogHabit extends CoachAction {
  const LogHabit({
    required this.habit,
    required this.amount,
    required this.day,
    this.time,
    this.another = false,
  });

  final String habit;

  /// To 2 decimals, at least 0.01.
  final double amount;
  final DateTime day;

  /// "HH:mm", local.
  final String? time;

  /// One more of what is logged already: it takes no tap.
  final bool another;

  @override
  String get type => 'log_habit';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'habit': habit,
    'amount': amount == amount.roundToDouble() ? amount.round() : amount,
    'day': dayKey(day),
    'time': ?time,
    if (another) 'another': true,
  };

  static LogHabit? _read(Map<String, Object?> m) {
    final String? habit = textIn(m['habit'], 60);
    final Object? amount = m['amount'];
    final DateTime? day = dayIn(m['day']);
    final Object? time = m['time'];
    final Object? another = m['another'];
    if (habit == null || day == null) return null;
    if (amount is! num ||
        !amount.isFinite ||
        amount <= 0 ||
        amount > maxHabitAmount) {
      return null;
    }
    if (time != null && (time is! String || !mealTimePattern.hasMatch(time))) {
      return null;
    }
    if (another != null && another != true) return null;
    return LogHabit(
      habit: habit,
      amount: countOf(amount.toDouble()),
      day: day,
      time: time as String?,
      another: another == true,
    );
  }
}

/// At most one a week (the applier's check).
final class Commend extends CoachAction {
  const Commend({required this.title, required this.text});

  final String title;
  final String text;

  @override
  String get type => 'commend';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'title': title,
    'text': text,
  };

  static Commend? _read(Map<String, Object?> m) {
    final String? title = textIn(m['title'], 60);
    final String? text = textIn(m['text'], 400, allowNewlines: true);
    return title == null || text == null
        ? null
        : Commend(title: title, text: text);
  }
}

/// The grade for the Monday-to-Sunday week starting [week]; once a week,
/// kept for good.
final class WeeklyVerdict extends CoachAction {
  const WeeklyVerdict({
    required this.week,
    required this.grade,
    required this.text,
  });

  final DateTime week;
  final Grade grade;
  final String text;

  @override
  String get type => 'weekly_verdict';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'week': dayKey(week),
    'grade': grade.letter,
    'text': text,
  };

  static WeeklyVerdict? _read(Map<String, Object?> m) {
    final DateTime? week = dayIn(m['week']);
    final Grade? grade = Grade.read(m['grade']);
    final String? text = textIn(m['text'], 1500, allowNewlines: true);
    if (week == null || grade == null || text == null) return null;
    return WeeklyVerdict(week: week, grade: grade, text: text);
  }
}

final class WriteOffOwed extends CoachAction {
  const WriteOffOwed({required this.owed, required this.why});

  /// The ledger entry's ref: the day it was scheduled and its ordinal.
  final SessionRef owed;
  final String why;

  @override
  String get type => 'write_off_owed';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'owed': '$owed',
    'why': why,
  };

  static WriteOffOwed? _read(Map<String, Object?> m) {
    final SessionRef? owed = SessionRef.parse(m['owed']);
    final String? why = textIn(m['why'], 200);
    return owed == null || why == null
        ? null
        : WriteOffOwed(owed: owed, why: why);
  }
}

final class SuggestPurchase extends CoachAction {
  const SuggestPurchase({
    required this.item,
    required this.why,
    required this.basis,
    required this.costLow,
    required this.costHigh,
    required this.currency,
    this.url,
    this.price,
  });

  final String item;
  final String why;

  /// What in the person's data it rests on, in a sentence.
  final String basis;
  final int costLow;
  final int costHigh;

  /// ISO 4217, "GBP".
  final String currency;

  /// A product page the coach's web search returned, and its price there
  /// in [currency]. Older suggestions have neither.
  final String? url;
  final double? price;

  @override
  String get type => 'suggest_purchase';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'item': item,
    'why': why,
    'basis': basis,
    'costLow': costLow,
    'costHigh': costHigh,
    'currency': currency,
    'url': ?url,
    'price': ?price,
  };

  static final RegExp currencyPattern = RegExp(r'^[A-Z]{3}$');

  /// https, no spaces or controls, a sane length; the server's productLink.
  static final RegExp linkPattern = RegExp(r'^https://[^\s/]+\.\S*$');

  static bool linkReads(Object? url) =>
      url is String &&
      url.length <= 500 &&
      linkPattern.hasMatch(url) &&
      !RegExp(r'[\p{Cc}\p{Cf}]', unicode: true).hasMatch(url);
  static final RegExp _link = RegExp(r'https?://|www\.', caseSensitive: false);

  static SuggestPurchase? _read(Map<String, Object?> m) {
    final String? item = textIn(m['item'], 80);
    final String? why = textIn(m['why'], 400);
    final String? basis = textIn(m['basis'], 200);
    final int? low = intIn(m['costLow'], 0, 100000);
    final int? high = intIn(m['costHigh'], 0, 100000);
    final Object? currency = m['currency'];
    if (item == null || why == null || basis == null) return null;
    if (low == null || high == null || low > high) return null;
    if (currency is! String || !currencyPattern.hasMatch(currency)) {
      return null;
    }
    if (<String>[item, why, basis].any(_link.hasMatch)) return null;
    final Object? url = m['url'];
    final Object? price = m['price'];
    if (url != null && !linkReads(url)) return null;
    if (price != null &&
        (price is! num || !price.isFinite || price < 0 || price > 100000)) {
      return null;
    }
    return SuggestPurchase(
      item: item,
      why: why,
      basis: basis,
      costLow: low,
      costHigh: high,
      currency: currency,
      url: url as String?,
      price: (price as num?)?.toDouble(),
    );
  }
}

/// A local notification at [at] with the device's own words for [topic].
final class ScheduleCheckIn extends CoachAction {
  const ScheduleCheckIn({required this.at, required this.topic});

  /// Local wall-clock time.
  final DateTime at;
  final CheckInTopic topic;

  @override
  String get type => 'schedule_check_in';

  static String _two(int n) => n.toString().padLeft(2, '0');

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'at': '${dayKey(at)}T${_two(at.hour)}:${_two(at.minute)}',
    'topic': topic.name,
  };

  static final RegExp atPattern = RegExp(
    r'^(\d{4}-\d{2}-\d{2})T([01]\d|2[0-3]):([0-5]\d)$',
  );

  static ScheduleCheckIn? _read(Map<String, Object?> m) {
    final Object? at = m['at'];
    final CheckInTopic? topic = byName(CheckInTopic.values, m['topic']);
    if (at is! String || topic == null) return null;
    final RegExpMatch? match = atPattern.firstMatch(at);
    final DateTime? day = match == null ? null : parseDayKey(match[1]!);
    if (day == null) return null;
    return ScheduleCheckIn(
      at: DateTime(
        day.year,
        day.month,
        day.day,
        int.parse(match![2]!),
        int.parse(match[3]!),
      ),
      topic: topic,
    );
  }
}

/// A notification in the coach's words: a check-in at [at], or without
/// [at] the notice for when the person goes quiet. The words show on a lock
/// screen, so [noticeRefusal] holds them to one line with no figure, link or
/// habit's name.
final class Notify extends CoachAction {
  const Notify({
    required this.text,
    this.at,
    this.topic = CheckInTopic.general,
  });

  final String text;

  /// Local wall-clock time; null for the quiet notice.
  final DateTime? at;
  final CheckInTopic topic;

  @override
  String get type => 'notify';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    if (at case final DateTime t)
      'at':
          '${dayKey(t)}T${ScheduleCheckIn._two(t.hour)}:'
          '${ScheduleCheckIn._two(t.minute)}',
    'text': text,
    'topic': topic.name,
  };

  static Notify? _read(Map<String, Object?> m) {
    final String? text = textIn(m['text'], maxNotice);
    final Object? topicRaw = m['topic'];
    final CheckInTopic? topic = topicRaw == null
        ? CheckInTopic.general
        : byName(CheckInTopic.values, topicRaw);
    if (text == null || topic == null) return null;
    if (m['at'] == null) return Notify(text: text, topic: topic);
    final ScheduleCheckIn? when = ScheduleCheckIn._read(<String, Object?>{
      'at': m['at'],
      'topic': topic.name,
    });
    return when == null ? null : Notify(text: text, at: when.at, topic: topic);
  }
}

/// The most a notification's words may be.
const int maxNotice = 120;

final RegExp _digit = RegExp(r'\p{Nd}', unicode: true);

/// Why [words] may not show on a lock screen, or null: one line, no figure
/// (no digit at all), no link, and no name in [habits] as a word. The
/// server's noticeRefusal.
String? noticeRefusal(String words, Iterable<String> habits) {
  final String t = words.trim();
  if (t.contains('\n') || t.contains('\r')) return 'notice_words';
  if (_digit.hasMatch(t) || SuggestPurchase._link.hasMatch(t)) {
    return 'notice_words';
  }
  for (final String name in habits) {
    final String n = name.trim();
    if (n.length < 2) continue;
    final RegExp word = RegExp(
      '(?<![\\p{L}\\p{N}])${RegExp.escape(n)}(?![\\p{L}\\p{N}])',
      caseSensitive: false,
      unicode: true,
    );
    if (word.hasMatch(t)) return 'notice_habit';
  }
  return null;
}

/// Credits a workout Health recorded outside the plan: as [session] done
/// (a planned session it replaced), or with [bonus] as training on top.
final class CreditWorkout extends CoachAction {
  const CreditWorkout({required this.workout, required this.why, this.session});

  /// `w<n>`, from the request's workouts.
  final String workout;
  final SessionRef? session;
  final String why;

  bool get bonus => session == null;

  @override
  String get type => 'credit_workout';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'workout': workout,
    if (session case final SessionRef r) 'session': '$r' else 'bonus': true,
    'why': why,
  };

  static final RegExp workoutPattern = RegExp(r'^w\d{1,6}$');

  static CreditWorkout? _read(Map<String, Object?> m) {
    final Object? workout = m['workout'];
    final String? why = textIn(m['why'], 200);
    final Object? rawSession = m['session'];
    final SessionRef? session = SessionRef.parse(rawSession);
    final bool bonus = m['bonus'] == true;
    if (workout is! String || !workoutPattern.hasMatch(workout)) return null;
    if (why == null) return null;
    // One or the other: a session it counts as, or a bonus.
    if (bonus == (rawSession != null) ||
        (rawSession != null && session == null)) {
      return null;
    }
    return CreditWorkout(workout: workout, why: why, session: session);
  }
}

/// What a commitment may ask for, by measure (Claude's choice).
const Map<String, (int, int)> commitTargets = <String, (int, int)>{
  'sessions': (1, 14),
  'workouts': (1, 14),
  'minutes': (10, 1500),
  'km': (1, 500),
};

/// The furthest a commitment's deadline may be, in days.
const int commitAheadDays = 28;

/// Something the person said they would do, measured by [measure] from
/// today to [by] inclusive.
final class Commit extends CoachAction {
  const Commit({
    required this.what,
    required this.by,
    required this.measure,
    required this.target,
  });

  final String what;
  final DateTime by;

  /// sessions, workouts, minutes or km (CommitMeasure's names).
  final String measure;
  final int target;

  @override
  String get type => 'commit';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'what': what,
    'by': dayKey(by),
    'measure': measure,
    'target': target,
  };

  static Commit? _read(Map<String, Object?> m) {
    final String? what = textIn(m['what'], 200);
    final DateTime? by = dayIn(m['by']);
    final Object? measure = m['measure'];
    if (what == null || by == null || measure is! String) return null;
    final (int, int)? bounds = commitTargets[measure];
    if (bounds == null) return null;
    final int? target = intIn(m['target'], bounds.$1, bounds.$2);
    if (target == null) return null;
    return Commit(what: what, by: by, measure: measure, target: target);
  }
}

/// How far back a workout may be credited against a session, in days.
const int creditBackDays = 13;

/// The coach's 8 to 12 week outline from this Monday or next, replacing any
/// block before it; the results already recorded stay.
final class SetBlock extends CoachAction {
  const SetBlock({
    required this.start,
    required this.weeks,
    required this.goal,
    required this.phases,
    required this.retests,
    required this.why,
  });

  final DateTime start;
  final int weeks;
  final String goal;
  final List<BlockPhase> phases;
  final List<Retest> retests;
  final String why;

  @override
  String get type => 'set_block';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'start': dayKey(start),
    'weeks': weeks,
    'goal': goal,
    'phases': <Map<String, Object?>>[
      for (final BlockPhase p in phases) p.toJson(),
    ],
    'retests': <Map<String, Object?>>[
      for (final Retest r in retests) r.toJson(),
    ],
    'why': why,
  };

  static SetBlock? _read(Map<String, Object?> m) {
    final DateTime? start = dayIn(m['start']);
    final int? weeks = intIn(m['weeks'], minBlockWeeks, maxBlockWeeks);
    final String? goal = textIn(m['goal'], 200);
    final String? why = textIn(m['why'], 300);
    final Object? rawPhases = m['phases'];
    final Object rawRetests = m['retests'] ?? const <Object?>[];
    if (start == null ||
        weeks == null ||
        goal == null ||
        why == null ||
        rawPhases is! List ||
        rawPhases.isEmpty ||
        rawPhases.length > maxPhases ||
        rawRetests is! List ||
        rawRetests.length > maxRetests) {
      return null;
    }
    final List<BlockPhase> phases = <BlockPhase>[];
    for (final Object? p in rawPhases) {
      final BlockPhase? phase = BlockPhase.fromJson(p);
      if (phase == null) return null;
      phases.add(phase);
    }
    final List<Retest> retests = <Retest>[];
    for (final Object? r in rawRetests) {
      final Retest? retest = Retest.fromJson(r);
      if (retest == null || retest.id.isNotEmpty) return null;
      retests.add(retest);
    }
    return SetBlock(
      start: start,
      weeks: weeks,
      goal: goal,
      phases: phases,
      retests: retests,
      why: why,
    );
  }
}

/// A re-test's result as the person reported it or the log shows it.
final class RecordRetest extends CoachAction {
  const RecordRetest({
    required this.retest,
    required this.day,
    required this.value,
  });

  final String retest;
  final DateTime day;
  final double value;

  @override
  String get type => 'record_retest';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'retest': retest,
    'day': dayKey(day),
    'value': value,
  };

  static RecordRetest? _read(Map<String, Object?> m) {
    final Object? id = m['retest'];
    final DateTime? day = dayIn(m['day']);
    final Object? value = m['value'];
    if (id is! String ||
        !Retest.idPattern.hasMatch(id) ||
        day == null ||
        value is! num ||
        !value.isFinite ||
        value <= 0 ||
        value > 100000) {
      return null;
    }
    return RecordRetest(retest: id, day: day, value: value.toDouble());
  }
}

/// A weigh-in the person told the coach (training.md, "Weigh-ins"); [at]
/// absent for just now.
final class LogWeight extends CoachAction {
  const LogWeight({
    required this.kg,
    this.waistCm,
    this.neckCm,
    this.hipsCm,
    this.at,
  });

  final double kg;
  final double? waistCm;
  final double? neckCm;
  final double? hipsCm;
  final DateTime? at;

  /// How far back a weigh-in may be placed, in days.
  static const int backDays = 6;

  @override
  String get type => 'log_weight';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'kg': kg,
    'waistCm': ?waistCm,
    'neckCm': ?neckCm,
    'hipsCm': ?hipsCm,
    if (at case final DateTime t)
      'at':
          '${dayKey(t)}T${t.hour.toString().padLeft(2, '0')}:'
          '${t.minute.toString().padLeft(2, '0')}',
  };

  WeighIn weighIn(DateTime now) => WeighIn(
    at: at ?? DateTime(now.year, now.month, now.day, now.hour, now.minute),
    kg: kg,
    waistCm: waistCm,
    neckCm: neckCm,
    hipsCm: hipsCm,
    via: WeighInVia.coach,
  );

  static LogWeight? _read(Map<String, Object?> m) {
    final double? kg = boundedKg(m['kg']);
    if (kg == null) return null;
    final Map<Tape, double?> cm = <Tape, double?>{};
    for (final Tape t in Tape.values) {
      final Object? given = m[t.field];
      if (given == null) continue;
      final double? v = t.bounded(given);
      if (v == null) return null;
      cm[t] = v;
    }
    DateTime? at;
    if (m['at'] != null) {
      final Object? raw = m['at'];
      final RegExpMatch? match = raw is String
          ? ScheduleCheckIn.atPattern.firstMatch(raw)
          : null;
      final DateTime? day = match == null ? null : parseDayKey(match[1]!);
      if (day == null) return null;
      at = DateTime(
        day.year,
        day.month,
        day.day,
        int.parse(match![2]!),
        int.parse(match[3]!),
      );
    }
    return LogWeight(
      kg: kg,
      waistCm: cm[Tape.waist],
      neckCm: cm[Tape.neck],
      hipsCm: cm[Tape.hips],
      at: at,
    );
  }
}

/// One item as kitchen_set or kitchen_add gives it
/// (docs/fitness/coach-kitchen.md).
class KitchenEntry {
  const KitchenEntry({
    required this.name,
    required this.place,
    this.amount,
    this.unit,
    this.opened = false,
    this.useBy,
  });

  final String name;
  final KitchenPlace place;

  /// With [unit], or neither.
  final double? amount;
  final KitchenUnit? unit;
  final bool opened;
  final DateTime? useBy;

  KitchenItem item(DateTime at) => KitchenItem(
    name: name,
    place: place,
    amount: amount,
    unit: unit,
    opened: opened,
    useBy: useBy,
    at: at,
  );

  Map<String, Object?> toJson({bool withPlace = true}) => <String, Object?>{
    'name': name,
    if (withPlace) 'place': place.name,
    'amount': ?amount,
    'unit': ?unit?.name,
    if (opened) 'opened': true,
    if (useBy case final DateTime d) 'useBy': dayKey(d),
  };

  /// [m] as an item in [place], or with none given its own `place`; null
  /// when any field is out of bounds or unknown.
  static KitchenEntry? read(Object? json, {KitchenPlace? place}) {
    final Map<String, Object?> m = mapIn(json);
    if (json is! Map) return null;
    final Set<String> keys = <String>{
      'name',
      'amount',
      'unit',
      'opened',
      'useBy',
      if (place == null) 'place',
    };
    if (m.keys.any((String k) => !keys.contains(k))) return null;
    final String? name = kitchenName(m['name']);
    final KitchenPlace? at = place ?? KitchenPlace.read(m['place']);
    if (name == null || at == null) return null;
    final Object? rawAmount = m['amount'];
    final Object? rawUnit = m['unit'];
    if ((rawAmount == null) != (rawUnit == null)) return null;
    final double? amount = rawAmount == null ? null : kitchenAmount(rawAmount);
    final KitchenUnit? unit = rawUnit == null
        ? null
        : KitchenUnit.read(rawUnit);
    if (rawAmount != null && (amount == null || unit == null)) return null;
    final Object? opened = m['opened'];
    if (opened != null && opened != true) return null;
    final Object? rawUseBy = m['useBy'];
    final DateTime? useBy = rawUseBy == null ? null : kitchenDay(rawUseBy);
    if (rawUseBy != null && useBy == null) return null;
    return KitchenEntry(
      name: name,
      place: at,
      amount: amount,
      unit: unit,
      opened: opened == true,
      useBy: useBy,
    );
  }
}

/// The most items one kitchen_set, kitchen_add and kitchen_use names.
const int maxKitchenSet = 80;
const int maxKitchenAdd = 40;
const int maxKitchenUse = 30;

/// A kitchen item's handle in a request: `i<n>` in a kitchen of one, `k<n>`
/// in a household's.
final RegExp kitchenHandle = RegExp(r'^[ik]\d{1,4}$');

/// A household plan's meal's handle in a request.
final RegExp slotHandle = RegExp(r'^s\d{1,4}$');

/// The most items one cooked takes out.
const int maxCookedUses = 15;

/// kitchen_use's items or a cooked's uses: distinct handles, each with an
/// amount or all. Null when any is out of bounds.
List<KitchenTake>? _readTakes(
  Object? raw, {
  required int min,
  required int max,
}) {
  if (raw is! List || raw.length < min || raw.length > max) return null;
  final List<KitchenTake> items = <KitchenTake>[];
  for (final Object? i in raw) {
    if (i is! Map) return null;
    final Map<String, Object?> t = mapIn(i);
    if (t.keys.any(
      (String k) => !<String>{'item', 'amount', 'all'}.contains(k),
    )) {
      return null;
    }
    final Object? handle = t['item'];
    if (handle is! String || !kitchenHandle.hasMatch(handle)) return null;
    final Object? all = t['all'];
    final Object? rawAmount = t['amount'];
    if (all != null && all != true) return null;
    if ((all == true) == (rawAmount != null)) return null;
    if (all == true) {
      items.add(KitchenTake(handle));
    } else {
      final double? amount = kitchenAmount(rawAmount);
      if (amount == null) return null;
      items.add(KitchenTake(handle, amount: amount));
    }
  }
  if (items.map((KitchenTake t) => t.item).toSet().length != items.length) {
    return null;
  }
  return items;
}

/// Every item in [place], as a photo of the whole of it showed.
final class KitchenSet extends CoachAction {
  const KitchenSet(this.place, this.items);

  final KitchenPlace place;
  final List<KitchenEntry> items;

  @override
  String get type => 'kitchen_set';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'place': place.name,
    'items': <Object?>[
      for (final KitchenEntry e in items) e.toJson(withPlace: false),
    ],
  };

  static KitchenSet? _read(Map<String, Object?> m) {
    final KitchenPlace? place = KitchenPlace.read(m['place']);
    final Object? raw = m['items'];
    if (place == null || raw is! List || raw.length > maxKitchenSet) {
      return null;
    }
    final List<KitchenEntry> items = <KitchenEntry>[];
    for (final Object? i in raw) {
      final KitchenEntry? e = KitchenEntry.read(i, place: place);
      if (e == null) return null;
      items.add(e);
    }
    return KitchenSet(place, items);
  }
}

/// Items to add, each to one of that name in its place if there is one.
final class KitchenAdd extends CoachAction {
  const KitchenAdd(this.items);

  final List<KitchenEntry> items;

  @override
  String get type => 'kitchen_add';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'items': <Object?>[for (final KitchenEntry e in items) e.toJson()],
  };

  static KitchenAdd? _read(Map<String, Object?> m) {
    final Object? raw = m['items'];
    if (raw is! List || raw.isEmpty || raw.length > maxKitchenAdd) return null;
    final List<KitchenEntry> items = <KitchenEntry>[];
    for (final Object? i in raw) {
      final KitchenEntry? e = KitchenEntry.read(i);
      if (e == null) return null;
      items.add(e);
    }
    return KitchenAdd(items);
  }
}

/// What a dish used of one item: [amount] in the item's own unit, or [all].
class KitchenTake {
  const KitchenTake(this.item, {this.amount}) : all = amount == null;

  /// The request's handle, `i<n>`.
  final String item;
  final double? amount;
  final bool all;

  Map<String, Object?> toJson() => <String, Object?>{
    'item': item,
    'amount': ?amount,
    if (all) 'all': true,
  };
}

/// Items used up or taken from, by the request's handles.
final class KitchenUse extends CoachAction {
  const KitchenUse(this.items, {this.why});

  final List<KitchenTake> items;
  final String? why;

  @override
  String get type => 'kitchen_use';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'items': <Object?>[for (final KitchenTake t in items) t.toJson()],
    'why': ?why,
  };

  static KitchenUse? _read(Map<String, Object?> m) {
    final List<KitchenTake>? items = _readTakes(
      m['items'],
      min: 1,
      max: maxKitchenUse,
    );
    if (items == null) return null;
    final Object? why = m['why'];
    final String? said = why == null ? null : textIn(why, 200);
    if (why != null && said == null) return null;
    return KitchenUse(items, why: said);
  }
}

/// A week's meals (docs/fitness/coach-kitchen.md, "Plan checks"); [plan] is
/// stamped when applied.
final class SetMealPlan extends CoachAction {
  const SetMealPlan(this.plan);

  final MealPlan plan;

  @override
  String get type => 'set_meal_plan';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    ...plan.toJson(action: true),
  };

  static SetMealPlan? _read(Map<String, Object?> m) {
    final Set<String> keys = <String>{
      'type',
      'weekStart',
      'kcal',
      'partnerKcal',
      'why',
      'avoid',
      'days',
      'prices',
    };
    if (m.keys.any((String k) => !keys.contains(k))) return null;
    final MealPlan? plan = MealPlan.read(
      m,
      DateTime.fromMillisecondsSinceEpoch(0),
    );
    return plan == null ? null : SetMealPlan(plan);
  }
}

/// A planned meal of a household turn, by its handle: whether it is eaten
/// from another and whether it is cooked already.
typedef SlotState = ({bool leftover, bool cooked});

/// What a household turn's request said, for the checks: its meals by
/// handle, the partner's targets, and whether the partner's diet names
/// foods they avoid.
class HouseholdContext {
  const HouseholdContext({
    this.slots = const <String, SlotState>{},
    this.partnerTargets,
    this.partnerAvoids = false,
  });

  final Map<String, SlotState> slots;
  final MealTargets? partnerTargets;
  final bool partnerAvoids;
}

/// What a request told the coach of the kitchen, for the checks: each item's
/// handle and whether it has an amount, the names each place holds, the
/// plan's targets, whether the intake's diet.avoid says anything, the
/// person's buying level, budget and currency, and in a household turn what
/// [household] holds.
class KitchenContext {
  const KitchenContext({
    required this.targets,
    this.items,
    this.held,
    this.avoidAnswered = false,
    this.household,
    this.buying,
    this.budget,
    this.currency,
    this.children = const <ChildCheck>[],
    this.milkFree = (you: false, partner: false),
  });

  /// The children the request names (train9).
  final List<ChildCheck> children;

  /// Whether this person (the intake's body.dairyFree) and the partner
  /// (their summary's diet.dairyFree) cut out dairy for their baby.
  final ({bool you, bool partner}) milkFree;

  /// By handle: whether it has an amount. Null when the request sent none.
  /// In a household turn, the shared kitchen's.
  final Map<String, bool>? items;

  /// By place, the names it holds as [sameName] reads them; null when the
  /// kitchen is not known.
  final Map<KitchenPlace, Set<String>>? held;
  final MealTargets targets;
  final bool avoidAnswered;
  final HouseholdContext? household;
  final BuyingLevel? buying;
  final double? budget;
  final String? currency;

  /// Every name the kitchen holds, or null when it is not known.
  Set<String>? get heldNames => held == null
      ? null
      : <String>{for (final Set<String> names in held!.values) ...names};

  /// This context after [a], accepted earlier in the same reply: a kitchen
  /// set or add changes what is held.
  KitchenContext after(CoachAction a) {
    final Map<KitchenPlace, Set<String>> next;
    switch (a) {
      case KitchenSet(
        :final KitchenPlace place,
        :final List<KitchenEntry> items,
      ):
        next = <KitchenPlace, Set<String>>{
          ...?held,
          place: <String>{for (final KitchenEntry e in items) sameName(e.name)},
        };
      case KitchenAdd(:final List<KitchenEntry> items):
        next = <KitchenPlace, Set<String>>{
          for (final MapEntry<KitchenPlace, Set<String>> e
              in (held ?? const <KitchenPlace, Set<String>>{}).entries)
            e.key: <String>{...e.value},
        };
        for (final KitchenEntry e in items) {
          (next[e.place] ??= <String>{}).add(sameName(e.name));
        }
      default:
        return this;
    }
    return KitchenContext(
      targets: targets,
      items: items,
      held: next,
      avoidAnswered: avoidAnswered,
      household: household,
      buying: buying,
      budget: budget,
      currency: currency,
      children: children,
      milkFree: milkFree,
    );
  }

  /// The request's `kitchen`, `household`, `dependents` and the intake's
  /// answers, as the fixture gives them; null without targets.
  static KitchenContext? fromJson(
    Object? kitchen, {
    Object? intake,
    Object? household,
    Object? dependents,
  }) {
    final Map<String, Object?> k = mapIn(kitchen);
    final MealTargets? targets = MealTargets.fromJson(k['targets']);
    if (targets == null) return null;
    String? avoid;
    bool dairyFree = false;
    for (final Object? a in listIn(mapIn(intake)['answers'])) {
      final Map<String, Object?> answer = mapIn(a);
      if (answer['id'] == 'diet.avoid' && answer['a'] is String) {
        avoid = answer['a']! as String;
      }
      if (answer['id'] == dairyFreeId && answer['skipped'] != true) {
        dairyFree = answer['a'] == dairyFreeYes;
      }
    }
    final List<ChildCheck> children = <ChildCheck>[
      for (final Object? c in listIn(dependents)) ?ChildCheck.fromJson(c),
    ];
    Map<String, bool>? measured(Object? list, String key) => list is List
        ? <String, bool>{
            for (final Object? i in list)
              if (mapIn(i)[key] case final String id)
                id: mapIn(i)['amount'] != null,
          }
        : null;
    Map<KitchenPlace, Set<String>>? heldIn(Object? list) {
      if (list is! List) return null;
      final Map<KitchenPlace, Set<String>> held = <KitchenPlace, Set<String>>{};
      for (final Object? i in list) {
        final Map<String, Object?> item = mapIn(i);
        if ((KitchenPlace.read(item['place']), item['name']) case (
          final KitchenPlace place,
          final String name,
        )) {
          (held[place] ??= <String>{}).add(sameName(name));
        }
      }
      return held;
    }

    final BuyingLevel? buying = BuyingLevel.read(k['buying']);
    final double? budget = switch (k['budget']) {
      final num b when b.isFinite && b > 0 => b.toDouble(),
      _ => null,
    };
    final String? currency = switch (k['currency']) {
      final String c when RegExp(r'^[A-Z]{3}$').hasMatch(c) => c,
      _ => null,
    };
    if (household is! Map) {
      return KitchenContext(
        targets: targets,
        items: measured(k['items'], 'id'),
        held: heldIn(k['items']),
        avoidAnswered: avoidSays(avoid),
        buying: buying,
        budget: budget,
        currency: currency,
        children: children,
        milkFree: (you: dairyFree, partner: false),
      );
    }
    final Map<String, Object?> h = mapIn(household);
    final Map<String, Object?> partner = mapIn(h['partner']);
    final Object? partnerAvoid = mapIn(partner['diet'])['avoid'];
    return KitchenContext(
      targets: targets,
      items: measured(h['kitchen'], 'ref'),
      held: heldIn(h['kitchen']),
      avoidAnswered: avoidSays(avoid),
      buying: buying,
      budget: budget,
      currency: currency,
      children: children,
      milkFree: (
        you: dairyFree,
        partner: mapIn(partner['diet'])['dairyFree'] == true,
      ),
      household: HouseholdContext(
        slots: <String, SlotState>{
          for (final Object? p in listIn(h['plans']))
            for (final Object? d in listIn(mapIn(p)['days']))
              for (final Object? raw in listIn(mapIn(d)['meals']))
                if (mapIn(raw)['ref'] case final String ref)
                  ref: (
                    leftover: mapIn(raw)['leftover'] != null,
                    cooked: mapIn(raw)['cooked'] == true,
                  ),
        },
        partnerTargets: MealTargets.fromJson(partner['targets']),
        partnerAvoids: partnerAvoid is String && avoidSays(partnerAvoid),
      ),
    );
  }
}

/// A planned meal of the household's marked cooked, by its handle, and what
/// it used taken out of the shared kitchen in the same transaction.
final class Cooked extends CoachAction {
  const Cooked(this.slot, {this.uses = const <KitchenTake>[], this.why});

  final String slot;
  final List<KitchenTake> uses;
  final String? why;

  @override
  String get type => 'cooked';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'slot': slot,
    if (uses.isNotEmpty)
      'uses': <Object?>[for (final KitchenTake t in uses) t.toJson()],
    'why': ?why,
  };

  static Cooked? _read(Map<String, Object?> m) {
    if (m.keys.any(
      (String k) => !<String>{'type', 'slot', 'uses', 'why'}.contains(k),
    )) {
      return null;
    }
    final Object? slot = m['slot'];
    if (slot is! String || !slotHandle.hasMatch(slot)) return null;
    final List<KitchenTake>? uses = m['uses'] == null
        ? const <KitchenTake>[]
        : _readTakes(m['uses'], min: 0, max: maxCookedUses);
    if (uses == null) return null;
    final Object? why = m['why'];
    final String? said = why == null ? null : textIn(why, 200);
    if (why != null && said == null) return null;
    return Cooked(slot, uses: uses, why: said);
  }
}

/// Ends the session the person is doing in the player, from the player's
/// coach only; refused as `no_live` anywhere else.
final class EndSession extends CoachAction {
  const EndSession({required this.why});

  final String why;

  @override
  String get type => 'end_session';

  @override
  Map<String, Object?> toJson() => <String, Object?>{'type': type, 'why': why};

  static EndSession? _read(Map<String, Object?> m) {
    final String? why = textIn(m['why'], 200);
    return why == null ? null : EndSession(why: why);
  }
}

/// What to do about a bound broken in the session under way, with its
/// reason: the coach's answer to a turn whose `live` carries a breach, and
/// refused as `no_breach` anywhere else. It leaves no undo.
final class Decide extends CoachAction {
  const Decide({
    required this.verdict,
    required this.why,
    this.restSec,
    this.restUnread = false,
  });

  final BreachVerdict verdict;

  /// 1 to 240 characters, shown on the breach panel.
  final String why;

  /// How long to rest, 15 to 600 seconds: [BreachVerdict.rest] needs it.
  final int? restSec;

  /// A rest was given that did not read: [checkAction] refuses it as
  /// `rest_sec`. Never written.
  final bool restUnread;

  @override
  String get type => 'decide';

  @override
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type,
    'verdict': verdict.wire,
    'why': why,
    'restSec': ?restSec,
  };

  static Decide? _read(Map<String, Object?> m) {
    final BreachVerdict? verdict = BreachVerdict.read(m['verdict']);
    final String? why = textIn(m['why'], 240);
    if (verdict == null || why == null) return null;
    final int? restSec = intIn(m['restSec'], 15, 600);
    return Decide(
      verdict: verdict,
      why: why,
      restSec: restSec,
      restUnread: m['restSec'] != null && restSec == null,
    );
  }
}

/// The session under way as a turn's request carried it: what a reply's
/// actions on it are checked against.
class LiveContext {
  const LiveContext({required this.ref, this.spec, this.breach});

  final String ref;

  /// The session as served when the turn was asked.
  final SessionSpec? spec;

  /// The bound that broke, on a turn that carried one.
  final BreachKind? breach;

  /// From the request's `live`; null when there is none.
  static LiveContext? fromJson(Object? live) {
    if (live is! Map) return null;
    final Object? ref = live['ref'];
    if (ref is! String) return null;
    return LiveContext(
      ref: ref,
      spec: SessionSpec.fromJson(live['spec']),
      breach: BreachKind.read(mapIn(live['breach'])['kind']),
    );
  }
}

/// [actions] as the reply to a turn that carried [live] reads them: where a
/// bound broke, an `end_session` is the decision to end.
List<CoachAction> turnActions(List<CoachAction> actions, LiveContext? live) =>
    live?.breach == null
    ? actions
    : <CoachAction>[
        for (final CoachAction a in actions)
          a is EndSession ? Decide(verdict: BreachVerdict.end, why: a.why) : a,
      ];

/// What a reply to a breach may hold: the decision, a change to the session
/// under way, and a note.
const List<String> breachTurnTypes = <String>[
  'decide',
  'adjust_dose',
  'swap_exercise',
  'remember',
];

/// What a turn for a person with no training profile refuses as `no_plan`:
/// every action on sessions, the block or the ledger, which needs a plan.
/// functions/coach_talk.js refuses the same (`NO_PLAN_TYPES`) when the
/// request has no `profile`; the fixture's `noPlan` holds both to it.
const List<String> noPlanTypes = <String>[
  'set_week',
  'move_session',
  'skip_session',
  'swap_exercise',
  'adjust_dose',
  'set_block',
  'record_retest',
  'credit_workout',
  'write_off_owed',
  'weekly_verdict',
  'decide',
  'end_session',
];

/// The kitchen's actions, refused as `no_kitchen` with no training profile:
/// the request then carries no `kitchen` (it needs the meal guide's
/// targets), so the coach cannot see what it would change.
const List<String> noKitchenTypes = <String>[
  'kitchen_set',
  'kitchen_add',
  'kitchen_use',
  'set_meal_plan',
  'cooked',
];

/// Why a turn for a person with no training profile refuses an action of
/// [type], or null.
String? noProfileRefusal(String type) => noPlanTypes.contains(type)
    ? 'no_plan'
    : noKitchenTypes.contains(type)
    ? 'no_kitchen'
    : null;

/// Why each of a reply's [actions] cannot apply whatever the stored state,
/// or null, as functions/coach_talk.js checks them: [checkAction] on each
/// as [turnActions] reads it, and one `decide` a turn.
List<String?> checkReply(
  List<CoachAction> actions,
  CoachMenu menu,
  DateTime now, {
  Iterable<String> habits = const <String>[],
  Iterable<String>? shared,
  Iterable<String>? answered,
  CoachLoads? loads,
  LiveContext? live,
  KitchenContext? kitchen,
}) {
  bool decided = false;
  // What the kitchen holds as the reply's accepted sets and adds leave it.
  KitchenContext? pantry = kitchen;
  return <String?>[
    for (final CoachAction a in turnActions(actions, live))
      () {
        final String? why = checkAction(
          a,
          menu,
          now,
          habits: habits,
          shared: shared,
          answered: answered,
          loads: loads,
          live: live,
          kitchen: pantry,
        );
        if (why == null) pantry = pantry?.after(a);
        if (why != null || a is! Decide) return why;
        if (decided) return 'one_decide';
        decided = true;
        return null;
      }(),
  ];
}

/// The Monday of [day]'s week.
DateTime mondayOf(DateTime day) =>
    addDays(startOfDay(day), -(day.weekday - DateTime.monday));

/// Why [action] cannot be applied whatever the stored state, or null: the
/// checks of docs/fitness/coach-contract.md that need only the menu and the
/// clock. Past days are never touched. A notification may name none of
/// [habits]. A step's load must be one of [loads], where the person set
/// their kit's up. [live] is the session under way, when the turn came from
/// the player: a dose change naming it is checked against its step, a
/// `decide` needs its breach, and a reply to a breach takes only
/// [breachTurnTypes], its changes on that session alone.
String? checkAction(
  CoachAction action,
  CoachMenu menu,
  DateTime now, {
  Iterable<String> habits = const <String>[],
  Iterable<String>? shared,
  Iterable<String>? answered,
  CoachLoads? loads,
  LiveContext? live,
  KitchenContext? kitchen,
}) {
  final DateTime today = startOfDay(now);
  bool past(DateTime day) => daysBetween(today, day) < 0;
  bool tooFar(DateTime day) => daysBetween(today, day) > planAheadDays;
  // An action whose type did not read, or past the reply's limit, keeps
  // that reason whatever the turn.
  final bool typed =
      action is! RefusedAction ||
      (action.reason == 'shape' && action.type != '?');
  if (live != null && live.breach != null && typed) {
    if (!breachTurnTypes.contains(action.type)) return 'breach_turn';
    if (action
        case SwapExercise(:final SessionRef session) ||
            AdjustDose(:final SessionRef session) when '$session' != live.ref) {
      return 'breach_turn';
    }
  }
  switch (action) {
    case RefusedAction(:final String reason):
      return reason;
    case SetWeek(
      :final DateTime weekStart,
      :final List<PlacedSession> sessions,
    ):
      if (weekStart.weekday != DateTime.monday) return 'week_start';
      final int ahead = daysBetween(mondayOf(today), weekStart);
      if (ahead != 0 && ahead != 7) return 'week_start';
      final Map<DateTime, int> perDay = <DateTime, int>{};
      for (final PlacedSession p in sessions) {
        final int offset = daysBetween(weekStart, p.day);
        if (offset < 0 || offset > 6) return 'day';
        if (past(p.day)) return 'past';
        perDay[p.day] = (perDay[p.day] ?? 0) + 1;
        if (perDay[p.day]! > 2) return 'per_day';
        final String? why = checkSession(p.session, menu, loads: loads);
        if (why != null) return why;
      }
    case MoveSession(:final SessionRef session, :final DateTime to):
      if (past(session.day) || past(to)) return 'past';
      if (tooFar(to)) return 'too_far';
      if (session.day == to) return 'same_day';
    case SkipSession(:final SessionRef session):
      if (past(session.day)) return 'past';
      if (tooFar(session.day)) return 'too_far';
    case SwapExercise(
      :final SessionRef session,
      :final String from,
      :final String to,
    ):
      if (past(session.day)) return 'past';
      final MenuItem? item = menu[to];
      if (item == null) return 'off_menu';
      final MenuItem? was = menu[from];
      if (was != null && was.variantClass != item.variantClass) {
        return 'kind';
      }
      if (from == to) return 'same';
    case AdjustDose(:final SessionRef session, :final String? unread):
      if (past(session.day)) return 'past';
      // The step it names, where the turn carried the session: the stored
      // plan's are checked when the change is applied.
      final List<StepSpec> steps = live != null && '$session' == live.ref
          ? live.spec?.steps ?? const <StepSpec>[]
          : const <StepSpec>[];
      final MenuItem? item = action.step < steps.length
          ? menu[steps[action.step].variant]
          : null;
      if (item != null &&
          item.variantClass != VariantClass.cardio &&
          (action.seconds ?? 0) > maxMobilitySeconds) {
        return 'dose';
      }
      if (unread == 'load') return 'load';
      if (action.kg case final double kg when item != null) {
        final String? why = checkLoad(kg, item, loads);
        if (why != null) return why;
      }
      if (unread == 'bounds') return 'bounds';
      if (action.bounds case final StepBounds b when item != null) {
        if (!boundsSuit(b, item)) return 'bounds';
      }
    case Decide(:final BreachVerdict verdict, :final int? restSec):
      final BreachKind? breach = live?.breach;
      if (breach == null) return 'no_breach';
      if (action.restUnread) return 'rest_sec';
      if (verdict == BreachVerdict.rest && restSec == null) return 'rest_sec';
      if (breach == BreachKind.hrStop &&
          (verdict == BreachVerdict.carryOn || verdict == BreachVerdict.push)) {
        return 'stop_verdict';
      }
    case LogMeal(:final DateTime? day, :final List<MealItemSpec>? items) ||
        FixMeal(:final DateTime? day, :final List<MealItemSpec>? items):
      if (day != null) {
        if (daysBetween(day, today) > 6) return 'too_old';
        if (daysBetween(today, day) > 0) return 'future';
      }
      for (final MealItemSpec i in items ?? const <MealItemSpec>[]) {
        if (i.refusal case final String why) return why;
      }
    case SaveFood(:final Nutrients? per100):
      return per100 == null ? 'nutrients' : checkNutrients(per100, weight: 100);
    case SaveBatch(:final List<MealItemSpec> items):
      // What it made is checked once the items are added up. A batch keeps
      // only what every item gives, so an estimate short of these would take
      // them from the whole pot.
      for (final MealItemSpec i in items) {
        if (i.refusal case final String why) return why;
        if (!i.saved &&
            batchKeys.any((Nutrient k) => i.nutrients?[k] == null)) {
          return 'nutrients';
        }
      }
    case NotePhoto():
      break;
    case WeeklyVerdict(:final DateTime week):
      if (week.weekday != DateTime.monday) return 'week_start';
      // The week must have ended, or be ending: today is its Sunday.
      if (daysBetween(week, today) < 6) return 'early';
      if (daysBetween(week, today) > 13) return 'late';
    case WriteOffOwed():
      break;
    case SetBlock(
      :final DateTime start,
      :final int weeks,
      :final List<BlockPhase> phases,
      :final List<Retest> retests,
    ):
      if (start.weekday != DateTime.monday) return 'week_start';
      final int ahead = daysBetween(mondayOf(today), start);
      if (ahead != 0 && ahead != 7) return 'week_start';
      if (phases.fold<int>(0, (int n, BlockPhase p) => n + p.weeks) != weeks) {
        return 'phases';
      }
      for (final Retest r in retests) {
        final int offset = daysBetween(start, r.day);
        if (offset < 0 || offset >= weeks * 7) return 'day';
        if (past(r.day)) return 'past';
      }
    case RecordRetest(:final DateTime day):
      if (daysBetween(today, day) > 0) return 'future';
      if (daysBetween(day, today) > planAheadDays) return 'too_old';
    case ScheduleCheckIn(:final DateTime at):
      final Duration until = at.difference(now);
      if (until < const Duration(minutes: 15)) return 'past';
      if (until > const Duration(days: 14)) return 'too_far';
      if (at.hour < 7 || at.hour >= 22) return 'hour';
    case Notify(:final String text, :final DateTime? at):
      final String? words = noticeRefusal(text, habits);
      if (words != null) return words;
      if (at != null) {
        final Duration until = at.difference(now);
        if (until < const Duration(minutes: 15)) return 'past';
        if (until > const Duration(days: 14)) return 'too_far';
        if (at.hour < 7 || at.hour >= 22) return 'hour';
      }
    case CreditWorkout(:final SessionRef? session):
      if (session != null) {
        if (daysBetween(today, session.day) > 0) return 'future';
        if (daysBetween(session.day, today) > creditBackDays) return 'too_old';
      }
    case LogWeight(:final DateTime? at):
      if (at != null) {
        if (at.isAfter(now)) return 'future';
        if (daysBetween(startOfDay(at), today) > LogWeight.backDays) {
          return 'too_old';
        }
      }
    case Commit(:final DateTime by):
      if (past(by)) return 'past';
      if (daysBetween(today, by) > commitAheadDays) return 'too_far';
    case MarkStale(:final List<String> answers):
      if (answered != null && !answers.every(answered.contains)) {
        return 'no_answer';
      }
    case LogHabit(:final String habit, :final DateTime day):
      if (daysBetween(day, today) > 6) return 'too_old';
      if (daysBetween(today, day) > 0) return 'future';
      return habitRefusal(habit, shared);
    case KitchenSet(:final List<KitchenEntry> items) ||
        KitchenAdd(:final List<KitchenEntry> items):
      final Set<String> names = <String>{};
      for (final KitchenEntry e in items) {
        if (!names.add('${e.place.name} ${sameName(e.name)}')) {
          return 'same_name';
        }
      }
    case KitchenUse(:final List<KitchenTake> items):
      return _usesRefusal(items, kitchen);
    case SetMealPlan(:final MealPlan plan):
      if (kitchen == null) return 'no_targets';
      final HouseholdContext? household = kitchen.household;
      return mealPlanRefusal(
        plan,
        now,
        targets: kitchen.targets,
        avoidAnswered:
            kitchen.avoidAnswered || (household?.partnerAvoids ?? false),
        household: household == null
            ? null
            : PartnerTargets(household.partnerTargets),
        held: kitchen.heldNames,
        buying: kitchen.buying,
        budget: kitchen.budget,
        children: kitchen.children,
        milkFree: kitchen.milkFree,
      )?.$1;
    case Cooked(:final String slot, :final List<KitchenTake> uses):
      final HouseholdContext? household = kitchen?.household;
      if (household == null) return 'no_household';
      final SlotState? state = household.slots[slot];
      if (state == null) return 'no_slot';
      if (state.leftover) return 'leftover';
      if (state.cooked) return 'already_cooked';
      return _usesRefusal(uses, kitchen);
    case Remember() ||
        Forget() ||
        AskIntake() ||
        Commend() ||
        SuggestPurchase() ||
        EndSession():
      break;
  }
  return null;
}

/// Why [takes] cannot apply to the request's kitchen, or null.
String? _usesRefusal(List<KitchenTake> takes, KitchenContext? kitchen) {
  for (final KitchenTake t in takes) {
    final bool? measured = kitchen?.items?[t.item];
    if (measured == null) return 'no_item';
    if (t.amount != null && !measured) return 'no_amount';
  }
  return null;
}

/// Why `log_habit` cannot name [habit] among [shared], the names of the
/// habits the request shared (null when it shared none), or null.
String? habitRefusal(String habit, Iterable<String>? shared) {
  if (shared == null || shared.isEmpty) return 'no_habits';
  final int named = shared
      .where((String h) => h.toLowerCase() == habit.toLowerCase())
      .length;
  return named == 0
      ? 'unknown_habit'
      : named > 1
      ? 'same_name'
      : null;
}

/// The reply as the model returns it: a message and its actions.
class CoachReply {
  const CoachReply({required this.message, required this.actions});

  final String message;
  final List<CoachAction> actions;

  Map<String, Object?> toJson() => <String, Object?>{
    'message': message,
    'actions': <Map<String, Object?>>[
      for (final CoachAction a in actions) a.toJson(),
    ],
  };

  /// Null when the message does not read or holds a link; actions past
  /// [maxActionsPerReply] are refused as `too_many`.
  static CoachReply? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? message = textIn(
      m['message'],
      maxReplyMessage,
      allowNewlines: true,
    );
    final Object raw = m['actions'] ?? const <Object?>[];
    if (message == null || raw is! List) return null;
    if (SuggestPurchase._link.hasMatch(message)) return null;
    final List<CoachAction> actions = <CoachAction>[
      for (final (int i, Object? a) in raw.indexed)
        i < maxActionsPerReply
            ? CoachAction.read(a)
            : RefusedAction(
                mapIn(a)['type'] is String ? mapIn(a)['type']! as String : '?',
                'too_many',
              ),
    ];
    return CoachReply(message: message, actions: actions);
  }
}
