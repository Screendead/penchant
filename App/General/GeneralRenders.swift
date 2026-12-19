import CoachPhone
import SwiftUI

enum GeneralRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("general-terse") { _ in
                Threaded([.person("am I drinking more than last month?"), .claude("Yes, a bit.", read: ReadLine(areas: [.habits]))]) {
                    Shell()
                }
            },
            RenderCase("general-clarify") { _ in
                Threaded([
                    .person("coffee after the gym"), .coach(.clarify(question: "", options: [.log, .ask], messageID: "")),
                ]) { Shell() }
            },
        ]
    }
}
