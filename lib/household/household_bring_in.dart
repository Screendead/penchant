// Bringing a member's own children and kitchen into the household
// (docs/design/household.md, "Bringing an existing single-account kitchen
// in"). Once a household is open on a member's phone, their own
// `dependents` and `kitchenItems` are re-sealed under the household key at
// ids derived from their own (broughtInDocId), and the member is added to
// `settings/broughtIn`. Their own documents are left as they are: leaving
// without a copy finds them again, and leaving with one writes the
// household's version back over them (HouseholdService.copyToOwnAccount).
// MyApp keeps it listened to and asks it to try again on resume, as the
// move to a fresh key.

import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/read.dart' show instantOut;
import 'package:tracker/train/coach/store.dart' show FirestoreCoachStore;
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';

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

/// The "Bring your kitchen in?" page's choice. The bring-in runs by itself
/// ([householdBringInProvider]), so nothing provides this and the pairing
/// pages skip the page.
abstract interface class KitchenBringIn {
  Future<BringInPreview> preview(
    HouseholdOpen household, {
    required String uid,
  });

  /// Returns how many items it brought in.
  Future<int> bringIn(HouseholdOpen household, {required String uid});
}

final Provider<KitchenBringIn?> kitchenBringInProvider =
    Provider<KitchenBringIn?>((Ref ref) => null);

/// A member's own children and kitchen, read from the server: a first read
/// from a cache can be empty or partial, and the ledger must never record a
/// bring-in that missed something.
abstract interface class PersonalShelves {
  /// Throws [HouseholdRefused] `no_key` when this device has no journal key.
  Future<List<LoggedDependent>> children(String uid);

  /// Throws [HouseholdRefused] `no_key` when this device has no journal key.
  Future<List<LoggedKitchenItem>> kitchen(String uid);

  /// Their own saved batches (a food with `batch`), never their labels.
  /// Throws [HouseholdRefused] `no_key` when this device has no journal key.
  Future<List<Food>> batches(String uid);
}

class FirestorePersonalShelves implements PersonalShelves {
  FirestorePersonalShelves(this._firestore, this._sealer);

  final FirebaseFirestore _firestore;
  final FieldSealer? _sealer;

  FieldSealer get _key => _sealer ?? (throw const HouseholdRefused('no_key'));

  @override
  Future<List<LoggedDependent>> children(String uid) =>
      FirestoreDependentStore(_firestore, _key).readFromServer(uid);

  @override
  Future<List<LoggedKitchenItem>> kitchen(String uid) =>
      FirestoreKitchenStore(_firestore, _key).readFromServer(uid);

  @override
  Future<List<Food>> batches(String uid) async => <Food>[
    for (final Food f
        in (await FirestoreCoachStore(
              _firestore,
              _key,
            ).readFromServer(uid))?.foods ??
            const <Food>[])
      if (f.batch != null) f,
  ];
}

final Provider<PersonalShelves> personalShelvesProvider =
    Provider<PersonalShelves>(
      (Ref ref) => FirestorePersonalShelves(
        FirebaseFirestore.instance,
        ref.watch(sealerProvider),
      ),
    );

/// The sealed body of `settings/broughtIn`.
class HouseholdBroughtIn {
  const HouseholdBroughtIn(this.members);

  /// Uids whose bring-in finished. A member who left stays listed; the
  /// household holds two at a time, so [kept] covers every member it has had.
  final Set<String> members;

  static const int kept = 16;

  Map<String, Object?> toJson() => <String, Object?>{
    'v': 1,
    'members': <String>[...members],
  };

  static HouseholdBroughtIn fromJson(Object? json) =>
      HouseholdBroughtIn(<String>{
        if (json case {'members': final List<Object?> list})
          for (final Object? s in list.take(kept))
            if (s is String && s.isNotEmpty && s.length <= 128) s,
      });

  /// Only those of [members] still in [uids].
  HouseholdBroughtIn onlyOf(Iterable<String> uids) =>
      HouseholdBroughtIn(members.intersection(uids.toSet()));

  HouseholdBroughtIn adding(String uid) {
    final List<String> all = <String>[...members, uid];
    return HouseholdBroughtIn(<String>{
      ...all.length > kept ? all.sublist(all.length - kept) : all,
    });
  }
}

/// Whether [uid]'s bring-in into [household] has finished, read from the
/// server.
Future<bool> isBroughtIn(
  HouseholdService service,
  HouseholdOpen household, {
  required String uid,
}) async {
  for (final SealedRecord r in await service.remote.list(
    household.hid,
    HouseholdShelf.settings,
  )) {
    if (r.id != householdBroughtInDoc) continue;
    return HouseholdBroughtIn.fromJson(
      await openHouseholdJson(household, HouseholdShelf.settings, r),
    ).members.contains(uid);
  }
  return false;
}

