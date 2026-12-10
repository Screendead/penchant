// What Train's home writes and where it goes, which no render shows: a
// session logged from the player or without it and the debrief that
// follows, a session moved through the coach's store, one home however it is
// opened, and what the inbox holds.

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
import 'package:tracker/main.dart' show generateRoute, routePage;
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/train/coach/chat_page.dart' show coachDraftProvider;
import 'package:tracker/train/coach/coach_place.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/debrief/debrief_ask.dart'
    show debriefLeftForProvider;
import 'package:tracker/train/debrief/debrief_facts.dart' show debriefFreshFor;
import 'package:tracker/train/debrief/debrief_page.dart';
import 'package:tracker/train/home/home_model.dart';
import 'package:tracker/train/home/home_sheets.dart';
import 'package:tracker/train/home/plan_place.dart';
import 'package:tracker/train/home/session_preview_page.dart';
import 'package:tracker/train/home/today_place.dart';
import 'package:tracker/train/intake/intake_card.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/player/player_frame.dart';
import 'package:tracker/train/player/player_views.dart';
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/progress/session_detail_page.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/train/train_setup.dart' show TrainFirstRun;
import 'package:tracker/writes/tracker_writes.dart' show SentWrite;
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/train/widgets/session_check_in_sheet.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';

// A Wednesday morning.
final DateTime _now = DateTime(2026, 12, 9, 9, 30);
final DateTime _today = startOfDay(_now);

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 12, 7, 8),
  startedOn: DateTime(2026, 12, 7),
  birthYear: 1996,
  startWeek: 5,
  weekdays: const <int>{1, 3, 5},
  equipment: const <Equipment>{Equipment.dumbbells},
);

List<ScheduledSession> _ahead([List<SessionLog> logs = const <SessionLog>[]]) =>
    upcoming(
      profile: _profile,
      logs: logs,
      readiness: const Readiness.unknown(),
      now: _now,
    );

class _Store implements CoachStore {
  CoachState state = const CoachState();
  final List<CoachMessage> messages = <CoachMessage>[];
  int _ids = 0;

  @override
  Stream<CoachState?> watchState(String uid) =>
      Stream<CoachState?>.value(state);

  @override
  Future<CoachState> update(
    String uid,
    CoachState Function(CoachState current) change,
  ) async => state = change(state).copyWith(rev: state.rev + 1);

  @override
  Stream<List<StoredMessage>> watchMessages(String uid, {int limit = 50}) =>
      Stream<List<StoredMessage>>.value(const <StoredMessage>[]);

  @override
  Future<CoachMessage?> readMessage(String id) async => null;

  @override
  String newMessageId() => 'm${_ids++}';

  @override
  Future<String> addMessage(
    String uid,
    CoachMessage message, {
    String? id,
  }) async {
    messages.add(message);
    return id ?? newMessageId();
  }

  @override
  Future<void> forget(String uid) async {}
}

class _Scheduler implements NudgeScheduler {
  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<bool> isPermitted() async => true;

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<void>.value();
}

