// What each theme costs: frames scheduled, what repaints, and how long a
// frame takes to build, paint and composite, on Today at 1170x2532 physical
// pixels (390x844 at 3x), at rest and through a press, a saved entry, a
// sheet, the fan, a place switch, a pushed page, the switch-over and launch.
// Skipped unless asked for; SKIN picks one theme by id, PERF_OUT names a
// file for the rows as JSON.
//   flutter test test/skin_perf_test.dart --dart-define=SKIN_PERF=true \\
//       --dart-define=SKIN=lava --dart-define=PERF_OUT=<file>
// flutter_tester runs in debug mode and draws in software, so every time
// here ranks one theme against another and against Paper, and says nothing
// absolute about a phone. Counts (frames, repaints, layers, canvas calls,
// particles, tickers) are exact.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/appearance_settings.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/page_transitions.dart';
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
import 'package:tracker/train/ui/train_ui.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/widgets/log_fan.dart';
import 'package:tracker/widgets/place_bar.dart';
import 'package:tracker/widgets/settings_card.dart';
import 'package:tracker/widgets/tally_row.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'render_fonts.dart';
import 'shell_harness.dart';

const bool _on = bool.fromEnvironment('SKIN_PERF');
const String _only = String.fromEnvironment('SKIN');
const String _out = String.fromEnvironment('PERF_OUT');

const List<String> _ids = <String>[
  'paper',
  'midwinter',
  'terminal',
  'deepfreeze',
  'lava',
  'abyss',
  'neon',
  'bloom',
  'blueprint',
];

// The ids this checkout has: a branch without a theme skips it.
final List<PenchantTheme> _themes = <PenchantTheme>[
  for (final String id in _ids)
    for (final PenchantTheme t in PenchantTheme.all)
      if (t.id == id && (_only.isEmpty || id == _only)) t,
];

const Size _logical = Size(390, 844);
const double _ratio = 3;

final DateTime _now = DateTime(2026, 12, 9, 15, 30);
final DateTime _today = startOfDay(_now);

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

List<Override> _overrides() {
  final User user = FakeUser('someone');
  return <Override>[
    userProvider.overrideWith((ref) => Stream<User?>.value(user)),
    offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
    trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
    memoryJournal(),
    ...shellOverrides(habits: _habits, days: _entries),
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

void _frame(WidgetTester tester, Brightness brightness) {
  tester.view.devicePixelRatio = _ratio;
  tester.view.physicalSize = _logical * _ratio;
  tester.view.padding = const FakeViewPadding(top: 47 * 3, bottom: 34 * 3);
  tester.platformDispatcher.platformBrightnessTestValue = brightness;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
}

// The app as main.dart builds it.
Widget _app(GlobalKey frame, Widget home, {bool launch = false}) =>
    RepaintBoundary(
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
                SkinHost(launch: launch, child: child!),
            home: home,
          );
        },
      ),
    );

Finder _labelled(String label) => find.textContaining(
  RegExp('^${RegExp.escape(label)}\$', caseSensitive: false),
);

// Every frame the binding draws, for the life of the file.
int _drawn = 0;
bool _counting = false;

/// What a canvas was asked to do, without drawing it.
class _Ops implements Canvas {
  int calls = 0;
  int saveLayers = 0;
  int blurs = 0;
  int imageFilters = 0;
  int shaders = 0;
  int paths = 0;
  int paragraphs = 0;
  int vertices = 0;
  int images = 0;
  int _saves = 1;

  void _paint(Object? a) {
    if (a is! Paint) return;
    if (a.maskFilter != null) blurs++;
    if (a.imageFilter != null) imageFilters++;
    if (a.shader != null) shaders++;
  }

  @override
  int getSaveCount() => _saves;

  @override
  void save() => _saves++;

  @override
  void saveLayer(Rect? bounds, Paint paint) {
    _saves++;
    saveLayers++;
    calls++;
    _paint(paint);
  }

  @override
  void restore() {
    if (_saves > 1) _saves--;
  }

  @override
  void restoreToCount(int count) {
    if (count >= 1 && count < _saves) _saves = count;
  }

  @override
  Float64List getTransform() => Matrix4.identity().storage;

  @override
  Rect getLocalClipBounds() => Rect.largest;

