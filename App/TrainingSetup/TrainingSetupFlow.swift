import Actions
import Engine
import Kit
import Store
import SwiftUI

/// The answers setup and "About you" ask for, into `appState.intake`. Quiet: one flow saves several at once.
enum IntakeWrites {
    @MainActor static func save(_ input: IntakeAnswerSave.Input, in journal: JournalModel) async {
        _ = try? await journal.runner.run(IntakeAnswerSave.self, input, ctx: journal.context(via: .sheet), confirmed: true)
    }
}

/// One question of the bank, as master's `IntakeQuestion` holds it.
struct IntakeItem: Identifiable {
    enum Asks { case pregnancy, feeding, dairyFree, menopause, cycle }

    let id: String
    let section: CoachState.IntakeSection
    let kind: CoachState.IntakeKind
    let text: String
    var choices: [String] = []
    var low: Int64? = nil
    var high: Int64? = nil
    var lowWord: String? = nil
    var highWord: String? = nil
    var unit: String? = nil
    var reask = false
    var asks: Asks? = nil

    static let sections: [CoachState.IntakeSection] = [
        .goals, .history, .health, .body, .activity, .strength, .diet, .sleep, .habits, .schedule, .kit, .push, .style,
        .motivation, .now,
    ]

    /// `asks` in `lib/train/coach/intake_bank.dart`.
    func applies(_ answers: [String: CoachState.IntakeAnswer], age: Int?) -> Bool {
        func choice(_ id: String) -> String? { answers[id].flatMap { $0.skipped ? nil : $0.choices?.first } }
        let male = choice("body.sex") == "Male"
        let pregnant = (choice("body.pregnancy") ?? "").hasPrefix("Pregnant:")
        switch asks {
        case nil: return true
        case .pregnancy: return !male && (age == nil || age! <= 55)
        case .menopause: return !male && !pregnant && (age == nil || age! >= 35)
        case .cycle: return !male && !pregnant && choice("body.menopause") != "Past it"
        case .feeding: return choice("body.pregnancy") == "I had a baby in the last year"
        case .dairyFree:
            return choice("body.pregnancy") == "I had a baby in the last year"
                && ["Yes, only breast milk", "Partly: breast milk and formula or food"].contains(choice("body.feeding") ?? "")
        }
    }
}

// MARK: - Setup

/// What setup collects before it writes anything.
struct SetupAnswers {
    enum Goal: String, CaseIterable { case run = "Run a 5k", stronger = "Get stronger", muscle = "Build muscle", move = "Just move more" }
    enum Place: String, CaseIterable { case home = "Home", gym = "A gym", outside = "Outside" }

    var goal: Goal?
    var goalWords = ""
    var places: Set<Place> = []
    var kit: Set<String> = []
    var weekdays: Set<Int64> = [1, 3, 5]
    var minute: Int64 = 18 * 60
    var length: Int64?
    var level: Level?
    var birthYear = ""

    enum Level: Int64, CaseIterable {
        case new = 1, some = 3, fair = 5, training = 7
        var words: String {
            switch self {
            case .new: "Starting from nothing"
            case .some: "I move a bit"
            case .fair: "I'm fairly active"
            case .training: "I already train"
            }
        }
    }

    static let kitByPlace: [(Place, [String])] = [
        (.home, ["Dumbbells", "Kettlebells", "Resistance band", "Bench", "Pull-up bar"]),
        (.gym, ["Barbell", "Squat rack", "Cables", "Machines", "Dumbbells", "Pull-up bar"]),
        (.outside, ["A pool", "A rope"]),
    ]

    var kitChoices: [String] {
        var out: [String] = []
        for (place, kit) in Self.kitByPlace where places.contains(place) {
            for k in kit where !out.contains(k) { out.append(k) }
        }
        return out
    }

