// The render harness for themes: every screen below in each brightness a
// theme offers, at 390x844, and three frame sequences to turn into video
// (a press, the switch-over when the theme is picked, the theme at rest).
// Skipped unless a directory is given; SKIN picks one theme by id.
//   flutter test test/skin_render_test.dart --dart-define=RENDER_DIR=<dir> \\
//       --dart-define=SKIN=midwinter
//   ffmpeg -framerate 60 -i <dir>/midwinter/frames-press-dark/%03d.png \\
//       -pix_fmt yuv420p press.mp4
@Tags(<String>['render'])
library;

import 'dart:async';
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
import 'package:tracker/appearance_settings.dart';
import 'package:tracker/authenticate.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/providers/account_provider.dart';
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
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/design/dial_icons.dart';
import 'package:tracker/design/page_transitions.dart';
import 'package:tracker/design/skins/skin.dart';
import 'package:tracker/design/skins/skin_chrome.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/skin_art/terminal/terminal_art.dart';
import 'package:tracker/design/skins/skin_shape.dart';
import 'package:tracker/train/food/ui/food_page.dart';
import 'package:tracker/train/home/home_sheets.dart';
import 'package:tracker/train/home/plan_place.dart';
import 'package:tracker/widgets/circle_button.dart';
import 'package:tracker/widgets/dial_page.dart' as page;
import 'package:tracker/widgets/pill_toggle.dart';
import 'package:tracker/widgets/settings_card.dart';

import 'fake_account.dart';
import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'render_fonts.dart';
import 'shell_harness.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// A Wednesday afternoon in December.
final DateTime _now = DateTime(2026, 12, 9, 15, 30);
final DateTime _today = startOfDay(_now);

final List<Vice> _habits = <Vice>[
  fakeVice('coffee', name: 'Coffee', unit: Unit.drink),
  fakeVice('takeaway', name: 'Takeaway'),
  fakeVice('alcohol', name: 'Alcohol', unit: Unit.drink),
  fakeVice('late', name: 'Late nights', unit: Unit.time),
  fakeVice('scroll', name: 'Doomscrolling', unit: Unit.minute),
];

// Habit, minute of the day, quantity: a morning and an afternoon so far.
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
        ('Apple and a handful of almonds', 16, 7, 260),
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

List<Override> _overrides(TrainPlace place) {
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
      const AsyncData<List<StoredMessage>>(<StoredMessage>[]),
    ),
    coachCallProvider.overrideWithValue(null),
    readinessProvider.overrideWithValue(const Readiness.unknown()),
    claudeAllowedProvider.overrideWithValue(false),
    watchWorkoutsProvider.overrideWithValue(null),
    liveWorkoutProvider.overrideWithValue(null),
  ];
}

// WIDTH narrows the window (320 is the smallest iPhone width).
const int _width = int.fromEnvironment('WIDTH', defaultValue: 390);

void _frame(WidgetTester tester, Brightness brightness, double textScale) {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = const Size(_width * 3.0, 844 * 3);
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _shoot(
  WidgetTester tester,
  GlobalKey frame,
  String name,
) => tester.runAsync(() async {
  final ui.Image image =
      await (frame.currentContext!.findRenderObject()! as RenderRepaintBoundary)
          .toImage(pixelRatio: 2);
  final ByteData? png = await image.toByteData(format: ui.ImageByteFormat.png);
  final File file = File('$_dir/$name.png');
  await file.parent.create(recursive: true);
  await file.writeAsBytes(png!.buffer.asUint8List());
});

const String _only = String.fromEnvironment('SKIN');

final List<PenchantTheme> _themes = <PenchantTheme>[
  for (final PenchantTheme t in PenchantTheme.all)
    if (_only.isEmpty || t.id == _only) t,
];

// The app as main.dart builds it: the chosen theme, cross-fading on a
// change, under the skin's effect layer.
Widget _app(GlobalKey frame, Widget home) => RepaintBoundary(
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
            SkinHost(child: child!),
        home: home,
      );
    },
  ),
);

