// Writes the known-answer vectors for the words-to-entries path from the real
// Dart code. The Flutter app has no deterministic words parser: Say it sends
// the sentence to Claude (functions/entry_reader.js) and the device checks the
// reply. So these pin what is deterministic on that path: which habits may be
// named and by which number, which days, the request sent, the device's check
// of a reply (checkEntries), and the coach's log_habit name check
// (habitRefusal). Skipped unless a directory is given:
//
//   TZ=Europe/London flutter test test/known_answers_parser_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// The replies stand in for Claude's: written by hand, never recorded. Each is
// kept as the exact JSON text handed to jsonDecode, since 2 and 2.0 differ.
// Every input is recorded beside its output, nothing reads the clock, and
// test/known_answers_reverse_test.dart makes the set again in memory.

import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart' show Timestamp;
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/trigger_tree.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/say_it/entry_reader.dart';
import 'package:tracker/train/coach/actions.dart' show habitRefusal;

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');
const String _generator = 'test/known_answers_parser_test.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _local(DateTime t) =>
    '${dayKey(t)}T${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

DateTime _parseLocal(String s) {
  final List<String> dt = s.split('T');
  final List<int> d = dt[0].split('-').map(int.parse).toList();
  final List<int> t = dt.length > 1
      ? dt[1].split(':').map(int.parse).toList()
      : <int>[0, 0, 0];
  return DateTime(d[0], d[1], d[2], t[0], t[1], t.length > 2 ? t[2] : 0);
}

// A habit as recorded: everything entryHabits and entryRequest read.
class _H {
  const _H(
    this.id,
    this.name, {
    this.unit = Unit.item,
    this.label,
    this.one,
    this.createdMs = 0,
    this.archived = false,
    this.locked = false,
  });

  final String id;
  final String name;
  final Unit unit;
  final String? label;
  final String? one;
  final int createdMs;
  final bool archived;
  final bool locked;

  Vice get vice => Vice(
    id: id,
    name: name,
    unit: unit,
    ownerID: 'owner',
    createdAt: Timestamp.fromMillisecondsSinceEpoch(createdMs),
    archived: archived,
    locked: locked,
    unitLabel: label,
    unitSingular: one,
  );

  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'unit': unit.name,
    'unitLabel': label,
    'unitSingular': one,
    'createdAtMs': createdMs,
    'archived': archived,
    'locked': locked,
  };
}

const List<_H> _usual = <_H>[
  _H('coffee', 'Coffee', label: 'cups', one: 'cup', createdMs: 1000),
  _H('beer', 'Beer', label: 'pints', one: 'pint', createdMs: 2000),
  _H('cigs', 'Cigarettes', label: 'cigs', one: 'cig', createdMs: 3000),
  _H('wine', 'Wine', label: 'glasses', one: 'glass', createdMs: 4000),
  _H('vape', 'Vape', unit: Unit.puff, createdMs: 5000),
  _H('gaming', 'Gaming', unit: Unit.hour, createdMs: 6000),
];

Map<String, Object?> _habitCase(String name, List<_H> hs) {
  final List<({int id, Vice vice})> got = entryHabits(hs.map((_H h) => h.vice));
  return <String, Object?>{
    'name': name,
    'habits': hs.map((_H h) => h.toJson()).toList(),
    'numbered': <Object?>[
      for (final ({int id, Vice vice}) g in got)
        <String, Object?>{'id': g.id, 'habit': g.vice.id},
    ],
  };
}

