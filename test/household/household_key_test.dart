import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/household/household_key.dart';

void main() {
  final AesGcm aes128 = AesGcm.with128bits();
  final AesGcm aes256 = AesGcm.with256bits();
  final HouseholdKey key = HouseholdKey.generate(Random(1));
  final JournalKey alice = JournalKey.generate(Random(2));
  final JournalKey bob = JournalKey.generate(Random(3));

  group('wrap under a journal key', () {
    test('opens with the same journal key, household and member', () async {
      final Uint8List wrapped = await key.wrapFor(
        aes256: aes256,
        journalKey: alice,
        hid: 'h1',
        uid: 'alice',
      );
      expect(wrapped, hasLength(HouseholdKey.wrappedLength));
      final HouseholdKey back = await HouseholdKey.unwrap(
        wrapped,
        aes256: aes256,
        journalKey: alice,
        hid: 'h1',
        uid: 'alice',
      );
      expect(back.sameAs(key), isTrue);
    });

    for (final (String what, JournalKey journal, String hid, String uid)
        in <(String, JournalKey, String, String)>[
          ("another member's journal key", bob, 'h1', 'alice'),
          ('another household', alice, 'h2', 'alice'),
          ('another member', alice, 'h1', 'bob'),
        ]) {
      test('refuses $what', () async {
        final Uint8List wrapped = await key.wrapFor(
          aes256: aes256,
          journalKey: alice,
          hid: 'h1',
          uid: 'alice',
        );
        await expectLater(
          HouseholdKey.unwrap(
            wrapped,
            aes256: aes256,
            journalKey: journal,
            hid: hid,
            uid: uid,
          ),
          throwsA(isA<SealException>()),
        );
      });
    }
  });

  group('one-time invite', () {
    test(
      'the scanned or typed code opens the key on the other phone',
      () async {
        final HouseholdInvite shown = HouseholdInvite.generate(Random(4));
        final Uint8List sealedKey = await shown.seal(
          key,
          aes128: aes128,
          hid: 'h1',
        );
        expect(sealedKey, hasLength(HouseholdKey.wrappedLength));

        for (final String input in <String>[
          shown.qrPayload,
          shown.text,
          shown.text.toLowerCase().replaceAll('-', ' '),
        ]) {
          final HouseholdInvite scanned = HouseholdInvite.parse(input)!;
          expect(scanned.inviteId, shown.inviteId);
          final HouseholdKey opened = await scanned.open(
            sealedKey,
            aes128: aes128,
            hid: 'h1',
            expectedKeyID: key.keyID,
          );
          expect(opened.sameAs(key), isTrue);
        }
      },
    );

    test('the invite id is the 24-character id the rules expect', () {
      final HouseholdInvite invite = HouseholdInvite.generate(Random(5));
      expect(invite.inviteId, hasLength(24));
      expect(invite.inviteId, isNot(contains('/')));
      expect(
        HouseholdInvite.generate(Random(6)).inviteId,
        isNot(invite.inviteId),
      );
      expect(key.keyID, hasLength(24));
    });

    test('another code, household or key id does not open it', () async {
      final HouseholdInvite shown = HouseholdInvite.generate(Random(7));
      final Uint8List sealedKey = await shown.seal(
        key,
        aes128: aes128,
        hid: 'h1',
      );
      await expectLater(
        HouseholdInvite.generate(
          Random(8),
        ).open(sealedKey, aes128: aes128, hid: 'h1', expectedKeyID: key.keyID),
        throwsA(isA<SealException>()),
      );
      await expectLater(
        shown.open(
          sealedKey,
          aes128: aes128,
          hid: 'h2',
          expectedKeyID: key.keyID,
        ),
        throwsA(isA<SealException>()),
      );
      await expectLater(
        shown.open(
          sealedKey,
          aes128: aes128,
          hid: 'h1',
          expectedKeyID: HouseholdKey.generate(Random(9)).keyID,
        ),
        throwsA(isA<SealException>()),
      );
    });

    test('a mistyped or partial code is not a code', () {
      final String text = HouseholdInvite.generate(Random(10)).text;
      final String typo = text.replaceRange(
        0,
        1,
        text.startsWith('A') ? 'B' : 'A',
      );
      expect(HouseholdInvite.parse(typo), isNull);
      expect(HouseholdInvite.parse(text.substring(0, 20)), isNull);
      expect(HouseholdInvite.parse('penchant-household:v1:'), isNull);
    });
  });
}
