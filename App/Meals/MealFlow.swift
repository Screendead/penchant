import Actions
import Engine
import Kit
import Store
import SwiftUI

/// Log › A meal: what, how much, check and save. Nothing is written before Save. A typed line becomes one meal per
/// time named; `editing` opens the check page on a saved meal, with Delete. Each thing in a meal opens a page for its
/// amount, or to take it out.
struct MealFlow: View {
    enum Step: Hashable {
        case what, label, much, check
        /// The coach is reading the typed line for its figures.
        case asking
        /// One thing of the draft at `draft`, or something to add to it.
        case item(draft: Int, item: Int)
        case add(draft: Int)
    }

    var day: DayKey? = nil
    var editing: String? = nil
    /// The entry already logged that this food is.
    var entryID: String? = nil
    /// Back to the camera, when the label reader opened this on what it read.
    var readAgain: (() -> Void)? = nil

    @State private var step: Step
    @State private var typed = ""
    @State private var drafts: [FoodMatcher.Draft] = []
    /// The one-tap or label pick the "how much" page scales.
    @State private var picked: FoodMatcher.Draft?
    @State private var servings: Double = 1
    /// The check page holds a label's food, so its amount is set there.
    @State private var fromLabel = false
    /// The label read, which is kept as a saved food with the meal.
    @State private var labelled: LabelResult?
    @State private var labelName = ""
    @State private var time: Date?
    @State private var saving = false
    /// The thing on its own page as it was when the page opened: every amount scales from it, so none is rounded twice.
    @State private var base: MealItemInput?
    @State private var adding = ""
    /// What else the typed line held, saved with the meals: a coffee that is a habit's.
    @State private var others: [ReviewItem] = []
    @State private var asking: Task<Void, Never>?
    @State private var trouble: String?
    @FocusState private var typing: Bool
    @State private var loaded = false
    /// The meal edited, where it is from before the days the journal holds open.
    @State private var older: Meal?
    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @Environment(\.look) private var look
    @Environment(AppModel.self) private var app: AppModel?
    @Environment(CoachCenter.self) private var coach: CoachCenter?

    init(day: DayKey) {
        self.day = day
        _step = State(initialValue: .what)
    }

    init(editing: String) {
        self.editing = editing
        _step = State(initialValue: .check)
    }

    init(forEntry id: String) {
        entryID = id
        _step = State(initialValue: .what)
    }

    /// Opens on the check page with the food a label gave, from the label reader.
    init(day: DayKey, label: LabelResult, back: @escaping () -> Void) {
        self.day = day
        readAgain = back
        _step = State(initialValue: .check)
        _picked = State(initialValue: Self.draft(label))
        _labelled = State(initialValue: label)
        _fromLabel = State(initialValue: true)
    }

    /// Opens on the check page with `line` as typed, for renders.
    init(day: DayKey, typed line: String) {
        self.day = day
        _step = State(initialValue: .check)
        _typed = State(initialValue: line)
    }

