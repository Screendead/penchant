// The shopping list's ticks (docs/fitness/coach-kitchen.md, "Ticks"): which
// lines of a week's list were bought, and what each tick put in the kitchen so
// unticking can take it back out. Kept as the sealed `ticks` field of the
// plan's `mealPlans` document. This file is the only guard of what is inside.

import 'dart:convert';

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

/// The ticks of the plan set at [planAt], by line key ([shopLineKey]).
class ShoppingTicks {
  const ShoppingTicks({required this.planAt, this.lines = const {}});

  /// The plan's `at`: a plan set later, in place of this one, has none.
  final int planAt;
  final Map<String, ShopTick> lines;

  static ShoppingTicks none(DateTime planAt) =>
      ShoppingTicks(planAt: planAt.millisecondsSinceEpoch);

  bool ticked(String key) => lines.containsKey(key);

  /// Whether the rules would take these ticks sealed.
  bool get fits =>
      lines.length <= maxShopTicks &&
      utf8.encode(jsonEncode(toJson())).length <= maxTicksBytes;

  ShoppingTicks withTick(String key, ShopTick tick) => ShoppingTicks(
    planAt: planAt,
    lines: <String, ShopTick>{...lines, key: tick},
  );

  ShoppingTicks without(String key) => ShoppingTicks(
    planAt: planAt,
    lines: <String, ShopTick>{...lines}..remove(key),
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'planAt': planAt,
    'lines': <String, Object?>{
      for (final MapEntry<String, ShopTick> e in lines.entries)
        e.key: e.value.toJson(),
    },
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
    return ShoppingTicks(planAt: planAt, lines: read);
  }

  /// [stored] when it belongs to the plan set at [planAt], else none.
  static ShoppingTicks of(ShoppingTicks? stored, DateTime planAt) =>
      stored != null && stored.planAt == planAt.millisecondsSinceEpoch
      ? stored
      : none(planAt);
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
