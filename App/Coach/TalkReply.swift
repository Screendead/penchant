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
        // The bar of something they did themselves stays up; the changes made here have their Undo in the reply.
        let theirs = journal.offer?.id
        let prose = reply.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !prose.isEmpty { out.append(CoachBlock(.text(prose))) }
        for wire in reply.blocks {
            if wire.type == "mealDays" { MealPlanning.days = days(of: wire) }
            if let block = GeneralCoach.block(wire, journal: journal) { out.append(block) }
        }

        let aliases = CoachAliases(journal)
        var settings: [ProposedAction] = []
        var plan: [MealPlanEditMeal.Input] = []
        // A week's grade is the message, then its praise; what was settled to give it comes under them.
        let first = [CoachGradeWeek.id.rawValue, CoachCommend.id.rawValue]
        let ordered = first.flatMap { id in reply.actions.filter { $0.tool == id } } + reply.actions.filter { !first.contains($0.tool) }
        let settled = settled(ordered, heard: heard, journal: journal)
        // The words were written on the coach's own figures: where a saved food's stood instead, the meal's row says them.
        if settled.moved { out = withoutFigures(out) }
        let actions = settled.actions.map { ($0.tool, aliases.realIDs($0)) }
        let weeks = PlanWatch(actions.compactMap(\.1), journal)
        let shown = refs(journal)
        var taken: Set<String> = []
        for (tool, real) in actions {
            guard let action = real.map({ standing($0, shown: shown, journal) }) else {
                out.append(refused(unknownName(tool)))
                continue
            }
            switch action.tool {
            case "setting.set", "reminders.allOff": settings.append(action)
            case MealLog.id.rawValue:
                if let input = FoodCoach.decode(MealLog.Input.self, action.input) {
                    out += await PhoneTier.saved(
                        FoodCoach.review(.meal(input), line: FoodCoach.mealLine(input, journal: journal)), via: .coach, heard: heard, taken: &taken,
                        journal: journal)
                } else {
                    out.append(refused(notMade))
                }
            case EntryLog.id.rawValue:
                if let input = FoodCoach.decode(EntryLog.Input.self, action.input),
                    let once = await PhoneTier.joined(input, via: .coach, heard: heard, taken: &taken, journal: journal)
                {
                    out += once
                } else {
                    out.append(await apply(action, journal: journal))
                }
            case MealPlanEditMeal.id.rawValue:
                if let input = FoodCoach.decode(MealPlanEditMeal.Input.self, action.input) { plan.append(input) } else { out.append(refused(notMade)) }
            // Written on the photo's own page: no row in the conversation.
            case PhotoNote.id.rawValue: _ = await apply(action, journal: journal)
            // Given along with something else to a week that has its grade: the grade that stands is no news.
            case CoachGradeWeek.id.rawValue where actions.count > 1:
                let block = await apply(action, journal: journal)
                if case .receipt(_, _, true) = block.kind { break }
                out.append(block)
            // A breach decision belongs to the session under way, never to the conversation.
            case "session.decide": out.append(refused(notMade))
            default: out.append(await apply(action, journal: journal))
            }
        }
        if let card = weeks.card(journal) ?? sessionToday(heard, reply, journal) {
            out.removeAll { if case .planPreview = $0.kind { true } else { $0.kind == card.kind } }
            out.append(card)
        }
        if !settings.isEmpty { out += GeneralCoach.actions(settings, settings: context.settings) }
        // The server holds a turn to one day; the phone takes the first day it names.
        if let day = plan.first.flatMap({ DayKey(parsing: $0.day) }) {
            let inputs = plan.filter { $0.day == day.text }
            out.append(
                CoachBlock(
                    .link(
                        label: MealPlanning.label(day, slots: inputs.map(\.slot), journal: journal),
                        target: .flow(.planDay(id: MealPlanning.hold(.day(day, inputs)))), button: true)))
        }
        if journal.offer?.id != theirs { journal.dismissOffer() }
        guard !out.isEmpty else { return [CoachBlock(.gate(.failed(.other, messageID: messageID)))] }
        return Array(out.prefix(maxBlocks))
    }

    /// The days a `mealDays` block lists: held for the next turns; the day's card and the prose say the rest. Just the
    /// one day the phone asked for, out of a plan under way, leaves the others standing.
    private static func days(of wire: WireBlock) -> [DayKey]? {
        let days = (wire.fields["days"]?.array ?? []).compactMap { $0.string.flatMap(DayKey.init(parsing:)) }
        if days.isEmpty { return MealPlanning.days }
        if days.count == 1, let going = MealPlanning.days, going.contains(days[0]) { return going }
        return days
    }

    /// The reply's meals with every saved food at its own figures and size, whatever the coach gave them, and each thing
    /// counted: by its food's word or the coach's, else by what it holds; `moved` when that changed a figure.
    static func settled(_ actions: [ProposedAction], heard: String, journal: JournalModel) -> (actions: [ProposedAction], moved: Bool) {
        let foods = journal.savedFoods(with: actions.filter { $0.tool == FoodSave.id.rawValue }.compactMap { FoodCoach.decode(FoodSave.Input.self, $0.input) })
        var out = actions, moved = false
        let logs = actions.indices.filter { actions[$0].tool == MealLog.id.rawValue }
        let read = logs.map { FoodCoach.decode(MealLog.Input.self, actions[$0].input) }
        for (n, items) in foods.settle(read.map { $0?.items ?? [] }, heard: heard).enumerated() {
            guard var input = read[n] else { continue }
            // "For lunch", said at noon: what they had is never later than now.
            let now = journal.timeWords(journal.clock())
            if input.day == journal.today.text, let time = input.time, time > now { input.time = now }
            moved = moved || foods.moved(input.items, items)
            input.items = items.map { $0.counts == nil ? journal.counted($0) : $0 }
            // One thing goes by its own name, not by how it was asked for ("same again").
            if items.count == 1 { input.text = items[0].name }
            out[logs[n]].input = FoodCoach.wire(input) ?? actions[logs[n]].input
        }
        for i in actions.indices where actions[i].tool == MealFix.id.rawValue {
            guard var fix = FoodCoach.decode(MealFix.Input.self, actions[i].input), let items = fix.items else { continue }
            let was = journal.meals.first { $0.id == fix.mealId }?.meal.items ?? []
            fix.items = foods.settle([items], heard: heard, was: was)[0]
            moved = moved || foods.moved(items, fix.items!)
            out[i].input = FoodCoach.wire(fix) ?? actions[i].input
        }
        return (out, moved)
    }

    /// The words without a sentence that gives a figure.
    private static func withoutFigures(_ blocks: [CoachBlock]) -> [CoachBlock] {
        blocks.compactMap { block in
            guard case .text(let words) = block.kind else { return block }
            let sentences = words.replacingOccurrences(of: #"(?<=[.?!])\s+"#, with: "\u{1}", options: .regularExpression).split(separator: "\u{1}")
            let left = sentences.filter { !$0.contains(where: \.isNumber) }.joined(separator: " ")
            return left.isEmpty ? nil : CoachBlock(.text(left), id: block.id)
        }
    }

    static func refused(_ words: String) -> CoachBlock { CoachBlock(.receipt(words: words, undo: nil, refused: true)) }

    /// A proposal naming someone the coach was never shown is refused `shape`, in the action's own words.
    static func unknownName(_ tool: String) -> String {
        (tool.hasPrefix("child.") ? ChildDraft.words(.shape) : MealPlanSetCook.words(.shape)) ?? notMade
    }

    // MARK: One action

    /// `apply`, and under a change to the plan the card of what it changed.
    static func run(_ action: ProposedAction, journal: JournalModel, confirmed: Bool = false) async -> [CoachBlock] {
        let weeks = PlanWatch([action], journal)
        let done = await apply(action, journal: journal, confirmed: confirmed)
        return [done] + [weeks.card(journal)].compactMap { $0 }
    }

    /// `confirmed`: the person tapped its card. While the coach runs the plan, a week it writes needs no tap.
    static func apply(_ action: ProposedAction, journal: JournalModel, confirmed: Bool = false) async -> CoachBlock {
        let now = confirmed || action.tool == PlanSetWeek.id.rawValue && journal.coachState.runsPlan
        let before = Standing(journal)
        let receipt: ActionReceipt
        do {
            receipt = try await journal.runner.run(
                tool: action.tool, input: try JSONEncoder().encode(action.input), ctx: journal.context(via: .coach), confirmed: now)
        } catch {
            return refused(error as? ShelfError == .notReached ? "Not saved. Your household needs a connection for this." : notSaved)
        }
        switch receipt.outcome {
        case .refused: return refused(receipt.words)
        case .needsConfirm: return await waiting(action, summary: receipt.words, journal: journal)
        case .applied:
            journal.refreshWhole(receipt.refs)
            if action.tool.hasPrefix("marker.") || action.tool.hasPrefix("callIt.") { await journal.patterns?.loadRecords() }
            await before.moved(by: receipt.refs, journal)
            for ref in receipt.refs where action.tool == PhotoDelete.id.rawValue && ref.collection == .coachPhotos { journal.photos.deleted(ref.id) }
            let words = switch action.tool {
            case IntakeAnswerSave.id.rawValue: ProposalWords.noted(action.input)
            case MoodNew.id.rawValue: ProposalWords.felt(action.input, receipt.words)
            default: receipt.words
            }
            return CoachBlock(.receipt(words: words, undo: receipt.undo?.id, refused: false), change: page(of: action), did: action)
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
        case "session" where PlanChange.onLog.contains(action.tool):
            return (action.input["logID"] ?? action.input["logId"])?.string.map { .route(.sessionLog(id: $0)) }
        case "photo": return .route(.photos)
        case "child": return .route(action.input["childId"]?.string.map { .child(id: $0) } ?? .children)
        case "spend": return .route(.shopping)
        case "coach" where [CoachRemember.id, CoachForget.id, CoachAskQuestion.id].contains(where: { $0.rawValue == action.tool }), "reminder":
            return .route(.trainingAbout)
        case "plan", "session", "commitment": return .route(.trainingPlan)
        case "owed", "workout": return .route(.trainingProgress)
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

    /// The weeks a reply's actions touch, held as they stood before it.
    @MainActor private struct PlanWatch {
        private let before: [DayKey: [PlanChange.Planned]]
        /// The days each week's session changes name; no value for a week written whole.
        private var days: [DayKey: Set<DayKey>] = [:]
        private var written: Set<DayKey> = []

        init(_ actions: [ProposedAction], _ journal: JournalModel) {
            for touched in actions.compactMap({ PlanChange.touched($0, today: journal.today) }) {
                for week in touched.weeks {
                    if let days = touched.days { self.days[week, default: []].formUnion(days) } else { written.insert(week) }
                }
            }
            before = Dictionary(uniqueKeysWithValues: written.union(days.keys).map { ($0, PlanChange.ahead($0, journal)) })
        }

        /// The session a change put on today, ready to start; else the first week changed, marked; a week new from end
        /// to end has nothing to mark. Nil when the plan stands as it did.
        func card(_ journal: JournalModel) -> CoachBlock? {
            let weeks = before.keys.sorted().compactMap { week -> (start: DayKey, sessions: [PlanChange.Session])? in
                let now = PlanChange.ahead(week, journal)
                let changed = PlanChange.between(before[week] ?? [], now, days: written.contains(week) ? nil : days[week], journal: journal)
                return written.contains(week) && changed.filter { !$0.gone }.count == now.count ? nil : (week, changed)
            }
            if written.isEmpty, let landed = weeks.flatMap(\.sessions).first(where: { $0.day == journal.today.text && ($0.added || $0.wasDay != nil) }),
                let ref = TalkReply.ref(today: landed.title, journal)
            {
                return CoachBlock(.sessionPreview(ref: ref))
            }
            if let card = PlanChange.card(weeks) { return CoachBlock(.planPreview(weekStart: card.start), plan: card.change) }
            let new = written.sorted().first { week in
                !PlanChange.between(before[week] ?? [], PlanChange.ahead(week, journal), journal: journal).isEmpty
            }
            return new.map { CoachBlock(.planPreview(weekStart: $0)) }
        }
    }

    private static func refs(_ journal: JournalModel) -> [String] { journal.scheduled(count: 14).compactMap(\.ref) }

    /// A week written again numbers its sessions afresh, and the coach still names them as it was `shown` them: a later
    /// change in the same reply means the session now in that one's place on its day.
    private static func standing(_ action: ProposedAction, shown: [String], _ journal: JournalModel) -> ProposedAction {
        guard case .object(var fields) = action.input, let ref = fields["session"]?.string else { return action }
        let now = refs(journal)
        let day = { (ref: String) in ref.prefix(10) }
        guard !now.contains(ref), let place = shown.filter({ day($0) == day(ref) }).firstIndex(of: ref),
            let meant = now.filter({ day($0) == day(ref) }).prefix(place + 1).last
        else { return action }
        fields["session"] = .string(meant)
        return ProposedAction(tool: action.tool, input: .object(fields))
    }

    /// Today's session still to do: the one called `title`, else the first.
    fileprivate static func ref(today title: String? = nil, _ journal: JournalModel) -> String? {
        journal.scheduled().first {
            journal.days.day(containing: $0.at) == journal.today && $0.ref != nil && (title == nil || $0.plan.title == title)
        }?.ref ?? nil
    }

    /// Asked for today's session, the reply shows that one with its Start, whatever of the week it carried.
    private static func sessionToday(_ heard: String, _ reply: Reply, _ journal: JournalModel) -> CoachBlock? {
        let said = Set(PhoneTier.words(heard.lowercased()))
        guard reply.actions.isEmpty, !said.isDisjoint(with: ["today", "today's", "todays"]),
            !said.isDisjoint(with: ["session", "sessions", "workout", "training", "train"])
        else { return nil }
        return ref(journal).map { CoachBlock(.sessionPreview(ref: $0)) }
    }

    // MARK: Waiting for a tap

    static func waiting(_ action: ProposedAction, summary: String, journal: JournalModel) async -> CoachBlock {
        let (line, button) = await ProposalWords.card(action, summary: summary, journal: journal)
        return CoachBlock(.confirm(.action(ActionProposal(action: action, line: line, button: button))))
    }
}
