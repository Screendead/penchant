// ignore_for_file: subtype_of_sealed_class

// Writes the known-answer vectors the Swift rebuild checks itself against,
// from the real Dart code. Skipped unless a directory is given:
//
//   TZ=Europe/London flutter test test/known_answers_test.dart \
//     --dart-define=KNOWN_ANSWERS_DIR=<repo>/fixtures/known-answers
//
// fixtures/known-answers/README.md says what each file pins.

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:clock/clock.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/backup/backup_file.dart';
import 'package:tracker/backup/restore.dart';
import 'package:tracker/call_it/call_it_providers.dart';
import 'package:tracker/call_it/calls.dart';
import 'package:tracker/chapters/chapters_provider.dart';
import 'package:tracker/crypto/journal_field_sealer.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/crypto/key_service.dart';
import 'package:tracker/crypto/recovery_key.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/data/activity_content.dart';
import 'package:tracker/data/category.dart';
import 'package:tracker/data/check_in.dart';
import 'package:tracker/data/day.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/habit_line.dart';
import 'package:tracker/data/limits.dart';
import 'package:tracker/data/mood.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/data/training.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/urge.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/household/household_bring_in.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_kitchen.dart';
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/household/household_summary.dart';
import 'package:tracker/household/household_summary_providers.dart';
import 'package:tracker/letter/letter_checks.dart';
import 'package:tracker/letter/letter_payload.dart';
import 'package:tracker/letter/letter_store.dart';
import 'package:tracker/train/body/weigh_in.dart';
import 'package:tracker/train/body/weigh_in_store.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';
import 'package:tracker/train/food/food.dart';
import 'package:tracker/train/food/meal.dart';
import 'package:tracker/train/food/meal_store.dart';
import 'package:tracker/train/food/nutrients.dart';
import 'package:tracker/train/kitchen/dependent.dart';
import 'package:tracker/train/kitchen/dependent_store.dart';
import 'package:tracker/train/kitchen/kitchen_item.dart';
import 'package:tracker/train/kitchen/kitchen_store.dart';
import 'package:tracker/train/kitchen/meal_plan.dart';
import 'package:tracker/train/kitchen/meal_plan_store.dart';
import 'package:tracker/train/kitchen/shopping_ticks.dart';
import 'package:tracker/train/model.dart';
import 'package:tracker/writes/tracker_writes.dart';

const String _dir = String.fromEnvironment('KNOWN_ANSWERS_DIR');
const String _zone = 'Europe/London';
const String _source = 'source-uid';
const String _destination = 'destination-uid';
const String _hid = 'household-1';

// Sealer draws its nonce from Random.secure, which cannot be seeded. This
// AES-GCM replaces the nonce it is handed with one from a seeded generator,
// so every envelope is the same on every run. The envelope layout is still
// Sealer's own.
class _SeededNonceAes extends AesGcm {
  _SeededNonceAes(this._inner, this._random) : super.constructor();

  final AesGcm _inner;
  final Random _random;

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
  }) => _inner.encrypt(
    clearText,
    secretKey: secretKey,
    nonce: List<int>.generate(nonceLength, (_) => _random.nextInt(256)),
    aad: aad,
  );

  @override
  Future<List<int>> decrypt(
    SecretBox secretBox, {
    required SecretKey secretKey,
    List<int> aad = const <int>[],
    Uint8List? possibleBuffer,
  }) => _inner.decrypt(secretBox, secretKey: secretKey, aad: aad);
}

class _Aes {
  _Aes(int seed) : _random = Random(seed);

  final Random _random;
  late final AesGcm a256 = _SeededNonceAes(AesGcm.with256bits(), _random);
  late final AesGcm a128 = _SeededNonceAes(AesGcm.with128bits(), _random);
}

String _b64(List<int> bytes) => base64.encode(bytes);

Uint8List _counting(int length, [int start = 0]) => Uint8List.fromList(
  List<int>.generate(length, (int i) => (start + i) & 0xff),
);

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

/// Records one envelope with everything Swift needs to open it and to seal
/// the same bytes again, after checking that a plain AES-GCM seal of the
/// recorded padded plaintext under the recorded nonce gives these bytes.
Future<Map<String, Object?>> _envelope({
  required String name,
  required String pins,
  required List<int> key,
  required List<int> padded,
  required List<int> aad,
  required Uint8List envelope,
  String? context,
  Map<String, Object?> extra = const <String, Object?>{},
}) async {
  final AesGcm plain = key.length == 32
      ? AesGcm.with256bits()
      : AesGcm.with128bits();
  final List<int> nonce = envelope.sublist(1, 1 + Sealer.nonceLength);
  final SecretBox box = await plain.encrypt(
    padded,
    secretKey: SecretKey(key),
    nonce: nonce,
    aad: aad,
  );
  expect(
    <int>[Sealer.version, ...box.nonce, ...box.cipherText, ...box.mac.bytes],
    envelope,
    reason: name,
  );
  return <String, Object?>{
    'name': name,
    'pins': pins,
    'keyB64': _b64(key),
    'context': ?context,
    'aadB64': _b64(aad),
    'paddedB64': _b64(padded),
    'nonceB64': _b64(nonce),
    'envelopeB64': _b64(envelope),
    'envelopeLength': envelope.length,
    ...extra,
  };
}

Future<Map<String, Object?>> _field(
  Sealer sealer,
  List<int> key,
  String name,
  String pins,
  Map<String, Object?> fields,
  String context,
) async {
  final Uint8List json = utf8.encode(jsonEncode(fields));
  final Uint8List envelope = await sealer.sealFields(
    fields,
    aad: utf8.encode(context),
  );
  expect(await sealer.openFields(envelope, aad: utf8.encode(context)), fields);
  return _envelope(
    name: name,
    pins: pins,
    key: key,
    padded: Sealer.pad(json, Sealer.bucketFor(json.length)),
    aad: utf8.encode(context),
    envelope: envelope,
    context: context,
    extra: <String, Object?>{
      'jsonB64': _b64(json),
      'jsonLength': json.length,
      'bucket': Sealer.bucketFor(json.length),
    },
  );
}

Future<Map<String, Object?>> _file(
  Sealer sealer,
  List<int> key,
  String name,
  String pins,
  List<int> bytes,
  String context,
) async {
  final Uint8List envelope = await sealer.sealFile(
    bytes,
    aad: utf8.encode(context),
  );
  expect(await sealer.openFile(envelope, aad: utf8.encode(context)), bytes);
  return _envelope(
    name: name,
    pins: pins,
    key: key,
    padded: Sealer.padFile(bytes),
    aad: utf8.encode(context),
    envelope: envelope,
    context: context,
    extra: <String, Object?>{
      'payloadB64': _b64(bytes),
      'payloadLength': bytes.length,
    },
  );
}

Map<String, Object?> _set(String pins, List<Map<String, Object?>> cases) =>
    <String, Object?>{
      'generator': 'test/known_answers_test.dart',
      'aes': 'Dart AES-GCM (package:cryptography), not CryptoKit',
      'pins': pins,
      'cases': cases,
    };

// 1. Field envelopes at each bucket's last fit and first overflow.
Future<Map<String, Object?>> fieldEnvelopes() async {
  final _Aes aes = _Aes(101);
  final JournalKey key = JournalKey.generate(Random(1));
  final Sealer sealer = key.sealer(aes.a256);
  const String context = 'vices/vice-1';
  Map<String, Object?> ofLength(int n) =>
      n == 2 ? <String, Object?>{} : <String, Object?>{'t': 'a' * (n - 8)};
  final List<Map<String, Object?>> cases = <Map<String, Object?>>[
    for (final int n in <int>[2, 62, 63, 254, 255, 1022, 1023, 4094])
      await _field(
        sealer,
        key.bytes,
        'json-$n',
        'JSON of $n bytes: 2-byte length, zero padding to the bucket',
        ofLength(n),
        context,
      ),
    await _field(
      sealer,
      key.bytes,
      'surrogate-pairs',
      'non-ASCII and astral text, written by jsonEncode as raw UTF-8',
      <String, Object?>{'name': 'Café \u{1F600}\u{1D11E} 漢'},
      context,
    ),
  ];
  for (final Map<String, Object?> c in cases) {
    final int stored = c['envelopeLength']! as int;
    expect(<int>[93, 285, 1053, 4125], contains(stored));
  }
  String refused;
  try {
    await sealer.sealFields(ofLength(4095), aad: utf8.encode(context));
    refused = 'sealed';
  } on ArgumentError {
    refused = 'ArgumentError';
  }
  expect(refused, 'ArgumentError');
  cases.add(<String, Object?>{
    'name': 'json-4095-refused',
    'pins': 'JSON of 4095 bytes is refused before sealing',
    'jsonLength': 4095,
    'result': refused,
  });
  return _set(
    'sealFields: buckets 64/256/1024/4096, stored sizes 93/285/1053/4125',
    cases,
  );
}

// 2. File envelopes at the power-of-two edges.
Future<Map<String, Object?>> fileEnvelopes() async {
  final _Aes aes = _Aes(102);
  final JournalKey key = JournalKey.generate(Random(2));
  final Sealer sealer = key.sealer(aes.a256);
  return _set(
    'sealFile: 4-byte length, zero padding to a power of two from 4096',
    <Map<String, Object?>>[
      for (final int n in <int>[0, 1, 4092, 4093, 8188, 8189, 65532])
        await _file(
          sealer,
          key.bytes,
          'payload-$n',
          'payload of $n bytes pads to ${Sealer.padFile(_counting(n)).length}',
          _counting(n),
          'meals/meal-1',
        ),
    ],
  );
}

