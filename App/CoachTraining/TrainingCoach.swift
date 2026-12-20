import Actions
import CoachPhone
import Foundation
import Store

/// `talk`'s train variant on the phone: the training parts it attaches (`plan`, `logs`, `ledger`, `intake`,
/// `medals`), breach turns, the weeks it writes, and its proposed plan and session actions checked and run. A
/// tool call it does not know is refused `unknown_tool`, which hands it to the next handler.
@MainActor struct TrainingCoach: AbilityHandling {
    /// The action ids this handler applies; a reply holding one comes here whole.
    nonisolated static func applies(_ action: String) -> Bool {
        ["training.", "plan.", "session.", "intake.", "owed.", "coach."].contains { action.hasPrefix($0) }
    }

    /// The part names this handler builds, as the server's `PART_AREAS` lists them under `training`.
    static let partNames = ["plan", "logs", "ledger", "intake", "medals"]

    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] {
        let journal = context.journal
        let named = Set(attach).intersection(Self.partNames)
        let wanted = named.isEmpty && Self.aboutTraining(ask.text) ? Set(["plan", "logs"]) : named
        var out: [String: AttachedPart] = [:]
        for name in wanted {
            if let part = TrainingParts.part(name, journal: journal) { out[name] = part }
        }
        return out
    }

    func tool(_ call: ToolCall, areas: Set<CoachArea>, context: PhoneTierContext) async -> ToolResult {
        guard call.tool == "look_up", let name = call.input["part"]?.string, Self.partNames.contains(name) else {
            return ToolResult(id: call.id, tool: call.tool, refused: "unknown_tool")
        }
        guard areas.contains(.training) else { return ToolResult(id: call.id, tool: call.tool, refused: "area") }
        let part = TrainingParts.part(name, journal: context.journal)
        return ToolResult(id: call.id, tool: call.tool, output: part?.value ?? .null, areas: [.training])
    }

    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        var done: [ProposedOutcome] = []
        for action in outcome.reply?.actions ?? [] {
            done.append(await Self.dispose(action, journal: context.journal))
        }
        return Self.blocks(
            outcome.reply, done: done, messageID: ask.messageID ?? "", journal: context.journal,
            settings: context.settings)
    }

    static let trainingWords: Set<String> = [
        "train", "training", "session", "sessions", "workout", "workouts", "plan", "week", "lift", "lifting", "squat",
        "squats", "run", "running", "walk", "walking", "cardio", "strength", "reps", "sets", "weights", "dumbbell",
        "dumbbells", "kettlebell", "skip", "skipped", "rest", "sore", "stretch", "mobility", "exercise", "gym",
    ]

    static func aboutTraining(_ text: String) -> Bool {
        text.lowercased().split { !$0.isLetter }.contains { trainingWords.contains(String($0)) }
    }

    // MARK: Proposed actions

    /// What became of one proposed action on this phone.
    enum ProposedOutcome: Equatable {
        /// Ran: its receipt, with Undo; `week` when it wrote one, to show under it.
        case applied(words: String, undo: String?, week: DayKey?)
        /// Passed its checks and waits for the person: the week or session it changes, and where to change it.
        case confirm(week: DayKey?, ref: String?)
        case refused(String)
        /// Not training's: the general coach decides it.
        case general(ProposedAction)
        /// A week or block waiting for the person's tap on its card: the held proposal's id and its tool.
        case proposed(id: String, tool: String)
    }

    static func dispose(_ action: ProposedAction, journal: JournalModel) async -> ProposedOutcome {
        guard applies(action.tool) else { return .general(action) }
        // A breach decision belongs to the session under way, never to a conversation turn.
        if action.tool == "session.decide" { return .refused(notMade) }
        // While the coach runs the plan, a week it writes applies at once.
        let now = action.tool == "plan.setWeek" && journal.coachState.runsPlan
        return await run(action, journal: journal, confirmed: now)
    }

    static func run(_ action: ProposedAction, journal: JournalModel, confirmed: Bool) async -> ProposedOutcome {
        guard let data = try? JSONEncoder().encode(action.input),
            let receipt = try? await journal.runner.run(
                tool: action.tool, input: data, ctx: journal.context(via: .coach), confirmed: confirmed)
        else { return .refused(notSaved) }
        switch receipt.outcome {
        case .applied:
            journal.refreshWhole(receipt.refs)
            return .applied(words: receipt.words, undo: receipt.undo?.id, week: week(of: action))
        case .refused: return .refused(receipt.words)
        case .needsConfirm:
            if [PlanSetWeek.id, PlanSetBlock.id, TrainingSetStartWeek.id].map(\.rawValue).contains(action.tool) {
                return .proposed(id: PlanProposals.hold(action), tool: action.tool)
            }
            return .confirm(week: week(of: action), ref: action.input["session"]?.string)
        }
    }

    static func week(of action: ProposedAction) -> DayKey? {
        action.input["weekStart"]?.string.flatMap { DayKey(parsing: $0) }
    }

    static let notMade = "That change wasn't made."
    static let notSaved = "That wasn't saved. Try it again."

    // MARK: The reply as blocks

    /// Never empty: a reply with nothing drawable becomes the failure card. Whatever is not training's goes
    /// through the general coach.
    static func blocks(
        _ reply: Reply?, done: [ProposedOutcome], messageID: String, journal: JournalModel, settings: SettingsModel
    ) -> [CoachBlock] {
        guard let reply else { return [CoachBlock(.gate(.failed(.other, messageID: messageID)))] }
        var out: [CoachBlock] = []
        let refusedAll = !done.isEmpty && done.allSatisfy { if case .refused = $0 { true } else { false } }
        if refusedAll { out.append(CoachBlock(.notice(done.count == 1 ? notMade : "Those changes weren't made."))) }
        let prose = reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prose.isEmpty { out.append(CoachBlock(.text(prose))) }
        var shownWeeks = Set<DayKey>()
        for wire in reply.blocks {
            guard let block = block(wire, journal: journal) else { continue }
            if case .planPreview(let week) = block.kind { shownWeeks.insert(week) }
            out.append(block)
        }
        for outcome in done {
            switch outcome {
            case .applied(let words, let undo, let week):
                out.append(CoachBlock(.receipt(words: words, undo: undo, refused: false), change: .route(.trainingPlan)))
                if let week, shownWeeks.insert(week).inserted { out.append(CoachBlock(.planPreview(weekStart: week))) }
            case .confirm(let week, let ref):
                if let week, shownWeeks.insert(week).inserted { out.append(CoachBlock(.planPreview(weekStart: week))) }
                if let ref, SessionRef.parse(.string(ref)) != nil { out.append(CoachBlock(.sessionPreview(ref: ref))) }
                out.append(CoachBlock(.link(label: "Open the plan", target: .route(.trainingPlan), button: true)))
            case .refused(let words): out.append(CoachBlock(.receipt(words: words, undo: nil, refused: true)))
            case .proposed(let id, let tool):
                out.append(
                    CoachBlock(.link(label: PlanProposals.label(tool), target: .flow(.planProposal(id: id)), button: true)))
            case .general: break
            }
        }
        let general = done.compactMap { if case .general(let action) = $0 { action } else { nil } }
        out += GeneralCoach.actions(general, settings: settings)
        guard !out.isEmpty else { return [CoachBlock(.gate(.failed(.other, messageID: messageID)))] }
        return Array(out.prefix(GeneralCoach.maxBlocks))
    }

    /// `planPreview`, `sessionPreview` and `progress` as the phone draws them (fields from variants.js
    /// `blockFields`); any other block as the general coach does. A field this build cannot read falls back to `alt`.
    static func block(_ wire: WireBlock, journal: JournalModel) -> CoachBlock? {
        let alt = wire.alt.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = alt.isEmpty ? nil : CoachBlock(.text(alt), id: wire.id)
        switch wire.type {
        case "planPreview":
            guard let day = wire.fields["weekStart"]?.string.flatMap({ DayKey(parsing: $0) }),
                journal.days.weekday(day) == 1, journal.trainingProfile != nil
            else { return fallback }
            return CoachBlock(.planPreview(weekStart: day), id: wire.id)
        case "sessionPreview":
            guard let ref = wire.fields["ref"]?.string, SessionRef.parse(.string(ref)) != nil else { return fallback }
            return CoachBlock(.sessionPreview(ref: ref), id: wire.id)
        case "progress":
            return CoachBlock(.progress, id: wire.id)
        default:
            return GeneralCoach.block(wire, journal: journal)
        }
    }
}
