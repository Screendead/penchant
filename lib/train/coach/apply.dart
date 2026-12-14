// Applies the coach's actions to its state (docs/fitness/coach-contract.md,
// "Actions"): the stateless checks (checkAction), then the checks against
// the stored plan, memory and ledger, then the change. Pure: the store runs
// it inside its transaction, so it may run more than once. A refused action
// changes nothing and says why; the rest of the reply still applies.

import 'dart:convert';

import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/one_event/event_change.dart';
import 'package:tracker/one_event/event_desk.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/change.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/train/coach/kitchen_apply.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/coach/outside.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/food/counts.dart' show ItemCount;
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart' show MealWrite;
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart' show KitchenWrite;
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart' show MealPlanWrite;
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart' show authoredWeekFor;
import 'package:tracker/train/programme.dart' show snapshotOf;
import 'package:tracker/train/coach/turn.dart' show dateWords, weekdayName;

/// Meals kept, in days.
const int mealDays = 14;

/// Moves kept, in days.
const int moveDays = 28;
const int purchasesPerWeek = 2;

/// A message the reply adds beside its chat text: a verdict's paragraph or a
/// commendation's words, under the id its record points at.
class ExtraMessage {
  const ExtraMessage(this.id, this.message);

  final String id;
  final CoachMessage message;
}

class Applied {
  const Applied(
    this.state,
    this.outcomes,
    this.extra, [
    this.meals = const <MealWrite>[],
    this.entries = const <EntryChange>[],
    this.weighIns = const <WeighInWrite>[],
    this.kitchen = const <KitchenWrite>[],
    this.mealPlans = const <MealPlanWrite>[],
    this.cooks = const <(int, CookWrite)>[],
    this.taken = const <KitchenTaken>[],
    this.batches = const <Food>[],
  ]);

  final CoachState state;
  final List<ActionOutcome> outcomes;
  final List<ExtraMessage> extra;

  /// What the food log takes, in order, once [state] is written.
  final List<MealWrite> meals;

  /// The tracker's entries those meals count as, in order, made before them.
  final List<EntryChange> entries;

  /// The weigh-ins log_weight made, written once [state] is.
  final List<WeighInWrite> weighIns;

  /// The kitchen's changes, in order, written once [state] is.
  final List<KitchenWrite> kitchen;

  /// The plans set_meal_plan made, one a week, written once [state] is.
  final List<MealPlanWrite> mealPlans;

  /// Each household meal marked cooked, with its outcome's index in
  /// [outcomes]: one transaction apiece once the rest are written, which
  /// may still find it cooked by the other member's coach.
  final List<(int, CookWrite)> cooks;

  /// What the reply took from a household's kitchen, for the member's
  /// summary.
  final List<KitchenTaken> taken;

  /// The batches saved to the household, in order, written once [state] is.
  final List<Food> batches;
}

/// The food log as a reply's actions change it: several may fix one meal.
class _MealLog {
  _MealLog(Map<String, LoggedMeal> meals, this.newId, this.desk)
    : _meals = <String, LoggedMeal>{...meals};

  final Map<String, LoggedMeal> _meals;
  final String Function() newId;

  /// The household's batches while the person is in one, null otherwise:
  /// found by name beside their own foods, and where save_batch saves.
  List<Food>? shelf;

  /// The batches this reply saved to the household, in order.
  final List<Food> batches = <Food>[];

  /// [own] with the household's batches before them.
  List<Food> foods(List<Food> own) => <Food>[...?shelf, ...own];

  /// Holds [_meals] as well.
  final EventDesk desk;
  final List<MealWrite> writes = <MealWrite>[];
  final List<EntryChange> entries = <EntryChange>[];
  MealUndo? _undo;

  /// The day of the last meal touched, and the meal as it then was: no id
  /// once deleted.
  DateTime? day;
  LoggedMeal? last;

  LoggedMeal? operator [](String handle) => _meals[handle];

  // What [desk] did for the meal [id], as writes and as how to undo it.
  MealUndo? _made(String id) {
    final EventChange c = desk.take();
    writes.addAll(c.meals);
    entries.addAll(c.entries);
    final MealWrite? own = c.meals
        .where((MealWrite w) => w.id == id)
        .firstOrNull;
    if (own == null) return null;
    final MealEntry? now = own.entry;
    return MealUndo(
      doc: id,
      createdAt: own.createdAt,
      was: own.was,
      now: now == null ? null : mealMark(now),
      beside: EventChange(
        entries: c.entries,
        meals: <MealWrite>[
          for (final MealWrite w in c.meals)
            if (w.id != id) w,
        ],
      ),
    );
  }

  /// [another] are the items that are one more than what is logged already.
  void add(
    MealEntry entry,
    List<Food> foods, {
    Set<int> another = const <int>{},
  }) {
    day = entry.day;
    final String id = newId();
    desk.foods = foods;
    desk.log(id, entry, another: another);
    last = desk.meal(id);
    for (final MealItem i in last?.entry.items ?? const <MealItem>[]) {
      for (final ItemCount c in i.counts ?? const <ItemCount>[]) {
        if (desk.entry(c.entry) case final EntryRecord e) counted.add(e);
      }
    }
    _undo = _made(id);
  }

  /// Puts [entry] in place of the meal [handle] names, or deletes it.
  void change(String handle, MealEntry? entry, List<Food> foods) {
    final LoggedMeal m = _meals[handle]!;
    final String id = m.id!;
    day = (entry ?? m.entry).day;
    desk.foods = foods;
    if (entry == null) {
      desk.removeMeal(id);
      _meals.remove(handle);
      last = null;
    } else {
      desk.fix(id, entry);
      last = _meals[handle] = desk.meal(id)!;
    }
    _undo = _made(id);
  }

  /// What the last action did here.
  MealUndo? take() {
    final MealUndo? u = _undo;
    _undo = null;
    return u;
  }

  EventChange _logged = EventChange.none;
  List<String> _took = const <String>[];

  /// The entries the meals this reply logged count as, made or taken.
  final List<EntryRecord> counted = <EntryRecord>[];

  /// An entry of [habit] as `log_habit` gives it; null when the habit is
  /// gone. [taken] are the taps earlier ones took.
  EntryRecord? logHabit(String habit, LogHabit a, Iterable<String> taken) {
    final ({EntryRecord entry, List<String> took})? done = desk.logHabit(
      habit,
      a.amount,
      a.day,
      a.time,
      another: a.another,
      taken: taken,
    );
    final EventChange c = desk.take();
    writes.addAll(c.meals);
    entries.addAll(c.entries);
    _logged = c;
    _took = done?.took ?? const <String>[];
    day = a.day;
    return done?.entry;
  }

  /// What the last `log_habit` did, and the taps it took.
  (EventChange, List<String>) takeLogged() {
    final (EventChange, List<String>) c = (_logged, _took);
    _logged = EventChange.none;
    _took = const <String>[];
    return c;
  }
}

class _Refused implements Exception {
  const _Refused(this.reason, [this.hint]);
  final String reason;

  /// What would have been taken, for a refusal that can say.
  final String? hint;
}

