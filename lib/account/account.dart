import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:tracker/data/sealed.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:tracker/errors/report_error.dart';
import 'package:tracker/household/household_lifecycle.dart';
import 'package:tracker/writes/queued_write_journal.dart';

typedef StoredDocument = ({String id, Map<String, dynamic> data});

/// One collection in a debug bundle: [Account.census].
typedef CollectionCensus = ({
  int? server,
  int? cached,
  DateTime? first,
  DateTime? last,
});

@immutable
class AccountData {
  const AccountData({
    required this.vices,
    required this.activities,
    this.dayNotes = const <StoredDocument>[],
    this.urges = const <StoredDocument>[],
    this.checkIns = const <StoredDocument>[],
    this.moods = const <StoredDocument>[],
    this.trainingProfiles = const <StoredDocument>[],
    this.trainingSessions = const <StoredDocument>[],
    this.coachState = const <StoredDocument>[],
    this.coachMessages = const <StoredDocument>[],
    this.meals = const <StoredDocument>[],
    this.coachPhotos = const <StoredDocument>[],
    this.weighIns = const <StoredDocument>[],
    this.kitchenItems = const <StoredDocument>[],
    this.mealPlans = const <StoredDocument>[],
    this.foodSpend = const <StoredDocument>[],
    this.dependents = const <StoredDocument>[],
    this.household,
  });

  final List<StoredDocument> vices;
  final List<StoredDocument> activities;
  final List<StoredDocument> dayNotes;
  final List<StoredDocument> urges;
  final List<StoredDocument> checkIns;
  final List<StoredDocument> moods;
  final List<StoredDocument> trainingProfiles;
  final List<StoredDocument> trainingSessions;
  final List<StoredDocument> coachState;
  final List<StoredDocument> coachMessages;
  final List<StoredDocument> meals;

  /// Each with its JPEG opened under [openedPhotoField].
  final List<StoredDocument> coachPhotos;
  final List<StoredDocument> weighIns;
  final List<StoredDocument> kitchenItems;
  final List<StoredDocument> mealPlans;
  final List<StoredDocument> foodSpend;
  final List<StoredDocument> dependents;

  /// The household's kitchen and plans, opened, and this member's own
  /// summary; null when there is none this device can open.
  final HouseholdExport? household;
}

// Thrown by signOut and deleteAccount when entries recorded on this device
// have not reached the server: clearing the cache would discard them, and a
// deletion could miss them.
class UnsyncedEntriesException implements Exception {
  const UnsyncedEntriesException();
}

// Thrown by deleteAccount when it fails after it began removing data: some
// documents may be gone while the account remains. Any other failure from it
// removed nothing.
class DeletionIncompleteException implements Exception {
  const DeletionIncompleteException(this.cause);

  final Object cause;
}

/// Firebase's id for Sign in with Apple, in a user's `providerData` and in an
/// ID token's `firebase.identities`.
const String appleProviderId = 'apple.com';

/// Whether [user] can sign in with Apple. Apple verifies every Apple ID's
/// email, so such an account counts as verified wherever the app asks.
bool signsInWithApple(User? user) =>
    user?.providerData.any(
      (UserInfo info) => info.providerId == appleProviderId,
    ) ??
    false;

/// Whether [user] can sign in with an email and password.
bool signsInWithPassword(User? user) =>
    user?.providerData.any(
      (UserInfo info) => info.providerId == EmailAuthProvider.PROVIDER_ID,
    ) ??
    false;

/// Whether [error] is the person closing Apple's sheet, which needs no words.
bool isAppleCancel(Object error) =>
    error is FirebaseAuthException && error.code == 'canceled';

// Every Firebase Auth call the app makes, and the account-wide Firestore work
// that goes with them: export, deletion and clearing the on-device cache.
class Account {
  Account(
    this._auth,
    this._firestore,
    this._queuedWrites, {
    FieldSealer? sealer,
    Future<void> Function()? clearDeviceFiles,
    AccountHouseholds? households,
  }) : _sealer = sealer,
       _clearDeviceFiles = clearDeviceFiles,
       _households = households;

