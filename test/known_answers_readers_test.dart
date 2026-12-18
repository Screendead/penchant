// Writes the readers' and figures' known-answer vectors from the real Dart
// code: how nine stored-document readers take legacy and malformed content,
// what the call-it, letters and chapter-names device files read as, the
// figure functions over fixed synthetic journals, and the coach state's
// round trip through a rewrite. Skipped unless a directory is given:
//
//   TZ=Europe/London flutter test test/known_answers_readers_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// No key and no Random: every input is recorded beside its output, so each
// set is remade in memory by test/known_answers_reverse_test.dart and
// compared whole with its file. Inputs are recorded as the exact JSON text
// the reader is handed, since several readers refuse 3.0 where they take 3.

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/call_it/calls.dart';
import 'package:tracker/chapters/chapters_provider.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/activity_content.dart' show LoggedVia;
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/training.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/usage_series.dart';
import 'package:tracker/data/trend_breakdowns.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/household/household_summary.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/from_journal.dart';
import 'package:tracker/insights/weekly_review.dart';
import 'package:tracker/letter/letter_store.dart';
import 'package:tracker/train/coach/actions.dart' show maxNotice;
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/intake.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/spend/food_spend.dart';
import 'package:tracker/train/kitchen/food_budget.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/train/model.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');
const String _generator = 'test/known_answers_readers_test.dart';
const String _owner = 'source-uid';

Map<String, Object?> _set(String pins, List<Map<String, Object?>> cases) =>
    <String, Object?>{
      'generator': _generator,
      'zone':
          'Europe/London; instants are UTC epoch milliseconds, days '
          'yyyy-MM-dd, local times yyyy-MM-ddTHH:mm',
      'pins': pins,
      'cases': cases,
    };

String _two(int n) => n.toString().padLeft(2, '0');

String _local(DateTime t) => '${dayKey(t)}T${_two(t.hour)}:${_two(t.minute)}';

// The model a reader gives, as plain JSON; null when it refuses.
typedef _Parse = Object? Function(String text);

class _Reader {
  const _Reader(
    this.name,
    this.pins,
    this.parse,
    this.base, {
    this.bounds = const <String, int>{},
    this.extra = const <(String, String)>[],
    this.anyJson = true,
  });

  final String name;
  final String pins;
  final _Parse parse;

  // A valid stored document, as the reader is handed it once opened.
  final Map<String, Object?> base;

  // String fields by path with their most UTF-16 units.
  final Map<String, int> bounds;

  // Hand-written cases: a name and the exact input text.
  final List<(String, String)> extra;

  // Whether the reader takes any JSON; the training readers take only a
  // map, since the opener refuses anything else.
  final bool anyJson;
}

Object? _copy(Object? json) => jsonDecode(jsonEncode(json));

// [root] with the value at [path] changed by [change], which gets the
// container and the last key or index. Paths are slash-separated.
Object? _at(Object? root, String path, void Function(Object?, Object) change) {
  final Object? out = _copy(root);
  final List<String> parts = path.split('/');
  Object? node = out;
  for (final String p in parts.sublist(0, parts.length - 1)) {
    node = node is List ? node[int.parse(p)] : (node! as Map)[p];
  }
  final String last = parts.last;
  change(node, node is List ? int.parse(last) : last);
  return out;
}

Object? _set1(Object? root, String path, Object? value) =>
    _at(root, path, (Object? c, Object k) {
      if (c is List) {
        c[k as int] = value;
      } else {
        (c! as Map)[k] = value;
      }
    });

Object? _remove(Object? root, String path) =>
    _at(root, path, (Object? c, Object k) {
      if (c is List) {
        c.removeAt(k as int);
      } else {
        (c! as Map).remove(k);
      }
    });

Object? _wrongType(Object? v) => switch (v) {
  int() => '$v',
  double() => '$v',
  String() => 7,
  bool() => '$v',
  List() => <String, Object?>{},
  Map() => <Object?>[],
  _ => 'x',
};

// Every value by path, depth first, into maps and the first element of
// lists, at most [depth] deep.
Iterable<(String, Object?)> _paths(
  Object? node, [
  String prefix = '',
  int depth = 4,
]) sync* {
  if (depth == 0) return;
  if (node is Map) {
    for (final MapEntry<Object?, Object?> e in node.entries) {
      final String p = prefix.isEmpty ? '${e.key}' : '$prefix/${e.key}';
      yield (p, e.value);
      yield* _paths(e.value, p, depth - 1);
    }
  } else if (node is List && node.isNotEmpty) {
    final String p = '$prefix/0';
    yield* _paths(node.first, p, depth);
  }
}

List<Map<String, Object?>> _readerCases(_Reader r) {
  final List<Map<String, Object?>> out = <Map<String, Object?>>[];
  void add(String name, String text) => out.add(<String, Object?>{
    'name': '${r.name}: $name',
    'reader': r.name,
    'inputJson': text,
    'parsed': r.parse(text),
  });
  void addJson(String name, Object? json) => add(name, jsonEncode(json));

  addJson('as written', r.base);
  if (r.anyJson) {
    addJson('the whole document null', null);
    addJson('the whole document an array', <Object?>[r.base]);
    addJson('the whole document text', 'x');
  }
  addJson('unknown keys beside the known', <String, Object?>{
    ...r.base,
    'zzUnknown': 1,
    'zzNested': <String, Object?>{
      'a': <Object?>[1, 'b'],
    },
  });
  for (final (String path, Object? value) in _paths(r.base)) {
    addJson('$path missing', _remove(r.base, path));
    addJson('$path null', _set1(r.base, path, null));
    addJson('$path wrong type', _set1(r.base, path, _wrongType(value)));
    if (value is int) {
      addJson('$path as $value.0', _set1(r.base, path, value.toDouble()));
    }
    if (value is String) {
      addJson('$path empty', _set1(r.base, path, ''));
      addJson('$path blank', _set1(r.base, path, '   '));
      addJson('$path padded', _set1(r.base, path, '  $value  '));
    }
    if (value is List) {
      addJson('$path empty list', _set1(r.base, path, <Object?>[]));
      addJson(
        '$path with a bad element after',
        _set1(r.base, path, <Object?>[...value, 42]),
      );
    }
  }
  for (final MapEntry<String, int>(key: String path, value: int max)
      in r.bounds.entries) {
    addJson('$path at $max units', _set1(r.base, path, 'a' * max));
    addJson('$path at ${max + 1} units', _set1(r.base, path, 'a' * (max + 1)));
    // An astral character is two UTF-16 units.
    addJson(
      '$path at $max units ending in an astral character',
      _set1(r.base, path, '${'a' * (max - 2)}🌙'),
    );
    addJson(
      '$path at ${max + 1} units ending in an astral character',
      _set1(r.base, path, '${'a' * (max - 1)}🌙'),
    );
    addJson('$path with a newline', _set1(r.base, path, 'two\nlines'));
    addJson('$path with a tab', _set1(r.base, path, 'a\tb'));
    addJson('$path with a zero-width joiner', _set1(r.base, path, 'a‍b'));
  }
  for (final (String name, String text) in r.extra) {
    add(name, text);
  }
  return out;
}

Map<String, Object?>? _map(String text) => switch (jsonDecode(text)) {
  final Map<String, Object?> m => m,
  _ => null,
};

final DateTime _stamp = DateTime(2026, 11, 2, 21, 40);
final int _atMs = _stamp.toUtc().millisecondsSinceEpoch;

String _with(Map<String, Object?> base, Map<String, Object?> changes) =>
    jsonEncode(<String, Object?>{...base, ...changes});

