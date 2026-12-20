import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// `talk`'s food variant on the phone: the food parts it attaches (`meals`, `foods`, `aim`), the reads it answers,
/// and its proposed meal actions checked and run. A tool call it does not know is refused `unknown_tool`, which
/// hands it to the next handler.
@MainActor struct FoodCoach: AbilityHandling {
    /// The action ids this handler applies; a reply holding one comes here whole. `weight.log` is on the food
    /// variant's tool list; `areas.set` puts Food in the bar or takes it out.
    nonisolated static func applies(_ action: String) -> Bool {
        action.hasPrefix("meal.") || action.hasPrefix("food.") || action == "weight.log" || action == AreasSet.id.rawValue
            || action.hasPrefix("mealPlan.") || action.hasPrefix("kitchen.") || action == ChildDraft.id.rawValue
    }

    /// The part names this handler builds, as the server's `PART_AREAS` lists them under `food`.
    static let partNames = ["meals", "foods", "aim", "kitchen", "household"]

    func parts(_ ask: CoachAsk, attach: [String], context: PhoneTierContext) async -> [String: AttachedPart] {
        let journal = context.journal
        let named = Set(attach).intersection(Self.partNames)
        // The phone is not told the variant before round 0, so food goes up front only when the router named it or
        // the words are about food.
        let wanted =
            ask.trigger == .planDay || (named.isEmpty && Self.aboutFood(ask.text, journal: journal)) ? Set(Self.partNames) : named
        var out: [String: AttachedPart] = [:]
        for name in wanted {
            if let part = Self.part(name, journal: journal) { out[name] = part }
        }
        return out
    }

    func tool(_ call: ToolCall, areas: Set<CoachArea>, context: PhoneTierContext) async -> ToolResult {
        Self.lookUp(call, areas: areas, journal: context.journal)
    }

    static func lookUp(_ call: ToolCall, areas: Set<CoachArea>, journal: JournalModel) -> ToolResult {
        guard call.tool == "look_up", let name = call.input["part"]?.string, Self.partNames.contains(name) else {
            return ToolResult(id: call.id, tool: call.tool, refused: "unknown_tool")
        }
        guard areas.contains(.food) else { return ToolResult(id: call.id, tool: call.tool, refused: "area") }
        let part = Self.part(name, journal: journal)
        return ToolResult(id: call.id, tool: call.tool, output: part?.value ?? .null, areas: [.food])
    }

    func blocks(_ outcome: TurnOutcome, ask: CoachAsk, context: PhoneTierContext) async -> [CoachBlock] {
        let journal = context.journal
        let done = await Self.proposals(outcome.reply, journal: journal)
        return Self.blocks(
            outcome.reply, done: done, heard: ask.text, messageID: ask.messageID ?? "", journal: journal,
            settings: context.settings)
    }

    /// What became of each proposed action; a meal plan's days are held, its first day as one card.
    static func proposals(_ reply: Reply?, journal: JournalModel) async -> [ProposedOutcome] {
        if let days = mealDays(reply) { MealPlanning.days = days }
        var done: [ProposedOutcome] = []
        var plan: [MealPlanEditMeal.Input] = []
        let aliases = CoachAliases(journal)
        for named in reply?.actions ?? [] {
            guard let action = aliases.realIDs(named) else {
                done.append(.refused(unknownName(named.tool)))
                continue
            }
            if action.tool == MealPlanEditMeal.id.rawValue {
                if let input = decode(MealPlanEditMeal.Input.self, action.input) { plan.append(input) } else { done.append(.refused(notMade)) }
                continue
            }
            done.append(await dispose(action, journal: journal))
        }
        // The server holds a turn to one day; the phone takes the first day it names.
        if let day = plan.first.flatMap({ DayKey(parsing: $0.day) }) {
            let inputs = plan.filter { $0.day == day.text }
            done.insert(.planDay(id: MealPlanning.hold(.day(day, inputs)), day: day, slots: inputs.map(\.slot)), at: 0)
        }
        return done
    }

    // MARK: Parts

