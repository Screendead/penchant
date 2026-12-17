// One coach turn end to end (docs/fitness/coach-contract.md, "Architecture"):
// the person's words are written first, so they stay in the chat whatever
// happens; then the request goes to `coachTalk`, the reply is read and
// checked again, its actions are applied in one transaction, and the
// coach's message is written with what became of each.

import 'dart:async';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/diagnostics/full_sections.dart'
    show diagKeepCoachRequest;
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/firebase_init.dart';
import 'package:tracker/household/household_batches.dart';
import 'package:tracker/household/household_cook.dart';
import 'package:tracker/household/household_kitchen.dart'
    show HouseholdBatchStore;
import 'package:tracker/household/household_food.dart';
import 'package:tracker/household/household_food_providers.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary.dart';
import 'package:tracker/household/household_summary_providers.dart';
import 'package:tracker/one_event/event_change.dart';
import 'package:tracker/one_event/event_desk.dart';
import 'package:tracker/one_event/one_event.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/train/body/body_fat.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/coach_body.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/coach/intake_bank.dart' show intakeNumber;
import 'package:tracker/train/coach/kitchen_apply.dart' show HouseholdTurn;
import 'package:tracker/formats.dart' show deviceCurrency;
import 'package:tracker/train/food/spend/food_spend.dart';
import 'package:tracker/train/food/spend/food_spend_store.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/coach_kitchen.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/plan_check.dart';
import 'package:tracker/train/coach/album.dart';
import 'package:tracker/train/coach/apply.dart';
import 'package:tracker/train/coach/coach_mood.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/food_request.dart';
import 'package:tracker/train/coach/menu.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/proactive.dart';
import 'package:tracker/train/coach/rewards.dart' show LedgerEntry;
import 'package:tracker/train/coach/session_spec.dart'
    show SessionRef, StepSpec;
import 'package:tracker/train/coach/shares.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/turn.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/photos/photo_store.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/award_moment.dart';
import 'package:tracker/train/rewards/ledger_engine.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// The device waits this long; the turn's budget on the server is 110 s.
const Duration coachTalkTimeout = Duration(seconds: 125);

/// A week of meals asked for ([asksMealPlan]): the server gives the turn
/// 330 s (310 with photos) and the callable gives up at 360 s.
const Duration coachMealPlanTimeout = Duration(seconds: 365);

/// The server's `MEAL_PLAN_ASK` (functions/coach_talk.js), word for word;
/// functions/coach_talk_fixture.json's `mealPlanAsks` holds both to it.
final RegExp mealPlanAsk = RegExp(
  r"\b(meal ?plan|plan (my|our) meals|meals for (the|this|next) week|plan (my|the|next|this) week'?s? (meals|food|eating))\b",
  caseSensitive: false,
);

/// Whether the server runs [request] as a week of meals, with its longer
/// budget: its `asksMealPlan`.
bool asksMealPlan(Map<String, Object?> request) {
  final Object? caps = request['caps'];
  final Object? text = request['text'];
  return caps is List &&
      caps.contains('train7') &&
      request['live'] == null &&
      text is String &&
      mealPlanAsk.hasMatch(text);
}

/// A breach turn's wait: the session is paused on it, and past this the
/// device answers the breach itself.
const Duration coachBreachTimeout = Duration(seconds: 30);

/// What a turn that failed shows under the person's words, with Retry.
enum TalkFailure {
  enough('That’s enough for today'),
  offline('You’re offline'),
  noKey('This device has no journal key'),
  busy('The plan changed on another device; try again'),
  full('Your coach’s notes are full'),

  /// No answer within the turn's wait.
  timeout('Your coach took too long to answer'),
  other('Something went wrong');

  const TalkFailure(this.words);
  final String words;
}

class TalkResult {
  const TalkResult.ok({this.message, this.outcomes = const <ActionOutcome>[]})
    : failure = null;
  const TalkResult.failed(TalkFailure this.failure)
    : message = null,
      outcomes = const <ActionOutcome>[];

  final TalkFailure? failure;
  bool get ok => failure == null;

  /// The coach's words, for a screen that shows the reply itself (the
  /// breach panel, the debrief).
  final String? message;

  /// What became of each of the reply's actions, in the reply's order.
  final List<ActionOutcome> outcomes;
}

/// The session under way in the player, for a turn asked from inside it.
abstract interface class LiveTurn {
  /// The session as served now; its key finds its ref in the plan.
  SessionPlan get plan;

  /// The request's `live`, read as the turn goes; null when it cannot say.
  Map<String, Object?>? toJson(String ref);

  /// One of the coach's changes to the session (a swap or dose change naming
  /// its ref, `end_session`, or a `decide` that passed its checks against
  /// the breach the turn carried), made to the run in place.
  ActionOutcome apply(CoachAction action, CoachMenu menu);
}

/// A turn as asked for, kept so Retry can send it again.
class TurnAsk {
  const TurnAsk({
    required this.triggers,
    this.text,
    this.checkInTopic,
    this.clears = const <PendingCheckIn>[],
    this.live,
    this.photos = const <SentPhoto>[],
  });

  final List<CoachTrigger> triggers;
  final String? text;
  final CheckInTopic? checkInTopic;

