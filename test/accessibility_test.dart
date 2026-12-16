import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/train/ui/train_scaffold.dart' show SettingsGear;
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/main.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/trends/trends_chart.dart';
import 'package:tracker/widgets/day_dial.dart';
import 'package:tracker/widgets/log_fan.dart';
import 'package:tracker/widgets/tally_row.dart';
import 'package:tracker/widgets/record_new_activity_dialog.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'trends_harness.dart';

final DateTime _today = startOfDay(DateTime.now());

Future<void> _pump(
  WidgetTester tester,
  List<Override> overrides,
  Widget home,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(home: Scaffold(body: home)),
    ),
  );
  await tester.pumpAndSettle();
}

// An iPhone SE-sized screen, the smallest the app runs on.
void _usePhone(WidgetTester tester, {double textScale = 1}) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(375 * 2, 667 * 2);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

List<Override> _day(List<Vice> vices, List<int> quantities) => [
  ...habitOverrides(vices),
  viceActivityDayProvider.overrideWith(
    (ref, DateTime day) => AsyncData([
      for (int i = 0; i < vices.length; i++)
        if (quantities[i] > 0)
          fakeActivity(
            vices[i].id,
            quantities[i],
            day.add(Duration(hours: 8 + i)),
          ),
    ]),
  ),
];

final List<Vice> _three = [
  fakeVice('coffee'),
  fakeVice('beer'),
  fakeVice('tea'),
];

final List<Vice> _longNamed = [
  fakeVice('elderflower', name: 'Sparkling elderflower water'),
  fakeVice('coffee'),
  fakeVice('tea'),
];

// Scrolls [finder] to the middle of the screen, clear of the Log button.
Future<void> _centre(WidgetTester tester, Finder finder) async {
  // Today's list builds its rows only as they near the screen.
  for (int i = 0; i < 20 && finder.evaluate().isEmpty; i++) {
    await tester.drag(find.byType(ListView).first, const Offset(0, -150));
    await tester.pump();
  }
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  group('screen readers', () {
    testWidgets('hear each tally once, as a button to its entries', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await _pump(tester, _day(_three, [2, 0, 1]), const Homepage());

      expect(find.bySemanticsLabel('coffee, 2 items'), findsOneWidget);
      expect(find.bySemanticsLabel('beer, 0 items'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp('^2\$')), findsNothing);
      final SemanticsData tile = tester
          .getSemantics(find.byKey(const ValueKey<String>('tally-coffee')))
          .getSemanticsData();
      expect(tile.hasAction(SemanticsAction.tap), isTrue);
      expect(tile.hint, TallyRow.entriesHint);
      expect(find.bySemanticsLabel(LogButton.label), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('every tap target on Today is at least 44 points', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      await _pump(tester, _day(_three, [2, 0, 1]), const Homepage());

      await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
      semantics.dispose();
    });

    testWidgets('hear the graph as its range, total and peak', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      final DateTime peakDay = addDays(_today, -3);
      await _pump(
        tester,
        trendsOverrides(
          [_three.first],
          inRange(<ViceActivity>[
            fakeActivity('coffee', 4, peakDay.add(const Duration(hours: 9))),
            fakeActivity('coffee', 1, _today.add(const Duration(hours: 9))),
          ]),
        ),
        const Homepage(),
      );
      await openTrends(tester);

      expect(
        find.bySemanticsLabel(
          'Daily totals of coffee over the last 30 days: 5 items in all. '
          'The most was 4 items on ${formatShortDay(peakDay)}. '
          'Shown with a 7-day average.',
        ),
        findsOneWidget,
      );
      expect(find.text('Average over 7 days'), findsOneWidget);
      semantics.dispose();
    });
  });

  // Today's top bar holds the menu, the day and the Settings gear.

  group('the sign-in screen', () {
    List<Override> signedOut() => [
      userProvider.overrideWith((ref) => Stream.value(null)),
    ];

    testWidgets('names the password visibility toggle', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(overrides: signedOut(), child: const MyApp()),
      );
      await tester.pumpAndSettle();

      expect(find.byTooltip('Show password'), findsOneWidget);
      await tester.tap(find.byTooltip('Show password'));
      await tester.pump();
      expect(find.byTooltip('Hide password'), findsOneWidget);
    });

    testWidgets('the app-wide tap handler unfocuses whatever has focus now, '
        'and adds no unlabelled action', (WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(overrides: signedOut(), child: const MyApp()),
      );
      await tester.pumpAndSettle();

      final Finder email = find.byType(EditableText).first;
      await tester.tap(email);
      await tester.pump();
      expect(tester.widget<EditableText>(email).focusNode.hasFocus, isTrue);

      final GestureDetector root = tester.widget<GestureDetector>(
        find
            .ancestor(
              of: find.byType(MaterialApp),
              matching: find.byType(GestureDetector),
            )
            .first,
      );
      expect(root.excludeFromSemantics, isTrue);
      root.onTap!();
      await tester.pump();
      expect(tester.widget<EditableText>(email).focusNode.hasFocus, isFalse);
    });
  });
}