// 3. What opening refuses, and the failure it gives.
Future<Map<String, Object?>> refusals() async {
  final _Aes aes = _Aes(103);
  final JournalKey key = JournalKey.generate(Random(3));
  final JournalKey other = JournalKey.generate(Random(4));
  final Sealer sealer = key.sealer(aes.a256);
  const String context = 'vices/vice-1';
  final List<int> aad = utf8.encode(context);
  final Uint8List good = await sealer.sealFields(<String, Object?>{
    'name': 'Tea',
  }, aad: aad);

  Uint8List changed(int index, int value) =>
      Uint8List.fromList(good)..[index] = value;
  Uint8List flipped(int index) => changed(index, good[index] ^ 0x01);

  Future<Map<String, Object?>> refusal(
    String name,
    String pins,
    Uint8List envelope, {
    String openContext = context,
    Sealer? opener,
  }) async => <String, Object?>{
    'name': name,
    'pins': pins,
    'keyB64': _b64((opener == null ? key : other).bytes),
    'context': openContext,
    'envelopeB64': _b64(envelope),
    'failure': await _failure(
      () => (opener ?? sealer).openFields(
        envelope,
        aad: utf8.encode(openContext),
      ),
    ),
  };

  final Uint8List array = await sealer.seal(
    Sealer.pad(utf8.encode('[1,2]'), 64),
    aad: aad,
  );
  final Uint8List longPrefix = await sealer.seal(
    Uint8List(64)
      ..[0] = 0
      ..[1] = 63,
    aad: aad,
  );
  final Uint8List longFilePrefix = await sealer.seal(
    Uint8List(4096)
      ..[2] = 0x10
      ..[3] = 0x00,
    aad: aad,
  );
  return _set('open: malformed, unknownVersion, notAuthentic, badPlaintext', <
    Map<String, Object?>
  >[
    await _field(
      sealer,
      key.bytes,
      'good',
      'the envelope the refusals below are changed from',
      <String, Object?>{'name': 'Tea'},
      context,
    ),
    await refusal(
      'too-short',
      '28 bytes',
      Uint8List.fromList(good.sublist(0, 28)),
    ),
    await refusal(
      'version-2',
      'version byte 2, refused before decrypting',
      changed(0, 2),
    ),
    await refusal('nonce-flip', 'one flipped nonce bit', flipped(5)),
    await refusal('ciphertext-flip', 'one flipped ciphertext bit', flipped(20)),
    await refusal('tag-flip', 'one flipped tag bit', flipped(good.length - 1)),
    await refusal(
      'wrong-context',
      'right bytes at another path',
      good,
      openContext: 'vices/vice-2',
    ),
    await refusal(
      'wrong-key',
      'another journal key',
      good,
      opener: other.sealer(aes.a256),
    ),
    <String, Object?>{
      ...await _envelope(
        name: 'non-object',
        pins: 'a JSON array inside opens but is not fields',
        key: key.bytes,
        padded: Sealer.pad(utf8.encode('[1,2]'), 64),
        aad: aad,
        envelope: array,
        context: context,
      ),
      'failure': await _failure(() => sealer.openFields(array, aad: aad)),
    },
    <String, Object?>{
      ...await _envelope(
        name: 'field-prefix-past-bucket',
        pins: 'a field length prefix of 63 in a 64-byte bucket',
        key: key.bytes,
        padded: Uint8List(64)..[1] = 63,
        aad: aad,
        envelope: longPrefix,
        context: context,
      ),
      'failure': await _failure(() => sealer.openFields(longPrefix, aad: aad)),
    },
    <String, Object?>{
      ...await _envelope(
        name: 'file-prefix-past-bucket',
        pins: 'a file length prefix of 4096 in a 4096-byte bucket',
        key: key.bytes,
        padded: Uint8List(4096)..[2] = 0x10,
        aad: aad,
        envelope: longFilePrefix,
        context: context,
      ),
      'failure': await _failure(
        () => sealer.openFile(longFilePrefix, aad: aad),
      ),
    },
  ]);
}

// 4. One envelope per row of the associated-data table.
Future<Map<String, Object?>> contexts() async {
  final _Aes aes = _Aes(104);
  final JournalKey journal = JournalKey.generate(Random(5));
  final HouseholdKey household = HouseholdKey.generate(Random(6));
  final Uint8List recovery = RecoveryKey.generate(Random(7));
  final HouseholdInvite invite = HouseholdInvite.parse(
    RecoveryKey.format(RecoveryKey.generate(Random(8))),
  )!;
  final Sealer js = journal.sealer(aes.a256);
  final Sealer hs = household.sealer(aes.a256);
  final Uint8List body = utf8.encode('{"rev":1}');
  final Uint8List wrap = await journal.wrap(
    aes128: aes.a128,
    recoveryKey: recovery,
    uid: _source,
  );
  final Uint8List householdWrap = await household.wrapFor(
    aes256: aes.a256,
    journalKey: journal,
    hid: _hid,
    uid: _source,
  );
  final Uint8List invited = await invite.seal(
    household,
    aes128: aes.a128,
    hid: _hid,
  );
  return _set('every associated-data string and the key it goes with', <
    Map<String, Object?>
  >[
    await _field(
      js,
      journal.bytes,
      'personal-field',
      '{collection}/{docId} under the journal key, field envelope',
      <String, Object?>{'name': 'Tea'},
      sealContext('vices', 'vice-1'),
    ),
    await _file(
      js,
      journal.bytes,
      'personal-file',
      '{collection}/{docId} under the journal key, file envelope',
      body,
      sealContext(mealPlansCollection, 'plan-1'),
    ),
    await _file(
      js,
      journal.bytes,
      'personal-ticks',
      'mealPlans/{planId}/ticks under the journal key',
      body,
      ticksContext('plan-1'),
    ),
    await _file(
      hs,
      household.bytes,
      'household-shelf',
      'households/{hid}/{shelf}/{docId} under the household key',
      body,
      sealContext(householdShelfPath(_hid, HouseholdShelf.kitchenItems), 'i1'),
    ),
    await _file(
      hs,
      household.bytes,
      'household-ticks',
      'households/{hid}/mealPlans/{weekStart}/ticks under the household key',
      body,
      householdTicksContext(_hid, '2026-01-05'),
    ),
    await _file(
      hs,
      household.bytes,
      'household-summary',
      'households/{hid}/summaries/{uid} under the household key',
      body,
      householdSummaryContext(_hid, _source),
    ),
    await _envelope(
      name: 'journal-key-wrap',
      pins: 'penchant:v1:journal-key-wrap:{uid} under the recovery key',
      key: recovery,
      padded: journal.bytes,
      aad: JournalKey.wrapAad(_source),
      envelope: wrap,
      context: utf8.decode(JournalKey.wrapAad(_source)),
    ),
    await _envelope(
      name: 'household-key-wrap',
      pins: 'penchant:v1:household-key-wrap:{hid}:{uid} under the journal key',
      key: journal.bytes,
      padded: household.bytes,
      aad: HouseholdKey.wrapAad(_hid, _source),
      envelope: householdWrap,
      context: utf8.decode(HouseholdKey.wrapAad(_hid, _source)),
    ),
    await _envelope(
      name: 'invite-sealed-key',
      pins:
          'penchant:v1:household-invite:{hid}:{inviteId} under the invite code',
      key: invite.code,
      padded: household.bytes,
      aad: utf8.encode('penchant:v1:household-invite:$_hid:${invite.inviteId}'),
      envelope: invited,
      context: 'penchant:v1:household-invite:$_hid:${invite.inviteId}',
    ),
    for (final String name in <String>[
      'chapter-names',
      'call-it',
      'experiment',
      'letters',
    ])
      await _file(
        js,
        journal.bytes,
        'device-file-$name',
        'device-file/v1/{uid.length}:{uid}/{name} under the journal key; the '
            'payload is a stand-in, not the store codec',
        body,
        deviceFileContext(_source, name),
      ),
  ]);
}

// 5. Ids derived with SHA-256 from fixed bytes.
Map<String, Object?> keyIds() {
  final JournalKey journal = JournalKey(_counting(32));
  final HouseholdKey household = HouseholdKey(_counting(32, 0x40));
  final Uint8List code = _counting(16, 0x80);
  final HouseholdInvite invite = HouseholdInvite.parse(
    RecoveryKey.format(code),
  )!;
  return _set(
    'SHA-256 ids: first 16 bytes, base64url with padding',
    <Map<String, Object?>>[
      <String, Object?>{
        'name': 'journal-key-id',
        'pins': 'keyIDOf: penchant:v1:journal-key-id: + key',
        'keyB64': _b64(journal.bytes),
        'id': keyIDOf(journal),
      },
      <String, Object?>{
        'name': 'household-key-id',
        'pins': 'HouseholdKey.keyID: penchant:v1:household-key-id: + key',
        'keyB64': _b64(household.bytes),
        'id': household.keyID,
      },
      <String, Object?>{
        'name': 'invite-id',
        'pins': 'HouseholdInvite.inviteId: penchant:v1:household-invite-id:',
        'codeB64': _b64(code),
        'id': invite.inviteId,
      },
      <String, Object?>{
        'name': 'moved-household-id',
        'pins': 'movedHouseholdId: journal key bytes then the old hid',
        'keyB64': _b64(journal.bytes),
        'oldHid': _hid,
        'id': movedHouseholdId(journal, _hid),
      },
      <String, Object?>{
        'name': 'copied-household-doc-id',
        'pins': 'copiedHouseholdDocId: {shelf}/{id}',
        'shelf': 'kitchenItems',
        'docId': 'item-1',
        'id': copiedHouseholdDocId('kitchenItems', 'item-1'),
      },
      <String, Object?>{
        'name': 'brought-in-doc-id',
        'pins': 'broughtInDocId: {uid}/{shelf}/{sourceId}',
        'uid': _source,
        'shelf': 'kitchenItems',
        'sourceId': 'item-1',
        'id': broughtInDocId(_source, 'kitchenItems', 'item-1'),
      },
    ],
  );
}

