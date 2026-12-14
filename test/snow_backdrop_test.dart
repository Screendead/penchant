import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/widgets/snow_backdrop.dart';

// What the eye cannot see: whether the snow keeps waking the app. Its clock
// runs only while it is falling, motion is allowed and Today is shown.
Widget _snow(
  PenchantTheme theme, {
  bool reduceMotion = false,
  bool shown = true,
}) => MaterialApp(
  theme: appTheme(Brightness.dark, theme),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduceMotion),
    child: TickerMode(enabled: shown, child: const SnowBackdrop()),
  ),
);

SnowPainter? _painter(WidgetTester tester) {
  final Finder paint = find.descendant(
    of: find.byType(SnowBackdrop),
    matching: find.byType(CustomPaint),
  );
  if (paint.evaluate().isEmpty) return null;
  return tester.widget<CustomPaint>(paint).painter as SnowPainter?;
}

void main() {
  testWidgets('falls in Midwinter', (WidgetTester tester) async {
    await tester.pumpWidget(_snow(PenchantTheme.midwinter));
    await tester.pump(const Duration(seconds: 1));
    expect(_painter(tester)!.seconds.value, closeTo(1, 0.05));
  });

  testWidgets('paints nothing in a theme without snow', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_snow(PenchantTheme.paper));
    await tester.pump(const Duration(seconds: 1));
    expect(_painter(tester), isNull);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });

  for (final (String why, Widget app) in <(String, Widget)>[
    ('under reduce motion', _snow(PenchantTheme.midwinter, reduceMotion: true)),
    ('while Today is hidden', _snow(PenchantTheme.midwinter, shown: false)),
  ]) {
    testWidgets('holds still $why', (WidgetTester tester) async {
      await tester.pumpWidget(app);
      await tester.pump(const Duration(seconds: 1));
      expect(_painter(tester)!.seconds.value, 0);
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  }

  testWidgets('stops in the background and picks up on return', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_snow(PenchantTheme.midwinter));
    await tester.pump(const Duration(seconds: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    final double left = _painter(tester)!.seconds.value;
    await tester.pump(const Duration(seconds: 5));
    expect(_painter(tester)!.seconds.value, left);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(_painter(tester)!.seconds.value, closeTo(left + 1, 0.05));
  });
}
