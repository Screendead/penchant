import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:clock/clock.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_field_sealer.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_keeper.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/train/live/live_workout.dart';

class _MemoryStore implements DiagStore {
  List<int>? bytes;
  int writes = 0;

  @override
  Future<List<int>?> read() async => bytes;

  @override
  Future<void> write(List<int> next) async {
    writes++;
    bytes = next;
  }

  Map<String, Object?> get json =>
      jsonDecode(utf8.decode(bytes!)) as Map<String, Object?>;
}

class _HeldStore implements DiagStore {
  int writes = 0;
  int _open = 0;
  int most = 0;
  Completer<void>? _held;

  void release() => _held?.complete();

  @override
  Future<List<int>?> read() async => null;

  @override
  Future<void> write(List<int> next) async {
    writes++;
    _open++;
    if (_open > most) most = _open;
    final Completer<void> held = _held = Completer<void>();
    await held.future;
    _open--;
  }
}

DiagLog _log() => DiagLog(random: Random(1), flushDelay: Duration.zero);

void main() {
  final DateTime t0 = DateTime.utc(2026, 12, 15, 9);

  test('keeps ids, counts, durations and enums, and refuses free text', () {
    final DiagEvent e = DiagEvent.record(
      at: t0,
      code: DiagCode.watchStartRefused,
      run: 'r',
      seq: 0,
      fields: <String, Object>{
        'session': DiagId('abc_123-X'),
        'note': DiagId('I had three'),
        'code': DiagReason('permission-denied'),
        'why': DiagReason('a sentence of words'),
        'ms': const Duration(milliseconds: 1500),
        'problem': LiveStartProblem.noAnswer,
        'count': 3,
        'ok': true,
        'nan': double.nan,
        'Bad Key': 1,
      },
    );
    expect(e.fields, <String, Object>{
      'session': 'abc_123-X',
      'note': diagInvalid,
      'code': 'permission-denied',
      'why': diagInvalid,
      'ms': 1500,
      'problem': 'noAnswer',
      'count': 3,
      'ok': true,
      'dropped': 2,
    });
    expect(
      () => _log().event(DiagCode.watchState, <String, Object>{
        'text': 'anything at all',
      }),
      throwsA(isA<AssertionError>()),
    );
  });

  test('an event survives its JSON', () {
    final DiagEvent e = DiagEvent.record(
      at: t0,
      code: DiagCode.healthSync,
      run: 'r',
      seq: 4,
      fields: <String, Object>{'ms': 12, 'stored': false},
    );
    final DiagEvent back = DiagEvent.fromJson(
      jsonDecode(jsonEncode(e.toJson())),
    )!;
    expect(back.at, t0);
    expect(back.code, DiagCode.healthSync);
    expect(back.seq, 4);
    expect(back.fields, e.fields);
  });

  test('keeps 2,000 events and two weeks; timings ring on their own', () {
    withClock(Clock.fixed(t0), () {
      final DiagLog log = _log();
      log.event(DiagCode.writeRejected);
      for (int i = 0; i < DiagLog.maxTimings + 50; i++) {
        log.event(DiagCode.insightsStage);
      }
      expect(
        log.events.where((DiagEvent e) => e.code == DiagCode.writeRejected),
        hasLength(1),
      );
      expect(log.events, hasLength(DiagLog.maxTimings + 1));
      for (int i = 0; i < DiagLog.maxEvents + 10; i++) {
        log.event(DiagCode.watchState);
      }
      expect(
        log.events.where((DiagEvent e) => !e.code.timing),
        hasLength(DiagLog.maxEvents),
      );
      // Newest first.
      expect(log.events.first.seq, greaterThan(log.events.last.seq));
    });
    final DiagLog log = _log();
    withClock(Clock.fixed(t0), () => log.event(DiagCode.watchState));
    withClock(
      Clock.fixed(t0.add(DiagLog.keep + const Duration(minutes: 1))),
      () => log.event(DiagCode.watchEnd),
    );
    expect(log.events.map((DiagEvent e) => e.code), <DiagCode>[
      DiagCode.watchEnd,
    ]);
  });

  test('attach merges the file with what was recorded before', () async {
    final _MemoryStore store = _MemoryStore();
    final DiagLog first = _log()..event(DiagCode.schedulerResult);
    await first.attach('u1', store);
    expect(store.writes, 1);

    final DiagLog second = DiagLog(random: Random(2), flushDelay: Duration.zero)
      ..event(DiagCode.claudeCall);
    await second.attach('u1', store);
    expect(second.events.map((DiagEvent e) => e.code).toSet(), <DiagCode>{
      DiagCode.schedulerResult,
      DiagCode.claudeCall,
    });
    expect((store.json['runs']! as Map<String, Object?>).keys, hasLength(2));
  });

  test('one write at a time, and none of an unchanged log', () async {
    final _HeldStore store = _HeldStore();
    final DiagLog log = _log();
    await log.attach('u', store);
    expect(store.writes, 0, reason: 'nothing to write');
    log.event(DiagCode.watchState);
    final Future<void> first = log.flush();
    log.event(DiagCode.watchEnd);
    final Future<void> second = log.flush();
    final Future<void> third = log.flush();
    expect(store.writes, 1);
    store.release();
    await pumpEventQueue();
    expect(store.writes, 2, reason: 'the second waited for the first');
    store.release();
    await Future.wait(<Future<void>>[first, second, third]);
    expect(store.writes, 2);
    expect(store.most, 1);
    await log.flush();
    expect(store.writes, 2, reason: 'unchanged since');
  });

  test('another user, or forget, empties memory', () async {
    final _MemoryStore a = _MemoryStore();
    final DiagLog log = _log()..event(DiagCode.watchState);
    await log.attach('a', a);
    await log.attach('b', _MemoryStore());
    expect(log.events, isEmpty);
    log.event(DiagCode.watchEnd);
    log.forget();
    expect(log.events, isEmpty);
    log.event(DiagCode.watchEnd);
    await log.flush();
    expect(a.writes, 1, reason: 'nothing written after forget');
    // What sign-out's teardown recorded is not the next user's, nor the
    // same user's.
    await log.attach('a', a);
    expect(log.events, hasLength(1), reason: 'only what the file held');
  });

  test('sealed in the user\'s kept files, and gone with them', () async {
    final Directory root = await Directory.systemTemp.createTemp('diag');
    addTearDown(() => root.delete(recursive: true));
    final Directory caches = Directory('${root.path}/caches')..createSync();
    final Directory support = Directory('${root.path}/support')..createSync();
    final DeviceFiles device = DeviceFiles(
      caches: () async => caches,
      support: () async => support,
    );
    final SealedFiles files = device.keptForUser(
      'uid-1',
      JournalFieldSealer(
        Sealer(aes: AesGcm.with256bits(), key: List<int>.filled(32, 7)),
      ),
    );
    final DiagLog log = _log()..event(DiagCode.sealedOpenFailed);
    await log.attach('uid-1', SealedDiagStore(files));
    expect(await files.names(), <String>[SealedDiagStore.name]);
    final File file = await support
        .list(recursive: true)
        .where((FileSystemEntity e) => e.path.endsWith(SealedDiagStore.name))
        .cast<File>()
        .single;
    expect(
      utf8.decode(await file.readAsBytes(), allowMalformed: true),
      isNot(contains('sealing.open.failed')),
    );
    expect(
      utf8.decode((await files.read(SealedDiagStore.name))!),
      contains('sealing.open.failed'),
    );

    await device.clearAll();
    expect(await files.names(), isEmpty);
  });
}
