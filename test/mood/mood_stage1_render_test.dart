// Mood stage 1's surfaces under Paper and Terminal: Settings' Preview switch
// (off and on) and the mood palette as the wheel's wedges and marks would use
// it, light and dark at 390 pt and at 320 pt with the largest text. At the
// largest text it fails on any overflow, so it runs without RENDER_DIR too:
//
//   flutter test test/mood/mood_stage1_render_test.dart --dart-define=RENDER_DIR=<dir>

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
import 'package:tracker/data/mood.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/mood_palette.dart';
import 'package:tracker/design/skins/skin_host.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/design/tokens.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_preview_settings.dart';
import 'package:tracker/mood/mood_prompt_settings.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/offline_provider.dart';
import 'package:tracker/providers/package_info_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/train_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/reminder/check_ins.dart';
import 'package:tracker/reminder/daily_nudge.dart';
import 'package:tracker/settings.dart';
import 'package:tracker/train/body/body_health.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/live/live_workout.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/train/rewards/rewards_source.dart';
import 'package:tracker/train/watch_workouts.dart';
import 'package:tracker/widgets/settings_card.dart';

import '../check_in_test.dart' show FakeCheckInScheduler;
import '../fake_account.dart';
import '../fake_writes.dart';
import '../fakes.dart';
import '../render_fonts.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const double _largest = 3.1;

List<Override> _settingsOverrides(User user) => <Override>[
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
    const AsyncData<TrainingProfile?>(null),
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
  moodEntriesPerWeekProvider.overrideWithValue(14),
  nudgeSchedulerProvider.overrideWithValue(FakeCheckInScheduler()),
];

// Each family as a wedge would rest (its wash, the name in ink) beside its
// mark (the fill) and a log's words.
class _PaletteSheet extends StatelessWidget {
  const _PaletteSheet();

  @override
  Widget build(BuildContext context) {
    final MoodColors colors = MoodColors.of(context);
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return CardPage(
      title: 'Mood colours',
      children: <Widget>[
        const CardSectionLabel('Families'),
        DialCard(
          top: 0,
          children: <Widget>[
            for (final MoodFamilyDef f in moodFamilies)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: DialSpace.m,
                  vertical: DialSpace.xs,
                ),
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        color: colors.family(f.id).fill,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: DialSpace.s),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(DialSpace.s),
                        color: colors.family(f.id).wash,
                        child: Text(
                          moodFeelingDisplay(
                            MoodFeeling(
                              family: f.id,
                              strength: 4,
                              word: moodWordsOf(f.id).first.id,
                            ),
                            colors,
                          ).text,
                          style: TextStyle(color: scheme.onSurface),
                        ),
                      ),
                    ),
                    const SizedBox(width: DialSpace.s),
                    Flexible(
                      child: Text(
                        f.label,
                        style: TextStyle(color: colors.family(f.id).ink),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}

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
      for (final (String name, bool on) in <(String, bool)>[
        ('settings-preview-off', false),
        ('settings-preview-on', true),
        ('mood-prompts', true),
        ('mood-prompts-end', true),
        ('mood-offer', false),
        ('palette', false),
      ]) {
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
          SharedPreferences.setMockInitialValues(<String, Object>{
            MoodPreview.enabledKey: on,
            if (name == 'mood-prompts-end') ...<String, Object>{
              CheckIns.enabledKey: true,
              CheckIns.frequencyKey: CheckInFrequency.few.name,
            },
          });
          final GlobalKey frame = GlobalKey();
          final bool skinned = theme.id != PenchantTheme.paper.id;
          await withClock(Clock.fixed(DateTime(2026, 12, 15, 9)), () async {
            await tester.pumpWidget(
              ProviderScope(
                overrides: _settingsOverrides(FakeUser(ownerID)),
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
                    home: name == 'palette'
                        ? const _PaletteSheet()
                        : const Settings(),
                  ),
                ),
              ),
            );
            await tester.pumpAndSettle();
            if (name != 'palette') {
              await tester.scrollUntilVisible(
                find.text(PreviewCopy.moodLabel),
                300,
                scrollable: find.byType(Scrollable).first,
              );
              await tester.pumpAndSettle();
              await Scrollable.ensureVisible(
                tester.element(find.text(PreviewCopy.moodLabel)),
                alignment: 0.4,
              );
              await tester.pumpAndSettle();
              if (name == 'mood-offer') {
                await tester.tap(find.text(PreviewCopy.moodLabel));
                await tester.pumpAndSettle();
                expect(find.text(MoodPromptCopy.offerTitle), findsOneWidget);
              }
              expect(
                tester
                    .widget<Switch>(
                      find.descendant(
                        of: find.ancestor(
                          of: find.text(PreviewCopy.moodLabel),
                          matching: find.byType(CardRow),
                        ),
                        matching: find.byType(Switch),
                      ),
                    )
                    .value,
                on || name == 'mood-offer',
              );
              // Skins may recase a label.
              final Finder? to = switch (name) {
                'mood-prompts' => find.textContaining(
                  RegExp(MoodPromptCopy.atEntries, caseSensitive: false),
                ),
                'mood-prompts-end' => find.textContaining(
                  RegExp(
                    MoodPromptCopy.checkInOption(CheckInFrequency.hourly),
                    caseSensitive: false,
                  ),
                ),
                _ => null,
              };
              if (to != null) {
                await tester.scrollUntilVisible(
                  to,
                  300,
                  scrollable: find.byType(Scrollable).first,
                );
                await tester.pumpAndSettle();
                await Scrollable.ensureVisible(
                  tester.element(to.first),
                  alignment: name == 'mood-prompts' ? 0.05 : 0.5,
                );
                await tester.pumpAndSettle();
              }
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