List<Map<String, Object?>> _habitCases() => <Map<String, Object?>>[
  _habitCase('the usual six, in creation order', _usual),
  _habitCase('given out of order, numbered by creation time', <_H>[
    _usual[3],
    _usual[0],
    _usual[5],
    _usual[1],
  ]),
  _habitCase('archived, locked and blank names are left out', <_H>[
    _usual[0],
    const _H('old', 'Old habit', createdMs: 1500, archived: true),
    const _H('sealed', 'Sealed', createdMs: 1600, locked: true),
    const _H('blank', '   ', createdMs: 1700),
    const _H('empty', '', createdMs: 1800),
    _usual[1],
  ]),
  _habitCase('same creation time: ordered by id', <_H>[
    const _H('b', 'Tea', createdMs: 500),
    const _H('a', 'Tea', createdMs: 500),
    const _H('c', 'Snus', createdMs: 400),
  ]),
  _habitCase('more than 50: the 50 oldest', <_H>[
    for (int i = 52; i >= 1; i--)
      _H('h${_two(i)}', 'Habit $i', createdMs: i * 10),
  ]),
  _habitCase('none', const <_H>[]),
];

Map<String, Object?> _daysCase(
  String name,
  EntryMode mode,
  String now, [
  List<String> picked = const <String>[],
]) => <String, Object?>{
  'name': name,
  'mode': mode.name,
  'now': now,
  'picked': picked,
  'days': entryDays(
    mode,
    _parseLocal(now),
    days: picked.map(_parseLocal).toList(),
  ).map(_local).toList(),
};

List<Map<String, Object?>> _dayCases() => <Map<String, Object?>>[
  _daysCase('now: yesterday and today', EntryMode.now, '2026-11-16T21:30:00'),
  _daysCase('now: just after midnight', EntryMode.now, '2026-11-17T00:05:00'),
  _daysCase(
    'now: across a month and year',
    EntryMode.now,
    '2027-01-01T08:00:00',
  ),
  _daysCase('now: the spring change day', EntryMode.now, '2026-03-29T12:00:00'),
  _daysCase(
    'now: the day after the spring change',
    EntryMode.now,
    '2026-03-30T09:00:00',
  ),
  _daysCase(
    'now: the day after the autumn change',
    EntryMode.now,
    '2026-10-26T09:00:00',
  ),
  _daysCase(
    'days: picked days sorted, duplicates and times folded',
    EntryMode.days,
    '2026-11-16T21:30:00',
    <String>[
      '2026-11-14T00:00:00',
      '2026-11-12T00:00:00',
      '2026-11-14T18:20:00',
      '2026-11-16T00:00:00',
    ],
  ),
  _daysCase(
    'days: future days dropped',
    EntryMode.days,
    '2026-11-16T21:30:00',
    <String>[
      '2026-11-17T00:00:00',
      '2026-11-15T00:00:00',
      '2026-12-01T00:00:00',
    ],
  ),
  _daysCase('days: none picked', EntryMode.days, '2026-11-16T21:30:00'),
  _daysCase(
    'days: across the autumn change',
    EntryMode.days,
    '2026-10-27T10:00:00',
    <String>[
      '2026-10-24T00:00:00',
      '2026-10-25T00:00:00',
      '2026-10-26T00:00:00',
    ],
  ),
];

Map<String, Object?> _requestCase(
  String name,
  EntryMode mode,
  String text,
  String now,
  List<_H> hs, [
  List<String> picked = const <String>[],
]) {
  final DateTime at = _parseLocal(now);
  return <String, Object?>{
    'name': name,
    'mode': mode.name,
    'text': text,
    'now': now,
    'picked': picked,
    'habits': hs.map((_H h) => h.toJson()).toList(),
    'request': entryRequest(
      mode,
      text,
      now: at,
      days: entryDays(mode, at, days: picked.map(_parseLocal).toList()),
      habits: entryHabits(hs.map((_H h) => h.vice)),
    ),
  };
}

