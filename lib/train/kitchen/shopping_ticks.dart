// The shopping list's ticks (docs/fitness/coach-kitchen.md, "Ticks"): which
// lines of a week's list were bought, and what each tick put in the kitchen so
// unticking can take it back out. Kept as the sealed `ticks` field of the
// plan's `mealPlans` document. This file is the only guard of what is inside.

import 'dart:convert';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';

/// At most this many lines ticked.
const int maxShopTicks = 400;

/// The rules take an envelope of 64 KiB; padding adds a 4-byte length.
const int maxTicksBytes = 65536 - 4;

/// What one tick put in the kitchen: [added] of [unit] in item [item], or
/// with no unit an item that holds "some".
class ShopTick {
  const ShopTick({required this.item, this.added, this.unit})
    : assert((added == null) == (unit == null));

  final String item;
  final double? added;
  final KitchenUnit? unit;

  Map<String, Object?> toJson() => <String, Object?>{
    'item': item,
    'added': ?added,
    'unit': ?unit?.name,
  };

  static ShopTick? read(Object? json) {
    if (json is! Map) return null;
    final Object? item = json['item'];
    if (item is! String || item.isEmpty || item.length > 100) return null;
    if (json['added'] == null && json['unit'] == null) {
      return ShopTick(item: item);
    }
    final double? added = kitchenAmount(json['added']);
    final KitchenUnit? unit = KitchenUnit.read(json['unit']);
    if (added == null || unit == null) return null;
    return ShopTick(item: item, added: added, unit: unit);
  }
}

/// At most this many kitchen changes wait in one week's ticks.
const int maxPendingKitchen = 200;

/// A tick's change to a household's shared kitchen that has not reached it
/// yet (docs/fitness/coach-kitchen.md, "Ticks in a household"): the shared
/// kitchen changes only in a transaction, which never runs offline, so a
/// tick there records its change here, in the plain write that queues, and
/// whichever member's phone next has a connection applies it once
/// (household_ticks.dart). Kept as a delta, so it lands on the item as it is
/// then, whatever the other member did to it meanwhile.
class PendingKitchen {
  const PendingKitchen({
    required this.id,
    required this.item,
    required this.take,
    required this.name,
    required this.place,
    this.added,
    this.unit,
  }) : assert((added == null) == (unit == null));

  /// Random, so the ledger of applied changes can tell this one apart.
  final String id;

  /// The kitchen item it changes.
  final String item;

  /// An untick: [added] taken off, or with no unit the item gone. Else a
  /// tick: [added] put on, or the item made when there is none.
  final bool take;
  final double? added;
  final KitchenUnit? unit;

  /// What a tick makes when the item is not there.
  final String name;
  final KitchenPlace place;