  /// Check-ins this turn answers: cleared with the reply, so a failed turn
  /// leaves them due.
  final List<PendingCheckIn> clears;
  final LiveTurn? live;

  /// At most [maxMessagePhotos], new with this message. [text] may then be
  /// null.
  final List<SentPhoto> photos;
}

/// The ref of today's session in [plan] served as [live]'s key; one no
/// session has when none is (readiness changed it since).
String liveRef(LiveTurn live, List<ScheduledSession> plan, DateTime now) {
  final DateTime today = startOfDay(now);
  for (final ScheduledSession s in plan) {
    if (s.ref != null &&
        startOfDay(s.at) == today &&
        s.plan.key == live.plan.key) {
      return s.ref!;
    }
  }
  return '${SessionRef(today, 99)}';
}

/// Whether [a] is for the session under way, ref [ref], not the plan.
bool isLiveAction(CoachAction a, String ref) => switch (a) {
  EndSession() || Decide() => true,
  SwapExercise(:final SessionRef session) ||
  AdjustDose(:final SessionRef session) => '$session' == ref,
  _ => false,
};

/// [CoachTalk.packet]'s answer: the request, and the reads that never
/// settled, which the request then holds as none or their defaults.
typedef CoachPacket = ({Map<String, Object?>? request, List<String> unloaded});

typedef CoachCall =
    Future<Object?> Function(Map<String, Object?> data, Duration timeout);

final Provider<CoachCall?> coachCallProvider = Provider<CoachCall?>((ref) {
  if (useFirebaseEmulators) return null;
  if (ref.watch(userProvider).value == null) return null;
  if (!ref.watch(claudeAllowedProvider)) return null;
  return (Map<String, Object?> data, Duration timeout) =>
      callClaude('coachTalk', timeout, data);
});

/// How long a turn waits for the food log; without it the turn goes with no
/// `food`.
const Duration mealsWait = Duration(seconds: 3);

/// An undo needs the meal and the entries in [undo] as stored now.
class _MealUnread implements Exception {
  const _MealUnread(this.undo);
  final MealUndo undo;
}

class _EntriesUnread implements Exception {
  const _EntriesUnread(this.logged);
  final EventChange logged;
}

class CoachTalk {
  CoachTalk(this.ref);

  final Ref ref;
  int _running = 0;

  /// A turn is in flight: a proactive one waits for the next open.
  bool get busy => _running > 0;

  /// Runs one turn. [retryOf] is set when the person tapped Retry: the
  /// person's words are already in the chat and are not written again.
  /// [written] is a state just written here, newer than the stream may be.
  Future<TalkResult> turn(
    TurnAsk ask, {
    CoachTrigger? retryOf,
    CoachState? written,
  }) async {
    _running++;
    final Stopwatch watch = Stopwatch()..start();
    try {
      final TalkResult result = await _turn(ask, retryOf, written);
      if (result.failure case final TalkFailure f) {
        diag.event(DiagCode.coachTurnFailed, <String, Object>{
          'failure': f,
          'ms': watch.elapsed,
          'trigger': retryOf ?? ask.triggers.first,
        });
      }
      for (final ActionOutcome o in result.outcomes) {
        if (!o.applied) {
          diag.event(DiagCode.coachActionRefused, <String, Object>{
            'type': DiagReason(o.type),
            'reason': DiagReason(o.reason ?? 'none'),
          });
        }
      }
      return result;
    } finally {
      _running--;
    }
  }

  /// What a turn the person started now, with no words or photos, would
  /// send the coach: built by the turn's own path and stopped before the
  /// call, so nothing is written or sent. [CoachPacket.request] is null when
  /// no turn could be built (no one signed in, or the logs not loaded). For
  /// Diagnostics (docs/architecture/diagnostics.md).
  Future<CoachPacket> packet({
    Duration wait = const Duration(seconds: 10),
  }) async {
    // The turn reads these as they stand, falling back to none or defaults.
    // From Diagnostics nothing may be listening to them, so each is held
    // open and waited for, and any that never settles is named.
    final Map<String, ProviderListenable<AsyncValue<Object?>>> reads =
        <String, ProviderListenable<AsyncValue<Object?>>>{
          'user': userProvider,
          'profile': trainingProfileProvider,
          'logs': sessionLogsProvider,
          'coach state': coachStateProvider,
          'chat': coachMessagesProvider,
          'train state': trainStateProvider,
          'household': householdProvider,
        };
    final List<ProviderSubscription<AsyncValue<Object?>>> held =
        <ProviderSubscription<AsyncValue<Object?>>>[];
    final List<Future<bool>> settled = <Future<bool>>[];
    for (final ProviderListenable<AsyncValue<Object?>> p in reads.values) {
      final Completer<bool> done = Completer<bool>();
      held.add(
        ref.listen<AsyncValue<Object?>>(p, (_, AsyncValue<Object?> next) {
          if (done.isCompleted || (next.isLoading && !next.hasValue)) return;
          done.complete(next.hasValue);
        }, fireImmediately: true),
      );
      settled.add(done.future.timeout(wait, onTimeout: () => false));
    }
    try {
      final List<bool> ok = await Future.wait(settled);
      final Completer<Map<String, Object?>> built =
          Completer<Map<String, Object?>>();
      await _turn(
        const TurnAsk(triggers: <CoachTrigger>[CoachTrigger.message]),
        null,
        null,
        capture: built,
      );
      return (
        request: built.isCompleted ? await built.future : null,
        unloaded: <String>[
          for (final (int i, String name) in reads.keys.indexed)
            if (!ok[i]) name,
        ],
      );
    } finally {
      for (final ProviderSubscription<AsyncValue<Object?>> s in held) {
        s.close();
      }
    }
  }

