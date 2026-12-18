// Today as the app shows it, for tests of what a theme costs: the shell at
// 390x844 and 3x under main.dart's SkinHost, five habits and nine entries,
// on an afternoon whose clock runs with the test's.
library;

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/ui/train_scaffold.dart';
import 'package:tracker/train/watch_workouts.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'shell_harness.dart';

const Size todayLogical = Size(390, 844);
const double todayRatio = 3;

final DateTime todayNow = DateTime(2026, 12, 9, 15, 30);
final DateTime _today = startOfDay(todayNow);

final List<Vice> _habits = <Vice>[
  fakeVice('coffee', name: 'Coffee', unit: Unit.drink),
  fakeVice('takeaway', name: 'Takeaway'),
  fakeVice('alcohol', name: 'Alcohol', unit: Unit.drink),
  fakeVice('late', name: 'Late nights', unit: Unit.time),
  fakeVice('scroll', name: 'Doomscrolling', unit: Unit.minute),
];

const List<(int, int, int)> _day = <(int, int, int)>[
  (3, 40, 1),
  (0, 425, 1),
  (4, 440, 15),
  (0, 580, 1),
  (0, 595, 1),
  (4, 750, 20),
  (1, 770, 2),
  (0, 795, 1),
  (4, 870, 10),
];

List<ViceActivity> _entries(DateTime day) => day == _today
    ? <ViceActivity>[
        for (final (int h, int minute, int q) in _day)
          fakeActivity(_habits[h].id, q, day.add(Duration(minutes: minute))),
      ]
    : const <ViceActivity>[];

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 12, 7, 8),
  startedOn: DateTime(2026, 11, 2),
  birthYear: 1990,
  startWeek: 6,
  weekdays: const <int>{1, 2, 3, 5, 6},
  equipment: const <Equipment>{Equipment.dumbbells},
);

final List<LoggedMeal> _meals = <LoggedMeal>[
  for (final (String text, int hour, int protein, int kcal)
      in <(String, int, int, int)>[
        ('Porridge with berries and yoghurt', 8, 18, 420),
        ('Chicken and rice bowl', 13, 42, 640),
      ])
    LoggedMeal(
      plainMeal(
        day: _today,
        text: text,
        at: _today.add(Duration(hours: hour)),
        proteinG: protein,
        kcal: kcal,
      ),
      createdAt: _today.add(Duration(hours: hour)),
      id: text,
    ),
];

// [messages] are newest first, as the Coach place reads them; [coachOn] lets
// the coach be reached.
List<Override> todayOverrides({
  TrainPlace place = TrainPlace.today,
  List<StoredMessage> messages = const <StoredMessage>[],
  bool coachOn = false,
}) {
  final User user = FakeUser('someone');
  return <Override>[
    userProvider.overrideWith((ref) => Stream<User?>.value(user)),
    offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
    trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
    memoryJournal(),
    ...shellOverrides(place: place, habits: _habits, days: _entries),
    sealerProvider.overrideWithValue(FakeSealer()),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(_profile),
    ),
    sessionLogsProvider.overrideWithValue(
      const AsyncData<List<SessionLog>>(<SessionLog>[]),
    ),
    everySessionLogProvider.overrideWithValue(
      const AsyncData<List<SessionLog>>(<SessionLog>[]),
    ),
    coachStateProvider.overrideWithValue(const AsyncData<CoachState?>(null)),
    mealsProvider.overrideWithValue(AsyncData<List<LoggedMeal>>(_meals)),
    coachMessagesProvider.overrideWithValue(
      AsyncData<List<StoredMessage>>(messages),
    ),
    coachCallProvider.overrideWithValue(
      coachOn ? (Map<String, Object?> data, Duration t) async => null : null,
    ),
    readinessProvider.overrideWithValue(const Readiness.unknown()),
    claudeAllowedProvider.overrideWithValue(coachOn),
    watchWorkoutsProvider.overrideWithValue(null),
    liveWorkoutProvider.overrideWithValue(null),
  ];
}

void todayFrame(WidgetTester tester, Brightness brightness) {
  tester.view.devicePixelRatio = todayRatio;
  tester.view.physicalSize = todayLogical * todayRatio;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

// The app as main.dart builds it.
Widget todayApp(
  GlobalKey frame,
  Widget home, {
  bool launch = false,
  SkinBudget budget = SkinBudget.normal,
}) => RepaintBoundary(
  key: frame,
  child: Consumer(
    builder: (BuildContext context, WidgetRef ref, _) {
      final PenchantTheme theme = ref.watch(themeChoiceProvider);
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: appTheme(Brightness.light, theme),
        darkTheme: appTheme(Brightness.dark, theme),
        themeAnimationDuration: DialMotion.fadeThrough,
        builder: (BuildContext context, Widget? child) =>
            SkinHost(launch: launch, budget: budget, child: child!),
        home: home,
      );
    },
  ),
);

Future<void> pumpToday(
  WidgetTester tester,
  GlobalKey frame,
  Override opened, {
  bool launch = false,
  SkinBudget budget = SkinBudget.normal,
  List<Override>? overrides,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[...overrides ?? todayOverrides(), opened],
      child: todayApp(frame, const Homepage(), launch: launch, budget: budget),
    ),
  );
  if (launch) return;
  await tester.pump();
  for (int i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

// The afternoon's clock, running with the test's time.
Future<void> todayAfternoon(WidgetTester tester, Future<void> Function() body) {
  final Clock fake = tester.binding.clock;
  final DateTime start = fake.now();
  return withClock(
    Clock(() => todayNow.add(fake.now().difference(start))),
    body,
  );
}
