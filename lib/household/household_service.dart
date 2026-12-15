// Pairing, leaving and moving a household (docs/design/household.md, option
// A): the crypto of household_key.dart over the documents of
// household_remote.dart. Every envelope is sealed with the household key and
// the document's full path, so one moved to another document or household
// fails to open.

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:tracker/crypto/journal_field_sealer.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/sealed.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_bring_in.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_kitchen.dart'
    show householdTicksContext;
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/writes/tracker_writes.dart';

/// A household holds at most this many members (the rules' cap): re-keying
/// for two who remain would need public keys (the design's option B).
const int householdMaxMembers = 2;

/// How long an invite lives when its QR is shown on the screen.
const Duration inviteShownFor = Duration(minutes: 15);

/// How long a code sent in a message lives. The rules cap an invite at 24
/// hours by the server's clock and the expiry is the phone's, so it stops
/// short of 24 hours by a margin for a phone whose clock runs fast.
const Duration inviteSentFor = Duration(hours: 23, minutes: 50);

/// Why a household step was refused, as a code the screens word.
class HouseholdRefused implements Exception {
  const HouseholdRefused(this.code);

  /// `invite_gone` (used, cancelled or never made), `invite_expired`,
  /// `wrong_code` (opened nothing), `refused` (the server said no: used in
  /// the meantime, or the household is full), `already_in_household`,
  /// `key_mismatch` (the key the invite held is not the household's),
  /// `no_wrap`, `wrap_wont_open`, `failed` (no answer: offline, or the
  /// server failed; trying again may work).
  final String code;

  @override
  String toString() => 'HouseholdRefused($code)';
}

/// Where this account stands with a household.
sealed class HouseholdState {
  const HouseholdState();
}

class NoHousehold extends HouseholdState {
  const NoHousehold();

  @override
  bool operator ==(Object other) => other is NoHousehold;

  @override
  int get hashCode => 0;
}

/// In a household whose key this device cannot open: no wrap here
/// (`no_wrap`, as after a cut-short join), a wrap under another journal key
/// (`wrap_wont_open`, after "Start a new journal"; the other member shows a
/// code again), a key that is not the household's (`key_mismatch`), or no
/// journal key on this device (`no_key`). Kitchen and plan stay unread and
/// unwritten; never the personal ones in their place.
class HouseholdLocked extends HouseholdState {
  const HouseholdLocked(this.record, this.why);

  final HouseholdRecord record;
  final String why;

  String get hid => record.hid;

  @override
  bool operator ==(Object other) =>
      other is HouseholdLocked && other.hid == hid && other.why == why;

  @override
  int get hashCode => Object.hash(hid, why);
}

/// In a household with its key open on this device.
class HouseholdOpen extends HouseholdState {
  HouseholdOpen(
    this.record,
    this.key, {
    required AesGcm aes256,
    this.movingFrom,
  }) : sealer = JournalFieldSealer(key.sealer(aes256));

  final HouseholdRecord record;
  final HouseholdKey key;

  /// Seals and opens the household's documents, as the journal's sealer does
  /// the person's own.
  final JournalFieldSealer sealer;

  /// The household this one is the fresh copy of, while a move cut short
  /// has not deleted it yet.
  final HouseholdOpen? movingFrom;

  String get hid => record.hid;
  List<String> get members => record.members;

  /// Someone joined and has since left, or a move is unfinished: this
  /// member's phone should move the household to a fresh key
  /// ([HouseholdService.finishMove]), so the one who left, who kept the old
  /// key, opens nothing written from now on.
  bool get needsMove =>
      movingFrom != null || (members.length == 1 && record.joinedWith != null);

  /// The other member's uid, if there is one.
  String? partnerOf(String uid) =>
      members.where((String m) => m != uid).firstOrNull;

  @override
  bool operator ==(Object other) =>
      other is HouseholdOpen &&
      other.hid == hid &&
      other.record.keyID == record.keyID &&
      other.record.joinedWith == record.joinedWith &&
      _sameMembers(other.members, members) &&
      other.movingFrom?.hid == movingFrom?.hid;

  @override
  int get hashCode => Object.hash(hid, record.keyID, members.length);
}

bool _sameMembers(List<String> a, List<String> b) =>
    a.length == b.length && a.every(b.contains);

/// An invite made on this phone: the code to show or send, and when the
/// server stops honouring it.
class MadeInvite {
  const MadeInvite(this.invite, {required this.hid, required this.expiresAt});