/// Takes [uid] off `settings/broughtIn` as they leave [household], so a
/// rejoin brings in what they added in between. Does nothing when they are
/// not listed.
Future<void> forgetBroughtIn(
  HouseholdService service,
  HouseholdOpen household, {
  required String uid,
}) => service.remote.change(
  household.hid,
  HouseholdShelf.settings,
  householdBroughtInDoc,
  (SealedRecord? current) async {
    if (current == null) return null;
    final HouseholdBroughtIn had = HouseholdBroughtIn.fromJson(
      await openHouseholdJson(household, HouseholdShelf.settings, current),
    );
    if (!had.members.contains(uid)) return null;
    return SealedPut(
      await sealHouseholdJson(
        household,
        HouseholdShelf.settings,
        householdBroughtInDoc,
        HouseholdBroughtIn(<String>{...had.members}..remove(uid)).toJson(),
      ),
      createdAt: current.createdAt ?? DateTime.now(),
    );
  },
);

/// The key two kitchen items are one by: [sameName] with a plural `s`
/// folded, and the same unit.
String kitchenItemKey(KitchenItem item) {
  final String name = sameName(item.name);
  final String single =
      name.length > 3 && name.endsWith('s') && !name.endsWith('ss')
      ? name.substring(0, name.length - 1)
      : name;
  return '$single|${item.unit?.name ?? ''}';
}

/// Brings [uid]'s own children and kitchen into [household], once: each
/// re-sealed under the household key at [broughtInDocId], created only where
/// nothing is there yet, so a retry or the member's other device brings
/// nothing in twice; then the member joins `settings/broughtIn`, after which
/// it does nothing, so what the household has since used up or removed
/// never comes back. A kitchen item the household already holds (same name,
/// case and plural folded, same unit) keeps the household's amount and is
/// not brought. Never runs while the household needs a move: the move
/// carries the shelves and the ledger, and runs first. The member's own
/// documents are not changed. Returns how many documents it created.
Future<int> bringInOwnShelves(
  HouseholdService service,
  HouseholdOpen household, {
  required String uid,
  required PersonalShelves personal,
}) async {
  if (household.needsMove) return 0;
  if (await isBroughtIn(service, household, uid: uid)) return 0;
  final List<LoggedDependent> children = await personal.children(uid);
  final List<LoggedKitchenItem> items = await personal.kitchen(uid);
  final List<Food> batches = await personal.batches(uid);
  final HouseholdRemote remote = service.remote;
  int created = 0;
  Future<void> create(
    HouseholdShelf shelf,
    String id,
    Map<String, Object?> json,
    DateTime createdAt,
  ) async {
    bool made = false;
    await remote.change(household.hid, shelf, id, (
      SealedRecord? current,
    ) async {
      made = current == null;
      if (!made) return null;
      return SealedPut(
        await sealHouseholdJson(household, shelf, id, json),
        createdAt: createdAt,
      );
    });
    if (made) created++;
  }

  // A child the household already holds word for word (the partner's,
  // copied out on an earlier leave) is not brought as a second profile.
  final Set<String> heldChildren = <String>{
    for (final SealedRecord r in await remote.list(
      household.hid,
      HouseholdShelf.dependents,
    ))
      if (!children.any(
        (LoggedDependent c) =>
            broughtInDocId(uid, HouseholdShelf.dependents.name, c.id) == r.id,
      ))
        if (Dependent.fromJson(
              await openHouseholdJson(household, HouseholdShelf.dependents, r),
            )
            case final Dependent d)
          jsonEncode(d.toJson()),
  };
  for (final LoggedDependent child in children) {
    if (heldChildren.contains(jsonEncode(child.entry.toJson()))) continue;
    await create(
      HouseholdShelf.dependents,
      broughtInDocId(uid, HouseholdShelf.dependents.name, child.id),
      child.entry.toJson(),
      child.createdAt,
    );
  }
  if (items.isNotEmpty) {
    final Set<String> mine = <String>{
      for (final LoggedKitchenItem i in items)
        broughtInDocId(uid, HouseholdShelf.kitchenItems.name, i.id),
    };
    final Set<String> there = <String>{};
    for (final SealedRecord r in await remote.list(
      household.hid,
      HouseholdShelf.kitchenItems,
    )) {
      // What a run cut short already brought is this member's, not the
      // household's: it is found again at its own id below.
      if (mine.contains(r.id)) continue;
      final KitchenItem? item = KitchenItem.fromJson(
        await openHouseholdJson(household, HouseholdShelf.kitchenItems, r),
      );
      if (item != null) there.add(kitchenItemKey(item));
    }
    for (final LoggedKitchenItem i in items) {
      if (there.contains(kitchenItemKey(i.entry))) continue;
      await create(
        HouseholdShelf.kitchenItems,
        broughtInDocId(uid, HouseholdShelf.kitchenItems.name, i.id),
        i.entry.toJson(),
        i.createdAt,
      );
    }
  }
  // Their own batches, never their labels; one the household holds by name
  // keeps the household's. Its id comes from when it was saved, not its name.
  if (batches.isNotEmpty) {
    final Set<String> mine = <String>{
      for (final Food f in batches)
        broughtInDocId(uid, HouseholdShelf.batches.name, "${instantOut(f.at)}"),
    };
    final Set<String> held = <String>{
      for (final SealedRecord r in await remote.list(
        household.hid,
        HouseholdShelf.batches,
      ))
        if (!mine.contains(r.id))
          if (Food.fromJson(
                await openHouseholdJson(household, HouseholdShelf.batches, r),
              )
              case final Food f)
            f.name.trim().toLowerCase(),
    };
    for (final Food f in batches) {
      if (held.contains(f.name.trim().toLowerCase())) continue;
      await create(
        HouseholdShelf.batches,
        broughtInDocId(uid, HouseholdShelf.batches.name, "${instantOut(f.at)}"),
        f.toJson(),
        f.at,
      );
    }
  }
  await remote.change(
    household.hid,
    HouseholdShelf.settings,
    householdBroughtInDoc,
    (SealedRecord? current) async {
      final HouseholdBroughtIn had = current == null
          ? const HouseholdBroughtIn(<String>{})
          : HouseholdBroughtIn.fromJson(
              await openHouseholdJson(
                household,
                HouseholdShelf.settings,
                current,
              ),
            );
      if (had.members.contains(uid)) return null;
      return SealedPut(
        await sealHouseholdJson(
          household,
          HouseholdShelf.settings,
          householdBroughtInDoc,
          had.adding(uid).toJson(),
        ),
        createdAt: current?.createdAt ?? DateTime.now(),
      );
    },
  );
  return created;
}

