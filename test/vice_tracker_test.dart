import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/widgets/urge_note_fields.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/free_text_triggers.dart';
import 'package:tracker/data/dial_layout.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/dial_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/insights/last_night.dart';
import 'package:tracker/manage_data.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/providers/habit_summary_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/vice_tracker.dart';
import 'package:tracker/widgets/day_dial.dart';
import 'package:tracker/widgets/day_picker.dart';
import 'package:tracker/widgets/last_night_line.dart';
import 'package:tracker/widgets/log_fan.dart';
import 'package:tracker/widgets/record_new_activity_dialog.dart';
import 'package:tracker/widgets/tally_row.dart';
import 'package:tracker/widget_bridge/entry_prompt.dart';
import 'package:tracker/widget_bridge/log_queue.dart';
import 'package:tracker/widget_bridge/widget_bridge.dart';
import 'package:tracker/data/queued_log.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/widgets/trigger_picker.dart';
import 'package:tracker/widgets/what_was_going_on_sheet.dart';
import 'package:tracker/writes/log_one.dart';
import 'package:tracker/writes/settle_write.dart';
import 'package:tracker/writes/what_was_going_on.dart';

import 'fake_sealer.dart';
import 'fake_widget_bridge.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'last_night_fakes.dart';

const HabitMark _mark = HabitMark(0);

Finder _button(String tooltip) => find.byTooltip(tooltip);

// Logs one of [vice] through the Log button: its fan, then the habit's wedge,
// whose label is what a tap hits.
Future<void> _logOne(WidgetTester tester, Vice vice) async {
  await tester.tap(find.byType(LogButton));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(
    find.descendant(
      of: find.byKey(ValueKey<String>('fan-wedge-${vice.id}')),
      matching: find.text(vice.name),
    ),
  );
}

bool _enabled(WidgetTester tester, String tooltip) =>
    tester
        .widget<IconButton>(
          find.ancestor(
            of: _button(tooltip),
            matching: find.byType(IconButton),
          ),
        )
        .onPressed !=
    null;

// Each habit's total as its tally row shows it, by name.
Map<String, num?> _tallies(WidgetTester tester) => <String, num?>{
  for (final TallyRow row in tester.widgetList<TallyRow>(find.byType(TallyRow)))
    row.vice.name: row.total,
};

String? _summary(WidgetTester tester) =>
    tester.widget<DayDial>(find.byType(DayDial)).semanticsLabel;

Vice _habit(String id, {Unit unit = Unit.drink, bool archived = false}) => Vice(
  id: id,
  name: id,
  unit: unit,
  ownerID: ownerID,
  createdAt: fakeVice(id).createdAt,
  archived: archived,
);

List<Override> _today(
  List<Vice> vices,
  List<ViceActivity> Function(DateTime day) activities, {
  FakeTrackerWrites? writes,
  bool offline = false,
}) => <Override>[
  ...habitOverrides(vices),
  userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
  offlineProvider.overrideWith((ref) => Stream.value(offline)),
  trackerWritesProvider.overrideWithValue(writes ?? FakeTrackerWrites()),
  memoryJournal(),
  viceActivityDayProvider.overrideWith(
    (ref, DateTime day) => AsyncData(activities(day)),
  ),
];

// Tall enough that every tally sits above the Trends peek.
void _useTallView(WidgetTester tester) {
  tester.view.physicalSize = Size(
    tester.view.physicalSize.width,
    1000 * tester.view.devicePixelRatio,
  );
  addTearDown(tester.view.resetPhysicalSize);
}

// The habit list, loading until a test loads it.
class _VicesSlot extends Notifier<AsyncValue<List<Vice>>> {
  @override
  AsyncValue<List<Vice>> build() => const AsyncLoading<List<Vice>>();

  void load(List<Vice> vices) => state = AsyncData<List<Vice>>(vices);
}

final _vicesSlot = NotifierProvider<_VicesSlot, AsyncValue<List<Vice>>>(
  _VicesSlot.new,
);

