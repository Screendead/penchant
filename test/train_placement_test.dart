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
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/home/home_sheets.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/home/session_preview_page.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/train/widgets/placement.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';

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
  TrainingProfile profile,
  FakeTrackerWrites writes,
) async {
  final User user = FakeUser('someone');
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: <Override>[
        userProvider.overrideWith((ref) => Stream<User?>.value(user)),
        offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
        trackerWritesProvider.overrideWithValue(writes),
        memoryJournal(),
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
        coachMessagesProvider.overrideWithValue(
          const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
        ),
        coachCallProvider.overrideWithValue(null),
        readinessProvider.overrideWithValue(const Readiness.unknown()),
        claudeAllowedProvider.overrideWithValue(false),
        watchWorkoutsProvider.overrideWithValue(null),
        liveWorkoutProvider.overrideWithValue(null),
      ],
      child: const MaterialApp(home: TrainPage()),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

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
      expect(find.textContaining('week 5 of 16'), findsOneWidget);
      // The old logs still read, pacing's under a plain name.
      await tester.tap(find.text('Plan'));
      await tester.pumpAndSettle();
      expect(find.text('Session'), findsOneWidget);
      expect(find.textContaining('doctor'), findsNothing);
      expect(find.textContaining('Paused'), findsNothing);
    });
  });
}
