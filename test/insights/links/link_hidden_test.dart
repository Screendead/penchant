import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/mood_after.dart';
import 'package:tracker/insights/links/mood_moments.dart';
import 'package:tracker/widgets/link_cards.dart';

import '../../fakes.dart';

LinkWords _words(Link l, LinkNames n) =>
    LinkWords(headline: l.test, detail: n.habit);

const List<LinkTest> _tests = <LinkTest>[
  LinkTest(id: moodAfterUseId, run: _none, words: _words),
  LinkTest(id: moodAtEntryId, run: _none, words: _words),
];

List<Link> _none(LinkContext _) => const <Link>[];

Link _link(String test, {LinkRefusal? refusal}) => Link(
  test: test,
  habitId: 'wine',
  subject: 'valence',
  direction: LinkDirection.beforeHabit,
  units: 60,
  exposed: 30,
  effect: 0.4,
  pValue: 0.001,
  floor: 0.1,
  refusal: refusal,
);

void main() {
  test('mood at a habit’s entries is judged in the family but never shown', () {
    expect(linkTest(moodAtEntryId), isNotNull);
    final StreamsView view = StreamsView(
      InsightsReport(
        findings: const [],
        refused: const [],
        streams: StreamsReport(
          links: <Link>[
            _link(moodAfterUseId),
            _link(moodAtEntryId),
            _link(moodAtEntryId, refusal: LinkRefusal.tooFewDays),
          ],
        ),
      ),
      <Vice>[fakeVice('wine')],
      hour24: true,
      tests: _tests,
    );
    expect(
      <String>[for (final l in view.found) l.link.test],
      <String>[moodAfterUseId],
    );
    expect(view.refused, isEmpty);
  });
}
