import Store
import SwiftUI

enum EraseRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("delete-account") { _ in DeleteAccountFlow() },
            RenderCase("erasing") { _ in ErasingScreen() },
            RenderCase("erasing-stopped") { _ in ErasingScreen(event: .stopped(.offline, removing: true)) },
        ]
    }
}