  final HouseholdInvite invite;
  final String hid;
  final DateTime expiresAt;
}

class HouseholdService {
  HouseholdService(
    this.remote, {
    required this.aes128,
    required this.aes256,
    DateTime Function()? now,
    Random? random,
  }) : _now = now ?? DateTime.now,
       _random = random;

  final HouseholdRemote remote;
  final AesGcm aes128;
  final AesGcm aes256;
  final DateTime Function() _now;
  final Random? _random;

  /// What [records] (this account's households) mean on a device holding
  /// [journalKey], or none.
  Future<HouseholdState> resolve(
    List<HouseholdRecord> records, {
    required String uid,
    required JournalKey? journalKey,
  }) async {
    if (records.isEmpty) return const NoHousehold();
    if (journalKey == null) {
      return HouseholdLocked(_newest(records), 'no_key');
    }
    HouseholdRecord target = _newest(records);
    HouseholdRecord? from;
    for (final HouseholdRecord a in records) {
      final String moved = movedHouseholdId(journalKey, a.hid);
      final HouseholdRecord? b = records
          .where((HouseholdRecord r) => r.hid == moved)
          .firstOrNull;
      if (b != null) {
        target = b;
        from = a;
        break;
      }
    }
    final HouseholdState opened = await _open(target, uid, journalKey);
    if (opened is! HouseholdOpen || from == null) return opened;
    final HouseholdState old = await _open(from, uid, journalKey);
    return HouseholdOpen(
      opened.record,
      opened.key,
      aes256: aes256,
      movingFrom: old is HouseholdOpen ? old : null,
    );
  }

  HouseholdRecord _newest(List<HouseholdRecord> records) =>
      records.reduce((HouseholdRecord a, HouseholdRecord b) {
        final DateTime at = a.createdAt ?? DateTime(9999);
        final DateTime bt = b.createdAt ?? DateTime(9999);
        return bt.isAfter(at) ? b : a;
      });

  Future<HouseholdState> _open(
    HouseholdRecord record,
    String uid,
    JournalKey journalKey,
  ) async {
    final Uint8List? wrapped = await remote.wrap(record.hid, uid);
    if (wrapped == null) return HouseholdLocked(record, 'no_wrap');
    final HouseholdKey key;
    try {
      key = await HouseholdKey.unwrap(
        wrapped,
        aes256: aes256,
        journalKey: journalKey,
        hid: record.hid,
        uid: uid,
      );
    } on SealException {
      return HouseholdLocked(record, 'wrap_wont_open');
    }
    if (key.keyID != record.keyID) {
      return HouseholdLocked(record, 'key_mismatch');
    }
    return HouseholdOpen(record, key, aes256: aes256);
  }

  /// A household of only [uid], under a new key wrapped under
  /// [journalKey]. Throws [HouseholdRefused] `already_in_household`.
  Future<HouseholdOpen> create({
    required String uid,
    required JournalKey journalKey,
  }) async {
    if ((await remote.householdsOnce(uid)).isNotEmpty) {
      throw const HouseholdRefused('already_in_household');
    }
    return _create(remote.newId(), uid: uid, journalKey: journalKey);
  }

  Future<HouseholdOpen> _create(
    String hid, {
    required String uid,
    required JournalKey journalKey,
  }) async {
    final HouseholdKey key = HouseholdKey.generate(_random);
    final HouseholdRecord record = HouseholdRecord(
      hid: hid,
      members: <String>[uid],
      createdBy: uid,
      keyID: key.keyID,
      createdAt: _now(),
    );
    await remote.create(
      record,
      wrap: await key.wrapFor(
        aes256: aes256,
        journalKey: journalKey,
        hid: hid,
        uid: uid,
      ),
    );
    return HouseholdOpen(record, key, aes256: aes256);
  }

  /// A one-time code for [household], live for [inviteShownFor], or
  /// [inviteSentFor] when it is to be [sent] in a message.
  Future<MadeInvite> invite(
    HouseholdOpen household, {
    required String uid,
    bool sent = false,
  }) async {
    final HouseholdInvite invite = HouseholdInvite.generate(_random);
    final DateTime expiresAt = _now().add(
      sent ? inviteSentFor : inviteShownFor,
    );
    await remote.putInvite(
      invite.inviteId,
      hid: household.hid,
      sealedKey: await invite.seal(
        household.key,
        aes128: aes128,
        hid: household.hid,
      ),
      createdBy: uid,
      expiresAt: expiresAt,
    );
    return MadeInvite(invite, hid: household.hid, expiresAt: expiresAt);
  }

