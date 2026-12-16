import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_copy.dart';
import 'package:tracker/insights/stats.dart';
import 'package:tracker/insights/what_follows.dart' show InsightKind;

// A comparison of the streams family that finds something for every habit
// whatever the data, for tests of what carries a link and what must not.

const String plantedSubject = 'planted-subject';
const String plantedHeadline = 'Planted: goes with';

List<Link> _run(LinkContext c) => <Link>[
  for (final String id in c.habitIds) ...<Link>[
    Link(
      test: 'planted.found',
      habitId: id,
      subject: plantedSubject,
      direction: LinkDirection.afterHabit,
      units: 60,
      exposed: 30,
      effect: 2,
      interval: const Interval(1, 3),
      pValue: 1e-6,
      floor: 0.5,
      figures: const <String, double>{'withMean': 5, 'withoutMean': 3},
    ),
    Link(
      test: 'planted.found',
      habitId: id,
      subject: 'planted-thin',
      direction: LinkDirection.sameDay,
      units: 4,
      exposed: 1,
      refusal: LinkRefusal.tooFewDays,
    ),
  ],
];

LinkWords _words(Link link, LinkNames names) => link.found
    ? LinkWords(
        headline: '$plantedHeadline ${names.habit}.',
        detail: 'Over ${link.units} days.',
      )
    : LinkWords(
        headline: 'Planted against ${names.habit}',
        detail: linkRefusalReason(link, need: 14),
      );

const LinkTest plantedTest = LinkTest(
  id: 'planted.found',
  run: _run,
  words: _words,
  echoes: <LinkEcho>[
    (
      subject: plantedSubject,
      metricId: 'sleepDeep',
      kind: InsightKind.use,
      source: 'the planted echo',
    ),
  ],
);
