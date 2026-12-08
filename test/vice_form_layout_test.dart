import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/vice_form.dart';

import 'fakes.dart';

void main() {
  // An iPhone on its side with the keyboard up leaves the form well under
  // the 200 pt its fields take; it must scroll, not overflow.
  testWidgets('Add Habit scrolls rather than overflows above the keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = const Size(874, 402) * 3;
    tester.view.viewInsets = const FakeViewPadding(bottom: 210 * 3);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: const ViceForm(),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Habit Name'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Category'),
      50,
      scrollable: find.byType(Scrollable).first,
    );
    expect(tester.takeException(), isNull);

    // An own unit brings its singular beside it, still within the width.
    expect(find.byKey(ViceForm.unitSingularKey), findsNothing);
    await tester.enterText(find.byKey(ViceForm.unitLabelKey), 'glasses');
    await tester.pump();
    expect(find.byKey(ViceForm.unitSingularKey), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  // Tests run as neither iOS nor macOS: like the Mac, no label reader.
  testWidgets('no label reader, no Read a label button', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: const ViceForm(),
        ),
      ),
    );
    await tester.pump();
    await tester.scrollUntilVisible(
      find.text(ViceForm.strengthLabel),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(ViceForm.readLabelKey), findsNothing);
  });

  testWidgets('Save on a locked habit says why it cannot save', (tester) async {
    final Vice v = fakeVice('v');
    final Vice locked = Vice(
      id: v.id,
      name: v.name,
      unit: v.unit,
      ownerID: v.ownerID,
      createdAt: v.createdAt,
      archived: false,
      locked: true,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          userProvider.overrideWith((ref) => Stream.value(FakeUser('u'))),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.light),
          home: ViceForm(vice: locked),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text(ViceForm.lockedMessage), findsOneWidget);
  });
}
