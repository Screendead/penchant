import SwiftUI

enum StillInYouRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("still-in-you", seed: .longHistory) { _ in StillInYouScreen() },
            RenderCase("still-in-you-no-strength") { _ in StillInYouScreen() },
            RenderCase("still-in-you-what-if", seed: .longHistory) { journal in
                StillInYouScreen(pretend: whatIf(journal))
            },
            RenderCase("still-in-you-terminal", seed: .longHistory, theme: .terminal, time: 2.3) { journal in
                StillInYouScreen(pretend: whatIf(journal))
            },
        ]
    }

    /// A coffee at 15:12 and a glass of wine at 19:12.
    @MainActor private static func whatIf(_ journal: JournalModel) -> [PretendDose] {
        [("Coffee", 6.0), ("Wine", 10.0)].compactMap { name, hours in
            journal.habits.first { $0.name == name }.map {
                PretendDose(habitID: $0.id, at: PreviewJournal.now.addingTimeInterval(hours * 3600))
            }
        }
    }
}
