import Store
import StoreFirebase

extension LiveSource {
    var backups: (any BackupSource)? {
        AccountBackup(
            uid: uid, store: store, sealer: sealer, journalKey: journalKey, db: firestore, recoveryKeyText: recoveryKeyText)
    }
}

extension AccountBackup: BackupSource {}
