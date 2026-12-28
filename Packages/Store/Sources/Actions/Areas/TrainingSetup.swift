import Foundation
import Store

extension ActionArea {
    /// `training.setProfile`, `training.setLoads`, `coach.setRunsPlan`, `intake.answer`, `intake.markStale`,
    /// `intake.copyOnce`.
    static var training: ActionArea {
        ActionArea(
            actions: [
                TrainingSetProfile.self, TrainingSetLoads.self, TrainingSaveRack.self, CoachSetRunsPlan.self, CoachShareTaps.self,
                IntakeAnswerSave.self, IntakeMarkStale.self, IntakeCopyOnce.self,
            ],
            what: [
                (TrainingSetProfile.id, "A change to your training"), (TrainingSaveRack.id, "A set of weights"), (TrainingSetLoads.id, "A change to your weights"),
                (CoachSetRunsPlan.id, "A change to who runs your plan"), (CoachShareTaps.id, "What your coach sees"), (IntakeAnswerSave.id, "An answer"),
                (IntakeMarkStale.id, "A question to ask again"), (IntakeCopyOnce.id, "Your answers"),
            ])
    }
}

/// `training.setProfile`: makes `trainingProfiles/{uid}` or changes its schedule, kit and cardio. Only the frozen
/// app's keys and enum values are written: its rewrite drops anything else.
public enum TrainingSetProfile: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// 1 (Monday) to 7.
        public var weekdays: [Int64]?
        public var trainAtMinute: Int64?
        /// `Equipment` raw values; replaces the stored list.
        public var equipment: [String]?
        /// A `CardioActivity` raw value.
        public var cardio: String?
        /// Needed to make the profile: every build's reader refuses one without it.
        public var birthYear: Int64?
        /// Only when making the profile; afterwards `training.setStartWeek` moves it.
        public var startWeek: Int64?
        /// Loads are shown in pounds.
        public var pounds: Bool?
        /// Sessions remind.
        public var notify: Bool?
        public init(
            weekdays: [Int64]? = nil, trainAtMinute: Int64? = nil, equipment: [Equipment]? = nil,
            cardio: CardioActivity? = nil, birthYear: Int64? = nil, startWeek: Int64? = nil
        ) {
            self.weekdays = weekdays
            self.trainAtMinute = trainAtMinute
            self.equipment = equipment?.map(\.rawValue)
            self.cardio = cardio?.rawValue
            self.birthYear = birthYear
            self.startWeek = startWeek
        }
    }

    public static let id = ActionID("training.setProfile")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.setup"), .route("training.settings"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("weekdays", .array(items: .integer(minimum: 1, maximum: 7, refusal: .shape), maxItems: 7)),
            ("trainAtMinute", .integer(minimum: 0, maximum: 24 * 60 - 1, refusal: .shape)),
            ("equipment", .array(items: .string(values: Equipment.allCases.map(\.rawValue)), maxItems: 6)),
            ("cardio", .string(values: CardioActivity.allCases.map(\.rawValue))),
            ("birthYear", .integer(minimum: 1900, maximum: 2100, refusal: .amount)),
            ("startWeek", .integer(minimum: 1, maximum: TrainingProfile.programmeWeeks, refusal: .shape)),
            ("pounds", .boolean), ("notify", .boolean),
        ], required: [])
    public static let codes: [RefusalCode] = [.shape, .amount, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if i.weekdays?.isEmpty == true { return [.shape] }
        if let old = try await journal.record(.trainingProfiles, id: ctx.person) { return old.locked ? [.locked] : [] }
        let year = Int64(ctx.calendar.component(.year, from: ctx.now))
        guard let born = i.birthYear, born <= year - 10, born >= year - 110 else { return [.amount] }
        return []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        let ref = RecordRef(.trainingProfiles, ctx.person)
        if let old = try await journal.record(.trainingProfiles, id: ctx.person) {
            guard let stored = old.opened, var p = TrainingProfile.read(stored, zone: ctx.timeZone) else {
                throw WriteRefusal.badShape
            }
            if let w = i.weekdays { p.weekdays = Array(Set(w)).sorted() }
            if let t = i.trainAtMinute { p.trainAtMinute = t }
            if let e = i.equipment { p.equipment = Equipment.allCases.filter { e.contains($0.rawValue) } }
            if let c = i.cardio.flatMap(CardioActivity.init(rawValue:)) { p.cardio = c }
            if let b = i.birthYear { p.birthYear = b }
            if let lb = i.pounds { p.liftsInPounds = lb }
            if let n = i.notify { p.notify = n }
            let write = try Writes.updateRecord(.trainingProfiles, id: ctx.person, content: content(p), sealer: sealer)
            return Change(writes: [write], refs: [ref], undo: [.restoreRecord(old, exists: true)])
        }
        var c = JSONObject([
            "startedOn": .string(ctx.today.text), "screenedAt": .int(RecordRules.ms(ctx.now)),
            "birthYear": .int(i.birthYear ?? 0), "trainAtMinute": .int(i.trainAtMinute ?? 18 * 60),
            "weekdays": .array((i.weekdays.map { Array(Set($0)).sorted() } ?? [1, 3, 5]).map(JSONValue.int)),
            "equipment": .array((i.equipment ?? []).map(JSONValue.string)),
            "cardio": .string(i.cardio ?? CardioActivity.walking.rawValue), "notify": .bool(true),
        ])
        if let w = i.startWeek { c["startWeek"] = .int(w) }
        guard let p = TrainingProfile.read(c, zone: ctx.timeZone) else { throw WriteRefusal.badShape }
        let write = try Writes.createRecord(
            .trainingProfiles, id: ctx.person, ownerID: ctx.person, createdAt: ctx.now, content: p.json, sealer: sealer)
        return Change(writes: [write], refs: [ref], undo: [.deleteRecord(ref)])
    }

    /// The profile's keys, with any key this build does not know kept as stored.
    static func content(_ p: TrainingProfile) -> JSONObject {
        var o = p.json
        for (k, v) in p.rest where o[k] == nil { o[k] = v }
        return o
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        guard let old = try await journal.record(.trainingProfiles, id: ctx.person) else { return "Training set up." }
        let was = old.opened.flatMap { TrainingProfile.read($0, zone: ctx.timeZone) }
        var said: [String] = []
        if let kit = i.equipment, let was {
            let new = kit.compactMap(Equipment.init(rawValue:))
            let (added, gone) = (new.filter { !was.equipment.contains($0) }, was.equipment.filter { !new.contains($0) })
            if !added.isEmpty { said.append("Added to your kit: \(list(added.map(\.name), ctx))") }
            if !gone.isEmpty { said.append("Taken out of your kit: \(list(gone.map(\.name), ctx))") }
        }
        if let days = i.weekdays, Set(days) != Set(was?.weekdays ?? []) {
            let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
            said.append("Training on \(list(Set(days).sorted().compactMap { names.indices.contains(Int($0) - 1) ? names[Int($0) - 1] : nil }, ctx))")
        }
        if let at = i.trainAtMinute, at != was?.trainAtMinute { said.append("Training at \(String(format: "%02d:%02d", at / 60, at % 60))") }
        if let cardio = i.cardio, cardio != was?.cardio.rawValue { said.append("Cardio: \(cardio)") }
        return said.isEmpty ? "Training changed." : said.joined(separator: ". ")
    }

    private static func list(_ names: [String], _ ctx: ActionContext) -> String {
        names.formatted(.list(type: .and).locale(ctx.locale))
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't a schedule, kit or activity training can use."
        case .amount: "Say the year you were born."
        case .locked: "Your training can't be opened on this phone yet."
        default: TrainingWords.common(code)
        }
    }
}