Future<void> _pump(
  WidgetTester tester, {
  required FakeTrackerWrites writes,
  TrainingProfile? profile,
  bool setUp = true,
  List<SessionLog> logs = const <SessionLog>[],
  _Store? store,
  Widget? home,
  GlobalKey<NavigatorState>? navigator,
  Size size = const Size(390, 2400),
  double textScale = 1,
  Override? profileSource,
  bool coach = false,
}) async {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final User user = FakeUser('someone');
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        userProvider.overrideWith((ref) => Stream<User?>.value(user)),
        offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
        trackerWritesProvider.overrideWithValue(writes),
        memoryJournal(),
        sealerProvider.overrideWithValue(FakeSealer()),
        profileSource ??
            trainingProfileProvider.overrideWithValue(
              AsyncData<TrainingProfile?>(setUp ? profile ?? _profile : null),
            ),
        sessionLogsProvider.overrideWithValue(
          AsyncData<List<SessionLog>>(logs),
        ),
        everySessionLogProvider.overrideWithValue(
          AsyncData<List<SessionLog>>(logs),
        ),
        coachStateProvider.overrideWithValue(
          AsyncData<CoachState?>(store?.state),
        ),
        mealsProvider.overrideWithValue(
          const AsyncData<List<LoggedMeal>>(<LoggedMeal>[]),
        ),
        coachMessagesProvider.overrideWithValue(
          const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
        ),
        coachStoreProvider.overrideWithValue(store ?? _Store()),
        coachCallProvider.overrideWithValue(
          coach
              ? (Map<String, Object?> data, Duration timeout) async => null
              : null,
        ),
        readinessProvider.overrideWithValue(const Readiness.unknown()),
        claudeAllowedProvider.overrideWithValue(coach),
        watchWorkoutsProvider.overrideWithValue(null),
        liveWorkoutProvider.overrideWithValue(null),
        nudgeSchedulerProvider.overrideWithValue(_Scheduler()),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        onGenerateRoute: generateRoute,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home ?? const TrainPage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets(
    'finishing the player writes the log and opens its debrief, celebrated',
    (WidgetTester tester) async {
      final FakeTrackerWrites writes = FakeTrackerWrites();
      final ScheduledSession today = _ahead().first;
      expect(startOfDay(today.at), _today);

      await withClock(Clock.fixed(_now), () async {
        await _pump(tester, writes: writes);
        await tester.tap(find.text(SessionPreviewPage.startLabel));
        await tester.pumpAndSettle();
        expect(find.byType(SessionPlayerPage), findsOneWidget);

        await tester.tap(find.text(PlayerViews.startLabel));
        await tester.pump();
        // The clock stands still, so the steps are walked with the arrow;
        // the player saves at the end.
        for (int i = 0; i < 200; i++) {
          final Finder skip = find.byTooltip(PlayerActions.skipTooltip);
          if (skip.evaluate().isEmpty) break;
          await tester.tap(skip);
          await tester.pump();
        }
        await tester.pumpAndSettle();
      });

      expect(find.byType(SessionPlayerPage), findsNothing);
      final SessionLog log = writes.sessionLogs.values.single;
      expect(log.outcome, SessionOutcome.done);
      expect(log.sessionKey, today.plan.key);
      expect(log.plannedFor, _today);
      expect(log.ref, today.ref);
      // How it felt is the debrief's to ask.
      expect(log.effort, isNull);
      expect(log.feltAfter, isNull);
      expect(
        writes.writes.where((Write w) => w.op == 'recordSessionLog'),
        hasLength(1),
      );
      final DebriefPage debrief = tester.widget(find.byType(DebriefPage));
      expect(debrief.logId, log.id);
      expect(debrief.celebrate, isTrue);
    },
  );

  testWidgets('logging without the player records today and opens the '
      'debrief, uncelebrated', (WidgetTester tester) async {
    final FakeTrackerWrites writes = FakeTrackerWrites();
    final ScheduledSession today = _ahead().first;

    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, writes: writes);
      await tester.tap(find.text(SessionPreviewPage.logLabel));
      await tester.pumpAndSettle();
      expect(find.byType(LogOutcomeSheet), findsOneWidget);
      await tester.tap(find.text('Part of it'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LogOutcomeSheet.save));
      await tester.pumpAndSettle();
    });

    final SessionLog log = writes.sessionLogs.values.single;
    expect(log.outcome, SessionOutcome.partial);
    expect(log.sessionKey, today.plan.key);
    expect(log.plannedFor, _today);
    expect(log.loggedAt, _now);
    final DebriefPage debrief = tester.widget(find.byType(DebriefPage));
    expect(debrief.logId, log.id);
    expect(debrief.celebrate, isFalse);
  });

  testWidgets('a skipped session is logged with no debrief', (
    WidgetTester tester,
  ) async {
    final FakeTrackerWrites writes = FakeTrackerWrites();

    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, writes: writes);
      await tester.tap(find.text(SessionPreviewPage.logLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Skipped it'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LogOutcomeSheet.save));
      await tester.pumpAndSettle();
    });

    expect(writes.sessionLogs.values.single.outcome, SessionOutcome.skipped);
    expect(find.byType(DebriefPage), findsNothing);
  });

  testWidgets('an owed session made up is logged against the day it was owed '
      'from', (WidgetTester tester) async {
    final FakeTrackerWrites writes = FakeTrackerWrites();
    final SessionPlan easy = weekSessions(
      5,
      equipment: _profile.equipment,
      cardio: _profile.cardio,
    ).firstWhere((SessionPlan s) => s.kind != SessionKind.strength);
    final SessionRef owed = SessionRef(addDays(_today, -4), 1);
    final _Store store = _Store()
      ..state = CoachState(
        ledger: <LedgerEntry>[
          LedgerEntry(
            ref: owed,
            snapshot: snapshotOf(easy),
            closedAt: addDays(_today, -3),
          ),
        ],
        closedThrough: addDays(_today, -1),
      );

    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, writes: writes, store: store);
      await tester.tap(find.text('Make it up'));
      await tester.pumpAndSettle();
      expect(find.byType(SessionPreviewPage), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(SessionPreviewPage),
          matching: find.text(SessionPreviewPage.logLabel),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(LogOutcomeSheet.save));
      await tester.pumpAndSettle();
    });

    final SessionLog log = writes.sessionLogs.values.single;
    expect(log.makesUp, '$owed');
    expect(log.plannedFor, owed.day);
    expect(log.loggedAt, _now);
    expect(log.outcome, SessionOutcome.done);
  });

  testWidgets('the next-morning answer is written onto the session', (
    WidgetTester tester,
  ) async {
    final FakeTrackerWrites writes = FakeTrackerWrites();
    final SessionLog yesterday = SessionLog(
      id: 'y',
      sessionKey: 'n-w05-str-a',
      plannedFor: addDays(_today, -1),
      outcome: SessionOutcome.done,
      loggedAt: _now.subtract(const Duration(hours: 14)),
      effort: 13,
    );

    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, writes: writes, logs: <SessionLog>[yesterday]);
      await tester.tap(find.text('Answer'));
      await tester.pumpAndSettle();
      expect(find.byType(NextDayCheckSheet), findsOneWidget);
      await tester.tap(find.text('Drained'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
    });

    final Write write = writes.writes.single;
    expect(write.op, 'updateSessionLog');
    expect(write.id, 'y');
    expect(writes.sessionLogs['y']!.feltNextDay, Felt.drained);
    expect(writes.sessionLogs['y']!.effort, 13);
  });

  for (final bool share in <bool>[true, false]) {
    testWidgets('Health wording that grew is agreed to again, or sharing '
        'stops: ${share ? 'shared' : 'stopped'}', (WidgetTester tester) async {
      final FakeTrackerWrites writes = FakeTrackerWrites();
      final TrainingProfile agreedBefore = _profile.copyWith(
        coachSeesHealth: true,
      );
      expect(agreedBefore.coachHealthSeen, lessThan(coachHealthWords));

      await withClock(Clock.fixed(_now), () async {
        await _pump(tester, writes: writes, profile: agreedBefore);
        await tester.tap(find.text('Review'));
        await tester.pumpAndSettle();
        expect(writes.trainingProfile, isNull);
        await tester.tap(
          find.text(share ? HealthAgainSheet.agree : HealthAgainSheet.stop),
        );
        await tester.pumpAndSettle();
      });

      final TrainingProfile saved = writes.trainingProfile!;
      expect(saved.coachSeesHealth, share);
      if (share) expect(saved.coachHealthSeen, coachHealthWords);
      expect(saved.startWeek, agreedBefore.startWeek);
    });
  }

  testWidgets('setting up writes the first profile and returns to Today', (
    WidgetTester tester,
  ) async {
    final FakeTrackerWrites writes = FakeTrackerWrites();

    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, writes: writes, setUp: false);
      await tester.tap(find.text('Set up Train'));
      await tester.pumpAndSettle();
      expect(find.byType(TrainSetupRoute), findsOneWidget);
      Future<void> tap(String label) async {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }

      await tester.enterText(find.byType(TextField).first, '1996');
      await tester.pumpAndSettle();
      // Year, kit, cardio, days, time: each has a default past the year.
      for (int i = 0; i < 5; i++) {
        await tap(TrainFirstRun.next);
      }
      await tap('I’m active');
      if (find.text(TrainFirstRun.start).evaluate().isEmpty) {
        await tap(TrainFirstRun.next);
      }
      await tap(TrainFirstRun.start);
    });

    final TrainingProfile saved = writes.trainingProfile!;
    expect(saved.birthYear, 1996);
    expect(saved.startWeek, 5);
    expect(saved.startedOn, _today);
    expect(find.byType(TrainSetupRoute), findsNothing);
    expect(find.byType(TodayPlace), findsOneWidget);
  });

  for (final double scale in <double>[1, 2]) {
    testWidgets('first run at ${scale}x text on a phone: back leaves, the '
        'system back steps back, and the last step shows the first session', (
      WidgetTester tester,
    ) async {
      final ValueNotifier<TrainingProfile?> stored =
          ValueNotifier<TrainingProfile?>(null);
      addTearDown(stored.dispose);
      final _ProfileWrites writes = _ProfileWrites(stored);
      Future<void> tap(Finder target) async {
        await tester.ensureVisible(target);
        await tester.pumpAndSettle();
        await tester.tap(target);
        await tester.pumpAndSettle();
      }

      await withClock(Clock.fixed(_now), () async {
        await _pump(
          tester,
          writes: writes,
          size: const Size(390, 844),
          textScale: scale,
          profileSource: trainingProfileProvider.overrideWith((ref) {
            void changed() => ref.invalidateSelf();
            stored.addListener(changed);
            ref.onDispose(() => stored.removeListener(changed));
            return AsyncData<TrainingProfile?>(stored.value);
          }),
        );
        await tap(find.text('Set up Train'));
        expect(find.text(TrainFirstRun.bornTitle), findsOneWidget);
        await tap(find.byTooltip('Back'));
        expect(find.byType(TrainSetupRoute), findsNothing);
        expect(find.text('Set up Train'), findsOneWidget);

        await tap(find.text('Set up Train'));
        await tester.enterText(find.byType(TextField).first, '1996');
        await tester.pumpAndSettle();
        await tap(find.text(TrainFirstRun.next));
        expect(find.text(TrainFirstRun.kitTitle), findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text(TrainFirstRun.bornTitle), findsOneWidget);

        for (int i = 0; i < 10; i++) {
          if (find.text(TrainFirstRun.start).evaluate().isNotEmpty) break;
          if (find.text(TrainFirstRun.startTitle).evaluate().isNotEmpty) {
            await tap(find.text('I’m active'));
          }
          await tap(find.text(TrainFirstRun.next));
        }
        await tap(find.text(TrainFirstRun.start));
      });

      final TrainingProfile saved = writes.trainingProfile!;
      expect(saved.birthYear, 1996);
      expect(find.byType(TrainSetupRoute), findsNothing);
      expect(find.text('Set up Train'), findsNothing);
      final ScheduledSession first = upcoming(
        profile: saved,
        logs: const <SessionLog>[],
        readiness: const Readiness.unknown(),
        now: _now,
      ).first;
      expect(find.text(first.plan.title), findsWidgets);
    });
  }

  test('Train\'s routes open the page they name', () {
    TrainPlace? place(String name) => (routePage(name) as TrainPage).place;
    expect(place('/train'), isNull);
    expect(place('/train/plan'), TrainPlace.plan);
    expect(place('/train/progress'), TrainPlace.progress);
    expect(place('/train/coach'), TrainPlace.coach);
    expect(routePage('/train/settings'), isA<TrainSettingsPage>());
    expect((routePage('/train/session/abc') as SessionDetailPage).logId, 'abc');
    final DebriefPage debrief = routePage('/train/debrief/abc') as DebriefPage;
    expect(debrief.logId, 'abc');
    expect(debrief.celebrate, isFalse);
  });

  testWidgets('moving a session writes the coach\'s own move, which can be '
      'taken back', (WidgetTester tester) async {
    final FakeTrackerWrites writes = FakeTrackerWrites();
    final _Store store = _Store();
    final ScheduledSession friday = _ahead().firstWhere(
      (ScheduledSession s) => s.at.weekday == DateTime.friday,
    );
    final DateTime saturday = addDays(_today, 3);

    await withClock(Clock.fixed(_now), () async {
      await _pump(
        tester,
        writes: writes,
        store: store,
        home: const TrainPage(place: TrainPlace.plan),
      );
      expect(find.byType(PlanPlace), findsOneWidget);
      await tester.tap(find.text(PlanPlace.moveLabel));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Fri 11 · ${friday.plan.title}'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(MoveSessionSheet),
          matching: find.text('Sat 12'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(MoveSessionSheet.action));
      await tester.pumpAndSettle();
    });

    final AuthoredWeek week = store.state.weeks.single;
    final PlannedSession moved = week.sessions.singleWhere(
      (PlannedSession s) => s.ref.day == saturday,
    );
    expect(moved.snapshot.spec.title, friday.plan.title);
    expect(
      week.sessions.where(
        (PlannedSession s) => s.ref.day == startOfDay(friday.at),
      ),
      isEmpty,
    );
    // The person moved it, not the coach: the plan stays the table's.
    expect(store.state.runsPlan, isFalse);
    expect(store.state.undos, hasLength(1));
    expect(store.state.undos.single.until, addDays(_today, 1));
    expect(store.messages.single.role, MessageRole.event);
    expect(writes.sessionLogs, isEmpty);
  });

  testWidgets('Plan\'s Ask for changes opens the Coach place ready to type', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(_now), () async {
      await _pump(
        tester,
        writes: FakeTrackerWrites(),
        coach: true,
        home: const TrainPage(place: TrainPlace.plan),
      );
      await tester.ensureVisible(find.text(PlanPlace.askLabel));
      await tester.tap(find.text(PlanPlace.askLabel));
      await tester.pumpAndSettle();
    });
    expect(find.byType(CoachPlace), findsOneWidget);
    final EditableText field = tester.widget<EditableText>(
      find.descendant(
        of: find.byType(CoachPlace),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.focusNode.hasFocus, isTrue);
  });

  testWidgets('a debrief left for Coach brings the home there, ready to type', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, writes: FakeTrackerWrites(), coach: true);
      final ProviderContainer container = ProviderScope.containerOf(
        tester.element(find.byType(TrainPage)),
      );
      container.read(coachDraftProvider.notifier).request();
      container.read(debriefLeftForProvider.notifier).go(TrainPlace.coach);
      await tester.pumpAndSettle();
      expect(container.read(debriefLeftForProvider), isNull);
    });
    expect(find.byType(CoachPlace), findsOneWidget);
    final EditableText field = tester.widget<EditableText>(
      find.descendant(
        of: find.byType(CoachPlace),
        matching: find.byType(EditableText),
      ),
    );
    expect(field.focusNode.hasFocus, isTrue);
  });

  testWidgets('a place opened by name over the home is the same home', (
    WidgetTester tester,
  ) async {
    final GlobalKey<NavigatorState> navigator = GlobalKey<NavigatorState>();
    await withClock(Clock.fixed(_now), () async {
      await _pump(
        tester,
        writes: FakeTrackerWrites(),
        home: const Scaffold(),
        navigator: navigator,
      );
      navigator.currentState!.pushNamed(TrainPage.route).ignore();
      await tester.pumpAndSettle();
      expect(find.byType(TodayPlace), findsOneWidget);

      navigator.currentState!.pushNamed('/train/coach').ignore();
      await tester.pumpAndSettle();
      expect(find.byType(CoachPlace), findsOneWidget);
      expect(find.byType(TodayPlace), findsNothing);

      // One home on the stack: one step back leaves Train.
      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(find.byType(TrainPage), findsNothing);
      expect(navigator.currentState!.canPop(), isFalse);

      // The place is remembered while the app runs.
      navigator.currentState!.pushNamed(TrainPage.route).ignore();
      await tester.pumpAndSettle();
      expect(find.byType(CoachPlace), findsOneWidget);

      navigator.currentState!.pop();
      await tester.pumpAndSettle();
      navigator.currentState!.pushNamed('/train/plan').ignore();
      await tester.pumpAndSettle();
      expect(find.byType(PlanPlace), findsOneWidget);
    });
  });

  group('the inbox', () {
    SessionLog log(
      String id, {
      required DateTime at,
      SessionOutcome outcome = SessionOutcome.done,
      int? effort,
      Felt? nextDay,
    }) => SessionLog(
      id: id,
      sessionKey: 'n-w05-str-a',
      plannedFor: startOfDay(at),
      outcome: outcome,
      loggedAt: at,
      effort: effort,
      feltNextDay: nextDay,
    );

    List<InboxKind> kinds(List<InboxItem> items) => <InboxKind>[
      for (final InboxItem i in items) i.kind,
    ];

    test('is empty when nothing waits', () {
      expect(
        inboxOf(profile: _profile, logs: const <SessionLog>[], now: _now),
        isEmpty,
      );
    });

    test('asks where to start before anything else', () {
      final TrainingProfile unplaced = TrainingProfile(
        weekSetAt: _profile.weekSetAt,
        startedOn: _profile.startedOn,
        birthYear: 1996,
        startWeek: null,
      );
      expect(
        kinds(
          inboxOf(
            profile: unplaced,
            logs: const <SessionLog>[],
            now: _now,
            intake: IntakeCardState.start,
          ),
        ).first,
        InboxKind.placement,
      );
    });

    test('asks about yesterday\'s session the next morning, once', () {
      final SessionLog yesterday = log(
        'y',
        at: _now.subtract(const Duration(hours: 14)),
        effort: 13,
      );
      expect(
        kinds(
          inboxOf(profile: _profile, logs: <SessionLog>[yesterday], now: _now),
        ),
        <InboxKind>[InboxKind.nextDay],
      );
      expect(
        inboxOf(
          profile: _profile,
          logs: <SessionLog>[
            log('y', at: yesterday.loggedAt!, effort: 13, nextDay: Felt.good),
          ],
          now: _now,
        ),
        isEmpty,
      );
    });

    test('keeps a debrief that was put off for two days, then lets it go', () {
      final SessionLog unanswered = log(
        'd',
        at: _now.subtract(const Duration(hours: 2)),
      );
      expect(
        kinds(
          inboxOf(profile: _profile, logs: <SessionLog>[unanswered], now: _now),
        ),
        contains(InboxKind.debrief),
      );
      expect(
        kinds(
          inboxOf(
            profile: _profile,
            logs: <SessionLog>[unanswered],
            now: _now.add(debriefFreshFor),
          ),
        ),
        isNot(contains(InboxKind.debrief)),
      );
      // Answered, it waits on the coach's debrief while one can be asked for,
      // until the coach writes.
      final SessionLog answered = log(
        'a',
        at: unanswered.loggedAt!,
        effort: 13,
      );
      final List<InboxItem> asks = inboxOf(
        profile: _profile,
        logs: <SessionLog>[answered],
        now: _now,
        coachOn: true,
      );
      expect(kinds(asks), <InboxKind>[InboxKind.debrief]);
      expect(asks.single.title, 'Your coach’s debrief');
      expect(
        inboxOf(
          profile: _profile,
          logs: <SessionLog>[answered],
          now: _now,
          coachOn: true,
          messages: <CoachMessage>[
            CoachMessage(
              role: MessageRole.coach,
              at: _now.subtract(const Duration(hours: 1)),
              text: 'Good session.',
              trigger: CoachTrigger.afterSession,
            ),
          ],
        ),
        isEmpty,
      );
      // A skipped session has nothing to debrief.
      expect(
        kinds(
          inboxOf(
            profile: _profile,
            logs: <SessionLog>[
              log(
                's',
                at: unanswered.loggedAt!,
                outcome: SessionOutcome.skipped,
              ),
            ],
            now: _now,
          ),
        ),
        isNot(contains(InboxKind.debrief)),
      );
    });
  });

  test('a past day with no log and no record shows what was planned, '
      'as not done', () {
    final DateTime monday = addDays(_today, -2);
    final List<PlanDay> week = planWeek(
      monday: monday,
      now: _now,
      profile: _profile,
      logs: const <SessionLog>[],
      ahead: _ahead(),
      menu: coachMenu(_profile.equipment, cardio: _profile.cardio),
    );
    expect(week, hasLength(7));
    List<TrainSessionState> states(int day) => <TrainSessionState>[
      for (final PlanEntry e in week[day].entries) e.state,
    ];
    expect(states(0), isNotEmpty);
    expect(states(0), everyElement(TrainSessionState.skipped));
    expect(
      week.first.entries.map((PlanEntry e) => e.log),
      everyElement(isNull),
    );
    expect(states(1), isEmpty);
    expect(states(2), isNotEmpty);
    expect(states(2), everyElement(TrainSessionState.today));
    expect(states(4), everyElement(TrainSessionState.planned));
  });
}

// Saves land in [stored], which the test's profile provider follows, as the
// journal's stream would.
class _ProfileWrites extends FakeTrackerWrites {
  _ProfileWrites(this.stored);

  final ValueNotifier<TrainingProfile?> stored;

  @override
  Future<SentWrite> saveTrainingProfile(TrainingProfile p) async {
    final SentWrite sent = await super.saveTrainingProfile(p);
    stored.value = p;
    return sent;
  }
}
