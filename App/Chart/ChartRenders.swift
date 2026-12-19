import CoachPhone
import Engine
import SwiftUI

enum ChartRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("chart-reply") { journal in
                let wine = journal.habits.first { $0.name == "Wine" }?.id
                return Threaded([
                    .person("am I drinking more than last month?"),
                    .claude(
                        "Yes, a bit.", blocks: [.chart(ChartSpec(series: [.init(.habit, id: wine)], rangeDays: 60))],
                        read: ReadLine(areas: [.habits])),
                ]) { Shell() }
            }
        ]
    }
}