List<Map<String, Object?>> _requestCases() => <Map<String, Object?>>[
  _requestCase(
    'now, the usual habits',
    EntryMode.now,
    '2 coffees, 3 cigs',
    '2026-11-16T09:41:27',
    _usual,
  ),
  _requestCase(
    'days, picked out of order',
    EntryMode.days,
    'Friday a few pints, Saturday nothing, Sunday a couple of glasses',
    '2026-11-16T21:30:00',
    _usual,
    <String>[
      '2026-11-15T00:00:00',
      '2026-11-13T00:00:00',
      '2026-11-14T00:00:00',
    ],
  ),
  _requestCase(
    'long names and unit words are cut, unit words default from the unit',
    EntryMode.now,
    'one',
    '2026-11-16T09:00:00',
    <_H>[
      _H('long', 'N' * 70, label: 'u' * 50, one: 's' * 45),
      const _H('plain', 'Snacks', createdMs: 1),
      const _H('mins', 'Scrolling', unit: Unit.minute, createdMs: 2),
      const _H('drinks', 'Spirits', unit: Unit.drink, createdMs: 3),
      const _H('times', 'Nail biting', unit: Unit.time, createdMs: 4),
      const _H('labelOnly', 'Gum', label: 'pieces', createdMs: 5),
    ],
  ),
];

// Leaves the replies below quote; the generator checks each is a real leaf.
const List<String> _leaves = <String>[
  'place/bar',
  'social/friends',
  'social/alone',
  'social/partner',
  'feeling/stressed',
];

Map<String, Object?> _checkCase(
  String name, {
  required EntryMode mode,
  required String text,
  required String now,
  required String reply,
  List<String> picked = const <String>[],
  List<_H> hs = _usual,
}) {
  final DateTime at = _parseLocal(now);
  final List<DateTime> days = mode == EntryMode.now
      ? entryDays(mode, at)
      : picked.map(_parseLocal).toList();
  final List<({int id, Vice vice})> habits = entryHabits(
    hs.map((_H h) => h.vice),
  );
  final Map<String, int> number = <String, int>{
    for (final ({int id, Vice vice}) h in habits) h.vice.id: h.id,
  };
  final ReadEntries got = checkEntries(
    jsonDecode(reply),
    mode: mode,
    text: text,
    now: at,
    days: days,
    habits: habits,
  );
  return <String, Object?>{
    'name': name,
    'mode': mode.name,
    'text': text,
    'now': now,
    'days': days.map(dayKey).toList(),
    'habits': <Object?>[
      for (final ({int id, Vice vice}) h in habits)
        <String, Object?>{'id': h.id, 'name': h.vice.name},
    ],
    'replyJson': reply,
    'kept': <Object?>[
      for (final DraftEntry e in got.entries)
        <String, Object?>{
          'habit': number[e.vice.id],
          'amount': e.amount,
          'amountIsInt': e.amount is int,
          'at': _local(e.at),
          'atMs': e.at.toUtc().millisecondsSinceEpoch,
          'note': e.note,
          'triggers': e.triggers,
        },
    ],
    'dropped': got.dropped,
  };
}

String _entry(
  Object? habit,
  Object? amount,
  String date,
  String time, {
  String note = '',
  String tags = '[]',
}) =>
    '{"habit": $habit, "amount": $amount, "date": "$date", "time": "$time", '
    '"note": ${jsonEncode(note)}, "tags": $tags}';

String _reply(List<String> entries, [Object dropped = 0]) =>
    '{"entries": [${entries.join(', ')}], "dropped": $dropped}';

// The shared fixture's cases, the same replies the server's and the device's
// tests check, made into vectors.
List<Map<String, Object?>> _sharedCases() {
  final Map<String, Object?> fixture =
      jsonDecode(File('functions/entry_reader_fixture.json').readAsStringSync())
          as Map<String, Object?>;
  return <Map<String, Object?>>[
    for (final Object? c in fixture['cases']! as List<Object?>)
      () {
        final Map<String, Object?> k = c! as Map<String, Object?>;
        final Map<String, Object?> input = k['input']! as Map<String, Object?>;
        final List<_H> hs = <_H>[
          for (final Map<String, Object?> h
              in (input['habits']! as List<Object?>)
                  .cast<Map<String, Object?>>())
            _H(
              'v${h['id']}',
              h['name']! as String,
              label: h['unit'] as String?,
              one: h['unit_one'] as String?,
              createdMs: h['id']! as int,
            ),
        ];
        final List<String> dates = <String>[
          for (final Object? d in input['dates']! as List<Object?>)
            '${(d! as Map<String, Object?>)['date']}T00:00:00',
        ];
        return _checkCase(
          'shared fixture: ${k['name']}',
          mode: input['mode'] == 'now' ? EntryMode.now : EntryMode.days,
          text: input['text']! as String,
          now: '${input['now']}:00',
          reply: jsonEncode(k['reply']),
          picked: dates,
          hs: hs,
        );
      }(),
  ];
}

