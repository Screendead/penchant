// Train's home as built: Today and Plan in each of their states, the session
// preview and the home's sheets, at 390x844 in light and dark, the dense
// ones again at twice the text size, and Today and Plan in a wide window. A
// page that scrolls is also written at its full height (-full).
// Skipped unless a directory is given:
//   flutter test test/train_home_render_test.dart --dart-define=RENDER_DIR=<dir>
@Tags(<String>['render'])
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/coach/block.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/intake_bank.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/rewards.dart';
import 'package:tracker/train/coach/session_spec.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/coach/talk.dart';
import 'package:tracker/train/home/eating_page.dart';
import 'package:tracker/train/home/home_actions.dart';
import 'package:tracker/train/home/home_sheets.dart';
import 'package:tracker/train/home/session_preview_page.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/nutrition.dart';
import 'package:tracker/train/plan.dart';
import 'package:tracker/train/programme.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/train_page.dart';
import 'package:tracker/train/train_setup.dart' as setup;
import 'package:tracker/train/train_watch.dart';
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/train/widgets/session_check_in_sheet.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// A Wednesday afternoon.
final DateTime _now = DateTime(2026, 12, 9, 15, 30);
final DateTime _today = startOfDay(_now);
final DateTime _monday = addDays(_today, -2);

TrainingProfile _profile({
  int? startWeek = 6,
  Set<int> weekdays = const <int>{1, 2, 3, 5, 6},
  bool healthAgain = false,
}) => TrainingProfile(
  weekSetAt: DateTime(2026, 12, 7, 8),
  startedOn: DateTime(2026, 11, 2),
  birthYear: 1990,
  startWeek: startWeek,
  weekdays: weekdays,
  equipment: const <Equipment>{Equipment.dumbbells},
  coachSeesHealth: healthAgain,
);

List<ScheduledSession> _ahead(TrainingProfile p, [DateTime? from]) => upcoming(
  profile: p,
  logs: const <SessionLog>[],
  readiness: const Readiness.unknown(),
  now: from ?? _now,
);

SessionLog _logOf(
  ScheduledSession s, {
  required String id,
  required DateTime at,
  SessionOutcome outcome = SessionOutcome.done,
  Felt? felt,
  int sets = 0,
  bool answered = true,
}) => SessionLog(
  id: id,
  sessionKey: s.plan.key,
  plannedFor: startOfDay(s.at),
  outcome: outcome,
  loggedAt: at,
  startedAt: outcome == SessionOutcome.skipped
      ? null
      : at.subtract(const Duration(minutes: 45)),
  effort: answered && outcome != SessionOutcome.skipped ? 13 : null,
  feltNextDay: felt,
  served: snapshotOf(s.plan)?.forLog,
  ref: s.ref,
  results: <SetLog>[
    for (int i = 0; i < sets; i++) SetLog(step: 1 + i ~/ 3, reps: 10, kg: 12.5),
  ],
);

// Monday's session done, with its next-morning check still open on Tuesday
// evening's clock; here it was done yesterday evening.
List<SessionLog> _earlier(TrainingProfile p) {
  final ScheduledSession monday = _ahead(
    p,
    _monday.add(const Duration(hours: 9)),
  ).first;
  return <SessionLog>[
    _logOf(
      monday,
      id: 'mon',
      at: _now.subtract(const Duration(hours: 20)),
      sets: 18,
    ),
  ];
}

