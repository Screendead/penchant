// Writes the note search's known-answer vectors from the real Dart code:
// foldText over case, diacritics, combining marks, expansions and astral
// text; queryWords; and searchNotes over two made-up journals, each result's
// key, tier, share and highlights. Skipped unless a directory is given:
//
//   TZ=Europe/London flutter test test/known_answers_search_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// Search by meaning is not rebuilt, so no case passes similarities. Every
// input is recorded beside its output as plain JSON, and nothing draws from
// Random or the clock. test/known_answers_reverse_test.dart makes the set
// again in memory and compares it with the committed file.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/notes/note_search.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');
const String _generator = 'test/known_answers_search_test.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _day(DateTime t) => '${t.year}-${_two(t.month)}-${_two(t.day)}';

String _local(DateTime t) => '${_day(t)}T${_two(t.hour)}:${_two(t.minute)}';

// Every note has its own minute, so no two tie on time and the order never
// rests on how the sort treats equal items.
SearchableNote _note(
  String key,
  NoteSource source,
  String text,
  DateTime at, {
  String? viceID,
}) => SearchableNote(
  key: key,
  source: source,
  text: text,
  at: at,
  day: DateTime(at.year, at.month, at.day),
  route: '',
  viceID: viceID,
);

final List<SearchableNote> _work = <SearchableNote>[
  _note(
    'a/e1/note',
    NoteSource.entry,
    'Long day at work. Manager moved the deadline again.',
    DateTime(2026, 1, 20, 19, 5),
    viceID: 'wine',
  ),
  _note(
    'a/e1/answer',
    NoteSource.entryAnswer,
    'The deadline, mostly.',
    DateTime(2026, 1, 20, 19, 6),
    viceID: 'wine',
  ),
  _note(
    'd/d1/note',
    NoteSource.dayNote,
    'Wedding planning all evening. Work can wait.',
    DateTime(2026, 1, 18, 0, 1),
  ),
  _note(
    'a/e2/note',
    NoteSource.entry,
    "Dinner at Sam's. Stayed later than I meant to.",
    DateTime(2026, 1, 17, 21, 10),
    viceID: 'wine',
  ),
  _note(
    'a/e3/note',
    NoteSource.entry,
    'Café with Zoë after the run, felt calm',
    DateTime(2026, 1, 15, 10, 30),
    viceID: 'coffee',
  ),
  _note(
    'd/d2/note',
    NoteSource.dayNote,
    'Slept badly. Two coffees before nine.',
    DateTime(2026, 1, 14, 0, 2),
  ),
  _note(
    'd/d2/answer',
    NoteSource.dayAnswer,
    'I don’t know, the work stuff again',
    DateTime(2026, 1, 14, 0, 3),
  ),
  _note(
    'a/e4/note',
    NoteSource.entry,
    'Straße party. Großartig!',
    DateTime(2026, 1, 12, 23, 40),
    viceID: 'wine',
  ),
  _note(
    'a/e5/note',
    NoteSource.entry,
    'Café again; the manager’s idea',
    DateTime(2026, 1, 11, 8, 15),
    viceID: 'coffee',
  ),
  _note(
    'a/e6/note',
    NoteSource.entry,
    'xab cdef',
    DateTime(2026, 1, 10, 12, 0),
    viceID: 'vape',
  ),
  _note(
    'a/e7/note',
    NoteSource.entry,
    '🍷 wine with work friends 🍷',
    DateTime(2026, 1, 9, 18, 45),
    viceID: 'wine',
  ),
  _note(
    'd/d3/note',
    NoteSource.dayNote,
    'Привет. Đà Nẵng trip, ệ and й stay',
    DateTime(2026, 1, 8, 0, 4),
  ),
  _note(
    'a/e8/answer',
    NoteSource.entryAnswer,
    '',
    DateTime(2026, 1, 7, 20, 0),
    viceID: 'vape',
  ),
  _note(
    'd/d4/note',
    NoteSource.dayNote,
    'İstanbul call ran late; 2 hrs on the phone',
    DateTime(2026, 1, 6, 0, 5),
  ),
  _note(
    'a/e9/note',
    NoteSource.entry,
    '𝒜 astral then work',
    DateTime(2026, 1, 5, 9, 0),
    viceID: 'coffee',
  ),
];

final List<SearchableNote> _small = <SearchableNote>[
  _note(
    'a/s1/note',
    NoteSource.entry,
    'it is what it is',
    DateTime(2026, 1, 3, 9, 0),
    viceID: 'coffee',
  ),
  _note(
    'a/s2/note',
    NoteSource.entry,
    'is it over',
    DateTime(2026, 1, 2, 9, 0),
    viceID: 'coffee',
  ),
  _note(
    'd/s3/note',
    NoteSource.dayNote,
    'Over the moon',
    DateTime(2026, 1, 1, 0, 1),
  ),
];

