// The household's buying level and weekly food budget (docs/design/
// household.md, "Buying and the budget"): once two accounts share a kitchen,
// the two settings each person kept on their own training profile become the
// household's, at `households/{hid}/settings/food`, sealed under the
// household key and `rev`-checked like the shelves. Either member edits them
// from Settings > Food; both coaches plan to them, so the plan checks on the
// server and the device read them from the request.
//
// The household takes the creator's values unless unset, then the joiner's:
// each member's phone seeds once ([seedHouseholdFood]); the creator's seed
// replaces what a joiner's seed put there first (a household paired before
// this document existed may meet the joiner's phone first), and nobody's seed
// replaces a member's edit.

import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/food_budget.dart';

/// The sealed body of `settings/food`.
class HouseholdFood {
  const HouseholdFood({
    this.buying,
    this.budget,
    this.seeded = const <String>{},
    this.edited = const <String>{},
  });

  final BuyingLevel? buying;
  final FoodBudget? budget;

  /// The members whose own settings have been offered to the household.
  final Set<String> seeded;

  /// Which settings a member set here (`buying`, `budget`): no seed
  /// replaces them.
  final Set<String> edited;

  static const String buyingKey = 'buying';
  static const String budgetKey = 'budget';

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'buying': ?buying?.name,
    'budget': ?budget?.toJson(),
    'seeded': <String>[...seeded],
    'edited': <String>[...edited],
  };

  /// Null unless [json] is a map; a part that will not read is left out.
  static HouseholdFood? fromJson(Object? json) {
    if (json is! Map) return null;
    Set<String> strings(Object? list, int max) => <String>{
      if (list is List)
        for (final Object? s in list.take(max))
          if (s is String && s.isNotEmpty && s.length <= 128) s,
    };
    return HouseholdFood(
      buying: BuyingLevel.read(json['buying']),
      budget: FoodBudget.read(json['budget']),
      seeded: strings(json['seeded'], 2),
      edited: strings(
        json['edited'],
        2,
      ).intersection(const <String>{buyingKey, budgetKey}),
    );
  }

  /// [buying] set by a member.
  HouseholdFood withBuying(BuyingLevel? level) => HouseholdFood(
    buying: level,
    budget: budget,
    seeded: seeded,
    edited: <String>{...edited, buyingKey},
  );

  /// [budget] set or removed by a member.
  HouseholdFood withBudget(FoodBudget? value) => HouseholdFood(
    buying: buying,
    budget: value,
    seeded: seeded,
    edited: <String>{...edited, budgetKey},
  );
}

/// What [uid]'s seed makes of [current] given its own settings, or null
/// when it changes nothing: once per member; the creator's set values win
/// over a joiner's seed, a joiner's fill only what is unset, and an edit is
/// never replaced.
HouseholdFood? seedHouseholdFood(
  HouseholdFood? current, {
  required String uid,
  required String createdBy,
  required BuyingLevel? buying,
  required FoodBudget? budget,
}) {
  final HouseholdFood had = current ?? const HouseholdFood();
  if (had.seeded.contains(uid)) return null;
  final bool creator = uid == createdBy;
  T? pick<T>(String key, T? stored, T? mine) {
    if (had.edited.contains(key) || mine == null) return stored;
    return creator || stored == null ? mine : stored;
  }

  return HouseholdFood(
    buying: pick(HouseholdFood.buyingKey, had.buying, buying),
    budget: pick(HouseholdFood.budgetKey, had.budget, budget),
    seeded: <String>{...had.seeded, uid},
    edited: had.edited,
  );
}

/// The household's food settings as stored, or null when it has none yet
/// (or they will not open).
Future<HouseholdFood?> openHouseholdFood(
  HouseholdOpen household,
  SealedRecord record,
) async => HouseholdFood.fromJson(
  await openHouseholdJson(household, HouseholdShelf.settings, record),
);

/// One rev-checked change to the household's food settings: [apply] is
/// given them as stored now (null when there are none) and returns what to
/// store, or null to leave them. Re-run on the fresh copy when the other
/// member's write lands first. Needs a connection.
Future<HouseholdFood?> changeHouseholdFood(
  HouseholdService service,
  HouseholdOpen household,
  HouseholdFood? Function(HouseholdFood? current) apply,
) async {
  HouseholdFood? stored;
  await service.remote.change(
    household.hid,
    HouseholdShelf.settings,
    householdFoodDoc,
    (SealedRecord? current) async {
      final HouseholdFood? now = current == null
          ? null
          : await openHouseholdFood(household, current);
      stored = apply(now);
      final HouseholdFood? next = stored;
      if (next == null) return null;
      return SealedPut(
        await sealHouseholdJson(
          household,
          HouseholdShelf.settings,
          householdFoodDoc,
          next.toJson(),
        ),
        createdAt: current?.createdAt ?? DateTime.now(),
      );
    },
  );
  return stored;
}