    var goalText: String? {
        if let goal { return goal.rawValue }
        let t = goalWords.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    var defaultLength: Int64 { goal == .move ? 20 : 30 }

    /// The frozen profile's flags: only what its reader knows.
    var equipment: [Equipment] {
        var out: [Equipment] = []
        let chosen = kit.intersection(kitChoices)
        if chosen.contains("Pull-up bar") { out.append(.pullUpBar) }
        if chosen.contains("Dumbbells") { out.append(.dumbbells) }
        if chosen.contains("Kettlebells") { out.append(.kettlebell) }
        if chosen.contains("Resistance band") { out.append(.band) }
        if chosen.contains("Bench") { out.append(.bench) }
        if places.contains(.gym) { out.append(.gym) }
        return out
    }

    var cardio: CardioActivity { goal == .run ? .running : .walking }

    /// `kit.gymKit`: the gym kit and the rope, which the profile cannot hold.
    var gymKit: [String] {
        let picked = ["Barbell", "Squat rack", "Cables", "Machines", "A rope"].filter { kit.intersection(kitChoices).contains($0) }
        return picked.isEmpty ? ["None of these"] : picked.map { $0 == "A rope" ? "Rope" : $0 }
    }

    init() {}

    init(profile: TrainingProfile, intake: CoachState.Intake) {
        let answers = Dictionary(intake.answers.map { ($0.id, $0.answer) }, uniquingKeysWith: { a, _ in a })
        if let text = answers["goals.main"]?.text {
            goal = Goal(rawValue: text)
            if goal == nil { goalWords = text }
        }
        if profile.equipment.contains(.gym) { places.insert(.gym) }
        if profile.equipment.contains(where: { $0 != .gym }) { places.insert(.home) }
        let gymKit = answers["kit.gymKit"]?.choices ?? []
        if answers["kit.more"]?.choices?.contains("A swimming pool") == true || gymKit.contains("Rope") {
            places.insert(.outside)
        }
        if places.isEmpty { places.insert(.home) }
        for e in profile.equipment {
            switch e {
            case .pullUpBar: kit.insert("Pull-up bar")
            case .dumbbells: kit.insert("Dumbbells")
            case .kettlebell: kit.insert("Kettlebells")
            case .band: kit.insert("Resistance band")
            case .bench: kit.insert("Bench")
            case .gym: break
            }
        }
        for k in gymKit where k != "None of these" { kit.insert(k == "Rope" ? "A rope" : k) }
        if answers["kit.more"]?.choices?.contains("A swimming pool") == true { kit.insert("A pool") }
        weekdays = Set(profile.weekdays)
        minute = profile.trainAtMinute
        length = (answers["schedule.minutes"]?.number?.number).map { Int64($0) }
        birthYear = String(profile.birthYear)
    }
}

/// Training set up in four questions, then the plan.
struct TrainingSetupFlow: View {
    enum Step: Hashable { case goal, goalWords, place, kit, when, level, born, building }

    @Environment(Navigator.self) private var navigator
    @Environment(JournalModel.self) private var journal
    @Environment(\.notifier) private var notifier
    @State private var answers: SetupAnswers
    @State private var step: Step
    @State private var problem: String?

    init(start: Step = .goal, answers: SetupAnswers = SetupAnswers()) {
        _step = State(initialValue: start)
        _answers = State(initialValue: answers)
    }

    private var steps: [Step] {
        var out: [Step] = [.goal, .place]
        if !answers.kitChoices.isEmpty { out.append(.kit) }
        out += [.when, .level]
        if journal.trainingProfile == nil { out.append(.born) }
        return out
    }

    private func page(_ s: Step) -> Int { steps.firstIndex(of: s == .goalWords ? .goal : s) ?? 0 }

    private func next(after s: Step) {
        let order = steps
        guard let i = order.firstIndex(of: s == .goalWords ? .goal : s), i + 1 < order.count else {
            build()
            return
        }
        step = order[i + 1]
    }

    private func previous(_ s: Step) -> (() -> Void)? {
        if s == .goalWords { return { step = .goal } }
        let order = steps
        guard let i = order.firstIndex(of: s), i > 0 else { return nil }
        return { step = order[i - 1] }
    }

    private var leave: FlowAction { FlowAction("Close") { navigator.endFlow() } }

