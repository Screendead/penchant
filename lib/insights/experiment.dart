import 'dart:convert';
import 'dart:math';

import 'package:tracker/data/day.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/recovery.dart';
import 'package:tracker/insights/recovery_copy.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

/// A self-experiment: on days picked at random, a rule about a habit ([kind]);
/// on the others, as usual. The measure on the nights (or days) after each
/// kind of day is then compared, every planned day counted where it was
/// planned, kept or not (intention to treat).

/// The rule kept on a test day.
enum ExperimentKind {
  /// None of the habit from [experimentFromHour].
  none,

  /// None of the habit from a time of the person's own
  /// ([ExperimentPlan.fromMinutes]).
  cutoff,

  /// At most [ExperimentPlan.limit] of the habit, about half the usual.
  less,
}

/// The rule's hour for [ExperimentKind.none]: none of the habit from 18:00.
const int experimentFromHour = 18;

/// The lengths offered, in weeks.
const List<int> experimentLengths = <int>[2, 4, 6, 8];
const int experimentDefaultWeeks = 6;

/// What "Run it 4 more weeks" adds.
const int experimentExtendWeeks = 4;

/// The notification's default time, before the evening the rule covers.
const int experimentDefaultNotifyMinutes = 17 * 60 + 30;

/// The notification's first time for [rule]: half an hour before its time,
/// between 07:00 and [experimentDefaultNotifyMinutes]; 07:00 for
/// [ExperimentKind.less], whose limit runs from the morning.
int experimentNotifyDefault(ExperimentRule rule) => switch (rule.kind) {
  ExperimentKind.none || ExperimentKind.cutoff => (rule.fromMinutes - 30).clamp(
    7 * 60,
    experimentDefaultNotifyMinutes,
  ),
  ExperimentKind.less => 7 * 60,
};

/// The kind of plan that tests [kind]'s link, or null for a link no plan
/// tests: one read a day or more later on an [experimentMeasure], between
/// days with and without the habit ([ExperimentKind.none]), in its amount
/// ([ExperimentKind.less]) or in the time of its last use
/// ([ExperimentKind.cutoff]).
ExperimentKind? experimentKindFor(HabitInsight insight) {
  if (insight.lagDays < 1 || !experimentMeasure(insight.metricId)) {
    return null;
  }
  return switch (insight.kind) {
    InsightKind.use => ExperimentKind.none,
    InsightKind.dose || InsightKind.doseLine => ExperimentKind.less,
    InsightKind.lastUse || InsightKind.lastUseLine => ExperimentKind.cutoff,
    InsightKind.hoursAfter => null,
  };
}

/// Whether [finding] can be tested by some kind of plan.
bool canExperiment(HabitFinding finding) => experimentKindFor(finding) != null;

/// The days before today a plan's rule and the measure's spread are read
/// from.
const int experimentWindowDays = 90;

/// The fewest days with the habit in the window for a plan to be worked out:
/// a usual amount or time needs a week of them.
const int experimentMinUseDays = 7;

/// The days before today that stand for the weeks a plan would run: the rule
/// must change one of them, and a measure's coverage is read from them.
const int experimentRecentDays = 28;

/// What a test day asks: [ExperimentPlan.kind] and its time or limit.
typedef ExperimentRule = ({
  ExperimentKind kind,
  int fromMinutes,
  double? limit,
});

/// A plan that could be started: its rule, and the link it tests as the
/// journal had it.
class ExperimentIdea {
  const ExperimentIdea({
    required this.habitId,
    required this.metricId,
    required this.lagDays,
    required this.kind,
    required this.effect,
    required this.low,
    required this.high,
    this.fromMinutes = experimentFromHour * 60,
    this.limit,
    this.share = 1,
    this.shrink = 1,
    this.z = 0,
    this.line = 0,
    this.adherence = experimentAdherencePrior,
    this.source,
  });

  final String habitId;
  final String metricId;
  final int lagDays;
  final ExperimentKind kind;

  /// Minutes after midnight (past 1440 after the next one) from which a test
  /// day has none of the habit; [ExperimentKind.none] and
  /// [ExperimentKind.cutoff].
  final int fromMinutes;

  /// The most of the habit on a test day, in its unit; [ExperimentKind.less].
  final double? limit;

  /// The measure after a day on the habit's side of the link less after a
  /// day on the other, as the journal had it, and its range: for an amount's
  /// or a time's slope, scaled to the change the rule makes on a day it
  /// changes.
  final double effect;
  final double low;
  final double high;

  /// Of the last [experimentWindowDays] days, the share whose side of the
  /// link the rule would have changed.
  final double share;

  /// The part of [effect] to expect again: under 1 for an estimate shown
  /// only because it cleared a test ([conditionalShrink] of [z] at [line]).
  final double shrink;

  /// The estimate's z on its p-value's scale, and the z it was picked for
  /// clearing ([selectionOf]); both 0 for an estimate no test picked.
  final double z;
  final double line;

  /// The share of test days whose rule is kept ([experimentAdherence]).
  final double adherence;

  /// The finding it was worked out from.
  final HabitFinding? source;

  /// The difference to expect, after a test day less after an as-usual one:
  /// [effect] reversed and shrunk ([shrink]), on [share] of the days, kept
  /// on [adherence] of them. Every chance a plan is stated with is for this.
  double get expected => -effect * shrink * share * adherence;

  /// [expected] before [shrink].
  double get unshrunk => -effect * share * adherence;

  /// The same plan, its estimate picked for clearing [line] as well.
  ExperimentIdea pickedAbove(double line) => ExperimentIdea(
    habitId: habitId,
    metricId: metricId,
    lagDays: lagDays,
    kind: kind,
    effect: effect,
    low: low,
    high: high,
    fromMinutes: fromMinutes,
    limit: limit,
    share: share,
    shrink: conditionalShrink(z, max(this.line, line)),
    z: z,
    line: max(this.line, line),
    adherence: adherence,
    source: source,
  );