  /// [capture], when set, takes the request and the turn stops there: its
  /// ask must hold no words or photos, so nothing before it writes either.
  Future<TalkResult> _turn(
    TurnAsk ask,
    CoachTrigger? retryOf,
    CoachState? written, {
    Completer<Map<String, Object?>>? capture,
  }) async {
    assert(
      capture == null || (ask.text == null && ask.photos.isEmpty),
      'a captured turn writes nothing',
    );
    final CoachCall? call = ref.read(coachCallProvider);
    final User? user = ref.read(userProvider).value;
    // Null only once read: a profile still loading is not one never set up.
    final AsyncValue<TrainingProfile?> read = ref.read(trainingProfileProvider);
    final TrainingProfile? profile = read.value;
    final List<SessionLog>? logs = ref.read(sessionLogsProvider).value;
    if ((call == null && capture == null) ||
        user == null ||
        !read.hasValue ||
        logs == null) {
      return const TalkResult.failed(TalkFailure.other);
    }
    final CoachStore store = ref.read(coachStoreProvider);
    final DateTime now = clock.now();
    final String? text = ask.text;
    final bool first = retryOf == null;
    List<SentPhoto> sent = ask.photos;
    final CoachMessage? said = first && (text != null || sent.isNotEmpty)
        ? CoachMessage(
            role: MessageRole.person,
            at: now,
            text: text,
            photos: <String>[for (final SentPhoto p in sent) p.doc],
          )
        : null;
    CoachState state =
        written ?? ref.read(coachStateProvider).value ?? const CoachState();
    try {
      // The photos before the message that names them.
      if (first) {
        for (final SentPhoto p in sent) {
          await ref.read(photoStoreProvider).add(user.uid, p.doc, p.jpeg);
        }
      } else if (sent.isNotEmpty) {
        // Sent again, less any the person has deleted since.
        sent = <SentPhoto>[
          for (final SentPhoto p in sent)
            if (!await _gone(p.doc)) p,
        ];
        if (sent.isEmpty && text == null) {
          return const TalkResult.failed(TalkFailure.other);
        }
      }
      if (said != null) await store.addMessage(user.uid, said);
      if (sent.isNotEmpty) {
        state = await store.update(
          user.uid,
          (CoachState s) => s.withPhotos(<String>[
            for (final SentPhoto p in sent) p.doc,
          ], now),
        );
      }
    } on ArgumentError {
      return const TalkResult.failed(TalkFailure.other);
    } on CoachStateRefused catch (e) {
      return TalkResult.failed(_refusal(e));
    } on FirebaseException catch (e) {
      return TalkResult.failed(_failure(e));
    }

    final Readiness readiness = ref.read(readinessProvider);
    // With no profile Train was never set up: no kit, so no menu, and no
    // plan; the request says nothing of either (coachTurnRequest).
    final CoachMenu menu = profile == null
        ? CoachMenu(const <MenuItem>[])
        : coachMenu(profile.equipment, cardio: profile.cardio);
    final List<ScheduledSession> table = profile == null
        ? const <ScheduledSession>[]
        : upcoming(
            profile: profile,
            logs: logs,
            readiness: readiness,
            now: now,
            days: planAheadDays + 1,
          );
    final List<ScheduledSession> plan = profile == null
        ? const <ScheduledSession>[]
        : upcoming(
            profile: profile,
            logs: logs,
            readiness: readiness,
            now: now,
            days: planAheadDays + 1,
            authored: state.weeks,
            menu: menu,
            coachRuns: state.runsPlan,
          );
    final List<CoachMessage> chat = <CoachMessage>[
      for (final StoredMessage m
          in (ref.read(coachMessagesProvider).value ?? const <StoredMessage>[])
              .reversed)
        m.message,
      ?said,
    ];
    final List<ActionOutcome> outcomes =
        chat.reversed
            .where((CoachMessage m) => m.role == MessageRole.coach)
            .firstOrNull
            ?.outcomes ??
        const <ActionOutcome>[];
    final TrainState? train = ref.read(trainStateProvider).value;
    final CoachHealthShare? health = profile?.coachSeesHealth ?? false
        ? await _share(() => ref.read(coachHealthShareProvider.future))
        : null;
    final List<CoachHabitShare>? habits = state.seesHabits
        ? await _share(() => ref.read(coachHabitsProvider.future))
        : null;
    final List<CoachFinding>? findings =
        state.seesHabits && state.habitsWords >= coachHabitsWords
        ? await _share(() => ref.read(coachFindingsProvider.future))
        : null;
    final List<BusySpan>? busy = state.seesCalendar
        ? await _share(() => ref.read(coachBusyProvider.future))
        : null;
    final List<CoachMoodDay>? mood =
        state.seesMood && state.moodWords >= coachMoodWords
        ? await _share(() => ref.read(coachMoodProvider.future))
        : null;
    final List<SessionLog> every =
        await settledValue(ref, everySessionLogProvider) ?? logs;
    final RewardsReport record = rewardsReport(
      state: state,
      logs: logFacts(every),
      now: now,
    );

    final List<LoggedMeal>? meals = await settledValue(
      ref,
      mealsProvider,
      wait: mealsWait,
    );
    final Map<String, AlbumPhoto> album = <String, AlbumPhoto>{
      for (final AlbumPhoto p in state.album) p.doc: p,
    };
    // Null when they did not load: the coach is then told nothing of them,
    // rather than that there are none.
    final List<LoggedWeighIn>? weighIns = await settledValue(
      ref,
      weighInsProvider,
      wait: mealsWait,
    );
    final BodyFatEstimate? scaleFat =
        profile != null &&
            profile.coachSeesHealth &&
            profile.coachHealthSeen >= coachHealthBodyFatWords
        ? (await _share(() => ref.read(bodyHealthProvider.future)))?.latestFat
        : null;

    // Null when they did not load, as the meals.
    final List<LoggedKitchenItem>? kitchenItems = await settledValue(
      ref,
      kitchenItemsProvider,
      wait: mealsWait,
    );
    final List<LoggedMealPlan>? mealPlans = await settledValue(
      ref,
      mealPlansProvider,
      wait: mealsWait,
    );
    final List<LoggedDependent>? children = await settledValue(
      ref,
      dependentsProvider,
      wait: mealsWait,
    );
    final (
      List<Object?> dependentsJson,
      Map<String, String> childHandles,
      Map<String, String> childRefs,
    ) = coachDependentsJson(
      children ?? const <LoggedDependent>[],
      now,
    );
    final List<LoggedFoodSpend>? shops = await settledValue(
      ref,
      foodSpendProvider,
      wait: mealsWait,
    );
    // The meal guide is Train's (planGuideProvider): none without a profile.
    final NutritionGuide? guide = profile == null
        ? null
        : nutritionFor(
            profile,
            intake: state.intake,
            bodyKg: weighIns?.firstOrNull?.kg,
            strengthDay: plan.any(
              (ScheduledSession s) =>
                  s.plan.kind == SessionKind.strength &&
                  s.at.day == now.day &&
                  s.at.month == now.month,
            ),
          );
    // In a household the kitchen and plans read above are the household's
    // (kitchenStoreProvider), sent under `household` with the partner's
    // summary; `kitchen` keeps only this person's targets.
    final HouseholdOpen? home = switch (ref.read(householdProvider).value) {
      final HouseholdOpen h => h,
      _ => null,
    };
    // A household of one (waiting for the second, or after the other left)
    // is a kitchen of one to the coach: its documents, no portions.
    final String? partner = home?.partnerOf(user.uid);
    final HouseholdTurn? members = home == null || partner == null
        ? null
        : HouseholdTurn(uid: user.uid, partner: partner);
    final Map<String, HouseholdSummary> summaries = home == null
        ? const <String, HouseholdSummary>{}
        : await settledValue(
                ref,
                householdSummariesProvider,
                wait: mealsWait,
              ) ??
              const <String, HouseholdSummary>{};
    // In a household the buying level and budget are the household's, so
    // both coaches plan to the same ones; its own until the phone seeds them.
    final HouseholdFood? shared = home == null
        ? null
        : await settledValue<HouseholdFood?>(
            ref,
            householdFoodProvider,
            wait: mealsWait,
          );
    // In a household its batches are both members' saved foods; null when
    // they did not load, so nothing is saved over one unseen.
    final List<Food>? householdFoods = home == null
        ? null
        : await settledValue<List<Food>>(
            ref,
            sharedFoodsProvider,
            wait: mealsWait,
          );
    final BuyingLevel? buying = shared == null
        ? profile?.buying
        : shared.buying;
    final FoodBudget? budget = shared == null
        ? profile?.foodBudget
        : shared.budget;
    // `kitchen` must carry the guide's targets, and `household` comes only
    // beside it, so with no guide neither goes, and the kitchen's actions are
    // refused below.
    Map<String, Object?>? kitchenJson;
    Map<String, String> handles = const <String, String>{};
    if (guide != null) {
      (kitchenJson, handles) = coachKitchenJson(
        targets: MealTargets.of(
          guide,
          meals: switch (intakeNumber(state.intake, 'diet.meals')) {
            final num n when n >= 1 && n <= 8 => n.round(),
            _ => null,
          },
        ),
        now: now,
        currency: deviceCurrency(),
        items: members == null ? kitchenItems : null,
        plans: members == null ? mealPlans : null,
        buying: buying,
        budget: budget,
        childRefs: childRefs,
      );
    }
    Map<String, Object?>? householdJson;
    Map<String, SlotRef> slots = const <String, SlotRef>{};
    if (members != null && guide != null) {
      (householdJson, handles, slots) = coachHouseholdJson(
        members: members,
        now: now,
        items: kitchenItems,
        plans: mealPlans,
        mine: summaries[members.uid],
        theirs: summaries[members.partner],
        childRefs: childRefs,
      );
    }

    final LiveTurn? live = ask.live;
    final String? liveAt = live == null ? null : liveRef(live, plan, now);

    final Map<String, Object?> request = coachTurnRequest(
      triggers: retryOf == null
          ? ask.triggers
          : <CoachTrigger>[CoachTrigger.retry],
      retryOf: retryOf,
      text: text,
      checkInTopic: ask.checkInTopic,
      now: now,
      profile: profile,
      state: householdFoods == null
          ? state
          : state.copyWith(foods: withShared(state.foods, householdFoods)),
      upcoming: plan,
      readiness: readiness,
      logs: logs,
      chat: chat
          .where(
            (CoachMessage m) => m.role != MessageRole.event || m.undid != null,
          )
          .toList(),
      outcomes: outcomes,
      menu: menu,
      mealGuide: guide?.items ?? const <GuideItem>[],
      week: train?.week,
      weeks: programmeWeeks(),
      lighterWeek: train?.lighterWeek ?? false,
      stats: record.stats,
      statuses: <SessionRef, EntryStatus>{
        for (final (LedgerEntry e, EntryStatus s) in record.statuses) e.ref: s,
      },
      commitments: record.commitments,
      health: health,
      habits: habits,
      findings: findings,
      busy: busy,
      mood: mood,
      live: live?.toJson(liveAt!),
      meals: meals,
      photos: <(AlbumPhoto, Uint8List)>[
        for (final SentPhoto p in sent)
          if (album[p.doc] case final AlbumPhoto a) (a, p.jpeg),
      ],
      bodyKg: weighIns?.firstOrNull?.kg,
      body: weighIns == null
          ? null
          : coachBodyJson(
              newestFirst: weighIns,
              today: now,
              tape: tapeEstimates(
                weighIns,
                sex: navySexOf(state.intake),
                heightCm: heightCmOf(state.intake),
              ).firstOrNull,
              scale: scaleFat,
            ),
      kitchen: kitchenJson,
      household: householdJson,
      dependents: dependentsJson,
      spend: shops == null
          ? null
          : coachSpendJson(
              shops,
              today: now,
              fallbackCurrency: deviceCurrency(),
              // The setting, as kitchen.budget carries it, when it is in
              // the spend's currency; none in a household, whose budget
              // covers both people while the spend is this person's.
              budget: switch (home == null ? budget : null) {
                final FoodBudget b
                    when b.currency == spendCurrency(shops, deviceCurrency()) =>
                  b.amount,
                _ => null,
              },
            ),
    );
    if (capture != null) {
      capture.complete(request);
      return const TalkResult.failed(TalkFailure.other);
    }
    // The checks read the kitchen as the request told it.
    final KitchenContext? kitchen = KitchenContext.fromJson(
      request['kitchen'],
      intake: request['intake'],
      household: request['household'],
      dependents: request['dependents'],
    );
    // Read from the request, not the player: a heart-rate breach the
    // request may not carry is one the coach was not told of.
    final LiveContext? context = LiveContext.fromJson(request['live']);
    final bool breachTurn = ask.triggers.contains(CoachTrigger.breach);
    if (breachTurn && context?.breach == null) {
      return const TalkResult.failed(TalkFailure.other);
    }
    final Duration wait = breachTurn
        ? coachBreachTimeout
        : asksMealPlan(request)
        ? coachMealPlanTimeout
        : coachTalkTimeout;

    diagKeepCoachRequest(user.uid, request);
    Object? answer;
    double? cost;
    try {
      answer = await call!(request, wait).timeout(wait);
      if (answer is Map) cost = costIn(answer['cost']);
      if (answer case {
        'reason': 'photos',
        'want': final List<Object?> want,
      } when !breachTurn) {
        answer = await call(
          await _withWanted(request, want, state.album),
          wait,
        ).timeout(wait);
        final double? more = answer is Map ? costIn(answer['cost']) : null;
        if (more != null) cost = (cost ?? 0) + more;
      }
    } on FirebaseFunctionsException catch (e) {
      return TalkResult.failed(switch (e.code) {
        'resource-exhausted' => TalkFailure.enough,
        'unavailable' => TalkFailure.offline,
        'deadline-exceeded' => TalkFailure.timeout,
        _ => TalkFailure.other,
      });
    } on TimeoutException {
      return const TalkResult.failed(TalkFailure.timeout);
    } catch (_) {
      return const TalkResult.failed(TalkFailure.other);
    }
    final CoachReply? reply = answer is Map && answer['reason'] == 'ok'
        ? CoachReply.fromJson(answer['reply'])
        : null;
    if (reply == null) {
      diag.event(DiagCode.coachReplyRefused, <String, Object>{
        'reason': DiagReason(switch (answer) {
          {'reason': final String r} when r != 'ok' => r,
          Map() => 'unparsed',
          _ => 'not_a_map',
        }),
      });
      return const TalkResult.failed(TalkFailure.other);
    }
    final List<CoachAction> actions = <CoachAction>[
      for (final CoachAction a in turnActions(reply.actions, context))
        if ((profile == null ? noProfileRefusal(a.type) : null)
            case final String why)
          RefusedAction(a.type, why)
        else
          a,
    ];
    final CoachLoads? loads = profile == null ? null : coachLoads(profile.kit);
    final List<String?> refusals = checkReply(
      actions,
      menu,
      now,
      loads: loads,
      live: context,
      kitchen: kitchen,
    );

    // The session under way takes its own changes; the store, the rest.
    final List<CoachAction> forPlan = <CoachAction>[
      for (final CoachAction a in actions)
        if (liveAt == null || !isLiveAction(a, liveAt)) a,
    ];
    final Map<String, LoggedMeal> shown = await _mealsNamed(
      forPlan,
      requestMeals(
        meals ?? const <LoggedMeal>[],
        now,
        unshared: state.unshared,
      ),
    );
    final EventDesk Function() desk = await _deskFor(
      forPlan,
      shown.values,
      state,
      now,
    );
    Applied? applied;
    try {
      await store.update(user.uid, (CoachState current) {
        final Applied a = applyActions(
          state: current,
          actions: forPlan,
          menu: menu,
          now: now,
          table: table,
          logs: logs,
          newMessageId: store.newMessageId,
          habits: <String>[
            for (final Vice v
                in ref.read(viceListProvider).value ?? const <Vice>[])
              v.name,
            for (final CoachHabitShare h in habits ?? const <CoachHabitShare>[])
              h.name,
          ],
          shared: habits?.map((CoachHabitShare h) => h.name),
          loads: loads,
          live: context,
          inPounds: profile?.liftsInPounds ?? false,
          meals: shown,
          newMealId: () => ref.read(mealStoreProvider).newId(),
          newWeighInId: () => ref.read(weighInStoreProvider).newId(),
          desk: desk(),
          kitchenItems: kitchenItems ?? const <LoggedKitchenItem>[],
          kitchenHandles: handles,
          mealPlans: mealPlans ?? const <LoggedMealPlan>[],
          kitchen: kitchen,
          newKitchenId: () => ref.read(kitchenStoreProvider).newId(),
          newMealPlanId: () => ref.read(mealPlanStoreProvider).newId(),
          household: members,
          slots: slots,
          childHandles: childHandles,
          householdFoods: home == null
              ? null
              : householdFoods ?? const <Food>[],
        );
        applied = a;
        final CoachState next = a.state.copyWith(lastContactAt: now);
        if (ask.clears.isEmpty) return next;
        return next.copyWith(
          checkIns: <PendingCheckIn>[
            for (final PendingCheckIn c in next.checkIns)
              if (!ask.clears.any(
                (PendingCheckIn x) => x.at == c.at && x.topic == c.topic,
              ))
                c,
          ],
        );
      });
    } on CoachStateRefused catch (e) {
      return TalkResult.failed(_refusal(e));
    } on FirebaseException catch (e) {
      return TalkResult.failed(_failure(e));
    }

    final Applied done = applied!;
    if (done.meals.isNotEmpty || done.entries.isNotEmpty) {
      await ref
          .read(oneEventProvider)
          .write(EventChange(entries: done.entries, meals: done.meals));
    }
    for (final WeighInWrite w in done.weighIns) {
      try {
        final SentWrite sent = await ref
            .read(weighInStoreProvider)
            .write(user.uid, w);
        unawaited(
          settleWeighIn(ref.read(rejectedWritesProvider.notifier), sent, w),
        );
      } on CoachStateRefused catch (e, stack) {
        reportError(e, stack, context: 'while writing the coach\'s weigh-in');
      }
    }
    for (final KitchenWrite w in done.kitchen) {
      try {
        final SentWrite sent = await ref
            .read(kitchenStoreProvider)
            .write(user.uid, w);
        unawaited(
          settleKitchen(ref.read(rejectedWritesProvider.notifier), sent, w),
        );
      } on CoachStateRefused catch (e, stack) {
        reportError(e, stack, context: 'while writing the coach\'s kitchen');
      }
    }
    for (final MealPlanWrite w in done.mealPlans) {
      try {
        final SentWrite sent = await ref
            .read(mealPlanStoreProvider)
            .write(user.uid, w);
        unawaited(
          settleMealPlan(ref.read(rejectedWritesProvider.notifier), sent, w),
        );
      } on CoachStateRefused catch (e, stack) {
        reportError(e, stack, context: 'while writing the coach\'s meal plan');
      }
    }
    final HouseholdBatchStore? batches = ref.read(householdBatchStoreProvider);
    for (final Food f in done.batches) {
      try {
        if (batches == null) throw const CoachStateRefused('no_household');
        final SentWrite sent = await batches.write(food: f);
        unawaited(
          sent.done.catchError((Object e, StackTrace stack) {
            reportError(e, stack, context: 'while saving a household batch');
          }),
        );
      } on Object catch (e, stack) {
        reportError(e, stack, context: 'while saving a household batch');
      }
    }
    // Each household meal cooked: its own transaction once the rest are
    // written, which finds it cooked already when the other member's coach
    // got there first, and then takes nothing.
    final List<ActionOutcome> made = <ActionOutcome>[...done.outcomes];
    final List<KitchenTaken> taken = <KitchenTaken>[...done.taken];
    for (final (int i, CookWrite c) in done.cooks) {
      String? why;
      try {
        why = home == null
            ? 'no_household'
            : await cookInHousehold(ref.read(householdRemoteProvider), home, c);
      } on FirebaseException catch (e, stack) {
        reportError(e, stack, context: 'while marking a household meal');
        why = 'not_saved';
      }
      if (why == null) {
        taken.addAll(c.taken);
      } else {
        made[i] = ActionOutcome(
          type: made[i].type,
          applied: false,
          reason: why,
        );
      }
    }
    if (home != null && taken.isNotEmpty) {
      try {
        await ref
            .read(householdSummaryWritesProvider)
            .addUses(
              home,
              user.uid,
              taken,
              had: summaries[user.uid],
              profile: profile,
              now: clock.now(),
            );
      } on Object catch (e, stack) {
        reportError(e, stack, context: 'while noting the kitchen\'s uses');
      }
    }
    final Iterator<ActionOutcome> planned = made.iterator;
    final List<ActionOutcome> merged = <ActionOutcome>[
      for (final (int i, CoachAction a) in actions.indexed)
        if (liveAt != null && isLiveAction(a, liveAt))
          refusals[i] == null
              ? live!.apply(a, menu)
              : ActionOutcome(
                  type: a.type,
                  applied: false,
                  reason: refusals[i],
                  summary: a is AdjustDose && refusals[i] == 'load'
                      ? loadHint(
                          <StepSpec>[
                            for (final (int k, StepSpec x)
                                in (context?.spec?.steps ?? const <StepSpec>[])
                                    .indexed)
                              if (k == a.step) adjusted(x, a),
                          ],
                          menu,
                          loads,
                        )
                      : null,
                )
        else if (planned.moveNext())
          planned.current,
    ];
    final DateTime at = clock.now();
    await store.addMessage(
      user.uid,
      CoachMessage(
        role: MessageRole.coach,
        at: at,
        text: reply.message,
        trigger: retryOf ?? ask.triggers.first,
        outcomes: merged,
        cost: cost,
      ),
    );
    for (final (int i, ExtraMessage m) in done.extra.indexed) {
      final CoachMessage x = m.message;
      await store.addMessage(
        user.uid,
        CoachMessage(
          role: x.role,
          at: at.add(Duration(milliseconds: i + 1)),
          text: x.text,
          verdictWeek: x.verdictWeek,
          verdictGrade: x.verdictGrade,
          commendation: x.commendation,
        ),
        id: m.id,
      );
    }
    ref.read(awardQueueProvider.notifier).add(<AwardMomentData>[
      for (final ExtraMessage m in done.extra)
        if (m.message.commendation case final String title)
          AwardMomentData.commendation(title, m.message.text),
    ]);
    return TalkResult.ok(message: reply.message, outcomes: merged);
  }