CoachState _coach(
  TrainingProfile p, {
  bool owed = true,
  bool runsPlan = false,
  List<AuthoredWeek> weeks = const <AuthoredWeek>[],
}) {
  final SessionPlan easy = weekSessions(
    6,
    equipment: p.equipment,
    cardio: p.cardio,
  ).firstWhere((SessionPlan s) => s.kind != SessionKind.strength);
  return CoachState(
    runsPlan: runsPlan,
    weeks: weeks,
    intake: IntakeState(finishedAt: DateTime(2026, 11, 20)),
    ledger: <LedgerEntry>[
      if (owed)
        LedgerEntry(
          ref: SessionRef(addDays(_today, -4), 1),
          snapshot: snapshotOf(easy),
          closedAt: addDays(_today, -3),
        ),
    ],
    closedThrough: addDays(_today, -1),
    commitments: <Commitment>[
      Commitment(
        id: 'k1',
        what: 'Two walks before Friday',
        made: addDays(_today, -3),
        by: addDays(_today, 1),
        measure: CommitMeasure.workouts,
        target: 2,
      ),
    ],
    undos: <UndoRecord>[
      UndoRecord(
        id: 'u1',
        at: _now.subtract(const Duration(hours: 2)),
        until: addDays(_today, 1),
        summary: 'Moved Easy walk to Thursday',
        changes: const <String, Object?>{'moves': <String, Object?>{}},
      ),
    ],
    block: TrainingBlock(
      start: addDays(_monday, -35),
      weeks: 16,
      goal:
          'Build the base: three sessions a week that feel repeatable, '
          'then a retest of the squat and the brisk mile.',
      phases: const <BlockPhase>[
        BlockPhase(weeks: 4, name: 'Settle in', focus: 'habit'),
        BlockPhase(weeks: 4, name: 'Base', focus: 'volume'),
        BlockPhase(weeks: 4, name: 'Build', focus: 'load'),
        BlockPhase(weeks: 4, name: 'Peak', focus: 'retest'),
      ],
      retests: const <Retest>[],
      setAt: addDays(_monday, -35),
    ),
  );
}

List<StoredMessage> _chat({bool debrief = false}) => <StoredMessage>[
  if (debrief)
    StoredMessage(
      'm2',
      CoachMessage(
        role: MessageRole.coach,
        at: _now.subtract(const Duration(minutes: 5)),
        trigger: CoachTrigger.afterSession,
        text:
            'Every set landed inside the range and the last squats still '
            'moved well. That is the sign to step the load up next time.',
        outcomes: const <ActionOutcome>[
          ActionOutcome(
            type: 'adjust_dose',
            applied: true,
            summary: 'Goblet squat: 12.5 kg to 15 kg from Friday',
            what: 'Goblet squat',
            was: '12.5 kg',
            now: '15 kg',
          ),
          ActionOutcome(
            type: 'adjust_dose',
            applied: true,
            summary: 'Push-up: 2 × 8 from Friday',
            what: 'Push-up',
            was: '3 × 8–12',
            now: '2 × 8',
          ),
        ],
      ),
    ),
  StoredMessage(
    'm1',
    CoachMessage(
      role: MessageRole.coach,
      at: _now.subtract(const Duration(hours: 6)),
      trigger: CoachTrigger.message,
      text:
          'Monday’s squats moved well. Take the 12.5s today and stop two '
          'short of failure.',
    ),
  ),
];

class _Scene {
  const _Scene({
    required this.profile,
    this.logs = const <SessionLog>[],
    this.coach,
    this.chat = const <StoredMessage>[],
    this.place = TrainPlace.today,
    this.coachUsable = true,
    this.large = false,
    this.size = const Size(390, 844),
    this.watch,
  });

  final TrainingProfile? profile;
  final List<SessionLog> logs;
  final CoachState? coach;
  final List<StoredMessage> chat;
  final TrainPlace place;
  final bool coachUsable;
  final bool large;
  final Size size;

  /// What the Workout app's hand-off reports; null where there is none.
  final TrainWatchState? watch;
}

class _Watch extends TrainWatch {
  _Watch(this.fixed);

  final TrainWatchState fixed;

  @override
  TrainWatchState build() => fixed;

  @override
  Future<void> refreshCompleted() async {}
}

