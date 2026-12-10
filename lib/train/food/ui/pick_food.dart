import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/ui/event_words.dart';
import 'package:tracker/train/food/ui/food_list.dart';
import 'package:tracker/train/food/ui/food_sheet_view.dart';
import 'package:tracker/train/food/ui/saved_foods.dart';

/// Asks for one of the saved foods, at the amount it is usually had in; null
/// when the person backs out. [picked] is ticked.
Future<FoodAmount?> askForFood(
  BuildContext context, {
  required String title,
  String? picked,
}) => showModalBottomSheet<FoodAmount>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => PickFoodSheet(title: title, picked: picked),
);

class PickFoodSheet extends ConsumerWidget {
  const PickFoodSheet({super.key, required this.title, this.picked});

  final String title;
  final String? picked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<Food>? foods = ref.watch(savedFoodsProvider).value;
    final List<LoggedMeal> log =
        ref.watch(mealsProvider).value ?? const <LoggedMeal>[];
    return FoodSheetView(
      title: title,
      adds: false,
      loading: foods == null && !ref.watch(coachStateProvider).hasError,
      foods: <FoodChoice>[
        for (final Food f in foods ?? const <Food>[])
          choiceOf(
            usualAmountOf(f, log),
            picked: f.name == picked,
            onTap: (FoodAmount a) => Navigator.of(context).pop(a),
          ),
      ],
    );
  }
}

/// [a] as a row of a food list.
FoodChoice choiceOf(
  FoodAmount a, {
  required ValueChanged<FoodAmount> onTap,
  bool picked = false,
}) => FoodChoice(
  name: a.food.name,
  amount: a.size,
  figures: a.figures(),
  counts: habitsOf(a.food),
  picked: picked,
  onTap: () => onTap(a),
);
