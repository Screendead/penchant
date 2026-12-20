import Engine
import Kit
import SwiftUI

enum CoverageRenders {
    @MainActor static var cases: [RenderCase] {
        var cases = [
            RenderCase("coverage-lines", seed: .longHistory) { journal in
                FlowPage(
                    "Coverage",
                    content: {
                        VStack(alignment: .leading, spacing: Space.l) {
                            CoverageLine(coverage: .loading, range: "the year")
                            CoverageLine(coverage: .partial(from: journal.today.adding(days: -290)), range: "the year")
                            Text("1.8").type(TypeScale.countXL).vouched(.partial(from: journal.today))
                        }
                    })
            }
        ]
        #if DEBUG
            cases.append(
                RenderCase(
                    "history-trends-partial", seed: .longHistory,
                    prepare: { CoverageHold.hold($0, at: .partial(from: $0.today.adding(days: -12))) }
                ) { _ in Placed(.history) { Shell() } })
        #endif
        return cases
    }
}