const List<String> _folds = <String>[
  'Hello World',
  'Café ZOË naïve',
  'Café',
  'Straße',
  'Æsir Œuvre Þorn',
  'İstanbul',
  'don’t ʼtis ‘quoted’',
  'Đà Nẵng ệ й',
  '𝒜 astral 🍷',
  'ΣΊΣΥΦΟΣ',
  'ŁÓDŹ Ørsted',
  '',
];

const List<String> _queries = <String>[
  'work',
  'Work Manager',
  'the',
  'it is what it is',
  'I was at the',
  'café café',
  'Zoë',
  "don't",
  'don’t know',
  'wed',
  'we',
  'Strasse',
  '𝒜',
  '  deadline   again ',
  '18 November',
  '!!!',
];

const List<(String, String)> _searches = <(String, String)>[
  ('work', 'work'),
  ('work-manager', 'work manager'),
  ('phrase', 'deadline again'),
  ('prefix-three-letters', 'wed'),
  ('two-letters-whole-word', 'ca'),
  ('folded-query', 'CAFE'),
  ('accented-query', 'café'),
  ('decomposed-mark', 'cafe'),
  ('diaeresis', 'zoe'),
  ('eszett', 'strasse'),
  ('eszett-prefix', 'gros'),
  ('apostrophe', 'manager’s'),
  ('curly-apostrophe', "don't know"),
  ('phrase-part-share', 'ab cde'),
  ('astral-before-match', 'wine'),
  ('astral-letter', '𝒜'),
  ('cyrillic', 'привет'),
  ('kept-diacritic', 'ệ'),
  ('dotted-capital', 'istanbul'),
  ('number', '2'),
  ('stop-words-dropped', 'the run'),
  ('some-words', 'coffees nine sleep'),
  ('nothing', 'zebra'),
  ('punctuation-only', '...'),
  ('empty', ''),
];

const List<(String, String)> _smallSearches = <(String, String)>[
  ('only-stop-words', 'it is'),
  ('only-stop-words-phrase', 'it is what it is'),
  ('stop-word-and-word', 'is over'),
];

Map<String, Object?> _noteJson(SearchableNote n) => <String, Object?>{
  'key': n.key,
  'source': n.source.name,
  'text': n.text,
  'at': _local(n.at),
  'day': _day(n.day),
  'viceID': n.viceID,
};

Map<String, Object?> _searchCase(
  String journal,
  List<SearchableNote> notes,
  String name,
  String query,
) {
  final List<IndexedNote> index = <IndexedNote>[
    for (final SearchableNote n in notes) IndexedNote(n),
  ];
  return <String, Object?>{
    'part': 'search',
    'name': name,
    'journal': journal,
    'query': query,
    'results': <Map<String, Object?>>[
      for (final NoteMatch m in searchNotes(index, query))
        <String, Object?>{
          'key': m.note.key,
          'tier': m.tier.name,
          'share': m.share,
          'highlights': <List<int>>[
            for (final (int s, int e) in m.highlights) <int>[s, e],
          ],
        },
    ],
  };
}

Map<String, Object?> noteSearch() => <String, Object?>{
  'generator': _generator,
  'pins':
      'The note search: foldText, queryWords, and searchNotes over two '
      'journals without meaning; highlights are UTF-16 code unit spans of '
      'the note text; each case names its part',
  'journals': <String, Object?>{
    'work': <Map<String, Object?>>[for (final n in _work) _noteJson(n)],
    'small': <Map<String, Object?>>[for (final n in _small) _noteJson(n)],
  },
  'stopWords': stopWords.toList()..sort(),
  'cases': <Map<String, Object?>>[
    for (final String t in _folds)
      <String, Object?>{'part': 'fold', 'text': t, 'folded': foldText(t)},
    for (final String q in _queries)
      <String, Object?>{'part': 'terms', 'query': q, 'words': queryWords(q)},
    for (final (String name, String q) in _searches)
      _searchCase('work', _work, name, q),
    for (final (String name, String q) in _smallSearches)
      _searchCase('small', _small, name, q),
  ],
};

final Map<String, Map<String, Object?> Function()> sets =
    <String, Map<String, Object?> Function()>{'32-note-search': noteSearch};

void main() {
  test('writes the note search known-answer vectors', () async {
    for (final MapEntry<String, Map<String, Object?> Function()> s
        in sets.entries) {
      final File file = File('$_dir/${s.key}.json');
      await file.parent.create(recursive: true);
      await file.writeAsString(
        '${const JsonEncoder.withIndent('  ').convert(s.value())}\n',
      );
    }
  }, skip: _dir.isEmpty ? 'Set --dart-define=KNOWN_ANSWERS_DIR' : false);
}