  /// Takes back the applied action behind undo record [id] and tells the
  /// chat, which the coach reads on its next turn. Null when done, else why
  /// not: `gone`, `changed`, or a store refusal's reason.
  Future<String?> undo(String id) async {
    final User? user = ref.read(userProvider).value;
    if (user == null) return 'gone';
    final CoachStore store = ref.read(coachStoreProvider);
    final DateTime now = clock.now();
    String? summary;
    EventChange back = EventChange.none;
    LoggedMeal? stored;
    EventDesk Function()? desk;
    Future<void> run() => store.update(user.uid, (CoachState current) {
      final (CoachState next, String said) = undoAction(current, id, now);
      final UndoRecord record = current.undos.firstWhere(
        (UndoRecord u) => u.id == id,
      );
      final MealUndo? undo = record.meal;
      if (!record.logged.isEmpty) {
        if (desk == null) throw _EntriesUnread(record.logged);
        back = loggedUndone(record.logged, desk());
      }
      if (undo != null) {
        if (desk == null) throw _MealUnread(undo);
        final MealWrite meal = mealUndone(undo, stored);
        final EventChange beside = besideUndone(undo, desk());
        back = EventChange(
          entries: beside.entries,
          meals: <MealWrite>[...beside.meals, meal],
        );
      }
      summary = said;
      return next;
    });
    try {
      try {
        await run();
      } on _EntriesUnread catch (e) {
        desk = await ref
            .read(oneEventProvider)
            .coachDesk(
              now: now,
              entries: <String>[
                for (final EntryChange c in e.logged.entries) c.id,
              ],
            );
        await run();
      } on _MealUnread catch (e) {
        stored = await ref.read(mealStoreProvider).read(e.undo.doc);
        desk = await ref
            .read(oneEventProvider)
            .coachDesk(
              now: now,
              entries: <String>[
                for (final EntryChange c in e.undo.entries) c.id,
              ],
            );
        await run();
      }
      if (!back.isEmpty) await ref.read(oneEventProvider).write(back);
    } on UndoRefused catch (e) {
      return e.reason;
    } on CoachStateRefused catch (e) {
      return e.reason;
    } on FirebaseException {
      return 'offline';
    }
    await store.addMessage(
      user.uid,
      CoachMessage(
        role: MessageRole.event,
        at: clock.now(),
        text: 'Undid: ${summary!}',
        undid: id,
      ),
    );
    return null;
  }

