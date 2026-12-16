// The streams family's one result type and the shape a comparison takes
// (docs/design/mood/stage-2.md). Data only: the codec, the trace and the
// cards read a [Link] without knowing which comparison made it.

import 'package:tracker/data/unit.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/insights_recorder.dart' show TraceGate;
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

/// Which false-discovery family a result was judged in. The page's family is
/// every comparison Insights made before mood stage 2; the streams family is
/// mood, food, training, weight, urges and check-ins, judged apart so the
/// page's family never gains a comparison.
enum InsightFamily { page, streams }

/// Where the stream's measure sits against the habit's use.
enum LinkDirection {
  /// Measured after the habit's day: the habit comes first.
  afterHabit,

  /// Measured before the use it is set against.
  beforeHabit,

  /// A feature of the same day as the use, with no order between them.
  sameDay,
}

/// Why a [Link] is not shown.
enum LinkRefusal {
  /// Too few days, or too few on one side; [Link.units] and [Link.exposed]
  /// say which.
  tooFewDays,

  /// The habit or the stream sits in too few periods on both sides to tell
  /// it from a drift.
  uneven,

  /// The habit or the stream barely varies over the days compared.
  steady,

  /// Moves so closely with something held fixed that the two cannot be told
  /// apart.
  entangled,

  /// The interval, or the one from redrawing the days in week-long blocks,
  /// includes zero.
  withinNoise,

  /// Rests on a single day.
  oneDay,

  /// Something the comparison must hold fixed (the week) could not join the
  /// model on these days, so the difference may be that thing's.
  notHeld,

  /// Needs a value only Apple Health has, and the run had none.
  needsHealth,

  /// Clear alone, but not among every comparison of the streams family. Set
  /// by [judgeLinks], never by a comparison.
  chance,

  /// Under [Link.floor]. Set by [judgeLinks], after [chance].
  tooSmall,
}

/// [reason] as the streams family names it, for a comparison that reuses the
/// page's machinery ([whatFollows], [doseFollows]) on a stream.
LinkRefusal linkRefusalOf(RefusalReason reason) => switch (reason) {
  RefusalReason.tooFewDays => LinkRefusal.tooFewDays,
  RefusalReason.uneven => LinkRefusal.uneven,
  RefusalReason.entangled ||
  RefusalReason.followsBedtime ||
  RefusalReason.followsAmount => LinkRefusal.entangled,
  RefusalReason.withinNoise => LinkRefusal.withinNoise,
  RefusalReason.oneDay => LinkRefusal.oneDay,
  RefusalReason.steadyAmount ||
  RefusalReason.steadyTiming => LinkRefusal.steady,
  RefusalReason.chance => LinkRefusal.chance,
  RefusalReason.tooSmall => LinkRefusal.tooSmall,
};

/// One comparison of a habit with a stream, judged in
/// [InsightFamily.streams]: a finding when [refusal] is null.
class Link {
  const Link({
    required this.test,
    required this.habitId,
    required this.subject,
    required this.direction,
    required this.units,
    required this.exposed,
    this.effect,
    this.shown,
    this.interval,
    this.pValue,
    this.floor,
    this.figures = const <String, double>{},
    this.refusal,
    this.checks = const <TraceGate>[],
  });

  /// The [LinkTest.id] that made it, which also finds its words.
  final String test;
  final String habitId;

  /// What the habit is set against, as the test names it (`valence`,
  /// `caffeine`): with [test] and [habitId] it identifies the link.
  final String subject;
  final LinkDirection direction;

  /// The days (or other units of analysis) compared.
  final int units;

  /// Of [units], those on the side the effect is stated for: the days with
  /// the habit, or with more of the stream.
  final int exposed;

  /// The difference with what the test holds fixed, in the units [floor] is
  /// in; null when the gates left nothing to fit.
  final double? effect;

  /// The plain difference the card states, when it states another than
  /// [effect] (two means with nothing held fixed): it must clear [floor] too,
  /// the same way round.
  final double? shown;
  final Interval? interval;

  /// Set once fitted: the comparison then counts in the streams family, found
  /// or not.
  final double? pValue;

  /// The smallest [effect] worth showing, above 0.
  final double? floor;

  /// Named numbers the test's words read (means, counts), kept with the
  /// report. Never a habit's name or anything the person wrote.
  final Map<String, double> figures;
  final LinkRefusal? refusal;

  /// Each gate met on the way, for the trace. Not kept with the report.
  final List<TraceGate> checks;

  InsightFamily get family => InsightFamily.streams;

  bool get found => refusal == null;

  /// How many floors the difference is, by the smaller of [effect] and
  /// [shown] in [effect]'s direction; 0 when it cannot be sized.
  double get size {
    final double? e = effect;
    final double? f = floor;
    if (e == null || f == null || !(f > 0)) return 0;
    final double held = e.abs();
    final double stated = switch (shown) {
      final double s => s * e.sign,
      null => held,
    };
    final double least = held < stated ? held : stated;
    return least <= 0 ? 0 : least / f;
  }

  Link refused(LinkRefusal reason) => Link(
    test: test,
    habitId: habitId,
    subject: subject,
    direction: direction,
    units: units,
    exposed: exposed,
    effect: effect,
    shown: shown,
    interval: interval,
    pValue: pValue,
    floor: floor,
    figures: figures,
    refusal: reason,
    checks: checks,
  );
}