// One of each control a skin can dress, Material's and the app's own.
class _Controls extends StatelessWidget {
  const _Controls();

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: SkinGround(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: <Widget>[
              FilledButton(onPressed: () {}, child: const Text('Save entry')),
              const SizedBox(height: 14),
              OutlinedButton(
                onPressed: () {},
                child: const Text('Move a session'),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  TextButton(onPressed: () {}, child: const Text('Cancel')),
                  const FilledButton(onPressed: null, child: Text('Waiting')),
                  FilledButton(
                    style: filledIn(
                      context,
                      fill: scheme.error,
                      ink: scheme.onError,
                    ),
                    onPressed: () {},
                    child: const Text('Delete'),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              TrainButton(label: 'Start session', onPressed: () {}),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TrainButton(
                      label: PlanPlace.moveLabel,
                      kind: TrainButtonKind.outline,
                      onPressed: () {},
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TrainButton(
                      label: 'Skip it',
                      kind: TrainButtonKind.quiet,
                      onPressed: () {},
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  CircleButton(
                    icon: DialGlyph.left,
                    tooltip: 'Back',
                    onPressed: () {},
                  ),
                  CircleButton(
                    icon: DialGlyph.plus,
                    tooltip: 'Add',
                    onPressed: () {},
                    flat: true,
                  ),
                  PillSegments<int>(
                    segments:
                        const <({int value, String label, String spoken})>[
                          (value: 0, label: 'Day', spoken: 'Day'),
                          (value: 1, label: 'Week', spoken: 'Week'),
                          (value: 2, label: 'Month', spoken: 'Month'),
                        ],
                    selected: 1,
                    onChanged: (_) {},
                  ),
                ],
              ),
              const CardSectionLabel('A settings card'),
              DialCard(
                top: 0,
                children: <Widget>[
                  CardRow(
                    label: 'Appearance',
                    value: const Text('Match system'),
                    glyph: DialGlyph.right,
                    onTap: () {},
                  ),
                  CardRow(label: 'Reduce motion', onTap: () {}),
                ],
              ),
              const page.SectionLabel('A page card'),
              const page.DialCard(
                children: <Widget>[
                  Padding(
                    padding: EdgeInsets.all(18),
                    child: Text('Three coffees before noon, most days.'),
                  ),
                ],
              ),
              const SizedBox(height: 22),
              const TrainCard(child: Text('Intervals · 32 min · Zone 4')),
            ],
          ),
        ),
      ),
    );
  }
}

// Material's inputs and the app's bars: a field, chips, a segmented
// button, a checkbox, progress bars and a Train meter.
class _Inputs extends StatefulWidget {
  const _Inputs();

  @override
  State<_Inputs> createState() => _InputsState();
}

