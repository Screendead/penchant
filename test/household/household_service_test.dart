import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'package:tracker/train/kitchen/shopping_ticks.dart';

import '../kitchen_fixtures.dart';
import 'fake_household_remote.dart';
import 'household_fixtures.dart';

final AesGcm _aes128 = AesGcm.with128bits();
final AesGcm _aes256 = AesGcm.with256bits();

class _Recorded implements KitchenStore, MealPlanStore {
  final List<String> ids = <String>[];
  final List<Object> writes = <Object>[];

  @override
  Stream<Never> watch(String uid, [DateTime? since]) => const Stream.empty();

  @override
  String newId() => 'own';

  @override
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks) =>
      throw UnimplementedError();

  @override
  Future<SentWrite> write(String uid, Object change) async {
    final String id = switch (change) {
      KitchenWrite(:final String id) => id,
      MealPlanWrite(:final String id) => id,
      _ => throw ArgumentError(change),
    };
    ids.add(id);
    writes.add(change);
    return SentWrite(
      Future<void>.value(),
      collection: change is KitchenWrite ? 'kitchenItems' : 'mealPlans',
      id: id,
      op: WriteOp.create,
    );
  }
}

void main() {
  late DateTime now;
  late FakeHouseholdRemote remote;
  late HouseholdService service;
  final JournalKey alice = JournalKey.generate(Random(1));
  final JournalKey bob = JournalKey.generate(Random(2));
  final JournalKey carol = JournalKey.generate(Random(3));

  setUp(() {
    now = DateTime(2026, 12, 13, 10);
    remote = FakeHouseholdRemote(now: () => now);
    service = HouseholdService(
      remote,
      aes128: _aes128,
      aes256: _aes256,
      now: () => now,
    );
  });

  Future<HouseholdState> stateOf(String uid, JournalKey? key) async => service
      .resolve(await remote.householdsOnce(uid), uid: uid, journalKey: key);

  Future<HouseholdOpen> openFor(String uid, JournalKey key) async =>
      await stateOf(uid, key) as HouseholdOpen;

  Future<HouseholdOpen> paired() async {
    final HouseholdOpen h = await service.create(
      uid: 'alice',
      journalKey: alice,
    );
    final MadeInvite made = await service.invite(h, uid: 'alice');
    await service.join(uid: 'bob', journalKey: bob, invite: made.invite);
    return openFor('alice', alice);
  }

  group('create', () {
    test(
      'a household of only its creator, whose wrap opens to its key',
      () async {
        expect(await stateOf('alice', alice), const NoHousehold());
        final HouseholdOpen h = await service.create(
          uid: 'alice',
          journalKey: alice,
        );
        expect(h.members, <String>['alice']);
        expect(h.needsMove, isFalse);
        final HouseholdOpen back = await openFor('alice', alice);
        expect(back.hid, h.hid);
        expect(back.key.sameAs(h.key), isTrue);
        expect(back.record.keyID, h.key.keyID);
      },
    );

    test('refuses a second household', () async {
      await service.create(uid: 'alice', journalKey: alice);
      await expectLater(
        service.create(uid: 'alice', journalKey: alice),
        throwsA(
          isA<HouseholdRefused>().having(
            (HouseholdRefused r) => r.code,
            'code',
            'already_in_household',
          ),
        ),
      );
    });

    test('without a journal key on this device it is locked', () async {
      await service.create(uid: 'alice', journalKey: alice);
      expect(
        await stateOf('alice', null),
        isA<HouseholdLocked>().having(
          (HouseholdLocked l) => l.why,
          'why',
          'no_key',
        ),
      );
    });
  });

  group('invite and join', () {
    Matcher refused(String code) => throwsA(
      isA<HouseholdRefused>().having(
        (HouseholdRefused r) => r.code,
        'code',
        code,
      ),
    );

    test('the joiner opens the same key, and the invite is spent', () async {
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      final MadeInvite made = await service.invite(h, uid: 'alice');
      expect(made.expiresAt, now.add(inviteShownFor));
      expect(remote.invites, contains(made.invite.inviteId));

      final String hid = await service.join(
        uid: 'bob',
        journalKey: bob,
        invite: HouseholdInvite.parse(made.invite.qrPayload)!,
      );
      expect(hid, h.hid);
      expect(remote.invites, isEmpty);
      final HouseholdOpen forBob = await openFor('bob', bob);
      expect(forBob.key.sameAs(h.key), isTrue);
      expect(forBob.members, <String>['alice', 'bob']);
      expect(forBob.partnerOf('bob'), 'alice');
      expect(forBob.needsMove, isFalse);

      await expectLater(
        service.join(uid: 'carol', journalKey: carol, invite: made.invite),
        refused('invite_gone'),
      );
    });

    test('a sent code lives under the rules\' 24 hours', () async {
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      final MadeInvite made = await service.invite(h, uid: 'alice', sent: true);
      expect(made.expiresAt, now.add(inviteSentFor));
      expect(inviteSentFor, lessThan(const Duration(hours: 24)));
    });

    test('an expired code is refused', () async {
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      final MadeInvite made = await service.invite(h, uid: 'alice');
      now = now.add(inviteShownFor);
      await expectLater(
        service.join(uid: 'bob', journalKey: bob, invite: made.invite),
        refused('invite_expired'),
      );
      expect(remote.households[h.hid]!.members, <String>['alice']);
    });

    test('a household holds two', () async {
      final HouseholdOpen h = await paired();
      final MadeInvite made = await service.invite(h, uid: 'alice');
      await expectLater(
        service.join(uid: 'carol', journalKey: carol, invite: made.invite),
        refused('refused'),
      );
      expect(remote.households[h.hid]!.members, <String>['alice', 'bob']);
    });

    test('someone already in a household is refused', () async {
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      await service.create(uid: 'bob', journalKey: bob);
      final MadeInvite made = await service.invite(h, uid: 'alice');
      await expectLater(
        service.join(uid: 'bob', journalKey: bob, invite: made.invite),
        refused('already_in_household'),
      );
    });

    test('an envelope that the code does not open is refused', () async {
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      final MadeInvite made = await service.invite(h, uid: 'alice');
      final InviteRecord stored = remote.invites[made.invite.inviteId]!;
      remote.invites[made.invite.inviteId] = InviteRecord(
        hid: stored.hid,
        sealedKey: Uint8List.fromList(stored.sealedKey)..[20] ^= 1,
        createdBy: stored.createdBy,
        expiresAt: stored.expiresAt,
      );
      await expectLater(
        service.join(uid: 'bob', journalKey: bob, invite: made.invite),
        refused('wrong_code'),
      );
    });

    test('a key that is not the household\'s is refused, and the joiner '
        'leaves', () async {
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      final HouseholdInvite invite = HouseholdInvite.generate(Random(9));
      await remote.putInvite(
        invite.inviteId,
        hid: h.hid,
        sealedKey: await invite.seal(
          HouseholdKey.generate(Random(10)),
          aes128: _aes128,
          hid: h.hid,
        ),
        createdBy: 'alice',
        expiresAt: now.add(inviteShownFor),
      );
      await expectLater(
        service.join(uid: 'bob', journalKey: bob, invite: invite),
        refused('key_mismatch'),
      );
      expect(remote.households[h.hid]!.members, <String>['alice']);
    });

    test('a members query that has not caught up with the join neither '
        'refuses it nor removes the joiner', () async {
      final _LaggingQuery lagging = _LaggingQuery(now: () => now);
      final HouseholdService s = HouseholdService(
        lagging,
        aes128: _aes128,
        aes256: _aes256,
        now: () => now,
      );
      final HouseholdOpen h = await s.create(uid: 'alice', journalKey: alice);
      final MadeInvite made = await s.invite(h, uid: 'alice');
      lagging.lagging.add('bob');
      expect(
        await s.join(uid: 'bob', journalKey: bob, invite: made.invite),
        h.hid,
      );
      expect(lagging.households[h.hid]!.members, <String>['alice', 'bob']);
    });

    test(
      'a member with a new journal key re-pairs: only its wrap changes',
      () async {
        final HouseholdOpen h = await paired();
        final JournalKey newBob = JournalKey.generate(Random(4));
        expect(
          await stateOf('bob', newBob),
          isA<HouseholdLocked>().having(
            (HouseholdLocked l) => l.why,
            'why',
            'wrap_wont_open',
          ),
        );
        final MadeInvite made = await service.invite(h, uid: 'alice');
        expect(
          await service.join(
            uid: 'bob',
            journalKey: newBob,
            invite: made.invite,
          ),
          h.hid,
        );
        expect(remote.invites, isEmpty);
        expect(remote.households[h.hid]!.members, <String>['alice', 'bob']);
        expect((await openFor('bob', newBob)).key.sameAs(h.key), isTrue);
      },
    );
  });

  group('leave and move', () {
    Future<void> stock(HouseholdOpen h) async {
      await service.changeKitchenItem(
        h,
        'item1',
        (_) => eggs(6),
        createdAt: DateTime(2026, 12, 1),
      );
      await service.changeKitchenItem(
        h,
        'item2',
        (_) => eggs(2).copyWith(name: 'Milk'),
        createdAt: DateTime(2026, 12, 2),
      );
      for (final LoggedMealPlan p in kitchenPlans()) {
        await service.changeMealPlan(h, p.weekStart, (_) => p.plan);
      }
    }

    test('the one who leaves takes their wrap and summary; the other is '
        'asked to move', () async {
      final HouseholdOpen h = await paired();
      remote
        ..seedSummary('${h.hid}/alice')
        ..seedSummary('${h.hid}/bob');
      await service.leave(await openFor('bob', bob), uid: 'bob');
      expect(remote.households[h.hid]!.members, <String>['alice']);
      expect(remote.wraps, isNot(contains('${h.hid}/bob')));
      expect(remote.summaries, <String>{'${h.hid}/alice'});
      expect(await stateOf('bob', bob), const NoHousehold());
      expect((await openFor('alice', alice)).needsMove, isTrue);
    });

    test('a move re-seals everything under a fresh key and deletes the old '
        'household', () async {
      final HouseholdOpen h = await paired();
      await stock(h);
      await service.leave(await openFor('bob', bob), uid: 'bob');
      final HouseholdOpen left = await openFor('alice', alice);

      final String moved = await service.finishMove(
        left,
        uid: 'alice',
        journalKey: alice,
      );
      expect(moved, movedHouseholdId(alice, h.hid));
      expect(remote.households.keys, <String>[moved]);
      final HouseholdOpen after = await openFor('alice', alice);
      expect(after.needsMove, isFalse);
      expect(after.key.sameAs(h.key), isFalse);
      expect(remote.shelf(moved, HouseholdShelf.kitchenItems).keys, <String>[
        'item1',
        'item2',
      ]);
      expect(remote.shelf(moved, HouseholdShelf.mealPlans).keys, <String>[
        '2026-12-07',
        '2026-12-14',
      ]);
      final LoggedKitchenItem? item = await service.changeKitchenItem(
        after,
        'item1',
        (KitchenItem? current) => current,
        createdAt: DateTime(2026),
      );
      expect(item!.entry.amount, 6);
      expect(item.createdAt, DateTime(2026, 12, 1));

      // Bob kept the old key; nothing written from now on opens with it.
      final SealedRecord r = remote.shelf(
        moved,
        HouseholdShelf.kitchenItems,
      )['item1']!;
      final HouseholdOpen withOldKey = HouseholdOpen(
        after.record,
        h.key,
        aes256: _aes256,
      );
      expect(
        await openHouseholdJson(withOldKey, HouseholdShelf.kitchenItems, r),
        isNull,
      );
    });

    test(
      'a move cut short finishes on the next open without duplicates',
      () async {
        final HouseholdOpen h = await paired();
        await stock(h);
        await service.leave(await openFor('bob', bob), uid: 'bob');
        remote.failAfter = 2;
        await expectLater(
          service.finishMove(
            await openFor('alice', alice),
            uid: 'alice',
            journalKey: alice,
          ),
          throwsA(anything),
        );
        expect(remote.households, hasLength(2));
        remote.failAfter = null;

        final HouseholdOpen resumed = await openFor('alice', alice);
        final String moved = movedHouseholdId(alice, h.hid);
        expect(resumed.hid, moved);
        expect(resumed.movingFrom?.hid, h.hid);
        expect(resumed.needsMove, isTrue);
        expect(
          await service.finishMove(resumed, uid: 'alice', journalKey: alice),
          moved,
        );
        expect(remote.households.keys, <String>[moved]);
        expect(remote.shelf(moved, HouseholdShelf.kitchenItems), hasLength(2));
        expect(remote.shelf(moved, HouseholdShelf.mealPlans), hasLength(2));
        expect(
          remote
              .shelf(moved, HouseholdShelf.kitchenItems)
              .values
              .map((SealedRecord r) => r.rev),
          everyElement(1),
        );
      },
    );

    test('"Start again" after an unwanted join leaves the old one to the '
        'other', () async {
      final HouseholdOpen h = await paired();
      await stock(h);
      final String moved = await service.moveToFreshKey(
        h,
        uid: 'alice',
        journalKey: alice,
      );
      expect(remote.households[h.hid]!.members, <String>['bob']);
      expect(remote.households[moved]!.members, <String>['alice']);
      expect(remote.shelf(moved, HouseholdShelf.kitchenItems), hasLength(2));
    });

    test('a new household waiting for its second is not moved', () async {
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      expect(
        await service.finishMove(h, uid: 'alice', journalKey: alice),
        h.hid,
      );
      expect(remote.households.keys, <String>[h.hid]);
    });

    test('the last one out deletes everything', () async {
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      await stock(h);
      remote.seedSummary('${h.hid}/alice');
      await service.leave(h, uid: 'alice');
      expect(remote.households, isEmpty);
      expect(remote.wraps, isEmpty);
      expect(remote.summaries, isEmpty);
      expect(remote.shelf(h.hid, HouseholdShelf.kitchenItems), isEmpty);
    });

    test(
      'a copy into the own account lands at the same ids each time',
      () async {
        final HouseholdOpen h = await paired();
        await stock(h);
        final _Recorded own = _Recorded();
        expect(
          await service.copyToOwnAccount(
            h,
            uid: 'bob',
            kitchen: own,
            plans: own,
          ),
          4,
        );
        final List<String> first = <String>[...own.ids];
        await service.copyToOwnAccount(h, uid: 'bob', kitchen: own, plans: own);
        expect(own.ids.skip(4), first);
        expect(first.toSet(), hasLength(4));
        final KitchenWrite item = own.writes.whereType<KitchenWrite>().first;
        expect(item.creates, isTrue);
        expect(item.entry!.name, 'Eggs');
        expect(item.createdAt, DateTime(2026, 12, 1));
      },
    );
  });

  group('one kitchen, two coaches', () {
    test(
      'a change re-applies on the fresh copy when the other lands first',
      () async {
        final HouseholdOpen h = await paired();
        final HouseholdOpen forBob = await openFor('bob', bob);
        await service.changeKitchenItem(
          h,
          'item1',
          (_) => eggs(6),
          createdAt: DateTime(2026, 12, 1),
        );
        KitchenItem? take(KitchenItem? e) =>
            e?.copyWith(measure: () => (e.amount! - 1, KitchenUnit.item));
        remote.betweenReadAndCommit =
            (String hid, HouseholdShelf s, String id) =>
                service.changeKitchenItem(
                  forBob,
                  id,
                  take,
                  createdAt: DateTime(2026, 12, 1),
                );
        final LoggedKitchenItem? after = await service.changeKitchenItem(
          h,
          'item1',
          take,
          createdAt: DateTime(2026, 12, 1),
        );
        expect(after!.entry.amount, 4);
        expect(
          remote.shelf(h.hid, HouseholdShelf.kitchenItems)['item1']!.rev,
          3,
        );
      },
    );

    test('a write from a stale copy fails the rev rule', () async {
      final HouseholdOpen h = await paired();
      await service.changeKitchenItem(
        h,
        'item1',
        (_) => eggs(6),
        createdAt: DateTime(2026, 12, 1),
      );
      await service.changeKitchenItem(
        h,
        'item1',
        (KitchenItem? e) => eggs(5),
        createdAt: DateTime(2026, 12, 1),
      );
      final SealedRecord stale = SealedRecord(
        id: 'item1',
        rev: 2,
        sealed: Uint8List(40),
        createdAt: DateTime(2026, 12, 1),
      );
      expect(
        () => remote.put(h.hid, HouseholdShelf.kitchenItems, stale),
        throwsA(anything),
      );
    });

    test('an envelope moved to another document does not open', () async {
      final HouseholdOpen h = await paired();
      await service.changeKitchenItem(
        h,
        'item1',
        (_) => eggs(6),
        createdAt: DateTime(2026, 12, 1),
      );
      final SealedRecord r = remote.shelf(
        h.hid,
        HouseholdShelf.kitchenItems,
      )['item1']!;
      final SealedRecord moved = SealedRecord(
        id: 'item2',
        rev: 1,
        sealed: r.sealed,
        createdAt: r.createdAt,
      );
      expect(
        await openHouseholdJson(h, HouseholdShelf.kitchenItems, moved),
        isNull,
      );
      expect(
        sealContext(householdShelfPath('h', HouseholdShelf.mealPlans), 'w'),
        'households/h/mealPlans/w',
      );
    });
  });
}

/// A members query that still answers as it did before [lagging] joined, as
/// a listened Firestore query can straight after a write.
class _LaggingQuery extends FakeHouseholdRemote {
  _LaggingQuery({required super.now});

  final Set<String> lagging = <String>{};

  @override
  Future<List<HouseholdRecord>> householdsOnce(String uid) async =>
      lagging.contains(uid) ? <HouseholdRecord>[] : super.householdsOnce(uid);
}