  static String newId([Random? random]) {
    final Random r = random ?? Random.secure();
    const String a =
        'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
    return String.fromCharCodes(
      List<int>.generate(12, (_) => a.codeUnitAt(r.nextInt(a.length))),
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'item': item,
    'take': take,
    'name': name,
    'place': place.name,
    'added': ?added,
    'unit': ?unit?.name,
  };

  static PendingKitchen? read(Object? json) {
    if (json is! Map) return null;
    final Object? id = json['id'];
    final Object? item = json['item'];
    final Object? take = json['take'];
    final String? name = kitchenName(json['name']);
    final KitchenPlace? place = KitchenPlace.read(json['place']);
    if (id is! String || id.isEmpty || id.length > 40) return null;
    if (item is! String || item.isEmpty || item.length > 100) return null;
    if (take is! bool || name == null || place == null) return null;
    final double? added = kitchenAmount(json['added']);
    final KitchenUnit? unit = KitchenUnit.read(json['unit']);
    if ((json['added'] == null) != (json['unit'] == null)) return null;
    if (json['added'] != null && (added == null || unit == null)) return null;
    return PendingKitchen(
      id: id,
      item: item,
      take: take,
      name: name,
      place: place,
      added: added,
      unit: unit,
    );
  }

  /// [current] once this change lands on it, at [now]: null when the item
  /// is gone or never was.
  KitchenItem? applyTo(KitchenItem? current, DateTime now) {
    final double? added = this.added;
    final KitchenUnit? unit = this.unit;
    if (take) {
      if (current == null) return null;
      final KitchenItem? left = untickedItem(
        current,
        ShopTick(item: item, added: added, unit: unit),
      );
      return identical(left, current)
          ? current
          : left?.copyWith(at: now, via: KitchenVia.person);
    }
    if (current == null) {
      return KitchenItem(
        name: name,
        place: place,
        amount: added,
        unit: unit,
        at: now,
        via: KitchenVia.person,
      );
    }
    if (added == null || current.unit != unit) return current;
    final double total = current.amount! + added;
    if (total > maxKitchenAmount) return current;
    return current.copyWith(
      measure: () => (total, unit!),
      at: now,
      via: KitchenVia.person,
    );
  }
}

/// [kitchen] with [pending] applied as they will be, in order: what the
/// shopping list works from while they wait.
List<LoggedKitchenItem> kitchenWithPending(
  List<LoggedKitchenItem> kitchen,
  List<PendingKitchen> pending,
) {
  if (pending.isEmpty) return kitchen;
  final DateTime now = clock.now();
  final Map<String, LoggedKitchenItem?> byId = <String, LoggedKitchenItem?>{
    for (final LoggedKitchenItem k in kitchen) k.id: k,
  };
  for (final PendingKitchen p in pending) {
    final LoggedKitchenItem? had = byId[p.item];
    final KitchenItem? next = p.applyTo(had?.entry, now);
    if (identical(next, had?.entry)) continue;
    byId[p.item] = next == null
        ? null
        : LoggedKitchenItem(
            next,
            id: p.item,
            createdAt: had?.createdAt ?? now,
            rev: had?.rev,
          );
  }
  return <LoggedKitchenItem>[...byId.values.nonNulls];
}

/// The ticks of the plan set at [planAt], by line key ([shopLineKey]).
class ShoppingTicks {
  const ShoppingTicks({
    required this.planAt,
    this.lines = const {},
    this.pending = const <PendingKitchen>[],
  });

  /// The plan's `at`: a plan set later, in place of this one, has none.
  final int planAt;
  final Map<String, ShopTick> lines;

  /// Kitchen changes still to reach a household's shared kitchen, oldest
  /// first; always empty outside a household.
  final List<PendingKitchen> pending;

  static ShoppingTicks none(DateTime planAt) =>
      ShoppingTicks(planAt: planAt.millisecondsSinceEpoch);

  bool ticked(String key) => lines.containsKey(key);

  /// Whether the rules would take these ticks sealed.
  bool get fits =>
      lines.length <= maxShopTicks &&
      pending.length <= maxPendingKitchen &&
      utf8.encode(jsonEncode(toJson())).length <= maxTicksBytes;

  ShoppingTicks withTick(String key, ShopTick tick) => ShoppingTicks(
    planAt: planAt,
    lines: <String, ShopTick>{...lines, key: tick},
    pending: pending,
  );

  ShoppingTicks without(String key) => ShoppingTicks(
    planAt: planAt,
    lines: <String, ShopTick>{...lines}..remove(key),
    pending: pending,
  );

  ShoppingTicks withPending(PendingKitchen change) => ShoppingTicks(
    planAt: planAt,
    lines: lines,
    pending: <PendingKitchen>[...pending, change],
  );

  /// With [done] (by id) no longer waiting.
  ShoppingTicks withoutPending(Set<String> done) => ShoppingTicks(
    planAt: planAt,
    lines: lines,
    pending: <PendingKitchen>[
      for (final PendingKitchen p in pending)
        if (!done.contains(p.id)) p,
    ],
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'planAt': planAt,
    'lines': <String, Object?>{
      for (final MapEntry<String, ShopTick> e in lines.entries)
        e.key: e.value.toJson(),
    },
    if (pending.isNotEmpty)
      'pending': <Object?>[for (final PendingKitchen p in pending) p.toJson()],
  };

  /// Null unless [json] is a map with the plan's time; a line that will not
  /// read is left out.
  static ShoppingTicks? fromJson(Object? json) {
    if (json is! Map) return null;
    final Object? planAt = json['planAt'];
    final Object? lines = json['lines'];
    if (planAt is! int || lines is! Map) return null;
    final Map<String, ShopTick> read = <String, ShopTick>{};
    for (final MapEntry<Object?, Object?> e in lines.entries) {
      final Object? key = e.key;
      final ShopTick? tick = ShopTick.read(e.value);
      if (key is! String || key.length > 80 || tick == null) continue;
      if (read.length == maxShopTicks) break;
      read[key] = tick;
    }
    final Object? pending = json['pending'];
    return ShoppingTicks(
      planAt: planAt,
      lines: read,
      pending: <PendingKitchen>[
        if (pending is List)
          for (final Object? p in pending.take(maxPendingKitchen))
            ?PendingKitchen.read(p),
      ],
    );
  }

