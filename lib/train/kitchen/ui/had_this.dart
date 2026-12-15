// "I had this" on today's planned meals: logs the meal at once through
// OneEvent (offline too, with Undo), takes what its recipe uses out of the
// kitchen and marks it cooked (HadThisKitchen), and says when it was had.

import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart' show FirebaseException;
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary_providers.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/train/kitchen/had_this_kitchen.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/kitchen_take.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/offline_provider.dart';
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
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/settle_write.dart';

class HadThisWords {
  static const String label = 'I had this';
  static String had(String time) => 'Had at $time';

  /// Before a tap, what it does to the kitchen.
  static const String takes =
      'Takes what the recipe uses out of your kitchen and marks it cooked.';
  static const String cookedAlready =
      'Already marked cooked, so your kitchen stays as it is.';
  static const String leftovers = 'Leftovers, so your kitchen stays as it is.';

  /// Once had, and marked cooked.
  static const String outOfKitchen =
      'Marked cooked: what it used is out of your kitchen.';

  /// Once had, and not marked cooked.
  static const String notTaken =
      'Your kitchen stays as it is. Tell your coach if you cooked it, so it '
      'takes out what you used.';
  static const String notReached =
      'Your shared kitchen could not be reached, so nothing was taken out. '
      'Tell your coach once you are back online.';
  static const String notChanged = 'Your kitchen was not changed.';
  static const String notLoaded =
      'Your kitchen had not loaded, so nothing was taken out. Tell your '
      'coach if you cooked it.';
  static const String notPutBack =
      'Your kitchen could not be put back. Check it on the kitchen page.';

  /// What [m] does to the kitchen, or did once had.
  static String kitchenFor(PlannedMeal m, {required bool had}) => !m.cooked
      ? leftovers
      : m.made != null
      ? (had ? outOfKitchen : cookedAlready)
      : (had ? notTaken : takes);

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

  static ShopMeasure _measure(KitchenUnit u) => switch (u) {
    KitchenUnit.g => ShopMeasure.g,
    KitchenUnit.ml => ShopMeasure.ml,
    KitchenUnit.item => ShopMeasure.item,
  };

  /// What a tap did to the kitchen, in a sentence or a few.
  static String result(HadThisKitchenResult r) => switch (r) {
    KitchenTookOut(
      :final List<KitchenTook> took,
      :final List<KitchenGap> gaps,
    ) =>
      <String>[
        if (took.isNotEmpty) 'Took from your kitchen: ${_took(took)}.',
        for (final KitchenGap g in gaps)
          if (g.kind == KitchenGapKind.short)
            'Not enough ${g.name}: took all '
                '${amountWords(g.have, g.measure)} of the '
                '${amountWords(g.need, g.measure)} it needs.',
        if (_names(gaps, KitchenGapKind.missing) case final String n)
          'Not in your kitchen: $n.',
        if (_names(gaps, KitchenGapKind.kept) case final String n)
          'Left as they are, with no amount to take from: $n.',
        if (took.isEmpty && gaps.isEmpty) 'Marked cooked.',
      ].join(' '),
    KitchenAlreadyCooked() => cookedAlready,
    KitchenLeftover() => leftovers,
    KitchenNotReached(:final bool shared) => shared ? notReached : notLoaded,
  };

  static String _took(List<KitchenTook> took) => fitNames(
    <String>[
      for (final KitchenTook t in took)
        '${t.before.name}, ${amountWords(t.amount, _measure(t.before.unit!))}',
    ],
    max: 100,
    join: '; ',
  );

