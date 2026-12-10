// What a food counts as, and what an eaten item counted as
// (docs/fitness/one-event.md). A count lives on the tracker's entry; these
// only say which entries a food goes with. Pure.

import 'package:tracker/train/coach/read.dart';
import 'package:tracker/train/food/nutrients.dart' show numberOut;

/// The habits one food may count as.
const int maxFoodHabits = 4;

/// The entries one item may name: two taps can be one item of two.
const int maxItemCounts = 12;

const double leastCount = 0.01;
const double mostCount = 100000;

/// [v] as a count is kept: 2 decimals, at least [leastCount].
double countOf(double v) {
  final double r = (v * 100).round() / 100;
  return r < leastCount ? leastCount : (r > mostCount ? mostCount : r);
}

double? _count(Object? v) =>
    v is num && v.isFinite && v > 0 && v <= mostCount ? countOf(v + 0.0) : null;

class HabitAmount {
  const HabitAmount(this.habit, this.amount);

  /// The habit's document id.
  final String habit;
  final double amount;

  Map<String, Object?> toJson() => <String, Object?>{
    'habit': habit,
    'amount': numberOut(amount),
  };

  static HabitAmount? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final String? habit = textIn(m['habit'], 128);
    final double? amount = _count(m['amount']);
    return habit == null || amount == null ? null : HabitAmount(habit, amount);
  }
}

/// [size] of a food, in its unit, is each of [habits] by its amount. None
/// means the person was asked, and it counts as none.
class FoodCounts {
  const FoodCounts({required this.size, required this.habits});

  final double size;
  final List<HabitAmount> habits;

  /// What [amount] of the food, in its unit, comes to.
  List<HabitAmount> of(double amount) => <HabitAmount>[
    for (final HabitAmount h in habits)
      HabitAmount(h.habit, countOf(h.amount * amount / size)),
  ];

  Map<String, Object?> toJson() => <String, Object?>{
    'size': numberOut(size),
    'habits': <Object?>[for (final HabitAmount h in habits) h.toJson()],
  };

  static FoodCounts? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final Object? size = m['size'];
    if (size is! num || !size.isFinite || size <= 0 || m['habits'] is! List) {
      return null;
    }
    final Set<String> seen = <String>{};
    return FoodCounts(
      size: size.toDouble(),
      habits: <HabitAmount>[
        for (final HabitAmount h in listOf<HabitAmount>(
          m['habits'],
          HabitAmount.fromJson,
        ))
          if (seen.length < maxFoodHabits && seen.add(h.habit)) h,
      ],
    );
  }
}

/// One entry an eaten item counts as.
class ItemCount {
  const ItemCount({
    required this.habit,
    required this.amount,
    required this.entry,
  });

  final String habit;
  final double amount;

  /// The `activities` document; it may be gone.
  final String entry;

  ItemCount at(double to) =>
      ItemCount(habit: habit, amount: countOf(to), entry: entry);

  Map<String, Object?> toJson() => <String, Object?>{
    'habit': habit,
    'amount': numberOut(amount),
    'entry': entry,
  };

  static ItemCount? fromJson(Object? json) {
    final Map<String, Object?> m = mapIn(json);
    final HabitAmount? h = HabitAmount.fromJson(m);
    final String? entry = textIn(m['entry'], 200);
    return h == null || entry == null
        ? null
        : ItemCount(habit: h.habit, amount: h.amount, entry: entry);
  }
}
