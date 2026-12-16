// The streams family: every registered comparison run on one context and
// judged together, apart from the page's family
// (docs/design/mood/stage-2.md, "The family").

import 'package:tracker/insights/insights_recorder.dart';
import 'package:tracker/insights/links/body_links.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/mood_links.dart';
import 'package:tracker/insights/links/mood_moments.dart';
import 'package:tracker/insights/links/urge_links.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart';

/// Every comparison of the streams family, in the order they run. A piece
/// adds to its own list, in its own file.
const List<LinkTest> linkTests = <LinkTest>[
  ...moodLinkTests,
  ...bodyLinkTests,
  ...urgeLinkTests,
];

/// The test called [id]; null for an id this build does not know (a report
/// kept by a later one).
/// Comparisons run and judged in the family, so every other link's
/// false-discovery line is as it would be with them shown, but never put on
/// the page, neither as a card nor among what is not shown. `mood.at.entry`
/// stays here until its model corrects for prompts left unanswered (Jack,
/// 2026-12-16).
const Set<String> hiddenLinkTests = <String>{moodAtEntryId};

LinkTest? linkTest(String id, {List<LinkTest> tests = linkTests}) {
  for (final LinkTest t in tests) {
    if (t.id == id) return t;
  }
  return null;
}

/// What Apple Health would have to give for one of the page's comparisons to
/// run.
enum HealthNeed {
  /// A day's values: sleep, heart, activity, State of Mind.
  dailyValues,

  /// Heart rate through the day, and when the person woke.
  heartRateAndWaking,
}

/// One of the page's comparisons a run without Health values did not make.
typedef Unavailable = ({String comparison, HealthNeed need});

/// The page's comparisons that rest on Apple Health, as the trace names
/// their stages. Each is left out of a run with no Health values, with its
/// reason, rather than run on nothing.
const List<Unavailable> needsHealth = <Unavailable>[
  (comparison: 'dayAfter', need: HealthNeed.dailyValues),
  (comparison: 'hoursAfter', need: HealthNeed.heartRateAndWaking),
  (comparison: 'beforeUse', need: HealthNeed.dailyValues),
  (comparison: 'hourBefore', need: HealthNeed.heartRateAndWaking),
  (comparison: 'recovery', need: HealthNeed.dailyValues),
  (comparison: 'payoff', need: HealthNeed.dailyValues),
  (comparison: 'shifts', need: HealthNeed.dailyValues),
];

/// What a run made of the streams family.
class StreamsReport {
  const StreamsReport({
    required this.links,
    this.cutoff,
    this.unavailable = const <Unavailable>[],
  });

  /// Every link considered, judged, in the order the tests gave them:
  /// findings and refusals.
  final List<Link> links;

  /// The p-value under which a link passed the family's false-discovery
  /// step; null when none did.
  final double? cutoff;

  /// The page's comparisons this run left out for want of Health values;
  /// empty when it had some.
  final List<Unavailable> unavailable;

  /// How many comparisons the family's false-discovery step judged.
  int get tested => links.where((Link l) => l.pValue != null).length;
}

/// Each of [tests] run on [context], unjudged. A link for a habit in
/// [LinkContext.skip] is dropped: an archived habit is never reported on, so
/// its comparisons are not counted.
List<Link> runLinkTests(
  LinkContext context, {
  List<LinkTest> tests = linkTests,
}) => <Link>[
  for (final LinkTest test in tests)
    for (final Link link in insightsStage(
      'streams.${test.id}',
      () => test.run(context),
    ))
      if (!context.skip.contains(link.habitId)) _whole(link, test),
];

// A finding must carry what the family step and the card read; one that
// does not is a refusal, never a card without a size.
Link _whole(Link link, LinkTest test) {
  assert(link.test == test.id, '${test.id} returned a link of ${link.test}');
  final double? floor = link.floor;
  final bool sized =
      link.effect != null &&
      link.pValue != null &&
      floor != null &&
      floor > 0 &&
      floor.isFinite;
  assert(sized || !link.found, '${test.id} found a link with no size');
  return sized || !link.found ? link : link.refused(LinkRefusal.withinNoise);
}

/// [links] judged as one family, alone: a finding that fails
/// Benjamini-Hochberg at [InsightGates.falseDiscoveryRate] over every link
/// with a p-value is refused as [LinkRefusal.chance], then one under its
/// floor ([Link.size] below 1) as [LinkRefusal.tooSmall]. A fitted link that
/// was refused for its noise still counts as a comparison made.
({List<Link> links, double? cutoff}) judgeLinks(
  List<Link> links, {
  InsightGates gates = const InsightGates(),
}) {
  final List<double> ps = <double>[for (final Link l in links) ?l.pValue];
  final List<bool> kept = benjaminiHochberg(ps, gates.falseDiscoveryRate);
  int k = 0;
  return (
    links: <Link>[
      for (final Link l in links)
        if (l.pValue == null)
          l
        else if ((kept[k++], l.found) case (final bool pass, true))
          !pass
              ? l.refused(LinkRefusal.chance)
              : l.size < 1
              ? l.refused(LinkRefusal.tooSmall)
              : l
        else
          l,
    ],
    cutoff: benjaminiHochbergLine(ps, gates.falseDiscoveryRate),
  );
}

/// The streams family for [context]: [tests] run, then judged together. A
/// context with no Health values ([LinkContext.hasHealth]) also lists what
/// the page's family left out for want of them.
StreamsReport streamsReport(
  LinkContext context, {
  List<LinkTest> tests = linkTests,
}) {
  final List<Link> unjudged = runLinkTests(context, tests: tests);
  final ({List<Link> links, double? cutoff}) judged = insightsStage(
    'streams.judge',
    () => judgeLinks(unjudged, gates: context.gates),
  );
  return StreamsReport(
    links: judged.links,
    cutoff: judged.cutoff,
    unavailable: context.hasHealth ? const <Unavailable>[] : needsHealth,
  );
}

/// The findings among [links], the largest by [Link.size] first.
List<Link> linkCards(List<Link> links) =>
    <Link>[
      for (final Link l in links)
        if (l.found) l,
    ]..sort((Link a, Link b) {
      final int bySize = b.size.compareTo(a.size);
      if (bySize != 0) return bySize;
      final int byTest = a.test.compareTo(b.test);
      if (byTest != 0) return byTest;
      final int byHabit = a.habitId.compareTo(b.habitId);
      return byHabit != 0 ? byHabit : a.subject.compareTo(b.subject);
    });
