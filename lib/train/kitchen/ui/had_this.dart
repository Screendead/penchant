// "I had this" on today's planned meals: logs the meal at once through
// OneEvent (offline too, with Undo), and says when it was had. The kitchen
// is left as it is; the coach's kitchen_use is what takes food out of it.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/ui/event_flow.dart';
import 'package:tracker/train/food/ui/food_day.dart';
import 'package:tracker/train/food/ui/food_edits.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/plan_log.dart';
import 'package:tracker/train/kitchen/ui/plan_parts.dart';
import 'package:tracker/widgets/undo_bar.dart';
import 'package:tracker/writes/settle_write.dart';

class HadThisWords {
  static const String label = 'I had this';
  static const String kitchen =
      'Your kitchen stays as it is. Tell your coach if you cooked it, so it '
      'takes out what you used.';
  static String had(String time) => 'Had at $time';

  /// "1 serving", "1½ servings".
  static String servings(double n) =>
      '${quarterWords(n)} ${n > 1 ? 'servings' : 'serving'}';

  /// What the button will log: "Logs 1 serving now: ~620 kcal · ~42 g
  /// protein."
  static String logs(MealEntry e) {
    final MealItem item = e.items.single;
    return 'Logs ${servings(item.amount)} now: '
        '${mealFigures(item.nutrients, est: true)}.';
  }
}

/// What "I had this" logs for the person signed in, when [day] is today and
/// the plan gives them some of [meal] with its figures; else null.
MealEntry? hadThisEntry(
  WidgetRef ref,
  MealPlan plan,
  PlanDay day,
  PlannedMeal meal,
) {
  if (day.day != ref.watch(todayProvider)) return null;
  final String? uid = ref.watch(
    userProvider.select((AsyncValue<User?> u) => u.value?.uid),
  );
  return plannedEntry(plan, meal, uid, clock.now());
}

/// The meal logged on [day] that is [meal], by this button or the coach.
LoggedMeal? hadThisLogged(WidgetRef ref, PlannedMeal meal, DateTime day) =>
    hadOn(ref.watch(mealsProvider).value ?? const <LoggedMeal>[], meal, day);

/// Logs [entry] now and says so over the page, with Undo and Change. With
/// [closing], [context] is a sheet over the page, closed first.
Future<void> logHadThis(
  BuildContext context,
  WidgetRef ref,
  MealEntry entry, {
  bool closing = false,
}) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final NavigatorState navigator = Navigator.of(context);
  final OneEvent events = ref.read(oneEventProvider);
  if (closing) navigator.pop();
  void say(String words) {
    if (messenger.mounted) showUndoBar(messenger, TextSpan(text: words));
  }

  try {
    final LoggedEvent event = await events.logAgain(entry);
    if (!messenger.mounted) return;
    final LoggedMeal? meal = event.meal;
    showUndoBar(
      messenger,
      TextSpan(
        children: <InlineSpan>[
          const TextSpan(text: 'Logged '),
          TextSpan(text: entry.text, style: undoBarBold),
        ],
      ),
      detail:
          '${HadThisWords.servings(entry.items.single.amount)}, '
          '${mealFigures(entry.totals.sum, est: true).replaceAll(' · ', ', ')}. '
          'Your kitchen stays as it is.',
      onUndo: () => unawaited(event.undo()),
      steps: <BarStep>[
        if (meal != null && navigator.mounted)
          (
            label: changeFoodLabel,
            onPressed: () => unawaited(changeMealFood(navigator.context, meal)),
          ),
      ],
    );
  } on CoachStateRefused catch (e) {
    say(e.reason == 'no_key' ? noJournalKeyMessage : FoodEdits.failed);
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while logging a planned meal');
    say(FoodEdits.failed);
  }
}

/// "13:05", or "1:05 PM", from the meal's own time where it has one.
String hadTime(BuildContext context, LoggedMeal m) {
  final DateTime at = switch (m.entry.time?.split(':')) {
    [final String h, final String min] => m.entry.day.copyWith(
      hour: int.parse(h),
      minute: int.parse(min),
    ),
    _ => m.createdAt,
  };
  return formatTime(
    at,
    alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
  );
}

/// "✓ Had at 13:05", in the leaf hue.
class HadThisLine extends StatelessWidget {
  const HadThisLine({super.key, required this.meal});

  final LoggedMeal meal;

  @override
  Widget build(BuildContext context) {
    final Color ink = TrainColors.of(context).leaf.ink;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        StrokeIcon(
          DialGlyph.check,
          size: MediaQuery.textScalerOf(context).scale(16),
          color: ink,
        ),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            HadThisWords.had(hadTime(context, meal)),
            style: DialTypeScale.bodyS.copyWith(
              color: ink,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}
