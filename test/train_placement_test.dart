// A profile saved under the removed safety screen, as production still holds
// them: it reads, asks once where to start, and then serves that week with
// nothing paused or stopped.

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/home/home_sheets.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/settings/loads_editor_page.dart';
import 'package:tracker/train/settings/schedule_page.dart'
    show sessionMinutesId;
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/home/session_preview_page.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/train/home/welcome.dart';
import 'package:tracker/train/ui/train_scaffold.dart';
import 'package:tracker/train/train_setup.dart' show TrainFirstRun;
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/train/widgets/choices.dart';
import 'package:tracker/train/widgets/placement.dart';

import 'fake_intake_store.dart';
import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'shell_harness.dart';

final DateTime _now = DateTime(2026, 12, 8, 9, 30);

SessionLog _log(
  String id,
  String key,
  int daysAgo, {
  Felt? after,
  Felt? next,
}) => SessionLog(
  id: id,
  sessionKey: key,
  plannedFor: DateTime(2026, 12, 8 - daysAgo),
  outcome: SessionOutcome.done,
  loggedAt: DateTime(2026, 12, 8 - daysAgo, 19),
  effort: 9,
  feltAfter: after,
  feltNextDay: next,
);

final List<SessionLog> _oldLogs = <SessionLog>[
  _log('a', 'p-l2', 1, after: Felt.fine, next: Felt.worse),
  _log('b', 'n-w01-mob-1', 3, after: Felt.worse),
  _log('c', 'p-l1', 4, after: Felt.good, next: Felt.good),
];