  /// What a dismissal names.
  String get key => '$habitId/$metricId/${kind.name}';

  ExperimentRule get rule =>
      (kind: kind, fromMinutes: fromMinutes, limit: limit);
}

/// The days of [habitId] in the [experimentWindowDays] before [today], from
/// its first use: today's use is not over.
List<DateTime> experimentWindow(
  DailyHabitSeries habits,
  String habitId,
  DateTime today,
) {
  final DateTime? first = habits.firstUse(habitId);
  if (first == null) return const <DateTime>[];
  final DateTime end = addDays(startOfDay(today), -1);
  DateTime from = addDays(startOfDay(today), -experimentWindowDays);
  if (startOfDay(first).isAfter(from)) from = startOfDay(first);
  if (from.isAfter(end)) return const <DateTime>[];
  return daysFrom(from, end).toList();
}

/// The plan that would test [finding], its rule worked out from the
/// person's own days of [habits] before [today]; null when no plan tests it,
/// or the rule would change none of those days or none of the last
/// [experimentRecentDays]. [cutoff] is the line [finding] was shown for
/// clearing ([InsightsReport.findingCutoff]), so its estimate is shrunk
/// ([selectionShrink]); null for an estimate no test picked. [adherence] as
/// [ExperimentIdea.adherence].
/// - [ExperimentKind.none] from 18:00 for a with-and-without link, which
///   changes only a day whose every use is from 18:00: an earlier use keeps
///   it a day with the habit;
/// - [ExperimentKind.cutoff] at a time-of-use line's cut, else at the
///   median time of the last use, down to the hour;
/// - [ExperimentKind.less] at half the usual day's amount (the median on
///   days with it), down to a whole amount when every amount is whole, and
///   under an amount line's cut; none at all is no "less".
ExperimentIdea? experimentIdea(
  HabitFinding finding,
  DailyHabitSeries habits, {
  required DateTime today,
  double? cutoff,
  Map<String, double> floors = const <String, double>{},
  double adherence = experimentAdherencePrior,
}) {
  final HabitFinding insight = finding;
  final ExperimentKind? kind = experimentKindFor(insight);
  if (kind == null) return null;
  final double effect = insight.effect;
  final Interval interval = insight.interval;
  final String id = insight.habitId;
  final List<DateTime> days = experimentWindow(habits, id, today);
  final List<double> totals = <double>[
    for (final DateTime d in days) habits.lateDayTotal(id, d),
  ];
  final List<int?> lasts = <int?>[
    for (final DateTime d in days) habits.lastUseMinutes(id, d),
  ];
  if (totals.where((double t) => t > 0).length < experimentMinUseDays) {
    return null;
  }
  final bool slope =
      insight.kind == InsightKind.dose || insight.kind == InsightKind.lastUse;
  final double? cut = insight.cut;
  int fromMinutes = experimentFromHour * 60;
  double? limit;
  // Per day of the window: whether the rule binds, whether it moves the day
  // across the link's line, and by how much it changes the habit's column.
  final List<double> change = <double>[];
  int binds = 0, crosses = 0;
  final DateTime recent = addDays(startOfDay(today), -experimentRecentDays);
  bool bindsLately = false, crossesLately = false;
  switch (kind) {
    case ExperimentKind.none:
    case ExperimentKind.cutoff:
      if (kind == ExperimentKind.cutoff) {
        if (!slope && cut != null) {
          fromMinutes = cut.round();
        } else {
          final List<double> seen = <double>[
            for (final int? m in lasts) ?m?.toDouble(),
          ];
          if (seen.length < experimentMinUseDays) return null;
          fromMinutes = median(seen) ~/ 60 * 60;
        }
        if (fromMinutes >= Duration.minutesPerDay + lateUseCutoffHour * 60) {
          return null;
        }
      }
      for (final (int i, int? m) in lasts.indexed) {
        if (m != null && m >= fromMinutes) {
          final bool lately = !days[i].isBefore(recent);
          if (lately) bindsLately = true;
          binds++;
          if (kind == ExperimentKind.cutoff ||
              habits.firstUseMinutes(id, days[i])! >= fromMinutes) {
            if (lately) crossesLately = true;
            crosses++;
          }
          change.add((m - fromMinutes).toDouble());
        }
      }
    case ExperimentKind.less:
      final List<double> used = <double>[
        for (final double t in totals)
          if (t > 0) t,
      ];
      final bool whole = used.every((double t) => t == t.roundToDouble());
      double cap = whole
          ? (median(used) / 2).floorToDouble()
          : (median(used) * 5).round() / 10;
      if (!slope && cut != null && cap >= cut) {
        cap = whole ? (cut - 1).ceilToDouble() : cut / 2;
      }
      if (cap <= 0) return null;
      limit = cap;
      for (final (int i, double t) in totals.indexed) {
        if (t > cap) {
          final bool lately = !days[i].isBefore(recent);
          if (lately) bindsLately = true;
          binds++;
          change.add(t - cap);
          if (cut != null && t >= cut) {
            if (lately) crossesLately = true;
            crosses++;
          }
        }
      }
  }
  // A with-and-without link or a line moves only the days it takes across;
  // a slope moves every day the rule binds, by as much as it binds.
  final bool byCrossing =
      kind == ExperimentKind.none || (!slope && cut != null);
  final int moved = byCrossing ? crosses : binds;
  // A habit given up since would make a plan that changes nothing.
  if (moved == 0 || !(byCrossing ? crossesLately : bindsLately)) return null;
  final double scale = slope ? mean(change) / insight.step : 1;
  final double a = interval.low * scale, b = interval.high * scale;
  final ({double z, double line})? picked = cutoff == null
      ? null
      : selectionOf(insight, cutoff: cutoff, floors: floors);
  return ExperimentIdea(
    habitId: id,
    metricId: insight.metricId,
    lagDays: insight.lagDays,
    kind: kind,
    fromMinutes: fromMinutes,
    limit: limit,
    effect: effect * scale,
    low: min(a, b),
    high: max(a, b),
    share: moved / days.length,
    shrink: picked == null ? 1 : conditionalShrink(picked.z, picked.line),
    z: picked?.z ?? 0,
    line: picked?.line ?? 0,
    adherence: adherence,
    source: insight,
  );
}

