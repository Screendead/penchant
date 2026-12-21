import CoachPhone
import SwiftUI

/// One line of a seeded thread, for renders of Claude's side of the conversation.
struct ThreadLine {
    var from: CoachMessage.Speaker
    var blocks: [CoachBlock]
    var read: ReadLine?
    var waitingSince: Date?
    var keptUntil: Date? = nil

    static func person(_ words: String, waitingSince: Date? = nil, keptUntil: Date? = nil) -> ThreadLine {
        ThreadLine(from: .person, blocks: [CoachBlock(.text(words))], waitingSince: waitingSince, keptUntil: keptUntil)
    }

    /// A phone reply or a card: no footer.
    static func coach(_ kinds: CoachBlock.Kind...) -> ThreadLine { ThreadLine(from: .coach, blocks: kinds.map { CoachBlock($0) }) }

    /// A Claude reply: its prose, its blocks and the "what I read" line.
    static func claude(_ text: String, blocks: [CoachBlock.Kind] = [], read: ReadLine) -> ThreadLine {
        ThreadLine(
            from: .coach, blocks: (text.isEmpty ? [] : [CoachBlock(.text(text))]) + blocks.map { CoachBlock($0) }, read: read)
    }
}

/// `content` with the conversation holding `lines`, the consent given, and the allowance and working turn as set.
struct Threaded<Content: View>: View {
    let lines: [ThreadLine]
    var band: AllowanceBand = .plenty
    var working: WorkingTurn?
    let content: Content
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach

    init(_ lines: [ThreadLine], band: AllowanceBand = .plenty, working: WorkingTurn? = nil, @ViewBuilder content: () -> Content) {
        self.lines = lines
        self.band = band
        self.working = working
        self.content = content()
    }

    var body: some View {
        content.onAppear {
            guard conversation.messages.isEmpty else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) {
                coach.allowance.band = band
                for line in lines {
                    conversation.append(
                        line.from, line.blocks, answeredBy: line.read == nil ? .phone : .claude(nil), read: line.read,
                        waitingSince: line.waitingSince, keptUntil: line.keptUntil)
                }
                conversation.hold(working)
            }
        }
    }
}

/// `content` with every area ticked and two "what I read" lines recorded.
struct Consented<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(CoachCenter.self) private var coach
    @Environment(JournalModel.self) private var journal

    var body: some View {
        content.onAppear {
            guard !coach.consent.given else { return }
            coach.consent.enable()
            coach.recordRead(ReadLine(areas: [.habits, .mood], counts: [ReadCount(.habits, "42 days of habit totals")]), at: journal.clock())
            coach.recordRead(ReadLine(habitNames: true), at: journal.clock())
        }
    }
}

/// The spine's own cases: a whole turn through the scripted transport, and each state the conversation can hold.
enum ClaudeRenders {
    @MainActor static var cases: [RenderCase] {
        [
            RenderCase("claude-turn") { _ in Asked("why are my Thursdays so heavy?", consent: true) { CoachShell() } },
            RenderCase("claude-no-consent") { _ in Asked("why are my Thursdays so heavy?", consent: false) { CoachShell() } },
            RenderCase("claude-working") { journal in
                Threaded(
                    [.person("why are my Thursdays so heavy?")],
                    working: WorkingTurn(messageID: "", startedAt: journal.clock(), stages: [.routing, .writing])
                ) { CoachShell() }
            },
            RenderCase("claude-blocks") { journal in
                let note = NoteRef(day: journal.today, entryID: nil, quote: "long day")
                return Threaded([
                    .claude(
                        "Yes, a bit.",
                        blocks: [
                            .table(AnswerTable(columns: ["Day", "Cups"], rows: [["Tue", "6"]])), .note(note),
                            .question(FollowUp(note: note, question: "Was that at work?", answer: nil)),
                        ], read: ReadLine(areas: [.habits, .notes])),
                    .coach(.gate(.failed(.busy, messageID: ""))),
                ]) { CoachShell() }
            },
        ]
    }
}

/// Sends `words` through the real path: the phone tier, the gates, the scripted transport.
private struct Asked<Content: View>: View {
    let words: String
    let consent: Bool
    let content: Content
    @Environment(ConversationModel.self) private var conversation
    @Environment(CoachCenter.self) private var coach

    init(_ words: String, consent: Bool, @ViewBuilder content: () -> Content) {
        self.words = words
        self.consent = consent
        self.content = content()
    }

    var body: some View {
        content.task {
            guard conversation.messages.isEmpty else { return }
            if consent { coach.consent.enable() }
            await conversation.send(words)
        }
    }
}
