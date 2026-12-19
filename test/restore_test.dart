import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tracker/account/account.dart';
import 'package:tracker/backup/backup_file.dart';
import 'package:tracker/backup/restore.dart';
import 'package:tracker/crypto/journal_field_sealer.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/crypto/key_service.dart';
import 'package:tracker/crypto/recovery_key.dart';
import 'package:tracker/crypto/sealer.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/household/household_key.dart';
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/household/household_remote.dart';

import 'fake_sealer.dart';

final AesGcm _aes128 = AesGcm.with128bits();
final AesGcm _aes256 = AesGcm.with256bits();
const String _from = 'old-uid';
const String _to = 'new-uid';
final JournalKey _key = JournalKey(List<int>.filled(32, 7));
final JournalFieldSealer _source = JournalFieldSealer(_key.sealer(_aes256));
final JournalFieldSealer _earlier = JournalFieldSealer(
  JournalKey(List<int>.filled(32, 5)).sealer(_aes256),
);
final FakeSealer _destination = FakeSealer(keyByte: 9);
final Uint8List _recovery = RecoveryKey.generate(Random(5));

Future<Blob> _sealed(
  String collection,
  String id,
  Map<String, Object?> content, {
  JournalFieldSealer? with_,
}) async => Blob(
  await (with_ ?? _source).seal(content, context: sealContext(collection, id)),
);

final Timestamp _at = Timestamp(1700000000, 5000);

Future<Map<String, List<StoredDocument>>> _journal() async =>
    <String, List<StoredDocument>>{
      'activities': <StoredDocument>[
        (
          id: 'a-sealed',
          data: <String, dynamic>{
            'ownerID': _from,
            'viceID': 'v-sealed',
            'quantity': 2,
            'amount': 1.5,
            'createdAt': _at,
            'updatedAt': _at,
            'sealed': await _sealed('activities', 'a-sealed', <String, Object?>{
              'triggers': <String>['work/meeting'],
              'note': 'after the call',
              'futureField': 42,
            }),
          },
        ),
        (
          id: 'a-legacy',
          data: <String, dynamic>{
            'ownerID': _from,
            'viceID': 'v-legacy',
            'quantity': 1,
            'createdAt': _at,
            'triggers': <String>['tired'],
          },
        ),
        (
          id: 'a-orphan',
          data: <String, dynamic>{
            'ownerID': _from,
            'viceID': 'gone',
            'quantity': 1,
            'createdAt': _at,
          },
        ),
        (
          id: 'a-zero',
          data: <String, dynamic>{
            'ownerID': _from,
            'viceID': 'v-legacy',
            'quantity': 0,
            'createdAt': _at,
          },
        ),
        (
          id: 'a-earlier',
          data: <String, dynamic>{
            'ownerID': _from,
            'viceID': 'v-legacy',
            'quantity': 1,
            'createdAt': _at,
            'sealed': await _sealed(
              'activities',
              'a-earlier',
              <String, Object?>{
                'triggers': <String>['x'],
              },
              with_: _earlier,
            ),
          },
        ),
      ],
      'vices': <StoredDocument>[
        (
          id: 'v-sealed',
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'archived': true,
            'sealed': await _sealed('vices', 'v-sealed', <String, Object?>{
              'name': 'Wine',
              'unit': 'drink',
              'category': 'alcohol',
              'lineAmount': 2,
            }),
          },
        ),
        (
          id: 'v-legacy',
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'name': 'Coffee',
            'unit': 'drink',
            'oldField': 'kept nowhere',
          },
        ),
      ],
      'dayNotes': <StoredDocument>[
        (
          id: '${_from}_2026-11-01',
          data: <String, dynamic>{
            'ownerID': _from,
            'day': '2026-11-01',
            'createdAt': _at,
            'sealed': await _sealed(
              'dayNotes',
              '${_from}_2026-11-01',
              <String, Object?>{'text': 'A long day'},
            ),
          },
        ),
      ],
      'urges': <StoredDocument>[
        (
          id: 'u1',
          data: <String, dynamic>{
            'ownerID': _from,
            'viceID': 'v-sealed',
            'createdAt': _at,
            'sealed': await _sealed('urges', 'u1', <String, Object?>{
              'strength': 4,
            }),
          },
        ),
      ],
      'checkIns': <StoredDocument>[
        (
          id: 'c1',
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'sealed': await _sealed('checkIns', 'c1', <String, Object?>{
              'strength': 2,
            }),
          },
        ),
      ],
      'trainingProfiles': <StoredDocument>[
        (
          id: _from,
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'sealed': await _sealed(
              'trainingProfiles',
              _from,
              <String, Object?>{'gate': 'normal'},
            ),
          },
        ),
      ],
      'trainingSessions': <StoredDocument>[
        (
          id: 's1',
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'sealed': await _sealed('trainingSessions', 's1', <String, Object?>{
              'sessionKey': 'n-w01-walk',
            }),
          },
        ),
      ],
    };

Future<OpenedBackup> _backup([Map<String, List<StoredDocument>>? j]) async =>
    BackupFile.open(
      await BackupFile.write(
        uid: _from,
        journalKey: _key,
        record: KeyRecord(
          keyID: keyIDOf(_key),
          wrapped: await _key.wrap(
            aes128: _aes128,
            recoveryKey: _recovery,
            uid: _from,
          ),
          createdAt: DateTime.utc(2026),
        ),
        collections: j ?? await _journal(),
        aes256: _aes256,
        createdAt: DateTime.utc(2026, 11, 16),
      ),
      recoveryKey: _recovery,
      aes128: _aes128,
      aes256: _aes256,
    );

Future<RestorePlan> _plan([OpenedBackup? backup]) async => planRestore(
  backup ?? await _backup(),
  destinationUid: _to,
  destination: _destination,
  aes256: _aes256,
);