  final FirebaseAuth _auth;
  final FirebaseFirestore _firestore;
  final QueuedWriteJournal _queuedWrites;
  final FieldSealer? _sealer;
  final Future<void> Function()? _clearDeviceFiles;

  /// Household documents carry no `ownerID`, so [ownedCollections] never
  /// reaches them.
  final AccountHouseholds? _households;

  // The quotas page sets no per-batch write count, only a 10 MiB request
  // limit; 500 deletes stay far below it.
  static const int pageSize = 500;

  /// A coach photo's document is half a megabyte, so a page of them is small.
  static const int photoPageSize = 10;

  static int _pageOf(String collection) =>
      collection == coachPhotosCollection ? photoPageSize : pageSize;

  static const Duration _syncWait = Duration(seconds: 5);

  // Every collection of this app's documents carrying the user's ownerID,
  // swept on deletion and a guest's sign-out, and saved whole by a backup,
  // less [leftOutOfBackup].
  static const List<String> ownedCollections = <String>[
    'activities',
    'vices',
    'dayNotes',
    'urges',
    'checkIns',
    'moods',
    'trainingProfiles',
    'trainingSessions',
    'coachState',
    'coachMessages',
    'meals',
    'coachPhotos',
    weighInsCollection,
    kitchenItemsCollection,
    mealPlansCollection,
    foodSpendCollection,
    dependentsCollection,
  ];

  /// The Swift app's collections, each document carrying the user's
  /// ownerID. This app never reads them, so a backup, a restore and a debug
  /// bundle leave them alone; only deletion reaches them.
  static const List<String> swiftAppCollections = <String>[
    'coachThread',
    'dayStates',
    'screenDays',
    'appState',
    'accountState',
    'shoppingLists',
    'mealExtras',
    'dateMarkers',
    'calls',
  ];

  /// Every collection [deleteAccount] sweeps by ownerID. Must match
  /// OWNED_COLLECTIONS in functions/cleanup.js.
  static const List<String> deletedCollections = <String>[
    ...ownedCollections,
    ...swiftAppCollections,
  ];

  /// What a backup leaves out, and so a restore never writes: the file is
  /// built, sealed and opened again in memory, which half a megabyte a photo
  /// would exhaust.
  static const List<String> leftOutOfBackup = <String>['coachPhotos'];

  User _signedInUser() {
    final User? user = _auth.currentUser;
    if (user == null) {
      throw StateError('No user is signed in.');
    }
    return user;
  }

  Future<void> signIn({required String email, required String password}) {
    return _auth.signInWithEmailAndPassword(email: email, password: password);
  }

  // The plugin asks Apple only for the scopes added here. Without the email
  // the account would have no address at all.
  static AppleAuthProvider _apple() => AppleAuthProvider()
    ..addScope('email')
    ..addScope('name');

  // An Apple ID Firebase has not seen becomes a new, empty account; one
  // already linked signs in to its account, same uid.
  Future<void> signInWithApple() => _auth.signInWithProvider(_apple());

  // Linking keeps the uid, so the journal, its key and its sealed entries stay
  // this account's. An Apple ID that already has an account is refused
  // (`credential-already-in-use`), and the app never merges the two.
  Future<void> linkApple() async {
    await _signedInUser().linkWithProvider(_apple());
    await reloadUser();
  }

  // Read live, like [isGuest]: the User a provider holds is a snapshot that
  // linking leaves without Apple.
  bool get hasApple => signsInWithApple(_auth.currentUser);

  Future<void> register({
    required String email,
    required String password,
  }) async {
    final UserCredential credential = await _auth
        .createUserWithEmailAndPassword(email: email, password: password);
    try {
      await credential.user?.sendEmailVerification();
    } on FirebaseAuthException catch (e, stack) {
      // The account exists by now; Account Settings offers to resend.
      _report(e, stack, 'sending the verification email');
    }
  }

  // A guest's uid owns its data like any other, until it is linked to an
  // email and password or lost by signing out.
  Future<void> startAsGuest() => _auth.signInAnonymously();

