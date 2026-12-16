// A mood log's note: on the wheel, on one log's sheet, in the mood history's
// rows, and the journal that reads them back (with a search). Paper light and
// dark and Terminal at 390 pt, and Paper at 320 pt at the largest text,
// failing on any overflow, so it runs without RENDER_DIR too:
//
//   flutter test test/mood/mood_note_render_test.dart --dart-define=RENDER_DIR=<dir>

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/mood_wheel_layout.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/mood/mood_history_page.dart';
import 'package:tracker/mood/mood_journal_page.dart';
import 'package:tracker/mood/mood_log_sheet.dart';
import 'package:tracker/mood/mood_note_field.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_sheet.dart';
import 'package:tracker/mood/mood_wheel.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';

import '../render_fonts.dart';
import '../skin_today.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const double _largest = 3.1;

final DateTime _today = startOfDay(todayNow);

DateTime _at(int daysAgo, int hour, int minute) =>
    addDays(_today, -daysAgo).add(Duration(hours: hour, minutes: minute));

int _ids = 0;

Mood _mood(
  DateTime at,
  List<(String, String?, int?)> feelings, {
  List<String> about = const <String>[],
  String? note,
  MoodSpan span = MoodSpan.now,
  String? day,
}) => Mood(
  id: 'n${_ids++}',
  ownerID: 'someone',
  createdAt: Timestamp.fromDate(at),
  content: MoodLog(
    feelings: <MoodFeeling>[
      for (final (String family, String? word, int? strength) in feelings)
        MoodFeeling(family: family, word: word, strength: strength),
    ],
    about: about,
    note: note,
    span: span,
    day: day,
  ),
);

const String _long =
    'The review got moved to Friday again. I had the slides ready and spent '
    'the morning waiting on a call that never came. Felt it in my shoulders '
    'by lunch.\n\nA walk at four helped more than the coffee did.';

final List<Mood> _moods = <Mood>[
  _mood(
    _at(0, 9, 10),
    <(String, String?, int?)>[('fear', 'stressed', 4)],
    about: <String>['work'],
    note: _long,
  ),
  _mood(_at(0, 12, 40), <(String, String?, int?)>[('joy', 'content', 3)]),
  _mood(
    _at(0, 14, 5),
    <(String, String?, int?)>[('love', 'calm', 2), ('flat', 'tired', 3)],
    about: <String>['body'],
    note: 'Lay down for twenty minutes. Better.',
  ),
  _mood(
    _at(1, 21, 30),
    <(String, String?, int?)>[('sadness', 'lonely', 3)],
    about: <String>['people'],
    note: 'Quiet evening. Wanted to call someone and didn’t.',
  ),
  _mood(
    _at(0, 0, 40),
    <(String, String?, int?)>[('joy', 'happy', 4)],
    span: MoodSpan.today,
    day: dayKey(_at(1, 12, 0)),
    note: 'A good day overall, mostly the long lunch.',
  ),
  _mood(_at(2, 8, 15), <(String, String?, int?)>[('anger', 'frustrated', 4)]),
  _mood(
    _at(4, 18, 0),
    <(String, String?, int?)>[('surprise', 'amazed', null)],
    about: <String>['training'],
    note: 'First pull-up in years.',
  ),
  for (int d = 5; d < 40; d += 3)
    _mood(_at(d, 19, 0), <(String, String?, int?)>[
      ('flat', 'bored', 2),
    ], note: d.isEven ? 'Same evening as most.' : null),
];

List<Override> _overrides() => <Override>[
  moodRecordsProvider.overrideWith(
    // A window past the journal's first never answers, as a slow read would.
    (Ref ref, MoodWindow w) => w.end.difference(w.start).inDays > 100
        ? const AsyncLoading<List<Mood>>()
        : AsyncData<List<Mood>>(
            <Mood>[
              for (final Mood m in _moods)
                if (!m.at.isBefore(w.start) && m.at.isBefore(w.end)) m,
            ]..sort((Mood a, Mood b) => b.at.compareTo(a.at)),
          ),
  ),
  viceActivityRangeProvider.overrideWith(
    (Ref ref, ActivityRange r) =>
        const AsyncData<List<ViceActivity>>(<ViceActivity>[]),
  ),
];

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> _shoot(WidgetTester tester, GlobalKey frame, String name) async {
  expect(tester.takeException(), isNull);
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
    await File('$_dir/$name.png').writeAsBytes(png!.buffer.asUint8List());
  });
}