  // The entries [actions]' meals may be, or already name. None is read while
  // nothing they log counts as a habit.
  Future<EventDesk Function()> _deskFor(
    List<CoachAction> actions,
    Iterable<LoggedMeal> shown,
    CoachState state,
    DateTime now,
  ) {
    DateTime? from;
    DateTime? to;
    void look(MealEntry m) {
      final (DateTime a, DateTime b) = mealSpan(m, now);
      from = from == null || a.isBefore(from!) ? a : from;
      to = to == null || b.isAfter(to!) ? b : to;
    }

    bool counts(List<MealItemSpec>? items) =>
        items?.any(
          (MealItemSpec i) =>
              i.saved &&
              (foodNamed(state.foods, i.name)?.counts?.habits.isNotEmpty ??
                  false),
        ) ??
        false;
    for (final CoachAction a in actions) {
      if (a is LogHabit) {
        look(
          MealEntry(
            day: a.day,
            time: a.time,
            text: '',
            items: const <MealItem>[],
            at: now,
          ),
        );
      } else if (a is LogMeal && counts(a.items)) {
        look(
          MealEntry(
            day: a.day,
            time: a.time,
            text: a.text,
            items: const <MealItem>[],
            at: now,
          ),
        );
      } else if (a is FixMeal && counts(a.items)) {
        shown.map((LoggedMeal m) => m.entry).forEach(look);
      }
    }
    return ref
        .read(oneEventProvider)
        .coachDesk(now: now, from: from, to: to, meals: shown);
  }

