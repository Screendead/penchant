// Opens the committed known-answer vectors with the real Dart code, so a change
// to the sealing, the backup format, the ids or the parsers that breaks a
// vector the Swift rebuild relies on fails here. Writes nothing.
//
// Two checks. Every envelope is opened by Sealer and sealed again under its
// recorded nonce, and every backup file is opened by BackupFile, with no help
// from the generator. Then each set is made again by the generator in memory
// and compared whole with its file, which covers the ids, the recovery key
// text, the days and every parsed model. The second check also fails when
// Dart's seeded Random changes with a Flutter pin bump; regenerate then
// (fixtures/known-answers/README.md).

import 'dart:convert';
import 'dart:math';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/backup/backup_file.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/household/household_lifecycle.dart'
    show HouseholdBackup;

import 'known_answers_body_load_test.dart' as body_load;
import 'known_answers_body_test.dart' as body;
import 'known_answers_figures_test.dart' as figures;
import 'known_answers_household_test.dart' as household;
import 'known_answers_kitchen_take_test.dart' as kitchen_take;
import 'known_answers_parser_test.dart' as parser;
import 'known_answers_readers_test.dart' as readers;
import 'known_answers_search_test.dart' as search;
import 'known_answers_session_test.dart' as session;
import 'known_answers_shopping_test.dart' as shopping;
import 'known_answers_test.dart' as generator;
import 'known_answers_training_test.dart' as training;
import 'known_answers_wire_test.dart' as wire;

const String _folder = 'fixtures/known-answers';

// Each committed file and the generator that makes it. The device files are
// made by writing to a temporary folder, so they are only opened here.
final Map<String, Future<Map<String, Object?>> Function()?> _sets =
    <String, Future<Map<String, Object?>> Function()?>{
      '01-field-envelope': generator.fieldEnvelopes,
      '02-file-envelope': generator.fileEnvelopes,
      '03-refusals': generator.refusals,
      '04-contexts': generator.contexts,
      '05-key-ids': () async => generator.keyIds(),
      '06-wraps': generator.wraps,
      '07-recovery-key-text': () async => generator.recoveryText(),
      '08-restore-ids': () async => generator.restoreIds(),
      '09-backup-files': generator.backupFiles,
      '10-envelope-numbers': generator.envelopeNumbers,
      '10-stored-documents': generator.storedDocuments,
      '11-days-and-measures': () async => generator.daysAndMeasures(),
      '12-device-files': null,
      '13-more-stored-documents': generator.moreStoredDocuments,
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in training.sets.entries)
        e.key: () async => e.value(),
      ...readers.sets,
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in wire.sets.entries)
        e.key: () async => e.value(),
      ...parser.sets,
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in figures.sets.entries)
        e.key: () async => e.value(),
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in session.sets.entries)
        e.key: () async => e.value(),
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in search.sets.entries)
        e.key: () async => e.value(),
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in body_load.sets.entries)
        e.key: () async => e.value(),
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in body.sets.entries)
        e.key: () async => e.value(),
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in kitchen_take.sets.entries)
        e.key: () async => e.value(),
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in shopping.sets.entries)
        e.key: () async => e.value(),
      for (final MapEntry<String, Map<String, Object?> Function()> e
          in household.sets.entries)
        e.key: () async => e.value(),
    };

// Hands Sealer the recorded nonce in place of its random one.
class _RecordedNonceAes extends AesGcm {
  _RecordedNonceAes(this._inner, this._nonce) : super.constructor();

  final AesGcm _inner;
  final List<int> _nonce;

  @override
  int get secretKeyLength => _inner.secretKeyLength;

  @override
  int get nonceLength => Sealer.nonceLength;

  @override
  Future<SecretBox> encrypt(
    List<int> clearText, {
    required SecretKey secretKey,
    List<int>? nonce,
    List<int> aad = const <int>[],
    Uint8List? possibleBuffer,
  }) =>
      _inner.encrypt(clearText, secretKey: secretKey, nonce: _nonce, aad: aad);

