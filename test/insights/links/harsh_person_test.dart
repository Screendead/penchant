import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/mood_links.dart';

import 'harsh_person.dart';
import 'synthetic_person.dart';

// The independent check's measurements (docs/design/mood/stage-2.md,
// section 9). It asserts nothing: it prints, for one case, each
// comparison's share of p-values under 0.05, how often Wine is shown a card,
// the mean difference fitted for Wine, and the share of people shown any
// card.
//
//   flutter test test/insights/links/harsh_person_test.dart \
//     --dart-define=AUDIT=moodDrivesUse --dart-define=AUDIT_PEOPLE=400 \
//     --dart-define=AUDIT_MOOD_ONLY=true

const String _scenario = String.fromEnvironment('AUDIT', defaultValue: 'null');
const int _people = int.fromEnvironment('AUDIT_PEOPLE', defaultValue: 40);
const int _seed = int.fromEnvironment('AUDIT_SEED', defaultValue: 7);
const bool _moodOnly = bool.fromEnvironment('AUDIT_MOOD_ONLY');
const String _only = String.fromEnvironment('AUDIT_ONLY');

const Map<String, Knobs> _scenarios = <String, Knobs>{
  'null': Knobs(),
  'mild': Knobs(carry: 0.6, regimes: false, missingNotRandom: false),
  'carry': Knobs(regimes: false, missingNotRandom: false),
  'regimes': Knobs(carry: 0.6, missingNotRandom: false),
  'missing': Knobs(carry: 0.6, regimes: false),
  'moodDrivesUse': Knobs(moodDrivesUse: 0.15),
  'moodDrivesUseMild': Knobs(
    carry: 0.6,
    regimes: false,
    missingNotRandom: false,
    moodDrivesUse: 0.15,
  ),
  'useLowersNext': Knobs(useLowersNext: 0.3),
  'useLowersNextSmall': Knobs(useLowersNext: 0.15),
  'useLowersNextMild': Knobs(
    carry: 0.6,
    regimes: false,
    missingNotRandom: false,
    useLowersNext: 0.3,
  ),
  'sameDayLift': Knobs(sameDayLift: 0.3),
  'sameDayLiftMorning': Knobs(sameDayLift: 0.3, firstGlassAt: 10 * 60),
  'nullMorning': Knobs(firstGlassAt: 10 * 60),
  'sameDayLiftEvening': Knobs(sameDayLift: 0.3, eveningAnswerOnUse: 1.6),
  'morningSkip': Knobs(morningSkipAfterUse: 0.8),
  'pour': Knobs(pourFeeling: 0.3),
  'pourOften': Knobs(pourFeeling: 0.3, pourAnswer: 0.6),
  'entryWhenGood': Knobs(entryWhenGood: true),
  'dayBeforeLow': Knobs(dayBeforeLow: 0.3),
  'eveningAnswer': Knobs(eveningAnswerOnUse: 1.6),
  'nullHourly': Knobs(checkInsPerDay: 12),
  'pourHourly': Knobs(checkInsPerDay: 12, pourFeeling: 0.3, pourAnswer: 0.6),
};

void main() {
  test('the harsher person, case $_scenario', () {
    final Knobs knobs = _scenarios[_scenario]!;
    final List<LinkTest> tests = _only.isNotEmpty
        ? <LinkTest>[for (final String id in _only.split(',')) linkTest(id)!]
        : _moodOnly
        ? moodLinkTests
        : linkTests;
    final Random r = Random(_seed);
    final Map<String, int> tested = <String, int>{}, under5 = <String, int>{};
    final Map<String, int> alone = <String, int>{}, together = <String, int>{};
    final Map<String, int> wine = <String, int>{};
    final Map<String, double> wineEffect = <String, double>{};
    final Map<String, int> wineFitted = <String, int>{};
    int any = 0;
    for (int p = 0; p < _people; p++) {
      final List<Link> links = runLinkTests(
        contextFor(harshPerson(r, knobs)),
        tests: tests,
      );
      for (final LinkTest t in tests) {
        final List<Link> own = <Link>[
          for (final Link l in links)
            if (l.test == t.id) l,
        ];
        for (final Link l in own) {
          final String key = '${l.test} ${l.subject}';
          if (l.pValue case final double pv) {
            tested[key] = (tested[key] ?? 0) + 1;
            if (pv < 0.05) under5[key] = (under5[key] ?? 0) + 1;
          }
        }
        if (judgeLinks(own).links.any((Link l) => l.found)) {
          alone[t.id] = (alone[t.id] ?? 0) + 1;
        }
      }
      final List<Link> judged = judgeLinks(links).links;
      if (judged.any((Link l) => l.found)) any++;
      for (final Link l in judged) {
        if (l.found) together[l.test] = (together[l.test] ?? 0) + 1;
        if (l.habitId != 'wine') continue;
        final String key = '${l.test} ${l.subject}';
        if (l.found) wine[key] = (wine[key] ?? 0) + 1;
        if (l.effect case final double effect) {
          wineEffect[key] = (wineEffect[key] ?? 0) + effect;
          wineFitted[key] = (wineFitted[key] ?? 0) + 1;
        }
      }
    }
    final StringBuffer out = StringBuffer()
      ..writeln('case $_scenario, people $_people, seed $_seed')
      ..writeln('people shown any card: ${any / _people}');
    for (final String key in tested.keys.toList()..sort()) {
      final int n = tested[key]!;
      final int? fitted = wineFitted[key];
      out.writeln(
        '  ${key.padRight(34)} p-values ${n.toString().padLeft(5)}  '
        'under 0.05 ${((under5[key] ?? 0) / n).toStringAsFixed(3)}  '
        'Wine cards ${((wine[key] ?? 0) / _people).toStringAsFixed(3)}  '
        'Wine mean difference '
        '${fitted == null ? '-' : (wineEffect[key]! / fitted).toStringAsFixed(3)}',
      );
    }
    for (final LinkTest t in tests) {
      out.writeln(
        '  ${t.id.padRight(34)} a card judged alone '
        '${((alone[t.id] ?? 0) / _people).toStringAsFixed(3)}  cards in the '
        'family ${together[t.id] ?? 0}',
      );
    }
    // ignore: avoid_print
    print(out);
  }, timeout: const Timeout(Duration(minutes: 30)));
}
