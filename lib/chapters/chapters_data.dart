import 'dart:math';

import 'package:intl/intl.dart';
import 'package:tracker/chapters/chapters_math.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/formats.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/model.dart';

/// Fewer whole weeks than this and there is too little to split.
const int chaptersFloorWeeks = 16;

/// A series takes part with at least this many weeks holding a value (for a
/// habit or sessions, a non-zero one).
const int seriesFloorWeeks = 8;

/// How far a saved name may sit from a chapter's first week and still be its.
const int nameReachDays = 14;

/// Lines on a chapter's card.
const int linesPerChapter = 3;

enum SeriesKind { habit, sessions, weight }

class ChapterSeries {
  const ChapterSeries({
    required this.kind,
    required this.id,
    required this.name,
    required this.weekly,
    this.vice,
  });

  final SeriesKind kind;
  final String id;
  final String name;
  final Vice? vice;

  /// One value a week, oldest first; null for a week with none (before a
  /// habit's first entry, or a week with no weigh-in).
  final List<double?> weekly;
}

/// The journal as Monday-to-Sunday weeks, whole weeks only: the week under
/// way and a first week begun mid-week are left out.
class WeeklyHistory {
  const WeeklyHistory({
    required this.firstWeek,
    required this.weeks,
    required this.series,
  });

  /// A Monday.
  final DateTime firstWeek;
  final int weeks;
  final List<ChapterSeries> series;

  DateTime weekStart(int i) => addDays(firstWeek, 7 * i);

  List<List<double?>> get matrix => <List<double?>>[
    for (final ChapterSeries s in series) s.weekly,
  ];
}

DateTime mondayOf(DateTime day) =>
    addDays(startOfDay(day), -(day.weekday - DateTime.monday));

/// Folds habits (archived ones included), sessions done and weigh-ins into
/// weekly series. Null when nothing at all is logged.
WeeklyHistory? weeklyHistory({
  required DateTime today,
  required List<Vice> vices,
  required List<ViceActivity> journal,
  List<SessionLog> sessions = const <SessionLog>[],
  List<LoggedWeighIn> weighIns = const <LoggedWeighIn>[],
}) {
  final DateTime thisWeek = mondayOf(today);
  final Set<String> known = <String>{for (final Vice v in vices) v.id};
  final List<SessionLog> done = <SessionLog>[
    for (final SessionLog s in sessions)
      if (!s.isSnack && s.outcome == SessionOutcome.done) s,
  ];
  DateTime? earliest;
  void see(DateTime at) {
    if (at.isBefore(thisWeek) && (earliest == null || at.isBefore(earliest!))) {
      earliest = at;
    }
  }

  for (final ViceActivity a in journal) {
    if (known.contains(a.viceID)) see(a.createdAt.toDate());
  }
  for (final SessionLog s in done) {
    see(s.plannedFor);
  }
  for (final LoggedWeighIn w in weighIns) {
    see(w.at);
  }
  final DateTime? first = earliest;
  if (first == null) return null;
  DateTime firstWeek = mondayOf(first);
  if (startOfDay(first) != firstWeek) firstWeek = addDays(firstWeek, 7);
  final int weeks = max(0, daysBetween(firstWeek, thisWeek) ~/ 7);

  int? weekOf(DateTime at) {
    if (at.isBefore(firstWeek) || !at.isBefore(thisWeek)) return null;
    return daysBetween(firstWeek, at) ~/ 7;
  }

  final Map<String, List<double>> totals = <String, List<double>>{};
  final Map<String, int> firstEntry = <String, int>{};
  for (final ViceActivity a in journal) {
    if (!known.contains(a.viceID)) continue;
    final int? w = weekOf(a.createdAt.toDate());
    if (w == null) continue;
    (totals[a.viceID] ??= List<double>.filled(weeks, 0))[w] += a.measure
        .toDouble();
    firstEntry[a.viceID] = min(firstEntry[a.viceID] ?? w, w);
  }

  final List<ChapterSeries> series = <ChapterSeries>[];
  for (final Vice v in vices) {
    final List<double>? t = totals[v.id];
    if (t == null || t.where((double x) => x > 0).length < seriesFloorWeeks) {
      continue;
    }
    final int from = firstEntry[v.id]!;
    series.add(
      ChapterSeries(
        kind: SeriesKind.habit,
        id: v.id,
        name: v.name,
        vice: v,
        weekly: <double?>[
          for (int i = 0; i < weeks; i++) i < from ? null : t[i],
        ],
      ),
    );
  }

  final List<double> sessionCounts = List<double>.filled(weeks, 0);
  for (final SessionLog s in done) {
    final int? w = weekOf(s.plannedFor);
    if (w != null) sessionCounts[w]++;
  }
  if (sessionCounts.where((double x) => x > 0).length >= seriesFloorWeeks) {
    series.add(
      ChapterSeries(
        kind: SeriesKind.sessions,
        id: 'sessions',
        name: ChapterWords.sessions,
        weekly: sessionCounts,
      ),
    );
  }

  final List<double> kg = List<double>.filled(weeks, 0);
  final List<int> weighed = List<int>.filled(weeks, 0);
  for (final LoggedWeighIn w in weighIns) {
    final int? i = weekOf(w.at);
    if (i == null) continue;
    kg[i] += w.kg;
    weighed[i]++;
  }
  if (weighed.where((int n) => n > 0).length >= seriesFloorWeeks) {
    series.add(
      ChapterSeries(
        kind: SeriesKind.weight,
        id: 'weight',
        name: ChapterWords.weight,
        weekly: <double?>[
          for (int i = 0; i < weeks; i++)
            weighed[i] == 0 ? null : kg[i] / weighed[i],
        ],
      ),
    );
  }

  return WeeklyHistory(firstWeek: firstWeek, weeks: weeks, series: series);
}

