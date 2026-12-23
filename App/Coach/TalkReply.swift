import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// A talk reply on the phone: its words and blocks, then each action it proposes, run in the reply's order through the
/// catalogue the screens use. One that applies at once lands as its receipt with Undo; one that waits is a card with the
/// thing itself on it; a refusal says why. Prose never stands in for a change.
@MainActor enum TalkReply {
    /// The server's block check allows twelve.
    static let maxBlocks = 12
    static let notMade = "That change wasn't made."
    static let notSaved = "That wasn't saved. Try it again."

    /// Never empty: a reply with nothing drawable becomes the failure card.
    static func blocks(_ reply: Reply?, heard: String, messageID: String, context: PhoneTierContext) async -> [CoachBlock] {
        let journal = context.journal
        guard let reply else { return [CoachBlock(.gate(.failed(.other, messageID: messageID)))] }
        var out: [CoachBlock] = []
        let prose = reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prose.isEmpty { out.append(CoachBlock(.text(prose))) }
        for wire in reply.blocks {
            if wire.type == "mealDays" { MealPlanning.days = days(of: wire) }
            if let block = GeneralCoach.block(wire, journal: journal) { out.append(block) }
        }

        let aliases = CoachAliases(journal)
        var settings: [ProposedAction] = []
        var meals: [ReviewItem] = []
        var plan: [MealPlanEditMeal.Input] = []
        var weeks: [DayKey] = []
        for named in reply.actions {
            guard let action = aliases.realIDs(named) else {
                out.append(refused(unknownName(named.tool)))
                continue
            }
            switch action.tool {
            case "setting.set", "reminders.allOff": settings.append(action)
            case MealLog.id.rawValue:
                if let input = FoodCoach.decode(MealLog.Input.self, action.input) {
                    meals.append(FoodCoach.review(.meal(input), line: FoodCoach.mealLine(input, journal: journal)))
                } else {
                    out.append(refused(notMade))
                }
            case MealPlanEditMeal.id.rawValue:
                if let input = FoodCoach.decode(MealPlanEditMeal.Input.self, action.input) { plan.append(input) } else { out.append(refused(notMade)) }
            // A breach decision belongs to the session under way, never to the conversation.
            case "session.decide": out.append(refused(notMade))
            default:
                let landed = await run(action, journal: journal)
                if landed.contains(where: { if case .receipt(_, _, false) = $0.kind { true } else { false } }) { weeks += touched(action) }
                out += landed
            }
        }
        for week in Set(weeks).sorted() { out.append(CoachBlock(.planPreview(weekStart: week))) }
        if !settings.isEmpty { out += GeneralCoach.actions(settings, settings: context.settings) }
        if !meals.isEmpty { out.append(CoachBlock(.review(heard: heard, items: meals))) }
        // The server holds a turn to one day; the phone takes the first day it names.
        if let day = plan.first.flatMap({ DayKey(parsing: $0.day) }) {
            let inputs = plan.filter { $0.day == day.text }
            out.append(
                CoachBlock(
                    .link(
                        label: MealPlanning.label(day, slots: inputs.map(\.slot), journal: journal),
                        target: .flow(.planDay(id: MealPlanning.hold(.day(day, inputs)))), button: true)))
        }
        guard !out.isEmpty else { return [CoachBlock(.gate(.failed(.other, messageID: messageID)))] }
        return Array(out.prefix(maxBlocks))
    }

    /// The days a `mealDays` block lists: held for the next turns; the day's card and the prose say the rest.
    private static func days(of wire: WireBlock) -> [DayKey]? {
        let days = (wire.fields["days"]?.array ?? []).compactMap { $0.string.flatMap(DayKey.init(parsing:)) }
        return days.isEmpty ? MealPlanning.days : days
    }

    static func refused(_ words: String) -> CoachBlock { CoachBlock(.receipt(words: words, undo: nil, refused: true)) }

    /// A proposal naming someone the coach was never shown is refused `shape`, in the action's own words.
    static func unknownName(_ tool: String) -> String {
        (tool == ChildDraft.id.rawValue ? ChildDraft.words(.shape) : MealPlanSetCook.words(.shape)) ?? notMade
    }

    // MARK: One action

