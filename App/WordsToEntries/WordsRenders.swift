import CoachPhone
import SwiftUI

enum WordsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("words-claude-review") { _ in
                Threaded([
                    .person("couple of flat whites after the gym and a smoke"),
                    .claude("", blocks: [.review(heard: "couple of flat whites after the gym and a smoke", items: [])], read: ReadLine(areas: [.habits])),
                ]) { Shell() }
            }
        ]
    }
}
