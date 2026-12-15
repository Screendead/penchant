// Mood's coach switch and Apple Health switch under Paper and Terminal: the
// coach's "What your coach sees" with the mood row, its disclosure, Settings'
// Preview card with the State of Mind row and its remove question, light and
// dark at 390 pt and at 320 pt with the largest text. At the largest text it
// fails on any overflow, so those run without RENDER_DIR too:
//
//   flutter test test/mood/mood_coach_health_render_test.dart --dart-define=RENDER_DIR=<dir>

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
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/mood/mood_health_settings.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/state_of_mind.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/package_info_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/settings.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/settings/coach_settings_page.dart';
import 'package:tracker/train/settings/train_settings_page.dart';
import 'package:tracker/train/watch_workouts.dart';

import '../fake_account.dart';
import '../fake_writes.dart';
import '../fakes.dart';
import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const double _largest = 3.1;

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 10, 6, 8),
  startedOn: DateTime(2026, 10, 6),
  birthYear: 1990,
  startWeek: 1,
  bodyKg: 70,
  weekdays: const <int>{1, 3, 5},
  equipment: const <Equipment>{Equipment.dumbbells},
);

class _FakeCalendar implements CalendarSource {
  @override
  Future<CalendarAccess> access() async => CalendarAccess.full;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<CalendarEvent>> events(DateTime start, DateTime end) async =>
      const <CalendarEvent>[];
}

class _FakeStateOfMind extends StateOfMindWriter {
  const _FakeStateOfMind();

  @override
  Future<bool> available() async => true;
}

List<Override> _overrides(User user, {required bool seesMood}) => <Override>[
  userProvider.overrideWith((ref) => Stream<User?>.value(user)),
  userProfileProvider.overrideWith((ref) => Stream<User?>.value(user)),
  accountProvider.overrideWithValue(FakeAccount()),
  exportShareProvider.overrideWithValue(FakeExportShare()),
  packageInfoProvider.overrideWith(
    (ref) async => PackageInfo(
      appName: 'Penchant',
      packageName: 'penchant',
      version: '0.2.0',
      buildNumber: '212',
    ),
  ),
  offlineProvider.overrideWith((ref) => Stream<bool>.value(false)),
  trackerWritesProvider.overrideWithValue(FakeTrackerWrites()),
  memoryJournal(),
  trainingProfileProvider.overrideWithValue(
    AsyncData<TrainingProfile?>(_profile),
  ),
  sessionLogsProvider.overrideWithValue(
    const AsyncData<List<SessionLog>>(<SessionLog>[]),
  ),
  everySessionLogProvider.overrideWithValue(
    const AsyncData<List<SessionLog>>(<SessionLog>[]),
  ),
  weighInsProvider.overrideWithValue(
    const AsyncData<List<LoggedWeighIn>>(<LoggedWeighIn>[]),
  ),
  bodyHealthProvider.overrideWith((ref) async => BodyHealth.none),
  coachStateProvider.overrideWithValue(
    AsyncData<CoachState?>(
      CoachState(seesMood: seesMood, moodWords: seesMood ? coachMoodWords : 0),
    ),
  ),
  claudeAllowedProvider.overrideWithValue(true),
  calendarSourceProvider.overrideWithValue(_FakeCalendar()),
  watchWorkoutsProvider.overrideWithValue(null),
  liveWorkoutProvider.overrideWithValue(null),
  stateOfMindWriterProvider.overrideWithValue(const _FakeStateOfMind()),
];

typedef _Case = ({
  Widget page,
  String find,
  bool seesMood,
  bool health,
  bool tap,
});

final Map<String, _Case> _cases = <String, _Case>{
  'coach-mood': (
    page: const TrainCoachSettingsPage(),
    find: TrainSettingsPage.moodLabel,
    seesMood: true,
    health: false,
    tap: false,
  ),
  'coach-mood-ask': (
    page: const TrainCoachSettingsPage(),
    find: TrainSettingsPage.moodLabel,
    seesMood: false,
    health: false,
    tap: true,
  ),
  'settings-health': (
    page: const Settings(),
    find: MoodHealthCopy.label,
    seesMood: false,
    health: true,
    tap: false,
  ),
  'settings-health-remove': (
    page: const Settings(),
    find: MoodHealthCopy.label,
    seesMood: false,
    health: true,
    tap: true,
  ),
};