// 6. Key wraps and their refusals.
Future<Map<String, Object?>> wraps() async {
  final _Aes aes = _Aes(106);
  final JournalKey journal = JournalKey.generate(Random(9));
  final HouseholdKey household = HouseholdKey.generate(Random(10));
  final Uint8List recovery = RecoveryKey.generate(Random(11));
  final HouseholdInvite invite = HouseholdInvite.parse(
    RecoveryKey.format(RecoveryKey.generate(Random(12))),
  )!;
  final Uint8List wrap = await journal.wrap(
    aes128: aes.a128,
    recoveryKey: recovery,
    uid: _source,
  );
  expect(wrap.length, 61);
  final Uint8List householdWrap = await household.wrapFor(
    aes256: aes.a256,
    journalKey: journal,
    hid: _hid,
    uid: _source,
  );
  final Uint8List invited = await invite.seal(
    household,
    aes128: aes.a128,
    hid: _hid,
  );
  final Uint8List short = await Sealer(
    aes: aes.a128,
    key: recovery,
  ).seal(_counting(31), aad: JournalKey.wrapAad(_source));
  final Uint8List shortHousehold = await journal
      .sealer(aes.a256)
      .seal(_counting(31), aad: HouseholdKey.wrapAad(_hid, _source));
  return _set(
    'wrapped keys: 61 bytes each, bound to the uid and household',
    <Map<String, Object?>>[
      <String, Object?>{
        'name': 'journal-under-recovery',
        'pins': 'JournalKey.wrap; 61 bytes; unwrap gives the key back',
        'recoveryKeyB64': _b64(recovery),
        'journalKeyB64': _b64(journal.bytes),
        'uid': _source,
        'wrappedB64': _b64(wrap),
        'opens': (await JournalKey.unwrap(
          wrap,
          aes128: aes.a128,
          recoveryKey: recovery,
          uid: _source,
        )).sameAs(journal),
        'otherUid': _destination,
        'otherUidFailure': await _failure(
          () => JournalKey.unwrap(
            wrap,
            aes128: aes.a128,
            recoveryKey: recovery,
            uid: _destination,
          ),
        ),
      },
      <String, Object?>{
        'name': 'journal-wrap-31-bytes',
        'pins': 'a 31-byte key under the right recovery key is refused',
        'recoveryKeyB64': _b64(recovery),
        'uid': _source,
        'wrappedB64': _b64(short),
        'failure': await _failure(
          () => JournalKey.unwrap(
            short,
            aes128: aes.a128,
            recoveryKey: recovery,
            uid: _source,
          ),
        ),
      },
      <String, Object?>{
        'name': 'household-under-journal',
        'pins': 'HouseholdKey.wrapFor; another member fails',
        'journalKeyB64': _b64(journal.bytes),
        'householdKeyB64': _b64(household.bytes),
        'hid': _hid,
        'uid': _source,
        'wrappedB64': _b64(householdWrap),
        'opens': (await HouseholdKey.unwrap(
          householdWrap,
          aes256: aes.a256,
          journalKey: journal,
          hid: _hid,
          uid: _source,
        )).sameAs(household),
        'otherUid': _destination,
        'otherUidFailure': await _failure(
          () => HouseholdKey.unwrap(
            householdWrap,
            aes256: aes.a256,
            journalKey: journal,
            hid: _hid,
            uid: _destination,
          ),
        ),
      },
      <String, Object?>{
        'name': 'household-wrap-31-bytes',
        'pins': 'a 31-byte household key is refused',
        'journalKeyB64': _b64(journal.bytes),
        'hid': _hid,
        'uid': _source,
        'wrappedB64': _b64(shortHousehold),
        'failure': await _failure(
          () => HouseholdKey.unwrap(
            shortHousehold,
            aes256: aes.a256,
            journalKey: journal,
            hid: _hid,
            uid: _source,
          ),
        ),
      },
      <String, Object?>{
        'name': 'invite-sealed-key',
        'pins': 'HouseholdInvite.seal; another household fails',
        'codeB64': _b64(invite.code),
        'inviteId': invite.inviteId,
        'householdKeyB64': _b64(household.bytes),
        'hid': _hid,
        'sealedB64': _b64(invited),
        'opens': (await invite.open(
          invited,
          aes128: aes.a128,
          hid: _hid,
        )).sameAs(household),
        'otherHid': 'household-2',
        'otherHidFailure': await _failure(
          () => invite.open(invited, aes128: aes.a128, hid: 'household-2'),
        ),
      },
    ],
  );
}

Map<String, Object?> _parsed(RecoveryKeyParse p) => switch (p) {
  RecoveryKeyOk(:final Uint8List key) => <String, Object?>{
    'result': 'ok',
    'keyB64': _b64(key),
  },
  RecoveryKeyBadCharacter(:final int position, :final String character) =>
    <String, Object?>{
      'result': 'badCharacter',
      'position': position,
      'character': character,
    },
  RecoveryKeyWrongLength(:final int length) => <String, Object?>{
    'result': 'wrongLength',
    'length': length,
  },
  RecoveryKeyTypo(:final int? position) => <String, Object?>{
    'result': 'typo',
    'position': position,
  },
};

String _swap(String text, int index) {
  final String c = text[index];
  final String next =
      RecoveryKey.alphabet[(RecoveryKey.alphabet.indexOf(c) + 1) %
          RecoveryKey.alphabet.length];
  return text.replaceRange(index, index + 1, next);
}

// 7. Recovery key text, parsing and the household QR.
Map<String, Object?> recoveryText() {
  final List<Uint8List> keys = <Uint8List>[
    for (int i = 0; i < 10; i++) RecoveryKey.generate(Random(200 + i)),
  ];
  final Uint8List key = keys.first;
  final String text = RecoveryKey.format(key);
  final String plain = text.replaceAll('-', '');
  final HouseholdInvite invite = HouseholdInvite.parse(text)!;
  Map<String, Object?> parse(String name, String pins, String input) =>
      <String, Object?>{
        'name': name,
        'pins': pins,
        'input': input,
        ..._parsed(RecoveryKey.parse(input)),
      };
  return _set(
    '32 Crockford characters, 8 groups, 4-byte SHA-256 checksum',
    <Map<String, Object?>>[
      for (int i = 0; i < keys.length; i++)
        <String, Object?>{
          'name': 'format-$i',
          'pins': 'RecoveryKey.format',
          'keyB64': _b64(keys[i]),
          'text': RecoveryKey.format(keys[i]),
        },
      parse('lower-case', 'case is ignored', text.toLowerCase()),
      parse('no-hyphens', 'hyphens are optional', plain),
      parse('spaces', 'spaces in place of hyphens', text.replaceAll('-', ' ')),
      parse(
        'letter-i',
        'I reads as 1',
        _withOneAndZero(keys).replaceAll('1', 'I'),
      ),
      parse(
        'letter-l',
        'L, in lower case, reads as 1',
        _withOneAndZero(keys).replaceAll('1', 'l'),
      ),
      parse(
        'letter-o',
        'O reads as 0',
        _withOneAndZero(keys).replaceAll('0', 'O'),
      ),
      parse(
        'bad-checksum',
        'a changed checksum character is located',
        _swap(plain, 31),
      ),
      parse(
        'one-wrong',
        'one changed key character is located by position',
        _swap(plain, 3),
      ),
      parse(
        'two-wrong',
        'two changed characters are not',
        _swap(_swap(plain, 3), 10),
      ),
      parse(
        'bad-character',
        'U is not in the alphabet',
        'U${plain.substring(1)}',
      ),
      parse('short', 'one character short', plain.substring(1)),
      <String, Object?>{
        'name': 'household-qr',
        'pins': 'the QR payload is the prefix and the code text',
        'codeB64': _b64(invite.code),
        'qrPayload': invite.qrPayload,
        'parsesBack': HouseholdInvite.parse(invite.qrPayload)?.text == text,
        'prefixAndGarbage': HouseholdInvite.parse(
          '${HouseholdInvite.qrPrefix}NOT-A-CODE',
        )?.text,
      },
    ],
  );
}

// The first formatted key holding a 1 and a 0.
String _withOneAndZero(List<Uint8List> keys) {
  for (final Uint8List k in keys) {
    final String t = RecoveryKey.format(k);
    if (t.contains('1') && t.contains('0')) return t;
  }
  throw StateError('No seeded key holds both a 1 and a 0');
}

// 8. Restore's deterministic ids.
Map<String, Object?> restoreIds() {
  String id(String collection, StoredDocument doc) => restoredID(
    collection,
    doc,
    sourceUid: _source,
    destinationUid: _destination,
  );
  const StoredDocument doc = (id: 'doc-1', data: <String, dynamic>{});
  const StoredDocument dayNote = (
    id: '${_source}_2026-01-02',
    data: <String, dynamic>{'day': '2026-01-02'},
  );
  return _set(
    'restoredID for every owned collection and household shelf',
    <Map<String, Object?>>[
      for (final String collection in Account.ownedCollections)
        <String, Object?>{
          'name': collection,
          'pins': switch (collection) {
            'dayNotes' => 'fixed by the rules: {destinationUid}_{day}',
            'trainingProfiles' || 'coachState' => 'the destination uid',
            _ =>
              'SHA-256 of penchant:v1:restore-id:{source}\\n{collection}\\n'
                  '{id}\\n{destination}; 20 characters of [A-Za-z0-9], '
                  'digest byte mod 62',
          },
          'collection': collection,
          'docId': collection == 'dayNotes' ? dayNote.id : doc.id,
          'day': collection == 'dayNotes' ? '2026-01-02' : null,
          'sourceUid': _source,
          'destinationUid': _destination,
          'id': id(collection, collection == 'dayNotes' ? dayNote : doc),
        },
      for (final HouseholdShelf shelf in HouseholdShelf.values)
        <String, Object?>{
          'name': 'households/${shelf.name}',
          'pins': 'a household document not brought in from the member',
          'collection': '$householdsCollection/${shelf.name}',
          'docId': doc.id,
          'sourceUid': _source,
          'destinationUid': _destination,
          'id': id('$householdsCollection/${shelf.name}', doc),
        },
      <String, Object?>{
        'name': 'tap-meal',
        'pins':
            "a tap's meal takes its entry's restored id: "
            "restoredID('activities', entry)",
        'collection': 'activities',
        'docId': 'entry-1',
        'sourceUid': _source,
        'destinationUid': _destination,
        'id': id('activities', (id: 'entry-1', data: <String, dynamic>{})),
      },
    ],
  );
}

Map<String, Object?> _tree(Map<String, List<StoredDocument>> collections) =>
    <String, Object?>{
      for (final MapEntry<String, List<StoredDocument>>(:key, :value)
          in collections.entries)
        key: <Object?>[
          for (final StoredDocument d in value)
            <String, Object?>{
              'id': d.id,
              'data': BackupFile.encodeFields(d.data, '$key/${d.id}'),
            },
        ],
    };

