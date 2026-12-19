import Kit
import SwiftUI

/// Restore from a backup: the account is empty, pick the file, when it was made, the recovery key, what it holds,
/// confirm, progress.
struct RestoreFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View {
        FlowPage("Restore from a backup", centered: true, leave: FlowAction("Close") { navigator.endFlow() })
    }
}
