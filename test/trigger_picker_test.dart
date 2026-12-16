import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/free_text_triggers.dart';
import 'package:tracker/data/limits.dart';
import 'package:tracker/data/trigger_usage.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/widgets/record_new_activity_dialog.dart';
import 'package:tracker/widgets/trigger_picker.dart';

import 'fake_writes.dart';
import 'fakes.dart';

void main() {
  group('usualTriggers', () {
    test('ranks by frequency, then by the most recent use', () {
      final List<ViceActivity> recent = <ViceActivity>[
        fakeActivity(
          'coffee',
          1,
          DateTime(2026, 11, 6, 9),
          triggers: <String>['work/meeting'],
        ),
        fakeActivity(
          'coffee',
          1,
          DateTime(2026, 11, 5, 9),
          triggers: <String>['work/meeting', 'body/tired'],
        ),
        fakeActivity(
          'coffee',
          1,
          DateTime(2026, 11, 4, 9),
          triggers: <String>['social'],
        ),
        fakeActivity('coffee', 1, DateTime(2026, 11, 3, 9)),
      ];

      expect(usualTriggers(recent), <String>[
        'work/meeting',
        'body/tired',
        'social',
      ]);
      expect(usualTriggers(recent, max: 1), <String>['work/meeting']);
      expect(usualTriggers(const <ViceActivity>[]), isEmpty);
    });

    test('a trigger listed twice on one entry counts once', () {
      expect(
        usualTriggers(<ViceActivity>[
          fakeActivity(
            'coffee',
            1,
            DateTime(2026, 11, 6),
            triggers: <String>['a', 'a', 'a'],
          ),
          fakeActivity(
            'coffee',
            1,
            DateTime(2026, 11, 5),
            triggers: <String>['b'],
          ),
          fakeActivity(
            'coffee',
            1,
            DateTime(2026, 11, 4),
            triggers: <String>['b'],
          ),
        ]),
        <String>['b', 'a'],
      );
    });
  });

  group('FreeTextTriggers', () {
    setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

    test('promotes a label on its third use, per user', () async {
      const FreeTextTriggers store = FreeTextTriggers();
      await store.recordUses('a', <String>['Pitch review']);
      await store.recordUses('a', <String>['Pitch review', 'Pitch review']);
      expect(await store.promoted('a'), isEmpty);

      await store.recordUses('a', <String>['Pitch review']);
      expect(await store.promoted('a'), <String>['Pitch review']);
      expect(await store.promoted('b'), isEmpty);
    });

    test('reads a corrupt value as no uses', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        FreeTextTriggers.key('a'): 'not json',
      });
      expect(await const FreeTextTriggers().uses('a'), isEmpty);
    });
  });

  testWidgets('refuses free text the rules would refuse, and says why', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1179, 2556)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    List<String>? done;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: TriggerPickerSheet(
            viceName: 'Coffee',
            onDone: (List<String> picked) => done = picked,
          ),
        ),
      ),
    );

    // 31 characters for the field, 62 UTF-16 code units for the rules.
    final String emoji = '\u{1F44D}' * 31;
    await tester.enterText(
      find.widgetWithText(TextField, TriggerChoices.searchHint),
      emoji,
    );
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    expect(
      find.text('Keep each trigger to $maxTriggerLength characters or fewer'),
      findsOneWidget,
    );
    expect(find.byType(InputChip), findsNothing);

    await tester.enterText(find.byType(TextField), 'Pitch review');
    await tester.tap(find.byTooltip('Add'));
    await tester.pumpAndSettle();
    expect(find.textContaining('characters or fewer'), findsNothing);
    await tester.tap(find.text('Done'));
    expect(done, <String>['Pitch review']);
  });

  group('search', () {
    Future<Future<List<String>?> Function()> pumpSheet(
      WidgetTester tester, {
      List<String> initial = const <String>[],
    }) async {
      List<String>? done;
      tester.view
        ..physicalSize = const Size(1179, 2556)
        ..devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(Brightness.light),
          home: Scaffold(
            body: TriggerPickerSheet(
              viceName: 'Coffee',
              initial: initial,
              onDone: (List<String> picked) => done = picked,
            ),
          ),
        ),
      );
      return () async {
        await tester.tap(find.text('Done'));
        return done;
      };
    }

    final Finder field = find.widgetWithText(
      TextField,
      TriggerChoices.searchHint,
    );

    testWidgets('stops at $maxTriggers tags', (tester) async {
      final done = await pumpSheet(
        tester,
        initial: <String>[for (int i = 0; i < maxTriggers; i++) 'own $i'],
      );
      await tester.enterText(field, 'tired');
      await tester.pump();
      await tester.tap(find.widgetWithText(FilterChip, 'Body · Tired'));
      await tester.pump();
      expect(await done(), hasLength(maxTriggers));
    });
  });
}
