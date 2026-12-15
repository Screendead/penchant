// Taking food out of the kitchen (docs/fitness/coach-kitchen.md): one item's
// arithmetic, which the coach's kitchen_use and cooked and "I had this" all
// use, which items a recipe takes from, and putting a take back. Pure.

import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/shopping.dart';

/// [item] once [take] is off it (null: all of it), as of [at]: null when
/// nothing is left, never less than nothing. A measured take needs an item
/// held with an amount; callers refuse or skip one held with none.
KitchenItem? takeFrom(
  KitchenItem item,
  double? take,
  DateTime at, {
  KitchenVia via = KitchenVia.coach,
}) {
  assert(take == null || item.amount != null);
  if (take == null) return null;
  final double left = item.amount! - take;
  if (left <= 1e-9) return null;
  return item.copyWith(measure: () => (left, item.unit!), at: at, via: via);
}

/// [names] joined, as many as fit in [max] characters, and how many more.
String fitNames(Iterable<String> names, {int max = 160, String join = ', '}) {
  final List<String> all = names.toList();
  final List<String> shown = <String>[];
  int length = 0;
  for (final String n in all) {
    if (shown.isNotEmpty && length + n.length + join.length > max) break;
    shown.add(n);
    length += n.length + join.length;
  }
  final int more = all.length - shown.length;
  return shown.join(join) + (more > 0 ? ' and $more more' : '');
}

/// What one take did to one item, so it can be put back.
class KitchenTook {
  const KitchenTook({
    required this.id,
    required this.before,
    required this.createdAt,
    required this.amount,
  });

  /// The item's document id.
  final String id;

  /// The item as it was read before the take.
  final KitchenItem before;
  final DateTime createdAt;

  /// What was taken, in [before]'s unit.
  final double amount;

  /// [before] and what is left of it.
  static KitchenTook of(
    String id,
    KitchenItem before,
    DateTime createdAt,
    KitchenItem? after,
  ) => KitchenTook(
    id: id,
    before: before,
    createdAt: createdAt,
    amount: before.amount! - (after?.amount ?? 0),
  );
}

/// [now] with [took] put back, as of [at]: the item as it was before when
/// nothing has changed it since, [took]'s amount added when something has,
/// and when it is gone, made again holding what was taken. Null when [now]
/// holds it in another unit or with no amount, which leaves it as it is.
KitchenItem? putBack(KitchenItem? now, KitchenTook took, DateTime at) {
  final KitchenItem before = took.before;
  if (now == null) {
    return before.copyWith(measure: () => (took.amount, before.unit!));
  }
  if (now.amount == null || now.unit != before.unit) return null;
  final double amount = now.amount! + took.amount;
  if ((amount - before.amount!).abs() <= 1e-9 &&
      now.name == before.name &&
      now.place == before.place) {
    return before;
  }
  return now.copyWith(
    measure: () => (amount, now.unit!),
    at: at,
    via: KitchenVia.person,
  );
}

/// Why an ingredient was not all taken.
enum KitchenGapKind {
  /// The kitchen holds nothing of that name.
  missing,

  /// It holds less than the recipe uses: all of it was taken.
  short,

  /// It holds some with no amount, or in another unit, so none was taken.
  kept,
}

class KitchenGap {
  const KitchenGap({
    required this.name,
    required this.kind,
    required this.measure,
    required this.need,
    this.have = 0,
  });

  /// As the recipe names it.
  final String name;
  final KitchenGapKind kind;
  final ShopMeasure measure;
  final double need;

  /// What was there to take, for a [KitchenGapKind.short] one.
  final double have;
}

/// What cooking a recipe takes from the kitchen: each item's amount by id,
/// and what it could not take.
class RecipeTakes {
  const RecipeTakes({required this.uses, required this.gaps});

  final Map<String, double> uses;
  final List<KitchenGap> gaps;
}

/// The order items of one name are taken from: the soonest use-by first,
/// then the fridge, the cupboard and the freezer, then the oldest.
int _takeOrder(LoggedKitchenItem a, LoggedKitchenItem b) {
  final DateTime far = DateTime(9999);
  final int byUse = (a.entry.useBy ?? far).compareTo(b.entry.useBy ?? far);
  if (byUse != 0) return byUse;
  int place(KitchenPlace p) => switch (p) {
    KitchenPlace.fridge => 0,
    KitchenPlace.cupboard => 1,
    KitchenPlace.freezer => 2,
  };
  final int byPlace = place(a.entry.place) - place(b.entry.place);
  if (byPlace != 0) return byPlace;
  final int byAge = a.createdAt.compareTo(b.createdAt);
  return byAge != 0 ? byAge : a.id.compareTo(b.id);
}

/// What cooking [meal] once takes from [kitchen]: its whole recipe, matched
/// by name and measure as the shopping list matches it. A spoonful is a
/// staple and never taken; a leftover takes nothing. At most [maxItems]
/// items are taken from; an ingredient past them is kept.
RecipeTakes recipeTakes(
  PlannedMeal meal,
  Iterable<LoggedKitchenItem> kitchen, {
  int? maxItems,
}) {
  final Map<String, List<LoggedKitchenItem>> held =
      <String, List<LoggedKitchenItem>>{};
  for (final LoggedKitchenItem k in kitchen) {
    (held[sameName(k.entry.name)] ??= <LoggedKitchenItem>[]).add(k);
  }
  final Map<String, double> uses = <String, double>{};
  final List<KitchenGap> gaps = <KitchenGap>[];
  for (final MapEntry<(String, ShopMeasure), ({String name, double need})> e
      in recipeNeeds(<PlannedMeal>[meal]).entries) {
    final ShopMeasure measure = e.key.$2;
    final KitchenUnit? unit = measure.kitchen;
    if (unit == null) continue;
    final double need = e.value.need;
    final List<LoggedKitchenItem> named =
        held[e.key.$1] ?? const <LoggedKitchenItem>[];
    final List<LoggedKitchenItem> from =
        named
            .where(
              (LoggedKitchenItem k) =>
                  k.entry.unit == unit && !uses.containsKey(k.id),
            )
            .toList()
          ..sort(_takeOrder);
    KitchenGap gap(KitchenGapKind kind, [double have = 0]) => KitchenGap(
      name: e.value.name,
      kind: kind,
      measure: measure,
      need: need,
      have: have,
    );
    if (named.isEmpty) {
      gaps.add(gap(KitchenGapKind.missing));
      continue;
    }
    if (from.isEmpty || (maxItems != null && uses.length >= maxItems)) {
      gaps.add(gap(KitchenGapKind.kept));
      continue;
    }
    double left = need;
    double taken = 0;
    for (final LoggedKitchenItem k in from) {
      if (left <= 1e-9) break;
      if (maxItems != null && uses.length >= maxItems) break;
      final double take = k.entry.amount! < left ? k.entry.amount! : left;
      uses[k.id] = take;
      taken += take;
      left -= take;
    }
    if (left > 1e-9) gaps.add(gap(KitchenGapKind.short, taken));
  }
  return RecipeTakes(uses: uses, gaps: gaps);
}
