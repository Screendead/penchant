import 'package:tracker/data/mood.dart';
import 'package:tracker/data/vice_activity.dart';

/// How long before a habit entry a feeling counts as logged around it.
const Duration moodBeforeEntry = Duration(hours: 2);

/// One habit's entries in a stretch of days, and the feelings logged in the
/// [moodBeforeEntry] before any of them, or made from one on its sheet: plain
/// counts, with no claim that one led to the other.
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
/// the [moodBeforeEntry] up to one of its [entries], or linked to one (an
/// entry's time can be changed after its feelings were logged). A log counts
/// once per habit however many of its entries it is near. Logs about the day overall
/// and "can't say" have nothing to count; a habit with no such feeling is
/// left out.
List<MoodsBeforeHabit> moodsBeforeHabits(
  List<String> habitIDs,
  List<ViceActivity> entries,
  List<Mood> moods,
) {
  final List<({DateTime at, String? entry, List<MoodFeeling> feelings})> timed =
      <({DateTime at, String? entry, List<MoodFeeling> feelings})>[
        for (final Mood m in moods)
          if (m.log case final MoodLog log
              when log.span == MoodSpan.now &&
                  !log.cantSay &&
                  log.feelings.isNotEmpty)
            (at: m.at, entry: log.activityID, feelings: log.feelings),
      ];
  final List<MoodsBeforeHabit> out = <MoodsBeforeHabit>[];
  for (final String id in habitIDs) {
    final List<ViceActivity> own = <ViceActivity>[
      for (final ViceActivity a in entries)
        if (a.viceID == id) a,
    ];
    if (own.isEmpty) continue;
    bool before(
      ({DateTime at, String? entry, List<MoodFeeling> feelings}) log,
      ViceActivity e,
    ) {
      if (log.entry == e.id) return true;
      final DateTime at = e.createdAt.toDate();
      return !log.at.isAfter(at) && at.difference(log.at) <= moodBeforeEntry;
    }

    final Map<(String, String?), int> counts = <(String, String?), int>{};
    for (final t in timed) {
      if (!own.any((ViceActivity e) => before(t, e))) continue;
      for (final MoodFeeling f in t.feelings) {
        final (String, String?) key = (f.family, f.word);
        counts[key] = (counts[key] ?? 0) + 1;
      }
    }
    if (counts.isEmpty) continue;
    final int withFeelings = own
        .where((ViceActivity e) => timed.any((t) => before(t, e)))
        .length;
    final List<({String family, String? word, int count})> feelings =
        <({String family, String? word, int count})>[
          for (final MapEntry<(String, String?), int>(:key, :value)
              in counts.entries)
            (family: key.$1, word: key.$2, count: value),
        ]..sort((a, b) => b.count.compareTo(a.count));
    out.add((
      viceID: id,
      entries: own.length,
      withFeelings: withFeelings,
      feelings: feelings,
    ));
  }
  return out;
}
