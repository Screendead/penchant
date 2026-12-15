// Where moods show, under Paper and Terminal: petals on Today's dial (today,
// and a day with petals at the numerals), the mood history page (top, its
// counts, its days), one log's sheet, and the habit entry sheet with the
// wheel's row. Light and dark at 390 pt and 320 pt at the largest text,
// failing on any overflow, so it runs without RENDER_DIR too:
//
//   flutter test test/mood/mood_show_render_test.dart --dart-define=RENDER_DIR=<dir>

import 'dart:async';
import 'dart:io';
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
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/homepage.dart';
import 'package:tracker/mood/entry_mood.dart';
import 'package:tracker/mood/mood_history_page.dart';
import 'package:tracker/mood/mood_wheel_seam.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/vice_activity_editor_page.dart';
import 'package:tracker/widgets/record_new_activity_dialog.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/appearance_provider.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/vice_activity_day_provider.dart';

import '../fakes.dart';
import '../render_fonts.dart';
import '../skin_today.dart';

const String _dir = String.fromEnvironment('RENDER_DIR');
const double _largest = 3.1;

final DateTime _today = startOfDay(todayNow);

int _ids = 0;

// An older entry, tagged before the wheel, with the 13:00 log made from it.
final ViceActivity _editing = fakeActivity(
  'coffee',
  1,
  startOfDay(todayNow).add(const Duration(hours: 13)),
  triggers: <String>['feeling/low', 'feeling/anxious', 'work/deadline'],
);

const MoodLog _picked = MoodLog(
  feelings: <MoodFeeling>[
    MoodFeeling(family: 'fear', word: 'nervous', strength: 3),
    MoodFeeling(family: 'flat', word: 'tired', strength: 4),
  ],
);

Mood _mood(
  DateTime at,
  List<(String, String?, int?)> feelings, {
  bool cantSay = false,
  MoodSpan span = MoodSpan.now,
  String? day,
  List<String> about = const <String>[],
  String? activity,
}) => Mood(
  id: 'm${_ids++}',
  ownerID: 'someone',
  createdAt: Timestamp.fromDate(at),
  content: MoodLog(
    feelings: <MoodFeeling>[
      for (final (String family, String? word, int? strength) in feelings)
        MoodFeeling(family: family, word: word, strength: strength),
    ],
    cantSay: cantSay,
    span: span,
    day: day,
    about: about,
    activityID: activity,
  ),
);

DateTime _at(int daysAgo, int hour, int minute) =>
    addDays(_today, -daysAgo).add(Duration(hours: hour, minutes: minute));

// Today up to 15:30: a pair at 06:00 on the numeral, two close together, one
// on a meal's minute (13:00), "can't say", and yesterday overall written
// after midnight. Yesterday: petals at all four numerals and 23:59.
final List<Mood> _moods = <Mood>[
  _mood(
    _at(0, 6, 0),
    <(String, String?, int?)>[('flat', 'tired', 4), ('fear', 'anxious', 2)],
    about: <String>['sleep', 'work'],
  ),
  _mood(_at(0, 9, 10), <(String, String?, int?)>[('joy', 'content', 3)]),
  _mood(_at(0, 9, 22), <(String, String?, int?)>[('love', 'calm', 1)]),
  _mood(
    _at(0, 13, 0),
    <(String, String?, int?)>[('fear', 'stressed', 5)],
    about: <String>['work', 'habit:alcohol'],
    activity: _editing.id,
  ),
  _mood(_at(0, 14, 30), const <(String, String?, int?)>[], cantSay: true),
  _mood(
    _at(0, 0, 30),
    <(String, String?, int?)>[('sadness', 'disappointed', 2)],
    span: MoodSpan.today,
    day: dayKey(_at(1, 12, 0)),
  ),
  _mood(_at(1, 0, 0), <(String, String?, int?)>[('anger', 'irritable', 3)]),
  _mood(_at(1, 6, 0), <(String, String?, int?)>[('surprise', 'amazed', null)]),
  _mood(_at(1, 12, 0), <(String, String?, int?)>[
    ('joy', 'happy', 5),
    ('love', null, 2),
  ]),
  _mood(_at(1, 18, 0), <(String, String?, int?)>[('sadness', 'lonely', 4)]),
  _mood(_at(1, 23, 59), <(String, String?, int?)>[('flat', 'bored', 2)]),
  // A month of two a day, the families taking turns.
  for (int d = 2; d < 30; d++)
    for (final (int hour, int minute) in <(int, int)>[(8, 40), (19, 15)])
      if (const <(String, String)>[
            ('fear', 'stressed'),
            ('joy', 'content'),
            ('flat', 'tired'),
            ('love', 'relaxed'),
            ('sadness', 'sad'),
            ('anger', 'frustrated'),
            ('surprise', 'confused'),
          ][(d * 2 + hour) % 7]
          case (final String family, final String word))
        _mood(_at(d, hour, minute), <(String, String?, int?)>[
          (family, word, 1 + (d + hour) % 5),
        ]),
];

