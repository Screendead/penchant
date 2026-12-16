import 'dart:convert';

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/call_it/call_it_providers.dart';
import 'package:tracker/call_it/call_scoring.dart';
import 'package:tracker/call_it/calls.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/providers/device_files_provider.dart';

import 'fake_sealer.dart';

final DateTime _week = DateTime(2026, 12, 14);

List<WeekCall> _calls(List<(num, num, num)> ranges) => <WeekCall>[
  for (final (int i, (num lo, num mid, num hi)) in ranges.indexed)
    WeekCall(
      weekStart: addDays(_week, -7 * (ranges.length - i)),
      madeAt: addDays(_week, -7 * (ranges.length - i)),
      items: <CallItem>[CallItem(id: 'wine', lo: lo, mid: mid, hi: hi)],
    ),
];

Map<String, Map<DateTime, num>> _totals(List<num> actuals) =>
    <String, Map<DateTime, num>>{
      'wine': <DateTime, num>{
        for (final (int i, num a) in actuals.indexed)
          addDays(_week, -7 * (actuals.length - i)): a,
      },
    };

String _drinks(num n) => '$n drinks';

void main() {
  test('calls are kept under Application Support, never Caches', () async {
    final Directory root = await Directory.systemTemp.createTemp('call-it');
    addTearDown(() => root.delete(recursive: true));
    final Directory caches = Directory('${root.path}/caches')..createSync();
    final Directory support = Directory('${root.path}/support')..createSync();
    final DeviceFiles device = DeviceFiles(
      caches: () async => caches,
      support: () async => support,
    );
    final ProviderContainer container = ProviderContainer(
      overrides: [
        sealedFilesProvider.overrideWithValue(
          device.forUser('alice', FakeFileSealer()),
        ),
        keptSealedFilesProvider.overrideWithValue(
          device.keptForUser('alice', FakeFileSealer()),
        ),
      ],
    );
    addTearDown(container.dispose);
    final WeekCall call = _calls(<(num, num, num)>[(1, 2, 3)]).single;
    await container.read(callStoreProvider)!.save(<WeekCall>[call]);
    expect(
      support.listSync(recursive: true).whereType<File>().map((f) => f.path),
      contains(endsWith(callsFile)),
    );
    expect(caches.listSync(recursive: true).whereType<File>(), isEmpty);

    await device.clearAll();
    expect(support.listSync(recursive: true).whereType<File>(), isEmpty);
  });

  test('scores coverage, the mean error and its t interval', () {
    final ItemScore s = scoreCalls(
      calls: _calls(List<(num, num, num)>.filled(8, (3, 4, 5))),
      totals: _totals(<num>[9, 10, 8, 9, 8, 5, 4, 3]),
      currentWeek: _week,
    ).single;
    expect(s.n, 8);
    expect(s.held, 3);
    expect(s.meanError, 3);
    // Errors 5 6 4 5 4 1 0 -1: sd 2.6186, t(7, 0.975) 2.3646.
    expect(s.interval!.low, closeTo(3 - 2.3646 * 2.6186 / 2.8284, 0.001));
    expect(s.interval!.high, closeTo(3 + 2.3646 * 2.6186 / 2.8284, 0.001));
    expect(s.lean, 1);
    expect(s.leaningWeeks, 6);
    expect(
      CallWords.lean(s, 'Wine', _drinks),
      'You guess Wine about 3 drinks low; low in 6 weeks of 8',
    );
    expect(
      CallWords.ranges(s),
      'Your fairly-sure ranges held 3 times in 8; a well-judged range holds '
      'about half',
    );
  });

  test('a lean whose interval holds zero is no steady lean', () {
    final ItemScore s = scoreCalls(
      calls: _calls(List<(num, num, num)>.filled(6, (8, 10, 12))),
      totals: _totals(<num>[13, 7, 11, 9, 12, 8]),
      currentWeek: _week,
    ).single;
    expect(s.lean, isNull);
    expect(CallWords.lean(s, 'Wine', _drinks), CallWords.noLean);
  });

  test('below four weeks there is no lean and no line about ranges', () {
    final ItemScore s = scoreCalls(
      calls: _calls(List<(num, num, num)>.filled(3, (3, 4, 5))),
      totals: _totals(<num>[9, 10, 9]),
      currentWeek: _week,
    ).single;
    expect(s.interval, isNull);
    expect(s.lean, isNull);
    expect(CallWords.ranges(s), isNull);
  });

  test('the current week and weeks without totals are not scored', () {
    final List<WeekCall> calls = <WeekCall>[
      ..._calls(<(num, num, num)>[(1, 2, 3), (1, 2, 3)]),
      WeekCall(
        weekStart: _week,
        madeAt: _week,
        items: const <CallItem>[CallItem(id: 'wine', lo: 1, mid: 2, hi: 3)],
      ),
    ];
    final ItemScore s = scoreCalls(
      calls: calls,
      totals: <String, Map<DateTime, num>>{
        'wine': <DateTime, num>{addDays(_week, -7): 2, _week: 9},
      },
      currentWeek: _week,
    ).single;
    expect(s.n, 1);
  });

  test('the parser drops a malformed item and keeps the rest', () {
    final List<int> bytes = utf8.encode(
      jsonEncode(<String, Object?>{
        'v': 1,
        'calls': <Object?>[
          <String, Object?>{
            'weekStart': '2026-12-07',
            'madeAt': '2026-12-07T08:00:00Z',
            'items': <Object?>[
              <String, Object?>{'id': 'wine', 'lo': 3, 'mid': 4, 'hi': 5},
              <String, Object?>{'id': 'coffee', 'lo': 9, 'mid': 4, 'hi': 5},
              <String, Object?>{'id': 'gym', 'lo': 'two', 'mid': 3, 'hi': 4},
              'not an item',
            ],
          },
          <String, Object?>{'weekStart': '2026-12-08', 'items': <Object?>[]},
        ],
      }),
    );
    final List<WeekCall> calls = readCalls(bytes);
    expect(calls, hasLength(1));
    expect(calls.single.weekStart, DateTime(2026, 12, 7));
    expect(calls.single.items.map((CallItem i) => i.id), <String>['wine']);
    expect(readCalls(utf8.encode('{not json')), isEmpty);
    expect(readCalls(writeCalls(calls)).single.items.single.mid, 4);
  });
}