// The coach runs the plan and wrote this week: the table's sessions, its own.
CoachState _coachWeek(TrainingProfile p) {
  final List<ScheduledSession> table = upcoming(
    profile: p,
    logs: const <SessionLog>[],
    readiness: const Readiness.unknown(),
    now: _monday.add(const Duration(hours: 6)),
  );
  return CoachState(
    runsPlan: true,
    intake: IntakeState(finishedAt: DateTime(2026, 11, 20)),
    closedThrough: addDays(_today, -1),
    block: _coach(p).block,
    weeks: <AuthoredWeek>[
      AuthoredWeek(
        weekStart: _monday,
        setAt: _monday.subtract(const Duration(hours: 6)),
        why: 'Two strength days either side of the easy work.',
        sessions: <PlannedSession>[
          for (final ScheduledSession s in table)
            if (startOfDay(s.at).isBefore(addDays(_monday, 7)))
              PlannedSession(SessionRef.parse(s.ref)!, snapshotOf(s.plan)!),
        ],
      ),
    ],
  );
}

final TrainingProfile _p = _profile();
final TrainingProfile _restDays = _profile(
  weekdays: const <int>{1, 2, 4, 5, 6},
);
final ScheduledSession _todays = _ahead(_p).first;

final Map<String, _Scene> _scenes = <String, _Scene>{
  'today': _Scene(
    profile: _profile(healthAgain: true),
    logs: _earlier(_p),
    coach: _coach(_p),
    chat: _chat(),
    large: true,
  ),
  'today-wide': _Scene(
    profile: _p,
    logs: _earlier(_p),
    coach: _coach(_p),
    chat: _chat(),
    size: const Size(1280, 800),
  ),
  'today-plain': _Scene(profile: _p, coachUsable: false),
  // Every other row the inbox can hold: a Watch workout to match, a debrief
  // put off from yesterday, the intake, and a week for the coach to start.
  'today-inbox': _Scene(
    profile: _p,
    logs: <SessionLog>[
      _logOf(
        _ahead(_p, addDays(_today, -1).add(const Duration(hours: 6))).first,
        id: 'tue',
        at: _now.subtract(const Duration(hours: 20)),
        sets: 12,
        answered: false,
      ),
    ],
    coach: const CoachState(runsPlan: true),
    chat: _chat(),
    watch: TrainWatchState(
      available: true,
      asked: true,
      allowed: true,
      completed: <String>{_todays.id},
    ),
    large: true,
  ),
  'today-watch-ask': _Scene(
    profile: _p,
    coachUsable: false,
    watch: const TrainWatchState(available: true),
  ),
  'today-done': _Scene(
    profile: _p,
    logs: <SessionLog>[
      _logOf(
        _todays,
        id: 'today',
        at: _now.subtract(const Duration(minutes: 20)),
        sets: 21,
      ),
      ..._earlier(_p),
    ],
    coach: _coach(_p, owed: false),
    chat: _chat(debrief: true),
    large: true,
  ),
  'today-done-unanswered': _Scene(
    profile: _p,
    logs: <SessionLog>[
      _logOf(
        _todays,
        id: 'today',
        at: _now.subtract(const Duration(minutes: 20)),
        sets: 21,
        answered: false,
      ),
    ],
    coach: _coach(_p, owed: false),
    chat: _chat(),
  ),
  'today-skipped': _Scene(
    profile: _p,
    logs: <SessionLog>[
      _logOf(
        _todays,
        id: 'today',
        at: _now.subtract(const Duration(minutes: 20)),
        outcome: SessionOutcome.skipped,
      ),
    ],
    coach: _coach(_p, owed: false),
    chat: _chat(),
  ),
  'today-rest': _Scene(
    profile: _restDays,
    coach: _coach(_restDays, owed: false),
    chat: _chat(),
  ),
  'today-nothing': _Scene(
    profile: _p,
    coach: _coach(
      _p,
      owed: false,
      runsPlan: true,
      weeks: <AuthoredWeek>[
        AuthoredWeek(
          weekStart: _monday,
          sessions: const <PlannedSession>[],
          setAt: _monday,
        ),
        AuthoredWeek(
          weekStart: addDays(_monday, 7),
          sessions: const <PlannedSession>[],
          setAt: _monday,
        ),
      ],
    ),
  ),
  'today-placement': _Scene(profile: _profile(startWeek: null)),
  'today-new': const _Scene(profile: null),
  'plan': _Scene(
    profile: _p,
    logs: _earlier(_p),
    coach: _coach(_p),
    chat: _chat(),
    place: TrainPlace.plan,
    large: true,
  ),
  'plan-wide': _Scene(
    profile: _p,
    logs: _earlier(_p),
    coach: _coach(_p),
    chat: _chat(),
    place: TrainPlace.plan,
    size: const Size(1280, 800),
  ),
  'plan-coach': _Scene(
    profile: _p,
    logs: _earlier(_p),
    coach: _coachWeek(_p),
    chat: _chat(),
    place: TrainPlace.plan,
  ),
  'plan-table': _Scene(
    profile: _p,
    logs: _earlier(_p),
    place: TrainPlace.plan,
    coachUsable: false,
  ),
  'plan-new': const _Scene(profile: null, place: TrainPlace.plan),
};

