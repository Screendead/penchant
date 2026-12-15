import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:tracker/diagnostics/diag_bundle.dart';
import 'package:tracker/diagnostics/diag_sections.dart';
import 'package:tracker/diagnostics/state_sections.dart';
import 'package:tracker/insights/health_sync.dart';
import 'package:tracker/providers/package_info_provider.dart';

void main() {
  test('names the file by build, local time and scope', () {
    expect(
      diagBundleFileName(
        build: '212',
        at: DateTime(2026, 12, 15, 9, 5),
        scope: DiagScope.state,
      ),
      'penchant-debug-212-20261215-0905-state.json',
    );
    expect(
      diagBundleFileName(
        build: '../x y',
        at: DateTime(2026, 1, 2, 23, 59),
        scope: DiagScope.full,
      ),
      'penchant-debug-..xy-20260102-2359-full.json',
    );
  });

  test('a bundle survives its JSON, and a newer schema is refused', () {
    final DiagBundle b = DiagBundle(
      version: '0.2.0',
      build: '212',
      os: 'iOS',
      osVersion: '26.1',
      createdAt: DateTime.utc(2026, 12, 15, 9),
      scope: DiagScope.state,
      sections: <String, Object?>{
        'build': <String, Object?>{'mode': 'release'},
      },
    );
    final DiagBundle back = DiagBundle.decode(b.encode());
    expect(back.toJson(), b.toJson());
    expect(
      () => DiagBundle.decode(
        b.encode().replaceFirst(
          '"schemaVersion": $diagBundleSchemaVersion',
          '"schemaVersion": ${diagBundleSchemaVersion + 1}',
        ),
      ),
      throwsFormatException,
    );
  });

  test(
    'collects the scope\'s sections; one that fails says only its type',
    () async {
      Future<Object?> fails(DiagContext c) async =>
          throw StateError('a message with words in it');
      final ProviderContainer container = ProviderContainer(
        overrides: <Override>[
          packageInfoProvider.overrideWith(
            (ref) async => PackageInfo(
              appName: 'Penchant',
              packageName: 'penchant',
              version: '0.2.0',
              buildNumber: '212',
            ),
          ),
          diagSectionsProvider.overrideWithValue(<DiagSection>[
            DiagSection(id: 'one', collect: (DiagContext c) async => 1),
            DiagSection(id: 'broken', collect: fails),
            DiagSection(
              id: 'journal',
              scope: DiagScope.full,
              collect: (DiagContext c) async => 'opened',
            ),
          ]),
        ],
      );
      addTearDown(container.dispose);
      final DiagBundle state = await withClock(
        Clock.fixed(DateTime(2026, 12, 15, 9)),
        () => collectDiagBundle(container, DiagScope.state),
      );
      expect(state.build, '212');
      expect(state.sections, <String, Object?>{
        'one': 1,
        'broken': <String, Object?>{diagSectionError: 'StateError'},
      });
      final DiagBundle full = await collectDiagBundle(
        container,
        DiagScope.full,
      );
      expect(full.sections.keys, <String>['one', 'broken', 'journal']);
    },
  );

  test('preferences keep switches and choices, never words or uids', () {
    expect(
      diagPrefs(<String, Object?>{
        'theme': 'terminal',
        'coachDataCopy': true,
        'freeTextTriggers.u123': '{"after work":3}',
        'checkIns.prompts': <String>['a', 'b'],
        'nudge.minutes': 1170,
      }, 'u123'),
      <String, Object?>{
        'checkIns.prompts': 'list(2)',
        'coachDataCopy': true,
        'freeTextTriggers.<uid>': 'text(16)',
        'nudge.minutes': 1170,
        'theme': 'terminal',
      },
    );
  });

  test('Health: the sync state and the store say counts, never values', () {
    expect(
      diagHealthSync(<String, Object?>{
        'anchors': <String, Object?>{
          'HKQuantityTypeIdentifierStepCount': 'AA==',
        },
        'metrics': <String>['stepCount'],
        'generation': 7,
        'days': <String, Object?>{
          'stepCount': <String, Object?>{'2026-12-14': 6, '2026-12-15': 7},
        },
        'whole': <String, Object?>{},
      }),
      <String, Object?>{
        'present': true,
        'generation': 7,
        'metrics': <String>['stepCount'],
        'anchored': <String>['HKQuantityTypeIdentifierStepCount'],
        'whole': <String>[],
        'waitingDays': <String, Object?>{'stepCount': 2},
      },
    );
    final Map<String, Object?> store = diagHealthStore(
      HealthDailyStore(
        metrics: <String>{'stepCount'},
        through: DateTime(2026, 12, 15),
        built: DateTime(2026, 12, 1),
        values: <String, Map<DateTime, double>>{
          'stepCount': <DateTime, double>{
            DateTime(2026, 12, 3): 9123,
            DateTime(2026, 12, 14): 4567,
          },
        },
      ),
    );
    expect(store['metrics'], <String, Object?>{
      'stepCount': <String, Object?>{
        'days': 2,
        'first': '2026-12-03',
        'last': '2026-12-14',
      },
    });
    expect('$store', isNot(contains('9123')));
  });
}
