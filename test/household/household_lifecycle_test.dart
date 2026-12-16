import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/account/account.dart' show StoredDocument;
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';

import '../kitchen_fixtures.dart';
import 'fake_household_remote.dart';
import 'household_fixtures.dart';

final AesGcm _aes128 = AesGcm.with128bits();
final AesGcm _aes256 = AesGcm.with256bits();

void main() {
  late DateTime now;
  late FakeHouseholdRemote remote;
  late HouseholdService service;
  final JournalKey alice = JournalKey.generate(Random(1));
  final JournalKey bob = JournalKey.generate(Random(2));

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

  Future<HouseholdOpen> openFor(String uid, JournalKey key) async =>
      await service.resolve(
            await remote.householdsOnce(uid),
            uid: uid,
            journalKey: key,
          )
          as HouseholdOpen;

  Future<HouseholdOpen> paired() async {
    final HouseholdOpen h = await service.create(
      uid: 'alice',
      journalKey: alice,
    );
    final MadeInvite made = await service.invite(h, uid: 'alice');
    await service.join(uid: 'bob', journalKey: bob, invite: made.invite);
    return openFor('alice', alice);
  }

  Future<void> stock(HouseholdOpen h) async {
    await service.changeKitchenItem(
      h,
      'eggs',
      (_) => eggs(6),
      createdAt: DateTime(2026, 12, 13, 9),
    );
    final MealPlan plan = kitchenPlans().first.plan;
    await service.changeMealPlan(h, plan.weekStart, (_) => plan);
  }

  Future<Uint8List> summaryOf(HouseholdOpen h, String uid, String name) =>
      h.sealer.sealFile(
        utf8.encode(jsonEncode(<String, Object?>{'name': name})),
        context: householdSummaryContext(h.hid, uid),
      );

  // Bob left; Alice's move to a fresh key stopped after copying one
  // document. Returns the old household's id.
  Future<String> cutShortMove() async {
    final HouseholdOpen h = await paired();
    await stock(h);
    await service.leave(await openFor('bob', bob), uid: 'bob');
    remote.failAfter = 1;
    await expectLater(
      service.finishMove(
        await openFor('alice', alice),
        uid: 'alice',
        journalKey: alice,
      ),
      throwsA(anything),
    );
    remote.failAfter = null;
    expect(remote.households, hasLength(2));
    return h.hid;
  }

  ServiceAccountHouseholds accountFor(JournalKey? key) =>
      ServiceAccountHouseholds(() => service, () => key);

  group('deleting an account leaves its household', () {
    test('one of two leaves: its wrap and summary go, the other stays '
        'with the kitchen', () async {
      final HouseholdOpen h = await paired();
      await stock(h);
      remote
        ..seedSummary('${h.hid}/alice')
        ..seedSummary('${h.hid}/bob');
      int commits = 0;
      final int left = await leaveEveryHousehold(
        remote,
        'bob',
        beforeCommit: () => commits++,
      );
      expect(left, 1);
      expect(commits, 1);
      expect(remote.households[h.hid]!.members, <String>['alice']);
      expect(remote.wraps.containsKey('${h.hid}/bob'), isFalse);
      expect(remote.summaries, <String>{'${h.hid}/alice'});
      expect(remote.shelf(h.hid, HouseholdShelf.kitchenItems), hasLength(1));
      // Alice's phone now moves the household away from the key Bob held.
      expect((await openFor('alice', alice)).needsMove, isTrue);
    });

    test('the last member deletes the household and everything in it, '
        'even on a device that cannot open it', () async {
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      await stock(h);
      await accountFor(null).leaveAll('alice', beforeCommit: () {});
      expect(remote.households, isEmpty);
      expect(remote.shelves.values.expand((s) => s.values), isEmpty);
      expect(remote.wraps, isEmpty);
    });

    test('mid-move it leaves both households', () async {
      await cutShortMove();
      expect(await leaveEveryHousehold(remote, 'alice'), 2);
      expect(remote.households, isEmpty);
    });

    test('an account in no household writes nothing', () async {
      int commits = 0;
      expect(
        await leaveEveryHousehold(
          remote,
          'alice',
          beforeCommit: () => commits++,
        ),
        0,
      );
      expect(commits, 0);
    });
  });

  group('a leave whose answer was lost', () {
    test('and whose resend was refused, is done', () async {
      final HouseholdOpen h = await paired();
      remote.resendLeaves = true;
      await service.leave(await openFor('bob', bob), uid: 'bob');
      expect(remote.households[h.hid]!.members, <String>['alice']);
      await leaveOrDissolve(remote, remote.households[h.hid]!, 'alice');
      expect(remote.households, isEmpty);
    });

    test('is still refused while the account is in the household', () async {
      final HouseholdOpen h = await paired();
      await expectLater(
        leaveOrDissolve(
          remote,
          HouseholdRecord(
            hid: h.hid,
            members: const <String>['bob'],
            createdBy: 'alice',
            createdAt: now,
            keyID: h.record.keyID,
          ),
          'bob',
        ),
        throwsA(
          isA<FirebaseException>().having(
            (FirebaseException e) => e.code,
            'code',
            'permission-denied',
          ),
        ),
      );
      expect(remote.households[h.hid]!.members, <String>['alice', 'bob']);
    });
  });

  group('a backup', () {
    test('carries the member\'s wrap, its own summary and the shelves as '
        'stored', () async {
      final HouseholdOpen h = await paired();
      await stock(h);
      remote
        ..seedSummary('${h.hid}/alice')
        ..seedSummary('${h.hid}/bob');
      remote.seedSummary('${h.hid}/alice', await summaryOf(h, 'alice', 'Al'));
      remote.seedSummary('${h.hid}/bob', await summaryOf(h, 'bob', 'B'));

      final List<HouseholdBackup> backups = await accountFor(
        alice,
      ).stored('alice');
      expect(backups, hasLength(1));
      final HouseholdBackup b = backups.single;
      expect(b.hid, h.hid);
      expect(b.keyID, h.record.keyID);
      expect(b.wrapped, remote.wraps['${h.hid}/alice']);
      expect(b.summary, remote.summaryRecords['${h.hid}/alice']!.sealed);
      expect(b.documentCount, 2);
      final StoredDocument item = b.shelves['kitchenItems']!.single;
      final SealedRecord stored = remote.shelf(
        h.hid,
        HouseholdShelf.kitchenItems,
      )['eggs']!;
      expect(item.id, 'eggs');
      expect((item.data[sealedField] as Blob).bytes, stored.sealed);
      expect(item.data['rev'], stored.rev);
      expect(item.data['createdAt'], isA<Timestamp>());
    });

    test('mid-move carries both, the fresh one first', () async {
      final String old = await cutShortMove();
      final List<HouseholdBackup> backups = await accountFor(
        alice,
      ).stored('alice');
      expect(backups.map((HouseholdBackup b) => b.hid), <String>[
        movedHouseholdId(alice, old),
        old,
      ]);
      expect(backups.first.documentCount, 1);
      expect(backups.last.documentCount, 2);
    });

    test('carries nothing for a household this device cannot open', () async {
      await paired();
      expect(await accountFor(null).stored('alice'), isEmpty);
      expect(await accountFor(bob).stored('alice'), isEmpty);
    });
  });

  group('an export', () {
    test(
      'opens the kitchen and plans and only this member\'s summary',
      () async {
        final HouseholdOpen h = await paired();
        await stock(h);
        remote
          ..seedSummary('${h.hid}/alice')
          ..seedSummary('${h.hid}/bob');
        remote.seedSummary('${h.hid}/alice', await summaryOf(h, 'alice', 'Al'));
        remote.seedSummary('${h.hid}/bob', await summaryOf(h, 'bob', 'B'));

        final HouseholdExport? e = await accountFor(alice).opened('alice');
        expect(e!.kitchen.single.name, 'Eggs');
        expect(e.kitchen.single.entry.amount, 6);
        expect(e.plans.single.weekStart, kitchenPlans().first.weekStart);
        expect(e.summary, <String, Object?>{'name': 'Al'});

        final HouseholdExport? theirs = await accountFor(bob).opened('bob');
        expect(theirs!.summary, <String, Object?>{'name': 'B'});
      },
    );

    test('mid-move shows each document once', () async {
      await cutShortMove();
      final HouseholdExport? e = await accountFor(alice).opened('alice');
      expect(e!.kitchen, hasLength(1));
      expect(e.plans, hasLength(1));
    });

    test('a summary that will not open is left out', () async {
      final HouseholdOpen h = await paired();
      remote.seedSummary('${h.hid}/alice');
      // Sealed for Bob's path: it does not open at Alice's.
      remote.seedSummary('${h.hid}/alice', await summaryOf(h, 'bob', 'B'));
      expect((await accountFor(alice).opened('alice'))!.summary, isNull);
    });

    test('is null with no household, or one that will not open', () async {
      expect(await accountFor(alice).opened('alice'), isNull);
      await paired();
      expect(await accountFor(null).opened('alice'), isNull);
    });
  });
}