/// The plans [report]'s findings shown could be tested by, from [habits]
/// before [today]: one for each finding of a habit in [live] that a plan
/// tests ([experimentIdea]), except a line in the amount shown with its
/// recovery, whose card offers none. Only findings shown, so a suggestion
/// rests on nothing the false-discovery step refused.
List<ExperimentIdea> experimentIdeas(
  InsightsReport report,
  DailyHabitSeries habits, {
  required DateTime today,
  required Set<String> live,
  double adherence = experimentAdherencePrior,
}) {
  final List<HabitFinding> shown = <HabitFinding>[
    for (final HabitFinding f in report.findings)
      if (live.contains(f.habitId)) f,
  ];
  final Map<(String, String), Object> recovered = joinRecovery(
    insightCards(shown, floors: report.floors),
    <Recovery>[
      for (final Recovery r in report.recovery)
        if (live.contains(r.habitId)) r,
    ],
  ).joined;
  return <ExperimentIdea>[
    for (final HabitFinding f in shown)
      if (f.kind != InsightKind.doseLine ||
          !recovered.containsKey((f.habitId, f.metricId)))
        ?experimentIdea(
          f,
          habits,
          today: today,
          cutoff: report.findingCutoff,
          floors: report.floors,
          adherence: adherence,
        ),
  ];
}

/// What [finding] was shown for, on its p-value's scale (so a line's
/// Bonferroni over its cuts is in both): its z, and the line that z had to
/// clear, the highest of: the false-discovery line [cutoff], the gates'
/// level ([InsightGates.level]), and the z at which its size would have been
/// the person's floor ([practicalSize]).
({double z, double line}) selectionOf(
  HabitFinding finding, {
  required double cutoff,
  Map<String, double> floors = const <String, double>{},
}) {
  final double z = normalUpperQuantile(max(finding.pValue, 1e-300) / 2);
  final double test = min(cutoff, 1 - const InsightGates().level);
  final double size = practicalSize(finding, floors: floors);
  return (
    z: z,
    line: max(normalUpperQuantile(test / 2), size > 0 ? z / size : 0),
  );
}

/// [selectionOf]'s [conditionalShrink].
double selectionShrink(
  HabitFinding finding, {
  required double cutoff,
  Map<String, double> floors = const <String, double>{},
}) {
  final ({double z, double line}) picked = selectionOf(
    finding,
    cutoff: cutoff,
    floors: floors,
  );
  return conditionalShrink(picked.z, picked.line);
}

/// The share of an estimate to expect again when it was seen only because
/// its z cleared [line]: an estimate picked that way runs large (the
/// winner's curse), most of all near the line. The conditional
/// maximum-likelihood correction (Zhong and Prentice 2008; for a
/// Benjamini-Hochberg selection, Reid, Taylor and Tibshirani 2017): the mean
/// whose normal, cut to |Z| > [line], has [z] as its mean, over [z].
double conditionalShrink(double z, double line) {
  if (z <= 0) return 0;
  final double c = min(z, line);
  double meanAbove(double mu) {
    final double kept = normalUpper(c - mu) + normalUpper(c + mu);
    return mu + (normalDensity(c - mu) - normalDensity(c + mu)) / kept;
  }

  double low = 0, high = z;
  for (int i = 0; i < 60; i++) {
    final double mid = (low + high) / 2;
    if (meanAbove(mid) < z) {
      low = mid;
    } else {
      high = mid;
    }
  }
  return (low + high) / 2 / z;
}

/// The share of test days kept when nothing says otherwise.
const double experimentAdherencePrior = 0.8;

// The weight of [experimentAdherencePrior], in test days the rule binds.
const double _adherencePriorDays = 10;

/// The share of test days whose rule is kept, from [past] plans: of their
/// test days the rule would bind (estimated as its as-usual days that broke
/// it would have), those kept, blended with [experimentAdherencePrior] as if
/// from 10 such days.
double experimentAdherence(Iterable<ExperimentResult> past) {
  double binding = 0, missed = 0;
  for (final ExperimentResult r in past) {
    final int tests = r.days
        .where((ExperimentDay d) => d != ExperimentDay.usual)
        .length;
    final int usual = r.days.length - tests;
    final double rate = usual == 0 ? 0 : r.usualBroken / usual;
    binding += max(tests * rate, r.missed.toDouble());
    missed += r.missed;
  }
  return (binding - missed + experimentAdherencePrior * _adherencePriorDays) /
      (binding + _adherencePriorDays);
}

// mulberry32, so a stored seed gives the same days on every build: dart:math's
// Random promises no sequence across SDK versions.
class _Draws {
  _Draws(int seed) : _state = seed & 0xFFFFFFFF;

  int _state;

  int _next() {
    _state = (_state + 0x6D2B79F5) & 0xFFFFFFFF;
    int t = _state;
    t = ((t ^ (t >>> 15)) * (t | 1)) & 0xFFFFFFFF;
    t ^= (t + (((t ^ (t >>> 7)) * (t | 61)) & 0xFFFFFFFF)) & 0xFFFFFFFF;
    return (t ^ (t >>> 14)) & 0xFFFFFFFF;
  }

  int below(int n) => _next() % n;
}

// Each pair of weeks, and each week, draws from its own stream, so adding
// weeks never changes the days already planned.
int _stream(int seed, int index, int salt) =>
    (seed ^ ((index + 1) * 0x9E3779B9) ^ (salt * 0x85EBCA6B)) & 0xFFFFFFFF;

