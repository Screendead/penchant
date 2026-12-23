import Foundation
import Store
import SwiftUI

enum BackupRenders {
    @MainActor static var cases: [RenderCase] {
        let draft = BackupDraft(
            file: Data(), createdAt: Date(timeIntervalSince1970: 1_797_674_400), fileName: "Penchant backup 2026-12-19.penchant",
            counts: [
                BackupCount(collection: "vices", documents: 3), BackupCount(collection: "activities", documents: 412),
                BackupCount(collection: "dayNotes", documents: 28), BackupCount(collection: "dayStates", documents: 19),
                BackupCount(collection: "dateMarkers", documents: 4), BackupCount(collection: "calls", documents: 11),
            ])
        let header = BackupHeader(createdAtMs: 1_797_674_400_000, uid: "u", keyID: "k", wrapped: Data(), bodyLength: 64)
        return [
            RenderCase("backup-save") { _ in BackupFlow() },
            RenderCase("backup-ready") { _ in BackupFlow(start: .ready(draft)) },
            RenderCase("backup-unsynced") { _ in BackupFlow(start: .problem(.unsynced(3))) },
            RenderCase("backup-saved") { _ in BackupFlow(start: .saved) },
            RenderCase("backup-restore") { _ in RestoreFlow() },
            RenderCase("backup-restore-pick") { _ in RestoreFlow(start: .pick) },
            RenderCase("backup-restore-key") { _ in RestoreFlow(start: .key(Data([1]), header)) },
            RenderCase("backup-restore-not-empty") { _ in RestoreFlow(start: .notEmpty) },
            RenderCase("backup-restore-progress") { _ in RestoreFlow(start: .running(done: 120, total: 443)) },
            RenderCase("backup-restore-finished") { _ in
                RestoreFlow(
                    start: .finished(restored: 441, skipped: [RestoreSkip.habitMissing.words: 2, RestoreEvent.trimmedKey: 5]))
            },
            RenderCase("backup-restore-stopped") { _ in RestoreFlow(start: .failed(.offline)) },
            RenderCase("backup-settings-data") { _ in DataSettingsScreen() },
        ]
    }
}