    private var editingMeal: (id: String, meal: Meal)? { editing.flatMap { id in journal.meals.first { $0.id == id } ?? older.map { (id, $0) } } }
    private var theDay: DayKey { day ?? entryID.flatMap(journal.entry).map { journal.days.day(containing: $0.createdAt.date) } ?? editingMeal.flatMap { DayKey(parsing: $0.meal.day) } ?? journal.today }
    private var matcher: FoodMatcher {
        FoodMatcher(foods: journal.coachState.foods, meals: journal.meals.map(\.meal)) { food in
            let had = journal.usualAmount(of: food)
            return food.amountOf(had.amount, had.unit) ?? 100
        }
    }
    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    var body: some View {
        FlowSteps(step) { step in
            switch step {
            case .what: whatPage
            case .label: LabelFlow(target: .meal(day: theDay), back: { self.step = .what }, done: { take($0) })
            case .much: muchPage
            case .check: checkPage
            case .asking: askingPage
            case .item(let d, let i): itemPage(d, i)
            case .add(let d): addPage(d)
            }
        }
        .onAppear(perform: load)
        .task {
            guard let editing, editingMeal == nil else { return }
            older = await journal.record(.meals, byID: editing)?.opened.flatMap { Meal.read(.object($0)) }
            loaded = false
            load()
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let meal = editingMeal?.meal {
            drafts = [
                FoodMatcher.Draft(id: 0, text: meal.text, time: meal.time, items: meal.items.map(MealItemInput.init), unmatched: [])
            ]
        } else if !typed.isEmpty {
            drafts = matcher.drafts(typed)
        } else if fromLabel {
            scale()
        }
    }

    // MARK: What

    /// Every saved food and each recent meal of several things, last had first; a tap logs it as it was last had.
    private var choices: [FoodChoice] {
        let foods = journal.coachState.foods.reversed().map { food in
            let had = journal.usualAmount(of: food)
            var row = journal.choice(had) { if let item = had.item { log(food.name, [MealItemInput(item)]) } }
            row.amount = { if let item = had.item { open(food.name, [MealItemInput(item)]) } }
            return (at: journal.derived.lastHad.value[food.key]?.at, choice: row)
        }
        var seen: Set<String> = [], meals: [(at: Int64?, choice: FoodChoice)] = []
        for (id, meal) in journal.meals.reversed() where meals.count < 12 {
            guard let day = DayKey(parsing: meal.day), day >= journal.today.adding(days: -14) else { continue }
            guard !meal.items.isEmpty, meal.items.count > 1 || !meal.items[0].saved, seen.insert(meal.text.lowercased()).inserted else { continue }
            let items = meal.items.map { journal.savedFoods.again(MealItemInput($0)) }
            meals.append((meal.atMs, FoodChoice(
                id: "meal-\(id)", name: meal.text, detail: "\(asBefore(meal, day)) · \(MealWords.figures(items, journal: journal))",
                counts: items.flatMap { journal.counted($0).counts ?? [] }.map(\.habitId).reduce(into: []) { if !$0.contains($1) { $0.append($1) } },
                act: { log(meal.text, items) }, amount: { open(meal.text, items) })))
        }
        return journal.byLast(meals + foods)
    }

    /// "as this morning", "as yesterday", "as on 5 Dec".
    private func asBefore(_ meal: Meal, _ day: DayKey) -> String {
        if day == journal.today.adding(days: -1) { return "as yesterday" }
        guard day == journal.today else { return "as on \(journal.dayWords(day, weekday: false))" }
        guard let hour = meal.time.flatMap({ Int($0.prefix(2)) }) else { return "as earlier today" }
        return hour < 12 ? "as this morning" : hour < 18 ? "as this afternoon" : "as this evening"
    }

    /// Had again, in one tap: now, or on a past day at its usual time.
    private func log(_ text: String, _ items: [MealItemInput]) {
        guard !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            let input = MealLog.Input(day: theDay.text, time: journal.timeWords(pickedTime), text: text, items: items.map(journal.counted))
            if await journal.run(MealLog.self, input)?.outcome == .applied { navigator.endFlow() }
        }
    }

    private func open(_ text: String, _ items: [MealItemInput]) {
        picked = FoodMatcher.Draft(id: 0, text: text, time: nil, items: items, unmatched: [])
        servings = 1
        fromLabel = false
        step = .much
    }