  @override
  Future<List<int>> decrypt(
    SecretBox secretBox, {
    required SecretKey secretKey,
    List<int> aad = const <int>[],
    Uint8List? possibleBuffer,
  }) => _inner.decrypt(secretBox, secretKey: secretKey, aad: aad);
}

AesGcm _aesFor(List<int> key) =>
    key.length == 32 ? AesGcm.with256bits() : AesGcm.with128bits();

Uint8List _bytes(Object? b64) => base64.decode(b64! as String);

Map<String, dynamic> _read(String name) =>
    jsonDecode(File('$_folder/$name.json').readAsStringSync())
        as Map<String, dynamic>;

List<Map<String, dynamic>> _cases(Map<String, dynamic> set) =>
    (set['cases']! as List<dynamic>).cast<Map<String, dynamic>>();

Future<String> _failure(Future<Object?> Function() run) async {
  try {
    await run();
    return 'opened';
  } on SealException catch (e) {
    return e.failure.name;
  } on BackupException catch (e) {
    return e.failure.name;
  }
}

// Opens one recorded envelope and seals its plaintext again.
Future<void> _checkEnvelope(Map<String, dynamic> c, String where) async {
  final Uint8List key = _bytes(c['keyB64']);
  final Uint8List envelope = _bytes(c['envelopeB64']);
  final List<int> aad = c.containsKey('aadB64')
      ? _bytes(c['aadB64'])
      : utf8.encode(c['context']! as String);
  final Sealer sealer = Sealer(aes: _aesFor(key), key: key);

  if (c.containsKey('failure')) {
    final bool file =
        c.containsKey('paddedB64') &&
        _bytes(c['paddedB64']).length >= Sealer.smallestFileBucket;
    expect(
      await _failure(
        () => file
            ? sealer.openFile(envelope, aad: aad)
            : sealer.openFields(envelope, aad: aad),
      ),
      c['failure'],
      reason: where,
    );
    if (!c.containsKey('paddedB64')) {
      return;
    }
  }

  final Uint8List padded = _bytes(c['paddedB64']);
  expect(await sealer.open(envelope, aad: aad), padded, reason: where);
  expect(c['nonceB64'], base64.encode(envelope.sublist(1, 13)), reason: where);
  final Sealer again = Sealer(
    aes: _RecordedNonceAes(_aesFor(key), envelope.sublist(1, 13)),
    key: key,
  );
  expect(await again.seal(padded, aad: aad), envelope, reason: where);
  if (c.containsKey('failure')) {
    return;
  }

  if (c.containsKey('jsonB64')) {
    final Uint8List json = _bytes(c['jsonB64']);
    expect(
      Sealer.pad(json, Sealer.bucketFor(json.length, minimum: padded.length)),
      padded,
      reason: where,
    );
    expect(
      await sealer.openFields(envelope, aad: aad),
      jsonDecode(utf8.decode(json)),
      reason: where,
    );
  } else if (c.containsKey('payloadB64')) {
    final Uint8List payload = _bytes(c['payloadB64']);
    expect(Sealer.padFile(payload), padded, reason: where);
    expect(await sealer.openFile(envelope, aad: aad), payload, reason: where);
  }
}

