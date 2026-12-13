import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/crypto/recovery_key.dart';
import 'package:tracker/crypto/sealer.dart';

/// The one random AES-256 key a household's shared documents are sealed with.
/// The server never holds it: each member keeps it wrapped under their own
/// journal key, and a new member receives it through a [HouseholdInvite].
class HouseholdKey {
  HouseholdKey(List<int> bytes) : bytes = Uint8List.fromList(bytes) {
    if (bytes.length != length) {
      throw ArgumentError('A household key is $length bytes');
    }
  }

  factory HouseholdKey.generate([Random? random]) {
    final Random source = random ?? Random.secure();
    return HouseholdKey(List<int>.generate(length, (_) => source.nextInt(256)));
  }

  static const int length = 32;

  /// A wrap or an invite's sealed key: [Sealer]'s envelope around [length]
  /// bytes. The rules fix both at this size.
  static const int wrappedLength = Sealer.overhead + length;

  final Uint8List bytes;

  Sealer sealer(AesGcm aes256) => Sealer(aes: aes256, key: bytes);

  /// Stored in plaintext on the household, so a device can tell that the key
  /// it opened is this household's. Not secret: the key has 256 random bits.
  String get keyID => _id('penchant:v1:household-key-id:', bytes);

  bool sameAs(HouseholdKey other) {
    int diff = 0;
    for (int i = 0; i < length; i++) {
      diff |= bytes[i] ^ other.bytes[i];
    }
    return diff == 0;
  }

  /// Seals this key under a member's [journalKey], bound to the household and
  /// the member, for `households/{hid}/keys/{uid}`. Every device holding that
  /// journal key opens it; nothing else does.
  Future<Uint8List> wrapFor({
    required AesGcm aes256,
    required JournalKey journalKey,
    required String hid,
    required String uid,
  }) => journalKey.sealer(aes256).seal(bytes, aad: wrapAad(hid, uid));

  /// Throws [SealException] for another member's wrap, another household's,
  /// or a journal key that is not the one it was wrapped under.
  static Future<HouseholdKey> unwrap(
    List<int> wrapped, {
    required AesGcm aes256,
    required JournalKey journalKey,
    required String hid,
    required String uid,
  }) async => _sized(
    await journalKey.sealer(aes256).open(wrapped, aad: wrapAad(hid, uid)),
  );

  static List<int> wrapAad(String hid, String uid) =>
      utf8.encode('penchant:v1:household-key-wrap:$hid:$uid');
}

/// A one-time, 128-bit invite code, shown as a QR or as the recovery key's
/// 32-character text. The code alone yields the invite's document id and
/// opens the household key sealed inside it, so the server never sees what
/// opens the invite and an invite cannot be found without the code.
class HouseholdInvite {
  HouseholdInvite._(this.code);

  factory HouseholdInvite.generate([Random? random]) =>
      HouseholdInvite._(RecoveryKey.generate(random));

  /// Reads a scanned QR payload or a typed code. Returns null for anything
  /// that is not a whole, checksummed code.
  static HouseholdInvite? parse(String input) {
    final String trimmed = input.trim();
    final String text = trimmed.startsWith(qrPrefix)
        ? trimmed.substring(qrPrefix.length)
        : trimmed;
    final RecoveryKeyParse parsed = RecoveryKey.parse(text);
    return parsed is RecoveryKeyOk ? HouseholdInvite._(parsed.key) : null;
  }

  static const String qrPrefix = 'penchant-household:v1:';

  final Uint8List code;

  /// What the joining phone types: 8 groups of 4, with a checksum that
  /// locates one mistyped character (`RecoveryKey.parse`).
  String get text => RecoveryKey.format(code);

  String get qrPayload => '$qrPrefix$text';

  /// `householdInvites/{inviteId}`. One-way: the id does not reveal the code.
  String get inviteId => _id('penchant:v1:household-invite-id:', code);

  /// The household key sealed under this code, for the invite document.
  Future<Uint8List> seal(
    HouseholdKey key, {
    required AesGcm aes128,
    required String hid,
  }) => Sealer(aes: aes128, key: code).seal(key.bytes, aad: _aad(hid));

  /// Opens the invite's sealed key. The code and the household-bound
  /// associated data authenticate it; a joiner cannot read the household's
  /// `keyID` until it is a member, so it compares [HouseholdKey.keyID] on its
  /// first read after joining and leaves on a mismatch. Throws
  /// [SealException] for another code or another household.
  Future<HouseholdKey> open(
    List<int> sealedKey, {
    required AesGcm aes128,
    required String hid,
  }) async => _sized(
    await Sealer(aes: aes128, key: code).open(sealedKey, aad: _aad(hid)),
  );

  List<int> _aad(String hid) =>
      utf8.encode('penchant:v1:household-invite:$hid:$inviteId');
}

/// The id of the fresh household [oldHid] moves to once one member remains.
/// Derived from that member's journal key, so a move cut short finds the same
/// household again, and nobody else, the member who left included, can
/// create it first.
String movedHouseholdId(JournalKey journalKey, String oldHid) => _id(
  'penchant:v1:household-move-id:',
  <int>[...journalKey.bytes, ...utf8.encode(oldHid)],
);

/// The id in the member's own account of a household document copied out
/// when they leave, so a copy cut short and run again overwrites rather
/// than duplicates. Free of the household's id: a move re-seals every
/// document at the same id under a new household, so a second leave after a
/// rejoin and a move lands over the first copy.
String copiedHouseholdDocId(String shelf, String id) =>
    _id('penchant:v1:household-copy-id:', utf8.encode('$shelf/$id'));

/// The household id of [uid]'s own document [sourceId] on [shelf] once it is
/// brought in. Free of the household's id, so it survives a move to a fresh
/// key, and a copy out on leaving finds the document it came from.
String broughtInDocId(String uid, String shelf, String sourceId) => _id(
  'penchant:v1:household-bring-in-id:',
  utf8.encode('$uid/$shelf/$sourceId'),
);

HouseholdKey _sized(Uint8List opened) {
  if (opened.length != HouseholdKey.length) {
    throw SealException(
      SealFailure.badPlaintext,
      'The sealed household key is ${opened.length} bytes',
    );
  }
  return HouseholdKey(opened);
}

String _id(String label, List<int> secret) {
  final List<int> digest = const DartSha256().hashSync(<int>[
    ...utf8.encode(label),
    ...secret,
  ]).bytes;
  return base64Url.encode(digest.sublist(0, 16));
}