final Map<String, Widget Function()> _sheets = <String, Widget Function()>{
  'sheet-next-day': () => const NextDayCheckSheet(sessionTitle: 'Strength A'),
  'sheet-log': () => const LogOutcomeSheet(sessionTitle: 'Strength B'),
  'sheet-placement': () => const PlacementSheet(),
  'sheet-health': () => const HealthAgainSheet(
    disclosure: setup.TrainSettingsPage.healthDisclosure,
  ),
  'sheet-move': () => MoveSessionSheet(
    sessions: _ahead(_p),
    days: <DateTime, int>{
      for (int i = 0; i < 7; i++)
        addDays(_today, i): _ahead(_p)
            .where(
              (ScheduledSession s) => startOfDay(s.at) == addDays(_today, i),
            )
            .length,
    },
    today: _today,
  ),
};

Future<void> _shoot(
  WidgetTester tester,
  GlobalKey frame,
  String name,
) => tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  final File file = File('$_dir/home-$name.png');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(png!.buffer.asUint8List());
});

// The page again at the height that shows all of it.
Future<void> _shootFull(
  WidgetTester tester,
  GlobalKey frame,
  String name,
  Size size,
) async {
  final Iterable<ScrollableState> scrolls = tester
      .stateList<ScrollableState>(find.byType(Scrollable))
      .where((ScrollableState s) => s.position.axis == Axis.vertical);
  final double more = scrolls.fold(
    0,
    (double most, ScrollableState s) =>
        s.position.maxScrollExtent > most ? s.position.maxScrollExtent : most,
  );
  if (more <= 0) return;
  tester.view.physicalSize = Size(size.width, size.height + more) * 2;
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
  await _shoot(tester, frame, '$name-full');
}

const List<(String, Brightness, double)> _looks =
    <(String, Brightness, double)>[
      ('light', Brightness.light, 1),
      ('dark', Brightness.dark, 1),
      ('large', Brightness.light, 2),
    ];

void _frame(
  WidgetTester tester,
  Size size,
  Brightness brightness,
  double textScale,
) {
  tester.view.devicePixelRatio = 2;
  tester.view.physicalSize = size * 2;
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Widget _app(GlobalKey frame, Widget home) => RepaintBoundary(
  key: frame,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: appTheme(Brightness.light),
    darkTheme: appTheme(Brightness.dark),
    home: home,
  ),
);