Future<void> _checkBackup(Map<String, dynamic> c, String where) async {
  final Uint8List file = _bytes(c['fileB64']);
  final Uint8List recovery = _bytes(c['recoveryKeyB64']);
  Future<OpenedBackup> open() => BackupFile.open(
    file,
    recoveryKey: recovery,
    aes128: AesGcm.with128bits(),
    aes256: AesGcm.with256bits(),
  );
  if (c.containsKey('failure')) {
    expect(await _failure(open), c['failure'], reason: where);
    return;
  }
  final OpenedBackup o = await open();
  final Map<String, dynamic> header = c['header']! as Map<String, dynamic>;
  expect(o.header.uid, header['uid'], reason: where);
  expect(o.header.keyID, header['keyID'], reason: where);
  expect(o.header.bodyLength, header['bodyLength'], reason: where);
  expect(
    o.header.createdAt.millisecondsSinceEpoch,
    header['createdAtMs'],
    reason: where,
  );
  expect(o.journalKey.bytes, _bytes(c['journalKeyB64']), reason: where);
  expect(
    o.collections.keys.toSet(),
    (c['collections']! as Map<String, dynamic>).keys.toSet(),
    reason: where,
  );
  expect(o.households.map((HouseholdBackup h) => h.hid).toList(), <Object?>[
    for (final Object? h in c['households']! as List<dynamic>)
      (h! as Map<String, dynamic>)['hid'],
  ], reason: where);

  final int aadLength = c['bodyAadLength']! as int;
  final Uint8List journal = _bytes(c['journalKeyB64']);
  final Uint8List payload =
      await Sealer(aes: AesGcm.with256bits(), key: journal).openFile(
        file.sublist(aadLength, aadLength + o.header.bodyLength),
        aad: file.sublist(0, aadLength),
      );
  expect(payload, _bytes(c['bodyPayloadB64']), reason: where);
  expect(Sealer.padFile(payload), _bytes(c['bodyPaddedB64']), reason: where);
}

void main() {
  test('every committed vector file has a check', () {
    final Set<String> committed = <String>{
      for (final FileSystemEntity f in Directory(_folder).listSync())
        if (f.path.endsWith('.json'))
          f.uri.pathSegments.last.replaceFirst(RegExp(r'\.json$'), ''),
    };
    expect(committed, _sets.keys.toSet());
  });

  test(
    'Sealer opens every envelope and seals it again byte for byte',
    () async {
      int envelopes = 0;
      for (final String name in _sets.keys) {
        for (final Map<String, dynamic> c in _cases(_read(name))) {
          if (c.containsKey('envelopeB64') && c.containsKey('keyB64')) {
            await _checkEnvelope(c, '$name ${c['name']}');
            envelopes++;
          }
        }
      }
      expect(envelopes, greaterThanOrEqualTo(68));
    },
  );

  test('BackupFile opens every backup and refuses every broken one', () async {
    final List<Map<String, dynamic>> cases = _cases(_read('09-backup-files'));
    expect(cases, isNotEmpty);
    for (final Map<String, dynamic> c in cases) {
      await _checkBackup(c, '09-backup-files ${c['name']}');
    }
  });

  for (final MapEntry<String, Future<Map<String, Object?>> Function()?> set
      in _sets.entries) {
    final Future<Map<String, Object?>> Function()? make = set.value;
    if (make == null) {
      continue;
    }
    test('${set.key} is what the Dart code makes today', () async {
      final Map<String, dynamic> committed = _read(set.key);
      expect(_cases(committed), isNotEmpty);
      final Object? made = jsonDecode(jsonEncode(await make()));
      if (_libmSets.contains(set.key)) {
        _expectClose(made, committed, set.key);
      } else {
        expect(made, committed);
      }
    });
  }
}

// Sets whose figures pass through exp: glibc and macOS's libm can differ in
// the last bit, and the files are made on macOS, where the Swift rebuild
// checks them exactly. Here a double may differ by one part in 10^12.
const Set<String> _libmSets = <String>{
  '33-body-load',
  '34-eating-clock',
  '35-weight-trend',
};

void _expectClose(Object? actual, Object? expected, String at) {
  if (actual is num && expected is num) {
    final double scale = max(1, expected.abs()).toDouble();
    expect((actual - expected).abs() <= scale * 1e-12, isTrue, reason: at);
  } else if (actual is Map && expected is Map) {
    expect(actual.keys.toSet(), expected.keys.toSet(), reason: at);
    for (final Object? k in expected.keys) {
      _expectClose(actual[k], expected[k], '$at.$k');
    }
  } else if (actual is List && expected is List) {
    expect(actual.length, expected.length, reason: at);
    for (int i = 0; i < expected.length; i++) {
      _expectClose(actual[i], expected[i], '$at[$i]');
    }
  } else {
    expect(actual, expected, reason: at);
  }
}
