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
import 'package:tracker/main.dart' show generateRoute;
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_place.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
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
import 'package:tracker/train/player/session_player.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';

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

Future<void> _pump(
  WidgetTester tester, {
  required FakeTrackerWrites writes,
  TrainingProfile? profile,
  List<SessionLog> logs = const <SessionLog>[],
  _Store? store,
  Widget? home,
  GlobalKey<NavigatorState>? navigator,
}) async {
  tester.view.physicalSize = const Size(390 * 3, 2400 * 3);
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
        trainingProfileProvider.overrideWithValue(
          AsyncData<TrainingProfile?>(profile ?? _profile),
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
        coachMessagesProvider.overrideWithValue(
          const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
        ),
        coachStoreProvider.overrideWithValue(store ?? _Store()),
        coachCallProvider.overrideWithValue(null),
        readinessProvider.overrideWithValue(const Readiness.unknown()),
        claudeAllowedProvider.overrideWithValue(false),
        watchWorkoutsProvider.overrideWithValue(null),
        liveWorkoutProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        navigatorKey: navigator,
        onGenerateRoute: generateRoute,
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

        await tester.tap(find.text(SessionPlayerPage.startLabel));
        await tester.pump();
        // The clock stands still, so the steps are walked with Next.
        for (int i = 0; i < 200; i++) {
          if (find
              .text(SessionPlayerPage.finishedTitle)
              .evaluate()
              .isNotEmpty) {
            break;
          }
          await tester.tap(find.byTooltip(SessionPlayerPage.nextTooltip));
          await tester.pump();
        }
        await tester.tap(find.text(SessionPlayerPage.logLabel));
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
            now: _now.add(debriefWaits),
          ),
        ),
        isNot(contains(InboxKind.debrief)),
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
