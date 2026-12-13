// What kitchen_set, kitchen_add, kitchen_use, set_meal_plan and cooked do
// on the device (docs/fitness/coach-kitchen.md, "Actions" and "In a
// household"). Neither the kitchen nor the plan is the coach's state: each
// action's documents come back as writes, made once the state is, and none
// leaves an undo. A household's writes carry the `rev` each document was
// read at, and one reply writes each document once, so its own second write
// never conflicts with its first.

import 'dart:convert';

import 'package:tracker/data/day.dart';
import 'package:tracker/household/household_cook.dart';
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

/// A household turn's members: this phone's and the partner's uid, which
/// the request names `you` and `partner`.
class HouseholdTurn {
  const HouseholdTurn({required this.uid, this.partner});

  final String uid;
  final String? partner;

  /// An action's words to uids.
  Map<String, String> get stored => <String, String>{
    youKey: uid,
    partnerKey: ?partner,
  };

  /// A stored plan's uids to the request's words.
  Map<String, String> get request => <String, String>{
    uid: youKey,
    if (partner case final String p) p: partnerKey,
  };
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
    this.household,
    Map<String, SlotRef> slots = const <String, SlotRef>{},
    this.currency,
    this.children = const <String, String>{},
  }) : _handles = handles,
       _slots = slots {
    for (final LoggedKitchenItem i in items) {
      _items[i.id] = i.entry;
      _before[i.id] = i.entry;
      _stored.add(i.id);
      _revs[i.id] = i.rev;
    }
    for (final LoggedMealPlan p in planByWeek(plans)) {
      _plans[p.weekStart] = (p.id, p.plan, false);
      _planRevs[p.id] = p.rev;
    }
  }

  final String Function() newItemId;
  final String Function() newPlanId;

  /// A household turn's members; null outside a household.
  final HouseholdTurn? household;
  final Map<String, SlotRef> _slots;

  /// A household document's `rev` as read, by id.
  final Map<String, int?> _revs = <String, int?>{};
  final Map<String, int?> _planRevs = <String, int?>{};

  /// The slots this reply marked cooked.
  final Set<String> _cooked = <String>{};

  /// The request's currency, which a plan's prices are in.
  final String? currency;

  /// The request's child handles (`c1`) to their documents' ids: a plan is
  /// stored by id, so it reads the same whichever handles a later request
  /// gives.
  final Map<String, String> children;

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
  final List<CookWrite> cooks = <CookWrite>[];

  /// What this reply took from a household's kitchen.
  final List<KitchenTaken> taken = <KitchenTaken>[];

  /// [w], folded into this reply's earlier write of the same document: a
  /// create stays one, and a document created and removed in one reply is
  /// never written.
  void _write(KitchenWrite w) {
    final int at = writes.indexWhere((KitchenWrite x) => x.id == w.id);
    if (at < 0) {
      writes.add(
        KitchenWrite(
          w.id,
          createdAt: w.createdAt,
          creates: w.creates,
          entry: w.entry,
          baseRev: w.creates ? null : _revs[w.id],
        ),
      );
      return;
    }
    final KitchenWrite had = writes.removeAt(at);
    if (had.creates && w.entry == null) return;
    writes.add(
      KitchenWrite(
        w.id,
        createdAt: had.createdAt,
        creates: had.creates,
        entry: w.entry,
        baseRev: had.baseRev,
      ),
    );
  }

  /// [a] applied as of [now]: its summary. Throws [KitchenRefused], leaving
  /// nothing changed.
  String apply(CoachAction a, DateTime now) => switch (a) {
    KitchenSet() => _set(a, now),
    KitchenAdd() => _add(a, now),
    KitchenUse() => _use(a, now),
    SetMealPlan() => _plan(a, now),
    Cooked() => _cook(a, now),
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
    made.forEach(_write);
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
      _write(KitchenWrite(id, createdAt: now, creates: creates, entry: item));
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
          _write(KitchenWrite(id, createdAt: now, creates: false));
        }
      } else {
        _items[id] = item;
        _write(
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
    _took(a.items, now, dish: a.why);
    return _cut(words.join('; '));
  }

  String _cut(String said) =>
      said.length <= 160 ? said : '${said.substring(0, 157)}...';

  /// [takes] recorded for the member's summary, in a household turn.
  void _took(List<KitchenTake> takes, DateTime now, {String? dish}) {
    if (household != null) taken.addAll(_taken(takes, now, dish: dish));
  }

  List<KitchenTaken> _taken(
    List<KitchenTake> takes,
    DateTime now, {
    String? dish,
  }) => <KitchenTaken>[
    for (final KitchenTake t in takes)
      if (_handles[t.item] case final String id)
        if (_items[id] ?? _before[id] case final KitchenItem item)
          KitchenTaken(
            item: id,
            name: item.name,
            amount: t.amount,
            unit: t.amount == null ? null : item.unit,
            dish: dish,
            at: now,
          ),
  ];

  /// Items as the request had them, for the names of those used up.
  final Map<String, KitchenItem> _before = <String, KitchenItem>{};

  /// The takes [a] names, each item checked as kitchen_use's are; throws
  /// [KitchenRefused].
  Map<String, double?> _takes(List<KitchenTake> takes) {
    final Map<String, double?> out = <String, double?>{};
    for (final KitchenTake t in takes) {
      final String? id = _handles[t.item];
      final KitchenItem? had = id == null ? null : _items[id];
      if (id == null || had == null) throw KitchenRefused('no_item', t.item);
      if (t.amount != null && had.amount == null) {
        throw KitchenRefused('no_amount', t.item);
      }
      out[id] = t.amount;
    }
    return out;
  }

  /// A household meal marked cooked and its uses taken: checked here
  /// against the plan as the request had it (and as this reply changed it),
  /// made in one transaction once the state is (cooks). Nothing here takes
  /// the uses off the items: the transaction does, from what is stored then,
  /// so a later kitchen_use in this reply takes from the amount as read.
  String _cook(Cooked a, DateTime now) {
    final HouseholdTurn? h = household;
    if (h == null) throw const KitchenRefused('no_household');
    final SlotRef? ref = _slots[a.slot];
    final (String, MealPlan, bool)? had = ref == null ? null : _plans[ref.week];
    if (ref == null || had == null) throw KitchenRefused('no_slot', a.slot);
    final MealPlan plan = had.$2;
    final PlanDay? day = plan.dayOf(ref.day);
    final int at =
        day?.meals.indexWhere(
          (PlannedMeal m) =>
              m.slot == ref.slot && sameName(m.name) == sameName(ref.name),
        ) ??
        -1;
    if (day == null || at < 0) throw KitchenRefused('no_slot', a.slot);
    final PlannedMeal meal = day.meals[at];
    if (!meal.cooked) throw KitchenRefused('leftover', a.slot);
    if (meal.made != null || _cooked.contains(a.slot)) {
      throw KitchenRefused('already_cooked', a.slot);
    }
    final Map<String, double?> uses = _takes(a.uses);
    final MealMade made = MealMade(at: now, by: h.uid);
    _cooked.add(a.slot);
    _plans[ref.week] = (
      had.$1,
      MealPlan(
        weekStart: plan.weekStart,
        kcal: plan.kcal,
        why: plan.why,
        avoid: plan.avoid,
        kcals: plan.kcals,
        at: plan.at,
        prices: plan.prices,
        currency: plan.currency,
        days: <PlanDay>[
          for (final PlanDay d in plan.days)
            d != day
                ? d
                : PlanDay(
                    day: d.day,
                    kcal: d.kcal,
                    offTarget: d.offTarget,
                    meals: <PlannedMeal>[
                      for (final (int i, PlannedMeal m) in d.meals.indexed)
                        i == at ? m.copyWith(made: () => made) : m,
                    ],
                  ),
        ],
      ),
      had.$3,
    );
    cooks.add(
      CookWrite(
        slot: ref,
        uses: uses,
        by: h.uid,
        at: now,
        taken: _taken(a.uses, now, dish: meal.name),
      ),
    );
    final List<String> words = <String>[
      for (final KitchenTake t in a.uses)
        if (_items[_handles[t.item]] case final KitchenItem i)
          t.amount == null
              ? '${i.name} used up'
              : 'used ${_measure(t.amount!, i.unit!)} of ${i.name}',
    ];
    return _cut(
      'Cooked: ${meal.name}${words.isEmpty ? '' : '; ${words.join('; ')}'}',
    );
  }

  String _plan(SetMealPlan a, DateTime now) {
    final HouseholdTurn? h = household;
    // A household plan names its members by uid, and keeps each one's kcal.
    final MealPlan named = h == null ? a.plan : a.plan.rekeyed(h.stored);
    final MealPlan given = named.rekeyedChildren(children);
    final (String, MealPlan, bool)? had = _plans[given.weekStart];
    final MealPlan stamped = MealPlan(
      weekStart: given.weekStart,
      kcal: given.kcal,
      why: given.why,
      avoid: given.avoid,
      kcals: h == null
          ? given.kcals
          : <String, int>{...given.kcals, h.uid: given.kcal},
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
      ..add(
        MealPlanWrite(
          id,
          creates: creates,
          plan: stamped,
          baseRev: had == null ? null : _planRevs[id],
        ),
      );
    final DateTime m = startOfDay(given.weekStart);
    final int meals = stamped.days
        .where((PlanDay d) => !d.day.isBefore(startOfDay(now)))
        .fold(0, (int n, PlanDay d) => n + d.meals.length);
    return 'Meals planned for the week of ${m.day} ${_months[m.month - 1]}: '
        '$meals';
  }
}
