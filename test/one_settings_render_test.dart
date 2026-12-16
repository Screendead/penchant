// Renders the one Settings page and two of its pages (Coach, Claude in your journal), light and dark at
// 390x844, and each at 320 pt with the largest text, as PNGs. At the largest
// text it also fails on any overflow, so it runs without RENDER_DIR too:
//
//   flutter test test/one_settings_render_test.dart --dart-define=RENDER_DIR=docs/pitch/round-29/settings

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
import 'package:tracker/about_page.dart';
import 'package:tracker/account/claude_access.dart';
import 'package:tracker/claude/claude_settings_page.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/diagnostics/console/console_card.dart';
import 'package:tracker/diagnostics/console/console_snapshot.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/diagnostics/diagnostics_page.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/account_provider.dart';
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

import 'fake_account.dart';
import 'fake_writes.dart';
import 'fakes.dart';
import 'render_theme.dart';
import 'render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');

// iOS's largest accessibility text size.
const double _largest = 3.1;

final DateTime _now = DateTime(2026, 12, 13, 9, 30);

final TrainingProfile _profile = TrainingProfile(
  weekSetAt: DateTime(2026, 10, 6, 8),
  startedOn: DateTime(2026, 10, 6),
  birthYear: 1990,
  startWeek: 1,
  bodyKg: 70,
  trainAtMinute: 18 * 60 + 30,
  weekdays: const <int>{1, 3, 5, 6},
  equipment: const <Equipment>{Equipment.dumbbells, Equipment.bench},
  cardio: CardioActivity.running,
  notify: true,
);

final Map<String, Widget> _pages = <String, Widget>{
  'settings': const Settings(),
  'coach': const TrainCoachSettingsPage(),
  'claude': const ClaudeSettingsPage(),
  'about': const AboutPage(),
  'diagnostics': const DiagnosticsPage(),
  // The same page with Full chosen, its warning showing.
  'diagnostics-full': const DiagnosticsPage(),
  // Diagnostics again, scrolled to the console after a probe ran.
  'console': const DiagnosticsPage(),
  // Diagnostics again, scrolled to the event log; only for the eye, since the
  // diagnostics sweep at the largest text already lays out every row.
  'diagnostics-log': const DiagnosticsPage(),
};

const String _probe =
    'sql: select area, code, count(*) as n from events group by code '
    'order by n desc, code';

ConsoleSnapshot _consoleSnapshot() => ConsoleSnapshot(
  version: '0.2.0',
  build: '212',
  now: _now,
  today: DateTime(2026, 12, 13),
  vices: const <Vice>[],
  entries: const <ViceActivity>[],
  notes: const <DayNote>[],
  events: diag.events,
  runs: diag.runs,
);

// A morning's events for the Diagnostics page's log.
void _seedEvents() {
  diag.forget();
  void at(int minutesAgo, DiagCode code, Map<String, Object> fields) =>
      withClock(
        Clock.fixed(_now.subtract(Duration(minutes: minutesAgo))),
        () => diag.event(code, fields),
      );
  at(95, DiagCode.healthSync, <String, Object>{
    'ms': 412,
    'metrics': 14,
    'spans': 2,
    'stored': true,
    'kept': true,
    'whole': 0,
    'changedDays': 3,
    'written': true,
  });
  at(60, DiagCode.schedulerResult, <String, Object>{
    'outcome': WatchScheduleOutcome.scheduled,
    'sent': 4,
    'built': 4,
    'wanted': 4,
    'held': 4,
  });
  at(12, DiagCode.watchStartAsked, <String, Object>{
    'session': DiagId('2026-12-13-0'),
    'kind': SessionKind.strength,
    'cardio': CardioActivity.running,
    'linked': true,
  });
  at(11, DiagCode.watchStartTimeout, <String, Object>{
    'ms': const Duration(seconds: 30),
  });
  at(3, DiagCode.claudeCallFailed, <String, Object>{
    'fn': DiagReason('coachTalk'),
    'ms': const Duration(milliseconds: 40210),
    'retried': false,
    'code': DiagReason('deadline-exceeded'),
  });
}