/// [actions] applied to [state] in order. [table] is the programme's plan
/// for today and the 13 days after (refs set, no authored week applied),
/// which a week is copied from the first time an action changes one of its
/// sessions. [newMessageId] names the messages a verdict or commendation
/// writes. A notification may name none of [habits]. A step's load must be
/// one of [loads], where the person set their kit's up; a `load` refusal's
/// summary names the two nearest. [live] is the session under way on a turn
/// from the player, whose own changes the player takes: in a reply to a
/// breach nothing here applies but a note. [meals] are the food log's by the
/// handles the request gave them, as stored now; [newMealId] names each new
/// one's document. [desk] holds the entries and meals around them, and is
/// this run's alone. Each applied action but a verdict or
/// commendation (those stay, Jack's call) leaves an [UndoRecord].
Applied applyActions({
  required CoachState state,
  required List<CoachAction> actions,
  required CoachMenu menu,
  required DateTime now,
  required List<ScheduledSession> table,
  required List<SessionLog> logs,
  required String Function() newMessageId,
  Iterable<String> habits = const <String>[],
  Iterable<String>? shared,
  CoachLoads? loads,
  LiveContext? live,
  bool inPounds = false,
  Map<String, LoggedMeal> meals = const <String, LoggedMeal>{},
  String Function()? newMealId,
  EventDesk? desk,
  String Function()? newWeighInId,
  List<LoggedKitchenItem> kitchenItems = const <LoggedKitchenItem>[],
  Map<String, String> kitchenHandles = const <String, String>{},
  List<LoggedMealPlan> mealPlans = const <LoggedMealPlan>[],
  KitchenContext? kitchen,
  String Function()? newKitchenId,
  String Function()? newMealPlanId,
  HouseholdTurn? household,
  Map<String, SlotRef> slots = const <String, SlotRef>{},
  Map<String, String> childHandles = const <String, String>{},
  List<Food>? householdFoods,
}) {
  CoachState s = state;
  final List<ActionOutcome> outcomes = <ActionOutcome>[];
  final List<WeighInWrite> weighIns = <WeighInWrite>[];
  final List<ExtraMessage> extra = <ExtraMessage>[];
  final KitchenLog pantry = KitchenLog(
    items: kitchenItems,
    handles: kitchenHandles,
    plans: mealPlans,
    newItemId: newKitchenId ?? newMessageId,
    newPlanId: newMealPlanId ?? newMessageId,
    household: household,
    slots: slots,
    currency: kitchen?.currency,
    children: childHandles,
  );
  final List<(int, CookWrite)> cooks = <(int, CookWrite)>[];
  final _MealLog log = _MealLog(
    meals,
    newMealId ?? newMessageId,
    desk ??
        EventDesk(
          now: now,
          newEntryId: newMealId ?? newMessageId,
          meals: meals.values,
        ),
  )..shelf = householdFoods;
  // What the kitchen holds as this reply's applied sets and adds leave it.
  KitchenContext? held = kitchen;
  for (final CoachAction a in actions) {
    final String? stateless = checkAction(
      a,
      menu,
      now,
      habits: habits,
      shared: shared,
      answered: <String>[
        for (final MapEntry<String, IntakeAnswer> e in s.intake.answers.entries)
          if (!e.value.skipped) e.key,
      ],
      loads: loads,
      live: live,
      kitchen: held,
    );
    if (stateless != null) {
      outcomes.add(
        ActionOutcome(
          type: a.type,
          applied: false,
          reason: stateless,
          summary: switch (a) {
            SetWeek() when stateless == 'load' => loadHint(
              <StepSpec>[
                for (final PlacedSession p in a.sessions) ...p.session.steps,
              ],
              menu,
              loads,
            ),
            _ when stateless == 'energy' => _energyHint(a),
            _ => null,
          },
        ),
      );
      continue;
    }
    // The kitchen and the plan are documents of their own, never the coach
    // state's; the kitchen page edits them, so they have no undo.
    if (a is KitchenSet ||
        a is KitchenAdd ||
        a is KitchenUse ||
        a is SetMealPlan ||
        a is Cooked) {
      try {
        final int made = pantry.cooks.length;
        outcomes.add(
          ActionOutcome(
            type: a.type,
            applied: true,
            summary: pantry.apply(a, now),
          ),
        );
        if (pantry.cooks.length > made) {
          cooks.add((outcomes.length - 1, pantry.cooks.last));
        }
        held = held?.after(a);
      } on KitchenRefused catch (e) {
        outcomes.add(
          ActionOutcome(
            type: a.type,
            applied: false,
            reason: e.reason,
            summary: e.hint,
          ),
        );
      }
      continue;
    }
    // A weigh-in is its own document, never the coach state's, and the
    // editor takes it back, so it has no undo.
    if (a is LogWeight) {
      final WeighIn w = a.weighIn(now);
      weighIns.add(
        WeighInWrite(
          (newWeighInId ?? newMessageId)(),
          createdAt: w.at,
          creates: true,
          entry: w,
        ),
      );
      outcomes.add(
        ActionOutcome(
          type: a.type,
          applied: true,
          summary:
              'Logged a weigh-in: ${w.kg.toStringAsFixed(1)} kg, '
              '${dateWords(w.at)} ${w.at.hour.toString().padLeft(2, '0')}:'
              '${w.at.minute.toString().padLeft(2, '0')}',
        ),
      );
      continue;
    }
    try {
      OutcomeChange? change;
      var (CoachState next, String summary, ExtraMessage? message) = _apply(
        s,
        a,
        menu,
        now,
        table,
        logs,
        newMessageId,
        loads,
        inPounds,
        (OutcomeChange c) => change = c,
        log,
      );
      final MealUndo? meal = log.take();
      final (EventChange logged, List<String> took) = log.takeLogged();
      final Map<String, Object?> changes = _changes(s, next);
      String? undo;
      if ((changes.isNotEmpty ||
              meal != null ||
              !logged.isEmpty ||
              took.isNotEmpty) &&
          a is! WeeklyVerdict &&
          a is! Commend) {
        undo = 'u${next.nextUndo}';
        final bool plan = _planFields.any(changes.containsKey);
        next = next.copyWith(
          nextUndo: next.nextUndo + 1,
          undos: <UndoRecord>[
            ...next.undos,
            UndoRecord(
              id: undo,
              at: now,
              until: plan
                  ? addDays(startOfDay(now), 1)
                  : now.add(const Duration(days: undoDays)),
              summary: summary,
              changes: changes,
              meal: meal,
              logged: logged,
              took: took,
            ),
          ],
        );
      }
      s = next;
      if (message != null) extra.add(message);
      outcomes.add(
        ActionOutcome(
          type: a.type,
          applied: true,
          summary: summary,
          undo: undo,
          link: a is SuggestPurchase ? a.url : null,
          what: change?.what,
          was: change?.was,
          now: change?.now,
          day: meal == null ? null : log.day,
          meal: meal == null ? null : log.last?.id,
          est: meal != null && (log.last?.entry.est ?? false),
          matched: log.desk.takeMatched(),
        ),
      );
    } on _Refused catch (r) {
      outcomes.add(
        ActionOutcome(
          type: a.type,
          applied: false,
          reason: r.reason,
          summary: r.hint,
        ),
      );
    }
  }
  return Applied(
    _pruned(s, now),
    outcomes,
    extra,
    log.writes,
    log.entries,
    weighIns,
    pantry.writes,
    pantry.planWrites,
    cooks,
    pantry.taken,
    log.batches,
  );
}

