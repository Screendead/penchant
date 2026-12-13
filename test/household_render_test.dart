// Renders Settings > Household and each pairing page to PNGs on invented
// data, 390x844 in light and dark, and at full height where they scroll.
// Skipped unless a directory is given:
//   flutter test test/household_render_test.dart --dart-define=RENDER_DIR=<dir>
// The native camera (ios/Runner/HouseholdScanChannel.swift) does not render
// here; the join page is shown as it is after "Type the code instead".
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/household/household_bring_in.dart';
import 'package:tracker/household/household_copy.dart';
import 'package:tracker/household/household_providers.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/qr_scanner.dart';
import 'package:tracker/household/ui/bring_in_page.dart';
import 'package:tracker/household/ui/household_page.dart';
import 'package:tracker/household/ui/invite_page.dart';
import 'package:tracker/household/ui/join_page.dart';
import 'package:tracker/household/ui/share_page.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/writes/queued_write_journal.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'household/fake_household_remote.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 13, 18, 30);
final JournalKey _alice = JournalKey.generate(Random(1));
final JournalKey _bob = JournalKey.generate(Random(2));

class _TypeInstead implements QrScanner {
  @override
  bool get available => true;

  @override
  Future<QrScan> scan() async => const QrScan(QrScanStatus.typeInstead);
}

class _BringIn implements KitchenBringIn {
  @override
  Future<BringInPreview> preview(
    HouseholdOpen h, {
    required String uid,
  }) async => const BringInPreview(mine: 23, inHousehold: 31, alreadyThere: 9);

  @override
  Future<int> bringIn(HouseholdOpen h, {required String uid}) async => 23;
}

class _World {
  _World() {
    remote = FakeHouseholdRemote(now: () => _now);
    service = HouseholdService(
      remote,
      aes128: AesGcm.with128bits(),
      aes256: AesGcm.with256bits(),
      now: () => _now,
      random: Random(7),
    );
  }

  late final FakeHouseholdRemote remote;
  late final HouseholdService service;
  HouseholdOpen? household;
  MadeInvite? invite;
  String uid = 'alice';
  JournalKey key = _alice;

  Future<void> alone() async {
    household = await service.create(uid: 'alice', journalKey: _alice);
  }

  Future<void> paired() async {
    await alone();
    final MadeInvite m = await service.invite(household!, uid: 'alice');
    await service.join(uid: 'bob', journalKey: _bob, invite: m.invite);
    household =
        await service.resolve(
              await remote.householdsOnce('alice'),
              uid: 'alice',
              journalKey: _alice,
            )
            as HouseholdOpen;
  }

  List<Override> overrides() => <Override>[
    userProvider.overrideWith((ref) => Stream.value(FakeUser(uid))),
    householdServiceProvider.overrideWithValue(service),
    householdJournalKeyProvider.overrideWithValue(key),
    qrScannerProvider.overrideWithValue(_TypeInstead()),
    kitchenBringInProvider.overrideWithValue(_BringIn()),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(
        TrainingProfile(
          weekSetAt: DateTime(2026, 12, 1),
          startedOn: DateTime(2026, 12, 1),
          birthYear: 1990,
        ),
      ),
    ),
    trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
    memoryJournal(),
    shareCodeProvider.overrideWithValue((String t, Rect? o) async {}),
  ];
}

class _Scene {
  const _Scene(this.build, {this.setup, this.act});

  final Widget Function(_World w) build;
  final Future<void> Function(_World w)? setup;
  final Future<void> Function(WidgetTester t, _World w)? act;
}

