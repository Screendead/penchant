import 'dart:async';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/household/household_bring_in.dart';
import 'package:tracker/household/household_copy.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/qr_scanner.dart';
import 'package:tracker/household/ui/household_page.dart';
import 'package:tracker/household/ui/invite_page.dart';
import 'package:tracker/household/ui/join_page.dart';
import 'package:tracker/household/ui/share_page.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/writes/tracker_writes.dart';

import '../fake_writes.dart';
import '../fakes.dart';
import 'fake_household_remote.dart';
import 'household_fixtures.dart';

final AesGcm _aes128 = AesGcm.with128bits();
final AesGcm _aes256 = AesGcm.with256bits();
final JournalKey _alice = JournalKey.generate(Random(1));
final JournalKey _bob = JournalKey.generate(Random(2));

class _Scanner implements QrScanner {
  _Scanner(this.answer);

  QrScan answer;
  int scans = 0;

  @override
  bool get available => true;

  @override
  Future<QrScan> scan() async {
    scans++;
    return answer;
  }
}

/// An own account with nothing in it yet.
class _NoOwn implements PersonalShelves {
  @override
  Future<List<LoggedDependent>> children(String uid) async =>
      const <LoggedDependent>[];

  @override
  Future<List<LoggedKitchenItem>> kitchen(String uid) async =>
      const <LoggedKitchenItem>[];

  @override
  Future<List<Food>> batches(String uid) async => const <Food>[];
}

class _BringIn implements KitchenBringIn {
  int brought = 0;

  @override
  Future<BringInPreview> preview(
    HouseholdOpen h, {
    required String uid,
  }) async => const BringInPreview(mine: 23, inHousehold: 31, alreadyThere: 9);

  @override
  Future<int> bringIn(HouseholdOpen h, {required String uid}) async {
    brought++;
    return 23;
  }
}

/// A personal store that records the leaver's copy, or refuses it.
class _OwnStores implements KitchenStore, MealPlanStore, DependentStore {
  _OwnStores({this.fails = false});

  final bool fails;
  final List<String> ids = <String>[];

  @override
  Stream<Never> watch(String uid, [DateTime? since]) => const Stream.empty();

  @override
  String newId() => 'own';

  @override
  Future<SentWrite> writeTicks(String planId, ShoppingTicks ticks) =>
      throw UnimplementedError();

  @override
  Future<SentWrite> write(String uid, Object change) async {
    if (fails) throw StateError('offline');
    final String id = switch (change) {
      KitchenWrite(:final String id) => id,
      MealPlanWrite(:final String id) => id,
      DependentWrite(:final String id) => id,
      _ => throw ArgumentError(change),
    };
    ids.add(id);
    return SentWrite(
      Future<void>.value(),
      collection: 'kitchenItems',
      id: id,
      op: WriteOp.create,
    );
  }
}

TrainingProfile _profile() => TrainingProfile(
  weekSetAt: DateTime(2026, 12, 1),
  startedOn: DateTime(2026, 12, 1),
  birthYear: 1990,
);