/// Whether each day of week [week] is a "none" day: 3 or 4 of them, at
/// random places, and of each pair of weeks one has 4 and the other 3, so the
/// plan is half and half and weekends fall on both sides.
List<bool> experimentWeek(int seed, int week) {
  final bool firstHasFour = _Draws(_stream(seed, week ~/ 2, 1)).below(2) == 0;
  final int none = (week.isEven == firstHasFour) ? 4 : 3;
  final List<bool> days = <bool>[for (int i = 0; i < 7; i++) i < none];
  final _Draws draws = _Draws(_stream(seed, week, 2));
  for (int i = 6; i > 0; i--) {
    final int j = draws.below(i + 1);
    final bool swap = days[i];
    days[i] = days[j];
    days[j] = swap;
  }
  return days;
}

/// A seed for a new plan.
int newExperimentSeed([Random? random]) =>
    (random ?? Random.secure()).nextInt(1 << 32);

/// What the plan tests and when. The days come from [seed]; nothing else
/// about them is stored. [weekStarts] holds each week's first day, so a plan
/// run on for more weeks continues from the day it was extended.
class ExperimentPlan {
  const ExperimentPlan({
    required this.habitId,
    required this.metricId,
    required this.lagDays,
    required this.seed,
    required this.weekStarts,
    required this.finding,
    this.kind = ExperimentKind.none,
    this.fromMinutes = experimentFromHour * 60,
    this.limit,
    this.notifyMinutes,
  });

  /// [idea], starting the day after [today], for [weeks] weeks.
  factory ExperimentPlan.start(
    ExperimentIdea idea, {
    required DateTime today,
    required int weeks,
    required int seed,
    int? notifyMinutes,
  }) => ExperimentPlan(
    habitId: idea.habitId,
    metricId: idea.metricId,
    lagDays: idea.lagDays,
    seed: seed,
    weekStarts: _weeksFrom(addDays(startOfDay(today), 1), weeks),
    finding: idea.low == idea.high
        ? (effect: idea.effect, low: idea.effect, high: idea.effect)
        : (effect: idea.effect, low: idea.low, high: idea.high),
    kind: idea.kind,
    // "less" has no hour; the stored form keeps none.
    fromMinutes: idea.kind == ExperimentKind.less
        ? experimentFromHour * 60
        : idea.fromMinutes,
    limit: idea.kind == ExperimentKind.less ? idea.limit : null,
    notifyMinutes: notifyMinutes,
  );

  final String habitId;
  final String metricId;
  final int lagDays;
  final int seed;
  final List<DateTime> weekStarts;
  final ExperimentKind kind;

  /// As [ExperimentIdea.fromMinutes].
  final int fromMinutes;

  /// As [ExperimentIdea.limit].
  final double? limit;

  /// Minutes after midnight for the daily notification; null when off.
  final int? notifyMinutes;

  /// The link tested, as [ExperimentIdea.effect] and its range.
  final ({double effect, double low, double high}) finding;

  ExperimentRule get rule =>
      (kind: kind, fromMinutes: fromMinutes, limit: limit);

  int get weeks => weekStarts.length;
  int get days => weeks * 7;
  DateTime get start => weekStarts.first;
  DateTime get end => addDays(weekStarts.last, 6);

  /// The last day whose measure the plan reads.
  DateTime get lastOutcomeDay => addDays(end, lagDays);

  /// Every planned day in order, with whether it is a test ("none") day.
  List<({DateTime day, bool none})> get schedule =>
      <({DateTime day, bool none})>[
        for (final (int w, DateTime from) in weekStarts.indexed)
          for (final (int i, bool none) in experimentWeek(seed, w).indexed)
            (day: addDays(from, i), none: none),
      ];

  /// [day]'s place in the plan from 0, or null when it is not a planned day.
  int? indexOf(DateTime day) {
    final DateTime d = startOfDay(day);
    for (final (int w, DateTime from) in weekStarts.indexed) {
      final int i = daysBetween(from, d);
      if (i >= 0 && i < 7) return w * 7 + i;
    }
    return null;
  }

  /// Whether [day] is a planned test day; null when it is not planned.
  bool? noneOn(DateTime day) {
    final int? i = indexOf(day);
    if (i == null) return null;
    return experimentWeek(seed, i ~/ 7)[i % 7];
  }

  /// Every planned day and the last measure after it are in by [today]: a
  /// night's sleep is in by the morning it ends, a day's measure the day
  /// after.
  bool finishedBy(DateTime today, {required bool night}) {
    final int left = daysBetween(startOfDay(today), lastOutcomeDay);
    return night ? left <= 0 : left < 0;
  }

  int get noneDays => <bool>[
    for (int w = 0; w < weeks; w++) ...experimentWeek(seed, w),
  ].where((bool n) => n).length;

  /// The planned days at each look, counted from the start: the plan as
  /// first set, then each run-on ([extended]), which starts a day or more
  /// after the weeks before it.
  List<int> get lookDays => <int>[
    for (int w = 1; w <= weeks; w++)
      if (w == weeks || daysBetween(weekStarts[w - 1], weekStarts[w]) != 7)
        w * 7,
  ];

  /// Whether a finished plan judged unclear may run on: under two run-ons
  /// so far ([experimentSpend]).
  bool get canRunOn => lookDays.length < experimentSpend.length;

  /// [extra] weeks more, from the day after [today], and never straight on
  /// from the plan's last day, so [lookDays] sees where it was run on.
  ExperimentPlan extended(int extra, {required DateTime today}) {
    final DateTime next = addDays(end, 2);
    final DateTime tomorrow = addDays(startOfDay(today), 1);
    return copyWith(
      weekStarts: <DateTime>[
        ...weekStarts,
        ..._weeksFrom(next.isAfter(tomorrow) ? next : tomorrow, extra),
      ],
    );
  }

