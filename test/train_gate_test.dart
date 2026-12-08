import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/train/gate.dart';
import 'package:tracker/train/model.dart';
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

  testWidgets('a scored item asks the follow-ups, then the walk to pace at', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    GateResult? done;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            children: <Widget>[
              TrainGate(
                firstRun: true,
                onDone: (GateResult r, {required returnConfirmed}) => done = r,
              ),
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

    Future<void> answer(String label) async {
      await tap(find.text(label).last);
      await tap(find.text(TrainGate.next));
    }

    await tap(find.text(TrainGate.introAction));
    for (final GateQuestion q in gateQuestions) {
      if (q.id == 'C1') break;
      expect(find.text(q.text), findsOneWidget);
      if (q.kind == GateAnswerKind.yesNo) {
        await answer('No');
      } else {
        final int i = q.id == 'B3' ? 2 : 0;
        await tap(find.text(gateFrequencyLabels[i]));
        await answer(gateSeverityLabels[i]);
      }
    }
    expect(find.text(gateWorseFor.text), findsOneWidget);
    await answer(gateWorseFor.choices[2]);
    expect(find.text(gateWorseFrom.text), findsOneWidget);
    await answer(gateWorseFrom.choices[3]);
    expect(find.text(gateWalkedWell.text), findsOneWidget);
    await answer('Yes');
    await answer('No');
    expect(find.text(gatePacingFrom.text), findsOneWidget);
    await answer(gatePacingFrom.choices[3]);
    await tap(
      find.text(TrainGate.actionLabel(GateOutcome.pacing, firstRun: true)),
    );
    expect(done?.outcome, GateOutcome.pacing);
    expect(done?.pacingMinutes, 30);
  });
}
