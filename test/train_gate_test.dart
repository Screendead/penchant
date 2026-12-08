import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/train/gate.dart';
import 'package:tracker/train/train_gate.dart';

void main() {
  // On a phone the scale questions are taller than the screen. Next sits at
  // the bottom; the question after it must open at its title, or it reads as
  // the same question with its answers cleared.
  testWidgets('Next on a scrolled-down question shows the next title', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: <Widget>[
              TrainGate(onDone: (_, {required returnConfirmed}) {}),
            ],
          ),
        ),
      ),
    );

    Future<void> tap(Finder f) async {
      await tester.ensureVisible(f);
      await tester.pumpAndSettle();
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    final int total = gateQuestions.length;
    for (int i = 1; i < total; i++) {
      final GateQuestion q = gateQuestions[i - 1];
      if (q.kind == GateAnswerKind.yesNo) {
        await tap(find.text('No'));
      } else {
        await tap(find.text(gateFrequencyLabels.first));
        await tap(find.text(gateSeverityLabels.first));
      }
      await tap(find.text(TrainGate.next));
      final Rect title = tester.getRect(
        find.text('Question ${i + 1} of $total'),
      );
      expect(title.top, greaterThanOrEqualTo(0), reason: 'question ${i + 1}');
      expect(title.bottom, lessThanOrEqualTo(600), reason: 'question ${i + 1}');
    }
  });
}
