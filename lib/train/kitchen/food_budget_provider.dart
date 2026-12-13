// The food settings as providers: from the training profile, or, while the
// account is in a household, the household's (household_food.dart). The
// budget's amount alone is food_spend_store.dart's weeklyFoodBudgetProvider.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/household/household_food.dart';
import 'package:tracker/household/household_food_providers.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/model.dart';

/// The buying level and weekly budget the coach plans to, and whose they
/// are.
class FoodSettings {
  const FoodSettings({this.buying, this.budget, this.household});

  final BuyingLevel? buying;
  final FoodBudget? budget;

  /// The household they belong to; null when they are the person's own.
  final HouseholdOpen? household;
}

/// Null while it cannot be told: the profile or the household still
/// loading, or a household whose key will not open here (its settings stay
/// unread and unwritten, as its kitchen does). An open household with no
/// settings yet shows the person's own until their phone seeds them.
final Provider<FoodSettings?>
foodSettingsProvider = Provider.autoDispose<FoodSettings?>((Ref ref) {
  final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
  final HouseholdState? h = ref.watch(householdProvider).value;
  if (profile == null || h == null || h is HouseholdLocked) return null;
  if (h is! HouseholdOpen) {
    return FoodSettings(buying: profile.buying, budget: profile.foodBudget);
  }
  final AsyncValue<HouseholdFood?> stored = ref.watch(householdFoodProvider);
  if (!stored.hasValue) return null;
  final HouseholdFood? food = stored.value;
  return food == null
      ? FoodSettings(
          buying: profile.buying,
          budget: profile.foodBudget,
          household: h,
        )
      : FoodSettings(buying: food.buying, budget: food.budget, household: h);
});

/// The weekly food budget's currency; null while none is set.
final Provider<String?> weeklyFoodBudgetCurrencyProvider =
    Provider.autoDispose<String?>(
      (Ref ref) => ref.watch(foodBudgetProvider)?.currency,
    );

final Provider<FoodBudget?> foodBudgetProvider =
    Provider.autoDispose<FoodBudget?>(
      (Ref ref) => ref.watch(foodSettingsProvider)?.budget,
    );
