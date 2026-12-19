import Kit
import SwiftUI

/// The Day Dial alone. Its view and geometry are in Packages/Kit/Sources/Kit/Dial.
enum DialRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("dial") { journal in DayDial(beads: journal.beads(on: journal.day)) },
            RenderCase("dial-empty", seed: .emptyDay) { journal in DayDial(beads: journal.beads(on: journal.day)) },
        ]
    }
}
