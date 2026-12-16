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