  // Read live: the User a provider holds is a snapshot that linking leaves
  // anonymous.
  bool get isGuest => _auth.currentUser?.isAnonymous ?? false;

  // Linking keeps the uid, so the guest's entries stay theirs with nothing
  // copied.
  Future<void> linkEmail({
    required String email,
    required String password,
  }) async {
    final UserCredential credential = await _signedInUser().linkWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
    try {
      await credential.user?.sendEmailVerification();
    } on FirebaseAuthException catch (e, stack) {
      _report(e, stack, 'sending the verification email');
    }
    // userChanges re-emits on a reload, so screens see the email and the
    // account as no longer anonymous.
    await reloadUser();
  }

  Future<void> sendPasswordResetEmail(String email) {
    return _auth.sendPasswordResetEmail(email: email);
  }

  Future<void> sendEmailVerification() {
    return _signedInUser().sendEmailVerification();
  }

  Future<void> reauthenticate(String password) async {
    final User user = _signedInUser();
    final String? email = user.email;
    if (email == null) {
      throw StateError('The signed-in user has no email address.');
    }
    await user.reauthenticateWithCredential(
      EmailAuthProvider.credential(email: email, password: password),
    );
  }

  // Picks up what changed outside the app, such as a verified address. The
  // snapshot already held stays usable, so a failure is only reported.
  Future<void> reloadUser() async {
    try {
      await _auth.currentUser?.reload();
    } on FirebaseAuthException catch (e, stack) {
      _report(e, stack, 'reloading the signed-in user');
    }
  }

  // The iOS SDK leaves a nil name out of the request, and the plugin's reload
  // afterwards brings the old one back; an empty name clears it.
  Future<void> updateDisplayName(String? displayName) {
    return _signedInUser().updateDisplayName(displayName ?? '');
  }

  Future<void> updatePhotoURL(String? photoURL) {
    return _signedInUser().updatePhotoURL(photoURL);
  }

  // The address changes only once the user follows the link sent to it.
  Future<void> changeEmail(String email, {required String password}) async {
    await reauthenticate(password);
    await _signedInUser().verifyBeforeUpdateEmail(email);
  }

  Future<void> signOut({bool discardUnsynced = false}) async {
    if (!discardUnsynced) {
      try {
        await _firestore.waitForPendingWrites().timeout(_syncWait);
      } on TimeoutException {
        throw const UnsyncedEntriesException();
      }
    }
    await _auth.signOut();
    await _clearLocalCache();
  }

  Future<AccountData> fetchData() async {
    final String uid = _signedInUser().uid;
    return AccountData(
      vices: await _readOwned('vices', uid),
      activities: await _readOwned('activities', uid),
      dayNotes: await _readOwned('dayNotes', uid),
      urges: await _readOwned('urges', uid),
      checkIns: await _readOwned('checkIns', uid),
      moods: await _readOwned('moods', uid),
      trainingProfiles: await _readOwned('trainingProfiles', uid),
      trainingSessions: await _readOwned('trainingSessions', uid),
      coachState: await _readOwned('coachState', uid),
      coachMessages: await _readOwned('coachMessages', uid),
      meals: await _readOwned('meals', uid),
      coachPhotos: await _readOwned('coachPhotos', uid),
      weighIns: await _readOwned(weighInsCollection, uid),
      kitchenItems: await _readOwned(kitchenItemsCollection, uid),
      mealPlans: await _readOwned(mealPlansCollection, uid),
      foodSpend: await _readOwned(foodSpendCollection, uid),
      dependents: await _readOwned(dependentsCollection, uid),
      household: await _households?.opened(uid),
    );
  }

  /// The household as stored, for a backup beside [fetchStored].
  Future<List<HouseholdBackup>> fetchHouseholds() async =>
      await _households?.stored(_signedInUser().uid) ??
      const <HouseholdBackup>[];