  Future<void> cancelInvite(MadeInvite made) =>
      remote.deleteInvite(made.invite.inviteId);

  /// Joins the household [invite] admits, in one batch that spends the
  /// invite, then checks the key it held is the household's. A member whose
  /// journal key changed re-pairs the same way: only its wrap is replaced.
  /// Returns the household's id. Throws [HouseholdRefused].
  Future<String> join({
    required String uid,
    required JournalKey journalKey,
    required HouseholdInvite invite,
  }) async {
    final InviteRecord? record = await remote.invite(invite.inviteId);
    if (record == null) throw const HouseholdRefused('invite_gone');
    if (!record.expiresAt.isAfter(_now())) {
      throw const HouseholdRefused('invite_expired');
    }
    final String hid = record.hid;
    final HouseholdKey key;
    try {
      key = await invite.open(record.sealedKey, aes128: aes128, hid: hid);
    } on SealException {
      throw const HouseholdRefused('wrong_code');
    }
    final List<HouseholdRecord> mine = await remote.householdsOnce(uid);
    final bool repairing = mine.any((HouseholdRecord h) => h.hid == hid);
    if (!repairing && mine.isNotEmpty) {
      throw const HouseholdRefused('already_in_household');
    }
    final Uint8List wrap = await key.wrapFor(
      aes256: aes256,
      journalKey: journalKey,
      hid: hid,
      uid: uid,
    );
    try {
      if (repairing) {
        await remote.repair(
          hid: hid,
          uid: uid,
          inviteId: invite.inviteId,
          wrap: wrap,
        );
      } else {
        await remote.join(
          hid: hid,
          uid: uid,
          inviteId: invite.inviteId,
          wrap: wrap,
        );
      }
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while joining a household');
      throw HouseholdRefused(
        e.code == 'permission-denied' ? 'refused' : 'failed',
      );
    }
    // Only now a member, so only now can it read the household's keyID. Read
    // by id: the members query is listened to, and a read of it straight
    // after the join can miss the new membership. A household it cannot read
    // yet is not a mismatch; opening it checks the keyID again on every read.
    final HouseholdRecord? joined;
    try {
      joined = await remote.household(hid);
    } on FirebaseException catch (e, stack) {
      reportError(e, stack, context: 'while checking a joined household');
      return hid;
    }
    if (joined != null && joined.keyID != key.keyID) {
      if (!repairing) await _leaveOrDissolve(joined, uid);
      throw const HouseholdRefused('key_mismatch');
    }
    return hid;
  }

  /// Leaves [household]: removes [uid] and its wrap and summary, or, as the
  /// last member, deletes the household and everything in it. Offer
  /// [copyToOwnAccount] first.
  Future<void> leave(HouseholdOpen household, {required String uid}) async {
    if (household.members.length > 1) {
      await forgetBroughtIn(this, household, uid: uid);
    }
    await _leaveOrDissolve(household.record, uid);
  }

  Future<void> _leaveOrDissolve(HouseholdRecord record, String uid) =>
      leaveOrDissolve(remote, record, uid);