class _InputsState extends State<_Inputs> {
  final TextEditingController _field = TextEditingController(
    text: 'Coffee -> tea != worse',
  );

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TrainColors train = TrainColors.of(context);
    final List<TrainHue> hues = <TrainHue>[
      train.dusk,
      train.tide,
      train.leaf,
      train.sun,
      train.flare,
    ];
    return Scaffold(
      body: SkinGround(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
            children: <Widget>[
              TextField(
                controller: _field,
                decoration: const InputDecoration(labelText: 'A note'),
              ),
              const SizedBox(height: 16),
              const TextField(
                decoration: InputDecoration(
                  labelText: 'Grams',
                  errorText: 'More than the day allows',
                ),
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  ChoiceChip(
                    label: const Text('Morning'),
                    selected: true,
                    onSelected: (_) {},
                  ),
                  ChoiceChip(
                    label: const Text('Evening'),
                    selected: false,
                    onSelected: (_) {},
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TrainChoiceChips<int>(
                options: const <(int, String)>[(0, 'Plan'), (1, 'Progress')],
                selected: const <int>{0},
                onTap: (_) {},
              ),
              const SizedBox(height: 16),
              SegmentedButton<int>(
                segments: const <ButtonSegment<int>>[
                  ButtonSegment<int>(value: 0, label: Text('Kg')),
                  ButtonSegment<int>(value: 1, label: Text('Lb')),
                ],
                selected: const <int>{0},
                onSelectionChanged: (_) {},
              ),
              CheckboxListTile(
                value: true,
                onChanged: (_) {},
                title: const Text('Remind me'),
              ),
              const SizedBox(height: 8),
              const SkinProgress(
                value: 0.6,
                child: LinearProgressIndicator(value: 0.6),
              ),
              const SizedBox(height: 12),
              // A bar in a slot too short for a line (an app bar's foot).
              const SizedBox(
                height: 4,
                child: SkinProgress(
                  value: 0.4,
                  child: LinearProgressIndicator(value: 0.4, minHeight: 4),
                ),
              ),
              const SizedBox(height: 16),
              TrainMeter(value: 0.35, hue: train.sun, divisions: 4),
              const SizedBox(height: 16),
              if (TermAnsi.of(context) case final TermAnsi ansi) ...<Widget>[
                TermBox(
                  title: 'Coach',
                  child: Text(
                    '${termBracket('START')} ${termBar(0.3, 10)}',
                    style: TextStyle(
                      color: ansi.warning,
                      fontFeatures: termLiteral,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TermBox(
                  child: Text(
                    'An untitled box, its words wrapping inside it at any '
                    'width.',
                    style: TextStyle(color: ansi.secondary),
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  children: <Widget>[
                    for (final Color c in ansi.colors)
                      Container(width: 20, height: 20, color: c),
                  ],
                ),
                const SizedBox(height: 16),
              ],
              Text('Zones', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  for (final TrainHue hue in hues)
                    Expanded(
                      child: Container(
                        height: 28,
                        color: hue.fill,
                        alignment: Alignment.center,
                        child: Text(
                          '${hues.indexOf(hue) + 1}',
                          style: TextStyle(color: train.onFill),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Builder(
                builder: (BuildContext context) {
                  final TextTheme t = Theme.of(context).textTheme;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      for (final FontWeight w in <FontWeight>[
                        FontWeight.w400,
                        FontWeight.w500,
                        FontWeight.w700,
                      ]) ...<Widget>[
                        Text(
                          'w${w.value} => != -> <= >= ===',
                          style: t.bodyLarge!.copyWith(fontWeight: w),
                        ),
                        Text(
                          'w${w.value} italic fi fl',
                          style: t.bodyLarge!.copyWith(
                            fontWeight: w,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ],
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _pumpShell(
  WidgetTester tester,
  GlobalKey frame,
  TrainPlace place, [
  Override? opened,
]) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[..._overrides(place), ?opened],
      child: _app(frame, const Homepage()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(seconds: 2));
  await tester.pump(const Duration(seconds: 1));
}

// Past the theme's cross-fade and any part still playing in (appearSpan),
// so a still shows the theme at rest.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (int i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

// Text reading [label] in either case: a skin may set labels in capitals.
Finder _labelled(String label) => find.textContaining(
  RegExp('^${RegExp.escape(label)}\$', caseSensitive: false),
);

// Lets a press play out and the last particle fall, so no ticker outlives
// the test.
Future<void> _drain(WidgetTester tester) async {
  for (int i = 0; i < 8; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  setUpAll(loadRenderFonts);

  for (final PenchantTheme theme in _themes) {
    void use() => SharedPreferences.setMockInitialValues(<String, Object>{
      ThemeChoice.key: theme.id,
    });
    // The app opens in the saved theme, as startApp has it do; left to read
    // the choice after the first frame, frames would show Paper cross-fading
    // into the theme.
    final Override opened = savedThemeProvider.overrideWithValue(theme);

    for (final Brightness brightness in theme.brightnesses) {
      final String b = brightness.name;

      for (final TrainPlace place in TrainPlace.values) {
        testWidgets('${theme.name}, ${place.label}, $b', (
          WidgetTester tester,
        ) async {
          use();
          _frame(tester, brightness, 1);
          final GlobalKey frame = GlobalKey();
          await withClock(Clock.fixed(_now), () async {
            await _pumpShell(tester, frame, place, opened);
            await _shoot(tester, frame, '${theme.id}/${place.name}-$b');
          });
        }, skip: _dir.isEmpty);
      }

      testWidgets('${theme.name}, a Food tab, $b', (WidgetTester tester) async {
        use();
        _frame(tester, brightness, 1);
        final GlobalKey frame = GlobalKey();
        await withClock(Clock.fixed(_now), () async {
          await _pumpShell(tester, frame, TrainPlace.food, opened);
          await tester.tap(_labelled(FoodTab.values[1].label).first);
          await _settle(tester);
          await _shoot(tester, frame, '${theme.id}/food-tab-$b');
          await _drain(tester);
        });
      }, skip: _dir.isEmpty);

      testWidgets('${theme.name}, an open sheet, $b', (
        WidgetTester tester,
      ) async {
        use();
        _frame(tester, brightness, 1);
        final GlobalKey frame = GlobalKey();
        await withClock(Clock.fixed(_now), () async {
          await _pumpShell(tester, frame, TrainPlace.training, opened);
          unawaited(
            LogOutcomeSheet.show(
              tester.element(find.byType(Homepage)),
              sessionTitle: 'Strength B',
            ),
          );
          await _settle(tester);
          await _shoot(tester, frame, '${theme.id}/sheet-$b');
          await _drain(tester);
        });
      }, skip: _dir.isEmpty);

      // A page pushed over the controls with a Material sheet open on it:
      // the backdrop under a pushed route, and the theme's sheet.
      testWidgets('${theme.name}, a pushed page and a sheet, $b', (
        WidgetTester tester,
      ) async {
        use();
        _frame(tester, brightness, 1);
        final GlobalKey frame = GlobalKey();
        // The app opens in the saved theme, as startApp has it do: left to
        // read the choice after the first frame, these frames would show
        // Paper cross-fading into the theme under the push.
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[opened],
            child: _app(frame, const _Controls()),
          ),
        );
        await _settle(tester);
        final NavigatorState navigator = tester.state<NavigatorState>(
          find.byType(Navigator),
        );
        unawaited(
          navigator.push(
            DialPageRoute<void>(
              builder: (_) => const CardPage(
                title: 'A pushed page',
                children: <Widget>[
                  CardSectionLabel('Pushed'),
                  DialCard(
                    top: 0,
                    children: <Widget>[CardRow(label: 'A row on it')],
                  ),
                ],
              ),
            ),
          ),
        );
        await tester.pump();
        const Duration tick = Duration(microseconds: 1000000 ~/ 60);
        for (int i = 0; i < 24; i++) {
          await tester.pump(tick);
          await _shoot(
            tester,
            frame,
            '${theme.id}/frames-push-$b/${'$i'.padLeft(3, '0')}',
          );
        }
        await tester.pump(const Duration(seconds: 1));
        await _shoot(tester, frame, '${theme.id}/pushed-$b');
        unawaited(
          showModalBottomSheet<void>(
            context: navigator.context,
            builder: (BuildContext context) => Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 40),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'A Material sheet',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  FilledButton(onPressed: () {}, child: const Text('Done')),
                  TextButton(onPressed: () {}, child: const Text('Not now')),
                ],
              ),
            ),
          ),
        );
        await _settle(tester);
        await _shoot(tester, frame, '${theme.id}/material-sheet-$b');
        await _drain(tester);
      }, skip: _dir.isEmpty);

      testWidgets('${theme.name}, sign in, $b', (WidgetTester tester) async {
        use();
        _frame(tester, brightness, 1);
        final GlobalKey frame = GlobalKey();
        await tester.pumpWidget(
          ProviderScope(
            overrides: <Override>[
              accountProvider.overrideWithValue(FakeAccount()),
            ],
            child: _app(frame, const Authenticate()),
          ),
        );
        await _settle(tester);
        await _shoot(tester, frame, '${theme.id}/sign-in-$b');
      }, skip: _dir.isEmpty);

      for (final (String look, double scale) in <(String, double)>[
        ('', 1),
        ('-large', 2),
      ]) {
        testWidgets('${theme.name}, Appearance$look, $b', (
          WidgetTester tester,
        ) async {
          use();
          _frame(tester, brightness, scale);
          final GlobalKey frame = GlobalKey();
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[opened],
              child: _app(frame, const AppearanceSettings()),
            ),
          );
          await _settle(tester);
          await _shoot(tester, frame, '${theme.id}/appearance$look-$b');
        }, skip: _dir.isEmpty);

        testWidgets('${theme.name}, the inputs$look, $b', (
          WidgetTester tester,
        ) async {
          use();
          _frame(tester, brightness, scale);
          final GlobalKey frame = GlobalKey();
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[opened],
              child: _app(frame, const _Inputs()),
            ),
          );
          await _settle(tester);
          await _shoot(tester, frame, '${theme.id}/inputs$look-$b');
        }, skip: _dir.isEmpty);

        testWidgets('${theme.name}, a dialog and a menu$look, $b', (
          WidgetTester tester,
        ) async {
          use();
          _frame(tester, brightness, scale);
          final GlobalKey frame = GlobalKey();
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[opened],
              child: _app(frame, const _Controls()),
            ),
          );
          await _settle(tester);
          final BuildContext context = tester.element(find.byType(ListView));
          unawaited(
            showDialog<void>(
              context: context,
              builder: (BuildContext context) => AlertDialog(
                title: const Text('Delete this entry?'),
                content: const Text(
                  'It goes from every total. Undo is on '
                  'the bar for a few seconds.',
                ),
                actions: <Widget>[
                  TextButton(onPressed: () {}, child: const Text('Keep')),
                  FilledButton(onPressed: () {}, child: const Text('Delete')),
                ],
              ),
            ),
          );
          await _settle(tester);
          await _shoot(tester, frame, '${theme.id}/dialog$look-$b');
          Navigator.of(context).pop();
          await _settle(tester);
          unawaited(
            showMenu<int>(
              context: context,
              position: const RelativeRect.fromLTRB(40, 200, 40, 0),
              items: const <PopupMenuEntry<int>>[
                PopupMenuItem<int>(value: 0, child: Text('Edit')),
                PopupMenuItem<int>(value: 1, child: Text('Move to yesterday')),
                PopupMenuItem<int>(value: 2, child: Text('Delete')),
              ],
            ),
          );
          await _settle(tester);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Saved. 2 coffees today.')),
          );
          await _settle(tester);
          await _shoot(tester, frame, '${theme.id}/menu$look-$b');
          await _drain(tester);
        }, skip: _dir.isEmpty);

        testWidgets('${theme.name}, the controls$look, $b', (
          WidgetTester tester,
        ) async {
          use();
          _frame(tester, brightness, scale);
          final GlobalKey frame = GlobalKey();
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[opened],
              child: _app(frame, const _Controls()),
            ),
          );
          await _settle(tester);
          await _shoot(tester, frame, '${theme.id}/controls$look-$b');
        }, skip: _dir.isEmpty);
      }
    }

    final Brightness shown = theme.brightnesses.last;
    const Duration tick = Duration(microseconds: 1000000 ~/ 60);

    // A Material button and a Train button pressed together at frame 6 and
    // let go at frame 14: 90 frames at 60 a second, then three stills as
    // the press plays out.
    testWidgets('${theme.name}, a press, frames', (WidgetTester tester) async {
      use();
      _frame(tester, shown, 1);
      final GlobalKey frame = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(
          overrides: <Override>[opened],
          child: _app(frame, const _Controls()),
        ),
      );
      await _settle(tester);
      final String dir = '${theme.id}/frames-press-${shown.name}';
      final List<TestGesture> down = <TestGesture>[];
      for (int i = 0; i < 90; i++) {
        if (i == 6) {
          down
            ..add(
              await tester.startGesture(
                tester.getCenter(find.byType(OutlinedButton).first),
              ),
            )
            ..add(
              await tester.startGesture(
                tester.getCenter(find.byType(TrainButton).first) +
                    const Offset(-60, 0),
                pointer: 9,
              ),
            );
        }
        if (i == 14) {
          for (final TestGesture g in down) {
            await g.up();
          }
        }
        await tester.pump(tick);
        await _shoot(tester, frame, '$dir/${'$i'.padLeft(3, '0')}');
      }
      for (final (int n, int ms) in <int>[700, 1500, 2500].indexed) {
        await tester.pump(Duration(milliseconds: ms));
        await _shoot(tester, frame, '$dir/later-$n');
      }
      await _drain(tester);
    }, skip: _dir.isEmpty);

    // Settings › Appearance in Paper, then this theme's tile tapped at
    // frame 10: 150 frames at 60 a second.
    testWidgets('${theme.name}, the switch-over, frames', (
      WidgetTester tester,
    ) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      _frame(tester, shown, 1);
      final GlobalKey frame = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(child: _app(frame, const AppearanceSettings())),
      );
      await _settle(tester);
      final String dir = '${theme.id}/frames-switch-${shown.name}';
      for (int i = 0; i < 150; i++) {
        if (i == 10) {
          await tester.tap(_labelled(theme.name));
        }
        await tester.pump(tick);
        await _shoot(tester, frame, '$dir/${'$i'.padLeft(3, '0')}');
      }
      await _drain(tester);
    }, skip: _dir.isEmpty || theme.id == PenchantTheme.paper.id);

    // Three seconds of Today at 30 frames a second: the backdrop, the veil
    // and whatever the skin animates at rest.
    testWidgets('${theme.name}, at rest, frames', (WidgetTester tester) async {
      use();
      _frame(tester, shown, 1);
      final GlobalKey frame = GlobalKey();
      // The afternoon's clock, running with the test's time.
      final Clock fake = tester.binding.clock;
      final DateTime start = fake.now();
      await withClock(
        Clock(() => _now.add(fake.now().difference(start))),
        () async {
          await _pumpShell(tester, frame, TrainPlace.today, opened);
          final String dir = '${theme.id}/frames-rest-${shown.name}';
          for (int i = 0; i < 90; i++) {
            await _shoot(tester, frame, '$dir/${'$i'.padLeft(3, '0')}');
            await tester.pump(const Duration(microseconds: 1000000 ~/ 30));
          }
        },
      );
    }, skip: _dir.isEmpty || identical(theme.skin, Skin.none));
  }
}