    var body: some View {
        FlowSteps(step) { shown in
            switch shown {
            case .goal:
                SetupGoalPage(answers: $answers, page: page(.goal), of: steps.count, back: nil, leave: leave) {
                    next(after: .goal)
                } words: {
                    step = .goalWords
                }
            case .goalWords:
                SetupGoalWordsPage(answers: $answers, page: page(.goal), of: steps.count, back: previous(.goalWords)!, leave: leave) {
                    next(after: .goal)
                }
            case .place:
                SetupPlacePage(answers: $answers, page: page(.place), of: steps.count, back: previous(.place), leave: leave) {
                    next(after: .place)
                }
            case .kit:
                SetupKitPage(answers: $answers, page: page(.kit), of: steps.count, back: previous(.kit), leave: leave) {
                    next(after: .kit)
                }
            case .when:
                SetupWhenPage(answers: $answers, page: page(.when), of: steps.count, back: previous(.when), leave: leave) {
                    next(after: .when)
                }
            case .level:
                SetupLevelPage(answers: $answers, page: page(.level), of: steps.count, back: previous(.level), leave: leave) {
                    next(after: .level)
                }
            case .born:
                SetupBornPage(answers: $answers, page: page(.born), of: steps.count, back: previous(.born), leave: leave, problem: problem) {
                    next(after: .born)
                }
            case .building:
                BuildingPage()
            }
        }
    }

    private func build() {
        problem = nil
        step = .building
        Task {
            let a = answers
            let input = TrainingSetProfile.Input(
                weekdays: a.weekdays.sorted(), trainAtMinute: a.minute, equipment: a.equipment, cardio: a.cardio,
                birthYear: Int64(a.birthYear), startWeek: journal.trainingProfile == nil ? (a.level ?? .new).rawValue : nil)
            let receipt = await journal.run(TrainingSetProfile.self, input, confirmed: true)
            guard receipt?.outcome == .applied else {
                problem = receipt.map { $0.words } ?? "That wasn't saved. Try it again."
                step = journal.trainingProfile == nil ? .born : .level
                return
            }
            await SetupAnswersSave.intake(a, in: journal)
            // The reminder before a session and the steps of one on a locked phone are on from here.
            if await notifier.permission() == .notAsked { _ = await notifier.ask() }
            navigator.endFlow()
            navigator.show(.training)
        }
    }
}

/// The intake answers setup gives.
enum SetupAnswersSave {
    @MainActor static func intake(_ a: SetupAnswers, in journal: JournalModel, only ids: Set<String>? = nil) async {
        func wanted(_ id: String) -> Bool { ids?.contains(id) ?? true }
        if wanted("goals.main"), let goal = a.goalText { await IntakeWrites.save(.init(id: "goals.main", text: goal), in: journal) }
        if wanted("kit.gymKit") { await IntakeWrites.save(.init(id: "kit.gymKit", choices: a.gymKit), in: journal) }
        if wanted("kit.more"), a.kit.intersection(a.kitChoices).contains("A pool") {
            let stored = journal.appState.intake.answers.first { $0.id == "kit.more" }?.answer.choices ?? []
            let more = stored.filter { $0 != "None of these" } + (stored.contains("A swimming pool") ? [] : ["A swimming pool"])
            await IntakeWrites.save(.init(id: "kit.more", choices: Array(more.prefix(8))), in: journal)
        }
        if wanted("schedule.minutes") {
            await IntakeWrites.save(.init(id: "schedule.minutes", number: Double(a.length ?? a.defaultLength)), in: journal)
        }
    }
}

struct SetupGoalPage: View {
    @Binding var answers: SetupAnswers
    let page: Int
    let of: Int
    let back: (() -> Void)?
    let leave: FlowAction
    let done: () -> Void
    let words: () -> Void

    var body: some View {
        FlowPage("What for?", page: page, of: of, back: back, leave: leave) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(SetupAnswers.Goal.allCases, id: \.self) { goal in
                    ChoiceRow(goal.rawValue) {
                        answers.goal = goal
                        answers.goalWords = ""
                        done()
                    }
                }
                ChoiceRow("Something else", quiet: true, action: words)
            }
        }
    }
}

struct SetupGoalWordsPage: View {
    @Binding var answers: SetupAnswers
    let page: Int
    let of: Int
    let back: () -> Void
    let leave: FlowAction
    let done: () -> Void