// A touch in the stressed band of the fear wedge.
Offset _fear(WidgetTester tester) {
  final Rect box = tester.getRect(
    find.descendant(
      of: find.byType(MoodWheel),
      matching: find.byType(RawGestureDetector),
    ),
  );
  final double r = box.width * MoodWheelGeometry.rim;
  final double hub = r * 39 / 148;
  final double d = hub + (r - hub) / 5 * 3.6;
  const double a = 5 * 2 * math.pi / 7 + 0.12;
  return box.center + Offset(math.sin(a), -math.cos(a)) * d;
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
        ]) {
      if (theme.resolve(brightness) != brightness) continue;
      for (final String scene in <String>[
        'wheel',
        'wheel-empty',
        'sheet',
        'history',
        'history-rows',
        'journal',
        'journal-search',
        'journal-earlier',
      ]) {
        testWidgets('renders $scene, ${theme.id} $look', (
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
            MoodPreview.enabledKey: true,
            ThemeChoice.key: theme.id,
          });
          final GlobalKey frame = GlobalKey();
          await todayAfternoon(tester, () async {
            await tester.pumpWidget(
              ProviderScope(
                overrides: <Override>[
                  ...todayOverrides(),
                  savedThemeProvider.overrideWithValue(theme),
                  ..._overrides(),
                ],
                child: todayApp(frame, switch (scene) {
                  'wheel' || 'wheel-empty' => const Homepage(),
                  'journal' ||
                  'journal-search' ||
                  'journal-earlier' => const MoodJournalPage(),
                  _ => const MoodHistoryPage(),
                }),
              ),
            );
            await _settle(tester);
            switch (scene) {
              case 'wheel-empty':
                unawaited(showMoodSheet(tester.element(find.byType(Homepage))));
                await _settle(tester);
                await tester.ensureVisible(find.byKey(MoodNoteField.fieldKey));
                await _settle(tester);
                expect(find.text(MoodNoteField.hint), findsOneWidget);
              case 'journal-earlier':
                await tester.scrollUntilVisible(
                  find.text(MoodJournalPage.earlier),
                  300,
                  scrollable: find.byType(Scrollable).first,
                );
                await _settle(tester);
                await tester.tap(find.text(MoodJournalPage.earlier));
                await _settle(tester);
                // The wider window is still loading: the page keeps what
                // it showed, where it was.
                expect(find.byType(CircularProgressIndicator), findsNothing);
                expect(find.text(MoodJournalPage.earlier), findsOneWidget);
                expect(find.textContaining('in the last 90 days'), findsOne);
              case 'wheel':
                unawaited(showMoodSheet(tester.element(find.byType(Homepage))));
                await _settle(tester);
                await tester.ensureVisible(find.byType(MoodWheel));
                await _settle(tester);
                await tester.tapAt(_fear(tester));
                await _settle(tester);
                await tester.ensureVisible(find.byKey(MoodNoteField.fieldKey));
                await _settle(tester);
                await tester.enterText(
                  find.byKey(MoodNoteField.fieldKey),
                  'Two hours on the phone to the bank. Still not sorted.',
                );
                await _settle(tester);
                // The keyboard down again, the note in view.
                FocusManager.instance.primaryFocus?.unfocus();
                await _settle(tester);
                await tester.ensureVisible(find.byKey(MoodNoteField.fieldKey));
                await _settle(tester);
                expect(find.byKey(MoodSheet.undoKey), findsOneWidget);
              case 'sheet':
                await tester.scrollUntilVisible(
                  find.textContaining('Lay down'),
                  300,
                  scrollable: find.byType(Scrollable).first,
                );
                await _settle(tester);
                await tester.tap(find.textContaining('Lay down'));
                await _settle(tester);
                await tester.scrollUntilVisible(
                  find.byKey(MoodLogSheet.saveKey),
                  300,
                  scrollable: find.byType(Scrollable).last,
                );
                await _settle(tester);
              case 'history-rows':
                await tester.scrollUntilVisible(
                  find.textContaining('Lay down'),
                  300,
                  scrollable: find.byType(Scrollable).first,
                );
                await tester.drag(
                  find.byType(Scrollable).first,
                  const Offset(0, -120),
                );
                await _settle(tester);
              case 'journal-search':
                await tester.enterText(
                  find.byKey(MoodJournalPage.searchKey),
                  'walk',
                );
                await _settle(tester);
                FocusManager.instance.primaryFocus?.unfocus();
                await _settle(tester);
                expect(find.textContaining('Lay down'), findsNothing);
            }
            if (scene == 'journal' || scene == 'journal-search') {
              expect(find.textContaining('A walk at four'), findsOneWidget);
            }
            await _shoot(tester, frame, 'mood-note-$scene-${theme.id}-$look');
          });
        });
      }
    }
  }
}
