// The wheel's rules, which the eye cannot check on a render: where a touch
// lands and what it records, Undo, a second feeling, "can't say", the order
// of the word chips, the keyboard's way in, and what reaches the journal.

import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/mood_wheel_layout.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/design/app_theme.dart';
import 'package:tracker/design/habit_mark.dart';
import 'package:tracker/design/themes.dart';
import 'package:tracker/mood/mood_capture.dart';
import 'package:tracker/mood/mood_sheet.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/mood/mood_wheel.dart';
import 'package:tracker/mood/mood_words.dart';
import 'package:tracker/providers/log_zone_provider.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/widgets/log_fan.dart';

import '../fake_writes.dart';
import '../fakes.dart';

// The prototype's 300-unit box, so its numbers read straight across.
const MoodWheelShape _wheel = MoodWheelShape(300, 7);

Offset _at(double degrees, double r) => Offset(
  150 + r * math.sin(degrees * math.pi / 180),
  150 - r * math.cos(degrees * math.pi / 180),
);

List<String> get _families => <String>[
  for (final MoodFamilyDef f in <MoodFamilyDef>[
    ...moodFamilies,
  ]..sort((MoodFamilyDef a, MoodFamilyDef b) => a.order - b.order))
    f.id,
];

void main() {
  group('a touch', () {
    test('names the family by angle, the first straddling 12 o’clock', () {
      expect(_families, <String>[
        'surprise',
        'joy',
        'love',
        'flat',
        'sadness',
        'fear',
        'anger',
      ]);
      final double step = 360 / 7;
      for (int i = 0; i < 7; i++) {
        for (final double off in <double>[-step / 2 + 1, 0, step / 2 - 1]) {
          expect(_wheel.hit(_at(i * step + off, 100)).index, i);
        }
      }
    });

    test('takes its strength from the distance, in five bands', () {
      // Hub 39, rim 148: bands of 21.8 units.
      expect(_wheel.hit(_at(0, 41)).strength, 1);
      expect(_wheel.hit(_at(0, 60)).strength, 1);
      expect(_wheel.hit(_at(0, 62)).strength, 2);
      expect(_wheel.hit(_at(0, 94)).strength, 3);
      expect(_wheel.hit(_at(0, 115)).strength, 4);
      expect(_wheel.hit(_at(0, 147)).strength, 5);
      // Past the rim but within the slop: still the strongest.
      expect(_wheel.hit(_at(0, 160)).zone, MoodWheelZone.wheel);
      expect(_wheel.hit(_at(0, 160)).strength, 5);
    });

    test('in the hub or beyond the slop is no pick', () {
      expect(_wheel.hit(_at(90, 20)).zone, MoodWheelZone.hub);
      expect(_wheel.hit(_at(90, 20)).strength, isNull);
      expect(_wheel.hit(_at(90, 163)).zone, MoodWheelZone.off);
      expect(_wheel.hit(_at(90, 163)).strength, isNull);
    });

    test('keeps the raw point as a fraction of the radius, y up', () {
      final MoodTouch t = _wheel.hit(const Offset(150 + 74, 150 - 37)).touch;
      expect(t, const MoodTouch(0.5, 0.25));
      // A lift in the slop ring survives the record's bounds.
      final MoodTouch far = _wheel.hit(_at(45, 161)).touch;
      expect(MoodTouch.read(far.toMap()), far);
    });

    test('runs along the wedge’s middle when the wheel is a polygon', () {
      const MoodWheelShape square = MoodWheelShape(300, 7, straight: true);
      // The outer edge's midpoint is the strongest band; its corner,
      // further out by radius, is no stronger.
      final double edge = 148 * math.cos(math.pi / 7);
      expect(square.hit(_at(0, edge - 1)).strength, 5);
      expect(square.hit(_at(360 / 14 - 0.5, 147)).strength, 5);
      expect(square.hit(_at(0, edge + 15)).zone, MoodWheelZone.off);
      expect(square.hit(_at(0, 41)).strength, 1);
    });
  });

  group('the capture', () {
    test('saves the first pick and corrects it with the next', () {
      final MoodCapture c = MoodCapture();
      expect(c.pick('fear', strength: 4), startsWith('Saved: Fear, very'));
      c.setWord('anxious');
      c.pick('fear', strength: 2);
      expect(c.draft.feelings.single.strength, 2);
      // Corrected within its family, the word stays.
      expect(c.draft.feelings.single.word, 'anxious');
      c.pick('joy', strength: 3);
      expect(c.draft.feelings.single.family, 'joy');
      expect(c.draft.feelings.single.word, isNull);
    });

    test('adds a second feeling only while Mixed is armed', () {
      final MoodCapture c = MoodCapture()..pick('flat', strength: 4);
      c.arm(true);
      expect(c.armed, isTrue);
      expect(c.pick('sadness', strength: 2), startsWith('Added:'));
      expect(c.draft.feelings.map((MoodFeeling f) => f.family), <String>[
        'flat',
        'sadness',
      ]);
      expect(c.draft.active, 1);
      expect(c.armed, isFalse);
      // A third touch corrects the active one; two is the most.
      c.arm(true);
      expect(c.armed, isFalse);
      c.pick('anger', strength: 5);
      expect(c.draft.feelings.map((MoodFeeling f) => f.family), <String>[
        'flat',
        'anger',
      ]);
      c.select(0);
      c.pick('love', strength: 1);
      expect(c.draft.feelings.first.family, 'love');
      c.remove(0);
      expect(c.draft.feelings.single.family, 'anger');
      expect(c.draft.active, 0);
    });

    test('can’t say clears the feelings and a touch clears it', () {
      final MoodCapture c = MoodCapture()..pick('joy', strength: 3);
      c.toggleCantSay();
      expect(c.draft.cantSay, isTrue);
      expect(c.draft.feelings, isEmpty);
      expect(c.draft.answered, isTrue);
      c.pick('fear', strength: 1);
      expect(c.draft.cantSay, isFalse);
      expect(c.draft.feelings.single.family, 'fear');
    });

    test('undoes each change, back to nothing', () {
      final MoodCapture c = MoodCapture()
        ..pick('fear', strength: 4)
        ..setWord('anxious')
        ..toggleCantSay();
      c.undo();
      expect(c.draft.feelings.single.word, 'anxious');
      c.undo();
      expect(c.draft.feelings.single.word, isNull);
      expect(c.status, startsWith('Saved: Fear'));
      c.undo();
      expect(c.draft.answered, isFalse);
      expect(c.canUndo, isFalse);
    });

    test('takes a word only from the active feeling’s family', () {
      final MoodCapture c = MoodCapture()..pick('fear', strength: 3);
      expect(c.setWord('happy'), isNull);
      expect(c.setWord('anxious'), isNotNull);
      expect(c.setWord('anxious'), startsWith('Removed'));
      expect(c.draft.feelings.single.word, isNull);
    });
  });

  group('the word chips', () {
    test('are the most-used words of the family, ties in list order', () {
      final Map<String, int> uses = <String, int>{
        'stressed': 11,
        'anxious': 14,
        'nervous': 4,
        'worried': 4,
        'tired': 30,
      };
      expect(moodShortlist('fear', uses), <String>[
        'anxious',
        'stressed',
        // Worried and Nervous tie; Nervous comes first in the list.
        'nervous',
      ]);
      expect(moodShortlist('fear', const <String, int>{}), isEmpty);
      expect(
        moodWordUses(<MoodLog>[
          const MoodLog(
            feelings: <MoodFeeling>[
              MoodFeeling(family: 'fear', word: 'anxious'),
              MoodFeeling(family: 'flat'),
            ],
          ),
          const MoodLog(
            feelings: <MoodFeeling>[
              MoodFeeling(family: 'fear', word: 'anxious'),
            ],
          ),
        ]),
        <String, int>{'anxious': 2},
      );
    });

    test('leave out the log the sheet has open', () {
      Mood log(String id, String word) => Mood(
        id: id,
        ownerID: ownerID,
        createdAt: Timestamp.now(),
        content: MoodLog(
          feelings: <MoodFeeling>[MoodFeeling(family: 'fear', word: word)],
        ),
      );
      final ProviderContainer container = ProviderContainer(
        overrides: [
          moodsProvider.overrideWith(
            (ref, _) => AsyncData<List<Mood>>(<Mood>[
              log('a', 'stressed'),
              log('b', 'anxious'),
              log('open', 'anxious'),
            ]),
          ),
        ],
      );
      addTearDown(container.dispose);
      // Picking Anxious in the open log does not lift it past Stressed.
      expect(
        moodShortlist('fear', container.read(moodWordUsesProvider('open'))),
        <String>['anxious', 'stressed'],
      );
      expect(container.read(moodWordUsesProvider('open'))['anxious'], 1);
      expect(container.read(moodWordUsesProvider(null))['anxious'], 2);
    });

    test('order the word sheet’s rows by use of the row’s words', () {
      final List<MoodWordRow> rows = moodWordRows('fear', <String, int>{
        'overwhelmed': 3,
        'worried': 2,
        'anxious': 2,
      });
      expect(rows.first.word.id, 'nervous');
      expect(rows[1].word.id, 'stressed');
      expect(rows[1].finer.map((MoodWordDef w) => w.id), <String>[
        'overwhelmed',
        'pressured',
      ]);
      // The unused keep the list's order.
      expect(rows.skip(2).map((MoodWordRow r) => r.word.id), <String>[
        'scared',
        'terrified',
        'insecure',
        'horrified',
      ]);
    });
  });

  group('the sheet', () {
    late FakeTrackerWrites writes;
    late MoodSheetResult? result;

    setUp(() {
      writes = FakeTrackerWrites();
      result = null;
      LogZone.read = () async => 'Europe/London';
    });

    Future<void> open(
      WidgetTester tester, {
      MoodOpening opening = const MoodOpening(),
      Map<String, int> uses = const <String, int>{},
    }) async {
      tester.view.devicePixelRatio = 2;
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            trackerWritesProvider.overrideWithValue(writes),
            memoryJournal(),
            userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
            unarchivedViceListProvider.overrideWithValue(
              AsyncData<List<Vice>>(<Vice>[fakeVice('coffee', name: 'Coffee')]),
            ),
            moodWordUsesProvider.overrideWith((ref, _) => uses),
          ],
          child: MaterialApp(
            theme: appTheme(Brightness.light, PenchantTheme.paper),
            home: Scaffold(
              body: Builder(
                builder: (BuildContext context) => TextButton(
                  onPressed: () async =>
                      result = await showMoodSheet(context, opening: opening),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    // The wheel's centre and radius on screen.
    (Offset, double) wheel(WidgetTester tester) {
      final Rect box = tester.getRect(
        find.descendant(
          of: find.byType(MoodWheel),
          matching: find.byType(RawGestureDetector),
        ),
      );
      return (box.center, box.width * MoodWheelGeometry.rim);
    }

    Mood saved(String id) => writes.moods[id]!;

    testWidgets('a drag records where it lifts, and Undo removes it', (
      WidgetTester tester,
    ) async {
      await open(tester);
      final (Offset c, double r) = wheel(tester);
      // Down low in Surprise, then out and round into Joy's fourth band.
      final TestGesture g = await tester.startGesture(c + Offset(0, -r * 0.3));
      await tester.pump();
      expect(find.text(MoodWheelCopy.outIsStronger1), findsNothing);
      final double a = 2 * math.pi / 7;
      final double band = (r - r * 39 / 148) / 5;
      final double reach = r * 39 / 148 + band * 3.5;
      final Offset joy = c + Offset(math.sin(a), -math.cos(a)) * reach;
      await g.moveTo(c + Offset(0, -r * 0.6));
      await g.moveTo(joy);
      await tester.pump();
      expect(writes.moods, isEmpty, reason: 'nothing is saved until the lift');
      await g.up();
      await tester.pumpAndSettle();
      final String id = writes.moods.keys.single;
      final MoodLog log = saved(id).log!;
      expect(log.feelings.single.family, 'joy');
      expect(log.feelings.single.strength, 4);
      expect(
        log.feelings.single.touch!.x,
        closeTo(math.sin(a) * reach / r, 0.002),
      );
      expect(log.via, MoodVia.wheel);
      expect(log.prompted, isFalse);
      expect(log.span, MoodSpan.now);
      expect(log.zone, 'Europe/London');
      expect(writes.writes.last.op, 'recordMood');
      expect(find.text(MoodSheetCopy.title), findsNothing);
      expect(find.textContaining('Saved: Joy, very'), findsOneWidget);

      await tester.tap(find.byKey(MoodSheet.undoKey));
      await tester.pumpAndSettle();
      expect(writes.moods, isEmpty);
      expect(writes.writes.last.op, 'deleteMood');
      expect(find.text(MoodSheetCopy.title), findsOneWidget);

      await tester.tap(find.byKey(MoodSheet.doneKey));
      await tester.pumpAndSettle();
      expect(result, (id: id, log: null));
    });

    testWidgets('a lift in the hub cancels and writes nothing', (
      WidgetTester tester,
    ) async {
      await open(tester);
      final (Offset c, double r) = wheel(tester);
      final TestGesture g = await tester.startGesture(c + Offset(r * 0.6, 0));
      await g.moveTo(c + const Offset(2, 2));
      await tester.pump();
      expect(find.text(MoodWheelCopy.letGo1), findsOneWidget);
      await g.up();
      await tester.pumpAndSettle();
      expect(writes.writes, isEmpty);
      expect(find.text(MoodSheetCopy.letGoHub), findsOneWidget);
    });

    testWidgets('a word, a second feeling and about tags reseal the log', (
      WidgetTester tester,
    ) async {
      await open(tester, uses: <String, int>{'tired': 9, 'bored': 3});
      final (Offset c, double r) = wheel(tester);
      final double a = 3 * 2 * math.pi / 7;
      await tester.tapAt(c + Offset(math.sin(a), -math.cos(a)) * r * 0.9);
      await tester.pumpAndSettle();
      final String id = writes.moods.keys.single;
      expect(wheel(tester).$1, c, reason: 'the wheel never moves');
      expect(saved(id).log!.feelings.single.family, 'flat');
      expect(saved(id).log!.feelings.single.strength, 5);

      // The person's own words come first.
      await tester.tap(find.byKey(MoodSheet.wordKey('tired')));
      await tester.pumpAndSettle();
      expect(saved(id).log!.feelings.single.word, 'tired');
      expect(writes.writes.last.op, 'updateMood');

      await tester.tap(find.byKey(MoodSheet.mixedKey));
      await tester.pump();
      final (Offset c2, double r2) = wheel(tester);
      expect(c2, c, reason: 'the wheel never moves');
      final double s = 4 * 2 * math.pi / 7;
      await tester.tapAt(c2 + Offset(math.sin(s), -math.cos(s)) * r2 * 0.45);
      await tester.pumpAndSettle();
      expect(saved(id).log!.feelings.map((MoodFeeling f) => f.family), <String>[
        'flat',
        'sadness',
      ]);
      expect(saved(id).log!.feelings.last.strength, 2);

      await tester.ensureVisible(find.byKey(MoodSheet.aboutKey('work')));
      await tester.tap(find.byKey(MoodSheet.aboutKey('work')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(MoodSheet.habitKey));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(MoodSheet.aboutKey(moodHabitTag('coffee'))),
      );
      await tester.tap(find.byKey(MoodSheet.aboutKey(moodHabitTag('coffee'))));
      await tester.pumpAndSettle();
      expect(saved(id).log!.about, <String>['work', 'habit:coffee']);

      await tester.ensureVisible(find.text(MoodSheetCopy.todayOverall));
      await tester.pumpAndSettle();
      await tester.tap(find.text(MoodSheetCopy.todayOverall));
      await tester.pumpAndSettle();
      expect(saved(id).log!.span, MoodSpan.today);
      expect(saved(id).log!.day, isNotNull);

      await tester.tap(find.byKey(MoodSheet.doneKey));
      await tester.pumpAndSettle();
      expect(result!.log!.feelings, hasLength(2));
    });

    testWidgets('the word sheet picks a finer word', (
      WidgetTester tester,
    ) async {
      await open(tester);
      final (Offset c, double r) = wheel(tester);
      final double a = 5 * 2 * math.pi / 7;
      await tester.tapAt(c + Offset(math.sin(a), -math.cos(a)) * r * 0.6);
      await tester.pumpAndSettle();
      // No history: no chips but "All Fear words".
      expect(find.byKey(MoodSheet.wordKey('anxious')), findsNothing);
      await tester.ensureVisible(find.byKey(MoodSheet.allWordsKey));
      await tester.tap(find.byKey(MoodSheet.allWordsKey));
      await tester.pumpAndSettle();
      expect(find.text('Fear words'), findsOneWidget);
      await tester.tap(find.byKey(MoodSheet.wordKey('overwhelmed')));
      await tester.pumpAndSettle();
      final MoodLog log = writes.moods.values.single.log!;
      expect(log.feelings.single.word, 'overwhelmed');
      expect(find.byKey(MoodSheet.wordKey('overwhelmed')), findsOneWidget);
    });

    testWidgets('can’t say is an answer, and Undo takes it back', (
      WidgetTester tester,
    ) async {
      await open(tester);
      await tester.tap(find.byKey(MoodSheet.cantSayKey));
      await tester.pumpAndSettle();
      final MoodLog log = writes.moods.values.single.log!;
      expect(log.cantSay, isTrue);
      expect(log.feelings, isEmpty);
      await tester.tap(find.byKey(MoodSheet.undoKey));
      await tester.pumpAndSettle();
      expect(writes.moods, isEmpty);
    });

    testWidgets('with a keyboard a wedge picks its family, no strength', (
      WidgetTester tester,
    ) async {
      await open(tester);
      // Into the wedges past the header, the switch and Can't say.
      for (int i = 0; i < 12; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final FocusNode? f = FocusManager.instance.primaryFocus;
        final BuildContext? at = f?.context;
        if (at != null &&
            at.findAncestorWidgetOfExactType<MoodWheel>() != null) {
          break;
        }
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      final MoodFeeling f = writes.moods.values.single.log!.feelings.single;
      expect(f.family, 'surprise');
      expect(f.strength, isNull);
      expect(f.touch, isNull);
    });

    testWidgets('a prompt’s log lands at its id with its odds', (
      WidgetTester tester,
    ) async {
      final DateTime asked = DateTime(2026, 12, 15, 14);
      await open(
        tester,
        opening: MoodOpening.prompted(
          moodID: 'prompt-1',
          prompt: MoodPrompt(
            kind: MoodPromptKind.checkIn,
            at: asked,
            odds: 0.25,
          ),
        ),
      );
      expect(find.text(MoodSheetCopy.promptedTitle), findsOneWidget);
      final (Offset c, double r) = wheel(tester);
      await tester.tapAt(c + Offset(0, -r * 0.5));
      await tester.pumpAndSettle();
      final MoodLog log = saved('prompt-1').log!;
      expect(log.prompted, isTrue);
      expect(log.promptKind, MoodPromptKind.checkIn);
      expect(log.promptedAt, asked);
      expect(log.odds, 0.25);
      expect(log.via, MoodVia.checkIn);
      await tester.tap(find.byKey(MoodSheet.doneKey));
      await tester.pumpAndSettle();
      expect(result!.id, 'prompt-1');
      expect(result!.log, isNotNull);
    });

    testWidgets('opened from an entry it is linked and about its habit', (
      WidgetTester tester,
    ) async {
      await open(
        tester,
        opening: MoodOpening.forEntry(activityID: 'act-1', viceID: 'coffee'),
      );
      final (Offset c, double r) = wheel(tester);
      await tester.tapAt(c + Offset(0, -r * 0.5));
      await tester.pumpAndSettle();
      final MoodLog log = writes.moods.values.single.log!;
      expect(log.activityID, 'act-1');
      expect(log.about, <String>['habit:coffee']);
      expect(log.via, MoodVia.entrySheet);
    });
  });

  testWidgets('the Log fan shows Mood before Food, and three habits and More', (
    WidgetTester tester,
  ) async {
    final List<Vice> vices = <Vice>[
      for (int i = 0; i < 7; i++) fakeVice('h$i', name: 'H$i'),
    ];
    final Map<String, HabitMark> marks = habitMarks(vices);
    int moods = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(Brightness.light, PenchantTheme.paper),
        home: Scaffold(
          body: Align(
            alignment: const Alignment(0, 0.86),
            child: LogButton(
              habits: <FanHabit>[
                for (final Vice v in vices) (vice: v, mark: marks[v.id]!),
              ],
              onLog: (_, _) {},
              onRecord: (_) {},
              onFood: () {},
              onWorkout: () {},
              onWeight: () {},
              onMood: () => moods++,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(LogButton));
    await tester.pumpAndSettle();
    for (final String w in <String>[
      'h0',
      'h1',
      'h2',
      'more',
      'workout',
      'weight',
      'mood',
      'food',
    ]) {
      expect(find.byKey(ValueKey<String>('fan-wedge-$w')), findsOneWidget);
    }
    expect(find.byKey(const ValueKey<String>('fan-wedge-h3')), findsNothing);
    await tester.tap(find.text(LogButton.mood));
    await tester.pumpAndSettle();
    expect(moods, 1);
  });
}