    var body: some View {
        FlowPage(
            "What for?", page: page, of: of, back: back, leave: leave,
            primary: FlowAction("Continue", enabled: !answers.goalWords.trimmingCharacters(in: .whitespaces).isEmpty) {
                answers.goal = nil
                done()
            }
        ) {
            KitField("Say it in a few words", text: $answers.goalWords)
        }
    }
}

struct SetupPlacePage: View {
    @Binding var answers: SetupAnswers
    let page: Int
    let of: Int
    let back: (() -> Void)?
    let leave: FlowAction
    var primary = "Continue"
    let done: () -> Void

    var body: some View {
        FlowPage(
            "Where?", page: page, of: of, back: back, leave: leave,
            primary: FlowAction(primary, enabled: !answers.places.isEmpty, action: done)
        ) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(SetupAnswers.Place.allCases, id: \.self) { place in
                    ChoiceRow(place.rawValue, selected: answers.places.contains(place)) {
                        if answers.places.contains(place) { answers.places.remove(place) } else { answers.places.insert(place) }
                    }
                }
            }
        }
    }
}

struct SetupKitPage: View {
    @Binding var answers: SetupAnswers
    let page: Int
    let of: Int
    let back: (() -> Void)?
    let leave: FlowAction
    var primary = "Continue"
    let done: () -> Void

    var body: some View {
        FlowPage("What kit?", page: page, of: of, back: back, leave: leave, primary: FlowAction(primary, action: done)) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(answers.kitChoices, id: \.self) { k in
                    ChoiceRow(k, selected: answers.kit.contains(k)) {
                        if answers.kit.contains(k) { answers.kit.remove(k) } else { answers.kit.insert(k) }
                    }
                }
            }
        }
    }
}

struct SetupWhenPage: View {
    @Binding var answers: SetupAnswers
    let page: Int
    let of: Int
    let back: (() -> Void)?
    let leave: FlowAction
    var primary = "Continue"
    let done: () -> Void
    @Environment(\.look) private var look

    private static let days: [(Int64, String, String)] = [
        (1, "M", "Monday"), (2, "T", "Tuesday"), (3, "W", "Wednesday"), (4, "T", "Thursday"), (5, "F", "Friday"),
        (6, "S", "Saturday"), (7, "S", "Sunday"),
    ]

    private var time: Binding<Date> {
        Binding(
            get: {
                Calendar.current.date(from: DateComponents(hour: Int(answers.minute / 60), minute: Int(answers.minute % 60)))
                    ?? Date()
            },
            set: {
                let c = Calendar.current.dateComponents([.hour, .minute], from: $0)
                answers.minute = Int64((c.hour ?? 18) * 60 + (c.minute ?? 0))
            })
    }

