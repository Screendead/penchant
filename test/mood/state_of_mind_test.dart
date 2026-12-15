// Mood logs written to Apple Health as State of Mind
// (lib/mood/state_of_mind.dart): Apple's names as the Swift side knows them,
// what one log becomes, what the sync writes and removes, and what crosses
// the channel. The Swift side's own checks are tools/health-days.test.sh.

import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/mood/state_of_mind.dart';
import 'package:tracker/mood/state_of_mind_sync.dart';

// A Swift `static let <name>: Set<String> = [...]` in HealthDays.swift.
Set<String> _swiftSet(String name) {
  final String swift = File('ios/Runner/HealthDays.swift').readAsStringSync();
  final Match m = RegExp(
    'static let $name: Set<String> = \\[([^\\]]*)\\]',
  ).firstMatch(swift)!;
  return <String>{
    for (final Match q in RegExp('"([a-z]+)"').allMatches(m.group(1)!))
      q.group(1)!,
  };
}

Mood _mood(
  String id,
  DateTime at, {
  List<MoodFeeling> feelings = const <MoodFeeling>[],
  bool cantSay = false,
  String? day,
  List<String> about = const <String>[],
}) => Mood(
  id: id,
  ownerID: 'owner',
  createdAt: Timestamp.fromDate(at),
  content: MoodLog(
    feelings: feelings,
    cantSay: cantSay,
    span: day == null ? MoodSpan.now : MoodSpan.today,
    day: day,
    about: about,
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every label is one of Apple’s, keyed by a vocabulary id', () {
    final Set<String> apple = _swiftSet('stateOfMindLabels');
    expect(apple, hasLength(38));
    for (final MapEntry<String, String>(:key, :value)
        in stateOfMindLabels.entries) {
      expect(
        moodWord(key) != null || moodFamily(key) != null,
        isTrue,
        reason: key,
      );
      expect(apple, contains(value), reason: key);
    }
    expect(
      _swiftSet('stateOfMindAssociations'),
      stateOfMindAssociations.values.toSet(),
    );
    expect(moodAboutTags, containsAll(stateOfMindAssociations.keys));
  });

  test('a log is its valence, Apple’s words and its plain about tags', () {
    final StateOfMindSample one = stateOfMindOf(
      _mood(
        'a',
        DateTime(2026, 12, 15, 9, 10),
        feelings: const <MoodFeeling>[
          MoodFeeling(family: 'fear', strength: 4, word: 'anxious'),
        ],
        about: const <String>['work', 'people', 'habit:vice1', 'training'],
      ),
    )!;
    expect(one.at, DateTime(2026, 12, 15, 9, 10));
    expect(one.daily, isFalse);
    expect(one.valence, moodWord('anxious')!.pleasantness);
    expect(one.labels, <String>['anxious']);
    expect(one.associations, <String>['work', 'fitness']);

    // Mixed: the mean of both, each word once; a family alone is its own.
    final StateOfMindSample mixed = stateOfMindOf(
      _mood(
        'b',
        DateTime(2026, 12, 15, 13),
        feelings: const <MoodFeeling>[
          MoodFeeling(family: 'fear', word: 'nervous'),
          MoodFeeling(family: 'fear'),
        ],
      ),
    )!;
    expect(
      mixed.valence,
      closeTo(
        (moodWord('nervous')!.pleasantness + moodFamily('fear')!.pleasantness) /
            2,
        1e-9,
      ),
    );
    expect(mixed.labels, <String>['anxious', 'scared']);

    // A word with no fair match writes the valence alone.
    expect(
      stateOfMindOf(
        _mood(
          'c',
          DateTime(2026, 12, 15),
          feelings: const <MoodFeeling>[
            MoodFeeling(family: 'love', word: 'tender'),
          ],
        ),
      )!.labels,
      isEmpty,
    );
  });

  test('today overall is a daily mood on the day it describes', () {
    final StateOfMindSample late = stateOfMindOf(
      _mood(
        'd',
        DateTime(2026, 12, 16, 0, 40),
        day: '2026-12-15',
        feelings: const <MoodFeeling>[MoodFeeling(family: 'flat')],
      ),
    )!;
    expect(late.daily, isTrue);
    expect(late.at, DateTime(2026, 12, 15, 23, 59));
    final StateOfMindSample same = stateOfMindOf(
      _mood(
        'e',
        DateTime(2026, 12, 15, 21),
        day: '2026-12-15',
        feelings: const <MoodFeeling>[MoodFeeling(family: 'joy')],
      ),
    )!;
    expect(same.at, DateTime(2026, 12, 15, 21));
  });

  test('nothing for can’t say, a miss, a locked log or an unknown family', () {
    expect(
      stateOfMindOf(_mood('f', DateTime(2026, 12, 15), cantSay: true)),
      isNull,
    );
    expect(
      stateOfMindOf(
        Mood(
          id: 'g',
          ownerID: 'owner',
          createdAt: Timestamp.fromDate(DateTime(2026, 12, 15)),
          content: MoodMiss(
            promptKind: MoodPromptKind.checkIn,
            promptedAt: DateTime(2026, 12, 15),
          ),
        ),
      ),
      isNull,
    );
    expect(
      stateOfMindOf(
        Mood(
          id: 'h',
          ownerID: 'owner',
          createdAt: Timestamp.fromDate(DateTime(2026, 12, 15)),
        ),
      ),
      isNull,
    );
    expect(
      stateOfMindOf(
        _mood(
          'i',
          DateTime(2026, 12, 15),
          feelings: const <MoodFeeling>[MoodFeeling(family: 'later')],
        ),
      ),
      isNull,
    );
  });

  test('the sync writes new and changed logs, and removes what went', () {
    final DateTime start = DateTime(2026, 12, 9);
    const List<MoodFeeling> calm = <MoodFeeling>[
      MoodFeeling(family: 'love', word: 'calm'),
    ];
    final Mood kept = _mood('kept', DateTime(2026, 12, 15, 9), feelings: calm);
    final Mood edited = _mood(
      'edited',
      DateTime(2026, 12, 15, 10),
      feelings: const <MoodFeeling>[MoodFeeling(family: 'anger')],
    );
    final Mood cleared = _mood(
      'cleared',
      DateTime(2026, 12, 15, 11),
      cantSay: true,
    );
    final Map<String, StateOfMindSample> written = <String, StateOfMindSample>{
      'kept': stateOfMindOf(kept)!,
      'edited': stateOfMindOf(
        _mood('edited', DateTime(2026, 12, 15, 10), feelings: calm),
      )!,
      'cleared': stateOfMindOf(
        _mood('cleared', DateTime(2026, 12, 15, 11), feelings: calm),
      )!,
      'undone': stateOfMindOf(
        _mood('undone', DateTime(2026, 12, 14), feelings: calm),
      )!,
      'older': stateOfMindOf(
        _mood('older', DateTime(2026, 12, 1), feelings: calm),
      )!,
    };
    final Mood fresh = _mood(
      'fresh',
      DateTime(2026, 12, 15, 12),
      feelings: calm,
    );
    final StateOfMindStep step = stateOfMindStep(
      moods: <Mood>[kept, edited, cleared, fresh],
      windowStart: start,
      written: written,
    );
    expect(step.write.keys.toSet(), <String>{'edited', 'fresh'});
    expect(step.write['edited']!.labels, <String>['angry']);
    expect(step.delete, <String>{'cleared', 'undone'});
  });

  test('the channel gets what HealthDays.moodWrite takes', () async {
    final List<MethodCall> calls = <MethodCall>[];
    const MethodChannel channel = MethodChannel('state-of-mind-test');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          calls.add(call);
          return true;
        });
    const StateOfMindWriter writer = StateOfMindWriter(channel: channel);
    await writer.write('m1', (
      at: DateTime.fromMillisecondsSinceEpoch(1765790000000),
      daily: false,
      valence: -0.6,
      labels: const <String>['anxious'],
      associations: const <String>['work'],
    ));
    await writer.delete('m1');
    expect(calls.first.method, 'writeMood');
    final Map<Object?, Object?> args =
        calls.first.arguments as Map<Object?, Object?>;
    expect(args['syncID'], 'penchant.mood.m1');
    expect(args['kind'], 'momentary');
    expect(args['at'], 1765790000000);
    expect(args['valence'], -0.6);
    expect(args['labels'], <String>['anxious']);
    expect(args['associations'], <String>['work']);
    expect(args['version'], isA<int>());
    expect(calls.last.method, 'deleteMood');
    expect(
      (calls.last.arguments as Map<Object?, Object?>)['syncID'],
      'penchant.mood.m1',
    );
  });
}