// Drinks most evenings, some of them in the two hours after a feeling.
final List<ViceActivity> _month = <ViceActivity>[
  for (int d = 0; d < 30; d++) ...<ViceActivity>[
    if (d.isEven)
      ViceActivity(
        id: 'drink-$d',
        viceID: 'alcohol',
        quantity: 2,
        ownerID: 'someone',
        createdAt: Timestamp.fromDate(_at(d, 20, 30)),
      ),
    ViceActivity(
      id: 'coffee-$d',
      viceID: 'coffee',
      quantity: 1,
      ownerID: 'someone',
      createdAt: Timestamp.fromDate(_at(d, 9, 30)),
    ),
  ],
];

List<Override> _moodOverrides() => <Override>[
  moodWheelOpenerProvider.overrideWithValue(
    (BuildContext context, MoodWheelRequest request) async => _picked,
  ),
  viceActivityProvider.overrideWith(
    (Ref ref, String id) => AsyncData<ViceActivity?>(_editing),
  ),
  moodRecordsProvider.overrideWith(
    (Ref ref, MoodWindow w) => AsyncData<List<Mood>>(
      <Mood>[
        for (final Mood m in _moods)
          if (!m.at.isBefore(w.start) && m.at.isBefore(w.end)) m,
      ]..sort((Mood a, Mood b) => b.at.compareTo(a.at)),
    ),
  ),
  viceActivityRangeProvider.overrideWith(
    (Ref ref, ActivityRange r) => AsyncData<List<ViceActivity>>(<ViceActivity>[
      for (final ViceActivity a in _month)
        if (!a.createdAt.toDate().isBefore(r.start) &&
            a.createdAt.toDate().isBefore(r.end))
          a,
    ]),
  ),
];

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

Future<void> _settle(WidgetTester tester) async {
  for (int i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 50));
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
      if (theme.resolve(brightness) != brightness) continue;
      for (final String scene in <String>[
        'today',
        'yesterday',
        'history',
        'history-counts',
        'history-days',
        'sheet',
        'entry',
        'entry-old',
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
                  ..._moodOverrides(),
                ],
                child: todayApp(
                  frame,
                  scene.startsWith('history') || scene == 'sheet'
                      ? const MoodHistoryPage()
                      : const Homepage(),
                ),
              ),
            );
            await _settle(tester);
            if (scene == 'yesterday') {
              await tester.tap(find.byTooltip('Previous day'));
              await _settle(tester);
            }
            if (scene == 'history-counts') {
              await tester.scrollUntilVisible(
                find.text(MoodHistoryPage.beforeFoot),
                300,
                scrollable: find.byType(Scrollable).first,
              );
              await _settle(tester);
            }
            if (scene == 'history-days') {
              await tester.scrollUntilVisible(
                find.textContaining('Bored'),
                300,
                scrollable: find.byType(Scrollable).first,
              );
              await _settle(tester);
            }
            if (scene == 'sheet') {
              await tester.scrollUntilVisible(
                find.textContaining('Stressed, extremely'),
                300,
                scrollable: find.byType(Scrollable).first,
              );
              await _settle(tester);
              await tester.tap(find.textContaining('Stressed, extremely'));
              await _settle(tester);
            }
            if (scene == 'entry') {
              unawaited(
                RecordNewActivityDialog.show(
                  tester.element(find.byType(Homepage)),
                  initialViceID: 'coffee',
                ),
              );
              await _settle(tester);
              await tester.scrollUntilVisible(
                find.text(EntryMoodField.addLabel),
                200,
                scrollable: find.byType(Scrollable).last,
              );
              await tester.tap(find.text(EntryMoodField.addLabel));
              await _settle(tester);
            }
            if (scene == 'entry-old') {
              unawaited(
                Navigator.of(tester.element(find.byType(Homepage))).push(
                  ViceActivityEditorPage.route(
                    const RouteSettings(),
                    ViceActivityEditorPage(
                      viceID: 'coffee',
                      activityID: _editing.id,
                    ),
                  ),
                ),
              );
              await _settle(tester);
              await tester.scrollUntilVisible(
                find.text(EntryMoodField.oldNote),
                200,
                scrollable: find.byType(Scrollable).last,
              );
              await _settle(tester);
            }
            await _shoot(tester, frame, 'mood-$scene-${theme.id}-$look');
          });
        });
      }
    }
  }
}
