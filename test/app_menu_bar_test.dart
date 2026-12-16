import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/widgets/app_menu_bar.dart';

import 'fake_writes.dart';
import 'fakes.dart';

final List<Vice> _habits = <Vice>[
  for (int i = 0; i < 10; i++) fakeVice('habit-$i'),
];

Future<FakeTrackerWrites> _pump(WidgetTester tester) async {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.menu,
    (MethodCall call) async => null,
  );
  final FakeTrackerWrites writes = FakeTrackerWrites();
  final List<Override> overrides = <Override>[
    ...habitOverrides(_habits),
    userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
    offlineProvider.overrideWith((ref) => Stream.value(false)),
    trackerWritesProvider.overrideWithValue(writes),
    memoryJournal(),
    viceActivityDayProvider.overrideWith(
      (ref, DateTime day) => const AsyncData([]),
    ),
  ];
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        builder: (BuildContext context, Widget? child) =>
            AppMenuBar(child: child!),
        home: const Homepage(),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return writes;
}

void main() {
  testWidgets(
    'a held Cmd-1 logs once, and its repeats stop short of the native menu',
    (WidgetTester tester) async {
      final FakeTrackerWrites writes = await _pump(tester);

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      expect(await tester.sendKeyDownEvent(LogicalKeyboardKey.digit1), isTrue);
      for (int i = 0; i < 3; i++) {
        expect(
          await tester.sendKeyRepeatEvent(LogicalKeyboardKey.digit1),
          isTrue,
        );
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();

      expect(writes.writes, hasLength(1));
      await tester.pumpAndSettle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.macOS),
  );
}