  /// Every owned document of every collection but [leftOutOfBackup] as the
  /// server holds it, envelopes unopened, for a backup. Waits for this device's queued writes
  /// first, so the backup holds them, and throws [UnsyncedEntriesException]
  /// rather than leave them out.
  Future<Map<String, List<StoredDocument>>> fetchStored() async {
    final String uid = _signedInUser().uid;
    try {
      await _firestore.waitForPendingWrites().timeout(_syncWait);
    } on TimeoutException {
      throw const UnsyncedEntriesException();
    }
    return <String, List<StoredDocument>>{
      for (final String collection in ownedCollections)
        if (!leftOutOfBackup.contains(collection))
          collection: await _readOwned(collection, uid, open: false),
    };
  }

  /// For a Full debug bundle: every owned document of [collection] from
  /// the server, opened as the export opens them; one that will not open
  /// keeps its envelope.
  Future<List<StoredDocument>> readOpened(String collection) =>
      _readOwned(collection, _signedInUser().uid);

  /// For a Full debug bundle: the household opened, as the export has it.
  Future<HouseholdExport?> openedHousehold() async =>
      _households?.opened(_signedInUser().uid);

  /// For a debug bundle: per owned collection, how many documents the
  /// server counts and the cache holds, and the earliest and latest
  /// `createdAt` among those cached. A count that fails is null; coach
  /// photos are counted, never read.
  Future<Map<String, CollectionCensus>> census() async {
    final String uid = _signedInUser().uid;
    Future<CollectionCensus> count(String collection) async {
      final Query<Map<String, dynamic>> owned = _firestore
          .collection(collection)
          .where('ownerID', isEqualTo: uid);
      int? server;
      try {
        server = (await owned.count().get().timeout(_censusWait)).count;
      } catch (_) {
        server = null;
      }
      int? cached;
      DateTime? first;
      DateTime? last;
      if (collection != coachPhotosCollection) {
        try {
          final QuerySnapshot<Map<String, dynamic>> snapshot = await owned
              .get(const GetOptions(source: Source.cache))
              .timeout(_censusWait);
          cached = snapshot.size;
          for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
              in snapshot.docs) {
            if (doc.data()['createdAt'] case final Timestamp t) {
              final DateTime at = t.toDate();
              if (first == null || at.isBefore(first)) first = at;
              if (last == null || at.isAfter(last)) last = at;
            }
          }
        } catch (_) {
          cached = null;
        }
      }
      return (server: server, cached: cached, first: first, last: last);
    }