CoachState _pruned(CoachState s, DateTime now) {
  final DateTime today = startOfDay(now);
  final DateTime lastMonday = addDays(mondayOf(today), -7);
  CoachState p = s.copyWith(
    meals: <MealRecord>[
      for (final MealRecord m in s.meals)
        if (daysBetween(m.day, today) < mealDays) m,
    ],
    moves: <MoveRecord>[
      for (final MoveRecord m in s.moves)
        if (now.difference(m.at).inDays < moveDays) m,
    ],
    weeks: <AuthoredWeek>[
      for (final AuthoredWeek w in s.weeks)
        if (!w.weekStart.isBefore(lastMonday)) w,
    ],
    undos: _live(s.undos, now),
  );
  while (p.undos.isNotEmpty &&
      utf8.encode(_key(p.toJson())).length > undoStateBytes) {
    p = p.copyWith(undos: p.undos.sublist((p.undos.length + 3) ~/ 4));
  }
  return p;
}

/// Days a change outside the plan can be undone. A change to the plan can
/// be undone until midnight: after that a day it touched may have passed or
/// been logged.
const int undoDays = 7;

/// The fields a change to the plan touches.
const Set<String> _planFields = <String>{'weeks', 'ledger', 'moves'};

/// Fields an undo never restores: counters, bookkeeping and rewards the
/// device keeps on its own.
const Set<String> _notUndone = <String>{
  'v',
  'rev',
  'nextMemory',
  'nextPurchase',
  'nextUndo',
  'nextWorkout',
  'nextCommitment',
  'nextRetest',
  'nextPhoto',
  'undos',
  'lastContactAt',
  'closedThrough',
  'longestStreak',
  'bestLevel',
  'medals',
};

List<UndoRecord> _live(List<UndoRecord> undos, DateTime now) {
  final List<UndoRecord> live = <UndoRecord>[
    for (final UndoRecord u in undos)
      if (u.until.isAfter(now)) u,
  ];
  return live.length <= maxUndos ? live : live.sublist(live.length - maxUndos);
}

String _key(Object? json) => jsonEncode(json);

/// What turning [before] into [after] changed, as an [UndoRecord] holds it.
Map<String, Object?> _changes(CoachState before, CoachState after) {
  final Map<String, Object?> was = before.toJson();
  final Map<String, Object?> now = after.toJson();
  final Map<String, Object?> changes = <String, Object?>{};
  for (final String field in <String>{...was.keys, ...now.keys}) {
    if (_notUndone.contains(field)) continue;
    final Object? a = was[field];
    final Object? b = now[field];
    if (_key(a) == _key(b)) continue;
    if ((a == null || a is List) && (b == null || b is List)) {
      final List<Object?> from = (a as List<Object?>?) ?? const <Object?>[];
      final List<Object?> to = (b as List<Object?>?) ?? const <Object?>[];
      final Set<String> fromKeys = <String>{
        for (final Object? x in from) _key(x),
      };
      final Set<String> toKeys = <String>{for (final Object? x in to) _key(x)};
      final List<Object?> add = <Object?>[
        for (final Object? x in to)
          if (!fromKeys.contains(_key(x))) x,
      ];
      final List<Object?> drop = <Object?>[
        for (final (int i, Object? x) in from.indexed)
          if (!toKeys.contains(_key(x))) <String, Object?>{'i': i, 'v': x},
      ];
      // A change of order alone (a food used again) is nothing to undo.
      if (add.isEmpty && drop.isEmpty) continue;
      changes[field] = <String, Object?>{'add': add, 'drop': drop};
    } else {
      changes[field] = <String, Object?>{'was': a, 'now': b};
    }
  }
  return changes;
}

/// [state] with the action behind undo record [id] taken back, and the
/// record's summary; throws [UndoRefused] when the record is gone or has
/// expired, or when anything it made has changed since.
(CoachState, String) undoAction(CoachState state, String id, DateTime now) {
  final UndoRecord? u = state.undos
      .where((UndoRecord u) => u.id == id)
      .firstOrNull;
  if (u == null || !u.until.isAfter(now)) throw const UndoRefused('gone');
  final Map<String, Object?> json = state.toJson();
  for (final MapEntry<String, Object?> e in u.changes.entries) {
    final Map<String, Object?> c = mapIn(e.value);
    final Object? current = json[e.key];
    if (c.containsKey('was')) {
      if (_key(current) != _key(c['now'])) throw const UndoRefused('changed');
      if (c['was'] == null) {
        json.remove(e.key);
      } else {
        json[e.key] = c['was'];
      }
      continue;
    }
    final List<Object?> list = <Object?>[
      ...((current is List) ? current : const <Object?>[]),
    ];
    for (final Object? added in (c['add'] as List<Object?>?) ?? <Object?>[]) {
      final int at = list.indexWhere((Object? x) => _key(x) == _key(added));
      if (at < 0) throw const UndoRefused('changed');
      list.removeAt(at);
    }
    for (final Object? dropped
        in (c['drop'] as List<Object?>?) ?? <Object?>[]) {
      final Map<String, Object?> d = mapIn(dropped);
      final int i = intIn(d['i'], 0, 1 << 20) ?? list.length;
      list.insert(i > list.length ? list.length : i, d['v']);
    }
    json[e.key] = list;
  }
  final CoachState undone = CoachState.fromJson(json);
  return (
    undone.copyWith(
      undos: <UndoRecord>[
        for (final UndoRecord x in state.undos)
          if (x.id != id) x,
      ],
    ),
    u.summary,
  );
}

/// The change that takes [undo] back in the food log, where the meal is now
/// [stored] (null when it is not there). Throws [UndoRefused] `changed` when
/// the meal is not as the action left it.
MealWrite mealUndone(MealUndo undo, LoggedMeal? stored) {
  final String? now = stored == null ? null : mealMark(stored.entry);
  if (now != undo.now) throw const UndoRefused('changed');
  return MealWrite(
    undo.doc,
    createdAt: undo.createdAt,
    creates: undo.now == null,
    entry: undo.was,
    was: stored?.entry,
  );
}

/// What else [undo] takes back, on a [desk] holding its entries and meals as
/// now stored. Throws [UndoRefused] `changed` as [mealUndone] does.
EventChange besideUndone(MealUndo undo, EventDesk desk) {
  if (!desk.undo(undo.beside)) throw const UndoRefused('changed');
  return desk.take();
}

/// What takes back a `log_habit`'s [logged] change, on a [desk] holding its
/// entries as now stored. Throws [UndoRefused] `changed` as [mealUndone] does.
EventChange loggedUndone(EventChange logged, EventDesk desk) {
  if (!desk.undo(logged)) throw const UndoRefused('changed');
  return desk.take();
}

/// Why an undo was not made: `gone` (expired or already undone) or
/// `changed` (something since has changed what it made).
class UndoRefused implements Exception {
  const UndoRefused(this.reason);
  final String reason;

  @override
  String toString() => 'UndoRefused($reason)';
}

