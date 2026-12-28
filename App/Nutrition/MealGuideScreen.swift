import Engine
import Kit
import Store
import SwiftUI

/// Food › Goals › Why: the meal guide with its reasons, the protein aim first, then every other item.
struct MealGuideScreen: View {
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator

    static func title(_ aim: ProteinAim) -> String { "Why \(aim.rough ? "~" : "")\(aim.low)–\(aim.high) g?" }

    var body: some View {
        let guide = journal.mealGuide, food = journal.foodDay(journal.today)
        Page("Goals", back: { navigator.back() }) {
            Text(Self.title(guide.aim)).type(TypeScale.displayXL).accessibilityAddTraits(.isHeader)
            Pane { GuideReasons(item: guide.protein, taken: nil) }.padding(.top, Space.m)
            let rest = Array(guide.items.dropFirst())
            if !rest.isEmpty {
                CardGroup("The rest of your guide") {
                    ForEach(Array(rest.enumerated()), id: \.offset) { n, item in
                        VStack(alignment: .leading, spacing: 0) {
                            GuideReasons(item: item, taken: item.taken.map { food.totals[$0] != nil })
                            if item.topic == .feedingAsk { QuietButton("Answer it", ink: .text) { navigator.start(.foodAnswers) } }
                        }
                        .padding(.top, n == 0 ? 0 : Space.l)
                    }
                }
            }
            if let caveat = guide.caveat { Text(caveat).type(TypeScale.bodyS, .muted).padding(.top, Space.m) }
        }
    }
}

private struct GuideReasons: View {
    let item: GuideItem
    /// Whether today's dose is logged, for a supplement.
    let taken: Bool?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            Text(item.what).type(TypeScale.rowTitle)
            if let taken { Text(taken ? "Logged today" : "Not logged today").type(TypeScale.body, .muted) }
            ForEach([("Why", item.why), ("What it does", item.does), ("What it won\u{2019}t do", item.wont), ("How sure", item.evidence)], id: \.0) { name, words in
                if let words {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(name).type(TypeScale.label).padding(.top, Space.xs)
                        Text(words).type(TypeScale.body, .muted)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