Future<void> _pumpApp(
  WidgetTester tester,
  List<Override> overrides,
  Widget home, {
  RouteFactory? onGenerateRoute,
}) async {
  _useTallView(tester);
  await tester.pumpWidget(
    ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        // The app's root watches the user, as here, before any write.
        home: Consumer(
          builder: (BuildContext context, WidgetRef ref, _) {
            ref.watch(userProvider);
            return Scaffold(body: home);
          },
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

// The day picker's word; the bar has one of the same.
Finder _picked(String word) =>
    find.descendant(of: find.byType(DayPicker), matching: find.text(word));

void main() {
  final DateTime today = startOfDay(DateTime.now());

  group('day navigation', () {
    final Vice coffee = fakeVice('coffee');
    final List<Vice> vices = [coffee, fakeVice('beer'), fakeVice('cigarettes')];

    List<Override> overrides() => [
      ...habitOverrides(vices),
      viceActivityDayProvider.overrideWith((ref, DateTime day) {
        final int daysAgo = daysBetween(day, today);

        if (daysAgo == 2) {
          return const AsyncLoading();
        }

        return AsyncData([
          fakeActivity(
            coffee.id,
            daysAgo + 1,
            day.add(const Duration(hours: 9)),
          ),
        ]);
      }),
    ];

    testWidgets('a day whose data never arrives does not freeze controls', (
      WidgetTester tester,
    ) async {
      await _pumpApp(tester, overrides(), const Homepage());

      await tester.tap(_button('Previous day'));
      await tester.pump();
      await tester.tap(_button('Previous day'));
      await tester.pump();

      final DateTime twoAgo = addDays(today, -2);
      expect(find.text(dayWord(twoAgo, today)), findsOneWidget);
      expect(_tallies(tester)['coffee'], isNull);
      expect(_summary(tester), isNull);
      expect(_enabled(tester, 'Previous day'), isTrue);
      expect(_enabled(tester, 'Next day'), isTrue);

      await tester.tap(_button('Next day'));
      await tester.pump();
      await tester.pump();

      expect(find.text('Yesterday'), findsOneWidget);
      expect(_tallies(tester)['coffee'], 2);
      await tester.pumpAndSettle();
    });
  });

  group('the dial', () {
    final Vice coffee = _habit('Coffee');
    final Vice tea = _habit('Tea', unit: Unit.time);
    final Vice old = _habit('Sugar', unit: Unit.item, archived: true);

    testWidgets("a pending bead's rim keeps turning without rebuilding the "
        'dial', (WidgetTester tester) async {
      await _pumpApp(
        tester,
        _today(
          [coffee],
          (DateTime day) => [
            ViceActivity(
              id: 'queued',
              viceID: coffee.id,
              quantity: 1,
              ownerID: ownerID,
              createdAt: Timestamp.fromDate(
                today.add(const Duration(hours: 1)),
              ),
              pending: true,
            ),
          ],
        ),
        const Homepage(),
      );
      // Past the day's sweep and the bead's spring.
      await tester.pump(const Duration(seconds: 3));
      await tester.pump(const Duration(milliseconds: 16));

      CustomPainter beads() => tester
          .widget<CustomPaint>(
            find.byWidgetPredicate(
              (Widget w) =>
                  w is CustomPaint &&
                  w.painter.runtimeType.toString() == '_BeadsPainter',
            ),
          )
          .painter!;
      final CustomPainter before = beads();
      for (int i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        expect(tester.binding.hasScheduledFrame, isTrue);
      }
      expect(identical(beads(), before), isTrue);
    });

    testWidgets('is one node saying the day, each total and the first and '
        'last entry', (WidgetTester tester) async {
      final DateTime first = today.add(const Duration(hours: 8, minutes: 5));
      final DateTime last = today.add(const Duration(hours: 20, minutes: 50));
      await _pumpApp(
        tester,
        _today(
          [coffee, tea, old],
          (DateTime day) => [
            fakeActivity(coffee.id, 2, first),
            fakeActivity(old.id, 4, today.add(const Duration(hours: 9))),
            fakeActivity(coffee.id, 1, last),
          ],
        ),
        const Homepage(),
      );

      String time(DateTime t) => formatTime(t, alwaysUse24HourFormat: false);
      expect(
        _summary(tester),
        'Today, ${dayPillDate(today, today)}. Coffee 3 drinks, Tea 0 times. '
        'First entry ${time(first)}, last ${time(last)}.',
      );
      // The archived habit's entry is neither drawn nor counted.
      expect(find.text('2 entries'), findsOneWidget);
      expect(_tallies(tester).keys, ['Coffee', 'Tea']);
      await tester.pumpAndSettle();
    });

    // 30 Coffee entries from 08:00 two minutes apart, 19 Tea from 10:00 three
    // apart and one Coffee at 14:00: 50 in all, over the merge threshold.
    List<ViceActivity> dense(DateTime day, {int coffeeAtEight = 30}) =>
        <ViceActivity>[
          for (int i = 0; i < coffeeAtEight; i++)
            fakeActivity(coffee.id, 1, day.add(Duration(minutes: 480 + 2 * i))),
          for (int i = 0; i < 19; i++)
            fakeActivity(tea.id, 1, day.add(Duration(minutes: 600 + 3 * i))),
          fakeActivity(coffee.id, 2, day.add(const Duration(hours: 14))),
        ];

    testWidgets('a screen reader opens the latest entry from an arc, and any '
        'entry from its actions', (WidgetTester tester) async {
      final List<String?> pushed = <String?>[];
      await _pumpApp(
        tester,
        _today([coffee, tea], (DateTime day) => dense(day)),
        const Homepage(),
        onGenerateRoute: (RouteSettings settings) {
          pushed.add(settings.name);
          return MaterialPageRoute<void>(builder: (_) => const SizedBox());
        },
      );
      await tester.pumpAndSettle();
      final SemanticsHandle semantics = tester.ensureSemantics();

      String time(int h) => formatTime(
        today.add(Duration(hours: h)),
        alwaysUse24HourFormat: false,
      );
      final FinderBase<SemanticsNode> arc = find.semantics.byLabel(
        '30 entries from ${time(8)} to ${time(9)}: Coffee 30 drinks',
      );
      final SemanticsData data = arc.evaluate().single.getSemanticsData();
      expect(data.flagsCollection.isButton, isTrue);
      expect(data.hint, DayDial.arcHint);
      expect(data.customSemanticsActionIds, hasLength(30));

      tester.semantics.tap(arc);
      await tester.pumpAndSettle();
      tester.state<NavigatorState>(find.byType(Navigator)).pop();
      await tester.pumpAndSettle();

      final ViceActivity half = fakeActivity(
        coffee.id,
        1,
        today.add(const Duration(minutes: 510)),
      );
      tester.semantics.customAction(
        arc,
        CustomSemanticsAction(
          label: DayDial.beadLabel(
            DialEntry(
              id: half.id,
              vice: coffee,
              mark: _mark,
              quantity: 1,
              at: half.createdAt.toDate(),
            ),
            alwaysUse24Hour: false,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final ViceActivity latest = fakeActivity(
        coffee.id,
        1,
        today.add(const Duration(minutes: 538)),
      );
      expect(pushed, [
        '/vices/${coffee.id}/activities/${latest.id}',
        '/vices/${coffee.id}/activities/${half.id}',
      ]);
      semantics.dispose();
    });

    testWidgets('under reduce motion, nothing sweeps or springs', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: _today(
            [coffee],
            (DateTime day) => [
              fakeActivity(coffee.id, 1, day.add(const Duration(hours: 1))),
            ],
          ),
          child: const MediaQuery(
            data: MediaQueryData(disableAnimations: true),
            child: MaterialApp(home: Homepage()),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      // A fade of 150 ms is all there is.
      await tester.pump(const Duration(milliseconds: 160));
      expect(tester.binding.hasScheduledFrame, isFalse);
    });
  });

  group('a day with nothing recorded', () {
    final List<Vice> vices = [fakeVice('coffee')];

    List<Override> overrides({bool offline = false}) =>
        _today(vices, (_) => const <ViceActivity>[], offline: offline);

    testWidgets('offline, says the device may not have the day rather than '
        'calling it clear', (WidgetTester tester) async {
      await _pumpApp(tester, overrides(offline: true), const Homepage());
      await tester.pump();

      expect(find.text(ClearDay.offlineHeadline), findsOneWidget);
      expect(find.text(ClearDay.offlineBody), findsOneWidget);
      expect(find.text(ClearDay.headline), findsNothing);
      await tester.pumpAndSettle();
    });
  });

  group('the tallies', () {
    final Vice coffee = _habit('Coffee');
    final Vice tea = _habit('Tea', unit: Unit.time);
    late FakeTrackerWrites writes;

    setUp(() {
      writes = FakeTrackerWrites();
    });

    List<Override> overrides() => _today(
      [coffee, tea],
      (DateTime day) => [
        fakeActivity(coffee.id, 2, day.add(const Duration(hours: 8))),
        fakeActivity(coffee.id, 1, day.add(const Duration(hours: 9))),
      ],
      writes: writes,
    );

    testWidgets('Log logs one now, says so, and Undo deletes that entry', (
      WidgetTester tester,
    ) async {
      await _pumpApp(tester, overrides(), const Homepage());

      final DateTime before = DateTime.now();
      await _logOne(tester, tea);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final Write write = writes.writes.single;
      expect(write.op, 'recordActivity');
      expect(write.fields['viceID'], tea.id);
      expect(write.fields['quantity'], defaultQuantity);
      expect(write.fields['ownerID'], ownerID);
      final DateTime at = write.fields['createdAt']! as DateTime;
      expect(at.difference(before).inSeconds.abs(), lessThan(5));
      expect(find.textContaining('Logged 1 time of Tea at'), findsOneWidget);

      await tester.pump(const Duration(seconds: 7));
      expect(find.text('Undo'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(writes.writes.last, Write('deleteActivity', write.id));
      expect(find.text(removedMessage), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('the bar asks what was going on, and saves the picked '
        'triggers to the entry just logged', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      await _pumpApp(tester, <Override>[
        ...overrides(),
        viceActivityHistoryProvider.overrideWith(
          (ref, query) => const AsyncData(<ViceActivity>[]),
        ),
      ], const Homepage());

      await _logOne(tester, tea);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final String logged = writes.writes.single.id;
      final Finder ask = find.widgetWithText(TextButton, whatWasGoingOnLabel);
      expect(ask, findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      expect(
        tester.getSize(ask).height,
        greaterThanOrEqualTo(DialSize.minTapTarget),
      );

      await tester.tap(ask);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(WhatWasGoingOnSheet.nextKey));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, TriggerChoices.searchHint),
        'Pitch review',
      );
      await tester.ensureVisible(find.byTooltip('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      final Write update = writes.writes.last;
      expect((update.op, update.id), ('updateActivity', logged));
      expect(update.fields, <String, Object?>{
        'triggers': <String>['Pitch review'],
      });
      expect(writes.writes, hasLength(2));
      expect(await const FreeTextTriggers().uses(ownerID), <String, int>{
        'Pitch review': 1,
      });
    });

    testWidgets('the panels after a log also ask for the urge and a note, '
        'and seals them with where and how the entry was logged', (
      WidgetTester tester,
    ) async {
      await _pumpApp(tester, overrides(), const Homepage());

      await _logOne(tester, tea);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      final Write logged = writes.writes.single;
      expect(logged.fields['loggedVia'], LoggedVia.oneTap);
      final ActivityContent stored = ActivityContent(
        zone: 'Asia/Tokyo',
        writtenAt: DateTime.utc(2026, 11, 12, 12),
        loggedVia: LoggedVia.oneTap,
      );
      writes.cached[logged.id] = stored;

      await tester.tap(find.widgetWithText(TextButton, whatWasGoingOnLabel));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(NoteField.fieldKey),
        '  After the call ',
      );
      await tester.tap(find.byKey(WhatWasGoingOnSheet.nextKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(WhatWasGoingOnSheet.nextKey));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(UrgeField.keyFor(4)));
      await tester.pump();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();

      final Write update = writes.writes.last;
      expect((update.op, update.id), ('updateActivity', logged.id));
      final ActivityContent sealed = writes.sealed[logged.id]!;
      expect(sealed.urge, 4);
      expect(sealed.note, 'After the call');
      expect(sealed.triggers, isEmpty);
      expect(sealed.zone, 'Asia/Tokyo');
      expect(sealed.writtenAt, stored.writtenAt);
      expect(sealed.loggedVia, LoggedVia.oneTap);
    });

    testWidgets(
      'after Undo, the question is gone and nothing more is written',
      (WidgetTester tester) async {
        await _pumpApp(tester, overrides(), const Homepage());

        await _logOne(tester, tea);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();

        expect(find.text(whatWasGoingOnLabel), findsNothing);
        expect(
          <String>[for (final Write w in writes.writes) w.op],
          <String>['recordActivity', 'deleteActivity'],
        );
      },
    );

    testWidgets(
      "the panels' Undo log removes the entry and writes no triggers",
      (WidgetTester tester) async {
        await _pumpApp(tester, <Override>[
          ...overrides(),
          viceActivityHistoryProvider.overrideWith(
            (ref, query) => const AsyncData(<ViceActivity>[]),
          ),
        ], const Homepage());

        await _logOne(tester, tea);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        final String logged = writes.writes.single.id;
        await tester.tap(find.text(whatWasGoingOnLabel));
        await tester.pumpAndSettle();
        final Finder undo = find.bySemanticsLabel(
          'Undo log, removing this entry',
        );
        expect(undo, findsOneWidget);
        expect(
          tester.getSize(undo).height,
          greaterThanOrEqualTo(DialSize.minTapTarget),
        );

        await tester.tap(find.text(undoLogLabel));
        await tester.pumpAndSettle();

        expect(find.text(undoLogLabel), findsNothing);
        expect(
          <(String, String)>[for (final Write w in writes.writes) (w.op, w.id)],
          <(String, String)>[
            ('recordActivity', logged),
            ('deleteActivity', logged),
          ],
        );
      },
    );

    group("a widget's What was going on?", () {
      late FakeWidgetBridge bridge;
      List<Override> widgetOverrides() => <Override>[
        ...overrides(),
        sealerProvider.overrideWith((ref) => FakeSealer()),
        widgetBridgeProvider.overrideWithValue(bridge),
        viceActivityHistoryProvider.overrideWith(
          (ref, query) => const AsyncData(<ViceActivity>[]),
        ),
      ];
      void ask(WidgetTester tester, String activityID) =>
          ProviderScope.containerOf(tester.element(find.byType(ViceTracker)))
              .read(pendingEntryPromptProvider.notifier)
              .request((activityID: activityID, viceID: tea.id));

      testWidgets('writes the queued log first, then saves the pick to it', (
        WidgetTester tester,
      ) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        bridge = FakeWidgetBridge(<QueuedLog>[
          queuedLog(
            'w1',
            DateTime.now().subtract(const Duration(seconds: 1)),
            uid: ownerID,
            viceID: tea.id,
          ),
        ]);
        await _pumpApp(tester, widgetOverrides(), const Homepage());
        expect(writes.writes, isEmpty, reason: 'inside the Undo hold');

        ask(tester, 'w1');
        await tester.pumpAndSettle();
        expect(find.byType(WhatWasGoingOnSheet), findsOneWidget);
        expect(
          <String>[for (final Write w in writes.writes) '${w.op}:${w.id}'],
          <String>['recordActivity:w1'],
        );
        expect(bridge.queue, isEmpty);

        await tester.tap(find.byKey(WhatWasGoingOnSheet.nextKey));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, TriggerChoices.searchHint),
          'Pitch review',
        );
        await tester.ensureVisible(find.byTooltip('Add'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Add'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Done'));
        await tester.pumpAndSettle();

        expect(
          <String>[for (final Write w in writes.writes) '${w.op}:${w.id}'],
          <String>['recordActivity:w1', 'updateActivity:w1'],
        );
        expect(writes.writes.last.fields, <String, Object?>{
          'triggers': <String>['Pitch review'],
        });
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

      testWidgets('waits for the habits to load before asking', (
        WidgetTester tester,
      ) async {
        SharedPreferences.setMockInitialValues(<String, Object>{});
        bridge = FakeWidgetBridge();
        await _pumpApp(tester, <Override>[
          storedTypicalsProvider.overrideWithValue(const <String, double>{}),
          viceListProvider.overrideWith((ref) => ref.watch(_vicesSlot)),
          unarchivedViceListProvider.overrideWithValue(
            AsyncData<List<Vice>>(<Vice>[coffee, tea]),
          ),
          userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
          offlineProvider.overrideWith((ref) => Stream.value(false)),
          trackerWritesProvider.overrideWithValue(writes),
          memoryJournal(),
          viceActivityDayProvider.overrideWith(
            (ref, DateTime day) => const AsyncData(<ViceActivity>[]),
          ),
          sealerProvider.overrideWith((ref) => FakeSealer()),
          widgetBridgeProvider.overrideWithValue(bridge),
          viceActivityHistoryProvider.overrideWith(
            (ref, query) => const AsyncData(<ViceActivity>[]),
          ),
        ], const Homepage());

        ask(tester, 'w1');
        await tester.pumpAndSettle();
        expect(find.byType(WhatWasGoingOnSheet), findsNothing);

        ProviderScope.containerOf(
          tester.element(find.byType(ViceTracker)),
        ).read(_vicesSlot.notifier).load(<Vice>[coffee, tea]);
        await tester.pumpAndSettle();
        expect(find.byType(WhatWasGoingOnSheet), findsOneWidget);
        expect(writes.writes, isEmpty, reason: 'already written');
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));

      testWidgets('an entry undone since says so and writes nothing', (
        WidgetTester tester,
      ) async {
        final DateTime tapped = DateTime.now().subtract(
          const Duration(seconds: 6),
        );
        bridge = FakeWidgetBridge();
        await _pumpApp(tester, widgetOverrides(), const Homepage());
        // Running already, as MyApp keeps it, so its first flush has passed.
        ProviderScope.containerOf(
          tester.element(find.byType(ViceTracker)),
        ).listen(widgetLogFlushProvider, (_, _) {});
        await tester.pump();
        bridge.queue = <QueuedLog>[
          queuedLog('w1', tapped, uid: ownerID, viceID: tea.id),
          queuedLog(
            'w1',
            tapped,
            op: QueuedLogOp.delete,
            uid: ownerID,
            viceID: tea.id,
          ),
        ];

        ask(tester, 'w1');
        await tester.pump();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text(entryUndoneNotice), findsOneWidget);
        expect(find.byType(WhatWasGoingOnSheet), findsNothing);
        expect(writes.writes, isEmpty);
        await tester.pumpAndSettle(const Duration(seconds: 5));
      }, variant: TargetPlatformVariant.only(TargetPlatform.iOS));
    });

    testWidgets('Cmd-1 and Cmd-2 log one of the first and second habit', (
      WidgetTester tester,
    ) async {
      await _pumpApp(tester, overrides(), const Homepage());

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyEvent(LogicalKeyboardKey.digit2);
      // Only two habits, so the third key logs nothing.
      await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(
        <(String, Object?, Object?)>[
          for (final Write w in writes.writes)
            (w.op, w.fields['viceID'], w.fields['quantity']),
        ],
        <(String, Object?, Object?)>[
          ('recordActivity', coffee.id, defaultQuantity),
          ('recordActivity', tea.id, defaultQuantity),
        ],
      );
      expect(find.textContaining('Logged 1 time of Tea at'), findsOneWidget);

      await tester.pump(const Duration(seconds: 7));
      await tester.tap(find.text('Undo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(writes.writes.last, Write('deleteActivity', writes.writes[1].id));
      await tester.pumpAndSettle();
    });

    testWidgets('holding Cmd-1 down logs one entry, not one per repeat', (
      WidgetTester tester,
    ) async {
      await _pumpApp(tester, overrides(), const Homepage());

      await tester.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.digit1);
      for (int i = 0; i < 3; i++) {
        await tester.sendKeyRepeatEvent(LogicalKeyboardKey.digit1);
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.digit1);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await tester.pump();

      expect(writes.writes.single.fields['viceID'], coffee.id);
      await tester.pumpAndSettle();
    });

    testWidgets('two taps are two entries', (WidgetTester tester) async {
      await _pumpApp(tester, overrides(), const Homepage());

      await _logOne(tester, coffee);
      await tester.pump();
      await _logOne(tester, coffee);
      await tester.pump();

      expect(writes.writes.map((Write w) => w.id).toSet(), hasLength(2));
      await tester.pumpAndSettle();
    });

    testWidgets('Log without the journal key logs nothing and says why', (
      WidgetTester tester,
    ) async {
      writes.canCreate = false;
      await _pumpApp(tester, overrides(), const Homepage());

      await _logOne(tester, tea);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(writes.writes, isEmpty);
      expect(find.text('Not logged. $noJournalKeyMessage'), findsOneWidget);
      expect(find.text('Undo'), findsNothing);
      await tester.pumpAndSettle();
    });

    testWidgets('a log that outlasts the timeout says it will sync', (
      WidgetTester tester,
    ) async {
      writes.respond = (_) => Future<void>.delayed(const Duration(minutes: 1));
      await _pumpApp(tester, overrides(), const Homepage());

      await _logOne(tester, coffee);
      await tester.pump();
      expect(find.textContaining('Logged 1 drink of Coffee'), findsOneWidget);

      await tester.pump(writeTimeout);
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text(queuedMessage), findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
    });

    testWidgets('on a past day, Log logs now and turns to today', (
      WidgetTester tester,
    ) async {
      await _pumpApp(tester, overrides(), const Homepage());
      await tester.tap(_button('Previous day'));
      await tester.pump();
      expect(find.text('Yesterday'), findsOneWidget);

      await _logOne(tester, coffee);
      await tester.pump();
      await tester.pump();

      expect(_picked('Today'), findsOneWidget);
      expect(
        startOfDay(writes.writes.single.fields['createdAt']! as DateTime),
        today,
      );
      await tester.pumpAndSettle();
    });

    testWidgets(
      'leaving Today while a logged bead flies in leaves nothing behind',
      (WidgetTester tester) async {
        final StreamController<List<ViceActivity>> day =
            StreamController<List<ViceActivity>>.broadcast();
        addTearDown(day.close);
        // A live day, so the logged entry arrives as it would from Firestore.
        final ValueNotifier<bool> shown = ValueNotifier<bool>(true);
        addTearDown(shown.dispose);
        _useTallView(tester);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              ...habitOverrides([coffee, tea]),
              userProvider.overrideWith(
                (ref) => Stream.value(FakeUser(ownerID)),
              ),
              offlineProvider.overrideWith((ref) => Stream.value(false)),
              trackerWritesProvider.overrideWithValue(writes),
              memoryJournal(),
              viceActivityDayForUserProvider.overrideWith(
                (ref, key) => day.stream,
              ),
            ],
            child: MaterialApp(
              home: Consumer(
                builder: (BuildContext context, WidgetRef ref, _) {
                  ref.watch(userProvider);
                  return Scaffold(
                    body: ValueListenableBuilder<bool>(
                      valueListenable: shown,
                      builder: (_, bool on, _) =>
                          on ? const ViceTracker() : const SizedBox(),
                    ),
                    bottomNavigationBar: const Center(
                      heightFactor: 1,
                      child: ShellLog(),
                    ),
                  );
                },
              ),
            ),
          ),
        );
        await tester.pump();
        day.add(const <ViceActivity>[]);
        await tester.pumpAndSettle();

        await _logOne(tester, tea);
        await tester.pump();
        final Write write = writes.writes.single;
        day.add(<ViceActivity>[
          ViceActivity(
            id: write.id,
            viceID: tea.id,
            quantity: 1,
            ownerID: ownerID,
            createdAt: Timestamp.fromDate(
              write.fields['createdAt']! as DateTime,
            ),
          ),
        ]);
        await tester.pump();
        await tester.pump();

        // Gone within the flight: the dial takes its flight with it.
        final Finder flight = find.byWidgetPredicate(
          (Widget w) => w.runtimeType.toString() == '_BeadFlight',
        );
        await tester.pump(const Duration(milliseconds: 100));
        expect(flight, findsOneWidget);
        shown.value = false;
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        expect(flight, findsNothing);
        expect(tester.takeException(), isNull);
        await tester.pumpAndSettle();
      },
    );
  });

  group('the Log fan', () {
    late FakeTrackerWrites writes;

    setUp(() {
      writes = FakeTrackerWrites();
    });

    List<Vice> habits(int n) => <Vice>[
      for (int i = 0; i < n; i++)
        Vice(
          id: 'h$i',
          name: 'Habit $i',
          unit: Unit.drink,
          ownerID: ownerID,
          createdAt: fakeVice('h$i').createdAt,
          archived: false,
        ),
    ];

    Finder wedge(String id) => find.byKey(ValueKey<String>('fan-wedge-$id'));
    Finder label(String id, String text) =>
        find.descendant(of: wedge(id), matching: find.text(text));

    testWidgets('opens a wedge for each habit; a tap on one logs it now', (
      WidgetTester tester,
    ) async {
      await _pumpApp(
        tester,
        _today(habits(5), (_) => const <ViceActivity>[], writes: writes),
        const Homepage(),
      );

      await tester.tap(find.byType(LogButton));
      await tester.pumpAndSettle();
      for (int i = 0; i < 5; i++) {
        expect(wedge('h$i'), findsOneWidget);
      }
      expect(wedge('more'), findsNothing);

      await tester.tap(label('h2', 'Habit 2'));
      await tester.pumpAndSettle();

      expect(wedge('h2'), findsNothing);
      expect(writes.writes.single.fields['viceID'], 'h2');
      expect(writes.writes.single.fields['quantity'], defaultQuantity);
    });

    testWidgets("a screen reader logs one from Log's action and from a "
        "wedge's tap, and a wedge's long press opens the record dialog on "
        'its habit', (WidgetTester tester) async {
      final SemanticsHandle semantics = tester.ensureSemantics();
      await _pumpApp(
        tester,
        _today(habits(3), (_) => const <ViceActivity>[], writes: writes),
        const Homepage(),
      );

      // Only the wedge carries the hold hint.
      SemanticsFinder wedgeNode(String label) => find.semantics.byPredicate(
        (SemanticsNode node) =>
            node.label == label && node.hint == 'Hold to set amount and time',
        describeMatch: (_) => 'the wedge "$label"',
      );

      tester.semantics.customAction(
        find.semantics.byLabel(LogButton.label),
        const CustomSemanticsAction(label: 'Log 1 drink of Habit 0'),
      );
      await tester.pumpAndSettle();
      expect(writes.writes.single.fields['viceID'], 'h0');
      expect(wedge('h0'), findsNothing);

      tester.semantics.tap(find.semantics.byLabel(LogButton.label));
      await tester.pumpAndSettle();
      tester.semantics.tap(wedgeNode('Log 1 drink of Habit 2'));
      await tester.pumpAndSettle();
      expect(writes.writes, hasLength(2));
      expect(writes.writes.last.fields['viceID'], 'h2');
      expect(wedge('h2'), findsNothing);

      tester.semantics.tap(find.semantics.byLabel(LogButton.label));
      await tester.pumpAndSettle();
      tester.semantics.longPress(wedgeNode('Log 1 drink of Habit 1'));
      await tester.pumpAndSettle();
      final Finder dialog = find.byType(RecordNewActivityDialog);
      expect(
        tester.widget<RecordNewActivityDialog>(dialog).initialViceID,
        'h1',
      );
      expect(
        find.descendant(
          of: dialog,
          matching: find.byType(DropdownButtonFormField<String>),
        ),
        findsNothing,
      );
      expect(
        find.descendant(of: dialog, matching: find.text('Habit 1')),
        findsOneWidget,
      );
      expect(writes.writes, hasLength(2));
      semantics.dispose();
    });
  });

  testWidgets('the recorded snackbar offers Undo for eight seconds and '
      'replaces an earlier one', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SizedBox.expand())),
    );
    final ScaffoldMessengerState messenger = tester.state(
      find.byType(ScaffoldMessenger),
    );
    final List<String> undone = <String>[];

    RecordNewActivityDialog.showRecorded(
      messenger,
      synced: true,
      onUndo: () => undone.add('first'),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    RecordNewActivityDialog.showRecorded(
      messenger,
      synced: false,
      onUndo: () => undone.add('second'),
    );
    for (int i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }

    expect(find.text(RecordNewActivityDialog.recordedMessage), findsNothing);
    expect(find.text(queuedMessage), findsOneWidget);

    await tester.pump(const Duration(seconds: 7));
    expect(find.text('Undo'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    expect(undone, ['second']);
    await tester.pumpAndSettle();

    RecordNewActivityDialog.showRecorded(
      messenger,
      synced: true,
      onUndo: () {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 6500));
    expect(find.text(RecordNewActivityDialog.recordedMessage), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text(RecordNewActivityDialog.recordedMessage), findsNothing);
  });
}
