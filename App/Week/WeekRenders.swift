import Engine
import Store
import SwiftUI

enum WeekRenders {
    @MainActor static var cases: [RenderCase] {
        let steps: [RenderCase] = WeekFlow.Step.allCases.filter { $0 != .training }.map { step in
            RenderCase("week-\(step)", seed: .longHistory) { journal in
                WeekFlow(week: lastWeek(journal), step: step)
            }
        }
        let details: [RenderCase] = [WeekFlow.Detail.triggers, .mood].map { detail in
            RenderCase("week-\(detail)", seed: .longHistory) { journal in
                WeekFlow(week: lastWeek(journal), detail: detail)
            }
        }
        return steps + details + [
            RenderCase("week-training", seed: .switchBuild, prepare: ProgressRenders.seed) { journal in
                WeekFlow(week: lastWeek(journal), step: .training)
            },
            RenderCase("week-grade", seed: .switchBuild, prepare: ProgressRenders.seed) { journal in
                WeekFlow(week: lastWeek(journal), step: .training, detail: .grade)
            },
            // Three weeks back: the seed's coach graded the two weeks since, and this one went unopened.
            RenderCase("week-skipped", seed: .switchBuild, prepare: ProgressRenders.seed) { journal in
                WeekFlow(week: lastWeek(journal).adding(days: -14), step: .training, skipped: true)
            },
        ]
    }

    @MainActor static func lastWeek(_ journal: JournalModel) -> DayKey { journal.today.monday.adding(days: -7) }
}