enum HouseholdBringInPhase { idle, running, failed }

/// Which bring-ins this app has run, by household and member, so each runs
/// once per launch and a failed one waits for [HouseholdBringIn.retry].
/// Outlives the notifier, which rebuilds as the household changes.
class _BringInLedger {
  final Set<String> running = <String>{};
  final Set<String> failed = <String>{};
  final Set<String> done = <String>{};
  void Function()? poke;
}

final _bringInLedgerProvider = Provider<_BringInLedger>(
  (ref) => _BringInLedger(),
);

final householdBringInProvider =
    NotifierProvider.autoDispose<HouseholdBringIn, HouseholdBringInPhase>(
      HouseholdBringIn.new,
    );

class HouseholdBringIn extends Notifier<HouseholdBringInPhase> {
  @override
  HouseholdBringInPhase build() {
    final _BringInLedger ledger = ref.watch(_bringInLedgerProvider);
    void poke() => ref.invalidateSelf();
    ledger.poke = poke;
    ref.onDispose(() {
      if (ledger.poke == poke) ledger.poke = null;
    });
    final String? uid = ref.watch(userProvider.select((v) => v.value?.uid));
    final HouseholdState? h = ref.watch(householdProvider).value;
    final JournalKey? key = ref.watch(householdJournalKeyProvider);
    final bool canOpenOwn = ref.watch(sealerProvider) != null;
    if (uid == null ||
        key == null ||
        !canOpenOwn ||
        h is! HouseholdOpen ||
        h.needsMove) {
      return HouseholdBringInPhase.idle;
    }
    final String run = '${h.hid}/$uid';
    if (ledger.running.contains(run)) return HouseholdBringInPhase.running;
    if (ledger.failed.contains(run)) return HouseholdBringInPhase.failed;
    if (ledger.done.contains(run)) return HouseholdBringInPhase.idle;
    ledger.running.add(run);
    final HouseholdService service = ref.read(householdServiceProvider);
    final PersonalShelves personal = ref.read(personalShelvesProvider);
    unawaited(
      bringInOwnShelves(service, h, uid: uid, personal: personal)
          .then(
            (_) => true,
            onError: (Object e, StackTrace stack) {
              if (!(e is FirebaseException && e.code == 'unavailable')) {
                reportError(e, stack, context: 'while bringing own shelves in');
              }
              return false;
            },
          )
          .then((bool ok) {
            ledger.running.remove(run);
            (ok ? ledger.done : ledger.failed).add(run);
            ledger.poke?.call();
          }),
    );
    return HouseholdBringInPhase.running;
  }

  /// Runs again every bring-in that failed: on resume.
  void retry() {
    final _BringInLedger ledger = ref.read(_bringInLedgerProvider);
    if (ledger.failed.isEmpty) return;
    ledger.failed.clear();
    ref.invalidateSelf();
  }
}