String _day(DateTime d) => weekdayName(d);

/// "45 g Skyr: 28 kcal, 5 g protein" after [before], at most 160
/// characters, the last items only counted when their names do not fit;
/// [estimateWord] when any of it is an estimate.
String _mealWords(String before, MealEntry m) {
  final String said = energyWords(m.totals.sum);
  final String figures = said.isEmpty
      ? ''
      : ': ${m.est ? estimateWord : ''}$said';
  if (m.items.isEmpty) return '$before a meal$figures';
  // One serving of something not saved is only its name.
  final List<String> names = <String>[
    for (final MealItem i in m.items)
      !i.saved && i.unit == AmountUnit.serving && i.amount == 1
          ? i.name
          : i.words,
  ];
  String line(int named) => <String>[
    '$before ${names.take(named).join(', ')}',
    if (named < names.length) ' and ${names.length - named} more',
    figures,
  ].join();
  // A name is at most 60 characters, so one always fits.
  int named = names.length;
  while (named > 1 && line(named).length > 160) {
    named--;
  }
  return line(named);
}

String? _energyHint(CoachAction a) {
  String? of(String name, Nutrients? n, String per) => n?.macroKcal == null
      ? null
      : '$name: the macros add up to ${n!.macroKcal!.round()} kcal$per, '
            'not ${n.kcal!.round()}';
  return switch (a) {
    SaveFood(:final FoodUnit unit) => of(
      a.name,
      a.per100,
      ' per 100 ${unit.name}',
    ),
    LogMeal(:final List<MealItemSpec>? items) ||
    FixMeal(:final List<MealItemSpec>? items) => () {
      final MealItemSpec? bad = items
          ?.where((MealItemSpec i) => i.refusal == 'energy')
          .firstOrNull;
      return bad == null ? null : of(bad.name, bad.nutrients, '');
    }(),
    _ => null,
  };
}

/// The items for the log and the state with their foods the last used;
/// refuses `no_food` and `unit`.
(CoachState, List<MealItem>) _items(
  CoachState s,
  List<MealItemSpec> specs,
  _MealLog log,
) {
  CoachState t = s;
  final List<MealItem> out = <MealItem>[];
  for (final MealItemSpec i in specs) {
    final (MealItem? item, String? why) = i.resolve(log.foods(t.foods));
    if (item == null) throw _Refused(why!, i.name);
    if (item.saved) t = t.copyWith(foods: usedFood(t.foods, item.name));
    out.add(item);
  }
  return (t, out);
}

// What the coach can see of [m]: not what it counts as.
MealEntry _bare(MealEntry m) => m.copyWith(
  items: <MealItem>[for (final MealItem i in m.items) i.counting(null)],
);

