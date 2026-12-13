import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_food.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/model.dart';

/// The open household's food settings as stored: null while it has none.
/// Loading outside an open household, since there is nothing to read.
final householdFoodProvider = StreamProvider.autoDispose<HouseholdFood?>((ref) {
  final HouseholdState? h = ref.watch(householdProvider).value;
  if (h is! HouseholdOpen) return const Stream<HouseholdFood?>.empty();
  return ref
      .watch(householdRemoteProvider)
      .watch(h.hid, HouseholdShelf.settings)
      .asyncMap((List<SealedRecord> records) async {
        final SealedRecord? food = records
            .where((SealedRecord r) => r.id == householdFoodDoc)
            .firstOrNull;
        return food == null ? null : openHouseholdFood(h, food);
      });
});

const Duration householdFoodSeedRetry = Duration(seconds: 30);

/// Offers this member's own buying level and budget to the open household
/// once ([seedHouseholdFood]). The app listens to it for as long as someone
/// is signed in (main.dart).
final Provider<void> householdFoodSeederProvider = Provider.autoDispose<void>((
  ref,
) {
  final String? uid = ref.watch(userProvider.select((v) => v.value?.uid));
  final HouseholdState? h = ref.watch(householdProvider).value;
  if (uid == null || h is! HouseholdOpen) return;
  final AsyncValue<HouseholdFood?> stored = ref.watch(householdFoodProvider);
  final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
  if (!stored.hasValue || profile == null) return;
  HouseholdFood? seed(HouseholdFood? current) => seedHouseholdFood(
    current,
    uid: uid,
    createdBy: h.record.createdBy,
    buying: profile.buying,
    budget: profile.foodBudget,
  );
  if (seed(stored.value) == null) return;
  Timer? retry;
  ref.onDispose(() => retry?.cancel());
  final HouseholdService service = ref.read(householdServiceProvider);
  unawaited(
    changeHouseholdFood(service, h, seed).then<void>(
      (_) {},
      onError: (Object e, StackTrace stack) {
        if (!(e is FirebaseException && e.code == 'unavailable')) {
          reportError(e, stack, context: 'while sharing the food settings');
        }
        retry = Timer(householdFoodSeedRetry, ref.invalidateSelf);
      },
    ),
  );
});
