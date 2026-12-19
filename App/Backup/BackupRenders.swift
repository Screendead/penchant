import SwiftUI

enum BackupRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("backup-save") { _ in BackupFlow() },
            RenderCase("backup-restore") { _ in RestoreFlow() },
            RenderCase("backup-settings-data") { _ in DataSettingsScreen() },
        ]
    }
}
