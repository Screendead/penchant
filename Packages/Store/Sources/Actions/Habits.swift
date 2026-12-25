import Foundation
import Store

/// A habit's strength as an input: ABV with serving size, grams per standard drink, or caffeine mg.
public struct StrengthInput: Codable, Sendable, Equatable {
    public var unit: String
    public var servingMl: Double?
    public var abv: Double?
    public var drinkGrams: Double?
    public var caffeineMg: Double?

    public init(unit: String, servingMl: Double? = nil, abv: Double? = nil, drinkGrams: Double? = nil, caffeineMg: Double? = nil) {
        self.unit = unit
        self.servingMl = servingMl
        self.abv = abv
        self.drinkGrams = drinkGrams
        self.caffeineMg = caffeineMg
    }

    public init(_ s: HabitStrength) {
        self.init(unit: s.unit.rawValue, servingMl: s.servingMl, abv: s.abv, drinkGrams: s.drinkGrams, caffeineMg: s.caffeineMg)
    }

    static let schema = Schema.object(
        properties: [
            ("unit", .string(values: ["ukUnit", "grams", "standardDrink", "mg"], refusal: .strength)),
            ("servingMl", .number(exclusiveMinimum: 0, maximum: Limits.maxServingMl, refusal: .strength)),
            ("abv", .number(exclusiveMinimum: 0, maximum: Limits.maxAbv, refusal: .strength)),
            ("drinkGrams", .number(exclusiveMinimum: 0, maximum: Limits.maxDrinkGrams, refusal: .strength)),
            ("caffeineMg", .number(exclusiveMinimum: 0, maximum: Limits.maxCaffeineMg, refusal: .strength)),
        ], required: ["unit"], refusal: .strength)

    /// The stored definition, or nil for one the Flutter app would read as none (and so must not be written):
    /// alcohol needs its serving size, a standard drink its grams, caffeine its mg; no field of the other kind.
    var strength: HabitStrength? {
        guard let unit = StrengthUnit(rawValue: unit) else { return nil }
        if unit == .mg {
            guard let caffeineMg, servingMl == nil, abv == nil, drinkGrams == nil else { return nil }
            return HabitStrength(unit: .mg, caffeineMg: caffeineMg)
        }
        guard let servingMl, caffeineMg == nil, (unit == .standardDrink) == (drinkGrams != nil) else { return nil }
        return HabitStrength(unit: unit, servingMl: servingMl, abv: abv, drinkGrams: drinkGrams)
    }

    /// Said of a habit that has a strength already ("it's 14%"): what is left out stays, and giving a percent or a size
    /// never changes what its drinks are counted in.
    func over(_ old: HabitStrength?) -> HabitStrength? {
        guard unit != StrengthUnit.mg.rawValue else { return strength }
        var said = self
        if let old, old.unit != .mg {
            said.servingMl = servingMl ?? old.servingMl
            said.abv = abv ?? old.abv
            if drinkGrams == nil, abv != nil || servingMl != nil { said.unit = old.unit.rawValue }
            if said.unit == StrengthUnit.standardDrink.rawValue { said.drinkGrams = drinkGrams ?? old.drinkGrams }
        }
        if said.unit == StrengthUnit.standardDrink.rawValue, said.drinkGrams == nil { said.unit = StrengthUnit.ukUnit.rawValue }
        return said.strength
    }
}

enum HabitRules {
    /// Names compare trimmed, with runs of space as one, ignoring case.
    static func key(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }

    /// A name another habit, archived included, already has.
    static func taken(_ name: String, in habits: [Habit], except: String? = nil) -> Bool {
        let k = key(name)
        return habits.contains { $0.id != except && !$0.locked && key($0.name) == k }
    }

