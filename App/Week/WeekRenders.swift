import Engine
import SwiftUI

enum WeekRenders {
    @MainActor static var cases: [RenderCase] {
        WeekFlow.Step.allCases.filter { $0 != .training }.map { step in
            RenderCase("week-\(step)", seed: .longHistory) { journal in
                WeekFlow(week: journal.today.monday.adding(days: -7), step: step)
            }
        }
    }
}