List<Override> _overrides(_Scene scene) {
  final User user = FakeUser('someone');
  return <Override>[
    userProvider.overrideWith((ref) => Stream<User?>.value(user)),
    offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
    trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
    memoryJournal(),
    sealerProvider.overrideWithValue(FakeSealer()),
    trainingProfileProvider.overrideWithValue(
      AsyncData<TrainingProfile?>(scene.profile),
    ),
    sessionLogsProvider.overrideWithValue(
      AsyncData<List<SessionLog>>(scene.logs),
    ),
    everySessionLogProvider.overrideWithValue(
      AsyncData<List<SessionLog>>(scene.logs),
    ),
    coachStateProvider.overrideWithValue(AsyncData<CoachState?>(scene.coach)),
    mealsProvider.overrideWithValue(
      const AsyncData<List<LoggedMeal>>(<LoggedMeal>[]),
    ),
    coachMessagesProvider.overrideWithValue(
      AsyncData<List<StoredMessage>>(scene.chat),
    ),
    coachCallProvider.overrideWithValue(
      scene.coachUsable
          ? (Map<String, Object?> data, Duration timeout) async => null
          : null,
    ),
    readinessProvider.overrideWithValue(const Readiness.unknown()),
    claudeAllowedProvider.overrideWithValue(scene.coachUsable),
    watchWorkoutsProvider.overrideWithValue(null),
    if (scene.watch case final TrainWatchState watch)
      trainWatchProvider.overrideWith(() => _Watch(watch)),
    liveWorkoutProvider.overrideWithValue(
      scene.coachUsable ? FakeLiveWorkout() : null,
    ),
  ];
}

