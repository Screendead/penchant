import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tracker/data/day_note.dart';
import 'package:tracker/data/unit.dart';
import 'package:tracker/data/urge.dart';
import 'package:tracker/data/vice.dart';
import 'package:tracker/label/label_source.dart';
import 'package:tracker/providers/urge_provider.dart';
import 'package:tracker/data/vice_activity.dart';
import 'package:tracker/providers/day_note_provider.dart';
import 'package:tracker/providers/habit_summary_provider.dart';
import 'package:tracker/providers/unarchived_vice_list_provider.dart';
import 'package:tracker/providers/vice_list_provider.dart';

class FakeUser extends Mock implements User {
  FakeUser(
    String uid, {
    String? email = 'someone@example.com',
    String? displayName,
    String? photoURL,
    bool emailVerified = false,
    bool isAnonymous = false,
    DateTime? created,
    List<String>? providers,
  }) {
    when(() => this.uid).thenReturn(uid);
    when(() => this.email).thenReturn(email);
    when(() => this.displayName).thenReturn(displayName);
    when(() => this.photoURL).thenReturn(photoURL);
    when(() => this.emailVerified).thenReturn(emailVerified);
    when(() => this.isAnonymous).thenReturn(isAnonymous);
    when(
      () => metadata,
    ).thenReturn(UserMetadata(created?.millisecondsSinceEpoch, null));
    // Built before when(): each FakeUserInfo stubs itself, which mocktail
    // refuses inside another stub.
    final List<UserInfo> linked = <UserInfo>[
      for (final String id
          in providers ??
              (isAnonymous ? const <String>[] : const <String>['password']))
        FakeUserInfo(id),
    ];
    when(() => providerData).thenReturn(linked);
  }
}

class FakeUserInfo extends Mock implements UserInfo {
  FakeUserInfo(String providerId) {
    when(() => this.providerId).thenReturn(providerId);
  }
}

const String ownerID = 'owner';

Vice fakeVice(
  String id, {
  String? name,
  Unit unit = Unit.item,
  bool archived = false,
}) => Vice(
  id: id,
  name: name ?? id,
  unit: unit,
  ownerID: ownerID,
  createdAt: Timestamp.fromMillisecondsSinceEpoch(0),
  archived: archived,
);

ViceActivity fakeActivity(
  String viceID,
  int quantity,
  DateTime at, {
  double? amount,
  List<String> triggers = const <String>[],
}) => ViceActivity(
  id: '$viceID-$quantity-${at.toIso8601String()}',
  viceID: viceID,
  quantity: quantity,
  amount: amount,
  ownerID: ownerID,
  createdAt: Timestamp.fromDate(at),
  triggers: triggers,
);

// Today colours each habit by its place among all of them, archived ones
// included, so it reads the full list as well as the unarchived one.
List<Override> habitOverrides(
  List<Vice> vices, {
  Map<String, double> storedTypicals = const <String, double>{},
  List<Urge> urges = const <Urge>[],
}) => <Override>[
  storedTypicalsProvider.overrideWithValue(storedTypicals),
  urgesProvider.overrideWith(
    (Ref ref, UrgeWindow window) => AsyncData<List<Urge>>(<Urge>[
      for (final Urge u in urges)
        if (!u.at.isBefore(window.start) && u.at.isBefore(window.end)) u,
    ]),
  ),
  dayNoteProvider.overrideWith(
    (Ref ref, DateTime day) => const AsyncData<DayNote?>(null),
  ),
  viceListProvider.overrideWithValue(AsyncData<List<Vice>>(vices)),
  unarchivedViceListProvider.overrideWithValue(
    AsyncData<List<Vice>>(<Vice>[
      for (final Vice v in vices)
        if (!v.archived) v,
    ]),
  ),
];

// A label reader that "reads" [lines] from whichever photo is asked for.
class FakeLabelSource implements LabelSource {
  const FakeLabelSource(this.lines, {this.status = LabelScanStatus.read});

  final List<String> lines;
  final LabelScanStatus status;

  @override
  Future<LabelScan> scan(LabelPhoto from) async =>
      (status: status, lines: lines);
}
