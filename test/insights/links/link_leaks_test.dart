import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/daily_series.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/from_journal.dart';
import 'package:tracker/insights/health_source.dart' as hs;
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/weekly_review.dart';
import 'package:tracker/insights/what_follows.dart';
import 'package:tracker/train/coach/shares.dart';
import 'package:tracker/train/coach/turn.dart' show CoachFinding;

import '../../insights_harness.dart';
import 'planted.dart';
import 'synthetic_person.dart';

// A finding of the streams family is worded for the Insights page and the
// trace alone. Until a stage words it for somewhere else, it reaches none of:
// the coach's "Insights findings" share, the weekly review and its words,
// the experiment card and suggestion, Ask, the Analyst's database, the
// letter.

// What takes Insights' findings, or sends something about the journal off
// the device, and so must not read the streams family.
const List<String> _mustNotRead = <String>[
  'lib/ask',
  'lib/analyst',
  'lib/letter',
  'lib/say_it',
  'lib/notes',
  'lib/claude',
  'lib/train/coach',
  'lib/insights/weekly_review.dart',
  'lib/insights/weekly_words.dart',
  'lib/insights/weekly_words_setting.dart',
  'lib/providers/weekly_review_provider.dart',
  'lib/weekly_review_page.dart',
  'lib/insights/experiment.dart',
  'lib/insights/experiment_copy.dart',
  'lib/providers/experiment_provider.dart',
  'lib/experiment_page.dart',
  'lib/widgets/experiment_widgets.dart',
];

Iterable<File> _dartFiles(String path) sync* {
  if (FileSystemEntity.isFileSync(path)) {
    yield File(path);
  } else if (FileSystemEntity.isDirectorySync(path)) {
    yield* Directory(path)
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'));
  }
}

void main() {
  test('with a link found for every habit, the coach, the week and the '
      'experiments see exactly what they saw without it', () {
    final ({List<ViceActivity> activities, List<hs.DailyOutcome> health}) j =
        insightsJournal();
    InsightsInput input({required bool streams}) => InsightsInput.from(
      activities: j.activities,
      health: j.health,
      today: insightsToday,
      streams: streams ? syntheticPerson(Random(5)).streams : null,
    );
    final InsightsReport without = computeInsights(input(streams: false));
    final InsightsReport withLinks = computeInsights(
      input(streams: true),
      tests: const <LinkTest>[plantedTest],
    );
    expect(withLinks.streams!.links.where((Link l) => l.found), isNotEmpty);
    expect(without.findings, isNotEmpty);

    // The coach's share, in Insights' own words.
    List<String> coach(InsightsReport r) => <String>[
      for (final CoachFinding f in coachFindings(r.findings, insightsVices))
        '${f.habit}|${f.outcome}|${f.kind}|${f.effect}|${f.statement}',
    ];
    expect(coach(withLinks), coach(without));
    expect(coach(withLinks), isNotEmpty);
    expect(coach(withLinks).join().contains(plantedSubject), isFalse);

    // The week's changed findings, which the weekly words are worded from.
    List<String> week(InsightsReport r) {
      final InsightChanges changes = insightChanges(
        const InsightsReport(findings: [], refused: []),
        r,
      );
      return <String>[
        for (final InsightCard c in changes.started)
          '${c.habitId}|${c.family}|${c.headline.metricId}',
      ];
    }

    expect(week(withLinks), week(without));
    expect(week(withLinks), isNotEmpty);

    // Every plan a card or the suggestion could offer.
    final DailyHabitSeries habits = DailyHabitSeries.fromUses(
      habitUsesFrom(j.activities),
    );
    List<String> offers(InsightsReport r) => <String>[
      for (final ({HabitFinding finding, ExperimentOffer offer}) o
          in experimentOffers(
            r,
            habits,
            today: insightsToday,
            live: const <String>{'coffee', 'tea', 'water'},
          ))
        '${o.finding.habitId}|${o.finding.metricId}|${o.offer.idea?.key}',
    ];
    expect(offers(withLinks), offers(without));
    expect(offers(withLinks), isNotEmpty);
  });

  test('nothing that words findings elsewhere, or sends the journal '
      'anywhere, reads the streams family', () {
    final List<String> reads = <String>[];
    int scanned = 0;
    for (final String path in _mustNotRead) {
      final List<File> files = _dartFiles(path).toList();
      expect(files, isNotEmpty, reason: '$path is gone: name where it went');
      for (final File f in files) {
        scanned++;
        final String source = f.readAsStringSync();
        if (source.contains('insights/links/') ||
            source.contains('.streams') ||
            source.contains('StreamsReport') ||
            source.contains('InsightStreams')) {
          reads.add(f.path);
        }
      }
    }
    expect(scanned, greaterThan(40));
    expect(reads, isEmpty);
  });
}