    static func part(_ name: String, journal: JournalModel) -> AttachedPart? {
        switch name {
        case "meals": FoodParts.meals(journal)
        case "foods": FoodParts.foods(journal)
        case "aim": FoodParts.aim(journal)
        case "kitchen": FoodParts.kitchen(journal)
        case "household": FoodParts.household(journal)
        default: nil
        }
    }

    static let foodWords: Set<String> = [
        "food", "foods", "meal", "meals", "ate", "eat", "eaten", "eating", "breakfast", "brunch", "lunch", "dinner",
        "supper", "snack", "snacks", "protein", "calorie", "calories", "kcal", "carb", "carbs", "fat", "fibre",
        "fiber", "sugar", "salt", "macros", "diet", "hungry", "portion", "recipe", "cooked", "nutrition",
        "breakfasts", "lunches", "dinners", "suppers", "recipes", "cook", "cooking", "kitchen", "fridge", "freezer",
        "cupboard", "groceries",
    ]

    /// A food word, or the name of a saved food or of something eaten this week.
    static func aboutFood(_ text: String, journal: JournalModel) -> Bool {
        let lower = text.lowercased()
        let words = lower.split { !$0.isLetter }.map(String.init)
        if words.contains(where: foodWords.contains) { return true }
        let names =
            journal.coachState.foods.map(\.name)
            + FoodParts.recent(journal).flatMap { $0.meal.items.map(\.name) }
        return names.contains { name in
            let n = name.lowercased().trimmingCharacters(in: .whitespaces)
            return n.count >= 3 && lower.contains(n)
        }
    }

    // MARK: Proposed actions

    /// What became of one proposed action on this phone.
    enum ProposedOutcome: Equatable {
        /// A meal to tick on the review card; the card's Save is the write.
        case review(ReviewItem)
        /// Ran: its receipt, with Undo.
        case applied(words: String, undo: String?)
        /// Passed its checks and needs a confirm: no card can hold the change yet, so the meal's own page opens.
        case confirm(mealID: String, label: String)
        case refused(String)
        /// Not food's: the general coach decides it.
        case general(ProposedAction)
        /// A day of the meal plan waiting for Keep, on its own page.
        case planDay(id: String, day: DayKey, slots: [String])
        /// A child's details waiting for Save.
        case child(id: String)
    }

    /// The days a reply's `mealDays` block lists.
    static func mealDays(_ reply: Reply?) -> [DayKey]? {
        guard let block = reply?.blocks.first(where: { $0.type == "mealDays" }), let list = block.fields["days"]?.array else {
            return nil
        }
        let days = list.compactMap { $0.string.flatMap(DayKey.init(parsing:)) }
        return days.isEmpty ? nil : days
    }

    static func dispose(_ action: ProposedAction, journal: JournalModel) async -> ProposedOutcome {
        if action.tool == MealLog.id.rawValue {
            guard let input = decode(MealLog.Input.self, action.input) else { return .refused(notMade) }
            return .review(review(.meal(input), line: mealLine(input, journal: journal)))
        }
        // Saved foods' actions are not in this build's catalogue yet; the runner refuses them in its own words.
        guard applies(action.tool) else { return .general(action) }
        return await run(action, journal: journal)
    }

    static func run(_ action: ProposedAction, journal: JournalModel) async -> ProposedOutcome {
        var ctx = journal.context(via: .coach)
        journal.foodContext(&ctx)
        guard let data = try? JSONEncoder().encode(action.input),
            let receipt = try? await journal.runner.run(tool: action.tool, input: data, ctx: ctx)
        else { return .refused(notSaved) }
        switch receipt.outcome {
        case .applied:
            journal.refreshWhole(receipt.refs)
            return .applied(words: receipt.words, undo: receipt.undo?.id)
        case .refused: return .refused(receipt.words)
        case .needsConfirm:
            if action.tool == ChildDraft.id.rawValue {
                guard let input = decode(ChildDraft.Input.self, action.input) else { return .refused(notMade) }
                return .child(id: MealPlanning.hold(.child(input)))
            }
            guard let mealID = action.input["mealId"]?.string else { return .refused(notMade) }
            return .confirm(mealID: mealID, label: action.tool == MealDelete.id.rawValue ? "Delete it" : "Change it")
        }
    }

