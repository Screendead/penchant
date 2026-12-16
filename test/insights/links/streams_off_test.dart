import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/insights/insights_report.dart';
import 'package:tracker/insights/insights_timing.dart';
import 'package:tracker/insights/insights_trace.dart';
import 'package:tracker/insights/links/link.dart';
import 'package:tracker/insights/links/link_family.dart';
import 'package:tracker/insights/links/link_streams.dart';
import 'package:tracker/insights/report_codec.dart';
import 'package:tracker/mood/mood_preview.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_streams_provider.dart';

import '../../insights_harness.dart';
import 'planted.dart';
import 'synthetic_person.dart';

// The Mood switch off is Insights as it was before the streams family: the
// same report, the same family for its false-discovery step, and no run (nor
// any read of the journal) without Health values. With it on, the page's
// family is still that family, to the byte.

class _MoodOn extends MoodPreview {
  @override
  bool build() => true;
}

Map<String, Object?> _reportJson(
  InsightsReport report,
  List<DailyOutcome> health,
) =>
    (jsonDecode(
              utf8.decode(
                encodeInsightsView((
                  health: HealthReady(health),
                  result: InsightsComputed(report),
                  hoursPending: false,
                  updating: false,
                ))!,
              ),
            )
            as Map<String, Object?>)['report']!
        as Map<String, Object?>;

Map<String, Object?> _traceJson(InsightsInput input, List<LinkTest> tests) =>
    insightsTraceJson(
      traceInsights(input, tests: tests),
      names: TraceNames(habitOrder: const <String>['coffee', 'tea', 'water']),
      full: true,
    );

Future<InsightsView> _settled(ProviderContainer container) async {
  final ProviderSubscription<AsyncValue<InsightsView>> sub = container.listen(
    insightsProvider,
    (_, _) {},
  );
  addTearDown(sub.close);
  for (int i = 0; i < 400; i++) {
    final InsightsView? view = container.read(insightsProvider).value;
    if (view != null && !view.updating && !view.hoursPending) {
      // A view with no report is settled once Health has answered.
      if (view.result != null || view.health is! HealthReady) return view;
      if ((view.health as HealthReady).values.isEmpty) {
        await Future<void>.delayed(Duration.zero);
        if (identical(container.read(insightsProvider).value, view)) {
          return view;
        }
      }
    }
    await Future<void>.delayed(Duration.zero);
  }
  fail('Insights never settled');
}

