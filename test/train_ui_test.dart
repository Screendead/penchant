import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/train/ui/train_ui.dart';

// What the kit promises and a picture cannot show: the stepper never leaves
// its list, small buttons keep a full target, loops hold under reduce motion,
// and rows that sit side by side stack at large text.
Widget _host(Widget child, {bool still = false, double textScale = 1}) =>
    MaterialApp(
      theme: appTheme(Brightness.light),
      home: Builder(
        builder: (BuildContext context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: still,
            textScaler: TextScaler.linear(textScale),
          ),
          child: Scaffold(body: Center(child: child)),
        ),
      ),
    );

void main() {
  group('TrainSnapStepper', () {
    const List<String> loads = <String>['10', '12.5', '15'];

    testWidgets('steps by its buttons and stops at both ends', (
      WidgetTester tester,
    ) async {
      int index = 1;
      Widget build() => _host(
        StatefulBuilder(
          builder: (BuildContext context, StateSetter setState) =>
              TrainSnapStepper(
                values: loads,
                index: index,
                unit: 'kg',
                label: 'Load',
                onChanged: (int i) => setState(() => index = i),
              ),
        ),
        still: true,
      );
      await tester.pumpWidget(build());
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(index, 2);
      await tester.tap(find.byTooltip('More'));
      await tester.pumpAndSettle();
      expect(index, 2);
      await tester.tap(find.byTooltip('Less'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Less'));
      await tester.pumpAndSettle();
      expect(index, 0);
      await tester.tap(find.byTooltip('Less'));
      await tester.pumpAndSettle();
      expect(index, 0);
    });

    testWidgets('a drag moves one value for each 36 pt and clamps', (
      WidgetTester tester,
    ) async {
      int index = 0;
      await tester.pumpWidget(
        _host(
          StatefulBuilder(
            builder: (BuildContext context, StateSetter setState) =>
                TrainSnapStepper(
                  values: loads,
                  index: index,
                  onChanged: (int i) => setState(() => index = i),
                ),
          ),
          still: true,
        ),
      );
      final TestGesture drag = await tester.startGesture(
        tester.getCenter(find.byType(TrainSnapStepper)),
      );
      // Past the drag slop, then 40 pt at a time.
      await drag.moveBy(const Offset(-30, 0));
      await tester.pump();
      await drag.moveBy(const Offset(-40, 0));
      await tester.pump();
      expect(index, 1);
      await drag.moveBy(const Offset(-200, 0));
      await tester.pump();
      expect(index, 2);
      await drag.up();
      await tester.pumpAndSettle();
    });

    testWidgets('reads as one adjustable value', (WidgetTester tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _host(
          TrainSnapStepper(
            values: loads,
            index: 1,
            unit: 'kg',
            label: 'Load',
            onChanged: (_) {},
          ),
          still: true,
        ),
      );
      final SemanticsNode node = tester.getSemantics(
        find.bySemanticsLabel('Load'),
      );
      final SemanticsData data = node.getSemanticsData();
      expect(data.value, '12.5 kg');
      expect(data.increasedValue, '15');
      expect(data.decreasedValue, '10');
      expect(data.hasAction(SemanticsAction.increase), isTrue);
      expect(data.hasAction(SemanticsAction.decrease), isTrue);
      expect(
        tester.getSemantics(
          find.descendant(
            of: find.byTooltip('More'),
            matching: find.byType(InkWell),
          ),
        ),
        matchesSemantics(
          tooltip: 'More',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      handle.dispose();
    });
  });

  testWidgets('a 36 pt round button is hit across 44 pt', (
    WidgetTester tester,
  ) async {
    int taps = 0;
    await tester.pumpWidget(
      _host(
        TrainRoundButton(
          icon: const StrokeIcon(DialGlyph.close),
          tooltip: 'Close',
          size: 36,
          onPressed: () => taps++,
        ),
      ),
    );
    final Rect box = tester.getRect(find.byType(TrainRoundButton));
    expect(box.size, const Size(44, 44));
    await tester.tapAt(box.topLeft + const Offset(2, 22));
    expect(taps, 1);
  });

  testWidgets(
    'a loop runs, and holds at its resting value when motion is off',
    (WidgetTester tester) async {
      final List<double> seen = <double>[];
      Widget loop({required bool still}) => _host(
        TrainLoop(
          period: const Duration(seconds: 2),
          rest: 0.5,
          builder: (BuildContext context, double t, Widget? child) {
            seen.add(t);
            return const SizedBox.square(dimension: 10);
          },
        ),
        still: still,
      );
      await tester.pumpWidget(loop(still: false));
      await tester.pump(const Duration(seconds: 1));
      expect(seen.last, closeTo(0.5, 0.05));
      await tester.pump(const Duration(milliseconds: 500));
      expect(seen.last, closeTo(0.75, 0.05));

      seen.clear();
      await tester.pumpWidget(loop(still: true));
      await tester.pump(const Duration(seconds: 1));
      expect(seen, everyElement(0.5));
      expect(tester.hasRunningAnimations, isFalse);
    },
  );

  testWidgets('even chips share the row, and wrap as pills at large text', (
    WidgetTester tester,
  ) async {
    Widget chips(double scale) => _host(
      Padding(
        padding: const EdgeInsets.all(16),
        child: TrainChoiceChips<int>(
          options: const <(int, String)>[
            (0, 'Too easy'),
            (1, 'About right'),
            (2, 'Too hard'),
          ],
          selected: const <int>{1},
          even: true,
          onTap: (_) {},
        ),
      ),
      textScale: scale,
    );
    await tester.pumpWidget(chips(1));
    final double first = tester.getSize(find.text('Too easy')).height;
    expect(
      tester.getTopLeft(find.text('Too easy')).dy,
      tester.getTopLeft(find.text('Too hard')).dy,
    );
    await tester.pumpWidget(chips(2));
    // One line each: no word is broken to fit a third of the row.
    expect(tester.getSize(find.text('About right')).height, first * 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a title follows the text size to 1.5 times, a numeral to 1.3', (
    WidgetTester tester,
  ) async {
    Future<(double, double)> heights(double scale) async {
      await tester.pumpWidget(
        _host(
          const Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TrainTitle('Today'),
              TrainNumeral('42', size: TrainNumeralSize.l),
            ],
          ),
          textScale: scale,
        ),
      );
      return (
        tester.getSize(find.text('Today')).height,
        tester.getSize(find.byType(TrainNumeral)).height,
      );
    }

    final (double title, double numeral) = await heights(1);
    final (double titleBig, double numeralBig) = await heights(3);
    expect(titleBig / title, closeTo(TrainTypeScale.titleMaxScale, 0.05));
    expect(numeralBig / numeral, closeTo(TrainTypeScale.numeralMaxScale, 0.05));
  });

  testWidgets('a labelled ring reads as its label alone', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(
      _host(
        TrainRing.sweep(
          value: 0.4,
          hue: TrainPalette.light.tide,
          semanticsLabel: 'Rest, 41 seconds left',
          child: const TrainNumeral('0:41'),
        ),
        still: true,
      ),
    );
    expect(find.bySemanticsLabel('Rest, 41 seconds left'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('0:41')), findsNothing);
    handle.dispose();
  });

  testWidgets('with motion off a count-up shows its final number at once', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(const TrainCountUp(value: 660, from: 640), still: true),
    );
    expect(find.text('660'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  test('zones break at 60, 70, 80 and 90 % of maximum', () {
    expect(trainZoneOf(0.2), 1);
    expect(trainZoneOf(0.599), 1);
    expect(trainZoneOf(0.6), 2);
    expect(trainZoneOf(0.7), 3);
    expect(trainZoneOf(0.8), 4);
    expect(trainZoneOf(0.9), 5);
    expect(trainZoneOf(1.2), 5);
  });
}
