import 'dart:async';

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/plan_check.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';

/// The open household's summaries, by uid; empty outside one. One that will
/// not open is left out.
final householdSummariesProvider =
    StreamProvider.autoDispose<Map<String, HouseholdSummary>>((ref) {
      final HouseholdState? h = ref.watch(householdProvider).value;
      if (h is! HouseholdOpen) {
        return Stream<Map<String, HouseholdSummary>>.value(
          const <String, HouseholdSummary>{},
        );
      }
      return ref
          .watch(householdRemoteProvider)
          .watchSummaries(h.hid)
          .asyncMap(
            (
              Map<String, SealedRecord> records,
            ) async => <String, HouseholdSummary>{
              for (final MapEntry<String, SealedRecord> e in records.entries)
                if (await openSummary(h, e.key, e.value)
                    case final HouseholdSummary s)
                  e.key: s,
            },
          );
    });

/// The daily energy target the household's newest plan holds for [uid].
int? planKcalOf(Iterable<LoggedMealPlan> plans, String uid) {
  final List<LoggedMealPlan> newest = planByWeek(plans).reversed.toList();
  for (final LoggedMealPlan p in newest) {
    if (p.plan.kcals[uid] case final int kcal) return kcal;
  }
  return null;
}

/// This member's summary as their phone sees it now, keeping [had]'s
/// recent uses.
HouseholdSummary currentSummary({
  required TrainingProfile profile,
  required IntakeState intake,
  required DateTime now,
  required String uid,
  double? bodyKg,
  Iterable<LoggedMealPlan> plans = const <LoggedMealPlan>[],
  HouseholdSummary? had,
}) {
  final NutritionGuide guide = nutritionFor(
    profile,
    intake: intake,
    bodyKg: bodyKg,
    now: now,
    strengthDay: false,
  );
  final num? meals = intakeNumber(intake, 'diet.meals');
  return summaryOf(
    profile: profile,
    intake: intake,
    targets: MealTargets.of(
      guide,
      meals: meals != null && meals >= 1 && meals <= 8 ? meals.round() : null,
    ),
    kcal: planKcalOf(plans, uid),
    now: now,
    uses: recentUses(
      const <KitchenTaken>[],
      had?.uses ?? const <KitchenTaken>[],
      now,
    ),
  );
}

/// Writes this member's summary: whole, or with what a coach turn took
/// from the kitchen added.
class HouseholdSummaryWrites {
  HouseholdSummaryWrites(this._remote);

  final HouseholdRemote _remote;

  Future<void> write(
    HouseholdOpen household,
    String uid,
    HouseholdSummary summary, {
    required bool exists,
  }) async => _remote.putSummary(
    household.hid,
    uid,
    await sealSummary(household, uid, summary),
    exists: exists,
  );

  /// [taken] joins [had]'s recent uses (a summary of only the name and the
  /// uses when there is none yet; the summary writer fills the rest).
  Future<void> addUses(
    HouseholdOpen household,
    String uid,
    List<KitchenTaken> taken, {
    required HouseholdSummary? had,
    required TrainingProfile? profile,
    required DateTime now,
  }) {
    final List<KitchenTaken> uses = recentUses(
      taken,
      had?.uses ?? const <KitchenTaken>[],
      now,
    );
    final HouseholdSummary next =
        had?.withUses(uses, now) ??
        HouseholdSummary(
          at: now,
          name: profile?.householdName,
          uses: uses,
          words: profile?.householdSharesSeen ?? 0,
        );
    return write(household, uid, next, exists: had != null);
  }
}

final Provider<HouseholdSummaryWrites> householdSummaryWritesProvider =
    Provider<HouseholdSummaryWrites>(
      (Ref ref) => HouseholdSummaryWrites(ref.watch(householdRemoteProvider)),
    );

/// Keeps this member's summary true while they are in an open household:
/// rewrites it when the intake's diet answers, the meal guide's targets, the
/// household plan's kcal for them, their name or their switches change.
/// The app listens to it for as long as someone is signed in (main.dart).
final Provider<void> householdSummaryWriterProvider =
    Provider.autoDispose<void>((ref) {
      final User? user = ref.watch(userProvider).value;
      final HouseholdState? h = ref.watch(householdProvider).value;
      if (user == null || h is! HouseholdOpen) return;
      final Map<String, HouseholdSummary>? all = ref
          .watch(householdSummariesProvider)
          .value;
      final TrainingProfile? profile = ref.watch(trainingProfileProvider).value;
      final CoachState? coach = ref.watch(coachStateProvider).value;
      final List<LoggedMealPlan>? plans = ref.watch(mealPlansProvider).value;
      final double? bodyKg = ref.watch(weighInsProvider).value?.firstOrNull?.kg;
      if (all == null || profile == null || plans == null) return;
      final HouseholdSummary? mine = all[user.uid];
      final HouseholdSummary next = currentSummary(
        profile: profile,
        intake: coach?.intake ?? const IntakeState(),
        now: clock.now(),
        uid: user.uid,
        bodyKg: bodyKg,
        plans: plans,
        had: mine,
      );
      if (mine != null && mine.sameAs(next)) return;
      unawaited(
        ref
            .read(householdSummaryWritesProvider)
            .write(h, user.uid, next, exists: mine != null)
            .catchError((Object e, StackTrace stack) {
              reportError(
                e,
                stack,
                context: 'while writing a household summary',
              );
            }),
      );
    });