  /// Copies the household's kitchen, every week's plan, with [children] the
  /// children it cooks for, and with [keepBatches] its batches into [uid]'s own
  /// account through its own stores (sealed there with the journal key), at
  /// ids derived from the household's, so a copy run again overwrites what a
  /// cut-short one wrote. Returns how many documents it wrote. A document
  /// that will not open is skipped.
  ///
  /// With [personal], what [uid] brought in (bringInOwnShelves) goes back
  /// over the own document it came from rather than beside it, so nothing
  /// is doubled; once their bring-in finished, an own kitchen item the
  /// household no longer holds (used up, removed, or kept once as the
  /// household's) is deleted, so the copy is the kitchen as it was. Their
  /// own children are never deleted.
  Future<int> copyToOwnAccount(
    HouseholdOpen household, {
    required String uid,
    required KitchenStore kitchen,
    required MealPlanStore plans,
    DependentStore? children,
    PersonalShelves? personal,
    Future<void> Function(List<Food> batches)? keepBatches,
  }) async {
    final Map<String, LoggedKitchenItem> ownItems =
        <String, LoggedKitchenItem>{};
    final Map<String, LoggedDependent> ownChildren =
        <String, LoggedDependent>{};
    bool broughtIn = false;
    if (personal != null) {
      broughtIn = await isBroughtIn(this, household, uid: uid);
      for (final LoggedKitchenItem i in await personal.kitchen(uid)) {
        ownItems[broughtInDocId(uid, 'kitchenItems', i.id)] = i;
      }
      if (children != null) {
        for (final LoggedDependent c in await personal.children(uid)) {
          ownChildren[broughtInDocId(uid, 'dependents', c.id)] = c;
        }
      }
    }
    final List<Future<void>> sent = <Future<void>>[];
    // What an earlier copy wrote is the household's, never stale.
    final Set<String> copies = <String>{};
    for (final SealedRecord r in await remote.list(
      household.hid,
      HouseholdShelf.kitchenItems,
    )) {
      final KitchenItem? item = KitchenItem.fromJson(
        await openHouseholdJson(household, HouseholdShelf.kitchenItems, r),
      );
      if (item == null) continue;
      final LoggedKitchenItem? own = ownItems.remove(r.id);
      final String copied = copiedHouseholdDocId('kitchenItems', r.id);
      copies.add(copied);
      final SentWrite w = await kitchen.write(
        uid,
        KitchenWrite(
          own?.id ?? copied,
          createdAt: own?.createdAt ?? r.createdAt ?? item.at,
          creates: own == null,
          entry: item,
        ),
      );
      sent.add(w.done);
    }
    if (broughtIn) {
      for (final LoggedKitchenItem gone in ownItems.values) {
        if (copies.contains(gone.id)) continue;
        final SentWrite w = await kitchen.write(
          uid,
          KitchenWrite(gone.id, createdAt: gone.createdAt, creates: false),
        );
        sent.add(w.done);
      }
    }
    for (final SealedRecord r in await remote.list(
      household.hid,
      HouseholdShelf.mealPlans,
    )) {
      final MealPlan? plan = MealPlan.fromJson(
        await openHouseholdJson(household, HouseholdShelf.mealPlans, r),
      );
      if (plan == null) continue;
      final SentWrite w = await plans.write(
        uid,
        MealPlanWrite(
          copiedHouseholdDocId('mealPlans', r.id),
          creates: true,
          plan: plan,
        ),
      );
      sent.add(w.done);
    }
    for (final SealedRecord r
        in children == null
            ? const <SealedRecord>[]
            : await remote.list(household.hid, HouseholdShelf.dependents)) {
      final Dependent? child = Dependent.fromJson(
        await openHouseholdJson(household, HouseholdShelf.dependents, r),
      );
      if (child == null) continue;
      final LoggedDependent? own = ownChildren.remove(r.id);
      final SentWrite w = await children!.write(
        uid,
        DependentWrite(
          own?.id ?? copiedHouseholdDocId('dependents', r.id),
          createdAt: own?.createdAt ?? r.createdAt ?? child.at,
          creates: own == null,
          entry: child,
        ),
      );
      sent.add(w.done);
    }
    // The household's batches join their own saved foods, over an own food
    // of the same name: what they brought in comes back as the household
    // kept it.
    if (keepBatches != null) {
      final List<Food> batches = <Food>[
        for (final SealedRecord r in await remote.list(
          household.hid,
          HouseholdShelf.batches,
        ))
          if (Food.fromJson(
                await openHouseholdJson(household, HouseholdShelf.batches, r),
              )
              case final Food f)
            f,
      ];
      if (batches.isNotEmpty) sent.add(keepBatches(batches));
    }
    await Future.wait(sent);
    return sent.length;
  }

