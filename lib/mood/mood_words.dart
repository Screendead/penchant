import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/mood/mood_vocabulary.dart';
import 'package:tracker/providers/mood_provider.dart';

/// How many of the person's own words the wheel offers as chips.
const int moodShortlistLength = 3;

/// How far back the word chips count the person's own use.
const int moodWordUseDays = 90;

/// How often each word was picked in [logs].
Map<String, int> moodWordUses(Iterable<MoodLog> logs) {
  final Map<String, int> uses = <String, int>{};
  for (final MoodLog log in logs) {
    for (final MoodFeeling f in log.feelings) {
      if (f.word case final String w) uses[w] = (uses[w] ?? 0) + 1;
    }
  }
  return uses;
}

/// The chips under the wheel for [family]: the person's most-used words in
/// it, most first, ties in vocabulary order. A word never picked is not
/// offered; with no history there are none, and "All … words" stands alone.
List<String> moodShortlist(
  String family,
  Map<String, int> uses, {
  int n = moodShortlistLength,
}) {
  final List<MoodWordDef> words = moodWordsOf(family);
  final List<(int, int, String)> used = <(int, int, String)>[
    for (int i = 0; i < words.length; i++)
      if ((uses[words[i].id] ?? 0) > 0) (uses[words[i].id]!, i, words[i].id),
  ]..sort(_byUseThenOrder);
  return <String>[for (final (_, _, String id) in used.take(n)) id];
}

int _byUseThenOrder<T>((int, int, T) a, (int, int, T) b) {
  final int byUse = b.$1.compareTo(a.$1);
  return byUse != 0 ? byUse : a.$2.compareTo(b.$2);
}

/// One row of the word sheet: an everyday word and the finer words under it.
typedef MoodWordRow = ({MoodWordDef word, List<MoodWordDef> finer});

/// The word sheet for [family]: a row per everyday word, the rows ordered by
/// how often the person picked the word or any finer one under it, ties in
/// vocabulary order.
List<MoodWordRow> moodWordRows(String family, Map<String, int> uses) {
  final List<MoodWordDef> words = moodWordsOf(family);
  final List<MoodWordDef> parents = <MoodWordDef>[
    for (final MoodWordDef w in words)
      if (w.parent == null) w,
  ];
  int use(MoodWordDef p) => <int>[
    for (final MoodWordDef w in words)
      if (w.id == p.id || w.parent == p.id) uses[w.id] ?? 0,
  ].fold(0, (int a, int b) => a + b);
  final List<(int, int, MoodWordDef)> ranked = <(int, int, MoodWordDef)>[
    for (int i = 0; i < parents.length; i++) (use(parents[i]), i, parents[i]),
  ]..sort(_byUseThenOrder);
  return <MoodWordRow>[
    for (final (_, _, MoodWordDef p) in ranked)
      (
        word: p,
        finer: <MoodWordDef>[
          for (final MoodWordDef w in words)
            if (w.parent == p.id) w,
        ],
      ),
  ];
}

/// The window the word chips count over: the last [moodWordUseDays] local
/// days through today, fixed for the day so the query is not reopened.
MoodWindow moodWordUseWindow(DateTime now) {
  final DateTime today = startOfDay(now);
  return (start: addDays(today, -moodWordUseDays), end: addDays(today, 1));
}

/// The person's word counts over [moodWordUseWindow], leaving out the log at
/// [except] (the one the sheet has open, so a word picked there never moves
/// its own chip); empty until the logs load or if they cannot.
final moodWordUsesProvider = Provider.autoDispose
    .family<Map<String, int>, String?>((ref, except) {
      final List<Mood> logs =
          ref.watch(moodsProvider(moodWordUseWindow(clock.now()))).value ??
          const <Mood>[];
      return moodWordUses(<MoodLog>[
        for (final Mood m in logs)
          if (m.id != except) ?m.log,
      ]);
    });
