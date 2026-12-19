import SwiftUI

enum LabelRenders {
    @MainActor static var cases: [RenderCase] {
        [RenderCase("label") { journal in LabelFlow(target: .log(day: journal.day)) }]
    }
}