  /// Moves the household to a fresh key and id once one member remains, or
  /// finishes a move cut short; "Start again" after an unwanted join calls it
  /// with both members still in, and leaves the old one to the other.
  /// Every document is re-sealed at the same id under the new household,
  /// skipping those a cut-short move already copied, and the old household
  /// is then deleted (or left, if someone else is still in it). Returns the
  /// new household's id.
  Future<String> moveToFreshKey(
    HouseholdOpen from, {
    required String uid,
    required JournalKey journalKey,
  }) async {
    final String hid = movedHouseholdId(journalKey, from.hid);
    final HouseholdRecord? there = (await remote.householdsOnce(
      uid,
    )).where((HouseholdRecord h) => h.hid == hid).firstOrNull;
    final HouseholdOpen to;
    if (there == null) {
      to = await _create(hid, uid: uid, journalKey: journalKey);
    } else {
      final HouseholdState opened = await _open(there, uid, journalKey);
      if (opened is! HouseholdOpen) {
        throw HouseholdRefused((opened as HouseholdLocked).why);
      }
      to = opened;
    }
    for (final HouseholdShelf shelf in HouseholdShelf.values) {
      for (final SealedRecord r in await remote.list(from.hid, shelf)) {
        final Uint8List? opened = await _openBytes(from, shelf, r);
        if (opened == null) continue;
        Uint8List clear = opened;
        // Only those still members stay listed as brought in: whoever left
        // brings in afresh if they come back.
        if (shelf == HouseholdShelf.settings && r.id == householdBroughtInDoc) {
          clear = utf8.encode(
            jsonEncode(
              HouseholdBroughtIn.fromJson(
                jsonDecode(utf8.decode(clear)),
              ).onlyOf(to.members).toJson(),
            ),
          );
        }
        bool created = false;
        await remote.change(to.hid, shelf, r.id, (SealedRecord? current) async {
          created = current == null;
          if (!created) return null;
          return SealedPut(
            await to.sealer.sealFile(
              clear,
              context: sealContext(householdShelfPath(to.hid, shelf), r.id),
            ),
            createdAt: r.createdAt ?? _now(),
          );
        });
        // A plan's shopping ticks, and the kitchen changes waiting in them,
        // move with it, re-sealed at the new path.
        final Uint8List? ticks = r.ticks;
        if (created && ticks != null) {
          try {
            final Uint8List clearTicks = await from.sealer.openFile(
              ticks,
              context: householdTicksContext(from.hid, r.id),
            );
            await remote.putTicks(
              to.hid,
              r.id,
              await to.sealer.sealFile(
                clearTicks,
                context: householdTicksContext(to.hid, r.id),
              ),
            );
          } on SealException catch (e, stack) {
            reportError(e, stack, context: 'while moving a plan\'s ticks');
          }
        }
      }
    }
    await _leaveOrDissolve(from.record, uid);
    return to.hid;
  }

  /// Runs the move [household] asks for ([HouseholdOpen.needsMove]); does
  /// nothing otherwise. Returns the id the household now has.
  Future<String> finishMove(
    HouseholdOpen household, {
    required String uid,
    required JournalKey journalKey,
  }) async {
    final HouseholdOpen? from = household.movingFrom;
    if (from != null) {
      return moveToFreshKey(from, uid: uid, journalKey: journalKey);
    }
    if (household.needsMove) {
      return moveToFreshKey(household, uid: uid, journalKey: journalKey);
    }
    return household.hid;
  }

  /// One rev-checked change to a household kitchen item: [apply] gets the
  /// item as stored now (null when there is none, or it will not open) and
  /// returns what to store, or null to delete it. Re-run on the fresh copy
  /// when the other member's write lands first. Returns what was stored.
  Future<LoggedKitchenItem?> changeKitchenItem(
    HouseholdOpen household,
    String id,
    KitchenItem? Function(KitchenItem? current) apply, {
    required DateTime createdAt,
  }) async {
    KitchenItem? stored;
    DateTime at = createdAt;
    final int? rev = await remote.change(
      household.hid,
      HouseholdShelf.kitchenItems,
      id,
      (SealedRecord? current) async {
        final KitchenItem? now = current == null
            ? null
            : KitchenItem.fromJson(
                await openHouseholdJson(
                  household,
                  HouseholdShelf.kitchenItems,
                  current,
                ),
              );
        stored = apply(now);
        at = current?.createdAt ?? createdAt;
        final KitchenItem? next = stored;
        if (next == null) return current == null ? null : const SealedDelete();
        return SealedPut(
          await sealHouseholdJson(
            household,
            HouseholdShelf.kitchenItems,
            id,
            next.toJson(),
          ),
          createdAt: at,
        );
      },
    );
    final KitchenItem? done = stored;
    return done == null
        ? null
        : LoggedKitchenItem(done, id: id, createdAt: at, rev: rev);
  }