final Map<String, _Scene> _scenes = <String, _Scene>{
  'household-none': _Scene((_) => const HouseholdPage()),
  'bring-in': _Scene(
    (w) => BringInPage(
      hid: w.household!.hid,
      creator: true,
      next: (_) => const SizedBox(),
    ),
    setup: (w) => w.alone(),
  ),
  'invite': _Scene(
    (w) => InvitePage(household: w.household!),
    setup: (w) => w.alone(),
  ),
  'invite-sent': _Scene(
    (w) => InvitePage(household: w.household!),
    setup: (w) => w.alone(),
    act: (t, w) async {
      await t.tap(find.byKey(InvitePage.sendButton));
    },
  ),
  'invite-joined': _Scene(
    (w) => InvitePage(household: w.household!),
    setup: (w) => w.alone(),
    act: (t, w) async {
      await t.runAsync(() async {
        final MadeInvite made = await w.service.invite(
          w.household!,
          uid: 'alice',
        );
        await w.service.join(uid: 'bob', journalKey: _bob, invite: made.invite);
      });
    },
  ),
  'join-type': _Scene(
    (_) => const JoinPage(),
    setup: (w) async {
      w.uid = 'bob';
      w.key = _bob;
    },
  ),
  'join-typo': _Scene(
    (_) => const JoinPage(),
    setup: (w) async {
      w.uid = 'bob';
      w.key = _bob;
    },
    act: (t, w) async {
      await t.enterText(
        find.byKey(JoinPage.codeField),
        '7K2M-QH4P-9XRT-B3NW-5CJD-8FVA-6YGE-2ZHL',
      );
      await t.tap(find.text(HouseholdCopy.continueLabel));
    },
  ),
  'join-confirm': _Scene(
    (w) => JoinConfirmPage(invite: w.invite!.invite),
    setup: (w) async {
      await w.alone();
      w.invite = await w.service.invite(w.household!, uid: 'alice');
      w.uid = 'bob';
      w.key = _bob;
    },
  ),
  'bring-in-merge': _Scene(
    (w) => BringInPage(
      hid: w.household!.hid,
      creator: false,
      next: (_) => const SizedBox(),
    ),
    setup: (w) async {
      await w.paired();
      w.uid = 'bob';
      w.key = _bob;
    },
  ),
  'share': _Scene((_) => const SharePage(pairing: true)),
  'household-alone': _Scene(
    (_) => const HouseholdPage(),
    setup: (w) => w.alone(),
  ),
  'household-paired': _Scene(
    (_) => const HouseholdPage(),
    setup: (w) => w.paired(),
  ),
  'household-leave': _Scene(
    (_) => const HouseholdPage(),
    setup: (w) => w.paired(),
    act: (t, w) async {
      await t.tap(find.text(HouseholdCopy.leave));
    },
  ),
  'household-locked': _Scene(
    (_) => const HouseholdPage(),
    setup: (w) async {
      await w.paired();
      w.key = JournalKey.generate(Random(9));
    },
  ),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness) in <(String, Brightness)>[
      ('light', Brightness.light),
      ('dark', Brightness.dark),
    ]) {
      testWidgets('household, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        await withClock(Clock.fixed(_now), () async {
          const Size size = Size(390, 844);
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          tester.view.devicePixelRatio = 2;
          tester.view.physicalSize = size * 2;
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          addTearDown(tester.view.reset);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          final GlobalKey frame = GlobalKey();
          final _World world = _World();
          await tester.runAsync(() async => scene.value.setup?.call(world));

          Future<void> shoot(String name) => tester.runAsync(() async {
            final ui.Image image =
                await (frame.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final ByteData? png = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final File file = File('$_dir/$name.png');
            await file.parent.create(recursive: true);
            await file.writeAsBytes(png!.buffer.asUint8List());
          });

          final Widget page = scene.value.build(world);
          await tester.pumpWidget(
            ProviderScope(
              overrides: world.overrides(),
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light),
                  darkTheme: appTheme(Brightness.dark),
                  // A navigator needs a route generator besides the
                  // initial routes.
                  onGenerateRoute: (_) =>
                      MaterialPageRoute<void>(builder: (_) => const SizedBox()),
                  onGenerateInitialRoutes: (_) => <Route<dynamic>>[
                    MaterialPageRoute<void>(
                      builder: (_) => const Scaffold(body: SizedBox()),
                    ),
                    MaterialPageRoute<void>(
                      settings: page is HouseholdPage
                          ? const RouteSettings(name: HouseholdPage.route)
                          : null,
                      builder: (_) => page,
                    ),
                  ],
                ),
              ),
            ),
          );
          for (int i = 0; i < 6; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump(const Duration(milliseconds: 200));
          }
          await scene.value.act?.call(tester, world);
          for (int i = 0; i < 6; i++) {
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 20)),
            );
            await tester.pump(const Duration(milliseconds: 200));
          }
          expect(tester.takeException(), isNull);
          await shoot('${scene.key}-$look');
          final Iterable<ScrollableState> scrolls = tester
              .stateList<ScrollableState>(find.byType(Scrollable))
              .where(
                (ScrollableState s) =>
                    s.position.axis == Axis.vertical &&
                    s.position.maxScrollExtent > 0,
              );
          if (scrolls.isNotEmpty) {
            final double extra = scrolls.first.position.maxScrollExtent;
            tester.view.physicalSize =
                Size(size.width, size.height + extra) * 2;
            await tester.pump(const Duration(milliseconds: 500));
            await shoot('${scene.key}-$look-full');
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
          debugDefaultTargetPlatformOverride = null;
        });
      }, skip: _dir.isEmpty);
    }
  }
}
