import CoachPhone
import SwiftUI

/// Claude's `log` replies as the review card, built through `WordsToEntries.review` so the drawn rows are the ones
/// the checks let through.
enum WordsRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("words-claude-review") { journal in
                let said = "couple of flat whites after the gym, 2 glasses of red with dinner last night, bit drained"
                return Threaded([
                    .person(said),
                    .claude(
                        "", blocks: [review(said, journal, [
                            entry(journal, "Coffee", 2, minutesAgo: 50, note: "after the gym"),
                            entry(journal, "Wine", 2, daysAgo: 1, time: "19:40", note: "with dinner"),
                            ProposedAction(tool: "mood.log", input: .object(["family": .string("flat"), "word": .string("drained")])),
                        ])], read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
            RenderCase("words-claude-drink") { journal in
                let said = "A mug of hot spiced wine and some ginger biscuits (3 or 4 little ones)"
                return Threaded([
                    .person(said),
                    .claude("", blocks: [review(said, journal, [drink(journal, "Wine"), biscuits(journal)])], read: ReadLine(areas: [.habits, .food])),
                ]) { CoachShell() }
            },
            RenderCase("words-claude-drink-neon", theme: .neon) { journal in
                let said = "A mug of hot spiced wine and some ginger biscuits (3 or 4 little ones)"
                return Threaded([
                    .person(said),
                    .claude("", blocks: [review(said, journal, [drink(journal, "Wine"), biscuits(journal)])], read: ReadLine(areas: [.habits, .food])),
                ]) { CoachShell() }
            },
            RenderCase("words-claude-drink-terminal", theme: .terminal) { journal in
                let said = "A mug of hot spiced wine and some ginger biscuits (3 or 4 little ones)"
                return Threaded([
                    .person(said),
                    .claude("", blocks: [review(said, journal, [drink(journal, "Wine"), biscuits(journal)])], read: ReadLine(areas: [.habits, .food])),
                ]) { CoachShell() }
            },
            RenderCase("words-claude-left-out") { journal in
                let said = "3 vapes on the walk home and a nicotine pouch, weighed 81.4 this morning"
                return Threaded([
                    .person(said),
                    .claude(
                        "", blocks: [review(said, journal, [
                            entry(journal, "Vape", 3, minutesAgo: 25, note: "on the walk home"),
                            // No habit 9, and a note never said: both are left out.
                            ProposedAction(tool: "entry.log", input: .object(["habit": .number(9), "amount": .number(1)])),
                            entry(journal, "Vape", 1, minutesAgo: 25, note: "stressed at work"),
                            ProposedAction(tool: "weight.log", input: .object(["value": .number(81.4), "unit": .string("kg")])),
                        ])], read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
            RenderCase("words-claude-review-block") { journal in
                let said = "had 2 coffees about an hour ago"
                let n = (journal.habits.firstIndex { $0.name == "Coffee" } ?? -1) + 1
                let at = (journal.clock().timeIntervalSince1970 - 3600) * 1000
                let proposal = WireValue.object([
                    "tool": .string("entry.log"),
                    "input": .object([
                        "habit": .number(Double(n)), "quantity": .number(2), "at": .number(at.rounded()),
                        "via": .string("coach"),
                    ]),
                ])
                let reply = Reply(
                    text: "Is this right?",
                    blocks: [
                        WireBlock(
                            type: "review", id: "b1", alt: "1 to save.",
                            fields: .object(["proposals": .array([proposal]), "ticked": .array([.number(0)])]))
                    ])
                return Threaded([
                    .person(said),
                    .claude("", blocks: [review(said, journal, WordsToEntries.proposals(reply))], read: ReadLine(areas: [.habits])),
                ]) { CoachShell() }
            },
        ]
    }

    @MainActor private static func review(_ said: String, _ journal: JournalModel, _ actions: [ProposedAction])
        -> CoachBlock.Kind
    {
        .review(heard: said, items: WordsToEntries.review(actions, text: said, journal: journal))
    }

    /// An `entry.log` proposal as the server sends it: the habit by the card's number, the day and clock time.
    /// A drink one of the habits counts, as `log` sends it.
    @MainActor private static func drink(_ journal: JournalModel, _ habit: String) -> ProposedAction {
        let n = (journal.habits.firstIndex { $0.name == habit } ?? -1) + 1
        return meal(journal, "Spiced wine", 250, "ml", ["kcal": 228, "proteinG": 0, "carbG": 22, "alcoholG": 20], counts: [
            .object(["habit": .number(Double(n)), "quantity": .number(1), "note": .string(""), "tags": .array([])])
        ])
    }

    @MainActor private static func biscuits(_ journal: JournalModel) -> ProposedAction {
        meal(journal, "Ginger biscuits", 75, "g", ["kcal": 300, "proteinG": 5, "carbG": 52, "fatG": 8], counts: [])
    }

    @MainActor private static func meal(
        _ journal: JournalModel, _ name: String, _ amount: Double, _ unit: String, _ nutrients: [String: Double], counts: [WireValue]
    ) -> ProposedAction {
        ProposedAction(tool: "meal.log", input: .object([
            "day": .string(journal.today.text), "time": .string(journal.timeWords(journal.clock())), "text": .string(name),
            "items": .array([.object([
                "name": .string(name), "amount": .number(amount), "unit": .string(unit),
                "nutrients": .object(nutrients.mapValues(WireValue.number)), "counts": .array(counts),
            ])]),
        ]))
    }

    @MainActor private static func entry(
        _ journal: JournalModel, _ name: String, _ amount: Double, daysAgo: Int = 0, minutesAgo: Double = 0,
        time: String? = nil, note: String = ""
    ) -> ProposedAction {
        let n = (journal.habits.firstIndex { $0.name == name } ?? -1) + 1
        let at = journal.clock().addingTimeInterval(-minutesAgo * 60)
        return ProposedAction(
            tool: "entry.log",
            input: .object([
                "habit": .number(Double(n)), "amount": .number(amount),
                "date": .string(journal.today.adding(days: -daysAgo).text),
                "time": .string(time ?? journal.timeWords(at)), "note": .string(note), "tags": .array([]),
            ]))
    }
}
