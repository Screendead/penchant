// Settings > Food > Children through the page: a new child is saved sealed
// through the store with what was entered, and "dairy" typed under other
// allergies is the milk allergy.

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/settings/children_pages.dart';
import 'package:tracker/writes/rejected_writes.dart';
import 'package:tracker/writes/tracker_writes.dart';

import 'fakes.dart';

class _Store implements DependentStore {
  final List<DependentWrite> writes = <DependentWrite>[];

  @override
  Stream<List<LoggedDependent>> watch(String uid) =>
      Stream<List<LoggedDependent>>.value(const <LoggedDependent>[]);

  @override
  String newId() => 'child1';

  @override
  Future<SentWrite> write(String uid, DependentWrite change) async {
    writes.add(change);
    return SentWrite(
      Future<void>.value(),
      collection: 'dependents',
      id: change.id,
      op: WriteOp.create,
    );
  }
}

class _Rejected extends RejectedWrites {
  @override
  List<RejectedWrite> build() => const <RejectedWrite>[];

  @override
  Future<bool> settle(SentWrite write, String what) async => true;

  @override
  void Function(Object) reporter(
    String what, {
    String? creates,
    String? changes,
  }) => (_) {};
}

void main() {
  testWidgets('a new child is saved with what was entered', (tester) async {
    tester.view.physicalSize = const Size(390, 3000) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final _Store store = _Store();
    await withClock(Clock.fixed(DateTime(2026, 12, 9, 12)), () async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            userProvider.overrideWith(
              (ref) => Stream<FakeUser>.value(FakeUser('u')),
            ),
            dependentStoreProvider.overrideWithValue(store),
            rejectedWritesProvider.overrideWith(_Rejected.new),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light),
            // The app keeps the signed-in user watched; the page reads it.
            home: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                ref.watch(userProvider);
                return const ChildEditPage();
              },
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.enterText(find.byKey(ChildEditPage.nameField), 'Robin');
      await tester.enterText(
        find.widgetWithText(TextField, ChildrenWords.others),
        'dairy, sesame',
      );
      await tester.tap(find.text(ChildrenWords.born));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.textContaining('12 months'), findsOne);
      expect(
        find.descendant(
          of: find.byKey(ChildEditPage.snacksRow),
          matching: find.text('2'),
        ),
        findsOne,
      );
      await tester.tap(find.byKey(ChildEditPage.saveButton));
      await tester.pumpAndSettle();
    });
    final DependentWrite w = store.writes.single;
    expect(w.creates, isTrue);
    expect(w.id, 'child1');
    final Dependent d = w.entry!;
    expect(d.name, 'Robin');
    expect(d.born, DateTime(2025, 12, 9));
    expect(d.eats, isTrue);
    // Untouched, the snacks follow the default by age.
    expect(d.snacks, isNull);
    expect(d.nameToCoach, isFalse);
    expect(d.allergicToMilk, isTrue);
    expect(d.allergies.map((ChildAllergyEntry a) => a.name), <String>[
      'milk',
      'sesame',
    ]);
  });
}