  @override
  Rect getDestinationClipBounds() => Rect.largest;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final String name = invocation.memberName.toString();
    if (!name.contains('"draw')) return null;
    calls++;
    if (name.contains('Path') || name.contains('Shadow')) paths++;
    if (name.contains('Paragraph')) paragraphs++;
    if (name.contains('Vertices') ||
        name.contains('Points') ||
        name.contains('Atlas')) {
      vertices++;
    }
    if (name.contains('Image') || name.contains('Picture')) images++;
    invocation.positionalArguments.forEach(_paint);
    return null;
  }
}

double _median(List<double> v) => _at(v, 0.5);
double _p95(List<double> v) => _at(v, 0.95);

double _at(List<double> v, double q) {
  if (v.isEmpty) return 0;
  final List<double> s = List<double>.of(v)..sort();
  return s[((s.length - 1) * q).round()];
}

double _round(double v, [int places = 2]) =>
    double.parse(v.toStringAsFixed(places));

// The widgets that made [object], nearest first.
String _who(RenderObject object, int depth) {
  final Object? creator = object.debugCreator;
  final String chain = creator is DebugCreator
      ? creator.element.debugGetCreatorChain(depth)
      : '${object.runtimeType}';
  if (object is! RenderCustomPaint) return chain;
  return '${object.painter?.runtimeType ?? '-'}/'
      '${object.foregroundPainter?.runtimeType ?? '-'} in $chain';
}

List<MapEntry<K, int>> _top<K>(Map<K, int> counts, int most) =>
    (counts.entries.toList()..sort((MapEntry<K, int> a, MapEntry<K, int> b) {
          return b.value.compareTo(a.value);
        }))
        .take(most)
        .toList();

final List<Map<String, Object?>> _rows = <Map<String, Object?>>[];

SkinHostState _host(WidgetTester tester) =>
    tester.state<SkinHostState>(find.byType(SkinHost));