RestoreWrite _write(RestorePlan plan, String collection, String oldID) {
  final String id = restoredID(
    collection,
    (id: oldID, data: <String, dynamic>{'day': '2026-11-01'}),
    sourceUid: _from,
    destinationUid: _to,
  );
  return plan.writes[collection]!.singleWhere((RestoreWrite w) => w.id == id);
}

Future<Map<String, Object?>> _opened(RestoreWrite w) => _destination.open(
  (w.data['sealed']! as Blob).bytes,
  context: sealContext(w.collection, w.id),
);

class _Target implements RestoreTarget {
  final Map<String, Map<String, Map<String, Object>>> stored =
      <String, Map<String, Map<String, Object>>>{};
  final List<List<RestoreWrite>> batches = <List<RestoreWrite>>[];
  int failOnBatch = -1;

  @override
  Future<Set<String>> ownedIDs(String collection, String uid) async => <String>{
    for (final MapEntry<String, Map<String, Object>>(:key, :value)
        in (stored[collection] ?? const <String, Map<String, Object>>{})
            .entries)
      if (value['ownerID'] == uid) key,
  };

  @override
  Future<void> commit(List<RestoreWrite> writes) async {
    if (batches.length == failOnBatch) {
      failOnBatch = -1;
      throw StateError('connection lost');
    }
    batches.add(writes);
    for (final RestoreWrite w in writes) {
      final Map<String, Map<String, Object>> c = stored.putIfAbsent(
        w.collection,
        () => <String, Map<String, Object>>{},
      );
      expect(c.containsKey(w.id), isFalse, reason: 'written twice: ${w.id}');
      c[w.id] = w.data;
    }
  }
}

