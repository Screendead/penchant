// A mood log's note: what was going on, in the person's own words. It is
// sealed with the log, reads back whole, and goes nowhere but this device's
// own pages, the export and the backup.

import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/limits.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/mood/mood_display.dart';
import 'package:tracker/mood/mood_journal_page.dart';
import 'package:tracker/mood/mood_marks.dart';
import 'package:tracker/mood/mood_prompts.dart';
import 'package:tracker/mood/state_of_mind.dart';
import 'package:tracker/train/coach/coach_mood.dart';

const String _secret = 'Argued with my sister about the flat';

void main() {
  final DateTime at = DateTime(2026, 12, 15, 9, 10);
  const MoodLog noted = MoodLog(
    feelings: <MoodFeeling>[
      MoodFeeling(family: 'fear', strength: 4, word: 'anxious'),
    ],
    about: <String>['people', 'habit:v1'],
    note: '$_secret.\nCalmer after a walk.',
  );
  Mood mood(MoodLog log, {String id = 'm1'}) => Mood(
    id: id,
    ownerID: 'u',
    createdAt: Timestamp.fromDate(at),
    content: log,
  );

  test('a note reads back whole, and a blank or mistyped one as none', () {
    final MoodLog back = MoodContent.read(noted.toMap())! as MoodLog;
    expect(back.note, noted.note);
    expect(noted.toMap()['note'], noted.note);
    expect(const MoodLog().toMap().containsKey('note'), isFalse);
    for (final Object? junk in <Object?>[null, 3, '', '  \n ', <Object?>[]]) {
      final MoodLog log =
          MoodContent.read(<String, Object?>{'note': junk})! as MoodLog;
      expect(log.note, isNull, reason: '$junk');
    }
    // A later build may allow a longer note: a reseal here keeps it.
    final String long = 'x' * (maxMoodNoteLength + 500);
    expect(
      (MoodContent.read(<String, Object?>{'note': long})! as MoodLog).note,
      long,
    );
  });

  test('the sheets store a note trimmed, and clear it', () {
    expect(moodNoteOf('  went for a run \n'), 'went for a run');
    expect(moodNoteOf(' \n '), isNull);
    expect(noted.copyWith(note: () => null).toMap().containsKey('note'), false);
    expect(noted.copyWith(about: <String>[]).note, noted.note);
    expect(noted.inZone('Europe/London').note, noted.note);
  });

  test('a prompt keeps the note the wheel wrote', () {
    final MoodPromptRequest request = MoodPromptRequest(
      id: 'p',
      kind: MoodPromptKind.checkIn,
      promptedAt: at,
      odds: 0.5,
    );
    expect(request.asked(noted).note, noted.note);
  });

  test('a note that would overflow the envelope is refused before writing', () {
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
      promptedAt: at,
      odds: 0.333333333333,
      activityID: id,
      zone: 'America/Argentina/ComodRivadavia',
    );
    // A full note of plain text always fits beside the largest log.
    final MoodLog plain = biggest.copyWith(note: () => 'a' * maxMoodNoteLength);
    expect(moodNoteError(plain), isNull);
    expect(plain.encodedLength, lessThanOrEqualTo(maxSealedJsonBytes));
    expect(
      moodNoteError(biggest.copyWith(note: () => '🙂' * 1000)),
      moodNoteTooLong,
    );
    expect(
      moodNoteError(noted.copyWith(note: () => 'a' * (maxMoodNoteLength + 1))),
      isNotNull,
    );
  });

  test('the note goes nowhere: not the coach, Health, or any line that '
      'names the log', () {
    final Mood m = mood(noted);
    final String coach = jsonEncode(<Object?>[
      for (final CoachMoodDay d in coachMoodDays(<Mood>[m], at)) d.toJson(),
    ]);
    expect(coach, contains('anxious'), reason: 'the share is not empty');
    expect(coach, isNot(contains('sister')));
    final StateOfMindSample sample = stateOfMindOf(m)!;
    expect(
      '${sample.labels} ${sample.valence} ${sample.at}',
      isNot(contains('sister')),
    );
    expect(describeMoodLog(noted), isNot(contains('sister')));
    expect(moodLogDetail(noted, const <Vice>[]), isNot(contains('sister')));
  });

  test(
    'the journal finds a log by every word of its note, feelings or tags',
    () {
      final Mood m = mood(noted);
      expect(moodJournalMatches(m, '', const <Vice>[]), isTrue);
      expect(moodJournalMatches(m, 'SISTER walk', const <Vice>[]), isTrue);
      expect(moodJournalMatches(m, 'anxious', const <Vice>[]), isTrue);
      expect(moodJournalMatches(m, 'people', const <Vice>[]), isTrue);
      expect(moodJournalMatches(m, 'sister work', const <Vice>[]), isFalse);
      expect(
        moodJournalMatches(
          Mood(id: 'x', ownerID: 'u', createdAt: Timestamp.fromDate(at)),
          '',
          const <Vice>[],
        ),
        isFalse,
        reason: 'a locked log has nothing to show',
      );
    },
  );
}
