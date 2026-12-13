// Renders Train's settings, the loads editor and first run as PNGs, to judge
// beside the mocks:
//
//   flutter test test/train_settings_render_test.dart --dart-define=RENDER_DIR=<dir>
//
// Skipped without RENDER_DIR.

import 'dart:io';
import 'dart:ui' as ui;

import 'package:clock/clock.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/loads.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/settings/coach_settings_page.dart';
import 'package:tracker/train/settings/kit_page.dart';
import 'package:tracker/train/settings/loads_editor_page.dart';
import 'package:tracker/train/settings/more_pages.dart';
import 'package:tracker/train/settings/schedule_page.dart';
import 'package:tracker/train/settings/session_cues.dart';
import 'package:tracker/train/train_setup.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/train/widgets/placement.dart';

import 'fake_sealer.dart';
import 'fake_writes.dart';
import 'fakes.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

final DateTime _now = DateTime(2026, 12, 8, 9, 30);

const PlateRack _plates = PlateRack(
  handleKg: 2,
  handles: 2,
  plates: <Plates>[
    (kg: 0.5, count: 4),
    (kg: 1.25, count: 4),
    (kg: 2.5, count: 4),
    (kg: 5, count: 2),
  ],
);
const ListRack _bells = ListRack(weights: <double>[8, 12, 16], count: 1);

TrainingProfile _profile({
  KitLoads? kit = const KitLoads(db: _plates, kb: _bells),
  bool pounds = false,
  Set<Equipment> equipment = const <Equipment>{
    Equipment.dumbbells,
    Equipment.kettlebell,
    Equipment.band,
    Equipment.bench,
  },
}) => TrainingProfile(
  weekSetAt: DateTime(2026, 10, 6, 8),
  startedOn: DateTime(2026, 10, 6),
  birthYear: 1990,
  startWeek: 1,
  bodyKg: 70,
  trainAtMinute: 18 * 60 + 30,
  weekdays: const <int>{1, 3, 5, 6},
  equipment: equipment,
  cardio: CardioActivity.running,
  notify: true,
  coachSeesHealth: true,
  coachHealthSeen: coachHealthWords,
  liftsInPounds: pounds,
  kit: kit,
);

final CoachState _coach = CoachState(
  runsPlan: true,
  seesHabits: true,
  habitsWords: coachHabitsWords,
  intake: IntakeState(
    answers: <String, IntakeAnswer>{
      'style.tone': IntakeAnswer(
        at: DateTime(2026, 10, 6),
        choices: const <String>['Blunt: tell it straight'],
      ),
      'push.overall': IntakeAnswer(at: DateTime(2026, 10, 6), number: 7),
      'schedule.minutes': IntakeAnswer(at: DateTime(2026, 10, 6), number: 45),
    },
  ),
);

typedef _Case = ({
  Widget page,
  TrainingProfile? profile,
  CoachState? coach,
  bool ios,
  double width,
  Future<void> Function(WidgetTester tester)? act,
  bool grow,
});