extension Equipment {
    fileprivate var name: String {
        switch self {
        case .pullUpBar: "pull-up bar"
        case .dumbbells: "dumbbells"
        case .kettlebell: "kettlebell"
        case .band: "resistance band"
        case .bench: "bench"
        case .gym: "a gym"
        }
    }
}

/// `training.setLoads`: the dumbbells and kettlebells the person owns, as `kit` on the profile in the frozen app's
/// rack shape (`lib/train/loads.dart`). A set of weights is a `list` rack; a rack not named is kept as stored.
public enum TrainingSetLoads: Action {
    public struct Input: Codable, Sendable, Equatable {
        /// Kilograms; nil leaves the rack as stored, empty removes it.
        public var dumbbells: [Double]?
        public var kettlebells: [Double]?
        /// Dumbbells owned in pairs.
        public var pairs: Bool?
        public init(dumbbells: [Double]? = nil, kettlebells: [Double]? = nil, pairs: Bool? = nil) {
            self.dumbbells = dumbbells
            self.kettlebells = kettlebells
            self.pairs = pairs
        }
    }

    /// `maxRackKg` and `maxListWeights` in `lib/train/loads.dart`.
    static let maxKg = 200.0
    static let maxWeights = 40
    static let weights = Schema.array(
        items: .number(exclusiveMinimum: 0, maximum: maxKg, refusal: .amount), maxItems: maxWeights, refusal: .amount)