// 9. Whole backup files and what opening them refuses.
Future<Map<String, Object?>> backupFiles() async {
  final _Aes aes = _Aes(109);
  final JournalKey journal = JournalKey.generate(Random(13));
  final Uint8List recovery = RecoveryKey.generate(Random(14));
  final Uint8List otherRecovery = RecoveryKey.generate(Random(15));
  final HouseholdKey household = HouseholdKey.generate(Random(16));
  final Sealer js = journal.sealer(aes.a256);
  final Sealer hs = household.sealer(aes.a256);
  final Timestamp at = Timestamp(1767323045, 500000000);
  final DateTime createdAt = DateTime.utc(2026, 1, 2, 3, 4, 5);
  final KeyRecord record = KeyRecord(
    keyID: keyIDOf(journal),
    wrapped: await journal.wrap(
      aes128: aes.a128,
      recoveryKey: recovery,
      uid: _source,
    ),
    createdAt: createdAt,
  );
  final Map<String, List<StoredDocument>> collections =
      <String, List<StoredDocument>>{
        'vices': <StoredDocument>[
          (
            id: 'vice-1',
            data: <String, dynamic>{
              'ownerID': _source,
              'createdAt': at,
              'archived': false,
              'sealed': Blob(
                await js.sealFields(<String, Object?>{
                  'name': 'Tea',
                  'unit': 'cups',
                }, aad: utf8.encode('vices/vice-1')),
              ),
            },
          ),
        ],
        'activities': <StoredDocument>[
          (
            id: 'entry-1',
            data: <String, dynamic>{
              'ownerID': _source,
              'viceID': 'vice-1',
              'quantity': 2,
              'amount': 1.5,
              'createdAt': at,
              'sealed': Blob(
                await js.sealFields(<String, Object?>{
                  'triggers': <String>['bored'],
                }, aad: utf8.encode('activities/entry-1')),
              ),
            },
          ),
        ],
        'dayNotes': <StoredDocument>[
          (
            id: '${_source}_2026-01-02',
            data: <String, dynamic>{
              'ownerID': _source,
              'day': '2026-01-02',
              'nested': <String, dynamic>{'a': 1, 'b': 2.5},
            },
          ),
        ],
      };
  final HouseholdBackup shelf = HouseholdBackup(
    hid: _hid,
    keyID: household.keyID,
    wrapped: await household.wrapFor(
      aes256: aes.a256,
      journalKey: journal,
      hid: _hid,
      uid: _source,
    ),
    summary: await hs.sealFile(
      utf8.encode('{"v":1}'),
      aad: utf8.encode(householdSummaryContext(_hid, _source)),
    ),
    shelves: <String, List<StoredDocument>>{
      'kitchenItems': <StoredDocument>[
        (
          id: 'item-1',
          data: <String, dynamic>{
            'rev': 1,
            'createdAt': at,
            'sealed': Blob(
              await hs.sealFile(
                utf8.encode('{"name":"Oats"}'),
                aad: utf8.encode(
                  sealContext(
                    householdShelfPath(_hid, HouseholdShelf.kitchenItems),
                    'item-1',
                  ),
                ),
              ),
            ),
          },
        ),
      ],
    },
  );
  final Uint8List v2 = await BackupFile.write(
    uid: _source,
    journalKey: journal,
    record: record,
    collections: collections,
    households: <HouseholdBackup>[shelf],
    aes256: aes.a256,
    createdAt: createdAt,
  );
  final Uint8List v1 = await _formatOne(
    journal: journal,
    record: record,
    collections: collections,
    aes256: aes.a256,
    createdAt: createdAt,
  );

  Future<Map<String, Object?>> opened(
    String name,
    String pins,
    Uint8List f,
  ) async {
    final OpenedBackup o = await BackupFile.open(
      f,
      recoveryKey: recovery,
      aes128: aes.a128,
      aes256: aes.a256,
    );
    final int bodyStart = 13 + ByteData.sublistView(f, 9, 13).getUint32(0);
    final Uint8List payload = await journal
        .sealer(aes.a256)
        .openFile(
          f.sublist(bodyStart, bodyStart + o.header.bodyLength),
          aad: f.sublist(0, bodyStart),
        );
    return <String, Object?>{
      'name': name,
      'pins': pins,
      'recoveryKeyB64': _b64(recovery),
      'recoveryKeyText': RecoveryKey.format(recovery),
      'bodyAadLength': bodyStart,
      'bodyPayloadB64': _b64(payload),
      'bodyPaddedB64': _b64(Sealer.padFile(payload)),
      'journalKeyB64': _b64(journal.bytes),
      'fileB64': _b64(f),
      'header': <String, Object?>{
        'createdAtMs': o.header.createdAt.millisecondsSinceEpoch,
        'uid': o.header.uid,
        'keyID': o.header.keyID,
        'wrappedB64': _b64(o.header.wrapped),
        'bodyLength': o.header.bodyLength,
      },
      'collections': _tree(o.collections),
      'households': <Object?>[
        for (final HouseholdBackup h in o.households)
          <String, Object?>{
            'hid': h.hid,
            'keyID': h.keyID,
            'householdKeyB64': _b64(household.bytes),
            'wrappedB64': _b64(h.wrapped),
            'summaryB64': h.summary == null ? null : _b64(h.summary!),
            'collections': _tree(h.shelves),
          },
      ],
    };
  }

  Future<Map<String, Object?>> refused(
    String name,
    String pins,
    Uint8List f, {
    Uint8List? key,
  }) async => <String, Object?>{
    'name': name,
    'pins': pins,
    'recoveryKeyB64': _b64(key ?? recovery),
    'fileB64': _b64(f),
    'failure': await _failure(
      () => BackupFile.open(
        f,
        recoveryKey: key ?? recovery,
        aes128: aes.a128,
        aes256: aes.a256,
      ),
    ),
  };

  Uint8List rechecked(Uint8List f) {
    final int end = f.length - BackupFile.checksumLength;
    return Uint8List.fromList(<int>[
      ...f.sublist(0, end),
      ...const DartSha256().hashSync(f.sublist(0, end)).bytes,
    ]);
  }

  final Uint8List bodyFlipped = Uint8List.fromList(v2)
    ..[v2.length - BackupFile.checksumLength - 1] ^= 0x01;
  return _set(
    'docs/backup-format.md: magic, version, header, body, SHA-256',
    <Map<String, Object?>>[
      await opened('format-2', 'a format 2 file with one household', v2),
      await opened(
        'format-1',
        'composed by this generator from the public pieces (BackupFile.write '
            'writes only format 2): version byte 1, no households',
        v1,
      ),
      await refused(
        'truncated',
        'one byte short',
        Uint8List.fromList(v2.sublist(0, v2.length - 1)),
      ),
      await refused(
        'one-longer',
        'one trailing byte',
        Uint8List.fromList(<int>[...v2, 0]),
      ),
      await refused(
        'bad-checksum',
        'the last checksum byte flipped',
        Uint8List.fromList(v2)..[v2.length - 1] ^= 0x01,
      ),
      await refused(
        'body-changed',
        'a body byte flipped and the checksum made again',
        rechecked(bodyFlipped),
      ),
      await refused(
        'wrong-key',
        'another recovery key',
        v2,
        key: otherRecovery,
      ),
      await refused(
        'version-3',
        'version byte 3, refused before the checksum',
        Uint8List.fromList(v2)..[BackupFile.magic.length] = 3,
      ),
      await refused(
        'header-over-4096',
        'a header length of 4097',
        Uint8List.fromList(v2)..setRange(9, 13, <int>[0, 0, 0x10, 0x01]),
      ),
    ],
  );
}

Future<Uint8List> _formatOne({
  required JournalKey journal,
  required KeyRecord record,
  required Map<String, List<StoredDocument>> collections,
  required AesGcm aes256,
  required DateTime createdAt,
}) async {
  final Uint8List payload = utf8.encode(
    jsonEncode(<String, Object?>{
      'collections': <String, Object?>{
        for (final MapEntry<String, List<StoredDocument>>(:key, :value)
            in collections.entries)
          key: <Object?>[
            for (final StoredDocument d in value)
              <String, Object?>{
                'id': d.id,
                'data': BackupFile.encodeFields(d.data, '$key/${d.id}'),
              },
          ],
      },
    }),
  );
  final int bodyLength = Sealer.overhead + Sealer.padFile(payload).length;
  final Uint8List header = utf8.encode(
    jsonEncode(<String, Object?>{
      'createdAt': createdAt.toUtc().millisecondsSinceEpoch,
      'uid': _source,
      'keyID': record.keyID,
      'wrapped': base64.encode(record.wrapped),
      'bodyLength': bodyLength,
    }),
  );
  final Uint8List prefix = Uint8List.fromList(<int>[
    ...BackupFile.magic,
    1,
    ...(ByteData(4)..setUint32(0, header.length)).buffer.asUint8List(),
    ...header,
  ]);
  final Uint8List body = await journal
      .sealer(aes256)
      .sealFile(payload, aad: prefix);
  final List<int> unchecked = <int>[...prefix, ...body];
  return Uint8List.fromList(<int>[
    ...unchecked,
    ...const DartSha256().hashSync(unchecked).bytes,
  ]);
}

// 10, in part: how numbers inside an envelope come out of openFields.
Future<Map<String, Object?>> envelopeNumbers() async {
  final _Aes aes = _Aes(110);
  final JournalKey key = JournalKey.generate(Random(17));
  final Sealer sealer = key.sealer(aes.a256);
  const String context = 'activities/entry-1';
  final List<int> aad = utf8.encode(context);
  return _set(
    'numbers in sealed JSON: Dart reads 3 as int, 3.0 and 1e2 as '
    'double',
    <Map<String, Object?>>[
      for (final String number in <String>['3', '3.0', '1e2'])
        await () async {
          final Uint8List json = utf8.encode('{"quantity":$number}');
          final Uint8List padded = Sealer.pad(json, 64);
          final Uint8List envelope = await sealer.seal(padded, aad: aad);
          final Object? value = (await sealer.openFields(
            envelope,
            aad: aad,
          ))['quantity'];
          return <String, Object?>{
            ...await _envelope(
              name: 'number-$number',
              pins: 'the JSON text $number inside a field envelope',
              key: key.bytes,
              padded: padded,
              aad: aad,
              envelope: envelope,
              context: context,
              extra: <String, Object?>{'jsonB64': _b64(json)},
            ),
            'dartType': value is int ? 'int' : 'double',
            'value': value,
          };
        }(),
    ],
  );
}

Map<String, Object?> _day(DateTime d) => <String, Object?>{
  'dayKey': dayKey(d),
  'epochMs': d.millisecondsSinceEpoch,
  'offsetMinutes': d.timeZoneOffset.inMinutes,
};

