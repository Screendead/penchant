// A coach switch shows the choice while its write is in flight, which takes
// seconds on a phone, and goes back to the stored value when the write is
// refused.

import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/intake/intake_edits.dart';
import 'package:tracker/train/intake/intake_page.dart';
import 'package:tracker/train/intake/intake_store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/settings/coach_settings_page.dart';
import 'package:tracker/train/settings/train_settings_page.dart';

import 'fake_writes.dart';
import 'fakes.dart';

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 10, 6, 8),
  startedOn: DateTime(2026, 10, 6),
  birthYear: 1990,
  startWeek: 1,
  bodyKg: 70,
  weekdays: const <int>{1, 3, 5},
  equipment: const <Equipment>{Equipment.dumbbells},
);

class _Stored extends Notifier<CoachState> {
  @override
  CoachState build() => const CoachState();

  void set(CoachState s) => state = s;
}

final NotifierProvider<_Stored, CoachState> _stored =
    NotifierProvider<_Stored, CoachState>(_Stored.new);

class _HeldStore implements IntakeStore {
  final List<Completer<IntakeSave>> writes = <Completer<IntakeSave>>[];

  @override
  Future<IntakeSave> update(CoachEdit edit, {String what = heldEdit}) {
    final Completer<IntakeSave> c = Completer<IntakeSave>();
    writes.add(c);
    return c.future;
  }

  @override
  Future<void> intakeDone({required bool reask}) async {}
}

class _NoCalendar implements CalendarSource {
  @override
  Future<CalendarAccess> access() async => CalendarAccess.full;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<CalendarEvent>> events(DateTime start, DateTime end) async =>
      const <CalendarEvent>[];
}

void main() {
  late _HeldStore store;
  late ProviderContainer container;

  Future<void> pumpPage(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      MoodPreview.enabledKey: true,
    });
    final User user = FakeUser(ownerID);
    store = _HeldStore();
    container = ProviderContainer(
      overrides: <Override>[
        userProvider.overrideWith((ref) => Stream<User?>.value(user)),
        offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
        trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
        memoryJournal(),
        trainingProfileProvider.overrideWithValue(
          AsyncData<TrainingProfile?>(_profile),
        ),
        intakeCoachStateProvider.overrideWith(
          (ref) => AsyncData<CoachState>(ref.watch(_stored)),
        ),
        intakeStoreProvider.overrideWithValue(store),
        claudeAllowedProvider.overrideWithValue(true),
        calendarSourceProvider.overrideWithValue(_NoCalendar()),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: TrainCoachSettingsPage()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(TrainSettingsPage.moodLabel),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
  }

  bool moodShown(WidgetTester tester) => tester
      .widget<Switch>(
        find.descendant(
          of: find.ancestor(
            of: find.text(TrainSettingsPage.moodLabel),
            matching: find.byType(MergeSemantics),
          ),
          matching: find.byType(Switch),
        ),
      )
      .value;

  Future<void> turnOn(WidgetTester tester) async {
    await tester.tap(find.text(TrainSettingsPage.moodLabel));
    await tester.pumpAndSettle();
    await tester.tap(find.text(TrainSettingsPage.turnOn));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the choice while its write is held, until it is stored', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    expect(moodShown(tester), isFalse);
    await turnOn(tester);
    expect(store.writes, hasLength(1));
    expect(moodShown(tester), isTrue);

    // Committed before the listener brings the new state.
    store.writes.single.complete(IntakeSave.saved);
    await tester.pumpAndSettle();
    expect(moodShown(tester), isTrue);

    container.read(_stored.notifier).set(const CoachState(seesMood: true));
    await tester.pumpAndSettle();
    expect(moodShown(tester), isTrue);

    // Once stored, the switch follows the store again.
    container.read(_stored.notifier).set(const CoachState());
    await tester.pumpAndSettle();
    expect(moodShown(tester), isFalse);
  });

  testWidgets('goes back to the stored value when the write fails', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    await turnOn(tester);
    expect(moodShown(tester), isTrue);
    store.writes.single.complete(IntakeSave.failed);
    await tester.pumpAndSettle();
    expect(moodShown(tester), isFalse);
    expect(find.text(IntakePage.failed), findsOneWidget);
  });

  testWidgets('an edit held offline stays shown as chosen', (
    WidgetTester tester,
  ) async {
    await pumpPage(tester);
    await turnOn(tester);
    store.writes.single.complete(IntakeSave.offline);
    await tester.pumpAndSettle();
    expect(moodShown(tester), isTrue);
  });
}