    public static let id = ActionID("training.setLoads")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.settings"), .coach]
    public static let schema = Schema.object(
        properties: [("dumbbells", weights), ("kettlebells", weights), ("pairs", .boolean)], required: [])
    public static let codes: [RefusalCode] = [.shape, .amount, .gone, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let old = try await journal.record(.trainingProfiles, id: ctx.person) else { return [.gone] }
        return old.locked ? [.locked] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.record(.trainingProfiles, id: ctx.person), let stored = old.opened,
            var p = TrainingProfile.read(stored, zone: ctx.timeZone)
        else { throw WriteRefusal.badShape }
        var kit = p.kit ?? JSONObject()
        if let db = i.dumbbells { kit["db"] = rack(db, count: i.pairs == true ? 2 : 1) }
        if let kb = i.kettlebells { kit["kb"] = rack(kb, count: 1) }
        p.kit = kit.isEmpty ? nil : kit
        let write = try Writes.updateRecord(
            .trainingProfiles, id: ctx.person, content: TrainingSetProfile.content(p), sealer: sealer)
        return Change(
            writes: [write], refs: [RecordRef(.trainingProfiles, ctx.person)], undo: [.restoreRecord(old, exists: true)])
    }

    /// `ListRack.toJson`: weights to the hundredth, ascending, each once; nil for none.
    static func rack(_ kg: [Double], count: Int64) -> JSONValue? {
        let centi = Set(kg.map { Int64(($0 * 100).rounded()) }.filter { $0 > 0 }).sorted()
        guard !centi.isEmpty else { return nil }
        return .object(
            JSONObject([
                "t": .string("list"), "n": .int(count), "w": .array(centi.map { .double(Double($0) / 100) }),
            ]))
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let said = [rackWords("Dumbbells", i.dumbbells, pairs: i.pairs == true, ctx), rackWords("Kettlebells", i.kettlebells, pairs: false, ctx)]
            .compactMap { $0 }
        return said.isEmpty ? "Weights saved." : said.joined(separator: ". ") + "."
    }

    /// "Dumbbells: pairs of 10, 14 and 20 kg"; nil for a rack this leaves alone.
    private static func rackWords(_ name: String, _ kg: [Double]?, pairs: Bool, _ ctx: ActionContext) -> String? {
        guard let kg else { return nil }
        let given = Set(kg.filter { $0 > 0 }).sorted()
        if given.isEmpty { return "No \(name.lowercased())" }
        let each = given.map { $0.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(ctx.locale)) }
        return "\(name): \(pairs ? "pairs of " : "")\(each.formatted(.list(type: .and).locale(ctx.locale))) kg"
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't a set of weights."
        case .amount: "Each weight is above 0 and at most 200 kg, up to 40 of them."
        case .gone: "Set up training first."
        case .locked: "Your training can't be opened on this phone yet."
        default: TrainingWords.common(code)
        }
    }
}

