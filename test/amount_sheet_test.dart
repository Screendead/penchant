import 'dart:async';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/main.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/vice_activity_editor_page.dart';
import 'package:tracker/widgets/amount_fields.dart';
import 'package:tracker/widgets/record_new_activity_dialog.dart';
import 'package:tracker/writes/log_one.dart';

import 'fake_writes.dart';
import 'fakes.dart';

final DateTime _now = DateTime(2026, 11, 5, 18, 30);

final Vice _coffee = Vice(
  id: 'coffee',
  name: 'Coffee',
  unit: Unit.drink,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, 1)),
  archived: false,
);

Finder get _quantity =>
    find.widgetWithText(TextFormField, AmountFields.quantityLabel);

String _shownQuantity(WidgetTester tester) =>
    tester.widget<TextFormField>(_quantity).controller!.text;

Future<void> _open(
  WidgetTester tester,
  FakeTrackerWrites writes, {
  String? initialViceID,
  Widget? page,
  Map<String, double> storedTypicals = const <String, double>{},
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...habitOverrides(<Vice>[_coffee], storedTypicals: storedTypicals),
        trackerWritesProvider.overrideWithValue(writes),
        memoryJournal(),
        userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
        viceActivityProvider.overrideWith(
          (ref, String id) => AsyncData(fakeActivity('coffee', 3, _now)),
        ),
      ],
      child: MaterialApp(
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child!,
        ),
        home: Scaffold(
          body: Consumer(
            builder: (BuildContext context, WidgetRef ref, _) {
              ref.watch(userProvider);
              return TextButton(
                onPressed: () => page == null
                    ? RecordNewActivityDialog.show(
                        context,
                        initialViceID: initialViceID,
                      )
                    : Navigator.of(
                        context,
                      ).push(MaterialPageRoute<void>(builder: (_) => page)),
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  late FakeTrackerWrites writes;

  setUp(() {
    writes = FakeTrackerWrites();
  });

  testWidgets('a drag cannot close the sheet while it saves', (tester) async {
    await withClock(Clock.fixed(_now), () async {
      writes.respond = (_) => Completer<void>().future;
      await _open(tester, writes, initialViceID: _coffee.id);
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.ensureVisible(find.byKey(RecordNewActivityDialog.submitKey));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(RecordNewActivityDialog.submitKey));
      await tester.pump();
      await tester.drag(
        find.text('Coffee'),
        const Offset(0, 500),
        warnIfMissed: false,
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(RecordNewActivityDialog), findsOneWidget);
      expect(writes.writes, hasLength(1));
      // The save outlasts its timeout, so the sheet closes as queued.
      await tester.pump(const Duration(seconds: 11));
      await tester.pumpAndSettle();
      expect(find.byType(RecordNewActivityDialog), findsNothing);
      await tester.pump(const Duration(seconds: 10));
    });
  });

  testWidgets('the editor steps the stored amount and saves it', (
    tester,
  ) async {
    final String id = fakeActivity('coffee', 3, _now).id;
    await _open(
      tester,
      writes,
      page: ViceActivityEditorPage(viceID: 'coffee', activityID: id),
    );

    expect(_shownQuantity(tester), '3');
    await tester.tap(find.byTooltip(AmountFields.moreTooltip));
    await tester.pump();
    expect(_shownQuantity(tester), '4');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    await tester.ensureVisible(find.byKey(ViceActivityEditorPage.saveKey));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(ViceActivityEditorPage.saveKey));
    await tester.pumpAndSettle();

    expect(writes.writes.single.op, 'updateActivity');
    expect(writes.writes.single.id, id);
    expect(writes.writes.single.fields['quantity'], 4);
  });

  testWidgets("an entry's route opens the editor as the amount sheet, with "
      'its habit and Delete', (tester) async {
    final String id = fakeActivity('coffee', 3, _now).id;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...habitOverrides(<Vice>[_coffee]),
          trackerWritesProvider.overrideWithValue(writes),
          memoryJournal(),
          userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
          viceActivityProvider.overrideWith(
            (ref, String id) => AsyncData(fakeActivity('coffee', 3, _now)),
          ),
        ],
        child: MaterialApp(
          onGenerateRoute: generateRoute,
          home: Scaffold(
            body: Consumer(
              builder: (BuildContext context, WidgetRef ref, _) {
                ref.watch(userProvider);
                return TextButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).pushNamed('/vices/coffee/activities/$id'),
                  child: const Text('open'),
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(
      find.ancestor(
        of: find.byType(ViceActivityEditorPage),
        matching: find.byType(BottomSheet),
      ),
      findsOneWidget,
    );
    expect(find.text('Coffee'), findsOneWidget);
    expect(_shownQuantity(tester), '3');

    FocusManager.instance.primaryFocus?.unfocus();

    await tester.pump();

    await tester.ensureVisible(find.byKey(ViceActivityEditorPage.deleteKey));

    await tester.pump(const Duration(seconds: 1));

    await tester.tap(find.byKey(ViceActivityEditorPage.deleteKey));
    await tester.pumpAndSettle();
    expect(find.byType(ViceActivityEditorPage), findsNothing);
    expect(writes.writes.single.op, 'deleteActivity');
    expect(writes.writes.single.id, id);
    await tester.pump(const Duration(seconds: 10));
  });
}

Finder _iconButton(Finder tooltip) =>
    find.ancestor(of: tooltip, matching: find.byType(IconButton)).first;