const String _now = '2026-11-16T21:30:45';
const String _today = '2026-11-16';
const String _yesterday = '2026-11-15';

List<Map<String, Object?>> _checkCases() => <Map<String, Object?>>[
  ..._sharedCases(),
  _checkCase(
    'several items in one line',
    mode: EntryMode.now,
    text: '2 coffees, 3 cigs and half a pint',
    now: _now,
    reply: _reply(<String>[
      _entry(1, 2, _today, '21:30'),
      _entry(3, 3, _today, '21:30'),
      _entry(2, 0.5, _today, '21:30'),
    ]),
  ),
  _checkCase(
    'a couple of, earlier, last night',
    mode: EntryMode.now,
    text: 'had a couple of flat whites earlier and a bottle of wine last night',
    now: _now,
    reply: _reply(<String>[
      _entry(1, 2, _today, '15:00', note: 'a couple of flat whites earlier'),
      _entry(4, 4, _yesterday, '21:00', note: 'a bottle of wine last night'),
    ]),
  ),
  _checkCase(
    'amounts: integral doubles become ints, halves and the bound kept',
    mode: EntryMode.now,
    text: 'x',
    now: _now,
    reply: _reply(<String>[
      _entry(1, '2.0', _today, '09:00'),
      _entry(1, '1e2', _today, '09:00'),
      _entry(1, '0.5', _today, '09:00'),
      _entry(1, '1.25', _today, '09:00'),
      _entry(1, 1000, _today, '09:00'),
      _entry(1, '1000.0', _today, '09:00'),
      _entry(1, '0.001', _today, '09:00'),
    ]),
  ),
  _checkCase(
    'amounts refused: zero, negative, past 1000, text, bool, null',
    mode: EntryMode.now,
    text: 'x',
    now: _now,
    reply: _reply(<String>[
      _entry(1, 0, _today, '09:00'),
      _entry(1, '0.0', _today, '09:00'),
      _entry(1, -1, _today, '09:00'),
      _entry(1, '1000.01', _today, '09:00'),
      _entry(1, 1001, _today, '09:00'),
      _entry(1, '"2"', _today, '09:00'),
      _entry(1, 'true', _today, '09:00'),
      _entry(1, 'null', _today, '09:00'),
    ]),
  ),
  _checkCase(
    'habit numbers: only an int that was sent',
    mode: EntryMode.now,
    text: 'x',
    now: _now,
    reply: _reply(<String>[
      _entry(6, 1, _today, '09:00'),
      _entry(7, 1, _today, '09:00'),
      _entry(0, 1, _today, '09:00'),
      _entry('1.0', 1, _today, '09:00'),
      _entry('"1"', 1, _today, '09:00'),
      _entry('"Coffee"', 1, _today, '09:00'),
      _entry('null', 1, _today, '09:00'),
    ]),
  ),
  _checkCase(
    'times: this minute kept, the next refused, malformed refused',
    mode: EntryMode.now,
    text: 'x',
    now: _now,
    reply: _reply(<String>[
      _entry(1, 1, _today, '21:30'),
      _entry(1, 1, _today, '21:31'),
      _entry(1, 1, _yesterday, '23:59'),
      _entry(1, 1, _yesterday, '00:00'),
      _entry(1, 1, _today, '24:00'),
      _entry(1, 1, _today, '9:05'),
      _entry(1, 1, _today, '09:5'),
      _entry(1, 1, _today, '09:05:00'),
      _entry(1, 1, _today, ' 09:05'),
      _entry(1, 1, _today, '09:60'),
    ]),
  ),
  _checkCase(
    'dates: only the ones sent, in the sent form',
    mode: EntryMode.now,
    text: 'x',
    now: _now,
    reply: _reply(<String>[
      _entry(1, 1, '2026-11-14', '09:00'),
      _entry(1, 1, '2026-11-17', '09:00'),
      _entry(1, 1, '2026-11-6', '09:00'),
      _entry(1, 1, '16/11/2026', '09:00'),
      '{"habit": 1, "amount": 1, "time": "09:00", "note": "", "tags": []}',
    ]),
  ),
  _checkCase(
    'the spring change: 01:30 does not exist that night',
    mode: EntryMode.now,
    text: 'a pint at half one',
    now: '2026-03-29T12:00:00',
    reply: _reply(<String>[
      _entry(2, 1, '2026-03-29', '01:30'),
      _entry(2, 1, '2026-03-29', '00:59'),
      _entry(2, 1, '2026-03-29', '02:00'),
    ]),
  ),
  _checkCase(
    'the autumn change: 01:30 happens twice that night',
    mode: EntryMode.now,
    text: 'a pint at half one',
    now: '2026-10-25T12:00:00',
    reply: _reply(<String>[
      _entry(2, 1, '2026-10-25', '00:30'),
      _entry(2, 1, '2026-10-25', '01:30'),
      _entry(2, 1, '2026-10-25', '02:30'),
    ]),
  ),
  _checkCase(
    'notes: exact runs only, one line, empty means none',
    mode: EntryMode.now,
    text: 'Two pints with Sam, then a coffee',
    now: _now,
    reply: _reply(<String>[
      _entry(2, 2, _today, '20:00', note: 'Two pints with Sam'),
      _entry(2, 2, _today, '20:00', note: 'two pints with Sam'),
      _entry(2, 2, _today, '20:00', note: '   '),
      _entry(2, 2, _today, '20:00', note: 'with Sam\n'),
      _entry(1, 1, _today, '20:00'),
      '{"habit": 1, "amount": 1, "date": "$_today", "time": "20:00", '
          '"tags": []}',
      '{"habit": 1, "amount": 1, "date": "$_today", "time": "20:00", '
          '"note": null, "tags": []}',
    ]),
  ),
  _checkCase(
    'tags: leaves quoted from the words, duplicates and the fifth left out',
    mode: EntryMode.now,
    text: 'beers at the pub with friends and my partner, alone after, stressed',
    now: _now,
    reply: _reply(<String>[
      _entry(
        2,
        3,
        _today,
        '20:00',
        tags:
            '[{"path": "place/bar", "quote": "the pub"}, '
            '{"path": "place/bar", "quote": "the pub"}, '
            '{"path": "social", "quote": "friends"}, '
            '{"path": "social/friends", "quote": "with friends"}, '
            '{"path": "social/partner", "quote": "Partner"}, '
            '{"path": "social/partner", "quote": "my partner"}, '
            '{"path": "social/alone", "quote": " "}, '
            '{"path": "social/alone", "quote": "alone after"}, '
            '{"path": "feeling/stressed", "quote": "stressed"}, '
            '"place/bar", '
            '{"path": 3, "quote": "x"}]',
      ),
      _entry(2, 1, _today, '20:00', tags: '"place/bar"'),
      '{"habit": 2, "amount": 1, "date": "$_today", "time": "20:00", '
          '"note": ""}',
    ]),
  ),
  _checkCase(
    'now mode: ten kept, the rest dropped',
    mode: EntryMode.now,
    text: 'a coffee every hour',
    now: _now,
    reply: _reply(<String>[
      for (int h = 8; h < 20; h++) _entry(1, 1, _today, '${_two(h)}:00'),
    ]),
  ),
  _checkCase(
    'days mode: forty kept, the rest dropped, a bad one not counted against the cap',
    mode: EntryMode.days,
    text: 'catching up',
    now: _now,
    picked: <String>['2026-11-14T00:00:00', '2026-11-15T00:00:00'],
    reply: _reply(<String>[
      _entry(9, 1, '2026-11-14', '09:00'),
      for (int i = 0; i < 42; i++)
        _entry(1 + i % 6, 1, '2026-11-1${4 + i % 2}', '${_two(8 + i % 12)}:00'),
    ]),
  ),
  _checkCase(
    'the server\'s dropped count is added to',
    mode: EntryMode.now,
    text: 'x',
    now: _now,
    reply: _reply(<String>[_entry(1, 1, _today, '09:00'), '3'], 2),
  ),
  for (final (String name, String reply) in <(String, String)>[
    ('a negative dropped count reads as 0', '{"entries": [], "dropped": -4}'),
    ('a text dropped count reads as 0', '{"entries": [], "dropped": "2"}'),
    (
      'a fractional dropped count reads as 0',
      '{"entries": [], "dropped": 1.5}',
    ),
    ('no dropped count', '{"entries": []}'),
    ('entries not a list', '{"entries": {"0": 1}, "dropped": 1}'),
    ('no entries', '{"dropped": 5}'),
    ('a list, not an object', '[]'),
    ('null', 'null'),
  ])
    _checkCase(
      'reply shape: $name',
      mode: EntryMode.now,
      text: 'undo',
      now: _now,
      reply: reply,
    ),
];

