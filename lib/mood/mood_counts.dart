import 'package:tracker/data/mood.dart';
import 'package:tracker/data/vice_activity.dart';

/// How long before a habit entry a feeling counts as logged around it.
const Duration moodBeforeEntry = Duration(hours: 2);

/// One habit's entries in a stretch of days, and the feelings logged in the
/// [moodBeforeEntry] before any of them, or with one: plain counts, with no
/// claim that one led to the other.
typedef MoodsBeforeHabit = ({
  String viceID,

  /// The habit's entries in the stretch.
  int entries,

  /// Of those, how many had a feeling logged before or with them.
  int withFeelings,

  /// Each feeling (its family, and word if one was picked) and how many logs
  /// named it, most first. A log naming two feelings counts once for each.
  List<({String family, String? word, int count})> feelings,
});

/// For each of [habitIDs] in that order, the feelings among [moods] logged in
/// the [moodBeforeEntry] up to one of its [entries]. A log counts once per
/// habit however many of its entries follow it. Logs about the day overall
/// and "can't say" have nothing to count; a habit with no such feeling is
/// left out.
List<MoodsBeforeHabit> moodsBeforeHabits(
  List<String> habitIDs,
  List<ViceActivity> entries,
  List<Mood> moods,
) {
  final List<({DateTime at, List<MoodFeeling> feelings})> timed =
      <({DateTime at, List<MoodFeeling> feelings})>[
        for (final Mood m in moods)
          if (m.log case final MoodLog log
              when log.span == MoodSpan.now &&
                  !log.cantSay &&
                  log.feelings.isNotEmpty)
            (at: m.at, feelings: log.feelings),
      ];
  final List<MoodsBeforeHabit> out = <MoodsBeforeHabit>[];
  for (final String id in habitIDs) {
    final List<DateTime> times = <DateTime>[
      for (final ViceActivity a in entries)
        if (a.viceID == id) a.createdAt.toDate(),
    ];
    if (times.isEmpty) continue;
    bool before(DateTime log, DateTime entry) =>
        !log.isAfter(entry) && entry.difference(log) <= moodBeforeEntry;
    final Map<(String, String?), int> counts = <(String, String?), int>{};
    for (final t in timed) {
      if (!times.any((DateTime e) => before(t.at, e))) continue;
      for (final MoodFeeling f in t.feelings) {
        final (String, String?) key = (f.family, f.word);
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) continue;
    final int withFeelings = times
        .where((DateTime e) => timed.any((t) => before(t.at, e)))
        .length;
    final List<({String family, String? word, int count})> feelings =
        <({String family, String? word, int count})>[
          for (final MapEntry<(String, String?), int>(:key, :value)
              in counts.entries)
            (family: key.$1, word: key.$2, count: value),
        ]..sort((a, b) => b.count.compareTo(a.count));
    out.add((
      viceID: id,
      entries: times.length,
      withFeelings: withFeelings,
      feelings: feelings,
    ));
  }
  return out;
}
