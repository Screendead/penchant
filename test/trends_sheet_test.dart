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
import 'package:tracker/widgets/place_bar.dart';
import 'package:tracker/widgets/day_dial.dart';
import 'package:tracker/widgets/log_fan.dart';
import 'package:tracker/widgets/pill_toggle.dart';

import 'fake_writes.dart';
import 'fakes.dart';
import 'render_fonts.dart';
import 'trends_harness.dart';

final DateTime _today = startOfDay(DateTime.now());

Vice _habit(String name, int order, {bool archived = false}) => Vice(
  id: name.toLowerCase(),
  name: name,
  unit: Unit.drink,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, order)),
  archived: archived,
);

final Vice _coffee = _habit('Coffee', 1);
final Vice _sweets = _habit('Sweets', 2);
final Vice _juice = _habit('Juice', 3, archived: true);

ViceActivity _daysAgo(int days, int quantity, {Vice? vice, int hour = 12}) =>
    fakeActivity(
      (vice ?? _coffee).id,
      quantity,
      addDays(_today, -days).add(Duration(hours: hour)),
    );

// An iPhone SE-sized screen, the smallest the app runs on.
void _usePhone(WidgetTester tester, {double textScale = 1}) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = const Size(375 * 2, 667 * 2);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _pump(
  WidgetTester tester,
  List<ViceActivity> activities, {
  List<Vice>? vices,
  AsyncValue<List<ViceActivity>> Function(ViceActivityGraphQuery)? graph,
  List<ViceActivity> Function(DateTime day)? days,
  bool open = true,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
        offlineProvider.overrideWithValue(const AsyncData(false)),
        trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
        ...trendsOverrides(
          vices ?? <Vice>[_juice, _sweets, _coffee],
          graph ?? inRange(activities),
          days: days,
        ),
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

LineChartData _chart(WidgetTester tester) =>
    tester.widget<LineChart>(find.byType(LineChart)).data;

List<double> _totals(WidgetTester tester) =>
    _chart(tester).lineBarsData.first.spots.map((FlSpot s) => s.y).toList();

Future<void> _tapText(WidgetTester tester, String text) async {
  await tester.tap(inTrends(find.text(text)));
  await tester.pumpAndSettle();
}

List<Element> _axisLabels(WidgetTester tester, {required bool dates}) => find
    .descendant(of: find.byType(LineChart), matching: find.byType(Text))
    .evaluate()
    .where(
      (Element e) =>
          RegExp(r'[A-Za-z]').hasMatch((e.widget as Text).data!) == dates,
    )
    .toList();

String _label(Element e) => (e.widget as Text).data!;

Rect _rect(Element e) {
  final RenderBox box = e.renderObject! as RenderBox;
  return box.localToGlobal(Offset.zero) & box.size;
}

void _expectApart(List<Element> labels) {
  for (int i = 0; i < labels.length; i++) {
    for (int j = i + 1; j < labels.length; j++) {
      expect(
        _rect(labels[i]).overlaps(_rect(labels[j])),
        isFalse,
        reason: '"${_label(labels[i])}" and "${_label(labels[j])}" overlap',
      );
    }
  }
}

void main() {
  setUpAll(loadRenderFonts);

  group('the sheet', () {
    testWidgets('peeks with the first habit in use and its daily average, '
        'opens on a tap, and closes again', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[
        _daysAgo(0, 3),
        _daysAgo(10, 6),
      ], open: false);

      expect(find.text('Coffee · last 30 days'), findsOneWidget);
      expect(find.text('0.3'), findsOneWidget);
      expect(find.text('drinks a day'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Trends. Coffee, last 30 days: 0.3 drinks a day'),
        findsOneWidget,
      );
      expect(find.byType(TrendsSheet), findsNothing);

      await openTrends(tester);
      expect(find.byType(LineChart), findsOneWidget);
      // The sheet covers Today, which is not read out; the bar stays.
      expect(find.semantics.byLabel(RegExp('^Trends. Coffee')), findsNothing);
      expect(find.byType(LogButton).hitTestable(), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp('^Daily totals of Coffee')),
        findsOneWidget,
      );

      await tester.tap(find.byTooltip(TrendsSheet.closeLabel));
      await tester.pumpAndSettle();
      expect(find.byType(TrendsSheet), findsNothing);
      expect(find.text('Coffee · last 30 days'), findsOneWidget);
      semantics.dispose();
    });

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

    testWidgets('a pull up on the strip opens it once the page is at its '
        'end, and a short one falls back', (WidgetTester tester) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(0, 1)], open: false);
      final Finder strip = find.byType(TrendsStrip);
      await tester.ensureVisible(strip);
      await tester.pumpAndSettle();

      final Offset at = tester.getCenter(strip);
      await tester.timedDragFrom(
        at,
        const Offset(0, -60),
        const Duration(seconds: 2),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TrendsSheet), findsNothing);

      await tester.timedDragFrom(
        at,
        const Offset(0, -400),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip(TrendsSheet.closeLabel), findsOneWidget);
      expect(find.byType(LineChart), findsOneWidget);

      // A pull down is never the sheet's.
      await tester.tap(find.byTooltip(TrendsSheet.closeLabel));
      await tester.pumpAndSettle();
      await tester.drag(strip, const Offset(0, 200));
      await tester.pumpAndSettle();
      expect(find.byType(TrendsSheet), findsNothing);
    });

    testWidgets('works from a keyboard: Enter on the strip opens it with focus '
        'on Close, Escape closes it back to the strip, and Today takes no '
        'focus meanwhile', (WidgetTester tester) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(0, 1)], open: false);
      FocusNode? focused() => FocusManager.instance.primaryFocus;
      bool inStrip() => focused()?.debugLabel == 'Trends strip';

      for (int i = 0; i < 40 && !inStrip(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(inStrip(), isTrue);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(LineChart), findsOneWidget);
      expect(focused()?.debugLabel, TrendsSheet.closeLabel);

      // Tab stays in the sheet and the bar, never Today under it.
      for (int i = 0; i < 30; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        bool under(Finder type) => find
            .ancestor(
              of: find.byElementPredicate(
                (Element e) => identical(e, focused()!.context),
              ),
              matching: type,
            )
            .evaluate()
            .isNotEmpty;
        expect(
          under(find.byType(TrendsSheet)) || under(find.byType(PlaceBar)),
          isTrue,
          reason: 'focus went under the sheet at tab ${i + 1}',
        );
      }

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(LineChart), findsNothing);
      expect(focused()?.debugLabel, 'Trends strip');
    });
  });

  group('habit chips', () {
    testWidgets('list the habits in use oldest first, then archived ones, '
        'marked; the default is never archived', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[
        _daysAgo(0, 2),
        _daysAgo(1, 4, vice: _juice),
      ]);

      final List<String> chips = tester
          .widgetList<Text>(
            find.descendant(
              of: find.byType(PillToggle),
              matching: find.byType(Text),
            ),
          )
          .map((Text t) => t.data!)
          .take(4)
          .toList();
      expect(chips, <String>['Coffee', 'Sweets', 'Juice', ' · archived']);
      expect(find.bySemanticsLabel('Juice, archived'), findsOneWidget);
      expect(_totals(tester).last, 2);

      await tester.tap(inTrends(find.text('Juice')));
      await tester.pumpAndSettle();
      expect(_totals(tester)[28], 4);
      expect(
        find.bySemanticsLabel(RegExp('^Daily totals of Juice')),
        findsOneWidget,
      );
      semantics.dispose();
    });
  });

  group('a single recorded day in 30', () {
    testWidgets('labels the y-axis once per value', (
      WidgetTester tester,
    ) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(12, 1)]);

      final List<String> labels = _axisLabels(
        tester,
        dates: false,
      ).map(_label).toList();
      expect(labels, <String>['0', '1', '2']);
      expect(_chart(tester).maxY, 2);
    });

    testWidgets('labels today and keeps the dates apart', (
      WidgetTester tester,
    ) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(12, 1)]);

      final List<Element> dates = _axisLabels(tester, dates: true);
      expect(dates.length, greaterThanOrEqualTo(2));
      expect(dates.map(_label), contains('Today'));
      expect(dates.map(_label).toSet(), hasLength(dates.length));
      _expectApart(dates);
      final Rect chart = tester.getRect(find.byType(LineChart));
      for (final Element date in dates) {
        expect(_rect(date).left, greaterThanOrEqualTo(chart.left));
        expect(_rect(date).right, lessThanOrEqualTo(chart.right));
      }
    });

    testWidgets('keeps both lines from dipping below zero', (
      WidgetTester tester,
    ) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(12, 1)]);

      final LineChartData data = _chart(tester);
      expect(data.minY, 0);
      expect(data.clipData.bottom, isTrue);
      expect(data.lineBarsData, hasLength(2));
      expect(data.lineBarsData.last.preventCurveOverShooting, isTrue);
      for (final LineChartBarData bar in data.lineBarsData) {
        expect(bar.spots.every((FlSpot s) => s.y >= 0), isTrue);
      }
    });

    testWidgets('words one of an own unit, and its price, singular', (
      WidgetTester tester,
    ) async {
      _usePhone(tester);
      final Vice water = Vice(
        id: 'water',
        name: 'Water',
        unit: Unit.drink,
        ownerID: ownerID,
        createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, 1)),
        archived: false,
        unitLabel: 'glasses',
        unitSingular: 'glass',
        costPerUnit: 2.5,
        currency: 'GBP',
      );
      await _pump(
        tester,
        <ViceActivity>[_daysAgo(3, 1, vice: water)],
        vices: <Vice>[water],
      );

      expect(inTrends(find.text('£2.50 per glass')), findsOneWidget);
      expect(
        inTrends(find.text('1 glass', findRichText: true)),
        findsOneWidget,
      );
    });

    testWidgets('states the total, the average per day and the peak', (
      WidgetTester tester,
    ) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(12, 6), _daysAgo(3, 3)]);

      expect(find.text('last 30 days'), findsOneWidget);
      // The tile's, and the one the sheet rose from, faded under it.
      expect(inTrends(find.text('0.3')), findsNWidgets(2));
      expect(find.text('per day'), findsOneWidget);
      expect(
        find.text(
          TrendsChart.readoutLabel(usageRange(_today, 30, 1), 17, _today),
        ),
        findsOneWidget,
      );
    });
  });

  for (final double textScale in <double>[1.0, 2.0, 3.0]) {
    testWidgets('a year of days keeps its dates apart at text scale '
        '$textScale', (WidgetTester tester) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(0, 3), _daysAgo(200, 40)]);
      await _tapText(tester, '1Y');
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      await tester.pumpAndSettle();

      expect(_chart(tester).lineBarsData.first.spots, hasLength(365));
      final List<Element> dates = _axisLabels(tester, dates: true);
      expect(dates, isNotEmpty);
      _expectApart(dates);
      _expectApart(_axisLabels(tester, dates: false));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('every month fits the space measured for a date', (
    WidgetTester tester,
  ) async {
    _usePhone(tester);
    await _pump(tester, <ViceActivity>[_daysAgo(0, 1)]);
    final BuildContext context = tester.element(find.byType(TrendsChart));
    final TextStyle style = TextStyle(
      fontSize: 10,
      fontFamily: Theme.of(context).textTheme.bodySmall?.fontFamily,
    );
    final double widest = TrendsChart.widestDateLabel(context, style);
    for (int month = 1; month <= 12; month++) {
      for (final int day in <int>[1, 9, 28]) {
        final TextPainter painter = TextPainter(
          text: TextSpan(
            text: formatShortDay(DateTime(2000, month, day)),
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        expect(painter.width, lessThanOrEqualTo(widest + 0.5));
        painter.dispose();
      }
    }
  });

  group('weekly', () {
    testWidgets('counts weeks back from today, rounds the range down to '
        'whole weeks, and starts at a four-week average', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[
        _daysAgo(0, 2),
        _daysAgo(6, 3),
        _daysAgo(7, 4),
        // In the two days of 30 left out of the four whole weeks.
        _daysAgo(29, 1),
      ]);
      await _tapText(tester, 'Week');

      expect(_totals(tester), <double>[0, 0, 4, 5]);
      final String newestWeek = formatShortDay(addDays(_today, -6));
      expect(
        find.bySemanticsLabel(
          'Weekly totals of Coffee over the last 28 days: 9 drinks in all. '
          'The most was 5 drinks in the week of $newestWeek. '
          'Shown with a 4-week average.',
        ),
        findsOneWidget,
      );
      expect(find.text('Average over 4 weeks'), findsOneWidget);
      expect(find.text('per week'), findsOneWidget);
      expect(find.text('week of $newestWeek'), findsOneWidget);
      expect(
        _axisLabels(tester, dates: true).map(_label),
        contains(newestWeek),
      );
      expect(find.text(TrendsSheet.hint(7)), findsOneWidget);
      expect(find.text('last 28 days'), findsOneWidget);
      expect(find.text('Coffee · last 28 days'), findsOneWidget);
      expect(
        tester.getSemantics(find.bySemanticsLabel('30 days')),
        isSemantics(label: '30 days', isSelected: true),
      );
      semantics.dispose();
    });

    testWidgets('a single week has no average to offer', (
      WidgetTester tester,
    ) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(0, 2)]);
      await _tapText(tester, '7D');
      await _tapText(tester, 'Week');

      expect(find.text('No average line'), findsOneWidget);
      expect(_chart(tester).lineBarsData, hasLength(1));
      for (final String tooltip in <String>[
        TrendsSheet.shorterAverage,
        TrendsSheet.longerAverage,
      ]) {
        expect(
          tester
              .widget<IconButton>(
                find.ancestor(
                  of: find.byTooltip(tooltip),
                  matching: find.byType(IconButton),
                ),
              )
              .onPressed,
          isNull,
        );
      }
    });
  });

  group('the average stepper', () {
    testWidgets('lengthens and shortens the average, within the buckets '
        'shown, and is announced', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(0, 2), _daysAgo(10, 4)]);

      expect(find.text('Average over 7 days'), findsOneWidget);
      await tester.tap(find.byTooltip(TrendsSheet.longerAverage));
      await tester.pumpAndSettle();
      expect(find.text('Average over 8 days'), findsOneWidget);
      expect(
        find.bySemanticsLabel(RegExp(r'Shown with a 8-day average\.$')),
        findsOneWidget,
      );
      final List<double> smoothed = _chart(
        tester,
      ).lineBarsData.last.spots.map((FlSpot s) => s.y).toList();
      expect(smoothed.last, 2 / 8);

      // 7 days hold only 7 buckets; 8 is kept for when there is room.
      await _tapText(tester, '7D');
      expect(find.text('Average over 7 days'), findsOneWidget);
      await _tapText(tester, '30D');
      expect(find.text('Average over 8 days'), findsOneWidget);

      for (int i = 0; i < 7; i++) {
        await tester.tap(find.byTooltip(TrendsSheet.shorterAverage));
        await tester.pumpAndSettle();
      }
      expect(find.text('No average line'), findsOneWidget);
      expect(_chart(tester).lineBarsData, hasLength(1));
      semantics.dispose();
    });
  });

  group('the cursor', () {
    testWidgets('starts on today and follows a drag; a tap on a day opens '
        'its dial, and Back returns', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[
        _daysAgo(0, 2),
        _daysAgo(29, 5, hour: 8),
      ]);
      expect(find.textContaining('Today  2 drinks'), findsOneWidget);

      final Rect chart = tester.getRect(find.byType(LineChart));
      await tester.dragFrom(
        Offset(chart.right - 4, chart.center.dy),
        Offset(-chart.width, 0),
      );
      await tester.pumpAndSettle();
      final String oldest = TrendsChart.readoutLabel(
        usageRange(_today, 30, 1),
        0,
        _today,
      );
      expect(find.textContaining('$oldest  5 drinks'), findsOneWidget);

      await tester.tapAt(Offset(chart.left + 40, chart.center.dy));
      await tester.pumpAndSettle();
      final TrendsDay day = tester.widget<TrendsDay>(find.byType(TrendsDay));
      expect(daysBetween(day.day, _today), greaterThan(20));
      expect(find.byType(DayDial), findsNWidgets(2));
      expect(find.byType(LineChart), findsNothing);

      await tester.tap(find.byTooltip(TrendsDay.backLabel));
      await tester.pumpAndSettle();
      expect(find.byType(TrendsDay), findsNothing);
      expect(find.byType(LineChart), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a tapped day grows from its point; under Reduce motion it '
        'fades in place', (WidgetTester tester) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(0, 2)]);
      Rect chart = tester.getRect(find.byType(LineChart));
      await tester.tapAt(Offset(chart.left + 40, chart.center.dy));
      await tester.pump();
      await tester.pump(DialMotion.containerTransform ~/ 3);
      final Matrix4 grow = tester
          .widget<Transform>(find.byKey(TrendsSheet.dayGrowKey))
          .transform;
      expect(grow.entry(0, 0), inExclusiveRange(0.2, 1));
      await tester.pumpAndSettle();
      expect(find.byType(LineChart), findsNothing);
      await tester.tap(find.byTooltip(TrendsDay.backLabel));
      await tester.pumpAndSettle();

      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      await tester.pumpAndSettle();
      chart = tester.getRect(find.byType(LineChart));
      await tester.tapAt(Offset(chart.left + 40, chart.center.dy));
      await tester.pump();
      await tester.pump(DialMotion.reducedFade ~/ 2);
      expect(find.byKey(TrendsSheet.dayGrowKey), findsNothing);
      await tester.pump(DialMotion.reducedFade);
      expect(find.byType(LineChart), findsNothing);
      expect(find.byType(TrendsDay), findsOneWidget);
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

    testWidgets('a keyboard moves the cursor with the arrows, opens its day '
        'with Enter, and comes back to the chart', (WidgetTester tester) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(0, 2), _daysAgo(1, 3)]);
      FocusNode? focused() => FocusManager.instance.primaryFocus;
      bool onChart() => focused()?.debugLabel == TrendsChart.focusLabel;

      for (int i = 0; i < 30 && !onChart(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(onChart(), isTrue);
      final ShapeDecoration ring =
          tester
                  .widget<DecoratedBox>(
                    find.ancestor(
                      of: find.byType(LineChart),
                      matching: find.byWidgetPredicate(
                        (Widget w) =>
                            w is DecoratedBox &&
                            w.position == DecorationPosition.foreground,
                      ),
                    ),
                  )
                  .decoration
              as ShapeDecoration;
      expect(
        (ring.shape as OutlinedBorder).side.color,
        Theme.of(tester.element(find.byType(LineChart))).colorScheme.primary,
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      final String yesterday = TrendsChart.readoutLabel(
        usageRange(_today, 30, 1),
        28,
        _today,
      );
      expect(find.textContaining('$yesterday  3 drinks'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.textContaining('Today  2 drinks'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TrendsDay>(find.byType(TrendsDay)).day,
        addDays(_today, -1),
      );
      expect(focused()?.debugLabel, TrendsDay.backLabel);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(TrendsDay), findsNothing);
      expect(onChart(), isTrue);
    });

    testWidgets("a day's dial shows every habit's entries, read only", (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      final List<ViceActivity> entries = <ViceActivity>[
        _daysAgo(0, 2, hour: 0),
        _daysAgo(0, 1, vice: _sweets, hour: 0),
      ];
      await _pump(
        tester,
        entries,
        days: (DateTime day) =>
            day == _today ? entries : const <ViceActivity>[],
      );
      final Rect chart = tester.getRect(find.byType(LineChart));
      await tester.tapAt(Offset(chart.right - 2, chart.center.dy));
      await tester.pumpAndSettle();

      expect(tester.widget<TrendsDay>(find.byType(TrendsDay)).day, _today);
      expect(inTrends(find.text('Today')), findsWidgets);
      expect(find.text(TrendsDay.subtitle(2, _coffee, 2)), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TrendsDay),
          matching: find.bySemanticsLabel('Sweets, 1 drink'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byType(TrendsDay),
          matching: find.byTooltip('Log 1 drink of Coffee'),
        ),
        findsNothing,
      );
      semantics.dispose();
    });
  });

  group('when it happens', () {
    testWidgets("names the busiest three hours and the morning's share", (
      WidgetTester tester,
    ) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[
        _daysAgo(0, 2, hour: 7),
        _daysAgo(1, 2, hour: 8),
        _daysAgo(2, 1, hour: 9),
        _daysAgo(2, 1, hour: 21),
      ]);
      final bool h24 = MediaQuery.alwaysUse24HourFormatOf(
        tester.element(find.byType(TrendsChart)),
      );
      String at(int h) =>
          formatTime(DateTime(2000, 1, 1, h), alwaysUse24HourFormat: h24);
      expect(find.text('Mostly ${at(7)}–${at(10)}'), findsOneWidget);
      expect(
        find.text(
          'When Coffee happens, over the last 30 days. 83% of it before noon.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('says so when the range is empty', (WidgetTester tester) async {
      _usePhone(tester);
      await _pump(tester, const <ViceActivity>[]);
      expect(find.text(TrendsSheet.whenEmptyTitle), findsOneWidget);
      expect(find.text('No entries for Coffee in this range'), findsOneWidget);
    });
  });

  group('comparing', () {
    Finder chip(String label) => find.byWidgetPredicate(
      (Widget w) => w is PillToggle && w.semanticsLabel == label,
    );

    Future<void> press(WidgetTester tester, Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    testWidgets('draws other habits over the chosen one on one axis, and a '
        'screen reader hears them', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[
        _daysAgo(0, 2),
        _daysAgo(0, 6, vice: _sweets),
        _daysAgo(1, 3, vice: _sweets),
      ]);
      expect(chip(TrendsSheet.compareChipLabel(_sweets)), findsNothing);
      expect(_chart(tester).lineBarsData, hasLength(2));

      await press(tester, inTrends(find.text(TrendsSheet.compareLabel)));
      expect(chip(TrendsSheet.compareChipLabel(_coffee)), findsNothing);
      await press(tester, chip(TrendsSheet.compareChipLabel(_sweets)));

      final LineChartData data = _chart(tester);
      expect(data.lineBarsData, hasLength(3));
      expect(_totals(tester).last, 2);
      expect(data.lineBarsData.last.spots.last.y, closeTo(9 / 7, 1e-9));
      expect(data.maxY, greaterThanOrEqualTo(6));

      final SemanticsData chart = find.semantics
          .byLabel(RegExp('^Daily totals of Coffee'))
          .evaluate()
          .single
          .getSemanticsData();
      expect(chart.label, endsWith(' Compared with Sweets, 9 drinks in all.'));
      expect(chart.value, startsWith('Today, 2 drinks'));
      expect(chart.value, contains('; Sweets 6 drinks, average 1.3'));

      // Choosing a compared habit takes it out of the comparison.
      await press(tester, chip(TrendsSheet.chipLabel(_sweets)));
      expect(_chart(tester).lineBarsData, hasLength(2));
      expect(chip(TrendsSheet.compareChipLabel(_coffee)), findsOneWidget);

      // Compare off draws nothing over the chosen habit.
      await press(tester, chip(TrendsSheet.compareChipLabel(_coffee)));
      expect(_chart(tester).lineBarsData, hasLength(3));
      await press(tester, inTrends(find.text(TrendsSheet.compareLabel)));
      expect(_chart(tester).lineBarsData, hasLength(2));
      semantics.dispose();
    });

    testWidgets('stops at ${TrendsSheet.maxCompared} habits', (
      WidgetTester tester,
    ) async {
      _usePhone(tester);
      final List<Vice> five = <Vice>[
        for (int i = 1; i <= 5; i++) _habit('Habit $i', i),
      ];
      await _pump(tester, <ViceActivity>[], vices: five);
      await press(tester, inTrends(find.text(TrendsSheet.compareLabel)));
      for (int i = 2; i <= 4; i++) {
        await press(tester, chip(TrendsSheet.compareChipLabel(five[i - 1])));
      }
      expect(
        tester
            .widget<PillToggle>(chip(TrendsSheet.compareChipLabel(five[4])))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<PillToggle>(chip(TrendsSheet.compareChipLabel(five[1])))
            .onPressed,
        isNotNull,
      );
    });
  });

  group('the week', () {
    testWidgets('names the busiest weekday', (WidgetTester tester) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(0, 2), _daysAgo(1, 1)]);
      expect(
        find.text('Most on ${DateFormat.EEEE(formatLocale).format(_today)}s'),
        findsOneWidget,
      );
      expect(
        find.text(
          'An average week of Coffee, by day and hour, over the last 30 days.',
        ),
        findsOneWidget,
      );
      expect(find.byType(WeekdayGrid), findsOneWidget);
    });

    testWidgets('is left out of an empty range', (WidgetTester tester) async {
      _usePhone(tester);
      await _pump(tester, const <ViceActivity>[]);
      expect(find.byType(WeekdayGrid), findsNothing);
    });
  });

  testWidgets('a failed load says so and retries', (WidgetTester tester) async {
    _usePhone(tester);
    int calls = 0;
    // Retry invalidates the per-user query, so that is what fails here.
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
          offlineProvider.overrideWithValue(const AsyncData(false)),
          trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
          ...habitOverrides(<Vice>[_coffee]),
          viceActivityDayProvider.overrideWith(
            (ref, DateTime day) => const AsyncData(<ViceActivity>[]),
          ),
          viceActivityGraphForUserProvider.overrideWith((ref, key) {
            calls++;
            return Stream<List<ViceActivity>>.error(
              FirebaseException(
                plugin: 'cloud_firestore',
                code: 'permission-denied',
              ),
            );
          }),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: const Homepage(),
          onGenerateRoute: generateRoute,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openTrends(tester);
    expect(find.textContaining('Coffee for this range'), findsOneWidget);
    expect(inTrends(find.text('Retry')), findsOneWidget);
    final int before = calls;
    expect(before, greaterThan(0));

    await tester.tap(inTrends(find.text('Retry')));
    await tester.pumpAndSettle();
    expect(calls, greaterThan(before));
  });

  testWidgets('a new range keeps the chart up while it loads, then morphs '
      'into it', (WidgetTester tester) async {
    _usePhone(tester);
    final List<ViceActivity> entries = <ViceActivity>[
      for (int ago = 0; ago < 120; ago++) _daysAgo(ago, 1 + ago % 4),
    ];
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
          offlineProvider.overrideWithValue(const AsyncData(false)),
          trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
          ...habitOverrides(<Vice>[_coffee]),
          viceActivityDayProvider.overrideWith(
            (ref, DateTime day) => const AsyncData(<ViceActivity>[]),
          ),
          // As Firestore answers: a new range's query starts with no value.
          viceActivityGraphForUserProvider.overrideWith(
            (ref, key) => Stream<List<ViceActivity>>.fromFuture(
              Future<List<ViceActivity>>.delayed(
                const Duration(milliseconds: 48),
                () => inRange(entries)(key.query).requireValue,
              ),
            ),
          ),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: const Homepage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await openTrends(tester);
    expect(_totals(tester), hasLength(30));

    await tester.tap(inTrends(find.text('90D')));
    final Set<int> lengths = <int>{};
    for (int i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16));
      expect(find.byType(TrendsChart), findsOneWidget, reason: 'frame $i');
      lengths.add(_totals(tester).length);
    }
    await tester.pumpAndSettle();

    expect(lengths, containsAll(<int>[30, RangeMorph.samples, 90]));
    expect(_totals(tester), hasLength(90));
  });

  group('spend, Health and triggers', () {
    testWidgets('a priced habit charts its spend in money', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      final Vice priced = Vice(
        id: 'coffee',
        name: 'Coffee',
        unit: Unit.drink,
        ownerID: ownerID,
        createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, 1)),
        archived: false,
        costPerUnit: 0.5,
        currency: 'GBP',
      );
      await _pump(
        tester,
        <ViceActivity>[_daysAgo(0, 4)],
        vices: <Vice>[priced],
      );
      expect(_totals(tester).last, 4);

      await _tapText(tester, TrendsSheet.spendLabel);
      expect(_totals(tester).last, 2);
      expect(
        _axisLabels(tester, dates: false).map(_label),
        everyElement(startsWith('£')),
      );
      final SemanticsData chart = find.semantics
          .byLabel(RegExp('^Daily spend on Coffee'))
          .evaluate()
          .single
          .getSemanticsData();
      expect(chart.label, contains('£2.00 in all'));
      expect(chart.value, startsWith('Today, £2.00'));
      semantics.dispose();
    });

    testWidgets('an unpriced habit offers no spend', (
      WidgetTester tester,
    ) async {
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[_daysAgo(0, 4)]);
      expect(inTrends(find.text(TrendsSheet.spendLabel)), findsNothing);
    });

    testWidgets(
      'draws a Health measure under the habit line on its own scale',
      (WidgetTester tester) async {
        final SemanticsHandle semantics = tester.ensureSemantics();
        _usePhone(tester);
        await _pumpWithHealth(tester, <DailyOutcome>[
          DailyOutcome(_today, 'restingHeartRate', 60),
          DailyOutcome(addDays(_today, -2), 'restingHeartRate', 64),
        ]);
        expect(_chart(tester).lineBarsData, hasLength(2));

        await _tapText(tester, TrendsSheet.healthLabel);
        expect(
          inTrends(find.text('Resting heart rate')),
          findsAtLeastNWidgets(1),
        );
        final LineChartData data = _chart(tester);
        expect(data.lineBarsData, hasLength(3));
        final List<FlSpot> under = data.lineBarsData.first.spots;
        expect(under.last.y, closeTo(data.maxY * 0.1, 1e-9));
        expect(under[under.length - 2], FlSpot.nullSpot);
        expect(under[under.length - 3].y, closeTo(data.maxY * 0.9, 1e-9));
        // The habit's own line is still the one the cursor follows.
        expect(data.lineBarsData[1].spots.last.y, 2);

        final SemanticsData chart = find.semantics
            .byLabel(RegExp('^Daily totals of Coffee'))
            .evaluate()
            .single
            .getSemanticsData();
        expect(
          chart.label,
          endsWith(' Under it, Resting heart rate, from 60.0 bpm to 64.0 bpm.'),
        );
        expect(chart.value, endsWith('; Resting heart rate 60.0 bpm'));
        semantics.dispose();
      },
      variant: TargetPlatformVariant.only(TargetPlatform.iOS),
    );

    testWidgets('break tagged entries down by area, with the chart\'s cursor', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      _usePhone(tester);
      await _pump(tester, <ViceActivity>[
        fakeActivity(
          _coffee.id,
          1,
          _today.add(const Duration(hours: 9)),
          triggers: <String>['work/meeting'],
        ),
        fakeActivity(
          _coffee.id,
          1,
          _today.add(const Duration(hours: 10)),
          triggers: <String>['feeling/bored'],
        ),
        fakeActivity(
          _coffee.id,
          1,
          addDays(_today, -1).add(const Duration(hours: 9)),
          triggers: <String>['work/deadline'],
        ),
      ]);
      final Finder card = inTrends(find.text(TrendsSheet.triggersTitle));
      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      expect(card, findsOneWidget);

      final FinderBase<SemanticsNode> bars = find.semantics.byLabel(
        RegExp('^What set off Coffee'),
      );
      SemanticsData data() => bars.evaluate().single.getSemanticsData();
      expect(
        data().label,
        contains('3 tagged entries. Work or study 67%, Feeling 33%.'),
      );
      expect(data().value, 'Today, 2 tagged: Work or study 50%, Feeling 50%');

      tester.semantics.decrease(bars);
      await tester.pumpAndSettle();
      expect(data().value, endsWith(', 1 tagged: Work or study 100%'));
      final SemanticsData chart = find.semantics
          .byLabel(RegExp('^Daily totals of Coffee'))
          .evaluate()
          .single
          .getSemanticsData();
      expect(chart.value, isNot(startsWith('Today')));
      semantics.dispose();
    });
  });
}

Future<void> _pumpWithHealth(
  WidgetTester tester,
  List<DailyOutcome> values,
) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
        offlineProvider.overrideWithValue(const AsyncData(false)),
        trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
        healthStateProvider.overrideWith((ref) async => HealthReady(values)),
        ...trendsOverrides(<Vice>[
          _coffee,
        ], inRange(<ViceActivity>[_daysAgo(0, 2), _daysAgo(2, 1)])),
      ],
      child: MaterialApp(
        theme: appTheme(Brightness.light),
        home: const Homepage(),
        onGenerateRoute: generateRoute,
      ),
    ),
  );
  await tester.pumpAndSettle();
  await openTrends(tester);
}