List<Map<String, Object?>> _refusalCases() => <Map<String, Object?>>[
  for (final (String habit, List<String>? shared) in <(String, List<String>?)>[
    ('Coffee', <String>['Coffee', 'Beer']),
    ('coffee', <String>['Coffee', 'Beer']),
    ('COFFEE', <String>['Coffee']),
    (' Coffee', <String>['Coffee']),
    ('Coffees', <String>['Coffee']),
    ('Gum', <String>['Coffee', 'Beer']),
    ('Tea', <String>['Tea', 'tea']),
    ('Tea', <String>['Tea', 'Tea', 'Beer']),
    ('Coffee', <String>[]),
    ('Coffee', null),
    ('', <String>['']),
    ('Café', <String>['CAFÉ']),
    ('Straße', <String>['STRASSE']),
  ])
    <String, Object?>{
      'habit': habit,
      'shared': shared,
      'refusal': habitRefusal(habit, shared),
    },
];

Map<String, Object?> wordsToEntries() {
  final Set<String> real = triggerPaths().toSet();
  for (final String l in _leaves) {
    if (!real.contains(l)) throw StateError('not a leaf: $l');
  }
  return <String, Object?>{
    'generator': _generator,
    'zone':
        'Europe/London; local times yyyy-MM-ddTHH:mm:ss, instants UTC epoch '
        'milliseconds',
    'pins':
        'The deterministic half of words to entries in the Flutter app (no '
        'Dart words parser exists): entryHabits, entryDays, entryRequest, '
        'checkEntries over hand-written replies, habitRefusal, and the limits',
    'limits': <String, Object?>{
      'maxHabits': EntryLimits.maxHabits,
      'maxName': EntryLimits.maxName,
      'maxUnit': EntryLimits.maxUnit,
      'maxAmount': EntryLimits.maxAmount,
      'maxTags': EntryLimits.maxTags,
      'maxTextNow': EntryLimits.maxText(EntryMode.now),
      'maxTextDays': EntryLimits.maxText(EntryMode.days),
      'maxEntriesNow': EntryLimits.maxEntries(EntryMode.now),
      'maxEntriesDays': EntryLimits.maxEntries(EntryMode.days),
      'maxDays': EntryLimits.maxDays,
      'catchUpReach': EntryLimits.catchUpReach,
    },
    'habits': _habitCases(),
    'days': _dayCases(),
    'requests': _requestCases(),
    'cases': _checkCases(),
    'habitRefusals': _refusalCases(),
  };
}

final Map<String, Future<Map<String, Object?>> Function()> sets =
    <String, Future<Map<String, Object?>> Function()>{
      '23-words-to-entries': () async => wordsToEntries(),
    };

void main() {
  test('writes the words-to-entries known-answer vectors', () async {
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
