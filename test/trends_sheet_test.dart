import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:tracker/data/day.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/usage_series.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/main.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/trends/trends_chart.dart';
import 'package:tracker/trends/trends_day.dart';
import 'package:tracker/trends/trends_sheet.dart';
import 'package:tracker/trends/weekday_grid.dart';
import 'package:tracker/vice_tracker.dart';
import 'package:tracker/widgets/day_dial.dart';
import 'package:tracker/widgets/place_bar.dart';
import 'package:tracker/widgets/log_fan.dart';
import 'package:tracker/widgets/pill_toggle.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'render_fonts.dart';
import 'trends_harness.dart';

final DateTime _today = startOfDay(DateTime.now());

final Vice _coffee = Vice(
  id: 'coffee',
  name: 'Coffee',
  unit: Unit.drink,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, 1)),
  archived: false,
);

ViceActivity _daysAgo(int days, int quantity) => fakeActivity(
  _coffee.id,
  quantity,
  addDays(_today, -days).add(const Duration(hours: 12)),
);

// An iPhone SE-sized screen, the smallest the app runs on.
void _usePhone(WidgetTester tester) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(375 * 2, 667 * 2);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _pump(
  WidgetTester tester,
  List<ViceActivity> activities, {
  bool open = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
        offlineProvider.overrideWithValue(const AsyncData(false)),
        trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
        ...trendsOverrides(<Vice>[_coffee], inRange(activities)),
      ],
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        home: const Homepage(),
        onGenerateRoute: generateRoute,
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (open) {
    await openTrends(tester);
  }
}

void main() {
  testWidgets('a new text size or window height under the open sheet lays '
      'out without an error', (WidgetTester tester) async {
    _usePhone(tester);
    await _pump(tester, <ViceActivity>[_daysAgo(0, 1)]);

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(375 * 2, 800 * 2);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip(TrendsSheet.closeLabel));
    await tester.pumpAndSettle();
    expect(find.byType(TrendsSheet), findsNothing);
  });

  testWidgets("a screen reader hears the cursor's day, moves it and opens "
      'that day', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    _usePhone(tester);
    await _pump(tester, <ViceActivity>[_daysAgo(0, 2), _daysAgo(1, 3)]);
    final UsageRange range = usageRange(_today, 30, 1);
    final FinderBase<SemanticsNode> chart = find.semantics.byLabel(
      RegExp('^Daily totals of Coffee'),
    );
    SemanticsData data() => chart.evaluate().single.getSemanticsData();

    expect(data().value, startsWith('Today, 2 drinks'));
    expect(data().hasAction(SemanticsAction.increase), isFalse);
    expect(data().hasAction(SemanticsAction.tap), isTrue);

    tester.semantics.decrease(chart);
    await tester.pumpAndSettle();
    final String yesterday = TrendsChart.readoutLabel(range, 28, _today);
    expect(data().value, startsWith('$yesterday, 3 drinks'));
    expect(find.textContaining('$yesterday  3 drinks'), findsOneWidget);
    expect(data().hasAction(SemanticsAction.increase), isTrue);

    tester.semantics.tap(chart);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TrendsDay>(find.byType(TrendsDay)).day,
      addDays(_today, -1),
    );
    semantics.dispose();
  });

  testWidgets('in the split view a screen reader hears where a day activated '
      'on the chart went', (WidgetTester tester) async {
    tester.view.devicePixelRatio = 2;
    tester.view.physicalSize = const Size(1200 * 2, 800 * 2);
    addTearDown(tester.view.reset);
    final SemanticsHandle semantics = tester.ensureSemantics();
    final List<Object?> announced = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (Object? message) async {
        final Map<Object?, Object?> event = message! as Map<Object?, Object?>;
        if (event['type'] == 'announce') {
          announced.add((event['data']! as Map<Object?, Object?>)['message']);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(
            SystemChannels.accessibility,
            null,
          ),
    );
    await _pump(tester, <ViceActivity>[_daysAgo(0, 2)], open: false);

    for (final SemanticsAction action in <SemanticsAction>[
      SemanticsAction.decrease,
      SemanticsAction.decrease,
      SemanticsAction.tap,
    ]) {
      tester.binding.performSemanticsAction(
        SemanticsActionEvent(
          type: action,
          viewId: tester.view.viewId,
          nodeId: tester.getSemantics(find.byType(TrendsChart)).id,
        ),
      );
      await tester.pumpAndSettle();
    }

    final DateTime twoAgo = addDays(_today, -2);
    expect(
      tester
          .widget<DayDial>(
            find.descendant(
              of: find.byType(ViceTracker),
              matching: find.byType(DayDial),
            ),
          )
          .day,
      twoAgo,
    );
    expect(announced, <String>[TrendsSheet.shownOnDial(twoAgo)]);
    semantics.dispose();
  });
}