/// `training.saveRack`: one implement as its page sets it: a list of weights, with the range an adjustable one was given as,
/// or a handle and its plates (`lib/train/loads.dart` `Rack.toJson`). No rack takes the implement away.
public enum TrainingSaveRack: Action {
    public struct Rack: Codable, Sendable, Equatable {
        public struct Plates: Codable, Sendable, Equatable {
            public var kg: Double
            public var count: Int64
            public init(kg: Double, count: Int64) { (self.kg, self.count) = (kg, count) }
        }
        /// How many of the implement: 1 or 2.
        public var count: Int64
        public var weights: [Double]?
        /// Lightest, heaviest and step.
        public var range: [Double]?
        public var handle: Double?
        public var plates: [Plates]?

        public init(count: Int64, weights: [Double]? = nil, range: [Double]? = nil, handle: Double? = nil, plates: [Plates]? = nil) {
            self.count = count
            self.weights = weights
            self.range = range
            self.handle = handle
            self.plates = plates
        }

        public var json: JSONObject {
            let kg = { (v: Double) in JSONValue.double((v * 100).rounded() / 100) }
            if let handle {
                return JSONObject([
                    "t": .string("plates"), "n": .int(count), "h": kg(handle),
                    "p": .array((plates ?? []).map { .array([kg($0.kg), .int($0.count)]) }),
                ])
            }
            var o = TrainingSetLoads.rack(weights ?? [], count: count)?.object ?? JSONObject()
            if let range, range.count == 3 { o["r"] = .array(range.map(kg)) }
            return o
        }
    }

    public struct Input: Codable, Sendable, Equatable {
        /// `db` or `kb`.
        public var implement: String
        public var rack: Rack?
        public init(implement: String, rack: Rack?) { (self.implement, self.rack) = (implement, rack) }
    }