(CoachState, String, ExtraMessage?) _apply(
  CoachState s,
  CoachAction a,
  CoachMenu menu,
  DateTime now,
  List<ScheduledSession> table,
  List<SessionLog> logs,
  String Function() newMessageId,
  CoachLoads? loads,
  bool inPounds,
  void Function(OutcomeChange change) tell,
  _MealLog log,
) {
  final DateTime today = startOfDay(now);
  switch (a) {
    case SetWeek(
      :final DateTime weekStart,
      :final List<PlacedSession> sessions,
      :final String why,
    ):
      final AuthoredWeek? old = authoredWeekFor(s.weeks, weekStart);
      final List<PlannedSession> base =
          old?.sessions ?? _tableWeek(table, weekStart);
      final Set<String> logged = <String>{
        for (final SessionLog l in logs) ?l.ref,
      };
      // Past days, and today's sessions already logged, stay as they were.
      final List<PlannedSession> kept = <PlannedSession>[
        for (final PlannedSession p in base)
          if (p.ref.day.isBefore(today) ||
              (p.ref.day == today && logged.contains('${p.ref}')))
            p,
      ];
      final Map<DateTime, int> next = <DateTime, int>{};
      int ordinalFor(DateTime day) {
        final int n = next[day] ?? _highestOrdinal(s, day, also: base) + 1;
        next[day] = n + 1;
        return n;
      }

      final List<PlannedSession> placed = <PlannedSession>[
        for (final PlacedSession p in sessions)
          _placed(p.session, SessionRef(p.day, ordinalFor(p.day)), menu),
      ];
      for (final DateTime day in <DateTime>{
        for (final PlannedSession p in placed) p.ref.day,
      }) {
        final int count = <PlannedSession>[
          ...kept,
          ...placed,
        ].where((PlannedSession p) => p.ref.day == day).length;
        if (count > 2) throw const _Refused('per_day');
      }
      final AuthoredWeek week = AuthoredWeek(
        weekStart: weekStart,
        sessions: <PlannedSession>[...kept, ...placed]
          ..sort(
            (PlannedSession x, PlannedSession y) =>
                x.ref.day.compareTo(y.ref.day),
          ),
        setAt: now,
        why: why,
      );
      tell(
        OutcomeChange(
          what: 'Week of ${dateWords(weekStart)}',
          now: sessions.length == 1
              ? '1 session'
              : '${sessions.length} sessions',
        ),
      );
      return (
        _withWeek(s, week),
        '${sessions.length} sessions set for the week of ${dateWords(weekStart)}',
        null,
      );

    case MoveSession(:final SessionRef session, :final DateTime to):
      CoachState t = _materialise(s, session.day, table);
      t = _materialise(t, to, table);
      final PlannedSession p = _find(t, session);
      final AuthoredWeek target = authoredWeekFor(t.weeks, to)!;
      if (target.sessions.where((PlannedSession q) => q.ref.day == to).length >=
          2) {
        throw const _Refused('per_day');
      }
      final SessionRef moved = SessionRef(to, _highestOrdinal(t, to) + 1);
      t = _withoutSession(t, session);
      final AuthoredWeek dest = authoredWeekFor(t.weeks, to)!;
      t = _withWeek(
        t,
        AuthoredWeek(
          weekStart: dest.weekStart,
          sessions: <PlannedSession>[
            ...dest.sessions,
            PlannedSession(moved, p.snapshot),
          ],
          setAt: dest.setAt,
          why: dest.why,
        ),
      );
      t = t.copyWith(
        moves: <MoveRecord>[...t.moves, MoveRecord(session, moved, now)],
      );
      tell(
        OutcomeChange(
          what: p.snapshot.spec.title,
          was: _day(session.day),
          now: _day(to),
        ),
      );
      return (t, 'Moved ${p.snapshot.spec.title} to ${_day(to)}', null);

    case SkipSession(
      :final SessionRef session,
      :final bool owed,
      :final String why,
    ):
      CoachState t = _materialise(s, session.day, table);
      final PlannedSession p = _find(t, session);
      t = _withoutSession(t, session);
      t = t.copyWith(
        ledger: <LedgerEntry>[
          ...t.ledger,
          LedgerEntry(
            ref: session,
            snapshot: p.snapshot,
            closedAt: now,
            skip: owed ? SkipKind.owed : SkipKind.excused,
            skipWhy: why,
            miss: missCostFor(t.intake),
          ),
        ],
      );
      tell(
        OutcomeChange(
          what: p.snapshot.spec.title,
          was: _day(session.day),
          now: owed ? 'Skipped, owed' : 'Excused',
        ),
      );
      return (
        t,
        '${p.snapshot.spec.title} on ${_day(session.day)} '
            '${owed ? 'skipped, owed' : 'excused'}',
        null,
      );

    case SwapExercise(
      :final SessionRef session,
      :final String from,
      :final String to,
    ):
      final CoachState t = _materialise(s, session.day, table);
      final PlannedSession p = _find(t, session);
      final SessionSpec spec = p.snapshot.spec;
      if (!spec.steps.any((StepSpec x) => x.variant == from)) {
        throw const _Refused('not_in_session');
      }
      final SessionSpec changed = spec.withSteps(
        (int _, StepSpec x) =>
            x.variant == from ? x.swappedTo(to, menu[to]?.name) : x,
      );
      tell(
        OutcomeChange(
          what: spec.title,
          was: menu[from]?.name ?? from,
          now: menu[to]?.name ?? to,
        ),
      );
      return (
        _replaced(t, p, changed, menu, loads),
        'Swapped ${menu[from]?.name ?? from} for ${menu[to]?.name ?? to} '
            'in ${spec.title}',
        null,
      );

    case AdjustDose():
      final CoachState t = _materialise(s, a.session.day, table);
      final PlannedSession p = _find(t, a.session);
      final SessionSpec spec = p.snapshot.spec;
      if (a.step >= spec.steps.length) throw const _Refused('no_step');
      StepSpec? changedStep;
      final SessionSpec changed = spec.withSteps(
        (int index, StepSpec x) =>
            index == a.step ? changedStep = adjusted(x, a) : x,
        rounds: (int _, GroupSpec g, List<StepSpec> steps) =>
            a.rounds != null &&
                steps.any((StepSpec x) => identical(x, changedStep))
            ? a.rounds!
            : g.rounds,
      );
      // A warm-up step has no group to repeat. A cool-down step's rounds
      // are passed over, as they always were.
      if (a.rounds != null && a.step < spec.warmup.length) {
        throw const _Refused('rounds');
      }
      if (changedStep case final StepSpec after) {
        final StepSpec before = spec.steps[a.step];
        int? rounds(SessionSpec x) {
          int at = a.step - x.warmup.length;
          for (final GroupSpec g in x.groups) {
            if (at < 0) break;
            if (at < g.steps.length) return g.rounds;
            at -= g.steps.length;
          }
          return null;
        }

        if (doseChange(
              before,
              after,
              name: after.name ?? menu[after.variant]?.name ?? 'A step',
              roundsWas: rounds(spec),
              roundsNow: rounds(changed),
              inPounds: inPounds,
            )
            case final OutcomeChange c) {
          tell(c);
        }
      }
      return (
        _replaced(
          t,
          p,
          changed,
          menu,
          loads,
          loadAt: a.kg == null ? null : a.step,
        ),
        'Changed ${changedStep?.name ?? menu[changedStep!.variant]?.name ?? 'a step'} '
            'in ${spec.title}',
        null,
      );

    case LogMeal(:final List<MealItemSpec>? items):
      final (CoachState t, List<MealItem> eaten) = _items(
        s,
        items ?? const <MealItemSpec>[],
        log,
      );
      final MealEntry entry = items == null
          ? plainMeal(
              day: a.day,
              time: a.time,
              text: a.text,
              at: now,
              proteinG: a.proteinG,
              kcal: a.kcal,
            )
          : MealEntry(
              day: a.day,
              time: a.time,
              text: a.text,
              items: eaten,
              at: now,
            );
      log.add(
        entry,
        log.foods(t.foods),
        another: <int>{
          for (final (int i, MealItemSpec x)
              in (items ?? const <MealItemSpec>[]).indexed)
            if (x.another) i,
        },
      );
      return (t, _mealWords('Logged', entry), null);

    case FixMeal(:final String meal, :final List<MealItemSpec>? items):
      final LoggedMeal? found = log[meal];
      if (found == null || !found.editable) throw const _Refused('no_meal');
      final MealEntry was = found.entry;
      if (a.remove) {
        log.change(meal, null, log.foods(s.foods));
        return (s, _mealWords('Deleted', was), null);
      }
      final (CoachState t, List<MealItem> eaten) = _items(
        s,
        items ?? const <MealItemSpec>[],
        log,
      );
      final MealEntry entry = was.copyWith(
        day: a.day,
        time: a.time,
        text: a.text,
        items: items == null ? null : eaten,
      );
      if (mealMark(_bare(entry)) == mealMark(_bare(was))) {
        throw const _Refused('same');
      }
      log.change(meal, entry, log.foods(t.foods));
      final String what = textIn(was.text, 80) ?? 'A meal';
      String when(MealEntry m) =>
          '${_day(m.day)}${m.time == null ? '' : ' ${m.time}'}';
      String figures(MealEntry m) {
        final String said = energyWords(m.totals.sum);
        return said.isEmpty ? 'not known' : said;
      }
      if (items != null) {
        tell(OutcomeChange(what: what, was: figures(was), now: figures(entry)));
        return (t, _mealWords('Changed a meal to', entry), null);
      }
      if (when(entry) != when(was)) {
        tell(OutcomeChange(what: what, was: when(was), now: when(entry)));
        return (t, 'Moved a meal to ${when(entry)}', null);
      }
      return (t, 'Changed a meal’s description', null);

    case SaveFood(:final String name, :final String? photo):
      if (photo != null && !s.album.any((AlbumPhoto p) => p.id == photo)) {
        throw const _Refused('no_photo');
      }
      final Nutrients per100 = a.per100!;
      final String said = energyWords(per100);
      return (
        s.copyWith(
          foods: withFood(
            s.foods,
            Food(
              name: name,
              brand: a.brand,
              unit: a.unit,
              per100: per100,
              serving: a.serving,
              pack: a.pack,
              source: a.source,
              at: now,
              photo: photo,
              // A label read again is the same food.
              counts: foodNamed(s.foods, name)?.counts,
            ),
          ),
        ),
        said.isEmpty
            ? 'Saved $name'
            : 'Saved $name: ${a.source == FoodSource.estimate ? 'about ' : ''}'
                  '$said per 100 ${a.unit.name}',
        null,
      );

    case SaveBatch(
      :final String name,
      :final double? madeG,
      :final int? servings,
    ):
      final (CoachState t, List<MealItem> went) = _items(s, a.items, log);
      final List<Food>? shelf = log.shelf;
      final Food food = batchFood(
        name: name,
        items: went,
        madeG: madeG,
        servings: servings,
        at: now,
        counts: shelf == null ? foodNamed(t.foods, name)?.counts : null,
      );
      final String? wrong = food.per100.isEmpty
          ? 'nutrients'
          : checkNutrients(food.per100, weight: food.weightless ? null : 100);
      if (wrong != null) throw _Refused(wrong, name);
      final String said = energyWords(food.per100);
      // In a household the batch is the household's, a document of its own
      // written after the state, as the kitchen is.
      if (shelf != null) {
        log
          ..shelf = withFood(shelf, food)
          ..batches.add(food);
      }
      return (
        shelf != null ? t : t.copyWith(foods: withFood(t.foods, food)),
        said.isEmpty
            ? 'Saved $name'
            : 'Saved $name: ${food.source == FoodSource.estimate ? 'about ' : ''}'
                  '$said ${food.weightless ? 'a serving' : 'per 100 g'}',
        null,
      );

    case NotePhoto(
      :final String photo,
      :final PhotoKind kind,
      :final String note,
    ):
      if (!s.album.any((AlbumPhoto p) => p.id == photo)) {
        throw const _Refused('no_photo');
      }
      return (
        s.copyWith(
          album: fittingAlbum(<AlbumPhoto>[
            for (final AlbumPhoto p in s.album)
              if (p.id == photo) p.noted(kind, note) else p,
          ]),
        ),
        'Noted a photo: $note',
        null,
      );

    case Remember(:final String note, :final MemoryTopic topic):
      if (s.memory.length >= maxMemory) throw const _Refused('memory_full');
      return (
        s.copyWith(
          memory: <MemoryNote>[
            ...s.memory,
            MemoryNote(
              id: 'm${s.nextMemory}',
              note: note,
              topic: topic,
              at: now,
            ),
          ],
          nextMemory: s.nextMemory + 1,
        ),
        'Noted: $note',
        null,
      );

    case Forget(:final String memoryId):
      if (!s.memory.any((MemoryNote n) => n.id == memoryId)) {
        throw const _Refused('no_memory');
      }
      return (
        s.copyWith(
          memory: <MemoryNote>[
            for (final MemoryNote n in s.memory)
              if (n.id != memoryId) n,
          ],
        ),
        'Forgot a note',
        null,
      );

    case AskIntake(:final IntakeQuestion question):
      final IntakeState intake = s.intake;
      final int open = intake.coachQuestions
          .where((IntakeQuestion q) => !intake.answers.containsKey(q.id))
          .length;
      if (open >= maxOpenCoachQuestions ||
          intake.coachQuestions.length >= maxCoachQuestions) {
        throw const _Refused('too_many_questions');
      }
      final String id = 'c${intake.nextCoachQuestion}';
      final IntakeQuestion asked = IntakeQuestion.fromJson(<String, Object?>{
        ...question.toJson(),
        'id': id,
      }, coachAdded: true)!;
      return (
        s.copyWith(
          intake: IntakeState(
            answers: intake.answers,
            history: intake.history,
            coachQuestions: <IntakeQuestion>[...intake.coachQuestions, asked],
            nextCoachQuestion: intake.nextCoachQuestion + 1,
            finishedAt: intake.finishedAt,
            reaskedAt: intake.reaskedAt,
            stale: intake.stale,
          ),
        ),
        'Asked: ${question.text}',
        null,
      );

    case MarkStale(:final List<String> answers):
      final IntakeState intake = s.intake;
      final Set<String> already = intake.staleIds;
      if (answers.every(already.contains)) throw const _Refused('same');
      return (
        s.copyWith(
          intake: intake.withStale(<String, DateTime>{
            for (final MapEntry<String, DateTime> e in intake.stale.entries)
              if (already.contains(e.key)) e.key: e.value,
            for (final String id in answers)
              if (!already.contains(id)) id: now,
          }),
        ),
        answers.length == 1
            ? 'Marked an answer out of date'
            : 'Marked ${answers.length} answers out of date',
        null,
      );

    case LogHabit(:final String habit, :final DateTime day):
      if (!s.seesHabits) throw const _Refused('no_habits');
      final List<Vice> named = <Vice>[
        for (final Vice v in log.desk.habits ?? const <Vice>[])
          if (!v.archived &&
              !v.locked &&
              v.name.toLowerCase() == habit.toLowerCase())
            v,
      ];
      if (named.isEmpty) throw const _Refused('unknown_habit');
      if (named.length > 1) throw const _Refused('same_name');
      final Vice v = named.single;
      // A meal in this reply that already counted it.
      if (!a.another &&
          log.counted.any(
            (EntryRecord e) => e.habit == v.id && daysBetween(e.at, day) == 0,
          )) {
        throw const _Refused('counted');
      }
      final EntryRecord? e = log.logHabit(v.id, a, <String>[
        for (final UndoRecord u in s.undos) ...u.took,
      ]);
      if (e == null) throw const _Refused('unknown_habit');
      return (s, 'Logged ${v.unit.label(e.measure)} of ${v.name}', null);

    case Commend(:final String title, :final String text):
      final DateTime week = mondayOf(today);
      if (s.commendations.any((CommendationRecord c) => c.week == week)) {
        throw const _Refused('one_a_week');
      }
      final String id = newMessageId();
      return (
        s.copyWith(
          commendations: <CommendationRecord>[
            ...s.commendations,
            CommendationRecord(
              week: week,
              title: title,
              at: now,
              messageId: id,
            ),
          ],
        ),
        'Commended: $title',
        ExtraMessage(
          id,
          CoachMessage(
            role: MessageRole.coach,
            at: now,
            text: text,
            commendation: title,
          ),
        ),
      );

    case WeeklyVerdict(
      :final DateTime week,
      :final Grade grade,
      :final String text,
    ):
      if (s.verdicts.any((VerdictRecord v) => v.week == week)) {
        throw const _Refused('already_given');
      }
      final String id = newMessageId();
      return (
        s.copyWith(
          verdicts: <VerdictRecord>[
            ...s.verdicts,
            VerdictRecord(week: week, grade: grade, at: now, messageId: id),
          ],
        ),
        'Week of ${dateWords(week)}: ${grade.letter}',
        ExtraMessage(
          id,
          CoachMessage(
            role: MessageRole.coach,
            at: now,
            text: text,
            verdictWeek: week,
            verdictGrade: grade,
          ),
        ),
      );

    case WriteOffOwed(:final SessionRef owed, :final String why):
      final int i = s.ledger.indexWhere((LedgerEntry e) => e.ref == owed);
      if (i < 0) throw const _Refused('no_entry');
      final LedgerEntry e = s.ledger[i];
      if (e.skip == SkipKind.excused || e.writtenOffAt != null) {
        throw const _Refused('not_owed');
      }
      if (logs.any(
        (SessionLog l) =>
            (l.ref == '$owed' || l.makesUp == '$owed') &&
            l.outcome != SessionOutcome.skipped,
      )) {
        throw const _Refused('not_owed');
      }
      return (
        s.copyWith(
          ledger: <LedgerEntry>[...s.ledger]..[i] = e.writtenOff(now, why),
        ),
        'Wrote off ${e.snapshot?.spec.title ?? 'a session'} from '
            '${_day(owed.day)}',
        null,
      );

    case SuggestPurchase(
      :final String item,
      :final double? price,
      :final String currency,
      :final String? url,
    ):
      final DateTime week = mondayOf(today);
      final int thisWeek = s.purchases
          .where((PurchaseRecord p) => !p.at.isBefore(week))
          .length;
      if (thisWeek >= purchasesPerWeek) throw const _Refused('two_a_week');
      if (s.purchases.any(
        (PurchaseRecord p) =>
            p.status == PurchaseStatus.open &&
            p.suggestion.item.toLowerCase() == item.toLowerCase(),
      )) {
        throw const _Refused('already_open');
      }
      return (
        s.copyWith(
          purchases: <PurchaseRecord>[
            ...s.purchases,
            PurchaseRecord(id: 'p${s.nextPurchase}', suggestion: a, at: now),
          ],
          nextPurchase: s.nextPurchase + 1,
        ),
        [
          'Suggested: $item',
          if (price != null) _price(price, currency),
          if (url != null) 'at ${Uri.tryParse(url)?.host ?? url}',
        ].join(', ').replaceFirst(', at', ' at'),
        null,
      );

    case Notify(
      :final String text,
      :final DateTime? at,
      :final CheckInTopic topic,
    ):
      if (at == null) {
        return (s.copyWith(quietNotice: text), 'Quiet notice: $text', null);
      }
      final List<PendingCheckIn> pending = <PendingCheckIn>[
        for (final PendingCheckIn c in s.checkIns)
          if (c.at.isAfter(now) && c.at != at) c,
      ];
      if (pending.length >= maxCheckIns) throw const _Refused('three_pending');
      return (
        s.copyWith(
          checkIns: <PendingCheckIn>[
            ...pending,
            PendingCheckIn(at, topic, text: text),
          ],
        ),
        'Check-in set for ${_day(at)} at ${_two(at.hour)}:${_two(at.minute)}',
        null,
      );

    case ScheduleCheckIn(:final DateTime at, :final CheckInTopic topic):
      final List<PendingCheckIn> pending = <PendingCheckIn>[
        for (final PendingCheckIn c in s.checkIns)
          if (c.at.isAfter(now) && c.at != at) c,
      ];
      if (pending.length >= maxCheckIns) throw const _Refused('three_pending');
      return (
        s.copyWith(
          checkIns: <PendingCheckIn>[...pending, PendingCheckIn(at, topic)],
        ),
        'Check-in set for ${_day(at)} at ${_two(at.hour)}:${_two(at.minute)}',
        null,
      );

    case CreditWorkout(:final String workout, :final SessionRef? session):
      final int i = s.workouts.indexWhere((WorkoutRecord w) => w.id == workout);
      if (i < 0) throw const _Refused('no_workout');
      final WorkoutRecord w = s.workouts[i];
      if (w.credit != null) throw const _Refused('already_credited');
      if (plannedWorkout(w, logTimes(logs))) {
        throw const _Refused('logged_session');
      }
      final String what = '${w.activity}, ${w.minutes} min';
      if (session == null) {
        return (
          s.copyWith(
            workouts: <WorkoutRecord>[...s.workouts]
              ..[i] = w.credited(WorkoutCredit.bonus, null),
          ),
          'Rewarded on top: $what',
          null,
        );
      }
      if (daysBetween(session.day, startOfDay(w.start)).abs() > 6) {
        throw const _Refused('too_far');
      }
      if (s.workouts.any((WorkoutRecord x) => x.creditRef == session)) {
        throw const _Refused('already_credited');
      }
      if (logs.any(
        (SessionLog l) =>
            (l.ref == '$session' || l.makesUp == '$session') &&
            l.outcome != SessionOutcome.skipped,
      )) {
        throw const _Refused('kept');
      }
      final LedgerEntry? entry = s.ledger
          .where((LedgerEntry e) => e.ref == session)
          .firstOrNull;
      final bool isToday = session.day == today;
      if (entry == null && !(isToday && _inPlan(s, table, session))) {
        throw const _Refused('no_session');
      }
      if (entry != null &&
          (entry.skip == SkipKind.excused || entry.writtenOffAt != null)) {
        throw const _Refused('not_owed');
      }
      return (
        s.copyWith(
          workouts: <WorkoutRecord>[...s.workouts]
            ..[i] = w.credited(WorkoutCredit.counts, session),
        ),
        'Counted $what as ${_day(session.day)}’s session',
        null,
      );

    case Commit(
      :final String what,
      :final DateTime by,
      :final String measure,
      :final int target,
    ):
      final int open = s.commitments
          .where((Commitment c) => c.status == CommitStatus.open)
          .length;
      if (open >= maxOpenCommitments) throw const _Refused('too_many_open');
      return (
        s.copyWith(
          commitments: <Commitment>[
            ...s.commitments,
            Commitment(
              id: 'k${s.nextCommitment}',
              what: what,
              made: now,
              by: by,
              measure: CommitMeasure.values.byName(measure),
              target: target,
            ),
          ],
          nextCommitment: s.nextCommitment + 1,
        ),
        'Holding you to: $what, by ${_day(by)} ${dateWords(by)}',
        null,
      );

    case SetBlock(
      :final DateTime start,
      :final int weeks,
      :final String goal,
      :final List<BlockPhase> phases,
      :final List<Retest> retests,
    ):
      final List<Retest> numbered = <Retest>[
        for (final (int i, Retest t) in retests.indexed)
          Retest(
            id: 't${s.nextRetest + i}',
            day: t.day,
            title: t.title,
            measure: t.measure,
          ),
      ];
      return (
        s.copyWith(
          block: TrainingBlock(
            start: start,
            weeks: weeks,
            goal: goal,
            phases: phases,
            retests: numbered,
            setAt: now,
          ),
          nextRetest: s.nextRetest + numbered.length,
        ),
        'Block set: $weeks weeks from ${_day(start)} ${dateWords(start)}',
        null,
      );

    case RecordRetest(:final String retest, :final DateTime day):
      final Retest? test = s.block?.retests
          .where((Retest t) => t.id == retest)
          .firstOrNull;
      if (test == null) throw const _Refused('no_retest');
      if (s.retestResults.any((RetestResult r) => r.retest == retest)) {
        throw const _Refused('already_given');
      }
      if (s.retestResults.length >= maxRetestResults) {
        throw const _Refused('state_full');
      }
      return (
        s.copyWith(
          retestResults: <RetestResult>[
            ...s.retestResults,
            RetestResult(
              retest: retest,
              title: test.title,
              measure: test.measure,
              day: day,
              value: a.value,
              at: now,
            ),
          ],
        ),
        'Recorded: ${test.title}, ${retestValueWords(a.value, test.measure)}',
        null,
      );

    case EndSession():
      throw const _Refused('no_live');

    case Decide():
      throw const _Refused('no_breach');

    // applyActions writes them before this is reached.
    case LogWeight():
      throw StateError('a weigh-in is not the coach state');
    case KitchenSet() ||
        KitchenAdd() ||
        KitchenUse() ||
        SetMealPlan() ||
        Cooked():
      throw StateError('the kitchen is not the coach state');

    case RefusedAction(:final String reason):
      throw _Refused(reason);
  }
}

