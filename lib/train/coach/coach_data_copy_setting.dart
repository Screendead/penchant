import 'package:clock/clock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/package_info_provider.dart';
import 'package:tracker/providers/today_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_data_copy.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/turn.dart' show requestCaps;
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/widgets/settings_card.dart';

/// Whether Settings offers to copy the coach data: off until the person
/// turns it on, kept on this device only.
final coachDataCopyProvider = NotifierProvider<CoachDataCopyEnabled, bool>(
  CoachDataCopyEnabled.new,
);

class CoachDataCopyEnabled extends Notifier<bool> {
  static const String key = 'coachDataCopy';

  bool _chosen = false;

  @override
  bool build() {
    _load();
    return false;
  }

  // A failed read leaves it off.
  Future<void> _load() async {
    final bool? saved;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      saved = prefs.getBool(key);
    } catch (e, stack) {
      reportError(e, stack, context: 'while reading the coach data copy');
      return;
    }
    // A choice made while the read was in flight is newer than what it read.
    if (saved != null && !_chosen) state = saved;
  }

  Future<void> choose(bool on) async {
    _chosen = true;
    state = on;
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, on);
    } catch (e, stack) {
      reportError(e, stack, context: 'while saving the coach data copy');
    }
  }
}

abstract final class CoachDataCopyCopy {
  static const String label = 'Copy coach data';
  static const String subtitle =
      'For sharing with the app’s developer. Off until you turn it on.';
  static const String action = 'Copy to clipboard';
  static const String actionSubtitle =
      'Your coach chat, saved foods, recent meals, kitchen and meal plans';
  static const String copied =
      'Copied. It holds your coach chat, food and kitchen as plain text: '
      'paste it only where you mean to.';
}

/// Settings' rows: the switch, and while it is on, the copy.
List<Widget> coachDataCopyRows(WidgetRef ref) => <Widget>[
  const _CopySwitch(),
  if (ref.watch(coachDataCopyProvider)) const _CopyRow(),
];

class _CopySwitch extends ConsumerWidget {
  const _CopySwitch();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool on = ref.watch(coachDataCopyProvider);
    void set(bool value) =>
        ref.read(coachDataCopyProvider.notifier).choose(value);
    return MergeSemantics(
      child: CardRow(
        label: CoachDataCopyCopy.label,
        subtitle: CoachDataCopyCopy.subtitle,
        onTap: () => set(!on),
        trailing: Switch.adaptive(
          value: on,
          activeTrackColor: Theme.of(context).colorScheme.primary,
          onChanged: set,
        ),
      ),
    );
  }
}

// Mounted only while the switch is on, so nothing is listened to otherwise;
// it watches what it copies, since an unwatched provider reads as loading.
class _CopyRow extends ConsumerWidget {
  const _CopyRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<CoachState?> state = ref.watch(coachStateProvider);
    final AsyncValue<List<StoredMessage>> messages = ref.watch(
      coachMessagesProvider,
    );
    final AsyncValue<List<LoggedMeal>> meals = ref.watch(foodLogProvider);
    final AsyncValue<List<LoggedKitchenItem>> kitchen = ref.watch(
      kitchenItemsProvider,
    );
    final AsyncValue<List<LoggedMealPlan>> plans = ref.watch(mealPlansProvider);
    final AsyncValue<PackageInfo> info = ref.watch(packageInfoProvider);
    // The kitchen and plans never load while the household's key will not
    // open here, so they do not hold the row: the copy says they did not.
    final bool loading = <AsyncValue<Object?>>[
      state,
      messages,
      meals,
    ].any((AsyncValue<Object?> v) => v.isLoading && !v.hasValue);

    Future<void> copy() async {
      final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
      final CoachState? s = state.value;
      final PackageInfo? p = info.value;
      final String text = coachDataText(
        CoachDataInput(
          now: clock.now(),
          today: ref.read(todayProvider),
          version: p == null ? null : '${p.version} (${p.buildNumber})',
          caps: requestCaps,
          messages: messages.hasError
              ? null
              : messages.value?.map((StoredMessage m) => m.message).toList(),
          foods: state.hasError ? null : (s?.foods ?? const []),
          album: s?.album ?? const [],
          undos: s?.undos ?? const [],
          meals: meals.hasError ? null : meals.value,
          household: ref.read(householdProvider).value is HouseholdOpen,
          kitchen: kitchen.hasError ? null : kitchen.value,
          plans: plans.hasError ? null : plans.value,
          selfUid: ref.read(userProvider).value?.uid,
        ),
      );
      await Clipboard.setData(ClipboardData(text: text));
      messenger.showSnackBar(
        const SnackBar(content: Text(CoachDataCopyCopy.copied)),
      );
    }

    return CardRow(
      label: CoachDataCopyCopy.action,
      subtitle: CoachDataCopyCopy.actionSubtitle,
      enabled: !loading,
      trailing: loading
          ? const SizedBox.square(
              dimension: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: copy,
    );
  }
}