    public static let id = ActionID("training.saveRack")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("training.settings"), .coach]
    private static let kg = Schema.number(maximum: TrainingSetLoads.maxKg, refusal: .amount)
    public static let schema = Schema.object(
        properties: [
            ("implement", .string(values: ["db", "kb"])),
            (
                "rack",
                .object(
                    properties: [
                        ("count", .integer(minimum: 1, maximum: 2)), ("weights", TrainingSetLoads.weights),
                        ("range", .array(items: kg, maxItems: 3)), ("handle", kg),
                        (
                            "plates",
                            .array(
                                items: .object(
                                    properties: [("kg", kg), ("count", .integer(minimum: 1, maximum: 40))], required: ["kg", "count"]),
                                maxItems: 24)
                        ),
                    ], required: ["count"])
            ),
        ], required: ["implement"])
    public static let codes: [RefusalCode] = [.shape, .amount, .gone, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await TrainingSetLoads.check(.init(), in: journal, ctx: ctx)
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        guard let old = try await journal.record(.trainingProfiles, id: ctx.person), let stored = old.opened,
            var p = TrainingProfile.read(stored, zone: ctx.timeZone)
        else { throw WriteRefusal.badShape }
        var kit = p.kit ?? JSONObject()
        kit[i.implement] = i.rack.map { .object($0.json) }
        p.kit = kit.isEmpty ? nil : kit
        let write = try Writes.updateRecord(.trainingProfiles, id: ctx.person, content: TrainingSetProfile.content(p), sealer: sealer)
        return Change(
            writes: [write], refs: [RecordRef(.trainingProfiles, ctx.person)], undo: [.restoreRecord(old, exists: true)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Weights saved." }
    public static func words(_ code: RefusalCode) -> String? { TrainingSetLoads.words(code) }
}

/// The words a store refusal maps to, for the codes an action does not word itself.
enum TrainingWords {
    static func common(_ code: RefusalCode) -> String? {
        switch code {
        case .long: "That's too long to save."
        case .locked: "Your training can't be opened on this phone yet."
        case .amount: "That number is out of range."
        case .shape: "That can't be saved as it is."
        default: nil
        }
    }
}

/// Reads the coach state, changes it as JSON so keys this build does not know survive, and writes it only over the
/// `rev` it read.
enum CoachStateEdit {
    static func write(
        _ edit: (inout JSONObject) -> Void, action: ActionID, in journal: Journal, ctx: ActionContext, sealer: Sealer
    ) async throws {
        let copy = try await journal.coachState()
        var doc = copy.flatMap { (try? JSON.decode($0.plaintext))?.object } ?? JSONObject()
        edit(&doc)
        let plaintext = try CoachState.rewrite(JSON.encode(doc))
        let write = try Writes.coachState(
            uid: ctx.person, plaintext: plaintext, rev: (copy?.rev ?? 0) + 1, createdAt: ctx.now, sealer: sealer)
        try await journal.applyCoachState(write, basedOn: copy?.rev, action: action.rawValue)
    }

    static func object(_ v: JSONValue?) -> JSONObject { v?.object ?? JSONObject() }

    static let intakeID = Schema.string(
        minUTF16: 2, maxUTF16: 40, pattern: "^(?:[a-z]+\\.[a-z][a-zA-Z0-9]{0,30}|c[0-9]{1,4})$")
}

/// Reads the app state, changes it as JSON so keys this build does not know survive, and writes it only over the
/// `rev` it read. When another device wrote in between, the state is read again and `edit` applied to it, once.
/// Nothing is written while `when` is false of the state read.
enum AppStateEdit {
    static func write(
        _ edit: (inout JSONObject) -> Void, when: (JSONObject) -> Bool = { _ in true }, action: ActionID,
        in journal: Journal, ctx: ActionContext, sealer: Sealer
    ) async throws {
        for attempt in 0..<2 {
            let copy = try await journal.appState()
            guard when(copy.flatMap { (try? JSON.decode($0.plaintext))?.object } ?? JSONObject()) else { return }
            let plaintext: Data
            do {
                plaintext = try AppState.rewrite(copy?.plaintext, edit)
            } catch {
                throw error == .readOnly ? WriteRefusal.locked : WriteRefusal.tooLarge
            }
            let write = try Writes.appState(
                uid: ctx.person, plaintext: plaintext, rev: (copy?.rev ?? 0) + 1, createdAt: ctx.now, sealer: sealer)
            do {
                try await journal.applyAppState(write, basedOn: copy?.rev, action: action.rawValue)
                return
            } catch CoachStateWriteError.stale where attempt == 0 {
                continue
            }
        }
    }
}

/// `coach.setRunsPlan`: "Let the coach run my plan", `runsPlan` in the coach state.
public enum CoachSetRunsPlan: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var on: Bool
        public init(on: Bool) { self.on = on }
    }

    public static let id = ActionID("coach.setRunsPlan")
    public static let policy = ApplyPolicy.confirm(undo: 0)
    public static let entryPoints: [EntryPoint] = [.route("training.settings"), .need("coachRunsPlan"), .coach]
    public static let schema = Schema.object(properties: [("on", .boolean)], required: ["on"])
    public static let codes: [RefusalCode] = [.shape, .already]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await PlanRules.state(in: journal).runsPlan == i.on ? [.already] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await CoachStateEdit.write({ $0["runsPlan"] = .bool(i.on) }, action: id, in: journal, ctx: ctx, sealer: sealer)
        return Change(writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.on ? "The coach runs your plan." : "Your plan runs from the table."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't on or off."
        case .already: "That's how it is already."
        default: TrainingWords.common(code)
        }
    }
}