void main() {
  setUpAll(loadRenderFonts);

  testWidgets('Settings > Coach without Train set up says so', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: <Override>[
          userProvider.overrideWith(
            (ref) => Stream<User?>.value(FakeUser(ownerID)),
          ),
          trainingProfileProvider.overrideWithValue(
            const AsyncData<TrainingProfile?>(null),
          ),
          coachStateProvider.overrideWithValue(
            const AsyncData<CoachState?>(null),
          ),
          claudeAllowedProvider.overrideWithValue(true),
          calendarSourceProvider.overrideWithValue(null),
        ],
        child: MaterialApp(
          theme: appTheme(Brightness.light, renderTheme),
          builder: renderSkinned,
          home: const TrainCoachSettingsPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(TrainSettingsPage.noProfile), findsOneWidget);
  });

  for (final (String look, Brightness brightness, double width, double scale)
      in <(String, Brightness, double, double)>[
        ('light', Brightness.light, 390, 1),
        ('dark', Brightness.dark, 390, 1),
        ('320-largest', Brightness.light, 320, _largest),
      ]) {
    final bool largest = scale == _largest;
    for (final MapEntry<String, Widget> page in _pages.entries) {
      testWidgets('renders Settings, ${page.key}, $look', (
        WidgetTester tester,
      ) async {
        debugDisableShadows = false;
        addTearDown(() => debugDisableShadows = true);
        tester.view.devicePixelRatio = 2;
        tester.view.physicalSize = Size(width * 2, 844 * 2);
        tester.view.padding = const FakeViewPadding(
          top: 47 * 2,
          bottom: 34 * 2,
        );
        tester.platformDispatcher.platformBrightnessTestValue = brightness;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        addTearDown(() => debugDefaultTargetPlatformOverride = null);
        SharedPreferences.setMockInitialValues(<String, Object>{});
        final User user = FakeUser(ownerID, email: 'sam@example.com');
        final GlobalKey frame = GlobalKey();
        final bool console = page.key == 'console';
        if (page.key.startsWith('diagnostics') || console) _seedEvents();

        await withClock(Clock.fixed(_now), () async {
          await tester.pumpWidget(
            ProviderScope(
              overrides: <Override>[
                userProvider.overrideWith((ref) => Stream<User?>.value(user)),
                userProfileProvider.overrideWith(
                  (ref) => Stream<User?>.value(user),
                ),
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
                offlineProvider.overrideWith(
                  (ref) => Stream<bool>.value(false),
                ),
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
                  const AsyncData<CoachState?>(CoachState()),
                ),
                claudeAllowedProvider.overrideWithValue(true),
                calendarSourceProvider.overrideWithValue(null),
                watchWorkoutsProvider.overrideWithValue(null),
                liveWorkoutProvider.overrideWithValue(null),
                consoleSnapshotProvider.overrideWithValue(
                  (ProviderContainer _) async => _consoleSnapshot(),
                ),
              ],
              child: RepaintBoundary(
                key: frame,
                child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: appTheme(Brightness.light, renderTheme),
                  darkTheme: appTheme(Brightness.dark, renderTheme),
                  builder: renderSkinned,
                  home: page.value,
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          if (page.key == 'diagnostics-full') {
            await tester.tap(find.text(DiagnosticsPage.full));
            await tester.pumpAndSettle();
            expect(find.text(DiagnosticsPage.fullSubtitle), findsOneWidget);
          }
          if (console) {
            final Finder field = find.byKey(ConsoleCard.fieldKey);
            await tester.scrollUntilVisible(
              field,
              300,
              scrollable: find.byType(Scrollable).first,
            );
            await tester.enterText(field, _probe);
            await tester.ensureVisible(find.text(ConsoleCard.run));
            await tester.pumpAndSettle();
            await tester.tap(find.text(ConsoleCard.run));
            await tester.pumpAndSettle();
            FocusManager.instance.primaryFocus?.unfocus();
            await tester.pumpAndSettle();
          }
          // Down to the foot, so every row is laid out and checked.
          final Finder list = find.byType(Scrollable).first;
          final ScrollableState scroll = tester.state<ScrollableState>(list);
          while (scroll.position.pixels < scroll.position.maxScrollExtent) {
            await tester.drag(list, const Offset(0, -400));
            await tester.pumpAndSettle();
          }
          expect(tester.takeException(), isNull);
          scroll.position.jumpTo(0);
          await tester.pumpAndSettle();
          if (page.key == 'diagnostics-log') {
            // A skin may set the chip in capitals.
            final Finder all = find.textContaining(
              RegExp('^${DiagnosticsPage.allAreas}\$', caseSensitive: false),
            );
            await tester.scrollUntilVisible(
              all,
              300,
              scrollable: find.byType(Scrollable).first,
            );
            await Scrollable.ensureVisible(tester.element(all), alignment: 0.1);
            await tester.pumpAndSettle();
          }
          if (console) {
            await tester.scrollUntilVisible(
              find.byKey(ConsoleCard.fieldKey),
              300,
              scrollable: find.byType(Scrollable).first,
            );
            await Scrollable.ensureVisible(
              tester.element(find.byKey(ConsoleCard.fieldKey)),
              alignment: 0.12,
            );
            await tester.pumpAndSettle();
          }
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
            '$_dir/${page.key}-$look.png',
          ).writeAsBytes(png!.buffer.asUint8List());
        });
      }, skip: _dir.isEmpty && (!largest || page.key == 'diagnostics-log'));
    }
  }
}
