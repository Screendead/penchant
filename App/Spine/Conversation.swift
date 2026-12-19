import Actions
import Foundation
import Observation
import Store

// The conversation's data: messages made of blocks (`coach-kit-and-actions.md` 5.2). M2 holds the thread in memory
// and answers on the phone; the sealed `coachThread` and Claude join at M3 with the same block types.

/// Where a `link` or `flow` block goes.
enum BlockTarget: Equatable, Sendable {
    case place(Place)
    case route(Route)
    case flow(FlowRoute)
    case day(DayKey)
}

/// One row of a `review` block: something read from the person's words, to tick, change or leave out.
struct ReviewItem: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable {
        case entry(EntryLog.Input)
        case mood(MoodNew.Input)
        case urge(UrgeLog.Input)
        case weight(WeightLog.Input)
        case note(DayNoteSet.Input)
        /// Words the parser could not place; shown so the person can type them again.
        case unread(String)
    }

    let id: String
    var kind: Kind
    var ticked: Bool
    /// "2 cups of Coffee at 08:10".
    var line: String
}

/// A setting change waiting for its tap (`setting.set` by talk).
struct SettingProposal: Equatable, Sendable {
    let key: SettingKey
    let value: SettingValue
    /// "Check-ins: once a day → off".
    let line: String
}

struct CoachBlock: Equatable, Identifiable, Sendable {
    enum Kind: Equatable, Sendable {
        case text(String)
        /// A change made: its line, and Undo while `undo` names a live token. `refused`: quiet style, no Undo.
        case receipt(words: String, undo: String?, refused: Bool)
        /// What was read when a phrase was not read whole: editable, then "Save ticked".
        case review(heard: String, items: [ReviewItem])
        /// A change that waits for a tap: a setting by talk.
        case confirm(SettingProposal)
        case link(label: String, target: BlockTarget, button: Bool)
        /// One figure in words: "3 vapes today. Usually 4 by now."
        case stat(String)
        /// Up to two quick replies; each sends its text.
        case replies([String])
        /// A sentence and one button that opens a full-window flow.
        case flow(label: String, route: FlowRoute)
        case checkIn(promptID: String, closesAt: Date)
        /// A small Day Dial of that day.
        case day(DayKey)
        /// Today's Needs card: "3 things today" and Start.
        case needs
        /// An answer from the app guide: a title, steps or a paragraph, and where to go.
        case guide(title: String, body: String, target: BlockTarget?)
        /// One plain sentence for a reason the phone could not answer.
        case notice(String)
    }

    let id: String
    var kind: Kind

    init(_ kind: Kind, id: String = UUID().uuidString) {
        self.id = id
        self.kind = kind
    }
}

struct CoachMessage: Equatable, Identifiable, Sendable {
    enum Speaker: Sendable { case person, coach }

    let id: String
    let from: Speaker
    let at: Date
    var blocks: [CoachBlock]
    /// Typed or said, for a person's message.
    var spoken = false
}

/// What the phone tier reads to answer. Everything is on the phone; nothing here reaches a server.
@MainActor struct PhoneTierContext {
    let journal: JournalModel
    let settings: SettingsModel
    let navigator: Navigator
}

/// The phone tier (`coach-brain.md` 3.3 and 3.4): answers a message on the phone, with no model. It may run
/// actions through `context.journal.run`; the blocks it returns are the reply.
@MainActor protocol PhoneAnswering {
    func answer(_ text: String, spoken: Bool, context: PhoneTierContext) async -> [CoachBlock]
}

/// The conversation as its screen reads it.
@MainActor @Observable final class ConversationModel {
    private(set) var messages: [CoachMessage] = []
    /// True while the phone tier is answering.
    private(set) var answering = false
    /// What is typed or being heard in the input bar.
    var draft = ""

    @ObservationIgnored private let context: PhoneTierContext
    @ObservationIgnored var tier: any PhoneAnswering

    init(journal: JournalModel, settings: SettingsModel, navigator: Navigator, tier: (any PhoneAnswering)? = nil) {
        context = PhoneTierContext(journal: journal, settings: settings, navigator: navigator)
        self.tier = tier ?? PhoneTier()
    }

    /// Sends the person's words and appends the phone's answer.
    func send(_ text: String, spoken: Bool = false) async {
        let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !words.isEmpty, !answering else { return }
        draft = ""
        append(.person, [CoachBlock(.text(words))], spoken: spoken)
        answering = true
        let blocks = await tier.answer(words, spoken: spoken, context: context)
        answering = false
        if !blocks.isEmpty { append(.coach, blocks) }
    }

    /// A receipt's Undo: takes the change back and marks the block.
    func undo(_ block: CoachBlock) async {
        guard case .receipt(let words, let token?, false) = block.kind,
            let held = context.journal.runner.shelf.token(token)
        else { return }
        _ = try? await context.journal.runner.undo(held, ctx: context.journal.context(via: .coach))
        replace(block.id, with: .receipt(words: "Undone: " + words, undo: nil, refused: false))
    }

    /// A confirm card's button.
    func confirm(_ block: CoachBlock) {
        guard case .confirm(let proposal) = block.kind else { return }
        context.settings.set(proposal.key, proposal.value)
        replace(block.id, with: .receipt(words: proposal.line, undo: nil, refused: false))
    }

    /// Opens what a `link` or `flow` block points at.
    func open(_ target: BlockTarget) {
        switch target {
        case .place(let place): context.navigator.show(place)
        case .route(let route):
            context.navigator.show(.today)
            context.navigator.open(route)
        case .flow(let flow): context.navigator.start(flow)
        case .day(let day):
            context.journal.day = day
            context.navigator.show(.today)
        }
    }

    /// Puts a reply in the thread without a question: seeds, renders, a check-in that came due.
    func append(_ from: CoachMessage.Speaker, _ blocks: [CoachBlock], spoken: Bool = false) {
        messages.append(
            CoachMessage(id: UUID().uuidString, from: from, at: context.journal.clock(), blocks: blocks, spoken: spoken))
    }

    func replace(_ blockID: String, with kind: CoachBlock.Kind) {
        for m in messages.indices {
            for b in messages[m].blocks.indices where messages[m].blocks[b].id == blockID {
                messages[m].blocks[b].kind = kind
            }
        }
    }
}
