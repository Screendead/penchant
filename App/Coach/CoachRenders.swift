import Actions
import CoachPhone
import Kit
import SwiftUI

/// The conversation as the prototype's `#coach` routes show it, then every block kind the phone draws.
enum CoachRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("coach-empty") { _ in CoachShell() },
            RenderCase("coach-coffees", prepare: logCoffee) { journal in
                Seeded([
                    .person("had two coffees"),
                    .coach(
                        CoachBlock(.text("Logged.")),
                        loggedReceipt("Coffee · 2 cups · \(clock(journal))\nToday: 2 → 4 cups")),
                ]) { CoachShell() }
            },
            RenderCase("coach-counted-once", seed: .switchBuild, prepare: logCoffee) { journal in
                Seeded([
                    .person("the coffee was a flat white with oat milk"),
                    .coach(
                        CoachBlock(.text("About 120 kcal and 130 mg of caffeine.")),
                        loggedReceipt("Coffee · 1 cup · \(clock(journal))"),
                        CoachBlock(.confirm(.action(ActionProposal(
                            action: ProposedAction(tool: "meal.log", input: .object([:])),
                            line: "Counted once. You logged it at \(clock(journal)).", button: ActionProposal.another))))),
                ]) { CoachShell() }
            },
            RenderCase("coach-mood-number", prepare: logCoffee) { journal in
                Seeded([
                    .person("two coffees and a 7 for mood", spoken: true),
                    .coach(
                        CoachBlock(.text("Logged.")),
                        loggedReceipt("Coffee · 2 cups · \(clock(journal))\nToday: 2 → 4 cups"),
                        CoachBlock(.moodWheel(said: 7, outOf: 10))),
                ]) { CoachShell() }
            },
            RenderCase("coach-undone") { journal in
                Seeded([
                    .person("had two coffees"),
                    .coach(.receipt(words: "Undone: Coffee · 2 cups · \(clock(journal))", undo: nil, refused: false)),
                ]) { CoachShell() }
            },
            RenderCase("coach-saved") { journal in
                Seeded([
                    .person("turn off check-ins"),
                    .coach(
                        .confirm(
                            .settings(
                                SettingProposal(
                                    key: .checkInPace, value: .name(CheckInPace.off.rawValue),
                                    line: "Check-ins: once a day → off")))),
                    .person("had a glass of wine"),
                    .coach(
                        .text("Saved."),
                        .receipt(words: "Wine · 1 glass · \(clock(journal))\nToday: 0 → 1 glass", undo: nil, refused: false),
                        .link(label: "Wine", target: habitTarget(journal, 1), button: false)),
                ]) { CoachShell() }
            },
            RenderCase("coach-remove-date") { journal in
                Seeded([
                    .person("take the new job date off"),
                    .coach(
                        .confirm(
                            .action(
                                ActionProposal(
                                    action: ProposedAction(tool: MarkerRemove.id.rawValue, input: .object(["markerId": .string("m1")])),
                                    line: "Remove New job, \(journal.dayWords(journal.today.adding(days: -45)))?", button: "Remove")))),
                ]) { CoachShell() }
            },
            RenderCase("coach-unknown") { _ in
                Seeded([
                    .person("plan dinners for the week"),
                    .coach(.notice("Meal plans aren't on this iPhone yet."), .replies(["what's next today?", "had a coffee"])),
                ]) { CoachShell() }
            },
            RenderCase("coach-why") { journal in
                Seeded([
                    .person("how many vapes today?"),
                    .coach(
                        .stat("3 vapes today\nUsually 4 by now."),
                        .link(label: "Open Vape", target: habitTarget(journal, 2), button: true)),
                ]) { CoachShell() }
            },
            RenderCase("coach-blocks-a") { journal in
                Seeded([
                    .person("two coffees and an hour on tiktok", spoken: true),
                    .coach(.review(heard: "two coffees and an hour on tiktok", items: reviewRows(journal))),
                    .person("delete every habit"),
                    .coach(.receipt(words: "Deleting habits is on the habit's page.", undo: nil, refused: true)),
                    .coach(
                        .checkIn(promptID: "seed", closesAt: journal.clock().addingTimeInterval(3600)),
                        .checkIn(promptID: "seed-old", closesAt: journal.clock().addingTimeInterval(-3600))),
                ]) { CoachShell() }
            },
            RenderCase("coach-blocks-b") { journal in
                Seeded([
                    .person("how do I change wine's strength?"),
                    .coach(
                        .guide(
                            title: "Wine's strength", body: "Open Wine, then Edit, then Strength.",
                            target: habitTarget(journal, 1)),
                        .flow(label: "Log how you feel.", route: .mood(entryID: nil))),
                    .coach(.day(journal.today), .needs),
                ]) { CoachShell() }
            },
        ]
    }

    /// The coffee `coach-coffees` logs before it draws, so its receipt holds a live Undo token and an entry to change.
    @MainActor private static var logged: ActionReceipt?

    @MainActor private static func logCoffee(_ journal: JournalModel) async {
        guard let coffee = journal.activeHabits.first else { return }
        logged = await journal.run(EntryLog.self, .init(habitId: coffee.id, quantity: 2), via: .coach)
        journal.dismissOffer()
    }

    @MainActor private static func loggedReceipt(_ words: String) -> CoachBlock {
        CoachBlock(
            .receipt(words: words, undo: logged?.undo?.id, refused: false),
            change: (logged?.refs.first).map { BlockTarget.flow(.entryEdit(id: $0.id)) })
    }

    @MainActor private static func clock(_ journal: JournalModel) -> String { journal.timeWords(journal.clock()) }

    @MainActor private static func habitTarget(_ journal: JournalModel, _ index: Int) -> BlockTarget {
        let habits = journal.activeHabits
        guard habits.indices.contains(index) else { return .place(.today) }
        return .route(.habit(id: habits[index].id))
    }

    @MainActor private static func reviewRows(_ journal: JournalModel) -> [ReviewItem] {
        guard let coffee = journal.activeHabits.first else { return [] }
        return [
            ReviewItem(id: "a", kind: .entry(.init(habitId: coffee.id, quantity: 2)), ticked: true, line: "2 cups of Coffee"),
            ReviewItem(id: "b", kind: .unread("an hour on tiktok"), ticked: false, line: "Didn't follow “an hour on tiktok”"),
        ]
    }
}

/// One message for a seeded thread.
private struct SeedLine {
    let from: CoachMessage.Speaker
    let blocks: [CoachBlock]
    var spoken = false

    static func person(_ words: String, spoken: Bool = false) -> SeedLine {
        SeedLine(from: .person, blocks: [CoachBlock(.text(words))], spoken: spoken)
    }
    static func coach(_ kinds: CoachBlock.Kind...) -> SeedLine { SeedLine(from: .coach, blocks: kinds.map { CoachBlock($0) }) }
    static func coach(_ blocks: CoachBlock...) -> SeedLine { SeedLine(from: .coach, blocks: blocks) }
}

/// `content` with the conversation already holding `lines`.
private struct Seeded<Content: View>: View {
    let lines: [SeedLine]
    let content: Content
    @Environment(ConversationModel.self) private var conversation

    init(_ lines: [SeedLine], @ViewBuilder content: () -> Content) {
        self.lines = lines
        self.content = content()
    }

    var body: some View {
        content.onAppear {
            guard conversation.messages.isEmpty else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                for line in lines { conversation.append(line.from, line.blocks, spoken: line.spoken) }
            }
        }
    }
}