/// Pumps [seconds] at [hz] and reports what the app did in them: frames it
/// asked for (a pump draws only a scheduled frame), time in each, what
/// repainted, layers, canvas calls of the custom painters that repainted,
/// particles and tickers. [raster] is how many frames to also draw to an
/// image at 3x, timed.
Future<void> _measure(
  WidgetTester tester,
  GlobalKey frame,
  String theme,
  String scenario, {
  required double seconds,
  int hz = 60,
  int raster = 0,
  bool light = false,
  Future<void> Function(int tick)? during,
}) async {
  final SkinHostState host = _host(tester);
  final int ticks = (seconds * hz).round();
  final Duration tick = Duration(microseconds: 1000000 ~/ hz);
  final double screen = _logical.width * _logical.height;

  int ambient = 0, effects = 0;
  void onAmbient() => ambient++;
  void onEffects() => effects++;
  host.ambientFrame.addListener(onAmbient);
  host.frame.addListener(onEffects);

  int objects = 0;
  final Set<RenderObject> boundaries = <RenderObject>{};
  final Set<RenderCustomPaint> customs = <RenderCustomPaint>{};
  final Map<RenderObject, int> repaints = <RenderObject, int>{};
  final Map<String, int> painters = <String, int>{};
  debugOnProfilePaint = (RenderObject child) {
    // A child painted is its nearest boundary repainted: a clean boundary
    // is composited without painting its children.
    if (child.isRepaintBoundary) return;
    objects++;
    final RenderObject? parent = child.parent;
    if (parent != null && parent.isRepaintBoundary) boundaries.add(parent);
    if (child is RenderCustomPaint) {
      customs.add(child);
      final String who = _who(child, 5);
      painters[who] = (painters[who] ?? 0) + 1;
    }
  };

  final List<double> ms = <double>[];
  final List<double> rasterMs = <double>[];
  final Stopwatch watch = Stopwatch();
  int frames = 0, painted = 0, fullScreen = 0, sampled = 0;
  int ticking = 0, particles = 0, tickers = 0, layers = 0, offscreen = 0;
  double pixels = 0;
  final _Ops ops = _Ops();
  int customPaints = 0;
  final int rasterEvery = raster == 0 ? 0 : (ticks ~/ raster).clamp(1, ticks);

  for (int i = 0; i < ticks; i++) {
    await during?.call(i);
    final int before = _drawn;
    objects = 0;
    boundaries.clear();
    customs.clear();
    watch
      ..reset()
      ..start();
    await tester.pump(tick);
    watch.stop();
    if (host.ticking) ticking++;
    if (host.liveParticles > particles) particles = host.liveParticles;
    final int callbacks = SchedulerBinding.instance.transientCallbackCount;
    if (callbacks > tickers) tickers = callbacks;
    if (rasterEvery > 0 && i % rasterEvery == rasterEvery ~/ 2) {
      final RenderRepaintBoundary box =
          frame.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final Stopwatch w = Stopwatch()..start();
        final ui.Image image = await box.toImage(pixelRatio: _ratio);
        w.stop();
        rasterMs.add(w.elapsedMicroseconds / 1000);
        image.dispose();
      });
    }
    if (_drawn == before) continue;
    frames++;
    ms.add(watch.elapsedMicroseconds / 1000);
    if (objects > 0) painted++;
    bool whole = false;
    for (final RenderObject b in boundaries) {
      final double area = b.paintBounds.width * b.paintBounds.height;
      pixels += area * _ratio * _ratio;
      repaints[b] = (repaints[b] ?? 0) + 1;
      if (area >= screen * 0.8) whole = true;
    }
    if (whole) fullScreen++;
    if (light) continue;
    // Every sixth frame that painted: what its custom painters asked of
    // the canvas, and the layer tree it left.
    if (objects > 0 && painted % 6 == 1) {
      sampled++;
      customPaints += customs.length;
      for (final RenderCustomPaint c in customs) {
        c.painter?.paint(ops, c.size);
        c.foregroundPainter?.paint(ops, c.size);
      }
      int count = 0, saving = 0;
      void walk(Layer layer) {
        count++;
        if (layer is OpacityLayer ||
            layer is ShaderMaskLayer ||
            layer is ColorFilterLayer ||
            layer is ImageFilterLayer ||
            layer is BackdropFilterLayer) {
          saving++;
        }
        if (layer is ContainerLayer) {
          for (Layer? c = layer.firstChild; c != null; c = c.nextSibling) {
            walk(c);
          }
        }
      }

      walk(tester.binding.renderViews.first.debugLayer!);
      if (count > layers) layers = count;
      if (saving > offscreen) offscreen = saving;
    }
  }

  debugOnProfilePaint = null;
  host.ambientFrame.removeListener(onAmbient);
  host.frame.removeListener(onEffects);

  double per(num n) => _round(n / seconds, 1);
  double each(num n) => sampled == 0 ? 0 : _round(n / sampled, 1);
  _rows.add(<String, Object?>{
    'theme': theme,
    'scenario': scenario,
    'seconds': seconds,
    'hz': hz,
    'frames_per_s': per(frames),
    'painted_frames_per_s': per(painted),
    'full_screen_repaints_per_s': per(fullScreen),
    'repainted_megapixels_per_s': per(pixels / 1e6),
    'boundaries_repainting': repaints.length,
    'ambient_fires_per_s': per(ambient),
    'effect_fires_per_s': per(effects),
    'frame_ms_median': _round(_median(ms)),
    'frame_ms_p95': _round(_p95(ms)),
    'frame_ms_total_per_s': _round(
      ms.fold<double>(0, (double a, double b) => a + b) / seconds,
      1,
    ),
    'raster_ms_median': _round(_median(rasterMs), 1),
    'raster_ms_p95': _round(_p95(rasterMs), 1),
    'custom_paints_per_frame': each(customPaints),
    'canvas_calls_per_frame': each(ops.calls),
    'save_layers_per_frame': each(ops.saveLayers),
    'blurs_per_frame': each(ops.blurs),
    'shaders_per_frame': each(ops.shaders),
    'paths_per_frame': each(ops.paths),
    'paragraphs_per_frame': each(ops.paragraphs),
    'vertices_per_frame': each(ops.vertices),
    'images_per_frame': each(ops.images),
    'layers_max': layers,
    'offscreen_layers_max': offscreen,
    'particles_max': particles,
    'tickers_max': tickers,
    'host_ticking_share': _round(ticking / ticks),
    'backdrops_mounted': find.byType(SkinBackdrop).evaluate().length,
    // Per second, largest first: each boundary that repainted (its size and
    // the widgets that made it) and each custom painter that painted.
    'boundaries': <String, double>{
      for (final MapEntry<RenderObject, int> e in _top(repaints, 10))
        '${e.key.paintBounds.width.round()}x'
            '${e.key.paintBounds.height.round()} ${_who(e.key, 4)}': per(
          e.value,
        ),
    },
    'painters': <String, double>{
      for (final MapEntry<String, int> e in _top(painters, 14))
        e.key: per(e.value),
    },
  });
}