void main() {
  setUpAll(loadRenderFonts);
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  for (final MapEntry<String, _Scene> scene in _scenes.entries) {
    for (final (String look, Brightness brightness, double textScale)
        in _looks) {
      if (textScale > 1 && !scene.value.large) continue;
      testWidgets('Train home, ${scene.key}, $look', (
        WidgetTester tester,
      ) async {
        final Size size = scene.value.size;
        _frame(tester, size, brightness, textScale);
        final GlobalKey frame = GlobalKey();
        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: _overrides(scene.value),
              child: _app(frame, TrainPage(place: scene.value.place)),
            ),
          );
          await tester.pump();
          await tester.pump(const Duration(seconds: 2));
          if (textScale == 1) await _shoot(tester, frame, '${scene.key}-$look');
          if (brightness == Brightness.light) {
            await _shootFull(
              tester,
              frame,
              textScale == 1 ? '${scene.key}-light' : '${scene.key}-large',
              size,
            );
          }
        });
      }, skip: _dir.isEmpty);
    }
  }

  for (final (String look, Brightness brightness, double _) in _looks.take(2)) {
    testWidgets('Train home, setup, $look', (WidgetTester tester) async {
      _frame(tester, const Size(390, 844), brightness, 1);
      final GlobalKey frame = GlobalKey();
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(_scenes['today-new']!),
            child: _app(frame, const TrainPage()),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await tester.tap(find.text('Set up Train'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await _shoot(tester, frame, 'setup-$look');
        if (brightness == Brightness.light) {
          await _shootFull(tester, frame, 'setup-light', const Size(390, 844));
        }
      });
    }, skip: _dir.isEmpty);

    testWidgets('Train home, eating to match, $look', (
      WidgetTester tester,
    ) async {
      _frame(tester, const Size(390, 844), brightness, 1);
      final GlobalKey frame = GlobalKey();
      await withClock(Clock.fixed(_now), () async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: _overrides(_scenes['plan-table']!),
            child: _app(frame, const TrainPage(place: TrainPlace.plan)),
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await tester.ensureVisible(find.text('Eating to match'));
        await tester.tap(find.text('Eating to match'));
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        await _shoot(tester, frame, 'plan-eating-$look');
      });
    }, skip: _dir.isEmpty);
  }

  // Eating to match for several people: the goal and meals change the
  // figures and the lines, never the page's own words.
  IntakeState said(List<String> goals, {int? meals, String? way}) =>
      IntakeState(
        answers: <String, IntakeAnswer>{
          if (goals.isNotEmpty)
            'goals.look': IntakeAnswer(at: _now, choices: goals),
          if (meals != null)
            'diet.meals': IntakeAnswer(at: _now, number: meals),
          if (way != null)
            'diet.way': IntakeAnswer(at: _now, choices: <String>[way]),
        },
      );
  final TrainingProfile weighed = _p.copyWith(bodyKg: 72);
  for (final (String who, TrainingProfile profile, IntakeState intake)
      in <(String, TrainingProfile, IntakeState)>[
        ('gain-3', weighed, said(<String>[goalBuildMuscle], meals: 3)),
        ('gain-1', weighed, said(<String>[goalBuildMuscle], meals: 1)),
        (
          'lose-3',
          weighed,
          said(<String>[goalLoseFat], meals: 3, way: 'Vegetarian'),
        ),
        (
          'lose-1',
          weighed,
          said(<String>[goalLoseFat], meals: 1, way: 'Vegan'),
        ),
        ('health', _p, said(<String>['More energy'])),
      ]) {
    for (final (String look, Brightness brightness, double textScale)
        in _looks) {
      testWidgets('Train home, eating $who, $look', (
        WidgetTester tester,
      ) async {
        const Size size = Size(390, 844);
        _frame(tester, size, brightness, textScale);
        final GlobalKey frame = GlobalKey();
        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: _overrides(_Scene(profile: _p)),
              child: _app(
                frame,
                EatingPage(
                  guide: nutritionFor(
                    profile,
                    strengthDay: true,
                    intake: intake,
                    now: _now,
                  ),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 2));
          if (textScale == 1) await _shoot(tester, frame, 'eating-$who-$look');
          if (brightness == Brightness.light) {
            await _shootFull(
              tester,
              frame,
              textScale == 1 ? 'eating-$who-light' : 'eating-$who-large',
              size,
            );
          }
        });
      }, skip: _dir.isEmpty);
    }
  }

  for (final (String name, ScheduledSession session, bool large)
      in <(String, ScheduledSession, bool)>[
        ('preview', _todays, true),
        (
          'preview-cardio',
          _ahead(_p).firstWhere(
            (ScheduledSession s) => s.plan.kind != SessionKind.strength,
          ),
          false,
        ),
      ]) {
    for (final (String look, Brightness brightness, double textScale)
        in _looks) {
      if (textScale > 1 && !large) continue;
      testWidgets('Train home, $name, $look', (WidgetTester tester) async {
        const Size size = Size(390, 844);
        _frame(tester, size, brightness, textScale);
        final GlobalKey frame = GlobalKey();
        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: _overrides(_Scene(profile: _p)),
              child: _app(
                frame,
                SessionPreviewPage(
                  session: session,
                  hrMax: 184,
                  loads: plannedLoads(session.plan, null, <String, LastSetOf>{
                    for (final Block b in session.plan.groups.expand(
                      (BlockGroup g) => g.blocks,
                    ))
                      if (b.variant != null && b.sets != null)
                        b.variant!: (reps: 10, kg: 12.5),
                  }),
                ),
              ),
            ),
          );
          await tester.pump(const Duration(seconds: 2));
          if (textScale == 1) await _shoot(tester, frame, '$name-$look');
          if (brightness == Brightness.light) {
            await _shootFull(
              tester,
              frame,
              textScale == 1 ? '$name-light' : '$name-large',
              size,
            );
          }
        });
      }, skip: _dir.isEmpty);
    }
  }

  for (final MapEntry<String, Widget Function()> sheet in _sheets.entries) {
    for (final (String look, Brightness brightness, double textScale)
        in _looks) {
      if (textScale > 1 && sheet.key != 'sheet-next-day') continue;
      testWidgets('Train home, ${sheet.key}, $look', (
        WidgetTester tester,
      ) async {
        _frame(tester, const Size(390, 844), brightness, textScale);
        final GlobalKey frame = GlobalKey();
        await tester.pumpWidget(
          _app(frame, const Scaffold(body: SizedBox.expand())),
        );
        // Not awaited: it completes when the sheet closes.
        showTrainSheet<void>(
          tester.element(find.byType(Scaffold)),
          sheet.value(),
        ).ignore();
        await tester.pump();
        await tester.pump(const Duration(seconds: 1));
        if (sheet.key == 'sheet-next-day') {
          await tester.tap(find.text('Drained'));
          await tester.pump(const Duration(milliseconds: 300));
          await tester.pump(const Duration(seconds: 1));
        }
        await _shoot(tester, frame, '${sheet.key}-$look');
      }, skip: _dir.isEmpty);
    }
  }
}

typedef LastSetOf = ({int? reps, double? kg});