class ChapterLine {
  const ChapterLine(this.series, {required this.mean, this.before});

  /// Index into [WeeklyHistory.series].
  final int series;
  final double mean;

  /// The previous chapter's mean; null on the first chapter.
  final double? before;
}

class Chapter {
  const Chapter({
    required this.index,
    required this.startWeek,
    required this.endWeek,
    required this.start,
    required this.lastDay,
    required this.current,
    required this.means,
    required this.lines,
    this.opening,
  });

  /// 0 for the oldest.
  final int index;
  final int startWeek;

  /// The week after its last.
  final int endWeek;
  final DateTime start;

  /// Its last Sunday; for the [current] chapter, the last whole week's.
  final DateTime lastDay;
  final bool current;

  /// Per series, its mean over the chapter's weeks that hold a value.
  final List<double?> means;
  final List<ChapterLine> lines;

  /// The boundary it begins at; null for the first chapter.
  final Boundary? opening;

  int get weeks => endWeek - startWeek;
}

class ChapterHistory {
  const ChapterHistory({
    required this.weekly,
    required this.segmentation,
    required this.chapters,
  });

  final WeeklyHistory weekly;
  final Segmentation segmentation;

  /// Oldest first.
  final List<Chapter> chapters;
}

ChapterHistory chaptersFrom(WeeklyHistory h, Segmentation s) {
  final List<int> ends = <int>[...s.starts.skip(1), h.weeks];
  final List<List<double?>> means = <List<double?>>[
    for (int c = 0; c < s.starts.length; c++)
      <double?>[
        for (final ChapterSeries series in h.series)
          _mean(series.weekly, s.starts[c], ends[c]),
      ],
  ];
  final List<Chapter> chapters = <Chapter>[];
  for (int c = 0; c < s.starts.length; c++) {
    // A chapter is told by what moved most from the one before it; the first
    // by what moved most into the next.
    final int? other = c > 0 ? c - 1 : (s.starts.length > 1 ? 1 : null);
    final List<(int, double)> moved = <(int, double)>[
      for (int j = 0; j < h.series.length; j++)
        if (means[c][j] != null)
          (
            j,
            other == null || means[other][j] == null || s.scales[j] == 0
                ? 0
                : ((means[c][j]! - means[other][j]!) / s.scales[j]).abs(),
          ),
    ]..sort(((int, double) a, (int, double) b) => b.$2.compareTo(a.$2));
    chapters.add(
      Chapter(
        index: c,
        startWeek: s.starts[c],
        endWeek: ends[c],
        start: h.weekStart(s.starts[c]),
        lastDay: addDays(h.weekStart(ends[c]), -1),
        current: c == s.starts.length - 1,
        means: means[c],
        opening: c == 0 ? null : s.boundaries[c - 1],
        lines: <ChapterLine>[
          for (final (int j, double _) in moved.take(linesPerChapter))
            ChapterLine(
              j,
              mean: means[c][j]!,
              before: c == 0 ? null : means[c - 1][j],
            ),
        ],
      ),
    );
  }
  return ChapterHistory(weekly: h, segmentation: s, chapters: chapters);
}

