// The food settings as providers, from the training profile. The budget's
// amount alone is food_spend_store.dart's weeklyFoodBudgetProvider.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/kitchen/food_budget.dart';

/// The weekly food budget's currency; null while none is set.
final Provider<String?> weeklyFoodBudgetCurrencyProvider =
    Provider.autoDispose<String?>(
      (Ref ref) => ref.watch(foodBudgetProvider)?.currency,
    );

final Provider<FoodBudget?> foodBudgetProvider =
    Provider.autoDispose<FoodBudget?>(
      (Ref ref) => ref.watch(trainingProfileProvider).value?.foodBudget,
    );