  /// As [changeKitchenItem], for the plan of the week starting
  /// [weekStart], stored under its Monday's `yyyy-MM-dd`.
  Future<LoggedMealPlan?> changeMealPlan(
    HouseholdOpen household,
    DateTime weekStart,
    MealPlan? Function(MealPlan? current) apply,
  ) async {
    final DateTime monday = startOfDay(weekStart);
    final String id = dayKey(monday);
    MealPlan? stored;
    final int? rev = await remote.change(
      household.hid,
      HouseholdShelf.mealPlans,
      id,
      (SealedRecord? current) async {
        final MealPlan? now = current == null
            ? null
            : MealPlan.fromJson(
                await openHouseholdJson(
                  household,
                  HouseholdShelf.mealPlans,
                  current,
                ),
              );
        stored = apply(now);
        final MealPlan? next = stored;
        if (next == null) return current == null ? null : const SealedDelete();
        return SealedPut(
          await sealHouseholdJson(
            household,
            HouseholdShelf.mealPlans,
            id,
            next.toJson(),
          ),
          createdAt: monday,
        );
      },
    );
    final MealPlan? done = stored;
    return done == null
        ? null
        : LoggedMealPlan(done, id: id, createdAt: monday, rev: rev);
  }

  Future<Uint8List?> _openBytes(
    HouseholdOpen household,
    HouseholdShelf shelf,
    SealedRecord r,
  ) async {
    try {
      return await household.sealer.openFile(
        r.sealed,
        context: sealContext(householdShelfPath(household.hid, shelf), r.id),
      );
    } catch (e, stack) {
      diag.event(DiagCode.sealedOpenFailed, <String, Object>{
        'collection': DiagReason('household.${shelf.name}'),
        'doc': DiagId(r.id),
        'error': DiagReason(e.runtimeType.toString()),
      });
      reportError(e, stack, context: 'while opening a household document');
      return null;
    }
  }
}

/// [json] as a file envelope under the household key, bound to
/// `households/{hid}/{shelf}/{id}`.
Future<Uint8List> sealHouseholdJson(
  HouseholdOpen household,
  HouseholdShelf shelf,
  String id,
  Map<String, Object?> json,
) => household.sealer.sealFile(
  utf8.encode(jsonEncode(json)),
  context: sealContext(householdShelfPath(household.hid, shelf), id),
);

/// Opens what one household listener receives from [shelf]: every record of
/// a snapshot at once, and each envelope only when it changed since the last
/// snapshot (EnvelopeMemo, keyed on the full envelope).
class HouseholdShelfOpener {
  HouseholdShelfOpener(this.household, this.shelf);

  final HouseholdOpen household;
  final HouseholdShelf shelf;
  final EnvelopeMemo<Object> _memo = EnvelopeMemo<Object>();

  /// Every record opened by [open], in order, leaving out those it gives
  /// null for.
  Future<List<T>> openSnapshot<T extends Object>(
    List<SealedRecord> records,
    Future<T?> Function(SealedRecord r) open,
  ) => _memo.snapshot(
    () async => <T>[
      for (final T? item in await Future.wait(<Future<T?>>[
        for (final SealedRecord r in records) open(r),
      ]))
        ?item,
    ],
  );

  /// [openHouseholdJson] of [r].
  Future<Object?> json(SealedRecord r) => _memo.open(
    sealContext(householdShelfPath(household.hid, shelf), r.id),
    r.sealed,
    () => openHouseholdJson(household, shelf, r),
  );

  /// The JSON in a file envelope kept beside a record's own (a plan's
  /// ticks); throws when it will not open.
  Future<Object?> besideFile(List<int> envelope, {required String context}) =>
      _memo.open(
        context,
        envelope,
        () => openStateFile(household.sealer, envelope, context: context),
      );
}

/// The JSON a household document holds, or null when it will not open.
/// Never throws; reports each failure.
Future<Object?> openHouseholdJson(
  HouseholdOpen household,
  HouseholdShelf shelf,
  SealedRecord r,
) async {
  try {
    return jsonDecode(
      utf8.decode(
        await household.sealer.openFile(
          r.sealed,
          context: sealContext(householdShelfPath(household.hid, shelf), r.id),
        ),
      ),
    );
  } catch (e, stack) {
    diag.event(DiagCode.sealedOpenFailed, <String, Object>{
      'collection': DiagReason('household.${shelf.name}'),
      'doc': DiagId(r.id),
      'error': DiagReason(e.runtimeType.toString()),
    });
    reportError(e, stack, context: 'while opening a household document');
    return null;
  }
}
