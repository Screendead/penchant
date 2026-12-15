// What the eye cannot see of where moods show: the plain counts of feelings
// before habit entries, a feeling made on the entry sheet linked to its entry
// and taken out with the sheet's Close or Undo log, and an old entry's
// Feeling tags written back untouched while the picker no longer offers them.

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/mood/entry_mood.dart';
import 'package:tracker/mood/mood_counts.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/mood/mood_sheet.dart';
import 'package:tracker/mood/mood_wheel_seam.dart';
import 'package:tracker/providers/mood_provider.dart';
import 'package:tracker/providers/tracker_writes_provider.dart';
import 'package:tracker/providers/user_provider.dart';
import 'package:tracker/providers/vice_activity_history_provider.dart';
import 'package:tracker/vice_activity_editor_page.dart';
import 'package:tracker/widgets/record_new_activity_dialog.dart';
import 'package:tracker/widgets/trigger_picker.dart';

import '../fake_writes.dart';
import '../fakes.dart';

final DateTime _now = DateTime(2026, 12, 15, 18, 30);

Mood _log(
  String id,
  DateTime at,
  List<(String, String?)> feelings, {
  bool cantSay = false,
  MoodSpan span = MoodSpan.now,
  String? activity,
}) => Mood(
  id: id,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(at),
  content: MoodLog(
    feelings: <MoodFeeling>[
      for (final (String family, String? word) in feelings)
        MoodFeeling(family: family, word: word),
    ],
    cantSay: cantSay,
    span: span,
    activityID: activity,
  ),
);

ViceActivity _entry(String vice, DateTime at) => fakeActivity(vice, 1, at);

const MoodLog _picked = MoodLog(
  feelings: <MoodFeeling>[
    MoodFeeling(family: 'fear', word: 'anxious', strength: 3),
  ],
);

final Vice _coffee = Vice(
  id: 'coffee',
  name: 'Coffee',
  unit: Unit.drink,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(DateTime.utc(2026, 1, 1)),
  archived: false,
);