  ExperimentPlan copyWith({
    List<DateTime>? weekStarts,
    int? Function()? notifyMinutes,
  }) => ExperimentPlan(
    habitId: habitId,
    metricId: metricId,
    lagDays: lagDays,
    seed: seed,
    weekStarts: weekStarts ?? this.weekStarts,
    finding: finding,
    kind: kind,
    fromMinutes: fromMinutes,
    limit: limit,
    notifyMinutes: notifyMinutes == null ? this.notifyMinutes : notifyMinutes(),
  );

  // A "none" plan is written as builds before the other kinds wrote it.
  // Another kind has no "fromHour", which those builds require, so they read
  // it as no plan rather than as "none from 18:00"; its rule is under "kind"
  // and "param".
  Map<String, Object?> toJson() => <String, Object?>{
    'habitId': habitId,
    'metricId': metricId,
    'lagDays': lagDays,
    'seed': seed,
    'weekStarts': <String>[for (final DateTime d in weekStarts) _date(d)],
    if (kind == ExperimentKind.none)
      'fromHour': fromMinutes ~/ 60
    else ...<String, Object?>{
      'kind': kind.name,
      'param': kind == ExperimentKind.less ? limit : fromMinutes,
    },
    'notifyMinutes': notifyMinutes,
    'finding': <double>[finding.effect, finding.low, finding.high],
  };

  /// Null for anything not written by [toJson], and for a kind this build
  /// does not know.
  static ExperimentPlan? fromJson(Object? json) {
    try {
      if (json is! Map<String, Object?>) return null;
      final List<DateTime> weeks = <DateTime>[
        for (final Object? d in json['weekStarts']! as List<Object?>)
          DateTime.parse(d! as String),
      ];
      final List<num> f = <num>[
        for (final Object? v in json['finding']! as List<Object?>) v! as num,
      ];
      if (weeks.isEmpty || f.length != 3) return null;
      final Object? named = json['kind'];
      final ExperimentKind? kind = named == null
          ? ExperimentKind.none
          : ExperimentKind.values
                .where((ExperimentKind k) => k.name == named)
                .firstOrNull;
      if (kind == null) return null;
      final num? param = json['param'] as num?;
      final int fromMinutes = switch (kind) {
        ExperimentKind.none => (json['fromHour']! as int) * 60,
        ExperimentKind.cutoff => param!.toInt(),
        ExperimentKind.less => experimentFromHour * 60,
      };
      final double? limit = kind == ExperimentKind.less
          ? param!.toDouble()
          : null;
      if (limit != null && limit <= 0) return null;
      return ExperimentPlan(
        habitId: json['habitId']! as String,
        metricId: json['metricId']! as String,
        lagDays: json['lagDays']! as int,
        seed: json['seed']! as int,
        weekStarts: weeks,
        kind: kind,
        fromMinutes: fromMinutes,
        limit: limit,
        notifyMinutes: json['notifyMinutes'] as int?,
        finding: (
          effect: f[0].toDouble(),
          low: f[1].toDouble(),
          high: f[2].toDouble(),
        ),
      );
    } catch (_) {
      return null;
    }
  }
}

List<DateTime> _weeksFrom(DateTime first, int weeks) => <DateTime>[
  for (int w = 0; w < weeks; w++) addDays(first, w * 7),
];