Map<String, Object?> _profileBase() {
  return <String, Object?>{
    'gate': 'normal',
    'screenedAt': _atMs,
    'startedOn': '2026-11-02',
    'startWeek': 3,
    'birthYear': 1990,
    'restingHr': 58,
    'bodyKg': 72.5,
    'trainAtMinute': 1080,
    'weekdays': <int>[1, 3, 5],
    'equipment': <String>[Equipment.values.first.name],
    'cardio': 'running',
    'notify': true,
    'coachSeesHealth': true,
    'coachHealthSeen': 2,
    'liftsInPounds': true,
    'householdName': 'Home',
    'householdShareOff': <String>[HouseholdShare.cooking.name],
    'householdShareSeen': 1,
  };
}

Map<String, Object?> _planBase() {
  return <String, Object?>{
    'v': 1,
    'weekStart': '2026-11-02',
    'kcal': 2200,
    'why': 'Quick dinners on work days.',
    'avoid': <String>['mushrooms'],
    'days': <Object?>[
      <String, Object?>{
        'day': '2026-11-02',
        'meals': <Object?>[
          <String, Object?>{
            'slot': 'dinner',
            'name': 'Lentil soup',
            'servings': 2,
            'per': <String, Object?>{
              'kcal': 420.0,
              'proteinG': 22.0,
              'carbG': 60.0,
              'fatG': 8.0,
              'fibreG': 12.0,
            },
            'minutes': 30,
            'ingredients': <Object?>[
              <String, Object?>{
                'name': 'red lentils',
                'amount': 150.0,
                'unit': 'g',
              },
            ],
            'steps': <String>[
              'Rinse the lentils.',
              'Simmer them in the stock for 25 minutes.',
              'Blend half and stir it back in.',
            ],
          },
        ],
      },
    ],
    'at': _atMs,
  };
}