/// `intake.answer`: one answer under a question id, in `appState.intake.answers`. A changed answer keeps the one
/// it replaces in `history`, at most 6, as the frozen reader keeps them.
public enum IntakeAnswerSave: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var id: String
        public var text: String?
        public var choices: [String]?
        public var number: Double?
        public var yes: Bool?
        public var skipped: Bool?
        public init(
            id: String, text: String? = nil, choices: [String]? = nil, number: Double? = nil, yes: Bool? = nil,
            skipped: Bool? = nil
        ) {
            self.id = id
            self.text = text
            self.choices = choices
            self.number = number
            self.yes = yes
            self.skipped = skipped
        }
    }

    public static let id = ActionID("intake.answer")
    public static let policy = ApplyPolicy.now(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [
        .route("training.about"), .route("training.setup"), .need("anythingChanged"), .coach,
    ]
    public static let schema = Schema.object(
        properties: [
            ("id", CoachStateEdit.intakeID), ("text", .string(minUTF16: 1, maxUTF16: 1000)),
            ("choices", .array(items: .string(minUTF16: 1, maxUTF16: 60), maxItems: 8)),
            ("number", .number(maximum: 100_000, refusal: .amount)), ("yes", .boolean), ("skipped", .boolean),
        ], required: ["id"])
    public static let codes: [RefusalCode] = [.shape, .amount]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        if i.choices?.isEmpty == true { return [.shape] }
        if let n = i.number, !n.isFinite || n < -100_000 { return [.amount] }
        let given = [i.text != nil, i.choices != nil, i.number != nil, i.yes != nil].filter { $0 }.count
        return given == (i.skipped == true ? 0 : 1) ? [] : [.shape]
    }

    static func answer(_ i: Input, at: Int64) -> JSONValue {
        var o = JSONObject(["at": .int(at)])
        if i.skipped == true { o["skipped"] = .bool(true) }
        if let t = i.text { o["text"] = .string(t) }
        if let c = i.choices { o["choices"] = .array(c.map(JSONValue.string)) }
        if let n = i.number { o["number"] = n.rounded() == n ? .int(Int64(n)) : .double(n) }
        if let y = i.yes { o["yes"] = .bool(y) }
        return .object(o)
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        var was: JSONValue?
        let left = answer(i, at: RecordRules.ms(ctx.now))
        try await AppStateEdit.write(
            { doc in
                var intake = CoachStateEdit.object(doc["intake"])
                var answers = CoachStateEdit.object(intake["answers"])
                was = answers[i.id]
                if let previous = answers[i.id], i.skipped != true {
                    var history = CoachStateEdit.object(intake["history"])
                    history[i.id] = .array(Array(((history[i.id]?.array ?? []) + [previous]).suffix(6)))
                    intake["history"] = .object(history)
                }
                answers[i.id] = left
                intake["answers"] = .object(answers)
                if var stale = intake["stale"]?.object {
                    stale[i.id] = nil
                    intake["stale"] = .object(stale)
                }
                doc["intake"] = .object(intake)
            }, action: id, in: journal, ctx: ctx, sealer: sealer)
        return Change(
            writes: [], refs: [RecordRef(.appState, ctx.person)], undo: [.restoreAnswer(id: i.id, was: was, left: left)])
    }

    /// The answer under `id` as it is kept.
    static func stored(_ id: String, in journal: Journal) async throws -> JSONValue? {
        let doc = try await journal.appState().flatMap { try? JSON.decode($0.plaintext).object }
        return CoachStateEdit.object(CoachStateEdit.object(doc?["intake"])["answers"])[id]
    }

    /// Puts `was` back, and takes it off the history it went to when it was replaced.
    static func restore(_ id: String, _ was: JSONValue?, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws {
        try await AppStateEdit.write(
            { doc in
                var intake = CoachStateEdit.object(doc["intake"])
                var answers = CoachStateEdit.object(intake["answers"])
                answers[id] = was
                intake["answers"] = .object(answers)
                var history = CoachStateEdit.object(intake["history"])
                if let was, let kept = history[id]?.array, kept.last == was {
                    history[id] = kept.count == 1 ? nil : .array(Array(kept.dropLast()))
                    intake["history"] = .object(history)
                }
                doc["intake"] = .object(intake)
            }, action: UndoAction.id, in: journal, ctx: ctx, sealer: sealer)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.skipped == true ? "Skipped." : "Saved."
    }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That answer doesn't fit the question."
        case .amount: "That number is out of range."
        default: TrainingWords.common(code)
        }
    }
}

