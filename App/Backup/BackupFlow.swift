import Engine
import Kit
import SwiftUI

/// Save a backup: made from the server's copy, opened again with this phone's key, then the save panel. The page
/// always says to keep the file somewhere other than this phone.
struct BackupFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View {
        FlowPage("Save a backup", centered: true, leave: FlowAction("Close") { navigator.endFlow() })
    }
}

/// The Needs walk-through's "Save a backup" page.
struct SaveBackupPage: View {
    let need: Need
    let done: () -> Void

    var body: some View {
        FlowPage(need.title, centered: true, leave: FlowAction("Close", action: done))
    }
}
