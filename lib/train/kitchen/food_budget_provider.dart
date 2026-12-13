// The food settings as providers, from the training profile.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/kitchen/food_budget.dart';

/// The weekly food budget's amount, in [weeklyFoodBudgetCurrencyProvider]'s
/// currency; null while none is set.
final Provider<double?> weeklyFoodBudgetProvider =
    Provider.autoDispose<double?>(
      (Ref ref) => ref.watch(foodBudgetProvider)?.amount,
    );

/// The weekly food budget's currency; null while none is set.
final Provider<String?> weeklyFoodBudgetCurrencyProvider =
    Provider.autoDispose<String?>(
      (Ref ref) => ref.watch(foodBudgetProvider)?.currency,
    );

final Provider<FoodBudget?> foodBudgetProvider =
    Provider.autoDispose<FoodBudget?>(
      (Ref ref) => ref.watch(trainingProfileProvider).value?.foodBudget,
    );
