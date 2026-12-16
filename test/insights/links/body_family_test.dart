import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/insights/links/body_links.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';

import 'body_support.dart';
import 'synthetic_person.dart';

// The ten food, training and weight comparisons judged together, as a
// family of their own, on made-up people with no link and with nights from
// Apple Health so that all ten run. Necessary, not sufficient: the streams
// family whole is link_family_null_test.dart's to measure.

void main() {
  test('every comparison has words under its own id, and the ten are '
      'registered', () {
    expect(bodyLinkTests, hasLength(10));
    expect(
      bodyLinkTests.map((LinkTest t) => t.id).toSet(),
      hasLength(bodyLinkTests.length),
    );
    for (final LinkTest t in bodyLinkTests) {
      expect(linkTest(t.id), same(t));
    }
  });

  test('with no link, the ten together show a card to at most one person '
      'in ten', () {
    final Random r = Random(20261226);
    const int people = 400;
    int withCard = 0, tested = 0, under5 = 0, found = 0;
    final Map<String, int> byTest = <String, int>{};
    for (int p = 0; p < people; p++) {
      final SyntheticPerson person = syntheticPerson(r);
      final StreamsReport report = streamsReport(
        contextFor(person, outcomes: nights(person, r)),
        tests: bodyLinkTests,
      );
      for (final Link l in report.links) {
        if (l.pValue case final double pValue) {
          tested++;
          if (pValue < 0.05) under5++;
        }
        if (l.found) {
          found++;
          byTest[l.test] = (byTest[l.test] ?? 0) + 1;
        }
      }
      if (report.links.any((Link l) => l.found)) withCard++;
    }
    // ignore: avoid_print
    print(
      'the ten together: people $people, p-values $tested, under 5% '
      '${(under5 / tested).toStringAsFixed(4)}, cards $found by test '
      '$byTest, people with a card ${withCard / people}',
    );
    expect(tested, greaterThan(people * 15));
    expect(under5 / tested, lessThan(0.06));
    expect(withCard / people, lessThanOrEqualTo(0.1));
  });
}