// Whether [ref] is in today's plan: the authored week's, or the table's.
bool _inPlan(CoachState s, List<ScheduledSession> table, SessionRef ref) {
  if (authoredWeekFor(s.weeks, ref.day) case final AuthoredWeek w) {
    return w.sessions.any((PlannedSession p) => p.ref == ref);
  }
  return table.any((ScheduledSession t) => t.ref == '$ref');
}

String _two(int n) => n.toString().padLeft(2, '0');

String _price(double price, String currency) {
  final String amount = price == price.roundToDouble()
      ? price.toStringAsFixed(0)
      : price.toStringAsFixed(2);
  final String? sign = const <String, String>{
    'GBP': '£',
    'USD': r'$',
    'EUR': '€',
  }[currency];
  return sign == null ? '$amount $currency' : '$sign$amount';
}

/// The table's sessions of the week starting [monday], as the coach's.
List<PlannedSession> _tableWeek(
  List<ScheduledSession> table,
  DateTime monday,
) => <PlannedSession>[
  for (final ScheduledSession t in table)
    if (daysBetween(monday, startOfDay(t.at)) case final int o
        when o >= 0 && o < 7)
      if (SessionRef.parse(t.ref) case final SessionRef ref)
        if (snapshotOf(t.plan) case final SessionSnapshot snap)
          PlannedSession(ref, snap),
];