// 11. Day keys and measures.
Map<String, Object?> daysAndMeasures() {
  expect(
    DateTime(2026, 7, 1).timeZoneOffset,
    const Duration(hours: 1),
    reason: 'Run with TZ=$_zone',
  );
  expect(DateTime(2026, 1, 1).timeZoneOffset, Duration.zero);
  Map<String, Object?> instant(String name, DateTime utc) => <String, Object?>{
    'name': name,
    'pins': 'startOfDay of a UTC instant in $_zone',
    'utcMs': utc.millisecondsSinceEpoch,
    ..._day(startOfDay(utc.toLocal())),
  };
  Map<String, Object?> add(String name, DateTime day, int n) =>
      <String, Object?>{
        'name': name,
        'pins': 'addDays keeps local midnight',
        'from': dayKey(day),
        'days': n,
        ..._day(addDays(day, n)),
      };
  Map<String, Object?> between(String name, DateTime a, DateTime b) =>
      <String, Object?>{
        'name': name,
        'pins': 'daysBetween counts calendar days',
        'from': dayKey(a),
        'to': dayKey(b),
        'days': daysBetween(a, b),
      };
  Map<String, Object?> parse(String key) {
    final DateTime? d = parseDayKey(key);
    return <String, Object?>{
      'name': 'parse-$key',
      'pins': 'parseDayKey accepts only what dayKey writes',
      'input': key,
      'parsed': d == null ? null : _day(d),
    };
  }

  Map<String, Object?> measure(int quantity, double? amount) =>
      <String, Object?>{
        'name': 'measure-$quantity-$amount',
        'pins': 'measureOf: amount wins unless quantity was edited',
        'quantity': quantity,
        'amount': amount,
        'measure': measureOf(quantity, amount),
      };
  Map<String, Object?> stored(num value) {
    final StoredMeasure s = storedMeasure(value);
    return <String, Object?>{
      'name': 'stored-$value',
      'pins': 'storedMeasure: what a write stores',
      'value': value,
      'quantity': s.quantity,
      'amount': s.amount,
    };
  }

  Map<String, Object?> limit(String name, String text, String? error) =>
      <String, Object?>{
        'name': name,
        'pins': 'bounds count UTF-16 code units, as the rules do',
        'text': text,
        'utf16Length': text.length,
        'accepted': error == null,
      };
  const String face = '\u{1F600}';
  return <String, Object?>{
    'generator': 'test/known_answers_test.dart',
    'zone': _zone,
    'pins':
        'day keys across both daylight-saving changes and a year end; '
        'measures; UTF-16 bounds',
    'cases': <Map<String, Object?>>[
      add('spring-add-1', DateTime(2026, 3, 28), 1),
      add('spring-add-2', DateTime(2026, 3, 28), 2),
      instant('spring-0030Z', DateTime.utc(2026, 3, 29, 0, 30)),
      instant('spring-2330Z', DateTime.utc(2026, 3, 29, 23, 30)),
      between('spring-between', DateTime(2026, 3, 28), DateTime(2026, 3, 30)),
      add('autumn-add-1', DateTime(2026, 10, 24), 1),
      add('autumn-add-2', DateTime(2026, 10, 24), 2),
      instant('autumn-0030Z', DateTime.utc(2026, 10, 25, 0, 30)),
      instant('autumn-2330Z', DateTime.utc(2026, 10, 25, 23, 30)),
      between('autumn-between', DateTime(2026, 10, 24), DateTime(2026, 10, 26)),
      add('year-end-add', DateTime(2026, 12, 31), 1),
      between('year-end-between', DateTime(2026, 12, 30), DateTime(2027, 1, 2)),
      parse('2026-03-29'),
      parse('2026-10-25'),
      parse('2028-02-29'),
      parse('2026-02-30'),
      parse('2026-2-03'),
      measure(1, null),
      measure(2, 1.5),
      measure(3, 1.5),
      measure(1, 0.25),
      measure(1, 1.0),
      stored(3),
      stored(1.5),
      stored(0.25),
      limit('name-60', 'a' * 60, viceNameError('a' * 60)),
      limit('name-61', 'a' * 61, viceNameError('a' * 61)),
      limit('name-30-faces', face * 30, viceNameError(face * 30)),
      limit(
        'name-30-faces-and-a',
        '${face * 30}a',
        viceNameError('${face * 30}a'),
      ),
      limit('unit-20', face * 10, unitLabelError(face * 10)),
      limit('unit-21', '${face * 10}a', unitLabelError('${face * 10}a')),
      limit('note-500', face * 250, noteError(face * 250)),
      limit('note-501', '${face * 250}a', noteError('${face * 250}a')),
      limit('trigger-60', face * 30, triggersError(<String>[face * 30])),
      limit(
        'trigger-61',
        '${face * 30}a',
        triggersError(<String>['${face * 30}a']),
      ),
    ],
  };
}

// A Firestore that only records what each document's set or update was
// handed, so the real write paths can run without a backend. Ids are fixed:
// a generated id is [_generatedID].
const String _generatedID = 'generated-1';
final Timestamp _serverTime = Timestamp.fromMillisecondsSinceEpoch(
  1793611800000,
);

class _Db extends Fake implements FirebaseFirestore {
  final Map<String, Map<String, dynamic>> written =
      <String, Map<String, dynamic>>{};

  void merge(String path, Map<Object, Object?> data) => written[path] =
      <String, dynamic>{...written[path]!, ...data.cast<String, dynamic>()};

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      _Col(this, path);

  // One attempt, run at once against what was written so far.
  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) => transactionHandler(_Tx(this));
}

class _Tx extends Fake implements Transaction {
  _Tx(this._db);

  final _Db _db;

  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
    DocumentReference<T> documentReference,
  ) async =>
      _Snap(
            documentReference as DocumentReference<Map<String, dynamic>>,
            _db.written[documentReference.path],
          )
          as DocumentSnapshot<T>;

  @override
  Transaction set<T>(
    DocumentReference<T> documentReference,
    T data, [
    SetOptions? options,
  ]) {
    _db.written[documentReference.path] = data as Map<String, dynamic>;
    return this;
  }

  @override
  Transaction update(
    DocumentReference documentReference,
    Map<Object, Object?> data,
  ) {
    _db.merge(documentReference.path, data);
    return this;
  }
}

class _Snap extends Fake implements DocumentSnapshot<Map<String, dynamic>> {
  _Snap(this.reference, this._data);

  @override
  final DocumentReference<Map<String, dynamic>> reference;
  final Map<String, dynamic>? _data;

  @override
  String get id => reference.id;

  @override
  bool get exists => _data != null;

  @override
  Map<String, dynamic>? data() => _data;
}

class _Col extends Fake implements CollectionReference<Map<String, dynamic>> {
  _Col(this._db, this.path);

  final _Db _db;

  @override
  final String path;

  @override
  String get id => path.split('/').last;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) =>
      _Doc(_db, this, path ?? _generatedID);

  // A profile's lookup: no answer, so the write is a create.
  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => _NoAnswer();
}

class _NoAnswer extends Fake implements Query<Map<String, dynamic>> {
  @override
  Query<Map<String, dynamic>> limit(int limit) => this;

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) =>
      Future<QuerySnapshot<Map<String, dynamic>>>.error(
        FirebaseException(plugin: 'known-answers', code: 'unavailable'),
      );
}

class _Doc extends Fake implements DocumentReference<Map<String, dynamic>> {
  _Doc(this._db, this.parent, this.id);

  final _Db _db;

  @override
  final CollectionReference<Map<String, dynamic>> parent;

  @override
  final String id;

  @override
  String get path => '${parent.path}/$id';

  @override
  CollectionReference<Map<String, dynamic>> collection(String name) =>
      _Col(_db, '$path/$name');

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async {
    _db.written[path] = data;
  }

  @override
  Future<void> update(Map<Object, Object?> data) async => _db.merge(path, data);
}

// What the server keeps: a server timestamp as [_serverTime], a DateTime as
// a Timestamp.
Map<String, dynamic> _asStored(Map<String, dynamic> data) => <String, dynamic>{
  for (final MapEntry<String, dynamic>(:key, :value) in data.entries)
    key: switch (value) {
      FieldValue() => _serverTime,
      final DateTime d => Timestamp.fromDate(d),
      _ => value,
    },
};

Object? _time(Timestamp t) => <int>[t.seconds, t.nanoseconds];

Map<String, Object?> _viceModel(Vice v) => <String, Object?>{
  'id': v.id,
  'name': v.name,
  'unit': v.unit.name,
  'ownerID': v.ownerID,
  'createdAt': _time(v.createdAt),
  'archived': v.archived,
  'locked': v.locked,
  'category': v.category.name,
  'categoryStored': v.categoryStored,
  'unitLabel': v.unitLabel,
  'unitSingular': v.unitSingular,
  'costPerUnit': v.costPerUnit,
  'currency': v.currency,
  'line': v.line?.content,
  'strength': v.strength?.content,
};

Map<String, Object?> _activityModel(ViceActivity a) => <String, Object?>{
  'id': a.id,
  'viceID': a.viceID,
  'quantity': a.quantity,
  'amount': a.amount,
  'ownerID': a.ownerID,
  'createdAt': _time(a.createdAt),
  'locked': a.locked,
  'content': a.content.toMap(),
};

