import Engine
import Kit
import Store
import SwiftUI

/// Call it's two pages of the weekly card: how last week's guess went, and this week's guess. The Call it owner
/// brings the range line, the score and the practice round.
struct CallItLastWeekPage: View {
    let week: DayKey
    let page: Int
    let of: Int
    let back: () -> Void
    let skip: () -> Void
    let next: () -> Void

    var body: some View {
        FlowPage(
            "No guess last week", eyebrow: "Call it · last week", page: page, of: of, back: back,
            leave: FlowAction("Skip the game", action: skip), primary: FlowAction("Guess this week", action: next))
    }
}

struct CallItGuessPage: View {
    let week: DayKey
    let headline: WeeklyCard.HabitLine?
    let page: Int
    let of: Int
    let back: () -> Void
    let close: FlowAction
    let next: () -> Void
    @Environment(JournalModel.self) private var journal

    var body: some View {
        FlowPage(
            CallItWords.question(headline, journal: journal), eyebrow: "Call it · this week", page: page, of: of,
            back: back, leave: close, primary: FlowAction("Call it", enabled: false) {})
    }
}

enum CallItWords {
    /// "How many glasses of wine?"
    @MainActor static func question(_ line: WeeklyCard.HabitLine?, journal: JournalModel) -> String {
        guard let line, let habit = journal.habit(line.habitID) else { return "How many this week?" }
        return "How many \(habit.unitLabel ?? habit.unit.rawValue + "s") of \(habit.name.lowercased())?"
    }
}
