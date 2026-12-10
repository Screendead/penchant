import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/train/bounds.dart';
import 'package:tracker/train/coach/actions.dart';
import 'package:tracker/train/player/breach_flow.dart';
import 'package:tracker/train/player/breach_overlay.dart';

// What the pictures of the breach panel cannot show: that nothing beneath it
// can be touched or heard, what a screen reader is told, and which call each
// button makes.

class _Clock {
  DateTime t = DateTime(2026, 12, 9, 18);
  DateTime call() => t;
}

class _Doer implements BreachDoer {
  _Doer([this.coolNext = CoolNext.cooldown]);

  @override
  final CoolNext coolNext;
  final List<String> did = <String>[];

  @override
  void fix(Breach breach) => did.add('fix');
  @override
  void carryOn(Breach breach, {required bool loosen}) => did.add('carry on');
  @override
  void skip(Breach breach) => did.add('skip');
  @override
  void cooldown(Breach breach) => did.add('cooldown');
  @override
  void end(Breach breach) => did.add('end');
}

const Breach _high = Breach(
  kind: BreachKind.hrHigh,
  step: 2,
  value: 152,
  low: 111,
  high: 130,
  count: 1,
  outside: Duration(seconds: 40),
);

const Breach _heavy = Breach(
  kind: BreachKind.kgHigh,
  step: 1,
  value: 61,
  low: 14.4,
  high: 17.6,
  count: 1,
);

class _Setup {
  _Setup(Breach breach, {CoolNext cool = CoolNext.cooldown})
    : doer = _Doer(cool) {
    flow = BreachFlow(
      breach: breach,
      book: BreachBook(),
      doer: doer,
      now: clock.call,
      ask: (Breach _) => answer.future,
      heartShared: true,
      hrMax: 185,
      stopBpm: 176,
    )..start();
  }

  final _Clock clock = _Clock();
  final _Doer doer;
  final Completer<CoachAnswer?> answer = Completer<CoachAnswer?>();
  late final BreachFlow flow;
  int beneath = 0;
  int ended = 0;

  final FocusNode field = FocusNode(debugLabel: 'A set field');

  Widget app({bool panel = true, bool still = false}) => MaterialApp(
    theme: appTheme(Brightness.light),
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            Center(
              child: GestureDetector(
                onTap: () => beneath++,
                child: SizedBox.square(
                  dimension: 400,
                  child: Focus(
                    focusNode: field,
                    child: const Text('The player'),
                  ),
                ),
              ),
            ),
            if (panel) BreachOverlay(flow: flow, onEnd: () => ended++),
          ],
        ),
      ),
    ),
  );

  void decide(BreachVerdict verdict) => answer.complete((
    decide: Decide(verdict: verdict, why: 'Because.'),
    message: null,
    edited: false,
  ));
}

void main() {
  testWidgets('nothing beneath the panel can be touched or heard', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final _Setup s = _Setup(_high);
    await tester.pumpWidget(s.app());
    await tester.pump(const Duration(seconds: 1));

    await tester.tapAt(tester.getCenter(find.text('The player')));
    expect(s.beneath, 0);
    expect(find.bySemanticsLabel('The player'), findsNothing);
    expect(
      find.bySemanticsLabel(RegExp('Heart rate above your range: 152 bpm')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    semantics.dispose();
  });

  testWidgets('a screen reader hears the reading, then each new stage', (
    WidgetTester tester,
  ) async {
    final List<String> heard = <String>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (Object? message) async {
        final Map<Object?, Object?> m = message! as Map<Object?, Object?>;
        if (m['type'] == 'announce') {
          heard.add(
            (m['data']! as Map<Object?, Object?>)['message']! as String,
          );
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
    final _Setup s = _Setup(_high);
    await tester.pumpWidget(s.app());
    await tester.pump(const Duration(seconds: 1));
    expect(heard, hasLength(1));
    expect(heard.single, startsWith('Session paused. Heart rate above'));
    expect(heard.single, contains('152 bpm'));
    expect(heard.single, contains('Asking your coach'));

    // The countdown running is not a change of stage.
    s.clock.t = s.clock.t.add(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
    expect(heard, hasLength(1));

    s.decide(BreachVerdict.carryOn);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(heard, hasLength(2));
    expect(heard.last, 'Your coach says: Carry on. Because.');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('each button makes its own call', (WidgetTester tester) async {
    final _Setup s = _Setup(_heavy);
    await tester.pumpWidget(s.app());
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Is 61 kg right?'), findsOneWidget);

    await tester.tap(find.text(BreachFlow.keepLabel));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(s.flow.panel.stage, BreachStage.asking);
    expect(find.text(BreachFlow.askingLine), findsOneWidget);

    await tester.tap(find.text(BreachFlow.endLabel));
    expect(s.ended, 1);

    s.decide(BreachVerdict.skip);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text(BreachFlow.skipLabel).last);
    await tester.pump(const Duration(seconds: 1));
    expect(s.doer.did, <String>['skip']);
    expect(s.flow.over, isTrue);
    // Closed, it lets touches through until the player takes it away.
    await tester.tapAt(tester.getCenter(find.text('The player')));
    expect(s.beneath, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a cool-down with none ahead offers ending once', (
    WidgetTester tester,
  ) async {
    final _Setup s = _Setup(_high, cool: CoolNext.end);
    await tester.pumpWidget(s.app());
    s.decide(BreachVerdict.cooldown);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(BreachFlow.endLabel), findsOneWidget);
    await tester.tap(find.text(BreachFlow.endLabel));
    expect(s.doer.did, <String>['cooldown']);
    expect(s.ended, 0);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('focus moves into the panel from the player as it opens', (
    WidgetTester tester,
  ) async {
    final _Setup s = _Setup(_heavy);
    await tester.pumpWidget(s.app(panel: false));
    s.field.requestFocus();
    await tester.pump();
    expect(s.field.hasFocus, isTrue);
    await tester.pumpWidget(s.app());
    await tester.pump(const Duration(seconds: 1));
    expect(s.field.hasFocus, isFalse);
    expect(
      FocusManager.instance.primaryFocus?.debugLabel,
      contains('Breach panel'),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('under reduce motion the countdown still runs, a second a time', (
    WidgetTester tester,
  ) async {
    final _Setup s = _Setup(_heavy);
    await tester.pumpWidget(s.app(still: true));
    await tester.pump();
    expect(find.text('Going to your coach in 8 seconds'), findsOneWidget);
    s.clock.t = s.clock.t.add(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Going to your coach in 5 seconds'), findsOneWidget);
    s.flow.keep();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(BreachFlow.askingLine), findsOneWidget);
    // Disposed, it leaves no timer running.
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
