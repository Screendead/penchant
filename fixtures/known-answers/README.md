# Known-answer vectors

These files pin the bytes the Flutter app writes and reads. The Swift rebuild must match them exactly. The real
Dart code makes them: `test/known_answers_test.dart` calls `Sealer`, `JournalKey`, `RecoveryKey`, `keyIDOf`, the
household key functions, `BackupFile`, `restoredID`, the day functions, `measureOf` and the limit checks. Nothing in
`lib/` was changed to make them.

## Regenerate

```bash
TZ=Europe/London flutter test test/known_answers_test.dart \
  --dart-define=KNOWN_ANSWERS_DIR=$PWD/fixtures/known-answers
```

Without the define the test is skipped, so the normal suite writes nothing. The day vectors need the zone above,
and the test stops if the zone is wrong.

Every key comes from a seeded `Random`. No real key is in these files. `Sealer` draws its nonce from
`Random.secure`, which cannot be seeded. So the generator hands `Sealer` an AES-GCM that swaps in a nonce from a
seeded generator. The envelope layout is still `Sealer`'s own. As a result every byte is the same on every run: two
runs gave identical files. A diff after regenerating means the Dart code changed, or Dart's seeded `Random` did
with a Flutter pin bump.

AES-GCM here is Dart's (`package:cryptography`), not CryptoKit, because `flutter test` has no CryptoKit. Both
implement the same standard.

## Byte fields

Bytes are standard base64 in fields ending `B64`. An envelope case records:

- `keyB64`
- `context` (the associated data as text) and `aadB64`
- `paddedB64`: the exact plaintext that was encrypted, length prefix and zero padding included
- `nonceB64`: bytes 1 to 12 of the envelope
- `envelopeB64`

Field cases also record `jsonB64`. Do not re-encode the JSON: key order and escaping can differ, so start from the
recorded bytes. Before writing a case, the generator seals `paddedB64` with plain AES-GCM under the recorded key,
nonce and associated data. It checks the result equals `envelopeB64`, so each case holds enough to seal again.

## What each file pins

| File | Pins |
| --- | --- |
| `01-field-envelope.json` | `sealFields`: JSON of 2, 62, 63, 254, 255, 1022, 1023 and 4094 bytes. Stored sizes 93, 285, 1053 and 4125. Non-ASCII and astral text. 4095 bytes refused. |
| `02-file-envelope.json` | `sealFile`: payloads of 0, 1, 4092, 4093, 8188, 8189 and 65,532 bytes (byte `i` is `i mod 256`). |
| `03-refusals.json` | The failure name for each refusal: 28 bytes, version byte 2, one flipped bit in the nonce, ciphertext or tag, the wrong context, the wrong key, a JSON array, and a field or file length prefix past its bucket. |
| `04-contexts.json` | One envelope for each associated-data row: personal field and file, personal ticks, household shelf document, household ticks, household summary, journal key wrap, household key wrap, invite's sealed key, and device files `chapter-names`, `call-it`, `experiment` and `letters`. The backup body row is in `09`. |
| `05-key-ids.json` | Journal key id, household key id, invite id, moved-household id, copied-document id and brought-in id, each from fixed counting bytes. |
| `06-wraps.json` | Journal key under the recovery key (61 bytes), household key under the journal key, and the invite's sealed key. Each also shows the failure for another uid or household. A 31-byte key is refused. |
| `07-recovery-key-text.json` | Ten keys as text. Parsing lower case, no hyphens, spaces, I, L (lower case) and O. A changed checksum character, one wrong character (located), two wrong (not located), a bad character, a short text. The household QR prefix. |
| `08-restore-ids.json` | `restoredID` for each owned collection and each `households/{shelf}`, and a tap's meal taking its entry's id. Day note, training profile and coach state ids are fixed by the rules. |
| `09-backup-files.json` | A whole format 2 file with one household, and a format 1 file. Each has its recovery key, header and opened tree. Then: truncated, one byte longer, bad checksum, body changed with a new checksum, wrong key, version 3, and a header over 4096 bytes. |
| `10-envelope-numbers.json` | `3`, `3.0` and `1e2` inside a field envelope, and the Dart type each opens as. |
| `11-days-and-measures.json` | Day keys across both daylight-saving changes and a year end, in `Europe/London`. `2026-02-30` rejected. `measureOf` and `storedMeasure`. UTF-16 bounds for names, unit labels, notes and triggers. |

`BackupFile.write` writes only format 2. The generator builds the format 1 file from the same public pieces: version
byte 1, no `households` key. The vector says so. `BackupFile.open` accepts it.

The opened tree uses `BackupFile.encodeFields`' tags: `$timestamp` `[seconds, nanoseconds]`, `$bytes` base64, and
`$map`.

## What the Swift tests must do

For each envelope case:

1. Open `envelopeB64` with the key and associated data. Compare the plaintext bytes.
2. Seal `paddedB64` again with the recorded nonce. Compare every byte with `envelopeB64`.

For each refusal, check the Swift failure matches the recorded one. Dart has a fourth failure, `badPlaintext`: the
envelope opens, but the padded plaintext inside is not well formed. Swift must refuse those cases too and treat them
as locked.

Open each backup file with its recovery key and compare the opened tree. Each also records the body's plaintext
(`bodyPayloadB64`, padded in `bodyPaddedB64`) and the length of the prefix that is its associated data
(`bodyAadLength`), so the body can be compared and sealed again like any envelope. Then check each id, text and day case
against the recorded output.

## Not here yet

- Set 10 in full: one stored document per collection and shelf with its parsed model, and the legacy forms. Only the
  numbers inside an envelope are here.
- Set 12 with the real codecs: the device-file envelopes in `04` use a stand-in payload, not what the `chapter-names`,
  `call-it`, `experiment` and `letters` stores write.
- The reverse direction: Swift-written envelopes for a Dart test to open, and a Dart test in `checks.yml` that opens
  these files.
