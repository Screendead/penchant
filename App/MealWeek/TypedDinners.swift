import Actions
import CoachPhone
import Engine
import Foundation
import Store

/// A dish's name typed in the slot picker, waiting for the coach to write its recipe. The plan cannot hold it
/// meanwhile: the frozen app refuses a meal without a recipe.
struct TypedDinner: Codable, Equatable, Identifiable, Sendable {
    var id: String
    var day: String
    var slot: String
    var name: String
    /// The slot held a dish when the name was typed, which the recipe replaces. False: a dish that lands in the slot
    /// another way first wins, and the name is dropped.
    var replaces: Bool
    var since: Date
    /// Why it was not added, in the plan checks' words; the row says "Not added" until the picker shows this.
    var refused: String?
}

/// The typed names not yet on the plan. Sealed: they are journal content.
@MainActor @Observable final class TypedDinners {
    private(set) var all: [TypedDinner]
    /// Set by the filler from the connection, for the Week row's words.
    var offline = false
    @ObservationIgnored private let file: SealedDeviceFile?

    init(file: SealedDeviceFile?) {
        self.file = file
        all = file?.read([TypedDinner].self) ?? []
    }

    /// One name a slot: a new one replaces any other for that slot.
    func add(_ name: String, day: DayKey, slot: String, replaces: Bool, at: Date) {
        let words = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard !words.isEmpty else { return }
        var next = all.filter { !($0.day == day.text && $0.slot == slot) }
        next.append(TypedDinner(id: UUID().uuidString, day: day.text, slot: slot, name: words, replaces: replaces, since: at))
        save(next)
    }

    func on(_ day: DayKey, slot: String) -> TypedDinner? { all.first { $0.day == day.text && $0.slot == slot } }

    /// Names still waiting for a recipe, oldest first.
    var waiting: [TypedDinner] { all.filter { $0.refused == nil } }

    func remove(_ id: String) { save(all.filter { $0.id != id }) }

    func refuse(_ id: String, _ words: String) {
        save(
            all.map { d in
                var d = d
                if d.id == id { d.refused = words }
                return d
            })
    }

    private func save(_ next: [TypedDinner]) {
        all = next
        file?.write(next)
    }
}

@MainActor enum TypedDinnerWords {
    static func ask(_ d: TypedDinner, day: DayKey, journal: JournalModel) -> String {
        "Plan \(d.slot) for \(journal.longDayWords(day)) (\(d.day)) as \(d.name): write its recipe."
    }

    static func noRecipe(_ name: String) -> String { "No recipe came back for \(name). Try it again." }
    static let notSaved = "That wasn't saved. Try it again."
}

/// Fills each typed name with a recipe from the coach, in the background: at once when online, else at the next
/// connection. The recipe passes the same plan checks as a coach-planned day before it joins the plan.
@MainActor final class TypedDinnerFiller {
    private weak var journal: JournalModel?
    private weak var coach: CoachCenter?
    private var filling = false

    static func attach(_ journal: JournalModel, _ coach: CoachCenter) {
        TypedDinnerFiller(journal: journal, coach: coach).start()
    }

    init(journal: JournalModel, coach: CoachCenter) {
        self.journal = journal
        self.coach = coach
    }

    func start() {
        track()
        guard let reach = coach?.reach else { return }
        Task { [weak self] in
            for await online in reach.changes() {
                guard let self, let journal = self.journal else { return }
                journal.typedDinners.offline = !online
                if online { self.fillWaiting() }
            }
        }
    }

    private func track() {
        guard let journal, let coach else { return }
        withObservationTracking {
            _ = journal.loaded
            _ = journal.typedDinners.all
            _ = coach.consent.record
        } onChange: { [self] in
            Task { @MainActor in self.track() }
        }
        fillWaiting()
    }

    private func fillWaiting() {
        guard !filling, let journal, journal.loaded, !journal.typedDinners.waiting.isEmpty else { return }
        filling = true
        Task {
            defer { filling = false }
            var tried: Set<String> = []
            while let journal = self.journal, let coach = self.coach, let next = journal.typedDinners.waiting.first(where: { !tried.contains($0.id) }) {
                tried.insert(next.id)
                guard await Self.fill(next, journal: journal, coach: coach) else { return }
            }
        }
    }