  static TalkFailure _refusal(CoachStateRefused e) => switch (e.reason) {
    'state_full' => TalkFailure.full,
    'no_key' => TalkFailure.noKey,
    _ => TalkFailure.other,
  };

  static TalkFailure _failure(FirebaseException e) =>
      e.code == 'unavailable' ? TalkFailure.offline : TalkFailure.busy;

  // Whether the person has deleted the photo; one that cannot be read now
  // has not been, and its bytes are in hand.
  Future<bool> _gone(String doc) async {
    try {
      return await ref.read(photoStoreProvider).read(doc) == null;
    } on FirebaseException {
      return false;
    } on UnreadablePhoto {
      return false;
    }
  }

  Future<Uint8List?> _jpeg(String doc) async {
    try {
      return await ref.read(photoStoreProvider).read(doc);
    } on FirebaseException {
      return null;
    } on UnreadablePhoto {
      return null;
    }
  }

  // The same request with the photos the coach asked to see again, as many
  // as fit beside the turn's own.
  Future<Map<String, Object?>> _withWanted(
    Map<String, Object?> request,
    List<Object?> want,
    List<AlbumPhoto> album,
  ) async {
    final List<Map<String, Object?>> photos = <Map<String, Object?>>[
      ...?request['photos'] as List<Map<String, Object?>>?,
    ];
    for (final Object? id in want.toSet()) {
      if (photos.length >= maxMessagePhotos) break;
      if (photos.any((Map<String, Object?> p) => p['id'] == id)) continue;
      for (final AlbumPhoto p in album) {
        if (p.id != id) continue;
        final Uint8List? jpeg = await _jpeg(p.doc);
        if (jpeg != null) photos.add(photoRequest(p, jpeg));
      }
    }
    return <String, Object?>{
      ...request,
      if (photos.isNotEmpty) 'photos': photos,
      'again': true,
    };
  }

