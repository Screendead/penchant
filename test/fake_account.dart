import 'dart:ui';

import 'package:tracker/account/account.dart';
import 'package:tracker/account/account_copy.dart';
import 'package:tracker/account/export.dart';
import 'package:tracker/household/household_lifecycle.dart';

import 'fake_writes.dart';

// Records every account call instead of making it. [respond] decides how each
// one completes; by default it succeeds at once.
class FakeAccount implements Account {
  final List<Write> calls = <Write>[];
  Future<void> Function(Write call)? respond;
  AccountData data = const AccountData(
    vices: <StoredDocument>[],
    activities: <StoredDocument>[],
  );

  Future<void> _call(String op, [Map<String, Object?> fields = const {}]) {
    final Write call = Write(op, '', fields);
    calls.add(call);
    return respond?.call(call) ?? Future<void>.value();
  }

  // Counted apart from [calls]: Account Settings reloads on every open.
  int reloads = 0;

  List<String> get ops => <String>[for (final Write call in calls) call.op];

  @override
  Future<void> signIn({required String email, required String password}) =>
      _call('signIn', <String, Object?>{'email': email, 'password': password});

  @override
  Future<void> register({required String email, required String password}) =>
      _call('register', <String, Object?>{
        'email': email,
        'password': password,
      });

  @override
  Future<void> signInWithApple() => _call('signInWithApple');

  @override
  Future<void> linkApple() => _call('linkApple');

  @override
  bool hasApple = false;

  @override
  bool isGuest = false;

  @override
  Future<void> startAsGuest() => _call('startAsGuest');

  @override
  Future<void> linkEmail({required String email, required String password}) =>
      _call('linkEmail', <String, Object?>{
        'email': email,
        'password': password,
      });

  @override
  Future<void> sendPasswordResetEmail(String email) =>
      _call('sendPasswordResetEmail', <String, Object?>{'email': email});

  @override
  Future<void> sendEmailVerification() => _call('sendEmailVerification');

  @override
  Future<void> reauthenticate(String password) =>
      _call('reauthenticate', <String, Object?>{'password': password});

  @override
  Future<void> reloadUser() async {
    reloads++;
  }

  @override
  Future<void> updateDisplayName(String? displayName) =>
      _call('updateDisplayName', <String, Object?>{'displayName': displayName});

  @override
  Future<void> updatePhotoURL(String? photoURL) =>
      _call('updatePhotoURL', <String, Object?>{'photoURL': photoURL});

  @override
  Future<void> changeEmail(String email, {required String password}) => _call(
    'changeEmail',
    <String, Object?>{'email': email, 'password': password},
  );

  @override
  Future<void> signOut({bool discardUnsynced = false}) =>
      _call('signOut', <String, Object?>{'discardUnsynced': discardUnsynced});

  @override
  Future<AccountData> fetchData() async {
    await _call('fetchData');
    return data;
  }

  Map<String, List<StoredDocument>> stored =
      const <String, List<StoredDocument>>{};

  @override
  Future<Map<String, List<StoredDocument>>> fetchStored() async {
    await _call('fetchStored');
    return stored;
  }

  Map<String, CollectionCensus> counted = const <String, CollectionCensus>{};

  @override
  Future<Map<String, CollectionCensus>> census() async {
    await _call('census');
    return counted;
  }

  /// What [readOpened] answers, by collection.
  Map<String, List<StoredDocument>> opened =
      const <String, List<StoredDocument>>{};

  @override
  Future<List<StoredDocument>> readOpened(String collection) async {
    await _call('readOpened', <String, Object?>{'collection': collection});
    return opened[collection] ?? const <StoredDocument>[];
  }

  HouseholdExport? household;

  @override
  Future<HouseholdExport?> openedHousehold() async => household;

  List<HouseholdBackup> households = const <HouseholdBackup>[];

  @override
  Future<List<HouseholdBackup>> fetchHouseholds() async => households;

  @override
  Future<void> deleteAccount({String? password}) =>
      _call('deleteAccount', <String, Object?>{'password': password});
}

class FakeExportShare implements ExportShare {
  final List<List<ExportFile>> shared = <List<ExportFile>>[];

  @override
  Future<void> share(
    List<ExportFile> files, {
    Rect? origin,
    String subject = AccountCopy.exportSubject,
  }) async {
    shared.add(files);
  }

  final List<String> texts = <String>[];

  @override
  Future<void> shareText(String text, {Rect? origin, String? subject}) async {
    texts.add(text);
  }
}