// 10. Stored documents: each written by the real TrackerWrites, sealed with
// a seeded key, then parsed by the real reader. Then legacy shapes, which no
// current build writes, parsed the same way.
Future<Map<String, Object?>> storedDocuments() async {
  final _Aes aes = _Aes(111);
  final JournalKey journal = JournalKey.generate(Random(31));
  final JournalFieldSealer sealer = JournalFieldSealer(
    journal.sealer(aes.a256),
  );
  final _Db db = _Db();
  final TrackerWrites writes = TrackerWrites(
    db,
    sealer: sealer,
    zone: () => _zone,
    uid: () => _source,
  );
  final SealedOpener opener = SealedOpener(
    JournalFieldSealer(journal.sealer(AesGcm.with256bits())),
  );
  final DateTime at = DateTime(2026, 11, 2, 21, 40);

  await withClock(Clock.fixed(at), () async {
    await writes
        .addVice(
          ownerID: _source,
          name: 'Tea',
          unit: Unit.values.first,
          category: ViceCategory.caffeine,
          unitAndPrice: (
            unitLabel: 'cups',
            unitSingular: 'cup',
            costPerUnit: null,
            currency: null,
          ),
          line: const HabitLine(3, LinePeriod.day),
        )
        .done;
    await writes
        .recordActivity(
          'entry-1',
          ownerID: _source,
          viceID: _generatedID,
          quantity: 2,
          amount: 1.5,
          createdAt: at,
          triggers: const <String>['work', 'tired'],
          urge: 3,
          note: 'After the late meeting. 🌙',
          loggedVia: LoggedVia.sheet,
        )
        .done;
    await writes
        .setDayNote(
          ownerID: _source,
          day: '2026-11-02',
          text: 'A long day.',
          triggers: const <String>['work'],
        )
        .done;
    await writes
        .recordUrge(
          'urge-1',
          ownerID: _source,
          viceID: _generatedID,
          createdAt: at,
          strength: 4,
        )
        .done;
    await writes
        .recordCheckIn(
          'check-in-1',
          ownerID: _source,
          createdAt: at,
          strength: 2,
          promptedAt: DateTime(2026, 11, 2, 21, 30),
          via: CheckInVia.notification,
        )
        .done;
    await writes
        .recordMood(
          'mood-1',
          ownerID: _source,
          createdAt: at,
          log: const MoodLog(
            feelings: <MoodFeeling>[MoodFeeling(family: 'calm', strength: 2)],
            about: <String>['work'],
          ),
        )
        .done;
  });

  Future<Map<String, Object?>> stored(
    String collection,
    String id,
    String pins,
    Future<Object?> Function(Map<String, dynamic> json) parse,
  ) async {
    final Map<String, dynamic> json = _asStored(db.written['$collection/$id']!);
    final Uint8List envelope = (json[sealedField] as Blob).bytes;
    final String context = sealContext(collection, id);
    final List<int> aad = utf8.encode(context);
    final SecretBox box = SecretBox(
      envelope.sublist(1 + Sealer.nonceLength, envelope.length - 16),
      nonce: envelope.sublist(1, 1 + Sealer.nonceLength),
      mac: Mac(envelope.sublist(envelope.length - 16)),
    );
    final List<int> padded = await AesGcm.with256bits().decrypt(
      box,
      secretKey: SecretKey(journal.bytes),
      aad: aad,
    );
    final int length = (padded[0] << 8) | padded[1];
    return <String, Object?>{
      ...await _envelope(
        name: '$collection-stored',
        pins: pins,
        key: journal.bytes,
        padded: padded,
        aad: aad,
        envelope: envelope,
        context: context,
        extra: <String, Object?>{
          'jsonB64': _b64(padded.sublist(2, 2 + length)),
        },
      ),
      'collection': collection,
      'id': id,
      'stored': BackupFile.encodeFields(json, '$collection/$id'),
      'parsed': await parse(json),
    };
  }

  Future<Map<String, Object?>> legacy(
    String name,
    String pins,
    String collection,
    String id,
    Map<String, dynamic> json,
    Object? Function(Map<String, dynamic> json) parse,
  ) async => <String, Object?>{
    'name': name,
    'pins': pins,
    'collection': collection,
    'id': id,
    'stored': BackupFile.encodeFields(json, '$collection/$id'),
    'parsed': parse(json),
  };

  Map<String, Object?> legacyVice(Map<String, dynamic> json) =>
      _viceModel(Vice.fromJson(id: 'vice-old', json: json));
  Map<String, Object?> legacyEntry(Map<String, dynamic> json) =>
      _activityModel(ViceActivity.fromJson(id: 'entry-old', json: json));
  final Timestamp made = Timestamp.fromMillisecondsSinceEpoch(1700000000000);
  Map<String, dynamic> entry(Object? quantity) => <String, dynamic>{
    'ownerID': _source,
    'viceID': 'vice-old',
    'createdAt': made,
    'quantity': quantity,
    'triggers': <String>['work'],
  };

  return _set(
    'stored documents as TrackerWrites writes them and the parsed model '
    'the Dart reader makes; createdAt and updatedAt that the server stamps '
    'are a fixed time here',
    <Map<String, Object?>>[
      await stored(
        'vices',
        _generatedID,
        'TrackerWrites.addVice; parsed by Vice.fromJson after SealedOpener',
        (Map<String, dynamic> json) async => _viceModel(
          Vice.fromJson(
            id: _generatedID,
            json: json,
            opened: await opener.open('vices', _generatedID, json),
          ),
        ),
      ),
      await stored(
        'activities',
        'entry-1',
        'TrackerWrites.recordActivity; parsed by ViceActivity.fromJson',
        (Map<String, dynamic> json) async => _activityModel(
          ViceActivity.fromJson(
            id: 'entry-1',
            json: json,
            opened: await opener.open('activities', 'entry-1', json),
          ),
        ),
      ),
      await stored(
        'dayNotes',
        dayNoteID(_source, '2026-11-02'),
        'TrackerWrites.setDayNote; parsed by DayNote.fromJson',
        (Map<String, dynamic> json) async {
          final String id = dayNoteID(_source, '2026-11-02');
          final DayNote n = DayNote.fromJson(
            id: id,
            json: json,
            opened: await opener.open('dayNotes', id, json),
          );
          return <String, Object?>{
            'id': n.id,
            'ownerID': n.ownerID,
            'day': n.day,
            'createdAt': _time(n.createdAt),
            'text': n.text,
            'triggers': n.triggers,
            'followUp': n.followUp == null ? null : 'present',
            'locked': n.locked,
          };
        },
      ),
      await stored(
        'urges',
        'urge-1',
        'TrackerWrites.recordUrge; parsed by Urge.fromJson',
        (Map<String, dynamic> json) async {
          final Urge u = Urge.fromJson(
            id: 'urge-1',
            json: json,
            opened: await opener.open('urges', 'urge-1', json),
          );
          return <String, Object?>{
            'id': u.id,
            'ownerID': u.ownerID,
            'viceID': u.viceID,
            'createdAt': _time(u.createdAt),
            'content': u.content.toMap(),
            'locked': u.locked,
          };
        },
      ),
      await stored(
        'checkIns',
        'check-in-1',
        'TrackerWrites.recordCheckIn; parsed by CheckInContent.read',
        (Map<String, dynamic> json) async => <String, Object?>{
          'ownerID': json['ownerID'],
          'content': CheckInContent.read(
            (await opener.open('checkIns', 'check-in-1', json))!,
          ).toMap(),
        },
      ),
      await stored(
        'moods',
        'mood-1',
        'TrackerWrites.recordMood; parsed by Mood.fromJson',
        (Map<String, dynamic> json) async {
          final Mood m = Mood.fromJson(
            id: 'mood-1',
            json: json,
            opened: await opener.open('moods', 'mood-1', json),
          );
          return <String, Object?>{
            'id': m.id,
            'ownerID': m.ownerID,
            'createdAt': _time(m.createdAt),
            'content': m.content?.toMap(),
          };
        },
      ),
      await legacy(
        'legacy-plaintext-habit',
        'a habit written before sealing, with no archived field and a unit '
            'this build does not know',
        'vices',
        'vice-old',
        <String, dynamic>{
          'ownerID': _source,
          'createdAt': made,
          'name': 'Coffee',
          'unit': 'spoonful',
          'category': 'caffeine',
        },
        legacyVice,
      ),
      await legacy(
        'legacy-plaintext-entry',
        'an entry written before sealing, triggers in plaintext',
        'activities',
        'entry-old',
        entry(1),
        legacyEntry,
      ),
      for (final (String name, Object? quantity) in <(String, Object?)>[
        ('quantity-0', 0),
        ('quantity-2.0', 2.0),
        ('quantity-text-3', '3'),
      ])
        await legacy(
          'legacy-$name',
          'a plaintext entry whose quantity is stored as $quantity '
              '(${quantity.runtimeType})',
          'activities',
          'entry-old',
          entry(quantity),
          legacyEntry,
        ),
    ],
  );
}

// Records the stored document at [path] and the envelope in its [field]:
// a file envelope when [file], else a field envelope. [opener] is a plain
// sealer under [key], used to take out the payload.
Future<Map<String, Object?>> _storedCase(
  _Db db, {
  required String path,
  required String pins,
  required List<int> key,
  required Sealer opener,
  required bool file,
  required Future<Object?> Function(Map<String, dynamic> json, List<int> body)
  parse,
  String field = sealedField,
  String? context,
}) async {
  final Map<String, dynamic> json = _asStored(db.written[path]!);
  final Uint8List envelope = (json[field] as Blob).bytes;
  final String aadText = context ?? path;
  final List<int> aad = utf8.encode(aadText);
  final SecretBox box = SecretBox(
    envelope.sublist(1 + Sealer.nonceLength, envelope.length - 16),
    nonce: envelope.sublist(1, 1 + Sealer.nonceLength),
    mac: Mac(envelope.sublist(envelope.length - 16)),
  );
  final List<int> padded = await AesGcm.with256bits().decrypt(
    box,
    secretKey: SecretKey(key),
    aad: aad,
  );
  final List<int> body;
  if (file) {
    body = await opener.openFile(envelope, aad: aad);
    expect(Sealer.padFile(body), padded, reason: path);
  } else {
    final int length = (padded[0] << 8) | padded[1];
    body = padded.sublist(2, 2 + length);
  }
  final int slash = path.lastIndexOf('/');
  return <String, Object?>{
    ...await _envelope(
      name: '${path.substring(0, slash)}-$field',
      pins: pins,
      key: key,
      padded: padded,
      aad: aad,
      envelope: envelope,
      context: aadText,
      extra: <String, Object?>{
        'envelope': file ? 'file' : 'field',
        'field': field,
        file ? 'payloadB64' : 'jsonB64': _b64(body),
      },
    ),
    'path': path,
    'stored': BackupFile.encodeFields(json, path),
    'parsed': await parse(json, body),
  };
}

