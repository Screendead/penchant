// The household's batches (docs/fitness/coach-food-photos.md, "A cooked
// batch", "In a household"): a batch either member's coach saves while they
// are in a household is the household's, so both see it in Saved foods and
// either coach can log a portion of it. A member's own labels stay theirs.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/food/food.dart';

/// The open household's batch store; null outside an open household, or
/// with no journal key to open it.
final Provider<HouseholdBatchStore?> householdBatchStoreProvider =
    Provider.autoDispose<HouseholdBatchStore?>((Ref ref) {
      if (ref.watch(sealerProvider) == null) return null;
      return switch (ref.watch(householdProvider).value) {
        final HouseholdOpen open => HouseholdBatchStore(
          ref.watch(householdRemoteProvider),
          open,
        ),
        _ => null,
      };
    });

/// The household's batches, newest first; empty outside a household.
/// Loading while the household is.
final householdBatchesProvider = StreamProvider.autoDispose<List<LoggedBatch>>((
  ref,
) {
  final AsyncValue<HouseholdState> h = ref.watch(householdProvider);
  final HouseholdBatchStore? store = ref.watch(householdBatchStoreProvider);
  if (store != null) {
    return store.watch().map(
      (List<LoggedBatch> all) => all
        ..sort(
          (LoggedBatch a, LoggedBatch b) => b.food.at.compareTo(a.food.at),
        ),
    );
  }
  return h.value is NoHousehold
      ? Stream<List<LoggedBatch>>.value(const <LoggedBatch>[])
      : const Stream<List<LoggedBatch>>.empty();
});

/// The household's batches as foods, newest first: what both members' Saved
/// foods and coaches add to their own.
final Provider<AsyncValue<List<Food>>> sharedFoodsProvider =
    Provider.autoDispose<AsyncValue<List<Food>>>(
      (ref) => ref
          .watch(householdBatchesProvider)
          .whenData(
            (List<LoggedBatch> all) => <Food>[
              for (final LoggedBatch b in all) b.food,
            ],
          ),
    );

/// [own] (the least recently used first) with [shared] beside them: a
/// shared batch takes the place of an own food of its name.
List<Food> withShared(List<Food> own, List<Food> shared) => <Food>[
  for (final Food f in own)
    if (foodNamed(shared, f.name) == null) f,
  ...shared.reversed,
];