    var body: some View {
        FlowPage(
            "When?", page: page, of: of, back: back, leave: leave,
            primary: FlowAction(primary, enabled: !answers.weekdays.isEmpty, action: done)
        ) {
            VStack(alignment: .leading, spacing: Space.xl) {
                HStack(spacing: Space.xs) {
                    ForEach(Self.days, id: \.0) { day in
                        let on = answers.weekdays.contains(day.0)
                        Button {
                            if on { answers.weekdays.remove(day.0) } else { answers.weekdays.insert(day.0) }
                        } label: {
                            Text(day.1)
                                .type(TypeScale.rowTitle, on ? .onAccent : .text)
                                .frame(maxWidth: .infinity, minHeight: Sizes.hitTarget)
                                .background(on ? look.palette.accent.color : look.palette.surface.color, in: Circle())
                                .overlay(Circle().strokeBorder(on ? look.palette.accent.color : look.palette.line.color, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(day.2)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                AdaptiveRow {
                    Text("Time").type(TypeScale.rowTitle)
                    Spacer(minLength: 0)
                    DatePicker("Time", selection: time, displayedComponents: .hourAndMinute)
                        .labelsHidden()
                        .tint(look.palette.accent.color)
                }
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Length").type(TypeScale.rowTitle)
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach([Int64(20), 30, 45], id: \.self) { m in
                            ChoiceRow("\(m) minutes", selected: (answers.length ?? answers.defaultLength) == m) {
                                answers.length = m
                            }
                        }
                    }
                }
            }
        }
    }
}

struct SetupLevelPage: View {
    @Binding var answers: SetupAnswers
    let page: Int
    let of: Int
    let back: (() -> Void)?
    let leave: FlowAction
    let done: () -> Void

    var body: some View {
        FlowPage("Where are you starting from?", page: page, of: of, back: back, leave: leave) {
            VStack(spacing: ChoiceRow.gap) {
                ForEach(SetupAnswers.Level.allCases, id: \.self) { level in
                    ChoiceRow("\(level.words) · week \(level.rawValue)") {
                        answers.level = level
                        done()
                    }
                }
            }
        }
    }
}

struct SetupBornPage: View {
    @Binding var answers: SetupAnswers
    let page: Int
    let of: Int
    let back: (() -> Void)?
    let leave: FlowAction
    let problem: String?
    let done: () -> Void

    private var valid: Bool {
        let year = Calendar.current.component(.year, from: Date())
        return Int(answers.birthYear).map { $0 <= year - 10 && $0 >= year - 110 } ?? false
    }

    var body: some View {
        FlowPage(
            "What year were you born?", page: page, of: of, back: back, leave: leave,
            primary: FlowAction("Build my plan", enabled: valid, action: done)
        ) {
            VStack(alignment: .leading, spacing: Space.s) {
                KitField("Year", text: $answers.birthYear)
                    .keyboardType(.numberPad)
                ProblemLine(text: problem)
            }
        }
    }
}

struct BuildingPage: View {
    @State private var shown = 0.0
    @Environment(\.look) private var look

    var body: some View {
        FlowPage("Building your plan", centered: true) {
            ProgressView(value: shown)
                .tint(look.palette.accent.color)
                .frame(maxWidth: 220)
                .onAppear { withAnimation(.easeOut(duration: look.reduceMotion ? 0.15 : 1.2)) { shown = 1 } }
        }
    }
}

// MARK: - Settings

/// What a session sounds like: chimes, the few spoken words, and whether they may come from the speaker.
private struct SessionCueSwitches: View {
    @AppStorage(StepSounds.Key.sounds) private var sounds = true
    @AppStorage(StepSounds.Key.voice) private var voice = true
    @AppStorage(StepSounds.Key.speaker) private var speaker = false

    var body: some View {
        RowGroup {
            SwitchRow("Chime at each step", on: $sounds)
            SwitchRow("Say the next step", value: voice && !speaker ? "In headphones" : nil, on: $voice)
            if voice { SwitchRow("Say it from the speaker too", on: $speaker) }
        }
    }
}

struct TrainingSettingsScreen: View {
    enum Editing: Hashable { case goal, goalWords, place, kit, when, loads }

    @Environment(JournalModel.self) private var journal
    @Environment(Navigator.self) private var navigator
    @State private var editing: Editing?
    @State private var answers = SetupAnswers()

    init(editing: Editing? = nil) { _editing = State(initialValue: editing) }

    var body: some View {
        Group {
            if let profile = journal.trainingProfile {
                if let editing { editor(editing, profile) } else { page(profile) }
            } else {
                SettingsPage(title: "Training") {
                    LinkRow("Set up training") { navigator.start(.trainingSetup) }.padding(.top, Space.xxl)
                }
            }
        }
        .changes(on: editing)
    }

    private func open(_ e: Editing, _ profile: TrainingProfile) {
        answers = SetupAnswers(profile: profile, intake: journal.appState.intake)
        editing = e
    }

    private func page(_ profile: TrainingProfile) -> some View {
        let a = SetupAnswers(profile: profile, intake: journal.appState.intake)
        return SettingsPage(title: "Training") {
            VStack(spacing: 0) {
                LinkRow("Goal", value: a.goalText ?? "Not set") { open(.goal, profile) }
                LinkRow("Where and kit", value: SetupAnswers.Place.allCases.filter(a.places.contains).map(\.rawValue).joined(separator: ", ")) {
                    open(.place, profile)
                }
                LinkRow("Loads", value: loadsValue(profile)) { open(.loads, profile) }
                LinkRow("Schedule", value: scheduleValue(profile)) { open(.when, profile) }
                LinkRow("Programme", value: profile.startWeek.map { "From week \($0)" }) { navigator.start(.startWeek) }
                SwitchRow(
                    "Let the coach run my plan",
                    on: Binding(
                        get: { journal.coachState.runsPlan },
                        set: { on in Task { await journal.run(CoachSetRunsPlan.self, .init(on: on), confirmed: true) } }))
                LinkRow("About you") { navigator.open(.trainingAbout) }
            }
            .padding(.top, Space.xxl)
            SessionCueSwitches().padding(.top, Space.xl)
        }
    }

    private func scheduleValue(_ p: TrainingProfile) -> String {
        let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
        let days = p.weekdays.map { names[Int($0) - 1] }.joined(separator: ", ")
        return "\(days) · \(String(format: "%02d:%02d", p.trainAtMinute / 60, p.trainAtMinute % 60))"
    }

    private func loadsValue(_ p: TrainingProfile) -> String {
        let racks = [("db", "Dumbbells"), ("kb", "Kettlebells")].filter { p.kit?[$0.0] != nil }.map(\.1)
        return racks.isEmpty ? "None" : racks.joined(separator: ", ")
    }

    private var done: () -> Void { { editing = nil } }

    @ViewBuilder private func editor(_ e: Editing, _ profile: TrainingProfile) -> some View {
        switch e {
        case .goal:
            SetupGoalPage(answers: $answers, page: 0, of: 1, back: done, leave: FlowAction("Cancel", action: done)) {
                save(ids: ["goals.main"])
            } words: {
                editing = .goalWords
            }
        case .goalWords:
            SetupGoalWordsPage(answers: $answers, page: 0, of: 1, back: { editing = .goal }, leave: FlowAction("Cancel", action: done)) {
                save(ids: ["goals.main"])
            }
        case .place:
            SetupPlacePage(answers: $answers, page: 0, of: 2, back: done, leave: FlowAction("Cancel", action: done)) {
                if answers.kitChoices.isEmpty { save(profile: true, ids: ["kit.gymKit", "kit.more"]) } else { editing = .kit }
            }
        case .kit:
            SetupKitPage(
                answers: $answers, page: 1, of: 2, back: { editing = .place }, leave: FlowAction("Cancel", action: done),
                primary: "Save"
            ) {
                save(profile: true, ids: ["kit.gymKit", "kit.more"])
            }
        case .when:
            SetupWhenPage(
                answers: $answers, page: 0, of: 1, back: done, leave: FlowAction("Cancel", action: done), primary: "Save"
            ) {
                save(profile: true, ids: ["schedule.minutes"])
            }
        case .loads:
            LoadsPage(profile: profile, back: done)
        }
    }

    private func save(profile: Bool = false, ids: Set<String>) {
        let a = answers
        editing = nil
        Task {
            if profile {
                let input = TrainingSetProfile.Input(
                    weekdays: a.weekdays.sorted(), trainAtMinute: a.minute, equipment: a.equipment, cardio: nil)
                guard await journal.run(TrainingSetProfile.self, input, confirmed: true)?.outcome == .applied else { return }
            }
            await SetupAnswersSave.intake(a, in: journal, only: ids)
        }
    }
}

/// The dumbbells and kettlebells owned, in the person's units.
struct LoadsPage: View {
    let profile: TrainingProfile
    let back: () -> Void
    @Environment(JournalModel.self) private var journal
    @Environment(SettingsModel.self) private var settings
    @State private var dumbbells = ""
    @State private var kettlebells = ""
    @State private var pairs = false
    @State private var loaded = false

    private static let kgPerPound = 0.45359237
    private var pounds: Bool { settings.units == .pounds }
    private var unit: String { pounds ? "lb" : "kg" }

    var body: some View {
        FlowPage(
            "Loads", back: back, primary: FlowAction("Save", enabled: parse(dumbbells) != nil && parse(kettlebells) != nil) { save() }
        ) {
            VStack(alignment: .leading, spacing: Space.l) {
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Dumbbells, \(unit)").type(TypeScale.rowTitle)
                    KitField("For example 5, 7.5, 10", text: $dumbbells).keyboardType(.decimalPad)
                    if stored("db")?["t"] == .string("plates") && dumbbells.isEmpty {
                        Text("Plates and handles, kept as set").type(TypeScale.body, .muted)
                    }
                }
                SwitchRow("In pairs", on: $pairs)
                VStack(alignment: .leading, spacing: Space.s) {
                    Text("Kettlebells, \(unit)").type(TypeScale.rowTitle)
                    KitField("For example 8, 12, 16", text: $kettlebells).keyboardType(.decimalPad)
                    if stored("kb")?["t"] == .string("plates") && kettlebells.isEmpty {
                        Text("Plates and handles, kept as set").type(TypeScale.body, .muted)
                    }
                }
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            dumbbells = words(stored("db"))
            kettlebells = words(stored("kb"))
            pairs = stored("db")?["n"] == .int(2)
        }
    }

    private func stored(_ key: String) -> JSONObject? { profile.kit?[key]?.object }

    private func words(_ rack: JSONObject?) -> String {
        guard rack?["t"] == .string("list"), let w = rack?["w"]?.array else { return "" }
        return w.compactMap(\.number).map { kg in
            let v = pounds ? kg / Self.kgPerPound : kg
            let r = (v * 10).rounded() / 10
            return r.rounded() == r ? String(Int(r)) : String(r)
        }.joined(separator: ", ")
    }

    /// Kilograms, or nil when a part is not a weight.
    private func parse(_ text: String) -> [Double]? {
        let parts = text.split(whereSeparator: { $0 == "," || $0 == " " }).map { $0.replacingOccurrences(of: ",", with: ".") }
        var out: [Double] = []
        for p in parts {
            guard let v = Double(p), v > 0 else { return nil }
            out.append(pounds ? v * Self.kgPerPound : v)
        }
        return out.allSatisfy { $0 <= 200 } && out.count <= 40 ? out : nil
    }

    private func save() {
        let db = parse(dumbbells) ?? []
        let kb = parse(kettlebells) ?? []
        let keepDb = db.isEmpty && stored("db")?["t"] == .string("plates")
        let keepKb = kb.isEmpty && stored("kb")?["t"] == .string("plates")
        let input = TrainingSetLoads.Input(dumbbells: keepDb ? nil : db, kettlebells: keepKb ? nil : kb, pairs: pairs)
        back()
        Task { await journal.run(TrainingSetLoads.self, input) }
    }
}

// MARK: - About you

/// The whole bank by section; each section a flow of one question per page.
struct AboutYouScreen: View {
    @Environment(JournalModel.self) private var journal
    @State private var section: CoachState.IntakeSection?

    init(section: CoachState.IntakeSection? = nil) { _section = State(initialValue: section) }

    private var answers: [String: CoachState.IntakeAnswer] {
        Dictionary(journal.appState.intake.answers.map { ($0.id, $0.answer) }, uniquingKeysWith: { a, _ in a })
    }

    private var age: Int? {
        journal.trainingProfile.map { Calendar.current.component(.year, from: Date()) - Int($0.birthYear) }
    }

    private func questions(_ s: CoachState.IntakeSection) -> [IntakeItem] {
        IntakeItem.bank.filter { $0.section == s && $0.applies(answers, age: age) }
    }

    var body: some View {
        Group {
            if let section {
                IntakeSectionFlow(questions: questions(section), answers: answers) { self.section = nil }
            } else {
                SettingsPage(title: "About you") {
                    VStack(spacing: 0) {
                        ForEach(IntakeItem.sections, id: \.self) { s in
                            let qs = questions(s)
                            let done = qs.filter { answers[$0.id] != nil }.count
                            LinkRow(IntakeItem.title(s), value: "\(done) of \(qs.count)") { section = s }
                        }
                    }
                    .padding(.top, Space.xxl)
                }
            }
        }
        .changes(on: section)
    }
}

struct IntakeSectionFlow: View {
    let questions: [IntakeItem]
    let answers: [String: CoachState.IntakeAnswer]
    let close: () -> Void
    @Environment(JournalModel.self) private var journal
    @State private var index = 0
    @State private var text = ""
    @State private var picked: [String] = []

    var body: some View {
        if questions.indices.contains(index) {
            page(questions[index]).id(index)
        } else {
            Color.clear.onAppear(perform: close)
        }
    }

    private func advance() {
        if index + 1 < questions.count {
            index += 1
            load()
        } else {
            close()
        }
    }

    private func load() {
        guard questions.indices.contains(index) else { return }
        let a = answers[questions[index].id]
        picked = a?.choices ?? []
        text = a?.text ?? a?.number?.number.map { $0.rounded() == $0 ? String(Int($0)) : String($0) } ?? ""
    }

    private func save(_ input: IntakeAnswerSave.Input) {
        Task { await IntakeWrites.save(input, in: journal) }
        advance()
    }

    private func page(_ q: IntakeItem) -> some View {
        let leave = FlowAction("Done", action: close)
        let back: (() -> Void)? = index > 0 ? { index -= 1; load() } : close
        let skip = FlowAction("Skip") { save(.init(id: q.id, skipped: true)) }
        let given = answers[q.id]
        return Group {
            switch q.kind {
            case .choice, .yesNo:
                let options = q.kind == .yesNo ? ["Yes", "No"] : q.choices
                let current = q.kind == .yesNo ? given?.yes.map { $0 ? "Yes" : "No" } : given?.choices?.first
                FlowPage(q.text, page: index, of: questions.count, back: back, leave: leave, secondary: skip) {
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach(options, id: \.self) { o in
                            ChoiceRow(o, selected: current == nil ? nil : current == o) {
                                save(q.kind == .yesNo ? .init(id: q.id, yes: o == "Yes") : .init(id: q.id, choices: [o]))
                            }
                        }
                    }
                }
            case .multi:
                FlowPage(
                    q.text, page: index, of: questions.count, back: back, leave: leave,
                    primary: FlowAction("Continue", enabled: !picked.isEmpty) { save(.init(id: q.id, choices: picked)) },
                    secondary: skip
                ) {
                    VStack(spacing: ChoiceRow.gap) {
                        ForEach(q.choices, id: \.self) { o in
                            ChoiceRow(o, selected: picked.contains(o)) {
                                if let i = picked.firstIndex(of: o) { picked.remove(at: i) } else { picked.append(o) }
                            }
                        }
                    }
                }
            case .scale:
                let current = given?.number?.number.map { Int64($0) }
                FlowPage(q.text, page: index, of: questions.count, back: back, leave: leave, secondary: skip) {
                    VStack(alignment: .leading, spacing: ChoiceRow.gap) {
                        ForEach(Array((q.low ?? 1)...(q.high ?? 5)), id: \.self) { n in
                            let label = n == q.low ? "\(n) · \(q.lowWord ?? "")" : n == q.high ? "\(n) · \(q.highWord ?? "")" : "\(n)"
                            ChoiceRow(label, selected: current == nil ? nil : current == n) {
                                save(.init(id: q.id, number: Double(n)))
                            }
                        }
                    }
                }
            case .number:
                let value = Double(text.replacingOccurrences(of: ",", with: "."))
                let fits = value.map { $0 >= Double(q.low ?? 0) && $0 <= Double(q.high ?? 100_000) } ?? false
                FlowPage(
                    q.text, page: index, of: questions.count, back: back, leave: leave,
                    primary: FlowAction("Continue", enabled: fits) { save(.init(id: q.id, number: value)) }, secondary: skip
                ) {
                    HStack(spacing: Space.s) {
                        KitField(q.unit ?? "Number", text: $text).keyboardType(.decimalPad)
                        if let unit = q.unit { Text(unit).type(TypeScale.bodyL, .muted) }
                    }
                }
            case .text:
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                FlowPage(
                    q.text, page: index, of: questions.count, back: back, leave: leave,
                    primary: FlowAction("Continue", enabled: !trimmed.isEmpty) { save(.init(id: q.id, text: String(trimmed.prefix(1000)))) },
                    secondary: skip
                ) {
                    KitField("Your answer", text: $text)
                }
            }
        }
        .onAppear { if text.isEmpty && picked.isEmpty { load() } }
    }
}
