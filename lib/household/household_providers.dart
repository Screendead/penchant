import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tracker/crypto/journal_key.dart';
import 'package:tracker/crypto/native_aes.dart';
import 'package:tracker/household/household_remote.dart';
import 'package:tracker/household/household_service.dart';
import 'package:tracker/providers/firestore_retry.dart';
import 'package:tracker/providers/signed_in_user.dart';

final Provider<HouseholdRemote> householdRemoteProvider =
    Provider<HouseholdRemote>(
      (Ref ref) => FirestoreHouseholdRemote(FirebaseFirestore.instance),
    );

final Provider<HouseholdService> householdServiceProvider =
    Provider<HouseholdService>(
      (Ref ref) => HouseholdService(
        ref.watch(householdRemoteProvider),
        aes128: nativeAesGcm(secretKeyLength: 16),
        aes256: nativeAesGcm(secretKeyLength: 32),
      ),
    );

/// The journal key itself, which wraps the household key. Null while no key
/// is loaded; only the key service overrides it (keyServiceOverrides), and
/// only the household reads it.
final Provider<JournalKey?> householdJournalKeyProvider = Provider<JournalKey?>(
  (Ref ref) => null,
);

final householdForUserProvider = StreamProvider.autoDispose
    .family<HouseholdState, String>(retry: firestoreRetry, (ref, uid) {
      final HouseholdService service = ref.watch(householdServiceProvider);
      final JournalKey? key = ref.watch(householdJournalKeyProvider);
      return service.remote
          .householdsOf(uid)
          .asyncMap(
            (List<HouseholdRecord> records) =>
                service.resolve(records, uid: uid, journalKey: key),
          );
    });

/// Where the signed-in account stands with a household. The kitchen and
/// meal-plan stores follow it.
final Provider<AsyncValue<HouseholdState>> householdProvider =
    Provider.autoDispose<AsyncValue<HouseholdState>>(
      (ref) => watchForSignedInUser(ref, householdForUserProvider.call),
    );
