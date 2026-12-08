// Start session on today's card, through the player to its end, hands over
// to the check-in sheet, and saving it writes the session's log.

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/train/widgets/session_check_in_sheet.dart';
import 'package:tracker/train/widgets/session_hero.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';

final DateTime _now = DateTime(2026, 12, 8, 9, 30);

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 12, 8, 8),
  startedOn: DateTime(2026, 12, 8),
  birthYear: 1996,
  startWeek: 5,
  weekdays: const <int>{1, 2, 3, 4, 5, 6, 7},
  equipment: const <Equipment>{Equipment.dumbbells},
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('finishing the player opens the check-in, and Save logs it', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final FakeTrackerWrites writes = FakeTrackerWrites();
    final User user = FakeUser('someone');
    final ScheduledSession today = upcoming(
      profile: _profile,
      logs: const <SessionLog>[],
      readiness: const Readiness.unknown(),
      now: _now,
    ).first;
    expect(startOfDay(today.at), startOfDay(_now));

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
              AsyncData<TrainingProfile?>(_profile),
            ),
            sessionLogsProvider.overrideWithValue(
              const AsyncData<List<SessionLog>>(<SessionLog>[]),
            ),
            coachStateProvider.overrideWithValue(
              const AsyncData<CoachState?>(null),
            ),
            readinessProvider.overrideWithValue(const Readiness.unknown()),
            claudeAllowedProvider.overrideWithValue(true),
            coachNoteFileProvider.overrideWithValue(null),
            watchWorkoutsProvider.overrideWithValue(null),
          ],
          child: const MaterialApp(home: TrainPage()),
        ),
      );
      await tester.pumpAndSettle();

      final Finder start = find.text(SessionHero.startLabel);
      await tester.ensureVisible(start);
      await tester.tap(start);
      await tester.pumpAndSettle();
      expect(find.byType(SessionPlayerPage), findsOneWidget);
      expect(find.text(today.plan.title), findsOneWidget);

      await tester.tap(find.text(SessionPlayerPage.startLabel));
      await tester.pump();
      // The clock stands still, so the steps are walked with Next.
      for (int i = 0; i < 200; i++) {
        if (find.text(SessionPlayerPage.finishedTitle).evaluate().isNotEmpty) {
          break;
        }
        await tester.tap(find.byTooltip(SessionPlayerPage.nextTooltip));
        await tester.pump();
      }
      expect(find.text(SessionPlayerPage.finishedTitle), findsOneWidget);

      await tester.tap(find.text(SessionPlayerPage.logLabel));
      await tester.pumpAndSettle();
      expect(find.byType(SessionPlayerPage), findsNothing);
      expect(find.byType(SessionCheckInSheet), findsOneWidget);
      expect(writes.sessionLogs, isEmpty);

      final Finder slider = find.descendant(
        of: find.byType(SessionCheckInSheet),
        matching: find.byType(Slider),
      );
      await tester.ensureVisible(slider);
      await tester.tap(slider);
      await tester.pumpAndSettle();
      final int effort = tester.widget<Slider>(slider).value.round();
      await tester.ensureVisible(find.text('Good'));
      await tester.tap(find.text('Good'));
      await tester.pumpAndSettle();
      final Finder save = find.descendant(
        of: find.byType(SessionCheckInSheet),
        matching: find.text(SessionCheckInSheet.saveLabel),
      );
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();

      expect(find.byType(SessionCheckInSheet), findsNothing);
      final SessionLog log = writes.sessionLogs.values.single;
      expect(log.outcome, SessionOutcome.done);
      expect(log.sessionKey, today.plan.key);
      expect(log.plannedFor, startOfDay(_now));
      expect(log.effort, effort);
      expect(log.feltAfter, Felt.good);
      expect(
        writes.writes.where((Write w) => w.op == 'recordSessionLog'),
        hasLength(1),
      );
    });
  });
}