    private var whatPage: some View {
        let line = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        let next = {
            picked = nil
            fromLabel = false
            others = []
            drafts = matcher.drafts(line)
            guard drafts.contains(where: { !$0.unmatched.isEmpty }) else { return step = .check }
            ask(line) { rows in
                drafts = rows.compactMap(CoachMeal.meal).enumerated().map { n, meal in
                    FoodMatcher.Draft(id: n, text: meal.text, time: meal.time, items: meal.items, unmatched: [])
                }
                others = rows.compactMap { CoachMeal.other($0, journal: journal) }
            }
        }
        return FlowPage(
            "What did you eat?", eyebrow: theDay == journal.today ? nil : journal.longDayWords(theDay), leave: leave,
            primary: line.isEmpty ? nil : FlowAction("Next", action: next), secondary: FlowAction("Read a label") { step = .label }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                KitField("Search, or porridge at 8", text: $typed).submitLabel(.next).onSubmit { if !line.isEmpty { next() } }
                if line.isEmpty {
                    QuietButton("Send your coach a photo", ink: .text) {
                        navigator.endFlow()
                        navigator.openCoach(.photo)
                    }
                }
                // An entry's food is picked on its own page, which this one follows.
                if entryID == nil { FoodRows(choices: choices, search: line).disabled(saving) }
            }
        }
    }

    /// Asks the coach for what this phone has no figures for, where it may; the check page follows either way.
    private func ask(_ line: String, then take: @escaping ([ReviewItem]) -> Void) {
        trouble = nil
        guard let coach, coach.consent.record != nil, let settings = app?.settings else { return step = .check }
        step = .asking
        asking = Task {
            let read = await CoachMeal.read(
                line, coach: coach, context: PhoneTierContext(journal: journal, settings: settings, navigator: navigator))
            guard !Task.isCancelled else { return }
            switch read {
            case .success(let rows): take(rows)
            case .failure(let failure): trouble = CoachMeal.words(failure)
            }
            step = .check
        }
    }

    /// A meal saved in words alone gets its figures.
    private func workOut(_ n: Int) {
        ask(drafts[n].text) { rows in
            if drafts.indices.contains(n) { drafts[n].items = rows.compactMap(CoachMeal.meal).flatMap(\.items) }
        }
    }

    private var askingPage: some View {
        FlowPage(
            "What did you eat?", lead: !adding.isEmpty ? adding : !typed.isEmpty ? typed : drafts.first?.text, leave: leave
        ) {
            LensWorking(word: "Reading") {
                asking?.cancel()
                step = .check
            }
        }
    }

    /// The label's food, one of it: a can whole, else its serving, else 100 g.
    private static func draft(_ result: LabelResult) -> FoodMatcher.Draft {
        let read = result.fields.food(name: result.fields.name ?? "")
        let whole = read.serving ?? read.figures.basis
        var item = MealItemInput(
            name: read.name, amount: whole, unit: read.figures.unit, est: false,
            nutrients: read.figures.nutrients.mapValues { Nutrients.figure($0 * whole / read.figures.basis) }, food: true)
        // A panel whose serving is not weighed is one serving, and nothing to keep.
        if read.figures.unit.isEmpty { (item.amount, item.unit, item.food) = (1, "serving", nil) }
        return FoodMatcher.Draft(id: 0, text: read.name, time: nil, items: [item], unmatched: [])
    }

    private func take(_ result: LabelResult) {
        picked = Self.draft(result)
        servings = 1
        labelled = result
        fromLabel = true
        scale()
        step = .check
    }

    /// The meal to check: `picked` at the amount chosen, its time kept.
    private func scale() {
        guard let p = picked else { return }
        drafts = [
            FoodMatcher.Draft(
                id: 0, text: p.text, time: drafts.first?.time ?? journal.timeWords(pickedTime),
                items: p.items.map { scaled($0, by: servings) }, unmatched: [])
        ]
    }

    /// The label food's name, where none was read, and its amount.
    @ViewBuilder private var labelAmount: some View {
        if let one = picked?.items.first {
            let weighed = one.unit != "serving", amount = one.amount * servings
            VStack(spacing: Space.xl) {
                KitField("What is it called?", text: $labelName)
                AmountStepper(
                    value: Binding(get: { amount }, set: { servings = $0 / one.amount }), unit: weighed || amount == 1 ? one.unit : "servings",
                    in: weighed ? 1...2000 : 0.25...20, step: weighed ? 5 : 0.5, text: { journal.number($0) })
            }
            .onAppear { if labelName.isEmpty { labelName = picked?.text ?? "" } }
        }
    }

    private var labelTitle: String { String(labelName.trimmingCharacters(in: .whitespacesAndNewlines).prefix(60)) }

    /// Keeps the label's food, so that next time only how much of it is asked, and names the meal by it.
    private func keepLabel() async -> UndoToken? {
        guard fromLabel, let labelled, drafts.first?.items.first != nil else { return nil }
        drafts[0].text = labelTitle
        drafts[0].items[0].name = labelTitle
        guard drafts[0].items[0].food == true else { return nil }
        let kept = await journal.quietly(FoodSave.self, labelled.fields.food(name: labelTitle))
        if kept?.outcome != .applied { drafts[0].items[0].food = nil }
        return kept?.undo
    }

    // MARK: How much

    private var now: Date { journal.clock() }
    private var pickedTime: Date {
        if let time { return time }
        return theDay == journal.today ? now : journal.days.start(of: theDay).addingTimeInterval(13 * 3600)
    }

    private var muchPage: some View {
        FlowPage(
            picked?.text ?? "How much?", back: { step = .what }, leave: leave,
            primary: FlowAction("Next") {
                drafts = []
                scale()
                step = .check
            }
        ) {
            VStack(spacing: Space.xxxl) {
                if let one = picked?.items.first, picked?.items.count == 1 {
                    let weighed = one.unit == "g" || one.unit == "ml", amount = one.amount * servings
                    AmountStepper(
                        value: Binding(get: { amount }, set: { servings = $0 / one.amount }), unit: weighed || amount == 1 ? one.unit : one.unit + "s",
                        in: weighed ? 1...max(2000, one.amount) : 0.25...max(20, one.amount), step: weighed ? 5 : 0.5, text: { journal.number($0) })
                } else {
                    AmountStepper(
                        value: $servings, unit: servings == 1 ? "serving" : "servings", in: 0.5...10, step: 0.5,
                        text: { journal.number($0) })
                }
                HStack(spacing: Space.s) {
                    Text("At").type(TypeScale.bodyL, .muted)
                    TimePill(label: "At", minutes: journal.minutes(of: Binding(get: { pickedTime }, set: { time = $0 })))
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func scaled(_ i: MealItemInput, by n: Double) -> MealItemInput {
        var out = i
        out.amount = Nutrients.figure(i.amount * n)
        out.nutrients = i.nutrients?.mapValues { Nutrients.figure($0 * n) }
        out.counts = i.counts?.map { MealCountInput(habitId: $0.habitId, quantity: ($0.quantity * n * 100).rounded() / 100, tags: $0.tags, note: $0.note) }
        return out
    }

    // MARK: Check and save

    private var checkTitle: String {
        if editing != nil { return drafts.first?.text ?? "" }
        return drafts.count > 1 ? "\(drafts.count) meals" : "Save this meal?"
    }

    @ViewBuilder private var checkPage: some View {
        if editing != nil && editingMeal == nil {
            FlowPage("That meal isn't there any more", leave: leave, primary: FlowAction("Close") { navigator.endFlow() })
        } else {
            FlowPage(
                checkTitle, eyebrow: journal.dayWords(theDay),
                back: editing != nil ? nil : fromLabel ? readAgain ?? { step = .label } : { step = picked == nil ? .what : .much },
                leave: leave,
                primary: FlowAction(drafts.count > 1 ? "Save \(drafts.count)" : "Save", enabled: !saving && !drafts.isEmpty && (!fromLabel || !labelTitle.isEmpty)) {
                    Task { await save() }
                },
                secondary: editing == nil ? nil : FlowAction("Delete", ink: .danger) { Task { await delete() } }
            ) {
                VStack(alignment: .leading, spacing: Space.xxl) {
                    ForEach(Array($drafts.enumerated()), id: \.element.id) { n, $d in
                        MealCheckRow(
                            draft: $d, day: theDay, titled: editing == nil, single: drafts.count == 1,
                            workOut: d.items.isEmpty && coach?.consent.record != nil && trouble == nil ? { workOut(n) } : nil
                        ) {
                            adding = ""
                            step = .add(draft: n)
                        } open: { i in
                            base = d.items[i]
                            step = .item(draft: n, item: i)
                        }
                    }
                    ForEach(others) { row in
                        HStack(spacing: Space.s) {
                            if case .entry(let entry) = row.kind { HabitDot(slot: journal.slot(of: entry.habitId), diameter: 12) }
                            Text(journal.words(row).receipt).type(TypeScale.bodyL).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if let trouble { Text(trouble).type(TypeScale.body, .muted) }
                    if fromLabel { labelAmount.onChange(of: servings) { scale() } }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    /// One thing's amount on the ruler, its figures following it.
    @ViewBuilder private func itemPage(_ d: Int, _ i: Int) -> some View {
        if let base, drafts.indices.contains(d), drafts[d].items.indices.contains(i) {
            let item = drafts[d].items[i]
            let weighed = item.unit == "g" || item.unit == "ml"
            let amount = Binding(
                get: { item.amount }, set: { drafts[d].items[i] = scaled(base, by: $0 / max(base.amount, .ulpOfOne)) })
            FlowPage(
                item.name, back: { step = .check },
                primary: FlowAction("Done") { step = .check },
                secondary: FlowAction("Take it out", ink: .danger) {
                    step = .check
                    drafts[d].items.remove(at: i)
                }
            ) {
                VStack(spacing: Space.xl) {
                    if weighed {
                        AmountStepper(value: amount, unit: item.unit, in: 1...2000, step: 5, text: { journal.number($0.rounded()) })
                    } else {
                        AmountStepper(
                            value: amount, unit: item.amount == 1 ? item.unit : item.unit + "s", in: 0.25...20, step: 0.25,
                            text: { journal.number($0) })
                    }
                    FigureRows(item: item)
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            Color.clear.onAppear { step = .check }
        }
    }

    private func addPage(_ d: Int) -> some View {
        let line = adding.trimmingCharacters(in: .whitespacesAndNewlines)
        let add = { (items: [MealItemInput]) in
            if drafts.indices.contains(d) { drafts[d].items += items }
            step = .check
        }
        let typedOne = {
            let found = matcher.drafts(line).flatMap(\.items)
            guard found.isEmpty else { return add(found) }
            let plain = [MealItemInput(name: String(line.prefix(60)), amount: 1, unit: "serving")]
            add(plain)
            ask(line) { rows in
                guard drafts.indices.contains(d) else { return }
                drafts[d].items.removeLast()
                drafts[d].items += rows.compactMap(CoachMeal.meal).flatMap(\.items)
            }
        }
        return FlowPage(
            "Add what?", back: { step = .check }, primary: line.isEmpty ? nil : FlowAction("Add", action: typedOne)
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                KitField("A yoghurt", text: $adding).submitLabel(.done).focused($typing).onSubmit { if !line.isEmpty { typedOne() } }
                    // With nothing to pick from, typing is all there is to do.
                    .onAppear { typing = journal.coachState.foods.isEmpty }
                FoodRows(choices: journal.savedChoices { had in add([had.item.map(MealItemInput.init)].compactMap(\.self)) }, search: line)
            }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        if let id = editing, let draft = drafts.first {
            let before = editingMeal?.meal.items.map(MealItemInput.init)
            let input = MealFix.Input(mealId: id, time: draft.time, text: draft.text, items: draft.items == before ? nil : draft.items)
            if await journal.run(MealFix.self, input, confirmed: true)?.outcome == .applied { navigator.endFlow() }
            return
        }
        let kept = await keepLabel()
        var left: [FoodMatcher.Draft] = []
        for d in drafts {
            var input = MealLog.Input(
                day: theDay.text, time: d.time ?? journal.timeWords(pickedTime), text: d.text, items: d.items.map(journal.counted))
            if let entryID, let entry = journal.entry(entryID) {
                input.entryId = entryID
                input.time = journal.timeWords(entry.createdAt.date)
                // Its first thing is the entry's own, whatever it counts as.
                input.items[0].counts = nil
            }
            if await journal.run(MealLog.self, input)?.outcome != .applied { left.append(d) }
        }
        if !others.isEmpty {
            _ = await PhoneTier.save(others, spoken: false, journal: journal)
            others = []
        }
        // A refused meal stays on the page, its refusal in the bar; the rest are saved.
        drafts = left
        if left.isEmpty { journal.alsoUndoes(kept) }
        if left.isEmpty { navigator.endFlow() }
    }

    private func delete() async {
        guard let id = editing else { return }
        saving = true
        defer { saving = false }
        if await journal.run(MealDelete.self, .init(mealId: id), confirmed: true)?.outcome == .applied {
            navigator.endFlow()
        }
    }
}

/// Every figure known of one food, for the amount it is; what it has none of is left out.
private struct FigureRows: View {
    let item: MealItemInput
    @Environment(JournalModel.self) private var journal

    var body: some View {
        let known = NutrientNames.order.filter { (item.nutrients?[$0.rawValue] ?? 0) > 0 }
        if known.isEmpty {
            Text(MealWords.figures([item], journal: journal)).type(TypeScale.bodyL, .muted)
        } else {
            VStack(spacing: Space.m) {
                ForEach(known, id: \.self) { n in
                    HStack {
                        Text(NutrientNames.name(n)).type(TypeScale.bodyL)
                        Spacer(minLength: Space.m)
                        Text(figure(n)).type(TypeScale.bodyL, .muted)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    /// "~33 g", with a tenth under ten.
    private func figure(_ n: Nutrient) -> String {
        let v = item.nutrients?[n.rawValue] ?? 0
        return "\(item.est != false ? "~" : "")\(journal.number(v < 10 ? (v * 10).rounded() / 10 : v.rounded())) \(NutrientNames.unit(n))"
    }
}

/// One meal on the check page: its words, its time to change, its figures, and each thing in it.
private struct MealCheckRow: View {
    @Binding var draft: FoodMatcher.Draft
    let day: DayKey
    /// False where the page's title is already the meal's words.
    let titled: Bool
    /// The only meal on the page shows its things; several show their figures alone.
    let single: Bool
    /// Nil where the figures are known, or nobody can be asked for them.
    let workOut: (() -> Void)?
    let add: () -> Void
    let open: (Int) -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(alignment: .center) {
                Text(titled ? draft.text : MealWords.figures(draft.items, journal: journal)).type(TypeScale.bodyL, .text)
                Spacer(minLength: Space.m)
                TimePill(label: "Time", minutes: journal.minutes(of: time))
            }
            if titled { Text(MealWords.figures(draft.items, journal: journal)).type(TypeScale.body, .muted) }
            if let counts = journal.countWords(draft.items) { Text(counts).type(TypeScale.body, .muted) }
            if let workOut { QuietButton("Work out the figures", ink: .text, action: workOut) }
            if single {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(draft.items.enumerated()), id: \.offset) { i, item in
                        LinkRow(item.name, value: amount(item)) { open(i) }
                    }
                }
                .padding(.top, Space.xs)
                AddButton("Add something", action: add)
            }
        }
    }

    /// "1.5 servings", "200 g".
    private func amount(_ item: MealItemInput) -> String {
        let plural = ["serving", "pack"].contains(item.unit) && item.amount != 1
        return "\(journal.number(item.amount)) \(item.unit)\(plural ? "s" : "")"
    }

    private var time: Binding<Date> {
        Binding(
            get: {
                let minutes = draft.time.flatMap(FoodMatcher.minutes) ?? journal.days.clockMinutes(of: journal.clock())
                return journal.days.start(of: day).addingTimeInterval(Double(minutes) * 60)
            },
            set: { draft.time = journal.timeWords($0) })
    }
}

enum MealWords {
    /// "~250 ml", for one thing weighed or measured.
    @MainActor static func size(_ items: [MealItemInput], journal: JournalModel) -> String? {
        guard items.count == 1, let item = items.first, ["g", "ml"].contains(item.unit) else { return nil }
        return "\(item.est != false ? "~" : "")\(journal.number(item.amount.rounded())) \(item.unit)"
    }

    /// "520 kcal · 31 g protein", with the caffeine where there is any, "~" before a figure with an estimate in it, or that the
    /// figures are not known. A drink's "0 g protein" says nothing.
    @MainActor static func figures(_ items: [MealItemInput], journal: JournalModel) -> String {
        func total(_ n: Nutrient) -> String? {
            let given = items.filter { $0.nutrients?[n.rawValue] != nil }
            guard !given.isEmpty else { return nil }
            let sum = given.reduce(0) { $0 + ($1.nutrients?[n.rawValue] ?? 0) }
            if n != .kcal, sum < 0.5 { return nil }
            return (given.contains { $0.est != false } ? "~" : "") + journal.number(sum.rounded())
        }
        let parts = [
            total(.kcal).map { "\($0) kcal" }, total(.proteinG).map { "\($0) g protein" }, total(.caffeineMg).map { "\($0) mg caffeine" },
        ].compactMap(\.self)
        return parts.isEmpty ? "Figures not known" : parts.joined(separator: " · ")
    }
}