/// [s] with the week holding [day] copied from the table, unless the coach
/// already wrote it.
CoachState _materialise(
  CoachState s,
  DateTime day,
  List<ScheduledSession> table,
) {
  if (authoredWeekFor(s.weeks, day) != null) return s;
  final DateTime monday = mondayOf(day);
  return _withWeek(
    s,
    AuthoredWeek(
      weekStart: monday,
      sessions: _tableWeek(table, monday),
      setAt: DateTime.fromMillisecondsSinceEpoch(0),
    ),
  );
}

CoachState _withWeek(CoachState s, AuthoredWeek week) {
  final List<AuthoredWeek> weeks =
      <AuthoredWeek>[
        for (final AuthoredWeek w in s.weeks)
          if (w.weekStart != week.weekStart) w,
        week,
      ]..sort(
        (AuthoredWeek a, AuthoredWeek b) => a.weekStart.compareTo(b.weekStart),
      );
  return s.copyWith(
    weeks: weeks.length > maxAuthoredWeeks
        ? weeks.sublist(weeks.length - maxAuthoredWeeks)
        : weeks,
  );
}

PlannedSession _find(CoachState s, SessionRef ref) {
  for (final AuthoredWeek w in s.weeks) {
    for (final PlannedSession p in w.sessions) {
      if (p.ref == ref) return p;
    }
  }
  throw const _Refused('no_session');
}

