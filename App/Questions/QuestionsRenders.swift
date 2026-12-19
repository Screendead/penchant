import CoachPhone
import SwiftUI

enum QuestionsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("questions-table") { _ in
                Threaded([
                    .person("which days did I have the most coffee this month?"),
                    .claude(
                        "", blocks: [.table(AnswerTable(columns: ["Day", "Cups"], rows: [["Tue 3 Dec", "6"], ["Fri 13 Dec", "5"]]))],
                        read: ReadLine(areas: [], habitNames: true)),
                ]) { Shell() }
            }
        ]
    }
}