void main() {
  setUpAll(loadRenderFonts);

  for (final PenchantTheme theme in <PenchantTheme>[
    PenchantTheme.paper,
    PenchantTheme.byId('terminal'),
  ]) {
    for (final (String look, Brightness brightness, double width, double scale)
        in <(String, Brightness, double, double)>[
          ('light', Brightness.light, 390, 1),
          ('dark', Brightness.dark, 390, 1),
          ('320-largest', Brightness.light, 320, _largest),
          ('320-largest-dark', Brightness.dark, 320, _largest),
        ]) {
      // A theme made for one brightness renders it whatever is asked for.
      if (theme.resolve(brightness) != brightness) continue;
      for (final MapEntry<String, _Case>(key: String name, value: _Case c)
          in _cases.entries) {
        testWidgets('renders $name, ${theme.id} $look', (
          WidgetTester tester,
        ) async {
          tester.view.devicePixelRatio = 2;
          tester.view.physicalSize = Size(width * 2, 844 * 2);
          tester.view.padding = const FakeViewPadding(
            top: 47 * 2,
            bottom: 34 * 2,
          );
          tester.platformDispatcher.platformBrightnessTestValue = brightness;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(
            tester.platformDispatcher.clearPlatformBrightnessTestValue,
          );
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
          addTearDown(() => debugDefaultTargetPlatformOverride = null);
          final User user = FakeUser(ownerID);
          SharedPreferences.setMockInitialValues(<String, Object>{
            MoodPreview.enabledKey: true,
            StateOfMindChoice.keyOf(user.uid): c.health,
          });
          final GlobalKey frame = GlobalKey();
          final bool skinned = theme.id != PenchantTheme.paper.id;
          await withClock(Clock.fixed(DateTime(2026, 12, 15, 9)), () async {
            await tester.pumpWidget(
              ProviderScope(
                overrides: _overrides(user, seesMood: c.seesMood),
                child: RepaintBoundary(
                  key: frame,
                  child: MaterialApp(
                    debugShowCheckedModeBanner: false,
                    theme: appTheme(Brightness.light, theme),
                    darkTheme: appTheme(Brightness.dark, theme),
                    builder: skinned
                        ? (BuildContext context, Widget? child) =>
                              SkinHost(child: child!)
                        : null,
                    home: c.page,
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            if (c.page is TrainCoachSettingsPage) {
              // The foot above names mood only where its switch shows.
              expect(
                find.text(TrainSettingsPage.runsPlanFootMood),
                findsOneWidget,
              );
            }
            await tester.scrollUntilVisible(
              find.text(c.find),
              300,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.pumpAndSettle();
            await Scrollable.ensureVisible(
              tester.element(find.text(c.find)),
              alignment: 0.4,
            );
            await tester.pumpAndSettle();
            final Finder toggle = find.descendant(
              of: find.ancestor(
                of: find.text(c.find),
                matching: find.byWidgetPredicate(
                  (Widget w) => w is MergeSemantics,
                ),
              ),
              matching: find.byType(Switch),
            );
            expect(tester.widget<Switch>(toggle).value, c.seesMood || c.health);
            if (c.tap) {
              await tester.ensureVisible(toggle);
              await tester.pumpAndSettle();
              await tester.tap(toggle);
              await tester.pumpAndSettle();
              expect(find.byType(AlertDialog), findsOneWidget);
            }
            expect(tester.takeException(), isNull);
          });
          if (_dir.isEmpty) return;
          await tester.runAsync(() async {
            final ui.Image image =
                await (frame.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: 2);
            final ByteData? png = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            await Directory(_dir).create(recursive: true);
            await File(
              '$_dir/$name-${theme.id}-$look.png',
            ).writeAsBytes(png!.buffer.asUint8List());
          });
        }, skip: _dir.isEmpty && scale != _largest);
      }
    }
  }
}
