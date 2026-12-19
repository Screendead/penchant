import CoachPhone
import SwiftUI

enum AllowanceRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("allowance-low") { _ in
                Threaded([.person("how many coffees this week?"), .claude("9.", read: ReadLine(areas: [.habits]))], band: AllowanceBand(.low)) {
                    Shell()
                }
            },
            RenderCase("allowance-spent") { journal in
                Threaded(
                    [
                        .person("why are my Thursdays so heavy?"),
                        .coach(.gate(.spent(returns: journal.clock().addingTimeInterval(4 * 3600), messageID: ""))),
                    ], band: AllowanceBand(.spent)
                ) { Shell() }
            },
            RenderCase("allowance-settings") { _ in Consented { PrivacySettingsScreen() } },
        ]
    }
}
