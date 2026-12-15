import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart' show dayKey;
import 'package:tracker/data/mood.dart';
import 'package:tracker/mood/mood_point.dart';

// What "Share my mood and what drives it" sends at words 1
// (docs/fitness/coach-contract.md, "What is sent"): each day's mood as
// numbers and vocabulary ids. Never a time, an about tag (they name habits),
// a touch point, the entry a log came from, a prompt's odds or a prompt
// nobody answered.

/// The days of mood the coach is shown, today included.
const int moodDays = 14;

/// The most-named words a day sends.
const int moodDayWords = 3;

double _round(double v) => (v.clamp(-1, 1) * 100).roundToDouble() / 100;

/// One day's mood as the request carries it.
class CoachMoodDay {
  const CoachMoodDay({
    required this.day,
    required this.logs,
    required this.words,
    required this.prompted,
    this.pleasantness,
    this.energy,
  });

  final DateTime day;

  /// Logs that day, "can't say" included.
  final int logs;

  /// Means over the logs that named a feeling this build knows.
  final double? pleasantness;
  final double? energy;

  /// Up to [moodDayWords] ids, most named first.
  final List<String> words;

  /// The share of [logs] the app asked for, 0 to 1.
  final double prompted;

  Map<String, Object?> toJson() => <String, Object?>{
    'date': dayKey(day),
    'logs': logs,
    'pleasantness': ?pleasantness,
    'energy': ?energy,
    'words': words,
    'prompted': prompted,
  };
}

/// The [moodDays] days to [today] that hold a log, oldest first, each log
/// placed on the day it counts on ([Mood.dayKeyOf]). Misses and locked
/// documents are left out.
List<CoachMoodDay> coachMoodDays(Iterable<Mood> moods, DateTime today) {
  final DateTime last = startOfDay(today);
  final Map<String, DateTime> days = <String, DateTime>{
    for (int i = moodDays - 1; i >= 0; i--)
      dayKey(addDays(last, -i)): addDays(last, -i),
  };
  final Map<String, List<Mood>> byDay = <String, List<Mood>>{};
  final List<Mood> sorted =
      moods.where((Mood m) => m.log != null).toList()
        ..sort((Mood a, Mood b) => a.at.compareTo(b.at));
  for (final Mood m in sorted) {
    if (days.containsKey(m.dayKeyOf)) {
      (byDay[m.dayKeyOf] ??= <Mood>[]).add(m);
    }
  }
  return <CoachMoodDay>[
    for (final MapEntry<String, DateTime>(:key, :value) in days.entries)
      if (byDay[key] case final List<Mood> logs) _day(value, logs),
  ];
}

CoachMoodDay _day(DateTime day, List<Mood> moods) {
  final List<MoodPoint> points = <MoodPoint>[];
  final Map<String, int> named = <String, int>{};
  int prompted = 0;
  for (final Mood m in moods) {
    final MoodLog log = m.log!;
    if (log.prompted) prompted++;
    if (moodLogPoint(log) case final MoodPoint p) points.add(p);
    for (final MoodFeeling f in log.feelings) {
      if (moodFeelingId(f) case final String id) {
        named[id] = (named[id] ?? 0) + 1;
      }
    }
  }
  // Most named first; a tie keeps the order they were first named in.
  final List<String> order = named.keys.toList();
  final List<String> words = List<String>.of(order)
    ..sort((String a, String b) {
      final int byCount = named[b]!.compareTo(named[a]!);
      return byCount != 0 ? byCount : order.indexOf(a) - order.indexOf(b);
    });
  double mean(double Function(MoodPoint) of) =>
      _round(points.map(of).reduce((double a, double b) => a + b) /
          points.length);
  return CoachMoodDay(
    day: day,
    logs: moods.length,
    pleasantness: points.isEmpty
        ? null
        : mean((MoodPoint p) => p.pleasantness),
    energy: points.isEmpty ? null : mean((MoodPoint p) => p.energy),
    words: words.take(moodDayWords).toList(),
    prompted: (prompted / moods.length * 100).roundToDouble() / 100,
  );
}