    /// `confirmed`: the person tapped its card. While the coach runs the plan, a week it writes needs no tap.
    static func run(_ action: ProposedAction, journal: JournalModel, confirmed: Bool = false) async -> [CoachBlock] {
        let now = confirmed || action.tool == PlanSetWeek.id.rawValue && journal.coachState.runsPlan
        let before = Standing(journal)
        let receipt: ActionReceipt
        do {
            receipt = try await journal.runner.run(
                tool: action.tool, input: try JSONEncoder().encode(action.input), ctx: journal.context(via: .coach), confirmed: now)
        } catch {
            return [refused(error as? ShelfError == .notReached ? "Not saved. Your household needs a connection for this." : notSaved)]
        }
        switch receipt.outcome {
        case .refused: return [refused(receipt.words)]
        case .needsConfirm: return [await waiting(action, summary: receipt.words, journal: journal)]
        case .applied:
            journal.refreshWhole(receipt.refs)
            if action.tool.hasPrefix("marker.") || action.tool.hasPrefix("callIt.") { await journal.patterns?.loadRecords() }
            await before.moved(by: receipt.refs, journal)
            let words = action.tool == IntakeAnswerSave.id.rawValue ? ProposalWords.noted(action.input) : receipt.words
            var out = [CoachBlock(.receipt(words: words, undo: receipt.undo?.id, refused: false), change: page(of: action))]
            if action.tool == PlanSetWeek.id.rawValue, let week = action.input["weekStart"]?.string.flatMap({ DayKey(parsing: $0) }) {
                out.append(CoachBlock(.planPreview(weekStart: week)))
            }
            return out
        }
    }

    /// The training records an action's checks read from the listeners, not the store: the next action in the reply is
    /// checked only once they show what this one wrote ("dumbbells only", then a week of them).
    private struct Standing {
        let profile: TrainingProfile?
        let rev: Int64

        @MainActor init(_ journal: JournalModel) {
            profile = journal.trainingProfile
            rev = journal.coachState.rev
        }

        @MainActor func moved(by refs: [RecordRef], _ journal: JournalModel) async {
            let waits = refs.contains { $0.collection == .trainingProfiles || $0.collection == .coachState }
            guard waits else { return }
            for _ in 0..<20 where journal.trainingProfile == profile && journal.coachState.rev == rev {
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    /// Where a change that landed can be changed again.
    static func page(of action: ProposedAction) -> BlockTarget? {
        let family = action.tool.prefix { $0 != "." }
        switch family {
        case "plan", "session": return .route(.trainingPlan)
        case "training", "coach": return .route(.trainingSettings)
        case "intake": return .route(.trainingAbout)
        case "shopping": return .route(.shopping)
        case "kitchen": return .route(.kitchen)
        default: return nil
        }
    }

    /// The week a `plan.setWeek` writes, for its card; nil for any other action.
    static func week(_ action: ProposedAction) -> (start: DayKey, sessions: [(day: DayKey, spec: SessionSpec)])? {
        guard action.tool == PlanSetWeek.id.rawValue, let input = FoodCoach.decode(PlanSetWeek.Input.self, action.input),
            let start = DayKey(parsing: input.weekStart)
        else { return nil }
        return (start, input.sessions.compactMap { p in
            guard let day = DayKey(parsing: p.day), let spec = SessionSpec.read(p.session.value) else { return nil }
            return (day, spec)
        })
    }

    /// The Mondays of the weeks a session change that landed touched, for one card of each under the receipts.
    private static func touched(_ action: ProposedAction) -> [DayKey] {
        guard action.tool.hasPrefix("session."), !["session.logWithoutPlayer", "session.fixSet", "session.deleteLog", "session.feedback"].contains(action.tool)
        else { return [] }
        let days = [action.input["session"]?.string.map { String($0.prefix(10)) }, action.input["to"]?.string, action.input["day"]?.string]
        return days.compactMap { $0.flatMap(DayKey.init(parsing:))?.monday }
    }

    // MARK: Waiting for a tap

    static func waiting(_ action: ProposedAction, summary: String, journal: JournalModel) async -> CoachBlock {
        switch action.tool {
        case ChildDraft.id.rawValue:
            guard let input = FoodCoach.decode(ChildDraft.Input.self, action.input) else { return refused(notMade) }
            return CoachBlock(
                .link(label: "Look at the child's details", target: .flow(.planDay(id: MealPlanning.hold(.child(input)))), button: true))
        default:
            let (line, button) = await ProposalWords.card(action, summary: summary, journal: journal)
            return CoachBlock(.confirm(.action(ActionProposal(action: action, line: line, button: button))))
        }
    }
}