  /// [stored] when it belongs to the plan set at [planAt], else none; the
  /// kitchen changes still waiting carry over to a plan set in its place.
  static ShoppingTicks of(ShoppingTicks? stored, DateTime planAt) =>
      stored != null && stored.planAt == planAt.millisecondsSinceEpoch
      ? stored
      : ShoppingTicks(
          planAt: planAt.millisecondsSinceEpoch,
          pending: stored?.pending ?? const <PendingKitchen>[],
        );
}

/// A line's key: its name as [sameName] reads it and how it is counted.
String shopLineKey(String name, String measure) => '${sameName(name)}|$measure';

/// [kitchen] as it was before [ticks] added to it: each tick's amount taken
/// off the item it went into, an item left with nothing gone. An item
/// changed to another unit since is left as it is.
List<KitchenItem> kitchenBeforeTicks(
  Iterable<LoggedKitchenItem> kitchen,
  ShoppingTicks ticks,
) {
  final Map<String, List<ShopTick>> byItem = <String, List<ShopTick>>{};
  for (final ShopTick t in ticks.lines.values) {
    (byItem[t.item] ??= <ShopTick>[]).add(t);
  }
  return <KitchenItem>[
    for (final LoggedKitchenItem k in kitchen)
      ?_less(k.entry, byItem[k.id] ?? const <ShopTick>[]),
  ];
}

KitchenItem? _less(KitchenItem item, List<ShopTick> ticks) {
  KitchenItem? left = item;
  for (final ShopTick t in ticks) {
    left = left == null ? null : untickedItem(left, t);
  }
  return left;
}

/// [item] with [tick]'s amount taken off: null when nothing is left, [item]
/// itself when it no longer holds what the tick added.
KitchenItem? untickedItem(KitchenItem item, ShopTick tick) {
  if (item.unit != tick.unit) return item;
  final double? added = tick.added;
  if (added == null) return null;
  final double rest = item.amount! - added;
  if (rest <= 1e-9) return null;
  return item.copyWith(measure: () => (rest, item.unit!));
}

/// What ticking a line adds: [amount] of [unit] (neither for "some") of
/// [name], into the item already holding [name] in [unit] when there is one,
/// else a new item [newId] in the place [name] is kept, or the cupboard.
({
  String id,
  bool creates,
  KitchenItem entry,
  DateTime createdAt,
  ShopTick tick,
})
tickInto(
  Iterable<LoggedKitchenItem> kitchen, {
  required String name,
  required double? amount,
  required KitchenUnit? unit,
  required String newId,
}) {
  final DateTime now = clock.now();
  final List<LoggedKitchenItem> same = <LoggedKitchenItem>[
    for (final LoggedKitchenItem k in kitchen)
      if (sameName(k.name) == sameName(name)) k,
  ];
  if (amount != null && unit != null) {
    for (final LoggedKitchenItem k in same) {
      if (k.entry.unit != unit) continue;
      final double total = k.entry.amount! + amount;
      if (total > maxKitchenAmount) break;
      return (
        id: k.id,
        creates: false,
        createdAt: k.createdAt,
        entry: k.entry.copyWith(
          measure: () => (total, unit),
          at: now,
          via: KitchenVia.person,
        ),
        tick: ShopTick(item: k.id, added: amount, unit: unit),
      );
    }
  }
  final bool measured = amount != null && unit != null;
  return (
    id: newId,
    creates: true,
    createdAt: now,
    entry: KitchenItem(
      name: name,
      place: same.firstOrNull?.place ?? KitchenPlace.cupboard,
      amount: measured ? amount : null,
      unit: measured ? unit : null,
      at: now,
      via: KitchenVia.person,
    ),
    tick: measured
        ? ShopTick(item: newId, added: amount, unit: unit)
        : ShopTick(item: newId),
  );
}