void main() {
  test('every collection an account owns can be restored', () {
    expect(
      restorableCollections,
      unorderedEquals(<String>[
        for (final String c in Account.ownedCollections)
          if (!Account.leftOutOfBackup.contains(c)) c,
      ]),
    );
    expect(Account.leftOutOfBackup, <String>['coachPhotos']);
  });

  test('each document is sealed again for its new path and key', () async {
    final RestorePlan plan = await _plan();

    final RestoreWrite wine = _write(plan, 'vices', 'v-sealed');
    expect(wine.data.keys, <String>{
      'createdAt',
      'archived',
      'ownerID',
      'sealed',
    });
    expect(wine.data['ownerID'], _to);
    expect(wine.data['createdAt'], _at);
    expect(wine.data['archived'], isTrue);
    expect(await _opened(wine), <String, Object?>{
      'name': 'Wine',
      'unit': 'drink',
      'category': 'alcohol',
      'lineAmount': 2,
    });
    // The backup's key never opens the new envelope, nor the old path.
    await expectLater(
      _source.open(
        (wine.data['sealed']! as Blob).bytes,
        context: sealContext('vices', wine.id),
      ),
      throwsA(anything),
    );

    final RestoreWrite coffee = _write(plan, 'vices', 'v-legacy');
    expect(coffee.data['archived'], isFalse);
    expect(await _opened(coffee), <String, Object?>{
      'name': 'Coffee',
      'unit': 'drink',
      'category': 'caffeine',
    });

    final RestoreWrite entry = _write(plan, 'activities', 'a-sealed');
    expect(entry.data.keys, <String>{
      'viceID',
      'quantity',
      'createdAt',
      'amount',
      'ownerID',
      'sealed',
    });
    expect(entry.data['viceID'], wine.id);
    expect(entry.data['quantity'], 2);
    expect(entry.data['amount'], 1.5);
    expect(await _opened(entry), <String, Object?>{
      'triggers': <Object?>['work/meeting'],
      'note': 'after the call',
      'futureField': 42,
    });

    final RestoreWrite legacy = _write(plan, 'activities', 'a-legacy');
    expect(legacy.data['viceID'], coffee.id);
    expect(legacy.data.containsKey('triggers'), isFalse);
    expect(await _opened(legacy), <String, Object?>{
      'triggers': <Object?>['tired'],
    });

    final RestoreWrite note = plan.writes['dayNotes']!.single;
    expect(note.id, '${_to}_2026-11-01');
    expect(note.data.keys, <String>{'day', 'createdAt', 'ownerID', 'sealed'});
    expect(await _opened(note), <String, Object?>{'text': 'A long day'});

    final RestoreWrite urge = plan.writes['urges']!.single;
    expect(urge.data.keys, <String>{
      'viceID',
      'createdAt',
      'ownerID',
      'sealed',
    });
    expect(urge.data['viceID'], wine.id);
    expect(await _opened(urge), <String, Object?>{'strength': 4});

    final RestoreWrite checkIn = plan.writes['checkIns']!.single;
    expect(checkIn.data.keys, <String>{'createdAt', 'ownerID', 'sealed'});
    expect(await _opened(checkIn), <String, Object?>{'strength': 2});

    final RestoreWrite profile = plan.writes['trainingProfiles']!.single;
    expect(profile.id, _to);
    expect(profile.data.keys, <String>{'createdAt', 'ownerID', 'sealed'});
    expect(await _opened(profile), <String, Object?>{'gate': 'normal'});

    final RestoreWrite session = plan.writes['trainingSessions']!.single;
    expect(session.data.keys, <String>{'createdAt', 'ownerID', 'sealed'});
    expect(await _opened(session), <String, Object?>{
      'sessionKey': 'n-w01-walk',
    });

    expect(plan.skipped, <SkipReason, int>{
      SkipReason.habitMissing: 1,
      SkipReason.badAmount: 1,
      SkipReason.earlierKey: 1,
    });
    expect(plan.trimmed, 1);
    expect(plan.total, 9);
  });

  test('ids are new, and the same on every run', () async {
    final RestorePlan first = await _plan();
    final RestorePlan second = await _plan();
    for (final String collection in restorableCollections) {
      expect(first.ids(collection), second.ids(collection));
    }
    expect(first.ids('vices'), isNot(contains('v-sealed')));
    expect(
      first.ids('vices').every(RegExp(r'^[A-Za-z0-9]{20}$').hasMatch),
      isTrue,
    );
    expect(
      restoredID(
        'vices',
        (id: 'v-sealed', data: const <String, dynamic>{}),
        sourceUid: _from,
        destinationUid: 'another',
      ),
      isNot(anyOf(first.ids('vices').toList())),
    );
  });

  test('a habit that cannot be restored takes its entries with it', () async {
    final Map<String, List<StoredDocument>> journal = await _journal();
    journal['vices'] = <StoredDocument>[
      for (final StoredDocument v in journal['vices']!)
        if (v.id == 'v-sealed')
          (
            id: v.id,
            data: <String, dynamic>{
              ...v.data,
              'sealed': await _sealed('vices', v.id, <String, Object?>{
                'name': 'Wine',
              }, with_: _earlier),
            },
          )
        else
          v,
    ];
    final RestorePlan plan = await _plan(await _backup(journal));
    expect(plan.count('vices'), 1);
    expect(plan.count('urges'), 0);
    expect(plan.skipped[SkipReason.earlierKey], 2);
    expect(plan.skipped[SkipReason.habitMissing], 3);
  });

  test('a mood log keeps its feelings and is renamed with its entry and '
      'habits', () async {
    final OpenedBackup backup = await _backup(<String, List<StoredDocument>>{
      ...await _journal(),
      'moods': <StoredDocument>[
        (
          id: 'm1',
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'sealed': await _sealed('moods', 'm1', <String, Object?>{
              'kind': 'log',
              'feelings': <Object?>[
                <String, Object?>{
                  'family': 'fear',
                  'strength': 3,
                  'word': 'anxious',
                  'touch': <String, Object?>{'x': 0.5, 'y': -0.25},
                },
              ],
              'about': <Object?>['work', 'habit:v-sealed'],
              'via': 'entrySheet',
              'activity': 'a-sealed',
              'note': 'Deadline moved.\nBetter after lunch.',
              'futureField': 7,
            }),
          },
        ),
        (
          id: 'm2',
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'sealed': await _sealed('moods', 'm2', <String, Object?>{
              'kind': 'unanswered',
              'promptKind': 'checkIn',
              'odds': 0.25,
            }),
          },
        ),
      ],
    });
    final RestorePlan plan = await _plan(backup);
    String renamed(String collection, String id) => restoredID(
      collection,
      (id: id, data: const <String, dynamic>{}),
      sourceUid: _from,
      destinationUid: _to,
    );
    final RestoreWrite log = _write(plan, 'moods', 'm1');
    expect(log.data.keys, <String>{'createdAt', 'ownerID', 'sealed'});
    expect(log.data['createdAt'], _at);
    expect(await _opened(log), <String, Object?>{
      'kind': 'log',
      'feelings': <Object?>[
        <String, Object?>{
          'family': 'fear',
          'strength': 3,
          'word': 'anxious',
          'touch': <String, Object?>{'x': 0.5, 'y': -0.25},
        },
      ],
      'about': <Object?>['work', 'habit:${renamed('vices', 'v-sealed')}'],
      'via': 'entrySheet',
      'activity': renamed('activities', 'a-sealed'),
      'note': 'Deadline moved.\nBetter after lunch.',
      'futureField': 7,
    });
    expect(
      plan.ids('vices'),
      contains(renamed('vices', 'v-sealed')),
      reason: 'the tag names the restored habit',
    );
    expect(await _opened(_write(plan, 'moods', 'm2')), <String, Object?>{
      'kind': 'unanswered',
      'promptKind': 'checkIn',
      'odds': 0.25,
    });
  });

  test('a collection this build does not know refuses the restore', () async {
    final OpenedBackup backup = await _backup(<String, List<StoredDocument>>{
      ...await _journal(),
      'letters': const <StoredDocument>[],
    });
    await expectLater(_plan(backup), throwsA(isA<UnknownCollection>()));
  });

  group('into the account', () {
    test('refuses one that holds other documents', () async {
      final _Target target = _Target()
        ..stored['activities'] = <String, Map<String, Object>>{
          'mine': <String, Object>{'ownerID': _to},
        };
      await expectLater(
        runRestore(await _plan(), target),
        throwsA(
          isA<AccountNotEmpty>().having(
            (AccountNotEmpty e) => e.counts,
            'counts',
            <String, int>{'activities': 1},
          ),
        ),
      );
      expect(target.batches, isEmpty);
    });

    test('writes habits first, entries and urges 20 a batch', () async {
      final Map<String, List<StoredDocument>> journal = await _journal();
      journal['activities'] = <StoredDocument>[
        for (int i = 0; i < 45; i++)
          (
            id: 'bulk$i',
            data: <String, dynamic>{
              'ownerID': _from,
              'viceID': i.isEven ? 'v-sealed' : 'v-legacy',
              'quantity': 1,
              'createdAt': Timestamp(1700000000 + i, 0),
            },
          ),
      ];
      final _Target target = _Target();
      final RestoreResult result = await runRestore(
        await _plan(await _backup(journal)),
        target,
      );
      expect(result.stoppedBy, isNull);
      expect(result.written, <String, int>{
        'vices': 2,
        'activities': 45,
        'dayNotes': 1,
        'urges': 1,
        'checkIns': 1,
        'trainingProfiles': 1,
        'trainingSessions': 1,
      });
      expect(
        target.batches.first.map((RestoreWrite w) => w.collection),
        <String>['vices', 'vices'],
      );
      for (final List<RestoreWrite> batch in target.batches) {
        expect(
          batch.map((RestoreWrite w) => w.collection).toSet(),
          hasLength(1),
        );
        if (batch.first.collection case 'activities' || 'urges') {
          expect(batch.length, lessThanOrEqualTo(20));
        }
      }
    });

    test('a run cut short finishes on the next without duplicates', () async {
      final Map<String, List<StoredDocument>> journal = await _journal();
      journal['activities'] = <StoredDocument>[
        for (int i = 0; i < 50; i++)
          (
            id: 'bulk$i',
            data: <String, dynamic>{
              'ownerID': _from,
              'viceID': 'v-sealed',
              'quantity': 1,
              'createdAt': Timestamp(1700000000 + i, 0),
            },
          ),
      ];
      final RestorePlan plan = await _plan(await _backup(journal));
      final _Target target = _Target()..failOnBatch = 2;

      final RestoreResult first = await runRestore(plan, target);
      expect(first.stoppedBy, isNotNull);
      expect(first.writtenTotal, 22);

      final RestoreResult second = await runRestore(
        await _plan(await _backup(journal)),
        target,
      );
      expect(second.stoppedBy, isNull);
      expect(second.alreadyThere, 22);
      expect(second.writtenTotal, 57 - 22);
      expect(target.stored['activities'], hasLength(50));
      expect(target.stored['vices'], hasLength(2));
    });
  });

  group("the coach's state and messages", () {
    final JournalFieldSealer destination = JournalFieldSealer(
      Sealer(aes: _aes256, key: List<int>.filled(32, 9)),
    );

    Future<Blob> stateEnvelope(
      Map<String, Object?> state, {
      JournalFieldSealer? with_,
    }) async => Blob(
      await (with_ ?? _source).sealFile(
        utf8.encode(jsonEncode(state)),
        context: sealContext('coachState', _from),
      ),
    );

    final Map<String, Object?> state = <String, Object?>{
      'v': 99,
      'rev': 7,
      'runsPlan': true,
      'futureField': <String, Object?>{'kept': true},
      'verdicts': <Object?>[
        <String, Object?>{
          'week': '2026-11-02',
          'grade': 'B',
          'at': '2026-11-08T20:00:00.000Z',
          'messageId': 'm-verdict',
        },
        <String, Object?>{
          'week': '2026-11-09',
          'grade': 'A',
          'at': '2026-11-15T20:00:00.000Z',
        },
      ],
      'commendations': <Object?>[
        <String, Object?>{
          'week': '2026-11-02',
          'title': 'Showed up',
          'at': '2026-11-08T20:00:00.000Z',
          'messageId': 'm-commend',
        },
      ],
    };

    Future<Map<String, List<StoredDocument>>> journal({
      JournalFieldSealer? stateKey,
    }) async => <String, List<StoredDocument>>{
      'coachState': <StoredDocument>[
        (
          id: _from,
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'rev': 7,
            'sealed': await stateEnvelope(state, with_: stateKey),
          },
        ),
      ],
      'coachMessages': <StoredDocument>[
        for (final String id in <String>['m-verdict', 'm-commend', 'm-chat'])
          (
            id: id,
            data: <String, dynamic>{
              'ownerID': _from,
              'createdAt': _at,
              'sealed': await _sealed('coachMessages', id, <String, Object?>{
                'role': 'coach',
                'text': 'Words of $id',
              }),
            },
          ),
      ],
    };

    String newMessageId(String old) => restoredID(
      'coachMessages',
      (id: old, data: const <String, dynamic>{}),
      sourceUid: _from,
      destinationUid: _to,
    );

    test('the state is sealed again for its new path, and names its messages '
        'by their new ids', () async {
      final RestorePlan plan = await planRestore(
        await _backup(await journal()),
        destinationUid: _to,
        destination: destination,
        aes256: _aes256,
      );
      expect(plan.skipped, isEmpty);
      expect(plan.trimmed, 0);

      final RestoreWrite write = plan.writes['coachState']!.single;
      expect(write.id, _to);
      expect(write.data.keys, <String>{
        'createdAt',
        'rev',
        'ownerID',
        'sealed',
      });
      expect(write.data['rev'], 1);
      expect(write.data['ownerID'], _to);
      expect(write.data['createdAt'], _at);

      final Uint8List envelope = (write.data['sealed']! as Blob).bytes;
      final Map<String, dynamic> opened =
          await openStateFile(
                destination,
                envelope,
                context: sealContext('coachState', _to),
              )
              as Map<String, dynamic>;
      expect(opened['v'], 99);
      expect(opened['rev'], 1);
      expect(opened['runsPlan'], isTrue);
      expect(opened['futureField'], <String, Object?>{'kept': true});
      final List<dynamic> verdicts = opened['verdicts'] as List<dynamic>;
      expect(verdicts[0]['messageId'], newMessageId('m-verdict'));
      expect(verdicts[0]['grade'], 'B');
      expect((verdicts[1] as Map).containsKey('messageId'), isFalse);
      expect(
        (opened['commendations'] as List<dynamic>).single['messageId'],
        newMessageId('m-commend'),
      );
      expect(
        plan.ids('coachMessages'),
        containsAll(<String>[
          newMessageId('m-verdict'),
          newMessageId('m-commend'),
        ]),
      );

      // Neither the backup's key nor the old path opens it.
      await expectLater(
        _source.openFile(envelope, context: sealContext('coachState', _to)),
        throwsA(anything),
      );
      await expectLater(
        destination.openFile(
          envelope,
          context: sealContext('coachState', _from),
        ),
        throwsA(anything),
      );

      final RestoreWrite message = plan.writes['coachMessages']!.singleWhere(
        (RestoreWrite w) => w.id == newMessageId('m-verdict'),
      );
      expect(message.data.keys, <String>{'createdAt', 'ownerID', 'sealed'});
      expect(
        await destination.open(
          (message.data['sealed']! as Blob).bytes,
          context: sealContext('coachMessages', message.id),
        ),
        <String, Object?>{'role': 'coach', 'text': 'Words of m-verdict'},
      );
    });

    test('a state sealed under an earlier key is skipped', () async {
      final RestorePlan plan = await planRestore(
        await _backup(await journal(stateKey: _earlier)),
        destinationUid: _to,
        destination: destination,
        aes256: _aes256,
      );
      expect(plan.count('coachState'), 0);
      expect(plan.count('coachMessages'), 3);
      expect(plan.skipped, <SkipReason, int>{SkipReason.earlierKey: 1});
    });

    test('a key that cannot seal a file refuses rather than skip', () async {
      await expectLater(
        planRestore(
          await _backup(await journal()),
          destinationUid: _to,
          destination: _destination,
          aes256: _aes256,
        ),
        throwsStateError,
      );
    });

    // A weigh-in, a kitchen item, a meal plan and a food shop each keep their
    // time and content, sealed again for a new id.
    for (final (String name, Map<String, Object?> entry)
        in <(String, Map<String, Object?>)>[
          (
            'weighIns',
            <String, Object?>{
              'v': 1,
              'at': 1796716800000,
              'kg': 82.4,
              'waistCm': 90.5,
              'via': 'sheet',
            },
          ),
          (
            'kitchenItems',
            <String, Object?>{
              'v': 1,
              'name': 'Chicken thighs',
              'place': 'fridge',
              'amount': 600,
              'unit': 'g',
              'at': 1796716800000,
              'via': 'coach',
            },
          ),
          (
            'mealPlans',
            <String, Object?>{
              'v': 1,
              'weekStart': '2026-12-14',
              'kcal': 2300,
              'days': <Object?>[],
              'at': 1796716800000,
            },
          ),
          (
            'foodSpend',
            <String, Object?>{
              'v': 1,
              'at': 1796716800000,
              'total': 42.1,
              'currency': 'GBP',
              'shop': 'Tesco',
              'via': 'receipt',
            },
          ),
        ]) {
      test('$name: sealed again for its new id, unchanged', () async {
        final Map<String, List<StoredDocument>> stored = await journal();
        stored[name] = <StoredDocument>[
          (
            id: 'w1',
            data: <String, dynamic>{
              'ownerID': _from,
              'createdAt': _at,
              'sealed': Blob(
                await _source.sealFile(
                  utf8.encode(jsonEncode(entry)),
                  context: sealContext(name, 'w1'),
                ),
              ),
            },
          ),
        ];
        final RestorePlan plan = await planRestore(
          await _backup(stored),
          destinationUid: _to,
          destination: destination,
          aes256: _aes256,
        );
        final RestoreWrite w = plan.writes[name]!.single;
        expect(w.id, isNot('w1'));
        expect(w.data['ownerID'], _to);
        expect(w.data['createdAt'], _at);
        expect(
          w.data.keys,
          unorderedEquals(<String>['ownerID', 'sealed', 'createdAt']),
        );
        expect(
          jsonDecode(
            utf8.decode(
              await destination.openFile(
                (w.data['sealed']! as Blob).bytes,
                context: sealContext(name, w.id),
              ),
            ),
          ),
          entry,
        );
      });
    }

    test('restored state bytes that are not a JSON map pass on unchanged', () {
      final List<int> bytes = utf8.encode('[1, 2]');
      expect(
        restoredStateBytes(bytes, sourceUid: _from, destinationUid: _to),
        bytes,
      );
      final List<int> garbage = <int>[0xff, 0xfe];
      expect(
        restoredStateBytes(garbage, sourceUid: _from, destinationUid: _to),
        garbage,
      );
    });

    test('a meal is sealed again for its new id, which its undo then names; '
        'the album and its undos stay behind', () async {
      const Map<String, Object?> entry = <String, Object?>{
        'v': 1,
        'day': '2026-11-16',
        'text': 'Skyr',
        'items': <Object?>[],
      };
      final Map<String, List<StoredDocument>> stored = await journal();
      stored['meals'] = <StoredDocument>[
        (
          id: 'meal1',
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'sealed': Blob(
              await _source.sealFile(
                utf8.encode(jsonEncode(entry)),
                context: sealContext('meals', 'meal1'),
              ),
            ),
          },
        ),
      ];
      final RestorePlan plan = await planRestore(
        await _backup(stored),
        destinationUid: _to,
        destination: destination,
        aes256: _aes256,
      );
      final RestoreWrite meal = plan.writes['meals']!.single;
      expect(
        jsonDecode(
          utf8.decode(
            await destination.openFile(
              (meal.data['sealed']! as Blob).bytes,
              context: sealContext('meals', meal.id),
            ),
          ),
        ),
        entry,
      );
      Map<String, Object?> undo(String id, Map<String, Object?> rest) =>
          <String, Object?>{'id': id, 'changes': <String, Object?>{}, ...rest};
      final Map<String, dynamic> after =
          jsonDecode(
                utf8.decode(
                  restoredStateBytes(
                    utf8.encode(
                      jsonEncode(<String, Object?>{
                        'album': <Object?>[
                          <String, Object?>{'id': 'f1', 'doc': 'photo1'},
                        ],
                        'nextPhoto': 2,
                        'undos': <Object?>[
                          undo('u1', <String, Object?>{
                            'meal': <String, Object?>{'doc': 'meal1'},
                          }),
                          undo('u2', <String, Object?>{
                            'changes': <String, Object?>{
                              'album': <String, Object?>{},
                            },
                          }),
                        ],
                      }),
                    ),
                    sourceUid: _from,
                    destinationUid: _to,
                  ),
                ),
              )
              as Map<String, dynamic>;
      expect(after.containsKey('album'), isFalse);
      expect(after['nextPhoto'], 2);
      final List<dynamic> undos = after['undos']! as List<dynamic>;
      expect(undos, hasLength(1));
      expect(
        ((undos.single as Map<String, dynamic>)['meal']
            as Map<String, dynamic>)['doc'],
        meal.id,
      );
    });

    test('what an event names goes with it: a tap’s meal keeps its entry’s id, '
        'and the habits and entries of items, foods, usuals and undos are '
        'renamed as they are', () async {
      String to(String collection, String id) => restoredID(
        collection,
        (id: id, data: const <String, dynamic>{}),
        sourceUid: _from,
        destinationUid: _to,
      );
      Map<String, Object?> meal({String? via, bool restored = false}) {
        String id(String collection, String old) =>
            restored ? to(collection, old) : old;
        return <String, Object?>{
          'v': 1,
          'day': '2026-11-16',
          'text': 'Energy drink',
          'items': <Object?>[
            <String, Object?>{
              'name': 'Energy drink',
              'counts': <Object?>[
                <String, Object?>{
                  'habit': id('vices', 'v1'),
                  'amount': 1,
                  'entry': id('activities', 'a1'),
                },
              ],
            },
            <String, Object?>{'name': 'Skyr'},
          ],
          'via': ?via,
        };
      }

      Map<String, Object?> food({bool restored = false}) => <String, Object?>{
        'name': 'Energy drink',
        'counts': <String, Object?>{
          'size': 500,
          'habits': <Object?>[
            <String, Object?>{
              'habit': restored ? to('vices', 'v1') : 'v1',
              'amount': 1,
            },
          ],
        },
      };

      Map<String, Object?> state({bool restored = false}) {
        String id(String collection, String old) =>
            restored ? to(collection, old) : old;
        Map<String, Object?> entry() => <String, Object?>{
          'id': id('activities', 'a1'),
          'habit': id('vices', 'v1'),
          'quantity': 1,
        };
        return <String, Object?>{
          'foods': <Object?>[food(restored: restored)],
          'usuals': <String, Object?>{
            id('vices', 'v1'): <String, Object?>{'food': 'Energy drink'},
          },
          'unshared': <Object?>[id('vices', 'v1'), id('vices', 'gone')],
          'undos': <Object?>[
            <String, Object?>{
              'id': 'u1',
              'changes': <String, Object?>{
                'foods': <String, Object?>{
                  'add': <Object?>[food(restored: restored)],
                  'drop': <Object?>[
                    <String, Object?>{'i': 0, 'v': food(restored: restored)},
                  ],
                },
              },
              'meal': <String, Object?>{
                'doc': id('meals', 'told'),
                'entries': <Object?>[
                  <String, Object?>{'was': entry(), 'now': entry()},
                  <String, Object?>{'now': entry()},
                ],
                'taps': <Object?>[
                  <String, Object?>{
                    'doc': id('activities', 'a1'),
                    'was': meal(via: 'tap', restored: restored),
                  },
                ],
              },
            },
            <String, Object?>{
              'id': 'u2',
              'changes': <String, Object?>{},
              'meal': <String, Object?>{
                'doc': id('activities', 'a1'),
                'was': meal(via: 'tap', restored: restored),
              },
            },
            <String, Object?>{
              'id': 'u3',
              'changes': <String, Object?>{},
              'took': <Object?>[id('activities', 'a1')],
              'logged': <String, Object?>{
                'entries': <Object?>[
                  <String, Object?>{'was': entry(), 'now': entry()},
                ],
                'taps': <Object?>[
                  <String, Object?>{
                    'doc': id('activities', 'a1'),
                    'was': meal(via: 'tap', restored: restored),
                  },
                ],
              },
            },
          ],
        };
      }

      expect(
        jsonDecode(
          utf8.decode(
            restoredStateBytes(
              utf8.encode(jsonEncode(state())),
              sourceUid: _from,
              destinationUid: _to,
            ),
          ),
        ),
        state(restored: true),
      );

      final Map<String, List<StoredDocument>> stored = await journal();
      stored['meals'] = <StoredDocument>[
        for (final (String id, String? via) in <(String, String?)>[
          ('a1', 'tap'),
          ('told', null),
        ])
          (
            id: id,
            data: <String, dynamic>{
              'ownerID': _from,
              'createdAt': _at,
              'sealed': Blob(
                await _source.sealFile(
                  utf8.encode(jsonEncode(meal(via: via))),
                  context: sealContext('meals', id),
                ),
              ),
            },
          ),
      ];
      final RestorePlan plan = await planRestore(
        await _backup(stored),
        destinationUid: _to,
        destination: destination,
        aes256: _aes256,
      );
      final List<RestoreWrite> meals = plan.writes['meals']!;
      expect(
        <String>[for (final RestoreWrite w in meals) w.id],
        <String>[to('activities', 'a1'), to('meals', 'told')],
      );
      for (final (int i, RestoreWrite w) in meals.indexed) {
        expect(
          jsonDecode(
            utf8.decode(
              await destination.openFile(
                (w.data['sealed']! as Blob).bytes,
                context: sealContext('meals', w.id),
              ),
            ),
          ),
          meal(via: i == 0 ? 'tap' : null, restored: true),
        );
      }
    });

    test(
      'they are written, the state at rev 1, in their own batches',
      () async {
        final RestorePlan plan = await planRestore(
          await _backup(await journal()),
          destinationUid: _to,
          destination: destination,
          aes256: _aes256,
        );
        final _Target target = _Target();
        final RestoreResult result = await runRestore(plan, target);
        expect(result.stoppedBy, isNull);
        expect(result.written, <String, int>{
          'coachState': 1,
          'coachMessages': 3,
        });
        expect(target.stored['coachState']![_to]!['rev'], 1);
      },
    );
  });

  group('a household', () {
    final JournalFieldSealer destination = JournalFieldSealer(
      JournalKey(List<int>.filled(32, 9)).sealer(_aes256),
    );
    final HouseholdKey householdKey = HouseholdKey(List<int>.filled(32, 3));
    final Map<String, Object?> item = <String, Object?>{
      'v': 1,
      'name': 'Eggs',
      'place': 'fridge',
      'amount': 6,
      'unit': 'item',
      'at': 1796716800000,
      'via': 'person',
    };
    final Map<String, Object?> plan = <String, Object?>{
      'v': 1,
      'weekStart': '2026-12-14',
      'kcal': 2300,
      'days': <Object?>[],
      'at': 1796716800000,
    };

    Future<StoredDocument> shelved(
      String hid,
      HouseholdShelf shelf,
      String id,
      Map<String, Object?> json,
    ) async => (
      id: id,
      data: <String, dynamic>{
        'rev': 2,
        'createdAt': _at,
        'sealed': Blob(
          await JournalFieldSealer(householdKey.sealer(_aes256)).sealFile(
            utf8.encode(jsonEncode(json)),
            context: sealContext(householdShelfPath(hid, shelf), id),
          ),
        ),
      },
    );

    Future<HouseholdBackup> household(
      String hid, {
      JournalKey? wrappedUnder,
      Map<String, Object?>? itemJson,
    }) async => HouseholdBackup(
      hid: hid,
      keyID: householdKey.keyID,
      wrapped: await householdKey.wrapFor(
        aes256: _aes256,
        journalKey: wrappedUnder ?? _key,
        hid: hid,
        uid: _from,
      ),
      shelves: <String, List<StoredDocument>>{
        'kitchenItems': <StoredDocument>[
          await shelved(
            hid,
            HouseholdShelf.kitchenItems,
            'eggs',
            itemJson ?? item,
          ),
        ],
        'mealPlans': <StoredDocument>[
          await shelved(hid, HouseholdShelf.mealPlans, '2026-12-14', plan),
        ],
      },
    );

    Future<OpenedBackup> withHouseholds(
      List<HouseholdBackup> h, {
      Map<String, List<StoredDocument>> collections =
          const <String, List<StoredDocument>>{},
    }) async => BackupFile.open(
      await BackupFile.write(
        uid: _from,
        journalKey: _key,
        record: KeyRecord(
          keyID: keyIDOf(_key),
          wrapped: await _key.wrap(
            aes128: _aes128,
            recoveryKey: _recovery,
            uid: _from,
          ),
          createdAt: DateTime.utc(2026),
        ),
        collections: collections,
        households: h,
        aes256: _aes256,
        createdAt: DateTime.utc(2026, 12, 13),
      ),
      recoveryKey: _recovery,
      aes128: _aes128,
      aes256: _aes256,
    );

    Future<Object?> openedFile(RestoreWrite w) async => jsonDecode(
      utf8.decode(
        await destination.openFile(
          (w.data['sealed']! as Blob).bytes,
          context: sealContext(w.collection, w.id),
        ),
      ),
    );

    test('lands in the account\'s own kitchen and plans, sealed again under '
        'its key, never in a household', () async {
      final RestorePlan restored = await planRestore(
        await withHouseholds(<HouseholdBackup>[await household('hh1')]),
        destinationUid: _to,
        destination: destination,
        aes256: _aes256,
      );
      for (final List<RestoreWrite> ws in restored.writes.values) {
        for (final RestoreWrite w in ws) {
          expect(w.collection.startsWith(householdsCollection), isFalse);
        }
      }
      final RestoreWrite k = restored.writes['kitchenItems']!.single;
      final RestoreWrite p = restored.writes['mealPlans']!.single;
      for (final RestoreWrite w in <RestoreWrite>[k, p]) {
        expect(
          w.data.keys,
          unorderedEquals(<String>['ownerID', 'sealed', 'createdAt']),
        );
        expect(w.data['ownerID'], _to);
        expect(w.data['createdAt'], _at);
      }
      expect(await openedFile(k), item);
      expect(await openedFile(p), plan);
      expect(k.id, isNot('eggs'));
      expect(
        k.id,
        isNot(
          restoredID(
            'kitchenItems',
            (id: 'eggs', data: const <String, dynamic>{}),
            sourceUid: _from,
            destinationUid: _to,
          ),
        ),
      );
      expect(restored.skipped, isEmpty);
    });

    test('the household\'s batches join the restored saved foods, over an '
        'own food of the same name', () async {
      Map<String, Object?> food(String name, {bool batch = false}) =>
          <String, Object?>{
            'name': name,
            'unit': 'g',
            'per100': <String, Object?>{'kcal': batch ? 120 : 62},
            'source': 'estimate',
            'at': 1796716800000,
            if (batch)
              'batch': <String, Object?>{'items': <Object?>[], 'madeG': 2100},
          };
      final HouseholdBackup h = await household('hh1');
      final HouseholdBackup withBatch = HouseholdBackup(
        hid: h.hid,
        keyID: h.keyID,
        wrapped: h.wrapped,
        shelves: <String, List<StoredDocument>>{
          ...h.shelves,
          'batches': <StoredDocument>[
            await shelved(
              'hh1',
              HouseholdShelf.batches,
              'b1',
              food('Chilli', batch: true),
            ),
          ],
        },
      );
      final RestorePlan restored = await planRestore(
        await withHouseholds(
          <HouseholdBackup>[withBatch],
          collections: <String, List<StoredDocument>>{
            'coachState': <StoredDocument>[
              (
                id: _from,
                data: <String, dynamic>{
                  'ownerID': _from,
                  'createdAt': _at,
                  'rev': 3,
                  'sealed': Blob(
                    await _source.sealFile(
                      utf8.encode(
                        jsonEncode(<String, Object?>{
                          'v': 5,
                          'rev': 3,
                          'foods': <Object?>[food('Skyr'), food('chilli')],
                        }),
                      ),
                      context: sealContext('coachState', _from),
                    ),
                  ),
                },
              ),
            ],
          },
        ),
        destinationUid: _to,
        destination: destination,
        aes256: _aes256,
      );
      final Map<String, dynamic> state =
          await openedFile(restored.writes['coachState']!.single)
              as Map<String, dynamic>;
      expect(
        <Object?>[
          for (final Object? f in state['foods'] as List<dynamic>)
            (f! as Map<String, dynamic>)['name'],
        ],
        <String>['Chilli', 'Skyr'],
      );
      expect(restored.writes.keys, isNot(contains('batches')));
      expect(restored.skipped, isEmpty);
    });

    test(
      'what the member brought in lands over the own document it came '
      'from, and an own item the household no longer holds stays out',
      () async {
        Future<StoredDocument> own(
          String id,
          Map<String, Object?> json,
        ) async => (
          id: id,
          data: <String, dynamic>{
            'ownerID': _from,
            'createdAt': _at,
            'sealed': Blob(
              await _source.sealFile(
                utf8.encode(jsonEncode(json)),
                context: sealContext('kitchenItems', id),
              ),
            ),
          },
        );
        final String brought = broughtInDocId(_from, 'kitchenItems', 'k1');
        final HouseholdBackup h = HouseholdBackup(
          hid: 'hh1',
          keyID: householdKey.keyID,
          wrapped: await householdKey.wrapFor(
            aes256: _aes256,
            journalKey: _key,
            hid: 'hh1',
            uid: _from,
          ),
          shelves: <String, List<StoredDocument>>{
            'kitchenItems': <StoredDocument>[
              await shelved(
                'hh1',
                HouseholdShelf.kitchenItems,
                brought,
                <String, Object?>{...item, 'amount': 3},
              ),
            ],
            'settings': <StoredDocument>[
              await shelved(
                'hh1',
                HouseholdShelf.settings,
                householdBroughtInDoc,
                <String, Object?>{
                  'v': 1,
                  'members': <String>[_from],
                },
              ),
            ],
          },
        );
        final StoredDocument k1 = await own('k1', item);
        final RestorePlan restored = await planRestore(
          await withHouseholds(
            <HouseholdBackup>[h],
            collections: <String, List<StoredDocument>>{
              'kitchenItems': <StoredDocument>[
                k1,
                await own('k2', <String, Object?>{...item, 'name': 'Butter'}),
              ],
            },
          ),
          destinationUid: _to,
          destination: destination,
          aes256: _aes256,
        );
        final RestoreWrite k = restored.writes['kitchenItems']!.single;
        expect(
          k.id,
          restoredID('kitchenItems', k1, sourceUid: _from, destinationUid: _to),
        );
        expect((await openedFile(k) as Map<String, dynamic>)['amount'], 3);
      },
    );

    test('a second run finds the first and writes nothing twice', () async {
      final OpenedBackup backup = await withHouseholds(<HouseholdBackup>[
        await household('hh1'),
      ]);
      final _Target target = _Target();
      Future<RestorePlan> plan() => planRestore(
        backup,
        destinationUid: _to,
        destination: destination,
        aes256: _aes256,
      );
      expect((await runRestore(await plan(), target)).writtenTotal, 2);
      final RestoreResult again = await runRestore(await plan(), target);
      expect(again.writtenTotal, 0);
      expect(again.alreadyThere, 2);
    });

    test('mid-move, a document both households hold lands once, the first\'s '
        'copy', () async {
      final RestorePlan restored = await planRestore(
        await withHouseholds(<HouseholdBackup>[
          await household(
            'fresh',
            itemJson: <String, Object?>{...item, 'amount': 4},
          ),
          await household('old'),
        ]),
        destinationUid: _to,
        destination: destination,
        aes256: _aes256,
      );
      expect(restored.count('kitchenItems'), 1);
      expect(restored.count('mealPlans'), 1);
      expect(
        (await openedFile(restored.writes['kitchenItems']!.single)
            as Map<String, dynamic>)['amount'],
        4,
      );
    });

    test('a wrap that does not open with the backup\'s key is skipped, '
        'not refused', () async {
      final RestorePlan restored = await planRestore(
        await withHouseholds(<HouseholdBackup>[
          await household(
            'hh1',
            wrappedUnder: JournalKey(List<int>.filled(32, 5)),
          ),
        ]),
        destinationUid: _to,
        destination: destination,
        aes256: _aes256,
      );
      expect(restored.total, 0);
      expect(restored.skipped, <SkipReason, int>{SkipReason.earlierKey: 2});
    });
  });

  test("the account's owned collections match the server's sweep", () {
    final String cleanup = File('functions/cleanup.js').readAsStringSync();
    final String list = RegExp(
      r'const OWNED_COLLECTIONS = \[([^\]]*)\]',
    ).firstMatch(cleanup)!.group(1)!;
    expect(
      RegExp(r"'([A-Za-z]+)'").allMatches(list).map((Match m) => m.group(1)),
      unorderedEquals(Account.deletedCollections),
    );
  });
}