List<_Reader> _readers() {
  final Map<String, Object?> profile = _profileBase();
  final Map<String, Object?> session = <String, Object?>{
    'sessionKey': 'w3-d1',
    'plannedFor': '2026-11-02',
    'outcome': 'done',
    'loggedAt': _atMs,
    'effort': 12,
    'feltAfter': 'good',
    'feltNextDay': 'drained',
    'feltNextDayAt': _atMs + 86400000,
    'note': 'Felt strong. 💪',
    'zone': 'Europe/London',
  };
  final Map<String, Object?> coachState = CoachState(
    rev: 4,
    runsPlan: true,
    seesHabits: true,
    habitsWords: 2,
    seesMood: true,
    moodWords: 1,
    nextMemory: 3,
    closedThrough: DateTime(2026, 11, 1),
    longestStreak: 5,
    bestLevel: 1,
    lastContactAt: _stamp,
    quietNotice: 'Back on Monday.',
    intake: IntakeState(
      answers: <String, IntakeAnswer>{
        'goals.main': IntakeAnswer(at: _stamp, text: 'Run a 5k'),
        'kit.more': IntakeAnswer(at: _stamp, choices: const <String>['Pool']),
      },
      finishedAt: _stamp,
    ),
    unshared: const <String>{'vice-2'},
  ).toJson();
  final Map<String, Object?> message = <String, Object?>{
    'v': 1,
    'role': 'person',
    'at': _atMs,
    'text': 'How did this week go?',
    'trigger': 'afterSession',
    'commendation': 'Steady week',
    'undid': 'u1',
  };
  final Map<String, Object?> meal = <String, Object?>{
    'v': 1,
    'day': '2026-11-02',
    'time': '19:30',
    'text': 'Pasta and salad',
    'items': <Object?>[
      <String, Object?>{
        'name': 'Pasta',
        'amount': 180,
        'unit': 'g',
        'est': true,
        'nutrients': <String, Object?>{'kcal': 280, 'proteinG': 10.5},
      },
    ],
    'at': _atMs,
    'via': 'tap',
  };
  final Map<String, Object?> dependent = <String, Object?>{
    'v': 1,
    'name': 'Child A',
    'born': '2024-05-01',
    'supplements': <String>['vitamin D'],
    'checked': <String>['oats'],
    'dislikes': 'Peas',
    'notes': 'Eats slowly.',
    'soya': true,
    'bakedMilk': false,
    'snacks': 2,
    'eats': true,
    'nameToCoach': false,
    'at': _atMs,
  };
  final Map<String, Object?> plan = _planBase();
  final Map<String, Object?> ticks = <String, Object?>{
    'v': 1,
    'planAt': 1793612400000,
    'lines': <String, Object?>{
      'oats': <String, Object?>{'item': 'oats', 'added': 500.0, 'unit': 'g'},
    },
  };
  final Map<String, Object?> summary = <String, Object?>{
    'v': 1,
    'name': 'Member A',
    'uses': <Object?>[
      <String, Object?>{
        'item': 'kitchen-1',
        'name': 'Oats',
        'amount': 80.0,
        'unit': 'g',
        'dish': 'Porridge',
        'at': _atMs,
      },
    ],
    'words': 2,
    'at': '2026-11-02',
  };

  return <_Reader>[
    _Reader(
      'trainingProfile',
      'readTrainingProfile on the opened content; parsed is '
          'trainingProfileContent of the result',
      (String t) => switch (readTrainingProfile(_map(t)!)) {
        final TrainingProfile p => trainingProfileContent(p),
        null => null,
      },
      profile,
      anyJson: false,
      bounds: <String, int>{'householdName': householdNameMax},
      extra: <(String, String)>[
        (
          'legacy screen fields read past',
          _with(profile, <String, Object?>{
            'gate': 'paced',
            'pacingFrom': 2,
            'pacingSeen': true,
          }),
        ),
        for (final int w in <int>[0, 1, 99, -5])
          (
            'startWeek $w clamps',
            _with(profile, <String, Object?>{'startWeek': w}),
          ),
        for (final int y in <int>[1899, 1900, 2100, 2101])
          ('birthYear $y', _with(profile, <String, Object?>{'birthYear': y})),
        for (final int hr in <int>[24, 25, 150, 151])
          ('restingHr $hr', _with(profile, <String, Object?>{'restingHr': hr})),
        for (final num kg in <num>[19.9, 20, 400, 400.1])
          ('bodyKg $kg', _with(profile, <String, Object?>{'bodyKg': kg})),
        for (final int m in <int>[-1, 0, 1439, 1440])
          (
            'trainAtMinute $m',
            _with(profile, <String, Object?>{'trainAtMinute': m}),
          ),
        (
          'weekdays out of range and of the wrong type dropped',
          _with(profile, <String, Object?>{
            'weekdays': <Object?>[0, 1, 8, '3', 5.0, 7],
          }),
        ),
        (
          'weekdays none readable falls back',
          _with(profile, <String, Object?>{
            'weekdays': <Object?>[0, 9],
          }),
        ),
        (
          'unknown equipment and cardio names',
          _with(profile, <String, Object?>{
            'equipment': <Object?>['jetpack', Equipment.values.last.name],
            'cardio': 'swimming',
          }),
        ),
        (
          'householdShareOff with an unknown name',
          _with(profile, <String, Object?>{
            'householdShareOff': <Object?>['unknown', 'diet'],
          }),
        ),
        (
          'screenedAt negative reads as an instant',
          _with(profile, <String, Object?>{'screenedAt': -1000}),
        ),
        (
          'coachHealthSeen and householdShareSeen past 100',
          _with(profile, <String, Object?>{
            'coachHealthSeen': 101,
            'householdShareSeen': 101,
          }),
        ),
        (
          'startedOn not a real day',
          _with(profile, <String, Object?>{'startedOn': '2026-02-30'}),
        ),
        (
          'kit not readable',
          _with(profile, <String, Object?>{'kit': 'dumbbells'}),
        ),
      ],
    ),
    _Reader(
      'trainingSession',
      'SessionLogContent.read with id session-1; parsed is its toMap',
      (String t) => SessionLogContent.read('session-1', _map(t)!)?.toMap(),
      session,
      anyJson: false,
      extra: <(String, String)>[
        for (final int e in <int>[5, 6, 20, 21])
          ('effort $e', _with(session, <String, Object?>{'effort': e})),
        (
          'outcome unknown',
          _with(session, <String, Object?>{'outcome': 'abandoned'}),
        ),
        (
          'plannedFor not a real day',
          _with(session, <String, Object?>{'plannedFor': '2026-02-30'}),
        ),
        (
          'loggedAt negative reads as an instant',
          _with(session, <String, Object?>{'loggedAt': -1000}),
        ),
        (
          'ref and makesUp that do not parse',
          _with(session, <String, Object?>{'ref': 'nope', 'makesUp': 3}),
        ),
        (
          'results, heart, feedback, breaches and timeline unreadable',
          _with(session, <String, Object?>{
            'results': <Object?>[42, 'x'],
            'hr': 'x',
            'fb': 7,
            'br': <Object?>[42],
            't0': 'x',
            'tl': 42,
          }),
        ),
        (
          'served not a snapshot',
          _with(session, <String, Object?>{
            'served': <String, Object?>{'spec': 1},
          }),
        ),
      ],
    ),
    _Reader(
      'coachState',
      'decodeState on the UTF-8 of inputJson; parsed is its toJson',
      (String t) => decodeState(utf8.encode(t)).toJson(),
      coachState,
      bounds: <String, int>{'quietNotice': maxNotice},
      extra: <(String, String)>[
        ('not JSON', '{"v": 6,'),
        ('a JSON array', '[1, 2]'),
        ('JSON null', 'null'),
        ('an empty object', '{}'),
        (
          'version past this build',
          _with(coachState, <String, Object?>{'v': 7}),
        ),
        (
          'version 0 and rev negative',
          _with(coachState, <String, Object?>{'v': 0, 'rev': -1}),
        ),
        (
          'every list holding only unreadable elements',
          _with(coachState, <String, Object?>{
            for (final String k in <String>[
              'weeks',
              'memory',
              'ledger',
              'medals',
              'verdicts',
              'commendations',
              'meals',
              'purchases',
              'checkIns',
              'moves',
              'undos',
              'workouts',
              'commitments',
              'retestResults',
              'foods',
              'album',
            ])
              k: <Object?>[42, 'x', null, <String, Object?>{}],
            'block': 'x',
            'usuals': <String, Object?>{'vice-1': 42},
          }),
        ),
        (
          'bestLevel past the last level',
          _with(coachState, <String, Object?>{'bestLevel': 999}),
        ),
        (
          'intake answers under ids that do and do not match the pattern',
          _with(coachState, <String, Object?>{
            'intake': <String, Object?>{
              'answers': <String, Object?>{
                'goals.main': <String, Object?>{'at': _atMs, 'text': 'A'},
                'Goals.Main': <String, Object?>{'at': _atMs, 'text': 'B'},
                'c12': <String, Object?>{'at': _atMs, 'yes': true},
                'c12345': <String, Object?>{'at': _atMs, 'yes': true},
                'kit.more': <String, Object?>{
                  'at': _atMs,
                  'text': 'Pool',
                  'yes': true,
                },
                'kit.gymKit': <String, Object?>{'at': _atMs, 'skipped': true},
                'body.weight': <String, Object?>{'at': _atMs, 'number': 72.5},
              },
            },
          }),
        ),
      ],
    ),
    _Reader(
      'coachMessage',
      'CoachMessage.fromJson; parsed is its toJson',
      (String t) => CoachMessage.fromJson(jsonDecode(t))?.toJson(),
      message,
      bounds: <String, int>{
        'text': maxPersonMessage,
        'commendation': 60,
        'undid': 8,
      },
      extra: <(String, String)>[
        (
          'a coach message at 4000 units',
          _with(message, <String, Object?>{
            'role': 'coach',
            'text': 'a' * 4000,
          }),
        ),
        (
          'a coach message at 4001 units',
          _with(message, <String, Object?>{
            'role': 'coach',
            'text': 'a' * 4001,
          }),
        ),
        (
          'an event with no text',
          jsonEncode(<String, Object?>{'v': 1, 'role': 'event', 'at': _atMs}),
        ),
        (
          'a coach message with no text',
          jsonEncode(<String, Object?>{'v': 1, 'role': 'coach', 'at': _atMs}),
        ),
        (
          'a person with photos and no text, one id bad',
          jsonEncode(<String, Object?>{
            'v': 1,
            'role': 'person',
            'at': _atMs,
            'photos': <Object?>['photo-1', 42, '', 'p' * 129],
          }),
        ),
        (
          'a coach message carrying photos',
          _with(message, <String, Object?>{
            'role': 'coach',
            'photos': <String>['photo-1'],
          }),
        ),
        ('at negative', _with(message, <String, Object?>{'at': -1})),
        (
          'medal, grade and week unknown or bad',
          _with(message, <String, Object?>{
            'medal': 'no-such-medal',
            'verdictGrade': 'Z',
            'verdictWeek': '2026-02-30',
            'cost': 'x',
          }),
        ),
        (
          'outcomes holding unreadable elements',
          _with(message, <String, Object?>{
            'outcomes': <Object?>[42, <String, Object?>{}],
          }),
        ),
      ],
    ),
    _Reader(
      'meal',
      'MealEntry.fromJson; parsed is its toJson',
      (String t) => MealEntry.fromJson(jsonDecode(t))?.toJson(),
      meal,
      bounds: <String, int>{'text': maxMealText},
      extra: <(String, String)>[
        for (final String time in <String>['24:00', '7:30', '23:59', '00:00'])
          ('time $time', _with(meal, <String, Object?>{'time': time})),
        (
          'more items than the cap',
          _with(meal, <String, Object?>{
            'items': <Object?>[
              for (int i = 0; i < maxMealItems + 2; i++)
                (meal['items']! as List<Object?>).first,
            ],
          }),
        ),
        ('via unknown', _with(meal, <String, Object?>{'via': 'fax'})),
      ],
    ),
    _Reader(
      'dependent',
      'Dependent.fromJson; parsed is its toJson. Strict: any field out of '
          'its bounds refuses the whole child',
      (String t) => Dependent.fromJson(jsonDecode(t))?.toJson(),
      dependent,
      bounds: <String, int>{
        'name': DependentBounds.name,
        'dislikes': DependentBounds.dislikes,
        'notes': DependentBounds.notes,
        'supplements/0': DependentBounds.supplement,
      },
      extra: <(String, String)>[
        ('version 2', _with(dependent, <String, Object?>{'v': 2})),
        (
          'more supplements than the cap',
          _with(dependent, <String, Object?>{
            'supplements': <String>[
              for (int i = 0; i <= DependentBounds.supplements; i++) 's$i',
            ],
          }),
        ),
        for (final int s in <int>[-1, 0, DependentBounds.maxSnacks])
          ('snacks $s', _with(dependent, <String, Object?>{'snacks': s})),
        (
          'snacks one past the most',
          _with(dependent, <String, Object?>{
            'snacks': DependentBounds.maxSnacks + 1,
          }),
        ),
        (
          'allergies holding an unreadable element',
          _with(dependent, <String, Object?>{
            'allergies': <Object?>[42],
          }),
        ),
        for (final String k in <String>[
          'mayContain',
          'ladder',
          'mainMilk',
          'texture',
        ])
          ('$k unreadable', _with(dependent, <String, Object?>{k: 'gravel'})),
        (
          'born not a real day',
          _with(dependent, <String, Object?>{'born': '2024-02-30'}),
        ),
      ],
    ),
    _Reader(
      'mealPlan',
      'MealPlan.fromJson (stored); parsed is its toJson. Strict: any field '
          'out of its bounds refuses the whole plan. Prices and currency are '
          'left out: money is on the cut list',
      (String t) => MealPlan.fromJson(jsonDecode(t))?.toJson(),
      plan,
      bounds: <String, int>{
        'why': PlanBounds.why,
        'avoid/0': PlanBounds.avoidMax,
      },
      extra: <(String, String)>[
        (
          'avoid below its shortest',
          _with(plan, <String, Object?>{
            'avoid': <String>['a'],
          }),
        ),
        for (final int k in <int>[
          PlanBounds.minKcal - 1,
          PlanBounds.minKcal,
          PlanBounds.maxKcal,
          PlanBounds.maxKcal + 1,
        ])
          ('kcal $k', _with(plan, <String, Object?>{'kcal': k})),
        (
          'more days than the cap',
          _with(plan, <String, Object?>{
            'days': <Object?>[
              for (int i = 0; i <= PlanBounds.maxDays; i++)
                (plan['days']! as List<Object?>).first,
            ],
          }),
        ),
      ],
    ),
    _Reader(
      'shoppingTicks',
      'ShoppingTicks.fromJson; parsed is its toJson. A line that will not '
          'read is left out',
      (String t) => ShoppingTicks.fromJson(jsonDecode(t))?.toJson(),
      ticks,
      extra: <(String, String)>[
        (
          'a line key at 80 and at 81 characters',
          _with(ticks, <String, Object?>{
            'lines': <String, Object?>{
              'k' * 80: (ticks['lines']! as Map<String, Object?>)['oats'],
              'k' * 81: (ticks['lines']! as Map<String, Object?>)['oats'],
            },
          }),
        ),
        (
          'a bad line beside a good one',
          _with(ticks, <String, Object?>{
            'lines': <String, Object?>{
              'oats': (ticks['lines']! as Map<String, Object?>)['oats'],
              'bad': 42,
            },
          }),
        ),
        (
          'pending holding unreadable elements',
          _with(ticks, <String, Object?>{
            'pending': <Object?>[42, <String, Object?>{}],
          }),
        ),
      ],
    ),
    _Reader(
      'householdSummary',
      'HouseholdSummary.fromJson; parsed is its toJson',
      (String t) => HouseholdSummary.fromJson(jsonDecode(t))?.toJson(),
      summary,
      bounds: <String, int>{'name': 40},
      extra: <(String, String)>[
        for (final int w in <int>[-1, 0, 100, 101])
          ('words $w', _with(summary, <String, Object?>{'words': w})),
        (
          'more uses than the cap',
          _with(summary, <String, Object?>{
            'uses': <Object?>[
              for (int i = 0; i < maxSummaryUses + 2; i++)
                (summary['uses']! as List<Object?>).first,
            ],
          }),
        ),
        (
          'a use with an amount and no unit',
          _with(summary, <String, Object?>{
            'uses': <Object?>[
              <String, Object?>{
                'item': 'kitchen-1',
                'name': 'Oats',
                'amount': 80.0,
                'at': _atMs,
              },
            ],
          }),
        ),
        (
          'diet, targets and cooking unreadable',
          _with(summary, <String, Object?>{
            'diet': 42,
            'targets': 'x',
            'cooking': <Object?>[],
          }),
        ),
      ],
    ),
  ];
}

