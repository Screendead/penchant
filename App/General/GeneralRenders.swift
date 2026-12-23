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
            RenderCase("general-clarify") { _ in
                Threaded([
                    .person("coffee after the gym"), .coach(.clarify(question: "", options: [.log, .ask], messageID: "")),
                ]) { CoachShell() }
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
                .environment(\.recoveryOpen, true)
            },
            RenderCase("general-guide") { _ in
                Replied(
                    "why don't I see any patterns yet?",
                    Reply(
                        text: "Patterns need 14 days with a mood logged. You have 9.",
                        blocks: [
                            WireBlock(
                                type: "link", id: "prompts", alt: "Open Reminders",
                                fields: .object([
                                    "target": .object(["route": .string("settings.reminders")]), "label": .string("Mood prompts"),
                                ])),
                        ]),
                    read: ReadLine(areas: [.mood], counts: [ReadCount(.mood, "9 days of moods")])
                ) { CoachShell() }
            },
            RenderCase("general-setting") { _ in
                Replied(
                    "can you ask about my mood after every entry?",
                    Reply(
                        text: "Every entry, then.",
                        actions: [ProposedAction(tool: "setting.set", input: .object(["key": .string("moodPrompts"), "value": .string("always")]))]),
                    read: ReadLine()
                ) { CoachShell() }
            },
            RenderCase("general-refused") { _ in
                Replied(
                    "plan my meals for the week",
                    Reply(text: "", blocks: [], actions: [ProposedAction(tool: "mealPlan.setWeek", input: .object([:]))]),
                    read: ReadLine()
                ) { CoachShell() }
            },
        ]
    }
}

/// `content` after the person said `words` and the general coach drew `reply` through its own block mapping.
private struct Replied<Content: View>: View {
    let words: String
    let reply: Reply
    let read: ReadLine
    let content: Content
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings

    init(_ words: String, _ reply: Reply, read: ReadLine, @ViewBuilder content: () -> Content) {
        self.words = words
        self.reply = reply
        self.read = read
        self.content = content()
    }

    var body: some View {
        content.onAppear {
            guard conversation.messages.isEmpty else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                coach.consent.enable()
                let asked = conversation.append(.person, [CoachBlock(.text(words))])
                let blocks = GeneralCoach.blocks(reply, messageID: asked, journal: journal, settings: settings)
                conversation.append(.coach, blocks, answeredBy: .claude(.talk), read: read, answers: asked)
            }
        }
    }
}