Future<void> _open(
  WidgetTester tester,
  FakeTrackerWrites writes, {
  Widget? page,
  ViceActivity? stored,
}) async {
  SharedPreferences.setMockInitialValues(<String, Object>{
    MoodPreview.enabledKey: true,
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...habitOverrides(<Vice>[_coffee]),
        trackerWritesProvider.overrideWithValue(writes),
        memoryJournal(),
        userProvider.overrideWith((ref) => Stream.value(FakeUser(ownerID))),
        if (stored != null)
          viceActivityProvider.overrideWith(
            (ref, String id) => AsyncData<ViceActivity?>(stored),
          ),
        moodRecordsProvider.overrideWith(
          (ref, MoodWindow w) => const AsyncData<List<Mood>>(<Mood>[]),
        ),
        // The wheel as it behaves: the log is written as the finger lifts.
        moodSheetOpenerProvider.overrideWithValue((
          BuildContext context,
          MoodOpening opening,
        ) async {
          final String id = writes.newMoodID();
          final MoodLog log = MoodLog(
            feelings: _picked.feelings,
            via: opening.via,
            activityID: opening.activityID,
            about: opening.about,
          );
          writes.recordMood(
            id,
            ownerID: ownerID,
            createdAt: opening.at!,
            log: log,
          );
          return (id: id, log: log);
        }),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (BuildContext context, WidgetRef ref, _) {
              ref.watch(userProvider);
              return TextButton(
                onPressed: () => page == null
                    ? RecordNewActivityDialog.show(
                        context,
                        initialViceID: _coffee.id,
                      )
                    : Navigator.of(
                        context,
                      ).push(MaterialPageRoute<void>(builder: (_) => page)),
                child: const Text('open'),
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

Future<void> _tapKey(WidgetTester tester, Key key) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pump();
  await tester.ensureVisible(find.byKey(key));
  await tester.pump(const Duration(seconds: 1));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

void main() {
  group('feelings before habit entries', () {
    final DateTime wine = DateTime(2026, 12, 10, 20);
    final List<ViceActivity> entries = <ViceActivity>[
      _entry('wine', wine),
      _entry('wine', wine.add(const Duration(minutes: 30))),
      _entry('wine', DateTime(2026, 12, 12, 21)),
      _entry('coffee', DateTime(2026, 12, 10, 9)),
    ];

    test('counts what was logged in the two hours up to an entry or made from '
        'it, once a log per habit', () {
      final List<MoodsBeforeHabit> counted = moodsBeforeHabits(
        <String>['coffee', 'wine', 'gone'],
        entries,
        <Mood>[
          // Exactly two hours before, and so before both of the evening's.
          _log('a', DateTime(2026, 12, 10, 18), <(String, String?)>[
            ('fear', 'stressed'),
          ]),
          // Made with the entry, at its time.
          _log('b', wine, <(String, String?)>[
            ('fear', 'stressed'),
            ('flat', null),
          ]),
          // A minute past two hours, and after the entry: neither counts.
          _log('c', DateTime(2026, 12, 10, 17, 59), <(String, String?)>[
            ('joy', 'content'),
          ]),
          _log('d', DateTime(2026, 12, 12, 21, 1), <(String, String?)>[
            ('joy', 'content'),
          ]),
          // Made from the 12th's entry, whose time later moved back an hour.
          _log('g', DateTime(2026, 12, 12, 22), <(String, String?)>[
            ('sadness', 'lonely'),
          ], activity: entries[2].id),
          // Nothing named, or about the day overall.
          _log(
            'e',
            DateTime(2026, 12, 12, 20),
            const <(String, String?)>[],
            cantSay: true,
          ),
          _log('f', DateTime(2026, 12, 12, 20), <(String, String?)>[
            ('sadness', 'sad'),
          ], span: MoodSpan.today),
        ],
      );
      expect(counted, hasLength(1));
      final MoodsBeforeHabit w = counted.single;
      expect(w.viceID, 'wine');
      expect(w.entries, 3);
      expect(w.withFeelings, 3);
      expect(
        <(String, String?, int)>[
          for (final f in w.feelings) (f.family, f.word, f.count),
        ],
        <(String, String?, int)>[
          ('fear', 'stressed', 2),
          ('flat', null, 1),
          ('sadness', 'lonely', 1),
        ],
      );
    });
  });

  testWidgets('feelings from the entry sheet are linked to its entry at its '
      'time, and taken back out if it is never recorded or with Undo log', (
    tester,
  ) async {
    final FakeTrackerWrites writes = FakeTrackerWrites();
    await withClock(Clock.fixed(_now), () async {
      await _open(tester, writes);
      await tester.tap(find.text(EntryMoodField.addLabel));
      await tester.pumpAndSettle();
      final Mood made = writes.moods.values.single;
      expect(made.log!.via, MoodVia.entrySheet);
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(writes.moods, isEmpty);

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(EntryMoodField.addLabel));
      await tester.pumpAndSettle();
      await _tapKey(tester, RecordNewActivityDialog.submitKey);
      final Write entry = writes.writes.firstWhere(
        (Write w) => w.op == 'recordActivity',
      );
      final Mood linked = writes.moods.values.single;
      expect(linked.log!.activityID, entry.id);
      // Beside the entry on the dial, at its time, not when the wheel lifted.
      expect(linked.at, entry.fields['createdAt']);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(writes.moods, isEmpty);
    });
  });

  testWidgets('an old entry keeps its Feeling tags when its triggers change, '
      'and they are not offered to remove', (tester) async {
    final FakeTrackerWrites writes = FakeTrackerWrites();
    final ViceActivity stored = fakeActivity(
      'coffee',
      2,
      _now,
      triggers: <String>['work/meeting', 'feeling/low'],
    );
    await _open(
      tester,
      writes,
      stored: stored,
      page: ViceActivityEditorPage(viceID: 'coffee', activityID: stored.id),
    );
    final TriggersField field = tester.widget<TriggersField>(
      find.byType(TriggersField),
    );
    expect(field.value, <String>['work/meeting']);
    expect(field.feelings, isFalse);
    // "low" reads as the vocabulary's Sad, with no way to remove it.
    expect(find.text('Sad'), findsOneWidget);

    field.onChanged(<String>['people/argument']);
    await tester.pump();
    await _tapKey(tester, ViceActivityEditorPage.saveKey);
    final Write update = writes.writes.singleWhere(
      (Write w) => w.op == 'updateActivity',
    );
    expect(update.fields['triggers'], <String>[
      'feeling/low',
      'people/argument',
    ]);
    expect(writes.moods, isEmpty);
  });
}
