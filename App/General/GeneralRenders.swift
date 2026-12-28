import CoachPhone
import SwiftUI

enum GeneralRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("general-terse") { _ in
                Threaded([.person("am I drinking more than last month?"), .claude("Yes, a bit.", read: ReadLine(areas: [.habits]))]) {
                    CoachShell()
                }
            },
            RenderCase("general-ask-claude") { _ in
                Threaded([
                    .person("2 coffees"), .coach(.receipt(words: "Coffee · 2 cups · 09:12\nToday: 2 → 4 cups", undo: nil, refused: false)),
                ]) { CoachShell() }
            },
            RenderCase("general-not-meant") { _ in
                Threaded([
                    .person("how much did I drink on Friday?"),
                    .claude("Four pints, all after 20:00.", read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
        ]
    }
}