    static func blank(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// A blank own-unit word means none, as the Flutter app reads it.
    static func label(_ s: String?) -> String? {
        guard let s else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    static let costSchema = Schema.number(exclusiveMinimum: 0, maximum: Limits.maxCostPerUnit, refusal: .cost)
    static let currencySchema = Schema.string(pattern: "^[A-Z]{3}$", refusal: .cost)
    static let labelSchema = Schema.string(maxUTF16: Limits.maxUnitLabelLength, refusal: .unit)
    static let idSchema = Schema.string(minUTF16: 1, maxUTF16: 1500)

    static func notFound(_ id: String, _ habits: [Habit]) -> Habit? { habits.first { $0.id == id } }

    static let sharedWords: [RefusalCode: String] = [
        .shape: "That change didn't come through whole. Try it again from the habit's page.",
        .name: "A habit needs a name of 60 characters or fewer.",
        .sameName: "You already have a habit with that name. Open it, or pick another name.",
        .unit: "Keep the unit word to 20 characters or fewer.",
        .strength: "That strength isn't complete: a drink needs its serving size (and grams for a standard drink), caffeine its mg.",
        .cost: "Give the price as an amount above 0, up to 100,000, with a three-letter currency.",
        .locked: "That habit can't be opened on this phone yet, so it can't be changed here. Enter your recovery key first.",
        .gone: "That habit isn't there any more.",
        .long: "That habit's details are too long to save. Shorten the name, unit words or other names.",
        .tooManyTags: "Keep it to 10 other names or fewer.",
        .amount: "Give an amount above 0.",
    ]
}

// MARK: habit.create

public enum HabitCreate: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var name: String
        public var unit: String?
        public var unitLabel: String?
        public var unitSingular: String?
        public var category: String?
        public var costPerUnit: Double?
        public var currency: String?
        public var strength: StrengthInput?
        /// Nil fills the built-in other names for the name, if any are known.
        public var aliases: [String]?

        public init(
            name: String, unit: String? = nil, unitLabel: String? = nil, unitSingular: String? = nil,
            category: String? = nil, costPerUnit: Double? = nil, currency: String? = nil, strength: StrengthInput? = nil,
            aliases: [String]? = nil
        ) {
            self.name = name
            self.unit = unit
            self.unitLabel = unitLabel
            self.unitSingular = unitSingular
            self.category = category
            self.costPerUnit = costPerUnit
            self.currency = currency
            self.strength = strength
            self.aliases = aliases
        }
    }

    public static let id = ActionID("habit.create")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("firstRun.habits"), .route("settings.habits.add"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("name", .string(minUTF16: 1, maxUTF16: TextBound.habitName.limit, refusal: .name)),
            ("unit", .string(values: HabitUnit.allCases.map(\.rawValue), refusal: .unit)),
            ("unitLabel", HabitRules.labelSchema),
            ("unitSingular", HabitRules.labelSchema),
            ("category", .string(values: HabitCategory.allCases.map(\.rawValue))),
            ("costPerUnit", HabitRules.costSchema),
            ("currency", HabitRules.currencySchema),
            ("strength", StrengthInput.schema),
            ("aliases", HabitRules.aliasesSchema),
        ], required: ["name"])
    public static let codes: [RefusalCode] = [.shape, .name, .sameName, .unit, .strength, .cost, .long, .tooManyTags]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        var codes: [RefusalCode] = []
        if HabitRules.blank(i.name) {
            codes.append(.name)
        } else if HabitRules.taken(i.name, in: try await journal.habits()) {
            codes.append(.sameName)
        }
        if i.unitSingular != nil && HabitRules.label(i.unitLabel) == nil { codes.append(.unit) }
        if let s = i.strength, s.strength == nil { codes.append(.strength) }
        if (i.costPerUnit == nil) != (i.currency == nil) { codes.append(.cost) }
        return codes
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        var h = Habit(
            id: ctx.newID(), ownerID: ctx.person, name: i.name.trimmingCharacters(in: .whitespacesAndNewlines),
            unit: i.unit.flatMap(HabitUnit.init(rawValue:)) ?? .item,
            category: i.category.flatMap(HabitCategory.init(rawValue:)) ?? .other)
        h.unitLabel = HabitRules.label(i.unitLabel)
        h.unitSingular = h.unitLabel == nil ? nil : HabitRules.label(i.unitSingular)
        h.costPerUnit = i.costPerUnit
        h.currency = i.currency
        h.strength = i.strength?.strength
        var given = i.aliases
        if given == nil { given = BuiltInAliases.fill(h.name, besides: try await journal.habits()) }
        h.aliases = given.map { HabitRules.aliases($0, name: h.name) }
        return Change(
            writes: [try Writes.createHabit(h, sealer: sealer)], refs: [RecordRef(.vices, h.id)],
            undo: [.deleteHabit(id: h.id)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Added a habit: \(i.name.trimmingCharacters(in: .whitespacesAndNewlines))."
    }

    public static func words(_ code: RefusalCode) -> String? { HabitRules.sharedWords[code] }
}

// MARK: habit.edit