CoachState _withoutSession(CoachState s, SessionRef ref) => s.copyWith(
  weeks: <AuthoredWeek>[
    for (final AuthoredWeek w in s.weeks)
      AuthoredWeek(
        weekStart: w.weekStart,
        sessions: <PlannedSession>[
          for (final PlannedSession p in w.sessions)
            if (p.ref != ref) p,
        ],
        setAt: w.setAt,
        why: w.why,
      ),
  ],
);

/// [p] with [spec] in place of its session, refused unless it still passes
/// the session's bounds. Only the step at [loadAt], whose load the change
/// set, is held to the kit's loads, as functions/coach_talk.js holds it: a
/// load already in the plan that the kit cannot make must not refuse a
/// change to another step, or two such steps in one session block each
/// other's fixes.
CoachState _replaced(
  CoachState s,
  PlannedSession p,
  SessionSpec spec,
  CoachMenu menu,
  CoachLoads? loads, {
  int? loadAt,
}) {
  final StepSpec? set = loadAt == null ? null : spec.steps[loadAt];
  final String? why =
      checkSession(spec, menu) ??
      switch ((set?.kg, menu[set?.variant ?? ''])) {
        (final double kg, final MenuItem item) => checkLoad(kg, item, loads),
        _ => null,
      };
  if (why != null) {
    throw _Refused(
      why,
      why == 'load' && set != null
          ? loadHint(<StepSpec>[set], menu, loads)
          : null,
    );
  }
  final PlannedSession next = PlannedSession(
    p.ref,
    SessionSnapshot(
      key: p.snapshot.key,
      spec: spec,
      minutes: estimateMinutes(spec, menu),
    ),
  );
  return s.copyWith(
    weeks: <AuthoredWeek>[
      for (final AuthoredWeek w in s.weeks)
        AuthoredWeek(
          weekStart: w.weekStart,
          sessions: <PlannedSession>[
            for (final PlannedSession q in w.sessions)
              q.ref == p.ref ? next : q,
          ],
          setAt: w.setAt,
          why: w.why,
        ),
    ],
  );
}

/// The highest ordinal [day] has had in the plan or the ledger, so a new one
/// is never a reused handle.
int _highestOrdinal(
  CoachState s,
  DateTime day, {
  List<PlannedSession> also = const <PlannedSession>[],
}) {
  int high = 0;
  for (final SessionRef r in <SessionRef>[
    for (final AuthoredWeek w in s.weeks)
      for (final PlannedSession p in w.sessions) p.ref,
    for (final PlannedSession p in also) p.ref,
    for (final LedgerEntry e in s.ledger) e.ref,
    for (final MoveRecord m in s.moves) ...<SessionRef>[m.from, m.to],
  ]) {
    if (r.day == day && r.ordinal > high) high = r.ordinal;
  }
  return high;
}

/// A coach's session placed under [ref], its names filled in from the menu
/// so the snapshot reads even if a variant is withdrawn.
PlannedSession _placed(SessionSpec spec, SessionRef ref, CoachMenu menu) {
  final SessionSpec filled = spec.withSteps(
    (int _, StepSpec x) => x.copyWith(name: menu[x.variant]?.name),
  );
  final DateTime d = ref.day;
  return PlannedSession(
    ref,
    SessionSnapshot(
      key: 'c-${d.year}${_two(d.month)}${_two(d.day)}-${ref.ordinal}',
      spec: filled,
      minutes: estimateMinutes(spec, menu),
    ),
  );
}

/// [x] with [a]'s doses, load and bounds, each range of the bounds [a]
/// names replacing the step's and the rest kept; a sequence of moves keeps
/// its shares of a new time (`movesFor`).
StepSpec adjusted(StepSpec x, AdjustDose a) => x.copyWith(
  sets: a.sets,
  reps: a.reps,
  restSec: a.restSec,
  seconds: a.seconds,
  zone: a.zone,
  kg: a.kg,
  bounds: a.bounds?.over(x.bounds),
  moves: a.seconds == null ? null : movesFor(x.moves, a.seconds!),
);

String _kgWord(double kg) => kg == kg.roundToDouble() ? '${kg.round()}' : '$kg';

/// What a `load` refusal says beside its code: the first of [steps] whose
/// load the kit cannot be set to, with the two nearest it can. Null when
/// no step is at fault that way (a load on an exercise that takes none).
String? loadHint(List<StepSpec> steps, CoachMenu menu, CoachLoads? loads) {
  for (final StepSpec step in steps) {
    final double? kg = step.kg;
    final MenuItem? item = menu[step.variant];
    final LoadKind? kind = item?.load;
    final List<double>? list = loads?[kind];
    if (kg == null || kind == null || list == null) continue;
    if (loads!.allows(kind, kg)) continue;
    final List<double> near = nearestLoads(list, kg);
    if (near.isEmpty) return '${item!.name}: the kit has no load for it';
    return '${item!.name}: ${_kgWord(kg)} kg is not a load the kit makes; '
        'nearest ${near.map(_kgWord).join(' or ')} kg';
  }
  return null;
}
