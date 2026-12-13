import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:firebase_auth/firebase_auth.dart' show User;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/household/household_food.dart';
import 'package:tracker/household/household_food_providers.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/food_budget_provider.dart';
import 'package:tracker/train/model.dart';

import '../fakes.dart';
import 'fake_household_remote.dart';

final AesGcm _aes128 = AesGcm.with128bits();
final AesGcm _aes256 = AesGcm.with256bits();

const FoodBudget _eighty = FoodBudget(amount: 80, currency: 'GBP');
const FoodBudget _sixty = FoodBudget(amount: 60, currency: 'GBP');

void main() {
  group('seeding', () {
    test("the creator's set values win; a joiner fills only what is unset", () {
      final HouseholdFood joiner = seedHouseholdFood(
        null,
        uid: 'bob',
        createdBy: 'alice',
        buying: BuyingLevel.free,
        budget: _sixty,
      )!;
      expect(joiner.buying, BuyingLevel.free);
      expect(joiner.budget, _sixty);
      final HouseholdFood both = seedHouseholdFood(
        joiner,
        uid: 'alice',
        createdBy: 'alice',
        buying: BuyingLevel.kitchen,
        budget: null,
      )!;
      expect(both.buying, BuyingLevel.kitchen);
      expect(both.budget, _sixty, reason: "the creator's is unset");
      expect(both.seeded, <String>{'alice', 'bob'});

      final HouseholdFood creatorFirst = seedHouseholdFood(
        null,
        uid: 'alice',
        createdBy: 'alice',
        buying: null,
        budget: _eighty,
      )!;
      final HouseholdFood then = seedHouseholdFood(
        creatorFirst,
        uid: 'bob',
        createdBy: 'alice',
        buying: BuyingLevel.few,
        budget: _sixty,
      )!;
      expect(then.buying, BuyingLevel.few);
      expect(then.budget, _eighty);
    });

    test('a member seeds once, and no seed replaces an edit', () {
      final HouseholdFood edited = const HouseholdFood(
        seeded: <String>{'bob'},
      ).withBudget(null);
      expect(
        seedHouseholdFood(
          edited,
          uid: 'bob',
          createdBy: 'alice',
          buying: BuyingLevel.few,
          budget: _sixty,
        ),
        isNull,
      );
      final HouseholdFood creator = seedHouseholdFood(
        edited,
        uid: 'alice',
        createdBy: 'alice',
        buying: BuyingLevel.few,
        budget: _eighty,
      )!;
      expect(creator.budget, isNull, reason: 'removed by a member');
      expect(creator.buying, BuyingLevel.few);
    });

    test('reads back what it wrote, and nothing it does not know', () {
      final HouseholdFood food = const HouseholdFood(
        buying: BuyingLevel.kitchen,
        budget: _eighty,
        seeded: <String>{'alice'},
      ).withBuying(BuyingLevel.few);
      final HouseholdFood back = HouseholdFood.fromJson(food.toJson())!;
      expect(back.buying, BuyingLevel.few);
      expect(back.budget, _eighty);
      expect(back.seeded, <String>{'alice'});
      expect(back.edited, <String>{'buying'});
      expect(
        HouseholdFood.fromJson(<String, Object?>{
          'buying': 'everything',
          'edited': <String>['name'],
        })!.edited,
        isEmpty,
      );
    });
  });

  group('in a household', () {
    late FakeHouseholdRemote remote;
    late HouseholdService service;
    final JournalKey alice = JournalKey.generate(Random(1));
    final JournalKey bob = JournalKey.generate(Random(2));

    setUp(() async {
      remote = FakeHouseholdRemote();
      service = HouseholdService(remote, aes128: _aes128, aes256: _aes256);
      final HouseholdOpen h = await service.create(
        uid: 'alice',
        journalKey: alice,
      );
      final MadeInvite made = await service.invite(h, uid: 'alice');
      await service.join(uid: 'bob', journalKey: bob, invite: made.invite);
    });

    ProviderContainer phone(String uid, JournalKey key, TrainingProfile p) {
      final ProviderContainer c = ProviderContainer(
        overrides: [
          userProvider.overrideWith(
            (ref) => Stream<User?>.value(FakeUser(uid)),
          ),
          householdRemoteProvider.overrideWithValue(remote),
          householdServiceProvider.overrideWithValue(service),
          householdJournalKeyProvider.overrideWithValue(key),
          trainingProfileProvider.overrideWithValue(AsyncValue.data(p)),
        ],
      );
      addTearDown(c.dispose);
      c
        ..listen(householdFoodSeederProvider, (_, _) {})
        ..listen(foodSettingsProvider, (_, _) {});
      return c;
    }

    Future<void> until(bool Function() done) async {
      for (int i = 0; i < 400 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    }

    test("the joiner's phone first: the household ends with the creator's "
        "values where set, and the budget and buying both coaches plan to "
        'are the same', () async {
      final ProviderContainer b = phone(
        'bob',
        bob,
        _profile(buying: BuyingLevel.free, foodBudget: _sixty),
      );
      await until(
        () => remote.shelf(_hid(remote), HouseholdShelf.settings).isNotEmpty,
      );
      final ProviderContainer a = phone(
        'alice',
        alice,
        _profile(buying: BuyingLevel.kitchen),
      );
      await until(
        () =>
            a.read(foodSettingsProvider)?.buying == BuyingLevel.kitchen &&
            b.read(foodSettingsProvider)?.buying == BuyingLevel.kitchen,
      );
      for (final ProviderContainer c in <ProviderContainer>[a, b]) {
        final FoodSettings food = c.read(foodSettingsProvider)!;
        expect(food.buying, BuyingLevel.kitchen);
        expect(food.budget, _sixty);
        expect(food.household, isNotNull);
      }
      expect(
        remote
            .shelf(_hid(remote), HouseholdShelf.settings)[householdFoodDoc]!
            .rev,
        2,
      );
    });

    test("an edit from one phone is the other's, rev-checked", () async {
      final ProviderContainer a = phone(
        'alice',
        alice,
        _profile(foodBudget: _eighty),
      );
      final ProviderContainer b = phone('bob', bob, _profile());
      await until(() => b.read(foodSettingsProvider)?.budget == _eighty);
      final HouseholdOpen h = a.read(foodSettingsProvider)!.household!;
      remote.betweenReadAndCommit = (String hid, _, _) async {
        await changeHouseholdFood(
          service,
          h,
          (HouseholdFood? f) => f!.withBuying(BuyingLevel.few),
        );
      };
      await changeHouseholdFood(
        service,
        h,
        (HouseholdFood? f) => f!.withBudget(_sixty),
      );
      await until(() => b.read(foodSettingsProvider)?.budget == _sixty);
      final FoodSettings seen = b.read(foodSettingsProvider)!;
      expect(seen.budget, _sixty);
      expect(seen.buying, BuyingLevel.few, reason: 're-applied, not lost');
    });

    test('a member who leaves takes the household values with them no '
        'further; their own settings return', () async {
      final ProviderContainer b = phone(
        'bob',
        bob,
        _profile(foodBudget: _sixty),
      );
      final ProviderContainer a = phone(
        'alice',
        alice,
        _profile(foodBudget: _eighty),
      );
      await until(() => b.read(foodSettingsProvider)?.budget == _eighty);
      await service.leave(
        await service.resolve(
              await remote.householdsOnce('bob'),
              uid: 'bob',
              journalKey: bob,
            )
            as HouseholdOpen,
        uid: 'bob',
      );
      await until(() => b.read(foodSettingsProvider)?.household == null);
      expect(b.read(foodSettingsProvider)!.budget, _sixty);
      expect(a.read(foodSettingsProvider)!.budget, _eighty);
    });
  });
}

String _hid(FakeHouseholdRemote remote) => remote.households.keys.single;

TrainingProfile _profile({BuyingLevel? buying, FoodBudget? foodBudget}) =>
    TrainingProfile(
      weekSetAt: DateTime(2026, 12),
      startedOn: DateTime(2026, 12),
      birthYear: 1990,
      buying: buying,
      foodBudget: foodBudget,
    );