  // The meals [actions] fix, as stored now: the person may have changed one
  // while the coach was thinking.
  Future<Map<String, LoggedMeal>> _mealsNamed(
    List<CoachAction> actions,
    List<(String, LoggedMeal)> shown,
  ) async {
    final Set<String> named = <String>{
      for (final CoachAction a in actions)
        if (a is FixMeal) a.meal,
    };
    final Map<String, LoggedMeal> out = <String, LoggedMeal>{};
    for (final (String handle, LoggedMeal m) in shown) {
      if (!named.contains(handle)) continue;
      try {
        final LoggedMeal? now = await ref.read(mealStoreProvider).read(m.id!);
        if (now != null) out[handle] = now;
      } on FirebaseException {
        out[handle] = m;
      }
    }
    return out;
  }

  // A share that fails to read is left out; the turn still goes.
  Future<T?> _share<T>(Future<T?> Function() read) async {
    try {
      return await read();
    } catch (_) {
      return null;
    }
  }

  /// "Let the coach run my plan", "Share my habits with the coach" and
  /// "Share calendar busy times with your coach".
  Future<void> setSwitches({
    bool? runsPlan,
    bool? seesHabits,
    bool? seesCalendar,
  }) async {
    final User? user = ref.read(userProvider).value;
    if (user == null) return;
    final DateTime now = clock.now();
    await ref
        .read(coachStoreProvider)
        .update(
          user.uid,
          (CoachState s) => s.copyWith(
            runsPlan: runsPlan,
            seesHabits: seesHabits,
            seesCalendar: seesCalendar,
            takenOverAt: runsPlan == true && s.takenOverAt == null ? now : null,
          ),
        );
  }
}

final Provider<CoachTalk> coachTalkProvider = Provider<CoachTalk>(
  CoachTalk.new,
);