Future<void> _pumpShell(
  WidgetTester tester,
  GlobalKey frame,
  Override opened, {
  bool launch = false,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: <Override>[..._overrides(), opened],
      child: _app(frame, const Homepage(), launch: launch),
    ),
  );
  if (launch) return;
  await tester.pump();
  for (int i = 0; i < 60; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

// Lets presses, overlays, particles and the undo bar finish.
Future<void> _drain(WidgetTester tester, [int seconds = 12]) async {
  for (int i = 0; i < seconds * 20; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

// The afternoon's clock, running with the test's time.
Future<void> _afternoon(WidgetTester tester, Future<void> Function() body) {
  final Clock fake = tester.binding.clock;
  final DateTime start = fake.now();
  return withClock(Clock(() => _now.add(fake.now().difference(start))), body);
}

void _table() {
  const List<(String, String)> columns = <(String, String)>[
    ('theme', 'theme'),
    ('scenario', 'scenario'),
    ('frames_per_s', 'frames/s'),
    ('painted_frames_per_s', 'painted/s'),
    ('full_screen_repaints_per_s', 'full/s'),
    ('repainted_megapixels_per_s', 'Mpx/s'),
    ('frame_ms_median', 'ms med'),
    ('frame_ms_p95', 'ms p95'),
    ('frame_ms_total_per_s', 'ms/s'),
    ('raster_ms_median', 'raster'),
    ('save_layers_per_frame', 'saveL'),
    ('blurs_per_frame', 'blur'),
    ('shaders_per_frame', 'shader'),
    ('paths_per_frame', 'path'),
    ('paragraphs_per_frame', 'text'),
    ('canvas_calls_per_frame', 'calls'),
    ('layers_max', 'layers'),
    ('offscreen_layers_max', 'offscr'),
    ('particles_max', 'parts'),
    ('tickers_max', 'tickers'),
    ('backdrops_mounted', 'bdrops'),
  ];
  final StringBuffer out = StringBuffer()
    ..writeln('| ${columns.map(((String, String) c) => c.$2).join(' | ')} |')
    ..writeln('|${columns.map((_) => '---').join('|')}|');
  for (final Map<String, Object?> row in _rows) {
    out.writeln(
      '| ${columns.map(((String, String) c) => '${row[c.$1] ?? ''}').join(' | ')} |',
    );
  }
  stdout.writeln(out);
  if (_out.isNotEmpty) {
    File(_out)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(const JsonEncoder.withIndent(' ').convert(_rows));
  }
}

void main() {
  setUpAll(loadRenderFonts);
  tearDownAll(() {
    if (_on) _table();
  });

  for (final PenchantTheme theme in _themes) {
    final Brightness shown = theme.brightnesses.last;
    final String id = theme.id;
    final Override opened = savedThemeProvider.overrideWithValue(theme);

    void begin(WidgetTester tester) {
      SharedPreferences.setMockInitialValues(<String, Object>{
        ThemeChoice.key: id,
      });
      _frame(tester, shown);
      if (!_counting) {
        _counting = true;
        SchedulerBinding.instance.addPersistentFrameCallback((_) => _drawn++);
      }
      addTearDown(() => debugOnProfilePaint = null);
    }

    testWidgets('$id: Today at rest, a press, an entry saved', (
      WidgetTester tester,
    ) async {
      begin(tester);
      final GlobalKey frame = GlobalKey();
      await _afternoon(tester, () async {
        await _pumpShell(tester, frame, opened);
        await _measure(tester, frame, id, 'rest', seconds: 10, raster: 8);
        await _measure(
          tester,
          frame,
          id,
          'rest at 120 Hz',
          seconds: 1,
          hz: 120,
        );
        // A minute untouched, stepped at the host's longest tick.
        await _measure(
          tester,
          frame,
          id,
          'the idle minute',
          seconds: 60,
          hz: 20,
          light: true,
        );
        await _measure(tester, frame, id, 'rest after 60 s', seconds: 5);

        TestGesture? finger;
        final Offset button = tester.getCenter(
          find.descendant(
            of: find.byType(PlaceBar),
            matching: _labelled(TrainPlace.today.label),
          ),
        );
        await _measure(
          tester,
          frame,
          id,
          'press',
          seconds: 6,
          raster: 6,
          during: (int i) async {
            if (i == 2) finger = await tester.startGesture(button);
            if (i == 10) await finger!.up();
          },
        );

        // The skin's moment as logOne marks it, from a tally tile.
        final Finder tile = find.byType(TallyRow).first;
        await _measure(
          tester,
          frame,
          id,
          'entry saved',
          seconds: 6,
          raster: 6,
          during: (int i) async {
            if (i != 2) return;
            SkinHost.mark(
              tester.element(tile),
              SkinOccasion.entrySaved,
              at: tester.getCenter(tile),
            );
          },
        );
        await _drain(tester);
      });
    }, skip: !_on);

    testWidgets('$id: a sheet over Today, the fan, a place switch', (
      WidgetTester tester,
    ) async {
      begin(tester);
      final GlobalKey frame = GlobalKey();
      await _afternoon(tester, () async {
        await _pumpShell(tester, frame, opened);
        final NavigatorState navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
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
        await _measure(tester, frame, id, 'sheet opening', seconds: 1);
        await _measure(
          tester,
          frame,
          id,
          'rest under a sheet',
          seconds: 5,
          raster: 4,
        );
        navigator.pop();
        await _drain(tester, 2);

        TestGesture? finger;
        final Offset log = tester.getCenter(find.byType(LogButton));
        await _measure(
          tester,
          frame,
          id,
          'fan open',
          seconds: 2,
          raster: 6,
          during: (int i) async {
            if (i == 2) finger = await tester.startGesture(log);
            if (i == 20) await finger!.up();
          },
        );
        // Past the Log button's press.
        await _drain(tester, 8);
        await _measure(tester, frame, id, 'rest under the fan', seconds: 3);
        navigator.pop();
        await _drain(tester, 2);

        final Offset training = tester.getCenter(
          find.descendant(
            of: find.byType(PlaceBar),
            matching: _labelled(TrainPlace.training.label),
          ),
        );
        await _measure(
          tester,
          frame,
          id,
          'place switch',
          seconds: 1.5,
          raster: 6,
          during: (int i) async {
            if (i == 2) await tester.tapAt(training);
          },
        );
        // Past the place button's press.
        await _drain(tester, 8);
        await _measure(tester, frame, id, 'rest on Training', seconds: 5);
        await _drain(tester);
      });
    }, skip: !_on);

    testWidgets('$id: a pushed page', (WidgetTester tester) async {
      begin(tester);
      final GlobalKey frame = GlobalKey();
      await _afternoon(tester, () async {
        await _pumpShell(tester, frame, opened);
        final NavigatorState navigator = tester.state<NavigatorState>(
          find.byType(Navigator).first,
        );
        await _measure(
          tester,
          frame,
          id,
          'page push',
          seconds: 1,
          raster: 6,
          during: (int i) async {
            if (i != 2) return;
            unawaited(
              navigator.push(
                DialPageRoute<void>(
                  builder: (_) => const CardPage(
                    title: 'A pushed page',
                    children: <Widget>[
                      CardSectionLabel('Pushed'),
                      DialCard(
                        top: 0,
                        children: <Widget>[
                          CardRow(label: 'A row on it'),
                          CardRow(label: 'Another'),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
        await _drain(tester, 2);
        await _measure(
          tester,
          frame,
          id,
          'rest on a pushed page',
          seconds: 5,
          raster: 4,
        );
        await _drain(tester);
      });
    }, skip: !_on);

    testWidgets('$id: the switch-over from Paper', (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      begin(tester);
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final GlobalKey frame = GlobalKey();
      await tester.pumpWidget(
        ProviderScope(child: _app(frame, const AppearanceSettings())),
      );
      await _drain(tester, 3);
      await _measure(
        tester,
        frame,
        id,
        'switch-over',
        seconds: 4,
        raster: 8,
        during: (int i) async {
          if (i == 2) await tester.tap(_labelled(theme.name));
        },
      );
      await _drain(tester);
    }, skip: !_on || id == 'paper');

    testWidgets('$id: launch', (WidgetTester tester) async {
      begin(tester);
      final GlobalKey frame = GlobalKey();
      await _afternoon(tester, () async {
        await _pumpShell(tester, frame, opened, launch: true);
        await _measure(tester, frame, id, 'launch', seconds: 5, raster: 8);
        await _drain(tester);
      });
    }, skip: !_on);

    // The backdrop and the veil each painted alone, 30 frames a second
    // apart from the third second on: what one costs to record and to draw
    // at 3x, and what it asks of the canvas.
    testWidgets('$id: its layers alone', (WidgetTester tester) async {
      final DialPalette palette = shown == Brightness.dark
          ? theme.dark!
          : theme.light!;
      for (final (String name, SkinLayer? layer) in <(String, SkinLayer?)>[
        ('backdrop alone', theme.skin.backdrop),
        ('veil alone', theme.skin.veil),
      ]) {
        if (layer == null) continue;
        final List<double> record = <double>[];
        final List<double> draw = <double>[];
        final _Ops ops = _Ops();
        const int frames = 30;
        for (int i = 0; i < frames; i++) {
          final SkinLayerState state = SkinLayerState(
            time: 3 + i / 30,
            palette: palette,
            still: false,
            padding: const EdgeInsets.only(top: 47, bottom: 34),
          );
          layer.paint(ops, _logical, state);
          final ui.PictureRecorder recorder = ui.PictureRecorder();
          final Canvas canvas = Canvas(recorder)..scale(_ratio);
          final Stopwatch w = Stopwatch()..start();
          layer.paint(canvas, _logical, state);
          w.stop();
          record.add(w.elapsedMicroseconds / 1000);
          final ui.Picture picture = recorder.endRecording();
          if (i % 5 == 0) {
            await tester.runAsync(() async {
              final Stopwatch r = Stopwatch()..start();
              final ui.Image image = await picture.toImage(
                (_logical.width * _ratio).round(),
                (_logical.height * _ratio).round(),
              );
              r.stop();
              draw.add(r.elapsedMicroseconds / 1000);
              image.dispose();
            });
          }
          picture.dispose();
        }
        // Painted at two sizes in turn, as two places of different height
        // do: a layer that keeps what it prepared for one size only makes
        // it again on every paint.
        final List<double> turns = <double>[];
        for (int i = 0; i < 20; i++) {
          final ui.PictureRecorder recorder = ui.PictureRecorder();
          final Canvas canvas = Canvas(recorder);
          final Stopwatch w = Stopwatch()..start();
          layer.paint(
            canvas,
            i.isEven ? _logical : Size(_logical.width, _logical.height - 101),
            SkinLayerState(
              time: 5 + i / 30,
              palette: palette,
              still: false,
              padding: const EdgeInsets.only(top: 47, bottom: 34),
            ),
          );
          w.stop();
          turns.add(w.elapsedMicroseconds / 1000);
          recorder.endRecording().dispose();
        }
        _rows.add(<String, Object?>{
          'theme': id,
          'scenario': name,
          'two_sizes_ms_median': _round(_median(turns)),
          'animated': layer.animated,
          'rests': layer.nextActiveIn(3) != null,
          'frame_ms_median': _round(_median(record)),
          'frame_ms_p95': _round(_p95(record)),
          'raster_ms_median': _round(_median(draw), 1),
          'raster_ms_p95': _round(_p95(draw), 1),
          'canvas_calls_per_frame': _round(ops.calls / frames, 1),
          'save_layers_per_frame': _round(ops.saveLayers / frames, 1),
          'blurs_per_frame': _round(ops.blurs / frames, 1),
          'shaders_per_frame': _round(ops.shaders / frames, 1),
          'paths_per_frame': _round(ops.paths / frames, 1),
          'paragraphs_per_frame': _round(ops.paragraphs / frames, 1),
          'vertices_per_frame': _round(ops.vertices / frames, 1),
          'images_per_frame': _round(ops.images / frames, 1),
        });
      }
    }, skip: !_on || identical(theme.skin, Skin.none));
  }
}