// 13. Stored documents for training, the coach, food and the household,
// each written by its real store into the stand-in above and parsed by the
// real reader. `parsed` is the model the reader makes, written back with its
// own toJson. Batches, coach photos and the food budget are on the approved
// cut list and are left out.
Future<Map<String, Object?>> moreStoredDocuments() async {
  final _Aes aes = _Aes(113);
  final JournalKey journal = JournalKey.generate(Random(41));
  final HouseholdKey hkey = HouseholdKey.generate(Random(42));
  final JournalFieldSealer sealer = JournalFieldSealer(
    journal.sealer(aes.a256),
  );
  final Sealer journalPlain = journal.sealer(AesGcm.with256bits());
  final Sealer householdPlain = hkey.sealer(AesGcm.with256bits());
  final SealedOpener opener = SealedOpener(JournalFieldSealer(journalPlain));
  final _Db db = _Db();
  final TrackerWrites writes = TrackerWrites(
    db,
    sealer: sealer,
    zone: () => _zone,
    uid: () => _source,
  );
  final HouseholdOpen household = HouseholdOpen(
    HouseholdRecord(
      hid: _hid,
      members: const <String>[_source],
      createdBy: _source,
      keyID: hkey.keyID,
    ),
    hkey,
    aes256: aes.a256,
  );
  final FirestoreHouseholdRemote remote = FirestoreHouseholdRemote(db);
  final DateTime at = DateTime(2026, 11, 2, 21, 40);
  final DateTime day = DateTime(2026, 11, 2);
  final String week = dayKey(day);
  final MealPlan plan = MealPlan(
    weekStart: day,
    kcal: 2200,
    at: at,
    why: 'Quick dinners on work days.',
    avoid: const <String>['mushrooms'],
    days: <PlanDay>[
      PlanDay(
        day: day,
        meals: const <PlannedMeal>[
          PlannedMeal(
            slot: MealSlot.dinner,
            name: 'Lentil soup',
            servings: 2,
            minutes: 30,
            per: MealFigures(
              kcal: 420,
              proteinG: 22,
              carbG: 60,
              fatG: 8,
              fibreG: 12,
            ),
            ingredients: <Ingredient>[
              Ingredient(
                name: 'red lentils',
                amount: 150,
                unit: IngredientUnit.g,
              ),
              Ingredient(name: 'stock', amount: 800, unit: IngredientUnit.ml),
            ],
            steps: <String>[
              'Rinse the lentils.',
              'Simmer them in the stock for 25 minutes.',
              'Blend half and stir it back in.',
            ],
          ),
        ],
      ),
    ],
  );
  const ShoppingTicks ticks = ShoppingTicks(
    planAt: 1793612400000,
    lines: <String, ShopTick>{
      'oats': ShopTick(item: 'oats', added: 500, unit: KitchenUnit.g),
    },
  );
  final KitchenItem oats = KitchenItem(
    name: 'Oats',
    place: KitchenPlace.cupboard,
    at: at,
    amount: 500,
    unit: KitchenUnit.g,
    useBy: DateTime(2026, 12, 1),
    via: KitchenVia.person,
  );
  final Dependent child = Dependent(
    name: 'Child A',
    born: DateTime(2024, 5, 1),
    at: at,
    supplements: const <String>['vitamin D'],
  );

  await withClock(Clock.fixed(at), () async {
    await (await writes.saveTrainingProfile(
      TrainingProfile(
        weekSetAt: at,
        startedOn: day,
        birthYear: 1990,
        startWeek: 3,
        bodyKg: 72.5,
        equipment: const <Equipment>{},
      ),
    )).done;
    await (await writes.recordSessionLog(
      SessionLog(
        id: 'session-1',
        sessionKey: 'w3-d1',
        plannedFor: day,
        outcome: SessionOutcome.done,
        loggedAt: at,
        effort: 6,
        feltAfter: Felt.good,
        note: 'Felt strong. 💪',
      ),
    )).done;
    final FirestoreCoachStore coach = FirestoreCoachStore(db, sealer);
    await coach.update(
      _source,
      (CoachState c) => c.copyWith(runsPlan: true, seesHabits: true),
    );
    await coach.addMessage(
      _source,
      CoachMessage(
        role: MessageRole.person,
        at: at,
        text: 'How did this week go?',
      ),
      id: 'message-1',
    );
    await (await FirestoreMealStore(db, sealer).write(
      _source,
      MealWrite(
        'meal-1',
        createdAt: at,
        creates: true,
        entry: MealEntry(
          day: day,
          time: '19:30',
          text: 'Pasta and salad',
          at: at,
          items: const <MealItem>[
            MealItem(
              name: 'Pasta',
              amount: 180,
              unit: AmountUnit.g,
              est: true,
              nutrients: Nutrients(<Nutrient, double>{
                Nutrient.kcal: 280,
                Nutrient.proteinG: 10.5,
              }),
            ),
          ],
        ),
      ),
    )).done;
    await (await FirestoreWeighInStore(db, sealer).write(
      _source,
      WeighInWrite(
        'weigh-in-1',
        createdAt: at,
        creates: true,
        entry: WeighIn(at: at, kg: 72.5, waistCm: 81),
      ),
    )).done;
    await (await FirestoreKitchenStore(db, sealer).write(
      _source,
      KitchenWrite('kitchen-1', createdAt: at, creates: true, entry: oats),
    )).done;
    await (await FirestoreDependentStore(db, sealer).write(
      _source,
      DependentWrite('child-1', createdAt: at, creates: true, entry: child),
    )).done;
    final FirestoreMealPlanStore plans = FirestoreMealPlanStore(db, sealer);
    await (await plans.write(
      _source,
      MealPlanWrite('plan-1', creates: true, plan: plan),
    )).done;
    await (await plans.writeTicks('plan-1', ticks)).done;

    await (await HouseholdKitchenStore(remote, household).write(
      _source,
      KitchenWrite('kitchen-1', createdAt: at, creates: true, entry: oats),
    )).done;
    await (await HouseholdDependentStore(remote, household).write(
      _source,
      DependentWrite('child-1', createdAt: at, creates: true, entry: child),
    )).done;
    final HouseholdMealPlanStore shared = HouseholdMealPlanStore(
      remote,
      household,
    );
    await (await shared.write(
      _source,
      MealPlanWrite(week, creates: true, plan: plan),
    )).done;
    await (await shared.writeTicks(week, ticks)).done;
    // The tail of bringInOwnShelves, which stamps createdAt with
    // DateTime.now(), not the clock: the same remote change and sealing.
    await remote.change(
      _hid,
      HouseholdShelf.settings,
      householdBroughtInDoc,
      (SealedRecord? current) async => SealedPut(
        await sealHouseholdJson(
          household,
          HouseholdShelf.settings,
          householdBroughtInDoc,
          const HouseholdBroughtIn(<String>{}).adding(_source).toJson(),
        ),
        createdAt: at,
      ),
    );
    await HouseholdSummaryWrites(remote).write(
      household,
      _source,
      HouseholdSummary(at: day, name: 'Member A', words: 2),
      exists: false,
    );
  });

  Future<Map<String, Object?>?> personal(
    String collection,
    String id,
    Map<String, dynamic> json,
  ) => opener.open(collection, id, json);
  Future<Object?> shared(
    HouseholdShelf shelf,
    String id,
    Map<String, dynamic> json,
  ) => openHouseholdJson(
    household,
    shelf,
    SealedRecord(
      id: id,
      rev: json['rev'] as int,
      sealed: (json['sealed'] as Blob).bytes,
      createdAt: null,
    ),
  );
  Object? ticksOf(List<int> body) =>
      ShoppingTicks.fromJson(jsonDecode(utf8.decode(body)))!.toJson();
  final String shelves = 'households/$_hid';

  return _set(
    'stored documents for training, the coach, food and the household, as '
    'their real stores write them, and the parsed model the Dart reader '
    'makes, written back with its own toJson; times the server stamps are a '
    'fixed time here',
    <Map<String, Object?>>[
      await _storedCase(
        db,
        path: 'trainingProfiles/$_source',
        pins:
            'TrackerWrites.saveTrainingProfile (a create); parsed by '
            'readTrainingProfile, shown as trainingProfileContent',
        key: journal.bytes,
        opener: journalPlain,
        file: false,
        parse: (Map<String, dynamic> json, _) async => trainingProfileContent(
          readTrainingProfile(
            (await personal('trainingProfiles', _source, json))!,
          )!,
        ),
      ),
      await _storedCase(
        db,
        path: 'trainingSessions/session-1',
        pins:
            'TrackerWrites.recordSessionLog; parsed by SessionLogContent.read',
        key: journal.bytes,
        opener: journalPlain,
        file: false,
        parse: (Map<String, dynamic> json, _) async => SessionLogContent.read(
          'session-1',
          (await personal('trainingSessions', 'session-1', json))!,
        )!.toMap(),
      ),
      await _storedCase(
        db,
        path: 'coachState/$_source',
        pins:
            'FirestoreCoachStore.update, the first write (rev 1); parsed '
            'by decodeState',
        key: journal.bytes,
        opener: journalPlain,
        file: true,
        parse: (_, List<int> body) async => decodeState(body).toJson(),
      ),
      await _storedCase(
        db,
        path: 'coachMessages/message-1',
        pins: 'FirestoreCoachStore.addMessage; parsed by CoachMessage.fromJson',
        key: journal.bytes,
        opener: journalPlain,
        file: false,
        parse: (Map<String, dynamic> json, _) async => CoachMessage.fromJson(
          await personal('coachMessages', 'message-1', json),
        )!.toJson(),
      ),
      await _storedCase(
        db,
        path: 'meals/meal-1',
        pins: 'FirestoreMealStore.write; parsed by MealEntry.fromJson',
        key: journal.bytes,
        opener: journalPlain,
        file: true,
        parse: (Map<String, dynamic> json, _) async => MealEntry.fromJson(
          await personal('meals', 'meal-1', json),
        )!.toJson(),
      ),
      await _storedCase(
        db,
        path: 'weighIns/weigh-in-1',
        pins: 'FirestoreWeighInStore.write; parsed by WeighIn.fromJson',
        key: journal.bytes,
        opener: journalPlain,
        file: true,
        parse: (Map<String, dynamic> json, _) async => WeighIn.fromJson(
          await personal('weighIns', 'weigh-in-1', json),
        )!.toJson(),
      ),
      await _storedCase(
        db,
        path: 'kitchenItems/kitchen-1',
        pins: 'FirestoreKitchenStore.write; parsed by KitchenItem.fromJson',
        key: journal.bytes,
        opener: journalPlain,
        file: true,
        parse: (Map<String, dynamic> json, _) async => KitchenItem.fromJson(
          await personal('kitchenItems', 'kitchen-1', json),
        )!.toJson(),
      ),
      await _storedCase(
        db,
        path: 'dependents/child-1',
        pins: 'FirestoreDependentStore.write; parsed by Dependent.fromJson',
        key: journal.bytes,
        opener: journalPlain,
        file: true,
        parse: (Map<String, dynamic> json, _) async => Dependent.fromJson(
          await personal('dependents', 'child-1', json),
        )!.toJson(),
      ),
      await _storedCase(
        db,
        path: 'mealPlans/plan-1',
        pins: 'FirestoreMealPlanStore.write; parsed by MealPlan.fromJson',
        key: journal.bytes,
        opener: journalPlain,
        file: true,
        parse: (Map<String, dynamic> json, _) async => MealPlan.fromJson(
          await personal('mealPlans', 'plan-1', json),
        )!.toJson(),
      ),
      await _storedCase(
        db,
        path: 'mealPlans/plan-1',
        pins:
            'FirestoreMealPlanStore.writeTicks: the plan\'s ticks, beside '
            'its own envelope; parsed by ShoppingTicks.fromJson',
        key: journal.bytes,
        opener: journalPlain,
        file: true,
        field: ticksField,
        context: ticksContext('plan-1'),
        parse: (_, List<int> body) async => ticksOf(body),
      ),
      await _storedCase(
        db,
        path: '$shelves/kitchenItems/kitchen-1',
        pins:
            'HouseholdKitchenStore.write, a transaction (rev 1); parsed by '
            'KitchenItem.fromJson after openHouseholdJson',
        key: hkey.bytes,
        opener: householdPlain,
        file: true,
        parse: (Map<String, dynamic> json, _) async => KitchenItem.fromJson(
          await shared(HouseholdShelf.kitchenItems, 'kitchen-1', json),
        )!.toJson(),
      ),
      await _storedCase(
        db,
        path: '$shelves/dependents/child-1',
        pins: 'HouseholdDependentStore.write; parsed by Dependent.fromJson',
        key: hkey.bytes,
        opener: householdPlain,
        file: true,
        parse: (Map<String, dynamic> json, _) async => Dependent.fromJson(
          await shared(HouseholdShelf.dependents, 'child-1', json),
        )!.toJson(),
      ),
      await _storedCase(
        db,
        path: '$shelves/mealPlans/$week',
        pins:
            'HouseholdMealPlanStore.write, id the Monday\'s day key; parsed '
            'by MealPlan.fromJson',
        key: hkey.bytes,
        opener: householdPlain,
        file: true,
        parse: (Map<String, dynamic> json, _) async => MealPlan.fromJson(
          await shared(HouseholdShelf.mealPlans, week, json),
        )!.toJson(),
      ),
      await _storedCase(
        db,
        path: '$shelves/mealPlans/$week',
        pins:
            'HouseholdMealPlanStore.writeTicks; parsed by '
            'ShoppingTicks.fromJson',
        key: hkey.bytes,
        opener: householdPlain,
        file: true,
        field: ticksField,
        context: householdTicksContext(_hid, week),
        parse: (_, List<int> body) async => ticksOf(body),
      ),
      await _storedCase(
        db,
        path: '$shelves/settings/$householdBroughtInDoc',
        pins:
            'HouseholdRemote.change with the sealed HouseholdBroughtIn, as '
            'the end of bringInOwnShelves writes it; parsed by '
            'HouseholdBroughtIn.fromJson',
        key: hkey.bytes,
        opener: householdPlain,
        file: true,
        parse: (Map<String, dynamic> json, _) async =>
            HouseholdBroughtIn.fromJson(
              await shared(
                HouseholdShelf.settings,
                householdBroughtInDoc,
                json,
              ),
            ).toJson(),
      ),
      await _storedCase(
        db,
        path: '$shelves/summaries/$_source',
        pins:
            'HouseholdSummaryWrites.write (a create); parsed by '
            'HouseholdSummary.fromJson',
        key: hkey.bytes,
        opener: householdPlain,
        file: true,
        context: householdSummaryContext(_hid, _source),
        parse: (_, List<int> body) async =>
            HouseholdSummary.fromJson(jsonDecode(utf8.decode(body)))!.toJson(),
      ),
    ],
  );
}

