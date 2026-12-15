import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/trigger_tree.dart';
import 'package:tracker/mood/mood_vocabulary.dart';

// Sealed logs store these ids for good: a build that drops or renames one
// strands every log that holds it. Add to the lists; never take from them.
// dart format off
const List<String> _pinnedFamilies = <String>[
  'surprise', 'joy', 'love', 'flat', 'sadness', 'fear', 'anger',
];

const List<String> _pinnedWords = <String>[
  'stunned', 'shocked', 'startled', 'confused', 'disillusioned', 'perplexed',
  'amazed', 'astonished', 'awestruck', 'overcome', 'speechless', 'astounded',
  'moved', 'stimulated', 'touched', 'content', 'pleased', 'satisfied',
  'happy', 'amused', 'delighted', 'cheerful', 'jovial', 'blissful', 'proud',
  'triumphant', 'confident', 'optimistic', 'eager', 'hopeful', 'enthusiastic',
  'excited', 'driven', 'elated', 'euphoric', 'jubilant', 'enthralled',
  'enchanted', 'rapt', 'peaceful', 'relieved', 'calm', 'relaxed', 'tender',
  'compassionate', 'caring', 'desire', 'infatuated', 'passionate', 'longing',
  'attracted', 'sentimental', 'affectionate', 'fond', 'romantic', 'tired',
  'sleepy', 'drained', 'bored', 'listless', 'restless', 'numb', 'empty',
  'detached', 'meh', 'indifferent', 'unmotivated', 'suffering', 'agonised',
  'hurt', 'sad', 'depressed', 'sorrowful', 'disappointed', 'dismayed',
  'displeased', 'ashamed', 'regretful', 'guilty', 'neglected', 'isolated',
  'lonely', 'despairing', 'grieving', 'powerless', 'scared', 'helpless',
  'frightened', 'terrified', 'hysterical', 'panicked', 'insecure', 'inferior',
  'inadequate', 'nervous', 'worried', 'anxious', 'stressed', 'overwhelmed',
  'pressured', 'horrified', 'mortified', 'dread', 'furious', 'hateful',
  'hostile', 'exasperated', 'agitated', 'frustrated', 'irritable', 'annoyed',
  'aggravated', 'envious', 'resentful', 'jealous', 'disgusted',
  'contemptuous', 'revolted',
];
// dart format on

void main() {
  final Map<String, dynamic> json =
      jsonDecode(File('docs/design/mood/vocabulary.json').readAsStringSync())
          as Map<String, dynamic>;

  test('every pinned id is still in the vocabulary, in its family', () {
    final Set<String> families = <String>{
      for (final MoodFamilyDef f in moodFamilies) f.id,
    };
    final Set<String> words = <String>{
      for (final MoodWordDef w in moodWords) w.id,
    };
    expect(families, containsAll(_pinnedFamilies));
    expect(words, containsAll(_pinnedWords));
    // The wheel's wedges are laid out by order: the first seven keep theirs.
    for (int i = 0; i < _pinnedFamilies.length; i++) {
      expect(moodFamily(_pinnedFamilies[i])!.order, i);
    }
  });

  test('ids are unique and words name a family and a parent of their own '
      'family', () {
    expect(
      moodWords.map((MoodWordDef w) => w.id).toSet().length,
      moodWords.length,
    );
    for (final MoodWordDef w in moodWords) {
      expect(moodFamily(w.family), isNotNull, reason: w.id);
      if (w.parent case final String parent) {
        expect(moodWord(parent)?.family, w.family, reason: w.id);
        expect(moodWord(parent)?.parent, isNull, reason: w.id);
      }
      expect(w.pleasantness, inInclusiveRange(-1, 1));
      expect(w.energy, inInclusiveRange(-1, 1));
    }
  });

  // The coach's server takes these ids only in this shape
  // (functions/coach_talk.js, MOOD_WORD), and refuses the whole turn else.
  test('every id is lower-case letters, at most 40', () {
    for (final String id in <String>[
      for (final MoodFamilyDef f in moodFamilies) f.id,
      for (final MoodWordDef w in moodWords) w.id,
    ]) {
      expect(id, matches(RegExp(r'^[a-z]{1,40}$')));
    }
  });

  test('the generated Dart is the JSON', () {
    expect(moodVocabularyVersion, json['version']);
    final List<dynamic> families = json['families'] as List<dynamic>;
    expect(
      <Map<String, Object?>>[
        for (final MoodFamilyDef f in moodFamilies)
          <String, Object?>{
            'id': f.id,
            'label': f.label,
            'order': f.order,
            'pleasantness': f.pleasantness,
            'energy': f.energy,
            'added': f.added,
          },
      ],
      <Map<String, Object?>>[
        for (final dynamic f
            in List<dynamic>.of(families)..sort(
              (dynamic a, dynamic b) =>
                  (a['order'] as int).compareTo(b['order'] as int),
            ))
          <String, Object?>{
            'id': f['id'],
            'label': f['label'],
            'order': f['order'],
            'pleasantness': (f['pleasantness'] as num).toDouble(),
            'energy': (f['energy'] as num).toDouble(),
            'added': f['added'] == true,
          },
      ],
    );
    expect(
      <Map<String, Object?>>[
        for (final MoodWordDef w in moodWords)
          <String, Object?>{
            'id': w.id,
            'label': w.label,
            'family': w.family,
            'parent': w.parent,
            'pleasantness': w.pleasantness,
            'energy': w.energy,
            'added': w.added,
          },
      ],
      <Map<String, Object?>>[
        for (final dynamic w in json['words'] as List<dynamic>)
          <String, Object?>{
            'id': w['id'],
            'label': w['label'],
            'family': w['family'],
            'parent': w['parent'],
            'pleasantness': (w['pleasantness'] as num).toDouble(),
            'energy': (w['energy'] as num).toDouble(),
            'added': w['added'] == true,
          },
      ],
    );
    expect(
      entryFeelingTagMoods,
      (json['entryFeelingTags'] as Map<String, dynamic>)['map'],
    );
  });

  group('the habit entry sheet\'s Feeling tags', () {
    final TriggerNode feeling = triggerTree.singleWhere(
      (TriggerNode n) => n.id == 'feeling',
    );

    test('each maps onto the vocabulary', () {
      for (final TriggerNode tag in feeling.children) {
        final MoodTarget? target = moodOfFeelingTag('feeling/${tag.id}');
        expect(target, isNotNull, reason: tag.id);
        expect(moodFamily(target!.family), isNotNull, reason: tag.id);
        if (target.word case final String word) {
          expect(moodWord(word)!.family, target.family, reason: tag.id);
        }
      }
      expect(entryFeelingTagMoods.keys.toSet(), <String>{
        for (final TriggerNode t in feeling.children) t.id,
      });
    });

    test('words and family-only targets read as stored', () {
      expect(moodOfFeelingTag('feeling/low'), (family: 'sadness', word: 'sad'));
      expect(moodOfFeelingTag('feeling/angry'), (family: 'anger', word: null));
      expect(moodOfFeelingTag('feeling/embarrassed'), (
        family: 'fear',
        word: 'mortified',
      ));
      expect(moodOfFeelingTag('work/meeting'), isNull);
      expect(moodOfFeelingTag('feeling/made-up'), isNull);
      expect(moodOfFeelingTag('feeling'), isNull);
    });
  });
}
