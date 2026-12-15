import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/diag_sections.dart';
import 'package:tracker/diagnostics/diag_share.dart';
import 'package:tracker/diagnostics/diag_values.dart';
import 'package:tracker/diagnostics/full_sections.dart';
import 'package:tracker/diagnostics/insights_capture.dart';
import 'package:tracker/insights/after_event.dart';
import 'package:tracker/insights/calendar_source.dart';
import 'package:tracker/insights/experiment.dart';
import 'package:tracker/insights/experiment_file.dart';
import 'package:tracker/insights/health_source.dart';
import 'package:tracker/providers/account_provider.dart';
import 'package:tracker/providers/calendar_provider.dart';
import 'package:tracker/providers/experiment_provider.dart';
import 'package:tracker/providers/insights_provider.dart';
import 'package:tracker/providers/insights_session.dart';
import 'package:tracker/providers/package_info_provider.dart';

import '../tools/debug-bundle/bundle_loader.dart';
import '../tools/debug-bundle/replay.dart';
import 'fake_account.dart';
import 'fakes.dart';
import 'insights/hours_after_synthetic.dart';
import 'insights_harness.dart';

class _Calendar implements CalendarSource {
  _Calendar(this.held);

  final List<CalendarEvent> held;

  @override
  Future<CalendarAccess> access() async => CalendarAccess.full;

  @override
  Future<bool> requestAccess() async => true;

  @override
  Future<List<CalendarEvent>> events(DateTime start, DateTime end) async => [
    for (final CalendarEvent e in held)
      if (!e.start.isBefore(start) && e.start.isBefore(end)) e,
  ];
}

class _MemoryExperimentFile implements ExperimentFile {
  ExperimentStore store = ExperimentStore.empty;

  @override
  String get uid => ownerID;

  @override
  Future<ExperimentStore> load() async => store;

  @override
  Future<void> save(ExperimentStore next) async => store = next;
}

final List<Vice> _vices = <Vice>[
  ...insightsVices.where((Vice v) => v.id != 'water'),
  fakeVice('water', name: 'Water', archived: true),
];

Map<String, Object?> _viceDoc(Vice v) => <String, Object?>{
  'ownerID': ownerID,
  'createdAt': v.createdAt,
  'archived': v.archived,
  'name': v.name,
  'unit': v.unit.name,
};

Map<String, Object?> _activityDoc(ViceActivity a) => <String, Object?>{
  'ownerID': ownerID,
  'viceID': a.viceID,
  'quantity': a.quantity,
  'createdAt': a.createdAt,
  'triggers': a.triggers,
};

