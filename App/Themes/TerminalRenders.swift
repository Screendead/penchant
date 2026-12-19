import Kit
import SwiftUI

enum TerminalRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("terminal-today", theme: .terminal) { _ in Placed(.today) { RootView() } },
            RenderCase("terminal-coach", theme: .terminal) { _ in RootView() },
            RenderCase("terminal-flow-page", theme: .terminal) { _ in SpineRenders.flowPage },
        ]
    }
}
