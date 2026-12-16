// ignore_for_file: subtype_of_sealed_class

// Each write of the coach's state leaves one `coach.state.write` event, so a
// debug bundle shows where a slow write spent its time.

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tracker/crypto/sealed_files.dart';
import 'package:tracker/data/sealed.dart';
import 'package:tracker/diagnostics/diag_event.dart';
import 'package:tracker/diagnostics/diag_log.dart';
import 'package:tracker/train/coach/coach_state.dart';
import 'package:tracker/train/coach/messages.dart';
import 'package:tracker/train/coach/store.dart';

import 'fake_sealer.dart';

class _Firestore extends Mock implements FirebaseFirestore {}

class _Collection extends Mock
    implements CollectionReference<Map<String, dynamic>> {}

class _DocRef extends Mock implements DocumentReference<Map<String, dynamic>> {}

class _Snap extends Mock implements DocumentSnapshot<Map<String, dynamic>> {}

class _Tx extends Mock implements Transaction {}

class _Sealer extends FakeSealer implements FileSealer {
  final FakeFileSealer _files = FakeFileSealer();

  @override
  Future<Uint8List> sealFile(List<int> bytes, {required String context}) =>
      _files.sealFile(bytes, context: context);

  @override
  Future<Uint8List> openFile(List<int> envelope, {required String context}) =>
      _files.openFile(envelope, context: context);
}

const String _uid = 'owner';

Map<String, Object?> _fields() {
  final List<DiagEvent> writes = <DiagEvent>[
    for (final DiagEvent e in diag.events)
      if (e.code == DiagCode.coachStateWrite) e,
  ];
  expect(writes, hasLength(1));
  return writes.single.fields;
}

void main() {
  setUpAll(() {
    registerFallbackValue((Transaction _) async => const CoachState());
  });
  setUp(diag.forget);

  test(
    'records attempts, phases and the sealed size of a written state',
    () async {
      final _Sealer sealer = _Sealer();
      final _Firestore firestore = _Firestore();
      final _Collection collection = _Collection();
      final _DocRef doc = _DocRef();
      when(
        () => firestore.collection(coachStateCollection),
      ).thenReturn(collection);
      when(() => collection.doc(_uid)).thenReturn(doc);
      final Uint8List stored = await sealer.sealFile(
        encodeState(const CoachState(rev: 3)),
        context: sealContext(coachStateCollection, _uid),
      );
      final _Snap snap = _Snap();
      when(() => snap.exists).thenReturn(true);
      when(
        () => snap.data(),
      ).thenReturn(<String, dynamic>{sealedField: Blob(stored), 'rev': 3});
      final _Tx tx = _Tx();
      when(
        () => tx.get<Map<String, dynamic>>(doc),
      ).thenAnswer((_) async => snap);
      when(() => tx.update(doc, any())).thenReturn(tx);
      // Firestore runs the handler again after a contended commit.
      when(() => firestore.runTransaction<CoachState>(any())).thenAnswer((
        Invocation call,
      ) async {
        final TransactionHandler<CoachState> handler =
            call.positionalArguments.single as TransactionHandler<CoachState>;
        await handler(tx);
        return handler(tx);
      });

      final CoachState written = await FirestoreCoachStore(
        firestore,
        sealer,
      ).update(_uid, (CoachState s) => s.copyWith(seesMood: true));

      expect(written.rev, 4);
      final Map<String, Object?> f = _fields();
      expect(f['outcome'], 'ok');
      expect(f.containsKey('reason'), isFalse);
      expect(f['attempts'], 2);
      expect(f['bytes'], stored.length);
      for (final String ms in <String>['ms', 'readMs', 'openMs', 'sealMs']) {
        expect(f[ms], isA<int>(), reason: ms);
      }
    },
  );

  test('records a refusal with its reason', () async {
    final _Firestore firestore = _Firestore();
    final _Collection collection = _Collection();
    when(
      () => firestore.collection(coachStateCollection),
    ).thenReturn(collection);
    when(() => collection.doc(_uid)).thenReturn(_DocRef());

    await expectLater(
      FirestoreCoachStore(firestore, null).update(_uid, (CoachState s) => s),
      throwsA(isA<CoachStateRefused>()),
    );

    final Map<String, Object?> f = _fields();
    expect(f['outcome'], 'refused');
    expect(f['reason'], 'no_key');
    expect(f['attempts'], 0);
  });
}