/// A seeded app: a journal and Health with a link in them, time-of-day
/// samples, calendar events and an archived habit; the data documents as
/// the export opens them, one of which would not open.
({ProviderContainer container, FakeAccount account, List<ViceActivity> journal})
_app() {
  final ({List<ViceActivity> activities, List<DailyOutcome> health}) j =
      insightsJournal();
  final List<ViceActivity> journal = <ViceActivity>[
    // Coffee in the evening, so "none from 18:00" would change its days and
    // the experiment suggestion has a plan to offer.
    for (final ViceActivity a in j.activities)
      a.viceID == 'coffee'
          ? fakeActivity(
              'coffee',
              a.quantity,
              a.createdAt.toDate().add(const Duration(hours: 10)),
            )
          : a,
    // A use the evening before today, for Today's totals.
    fakeActivity(
      'coffee',
      3,
      addDays(insightsToday, -1).add(const Duration(hours: 20)),
    ),
  ];
  final Synthetic hours = insightsHoursYear();
  final FakeAccount account = FakeAccount()
    ..opened = <String, List<StoredDocument>>{
      'vices': <StoredDocument>[
        for (final Vice v in _vices) (id: v.id, data: _viceDoc(v)),
      ],
      'activities': <StoredDocument>[
        for (final ViceActivity a in journal) (id: a.id, data: _activityDoc(a)),
        (
          id: 'locked',
          data: <String, dynamic>{
            'ownerID': ownerID,
            'viceID': 'tea',
            'quantity': 1,
            'createdAt': Timestamp.fromDate(insightsToday),
            'sealed': Blob(Uint8List.fromList(List<int>.filled(40, 9))),
          },
        ),
      ],
    };
  final ProviderContainer container = ProviderContainer(
    overrides: [
      ...insightsOverrides(
        health: FakeHealthSource(
          read: HealthValues(j.health),
          sampleData: <HealthSampleMetric, List<HealthSample>>{
            for (final HealthSampleMetric m in HealthSampleMetric.values)
              if (hours.samples[m.id] case final List<HealthSample> list)
                m: list,
          },
        ),
        activities: AsyncData<List<ViceActivity>>(journal),
        vices: AsyncData<List<Vice>>(_vices),
        uid: (Ref ref) => ownerID,
      ),
      healthConnectedProvider.overrideWith((ref) async => true),
      calendarSourceProvider.overrideWithValue(
        _Calendar(<CalendarEvent>[
          for (int back = 1; back < 100; back += 2)
            CalendarEvent(
              addDays(insightsToday, -back).add(const Duration(hours: 14)),
              addDays(insightsToday, -back).add(const Duration(hours: 15)),
              attendees: back % 3,
            ),
        ]),
      ),
      experimentFileProvider.overrideWithValue(_MemoryExperimentFile()),
      accountProvider.overrideWithValue(account),
      packageInfoProvider.overrideWith(
        (ref) async => PackageInfo(
          appName: 'Penchant',
          packageName: 'penchant',
          version: '1.0.0',
          buildNumber: '7',
        ),
      ),
      diagSectionsProvider.overrideWithValue(fullSections),
    ],
  );
  addTearDown(container.dispose);
  return (container: container, account: account, journal: journal);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'theme': 'paper',
      'healthConnected': true,
    });
  });

  test('a Full bundle replays on the Mac to the report the app made', () async {
    final app = _app();
    diagKeepCoachRequest(ownerID, <String, Object?>{
      'text': 'hello',
      'photos': <Object?>[
        <String, Object?>{'id': 'p1', 'data': 'QUFBQUJCQkI='},
      ],
    });

    // Insights was not opened: the section opens it and waits for the run.
    final String text = (await collectDiagBundle(
      app.container,
      DiagScope.full,
    )).encode();
    final (EngineInputs, InsightsComputed) made = app.container
        .read(insightsSessionProvider)!
        .lastComputed!;
    expect(made.$1.samples, isNotEmpty);
    expect(made.$1.events, isNotEmpty);
    expect(made.$1.archived, 'water');

    final LoadedBundle b = LoadedBundle.decode(text);
    expect(b.failedSections, isEmpty);

    // What the engine was given comes back whole.
    final EngineInputs inputs = b.engineInputs!;
    expect(inputs, made.$1);
    expect(
      jsonDecode(jsonEncode(engineInputsOut(inputs))),
      jsonDecode(jsonEncode(engineInputsOut(made.$1))),
    );

    // The phone's report is the app's, and the replay makes it again.
    expect(
      b.phoneReport,
      jsonDecode(jsonEncode(insightsReportOut(made.$1, made.$2))),
    );
    final InsightsReplay replay = replayInsights(b)!;
    expect(replay.result.report.findings, isNotEmpty);
    expect(jsonDiff(b.phoneReport, replay.json), isEmpty);

    // So does the experiment it would suggest.
    expect(b.phoneSuggestion, isNotNull);
    final ExperimentSuggestion? suggested = await replaySuggestion(b, replay);
    expect(suggested?.idea.key, b.phoneSuggestion!['key']);
    expect(suggested?.weeks, b.phoneSuggestion!['weeks']);

    // The documents parse as the app parses them; the one that would not
    // open stays locked.
    expect(b.vices!.map((Vice v) => v.id), _vices.map((Vice v) => v.id));
    expect(b.vices!.singleWhere((Vice v) => v.id == 'water').archived, isTrue);
    expect(b.activities, hasLength(app.journal.length + 1));
    expect(b.activities!.where((ViceActivity a) => a.locked), hasLength(1));
    final DateTime yesterday = addDays(insightsToday, -1);
    num expected(String id) => <num>[
      for (final ViceActivity a in app.journal)
        if (a.viceID == id && startOfDay(a.createdAt.toDate()) == yesterday)
          a.measure,
    ].fold<num>(0, (num s, num x) => s + x);
    expect(replayDayTotals(b.vices!, b.activities!, yesterday), <String, num>{
      'coffee': expected('coffee'),
      'tea': expected('tea'),
    });

    // The coach's request, without a photo's bytes.
    expect(b.coachRequest!['text'], 'hello');
    expect(text, isNot(contains('QUFBQUJCQkI=')));
    expect(b.settings, containsPair('theme', 'paper'));

    // And the report for the console says the same.
    final String report = await describeReplay(b);
    expect(report, contains('Same report as the phone.'));
  });

  test('a State only bundle holds no Full section', () async {
    final ProviderContainer container = ProviderContainer(
      overrides: [
        packageInfoProvider.overrideWith(
          (ref) async => PackageInfo(
            appName: 'Penchant',
            packageName: 'penchant',
            version: '1.0.0',
            buildNumber: '7',
          ),
        ),
        diagSectionsProvider.overrideWithValue(<DiagSection>[
          DiagSection(id: 'build', collect: (_) async => 1),
          ...fullSections,
        ]),
      ],
    );
    addTearDown(container.dispose);
    final DiagBundle state = await collectDiagBundle(
      container,
      DiagScope.state,
    );
    expect(state.sections.keys, <String>['build']);
    expect(
      diagSections.where((DiagSection s) => s.id.startsWith(diagFullPrefix)),
      everyElement(
        isA<DiagSection>().having((s) => s.scope, 'scope', DiagScope.full),
      ),
    );
    expect(
      diagSections
          .where((DiagSection s) => s.scope == DiagScope.full)
          .every((DiagSection s) => s.id.startsWith(diagFullPrefix)),
      isTrue,
    );
  });

  test('stored values come back as the types they were', () {
    final Map<String, Object?> doc = <String, Object?>{
      'createdAt': Timestamp(1700000000, 123456789),
      'sealed': Blob(Uint8List.fromList(<int>[1, 2, 3])),
      'at': GeoPoint(51.5, -0.1),
      'local': DateTime(2026, 12, 15, 9, 30),
      'utc': DateTime.utc(2026, 12, 15),
      'nan': double.nan,
      'tagLike': <String, Object?>{r'$ts': 'not a time'},
      'nested': <Object?>[
        1,
        2.5,
        'x',
        null,
        <String, Object?>{'a': true},
      ],
    };
    final ({String id, Map<String, dynamic> data}) back = diagDocumentIn(
      jsonDecode(jsonEncode(diagDocumentOut('d', doc))),
    )!;
    expect(back.id, 'd');
    expect(back.data['createdAt'], Timestamp(1700000000, 123456789));
    expect((back.data['sealed'] as Blob).bytes, <int>[1, 2, 3]);
    expect(back.data['at'], GeoPoint(51.5, -0.1));
    expect(back.data['local'], DateTime(2026, 12, 15, 9, 30));
    expect((back.data['utc'] as DateTime).isUtc, isTrue);
    expect((back.data['nan'] as double).isNaN, isTrue);
    expect(back.data['tagLike'], <String, Object?>{r'$ts': 'not a time'});
    expect(back.data['nested'], doc['nested']);
  });

  test('a staged bundle is removed once shared and at the next send', () async {
    final Directory temp = await Directory.systemTemp.createTemp('diag-share');
    addTearDown(() => temp.delete(recursive: true));
    final DiagBundleFiles files = DiagBundleFiles(temp: () async => temp);
    final String first = await files.stage('a.json', '{}');
    expect(File(first).readAsStringSync(), '{}');
    final String second = await files.stage('b.json', '[]');
    expect(File(first).existsSync(), isFalse);
    await files.sweep();
    expect(File(second).existsSync(), isFalse);
  });
}
