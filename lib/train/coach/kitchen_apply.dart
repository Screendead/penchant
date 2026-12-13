// What kitchen_set, kitchen_add, kitchen_use and set_meal_plan do on the
// device (docs/fitness/coach-kitchen.md, "Actions"). Neither the kitchen nor
// the plan is the coach's state: each action's documents come back as
// writes, made once the state is, and none leaves an undo.

import 'dart:convert';

import 'package:tracker/data/day.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';

/// A stateful refusal of a kitchen or plan action.
class KitchenRefused implements Exception {
  const KitchenRefused(this.reason, [this.hint]);
  final String reason;
  final String? hint;
}

/// The largest plan the envelope takes, less its length prefix.
const int maxPlanBytes = 262144 - 4;

const List<String> _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String _amount(double v) =>
    v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(1);

String _measure(double amount, KitchenUnit unit) => switch (unit) {
  KitchenUnit.g => '${_amount(amount)} g',
  KitchenUnit.ml => '${_amount(amount)} ml',
  KitchenUnit.item => _amount(amount),
};

/// Names that fit in 160 characters, and how many more.
String _names(Iterable<String> names) {
  final List<String> all = names.toList();
  final List<String> shown = <String>[];
  int length = 0;
  for (final String n in all) {
    if (shown.isNotEmpty && length + n.length + 2 > 160) break;
    shown.add(n);
    length += n.length + 2;
  }
  final int more = all.length - shown.length;
  return shown.join(', ') + (more > 0 ? ' and $more more' : '');
}

/// The kitchen and the plans as a reply's actions change them, and the
/// writes that make it so.
class KitchenLog {
  KitchenLog({
    required List<LoggedKitchenItem> items,
    required Map<String, String> handles,
    required List<LoggedMealPlan> plans,
    required this.newItemId,
    required this.newPlanId,
    this.currency,
  }) : _handles = handles {
    for (final LoggedKitchenItem i in items) {
      _items[i.id] = i.entry;
      _stored.add(i.id);
    }
    for (final LoggedMealPlan p in planByWeek(plans)) {
      _plans[p.weekStart] = (p.id, p.plan, false);
    }
  }

  final String Function() newItemId;
  final String Function() newPlanId;

  /// The request's currency, which a plan's prices are in.
  final String? currency;

  /// Document id to item, as the reply has left it.
  final Map<String, KitchenItem> _items = <String, KitchenItem>{};

  /// Ids whose document exists, or will once its write is made.
  final Set<String> _stored = <String>{};
  final Map<String, String> _handles;

  /// Week to (document id, plan, written by this reply).
  final Map<DateTime, (String, MealPlan, bool)> _plans =
      <DateTime, (String, MealPlan, bool)>{};

  final List<KitchenWrite> writes = <KitchenWrite>[];
  final List<MealPlanWrite> planWrites = <MealPlanWrite>[];

  /// [a] applied as of [now]: its summary. Throws [KitchenRefused], leaving
  /// nothing changed.
  String apply(CoachAction a, DateTime now) => switch (a) {
    KitchenSet() => _set(a, now),
    KitchenAdd() => _add(a, now),
    KitchenUse() => _use(a, now),
    SetMealPlan() => _plan(a, now),
    _ => throw ArgumentError.value(a.type, 'a', 'not a kitchen action'),
  };

  String _set(KitchenSet a, DateTime now) {
    final List<String> gone = <String>[
      for (final MapEntry<String, KitchenItem> e in _items.entries)
        if (e.value.place == a.place) e.key,
    ];
    final int after = _items.length - gone.length + a.items.length;
    if (after > maxKitchenItems) throw const KitchenRefused('kitchen_full');
    final List<KitchenWrite> made = <KitchenWrite>[];
    for (final String id in gone) {
      _items.remove(id);
      if (_stored.remove(id)) {
        made.add(KitchenWrite(id, createdAt: now, creates: false));
      }
    }
    for (final KitchenEntry e in a.items) {
      final String id = newItemId();
      final KitchenItem item = e.item(now);
      _items[id] = item;
      _stored.add(id);
      made.add(KitchenWrite(id, createdAt: now, creates: true, entry: item));
    }
    writes.addAll(made);
    final String place = switch (a.place) {
      KitchenPlace.fridge => 'fridge',
      KitchenPlace.freezer => 'freezer',
      KitchenPlace.cupboard => 'cupboards',
    };
    final int n = a.items.length;
    return n == 0
        ? 'Kitchen: $place set, empty'
        : 'Kitchen: $place set, $n item${n == 1 ? '' : 's'}';
  }

