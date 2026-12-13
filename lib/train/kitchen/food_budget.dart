// How much the coach may plan to buy, and the weekly food budget
// (docs/fitness/coach-kitchen.md, "Buying and the budget"): two settings on
// the sealed training profile, sent in the request's `kitchen`.

/// How much a meal plan may buy.
enum BuyingLevel {
  /// Only what the kitchen holds, spoonfuls aside.
  kitchen('Use what’s in my kitchen'),

  /// About 3 to 8 things.
  few('Buy a few things'),
  free('Buy freely');

  const BuyingLevel(this.label);

  final String label;

  static BuyingLevel? read(Object? value) =>
      values.where((BuyingLevel b) => b.name == value).firstOrNull;
}

/// A weekly food budget in [currency], an ISO 4217 code: kept with the
/// amount, so a change of region never reads it as another currency.
class FoodBudget {
  const FoodBudget({required this.amount, required this.currency});

  static const double min = 1;
  static const double max = 10000;

  final double amount;
  final String currency;

  Map<String, Object?> toJson() => <String, Object?>{
    'amount': amount,
    'currency': currency,
  };

  /// Null unless [json] holds an amount in bounds and a currency code.
  static FoodBudget? read(Object? json) {
    if (json is! Map) return null;
    final Object? amount = json['amount'];
    final Object? currency = json['currency'];
    if (amount is! num ||
        !amount.isFinite ||
        amount < min ||
        amount > max ||
        currency is! String ||
        !RegExp(r'^[A-Z]{3}$').hasMatch(currency)) {
      return null;
    }
    return FoodBudget(amount: (amount * 100).round() / 100, currency: currency);
  }

  @override
  bool operator ==(Object other) =>
      other is FoodBudget &&
      other.amount == amount &&
      other.currency == currency;

  @override
  int get hashCode => Object.hash(amount, currency);
}