/// [insight], a result of the page's machinery run on a stream, as a [Link]
/// of [test]: its effect across a typical spread of days for an amount, as
/// [typicalEffect] sizes it. [floor] is in the stream's units.
///
/// [mustHold] names the [DayCondition.id]s the comparison rests on. The
/// machinery leaves a condition out when it cannot join the model (a day
/// without a value, or too close to the time terms), without saying so; a
/// finding that did not hold every one of them is refused as
/// [LinkRefusal.notHeld], and still counts as a comparison made.
Link linkOfInsight(
  HabitInsight insight, {
  required String test,
  required String subject,
  required LinkDirection direction,
  required double floor,
  Set<String> mustHold = const <String>{},
  Map<String, double> figures = const <String, double>{},
  List<TraceGate> checks = const <TraceGate>[],
}) {
  final Comparison? raw = insight.raw;
  final Map<String, double> all = <String, double>{
    if (raw != null) ...<String, double>{
      'withMean': raw.exposedMean,
      'withoutMean': raw.unexposedMean,
    },
    'step': insight.step,
    ...figures,
  };
  Link link({
    double? effect,
    Interval? interval,
    double? pValue,
    LinkRefusal? refusal,
  }) => Link(
    test: test,
    habitId: insight.habitId,
    subject: subject,
    direction: direction,
    units: insight.usableDays,
    exposed: insight.exposedDays,
    effect: effect,
    interval: interval,
    pValue: pValue,
    floor: floor,
    figures: all,
    refusal: refusal,
    checks: <TraceGate>[
      ...checks,
      if (insight case HabitFinding(:final Set<String> heldFixed))
        for (final String id in mustHold)
          TraceGate('held.$id', heldFixed.contains(id)),
    ],
  );
  switch (insight) {
    case HabitFinding():
      final double scale = switch (insight.spread) {
        final double spread => spread / insight.step,
        null => 1,
      };
      return link(
        effect: insight.effect * scale,
        interval: Interval(
          insight.interval.low * scale,
          insight.interval.high * scale,
        ),
        pValue: insight.pValue,
        refusal: insight.heldFixed.containsAll(mustHold)
            ? null
            : LinkRefusal.notHeld,
      );
    case HabitRefusal():
      return link(
        effect: insight.effect,
        interval: insight.interval,
        pValue: insight.pValue,
        refusal: linkRefusalOf(insight.reason),
      );
  }
}

/// What a test's words are given beside the link. [hour24] is the device's
/// 24-hour setting, for a time of day in the words.
typedef LinkNames = ({String habit, Unit unit, String locale, bool hour24});

/// A link in words. For a finding, [headline] says what goes together (never
/// why) and [detail] what it rests on; for a refusal, [headline] says what
/// was compared and [detail] why it is not shown.
class LinkWords {
  const LinkWords({required this.headline, required this.detail});

  final String headline;
  final String detail;
}

/// An outcome of the page's family that measures the same thing as a test's
/// subject by another route (Apple Health's State of Mind for the wheel's
/// pleasantness). The two are never merged or compared; a card of the test
/// says when the page's finding for the same habit agrees or disagrees.
///
/// [source] names that route as the card's line ends: "your State of Mind
/// logs in Apple Health". Both effects must run the same way round (higher
/// is more of the same thing) for the same [kind] a day later.
typedef LinkEcho = ({
  String subject,
  String metricId,
  InsightKind kind,
  String source,
});

/// One comparison of the streams family. Top-level functions only, since the
/// engine runs in another isolate and [linkTests] is a constant.
class LinkTest {
  const LinkTest({
    required this.id,
    required this.run,
    required this.words,
    this.echoes = const <LinkEcho>[],
  });

  /// Stable, dotted, led by its piece (`mood.after.use`): kept with the
  /// report and shown in the trace.
  final String id;

  /// Every link the test considered for the habits of [LinkContext.habitIds],
  /// unjudged: a refusal for too few days carries no p-value and so adds
  /// nothing to the family.
  final List<Link> Function(LinkContext context) run;

  /// The link in words, on the page's isolate.
  final LinkWords Function(Link link, LinkNames names) words;
  final List<LinkEcho> echoes;
}

/// What a [LinkTest] runs on.
class LinkContext {
  LinkContext({
    required this.uses,
    required this.streams,
    required this.outcomes,
    required this.from,
    required this.through,
    required this.hasHealth,
    this.skip = const <String>{},
    this.conditions = const <DayCondition>[],
    this.gates = const InsightGates(),
  });

  /// Every use, archived habits' included, so they can be held fixed.
  final List<HabitUse> uses;
  final InsightStreams streams;

  /// The page's outcomes (Health, reminders, training): to hold fixed or to
  /// time by ([sleepOnsetId]), never to test in this family.
  final OutcomeSeries outcomes;
  final DateTime from;

  /// The last whole day: today's use and today's streams are not over.
  final DateTime through;

  /// False when the run had no Health values at all: a test that needs one
  /// refuses as [LinkRefusal.needsHealth].
  final bool hasHealth;

  /// Archived habits: held fixed, never reported on.
  final Set<String> skip;
  final List<DayCondition> conditions;
  final InsightGates gates;

  late final DailyHabitSeries habits = DailyHabitSeries.fromUses(uses);

  /// The habits a test reports on, in a fixed order.
  late final List<String> habitIds =
      habits.habitIds.where((String id) => !skip.contains(id)).toList()..sort();
}
