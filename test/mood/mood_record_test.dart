import 'dart:convert';

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/account/export.dart';
import 'package:tracker/data/limits.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/providers/mood_provider.dart';

void main() {
  // Sealed logs outlive builds: renaming any of these strands what is
  // stored. Add, never change.
  test('stored names are pinned', () {
    expect(moodsCollection, 'moods');
    expect(MoodRecordKind.values.map((MoodRecordKind v) => v.name), <String>[
      'log',
      'unanswered',
    ]);
    expect(MoodSpan.values.map((MoodSpan v) => v.name), <String>[
      'now',
      'today',
    ]);
    expect(MoodVia.values.map((MoodVia v) => v.name), <String>[
      'wheel',
      'entrySheet',
      'checkIn',
      'coachAsked',
      'sayItLater',
    ]);
    expect(MoodPromptKind.values.map((MoodPromptKind v) => v.name), <String>[
      'entry',
      'checkIn',
      'coach',
    ]);
    expect(moodAboutTags, <String>[
      'work',
      'people',
      'body',
      'food',
      'sleep',
      'training',
    ]);
    expect(moodHabitTag('v1'), 'habit:v1');
    expect(moodNoteField, 'note');
    expect(moodContentFields, <String>[
      'kind',
      'feelings',
      'cantSay',
      'span',
      'day',
      'about',
      'via',
      'prompted',
      'promptKind',
      'promptedAt',
      'odds',
      'activity',
      'vocab',
      'note',
      'zone',
    ]);
    expect(contentFields['moods'], moodContentFields);
    expect(bornSealedCollections, contains('moods'));
    expect(
      const MoodFeeling(
        family: 'fear',
        strength: 3,
        word: 'anxious',
        touch: MoodTouch(0.1234, -0.5),
      ).toMap(),
      <String, Object?>{
        'family': 'fear',
        'strength': 3,
        'word': 'anxious',
        'touch': <String, Object?>{'x': 0.123, 'y': -0.5},
      },
    );
  });

  final DateTime asked = DateTime.utc(2026, 12, 15, 19, 30).toLocal();
  final MoodLog full = MoodLog(
    feelings: const <MoodFeeling>[
      MoodFeeling(
        family: 'fear',
        strength: 4,
        word: 'anxious',
        touch: MoodTouch(0.25, 0.5),
      ),
      MoodFeeling(family: 'flat', strength: null, word: 'tired'),
    ],
    span: MoodSpan.today,
    day: '2026-12-15',
    about: const <String>['work', 'habit:v1'],
    via: MoodVia.checkIn,
    prompted: true,
    promptKind: MoodPromptKind.checkIn,
    promptedAt: asked,
    odds: 0.25,
    activityID: 'a1',
    note: 'Deadline moved, "again".\nBetter after lunch.',
    zone: 'Europe/London',
  );

  test('a log reads back as written', () {
    final MoodLog back = MoodContent.read(full.toMap())! as MoodLog;
    expect(back.toMap(), full.toMap());
    expect(back.feelings, full.feelings);
    expect(back.promptedAt, asked);
    expect(back.vocab, moodVocabularyVersion);
    expect(back.answered, isTrue);
  });

  test('an unanswered prompt reads back as written', () {
    final MoodMiss miss = MoodMiss(
      promptKind: MoodPromptKind.entry,
      promptedAt: asked,
      odds: 1 / 3,
      zone: 'Europe/London',
    );
    final MoodContent back = MoodContent.read(miss.toMap())!;
    expect(back, isA<MoodMiss>());
    expect(back.toMap(), miss.toMap());
  });

  test('a later build\'s fields, ids and values survive a reseal here', () {
    final Map<String, Object?> stored = <String, Object?>{
      ...full.toMap(),
      'feelings': <Object?>[
        <String, Object?>{
          'family': 'awe',
          'strength': 2,
          'word': 'wonder',
          'weight': 0.7,
        },
        <String, Object?>{'family': 'joy'},
        <String, Object?>{'family': 'calm', 'word': 'serene'},
      ],
      'via': 'watch',
      'span': 'morning',
      'promptKind': 'experiment',
      'intensity': 0.4,
    };
    final MoodLog log = MoodContent.read(stored)! as MoodLog;
    expect(log.feelings.first.family, 'awe');
    expect(log.feelings.first.word, 'wonder');
    // A word added here keeps the rest as it was.
    final Map<String, Object?> again = log
        .copyWith(about: <String>['work'])
        .toMap();
    expect(again, <String, Object?>{
      ...stored,
      'about': <Object?>['work'],
    });
    // Changing the span or the feelings here replaces what they held.
    final Map<String, Object?> changed = log
        .copyWith(
          span: MoodSpan.now,
          feelings: const <MoodFeeling>[MoodFeeling(family: 'fear')],
        )
        .toMap();
    expect(changed['span'], 'now');
    expect(changed['feelings'], <Object?>[
      <String, Object?>{'family': 'fear'},
    ]);
    expect(changed['via'], 'watch');
    final MoodContent miss = MoodContent.read(<String, Object?>{
      'kind': 'unanswered',
      'promptKind': 'experiment',
    })!;
    expect(miss.toMap()['promptKind'], 'experiment');
  });

  test('a kind this build does not know is not read, so never resealed', () {
    expect(MoodContent.read(<String, Object?>{'kind': 'guess'}), isNull);
    final Mood mood = Mood.fromJson(
      id: 'm',
      json: <String, dynamic>{'ownerID': 'u', 'createdAt': Timestamp(1, 0)},
      opened: <String, Object?>{'kind': 'guess'},
    );
    expect(mood.locked, isTrue);
  });

  test('parsing never throws, and caps what it keeps', () {
    final List<Object?> junk = <Object?>[
      null,
      3,
      'x',
      <Object?>[],
      <String, Object?>{'family': ''},
      <String, Object?>{'family': 'x' * 61},
      <String, Object?>{'family': 'joy', 'strength': 9, 'touch': 'here'},
    ];
    final MoodLog log =
        MoodContent.read(<String, Object?>{
              'feelings': junk,
              'about': <Object?>[for (int i = 0; i < 20; i++) 'tag$i', 3],
              'span': 'week',
              'via': 7,
              'odds': 2,
              'promptedAt': 'yesterday',
              'day': '15/12/2026',
              'vocab': -1,
              'cantSay': 'yes',
            })!
            as MoodLog;
    expect(log.feelings, isEmpty);
    expect(log.about.length, maxMoodAbout);
    expect(log.span, MoodSpan.now);
    expect(log.via, MoodVia.wheel);
    expect(log.odds, isNull);
    expect(log.promptedAt, isNull);
    expect(log.day, isNull);
    expect(log.vocab, moodVocabularyVersion);
    expect(log.cantSay, isFalse);
    final MoodLog three =
        MoodContent.read(<String, Object?>{
              'feelings': <Object?>[
                <String, Object?>{'family': 'joy', 'strength': 9},
                <String, Object?>{'family': 'fear'},
                <String, Object?>{'family': 'anger'},
              ],
            })!
            as MoodLog;
    expect(three.feelings.map((MoodFeeling f) => f.family), <String>[
      'joy',
      'fear',
    ]);
    expect(three.feelings.first.strength, isNull);
  });

  test('"can\'t say" stores no feelings', () {
    expect(full.copyWith(cantSay: true).toMap()['feelings'], isEmpty);
  });

  test('the largest log fits one sealed field', () {
    final String id = 'x' * maxMoodIdLength;
    final MoodLog biggest = MoodLog(
      feelings: <MoodFeeling>[
        for (int i = 0; i < maxMoodFeelings; i++)
          MoodFeeling(
            family: id,
            strength: 5,
            word: id,
            touch: const MoodTouch(-0.999, -0.999),
          ),
      ],
      span: MoodSpan.today,
      day: '2026-12-15',
      about: <String>[for (int i = 0; i < maxMoodAbout; i++) id],
      via: MoodVia.sayItLater,
      prompted: true,
      promptKind: MoodPromptKind.checkIn,
      promptedAt: asked,
      odds: 0.333333333333,
      activityID: id,
      zone: 'America/Argentina/ComodRivadavia',
    );
    expect(
      utf8.encode(jsonEncode(biggest.toMap())).length,
      lessThan(maxSealedJsonBytes),
    );
  });

  test('the export writes a log, a miss and a locked record, oldest first', () {
    final AccountData data = AccountData(
      vices: const <StoredDocument>[],
      activities: const <StoredDocument>[],
      moods: <StoredDocument>[
        (
          id: 'late',
          data: <String, dynamic>{
            'ownerID': 'u',
            'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 15, 21)),
            ...full.toMap(),
          },
        ),
        (
          id: 'miss',
          data: <String, dynamic>{
            'ownerID': 'u',
            'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 15, 9)),
            ...const MoodMiss(
              promptKind: MoodPromptKind.checkIn,
              promptedAt: null,
              odds: 0.5,
            ).toMap(),
          },
        ),
        (
          id: 'locked',
          data: <String, dynamic>{
            'ownerID': 'u',
            'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 15, 8)),
            'sealed': Blob(Uint8List(40)),
          },
        ),
      ],
    );
    final List<String> lines = exportMoodsCsv(data).trim().split('\n');
    expect(lines.first.trim(), moodsCsvHeader.join(','));
    expect(lines[1].trim(), startsWith('2026-12-15T08:00:00.000Z,locked,,'));
    expect(lines[2], contains(',miss,unanswered,'));
    expect(lines[2], contains(',checkIn,,0.5,'));
    expect(
      lines[3],
      contains(',late,log,"Anxious, very and Tired",fear,anxious,4,0.25,0.5,'),
    );
    expect(lines[3], contains(',work; habit:v1,checkIn,true,checkIn,'));
    // The note is the last column, quoted, its line break kept.
    expect(lines[3], endsWith(',Europe/London,"Deadline moved, ""again"".'));
    expect(lines[4].trim(), 'Better after lunch."');
    expect(
      exportFiles(
        data,
        DateTime.utc(2026, 12, 16),
      ).map((ExportFile f) => f.name),
      contains('penchant-moods-2026-12-16.csv'),
    );
  });

  group('the read API', () {
    Mood mood(String id, DateTime at, MoodContent content) => Mood(
      id: id,
      ownerID: 'u',
      createdAt: Timestamp.fromDate(at),
      content: content,
    );
    final DateTime day = DateTime(2026, 12, 15);

    test('a day holds its logs, and a "today overall" log written after '
        'midnight about it', () {
      final List<Mood> records = <Mood>[
        mood(
          'late',
          DateTime(2026, 12, 16, 0, 30),
          const MoodLog(span: MoodSpan.today, day: '2026-12-15'),
        ),
        mood('next', DateTime(2026, 12, 16, 9), const MoodLog()),
        mood('noon', DateTime(2026, 12, 15, 12), const MoodLog()),
        mood(
          'miss',
          DateTime(2026, 12, 15, 13),
          const MoodMiss(promptKind: MoodPromptKind.checkIn, promptedAt: null),
        ),
        Mood(id: 'locked', ownerID: 'u', createdAt: Timestamp.fromDate(day)),
      ];
      expect(moodsOfDay(records, day).map((Mood m) => m.id), <String>[
        'late',
        'noon',
      ]);
      expect(moodLogsOf(records).map((Mood m) => m.id), <String>[
        'late',
        'next',
        'noon',
      ]);
      expect(moodDayWindow(DateTime(2026, 12, 15, 18)), (
        start: day,
        end: DateTime(2026, 12, 16),
      ));
    });
  });
}