Future<void> _pump(
  WidgetTester tester,
  TrainingProfile? profile,
  FakeTrackerWrites writes, {
  TrainPlace place = TrainPlace.today,
}) async {
  final User user = FakeUser('someone');
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: <Override>[
        userProvider.overrideWith((ref) => Stream<User?>.value(user)),
        offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
        trackerWritesProvider.overrideWithValue(writes),
        memoryJournal(),
        ...shellOverrides(place: place),
        sealerProvider.overrideWithValue(FakeSealer()),
        trainingProfileProvider.overrideWithValue(
          AsyncData<TrainingProfile?>(profile),
        ),
        sessionLogsProvider.overrideWithValue(
          AsyncData<List<SessionLog>>(_oldLogs),
        ),
        everySessionLogProvider.overrideWithValue(
          AsyncData<List<SessionLog>>(_oldLogs),
        ),
        coachStateProvider.overrideWithValue(
          const AsyncData<CoachState?>(null),
        ),
        mealsProvider.overrideWithValue(
          const AsyncData<List<LoggedMeal>>(<LoggedMeal>[]),
        ),
        coachMessagesProvider.overrideWithValue(
          const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
        ),
        coachCallProvider.overrideWithValue(null),
        readinessProvider.overrideWithValue(const Readiness.unknown()),
        claudeAllowedProvider.overrideWithValue(false),
        watchWorkoutsProvider.overrideWithValue(null),
        liveWorkoutProvider.overrideWithValue(null),
      ],
      child: const MaterialApp(home: Homepage()),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('first run’s coach answers land after the saved profile has '
      'replaced it', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 1600 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final FakeTrackerWrites writes = FakeTrackerWrites();
    final FakeIntakeStore coach = FakeIntakeStore();
    final ValueNotifier<TrainingProfile?> stored =
        ValueNotifier<TrainingProfile?>(null);
    addTearDown(stored.dispose);
    // The profile shows at once, as the cache does; the server answers later.
    writes.respond = (Write w) {
      stored.value = writes.trainingProfile;
      return Future<void>.delayed(const Duration(seconds: 1));
    };
    final Finder next = find.text(TrainFirstRun.next);
    final User user = FakeUser('someone');

    await withClock(Clock.fixed(_now), () async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[
            userProvider.overrideWith((ref) => Stream<User?>.value(user)),
            offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
            trackerWritesProvider.overrideWithValue(writes),
            memoryJournal(),
            sealerProvider.overrideWithValue(FakeSealer()),
            trainingProfileProvider.overrideWithValue(
              const AsyncData<TrainingProfile?>(null),
            ),
            sessionLogsProvider.overrideWithValue(
              const AsyncData<List<SessionLog>>(<SessionLog>[]),
            ),
            coachStateProvider.overrideWithValue(
              const AsyncData<CoachState?>(null),
            ),
            readinessProvider.overrideWithValue(const Readiness.unknown()),
            claudeAllowedProvider.overrideWithValue(true),
            watchWorkoutsProvider.overrideWithValue(null),
            ...coach.overrides,
          ],
          child: MaterialApp(
            home: ValueListenableBuilder<TrainingProfile?>(
              valueListenable: stored,
              builder: (_, TrainingProfile? p, _) =>
                  p == null ? const TrainFirstRun() : const Text('Today'),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1990');
      await tester.pumpAndSettle();
      await _tap(tester, next); // year
      await _tap(tester, next); // kit: none
      await _tap(tester, next); // cardio
      await _tap(tester, next); // days
      await _tap(tester, find.byTooltip('More').last); // length, 45 to 50
      await _tap(tester, next);
      await _tap(tester, next); // no starting point picked
      await _tap(tester, find.text(TrainFirstRun.coachYes));
      await _tap(tester, find.text(TrainFirstRun.start));
      await tester.pumpAndSettle(const Duration(seconds: 2));
    });

    expect(find.text('Today'), findsOneWidget);
    expect(writes.trainingProfile!.startWeek, 1);
    expect(coach.state.runsPlan, isTrue);
    expect(coach.state.intake.answers[sessionMinutesId]?.number, 50);
  });

  testWidgets('first run saves the starting point and the loads it was given, '
      'and nothing past the year is required', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(390 * 3, 1600 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final FakeTrackerWrites writes = FakeTrackerWrites();
    final Finder next = find.text(TrainFirstRun.next);

    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, null, writes, place: TrainPlace.training);
      await _tap(tester, find.text(TrainWelcome.action));
      expect(find.text(TrainFirstRun.bornTitle), findsOneWidget);
      await tester.enterText(find.byType(TextField), '1990');
      await tester.pumpAndSettle();
      await _tap(tester, next);

      await _tap(tester, find.text('Dumbbells'));
      await _tap(tester, next);

      // Loads: an adjustable set, saved back into first run, not the
      // profile.
      expect(find.text(TrainFirstRun.loadsTitle), findsOneWidget);
      await _tap(tester, find.text(TrainFirstRun.set));
      await _tap(tester, find.text(LoadsEditorPage.adjustableMode));
      await _tap(tester, find.text('2 to 24 kg in 2s'));
      await _tap(tester, find.text(LoadsEditorPage.save));
      expect(writes.trainingProfile, isNull);
      expect(find.text('A pair, 2 to 24 kg in 2s'), findsOneWidget);
      await _tap(tester, next);

      await _tap(tester, next); // cardio
      await _tap(tester, next); // days
      await _tap(tester, next); // time and length

      expect(find.text(placementQuestion), findsOneWidget);
      final Choice<int> pick = placementChoices[2];
      await _tap(tester, find.text(pick.label));
      await _tap(tester, find.text(TrainFirstRun.start));

      final TrainingProfile saved = writes.trainingProfile!;
      expect(saved.birthYear, 1990);
      expect(saved.startWeek, pick.value);
      expect(saved.equipment, <Equipment>{Equipment.dumbbells});
      final ListRack rack = saved.kit!.db! as ListRack;
      expect(rack.count, 2);
      expect(rack.weights.first, 2);
      expect(rack.weights.last, 24);
    });
  });

  testWidgets('an old screened profile is asked once, then serves its week', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 3000 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    final TrainingProfile old = readTrainingProfile(<String, Object?>{
      'gate': 'pacing',
      'screenedAt': DateTime(2026, 11, 20, 8).toUtc().millisecondsSinceEpoch,
      'startedOn': dayKey(DateTime(2026, 11, 27)),
      'birthYear': 1990,
      'pacingFrom': 10,
      'pacingSeen': true,
      'weekdays': <int>[1, 3, 5],
    })!;
    expect(old.startWeek, isNull);
    final FakeTrackerWrites writes = FakeTrackerWrites();

    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, old, writes);
      expect(find.text(placementQuestion), findsOneWidget);
      expect(find.text(SessionPreviewPage.logLabel), findsNothing);
      expect(find.textContaining('doctor'), findsNothing);
      expect(find.textContaining('Paused'), findsNothing);

      await tester.tap(find.text('Answer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('I’m active'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(PlacementSheet.action));
      await tester.pumpAndSettle();
    });

    final TrainingProfile placed = writes.trainingProfile!;
    expect(placed.startWeek, 5);
    final List<ScheduledSession> next = upcoming(
      profile: placed,
      logs: _oldLogs,
      readiness: const Readiness.unknown(),
      now: _now,
    );
    expect(next, isNotEmpty);
    expect(
      next.every((ScheduledSession s) => s.plan.key.startsWith('n-w05-')),
      isTrue,
    );
    expect(trainState(profile: placed, logs: _oldLogs, now: _now).week, 5);

    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, placed, writes);
      expect(find.text(placementQuestion), findsNothing);
      // The old logs still read, pacing's under a plain name.
      await tester.tap(find.text(TrainPlace.training.label));
      await tester.pumpAndSettle();
      expect(find.textContaining('Week 5 of 16'), findsOneWidget);
      expect(find.text('Session'), findsOneWidget);
      expect(find.textContaining('doctor'), findsNothing);
      expect(find.textContaining('Paused'), findsNothing);
    });
  });
}
