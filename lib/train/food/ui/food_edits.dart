import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// What the person changes on the Food page, each said with Undo, and each
/// failure said plainly.
///
/// The stores are read when it is made: an Undo may be tapped once the page
/// is gone, when a [WidgetRef] can no longer be read.
class FoodEdits {
  FoodEdits(WidgetRef ref, BuildContext context)
    : _messenger = ScaffoldMessenger.of(context),
      _meals = ref.read(mealStoreProvider),
      _rejected = ref.read(rejectedWritesProvider.notifier),
      _state = ref.read(intakeStoreProvider),
      _uid = ref.read(userProvider).value?.uid;

  final ScaffoldMessengerState _messenger;
  final MealStore _meals;
  final RejectedWrites _rejected;
  final IntakeStore _state;
  final String? _uid;

  static const String failed = 'Not saved. Try again in a moment.';
  static const String notDeleted = 'Not deleted. Try again in a moment.';
  static const String changed =
      'That meal has changed since you opened it. Try again.';
  static const String tooLong = 'This meal is too long to save.';
  static const String offline =
      'You’re offline. This saves once you’re back, if Penchant stays open.';
  static const String readOnly =
      'A newer Penchant wrote your saved foods. Update to change them.';
  static const String foodGone = 'That food is no longer saved.';

  void _say(String words, {VoidCallback? onUndo}) =>
      showUndoBar(_messenger, TextSpan(text: words), onUndo: onUndo);

  static int _latest = 0;

  // True once it is made on this device; the banner names one the server
  // then refuses, and the bar that said it was done goes.
  Future<bool> _meal(MealWrite change, {String otherwise = failed}) async {
    final String? uid = _uid;
    if (uid == null) {
      _say(otherwise);
      return false;
    }
    try {
      final SentWrite sent = await _meals.write(uid, change);
      final int mine = ++_latest;
      unawaited(
        settleMeal(_rejected, sent, change).then((bool kept) {
          if (!kept && mine == _latest && _messenger.mounted) {
            _messenger.hideCurrentSnackBar();
          }
        }),
      );
      return true;
    } on CoachStateRefused catch (e) {
      _say(switch (e.reason) {
        'no_key' => noJournalKeyMessage,
        'too_long' => tooLong,
        _ => otherwise,
      });
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while changing a meal');
      _say(otherwise);
    }
    return false;
  }

  /// The item at [index] of [meal], which was [was], at [to] of its unit, or
  /// taken out when null.
  Future<bool> setAmount(
    LoggedMeal meal,
    int index,
    MealItem was,
    double? to,
  ) async {
    final MealEntry? entry = withAmountAt(meal.entry, index, was, to);
    if (entry == null) {
      _say(changed);
      return false;
    }
    if (!await _meal(meal.replaced(entry))) return false;
    _say(
      to == null
          ? 'Took out ${was.name}'
          : '${was.name}: ${amountWords(to, was.unit)}',
      onUndo: () => _meal(meal.replaced(meal.entry)),
    );
    return true;
  }

  Future<void> deleteMeal(LoggedMeal meal) async {
    if (!await _meal(meal.removed, otherwise: notDeleted)) return;
    _say('Meal deleted', onUndo: () => _meal(meal.restored));
  }

  Future<IntakeSave> _foods(
    CoachEdit edit, {
    required String what,
    String otherwise = failed,
  }) async {
    final IntakeSave saved = await _state.update(edit, what: what);
    final String? words = switch (saved) {
      IntakeSave.saved => null,
      IntakeSave.offline => offline,
      IntakeSave.readOnly => readOnly,
      IntakeSave.failed => otherwise,
    };
    if (words != null) _say(words);
    return saved;
  }

  /// [edit] made to the saved food called [name] as it is by then; false
  /// when it was refused.
  Future<bool> changeFood(String name, Food Function(Food now) edit) async {
    bool found = false;
    final IntakeSave saved = await _foods((CoachState s) {
      final Food? now = foodNamed(s.foods, name);
      found = now != null;
      return now == null ? s : s.copyWith(foods: withFood(s.foods, edit(now)));
    }, what: 'Not saved: your change to $name');
    if (saved == IntakeSave.saved && !found) {
      _say(foodGone);
      return false;
    }
    return saved == IntakeSave.saved || saved == IntakeSave.offline;
  }

  Future<bool> deleteFood(String name) async {
    Food? was;
    final IntakeSave saved = await _foods(
      (CoachState s) {
        was = foodNamed(s.foods, name);
        return s.copyWith(foods: withoutFood(s.foods, name));
      },
      what: 'Not deleted: $name',
      otherwise: notDeleted,
    );
    if (saved == IntakeSave.offline) return true;
    if (saved != IntakeSave.saved) return false;
    final Food? food = was;
    _say(
      '$name deleted',
      onUndo: food == null
          ? null
          : () => _foods(
              (CoachState s) => foodNamed(s.foods, food.name) == null
                  ? s.copyWith(foods: withFood(s.foods, food))
                  : s,
              what: 'Not saved: $name',
            ),
    );
    return true;
  }
}