    final List<CollectionCensus> counted = await Future.wait(
      <Future<CollectionCensus>>[
        for (final String collection in ownedCollections) count(collection),
      ],
    );
    return <String, CollectionCensus>{
      for (final (int i, String collection) in ownedCollections.indexed)
        collection: counted[i],
    };
  }

  static const Duration _censusWait = Duration(seconds: 10);

  // Data goes before the Auth user: Firebase never reissues a uid, so
  // documents left behind a deleted user could never be reached again.
  // A guest has no password to confirm with, so [password] is null for one.
  // An account with Apple confirms with Apple's sheet instead, whatever else
  // it has: the App Store requires its Apple token revoked, and only a fresh
  // sign-in gives the one-use code that revokes it.
  Future<void> deleteAccount({String? password}) async {
    String? appleCode;
    if (hasApple) {
      final UserCredential credential = await _signedInUser()
          .reauthenticateWithProvider(_apple());
      appleCode = credential.additionalUserInfo?.authorizationCode;
      if (appleCode == null) {
        throw StateError('Apple gave no authorization code to revoke.');
      }
    } else if (password != null) {
      await reauthenticate(password);
    } else if (!_signedInUser().isAnonymous) {
      throw StateError('Deleting an account with an email needs its password.');
    }
    final User user = _signedInUser();
    // An entry still queued here could reach the server after the sweep below
    // and outlive its owner. Offline this refuses before anything is removed.
    try {
      await _firestore.waitForPendingWrites().timeout(_syncWait);
    } on TimeoutException {
      throw const UnsyncedEntriesException();
    }
    // Before anything is removed, so a refusal leaves the account whole. If
    // the sweep then fails, the same Apple ID still signs in to this uid.
    if (appleCode != null) {
      await _auth.revokeTokenWithAuthorizationCode(appleCode);
    }
    bool removing = false;
    try {
      // First, while the account can still prove it is a member: the
      // household's documents are reached only through membership.
      await _households?.leaveAll(
        user.uid,
        beforeCommit: () => removing = true,
      );
      for (final String collection in deletedCollections) {
        await _deleteOwned(
          collection,
          user.uid,
          beforeCommit: () => removing = true,
        );
      }
      // The journal key's record; a keychain copy is useless without it.
      await _firestore.collection('keys').doc(user.uid).delete();
      await _deleteUser(user);
    } catch (e, stack) {
      if (!removing) {
        rethrow;
      }
      Error.throwWithStackTrace(DeletionIncompleteException(e), stack);
    }
    await _clearLocalCache();
  }

  // A guest cannot re-authenticate, so a guest whose sign-in is too old to
  // delete is signed out instead: its data is gone and nothing can reach the
  // empty account again.
  Future<void> _deleteUser(User user) async {
    try {
      await user.delete();
    } on FirebaseAuthException catch (e, stack) {
      if (!user.isAnonymous || e.code != 'requires-recent-login') {
        rethrow;
      }
      _report(e, stack, 'deleting a guest whose sign-in is old');
      await _auth.signOut();
    }
  }

  // Equality on ownerID ordered by document id is served by the automatic
  // single-field index, so this needs no entry in firestore.indexes.json.
  // Reads from the server: the cache holds only what screens have loaded, so
  // an offline export would be partial with nothing to say so.
  // Sealed fields are opened, since the export is the one copy that needs no
  // key; a document that will not open keeps its envelope.
  Future<List<StoredDocument>> _readOwned(
    String collection,
    String uid, {
    bool open = true,
  }) async {
    final SealedOpener opener = SealedOpener(_sealer);
    final List<StoredDocument> documents = <StoredDocument>[];
    Query<Map<String, dynamic>> page = _firestore
        .collection(collection)
        .where('ownerID', isEqualTo: uid)
        .orderBy(FieldPath.documentId)
        .limit(_pageOf(collection));
    while (true) {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await page.get(
        const GetOptions(source: Source.server),
      );
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snapshot.docs) {
        final Map<String, dynamic> json = doc.data();
        documents.add((
          id: doc.id,
          data: open
              ? unsealed(json, await opener.open(collection, doc.id, json))
              : json,
        ));
      }
      if (snapshot.docs.length < _pageOf(collection)) {
        return documents;
      }
      page = page.startAfterDocument(snapshot.docs.last);
    }
  }

  // Reads from the server so that, offline, deletion fails before it removes
  // anything rather than queueing deletes it cannot confirm.
  Future<void> _deleteOwned(
    String collection,
    String uid, {
    required void Function() beforeCommit,
  }) async {
    final Query<Map<String, dynamic>> query = _firestore
        .collection(collection)
        .where('ownerID', isEqualTo: uid)
        .limit(_pageOf(collection));
    while (true) {
      final QuerySnapshot<Map<String, dynamic>> snapshot = await query.get(
        const GetOptions(source: Source.server),
      );
      if (snapshot.docs.isEmpty) {
        return;
      }
      final WriteBatch batch = _firestore.batch();
      for (final QueryDocumentSnapshot<Map<String, dynamic>> doc
          in snapshot.docs) {
        batch.delete(doc.reference);
      }
      beforeCommit();
      await batch.commit();
    }
  }

  // clearPersistence only runs on a terminated instance. The plugin builds a
  // fresh native instance, with the same settings, on the next call.
  // A failure leaves the cache behind but must not undo the sign-out.
  // The journal goes with the cache: the writes it names are no longer queued.
  // The sealed device files go whatever the cache does.
  Future<void> _clearLocalCache() async {
    try {
      await _firestore.terminate();
      await _firestore.clearPersistence();
      await _queuedWrites.clear();
    } on FirebaseException catch (e, stack) {
      _report(e, stack, 'clearing the on-device Firestore cache');
    } finally {
      try {
        await _clearDeviceFiles?.call();
      } catch (_) {
        // Another user's first use removes them.
      }
    }
  }

  void _report(Object error, StackTrace stack, String context) {
    reportError(error, stack, context: 'while $context');
  }
}
