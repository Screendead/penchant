import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/mood/mood_history_page.dart';
import 'package:tracker/mood/mood_journal_page.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_view_placeholders.dart';
import 'package:tracker/providers/mood_provider.dart';

import '../render_fonts.dart';
import '../skin_today.dart';

Future<void> _pump(WidgetTester tester, {required bool on}) async {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(780, 1688);
  addTearDown(tester.view.reset);
  debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
  addTearDown(() => debugDefaultTargetPlatformOverride = null);
  SharedPreferences.setMockInitialValues(<String, Object>{
    MoodPreview.enabledKey: on,
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        ...todayOverrides(),
        moodRecordsProvider.overrideWith(
          (Ref ref, MoodWindow w) => const AsyncData<List<Mood>>(<Mood>[]),
        ),
      ],
      child: todayApp(GlobalKey(), const MoodHistoryPage()),
    ),
  );
  for (int i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  setUpAll(loadRenderFonts);

  for (final MoodViewPlaceholder view in MoodViewPlaceholder.values) {
    testWidgets('${view.title} opens its placeholder with Mood on', (
      WidgetTester tester,
    ) async {
      await todayAfternoon(tester, () => _pump(tester, on: true));
      await tester.ensureVisible(find.text(view.title));
      await tester.tap(find.text(view.title));
      for (int i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(find.byType(MoodViewPlaceholderPage), findsOneWidget);
      expect(find.text(MoodViewPlaceholder.comingLater), findsOneWidget);
      expect(find.text(view.body), findsOneWidget);
      if (view == MoodViewPlaceholder.notes) {
        await tester.tap(find.text(MoodViewPlaceholder.openJournal));
        for (int i = 0; i < 20; i++) {
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.byType(MoodJournalPage), findsOneWidget);
      }
    });
  }

  testWidgets('no entry shows with Mood off', (WidgetTester tester) async {
    await todayAfternoon(tester, () => _pump(tester, on: false));
    expect(find.byType(MoodViewEntries), findsNothing);
    for (final MoodViewPlaceholder view in MoodViewPlaceholder.values) {
      expect(find.text(view.title), findsNothing);
    }
  });
}