// 12. The device files the handover reads once at cutover, written by their
// real stores into a temporary folder and read back from disk. The
// experiment file is left out: experiments are on the approved cut list.
Future<Map<String, Object?>> deviceFiles() async {
  final _Aes aes = _Aes(112);
  final JournalKey journal = JournalKey.generate(Random(30));
  final Directory root = await Directory.systemTemp.createTemp('known-');
  try {
    final Directory caches = Directory('${root.path}/caches');
    final Directory support = Directory('${root.path}/support');
    final SealedFiles files = DeviceFiles(
      caches: () async => caches,
      support: () async => support,
    ).keptForUser(_source, JournalFieldSealer(journal.sealer(aes.a256)));
    final String folder =
        '${support.path}/${DeviceFiles.folder}/'
        '${base64Url.encode(utf8.encode(_source)).replaceAll('=', '')}';

    Future<Map<String, Object?>> record(
      String name,
      String pins,
      Object? parsed,
    ) async {
      final Uint8List envelope = await File('$folder/$name').readAsBytes();
      final String context = deviceFileContext(_source, name);
      final Uint8List payload = await journal
          .sealer(AesGcm.with256bits())
          .openFile(envelope, aad: utf8.encode(context));
      return _envelope(
        name: name,
        pins: pins,
        key: journal.bytes,
        padded: Sealer.padFile(payload),
        aad: utf8.encode(context),
        envelope: envelope,
        context: context,
        extra: <String, Object?>{
          'payloadB64': _b64(payload),
          'payloadLength': payload.length,
          'parsed': parsed,
        },
      );
    }

    final SealedChapterNames chapters = SealedChapterNames(files);
    await chapters.save(<DateTime, String>{
      DateTime(2026, 3, 30): 'New job',
      DateTime(2026, 10, 26): 'Café, déjà vu 🌙',
    });
    final Map<DateTime, String> names = await chapters.load();

    final SealedCallStore calls = SealedCallStore(files);
    await calls.save(<WeekCall>[
      WeekCall(
        weekStart: DateTime(2026, 3, 30),
        madeAt: DateTime(2026, 3, 30, 8, 15),
        items: const <CallItem>[
          CallItem(id: 'vice-1', lo: 2, mid: 4, hi: 7),
          CallItem(id: sessionsItem, lo: 1, mid: 2.5, hi: 3),
        ],
      ),
      WeekCall(
        weekStart: DateTime(2026, 11, 2),
        madeAt: DateTime(2026, 11, 2, 21, 40),
        items: const <CallItem>[CallItem(id: 'vice-2', lo: 0, mid: 0, hi: 1)],
      ),
    ]);
    final List<WeekCall> calledWeeks = await calls.load();

    final LetterFile letters = LetterFile(files);
    await letters.save(<SavedLetter>[
      SavedLetter(
        id: '0123456789abcdef',
        writtenAt: DateTime(2026, 11, 2, 9, 30),
        from: DateTime(2026, 10, 26),
        to: DateTime(2026, 11, 2),
        shortened: false,
        counts: const LetterCounts(
          entries: 12,
          entryNotes: 3,
          dayNotes: 2,
          followUps: 1,
          leftOut: 0,
        ),
        sections: const <LetterSection>[
          LetterSection('The week', 'Quieter than the one before. 🌙'),
          LetterSection('Evenings', 'Most entries came after nine.'),
        ],
        toTest: const <LetterTest>[
          LetterTest('An earlier night', 'Late evenings came before most.'),
        ],
        withheld: 1,
      ),
    ]);
    final List<SavedLetter> saved = await letters.load();

    return _set(
      'device files at cutover: chapter-names, call-it and letters, written '
      'by their stores; experiment is cut and not here',
      <Map<String, Object?>>[
        await record(
          SealedChapterNames.name,
          'SealedChapterNames.save; parsed is load() with each day as '
          'yyyy-MM-dd',
          <String, Object?>{
            for (final MapEntry<DateTime, String>(:key, :value)
                in names.entries)
              _dayText(key): value,
          },
        ),
        await record(
          callsFile,
          'SealedCallStore.save (writeCalls); parsed is load() (readCalls)',
          <Object?>[
            for (final WeekCall c in calledWeeks)
              <String, Object?>{
                'weekStart': _dayText(c.weekStart),
                'madeAtUtc': c.madeAt.toUtc().toIso8601String(),
                'items': <Object?>[
                  for (final CallItem i in c.items) i.toJson(),
                ],
              },
          ],
        ),
        await record(
          LetterFile.name,
          'LetterFile.save; parsed is load() (SavedLetter.fromJson), '
          'times as milliseconds since the epoch',
          <Object?>[for (final SavedLetter l in saved) l.toJson()],
        ),
      ],
    );
  } finally {
    await root.delete(recursive: true);
  }
}

String _dayText(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

Future<void> _write(String name, Map<String, Object?> vectors) async {
  final File file = File('$_dir/$name.json');
  await file.parent.create(recursive: true);
  await file.writeAsString(
    '${const JsonEncoder.withIndent('  ').convert(vectors)}\n',
  );
}

void main() {
  test('writes the known-answer vectors', () async {
    await _write('01-field-envelope', await fieldEnvelopes());
    await _write('02-file-envelope', await fileEnvelopes());
    await _write('03-refusals', await refusals());
    await _write('04-contexts', await contexts());
    await _write('05-key-ids', keyIds());
    await _write('06-wraps', await wraps());
    await _write('07-recovery-key-text', recoveryText());
    await _write('08-restore-ids', restoreIds());
    await _write('09-backup-files', await backupFiles());
    await _write('10-envelope-numbers', await envelopeNumbers());
    await _write('11-days-and-measures', daysAndMeasures());
    await _write('10-stored-documents', await storedDocuments());
    await _write('12-device-files', await deviceFiles());
    await _write('13-more-stored-documents', await moreStoredDocuments());
  }, skip: _dir.isEmpty ? 'Set --dart-define=KNOWN_ANSWERS_DIR' : false);
}