void main() {
  setUp(() {
    insightsTimingLog = (_) {};
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });
  tearDown(() => insightsTimingLog = debugPrint);

  for (final int seed in <int>[7, 8, 9]) {
    test('the page’s family is the same with and without the streams '
        'family, seed $seed', () {
      final ({List<ViceActivity> activities, List<DailyOutcome> health}) j =
          insightsJournal(seed: seed);
      final InsightStreams streams = syntheticPerson(Random(seed)).streams;
      InsightsInput input(InsightStreams? s) => InsightsInput.from(
        activities: j.activities,
        health: j.health,
        today: insightsToday,
        streams: s,
      );
      final InsightsReport off = computeInsights(input(null));
      final InsightsReport on = computeInsights(
        input(streams),
        tests: const <LinkTest>[plantedTest],
      );
      expect(off.streams, isNull);
      expect(on.streams!.links.where((Link l) => l.found), hasLength(3));
      expect(on.streams!.unavailable, isEmpty);
      expect(off.findings, isNotEmpty);

      final Map<String, Object?> offJson = _reportJson(off, j.health);
      final Map<String, Object?> onJson = _reportJson(on, j.health);
      expect(offJson.remove('streams'), isNull);
      expect(onJson.remove('streams'), isNotNull);
      expect(jsonEncode(onJson), jsonEncode(offJson));

      final Map<String, Object?> offTrace = _traceJson(
        input(null),
        const <LinkTest>[plantedTest],
      );
      final Map<String, Object?> onTrace = _traceJson(
        input(streams),
        const <LinkTest>[plantedTest],
      );
      expect(offTrace.containsKey('streams'), isFalse);
      final Map<String, Object?> family =
          onTrace['streams']! as Map<String, Object?>;
      expect((family['falseDiscovery']! as Map<String, Object?>)['family'], 3);
      // The page's false-discovery step: its size, each family's count, the
      // line and how many it kept.
      for (final String key in <String>[
        'falseDiscovery',
        'comparisons',
        'families',
        'report',
      ]) {
        expect(
          jsonEncode(onTrace[key]),
          jsonEncode(offTrace[key]),
          reason: key,
        );
      }
    });
  }

  group('with no Health values', () {
    ({ProviderContainer container, List<int> opened}) app({
      required bool mood,
      required bool connected,
      InsightStreams? streams,
    }) {
      final List<int> opened = <int>[];
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          ...insightsOverrides(
            health: FakeHealthSource(),
            onJournalOpened: () => opened.add(1),
          ),
          healthConnectedProvider.overrideWith((ref) async => connected),
          calendarSourceProvider.overrideWithValue(null),
          if (mood) moodPreviewProvider.overrideWith(_MoodOn.new),
          if (streams != null)
            insightStreamsProvider.overrideWith(
              (ref, journal) => AsyncData<InsightStreams?>(streams),
            ),
        ],
      );
      addTearDown(container.dispose);
      return (container: container, opened: opened);
    }

    for (final bool connected in <bool>[false, true]) {
      test('the switch off makes no report and never opens the journal, '
          'Health ${connected ? 'empty' : 'not connected'}', () async {
        final ({ProviderContainer container, List<int> opened}) a = app(
          mood: false,
          connected: connected,
        );
        final InsightsView view = await _settled(a.container);
        expect(view.result, isNull);
        expect(
          view.health,
          connected ? isA<HealthReady>() : isA<HealthNotConnected>(),
        );
        expect(a.opened, isEmpty);
        // Nothing of the streams family is read: its provider answers null
        // from the switch alone.
        expect(
          a.container
              .read(insightStreamsProvider(const <ViceActivity>[]))
              .value,
          isNull,
        );
      });

      test(
        'the switch on runs the journal’s own comparisons and says what '
        'needs Health, Health ${connected ? 'empty' : 'not connected'}',
        () async {
          final ({ProviderContainer container, List<int> opened}) a = app(
            mood: true,
            connected: connected,
            streams: syntheticPerson(Random(3), days: 40).streams,
          );
          final InsightsView view = await _settled(a.container);
          final InsightsReport report =
              (view.result! as InsightsComputed).report;
          expect(a.opened, isNotEmpty);
          expect(view.hoursPending, isFalse);
          // Nothing of the page's family that rests on Health ran on nothing.
          expect(report.findings, isEmpty);
          expect(report.beforeUse, isEmpty);
          expect(report.recovery, isEmpty);
          expect(report.hoursAfterChecks, 0);
          expect(report.streams!.unavailable, needsHealth);
        },
      );
    }

    test('a locked phone and the Mac stay as they are with the switch on', () {
      expect(
        insightsRunsOnJournalAlone(const HealthLocked(), mood: true),
        isFalse,
      );
      expect(
        insightsRunsOnJournalAlone(const HealthFailed(), mood: true),
        isFalse,
      );
      expect(
        insightsRunsOnJournalAlone(const HealthOnIPhone(), mood: true),
        isFalse,
      );
      expect(
        insightsRunsOnJournalAlone(const HealthNotConnected(), mood: false),
        isFalse,
      );
    });

    test('a failed read keeps its message with the switch on', () async {
      final List<int> opened = <int>[];
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          ...insightsOverrides(
            health: FakeHealthSource(
              failure: PlatformException(code: healthDatabaseInaccessible),
            ),
            onJournalOpened: () => opened.add(1),
          ),
          healthConnectedProvider.overrideWith((ref) async => true),
          moodPreviewProvider.overrideWith(_MoodOn.new),
        ],
      );
      addTearDown(container.dispose);
      final InsightsView view = await _settled(container);
      expect(view.health, isA<HealthLocked>());
      expect(view.result, isNull);
      expect(opened, isEmpty);
    });
  });
}
