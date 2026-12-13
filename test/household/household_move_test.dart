import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_move.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/user_provider.dart';

import '../fakes.dart';
import 'household_fixtures.dart';
import 'fake_household_remote.dart';

final AesGcm _aes128 = AesGcm.with128bits();
final AesGcm _aes256 = AesGcm.with256bits();

void main() {
  late FakeHouseholdRemote remote;
  late HouseholdService service;
  final JournalKey alice = JournalKey.generate(Random(1));
  final JournalKey bob = JournalKey.generate(Random(2));

  setUp(() {
    remote = FakeHouseholdRemote();
    service = HouseholdService(remote, aes128: _aes128, aes256: _aes256);
  });

  Future<HouseholdOpen> openFor(String uid, JournalKey key) async =>
      await service.resolve(
            await remote.householdsOnce(uid),
            uid: uid,
            journalKey: key,
          )
          as HouseholdOpen;

  /// Alice and Bob paired, then Bob gone: Alice's household needs a move.
  Future<String> leftAlone() async {
    final HouseholdOpen h = await service.create(
      uid: 'alice',
      journalKey: alice,
    );
    final MadeInvite made = await service.invite(h, uid: 'alice');
    await service.join(uid: 'bob', journalKey: bob, invite: made.invite);
    await service.changeKitchenItem(
      h,
      'item1',
      (_) => eggs(6),
      createdAt: DateTime(2026, 12, 1),
    );
    await service.leave(await openFor('bob', bob), uid: 'bob');
    expect((await openFor('alice', alice)).needsMove, isTrue);
    return h.hid;
  }

  /// One of Alice's devices: its own service over the same store.
  ProviderContainer device() {
    final ProviderContainer c = ProviderContainer(
      overrides: [
        userProvider.overrideWith(
          (ref) => Stream<User?>.value(FakeUser('alice')),
        ),
        householdRemoteProvider.overrideWithValue(remote),
        householdServiceProvider.overrideWithValue(
          HouseholdService(remote, aes128: _aes128, aes256: _aes256),
        ),
        householdJournalKeyProvider.overrideWithValue(alice),
      ],
    );
    addTearDown(c.dispose);
    c.listen(householdMoveProvider, (_, _) {});
    return c;
  }

  Future<void> until(bool Function() done) async {
    for (int i = 0; i < 400 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  test('the app moves a household left with one member without Settings '
      'being opened', () async {
    final String old = await leftAlone();
    final ProviderContainer c = device();
    final String moved = movedHouseholdId(alice, old);
    await until(
      () =>
          remote.households.keys.join() == moved &&
          c.read(householdMoveProvider) == HouseholdMovePhase.idle,
    );
    expect(remote.households.keys, <String>[moved]);
    expect((await openFor('alice', alice)).needsMove, isFalse);
    expect(c.read(householdMoveProvider), HouseholdMovePhase.idle);
  });

  test('a move that fails offline waits for a retry, then finishes', () async {
    final String old = await leftAlone();
    remote.failAfter = 0;
    final ProviderContainer c = device();
    await until(
      () => c.read(householdMoveProvider) == HouseholdMovePhase.failed,
    );
    expect(c.read(householdMoveProvider), HouseholdMovePhase.failed);
    final int attempts = remote.transactionAttempts;
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(remote.transactionAttempts, attempts, reason: 'tried once only');

    remote.failAfter = null;
    c.read(householdMoveProvider.notifier).retry();
    final String moved = movedHouseholdId(alice, old);
    await until(() => remote.households.keys.join() == moved);
    expect(remote.households.keys, <String>[moved]);
  });

  test('two devices of the remaining member moving at once end in one '
      'household, neither reporting a failure', () async {
    final String old = await leftAlone();
    final ProviderContainer phone = device();
    final ProviderContainer mac = device();
    final String moved = movedHouseholdId(alice, old);
    await until(
      () =>
          remote.households.keys.join() == moved &&
          phone.read(householdMoveProvider) == HouseholdMovePhase.idle &&
          mac.read(householdMoveProvider) == HouseholdMovePhase.idle,
    );
    expect(remote.households.keys, <String>[moved]);
    expect(remote.shelf(moved, HouseholdShelf.kitchenItems), hasLength(1));
    expect(phone.read(householdMoveProvider), HouseholdMovePhase.idle);
    expect(mac.read(householdMoveProvider), HouseholdMovePhase.idle);
  });
}