void main() {
  late DateTime now;
  late FakeHouseholdRemote remote;
  late HouseholdService service;
  late FakeTrackerWrites writes;

  setUp(() {
    now = DateTime(2026, 12, 13, 10);
    remote = FakeHouseholdRemote(now: () => now);
    service = HouseholdService(
      remote,
      aes128: _aes128,
      aes256: _aes256,
      now: () => now,
    );
    writes = FakeTrackerWrites();
  });

  Future<void> pumpPage(
    WidgetTester tester, {
    String uid = 'alice',
    JournalKey? key,
    bool noKey = false,
    QrScanner? scanner,
    ShareCode? share,
    List<Override> extra = const <Override>[],
    TrainingProfile? profile,
  }) async {
    tester.view.physicalSize = const Size(390, 844) * 3;
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          userProvider.overrideWith((ref) => Stream.value(FakeUser(uid))),
          householdServiceProvider.overrideWithValue(service),
          householdJournalKeyProvider.overrideWithValue(
            noKey ? null : key ?? (uid == 'alice' ? _alice : _bob),
          ),
          qrScannerProvider.overrideWithValue(
            scanner ?? _Scanner(const QrScan(QrScanStatus.typeInstead)),
          ),
          trainingProfileProvider.overrideWithValue(
            AsyncData<TrainingProfile?>(profile ?? _profile()),
          ),
          trackerWritesProvider.overrideWithValue(writes),
          memoryJournal(),
          shareCodeProvider.overrideWithValue(
            share ?? (String t, Rect? o) async {},
          ),
          ...extra,
        ],
        child: MaterialApp(
          initialRoute: HouseholdPage.route,
          onGenerateRoute: (RouteSettings s) => MaterialPageRoute<void>(
            settings: s,
            builder: (_) => s.name == HouseholdPage.route
                ? const HouseholdPage()
                : const Scaffold(body: Text('settings')),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  // Settles crypto, listeners and page transitions without waiting out the
  // countdown's periodic timer.
  Future<void> settle(WidgetTester tester) async {
    for (int i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<HouseholdOpen> aliceHousehold() =>
      service.create(uid: 'alice', journalKey: _alice);

  testWidgets('no household: the intro, Start and Join', (tester) async {
    await pumpPage(tester);
    expect(find.text(HouseholdCopy.intro), findsOneWidget);
    expect(find.text(HouseholdCopy.start), findsOneWidget);
    expect(find.text(HouseholdCopy.join), findsOneWidget);
  });

  testWidgets('without a journal key nothing can start', (tester) async {
    await tester.pumpWidget(const SizedBox());
    await pumpPage(tester, noKey: true);
    expect(find.text(HouseholdCopy.needsKey), findsOneWidget);
    final FilledButton start = tester.widget(
      find.byKey(HouseholdPage.startButton),
    );
    expect(start.onPressed, isNull);
  });

  testWidgets(
    'start: a code is shown with its countdown, the other phone joins, '
    'Joined, then What you share saves the switches',
    (tester) async {
      await withClock(Clock(() => now), () async {
        await pumpPage(tester);
        await tester.tap(find.byKey(HouseholdPage.startButton));
        await settle(tester);

        expect(remote.households, hasLength(1));
        expect(remote.invites, hasLength(1));
        expect(find.byKey(InvitePage.codeText), findsOneWidget);
        expect(find.text('Works for 15:00'), findsOneWidget);
        expect(find.text(HouseholdCopy.waiting), findsOneWidget);

        now = now.add(const Duration(seconds: 61));
        await tester.pump(const Duration(seconds: 1));
        expect(find.text('Works for 13:59'), findsOneWidget);

        // The code as shown on screen is what the other phone types.
        final String shown =
            (tester.widget(find.byKey(InvitePage.codeText)) as SelectableText)
                .data!;
        final HouseholdInvite invite = HouseholdInvite.parse(shown)!;
        await tester.runAsync(
          () => service.join(uid: 'bob', journalKey: _bob, invite: invite),
        );
        await settle(tester);
        expect(find.text(HouseholdCopy.joined), findsOneWidget);

        await tester.tap(find.text(HouseholdCopy.next));
        await settle(tester);
        expect(find.text(HouseholdCopy.shareTitle), findsOneWidget);
        for (final HouseholdShare part in HouseholdShare.values) {
          expect(
            tester.widget<Switch>(find.byKey(SharePage.switchKey(part))).value,
            isTrue,
          );
        }
        await tester.enterText(find.byKey(SharePage.nameField), '  Sam ');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pump();
        await tester.ensureVisible(
          find.byKey(SharePage.switchKey(HouseholdShare.targets)),
        );
        await tester.pump();
        await tester.tap(
          find.byKey(SharePage.switchKey(HouseholdShare.targets)),
        );
        await tester.pump();
        await tester.scrollUntilVisible(
          find.byKey(SharePage.doneButton),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pump();
        await tester.tap(find.byKey(SharePage.doneButton));
        await settle(tester);

        final TrainingProfile saved = writes.trainingProfile!;
        expect(saved.householdShares, <HouseholdShare>[
          HouseholdShare.diet,
          HouseholdShare.cooking,
        ]);
        expect(saved.householdShareSeen, householdShareWords);
        expect(saved.householdName, 'Sam');
        expect(saved.sharesWithHousehold(HouseholdShare.targets), isFalse);
        expect(saved.sharesWithHousehold(HouseholdShare.diet), isTrue);
        // Back on the household page, now with two members.
        expect(find.text(HouseholdCopy.otherMember), findsOneWidget);
      });
    },
  );

  testWidgets('a shown code expires, and leaving the page withdraws it', (
    tester,
  ) async {
    await withClock(Clock(() => now), () async {
      final HouseholdOpen h =
          await tester.runAsync(aliceHousehold) as HouseholdOpen;
      await pumpPage(tester);
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(builder: (_) => InvitePage(household: h)),
            ),
      );
      await settle(tester);
      expect(remote.invites, hasLength(1));

      now = now.add(inviteShownFor);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(HouseholdCopy.expired), findsOneWidget);

      await tester.tap(find.text(HouseholdCopy.newCode));
      await settle(tester);
      expect(find.text('Works for 15:00'), findsOneWidget);

      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await settle(tester);
      expect(remote.invites, isEmpty);
    });
  });

  testWidgets('Send code instead shares a day-long code and withdraws the '
      'shown one', (tester) async {
    await withClock(Clock(() => now), () async {
      final HouseholdOpen h =
          await tester.runAsync(aliceHousehold) as HouseholdOpen;
      final List<String> shared = <String>[];
      await pumpPage(tester, share: (String t, Rect? o) async => shared.add(t));
      unawaited(
        tester
            .state<NavigatorState>(find.byType(Navigator))
            .push(
              MaterialPageRoute<void>(builder: (_) => InvitePage(household: h)),
            ),
      );
      await settle(tester);
      await tester.tap(find.byKey(InvitePage.sendButton));
      await settle(tester);

      expect(shared, hasLength(1));
      expect(remote.invites, hasLength(1));
      final InviteRecord sent = remote.invites.values.single;
      expect(sent.expiresAt, now.add(inviteSentFor));
      expect(find.text(HouseholdCopy.sentNote), findsOneWidget);
      final String code = RegExp(
        r'[0-9A-Z]{4}(-[0-9A-Z]{4}){7}',
      ).firstMatch(shared.single)!.group(0)!;
      expect(HouseholdInvite.parse(code)!.inviteId, remote.invites.keys.single);

      // The sent code outlives the page.
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await settle(tester);
      expect(remote.invites, hasLength(1));
    });
  });

  group('joining', () {
    late HouseholdOpen h;
    late MadeInvite made;

    Future<void> invited(WidgetTester tester) async {
      await tester.runAsync(() async {
        h = await aliceHousehold();
        made = await service.invite(h, uid: 'alice');
      });
    }

    testWidgets('a typed code with a typo says where; the right one joins, '
        'brings the kitchen in, then What you share', (tester) async {
      await invited(tester);
      final _BringIn bringIn = _BringIn();
      await pumpPage(
        tester,
        uid: 'bob',
        extra: <Override>[kitchenBringInProvider.overrideWithValue(bringIn)],
      );
      await tester.tap(find.byKey(HouseholdPage.joinButton));
      await settle(tester);
      expect(find.byKey(JoinPage.codeField), findsOneWidget);

      final String code = made.invite.text;
      final String typo =
          code.substring(0, 5) +
          (code[5] == 'A' ? 'B' : 'A') +
          code.substring(6);
      await tester.enterText(find.byKey(JoinPage.codeField), typo);
      await tester.tap(find.text(HouseholdCopy.continueLabel));
      await tester.pump();
      expect(find.textContaining('looks wrong'), findsOneWidget);

      await tester.enterText(
        find.byKey(JoinPage.codeField),
        code.toLowerCase(),
      );
      await tester.tap(find.text(HouseholdCopy.continueLabel));
      await settle(tester);
      expect(find.text(HouseholdCopy.confirmTitle), findsOneWidget);

      await tester.runAsync(() async {
        await tester.tap(find.byKey(JoinConfirmPage.joinButton));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await settle(tester);
      expect(remote.households[h.hid]!.members, <String>['alice', 'bob']);
      expect(remote.invites, isEmpty);

      expect(find.text(HouseholdCopy.bringMerge(31, 23, 9)), findsOneWidget);
      await tester.tap(find.text(HouseholdCopy.bringThem));
      await settle(tester);
      expect(bringIn.brought, 1);
      expect(find.text(HouseholdCopy.shareTitle), findsOneWidget);
    });

    testWidgets('a scanned code goes straight to Join this household?', (
      tester,
    ) async {
      await invited(tester);
      final _Scanner scanner = _Scanner(
        QrScan(QrScanStatus.scanned, text: made.invite.qrPayload),
      );
      await pumpPage(tester, uid: 'bob', scanner: scanner);
      await tester.tap(find.byKey(HouseholdPage.joinButton));
      await settle(tester);
      expect(scanner.scans, 1);
      expect(find.text(HouseholdCopy.confirmTitle), findsOneWidget);
    });

    testWidgets('a refused camera says so and leaves the code to type', (
      tester,
    ) async {
      await invited(tester);
      await pumpPage(
        tester,
        uid: 'bob',
        scanner: _Scanner(const QrScan(QrScanStatus.denied)),
      );
      await tester.tap(find.byKey(HouseholdPage.joinButton));
      await settle(tester);
      expect(find.text(HouseholdCopy.cameraDenied), findsOneWidget);
      expect(find.byKey(JoinPage.codeField), findsOneWidget);
    });

    testWidgets('a spent code is refused in words, and Join gives way to '
        'another code', (tester) async {
      await invited(tester);
      await tester.runAsync(() => service.cancelInvite(made));
      await pumpPage(
        tester,
        uid: 'bob',
        scanner: _Scanner(QrScan(QrScanStatus.scanned, text: made.invite.text)),
      );
      await tester.tap(find.byKey(HouseholdPage.joinButton));
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.byKey(JoinConfirmPage.joinButton));
        await Future<void>.delayed(const Duration(milliseconds: 50));
      });
      await settle(tester);
      expect(find.text(HouseholdCopy.refused('invite_gone')), findsOneWidget);
      expect(find.byKey(JoinConfirmPage.joinButton), findsNothing);
      await tester.tap(find.byKey(JoinConfirmPage.anotherCodeButton));
      await settle(tester);
      expect(find.byKey(JoinPage.codeField), findsOneWidget);
    });
  });

  group('in a household', () {
    Future<HouseholdOpen> paired(WidgetTester tester) async =>
        await tester.runAsync(() async {
              final HouseholdOpen h = await aliceHousehold();
              final MadeInvite m = await service.invite(h, uid: 'alice');
              await service.join(
                uid: 'bob',
                journalKey: _bob,
                invite: m.invite,
              );
              await service.changeKitchenItem(
                h,
                'k1',
                (_) => eggs(6),
                createdAt: now,
              );
              return h;
            })
            as HouseholdOpen;

    testWidgets('members, switches, pair again and leave are listed', (
      tester,
    ) async {
      await paired(tester);
      await pumpPage(tester);
      await settle(tester);
      expect(find.text(HouseholdCopy.you), findsOneWidget);
      expect(find.text(HouseholdCopy.otherMember), findsOneWidget);
      expect(find.text(HouseholdCopy.shareLabel), findsOneWidget);
      expect(find.text(HouseholdCopy.pairAgain), findsOneWidget);
      expect(find.text(HouseholdCopy.leave), findsOneWidget);
    });

    testWidgets('words not yet agreed show on the row, and Share these '
        'agrees from Settings', (tester) async {
      await paired(tester);
      await pumpPage(tester);
      await settle(tester);
      expect(find.text(HouseholdCopy.shareNotAgreed), findsOneWidget);
      await tester.tap(find.text(HouseholdCopy.shareLabel));
      await settle(tester);
      await tester.scrollUntilVisible(
        find.byKey(SharePage.agreeButton),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(SharePage.agreeButton));
      await settle(tester);
      expect(writes.trainingProfile!.householdShareSeen, householdShareWords);
      expect(writes.trainingProfile!.householdShares, HouseholdShare.values);
    });

    testWidgets('leave keeps a copy by default, then leaves', (tester) async {
      final HouseholdOpen h = await paired(tester);
      final _OwnStores own = _OwnStores();
      await pumpPage(
        tester,
        extra: <Override>[
          personalKitchenStoreProvider.overrideWithValue(own),
          personalMealPlanStoreProvider.overrideWithValue(own),
          personalDependentStoreProvider.overrideWithValue(own),
          personalShelvesProvider.overrideWithValue(_NoOwn()),
        ],
      );
      await settle(tester);
      await tester.tap(find.text(HouseholdCopy.leave));
      await settle(tester);
      final Checkbox box = tester.widget(
        find.descendant(
          of: find.byKey(LeaveHouseholdDialog.keepBox),
          matching: find.byType(Checkbox),
        ),
      );
      expect(box.value, isTrue);
      await tester.runAsync(() async {
        await tester.tap(find.text(HouseholdCopy.leave).last);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await settle(tester);

      expect(own.ids, <String>[copiedHouseholdDocId('kitchenItems', 'k1')]);
      expect(remote.households[h.hid]!.members, <String>['bob']);
      expect(find.text(HouseholdCopy.start), findsOneWidget);
    });

    testWidgets('a failed copy keeps the person in the household', (
      tester,
    ) async {
      final HouseholdOpen h = await paired(tester);
      final _OwnStores own = _OwnStores(fails: true);
      await pumpPage(
        tester,
        extra: <Override>[
          personalKitchenStoreProvider.overrideWithValue(own),
          personalMealPlanStoreProvider.overrideWithValue(own),
          personalDependentStoreProvider.overrideWithValue(own),
          personalShelvesProvider.overrideWithValue(_NoOwn()),
        ],
      );
      await settle(tester);
      await tester.tap(find.text(HouseholdCopy.leave));
      await settle(tester);
      await tester.runAsync(() async {
        await tester.tap(find.text(HouseholdCopy.leave).last);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await settle(tester);
      expect(find.text(HouseholdCopy.copyFailed), findsOneWidget);
      expect(remote.households[h.hid]!.members, <String>['alice', 'bob']);
    });

    testWidgets('a device with a new journal key is offered pairing again', (
      tester,
    ) async {
      await paired(tester);
      await pumpPage(tester, key: JournalKey.generate(Random(9)));
      await settle(tester);
      expect(
        find.text(HouseholdCopy.lockedWhy('wrap_wont_open')),
        findsOneWidget,
      );
      expect(find.text(HouseholdCopy.pairThisAgain), findsOneWidget);
    });

    testWidgets('the one left after a leave moves to a fresh key', (
      tester,
    ) async {
      final HouseholdOpen h = await paired(tester);
      await tester.runAsync(() => service.leave(h, uid: 'bob'));
      await pumpPage(tester);
      for (int i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await settle(tester);
      }
      expect(remote.households.containsKey(h.hid), isFalse);
      expect(remote.households.keys.single, movedHouseholdId(_alice, h.hid));
      expect(find.text(HouseholdCopy.waitingForSecond), findsOneWidget);
    });
  });

  test('the switches round-trip through the sealed profile', () {
    final TrainingProfile off = _profile().copyWith(
      householdShares: <HouseholdShare>[HouseholdShare.cooking],
      householdShareSeen: householdShareWords,
      householdName: () => 'Sam',
    );
    final Map<String, Object?> content = trainingProfileContent(off);
    expect(content[householdShareOffField], <String>['diet', 'targets']);
    final TrainingProfile read = readTrainingProfile(content)!;
    expect(read.householdShares, <HouseholdShare>[HouseholdShare.cooking]);
    expect(read.householdShareSeen, householdShareWords);
    expect(read.householdName, 'Sam');
    expect(read.copyWith(householdName: () => null).householdName, isNull);

    // A profile from before the household: all on, nothing agreed yet.
    final Map<String, Object?> old = trainingProfileContent(_profile());
    expect(old.containsKey(householdShareOffField), isFalse);
    final TrainingProfile fresh = readTrainingProfile(old)!;
    expect(fresh.householdShares, HouseholdShare.values);
    expect(fresh.sharesWithHousehold(HouseholdShare.diet), isFalse);
  });
}