_Case _case(
  Widget page, {
  TrainingProfile? profile,
  CoachState? coach,
  bool ios = true,
  double width = 390,
  Future<void> Function(WidgetTester tester)? act,
  bool grow = true,
}) => (
  page: page,
  profile: profile ?? _profile(),
  coach: coach ?? _coach,
  ios: ios,
  width: width,
  act: act,
  grow: grow,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _continue(WidgetTester tester) =>
    _tap(tester, find.text(TrainFirstRun.next));

// First run, answered as far as [step] (0 is the year).
Future<void> Function(WidgetTester) _firstRun(int step) =>
    (WidgetTester tester) async {
      await tester.enterText(find.byType(TextField), '1990');
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      if (step == 0) return;
      await _continue(tester);
      await _tap(tester, find.text('Dumbbells'));
      await _tap(tester, find.text('Bench'));
      if (step == 1) return;
      await _continue(tester);
      if (step == 2) return;
      await _continue(tester); // cardio
      if (step == 3) return;
      await _continue(tester); // days
      if (step == 4) return;
      await _continue(tester); // when
      if (step == 5) return;
      await _continue(tester);
      await _tap(tester, find.text(placementChoices[1].label));
      if (step == 6) return;
      await _continue(tester);
    };

final Map<String, _Case> _cases = <String, _Case>{
  'settings': _case(const TrainSettingsPage()),
  'settings-wide': _case(const TrainSettingsPage(), width: 1100),
  'settings-mac': _case(const TrainSettingsPage(), ios: false),
  'settings-restart': _case(
    const TrainSettingsPage(),
    grow: false,
    act: (WidgetTester tester) =>
        _tap(tester, find.text(TrainSettingsPage.restartLabel)),
  ),
  'kit': _case(const TrainKitPage()),
  'kit-gym-no-loads': _case(
    const TrainKitPage(),
    profile: _profile(
      kit: null,
      equipment: <Equipment>{Equipment.gym, Equipment.dumbbells},
    ),
  ),
  'loads-plates': _case(const LoadsEditorPage(kit: Equipment.dumbbells)),
  'loads-plates-wide': _case(
    const LoadsEditorPage(kit: Equipment.dumbbells),
    width: 1100,
  ),
  'loads-plates-pounds': _case(
    const LoadsEditorPage(kit: Equipment.dumbbells),
    profile: _profile(pounds: true),
  ),
  'loads-plates-add': _case(
    const LoadsEditorPage(kit: Equipment.dumbbells),
    grow: false,
    act: (WidgetTester tester) =>
        _tap(tester, find.text(LoadsEditorPage.addPlate)),
  ),
  'loads-plates-other': _case(
    const LoadsEditorPage(kit: Equipment.dumbbells),
    grow: false,
    act: (WidgetTester tester) async {
      await _tap(tester, find.text(LoadsEditorPage.addPlate));
      await _tap(tester, find.text(LoadsEditorPage.otherPlate));
      await tester.enterText(find.byType(TextField), '3.75');
      await tester.pumpAndSettle();
    },
  ),
  'loads-empty': _case(
    const LoadsEditorPage(kit: Equipment.dumbbells),
    profile: _profile(kit: null),
  ),
  'loads-list': _case(const LoadsEditorPage(kit: Equipment.kettlebell)),
  'loads-dial': _case(
    const LoadsEditorPage(kit: Equipment.dumbbells),
    profile: _profile(
      kit: KitLoads(
        db: ListRack(
          weights: <double>[for (int i = 0; i < 15; i++) 3 + 1.5 * i],
          count: 2,
          range: (from: 3, to: 24, by: 1.5),
        ),
        kb: _bells,
      ),
    ),
  ),
  'loads-dial-pick': _case(
    const LoadsEditorPage(kit: Equipment.dumbbells),
    act: (WidgetTester tester) async {
      await _tap(tester, find.text(LoadsEditorPage.adjustableMode));
      await _tap(tester, find.text('2.5 to 25 kg in 2.5s'));
    },
  ),
  'kit-dial': _case(
    const TrainKitPage(),
    profile: _profile(
      kit: KitLoads(
        db: ListRack(
          weights: <double>[for (int i = 0; i < 15; i++) 3 + 1.5 * i],
          count: 2,
          range: (from: 3, to: 24, by: 1.5),
        ),
        kb: _bells,
      ),
    ),
  ),
  'schedule': _case(const TrainSchedulePage()),
  'coach': _case(const TrainCoachSettingsPage()),
  'coach-no-email': _case(const TrainCoachSettingsPage()),
  'units': _case(const TrainUnitsPage()),
  'session-cues': _case(const TrainSessionCuesPage()),
  'watch': _case(const TrainWatchPage()),
  'watch-mac': _case(const TrainWatchPage(), ios: false),
  'about': _case(const TrainAboutPage()),
  'programme': _case(const TrainProgrammePage()),
  'first-born': _case(
    const TrainFirstRun(),
    profile: null,
    coach: const CoachState(),
    act: _firstRun(0),
  ),
  'first-kit': _case(
    const TrainFirstRun(),
    profile: null,
    coach: const CoachState(),
    act: _firstRun(1),
  ),
  'first-loads': _case(
    const TrainFirstRun(),
    profile: null,
    coach: const CoachState(),
    act: _firstRun(2),
  ),
  'first-cardio': _case(
    const TrainFirstRun(),
    profile: null,
    coach: const CoachState(),
    act: _firstRun(3),
  ),
  'first-days': _case(
    const TrainFirstRun(),
    profile: null,
    coach: const CoachState(),
    act: _firstRun(4),
  ),
  'first-when': _case(
    const TrainFirstRun(),
    profile: null,
    coach: const CoachState(),
    act: _firstRun(5),
  ),
  'first-start': _case(
    const TrainFirstRun(),
    profile: null,
    coach: const CoachState(),
    act: _firstRun(6),
  ),
  'first-coach': _case(
    const TrainFirstRun(),
    profile: null,
    coach: const CoachState(),
    act: _firstRun(7),
  ),
};

class _FakeCalendar implements CalendarSource {
  @override
  Future<CalendarAccess> access() async => CalendarAccess.full;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<CalendarEvent>> events(DateTime start, DateTime end) async =>
      const <CalendarEvent>[];
}

class _FakeWatch implements WatchWorkouts {
  @override
  Future<bool> isAvailable() async => true;
  @override
  Future<bool> requestAccess({bool ask = true}) async => true;
  @override
  Future<void> scheduleWeek(
    List<ScheduledSession> sessions, {
    required int hrMax,
    required CardioActivity cardio,
  }) async {}
  @override
  Future<void> preview(
    ScheduledSession session, {
    required int hrMax,
    required CardioActivity cardio,
  }) async {}
  @override
  Future<Set<String>> completedIds(DateTime since) async => <String>{};
}

Future<void> _loadFonts() async {
  for (final (String family, String file) in <(String, String)>[
    (DialFonts.display, 'RedHatDisplay'),
    (DialFonts.text, 'RedHatText'),
    (DialFonts.mono, 'RedHatMono'),
  ]) {
    await (FontLoader(
      family,
    )..addFont(rootBundle.load('assets/fonts/$file-Variable.ttf'))).load();
  }
}

void main() {
  setUpAll(_loadFonts);

  for (final (String look, Brightness brightness, double textScale)
      in <(String, Brightness, double)>[
        ('light', Brightness.light, 1),
        ('dark', Brightness.dark, 1),
        ('large', Brightness.light, 2),
      ]) {
    for (final MapEntry<String, _Case> c in _cases.entries) {
      // Wide and Mac views are layout checks: one look is enough.
      final bool once =
          c.key.endsWith('-wide') ||
          c.key.endsWith('-mac') ||
          c.key == 'coach-no-email';
      if (once && look != 'light') continue;
      testWidgets('renders Train settings, ${c.key}, $look', (
        WidgetTester tester,
      ) async {
        final _Case page = c.value;
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(page.width * 2, 844 * 2);
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = textScale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        // The live dot pulses for as long as it shows; a still frame settles.
        if (c.key.startsWith('watch')) {
          tester.platformDispatcher.accessibilityFeaturesTestValue =
              const FakeAccessibilityFeatures(disableAnimations: true);
          addTearDown(
            tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
          );
        }
        SharedPreferences.setMockInitialValues(<String, Object>{
          'trainWatchAsked': false,
        });
        if (page.ios) debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        final GlobalKey frame = GlobalKey();
        final User user = FakeUser('someone');

        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[
                userProvider.overrideWith((ref) => Stream<User?>.value(user)),
                offlineProvider.overrideWith(
                  (ref) => Stream<bool>.value(false),
                ),
                trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
                memoryJournal(),
                sealerProvider.overrideWithValue(FakeSealer()),
                trainingProfileProvider.overrideWithValue(
                  AsyncData<TrainingProfile?>(page.profile),
                ),
                sessionLogsProvider.overrideWithValue(
                  const AsyncData<List<SessionLog>>(<SessionLog>[]),
                ),
                weighInsProvider.overrideWithValue(
                  AsyncData<List<LoggedWeighIn>>(<LoggedWeighIn>[
                    LoggedWeighIn(
                      WeighIn(at: DateTime(2026, 12, 7, 7, 40), kg: 82.4),
                      id: 'w1',
                      createdAt: DateTime(2026, 12, 7, 7, 40),
                    ),
                  ]),
                ),
                bodyHealthProvider.overrideWith((ref) async => BodyHealth.none),
                everySessionLogProvider.overrideWithValue(
                  const AsyncData<List<SessionLog>>(<SessionLog>[]),
                ),
                coachStateProvider.overrideWithValue(
                  AsyncData<CoachState?>(page.coach),
                ),
                claudeAllowedProvider.overrideWithValue(
                  c.key != 'coach-no-email',
                ),
                calendarSourceProvider.overrideWithValue(
                  page.ios ? _FakeCalendar() : null,
                ),
                watchWorkoutsProvider.overrideWithValue(
                  page.ios ? _FakeWatch() : null,
                ),
                liveWorkoutProvider.overrideWithValue(
                  page.ios ? FakeLiveWorkout() : null,
                ),
              ],
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light),
                  darkTheme: appTheme(Brightness.dark),
                  home: page.page,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          await page.act?.call(tester);
          // As tall as the page's content, so one PNG shows all of it.
          if (page.grow) {
            final ScrollableState scroll = tester.state<ScrollableState>(
              find.byType(Scrollable).first,
            );
            final double extra = scroll.position.maxScrollExtent;
            if (extra > 0) {
              tester.view.physicalSize = Size(
                page.width * 2,
                (844 + extra) * 2,
              );
              await tester.pumpAndSettle();
            }
          }
        });
        debugDefaultTargetPlatformOverride = null;

        await tester.runAsync(() async {
          final ui.Image image =
              await (frame.currentContext!.findRenderObject()!
                      as RenderRepaintBoundary)
                  .toImage(pixelRatio: 2);
          final ByteData? png = await image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          await File(
            '$_dir/train-settings-${c.key}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty);
    }
  }
}