double? _mean(List<double?> values, int from, int to) {
  double sum = 0;
  int n = 0;
  for (int i = from; i < to; i++) {
    if (values[i] case final double v) {
      sum += v;
      n++;
    }
  }
  return n == 0 ? null : sum / n;
}

/// Which chapter each saved name belongs to, by index: the chapter whose
/// first week is nearest the name's, within [nameReachDays]. A name with
/// none that near is kept but shown on none.
Map<int, String> attachNames(
  List<Chapter> chapters,
  Map<DateTime, String> names,
) {
  final Map<int, (int, String)> best = <int, (int, String)>{};
  for (final MapEntry<DateTime, String>(key: DateTime at, value: String name)
      in names.entries) {
    int? nearest;
    int gap = nameReachDays + 1;
    for (final Chapter c in chapters) {
      final int d = daysBetween(at, c.start).abs();
      if (d < gap) {
        gap = d;
        nearest = c.index;
      }
    }
    if (nearest == null) continue;
    if (best[nearest] case (final int held, _) when held <= gap) continue;
    best[nearest] = (gap, name);
  }
  return <int, String>{
    for (final MapEntry<int, (int, String)> e in best.entries)
      e.key: e.value.$2,
  };
}

abstract final class ChapterWords {
  static const String sessions = 'Training sessions';
  static const String weight = 'Weight';

  static String _date(DateTime day, DateTime today) => day.year == today.year
      ? DateFormat.MMMd(formatLocale).format(day)
      : DateFormat.yMMMd(formatLocale).format(day);

  /// "Aug 31 to Nov 15", "Nov 16 to now".
  static String span(Chapter c, DateTime today) =>
      '${_date(c.start, today)} to '
      '${c.current ? 'now' : _date(c.lastDay, today)}';

  static String weeks(int n) =>
      '${formatCount(n)} ${pluralWord(n, one: 'week', other: 'weeks')}';

  static String _giveOrTake(int weeks) =>
      weeks <= 1 ? 'a week' : '${formatCount(weeks)} weeks';

  /// "Changed around Aug 31, give or take a week".
  static String boundary(Boundary b, DateTime start, DateTime today) =>
      '${b.sure ? 'Changed' : 'Maybe changed'} around ${_date(start, today)}, '
      'give or take ${_giveOrTake(b.giveOrTake)}';

  /// "Began around Aug 31, give or take a week", or Ended, on a chapter's
  /// own page.
  static String edge(
    Boundary b,
    DateTime at,
    DateTime today, {
    required bool began,
  }) =>
      '${b.sure ? '' : 'Maybe '}${began ? (b.sure ? 'Began' : 'began') : (b.sure ? 'Ended' : 'ended')} '
      'around ${_date(at, today)}, give or take ${_giveOrTake(b.giveOrTake)}';

  /// Whole above ten, else to one place: "11", "3.4", "6".
  static String amount(double v) {
    final double tenths = (v * 10).round() / 10;
    return v >= 10 || tenths == tenths.roundToDouble()
        ? formatCount(v.round())
        : NumberFormat('0.0', formatLocale).format(tenths);
  }

  static String _weight(double kg, {required bool pounds}) =>
      '${(pounds ? kg / kgPerPound : kg).toStringAsFixed(1)} '
      '${pounds ? 'lb' : 'kg'}';

  /// "Gym 3.4 a week (up from 1.1)", "Weight 2.1 kg lower".
  static String line(
    ChapterSeries s,
    double mean,
    double? before, {
    required bool pounds,
  }) {
    if (s.kind == SeriesKind.weight) {
      if (before == null) return '$weight ${_weight(mean, pounds: pounds)}';
      final double change = mean - before;
      if (_weight(change.abs(), pounds: pounds) == _weight(0, pounds: pounds)) {
        return '$weight about the same';
      }
      return '$weight ${_weight(change.abs(), pounds: pounds)} '
          '${change < 0 ? 'lower' : 'higher'}';
    }
    final String now = '${s.name} ${amount(mean)} a week';
    if (before == null) return now;
    final String was = amount(before);
    if (was == amount(mean)) return '$now (about the same)';
    return '$now (${mean > before ? 'up' : 'down'} from $was)';
  }

  /// A mean in the detail's table: "3.4", "82.6 kg", or a dash for none.
  static String level(ChapterSeries s, double? mean, {required bool pounds}) =>
      mean == null
      ? '–'
      : s.kind == SeriesKind.weight
      ? _weight(mean, pounds: pounds)
      : amount(mean);
}
