import Kit
import SwiftUI

/// The Day Dial alone. Its view and geometry are in Packages/Kit/Sources/Kit/Dial.
enum DialRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("dial") { journal in dial(journal, diameter: DialGeometry.diameter) },
            RenderCase("dial-today") { journal in dial(journal, diameter: 362, hours: true) },
            RenderCase("dial-none") { journal in dial(journal, diameter: 233) },
            RenderCase("dial-empty", seed: .emptyDay) { journal in dial(journal, diameter: 233) },
            RenderCase(
                "dial-logged",
                prepare: { journal in
                    for habit in journal.activeHabits { await journal.logOne(habit) }
                }
            ) { journal in dial(journal, diameter: 233) },
            RenderCase("dial-past") { journal in
                DayDial(beads: journal.beads(on: journal.day), centre: entries(journal), diameter: 233)
            },
        ]
    }

    @MainActor private static func dial(_ journal: JournalModel, diameter: CGFloat, hours: Bool = false) -> some View {
        DayDial(
            beads: journal.beads(on: journal.day), centre: entries(journal), diameter: diameter,
            now: journal.days.clockMinutes(of: journal.clock()), hours: hours)
    }

    @MainActor private static func entries(_ journal: JournalModel) -> String {
        let n = journal.beads(on: journal.day).count
        return n == 1 ? "1 entry" : "\(n) entries"
    }
}