    /// False when the gate is shut or the call failed in a way worth trying again: the name stays waiting.
    static func fill(_ typed: TypedDinner, journal: JournalModel, coach: CoachCenter) async -> Bool {
        let dinners = journal.typedDinners
        guard let day = DayKey(parsing: typed.day), day >= journal.today else {
            dinners.remove(typed.id)
            return true
        }
        guard typed.replaces || slotMeal(day, typed.slot, journal: journal) == nil else {
            dinners.remove(typed.id)
            return true
        }
        guard await coach.gate(needs: [.food]) == .open, let consent = coach.consent.record else { return false }

        let text = TypedDinnerWords.ask(typed, day: day, journal: journal)
        let card = ContextCard(
            now: journal.clock(), timeZone: journal.timeZone.identifier, locale: journal.locale.identifier,
            units: (journal.locale.measurementSystem == .us ? MassUnits.pounds : .kilograms).rawValue,
            country: journal.locale.region?.identifier, areas: [])
        var parts: [String: AttachedPart] = [:]
        for name in FoodCoach.partNames { parts[name] = FoodCoach.part(name, journal: journal) }
        let input = TurnInput(ability: .talk, trigger: .planDay, text: text, card: card, parts: parts)
        let tools = HandlerTools { @MainActor [journal] call, areas, _ in await FoodCoach.lookUp(call, areas: areas, journal: journal) }

        var outcome: TurnOutcome?
        for await update in coach.client.run(input, consent: consent, tools: tools) {
            if case .finished(let done) = update { outcome = done }
        }
        guard let outcome else { return false }
        coach.allowance.band = outcome.band
        switch outcome.reason {
        case .offline, .stopped: return false
        case .ok: coach.recordRead(outcome.read, at: journal.clock())
        case .timeout, .busy, .enough, .noConsent, .areaMissing, .unverified, .apiError, .appCheck:
            coach.recordRead(outcome.read, at: journal.clock())
            return false
        default:
            coach.recordRead(outcome.read, at: journal.clock())
            dinners.refuse(typed.id, TypedDinnerWords.noRecipe(typed.name))
            return true
        }
        // Changed while the call ran: a newer name for the slot asks for itself.
        guard dinners.all.contains(where: { $0.id == typed.id }) else { return true }
        if let words = await save(outcome.reply, for: typed, day: day, journal: journal) {
            dinners.refuse(typed.id, words)
        } else {
            dinners.remove(typed.id)
        }
        return true
    }

    /// The coach's recipe on the plan under the typed name, through the plan checks a coach-planned day passes. Nil
    /// when it was saved; else why not, in words.
    static func save(_ reply: Reply?, for typed: TypedDinner, day: DayKey, journal: JournalModel) async -> String? {
        let aliases = CoachAliases(journal)
        let proposed = (reply?.actions ?? []).compactMap(aliases.realIDs).first { $0.tool == MealPlanEditMeal.id.rawValue }
        guard var input = proposed.flatMap({ FoodCoach.decode(MealPlanEditMeal.Input.self, $0.input) }) else {
            return TypedDinnerWords.noRecipe(typed.name)
        }
        input.day = typed.day
        input.slot = typed.slot
        input.dish.name = typed.name
        if typed.replaces {
            input.mealID = slotMeal(day, typed.slot, journal: journal)?.id
        } else {
            guard slotMeal(day, typed.slot, journal: journal) == nil else { return nil }
            input.mealID = nil
        }
        let box = PlanRefusalBox()
        let check = journal.planCheckInput()
        let receipt = await journal.runPlan(MealPlanEditMeal.self, input) { ctx in
            journal.foodContext(&ctx)
            ctx.mealPlanCheck = { plan, _, byHand, extras in
                var i = check
                i.byHand = byHand
                i.extras = extras
                let r = PlanCheck.refusal(plan, i)
                box.set(r)
                return r?.code
            }
        }
        switch receipt?.outcome {
        case .applied: return nil
        case .refused:
            return box.value.flatMap { PlanCheck.words($0, childName: { id in journal.children.first { $0.id == id }?.value.name }) }
                ?? receipt?.words ?? TypedDinnerWords.notSaved
        default: return TypedDinnerWords.notSaved
        }
    }

    /// The slot's dish a typed name replaces: the first that is neither leftovers nor a child's alone.
    static func slotMeal(_ day: DayKey, _ slot: String, journal: JournalModel) -> (planID: String, id: String)? {
        guard let plan = journal.mealPlan(weekOf: day), let mealSlot = MealSlot(rawValue: slot),
            let meal = plan.value.days.first(where: { $0.day == day.text })?.meals
                .first(where: { $0.slot == mealSlot && $0.leftover == nil && !$0.childOnly })
        else { return nil }
        return (plan.id, PlannedMealRef(week: plan.value.weekStart, day: day.text, slot: mealSlot, name: meal.name).id)
    }
}
