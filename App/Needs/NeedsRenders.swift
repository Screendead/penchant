import SwiftUI

enum NeedsRenders {
    @MainActor static var cases: [RenderCase] {
        [RenderCase("needs", seed: .needsDue) { _ in NeedsWalkThrough() }]
    }
}
