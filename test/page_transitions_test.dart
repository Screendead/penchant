import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/page_transitions.dart';

void main() {
  group('back swipe', () {
    final TargetPlatformVariant iOS = TargetPlatformVariant.only(
      TargetPlatform.iOS,
    );

    Future<NavigatorState> pushed(
      WidgetTester tester,
      Route<void> route,
    ) async {
      final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: navigator,
          theme: appTheme(Brightness.light),
          home: const Scaffold(body: Text('Today')),
        ),
      );
      navigator.currentState!.push(route);
      await tester.pumpAndSettle();
      return navigator.currentState!;
    }

    Route<void> page(String text, {bool fullscreenDialog = false}) =>
        DialPageRoute<void>(
          fullscreenDialog: fullscreenDialog,
          builder: (_) => Scaffold(body: Center(child: Text(text))),
        );

    double left(WidgetTester tester, String text) => tester
        .getTopLeft(
          find.ancestor(of: find.text(text), matching: find.byType(Scaffold)),
        )
        .dx;

    testWidgets('a page that would ask before closing is not swiped away', (
      WidgetTester tester,
    ) async {
      await pushed(
        tester,
        DialPageRoute<void>(
          builder: (_) => const PopScope<void>(
            canPop: false,
            child: Scaffold(body: Center(child: Text('Unsaved'))),
          ),
        ),
      );
      await tester.dragFrom(const Offset(5, 300), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Unsaved'), findsOneWidget);
      expect(left(tester, 'Unsaved'), 0);
    }, variant: iOS);

    testWidgets('a fullscreen dialog is not swiped away', (
      WidgetTester tester,
    ) async {
      await pushed(tester, page('Form', fullscreenDialog: true));
      await tester.dragFrom(const Offset(5, 300), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Form'), findsOneWidget);
    }, variant: iOS);

    testWidgets('a pop in code mid drag pops one page', (
      WidgetTester tester,
    ) async {
      final NavigatorState navigator = await pushed(tester, page('Habits'));
      navigator.push(page('Entries'));
      await tester.pumpAndSettle();
      final TestGesture gesture = await tester.startGesture(
        const Offset(5, 300),
      );
      await gesture.moveBy(const Offset(20, 0));
      await gesture.moveBy(const Offset(50, 0));
      await tester.pump();
      navigator.pop();
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Entries'), findsNothing);
      expect(find.text('Habits'), findsOneWidget);
      expect(left(tester, 'Habits'), 0);
    }, variant: iOS);
  });
}