/// `intake.markStale`: questions to ask again, which the "Anything changed?" Need opens.
public enum IntakeMarkStale: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var ids: [String]
        public init(ids: [String]) { self.ids = ids }
    }

    public static let id = ActionID("intake.markStale")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.need("anythingChanged")]
    public static let schema = Schema.object(
        properties: [("ids", .array(items: CoachStateEdit.intakeID, maxItems: 40))], required: ["ids"])
    public static let codes: [RefusalCode] = [.shape]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        i.ids.isEmpty ? [.shape] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        try await AppStateEdit.write(
            { doc in
                var intake = CoachStateEdit.object(doc["intake"])
                var stale = CoachStateEdit.object(intake["stale"])
                for id in i.ids { stale[id] = .int(RecordRules.ms(ctx.now)) }
                intake["stale"] = .object(stale)
                doc["intake"] = .object(intake)
            }, action: id, in: journal, ctx: ctx, sealer: sealer)
        return Change(writes: [], refs: [RecordRef(.appState, ctx.person)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.ids.count == 1 ? "One question to ask again." : "\(i.ids.count) questions to ask again."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .shape ? "Those aren't questions I know." : TrainingWords.common(code)
    }
}

/// `intake.copyOnce`: the frozen app's intake answers copied into the app state, once per account (Jack,
/// 2026-12-20). Only reads `coachState`, so the frozen app still finds everything it wrote. Checked inside the
/// rev-checked write, so a copy that lands first is never made twice.
public enum IntakeCopyOnce: Action {
    public struct Input: Codable, Sendable, Equatable {
        public init() {}
    }

    public static let id = ActionID("intake.copyOnce")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("launch")]
    public static let schema = Schema.object(properties: [], required: [])
    public static let codes: [RefusalCode] = [.shape, .locked]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        try await journal.appState()?.state.writable == false ? [.locked] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        // Throws for a coach state this key cannot open, so nothing is marked copied that was not.
        let old = try await journal.coachState()?.state.intake
        try await AppStateEdit.write(
            { doc in AppState.copyIntake(old, into: &doc, atMs: RecordRules.ms(ctx.now)) },
            when: { $0["intakeCopiedAt"] == nil }, action: id, in: journal, ctx: ctx, sealer: sealer)
        return Change(writes: [], refs: [RecordRef(.appState, ctx.person)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String { "Saved." }

    public static func words(_ code: RefusalCode) -> String? {
        switch code {
        case .shape: "That isn't something to copy."
        case .locked: "A newer version of Penchant wrote your answers. Update Penchant to change them."
        default: TrainingWords.common(code)
        }
    }
}

/// `coach.shareTaps`: whether the coach sees each tap of a habit's food and drink (`shareTaps` on `master`). The day's total then
/// only says it leaves something out.
public enum CoachShareTaps: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var habitId: String
        public var on: Bool
        public init(habitId: String, on: Bool) {
            self.habitId = habitId
            self.on = on
        }
    }

    public static let id = ActionID("coach.shareTaps")
    public static let policy = ApplyPolicy.uiOnly
    public static let entryPoints: [EntryPoint] = [.route("settings.leaves")]
    public static let schema = Schema.object(properties: [("habitId", HabitRules.idSchema), ("on", .boolean)], required: ["habitId", "on"])
    public static let codes: [RefusalCode] = [.shape]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] { [] }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws -> Change {
        try await CoachStateEdit.write({ doc in
            var kept = Set((doc["unshared"]?.array ?? []).compactMap(\.string))
            if i.on { kept.remove(i.habitId) } else { kept.insert(i.habitId) }
            doc["unshared"] = kept.isEmpty ? nil : .array(kept.sorted().map(JSONValue.string))
        }, action: id, in: journal, ctx: ctx, sealer: sealer)
        return Change(writes: [], refs: [RecordRef(.coachState, ctx.person)], undo: nil)
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        i.on ? "Your coach sees each one." : "Your coach sees the day's total alone."
    }

    public static func words(_ code: RefusalCode) -> String? { TrainingWords.common(code) }
}
