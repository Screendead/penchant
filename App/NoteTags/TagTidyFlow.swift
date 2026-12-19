import Kit
import SwiftUI

// Owner 7. Tidy my tags: one suggested merge a page.

struct TagTidyFlow: View {
    @Environment(Navigator.self) private var navigator

    var body: some View {
        FlowPage("Tidy your tags", leave: FlowAction("Close") { navigator.endFlow() })
    }
}