public enum HabitEdit: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var habitId: String
        public var name: String?
        public var unit: String?
        public var unitLabel: Patch<String> = .keep
        public var unitSingular: Patch<String> = .keep
        public var category: String?
        public var costPerUnit: Patch<Double> = .keep
        public var currency: Patch<String> = .keep
        public var strength: Patch<StrengthInput> = .keep
        /// Replaces the other names; `.clear` forgets them, so the built-in list may fill them again.
        public var aliases: Patch<[String]> = .keep

        public init(habitId: String) { self.habitId = habitId }

        enum CodingKeys: String, CodingKey {
            case habitId, name, unit, unitLabel, unitSingular, category, costPerUnit, currency, strength, aliases
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            habitId = try c.decode(String.self, forKey: .habitId)
            name = try c.decodeIfPresent(String.self, forKey: .name)
            unit = try c.decodeIfPresent(String.self, forKey: .unit)
            unitLabel = try c.patch(.unitLabel)
            unitSingular = try c.patch(.unitSingular)
            category = try c.decodeIfPresent(String.self, forKey: .category)
            costPerUnit = try c.patch(.costPerUnit)
            currency = try c.patch(.currency)
            strength = try c.patch(.strength)
            aliases = try c.patch(.aliases)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(habitId, forKey: .habitId)
            try c.encodeIfPresent(name, forKey: .name)
            try c.encodeIfPresent(unit, forKey: .unit)
            try c.patch(unitLabel, .unitLabel)
            try c.patch(unitSingular, .unitSingular)
            try c.encodeIfPresent(category, forKey: .category)
            try c.patch(costPerUnit, .costPerUnit)
            try c.patch(currency, .currency)
            try c.patch(strength, .strength)
            try c.patch(aliases, .aliases)
        }
    }

    public static let id = ActionID("habit.edit")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("habit.edit"), .route("habit"), .route("coach.review"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("habitId", HabitRules.idSchema),
            ("name", .string(minUTF16: 1, maxUTF16: TextBound.habitName.limit, refusal: .name)),
            ("unit", .string(values: HabitUnit.allCases.map(\.rawValue), refusal: .unit)),
            ("unitLabel", .nullable(HabitRules.labelSchema)),
            ("unitSingular", .nullable(HabitRules.labelSchema)),
            ("category", .string(values: HabitCategory.allCases.map(\.rawValue))),
            ("costPerUnit", .nullable(HabitRules.costSchema)),
            ("currency", .nullable(HabitRules.currencySchema)),
            ("strength", .nullable(StrengthInput.schema)),
            ("aliases", .nullable(HabitRules.aliasesSchema)),
        ], required: ["habitId"])
    public static let codes: [RefusalCode] = [
        .shape, .gone, .locked, .name, .sameName, .unit, .strength, .cost, .long, .tooManyTags,
    ]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        let habits = try await journal.habits()
        guard let h = HabitRules.notFound(i.habitId, habits) else { return [.gone] }
        if h.locked { return [.locked] }
        var codes: [RefusalCode] = []
        if let name = i.name {
            if HabitRules.blank(name) {
                codes.append(.name)
            } else if HabitRules.taken(name, in: habits, except: h.id) {
                codes.append(.sameName)
            }
        }
        let next = edited(h, i)
        if HabitRules.label(i.unitSingular.value) != nil && next.unitLabel == nil { codes.append(.unit) }
        if case .set(let s) = i.strength, s.over(h.strength) == nil { codes.append(.strength) }
        if (next.costPerUnit == nil) != (next.currency == nil) { codes.append(.cost) }
        return codes
    }

    static func edited(_ old: Habit, _ i: Input) -> Habit {
        var h = old
        if let name = i.name { h.name = name.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let u = i.unit.flatMap(HabitUnit.init(rawValue:)) { h.unit = u }
        h.unitLabel = HabitRules.label(i.unitLabel.applied(to: h.unitLabel))
        h.unitSingular = h.unitLabel == nil ? nil : HabitRules.label(i.unitSingular.applied(to: h.unitSingular))
        if let c = i.category.flatMap(HabitCategory.init(rawValue:)) {
            h.category = c
            h.categoryStored = true
        }
        h.costPerUnit = i.costPerUnit.applied(to: h.costPerUnit)
        h.currency = i.currency.applied(to: h.currency)
        switch i.strength {
        case .keep: break
        case .clear: h.strength = nil
        case .set(let s): h.strength = s.over(old.strength)
        }
        switch i.aliases {
        case .keep: break
        case .clear: h.aliases = nil
        case .set(let list): h.aliases = HabitRules.aliases(list, name: h.name)
        }
        return h
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.habit(id: i.habitId) else { throw UndoGone() }
        return Change(
            writes: [try Writes.updateHabit(edited(old, i), sealer: sealer)], refs: [RecordRef(.vices, old.id)],
            undo: [.restoreHabit(old)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let h = try await journal.habit(id: i.habitId)
        if let name = i.name, let h, HabitRules.key(name) != HabitRules.key(h.name) {
            return "Renamed \(h.name) to \(name.trimmingCharacters(in: .whitespacesAndNewlines))."
        }
        if let h, !h.locked, case .set = i.aliases, onlyAliases(i),
            let words = HabitRules.aliasesSummary(old: h.aliases ?? [], new: edited(h, i).aliases ?? [], name: h.name)
        {
            return words
        }
        return "Changed \(Wording.name(h))."
    }

    static func onlyAliases(_ i: Input) -> Bool {
        var bare = Input(habitId: i.habitId)
        bare.aliases = i.aliases
        return bare == i
    }

    public static func words(_ code: RefusalCode) -> String? { HabitRules.sharedWords[code] }
}

// MARK: habit.archive, habit.unarchive

public struct HabitRef: Codable, Sendable, Equatable {
    public var habitId: String
    public init(habitId: String) { self.habitId = habitId }
    static let schema = Schema.object(properties: [("habitId", HabitRules.idSchema)], required: ["habitId"])
}

protocol ArchiveSwitch: Action where Input == HabitRef {
    static var archived: Bool { get }
}

extension ArchiveSwitch {
    public static var policy: ApplyPolicy { .confirm(undo: ApplyPolicy.week) }
    public static var entryPoints: [EntryPoint] { [.route("habit"), .route("settings.habits"), .coach] }
    public static var schema: Schema { HabitRef.schema }
    public static var codes: [RefusalCode] { [.shape, .gone, .already] }

    public static func check(_ i: HabitRef, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let h = try await journal.habit(id: i.habitId) else { return [.gone] }
        return h.archived == archived ? [.already] : []
    }

    public static func apply(_ i: HabitRef, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        Change(
            writes: [Writes.archiveHabit(id: i.habitId, archived: archived)], refs: [RecordRef(.vices, i.habitId)],
            undo: [.setArchived(id: i.habitId, archived: !archived)])
    }
}

public enum HabitArchive: ArchiveSwitch {
    public typealias Input = HabitRef
    public static let id = ActionID("habit.archive")
    static let archived = true

    public static func summary(_ i: HabitRef, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Archived \(Wording.name(try await journal.habit(id: i.habitId))). Its entries stay."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .already ? "That habit is already archived." : HabitRules.sharedWords[code]
    }
}

public enum HabitUnarchive: ArchiveSwitch {
    public typealias Input = HabitRef
    public static let id = ActionID("habit.unarchive")
    static let archived = false

    public static func summary(_ i: HabitRef, in journal: Journal, ctx: ActionContext) async throws -> String {
        "Brought back \(Wording.name(try await journal.habit(id: i.habitId)))."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .already ? "That habit isn't archived." : HabitRules.sharedWords[code]
    }
}

// MARK: habit.setLine

public enum HabitSetLine: Action {
    public struct Input: Codable, Sendable, Equatable {
        public var habitId: String
        /// Nil clears the line.
        public var amount: Double?
        public var period: String?

        public init(habitId: String, amount: Double?, period: String? = nil) {
            self.habitId = habitId
            self.amount = amount
            self.period = period
        }

        enum CodingKeys: String, CodingKey { case habitId, amount, period }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(habitId, forKey: .habitId)
            try c.encode(amount, forKey: .amount)  // null is the clear, so it is written
            try c.encodeIfPresent(period, forKey: .period)
        }
    }

    public static let id = ActionID("habit.setLine")
    public static let policy = ApplyPolicy.confirm(undo: ApplyPolicy.week)
    public static let entryPoints: [EntryPoint] = [.route("habit.line"), .route("finding.setLine"), .coach]
    public static let schema = Schema.object(
        properties: [
            ("habitId", HabitRules.idSchema),
            ("amount", .nullable(.number(exclusiveMinimum: 0, maximum: Limits.maxLineAmount, refusal: .amount))),
            ("period", .string(values: ["day", "week"])),
        ], required: ["habitId", "amount"])
    public static let codes: [RefusalCode] = [.shape, .gone, .locked, .amount]

    public static func check(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> [RefusalCode] {
        guard let h = try await journal.habit(id: i.habitId) else { return [.gone] }
        if h.locked { return [.locked] }
        return i.amount != nil && i.period == nil ? [.amount] : []
    }

    public static func apply(_ i: Input, in journal: Journal, ctx: ActionContext, sealer: Sealer) async throws
        -> Change
    {
        guard let old = try await journal.habit(id: i.habitId) else { throw UndoGone() }
        var h = old
        h.line = i.amount.flatMap { a in i.period.flatMap(LinePeriod.init(rawValue:)).map { HabitLine(amount: a, period: $0) } }
        return Change(
            writes: [try Writes.updateHabit(h, sealer: sealer)], refs: [RecordRef(.vices, h.id)],
            undo: [.restoreHabit(old)])
    }

    public static func summary(_ i: Input, in journal: Journal, ctx: ActionContext) async throws -> String {
        let h = try await journal.habit(id: i.habitId)
        guard let a = i.amount, let p = i.period else { return "Cleared the line for \(Wording.name(h))." }
        return "Set the line for \(Wording.name(h)): \(Wording.amount(a, of: h, ctx: ctx)) a \(p)."
    }

    public static func words(_ code: RefusalCode) -> String? {
        code == .amount
            ? "A line is an amount above 0, up to 100,000, a day or a week." : HabitRules.sharedWords[code]
    }
}
