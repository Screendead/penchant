// What Today's dial says and does with the day's meals and sessions, which no
// render shows: what a screen reader hears, where a tap goes, which meals
// have a mark at all, and that one event's beads keep one time.

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/dial_layout.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/main.dart' show generateRoute;
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/counts.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/home/session_preview_page.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/widgets/day_dial.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'shell_harness.dart';
import 'train_food_ui_fixtures.dart' show meal, of, oats, skyr;

final DateTime _now = DateTime(2026, 12, 9, 15, 30);
final DateTime _today = DateTime(2026, 12, 9);

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 12, 7, 8),
  startedOn: DateTime(2026, 12, 7),
  birthYear: 1990,
  startWeek: 6,
  weekdays: const <int>{1, 2, 3, 5, 6},
  equipment: const <Equipment>{Equipment.dumbbells},
);

final ViceActivity _coffee = fakeActivity(
  'coffee',
  1,
  _today.add(const Duration(hours: 10)),
);

Future<void> _pump(WidgetTester tester, List<LoggedMeal> meals) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final User user = FakeUser(ownerID);
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[
        userProvider.overrideWith((Ref ref) => Stream<User?>.value(user)),
        offlineProvider.overrideWithValue(const AsyncData<bool>(false)),
        trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
        memoryJournal(),
        sealerProvider.overrideWithValue(FakeSealer()),
        ...shellOverrides(
          days: (DateTime day) => <ViceActivity>[if (day == _today) _coffee],
        ),
        trainingProfileProvider.overrideWithValue(
          AsyncData<TrainingProfile?>(_profile),
        ),
        sessionLogsProvider.overrideWithValue(
          const AsyncData<List<SessionLog>>(<SessionLog>[]),
        ),
        everySessionLogProvider.overrideWithValue(
          const AsyncData<List<SessionLog>>(<SessionLog>[]),
        ),
        coachStateProvider.overrideWithValue(
          const AsyncData<CoachState?>(CoachState()),
        ),
        coachMessagesProvider.overrideWithValue(
          const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
        ),
        mealsProvider.overrideWithValue(AsyncData<List<LoggedMeal>>(meals)),
        coachCallProvider.overrideWithValue(null),
        readinessProvider.overrideWithValue(const Readiness.unknown()),
        claudeAllowedProvider.overrideWithValue(false),
        watchWorkoutsProvider.overrideWithValue(null),
        liveWorkoutProvider.overrideWithValue(null),
      ],
      child: MaterialApp(
        onGenerateRoute: generateRoute,
        home: const Homepage(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  final LoggedMeal breakfast = meal('breakfast', _today, 'Porridge', <MealItem>[
    of(oats, 60),
  ], time: '08:10');
  final MealItem counted = of(skyr, 150).counting(<ItemCount>[
    ItemCount(habit: 'coffee', amount: 1, entry: _coffee.id),
  ]);

  testWidgets('a screen reader hears the meals and the session, and opens '
      'each', (WidgetTester tester) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final ScheduledSession session = upcoming(
      profile: _profile,
      logs: const <SessionLog>[],
      readiness: const Readiness.unknown(),
      now: _now,
    ).first;
    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, <LoggedMeal>[breakfast]);
      final String dial = tester
          .widget<DayDial>(find.byType(DayDial))
          .semanticsLabel!;
      expect(dial, contains('1 meal.'));
      expect(dial, contains('${session.plan.title} at '));
      expect(dial, endsWith('to do.'));

      tester.semantics.tap(
        find.semantics.byLabel(RegExp(r'^Porridge, 224 kcal, at ')),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FoodPage>(find.byType(FoodPage)).meal, breakfast.id);
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();

      tester.semantics.tap(
        find.semantics.byLabel(RegExp('^${session.plan.title} at .*to do\$')),
      );
      await tester.pumpAndSettle();
      expect(find.byType(SessionPreviewPage), findsOneWidget);
    });
    semantics.dispose();
  });

  testWidgets('a meal marks the rim unless all of it has a bead', (
    WidgetTester tester,
  ) async {
    await withClock(Clock.fixed(_now), () async {
      await _pump(tester, <LoggedMeal>[
        breakfast,
        meal('all', _today, 'Skyr', <MealItem>[counted], time: '10:00'),
        meal('part', _today, 'Skyr and oats', <MealItem>[
          counted,
          of(oats, 40),
        ], time: '12:00'),
        meal('untimed', _today, 'Oats', <MealItem>[of(oats, 40)]),
      ]);
      expect(
        <String>[
          for (final RimMark m
              in tester.widget<DayDial>(find.byType(DayDial)).marks)
            if (m.isMeal) m.id,
        ],
        <String>['meal-breakfast', 'meal-part'],
      );

      // A tap near the dot, not only on it.
      final Rect dial = tester.getRect(find.byType(DayDial));
      await tester.tapAt(
        dial.center +
            dialPoint(dialAngle(8 * 60 + 10), DialFace.disc + 12) *
                (dial.width / DialFace.side),
      );
      await tester.pumpAndSettle();
      expect(tester.widget<FoodPage>(find.byType(FoodPage)).meal, breakfast.id);
    });
  });

  test('beads of one event at one minute stack at one angle and move as one; '
      'at another minute they part', () {
    DialBeadInput bead(String id, double minute, {String? event}) =>
        DialBeadInput(
          id: id,
          habit: id,
          minute: minute,
          radius: 7.5,
          event: event,
        );
    final Map<String, BeadPlacement> placed = layoutBeads(<DialBeadInput>[
      bead('a', 600, event: 'drink'),
      bead('b', 600, event: 'drink'),
      bead('c', 603),
      bead('d', 900, event: 'cake'),
      bead('e', 905, event: 'cake'),
    ]);
    expect(placed['a']!.angle, placed['b']!.angle);
    expect(placed['b']!.track - placed['a']!.track, 16);
    expect(
      (placed['c']!.position - placed['a']!.position).distance,
      greaterThanOrEqualTo(15),
    );
    expect(placed['d']!.track, placed['e']!.track);

    // Four of the largest stay between the hub and the rim.
    final List<double> deep = stackTracks(const <double>[14, 14, 14, 14]);
    expect(deep.first - 14, greaterThanOrEqualTo(DialFace.hub));
    expect(deep.last + 14, lessThanOrEqualTo(DialFace.disc + 0.001));
  });

  test('a late session stops at midnight', () {
    final RimArc arc = RimArc(23 * 60 + 50, 45);
    expect(arc.end, closeTo(dialAngle(24 * 60), 1e-9));
  });
}
