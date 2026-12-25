import Actions
import CoachPhone
import Kit
import Store
import SwiftUI

/// The coach's own cards and what it keeps, in each theme.
enum BookRenders {
    @MainActor static var cases: [RenderCase] {
        let themes: [(String, Theme?)] = [("paper", nil), ("neon", .neon), ("terminal", .terminal)]
        return themes.flatMap { name, theme in cards(name, theme) + pages(name, theme) }
    }

    @MainActor private static func cards(_ name: String, _ theme: Theme?) -> [RenderCase] {
        [
            TalkRenders.talk("book-grade-\(name)", "go on then, how was my week?", seed: .switchBuild, theme: theme) { journal in
                Reply(
                    text: "",
                    actions: [
                        TalkRenders.action(
                            "coach.weeklyVerdict",
                            [
                                "week": .string(journal.today.monday.adding(days: -7).text), "grade": .string("B"),
                                "text": .string(
                                    "Two of three. You got ten reps at 16 kg on Wednesday, where you had eight the week before. The long walk never happened and you didn't move it. That's a B you could have beaten with forty minutes on Saturday."),
                            ]),
                        TalkRenders.action(
                            "coach.commend",
                            ["title": .string("Rain run"), "text": .string("6 km in the rain, when staying in would have been easy.")]),
                    ])
            },
            TalkRenders.talk("book-buy-\(name)", "what should I buy to train my back at home? under £50", seed: .switchBuild, theme: theme) { _ in
                Reply(
                    text: "",
                    actions: [
                        TalkRenders.action(
                            "coach.suggestPurchase",
                            [
                                "item": .string("Doorway pull-up bar"), "why": .string("Your back work is rows and nothing else. A bar adds pull-ups and chin-ups."),
                                "basis": .string("Six weeks of rows"), "costLow": .number(25), "costHigh": .number(35), "currency": .string("GBP"),
                                "price": .number(29.99), "url": .string("https://www.example.com/pull-up-bar"),
                            ])
                    ])
            },
            TalkRenders.talk("book-ask-\(name)", "what else do you need to know about me?", seed: .switchBuild, theme: theme) { _ in
                Reply(
                    text: "",
                    actions: [
                        question("kit", "text", "Your dumbbells stop at 24 kg. Could you go heavier?", [:]),
                        question("push", "scale", "How hard should I push you?", ["low": .number(1), "high": .number(10)]),
                        question(
                            "history", "choice", "How long have you been lifting?",
                            ["choices": .array(["Never", "Under a year", "A few years"].map(WireValue.string))]),
                    ])
            },
        ]
    }

    @MainActor private static func pages(_ name: String, _ theme: Theme?) -> [RenderCase] {
        [
            RenderCase("book-scale-\(name)", seed: .switchBuild, theme: theme) { _ in
                IntakePage(
                    question: IntakeItem(
                        id: "c2", title: "", kind: .scale, text: "How hard should I push you?", low: 1, high: 10, lowWord: "Go easy", highWord: "No mercy"),
                    given: nil, page: 1, of: 3, back: {}, done: {})
            },
            RenderCase("book-keeps-\(name)", seed: .switchBuild, theme: theme, prepare: keep) { _ in
                SettingsPage(title: "About you") {
                    CoachKeeps { _ in }
                    YouSaid()
                }
            },
        ]
    }

    private static func question(_ section: String, _ kind: String, _ text: String, _ more: [String: WireValue]) -> ProposedAction {
        TalkRenders.action(
            "coach.askQuestion", more.merging(["section": .string(section), "kind": .string(kind), "text": .string(text)]) { a, _ in a })
    }

    @MainActor private static func keep(_ journal: JournalModel) async {
        for (note, topic) in [("Can't stand burpees", "preference"), ("Works nights Wednesday to Friday", "schedule")] {
            await journal.run(CoachRemember.self, .init(note: note, topic: topic), via: .coach)
        }
        let at = journal.days.instant(journal.today.adding(days: 1), minute: 18 * 60 + 30)
        await journal.run(CoachCheckInSet.self, .init(at: at, topic: "session", text: "How are the three sessions going?"), via: .coach)
        await journal.run(
            CommitmentMake.self, .init(what: "Three sessions", by: journal.today.adding(days: 3).text, measure: "sessions", target: 3), via: .coach)
        await journal.run(
            CommitmentMake.self, .init(what: "Run 10 km", by: journal.today.adding(days: 3).text, measure: "km", target: 10), via: .coach)
        for _ in 0..<40 where journal.coachState.commitments.count < 2 { try? await Task.sleep(for: .milliseconds(25)) }
    }
}