String _date(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

/// How long "Not now" hides a suggestion.
const int experimentDismissDays = 30;

/// The plan running, if any (one at a time), the finished ones, newest
/// first, and the suggestions put off, by [ExperimentIdea.key], until the
/// day each may show again.
class ExperimentStore {
  const ExperimentStore({
    this.active,
    this.finished = const <ExperimentPlan>[],
    this.dismissed = const <String, DateTime>{},
  });

  static const ExperimentStore empty = ExperimentStore();

  /// Finished plans kept for their result cards.
  static const int keep = 5;

  final ExperimentPlan? active;
  final List<ExperimentPlan> finished;
  final Map<String, DateTime> dismissed;

  bool get isEmpty => active == null && finished.isEmpty && dismissed.isEmpty;

  /// Whether the suggestion [key] is put off on [today].
  bool putOff(String key, DateTime today) =>
      dismissed[key]?.isAfter(startOfDay(today)) ?? false;

  /// The same plans, with [key] put off for [experimentDismissDays] from
  /// [today].
  ExperimentStore dismiss(String key, DateTime today) => ExperimentStore(
    active: active,
    finished: finished,
    dismissed: <String, DateTime>{
      ...dismissed,
      key: addDays(startOfDay(today), experimentDismissDays),
    },
  );

  /// [plan] running, the finished ones and the dismissals kept.
  ExperimentStore running(ExperimentPlan? plan, {List<ExperimentPlan>? done}) =>
      ExperimentStore(
        active: plan,
        finished: done ?? finished,
        dismissed: dismissed,
      );

  /// [active] moved to [finished] once its last measure is in; dismissals
  /// past their day dropped.
  ExperimentStore settled(DateTime today) {
    final ExperimentPlan? plan = active;
    final bool stale = dismissed.values.any(
      (DateTime until) => !until.isAfter(startOfDay(today)),
    );
    final MetricCopy? copy = plan == null ? null : metricCopy(plan.metricId);
    final bool done =
        plan != null && plan.finishedBy(today, night: copy?.night ?? true);
    if (!done && !stale) return this;
    return ExperimentStore(
      active: done ? null : plan,
      finished: done
          ? <ExperimentPlan>[plan, ...finished].take(keep).toList()
          : finished,
      dismissed: <String, DateTime>{
        for (final MapEntry<String, DateTime> e in dismissed.entries)
          if (e.value.isAfter(startOfDay(today))) e.key: e.value,
      },
    );
  }

  List<int> encode() => utf8.encode(
    jsonEncode(<String, Object?>{
      'v': 1,
      'active': active?.toJson(),
      'finished': <Object?>[
        for (final ExperimentPlan p in finished) p.toJson(),
      ],
      if (dismissed.isNotEmpty)
        'dismissed': <String, String>{
          for (final MapEntry<String, DateTime> e in dismissed.entries)
            e.key: _date(e.value),
        },
    }),
  );

  /// [empty] for anything unreadable.
  static ExperimentStore decode(List<int> bytes) {
    try {
      final Object? json = jsonDecode(utf8.decode(bytes));
      if (json is! Map<String, Object?> || json['v'] != 1) return empty;
      return ExperimentStore(
        active: ExperimentPlan.fromJson(json['active']),
        finished: <ExperimentPlan>[
          for (final Object? p in json['finished']! as List<Object?>)
            ?ExperimentPlan.fromJson(p),
        ],
        dismissed: <String, DateTime>{
          for (final MapEntry<String, Object?> e
              in (json['dismissed'] as Map<String, Object?>? ??
                      const <String, Object?>{})
                  .entries)
            if (DateTime.tryParse('${e.value}') case final DateTime until)
              e.key: until,
        },
      );
    } catch (_) {
      return empty;
    }
  }
}

enum ExperimentDay {
  none,
  usual,

  /// A test day whose rule the journal shows broken; still counted as a test
  /// day.
  missed,
}

/// A finished plan's comparison.
class ExperimentResult {
  const ExperimentResult({
    required this.difference,
    required this.interval,
    required this.noneValues,
    required this.usualValues,
    required this.missing,
    required this.days,
    this.usualBroken = 0,
    this.level = experimentLevel,
    this.looks = 1,
  });

  /// The mean after test days less the mean after "as usual" days.
  final double difference;

  /// A Welch interval for [difference] at [level]; null with under 2 values
  /// on either side.
  final Interval? interval;

  /// The interval's level: [experimentLevel] at the planned look, higher
  /// after a run-on ([experimentLevels]).
  final double level;

  /// Looks taken: 1, and 1 more for each run-on.
  final int looks;

  /// As-usual days on which the journal shows the rule broken, as it would
  /// have been on a test day: how often the rule binds.
  final int usualBroken;
  final int noneValues;
  final int usualValues;

  /// Planned days with no measure after them.
  final int missing;
  final List<ExperimentDay> days;

  int get values => noneValues + usualValues;
  int get missed =>
      days.where((ExperimentDay d) => d == ExperimentDay.missed).length;
  int get kept => days.length - missed;

  /// The range leaves out zero.
  bool get clear => interval != null && !interval!.crossesZero;
}

/// Whether a use at [at] falls in the evening [day]'s rule covers: from
/// [fromMinutes] after its midnight to [lateUseCutoffHour] the morning
/// after.
bool inExperimentEvening(DateTime at, DateTime day, int fromMinutes) {
  final DateTime evening = startOfDay(day);
  final DateTime from = DateTime(
    evening.year,
    evening.month,
    evening.day,
    0,
    fromMinutes,
  );
  final DateTime to = DateTime(
    evening.year,
    evening.month,
    evening.day + 1,
    lateUseCutoffHour,
  );
  return !at.isBefore(from) && at.isBefore(to);
}

/// A use of the plan's habit: when, and how much.
typedef ExperimentUse = ({DateTime at, double amount});

/// Whether the journal shows [plan]'s rule broken on test day [day]: a use in
/// its evening, or for [ExperimentKind.less] a day's total, counted to
/// [lateUseCutoffHour] the morning after, over the limit.
bool brokeOn(ExperimentPlan plan, DateTime day, List<ExperimentUse> uses) =>
    switch (plan.kind) {
      ExperimentKind.none || ExperimentKind.cutoff => uses.any(
        (ExperimentUse u) => inExperimentEvening(u.at, day, plan.fromMinutes),
      ),
      ExperimentKind.less =>
        uses
                .where((ExperimentUse u) => lateDayOf(u.at) == startOfDay(day))
                .fold<double>(0, (double s, ExperimentUse u) => s + u.amount) >
            plan.limit!,
    };

/// [plan] compared from [outcomes] (its measure by local day) and [uses]
/// (the habit's entries with a positive amount). Every planned day counts
/// where it was planned, whatever was logged; what was logged only says
/// which test days kept the rule.
ExperimentResult analyseExperiment(
  ExperimentPlan plan, {
  required Map<DateTime, double> outcomes,
  required Iterable<ExperimentUse> uses,
}) {
  final List<ExperimentUse> all = uses.toList();
  final List<double> none = <double>[], usual = <double>[];
  final List<ExperimentDay> days = <ExperimentDay>[];
  int missing = 0, usualBroken = 0;
  for (final ({DateTime day, bool none}) d in plan.schedule) {
    final bool broke = brokeOn(plan, d.day, all);
    if (!d.none && broke) usualBroken++;
    days.add(
      !d.none
          ? ExperimentDay.usual
          : broke
          ? ExperimentDay.missed
          : ExperimentDay.none,
    );
    final double? value = outcomes[addDays(d.day, plan.lagDays)];
    if (value == null) {
      missing++;
    } else {
      (d.none ? none : usual).add(value);
    }
  }
  final double difference = none.isEmpty || usual.isEmpty
      ? 0
      : mean(none) - mean(usual);
  final List<double> levels = experimentLevels(plan.lookDays);
  return ExperimentResult(
    difference: difference,
    interval: welchInterval(none, usual, level: levels.last),
    noneValues: none.length,
    usualValues: usual.length,
    missing: missing,
    days: days,
    usualBroken: usualBroken,
    level: levels.last,
    looks: levels.length,
  );
}

/// Of plans with no difference at all, the most whose result may come out
/// clear by each look, cumulative: the planned look, then each of up to two
/// run-ons. Without it, each run-on judged afresh at 95% raised the share to
/// 7.8% after one and 9.7% after two. Most is spent at the planned look,
/// which nearly every plan stops at.
const List<double> experimentSpend = <double>[0.04, 0.0445, 0.049];

/// The level a plan is judged at when it is not run on: 96%.
const double experimentLevel = 0.96;

final Map<String, List<double>> _levels = <String, List<double>>{};

/// The level of the range each look of a plan ending after [lookDays]
/// planned days ([ExperimentPlan.lookDays]) is judged at, so that with no
/// difference the chance some look up to the k-th is clear is
/// [experimentSpend][k] (an alpha-spending boundary, Lan and DeMets 1983).
/// A look past the last spends nothing more. Each look's statistic is taken
/// as a Brownian motion in planned days, so two looks correlate as the
/// square root of their days' ratio; the boundaries come from recursive
/// numerical integration (Armitage, McPherson and Rowe 1969).
List<double> experimentLevels(List<int> lookDays) =>
    _levels.putIfAbsent(lookDays.join(','), () => _levelsOf(lookDays));

List<double> _levelsOf(List<int> t) {
  // Grid points over the region still open; odd, for Simpson's rule.
  const int n = 241;
  double spent(int k) => experimentSpend[min(k, experimentSpend.length - 1)];
  final List<double> out = <double>[1 - spent(0)];
  double b = normalUpperQuantile(spent(0) / 2) * sqrt(t[0]);
  List<double> grid(double b) => <double>[
    for (int i = 0; i < n; i++) -b + 2 * b * i / (n - 1),
  ];
  double integral(List<double> xs, List<double> f) {
    final double h = xs[1] - xs[0];
    double sum = f.first + f.last;
    for (int i = 1; i < n - 1; i++) {
      sum += (i.isOdd ? 4 : 2) * f[i];
    }
    return sum * h / 3;
  }

  List<double> xs = grid(b);
  List<double> density = <double>[
    for (final double x in xs) normalDensity(x / sqrt(t[0])) / sqrt(t[0]),
  ];
  for (int k = 1; k < t.length; k++) {
    final double sd = sqrt((t[k] - t[k - 1]).toDouble());
    final double scale = sqrt(t[k].toDouble());
    double open(double c) => integral(xs, <double>[
      for (int i = 0; i < n; i++)
        density[i] *
            (1 -
                normalUpper((c * scale - xs[i]) / sd) -
                normalUpper((c * scale + xs[i]) / sd)),
    ]);
    double low = 0, high = 12;
    for (int i = 0; i < 60; i++) {
      final double mid = (low + high) / 2;
      if (open(mid) < 1 - spent(k)) {
        low = mid;
      } else {
        high = mid;
      }
    }
    final double c = high;
    out.add(1 - 2 * normalUpper(c));
    if (k == t.length - 1) break;
    b = c * scale;
    final List<double> next = grid(b);
    density = <double>[
      for (final double s in next)
        integral(xs, <double>[
          for (int i = 0; i < n; i++)
            density[i] * normalDensity((s - xs[i]) / sd) / sd,
        ]),
    ];
    xs = next;
  }
  return out;
}

/// A [level] Welch interval for mean([a]) less mean([b]); null with under 2
/// values on either side.
Interval? welchInterval(List<double> a, List<double> b, {double level = 0.95}) {
  if (a.length < 2 || b.length < 2) return null;
  final double d = mean(a) - mean(b);
  final double va = sampleVariance(a) / a.length;
  final double vb = sampleVariance(b) / b.length;
  final double se2 = va + vb;
  if (se2 == 0) return Interval(d, d);
  final double df =
      se2 * se2 / (va * va / (a.length - 1) + vb * vb / (b.length - 1));
  final double half = studentTQuantile(0.5 + level / 2, df) * sqrt(se2);
  return Interval(d - half, d + half);
}

// Values each side from [weeks] weeks, half the days each way, of which
// [coverage] have a measure.
int _perSide(int weeks, double coverage) =>
    max(2, (weeks * 7 ~/ 2 * coverage).floor());

// The t quantile of a range at [experimentLevel].
const double _upper = 1 - (1 - experimentLevel) / 2;

/// The range's half-width to expect from [weeks] weeks, half the days each
/// way, judged at [experimentLevel], for a measure whose values spread by
/// [spread] (a standard deviation) and are there on [coverage] of the days:
/// t(2n - 2) × spread × √(2 / n).
double expectedHalfWidth(double spread, int weeks, {double coverage = 1}) {
  final int n = _perSide(weeks, coverage);
  return studentTQuantile(_upper, 2 * n - 2.0) * spread * sqrt(2 / n);
}

/// About how often [weeks] weeks would give a range clear of zero at
/// [experimentLevel] if the true difference were [effect]: the t
/// approximation P(T > t₀.₉₈ − |effect| / se).
double expectedPower(
  double effect,
  double spread,
  int weeks, {
  double coverage = 1,
}) {
  final int n = _perSide(weeks, coverage);
  final double df = 2 * n - 2.0;
  final double se = spread * sqrt(2 / n);
  if (se == 0) return 1;
  return studentTCdf(effect.abs() / se - studentTQuantile(_upper, df), df);
}

/// Nights (or days) needed to judge the spread.
const int experimentSpreadMinValues = 14;

/// The measure's standard deviation over the [days] days to [today]; null
/// with under [experimentSpreadMinValues] values.
double? experimentSpread(
  Map<DateTime, double> values,
  DateTime today, {
  int days = experimentWindowDays,
}) {
  final DateTime from = addDays(startOfDay(today), -days);
  final List<double> recent = <double>[
    for (final MapEntry<DateTime, double> e in values.entries)
      if (!e.key.isBefore(from) && !e.key.isAfter(today)) e.value,
  ];
  if (recent.length < experimentSpreadMinValues) return null;
  return sqrt(sampleVariance(recent));
}

/// Of the [experimentRecentDays] days before [today], from the measure's
/// first value, the share that have one: what the next weeks will likely
/// have. 0 with none, so a measure no longer recorded is never planned on.
double experimentCoverage(Map<DateTime, double> values, DateTime today) {
  if (values.isEmpty) return 0;
  final DateTime end = addDays(startOfDay(today), -1);
  DateTime from = addDays(startOfDay(today), -experimentRecentDays);
  final DateTime first = values.keys.reduce((a, b) => a.isBefore(b) ? a : b);
  if (first.isAfter(from)) from = startOfDay(first);
  if (from.isAfter(end)) return 0;
  final int seen = values.keys
      .where((DateTime d) => !d.isBefore(from) && !d.isAfter(end))
      .length;
  return min(1, seen / (daysBetween(from, end) + 1));
}

/// How likely a plan must be to settle its link before it is suggested, at
/// the length it is suggested for.
const double experimentSuggestMinPower = 0.3;

/// How likely, at its length, a plan is to tell its link from no difference
/// once suggested.
const double experimentSureEnough = 0.7;

/// An idea worth suggesting: its length and how likely that is to tell
/// [ExperimentIdea.expected] from no difference.
typedef ExperimentSuggestion = ({ExperimentIdea idea, int weeks, double power});

/// [ideas] that would settle something, most first. Each is given the
/// shortest of [experimentLengths] at which it would tell its expected
/// difference ([ExperimentIdea.expected], so diluted by how often the rule
/// changes a day) from no difference [experimentSureEnough] of the time, else
/// the longest, with the measure's spread ([spreadOf]) and the share of
/// nights it has a value ([coverageOf], so a measure with more nights is
/// surer); an idea with no spread, or under [experimentSuggestMinPower] at
/// that length, is left out. Ranked by that chance, then the shorter plan,
/// then the larger expected difference against the measure's floor, then
/// [ExperimentIdea.key].
List<ExperimentSuggestion> rankExperimentIdeas(
  Iterable<ExperimentIdea> ideas, {
  required double? Function(String metricId) spreadOf,
  required double Function(String metricId) coverageOf,
  Map<String, double> floors = const <String, double>{},
}) {
  final List<ExperimentSuggestion> out = <ExperimentSuggestion>[];
  for (final ExperimentIdea shown in ideas) {
    final double? spread = spreadOf(shown.metricId);
    final double coverage = coverageOf(shown.metricId);
    if (spread == null || coverage <= 0) continue;
    // Offered only when its estimate would make the longest plan likely
    // enough to settle it: a second pick on the same estimate, so it is
    // shrunk for that too.
    final int n = _perSide(experimentLengths.last, coverage);
    final double df = 2 * n - 2.0;
    final double needed =
        spread *
        sqrt(2 / n) *
        (studentTQuantile(_upper, df) -
            studentTQuantile(1 - experimentSuggestMinPower, df));
    final double raw = shown.unshrunk.abs();
    if (raw < needed) continue;
    final ExperimentIdea idea = shown.z > 0
        ? shown.pickedAbove(shown.z * needed / raw)
        : shown;
    double power(int w) =>
        expectedPower(idea.expected, spread, w, coverage: coverage);
    final int weeks = experimentLengths.firstWhere(
      (int w) => power(w) >= experimentSureEnough,
      orElse: () => experimentLengths.last,
    );
    final double p = power(weeks);
    if (p < experimentSuggestMinPower) continue;
    out.add((idea: idea, weeks: weeks, power: p));
  }
  double size(ExperimentIdea i) =>
      i.expected.abs() / metricFloor(i.metricId, floors);
  return out..sort((a, b) {
    final int byPower = b.power.compareTo(a.power);
    if (byPower != 0) return byPower;
    final int byWeeks = a.weeks.compareTo(b.weeks);
    if (byWeeks != 0) return byWeeks;
    final int bySize = size(b.idea).compareTo(size(a.idea));
    return bySize != 0 ? bySize : a.idea.key.compareTo(b.idea.key);
  });
}

/// The first notification's id; one per planned day after it, so a
/// reschedule replaces each day's rather than adding another.
const int experimentNoticeBase = 1000;

/// The most notifications kept scheduled at once (iOS keeps 64 per app),
/// topped up whenever the app opens.
const int experimentNoticesAhead = 7;

typedef ExperimentNotice = ({int id, DateTime at, String title, String body});

/// The next [experimentNoticesAhead] notifications after [now]; none when
/// they are off. They never name the habit or an amount.
List<ExperimentNotice> experimentNotices(ExperimentPlan plan, DateTime now) {
  final int? minutes = plan.notifyMinutes;
  if (minutes == null) return const <ExperimentNotice>[];
  final List<ExperimentNotice> out = <ExperimentNotice>[];
  for (final (int i, ({DateTime day, bool none}) d) in plan.schedule.indexed) {
    final DateTime at = DateTime(
      d.day.year,
      d.day.month,
      d.day.day,
      minutes ~/ 60,
      minutes % 60,
    );
    if (!at.isAfter(now)) continue;
    out.add((
      id: experimentNoticeBase + i,
      at: at,
      title: ExperimentCopy.noticeTitle(i + 1, plan.days),
      body: !d.none
          ? ExperimentCopy.noticeUsual
          : switch (plan.kind) {
              ExperimentKind.none => ExperimentCopy.noticeNone(
                plan.fromMinutes ~/ 60,
              ),
              ExperimentKind.cutoff ||
              ExperimentKind.less => ExperimentCopy.noticeTest,
            },
    ));
    if (out.length == experimentNoticesAhead) break;
  }
  return out;
}

/// "14:00"; a time past midnight as the clock reads it then.
String experimentClock(int minutes) =>
    '${(minutes ~/ 60 % 24).toString().padLeft(2, '0')}:'
    '${(minutes % 60).toString().padLeft(2, '0')}';

/// The words that never name the habit or an amount: the notification's.
class ExperimentCopy {
  static String noticeTitle(int day, int of) => 'Experiment, day $day of $of';
  static String noticeNone(int fromHour) =>
      'Today is a none day, from ${fromHour.toString().padLeft(2, '0')}:00.';
  // A cut-off's time is the person's own, so it stays in the app too.
  static const String noticeTest =
      'Today is a test day. Penchant shows its rule.';
  static const String noticeUsual = 'Today is an as-usual day.';
}