  String _add(KitchenAdd a, DateTime now) {
    final Map<String, KitchenItem> next = <String, KitchenItem>{..._items};
    final List<(String, bool, KitchenItem)> made =
        <(String, bool, KitchenItem)>[];
    for (final KitchenEntry e in a.items) {
      final String? same = next.entries
          .where(
            (MapEntry<String, KitchenItem> x) =>
                x.value.place == e.place &&
                sameName(x.value.name) == sameName(e.name),
          )
          .map((MapEntry<String, KitchenItem> x) => x.key)
          .firstOrNull;
      if (same == null) {
        final String id = newItemId();
        next[id] = e.item(now);
        made.add((id, true, next[id]!));
        continue;
      }
      final KitchenItem had = next[same]!;
      final bool adds =
          had.amount != null && e.amount != null && had.unit == e.unit;
      final KitchenItem item = had.copyWith(
        measure: adds
            ? () => (had.amount! + e.amount!, e.unit!)
            : e.amount == null
            ? null
            : () => (e.amount!, e.unit!),
        opened: e.opened ? true : null,
        useBy: e.useBy == null ? null : () => e.useBy,
        at: now,
        via: KitchenVia.coach,
      );
      next[same] = item;
      made.add((same, !_stored.contains(same), item));
    }
    if (next.length > maxKitchenItems) {
      throw const KitchenRefused('kitchen_full');
    }
    for (final (String id, bool creates, KitchenItem item) in made) {
      _items[id] = item;
      writes.add(
        KitchenWrite(id, createdAt: now, creates: creates, entry: item),
      );
      _stored.add(id);
    }
    return 'Kitchen: added ${_names(a.items.map((KitchenEntry e) => e.name))}';
  }

  String _use(KitchenUse a, DateTime now) {
    final List<(String, KitchenItem?)> changes = <(String, KitchenItem?)>[];
    final List<String> words = <String>[];
    for (final KitchenTake t in a.items) {
      final String? id = _handles[t.item];
      final KitchenItem? had = id == null ? null : _items[id];
      if (id == null || had == null) {
        throw KitchenRefused('no_item', t.item);
      }
      final double? amount = t.amount;
      if (amount == null) {
        changes.add((id, null));
        words.add('${had.name} used up');
        continue;
      }
      if (had.amount == null) throw KitchenRefused('no_amount', t.item);
      final double left = had.amount! - amount;
      if (left <= 1e-9) {
        changes.add((id, null));
        words.add('${had.name} used up');
      } else {
        changes.add((
          id,
          had.copyWith(
            measure: () => (left, had.unit!),
            at: now,
            via: KitchenVia.coach,
          ),
        ));
        words.add('Used ${_measure(amount, had.unit!)} of ${had.name}');
      }
    }
    for (final (String id, KitchenItem? item) in changes) {
      if (item == null) {
        _items.remove(id);
        if (_stored.remove(id)) {
          writes.add(KitchenWrite(id, createdAt: now, creates: false));
        }
      } else {
        _items[id] = item;
        writes.add(
          KitchenWrite(
            id,
            createdAt: now,
            creates: !_stored.contains(id),
            entry: item,
          ),
        );
        _stored.add(id);
      }
    }
    final String said = words.join('; ');
    return said.length <= 160 ? said : '${said.substring(0, 157)}...';
  }

  String _plan(SetMealPlan a, DateTime now) {
    final MealPlan given = a.plan;
    final (String, MealPlan, bool)? had = _plans[given.weekStart];
    final MealPlan stamped = MealPlan(
      weekStart: given.weekStart,
      kcal: given.kcal,
      why: given.why,
      avoid: given.avoid,
      days: given.days,
      at: now,
      prices: given.prices,
    ).inCurrency(currency).over(had?.$2, now);
    if (utf8.encode(jsonEncode(stamped.toJson())).length > maxPlanBytes) {
      throw const KitchenRefused('too_big');
    }
    final String id = had?.$1 ?? newPlanId();
    // A week this reply has written already: one write, a create if that
    // one was.
    final bool creates =
        had == null ||
        planWrites.any((MealPlanWrite w) => w.id == id && w.creates);
    _plans[given.weekStart] = (id, stamped, true);
    planWrites
      ..removeWhere((MealPlanWrite w) => w.id == id)
      ..add(MealPlanWrite(id, creates: creates, plan: stamped));
    final DateTime m = startOfDay(given.weekStart);
    final int meals = stamped.days
        .where((PlanDay d) => !d.day.isBefore(startOfDay(now)))
        .fold(0, (int n, PlanDay d) => n + d.meals.length);
    return 'Meals planned for the week of ${m.day} ${_months[m.month - 1]}: '
        '$meals';
  }
}
