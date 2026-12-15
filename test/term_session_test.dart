// What the eye cannot check in Terminal's coach session
// (lib/design/skin_art/terminal/term_session.dart): what a screen reader
// hears, the size of a target, and Markdown's marks kept out of the words.
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/skin_art/terminal/term_session.dart';

Widget _host(Widget child) => MaterialApp(
  home: Scaffold(body: Center(child: child)),
);

String _shown(WidgetTester tester) => <String>[
  for (final RenderParagraph p in tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  ))
    p.text.toPlainText(),
  for (final EditableText e in tester.widgetList<EditableText>(
    find.byType(EditableText),
  ))
    e.controller.text,
].join('\n');

void main() {
  testWidgets('a bracketed action is a named 44 pt button', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_host(TermAction(label: 'Undo', onTap: () {})));
    expect(tester.getSize(find.byType(TermAction)).height, 44);
    expect(
      tester.getSize(find.byType(TermAction)).width,
      greaterThanOrEqualTo(44),
    );
    expect(
      tester.getSemantics(find.byType(TermAction)),
      matchesSemantics(
        label: 'Undo',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
        isFocusable: true,
      ),
    );
  });

  testWidgets('words being typed are read out whole', (
    WidgetTester tester,
  ) async {
    const String words = 'Keep it. One question while you are here.';
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_host(const TermOutput(words, typed: true)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.bySemanticsLabel(words), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(_shown(tester), contains(words));
    semantics.dispose();
  });

  testWidgets('Markdown marks are set, not shown; an open fence is code', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _host(
        const TermOutput(
          '## Week\n\nYou are **two** in, *easy*.\n\n- one\n- two\n\n'
          '```\nThu  40 min',
        ),
      ),
    );
    final String shown = _shown(tester);
    expect(shown, isNot(contains('**')));
    expect(shown, isNot(contains('```')));
    expect(shown, contains('You are two in, easy.'));
    expect(shown, contains('Thu  40 min'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('plain words pass through as they are', (
    WidgetTester tester,
  ) async {
    const String words = 'Split squats replace the lunges, 3 * 4 sets.';
    await tester.pumpWidget(_host(const TermOutput(words)));
    expect(_shown(tester), contains(words));
  });
}
