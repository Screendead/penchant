// The one way something eaten or drunk is logged, changed and deleted
// (docs/fitness/one-event.md): each call becomes separate writes of one
// document, made on this device at once and followed to the server, with one
// Undo for them all. Nothing here calls Claude or shows anything.

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/one_event/event_book.dart';
import 'package:tracker/one_event/event_change.dart';
import 'package:tracker/one_event/event_desk.dart';
import 'package:tracker/one_event/event_service.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/intake/intake_store.dart' show IntakeSave;
import 'package:tracker/widget_bridge/log_queue.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// One the coach logged shortly before a tap, which may be the same.
typedef CoachHas = ({String entry, String habit, DateTime at});

/// Something just logged.
abstract interface class LoggedEvent implements EventEdit {
  /// The entry's id for a tap, the meal's for a food.
  String get id;

  /// A tap's own entry, for the caller to settle and to say how it went; the
  /// rest is followed here. Null for a food.
  SentWrite? get sent;

  /// The food that went with it; null when none did.
  @override
  LoggedMeal? get meal;

  /// The entries made beside a tap's own, or all of a food's.
  List<ItemCount> get also;

  /// The coach's own, within two hours, that no tap has answered: the bar
  /// offers "Same one" ([OneEvent.sameOne]).
  Future<CoachHas?> get coachHas;

  /// Takes back every document of the event, whatever was changed here since.
  @override
  Future<void> undo();
}

/// A change made on this device. [undo] puts every document back.
abstract interface class EventEdit {
  /// The meal as it now is; null once deleted.
  LoggedMeal? get meal;
  Future<void> undo();
}

/// Read at each call, so it may be held past the page that asked. A call that
/// changes a meal throws as [MealStore.write] does: `CoachStateRefused`
/// `no_key` or `too_long`, having written nothing, and answers for the meal as
/// it is stored, not as it was handed in.
abstract interface class OneEvent {
  /// A tap in the tracker, whatever it was made with: the entry, and the
  /// food the habit usually goes with. The caller has checked
  /// [TrackerWrites.canCreate] and that someone is signed in.
  LoggedEvent tap({
    required Vice vice,
    required num amount,
    required DateTime at,
    required LoggedVia via,
    String? id,
    List<String> triggers,
    int? urge,
    String? note,
    double? abv,
    double? caffeineMg,
  });

  /// [amount] of [food] from the Log button, and what it counts as.
  Future<LoggedEvent> pickFood(
    Food food,
    double amount,
    AmountUnit unit, {
    DateTime? at,
  });

  /// [meal] eaten again now, or at [at]: each item counts as its food does, or
  /// as it did then where the food does not say. Only its text and items are
  /// read, so "I had this" logs a planned meal through it too.
  Future<LoggedEvent> logAgain(MealEntry meal, {DateTime? at});

  /// The food entry [entry] was: another, or with no [food] none. Null when
  /// the entry is gone.
  Future<EventEdit?> setFood(
    String entry, {
    Food? food,
    double? amount,
    AmountUnit? unit,
  });

  /// The item at [index] of [meal] at [to] of its unit, or taken out when
  /// null, with the entries it counts as. Null when the meal has changed.
  Future<EventEdit?> editItem(LoggedMeal meal, int index, double? to);

  /// [meal] and every entry it counts as. Null when it is gone already.
  Future<EventEdit?> deleteMeal(LoggedMeal meal);

  /// [TrackerWrites.updateActivity] on [was], with its food kept in step. The
  /// caller settles the entry's own write, which this returns.
  SentWrite editEntry(
    ViceActivity was, {
    int? quantity,
    double? amount,
    DateTime? createdAt,
    ActivityContent? content,
  });

  /// What goes with entry [entry], which the caller deletes itself: its item,
  /// the item's other entries, and a meal left empty. [EventEdit.undo] puts
  /// those back, not the entry. [at] is its time: one older than the log the
  /// app follows has its own meal read.
  EventEdit deleteRest(String entry, {DateTime? at});

  /// "Same one": takes [tap] back and keeps the coach's.
  Future<void> sameOne(LoggedEvent tap, CoachHas coachs);

  /// "It was another": the entries the coach's [meal] matched go back to what
  /// they were, and the meal gets its own. Null when it matched none.
  Future<EventEdit?> itWasAnother(String meal);

  /// "It was another" for a `log_habit` whose [undo] record took taps: they
  /// go back to what they were, and the coach's gets an entry of its own.
  /// Null when it took none, or none is left.
  Future<EventEdit?> itWasAnotherEntry(String undo);

  /// What [food] counts as, asked once or changed later: [size] of it is each
  /// of [habits]; it becomes the usual of each in [usual] and of no other,
  /// and the coach may not see the taps of each in [unshared]. A [meal] just
  /// logged counts so too, and so, at the first answer, does every meal of
  /// the last week with an item of it. Throws nothing.
  Future<IntakeSave> answer(
    Food food, {
    required FoodCounts counts,
    required Set<String> usual,
    required Set<String> unshared,
    LoggedMeal? meal,
  });

  /// The item at [index] of [meal], which two habits of one kind kept from
  /// counting, counts as [habit] beside whatever else it holds enough for; as
  /// only that with none. Null when that changed nothing.
  Future<EventEdit?> chooseFor(LoggedMeal meal, int index, String? habit);

  /// The food that goes with [habit]; null for none.
  Future<IntakeSave> setUsual(String habit, Usual? usual);

  Future<IntakeSave> setShared(String habit, {required bool shared});

  /// Finishes the taps made outside the app. Run on open, on resume and once
  /// the widgets' queue is written.
  Future<void> complete();

  // ------------------------------------------------------ the coach's turn

  /// The desks a reply is applied on, one for each run of its transaction:
  /// the entries from [from] to [to], and those [meals] name.
  Future<EventDesk Function()> coachDesk({
    required DateTime now,
    DateTime? from,
    DateTime? to,
    Iterable<LoggedMeal> meals,
    Iterable<String> entries,
  });

  /// Makes [change] on this device and follows each write to the server.
  Future<void> write(EventChange change);
}

final Provider<OneEvent> oneEventProvider = Provider<OneEvent>(
  EventService.new,
);

/// Kept listened by the app, never by a background engine: follows what a tap
/// needs to hand, and finishes the taps made outside the app on open, on each
/// resume and once the widgets' queue is written.
final Provider<void> oneEventKeeperProvider = Provider.autoDispose<void>((
  Ref ref,
) {
  final String? uid = ref.watch(
    userProvider.select((AsyncValue<User?> u) => u.value?.uid),
  );
  if (uid == null || ref.watch(sealerProvider) == null) return;
  ref.listen(coachStateProvider, (_, _) {});
  ref.listen(eventBookProvider, (_, _) {});
  ref.listen(viceListProvider, (_, _) {});
  Future<void> finish() async {
    // After the queue: its entries are among those to finish.
    await ref.read(widgetLogFlushProvider)?.flush();
    if (ref.mounted) await ref.read(oneEventProvider).complete();
  }

  final AppLifecycleListener lifecycle = AppLifecycleListener(
    onResume: () => unawaited(finish()),
  );
  ref.onDispose(lifecycle.dispose);
  ref.listen<int>(
    widgetLogsWrittenProvider,
    (_, _) => unawaited(ref.read(oneEventProvider).complete()),
  );
  unawaited(finish());
});