// 18. The nine readers vector 13 covers only on the happy path, on legacy
// and malformed content.
Map<String, Object?> readerTolerance() => _set(
  'nine stored-document readers on the opened content: each field missing, '
  'null, of the wrong type, as a float where an int is stored, empty, '
  'blank, padded, at and past its bound in UTF-16 units, with control and '
  'format characters, lists empty and with a bad element; unknown keys; '
  'legacy shapes and each branch the reader has. parsed is null where the '
  'reader refuses the document',
  <Map<String, Object?>>[
    for (final _Reader r in _readers()) ..._readerCases(r),
  ],
);

// Hands a store fixed payload bytes, as an opened device file.
class _Payload implements SealedFiles {
  _Payload(this._bytes);

  final Uint8List? _bytes;

  @override
  Future<Uint8List?> read(String name) async => _bytes;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Uint8List _utf8(String s) => Uint8List.fromList(utf8.encode(s));

// 19. The device files' payloads, typed, and what each store's load reads.
Future<Map<String, Object?>> devicePayloads() async {
  final List<Map<String, Object?>> cases = <Map<String, Object?>>[];
  Future<void> add(
    String file,
    String name,
    Uint8List? bytes,
    Future<Object?> Function(SealedFiles) load,
  ) async {
    cases.add(<String, Object?>{
      'name': '$file: $name',
      'file': file,
      if (bytes == null)
        'absent': true
      else if (_isUtf8(bytes))
        'payloadJson': utf8.decode(bytes)
      else
        'payloadB64': base64.encode(bytes),
      'parsed': await load(_Payload(bytes)),
    });
  }

  Future<Object?> chapters(SealedFiles f) async => <String, Object?>{
    for (final MapEntry<DateTime, String>(:key, :value)
        in (await SealedChapterNames(f).load()).entries)
      dayKey(key): value,
  };
  Object? calls(List<WeekCall> c) => <Object?>[
    for (final WeekCall w in c)
      <String, Object?>{
        'weekStart': dayKey(w.weekStart),
        'madeAtLocal': _local(w.madeAt),
        'madeAtUtc': w.madeAt.toUtc().toIso8601String(),
        'items': <Object?>[for (final CallItem i in w.items) i.toJson()],
      },
  ];
  Future<Object?> letters(SealedFiles f) async => <Object?>[
    for (final SavedLetter l in await LetterFile(f).load()) l.toJson(),
  ];

  for (final (String name, String? text) in <(String, String?)>[
    ('as written', '{"2026-03-30":"New job","2026-10-26":"Café, déjà vu 🌙"}'),
    ('a key with a time of day', '{"2026-03-30T15:20:00":"Moved"}'),
    ('a key that is no date', '{"spring":"Moved","2026-03-30":"Kept"}'),
    ('a value that is not text', '{"2026-03-30":7,"2026-03-31":"Kept"}'),
    ('a JSON array', '["2026-03-30"]'),
    ('not JSON', '{"2026-03-30":'),
    ('empty object', '{}'),
    ('an impossible date', '{"2026-02-30":"Rolled"}'),
  ]) {
    await add('chapter-names', name, _utf8(text!), chapters);
  }
  await add('chapter-names', 'absent', null, chapters);

  final Map<String, Object?> call = <String, Object?>{
    'weekStart': '2026-03-30',
    'madeAt': '2026-03-30T07:15:00.000Z',
    'items': <Object?>[
      <String, Object?>{'id': 'vice-1', 'lo': 2, 'mid': 4, 'hi': 7},
      <String, Object?>{'id': sessionsItem, 'lo': 1, 'mid': 2.5, 'hi': 3},
    ],
  };
  String callsText(List<Object?> list) =>
      jsonEncode(<String, Object?>{'v': 1, 'calls': list});
  for (final (String name, String text) in <(String, String)>[
    ('as written', callsText(<Object?>[call])),
    (
      'a week that is not a Monday, and one that rolls',
      callsText(<Object?>[
        <String, Object?>{...call, 'weekStart': '2026-03-31'},
        <String, Object?>{...call, 'weekStart': '2026-02-30'},
      ]),
    ),
    (
      'two calls for one week: the last kept',
      callsText(<Object?>[
        call,
        <String, Object?>{
          ...call,
          'items': <Object?>[
            <String, Object?>{'id': 'vice-1', 'lo': 0, 'mid': 1, 'hi': 1},
          ],
        },
      ]),
    ),
    (
      'out of order weeks are sorted',
      callsText(<Object?>[
        <String, Object?>{...call, 'weekStart': '2026-11-02'},
        call,
      ]),
    ),
    (
      'items out of order, negative, not finite, duplicate or untyped',
      callsText(<Object?>[
        <String, Object?>{
          ...call,
          'items': <Object?>[
            <String, Object?>{'id': 'a', 'lo': 3, 'mid': 2, 'hi': 4},
            <String, Object?>{'id': 'b', 'lo': -1, 'mid': 2, 'hi': 4},
            <String, Object?>{'id': 'c', 'lo': '1', 'mid': 2, 'hi': 4},
            <String, Object?>{'id': '', 'lo': 1, 'mid': 2, 'hi': 4},
            <String, Object?>{'id': 'd', 'lo': 1, 'mid': 1, 'hi': 1},
            <String, Object?>{'id': 'd', 'lo': 0, 'mid': 5, 'hi': 9},
            42,
          ],
        },
      ]),
    ),
    (
      'madeAt with an offset and without a zone',
      callsText(<Object?>[
        <String, Object?>{...call, 'madeAt': '2026-03-30T09:15:00+02:00'},
        <String, Object?>{
          ...call,
          'weekStart': '2026-04-06',
          'madeAt': '2026-04-06T08:00:00',
        },
      ]),
    ),
    (
      'a call with no items list',
      callsText(<Object?>[
        <String, Object?>{'weekStart': '2026-03-30', 'madeAt': call['madeAt']},
      ]),
    ),
    ('calls not a list', '{"v":1,"calls":{}}'),
    (
      'no version',
      jsonEncode(<String, Object?>{
        'calls': <Object?>[call],
      }),
    ),
    ('not JSON', '{"v":1,'),
  ]) {
    await add(
      callsFile,
      name,
      _utf8(text),
      (SealedFiles f) async => calls(readCalls(await f.read(callsFile))),
    );
  }
  await add(
    callsFile,
    'not UTF-8',
    Uint8List.fromList(<int>[0x7b, 0xff, 0xfe, 0x7d]),
    (SealedFiles f) async => calls(readCalls(await f.read(callsFile))),
  );

  final int written = DateTime(2026, 11, 2, 9, 30).millisecondsSinceEpoch;
  final Map<String, Object?> letter = <String, Object?>{
    'id': '0123456789abcdef',
    'writtenAt': written,
    'from': DateTime(2026, 10, 26).millisecondsSinceEpoch,
    'to': DateTime(2026, 11, 2).millisecondsSinceEpoch,
    'shortened': false,
    'counts': <String, Object?>{
      'entries': 12,
      'entryNotes': 3,
      'dayNotes': 2,
      'followUps': 1,
      'leftOut': 0,
    },
    'sections': <Object?>[
      <String, Object?>{'heading': 'The week', 'body': 'Quieter. 🌙'},
    ],
    'toTest': <Object?>[
      <String, Object?>{'title': 'An earlier night', 'why': 'Late evenings.'},
    ],
    'withheld': 1,
  };
  String lettersText(List<Object?> list, {Object? v = 1}) =>
      jsonEncode(<String, Object?>{'v': ?v, 'letters': list});
  for (final (String name, String text) in <(String, String)>[
    ('as written', lettersText(<Object?>[letter])),
    ('version 2', lettersText(<Object?>[letter], v: 2)),
    ('no version', lettersText(<Object?>[letter], v: null)),
    for (final String k in <String>[
      'id',
      'writtenAt',
      'from',
      'to',
      'shortened',
      'sections',
      'toTest',
      'withheld',
      'counts',
    ]) ...<(String, String)>[
      (
        '$k missing',
        lettersText(<Object?>[
          <String, Object?>{...letter}..remove(k),
        ]),
      ),
      (
        '$k wrong type',
        lettersText(<Object?>[
          <String, Object?>{...letter, k: _wrongType(letter[k])},
        ]),
      ),
    ],
    (
      'writtenAt as a float',
      lettersText(<Object?>[
        <String, Object?>{...letter, 'writtenAt': written.toDouble()},
      ]),
    ),
    (
      'a count negative',
      lettersText(<Object?>[
        <String, Object?>{
          ...letter,
          'counts': <String, Object?>{
            ...letter['counts']! as Map<String, Object?>,
            'leftOut': -1,
          },
        },
      ]),
    ),
    (
      'sections and tests with bad elements',
      lettersText(<Object?>[
        <String, Object?>{
          ...letter,
          'sections': <Object?>[
            <String, Object?>{'heading': 'Kept', 'body': 'Yes.'},
            <String, Object?>{'heading': 'No body'},
            <String, Object?>{'heading': 1, 'body': 'x'},
            42,
          ],
          'toTest': <Object?>[
            <String, Object?>{'title': 'Kept', 'why': 'Yes.', 'extra': 1},
            <String, Object?>{'title': 'No why'},
          ],
        },
      ]),
    ),
    (
      'one good letter beside a bad one',
      lettersText(<Object?>[letter, 42, <String, Object?>{}]),
    ),
    ('letters not a list', '{"v":1,"letters":{}}'),
    ('not JSON', '{"v":1,'),
  ]) {
    await add(LetterFile.name, name, _utf8(text), letters);
  }
  await add(LetterFile.name, 'absent', null, letters);

  return _set(
    'the chapter-names, call-it and letters device files as payload text, '
    'and what each store\'s own load reads from it: SealedChapterNames.load, '
    'readCalls (SealedCallStore.load) and LetterFile.load. Chapter names '
    'by yyyy-MM-dd; a call\'s madeAt local and UTC; a letter as its toJson. '
    'A file that will not open reads as nothing',
    cases,
  );
}

bool _isUtf8(List<int> bytes) {
  try {
    utf8.decode(bytes);
    return true;
  } on FormatException {
    return false;
  }
}

// A synthetic journal: habits and entries at local wall-clock times.
typedef _Entry = ({
  String habit,
  DateTime at,
  int quantity,
  double? amount,
  List<String> triggers,
  bool caughtUp,
});

_Entry _e(
  String habit,
  DateTime at, {
  int quantity = 1,
  double? amount,
  List<String> triggers = const <String>[],
  bool caughtUp = false,
}) => (
  habit: habit,
  at: at,
  quantity: quantity,
  amount: amount,
  triggers: triggers,
  caughtUp: caughtUp,
);

typedef _Habit = ({String id, DateTime createdAt, bool archived});

_Habit _h(String id, DateTime createdAt, {bool archived = false}) =>
    (id: id, createdAt: createdAt, archived: archived);

typedef _Journal = ({
  String name,
  String pins,
  DateTime today,
  List<_Habit> habits,
  List<_Entry> entries,
});

// Today is a Friday in February, and 90 days back is in November, so no
// range crosses a daylight-saving change.
final DateTime _today = DateTime(2026, 2, 20);

DateTime _d(int daysBack, int hour, [int minute = 0]) {
  final DateTime day = addDays(_today, -daysBack);
  return DateTime(day.year, day.month, day.day, hour, minute);
}

List<_Journal> _journals() {
  final DateTime longAgo = DateTime(2025, 9, 1);
  return <_Journal>[
    (
      name: 'empty',
      pins: 'one habit, no entries',
      today: _today,
      habits: <_Habit>[_h('vice-a', longAgo)],
      entries: <_Entry>[],
    ),
    (
      name: 'steady evenings',
      pins:
          'two a night at 20:00 for 60 days, three on Saturdays, and one at '
          '01:30 every fifth night, which counts on the evening before',
      today: _today,
      habits: <_Habit>[_h('vice-a', longAgo)],
      entries: <_Entry>[
        for (int back = 0; back < 60; back++) ...<_Entry>[
          _e(
            'vice-a',
            _d(back, 20),
            quantity: addDays(_today, -back).weekday == DateTime.saturday
                ? 3
                : 2,
            triggers: back.isEven ? const <String>['social/friends'] : const [],
          ),
          if (back % 5 == 0 && back > 0) _e('vice-a', _d(back, 1, 30)),
        ],
      ],
    ),
    (
      name: 'ties and edges',
      pins:
          'peaks and busiest hours that tie (the earliest wins), entries at '
          '04:59 and 05:00, a zero quantity, an amount that is the measure '
          'and one a later quantity overrides, a caught-up entry, and an '
          'entry today at 23:59',
      today: _today,
      habits: <_Habit>[_h('vice-a', longAgo), _h('vice-b', longAgo)],
      entries: <_Entry>[
        _e('vice-a', _d(3, 9), quantity: 2),
        _e('vice-a', _d(5, 21), quantity: 2),
        _e('vice-a', _d(6, 4, 59)),
        _e('vice-a', _d(6, 5)),
        _e('vice-a', _d(8, 12), quantity: 0),
        _e('vice-b', _d(2, 18), quantity: 2, amount: 1.5),
        _e('vice-b', _d(2, 19), quantity: 4, amount: 1.5),
        _e('vice-b', _d(9, 2, 30), caughtUp: true),
        _e('vice-b', _d(9, 22)),
        _e('vice-a', _d(0, 23, 59)),
        _e('vice-a', _d(40, 9), quantity: 2),
        _e('vice-a', _d(89, 10)),
        _e('vice-a', _d(90, 10)),
      ],
    ),
    (
      name: 'many trigger areas',
      pins:
          'six tree areas, own words and entries tagged in several areas: '
          'past four areas the least tagged merge into ~other',
      today: _today,
      habits: <_Habit>[_h('vice-a', longAgo)],
      entries: <_Entry>[
        for (int back = 0; back < 28; back++)
          _e(
            'vice-a',
            _d(back, 18 + back % 4),
            triggers: switch (back % 7) {
              0 => const <String>['social/friends', 'feeling'],
              1 => const <String>['work'],
              2 => const <String>['body', 'place'],
              3 => const <String>['craving'],
              4 => const <String>['a rainy day'],
              5 => const <String>['social/party', 'social/date'],
              _ => const <String>[],
            },
          ),
      ],
    ),
    (
      name: 'created mid-window and archived',
      pins:
          'a habit created during the four weeks before the reviewed week, '
          'an archived habit with entries in that week and one without, a '
          'habit created in the reviewed week (no usual), and one created '
          'then with an entry before it (that week counts)',
      today: _today,
      habits: <_Habit>[
        _h('vice-a', longAgo),
        _h('vice-new', _d(18, 12)),
        _h('vice-old', longAgo, archived: true),
        _h('vice-gone', longAgo, archived: true),
        _h('vice-fresh', _d(9, 12)),
        _h('vice-backdated', _d(9, 12)),
      ],
      entries: <_Entry>[
        for (int back = 0; back < 40; back += 2) _e('vice-a', _d(back, 19)),
        for (int back = 6; back < 18; back++)
          _e('vice-new', _d(back, 8), quantity: 1 + back % 3),
        _e('vice-old', _d(8, 22)),
        _e('vice-gone', _d(30, 22)),
        _e('vice-fresh', _d(8, 20)),
        _e('vice-backdated', _d(8, 20)),
        _e('vice-backdated', _d(20, 20), quantity: 2),
      ],
    ),
  ];
}

Map<String, Object?> _figures(_Journal j) {
  final List<Vice> vices = <Vice>[
    for (final _Habit h in j.habits)
      Vice(
        id: h.id,
        name: h.id,
        unit: Unit.item,
        ownerID: _owner,
        createdAt: Timestamp.fromDate(h.createdAt),
        archived: h.archived,
      ),
  ];
  final List<ViceActivity> all = <ViceActivity>[
    for (final (int i, _Entry e) in j.entries.indexed)
      ViceActivity(
        id: 'entry-$i',
        viceID: e.habit,
        quantity: e.quantity,
        amount: e.amount,
        ownerID: _owner,
        createdAt: Timestamp.fromDate(e.at),
        triggers: e.triggers,
        loggedVia: e.caughtUp ? LoggedVia.caughtUp : null,
      ),
  ];
  Iterable<ViceActivity> of(String id) =>
      all.where((ViceActivity a) => a.viceID == id);

  final List<Map<String, Object?>> ranges = <Map<String, Object?>>[];
  for (final (int days, int step) in <(int, int)>[
    (7, 1),
    (30, 1),
    (30, 7),
    (90, 1),
    (90, 7),
    (365, 7),
  ]) {
    final UsageRange range = usageRange(j.today, days, step);
    ranges.add(<String, Object?>{
      'rangeDays': days,
      'stepDays': step,
      'start': dayKey(range.start),
      'days': range.days,
      'bucketCount': range.bucketCount,
      'hourProfileStart': dayKey(hourProfileStart(range)),
      'habits': <String, Object?>{
        for (final _Habit h in j.habits)
          h.id: () {
            final List<double> totals = bucketTotals(range, of(h.id));
            final UsageStats stats = usageStats(range, totals);
            final int window = effectiveWindow(
              defaultWindow(step),
              totals.length,
            );
            final HourProfile hp = hourProfile(range, of(h.id));
            final WeekdayHours wh = weekdayHours(range, of(h.id));
            final TriggerShares ts = triggerShares(range, of(h.id));
            return <String, Object?>{
              'bucketTotals': totals,
              'window': window,
              'movingAverage': movingAverage(totals, window),
              'total': stats.total,
              'average': stats.average,
              'peakIndex': stats.peakIndex,
              'lastSevenDaysTotal': lastSevenDaysTotal(range, totals),
              'hourProfile': <String, Object?>{
                'hours': hp.hours,
                'total': hp.total,
                'busiestStart': hp.busiestStart,
                'beforeNoonPercent': hp.beforeNoonPercent,
              },
              'weekdayHours': <String, Object?>{
                'cells': wh.cells,
                'days': wh.days,
                'total': wh.total,
                'busiestDay': wh.busiestDay,
              },
              'triggerShares': <String, Object?>{
                'areas': ts.areas,
                'tagged': ts.tagged,
                'shares': ts.shares,
                'overall': ts.overall,
              },
            };
          }(),
      },
    });
  }

  final ReviewWeek week = reviewWeek(j.today);
  final WeeklyReview review = buildWeeklyReview(
    week: week,
    vices: vices,
    activities: all,
  );

  final DailyHabitSeries series = DailyHabitSeries.fromUses(habitUsesFrom(all));
  final DateTime from = addDays(j.today, -13);
  return <String, Object?>{
    'name': j.name,
    'pins': j.pins,
    'today': dayKey(j.today),
    'habits': <Object?>[
      for (final _Habit h in j.habits)
        <String, Object?>{
          'id': h.id,
          'createdAt': _local(h.createdAt),
          'archived': h.archived,
        },
    ],
    'entries': <Object?>[
      for (final _Entry e in j.entries)
        <String, Object?>{
          'habit': e.habit,
          'at': _local(e.at),
          'quantity': e.quantity,
          'amount': ?e.amount,
          if (e.triggers.isNotEmpty) 'triggers': e.triggers,
          if (e.caughtUp) 'caughtUp': true,
        },
    ],
    'measures': <Object?>[for (final ViceActivity a in all) a.measure],
    'lateDays': <Object?>[
      for (final ViceActivity a in all) dayKey(lateDayOf(a.createdAt.toDate())),
    ],
    'countedDays': <Object?>[
      for (final HabitUse u in habitUsesFrom(all)) dayKey(u.day),
    ],
    'ranges': ranges,
    'weeklyReview': <String, Object?>{
      'start': dayKey(week.start),
      'end': dayKey(week.end),
      'habits': <Object?>[
        for (final HabitWeek h in review.habits)
          <String, Object?>{
            'id': h.vice.id,
            'total': h.total,
            'entries': h.entries,
            'weeks': h.weeks,
            'usual': h.usual,
          },
      ],
      'hours': review.hours,
      'busiest3': <Object?>[
        for (final HourCount c in review.busiest(3))
          <String, Object?>{'hour': c.hour, 'entries': c.entries},
      ],
      'triggers': <Object?>[
        for (final TriggerCount t in review.triggers)
          <String, Object?>{'label': t.label, 'entries': t.entries},
      ],
      'tags': <Object?>[
        for (final TagCount t in review.tags)
          <String, Object?>{'path': t.path, 'entries': t.entries},
      ],
      'ownWords': review.ownWords,
      'days': review.days,
    },
    'dailySeries': <String, Object?>{
      for (final _Habit h in j.habits)
        h.id: <String, Object?>{
          'firstUse': switch (series.firstUse(h.id)) {
            final DateTime d => dayKey(d),
            null => null,
          },
          'lastUse': switch (series.lastUse(h.id)) {
            final DateTime d => dayKey(d),
            null => null,
          },
          'from': dayKey(from),
          'total': <double>[
            for (final DateTime d in daysFrom(from, j.today))
              series.total(h.id, d),
          ],
          'lateDayTotal': <double>[
            for (final DateTime d in daysFrom(from, j.today))
              series.lateDayTotal(h.id, d),
          ],
        },
    },
  };
}

// 20. The figure functions over fixed synthetic journals.
Map<String, Object?> figures() => _set(
  'the figure functions the first build keeps, over synthetic journals: '
  'usageRange, bucketTotals, movingAverage at the default window, '
  'usageStats (total, average, peak), lastSevenDaysTotal, hourProfile, '
  'weekdayHours, triggerShares, measureOf, lateDayOf, buildWeeklyReview\'s '
  'week totals and usual (the mean of the four weeks before), and '
  'DailyHabitSeries\' span and day totals for the last 14 days. Spend and '
  'pattern families are not here',
  <Map<String, Object?>>[for (final _Journal j in _journals()) _figures(j)],
);

// 21. The coach state through a frozen rewrite: decodeState, one edit, and
// encodeState, as FirestoreCoachStore.update does.
Map<String, Object?> coachStateRoundTrip() {
  Map<String, Object?> answer(Object? value) => <String, Object?>{
    'at': _atMs,
    ...switch (value) {
      final List<String> c => <String, Object?>{'choices': c},
      _ => <String, Object?>{'text': value},
    },
  };
  final List<String> eight = <String>[for (int i = 1; i <= 8; i++) 'Choice $i'];
  final Map<String, Object?> stored = <String, Object?>{
    'v': 6,
    'rev': 3,
    'runsPlan': true,
    'seesHabits': false,
    'intake': <String, Object?>{
      'answers': <String, Object?>{
        'kit.more': answer(eight),
        'kit.gymKit': answer(<String>['Rope', 'Barbell', 'Rack']),
        'kit.nine': answer(<String>[...eight, 'Choice 9']),
        'goals.main': answer('Run a 5k'),
        'Not-An-Id': answer('dropped'),
      },
      'coachQuestions': <Object?>[],
      'nextCoachQuestion': 1,
    },
    'zzFromALaterBuild': <String, Object?>{'kept': false},
  };

  // As FirestoreCoachStore.update: a state this build may not write is
  // refused; otherwise rev + 1 and this build's version.
  Map<String, Object?> trip(
    String name,
    String pins,
    Map<String, Object?> in_,
  ) {
    Uint8List? rewrite(List<int> bytes) {
      final CoachState read = decodeState(bytes);
      if (!read.writable) return null;
      return encodeState(
        read.copyWith(rev: read.rev + 1, version: coachStateVersion),
      );
    }

    final Uint8List bytes = _utf8(jsonEncode(in_));
    final Uint8List? once = rewrite(bytes);
    final Uint8List? twice = once == null ? null : rewrite(once);
    return <String, Object?>{
      'name': name,
      'pins': pins,
      'inputJson': utf8.decode(bytes),
      'writable': decodeState(bytes).writable,
      if (once == null)
        'refused': 'read_only'
      else ...<String, Object?>{
        'rewrittenJson': utf8.decode(once),
        'rewrittenAgainJson': utf8.decode(twice!),
      },
    };
  }

  return _set(
    'the coach state as a frozen build rewrites it, as '
    'FirestoreCoachStore.update does: decodeState, refused when not '
    'writable, else rev + 1 and v set to this build\'s, encodeState; then '
    'the same again on its own output, which changes only rev',
    <Map<String, Object?>>[
      trip(
        'intake answers through a rewrite',
        'an 8-choice answer under kit.more and an answer under kit.gymKit, '
            'an id the frozen bank does not know, both kept; a 9-choice '
            'answer cut to 8; an id outside intakeIdPattern and an unknown '
            'top-level key dropped',
        stored,
      ),
      trip(
        'a state from an earlier version',
        'v 5 is rewritten as v 6',
        <String, Object?>{...stored, 'v': 5},
      ),
      trip(
        'a state from a later version',
        'v 7 reads but is not writable: the rewrite is refused (read_only)',
        <String, Object?>{...stored, 'v': 7},
      ),
    ],
  );
}

// 22. The money-bearing fields. Every amount is invented: 12.34 is no one's
// spending. Readers go through the same case maker as 18; the figures are
// the weekly totals and what the coach is told of the spend.
Map<String, Object?> moneyFields() {
  final Map<String, Object?> shop = <String, Object?>{
    'v': 1,
    'at': _atMs,
    'total': 12.34,
    'currency': 'GBP',
    'shop': 'Corner shop',
    'note': 'Weekly shop',
    'via': 'receipt',
  };
  final Map<String, Object?> budget = <String, Object?>{
    'amount': 123.45,
    'currency': 'GBP',
  };
  final Map<String, Object?> plan = <String, Object?>{
    ..._planBase(),
    'prices': <Object?>[
      <String, Object?>{'name': 'red lentils', 'price': 1.99},
      <String, Object?>{'name': 'tinned tomatoes', 'price': 0.85},
    ],
    'currency': 'GBP',
  };
  final Map<String, Object?> profile = _profileBase();

  Object? parseProfile(String t) => switch (readTrainingProfile(_map(t)!)) {
    final TrainingProfile p => trainingProfileContent(p),
    null => null,
  };

  List<Object?> prices(int n) => <Object?>[
    for (int i = 0; i < n; i++)
      <String, Object?>{'name': 'item $i', 'price': 1.5},
  ];

  final List<Map<String, Object?>> cases = <Map<String, Object?>>[
    ..._readerCases(
      _Reader(
        'foodSpend',
        'FoodSpend.fromJson on the opened content; parsed is its toJson. '
            'A total is kept to two places and refused outside 0.01 to '
            '10000; the time is an int; a text is trimmed and cut to its '
            'bound, never refused',
        (String t) => FoodSpend.fromJson(jsonDecode(t))?.toJson(),
        shop,
        bounds: <String, int>{'shop': maxShopName, 'note': maxShopNote},
        extra: <(String, String)>[
          for (final num v in <num>[
            0,
            0.004,
            0.005,
            0.01,
            12,
            12.345,
            10000,
            10000.01,
            -12.34,
          ])
            ('total $v', _with(shop, <String, Object?>{'total': v})),
          for (final String c in <String>['gbp', 'GB', 'GBPX', 'EUR'])
            ('currency $c', _with(shop, <String, Object?>{'currency': c})),
          ('via unknown', _with(shop, <String, Object?>{'via': 'scanned'})),
          ('via typed', _with(shop, <String, Object?>{'via': 'typed'})),
        ],
      ),
    ),
    ..._readerCases(
      _Reader(
        'foodBudget',
        'FoodBudget.read on the budget as stored in the training profile; '
            'parsed is its toJson. The amount is kept to two places and '
            'refused outside 1 to 10000',
        (String t) => FoodBudget.read(jsonDecode(t))?.toJson(),
        budget,
        extra: <(String, String)>[
          for (final num v in <num>[0.99, 1, 12, 123.456, 10000, 10000.01])
            ('amount $v', _with(budget, <String, Object?>{'amount': v})),
          for (final String c in <String>['gbp', 'GBPX'])
            ('currency $c', _with(budget, <String, Object?>{'currency': c})),
        ],
      ),
    ),
    ..._readerCases(
      _Reader(
        'mealPlanPrices',
        'MealPlan.fromJson (stored) with prices and a currency; parsed is '
            'its toJson. A price outside 0 to 500, an unknown key in one, '
            'more than 60 of them or a malformed currency refuses the '
            'whole plan',
        (String t) => MealPlan.fromJson(jsonDecode(t))?.toJson(),
        plan,
        extra: <(String, String)>[
          for (final num v in <num>[0, 499.99, 500, 500.01, -0.01])
            (
              'price $v',
              _with(plan, <String, Object?>{
                'prices': <Object?>[
                  <String, Object?>{'name': 'oats', 'price': v},
                ],
              }),
            ),
          (
            'sixty prices',
            _with(plan, <String, Object?>{'prices': prices(60)}),
          ),
          (
            'sixty-one prices',
            _with(plan, <String, Object?>{'prices': prices(61)}),
          ),
          (
            'a price with an unknown key',
            _with(plan, <String, Object?>{
              'prices': <Object?>[
                <String, Object?>{'name': 'oats', 'price': 1, 'unit': 'kg'},
              ],
            }),
          ),
          for (final Object? c in <Object?>['gbp', 'GB', 7])
            ('currency $c', _with(plan, <String, Object?>{'currency': c})),
        ],
      ),
    ),
  ];

  // Buying level and the budget as the training profile holds them. The
  // new app drops both from its screens; the reader must still carry them.
  void profileCase(String name, Map<String, Object?> changes) {
    final String text = _with(profile, changes);
    cases.add(<String, Object?>{
      'name': 'trainingProfileMoney: $name',
      'reader': 'trainingProfileMoney',
      'inputJson': text,
      'parsed': parseProfile(text),
    });
  }

  profileCase('buying and a budget', <String, Object?>{
    'buying': 'few',
    'foodBudget': budget,
  });
  for (final String level in <String>['kitchen', 'few', 'free']) {
    profileCase('buying $level', <String, Object?>{'buying': level});
  }
  profileCase('buying unknown', <String, Object?>{'buying': 'lots'});
  profileCase('buying wrong type', <String, Object?>{'buying': 3});
  profileCase('a budget alone', <String, Object?>{'foodBudget': budget});
  profileCase('a budget out of bounds', <String, Object?>{
    'foodBudget': <String, Object?>{'amount': 0.5, 'currency': 'GBP'},
  });
  profileCase('a budget of the wrong type', <String, Object?>{
    'foodBudget': 'a lot',
  });

  return _set(
    'the money-bearing fields, all amounts invented: foodSpend (a shop), '
    'the weekly food budget, the meal plan\'s prices and currency, and the '
    'buying level and budget as the training profile carries them; then '
    'the spend figures (weekly totals, shops in another currency, what the '
    'coach is told)',
    <Map<String, Object?>>[...cases, ..._spendFigures()],
  );
}

List<Map<String, Object?>> _spendFigures() {
  int at(int m, int d, [int h = 12, int min = 0]) =>
      DateTime(2026, m, d, h, min).toUtc().millisecondsSinceEpoch;
  final DateTime today = DateTime(2026, 11, 18, 9);
  LoggedFoodSpend shop(String id, int ms, double total, String currency) =>
      LoggedFoodSpend(
        FoodSpend.fromJson(<String, Object?>{
          'at': ms,
          'total': total,
          'currency': currency,
        })!,
        id: id,
        createdAt: DateTime.fromMillisecondsSinceEpoch(ms),
      );
  final List<LoggedFoodSpend> all = <LoggedFoodSpend>[
    shop('shop-1', at(11, 17, 18, 30), 12.34, 'GBP'),
    shop('shop-2', at(11, 14), 45.6, 'GBP'),
    shop('shop-3', at(11, 15, 23, 59), 0.1, 'GBP'),
    shop('shop-4', at(11, 16, 0, 0), 0.2, 'GBP'),
    shop('shop-5', at(11, 2), 7.89, 'GBP'),
    shop('shop-6', at(11, 10), 23.45, 'EUR'),
    shop('shop-7', at(10, 20), 6.5, 'GBP'),
    shop('shop-8', at(9, 1), 99.99, 'GBP'),
  ];
  final List<LoggedFoodSpend> newest = spendNewestFirst(all);
  Map<String, Object?> figures(String name, List<LoggedFoodSpend> shops) {
    final String currency = spendCurrency(shops, 'GBP');
    return <String, Object?>{
      'name': 'spend figures: $name',
      'reader': 'spendFigures',
      'shops': <Object?>[
        for (final LoggedFoodSpend s in shops)
          <String, Object?>{
            'id': s.id,
            'at': s.at.millisecondsSinceEpoch,
            'total': s.entry.total,
            'currency': s.entry.currency,
          },
      ],
      'today': _local(today),
      'currency': currency,
      'weeks': <Object?>[
        for (final SpendWeek w in spendWeeks(
          shops,
          today: today,
          currency: currency,
        ))
          <String, Object?>{
            'weekStart': dayKey(w.weekStart),
            'total': w.total,
            'shops': w.shops,
          },
      ],
      'otherCurrencyShops': otherCurrencyShops(
        shops,
        today: today,
        currency: currency,
      ),
      'coach': coachSpendJson(shops, today: today, fallbackCurrency: 'GBP'),
      'coachWithBudget': coachSpendJson(
        shops,
        today: today,
        fallbackCurrency: 'GBP',
        budget: 123.45,
      ),
      'newestFirstIds': <Object?>[
        for (final LoggedFoodSpend s in spendNewestFirst(shops)) s.id,
      ],
    };
  }

  return <Map<String, Object?>>[
    figures('eight shops over five weeks, two currencies', all),
    figures('the same, newest first', newest),
    figures('the latest shop in euros', <LoggedFoodSpend>[
      shop('shop-9', at(11, 18, 8), 3.21, 'EUR'),
      ...newest,
    ]),
    figures('no shops', const <LoggedFoodSpend>[]),
  ];
}

final Map<String, Future<Map<String, Object?>> Function()> sets =
    <String, Future<Map<String, Object?>> Function()>{
      '18-reader-tolerance': () async => readerTolerance(),
      '19-device-file-payloads': devicePayloads,
      '20-figures': () async => figures(),
      '21-coach-state-round-trip': () async => coachStateRoundTrip(),
      '22-money-fields': () async => moneyFields(),
    };

void main() {
  test('writes the readers\' and figures\' known-answer vectors', () async {
    expect(
      DateTime(2026, 7, 1).timeZoneName,
      'BST',
      reason: 'Run with TZ=Europe/London',
    );
    for (final MapEntry<String, Future<Map<String, Object?>> Function()> e
        in sets.entries) {
      final File file = File('$_dir/${e.key}.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(await e.value())}\n',
      );
    }
  }, skip: _dir.isEmpty ? 'Set --dart-define=KNOWN_ANSWERS_DIR' : false);
}
