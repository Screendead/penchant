import Foundation
import Store

/// A backup that is made at once and restores nothing, for previews and renders.
struct PreviewBackup: BackupSource {
    func make() async -> Result<BackupDraft, BackupProblem> {
        .success(
            BackupDraft(
                file: Data(), createdAt: Date(timeIntervalSince1970: 1_797_674_400), fileName: "Penchant backup 2026-12-19.penchant",
                counts: [BackupCount(collection: "vices", documents: 3), BackupCount(collection: "activities", documents: 41)]))
    }
    func accountIsEmpty() async -> Result<Bool, BackupProblem> { .success(true) }
    func restore(_ backup: OpenedBackup) -> AsyncStream<RestoreEvent> {
        AsyncStream {
            $0.yield(.finished(restored: 0, skipped: [:]))
            $0.finish()
        }
    }
}

extension PreviewSource {
    var backups: (any BackupSource)? { PreviewBackup() }
}
