import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/household/household_service.dart';

/// What bringing a person's own kitchen into the household would do: how
/// many items they have, how many the household has, and how many of theirs
/// it already holds (same name, case and plural folded, same unit), which
/// keep the household's amount.
class BringInPreview {
  const BringInPreview({
    required this.mine,
    required this.inHousehold,
    required this.alreadyThere,
  });

  final int mine;
  final int inHousehold;
  final int alreadyThere;
}

/// Moves a person's own kitchen into the household (docs/design/household.md,
/// "Bringing an existing single-account kitchen in"): each item re-sealed
/// under the household key at a deterministic id, then deleted from their
/// own collection.
abstract interface class KitchenBringIn {
  Future<BringInPreview> preview(
    HouseholdOpen household, {
    required String uid,
  });

  /// Returns how many items it brought in.
  Future<int> bringIn(HouseholdOpen household, {required String uid});
}

/// Null until the merge is built: the pairing pages then skip "Bring your
/// kitchen in?" and the person's own kitchen stays as it is.
final Provider<KitchenBringIn?> kitchenBringInProvider =
    Provider<KitchenBringIn?>((Ref ref) => null);