    /// A proposal naming someone the coach was never shown is refused `shape`, in the action's own words.
    static func unknownName(_ tool: String) -> String {
        let words = tool == ChildDraft.id.rawValue ? ChildDraft.words(.shape) : MealPlanSetCook.words(.shape)
        return words ?? notMade
    }

    static let notMade = "That change wasn't made."
    static let notSaved = "That wasn't saved. Try it again."

    static func decode<T: Decodable>(_ type: T.Type, _ value: WireValue) -> T? {
        guard let data = try? JSONEncoder().encode(value) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func review(_ kind: ReviewItem.Kind, line: String) -> ReviewItem {
        ReviewItem(id: UUID().uuidString, kind: kind, ticked: true, line: line)
    }

    /// "13:00 Soup and bread": a review row is one line, and the receipt after Save carries the protein.
    static func mealLine(_ input: MealLog.Input, journal: JournalModel) -> String {
        let words = input.text.trimmingCharacters(in: .whitespacesAndNewlines)
        return [input.time, words].compactMap { $0 }.joined(separator: " ")
    }

    // MARK: The reply as blocks

    /// Never empty: a reply with nothing drawable becomes the failure card. A meal block the journal does not hold
    /// falls back to its `alt`; whatever is not food's goes through the general coach.
    static func blocks(
        _ reply: Reply?, done: [ProposedOutcome], heard: String, messageID: String, journal: JournalModel,
        settings: SettingsModel
    ) -> [CoachBlock] {
        guard let reply else { return [CoachBlock(.gate(.failed(.other, messageID: messageID)))] }
        var out: [CoachBlock] = []
        let refusedAll = !done.isEmpty && done.allSatisfy { if case .refused = $0 { true } else { false } }
        if refusedAll { out.append(CoachBlock(.notice(done.count == 1 ? notMade : "Those changes weren't made."))) }
        let prose = reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prose.isEmpty { out.append(CoachBlock(.text(prose))) }
        for wire in reply.blocks {
            if let block = block(wire, journal: journal) { out.append(block) }
        }
        let rows = done.compactMap { if case .review(let item) = $0 { item } else { nil } }
        if !rows.isEmpty { out.append(CoachBlock(.review(heard: heard, items: rows))) }
        for outcome in done {
            switch outcome {
            case .applied(let words, let undo): out.append(CoachBlock(.receipt(words: words, undo: undo, refused: false)))
            case .confirm(let mealID, let label):
                if journal.meals.contains(where: { $0.id == mealID }) { out.append(CoachBlock(.meal(id: mealID))) }
                out.append(CoachBlock(.link(label: label, target: .flow(.mealEdit(id: mealID)), button: true)))
            case .refused(let words): out.append(CoachBlock(.receipt(words: words, undo: nil, refused: true)))
            case .planDay(let id, let day, let slots):
                out.append(
                    CoachBlock(.link(label: MealPlanning.label(day, slots: slots, journal: journal), target: .flow(.planDay(id: id)), button: true)))
            case .child(let id):
                out.append(CoachBlock(.link(label: "Look at the child's details", target: .flow(.planDay(id: id)), button: true)))
            case .review, .general: break
            }
        }
        let general = done.compactMap { if case .general(let action) = $0 { action } else { nil } }
        out += GeneralCoach.actions(general, settings: settings)
        guard !out.isEmpty else { return [CoachBlock(.gate(.failed(.other, messageID: messageID)))] }
        return Array(out.prefix(GeneralCoach.maxBlocks))
    }

    /// `meal` and `aim` as the phone draws them; any other block as the general coach does.
    static func block(_ wire: WireBlock, journal: JournalModel) -> CoachBlock? {
        let alt = wire.alt.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = alt.isEmpty ? nil : CoachBlock(.text(alt), id: wire.id)
        switch wire.type {
        case "meal":
            guard let id = wire.fields["meal"]?.string, journal.meals.contains(where: { $0.id == id }) else {
                return fallback
            }
            return CoachBlock(.meal(id: id), id: wire.id)
        case "aim":
            return CoachBlock(.aim, id: wire.id)
        case "mealDays":
            // The days asked for are held for the next turns; the prose and the day's card say the rest.
            return nil
        default:
            return GeneralCoach.block(wire, journal: journal)
        }
    }
}