  static String? _names(List<KitchenGap> gaps, KitchenGapKind kind) {
    final List<String> names = <String>[
      for (final KitchenGap g in gaps)
        if (g.kind == kind) g.name,
    ];
    return names.isEmpty ? null : fitNames(names, max: 80);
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

/// The kitchen as this phone has it now, and where "I had this" writes;
/// null while the household is still loading or will not open, when nothing
/// is taken.
HadThisKitchen? hadThisKitchen(ProviderContainer c) {
  final String? uid = c.read(userProvider).value?.uid;
  final HouseholdState? h = switch (c.read(householdProvider)) {
    AsyncData(:final HouseholdState value) => value,
    _ => null,
  };
  if (uid == null || h == null || h is! NoHousehold && h is! HouseholdOpen) {
    return null;
  }
  final HouseholdOpen? home = h is HouseholdOpen ? h : null;
  return HadThisKitchen(
    uid: uid,
    kitchen: c.read(kitchenStoreProvider),
    plans: c.read(mealPlanStoreProvider),
    rejected: c.read(rejectedWritesProvider.notifier),
    household: home,
    remote: home == null ? null : c.read(householdRemoteProvider),
    summaries: home == null ? null : c.read(householdSummaryWritesProvider),
    summary: home == null
        ? null
        : c.read(householdSummariesProvider).value?[uid],
    profile: c.read(trainingProfileProvider).value,
    offline: c.read(offlineProvider).value ?? false,
  );
}

LoggedMealPlan? _week(ProviderContainer c, DateTime weekStart) => c
    .read(mealPlansProvider)
    .value
    ?.where((LoggedMealPlan p) => p.weekStart == weekStart)
    .firstOrNull;

/// Logs [entry], [meal] of [day] in [plan], now; takes its recipe out of
/// the kitchen; and says both over the page, with Undo and Change. With
/// [closing], [context] is a sheet over the page, closed first.
Future<void> logHadThis(
  BuildContext context,
  WidgetRef ref,
  MealEntry entry, {
  required MealPlan plan,
  required PlanDay day,
  required PlannedMeal meal,
  bool closing = false,
}) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  final NavigatorState navigator = Navigator.of(context);
  final ProviderContainer container = ProviderScope.containerOf(
    context,
    listen: false,
  );
  final OneEvent events = ref.read(oneEventProvider);
  // Read before the sheet closes: its watch may be what keeps them loaded.
  final HadThisKitchen? kitchen = hadThisKitchen(container);
  final LoggedMealPlan? week = _week(container, plan.weekStart);
  final List<LoggedKitchenItem>? items = container
      .read(kitchenItemsProvider)
      .value;
  if (closing) navigator.pop();
  void say(String words) {
    if (messenger.mounted) showUndoBar(messenger, TextSpan(text: words));
  }

  final LoggedEvent event;
  try {
    event = await events.logAgain(entry);
  } on CoachStateRefused catch (e) {
    say(e.reason == 'no_key' ? noJournalKeyMessage : FoodEdits.failed);
    return;
  } on FirebaseException catch (e, stack) {
    reportError(e, stack, context: 'while logging a planned meal');
    say(FoodEdits.failed);
    return;
  }
  final PlanDay? live = week?.plan.dayOf(day.day);
  HadThisKitchenResult? done;
  if (kitchen != null && week != null && live != null) {
    try {
      done = await kitchen.take(
        plan: week,
        day: live,
        meal: meal,
        items: items,
        now: clock.now(),
      );
    } on CoachStateRefused catch (e, stack) {
      reportError(e, stack, context: 'while taking a meal from the kitchen');
    }
  }
  final HadThisKitchenResult? took = done;
  Future<void> undo() async {
    await event.undo();
    if (kitchen == null || took is! KitchenTookOut) return;
    try {
      await kitchen.undo(
        took,
        items: container.read(kitchenItemsProvider).value,
        plan: _week(container, plan.weekStart),
        summary: kitchen.household == null
            ? null
            : container.read(householdSummariesProvider).value?[kitchen.uid],
        now: clock.now(),
      );
    } on Object catch (e, stack) {
      reportError(
        e,
        stack,
        context: 'while putting a meal back in the kitchen',
      );
      say(HadThisWords.notPutBack);
    }
  }

  if (!messenger.mounted) return;
  final LoggedMeal? logged = event.meal;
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
        '${took == null ? HadThisWords.notChanged : HadThisWords.result(took)}',
    onUndo: () => unawaited(undo()),
    steps: <BarStep>[
      if (logged != null && navigator.mounted)
        (
          label: changeFoodLabel,
          onPressed: () => unawaited(changeMealFood(navigator.context, logged)),
        ),
    ],
  );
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
